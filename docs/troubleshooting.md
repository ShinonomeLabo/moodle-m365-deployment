# トラブルシューティング

## A. インストール時

| 症状 | 想定原因 | 対応 |
|---|---|---|
| `local_office365 の依存関係チェックに失敗` | `theme_boost_o365teams` 等のオプションプラグインが未配置 | `manifests/plugin_manifest.json` の依存をすべて配置するか、`local_office365` だけ除外 |
| `cannotdowngrade` | 既に新しいバージョンが DB に登録済み | ディスクのプラグインバージョンが DB 以上であることを確認。前回 `block_cloudvideo` の場合は同名 issue を参照 |
| `db/upgrade.php` で xmldb_table エラー | 過去の不完全な install 残骸 | 該当プラグイン関連テーブルを drop してから再 upgrade |
| ZIP 展開後にパーミッションエラー | `chown` 漏れ | `sudo chown -R www-data:www-data /var/www/html` |

## B. SSO / OAuth 関連

| エラーコード | 意味 | 対応 |
|---|---|---|
| `AADSTS7000215` | Invalid client secret | Entra ID の Secret **Value** ではなく Secret ID を貼り付けている可能性。再発行 |
| `AADSTS50011` | Redirect URI mismatch | `auth/oidc/` 末尾スラッシュの一致、HTTPS 正規 URL |
| `AADSTS65001` | Admin consent 未完了 | Entra ID app の API permissions で 「Grant admin consent」 |
| `AADSTS90002` | Tenant not found | Tenant ID typo |
| `AADSTS50034` | User account not found in tenant | ユーザがテナントの member でない (B2B Guest 設定要) |
| `AADSTS500011` | Resource principal disabled | 該当 API permission の有効化漏れ |

> `mod_cloudvideo` の M365 接続診断画面 (`/mod/cloudvideo/diagnose_m365.php`) で AADSTS コードがそのまま表示されるため、auth_oidc 設定前の事前確認に活用できます。

## C. Course Sync / User Sync

| 症状 | 対応 |
|---|---|
| Team が作成されない | (1) `Group.ReadWrite.All` Application permission の admin consent 確認 (2) スケジュール済みタスク `\local_o365\task\coursesync` の実行ログ確認 (3) 「Course Sync」設定で対象コースの選択を確認 |
| User Sync が走らない | (1) `User.Read.All` Application permission 確認 (2) cron が動いているか (3) `usersync` タスクの「次回実行」が遠い未来でないか |
| マッピングがズレる | `mdl_local_o365_objects` の `objectid` が変わっている可能性。User match field 設定を見直し |

## D. Calendar Sync

| 症状 | 対応 |
|---|---|
| Outlook に何も出ない | `calendarsyncout` タスクのログ確認、`Calendars.ReadWrite` の delegated permission 確認 |
| Outlook でイベント編集が反映されない | `calendarsyncin` タスクが実行されているか、双方向同期が有効か |
| 重複イベントが量産される | 同期トリガの重複設定。`mdl_local_o365_calsub` のサブスクリプション一覧を確認 |

## E. OneDrive / Repository

| 症状 | 対応 |
|---|---|
| Office 365 リポジトリが見えない | (1) サイト管理→リポジトリ管理で `Office 365` が enable か (2) ユーザが OIDC で認証されているか (`mdl_user.auth = 'oidc'`) |
| ファイル選択時に 401/403 | `Files.ReadWrite.All` delegated permission の admin consent 確認 |
| Personal OneDrive (個人) のみ表示される | `repository_office365` ではなく `repository_onedrive` が有効化されている。前者を有効に |

## F. パフォーマンス

| 症状 | 対応 |
|---|---|
| User Sync が時間内に終わらない | (1) `\local_o365\task\usersync` の `usersyncbatchsize` 調整 (2) Graph API throttling (`429`) 発生時は実行頻度を落とす |
| 大量コースで Course Sync が止まる | 「Course Sync trigger」 を `Per course` に切り替え、対象コースのみ |

## G. 切り戻し

`docs/install.md#ロールバック手順` 参照。

最低限のキャッシュクリア:
```bash
sudo -u www-data php /var/www/html/admin/cli/purge_caches.php
```

それでも復旧しない場合:
```bash
# プラグインを物理削除して upgrade を再実行 (DB のレコードは残るが install 待機状態に戻る)
sudo rm -rf /var/www/html/{auth/oidc,local/o365,local/office365,blocks/microsoft,repository/office365,theme/boost_o365teams}
sudo -u www-data php /var/www/html/admin/cli/upgrade.php --non-interactive
```
