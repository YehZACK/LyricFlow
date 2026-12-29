# Windows 開發與雲端打包 iOS `.ipa` 完整教學

本指南說明如何在 **完全沒有 Mac** 的情況下，於 Windows 編輯 `LyricFlow` 程式碼、透過 **GitHub Actions 免費雲端 macOS** 自動編譯成 `.ipa`，並安裝到你的 iPhone 實機測試。

---

## 第一步：在 Windows 準備環境並推上 GitHub

1. 安裝 **Git for Windows** 與 **VS Code**（建議安裝官方 `Swift` 延伸套件方便語法高亮）。
2. 解壓縮 `LyricFlow_XcodeProject.zip`，在專案資料夾開啟 PowerShell 或終端機：
   ```powershell
   git init
   git add .
   git commit -m "Initial LyricFlow project with GitHub Actions CI"
   git branch -M main
   ```
3. 到 GitHub 建立一個新的 Repository（公開倉庫使用 macOS Runner 免費；私有倉庫每月也有免費額度），把本機專案推上去：
   ```powershell
   git remote add origin https://github.com/<你的帳號>/<你的倉庫名>.git
   git push -u origin main
   ```

---

## 路線 A：免費實機測試（GitHub Actions ＋ Windows Sideloadly，免付費開發者帳號）

適合開發初期、還沒購買 Apple Developer Program（NT$3,400/年）時快速在自己 iPhone 上測功能。

### 1. 下載雲端編譯好的未簽名 `.ipa`
1. 推送程式碼後，打開 GitHub 倉庫上方的 **Actions** 分頁。
2. 點選左側 **`iOS Unsigned IPA (Windows + Sideloadly)`**（也可按右上角 **Run workflow** 手動觸發）。
3. 等約 3～5 分鐘亮綠燈後，點進該次執行紀錄，在最下方 **Artifacts** 下載 `LyricFlow-unsigned-ipa` 並解壓取出 `LyricFlow-unsigned.ipa`。

### 2. 在 Windows 用 Sideloadly 簽署並安裝到 iPhone
1. 在 Windows 安裝 **Apple Devices**（或非 Microsoft Store 版的 iTunes）與 **[Sideloadly](https://sideloadly.io/)**。
2. 用 USB 線將 iPhone 接上 Windows 電腦並點選「信任此電腦」。
3. 開啟 Sideloadly：
   - 將 `LyricFlow-unsigned.ipa` 拖進左側 IPA 圖示。
   - 確認 **iDevice** 已偵測到你的 iPhone。
   - 在 **Apple Account** 輸入你的免費 Apple ID（建議可用備用 Apple ID），按下 **Start**。
4. 安裝完成後，在 iPhone 進行一次性信任設定：
   - **設定 → 隱私權與安全性 → 開發者模式** → 開啟並重開機。
   - **設定 → 一般 → VPN 與裝置管理** → 點選你的 Apple ID → 按下「信任」。

> **免費 Apple ID 限制提醒**：Sideloadly 免費簽署每 **7 天**需續簽一次（可開啟 Sideloadly Wi-Fi 自動續簽），且免費憑證對 **App Groups 與推播（APNs）** 有限制——主 App、PiP 懸浮窗與全螢幕歌詞皆可正常測試，若要完整測試桌面小工具跨進程同步與 CarPlay Live Activity，建議升級為路線 B。

---

## 路線 B：正式簽署並自動上傳 TestFlight（需付費 Apple Developer 帳號）

擁有 Apple Developer 帳號後，設定一次 GitHub Secrets，往後只要打版號（例如 `git tag v1.0.0 && git push origin v1.0.0`）就會自動編譯並推到你的 iPhone **TestFlight**，支援完整動態島、Widget、CarPlay 與 StoreKit 測試。

### 1. 在 Apple Developer 後台準備憑證與設定檔
1. **建立兩個 App ID**（Certificates, Identifiers & Profiles → Identifiers）：
   - 主 App（例如 `com.yourteam.lyricflow`），勾選 **App Groups**（建立 `group.com.yourteam.lyricflow`）。
   - 小工具延伸套件（例如 `com.yourteam.lyricflow.widget`），同樣勾選同一個 **App Groups**。
   - *(記得同步將 `Shared/Engine/SharedStore.swift` 與 `.entitlements` 裡的 App Group 改成你的名稱。)*
2. **建立 Apple Distribution 憑證並匯出 `.p12`**（Windows 可用 OpenSSL 產生 CSR 並合併為 `.p12`）。
3. **建立兩份 App Store Distribution Provisioning Profiles**（主 App 與 Widget 各一份）並下載 `.mobileprovision`。
4. **建立 App Store Connect API Key**（App Store Connect → 使用者與存取權 → 整合 → App Store Connect API），下載 `.p8` 檔案並記下 **Key ID** 與 **Issuer ID**。

### 2. 在 Windows PowerShell 將憑證檔案轉成 Base64
在 PowerShell 執行以下指令，會直接把 Base64 字串複製到剪貼簿：
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\path\to\dist.p12")) | Set-Clipboard
```
依序對 `.p12`、`app.mobileprovision`、`widget.mobileprovision` 與 `AuthKey_XXXX.p8` 執行並貼入 GitHub Secrets。

### 3. 在 GitHub Repository 設定 10 個 Secrets
前往 GitHub 倉庫 → **Settings → Secrets and variables → Actions → New repository secret**：

| Secret 名稱 | 填入內容 |
| :--- | :--- |
| `APPLE_TEAM_ID` | 你的 10 碼 Apple Team ID |
| `APP_BUNDLE_ID` | 主 App Bundle ID（如 `com.yourteam.lyricflow`） |
| `WIDGET_BUNDLE_ID` | Widget Bundle ID（如 `com.yourteam.lyricflow.widget`） |
| `APP_PROFILE_NAME` | 主 App Provisioning Profile 名稱 |
| `WIDGET_PROFILE_NAME` | Widget Provisioning Profile 名稱 |
| `BUILD_CERTIFICATE_BASE64` | `.p12` 憑證的 Base64 字串 |
| `P12_PASSWORD` | 匯出 `.p12` 時設定的密碼 |
| `KEYCHAIN_PASSWORD` | 任意自訂臨時密碼（供 CI 建置用） |
| `APP_PROVISIONING_PROFILE_BASE64` | 主 App `.mobileprovision` 的 Base64 |
| `WIDGET_PROVISIONING_PROFILE_BASE64` | Widget `.mobileprovision` 的 Base64 |
| `ASC_API_KEY_BASE64` | App Store Connect `.p8` 的 Base64 |
| `ASC_KEY_ID` | App Store Connect API Key ID |
| `ASC_ISSUER_ID` | App Store Connect Issuer ID |

設定完成後，在 GitHub **Actions → `iOS Signed Build & Upload to TestFlight` → Run workflow**，等待約 5～8 分鐘即可在 iPhone 的 TestFlight App 收到安裝通知。
