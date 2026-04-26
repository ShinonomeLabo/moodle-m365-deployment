# 本番インストール手順

> **対象**: Moodle 4.5 系の本番/STG 環境への Microsoft 365 連携プラグインの導入。

## 0. 前提条件

| 項目 | 必須要件 |
|---|---|
| Moodle | 4.5.0 (`2024100700`) 以上 |
| PHP | 8.1 / 8.2 / 8.3 |
| DB | PostgreSQL 14 以上 / MariaDB 10.11 以上 |
| OS | Linux (Ubuntu 22.04 / 24.04 等) |
| Moodle 拡張 | `cron` を稼働させていること (Course Sync / Calendar Sync で必須) |
| Microsoft 365 | E3 / E5 / Education テナント、グローバル管理者権限 |
| ネットワーク | Moodle サーバから `https://login.microsoftonline.com` および `https://graph.microsoft.com` への HTTPS アウトバウンド許可 |

事前に `docs/entra-id-setup.md` の手順で Entra ID アプリ登録を完了させ、以下を入手しておきます:

- テナント ID (Directory ID)
- アプリ (クライアント) ID
- クライアントシークレット
- リダイレクト URI (`https://<MOODLE_WWWROOT>/auth/oidc/`)

## 1. メンテナンス開始

```bash
# 1.1 Moodle をメンテナンスモードへ
sudo -u www-data php /var/www/html/admin/cli/maintenance.php --enable

# 1.2 DB バックアップ (手順は環境に依存)
pg_dump -U moodle -d moodle | gzip > /backup/moodle-$(date +%F-%H%M).sql.gz

# 1.3 dirroot のスナップショット
sudo rsync -a /var/www/html/ /backup/dirroot-$(date +%F-%H%M)/
```

## 2. プラグインの配置

選択肢が 2 つあります。**どちらか一方**を実行します。

### 方法 A: bundle ZIP を展開（オフライン環境で推奨）

```bash
# 2A.1 ビルド済みアーティファクトを取得
curl -L -o /tmp/m365-bundle.zip \
  https://github.com/ShinonomeLabo/moodle-m365-deployment/releases/download/v1.0.0/m365-bundle-1.0.0.zip
curl -L -o /tmp/m365-bundle.zip.sha256 \
  https://github.com/ShinonomeLabo/moodle-m365-deployment/releases/download/v1.0.0/m365-bundle-1.0.0.zip.sha256

# 2A.2 整合性検証
( cd /tmp && shasum -a 256 -c m365-bundle.zip.sha256 )

# 2A.3 展開して dirroot に配置
mkdir -p /tmp/m365-extract
unzip /tmp/m365-bundle.zip -d /tmp/m365-extract
sudo rsync -a /tmp/m365-extract/m365-bundle-*/ /var/www/html/
sudo chown -R www-data:www-data /var/www/html
```

### 方法 B: install_plugins.sh で git clone（オンライン環境向け）

```bash
# 2B.1 deployment repo をサーバへ (or 既存 clone を pull)
git clone https://github.com/ShinonomeLabo/moodle-m365-deployment.git /opt/m365-deployment
cd /opt/m365-deployment

# 2B.2 idempotent インストール
sudo MOODLE_DIRROOT=/var/www/html ./scripts/install_plugins.sh
# → 各プラグインを git clone + admin/cli/upgrade.php まで自動
```

## 3. Moodle DB アップグレード（方法 A の場合のみ）

方法 B では `install_plugins.sh` が自動実行するため不要。

```bash
sudo -u www-data php /var/www/html/admin/cli/upgrade.php --non-interactive
```

期待ログ:
```
auth_oidc から install へアップグレード ... 成功
local_o365 から install へアップグレード ... 成功
...
```

## 4. インストール検証

```bash
sudo MOODLE_DIRROOT=/var/www/html ./scripts/verify_install.sh
```

すべて `OK` で終わることを確認します。

```
OK       auth_oidc              version=2024100730
OK       local_o365             version=2024100730
OK       block_microsoft        version=2024100720
OK       repository_office365   version=2024100730
OK       theme_boost_o365teams  version=2024100730
OK       local_office365        version=2024100730
```

## 5. 初期設定

`docs/configuration.md` に進み、以下の順で設定します:

1. `auth_oidc` の認証情報設定 (テナント ID / クライアント ID / シークレット)
2. `auth_oidc` を Moodle 認証プラグインとして有効化
3. `local_o365` の Connection 設定 → admin consent
4. User Sync ポリシーの選定
5. Course Sync / Calendar Sync の有効化
6. `repository_office365` の有効化

## 6. 疎通テスト

`docs/verification.md` を参照。最低限:

- 管理ユーザでの Microsoft アカウントによる SSO ログイン
- テストコースから Teams が自動作成されること
- 課題の締切が Outlook カレンダーに反映されること
- リソース追加で OneDrive Business / SharePoint がリポジトリ一覧に出ること

## 7. メンテナンス解除

```bash
sudo -u www-data php /var/www/html/admin/cli/maintenance.php --disable
```

---

## ロールバック手順

予期せぬ事象が出た場合:

```bash
# A. Moodle DB を復元
gunzip -c /backup/moodle-YYYY-MM-DD-HHMM.sql.gz | psql -U moodle moodle

# B. dirroot を復元
sudo rsync -a --delete /backup/dirroot-YYYY-MM-DD-HHMM/ /var/www/html/

# C. キャッシュ全削除
sudo -u www-data php /var/www/html/admin/cli/purge_caches.php
```

なお `local_o365` のインストールに成功した時点で `m_config_plugins` に
6 件のレコードが追加されるため、**部分的なインストール失敗から戻す
場合は DB 復元が最も確実**です。
