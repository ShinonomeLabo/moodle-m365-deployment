# プラグイン設定手順

> インストール (`docs/install.md`) と Entra ID アプリ登録 (`docs/entra-id-setup.md`) 完了後に実施。

## 1. auth_oidc — OpenID Connect 認証

サイト管理 → プラグイン → 認証 → **OpenID Connect 設定**

| 項目 | 値 |
|---|---|
| Application ID | Entra ID アプリの Client ID |
| Application Key | Entra ID アプリの Client Secret (Value) |
| Authority (Endpoints) | `https://login.microsoftonline.com/<TENANT_ID>` |
| Resource | `https://graph.microsoft.com` |
| Auth flow | `Auth code with PKCE` (推奨) |
| Login flow | `Redirect to Microsoft` |
| Auto-append authentication mode | (任意) チェック有効 → `?authldap` 等のクエリ無しでも自動 OIDC へ |

「Test connection」 ボタンで疎通テスト。`AADSTS` エラーが出る場合は `docs/entra-id-setup.md#7` を確認。

サイト管理 → プラグイン → 認証 → **認証管理** で `OpenID Connect` を **有効化** し、優先順位を任意で調整。

## 2. local_o365 — Microsoft 365 連携の中核

サイト管理 → プラグイン → ローカルプラグイン → **Microsoft 365 Integration**

### 2.1 Connection (接続)

| 項目 | 値 |
|---|---|
| Application (client) ID | Entra ID アプリの Client ID |
| Application Key | Client Secret (auth_oidc と同じ) |
| Tenant | テナント ID または `<tenant>.onmicrosoft.com` ドメイン |
| OIDC URL | `https://login.microsoftonline.com/<TENANT_ID>` |
| Azure AD Endpoints | (auto) |

「Detect Setup」 ボタンで Graph 疎通確認。OK が出るまで先に進まないこと。

### 2.2 Sync settings

| 設定 | 推奨値 | 備考 |
|---|---|---|
| User Sync direction | `Both ways` または `Moodle to Entra` | 既存ユーザマッピング戦略次第 |
| User match field | `email` または `idnumber` | 重複検出を厳密に設定 |
| Course Sync | `On` | コース ↔ Team の自動作成 |
| Course Sync trigger | `Per course` (任意) | 全コース対象でなく選択コースのみにする場合 |
| Calendar Sync | `Both ways` | 締切等の双方向反映 |
| Notifications | `Send via Teams` (任意) | フォーラム通知を Teams へ |

### 2.3 Cron Tasks

サイト管理 → サーバ → **スケジュール済みタスク** で以下が有効になっていることを確認:

| タスク | 推奨頻度 |
|---|---|
| `\local_o365\task\usersync` | 1 時間ごと |
| `\local_o365\task\coursesync` | 1 時間ごと |
| `\local_o365\task\calendarsyncin` | 15 分ごと (双方向時) |
| `\local_o365\task\groupcreate` | 30 分ごと |

## 3. repository_office365 — OneDrive / SharePoint 参照

サイト管理 → プラグイン → リポジトリ → **リポジトリ管理** で `Office 365` を **有効化**。

サイト管理 → プラグイン → リポジトリ → **Office 365** で以下を確認:

| 項目 | 値 |
|---|---|
| Connection status | `Connected` |
| OneDrive for Business | enable |
| SharePoint sites | enable (必要なら) |

これで `mod_assign` のファイル選択ダイアログ等で OneDrive Business が選択肢に出ます。

## 4. block_microsoft — ダッシュボード補助 (任意)

サイト管理 → 外観 → デフォルトのダッシュボードページ → 編集モードで **Microsoft** ブロックを追加。

ユーザがダッシュボードから Outlook / OneDrive / Teams へ直接遷移できるリンク集を表示します。

## 5. theme_boost_o365teams — Teams 内表示用テーマ (任意)

Microsoft Teams から Moodle をタブとして開く運用がある場合に有効化:

サイト管理 → 外観 → テーマセレクタ → モバイル / デフォルト で `Boost O365 Teams` を選択。

通常運用では **Boost** のままで問題ありません。Teams タブ専用に切り替える運用ポリシーがあれば適用してください。

## 6. local_office365 — メタプラグイン (任意)

特定機能を持たず、上記すべてが正しく入っていることを保証する依存集約プラグインです。設定 UI は最小限。

サイト管理 → プラグイン → ローカルプラグイン → **Office 365** でステータスが `Healthy` であることを確認。

## 7. ログ確認の場所

問題発生時:

| 種類 | 場所 |
|---|---|
| OIDC ログイン失敗 | サイト管理 → レポート → ログ → 「auth_oidc」フィルタ |
| Course Sync エラー | サイト管理 → サーバ → スケジュール済みタスク → `coursesync` の最終実行ログ |
| Graph API 呼び出し履歴 | サイト管理 → プラグイン → ローカルプラグイン → Microsoft 365 → **Health check** |

## 8. 設定値のバックアップ

`local_o365` の設定はサイトの configuration table に保存されます。バックアップ取得例:

```sql
COPY (
  SELECT plugin, name, value FROM mdl_config_plugins
   WHERE plugin IN ('auth_oidc','local_o365','block_microsoft',
                    'repository_office365','theme_boost_o365teams',
                    'local_office365')
) TO '/tmp/m365-config-backup.csv' WITH CSV HEADER;
```

機密値 (Client Secret 等) が含まれるため、出力先のアクセス権に注意してください。
