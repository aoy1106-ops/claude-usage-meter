# 使用量メーターの入れ方（Claude Code が読んで実行する手順書）

> ユーザーが Claude Code に「https://github.com/aoy1106-ops/claude-usage-meter の SETUP.md を読んで、使用量メーターを入れて」と頼んだときに、Claude Code が上から順に実行するための手順書です。ユーザーとは、ユーザーの言葉で、専門用語を避けて短く話してください。

## これは何か
Claude Code の使用量（**5時間枠**と**週の枠**の％、それぞれのリセット時刻）を、スマホのホーム画面から1秒で見られるようにします。

- パソコン（Mac / Windows）が5分おきに、Claude Code の `/usage` と同じ所から数字を読みます。
- 数字は、ユーザー自身の GitHub の **secret gist**（URL を知る人だけが見られる場所）に置きます。置くのは「％・リセット時刻・更新時刻」だけです。ログインの鍵・メール・トークン数・費用は置きません。
- スマホでは共通のページ `https://aoy1106-ops.github.io/claude-usage-meter/#<gist ID>` を開きます。ページは gist を読むだけです。
- ログインの鍵はパソコンの外に出さず、ファイルにもログにも書きません。

## 決まり
- 書いてあるコマンドをそのまま使ってください。別の仕組みに変えないでください。
- 失敗したら「困ったとき」の表を見ます。同じ所で3回だめなら止まって、ユーザーに状況を伝えてください。
- ユーザーがやるのは **①最初の OK ②GitHub でコードを入れて許可 ③（Mac）キーチェーンの確認が出たら「常に許可」 ④スマホで開いてホーム画面に追加** だけです。ほかは Claude Code が進めます。

## 0. 最初に一言で伝えて OK をもらう
次の3つを短く伝え、OK をもらってから進みます。
- 5分おきに使用量を読む小さな仕組みを、このパソコンの `~/.claude-usage-meter` に入れる（外すのも1回の指示でできる）
- 数字はあなたの GitHub の非公開の gist に置く（GitHub アカウントが要る。無ければ github.com で無料で作れる）
- Claude Code に Pro か Max でログインしている必要がある（API キーで使っている場合は枠が無いので使えない）

## 1. 入れる（Bash で動かす。Windows でも Git Bash で同じ）
`uname` を見て、Mac（`Darwin`）か Windows（`MINGW…`・`MSYS…`・`CYGWIN…`）かを見分けます。どちらでもなければ「Mac と Windows だけに対応しています」と伝えて終わります。

**Mac**
```bash
mkdir -p ~/.claude-usage-meter && cd ~/.claude-usage-meter && \
curl -fsSL --retry 3 https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main/mac/install.sh -o install.sh && \
bash install.sh
```

**Windows**
```bash
mkdir -p ~/.claude-usage-meter && cd ~/.claude-usage-meter && \
curl -fsSL --retry 3 https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main/windows/install.ps1 -o install.ps1 && \
powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1
```

- Bash ツールの時間制限は **10分**（600000ms）にして動かします（キーチェーンの確認を待つことがあるため）。
- スクリプトは、gh（GitHub CLI）が無ければ `~/.claude-usage-meter/bin` に自分で入れます（管理者の許可は要りません）。
- Mac では途中で「security がキーチェーンの "Claude Code-credentials" を使おうとしています」と出ることがあります。動かす前にユーザーに「確認が出たら **常に許可** を押してください（Mac のログインパスワードを聞かれます）」と伝えておきます。

**最後の行**を見て進みます。
- `OK:` と URL → 「3. 仕上げ」へ
- `NG_GH_LOGIN` → 「2. GitHub にログイン」→ 終わったら、1 の最後のコマンド（`bash install.sh`／`powershell.exe … -File install.ps1`）をもう一度
- それ以外の `NG_…` → 「困ったとき」へ

## 2. GitHub にログイン（ユーザーの操作が要る所）
`~/.claude-usage-meter` で、次を**バックグラウンドで**動かします。入力は待たず、コードと URL を出してログインを待ちます。
- Mac：`bash install.sh login`
- Windows：`powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Login`

数秒後に出力を読み、**8桁のコード**（例 `1234-ABCD`）をユーザーに見せます。ブラウザを開きます（Mac `open https://github.com/login/device`／Windows `cmd //c start https://github.com/login/device`）。そして「このコードを入れて、Continue → Authorize（許可）を押してください。GitHub のアカウントが無ければ、その画面で作れます」と頼みます。
コマンドが `OK_GH_LOGIN` で終わったら、1 の最後のコマンドをもう一度動かします。

## 3. 仕上げ
1. 出た URL をユーザーに見せて、**スマホで開いてもらいます**（自分宛てのメール・AirDrop など）。
2. ホーム画面への追加の仕方を伝えます。
   - iPhone：Safari で開く → 共有ボタン → 「ホーム画面に追加」
   - Android：Chrome で開く → ︙ → 「ホーム画面に追加」
3. 伝えておくこと
   - パソコンが起きている間、5分おきに更新します。寝ている間は止まり、ページに「パソコンが止まっているかも」と出ます。
   - URL は人に教えないでください（知っている人には％が見えます）。
   - 外したくなったら、Claude Code に「使用量メーターを外して」と言うだけで外せます（下の「外し方」）。

## 外し方（ユーザーが頼んだとき）
先に「GitHub に置いた数字（gist）も消しますか？」と聞きます。消すなら、下のコマンドの最後に Mac は ` delete-gist`、Windows は ` -DeleteGist` を付けます。
**Mac**
```bash
curl -fsSL https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main/mac/uninstall.sh -o /tmp/um-uninstall.sh && bash /tmp/um-uninstall.sh
```
**Windows**
```bash
curl -fsSL https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main/windows/uninstall.ps1 -o "$TEMP/um-uninstall.ps1" && powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$TEMP/um-uninstall.ps1"
```

## 困ったとき
| 出た物 | すること |
|---|---|
| `NG_CLAUDE_LOGIN` | ユーザーに「Claude Code を Pro か Max のアカウントでログインして使っていますか？（API キーで使っていますか？）」と聞く。**API キーで使っている・Pro / Max ではない** → 「使用量の枠が無いので、このメーターは使えません」と伝えて**終わる**（何も入れていない。`~/.claude-usage-meter` は消してよい）。**Pro / Max のはず** → `/login` でログインし直してもらい、1 をもう一度（2回目も同じなら終わる） |
| `NG_GH_MISSING` | ネットにつながっているか確かめて 1 をもう一度。だめなら Mac は `brew install gh`、Windows は `winget install --id GitHub.cli -e` を入れてから 1 をもう一度 |
| `NG_NO_GIST` | `~/.claude-usage-meter/meter.log` の最後の行を見る。`gist_failed` なら gist を作る許可が足りない見込み。gh（`~/.claude-usage-meter/bin/gh`、無ければ `gh`）で `auth refresh -h github.com -s gist` をバックグラウンドで動かし、2 と同じくコードで許可 → 1 をもう一度 |
| `NG_KEYCHAIN`（Mac） | キーチェーンの確認で「拒否」を押したか、時間切れ。「今度は **常に許可** を押してください」と伝えて 1 をもう一度 |
| `NG_TOKEN_EXPIRED` | Claude Code の鍵が期限切れ。この会話で1回やりとりすると新しくなることが多いので、1 をもう一度。だめなら `/login` し直してから |
| `NG_FIRST_RUN` | 後ろに出た理由を伝える。`network` ならネットを確かめて 1 をもう一度。それ以外は止まって伝える |
| ページに「gist が見つかりません」 | URL の `#` の後ろが `~/.claude-usage-meter/config.json` の gist_id と同じか確かめる |
