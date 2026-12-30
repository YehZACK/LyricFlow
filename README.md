# LyricsFlowZ

同步顯示 Apple Music、Spotify 與環境識歌歌詞的 iOS App，附桌面小工具與選配動態島文字條。目前版本為 **v1.5.2（Build 7）**。

## 1.5.2 自動選擇封面版型

「設定 → 外觀 → 專輯封面」或播放器的「⋯」可選「自動」、「沉浸」或「經典」。首次使用預設為自動。若上一版已手動指定版型，請選「自動」以啟用逐張判斷。

- 直式圖片和邊緣留白充足的方形圖片適合沉浸版。App 會延伸方形封面的邊緣底色，保留完整標題與主體。
- 內容靠近邊界、光暗反差大或資訊不足的方形封面使用經典版。圖片保持原比例，並為上方感測器及下方控制列預留空間。
- 依裝置提供的封面分析，不讀取 Apple Music 內部版型或官方影片。不同版本的封面可能選到不同版型。手動選擇會套用到所有歌曲。

另可使用 Swift 執行版型測試。

```sh
swiftc iOSApp/Services/CoverLayout.swift Tests/CoverLayoutChecks.swift -o /tmp/LyricsFlowZ-CoverChecks
/tmp/LyricsFlowZ-CoverChecks
```

## 1.5.1 歌詞頁固定深色

直向提詞機和橫向歌詞固定使用深色介面。白色主歌詞搭配較淡的譯文，背景隨專輯封面變色並緩慢流動。淺色模式不再替歌詞背景加上白色遮罩。暫停播放或開啟「減少動態效果」時，背景會停止流動，仍保留封面色彩。

在「設定 → 外觀」選擇的深色、淺色或跟隨系統繼續套用在首頁、設定、專輯封面頁與待播清單。歌詞頁沒有額外的外觀開關。

## 1.5 播放器與本機歌詞

- 點首頁「提詞機」，再點左上角封面或左下角引號切換至播放器。按引號回到歌詞。開啟 iPhone 的「減少動態效果」會停用背景律動。
- Apple Music 的清單頁提供固定播放控制、隨機及重複按鈕。專輯曲序預覽僅供參考，按下一首會依 Apple Music 的實際播放順序跳轉。開啟隨機播放會隱藏曲序預覽。Spotify 與識歌模式提供前往音樂 App 的入口。
- 在直向或橫向歌詞、專輯播放畫面按「⋯ → 匯入歌詞」，選擇有時間標記的 LRC、增強 LRC、TTML 或相應的 TXT、XML 檔。上限為 2 MB。LRC 支援 UTF-8、含位元組順序記號的 UTF-16，同時間的第二行會當作譯文。TTML 支援有起始時間的段落及含起訖時間的逐字標記。
- 解析後的本機歌詞按音樂來源和曲目分開儲存。清除自動快取不會移除本機副本。App 沿用檔案內的譯文，不將本機歌詞交給線上翻譯服務。切歌後請重新選檔。要回復線上配對，從「⋯ → 移除本機歌詞」確認。此操作保留「檔案」中的原檔，刪除 App 則可能一併移除 App 內的副本。

### 開發測試

使用安裝 Xcode 的 Mac 可在專案根目錄執行下列獨立匯入測試。測試檔位於 App 與 Widget 的來源目錄之外。

```sh
xcrun swiftc -parse-as-library Shared/Models/LyricModels.swift Shared/Engine/LyricsParser.swift iOSApp/Services/ImportedLyrics.swift Tests/ImportChecks.swift -o /tmp/LyricsFlowZ-ImportChecks
/tmp/LyricsFlowZ-ImportChecks
```

在 iPhone 上測試時，請確認切換封面後重新啟動 App 會保留選擇、清除快取後重新播放會復原本機歌詞，並在開啟選檔器後切換歌曲確認不會套用到另一首。開啟及關閉隨機播放，檢查清單和系統音樂 App 的狀態是否一致。

## 1.4 外觀

在「設定 → 外觀」選擇「跟隨系統」、「淺色」或「深色」。第一次使用會跟隨 iPhone 的外觀，之後會記住你的選擇。首頁、設定、專輯封面頁與待播清單一起切換，專輯封面保留原色。分享卡的匯出風格可獨立選擇，鎖定畫面和動態島保留系統背景上的歌詞樣式。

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
