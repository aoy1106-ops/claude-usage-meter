#!/bin/bash
# Claude Code 使用量メーター：Mac から外す
#   bash uninstall.sh              … 外す（gist は残す）
#   bash uninstall.sh delete-gist  … gist も消してから外す
DIR="${UM_DIR:-$HOME/.claude-usage-meter}"
LABEL="${UM_LABEL:-io.github.claude-usage-meter}"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
ID=$(sed -n 's/.*"gist_id": *"\([0-9a-f]*\)".*/\1/p' "$DIR/config.json" 2>/dev/null)
if [ "${1:-}" = "delete-gist" ] && [ -n "$ID" ]; then
  GH=""
  for p in /opt/homebrew/bin/gh /usr/local/bin/gh "$DIR/bin/gh"; do [ -x "$p" ] && { GH="$p"; break; }; done
  if [ -n "$GH" ] && "$GH" gist delete "$ID" --yes >/dev/null 2>&1; then echo "gist を消しました"; ID=""
  else echo "gist を消せませんでした（github.com の自分の gist から消せます）"; fi
fi
rm -rf "$DIR"
[ -n "$ID" ] && echo "gist は残っています: https://gist.github.com/$ID"
echo "OK: 外しました"
