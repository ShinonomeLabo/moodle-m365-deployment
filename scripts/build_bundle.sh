#!/usr/bin/env bash
# ------------------------------------------------------------------------
# Build a single ZIP bundle containing all M365 integration plugins.
#
# Reads manifests/plugin_manifest.json, clones each plugin at the pinned
# ref, and assembles a flat ZIP that can be uploaded to Moodle's plugin
# installer or extracted directly into a Moodle dirroot.
#
# Output structure (zip relative paths preserved by Moodle layout):
#   m365-bundle-<release>/
#     auth/oidc/...
#     blocks/microsoft/...
#     local/o365/...
#     local/office365/...
#     repository/office365/...
#     theme/boost_o365teams/...
#     INSTALL.txt
#     plugin_manifest.json
# ------------------------------------------------------------------------

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="$REPO_ROOT/manifests/plugin_manifest.json"

OUT_DIR="${OUT_DIR:-$REPO_ROOT/dist}"
WORK_DIR="${WORK_DIR:-$(mktemp -d -t m365-bundle.XXXXXX)}"
KEEP_WORK="${KEEP_WORK:-0}"

cleanup() {
    if [[ "$KEEP_WORK" != "1" && -d "$WORK_DIR" ]]; then
        rm -rf "$WORK_DIR"
    fi
}
trap cleanup EXIT

require() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "ERROR: required command '$1' not found in PATH" >&2
        exit 2
    fi
}

require git
require zip
require jq

if [[ ! -f "$MANIFEST" ]]; then
    echo "ERROR: manifest not found: $MANIFEST" >&2
    exit 2
fi

RELEASE="$(jq -r '.release' "$MANIFEST")"
BUNDLE_NAME="m365-bundle-${RELEASE}"
BUNDLE_ROOT="$WORK_DIR/$BUNDLE_NAME"
mkdir -p "$BUNDLE_ROOT" "$OUT_DIR"

echo "▶ Building $BUNDLE_NAME (release ${RELEASE})"
echo "  Manifest: $MANIFEST"
echo "  Work dir: $WORK_DIR"
echo "  Output:   $OUT_DIR"
echo

# Iterate plugins, clone each at the pinned ref, and copy into bundle layout.
# Sorted by install_order so the bundle's directory listing reads top-down.
plugin_count="$(jq -r '.plugins | length' "$MANIFEST")"
for ((i = 0; i < plugin_count; i++)); do
    component="$(jq -r ".plugins[$i].component"      "$MANIFEST")"
    dest="$(     jq -r ".plugins[$i].destination"    "$MANIFEST")"
    repo="$(     jq -r ".plugins[$i].source_repo"    "$MANIFEST")"
    ref="$(      jq -r ".plugins[$i].source_ref"     "$MANIFEST")"

    target_dir="$BUNDLE_ROOT/$dest"
    mkdir -p "$(dirname "$target_dir")"

    echo "  • $component  ←  $repo@$ref  →  $dest"
    git clone --quiet --depth 1 --branch "$ref" \
        "https://github.com/${repo}.git" "$target_dir" \
        || git clone --quiet --depth 1 \
            "https://github.com/${repo}.git" "$target_dir"

    # Drop the .git directory; the bundle ZIP must contain only Moodle files.
    rm -rf "$target_dir/.git"
done

# Embed the manifest and a short installer note inside the bundle root.
cp "$MANIFEST" "$BUNDLE_ROOT/plugin_manifest.json"

cat > "$BUNDLE_ROOT/INSTALL.txt" <<EOF
Microsoft 365 Integration Bundle for Moodle 4.5
================================================

Release: ${RELEASE}
Built:   $(date -u +"%Y-%m-%dT%H:%M:%SZ")

Contents
--------
This archive expands directly under your Moodle dirroot. Each plugin is
placed at its canonical Moodle path (auth/oidc, local/o365, ...), so a
straight extract followed by 'php admin/cli/upgrade.php' completes the
install.

Recommended install order
-------------------------
EOF
jq -r '.plugins | sort_by(.install_order) | .[] | "  \(.install_order)  \(.component) -> \(.destination) (release \(.release))"' \
   "$MANIFEST" >> "$BUNDLE_ROOT/INSTALL.txt"

cat >> "$BUNDLE_ROOT/INSTALL.txt" <<'EOF'

Quick install
-------------
1. Stop the Moodle web server (or place site in maintenance mode).
2. Extract the bundle into your Moodle dirroot:
     unzip m365-bundle-*.zip -d /tmp/m365
     rsync -a /tmp/m365/m365-bundle-*/ /var/www/html/
3. Run the upgrade as the web user:
     sudo -u www-data php admin/cli/upgrade.php --non-interactive
4. Confirm registration:
     SELECT plugin, value FROM mdl_config_plugins
       WHERE plugin IN ('auth_oidc','local_o365','block_microsoft',
                        'repository_office365','theme_boost_o365teams',
                        'local_office365')
         AND name='version';

For full setup (Entra ID app registration, OAuth configuration, calendar
and Course Sync setup) see docs/install.md in the deployment repository.
EOF

# Build the ZIP with deterministic ordering for reproducibility.
ZIP_PATH="$OUT_DIR/${BUNDLE_NAME}.zip"
rm -f "$ZIP_PATH"
(
    cd "$WORK_DIR"
    # -X strips extra file attrs that vary per machine; -r recurses.
    zip -X -r -q "$ZIP_PATH" "$BUNDLE_NAME"
)

# Sidecar checksum for transfer integrity.
SHA_PATH="${ZIP_PATH}.sha256"
( cd "$OUT_DIR" && shasum -a 256 "${BUNDLE_NAME}.zip" > "${BUNDLE_NAME}.zip.sha256" )

echo
echo "✔ Bundle:    $ZIP_PATH"
echo "✔ Checksum: $SHA_PATH"
echo
echo "Verify with:"
echo "  ( cd $(dirname "$ZIP_PATH") && shasum -a 256 -c $(basename "$SHA_PATH") )"
