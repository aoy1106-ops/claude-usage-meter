# Claude Code 使用量メーター

Claude Code の使用量（5時間枠・週の枠）とリセットの時刻を、スマホのホーム画面から見るための仕組みです。Mac と Windows に対応しています。

## 入れ方
Claude Code に、次の1行を貼ってください。

```
https://github.com/aoy1106-ops/claude-usage-meter の SETUP.md を読んで、使用量メーターをこのパソコンに入れて
```

あなたがやることは、GitHub でのログインと許可、そして最後に出る URL をスマホで開いてホーム画面に追加することだけです。

- 必要な物：Claude Code（Pro か Max でログイン）、GitHub のアカウント（無料）
- 数字は、あなたの GitHub の secret gist（URL を知る人だけが見られる場所）に5分おきに置かれます。置くのは％とリセット時刻だけで、ログインの鍵やメールは置きません
- 外すとき：Claude Code に「使用量メーターを外して」と言うだけです
- 対応：Mac・Windows（Claude Code を WSL の中で使っている場合は対象外）

## 中身
- `index.html` ほか：スマホで開くページ（`#` の後ろの gist ID の数字を読んで表示するだけ）
- `mac/`：Mac の取得係（osascript の JavaScript・launchd で5分おき）と、入れる・外すスクリプト
- `windows/`：Windows の取得係（PowerShell・タスク スケジューラで5分おき）と、入れる・外すスクリプト
- `SETUP.md`：Claude Code が読んで実行する手順書
