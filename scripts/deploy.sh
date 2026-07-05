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

# iPhone の現在画面を PNG で吸い出す(deploy 後の目視検証用)。失敗しても deploy は止めない。
capture_screenshot() {
  if ! command -v idevicescreenshot >/dev/null 2>&1; then
    echo "スクショ省略: idevicescreenshot 未導入。'brew install --HEAD libimobiledevice'(iOS17+ は --HEAD 必須)" >&2
    return 0
  fi
  # idevicescreenshot が使う UDID は devicectl の DEVICE_ID とは別体系。config の DEVICE_UDID 優先、なければ接続1台を自動採用
  local udid="${DEVICE_UDID:-}"
  if [[ -z "$udid" ]]; then
    local ids n
    ids="$(idevice_id -l 2>/dev/null || true)"
    n="$(printf '%s' "$ids" | grep -c . || true)"
    if [[ "$n" == "1" ]]; then
      udid="$(printf '%s\n' "$ids" | head -1)"
    elif [[ "$n" == "0" ]]; then
      echo "スクショ省略: libimobiledevice が iPhone を認識せず。USB 接続(iOS17+ は要ペアリング)を確認。config.env の DEVICE_UDID 指定も可" >&2
      return 0
    else
      echo "スクショ省略: 複数デバイス検出。config.env の DEVICE_UDID で1台を指定してください" >&2
      return 0
    fi
  fi
  local delay="${SHOT_DELAY:-4}"
  sleep "$delay"   # 起動アニメ/初期描画が落ち着くまで待つ
  local dir ts out
  dir="$APP_DIR/shots"
  mkdir -p "$dir"
  ts="$(date +%Y%m%d-%H%M%S)"
  out="$dir/$ts.png"
  echo "==> スクショ取得 (UDID: $udid, ${delay}s 後)"
  # iOS 17+ は screenshotr サービスが廃止されたため pymobiledevice3 の userspace トンネル
  # (root 不要・その場で確立)で撮る。未導入なら旧方式 idevicescreenshot(iOS 16 以前用)に退避
  local ok=0
  if command -v pymobiledevice3 >/dev/null 2>&1 || command -v "$HOME/.local/bin/pymobiledevice3" >/dev/null 2>&1; then
    PATH="$HOME/.local/bin:$PATH" pymobiledevice3 developer dvt screenshot "$out" --userspace >/dev/null 2>&1 && ok=1
  fi
  if [[ "$ok" != "1" ]]; then
    idevicescreenshot -u "$udid" "$out" >/dev/null 2>&1 && ok=1
  fi
  if [[ "$ok" == "1" ]]; then
    cp -f "$out" "$dir/latest.png"
    echo "スクショ保存: $out (最新: $dir/latest.png)"
  else
    echo "注意: スクショ取得に失敗。以下のいずれか:" >&2
    echo "  - iPhone がロック/スリープ中(→ 起こして画面ロック解除して再実行。ロック中はロック画面しか撮れない)" >&2
    echo "  - iOS17+ で pymobiledevice3 未導入(→ 'brew install pipx && pipx install pymobiledevice3')" >&2
  fi
}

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
# tunnelState は接続直後 "disconnected" のままのことがある(遅延確立)。
# bootState == "booted" が返っていれば実際には到達可能なので両方を見る
connected = [d for d in devices
             if d.get("connectionProperties", {}).get("tunnelState") == "connected"
             or d.get("deviceProperties", {}).get("bootState") == "booted"]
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

# deploy 後の目視検証: iPhone の現在画面を PNG で Mac に吸い出す(libimobiledevice)。
# 起動直後にクラッシュしてホーム画面に戻っていないか等を画像で確認できる。
# SCREENSHOT=0 で無効化。iPhone がスリープ/ロック中はロック画面しか撮れない点に注意。
if [[ "${SCREENSHOT:-1}" != "0" ]]; then
  capture_screenshot
fi

echo "完了: $APP_NAME ($BUNDLE_ID)"
