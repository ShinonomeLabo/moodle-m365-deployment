# Microsoft 365 Integration Bundle for Moodle 4.5

Tooling and documentation that bundles the public Microsoft Moodle plugins
([`Microsoft/o365-moodle`](https://github.com/Microsoft/o365-moodle)) into a
single deployable artifact, and walks operators through the end-to-end
integration of Moodle 4.5 with a customer Microsoft 365 tenant.

> **Note on currency**: All Microsoft-side procedures below are aligned with
> Microsoft Learn as of the date of this README (2026-04). When customer
> environments differ — for example because Microsoft refreshes the Entra
> admin center UI — re-verify against the upstream pages cited in the
> "Source citations" footer of each section.

---

## Table of contents

1. [Scope](#scope)
2. [Prerequisites](#prerequisites)
3. [Quick start](#quick-start)
4. [Setup walkthrough](#setup-walkthrough)
   - [Step 1 — Register the app in Microsoft Entra ID](#step-1--register-the-app-in-microsoft-entra-id)
   - [Step 2 — Add a client secret](#step-2--add-a-client-secret)
   - [Step 3 — Add API permissions and grant admin consent](#step-3--add-api-permissions-and-grant-admin-consent)
   - [Step 4 — Configure redirect URIs](#step-4--configure-redirect-uris)
   - [Step 5 — Install the plugin bundle in Moodle](#step-5--install-the-plugin-bundle-in-moodle)
   - [Step 6 — Wire the credentials into auth_oidc and local_o365](#step-6--wire-the-credentials-into-auth_oidc-and-local_o365)
   - [Step 7 — Smoke test](#step-7--smoke-test)
5. [Manifest](#manifest)
6. [Maintenance](#maintenance)
7. [Source citations](#source-citations)

---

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

---

## Prerequisites

| Layer | Requirement |
|---|---|
| Moodle | 4.5.0 (`2024100700`) or higher |
| PHP | 8.1 / 8.2 / 8.3 |
| DB | PostgreSQL ≥ 14 or MariaDB ≥ 10.11 |
| OS | Linux (Ubuntu 22.04 / 24.04 etc.) |
| Outbound HTTPS from Moodle | `login.microsoftonline.com`, `graph.microsoft.com` |
| Microsoft 365 tenant | E3 / E5 / Education |
| Tenant role for setup | At least **Application Developer** to register the app, **Cloud Application Administrator** to grant tenant-wide admin consent. |

---

## Quick start

```bash
# 1. Build the deployable ZIP from the manifest (downloads each fork at the pinned ref)
./scripts/build_bundle.sh
#   → dist/m365-bundle-1.0.0.zip
#   → dist/m365-bundle-1.0.0.zip.sha256

# 2. On the Moodle host, install / refresh the plugins (idempotent)
sudo MOODLE_DIRROOT=/var/www/html ./scripts/install_plugins.sh

# 3. Verify all six plugins registered at the expected versions
sudo MOODLE_DIRROOT=/var/www/html ./scripts/verify_install.sh
```

Step 4 onwards (Entra ID app registration, plugin configuration, smoke
testing) are covered in the [Setup walkthrough](#setup-walkthrough) below.

---

## Setup walkthrough

The Microsoft side and the Moodle side share a single Entra ID application
("app registration"). All five Moodle plugins reuse the same `client_id`,
`client_secret`, and `tenant_id`.

### Step 1 — Register the app in Microsoft Entra ID

1. Sign in to the [Microsoft Entra admin center](https://entra.microsoft.com)
   with at least the **Application Developer** role.
2. Browse to **Identity** → **Applications** → **App registrations**, then
   select **New registration**.
3. Fill in the form:

   | Field | Value |
   |---|---|
   | Name | `Moodle <environment-name>` (e.g. `Moodle Production`) |
   | Supported account types | **Accounts in this organizational directory only** (single tenant) |
   | Redirect URI (Web) | leave blank for now — added in [Step 4](#step-4--configure-redirect-uris) |

4. Select **Register**.
5. From the **Overview** pane, copy and store:
   - **Application (client) ID**
   - **Directory (tenant) ID**

> **Citations:**
> [Quickstart: Register an application — Microsoft Entra ID](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app)
> · [Howto: Create a service principal](https://learn.microsoft.com/entra/identity-platform/howto-create-service-principal-portal)

### Step 2 — Add a client secret

1. In the app, open **Certificates & secrets** → **New client secret**.
2. Give it a description (`Moodle SSO`) and an expiry that matches your
   secret-rotation policy (Microsoft accepts up to 24 months).
3. Click **Add**, then copy the **Value** column **immediately**. Microsoft
   no longer displays it after page navigation.
4. Store the secret in your secrets manager (Azure Key Vault, AWS Secrets
   Manager, etc.) — never email it.

> ⚠️ **Common pitfall**: Copy the **Value**, not the **Secret ID**.
> Sending the Secret ID instead causes Entra to return
> `AADSTS7000215: Invalid client secret provided`. Our `mod_cloudvideo` M365
> diagnostic page (`/mod/cloudvideo/diagnose_m365.php`) surfaces this AADSTS
> code verbatim so you can detect this mistake before configuring the
> Moodle plugins.

> **Citations:**
> [Authenticate to Microsoft Entra ID with a client secret](https://learn.microsoft.com/kusto/access-control/provision-entra-id-app)
> · [AADSTS7000215 — Invalid client secret](https://learn.microsoft.com/troubleshoot/entra/entra-id/app-integration/confidential-client-application-authentication-error-aadsts7000218)

### Step 3 — Add API permissions and grant admin consent

In the app, open **API permissions** → **Add a permission** → **Microsoft Graph**.

The plugin bundle uses both **Delegated** (acts as the signed-in user) and
**Application** (acts as itself, in cron jobs) permissions. Add each row
in the appropriate tab.

#### Delegated permissions (signed-in users / SSO)

| Permission | Use case |
|---|---|
| `openid` | OpenID Connect SSO |
| `profile` | Read user profile claims |
| `email` | Read user email claim |
| `offline_access` | Issue refresh tokens for long-lived sessions |
| `User.Read` | Read the signed-in user's basic profile |
| `Calendars.ReadWrite` | Sync course events to the user's Outlook calendar |
| `Calendars.ReadWrite.Shared` | Sync to delegated/shared calendars |
| `Files.ReadWrite.All` | Pick / link OneDrive Business + SharePoint files in `repository_office365` |

#### Application permissions (background tasks / Course Sync)

| Permission | Use case |
|---|---|
| `User.Read.All` | `local_o365` User Sync enumerates tenant users |
| `Group.ReadWrite.All` | `local_o365` Course Sync creates and updates Microsoft 365 Groups / Teams per Moodle course |
| `Calendars.ReadWrite` | `local_o365` Calendar Sync writes course events to user mailboxes |
| `Files.ReadWrite.All` | Read SharePoint document libraries in service-principal context (e.g. content scans) |
| `Sites.ReadWrite.All` | Manage SharePoint sites used by Course Sync |
| `TeamMember.ReadWrite.All` | Reconcile Team membership against Moodle enrolments |

#### Grant admin consent

After all permissions are added, click **Grant admin consent for
\<tenant\>** at the top of the API permissions list. This single click
records consent on behalf of every tenant user.

> Without admin consent, application-tier permissions return
> `AADSTS65001: The user or administrator has not consented to use the
> application` at runtime.

> **Citations:**
> [Microsoft Graph permissions reference](https://learn.microsoft.com/graph/permissions-reference)
> · [Grant tenant-wide admin consent](https://learn.microsoft.com/entra/identity/enterprise-apps/grant-admin-consent)

### Step 4 — Configure redirect URIs

In the app, open **Authentication** → **Add a platform** → **Web**, then
register all of the following redirect URIs (use HTTPS, exactly matching
your Moodle wwwroot — trailing slashes matter):

```
https://<MOODLE_WWWROOT>/auth/oidc/
https://<MOODLE_WWWROOT>/local/o365/sso_start.php
https://<MOODLE_WWWROOT>/local/o365/sso_end.php
```

Leave **Implicit grant and hybrid flows** unchecked. `auth_oidc` uses the
authorization-code flow with PKCE.

> **Citations:**
> [Redirect URIs and reply URLs](https://learn.microsoft.com/entra/identity-platform/reply-url)

### Step 5 — Install the plugin bundle in Moodle

Use either the offline ZIP path (Method A) or the online sync path
(Method B). Both produce the same on-disk state.

#### Method A — bundled ZIP (offline)
```bash
# Download the release artefact onto the Moodle host
curl -L -o /tmp/m365.zip \
  https://github.com/ShinonomeLabo/moodle-m365-deployment/releases/download/v1.0.0/m365-bundle-1.0.0.zip
curl -L -o /tmp/m365.zip.sha256 \
  https://github.com/ShinonomeLabo/moodle-m365-deployment/releases/download/v1.0.0/m365-bundle-1.0.0.zip.sha256

# Verify integrity
( cd /tmp && shasum -a 256 -c m365.zip.sha256 )

# Extract into the Moodle dirroot
mkdir /tmp/m365-extract
unzip /tmp/m365.zip -d /tmp/m365-extract
sudo rsync -a /tmp/m365-extract/m365-bundle-*/ /var/www/html/
sudo chown -R www-data:www-data /var/www/html

# Run the upgrade
sudo -u www-data php /var/www/html/admin/cli/upgrade.php --non-interactive
```

#### Method B — git-clone installer (online)
```bash
git clone https://github.com/ShinonomeLabo/moodle-m365-deployment.git /opt/m365
sudo MOODLE_DIRROOT=/var/www/html /opt/m365/scripts/install_plugins.sh
# install_plugins.sh clones each fork at the pinned ref AND runs
# admin/cli/upgrade.php for you (idempotent on re-run).
```

#### Confirm registration
```bash
sudo MOODLE_DIRROOT=/var/www/html /opt/m365/scripts/verify_install.sh
```

All six plugins should report `OK`.

### Step 6 — Wire the credentials into auth_oidc and local_o365

#### `auth_oidc` (OpenID Connect authentication)

Site administration → Plugins → Authentication → **OpenID Connect**:

| Setting | Value |
|---|---|
| Application ID | Entra ID **Client ID** from Step 1 |
| Application Key | **Client Secret Value** from Step 2 |
| Authority | `https://login.microsoftonline.com/<TENANT_ID>` |
| Resource | `https://graph.microsoft.com` |
| Auth flow | **Authorization code with PKCE** |
| Login flow | **Redirect to Microsoft** |

Click **Save changes**, then **Test connection** (button on the same page).
Expect a green success message.

After saving, enable **OpenID Connect** in **Site administration → Plugins
→ Authentication → Manage authentication**, and place it at your desired
priority.

#### `local_o365` (Microsoft 365 integration)

Site administration → Plugins → Local plugins → **Microsoft 365 Integration**.

1. **Connection** tab — enter the same Application ID, Application Key,
   and Tenant from Step 1; click **Detect Setup**. Wait until the page
   reports `OK`.
2. **Sync settings** — recommended starting values:

   | Setting | Recommended |
   |---|---|
   | User sync direction | `Both ways` (Moodle ↔ Entra) |
   | User match field | `email` (or `idnumber` if you have a stable HR identifier) |
   | Course Sync | `On` (creates a Microsoft 365 Group / Team per Moodle course) |
   | Course Sync trigger | `Per course` if you intend to opt in selectively, otherwise leave on `All` |
   | Calendar Sync | `Both ways` |
   | Notifications | optional |

3. **Scheduled tasks** — confirm the following are enabled at Site
   administration → Server → Scheduled tasks:
   - `\local_o365\task\usersync` (recommended hourly)
   - `\local_o365\task\coursesync` (recommended hourly)
   - `\local_o365\task\calendarsyncin` and `calendarsyncout`
     (recommended every 15 minutes)
   - `\local_o365\task\groupcreate` (recommended every 30 minutes)

#### `repository_office365`

Site administration → Plugins → Repositories → **Manage repositories** —
set **Office 365** to `Enabled and visible`. There is no per-plugin
credential page; it reuses `auth_oidc`'s OAuth tokens.

#### Optional plugins
- `block_microsoft` — Add via the dashboard editing UI; provides quick
  links to Outlook / OneDrive / Teams.
- `theme_boost_o365teams` — Switch to this theme only if Moodle is opened
  inside a Microsoft Teams tab. Default deployment uses Boost.
- `local_office365` — Aggregator with a health-check page; no extra
  configuration.

### Step 7 — Smoke test

| Check | Expected result |
|---|---|
| Visit `/login/index.php` and click **OpenID Connect** | Microsoft sign-in screen, redirect back, Moodle session established |
| Profile → Settings → Authentication | Shows `OpenID Connect` linked |
| `php admin/cli/scheduled_task.php --execute='\local_o365\task\usersync'` | Tenant users appear in `m_local_o365_objects` |
| Create a course with two enrolled users; run `coursesync` task | A Microsoft 365 Group / Team appears in Microsoft 365 |
| Create an Assignment with a due date; run `calendarsyncout` task | Outlook calendar shows the deadline |
| Add Resource → File picker | **Office 365** repository is listed alongside the existing repositories |

A more granular checklist — including SQL probes and rollback steps —
lives in [`docs/verification.md`](docs/verification.md).

If any of these fail, the AADSTS code map and Graph error remediations are
in [`docs/troubleshooting.md`](docs/troubleshooting.md). The
`mod_cloudvideo` plugin's
**M365 connection diagnostic page** (`/mod/cloudvideo/diagnose_m365.php`)
also surfaces the verbatim Microsoft response so you can identify the
failing layer (config / token / Graph) without reading server logs.

---

## Manifest

`manifests/plugin_manifest.json` is the single source of truth for which
plugin lives where, at which version, and which fork it pulls from. All
scripts read from this file; bumping a plugin is a one-line change there.

| Field | Description |
|---|---|
| `release` | Top-level bundle release (semver). Tags must match `v<release>`. |
| `moodle_min_version` | Lower-bound Moodle version for the bundle to install. |
| `upstream.{repository,tag,commit}` | Microsoft upstream fork pin. |
| `plugins[].source_repo` | ShinonomeLabo-mirrored fork. |
| `plugins[].install_order` | Ensures dependents install after their dependencies. |

---

## Maintenance

When Microsoft publishes a new `v<DATE>_m405` release tag:

1. Update each fork's working tree (see each fork's `UPSTREAM.md`).
2. Bump the version/release fields and `upstream.{tag,commit}` in
   `manifests/plugin_manifest.json`.
3. Bump the `release` field at the top of the manifest (semver).
4. Tag this repository `vX.Y.Z`; CI builds and attaches the bundle ZIP to
   the GitHub Release automatically.

---

## Source citations

The setup walkthrough above mirrors and condenses the following
authoritative Microsoft Learn pages. When in doubt, the upstream pages win.

- [Quickstart: Register an application with the Microsoft identity platform](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app)
- [Register a Microsoft Entra app and create a service principal](https://learn.microsoft.com/entra/identity-platform/howto-create-service-principal-portal)
- [OAuth 2.0 client credentials flow on the Microsoft identity platform](https://learn.microsoft.com/entra/identity-platform/v2-oauth2-client-creds-grant-flow)
- [OpenID Connect on the Microsoft identity platform](https://learn.microsoft.com/entra/identity-platform/v2-protocols-oidc)
- [Microsoft Graph permissions reference](https://learn.microsoft.com/graph/permissions-reference)
- [Grant tenant-wide admin consent](https://learn.microsoft.com/entra/identity/enterprise-apps/grant-admin-consent)
- [Microsoft Entra authentication and authorization error codes (AADSTS)](https://learn.microsoft.com/entra/identity-platform/reference-error-codes)
- [Microsoft Graph error responses and resource types](https://learn.microsoft.com/graph/errors)
- [driveItem resource type](https://learn.microsoft.com/graph/api/resources/driveitem)
- [sharingLink resource type](https://learn.microsoft.com/graph/api/resources/sharinglink)
- [driveItem: createLink](https://learn.microsoft.com/graph/api/driveitem-createlink)
- [driveItem: invite](https://learn.microsoft.com/graph/api/driveitem-invite)
