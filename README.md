# 靈動歌詞 Pro（LyricFlow）完整 Xcode 專案

本專案實作與《靈動歌詞》同級的 iOS / iPadOS / macOS 多載體動態歌詞 App，並針對原版常見痛點完成底層架構更正：

1. **Anchor Clock 絕對時間基準 + 音訊路由自動延遲記憶**：解決切歌延遲與無線 CarPlay / 藍牙耳機不同步問題。
2. **WidgetKit 預排 Timeline + ActivityKit（支援 iOS 26 CarPlay Live Activities）**：不依賴違規背景無聲音檔即可維持動態島、鎖定畫面、桌面小工具與車機同步。
3. **合法 PiP 跨 App 懸浮歌詞條**：透過 `AVPictureInPictureController` + `AVSampleBufferDisplayLayer` 渲染即時雙語歌詞。
4. **片長 ±2 秒比對 + 歌名正規化 + 純音樂記憶（SwiftData）**：降低抓錯時間軸機率，手動搜尋自動帶入清理後歌名。
5. **省電版 ShazamKit 識歌模式**：辨識成功後立即關閉麥克風，並於歌曲結束前 3 秒自動喚醒。
6. **macOS 原生 `NSPanel` 懸浮條 + 安全自動化權限檢查**：避免權限彈窗重複跳出。

## 快速在 Mac 上建立並執行

1. 安裝 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）。
2. 解壓縮後開啟終端機進入專案資料夾，編輯 `project.yml`：
   - 將 `DEVELOPMENT_TEAM: "YOUR_TEAM_ID"` 改為你的 Apple Developer Team ID。
   - 將 `com.yourteam` 與 `group.com.yourteam.lyricflow` 改為你自己的 Bundle ID 與 App Group（需同步更新 `Shared/Engine/SharedStore.swift` 與三份 `.entitlements`）。
3. 執行以下指令產生 `.xcodeproj` 並開啟：
   ```bash
   xcodegen generate
   open LyricFlow.xcodeproj
   ```
4. 若要使用 Spotify 來源，請到 `iOSApp/Services/SpotifyMonitor.swift` 填入你的 `YOUR_SPOTIFY_CLIENT_ID`。
5. 在 Xcode 選擇 `LyricFlow` Scheme（已預設掛載 `LyricFlow.storekit` 本地測試檔）即可直接於實機或模擬器建置測試。

## Windows 使用者雲端打包指南

沒有 Mac 也能開發！請直接參閱專案根目錄的 **`WINDOWS_BUILD_GUIDE.md`**，內含 GitHub Actions 自動編譯 `.ipa`（支援免費 Sideloadly 安裝與正式 TestFlight 自動上傳）的完整步驟。
