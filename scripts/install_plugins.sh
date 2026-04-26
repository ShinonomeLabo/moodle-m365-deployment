#!/usr/bin/env bash
# ------------------------------------------------------------------------
# Install or refresh the M365 integration plugins under an existing Moodle.
#
# Reads the plugin manifest, ensures each plugin is checked out at the
# pinned ref under the right path inside MOODLE_DIRROOT, and then runs
# admin/cli/upgrade.php. Designed for direct execution on the Moodle
# server (CLI), or against a Docker container by pre-setting:
#
#   MOODLE_DIRROOT=/var/www/html         (default)
#   PHP_BIN=/usr/bin/php                  (default)
#   WEB_USER=www-data                     (default; set empty to skip sudo)
#
# Idempotent: re-running the script syncs each plugin's working tree to
# the pinned ref without modifying user data.
# ------------------------------------------------------------------------

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="$REPO_ROOT/manifests/plugin_manifest.json"

MOODLE_DIRROOT="${MOODLE_DIRROOT:-/var/www/html}"
PHP_BIN="${PHP_BIN:-/usr/bin/php}"
WEB_USER="${WEB_USER:-www-data}"
SKIP_UPGRADE="${SKIP_UPGRADE:-0}"
DRY_RUN="${DRY_RUN:-0}"

require() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "ERROR: required command '$1' not found in PATH" >&2
        exit 2
    fi
}

run() {
    if [[ "$DRY_RUN" == "1" ]]; then
        echo "DRY-RUN: $*"
    else
        eval "$@"
    fi
}

run_as_web() {
    # Defer to sudo only when WEB_USER is non-empty AND we're not already root.
    if [[ -n "$WEB_USER" && "$(id -un)" != "$WEB_USER" ]]; then
        run "sudo -u \"$WEB_USER\" $*"
    else
        run "$*"
    fi
}

require git
require jq

if [[ ! -f "$MANIFEST" ]]; then
    echo "ERROR: manifest not found: $MANIFEST" >&2
    exit 2
fi

if [[ ! -d "$MOODLE_DIRROOT" ]]; then
    echo "ERROR: MOODLE_DIRROOT does not exist: $MOODLE_DIRROOT" >&2
    exit 2
fi

if [[ ! -f "$MOODLE_DIRROOT/version.php" ]]; then
    echo "ERROR: $MOODLE_DIRROOT does not look like a Moodle installation" >&2
    exit 2
fi

echo "▶ M365 plugin install"
echo "  Manifest:   $MANIFEST"
echo "  Moodle:     $MOODLE_DIRROOT"
echo "  PHP:        $PHP_BIN"
echo "  Web user:   ${WEB_USER:-<none>}"
echo "  Dry-run:    $DRY_RUN"
echo

plugin_count="$(jq -r '.plugins | length' "$MANIFEST")"

# Sort by install_order to preserve dependency-respecting placement on disk
# (Moodle dependency resolution happens at upgrade time, but a consistent
# ordering keeps logs deterministic and rollback granular).
mapfile -t INDEXES < <(jq -r '.plugins | to_entries
                              | sort_by(.value.install_order)
                              | .[].key' "$MANIFEST")

for i in "${INDEXES[@]}"; do
    component="$(jq -r ".plugins[$i].component"   "$MANIFEST")"
    dest="$(     jq -r ".plugins[$i].destination" "$MANIFEST")"
    repo="$(     jq -r ".plugins[$i].source_repo" "$MANIFEST")"
    ref="$(      jq -r ".plugins[$i].source_ref"  "$MANIFEST")"

    target="$MOODLE_DIRROOT/$dest"
    repo_url="https://github.com/${repo}.git"

    echo "  • $component → $dest"
    if [[ -d "$target/.git" ]]; then
        run "git -C \"$target\" fetch --quiet origin \"$ref\""
        run "git -C \"$target\" checkout --quiet --force \"$ref\""
        run "git -C \"$target\" reset --quiet --hard \"origin/$ref\" || git -C \"$target\" reset --quiet --hard \"$ref\""
    elif [[ -e "$target" ]]; then
        echo "    SKIPPED: $target exists but is not a git checkout. Inspect manually." >&2
    else
        run "mkdir -p \"$(dirname "$target")\""
        run "git clone --quiet --branch \"$ref\" --depth 1 \"$repo_url\" \"$target\" || git clone --quiet --depth 1 \"$repo_url\" \"$target\""
    fi
done

if [[ "$SKIP_UPGRADE" == "1" ]]; then
    echo
    echo "✔ Plugins synced. SKIP_UPGRADE=1 set; not running admin/cli/upgrade.php."
    echo "  Run manually:"
    echo "    sudo -u $WEB_USER $PHP_BIN $MOODLE_DIRROOT/admin/cli/upgrade.php --non-interactive"
    exit 0
fi

echo
echo "▶ Running Moodle upgrade"
run_as_web "$PHP_BIN $MOODLE_DIRROOT/admin/cli/upgrade.php --non-interactive"

echo
echo "✔ Done. Verify plugin versions with scripts/verify_install.sh"
