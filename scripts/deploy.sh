#!/usr/bin/env bash
# 生成 → ビルド → 実機インストール: ./scripts/deploy.sh apps/snake
# 週1の再署名(署名切れ対応)もこのコマンドをそのまま叩けばよい
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/${1:?usage: deploy.sh <app-dir> (例: apps/snake)}"

[[ -f "$APP_DIR/project.yml" ]] || { echo "エラー: $APP_DIR/project.yml がありません" >&2; exit 1; }

if [[ -f "$ROOT/config.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT/config.env"
fi
: "${DEVELOPMENT_TEAM:?config.env に DEVELOPMENT_TEAM を設定してください(README 参照)}"

APP_NAME="$(sed -n 's/^name: *//p' "$APP_DIR/project.yml" | head -1)"
BUNDLE_ID="$(sed -n 's/.*PRODUCT_BUNDLE_IDENTIFIER: *//p' "$APP_DIR/project.yml" | head -1)"

echo "==> XcodeGen: プロジェクト生成 ($APP_NAME)"
(cd "$APP_DIR" && xcodegen generate --quiet)

echo "==> xcodebuild: 実機向けビルド"
xcodebuild \
  -project "$APP_DIR/$APP_NAME.xcodeproj" \
  -scheme "$APP_NAME" \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$APP_DIR/build" \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  build

APP_PATH="$APP_DIR/build/Build/Products/Debug-iphoneos/$APP_NAME.app"
[[ -d "$APP_PATH" ]] || { echo "エラー: ビルド成果物が見つかりません: $APP_PATH" >&2; exit 1; }

# デバイス特定: config.env の DEVICE_ID 優先、なければ接続中の1台を自動検出
if [[ -z "${DEVICE_ID:-}" ]]; then
  JSON="$(mktemp)"
  xcrun devicectl list devices --json-output "$JSON" >/dev/null
  DEVICE_ID="$(python3 - "$JSON" <<'EOF'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
connected = [d for d in devices
             if d.get("connectionProperties", {}).get("tunnelState") == "connected"]
if not connected:
    sys.exit("エラー: 接続中のデバイスがありません。USB 接続 or 同一 Wi-Fi ペアリングを確認してください")
if len(connected) > 1:
    names = ", ".join(d["deviceProperties"]["name"] for d in connected)
    sys.exit(f"エラー: 複数デバイスが接続中({names})。config.env の DEVICE_ID で指定してください")
print(connected[0]["identifier"])
EOF
)"
fi

echo "==> devicectl: インストール (device: $DEVICE_ID)"
xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH"

echo "==> 起動"
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID" || {
  echo "注意: 起動に失敗。初回は iPhone 側で 設定 → 一般 → VPN とデバイス管理 からデベロッパを信頼してください"
}

echo "完了: $APP_NAME ($BUNDLE_ID)"
