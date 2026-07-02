#!/usr/bin/env bash
# テンプレから新アプリを作る: ./scripts/new-app.sh <AppName>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAME="${1:?usage: new-app.sh <AppName> (例: Timer3)}"

if [[ ! "$NAME" =~ ^[A-Za-z][A-Za-z0-9]*$ ]]; then
  echo "エラー: アプリ名は英数字のみ(先頭は英字)にしてください: $NAME" >&2
  exit 1
fi

APP_ID="$(echo "$NAME" | tr '[:upper:]' '[:lower:]')"
DEST="$ROOT/apps/$APP_ID"

if [[ -e "$DEST" ]]; then
  echo "エラー: $DEST は既に存在します" >&2
  exit 1
fi

mkdir -p "$ROOT/apps"
cp -R "$ROOT/template" "$DEST"

# プレースホルダを置換(BSD sed)
find "$DEST" -type f \( -name '*.yml' -o -name '*.swift' \) -print0 |
  xargs -0 sed -i '' -e "s/__APP_NAME__/$NAME/g" -e "s/__APP_ID__/$APP_ID/g"

echo "作成しました: apps/$APP_ID"
echo "次: ./scripts/deploy.sh apps/$APP_ID"
