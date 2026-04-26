# インストール後の疎通検証手順

`docs/install.md` および `docs/configuration.md` 完了後に実行する検収用チェックリスト。

## 1. プラグイン登録の確認

```bash
sudo MOODLE_DIRROOT=/var/www/html ./scripts/verify_install.sh
```

期待結果: 6 件すべて `OK`。

## 2. SSO ログイン

| # | 操作 | 期待結果 |
|---|---|---|
| 2.1 | `https://<MOODLE>/login/index.php` を開く | OpenID Connect ボタンが表示される |
| 2.2 | OIDC ボタンをクリック | Microsoft サインイン画面へリダイレクト |
| 2.3 | テスト用 M365 ユーザでサインイン | Moodle ダッシュボードへ戻り、ログイン状態となる |
| 2.4 | プロファイル → 設定 → 認証 | `OpenID Connect` が連携済みと表示される |
| 2.5 | mdl_user テーブルで該当ユーザの `auth` カラム | `oidc` |

> 失敗時は サイト管理 → レポート → ログ → component=`auth_oidc` を確認。

## 3. User Sync (M365 → Moodle)

```bash
# 手動トリガ
sudo -u www-data php /var/www/html/admin/cli/scheduled_task.php --execute='\local_o365\task\usersync'
```

| 確認項目 | 期待結果 |
|---|---|
| `mdl_local_o365_objects` レコード数 | テナント内 M365 ユーザ数と一致 |
| `mdl_user.auth` の更新 | マッチしたユーザは `oidc` に変更 |
| ログ | エラー (`Graph API returned 401` 等) なし |

## 4. Course Sync (Moodle → Teams)

| # | 操作 | 期待結果 |
|---|---|---|
| 4.1 | 任意のコースを作成し受講者を 2〜3 名登録 | コース作成完了 |
| 4.2 | 手動トリガ: `php admin/cli/scheduled_task.php --execute='\local_o365\task\coursesync'` | 正常終了 |
| 4.3 | Microsoft Teams クライアントで該当コース名の Team 確認 | 自動作成された Team が見える |
| 4.4 | Team のメンバー欄 | 受講者が追加されている |
| 4.5 | `mdl_local_o365_objects` の `type='group'` レコード | 作成された Team の `objectid` が記録 |

## 5. Calendar Sync (Outlook 連動)

| # | 操作 | 期待結果 |
|---|---|---|
| 5.1 | コースに 「課題」 活動を追加し締切日時を 1 時間後に設定 | 活動作成 |
| 5.2 | 手動トリガ: `php admin/cli/scheduled_task.php --execute='\local_o365\task\calendarsyncout'` | 正常終了 |
| 5.3 | 受講者の Outlook カレンダーを確認 | 締切がイベントとして表示される |
| 5.4 | Outlook 側でイベントを編集（双方向設定の場合） | 次回 `calendarsyncin` で Moodle 側にも反映 |

## 6. OneDrive リポジトリ

| # | 操作 | 期待結果 |
|---|---|---|
| 6.1 | コース → 「リソース」 追加 → ファイル選択ダイアログ | 「Office 365」 リポジトリが選択肢に出る |
| 6.2 | 「Office 365」 を選択 | OneDrive Business / SharePoint のフォルダ一覧 |
| 6.3 | テストファイルを選び **「ファイルへのリンクを作成」** で添付 | リソースとして登録、開くと OneDrive 上の本体を表示 |
| 6.4 | 別ユーザでログインして同リソースを開く | 履修者権限で閲覧可 (Course Sync が共有権限を発行) |

## 7. クリーンナップ

検証用に作成したコース / 課題 / リソースを削除し、Course Sync で Team も削除されることを確認:

```bash
# 削除タスクが回ったあと
sudo -u www-data php /var/www/html/admin/cli/scheduled_task.php --execute='\local_o365\task\groupdelete'
```

Microsoft Teams から該当 Team が消えていれば OK。

## 8. 検証ログのアーカイブ

検収レポートに添付する場合:

```bash
# プラグインの Health check 結果
curl -s -u admin:passwd https://<MOODLE>/local/o365/healthcheck.php > healthcheck-$(date +%F).html

# 直近のスケジュール済みタスク履歴
sudo -u www-data php /var/www/html/admin/cli/scheduled_task.php --list \
  | grep -E 'local_o365|auth_oidc' > tasks-$(date +%F).txt
```
