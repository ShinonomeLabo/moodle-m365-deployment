# Microsoft 365 Integration Bundle for Moodle 4.5

Tooling and documentation that bundles the public Microsoft Moodle plugins
([`Microsoft/o365-moodle`](https://github.com/Microsoft/o365-moodle)) into a
single deployable artifact, and walks operators through the steps required
to integrate Moodle 4.5 with a customer Microsoft 365 tenant.

## Scope

This repository **does not** contain plugin source. It coordinates the
following ShinonomeLabo-managed vendored forks:

| Component | Repository | Required |
|---|---|---|
| `auth_oidc` | [moodle-auth_oidc](https://github.com/ShinonomeLabo/moodle-auth_oidc) | ✅ |
| `local_o365` | [moodle-local_o365](https://github.com/ShinonomeLabo/moodle-local_o365) | ✅ |
| `repository_office365` | [moodle-repository_office365](https://github.com/ShinonomeLabo/moodle-repository_office365) | ✅ |
| `block_microsoft` | [moodle-block_microsoft](https://github.com/ShinonomeLabo/moodle-block_microsoft) | optional |
| `theme_boost_o365teams` | [moodle-theme_boost_o365teams](https://github.com/ShinonomeLabo/moodle-theme_boost_o365teams) | optional |
| `local_office365` | [moodle-local_office365](https://github.com/ShinonomeLabo/moodle-local_office365) | optional |

All forks track upstream tag `v20260423_m405` (Moodle 4.5 release 4.5.6).

## Quick start

### Build a portable bundle ZIP
```bash
./scripts/build_bundle.sh
# → dist/m365-bundle-1.0.0.zip
# → dist/m365-bundle-1.0.0.zip.sha256
```

### Install on an existing Moodle (server-side)
```bash
# 1. Copy this repo onto the Moodle host
# 2. Run the installer (idempotent)
sudo ./scripts/install_plugins.sh
# → clones each plugin under MOODLE_DIRROOT and runs admin/cli/upgrade.php
```

### Verify a successful install
```bash
sudo ./scripts/verify_install.sh
# → reads config_plugins and prints OK/MISSING/STALE for every component
```

## Documentation

| Document | Audience | Purpose |
|---|---|---|
| [docs/install.md](docs/install.md) | Operators | End-to-end installation procedure |
| [docs/entra-id-setup.md](docs/entra-id-setup.md) | Tenant admins | Entra ID app registration + API permissions |
| [docs/configuration.md](docs/configuration.md) | Operators | Plugin-level settings, OAuth wiring, sync policies |
| [docs/verification.md](docs/verification.md) | Operators / QA | Smoke tests after install |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Operators | Known failure modes |

## Manifest

`manifests/plugin_manifest.json` is the single source of truth for which
plugin lives where, at which version, and which fork it pulls from. All
scripts read from this file; bumping a plugin is a one-line change here.

## Maintenance

When Microsoft publishes a new `v<DATE>_m405` release tag:

1. Update each fork's working tree (see each fork's `UPSTREAM.md`).
2. Bump the version/release fields and `upstream.{tag,commit}` in
   `manifests/plugin_manifest.json`.
3. Bump the `release` field at the top of the manifest (semver).
4. Tag this repository `vX.Y.Z`; CI builds and attaches the bundle ZIP to
   the GitHub Release.
