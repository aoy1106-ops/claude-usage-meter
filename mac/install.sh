#!/bin/bash
# Claude Code 使用量メーター：Mac に入れる（何度動かしても同じ状態になる）
#   bash install.sh         … 入れる
#   bash install.sh login   … gh（GitHub CLI）で GitHub にログインする（コードと URL を出して待つ）
# 前提：Claude Code に Pro/Max でログイン済み
set -u
BASE="${UM_BASE:-https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main}"
DIR="${UM_DIR:-$HOME/.claude-usage-meter}"
LABEL="${UM_LABEL:-io.github.claude-usage-meter}"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

[ "$(uname)" = "Darwin" ] || { echo "NG: Mac ではありません"; exit 1; }
mkdir -p "$DIR" "$HOME/Library/LaunchAgents"

GH=""
for p in /opt/homebrew/bin/gh /usr/local/bin/gh "$DIR/bin/gh"; do [ -x "$p" ] && { GH="$p"; break; }; done
if [ -z "$GH" ]; then
  # gh が無ければ GitHub の公式の配布物を $DIR/bin/gh に置く（管理者の許可は要らない）
  echo "gh（GitHub CLI）を $DIR/bin に入れます"
  A=$([ "$(uname -m)" = "arm64" ] && echo arm64 || echo amd64)
  URL=$(curl -fsSL --retry 3 https://api.github.com/repos/cli/cli/releases/latest | grep -o "https://[^\"]*_macOS_$A\.zip" | head -1)
  T=$(mktemp -d)
  if [ -n "$URL" ] && curl -fsSL --retry 3 "$URL" -o "$T/gh.zip" && ditto -x -k "$T/gh.zip" "$T/x"; then
    mkdir -p "$DIR/bin" && cp "$T"/x/*/bin/gh "$DIR/bin/gh" && chmod +x "$DIR/bin/gh" && GH="$DIR/bin/gh"
  fi
  rm -rf "$T"
  [ -n "$GH" ] || { echo "NG_GH_MISSING: gh（GitHub CLI）を入れられませんでした"; exit 3; }
fi

if [ "${1:-}" = "login" ]; then
  "$GH" auth status >/dev/null 2>&1 && { echo "OK_GH_LOGIN: すでにログイン済み"; exit 0; }
  "$GH" auth login --web --hostname github.com --git-protocol https < /dev/null
  "$GH" auth status >/dev/null 2>&1 && { echo "OK_GH_LOGIN"; exit 0; }
  echo "NG_GH_LOGIN: ログインできませんでした"; exit 4
fi

if ! /usr/bin/security find-generic-password -s "Claude Code-credentials" >/dev/null 2>&1; then
  echo "NG_CLAUDE_LOGIN: Claude Code のログイン情報（Pro / Max）が見つかりません"
  exit 2
fi
"$GH" auth status >/dev/null 2>&1 || { echo "NG_GH_LOGIN: gh が GitHub にログインしていません"; exit 4; }

if [ -n "${UM_SRC:-}" ]; then
  cp "$UM_SRC/mac/usagemeter.js" "$DIR/usagemeter.js"
else
  curl -fsSL --retry 3 "$BASE/mac/usagemeter.js" -o "$DIR/usagemeter.js.new" || { echo "NG: usagemeter.js を取れませんでした"; exit 5; }
  mv "$DIR/usagemeter.js.new" "$DIR/usagemeter.js"
fi

# 1回目はここで動かす（キーチェーンの確認が出たら「常に許可」）
FIRST=$(/usr/bin/osascript -l JavaScript "$DIR/usagemeter.js" "$DIR" 2>&1)
echo "1回目: $FIRST"
tail -1 "$DIR/meter.log" 2>/dev/null
case "$FIRST" in
  ok*) ;;
  *keychain_read_failed*) echo "NG_KEYCHAIN: キーチェーンの確認で許可されませんでした"; exit 8 ;;
  *401*) echo "NG_TOKEN_EXPIRED: Claude Code の鍵が期限切れです"; exit 9 ;;
  *) echo "NG_FIRST_RUN: $FIRST"; exit 10 ;;
esac
[ -f "$DIR/page-url.txt" ] || { echo "NG_NO_GIST: gist を作れませんでした（$DIR/meter.log の最後の行）"; exit 7; }

cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/osascript</string>
    <string>-l</string><string>JavaScript</string>
    <string>$DIR/usagemeter.js</string>
    <string>$DIR</string>
  </array>
  <key>StartInterval</key><integer>300</integer>
  <key>RunAtLoad</key><false/>
  <key>StandardOutPath</key><string>$DIR/launchd.out.log</string>
  <key>StandardErrorPath</key><string>$DIR/launchd.err.log</string>
</dict>
</plist>
PL

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null && sleep 1
launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || { sleep 2; launchctl bootstrap "gui/$(id -u)" "$PLIST"; } \
  || { echo "NG: 5分おきの登録に失敗しました"; exit 6; }

echo "OK: 5分おきに更新します。スマホで開く URL:"
cat "$DIR/page-url.txt"
