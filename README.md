# LyricsFlowZ

同步顯示 Apple Music、Spotify 與環境識歌歌詞的 iOS App，附桌面小工具與選配動態島文字條。目前版本為 **v1.0**。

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
