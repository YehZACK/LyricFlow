# AurisMUSIC

**v2.0.20（Build 28）** · iPhone 同步歌詞、繁中翻譯與即時動態。內部專案名稱與 Scheme 保留 LyricFlow。iOS 17 起，玻璃效果需 Xcode 26 與 iOS 26。

## 首頁與收音機

- 自動配對使用來源回傳的歌名、藝人、曲長（誤差最多 3 秒）。無法核對時顯示專輯。僅提供 TTML 的來源須有另一份已核對歌詞佐證。舊版未核對的線上快取不再載入。本機保存的歌詞另行保留。
- 點播放器「⋯ → 歌詞錯誤，改看專輯」可記住單曲選擇。要重試請點「⋯ → 恢復這首歌的歌詞配對」。此版本將已回報的 AMILI〈麻克與林送夫〉預設為專輯模式。

- 首頁使用純文字 AurisMUSIC 字標。播放器在歌詞載入前、沒有可顯示的文字或標記純音樂時，會顯示大封面與播放控制。可從「⋯」重新搜尋歌詞。前奏和間奏仍保留歌詞畫面。

- 「藝人頁」開啟藝人資料。「提供者」的「查看作品」開啟目前歌曲或收錄專輯，無法確認時以藝人與歌名搜尋 Apple Music。藝人卡片已移除粉絲數。

- 底部左邊是主頁，右邊是設定。兩顆獨立按鈕在 iOS 26 使用系統玻璃樣式，舊版使用半透明材質。分享分頁已移除。
- 點「設定 → 外觀 → 收音機配色」選擇六款預設色或任意不透明顏色。選色立即套用並儲存。機身標籤跟著亮度切換黑白，按鍵與歌詞視窗使用獨立底色。要復原可點「還原預設酒紅色」。
- 點按收音機的標籤、燈號或圖示可操作隨機、播放／暫停、上一首與下一首。每顆按鍵使用獨立 UIKit 按鈕，觸控範圍包含燈號與文字。藝人主圖不參與觸控。識歌模式無法控制環境音源。
- 點上方歌詞視窗進入播放器。直向大封面模式可從整張封面或留白處下滑回主頁。歌詞列表、播放進度條與音量條仍可正常捲動或拖曳。

## 自 v2.0.12 升級注意事項

- **Spotify 使用者請重新授權一次。** 舊版查詢部分歌詞時可能把存取權杖送至第三方。如果曾使用此功能，建議先到 Spotify 帳戶管理應用程式，撤銷當時授權的 App 存取權。更新後首次啟動會移除原有 UserDefaults 權杖。新授權存在本機 Keychain，解除綁定時刪除。移除需轉交權杖的 Beautiful Lyrics 來源，其他歌詞服務不接收 Spotify 權杖。
- 使用 Spotify Premium 且有作用中的可控裝置時，點歌詞和拖動時間軸會送出跳轉，播放器回報後才更新位置。無法跳轉時有提示。識歌模式仍只能校正本機歌詞。
- Apple Music 的「目錄支援」代表該曲目 ID 的目錄資訊，實際串流音質取決於系統播放端。沒有可靠資料就不顯示。音訊波形為視覺動畫。
- 主頁保留復古收音機與藝人卡。點收音機歌詞視窗進入播放器。網路數字是服務延遲與部分回應資料量。藝人資訊來自 iTunes、Deezer 和 Wikipedia，歌名與藝人名稱可能用於線上查詢。
- 鎖定畫面在 iOS 26 使用獨立玻璃背景。若歌詞顯示不清，在「設定 → 鎖定畫面歌詞」打開「鎖定畫面相容模式」。舊版系統使用半透明材質，開啟降低透明度時改用深色實底。

## 自動選擇封面版型

「設定 → 外觀 → 專輯封面」可選「自動」、「沉浸」或「經典」。直向播放器使用同一個封面轉場，控制列保持固定。若之前選過手動模式，請切回「自動」。

- 直式圖片和邊緣留白充足的方形圖片適合沉浸版。App 會延伸方形封面的邊緣底色，保留完整標題與主體。
- 內容靠近邊界、光暗反差大或資訊不足的方形封面使用經典版。圖片保持原比例，並為上方感測器及下方控制列預留空間。
- 依裝置提供的封面分析，不讀取 Apple Music 內部版型或官方影片。不同版本的封面可能選到不同版型。手動選擇會套用到所有歌曲。

另可使用 Swift 執行版型測試。

```sh
swiftc iOSApp/Services/CoverLayout.swift Tests/CoverLayoutChecks.swift -o /tmp/AurisMUSIC-CoverChecks
/tmp/AurisMUSIC-CoverChecks
```

## 播放器固定深色

直向提詞機和橫向歌詞固定使用深色介面。白色主歌詞搭配較淡的譯文，背景隨專輯封面變色並緩慢流動。淺色模式不再替歌詞背景加上白色遮罩。暫停播放或開啟「減少動態效果」時，背景會停止流動，仍保留封面色彩。

在「設定 → 外觀」選擇的深色、淺色或跟隨系統繼續套用在首頁與設定。播放器封面與歌詞都固定深色。歌詞頁沒有額外的外觀開關。

## 播放器與本機歌詞

- 點首頁收音機的歌詞視窗，再點左上角封面或左下角引號切換至播放器。按引號回到歌詞。開啟 iPhone 的「減少動態效果」會停用背景律動。
- Apple Music 的清單頁提供固定播放控制、隨機及重複按鈕。專輯曲序預覽僅供參考，按下一首會依 Apple Music 的實際播放順序跳轉。開啟隨機播放會隱藏曲序預覽。Spotify 與識歌模式提供前往音樂 App 的入口。
- 已移除歌詞檔案匯入與替換。舊版儲存的本機副本會保留。若需要回復線上配對，在有既有副本的歌曲按「⋯ → 移除本機歌詞」並確認。清快取不會刪除本機副本。

### 開發測試

使用安裝 Xcode 的 Mac 可在專案根目錄執行下列歌詞解析與舊版資料相容測試。測試檔位於 App 與 Widget 的來源目錄之外。

```sh
xcrun swiftc -parse-as-library Shared/Models/LyricModels.swift Shared/Engine/LyricsParser.swift iOSApp/Services/ImportedLyrics.swift Tests/ImportChecks.swift -o /tmp/AurisMUSIC-ImportChecks
/tmp/AurisMUSIC-ImportChecks
```

在 iPhone 上測試時，請確認切換封面後重新啟動 App 會保留選擇、清除快取後重新播放會復原本機歌詞。開啟及關閉隨機播放，檢查清單和系統音樂 App 的狀態是否一致。

## 外觀

在「設定 → 外觀」選擇「跟隨系統」、「淺色」或「深色」。第一次使用會跟隨 iPhone 的外觀，之後會記住你的選擇。首頁與設定一起切換，專輯封面保留原色。

## 鎖定畫面歌詞

在「設定 → 鎖定畫面歌詞」啟用。升級沿用舊有的即時動態開關，首次安裝預設關閉。每次只顯示當前一句與可選翻譯，原文與譯文各最多兩行，無翻譯時原文最多三行。換句時整組上滑，減少動態效果時改為淡入淡出，卡片高度固定 134 pt。較長內容會先縮小字級，仍放不下時截短。這不限制 iOS 對整份通知列表的重新排列。

已移除動態島歌詞、跑馬燈及相關控制。為保留鎖屏即時動態，WidgetKit 要求提供 Dynamic Island 配置，現有四個區域均無內容並使用零邊距。iOS 決定是否保留系統輪廓或顯示其他活動，包括個人熱點或系統播放器。不要為移除動態島而停用鎖定畫面歌詞。

鎖定畫面在 Xcode 26 配合 iOS 26 時使用 Liquid Glass，較早版本使用半透明材質。兩個畫面共用 ActivityKit 狀態。App 在可執行時以播放時間校正歌詞。切入背景後僅向系統請求一次有限的執行時間，依資料大小暫存下一句及最多 24 句後續歌詞。iOS 只提供一次過期時間，暫存資料只能在重繪時計算進度，無法排程逐句喚醒。若畫面停住，輕點歌詞卡可要求 App 重新同步。Apple Music 會重新讀取播放位置，其他來源使用最近一次同步的播放時間。若 App 已被終止或系統限制執行，請重新開啟 App。鎖屏動畫由 iOS 決定是否播放。目前沒有部署 APNs 歌詞推送。

## 主要功能

- 直向歌詞右上角以 15 根音柱由左至右顯示低、中、高頻，每組五根。音波不會啟動麥克風。系統音樂庫允許讀取的本機無保護音檔透過 FFT 分析（35–250 Hz、250–2000 Hz、2–15 kHz）。串流、受保護曲目與其他無法讀取的音源採用播放進度和歌詞時間模擬，並非實測頻譜。

- 支援 **Apple Music**、**Spotify** 連線播放，以及 **ShazamKit** 環境識歌模式（辨識到曲目後會自動關閉麥克風，歌快結束前再喚醒）。
- 歌詞來源整合 Better Lyrics TTML、**LRCLIB** 與網易雲音樂，並依歌曲長度自動過濾時間軸誤差；若抓不準，也能在全螢幕提詞機的選單裡直接微調單曲的提前 / 延後時間。
- 全螢幕提詞機採動態封面光暈背景與 Liquid Glass 介面，支援雙語繁中翻譯、橫向分割畫面、間奏三點過場動畫，以及歌名緩停跑馬燈。
- 提供桌面小工具、鎖定畫面歌詞與實驗性的 macOS 懸浮條目標。

## 驗收與建置

離線檢查收音機配色、鎖屏卡片尺寸、Spotify 時間換算與授權端點範圍，無需登入。

```sh
swiftc iOSApp/Services/RadioPalette.swift Shared/Engine/LockLyricLayout.swift Tests/RadioAndLockChecks.swift -o /tmp/AurisMUSIC-VisualChecks
/tmp/AurisMUSIC-VisualChecks
swiftc iOSApp/Services/SpotifyPlaybackPolicy.swift Tests/SpotifyPlaybackChecks.swift -o /tmp/AurisMUSIC-SpotifyChecks
/tmp/AurisMUSIC-SpotifyChecks
```

實機回歸請涵蓋以下情況。

1. Spotify 重新授權、結束再開、暫停跳轉、連續拖曳、網路中斷、切換來源和解除綁定。確認第三方歌詞請求不含授權標頭。
2. 選自動時用米色留邊方圖與滿版人物方圖比對，再強制兩種模式。反覆切封面、歌詞、橫向及暫停。檢查標題、單一封面與固定控制列。
3. 用淺深桌布測試鎖屏、相容模式及降低透明度。連續播放短句、長句及缺譯文歌曲，觀察高度與主句位置。鎖屏 90 秒後返回前景驗證校時。
4. Apple Music 切換目錄歌曲、本機歌曲與無連線狀態，不應沿用上一首的音質標籤。


5. 從封面中央與左右留白下滑，再拖動兩個滑桿及歌詞列表。確認只有封面與標頭可下拉離開。
6. 在有藝人圖片時點按四鍵的文字和圖示。確認每次只有一次操作、滑動頁面不誤觸。切換黑、白與高飽和配色，重啟後檢查設定與文字可讀性。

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
