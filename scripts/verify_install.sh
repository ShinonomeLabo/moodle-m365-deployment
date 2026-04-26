#!/usr/bin/env bash
# ------------------------------------------------------------------------
# Verify that every plugin listed in the manifest is registered in the
# Moodle config_plugins table at the expected version. Designed to run
# after install_plugins.sh / admin/cli/upgrade.php.
#
# Connection is read directly from MOODLE_DIRROOT/config.php via PHP, so
# no extra credentials are needed.
#
# Exit codes:
#   0 — all plugins match
#   1 — one or more plugins missing or version mismatch
#   2 — execution error (missing files, etc.)
# ------------------------------------------------------------------------

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="$REPO_ROOT/manifests/plugin_manifest.json"

MOODLE_DIRROOT="${MOODLE_DIRROOT:-/var/www/html}"
PHP_BIN="${PHP_BIN:-/usr/bin/php}"

if [[ ! -f "$MANIFEST" ]]; then
    echo "ERROR: manifest not found: $MANIFEST" >&2
    exit 2
fi
if [[ ! -f "$MOODLE_DIRROOT/config.php" ]]; then
    echo "ERROR: Moodle config.php not found at $MOODLE_DIRROOT/config.php" >&2
    exit 2
fi

# Ask Moodle to read the registered version for each plugin and compare.
# Embedding PHP keeps DB connection details out of this script.
export MOODLE_DIRROOT MANIFEST_PATH="$MANIFEST"
PHP_QUERY=$("$PHP_BIN" - <<'PHP'
<?php
define('CLI_SCRIPT', true);
$dirroot = getenv('MOODLE_DIRROOT') ?: '/var/www/html';
require_once($dirroot . '/config.php');
$manifest = getenv('MANIFEST_PATH');
$json = json_decode(file_get_contents($manifest), true);
$failed = 0;
$lines = [];
foreach ($json['plugins'] as $plugin) {
    $component = $plugin['component'];
    $expected  = (int)$plugin['version'];
    $actual    = (int)get_config($component, 'version');
    if ($actual === 0) {
        $lines[] = "MISSING  {$component}  expected={$expected}";
        $failed++;
    } else if ($actual < $expected) {
        $lines[] = "STALE    {$component}  expected={$expected}  actual={$actual}";
        $failed++;
    } else {
        $lines[] = "OK       {$component}  version={$actual}";
    }
}
fwrite(STDOUT, implode("\n", $lines) . "\n");
exit($failed === 0 ? 0 : 1);
PHP
) && status=0 || status=$?

# Above heredoc captures stdout; print it verbatim.
echo "$PHP_QUERY"

if [[ $status -eq 0 ]]; then
    echo
    echo "✔ All plugins registered at expected versions."
else
    echo
    echo "✖ Verification failed. See lines marked MISSING/STALE above." >&2
fi
exit $status
