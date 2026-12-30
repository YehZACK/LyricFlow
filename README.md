# LyricsFlowZ

同步顯示 Apple Music、Spotify 與環境識歌歌詞的 iOS App，附桌面小工具與選配動態島文字條。目前版本為 **v1.4**。

## 1.4 外觀

在「設定 → 外觀」選擇「跟隨系統」、「淺色」或「深色」。第一次使用會跟隨 iPhone 的外觀，之後會記住你的選擇。首頁、設定、全螢幕歌詞與待播清單一起切換，專輯封面保留原色。分享卡的匯出風格可獨立選擇，鎖定畫面和動態島保留系統背景上的歌詞樣式。

## 1.3 動態島與鎖定畫面

在「設定 → 動態島＆鎖定畫面」開啟歌詞。標準模式使用鏡頭左側，最長模式可接續到右側。長句依播放時間分段向左滑入。最小模式只顯示短文字，長按展開才顯示完整歌詞與選用的翻譯。iOS 會依裝置、其他活動及省電狀態調整空間與動畫。

鎖定畫面在 Xcode 26 配合 iOS 26 時使用 Liquid Glass，較早版本使用半透明材質。兩個畫面共用 ActivityKit 狀態。App 在可執行時以播放時間校正歌詞。切入背景後僅向系統請求一次有限的執行時間，並預先提供下一句作為備援。系統暫停 App 之後可能停留在舊歌詞，打開 App 會重新校正。目前沒有部署 APNs 歌詞推送。

## 主要功能

- 支援 **Apple Music**、**Spotify** 連線播放，以及 **ShazamKit** 環境識歌模式（辨識到曲目後會自動關閉麥克風，歌快結束前再喚醒）。
- 歌詞來源整合 **LRCLIB** 與網易雲音樂，並依歌曲長度自動過濾時間軸誤差；若抓不準，也能在全螢幕提詞機的選單裡直接微調單曲的提前 / 延後時間。
- 全螢幕提詞機採動態封面光暈背景與 Liquid Glass 介面，支援雙語繁中翻譯、橫向分割畫面、間奏三點過場動畫，以及歌名緩停跑馬燈。
- 提供 **桌面小工具**（小、中、大尺寸與鎖定畫面條狀）以及預設關閉、可自由開啟的**純文字動態島**（不重複顯示封面，方便搭配 Apple Music 原生動態島使用）。
- 可產生歌詞分享卡，也有實驗性的 macOS 懸浮條目標。

## 開發與建置

### Mac（Xcode）

專案使用 XcodeGen 管理設定，確認已安裝 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 後執行：

```bash
xcodegen generate
open LyricFlow.xcodeproj
```

- Bundle ID 目前預設為 `com.yehzack.lyricsflowz`，App Group 為 `group.com.yehzack.lyricsflowz`。如果要用自己的帳號簽署，請在 `project.yml` 填入你的 `DEVELOPMENT_TEAM`，並同步修改 Bundle ID、App Group（`.entitlements` 與 `Shared/Engine/SharedStore.swift`）。
- Spotify 串接不需要改程式碼，建置完成後直接到 App 內的「設定」填入自己的 Client ID 並登入即可。

### Windows（GitHub Actions 雲端打包）

沒有 Mac 也可以透過內建的 GitHub Actions 工作流程編譯未簽署 `.ipa`，再搭配 Sideloadly 安裝到 iPhone，詳細步驟請看專案根目錄的 `WINDOWS_BUILD_GUIDE.md`。

## 關於

- 開發者：小豆漿 YehZACK
- 聯絡信箱：yehzack0111@gmail.com

## 音樂服務圖示

Apple Music、Spotify 和 Shazam 的標誌取自 [Simple Icons](https://github.com/simple-icons/simple-icons/tree/bdb4f106a53f2468024038146b41b590200caa87/icons) 的 `applemusic.svg`、`spotify.svg` 和 `shazam.svg`。專案保留原始向量路徑，另加入配色和底板。圖庫採用 [CC0 1.0](https://github.com/simple-icons/simple-icons/blob/bdb4f106a53f2468024038146b41b590200caa87/LICENSE.md)。各品牌商標屬其權利人所有，僅用於識別所連結的服務。
