# AurisMUSIC

**v2.0.29（Build 37）** · iPhone 同步歌詞與外語歌詞繁中翻譯。內部專案名稱與 Scheme 保留 LyricFlow。iOS 17 起，玻璃效果需 Xcode 26 與 iOS 26。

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

- **Spotify 使用者請重新授權一次。** 舊版查詢部分歌詞時可能把存取權杖送至第三方。如果曾使用此功能，建議先到 Spotify 帳戶管理應用程式，撤銷當時授權的 App 存取權。更新後首次啟動會移除原有 UserDefaults 權杖。新授權存在本機 Keychain，解除綁定時刪除。Beautiful Lyrics 僅在 Spotify 模式用公開曲目 ID 嘗試匿名查詢，要求授權時略過。所有歌詞服務均不接收 Spotify 權杖。
- 使用 Spotify Premium 且有作用中的可控裝置時，點歌詞和拖動時間軸會送出跳轉，播放器回報後才更新位置。無法跳轉時有提示。識歌模式仍只能校正本機歌詞。
- Apple Music 的「目錄支援」代表該曲目 ID 的目錄資訊，實際串流音質取決於系統播放端。沒有可靠資料就不顯示。音訊波形為視覺動畫。
- 主頁保留復古收音機與藝人卡。點收音機歌詞視窗進入播放器。網路欄優先顯示 iOS 可讀取的實體介面下載速率估算，包含 Apple Music、Spotify 與其他軟體，無法拆分各自流量。介面切換、計數不可用或取樣不足時，改標「App 資料」，只計近一秒完成的歌詞、翻譯、藝人資料及圖片網路回應（1 MB = 1,000,000 bytes）。App 資料不計快取或外部音樂串流。點按可檢查累計流量與歌詞服務延遲。
- 藝人資料使用 MusicKit、iTunes、Deezer 和 Wikipedia，歌名與藝人名稱可能用於線上查詢。已有 Apple Music 權限時優先使用目錄藝人圖，取不到則依序嘗試 Wikidata 連結的 Spotify 藝人圖、YouTube 頻道預覽、同名 Deezer 圖片、維基百科及專輯封面。無法確認平台 ID 時跳過該來源。橫幅使用裝置端 Vision 偵測照片中的臉部位置來調整裁切。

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

## 主要功能

- 中文歌只顯示原文，略過自動翻譯與內建譯文。鎖定畫面與動態島歌詞可在設定啟用。

- 歌詞下緣提早淡出，手動捲動時放寬可視範圍。直向歌詞右上角以三根底部對齊的小音柱顯示低、中、高頻，顏色隨專輯調整。音波不會啟動麥克風。系統音樂庫允許讀取的本機無保護音檔透過 FFT 分析（35–250 Hz、250–2000 Hz、2–15 kHz）。串流、受保護曲目與其他無法讀取的音源採用播放進度和歌詞時間模擬，並非實測頻譜。

- 支援 **Apple Music**、**Spotify** 連線播放，以及 **ShazamKit** 環境識歌模式（辨識到曲目後會自動關閉麥克風，歌快結束前再喚醒）。
- 歌詞搜尋會把曲目資料傳給 Better Lyrics、LRCLIB、網易雲、QQ 音樂、酷狗和酷我。Spotify 模式另嘗試匿名 Beautiful Lyrics。第三方介面可能因地區、授權或格式異動而失效。
- 先比對歌名、主要藝人及片長（容許 3 秒），再依片長誤差、逐字時間、內建翻譯排序。未找到誤差 1 秒內的結果時，透過 iTunes 台美日韓目錄核對相同曲目 ID，再用別名重試最多兩組。無可靠結果仍顯示專輯。可點「⋯ → 重新搜尋歌詞」略過快取。
- 全螢幕提詞機採動態封面光暈背景與 Liquid Glass 介面，支援雙語繁中翻譯、橫向分割畫面、間奏三點過場動畫，以及歌名緩停跑馬燈。
- 提供桌面小工具與實驗性的 macOS 懸浮條目標。

## 驗收與建置

離線檢查收音機配色、Spotify 時間換算與授權端點範圍，無需登入。

```sh
swiftc iOSApp/Services/{ArtistFraming,DownloadRate,LyricSpectrum}.swift Tests/DashboardChecks.swift -o /tmp/dashboard-checks && /tmp/dashboard-checks
swiftc iOSApp/Services/RadioPalette.swift Tests/RadioAndLockChecks.swift -o /tmp/AurisMUSIC-VisualChecks
/tmp/AurisMUSIC-VisualChecks
swiftc iOSApp/Services/SpotifyPlaybackPolicy.swift Tests/SpotifyPlaybackChecks.swift -o /tmp/AurisMUSIC-SpotifyChecks
/tmp/AurisMUSIC-SpotifyChecks
```

實機回歸請涵蓋以下情況。

1. Spotify 重新授權、結束再開、暫停跳轉、連續拖曳、網路中斷、切換來源和解除綁定。確認第三方歌詞請求不含授權標頭。
2. 選自動時用米色留邊方圖與滿版人物方圖比對，再強制兩種模式。反覆切封面、歌詞、橫向及暫停。檢查標題、單一封面與固定控制列。
3. 測試中文、外語曲目交替播放，確認中文歌無翻譯按鈕，外語歌沿用原設定。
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

## 桌面歌詞小工具

1. 安裝後打開 AurisMUSIC，播放一首有同步歌詞的歌。在 iPhone 桌面長按空白處，選擇「編輯 → 加入小工具 → AurisMUSIC 歌詞」，選小、中或大型。
2. 在「設定 → 桌面小工具」點「檢查同步」。成功訊息表示小工具已讀到最新一份資料。若只顯示已寫入，請返回主畫面等候系統排程。若共享資料夾無法使用，檢查簽署後的 App 和 PlugIns 內的小工具是否都有 group.com.yehzack.lyricsflowz 權限。未簽署 IPA 重新簽署時需要保留小工具與 App Groups。
3. 檢查前奏、暫停、拖曳、切歌、第 40 句後的換句、中文原文、外語翻譯和無歌詞模式。測試 iOS 26 一般與透明外觀、降低透明度和減少動態效果。舊版系統使用半透明材質。
4. App 依最近的播放時鐘排整首歌的 WidgetKit 時間軸。預排不代表 iOS 會逐句準時重繪。系統可能延遲、合併或跳過動畫。當 App 被暫停，外部播放器的跳轉、暫停或切歌可能尚未同步，返回 App 可重新校時。

離線排程測試可在 Mac 上執行以下指令。

```sh
swiftc Shared/Models/LyricModels.swift Shared/Engine/WidgetPlayback.swift Tests/WidgetPlaybackChecks.swift -o /tmp/widget-checks && /tmp/widget-checks
```

## 即時動態與互動測試

- 在「設定 → 顯示與小工具」開啟「鎖定畫面與動態島歌詞」。預設關閉，選擇存在本機。播放有同步歌詞的歌曲，確認鎖定畫面單句上滑，長按動態島檢查完整句子。切歌應沿用同一個活動。關閉開關應結束活動。
- 測試有逐字標記及只有逐句標記的歌曲。左右文字分段移動，無逐字資料時依句長估算。暫停、快轉、倒退後對照播放器。不同步可調整歌詞偏移。
- 鎖定超過 30 秒後測試 App 被暫停時的過期提示。此版本只在 App 能執行時本機更新，沒有 APNs 後端。系統可能限制更新、要求重新授權或結束活動。點過期提示返回 App 重新同步。
- 有同步歌詞時點桌面小工具的封面切換專輯資訊，再點一次恢復歌詞。不同尺寸共用選擇，其他實例於下次刷新套用。

## 2.0.27 播放器轉場驗收

- iOS 18 起，點首頁收音機顯示區開啟播放器，再點頂端短桿或向下滑回首頁。從佇列進入、開機自動進入、iOS 17 及「減少動態效果」沿用一般全螢幕轉場。
- 長歌播放到中段，點小封面放大，再點歌詞鍵，快速來回十次。檢查當前句、音量、進度條和控制列。拉動歌詞後切到封面，跨過兩句再回來。確認可回到當前句，沒有回頂部再跳下來。
- 測試直式封面、方形封面、無歌詞、橫向、快速切歌、取消下滑和暫停。換歌後確認背景套用最新封面。
- 真機用相同機型、歌曲與電源模式，比較 2.0.26 和 2.0.27 的 Release 版本。在 Xcode 選 Product → Profile，分別錄製 SwiftUI 和 Animation Hitches。對照卡頓時間、長時間的 View Body 計算、主執行緒圖像處理及 SwiftUI 更新原因。記錄首次開啟及重複切換的差異。
- Apple 參考文件 https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance

## 2.0.28 首頁驗收

- 右上角顯示 LRCLIB 首頁 HTTPS 回應時間中位數和下載速率。首頁開啟時約每 30 秒重新量測，計費、低數據或低耗電模式約每 60 秒。點開看最近一次結果或重新測量。切換網路時清除舊值，斷線顯示破折號。
- 播放且未離線時，音樂來源旁顯示橘色同步燈。CD 每 4 秒一圈，暫停後保留角度。確認切到設定、全螢幕或背景會停動，開啟「減少動態效果」後兩者維持靜態。
- 以小螢幕、橫向和放大字級捲動到首頁最底，確認佇列說明與「開啟播放器」可見。兩個玻璃按鈕在獨立的底部區域。

## 2.0.29 同步狀態圖示

首頁來源標籤使用 20 pt 微型黑膠，播放時順時針每 8 秒一圈。Apple Music 使用珊瑚紅光環，Spotify 使用翡翠綠，Shazam 使用寶藍。暫停、離開首頁及開啟「減少動態效果」時停止轉動。右方橘燈與收音機內每 4 秒一圈的 CD 保留。
