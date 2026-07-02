# ios-lab

Apple Developer Program(有料)なしで、Mac mini から身内の iPhone に自作アプリを入れるための環境。
無料 Apple ID の personal team 署名を使う。

Linear: [STR-617](https://linear.app/stremix/issue/STR-617)

## 構成

```
ios-lab/
├── template/          # 新アプリの雛形(XcodeGen)
├── apps/
│   └── snake/         # サンプルゲーム(Snake)
├── scripts/
│   ├── new-app.sh     # テンプレから新アプリを作る
│   └── deploy.sh      # 生成 → ビルド → 実機インストール を1発で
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

### 手動でやること(GUI 必須・1回だけ)

1. **Xcode を App Store からインストール**(~15GB。`mas` でも可: `mas install 497799835`)
2. インストール後: `sudo xcode-select -s /Applications/Xcode.app && sudo xcodebuild -license accept`
3. **Xcode に Apple ID を追加**: Xcode → Settings → Accounts → `+`。追加すると "Personal Team" ができる
4. **Team ID を確認**: Accounts 画面のチーム名の横、または https://developer.apple.com/account → Membership details
5. **iPhone 側**: 設定 → プライバシーとセキュリティ → **デベロッパモード** を ON(再起動あり)。初回は USB 接続して「このコンピュータを信頼」
6. 初回インストール後、アプリ起動時に「信頼されていないデベロッパ」と出たら: 設定 → 一般 → VPN とデバイス管理 → 自分の Apple ID を信頼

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

## 週1運用

署名が7日で切れるので、**週1回 iPhone を Mac mini に接続(または同一 Wi-Fi)して `deploy.sh`** を叩く。
アプリのデータ(UserDefaults 等)は再インストールでも保持される。

## 対象端末のメモ

- iPhone XS は iOS 18 が上限(iOS 26 非対応)→ Deployment Target は **iOS 17.0** に統一
- 将来 $99/年 払う判断をしたら、このまま fastlane + TestFlight に載せ替えられる(project.yml はそのまま使える)
