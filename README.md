# ios-lab

Apple Developer Program(有料)なしで、Mac mini から身内の iPhone に自作アプリを入れるための環境。
無料 Apple ID の personal team 署名を使う。

## 構成

```
ios-lab/
├── template/          # 新アプリの雛形(XcodeGen)
├── apps/
│   └── snake/         # サンプルゲーム(Snake)
├── scripts/
│   ├── new-app.sh         # テンプレから新アプリを作る
│   ├── deploy.sh          # 生成 → ビルド → 実機インストール を1発で(ネイティブ iOS)
│   ├── deploy-flutter.sh  # 既存 Flutter プロジェクトを iOS 実機へ
│   └── deploy-android.sh  # 同じ Flutter プロジェクトを Android 実機へ
├── config.env.example # → config.env にコピーして自分の値を入れる
└── README.md
```

`.xcodeproj` は XcodeGen の生成物なのでコミットしない。真実は `project.yml` にある。

## 無料アカウントの制約(重要)

| 項目 | 制約 |
|---|---|
| 署名の有効期限 | **7日**。切れたら `deploy.sh` で再インストール(データは消えない) |
| 同時インストール数 | 自作アプリ **3つ**まで/端末 |
| App ID 登録 | **10個/週** |
| 使えない機能 | Push 通知・iCloud・App Groups など有料専用 capability |
| 配布方法 | Mac に USB / 同一 Wi-Fi で繋がる端末のみ(TestFlight 不可) |

## 初回セットアップ

### 手動でやること(GUI・対話認証が必須・1回だけ)

1. **Xcode CLI ツールを導入**(App Store 版より複数バージョン管理がしやすい)
   ```sh
   brew install xcodes aria2   # aria2 は高速DL用(あると3〜5倍速い)
   mise plugin install xcode https://github.com/qasim/mise-xcode   # バージョン切り替え用
   ```
2. **Xcode をインストール**。必ず**普通のTerminal.app**で実行すること(Apple IDの2FA認証は対話的TTYが必須で、Claude Codeの`!`実行や自動化経由だと `Missing username or a password` で失敗する)
   ```sh
   xcodes install --latest
   ```
   有料の Developer Program 登録は不要。普段使っているApple ID(パスワード・2FAコード)でサインインすればよい
3. インストール後の初期設定
   ```sh
   sudo xcode-select -s /Applications/Xcode-<version>.app
   sudo xcodebuild -license accept
   xcodebuild -downloadPlatform iOS   # Xcode本体とは別にiOSプラットフォーム一式の追加DLが必要(数GB)
   mise use -g xcode@latest
   ```
4. **Xcode に Apple ID を追加**: Xcode → Settings → **Apple Accounts**(旧 Accounts。Appleの呼称変更で名前が変わった)→ `+`。追加すると "Personal Team" ができる
   - developer.apple.com 経由でサインインしようとすると **$99/年 の Apple Developer Program 登録画面**に誘導されることがあるが、そこで**購入を確定しないこと**。無料の同意はXcode内(Apple Accountsに追加する際のダイアログ)で完結することが多い
   - 同意ダイアログが出ない/Personal Teamが作られない場合: 一度 Sign Out → Xcode再起動 → 同じApple IDで再サインイン、で出ることがある
5. **Team ID を確認**: `security find-identity -v -p codesigning` は証明書がローカルに正しく降ってこず `0 valid identities found` になることがあり不安定。確実なのは対象appの `.xcodeproj` を開き、Signing & Capabilities でTeamを一度選択してから
   ```sh
   xcodebuild -showBuildSettings -project <App>.xcodeproj -scheme <App> | grep DEVELOPMENT_TEAM
   ```
   で直接読む方法
6. **iPhone 側**: 設定 → プライバシーとセキュリティ → **デベロッパモード** を ON(再起動あり)。初回は USB 接続して「このコンピュータを信頼」
7. 初回インストール後、アプリ起動時に「信頼されていないデベロッパ」と出たら: 設定 → 一般 → VPN とデバイス管理 → 自分の Apple ID を信頼

### このリポジトリ側

```sh
brew install xcodegen
cp config.env.example config.env   # DEVELOPMENT_TEAM を記入
```

## 日常の使い方

```sh
# 実機にビルド & インストール(週1の再署名もこれと同じ)
./scripts/deploy.sh apps/snake

# 新しいアプリを作る
./scripts/new-app.sh Timer3   # → apps/timer3/ ができる
./scripts/deploy.sh apps/timer3
```

デバイスは接続中のものを自動検出する。複数台あるときは `config.env` の `DEVICE_ID` で固定する
(`xcrun devicectl list devices` で確認)。

### Flutter アプリの deploy

リポジトリ外にある Flutter プロジェクトも `deploy-flutter.sh` で同じ流れ(ビルド→実機インストール→スクショ)に乗せられる。

```sh
./scripts/deploy-flutter.sh ~/path/to/your-flutter-app --dart-define APP_ENV=prod
```

`pubspec.yaml` を起点にビルド〜インストールまでを一括で行う(`flutter pub get` → `flutter build ios --config-only` → `pod install` → `xcodebuild` → `devicectl install/launch`)。スクショの保存先は対象プロジェクト側の `shots/`。CocoaPods 未導入やビルド失敗時はエラーメッセージに従う。

**Release ビルド固定**: Flutter の debug ビルドは JIT が Flutter tooling 前提のため、devicectl やホーム画面からのスタンドアロン起動が **signal 11 で即クラッシュする**(iOS 14+ の仕様。「Launched application」と返るのにホーム画面のままになる)。このため deploy-flutter.sh は Release でビルドする。

### Flutter アプリの Android への deploy

同じ Flutter プロジェクトを Android 実機に入れたいときは `deploy-android.sh`。

```sh
./scripts/deploy-android.sh ~/path/to/your-flutter-app --dart-define APP_ENV=prod
```

`flutter pub get` → `flutter build apk --release --target-platform android-arm64` → `adb install` → `adb shell monkey` で起動 → スクショ、という流れ。

iOS 版との違い:

- **署名の失効が無い**: Flutter の Android テンプレは release ビルドも debug 鍵で自動署名されるため、週1の再deployは不要(署名切れという概念自体が無い)
- **Mac 必須ではない**: adb と Flutter さえ入っていれば同じ流れが Windows/Linux でも動く(本スクリプト自体は bash なので WSL 等が必要だが、ロジックに Mac 依存部分は無い)
- 端末側の準備は 設定 → 開発者向けオプション → **USBデバッグ** を ON にするだけ(Xcode のような信頼済みデベロッパ登録は不要)
- 複数台接続時は `config.env` の `ANDROID_SERIAL` で1台を指定(`adb devices` で確認)

### deploy 後のスクショ検証

`deploy.sh` は install・launch のあと、**iPhone の現在画面を PNG で Mac 側に吸い出す**。起動直後にクラッシュしてホーム画面に戻っていないか等を、Mac mini がヘッドレスでも画像で確認できる。ミラーリングではなく叩いた瞬間の1枚のスナップショット。

- 撮影は **pymobiledevice3 の userspace トンネル**(`developer dvt screenshot --userspace`)。iOS 17+ で screenshotr サービスが廃止されたための方式で、**root 不要・常駐デーモン不要**(トンネルはその場で確立)。未導入時は旧方式 `idevicescreenshot`(iOS 16 以前用)にフォールバック
- 保存先: `apps/<app>/shots/<timestamp>.png`(最新は `shots/latest.png`。`shots/` は gitignore 済み)
- 前提ツール: `brew install pipx && pipx install pymobiledevice3`。UDID 検出用に libimobiledevice も使う(`brew install --HEAD libimobiledevice`)
- 無効化: `config.env` に `SCREENSHOT=0`。待ち秒数は `SHOT_DELAY`(既定4)、UDID 固定は `DEVICE_UDID`(複数台時。`idevice_id -l` で確認。devicectl の `DEVICE_ID` とは別体系)
- スクショ失敗は deploy を止めない(警告のみ)

**重要な制約**: 撮れるのは「その瞬間の実機画面」なので、**iPhone がロック/スリープ中だとロック画面しか撮れない**。物理端末を Mac から遠隔アンロックする手段は無いため、意味のあるアプリ画面が欲しいときは iPhone を起こしてロック解除した状態で `deploy.sh` を叩くこと。

**Android(`deploy-android.sh`)は事情が異なる**: `adb exec-out screencap -p` はフレームバッファを直接読むため、iOS 版と違い**ロック画面問題が無い**(ロック中でもその瞬間の画面が撮れる)。pymobiledevice3 のようなトンネル確立も不要で、adb が繋がっていればそのまま使える。保存先は `<flutter-project-dir>/shots/<timestamp>-android.png`(最新は `shots/latest-android.png`)。`SCREENSHOT=0` / `SHOT_DELAY` は共通の変数名で無効化・待ち秒数を制御できる。

## 週1運用

署名が7日で切れるので、**週1回 iPhone を Mac mini に接続(または同一 Wi-Fi)して `deploy.sh`** を叩く。
アプリのデータ(UserDefaults 等)は再インストールでも保持される。

## トラブルシューティング

### 初回の `deploy.sh` が `Your team has no devices from which to generate a provisioning profile` で失敗する
`deploy.sh` は `generic/platform=iOS` へのヘッドレスビルドなので、真新しいチーム/デバイスだと自動デバイス登録が効かないことがある(`xcrun devicectl device info details --device <id>` で `pairingState: paired` / `developerModeStatus: enabled` を確認できていても起きる)。

対処: 対象appの `.xcodeproj` をXcodeで開き、実行先ドロップダウンで実機を選択して**一度だけGUIで▶ Run**する。これでデバイス登録とプロビジョニングプロファイル作成が通り、以降は `deploy.sh` だけで済むようになる。

### GUIでRunすると `Signing for "..." requires a development team` になる
`xcodegen generate`(`deploy.sh` が内部で毎回実行する)は `project.yml` から `.xcodeproj` を再生成するため、GUIで選んだTeamの状態が消える(`project.yml` に `DEVELOPMENT_TEAM` を書いていないため)。Signing & Capabilities でTeamを選び直せばよい。ヘッドレスの `deploy.sh` はコマンドラインで `DEVELOPMENT_TEAM` を直接渡すのでこの影響を受けない。

### インストールは成功するが起動時に `invalid code signature, inadequate entitlements or its profile has not been explicitly trusted` エラー
iPhone側の信頼設定が済んでいないだけ。設定 → 一般 → VPN とデバイス管理 → 自分のApple IDを信頼、で解決する。

### deploy 後のスクショが失敗する / ロック画面しか撮れない
- **ロック画面が写る**: 撮影時に iPhone がロック/スリープしていた。起こして画面ロックを解除してから再実行(遠隔アンロック手段は無い)。
- **スクショ取得に失敗**: iOS 17+ は pymobiledevice3 が必要(`brew install pipx && pipx install pymobiledevice3`)。`idevice_id -l` で UDID が出るか(=libimobiledevice が端末を認識しているか)も確認。
- 旧記述の `sudo tunneld` 常駐は不要になった(`--userspace` トンネルが root 無しでその場確立するため)。
- **Flutter アプリが「Launched」なのにホーム画面のまま**: debug ビルドを入れている。deploy-flutter.sh(Release 固定)を使う。

### developer.apple.com で「購入手続き」の画面に入ってしまった
無料のPersonal Teamのみで使う場合は**支払いを確定しない**。ブラウザの「戻る」で抜けて、Xcode の Apple Accounts でのサインイン(Sign Out → 再サインイン)で無料の同意を通す方が確実(詳細は上記セットアップ手順4)。

## 対象端末のメモ

- iPhone XS は iOS 18 が上限(iOS 26 非対応)→ Deployment Target は **iOS 17.0** に統一
- 将来 $99/年 払う判断をしたら、このまま fastlane + TestFlight に載せ替えられる(project.yml はそのまま使える)
