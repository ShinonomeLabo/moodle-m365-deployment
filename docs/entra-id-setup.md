# Entra ID アプリ登録手順

> **対象**: お客様テナントのグローバル管理者。Moodle と Microsoft 365 を連携させるための Entra ID 上の単一アプリを登録します。

## 概要

`auth_oidc` + `local_o365` プラグイン群は **1 つの Entra ID アプリ** を共有する設計です。User Sync, Course Sync, Calendar Sync, OneDrive アクセス、SSO のすべてがこのアプリ経由で動作します。

## 1. アプリ登録 (App Registration)

1. [Azure ポータル](https://portal.azure.com/) にグローバル管理者でサインイン
2. 「Microsoft Entra ID」 → 「App registrations」 → 「New registration」
3. 入力:

   | 項目 | 値 |
   |---|---|
   | Name | `Moodle <環境名>` (例: `Moodle Production`) |
   | Supported account types | **Accounts in this organizational directory only** (シングルテナント) |
   | Redirect URI (Web) | `https://<MOODLE_WWWROOT>/auth/oidc/` |

4. 登録後、概要ページで以下をメモ:
   - **Application (client) ID**
   - **Directory (tenant) ID**

## 2. クライアントシークレットの発行

1. 「Certificates & secrets」 → 「New client secret」
2. Description: `Moodle SSO`、Expires: 24 か月（運用に合わせる）
3. **Value 列** をコピー (画面遷移後は再表示不可)

> ⚠️ **重要**: 「Value」 をコピーします。「Secret ID」 ではありません。これが原因の `AADSTS7000215: Invalid client secret provided` エラーが頻出します（`mod_cloudvideo` の M365 連携診断ページでも検知できます）。

## 3. Redirect URI の追加

「Authentication」 タブで以下の Redirect URI を追加（Web プラットフォーム）:

```
https://<MOODLE_WWWROOT>/auth/oidc/
https://<MOODLE_WWWROOT>/local/o365/sso_start.php
https://<MOODLE_WWWROOT>/local/o365/sso_end.php
```

「Implicit grant」 はチェック不要（`auth_oidc` は Authorization Code Flow を使用）。

## 4. API 権限の追加

「API permissions」 → 「Add a permission」 → 「Microsoft Graph」 で以下を追加します。

### Delegated permissions (ユーザサインイン時に必要)

| 権限 | 用途 |
|---|---|
| `openid` | OIDC 認証 |
| `profile` | 基本プロファイル取得 |
| `email` | メール属性取得 |
| `offline_access` | リフレッシュトークン |
| `User.Read` | サインインユーザの情報読み取り |
| `Calendars.ReadWrite` | Outlook カレンダー連携 (個人) |
| `Files.ReadWrite.All` | OneDrive Business / SharePoint ファイル参照 |

### Application permissions (バックグラウンド処理用)

| 権限 | 用途 |
|---|---|
| `User.Read.All` | User Sync で全ユーザ列挙 |
| `Group.ReadWrite.All` | Course Sync で Team / Group 作成・更新 |
| `Calendars.ReadWrite` | コース共有カレンダーへの書き込み |
| `Sites.ReadWrite.All` | SharePoint サイト経由の Stream / Files |
| `TeamMember.ReadWrite.All` | Team メンバー同期 (※ Course Sync 利用時) |
| `OnlineMeetings.ReadWrite.All` | (将来 mod_ms365teams で使用) |

### Admin consent

「Grant admin consent for <テナント名>」 ボタンを押し、グローバル管理者権限で承認。

## 5. オプション: Microsoft Teams Bot 連携

Course Sync を Bot 経由で実行する場合のみ:

1. 「Manifest」 タブで `signInAudience` を確認 (`AzureADMyOrg`)
2. Microsoft Teams Admin Center でカスタム Bot 登録（別途手順）
3. `local_o365` の Bot 設定にエンドポイント URL を入力

> Course Sync は最近のバージョンで Graph 直叩きに移行しているため、**Bot 登録は通常不要**です。Microsoft の最新ドキュメントを確認してください。

## 6. 受け渡し情報

Moodle 設定担当者に以下 4 点を共有します:

| 項目 | 例 |
|---|---|
| Tenant ID (Directory ID) | `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx` |
| Application (Client) ID | `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx` |
| Client Secret (Value) | `<Secrets Manager / ZIP 等の安全経路で>` |
| Redirect URI | `https://<MOODLE_WWWROOT>/auth/oidc/` |

> シークレットは Azure Key Vault や Secrets Manager 経由での受け渡しを推奨。メール / Slack 平文での共有は避けてください。

## 7. 想定される失敗とトラブルシュート

| 症状 | 原因 | 対応 |
|---|---|---|
| `AADSTS7000215: Invalid client secret provided` | Secret ID をコピーした | 「Value」 列を再取得 |
| `AADSTS50011: redirect URI mismatch` | Redirect URI 未登録 / typo | §3 の URL を一致させる |
| `AADSTS65001: The user has not consented` | Application permission の admin consent 未承認 | §4 の 「Grant admin consent」 を実行 |
| `AADSTS90002: Tenant <X> not found` | Tenant ID が誤り | テナント概要から再確認 |

なお `mod_cloudvideo` プラグインの **M365 接続診断画面** (`/mod/cloudvideo/diagnose_m365.php`) でも上記のエラーを Microsoft が返したまま表示するため、`auth_oidc` 設定前の事前確認に利用できます。
