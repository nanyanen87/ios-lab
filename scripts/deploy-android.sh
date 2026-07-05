#!/usr/bin/env bash
# Flutter アプリを Android 実機にビルド&インストール: ./scripts/deploy-android.sh ~/path/to/flutter-app [--dart-define KEY=VALUE ...]
# deploy-flutter.sh(iOS向け)の Android 版。署名の失効が無い分、流れは単純(build apk → adb install → 起動 → スクショ)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# adb は Homebrew の android-platform-tools か Android SDK 同梱のどちらかにある。両方 PATH に足しておく
export PATH="$HOME/Library/Android/sdk/platform-tools:/opt/homebrew/bin:$PATH"

FLUTTER_DIR_ARG="${1:?usage: deploy-android.sh <flutter-project-dir> [--dart-define KEY=VALUE ...]}"
shift

# --dart-define KEY=VALUE を必要な数だけ受け取り、そのまま flutter build に渡す
DART_DEFINES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dart-define)
      [[ $# -ge 2 ]] || { echo "エラー: --dart-define には KEY=VALUE を指定してください" >&2; exit 1; }
      DART_DEFINES+=("--dart-define" "$2")
      shift 2
      ;;
    *)
      echo "エラー: 不明な引数: $1" >&2
      exit 1
      ;;
  esac
done

APP_DIR="$(cd "$FLUTTER_DIR_ARG" 2>/dev/null && pwd)" || { echo "エラー: ディレクトリが見つかりません: $FLUTTER_DIR_ARG" >&2; exit 1; }
[[ -f "$APP_DIR/pubspec.yaml" ]] || { echo "エラー: $APP_DIR/pubspec.yaml がありません(Flutter プロジェクトではありません)" >&2; exit 1; }

if [[ -f "$ROOT/config.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT/config.env"
fi
# Android は必須の config 値なし。複数端末接続時のみ ANDROID_SERIAL を使う。
# adb は環境変数 ANDROID_SERIAL を自動で見て対象を絞り込むので、export するだけで良い(-s の受け渡し不要)
if [[ -n "${ANDROID_SERIAL:-}" ]]; then
  export ANDROID_SERIAL
fi

if ! command -v adb >/dev/null 2>&1; then
  echo "エラー: adb コマンドが見つかりません。'brew install --cask android-platform-tools' か Android Studio 同梱の platform-tools を導入してください" >&2
  exit 1
fi

# 実機の現在画面を PNG で吸い出す(deploy 後の目視検証用)。失敗しても deploy は止めない。
# iOS 版と違いロック中でも撮れる(adb screencap はフレームバッファを直接読むため)。
capture_screenshot() {
  local delay="${SHOT_DELAY:-4}"
  sleep "$delay"   # 起動アニメ/初期描画が落ち着くまで待つ
  local dir ts out tmp
  dir="$APP_DIR/shots"
  mkdir -p "$dir"
  ts="$(date +%Y%m%d-%H%M%S)"
  out="$dir/${ts}-android.png"
  # いったん一時ファイルに書き、成功時のみ shots/ へ移動する
  # (リダイレクトが先に空ファイルを作るため、失敗時に壊れた png を shots/ に残さない)
  tmp="$(mktemp)"
  echo "==> スクショ取得 (${delay}s 後)"
  if adb exec-out screencap -p > "$tmp" 2>/dev/null && [[ -s "$tmp" ]]; then
    mv -f "$tmp" "$out"
    cp -f "$out" "$dir/latest-android.png"
    echo "スクショ保存: $out (最新: $dir/latest-android.png)"
  else
    echo "注意: スクショ取得に失敗しました(adb exec-out screencap)。端末の接続状態を確認してください" >&2
  fi
}

echo "==> flutter pub get"
(cd "$APP_DIR" && flutter pub get)

# arm64 限定でビルド: 実機向けであれば android-arm64 で十分な上、
# flutter_rust_bridge 等の Rust クロスコンパイルを1 ABI に絞れてビルドが速くなる
echo "==> flutter build apk --release --target-platform android-arm64"
(cd "$APP_DIR" && flutter build apk --release --target-platform android-arm64 "${DART_DEFINES[@]+"${DART_DEFINES[@]}"}")

APK_PATH="$APP_DIR/build/app/outputs/flutter-apk/app-release.apk"
[[ -f "$APK_PATH" ]] || { echo "エラー: ビルド成果物が見つかりません: $APK_PATH" >&2; exit 1; }

# デバイス特定: config.env の ANDROID_SERIAL 優先(export 済みなので以降の adb はそのまま対象を絞れる)。
# 未指定なら adb devices で "device" 状態の端末数を見て、0台/複数台をエラーにする
if [[ -z "${ANDROID_SERIAL:-}" ]]; then
  DEVICE_LINES="$(adb devices | tail -n +2 | grep -v '^[[:space:]]*$' || true)"
  DEVICE_COUNT="$(printf '%s\n' "$DEVICE_LINES" | awk '$2=="device"{c++} END{print c+0}')"
  if [[ "$DEVICE_COUNT" == "0" ]]; then
    echo "エラー: 接続中の実機がありません。USB接続し、端末側で開発者向けオプション → USBデバッグ を ON にしてください" >&2
    exit 1
  elif [[ "$DEVICE_COUNT" -gt 1 ]]; then
    echo "エラー: 複数デバイスが接続中です。config.env の ANDROID_SERIAL で1台を指定してください('adb devices' で確認)" >&2
    printf '%s\n' "$DEVICE_LINES" >&2
    exit 1
  fi
fi

echo "==> adb install (device: ${ANDROID_SERIAL:-自動検出の1台})"
adb install -r "$APK_PATH"

# applicationId は build.gradle(.kts) から読む。取れなければ警告して起動だけスキップ(install は成功扱い)
GRADLE_FILE=""
if [[ -f "$APP_DIR/android/app/build.gradle.kts" ]]; then
  GRADLE_FILE="$APP_DIR/android/app/build.gradle.kts"
elif [[ -f "$APP_DIR/android/app/build.gradle" ]]; then
  GRADLE_FILE="$APP_DIR/android/app/build.gradle"
fi

APP_ID=""
if [[ -n "$GRADLE_FILE" ]]; then
  APP_ID="$(grep -E 'applicationId[[:space:]]*=?[[:space:]]*"' "$GRADLE_FILE" | head -1 | sed -E 's/.*applicationId[[:space:]]*=?[[:space:]]*"([^"]+)".*/\1/')"
fi

if [[ -z "$APP_ID" ]]; then
  echo "警告: applicationId を取得できませんでした($GRADLE_FILE)。起動をスキップします" >&2
else
  echo "==> 起動 ($APP_ID)"
  adb shell monkey -p "$APP_ID" -c android.intent.category.LAUNCHER 1 || echo "警告: 起動に失敗しました" >&2
fi

# deploy 後の目視検証: 実機の現在画面を PNG で吸い出す。SCREENSHOT=0 で無効化。
if [[ "${SCREENSHOT:-1}" != "0" ]]; then
  capture_screenshot
fi

echo "完了: ${APP_ID:-(applicationId 不明)}"
