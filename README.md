# AurisMUSIC

**v2.0.40（Build 48）** · iPhone 同步歌詞與外語歌詞繁中翻譯。內部專案名稱與 Scheme 保留 LyricFlow。iOS 17 起，玻璃效果需 Xcode 26 與 iOS 26。

## 2.0.40 黑膠圖片裁切

- 藝人簡介、設定預覽與黑膠播放器共用滿版裁切。唱片中央圖片多延伸 4%，封套多延伸 3%。播放器保留歌名、藝人、雙細線和軸心。一般封面和背景取色仍使用原圖。
- 背景工作會從四邊檢查白色或近白色（RGB 各通道至少 242）、透明像素（Alpha 至多 10）及純色邊條（至少 94% 的像素符合，色差至多 18）。剩餘區域小於原圖 30% 時放棄去邊。直式人像稍微向上取景，人臉定位受限於內容邊界。
- 以原圖為鍵快取黑膠用封面，藝人照沿用人像快取。切歌時會檢查圖片身分，避免過期的裁切結果覆蓋新圖。
- 離線測試可在專案根目錄執行。UIKit 可用時另外驗證 CoreGraphics 裁切與快取。

```sh
swiftc iOSApp/Services/VinylTrim.swift Tests/VinylTrimChecks.swift -o /tmp/AurisTrim && /tmp/AurisTrim
```

## 2.0.39 逐字歌詞與黑膠播放器

- 在全螢幕播放器的「⋯」或「設定 → 藝人黑膠」選擇播放器封面。預設為煙燻星砂，可改成香檳金或經典封面。黑膠區左滑下一首，右滑上一首。識歌模式沒有遠端控制。開啟「減少動態效果」後，保留靜態唱片及整行高亮。
- 等播放器確認換曲才切換唱片。唱臂歸位、舊唱片滑出、背景換色、新唱片進場、落針依序約為 150、300、120、400、250 毫秒。快速連跳會更新待進場曲目。外部播放器只回報曲目時，若回到剛才的曲目，視為往前一首，其他換曲預設向左。
- 逐字時間軸以 TextKit 排版後的字形寬度分配高亮。每個聲部獨立計時，和聲字體與上浮幅度較小，譯文維持固定。沒有可靠的字詞對應時保留整行顯示。播放校正輪詢與字幕喚醒分開，暫停或無歌詞時停止字幕排程。
- Spotify 只對已確認的下一首預載一張封面，略過隨機播放、單曲循環、低耗電和受限網路。Apple Music 的推算佇列不預載。封面解碼和藝人裁切分別使用有容量上限的記憶體快取。
- 搜尋會核對版本、專輯、藝人、兩秒內的片長誤差和時間戳順序。只有全文及時間錨點吻合，才採用未附獨立曲目身分的逐字來源。LRC 支援正負偏移與重複句重定位，TTML 支援影格、子影格、時脈及單位換算。
- 更新後首次開啟曲目時會重新驗證線上歌詞。未能取得合格版本時回到封面，保留本機保存的歌詞、鎖定選擇及單曲校正。可在播放器選單重新搜尋並選擇版本。

### Sweater Weather 回歸測試

測試只含曲目名稱與合成標記，沒有使用錄音或原曲歌詞。使用相同測試資料時，2.0.38 將偏移四秒的逐字時間軸配給單曲版，並忽略逐行來源的 +500 ms 標記。2.0.39 選到專輯版，首個測試標記從 10.5 秒校正到 10 秒。這些時間只描述測試案例。未取得使用者當時的來源回應或播放器時間紀錄，無法確定實機發生的偏移量。程式沒有寫死任何特定歌曲或秒數。

在專案根目錄可執行以下離線測試。用 Xcode 另驗證 iOS UI、旋轉裝置、長音跨行、暫停與快速切歌，並以 Instruments 檢查繪製成本。

```sh
swiftc Shared/Models/LyricModels.swift Shared/Engine/{LyricsParser,SyncClockEngine}.swift iOSApp/Services/{LyricMatch,LyricsFetcher,RegionalLyrics,LyricTranslator}.swift Tests/SweaterWeatherChecks.swift -o /tmp/AurisSync && /tmp/AurisSync
swiftc Shared/Models/LyricModels.swift Shared/Engine/WordSweep.swift iOSApp/Services/DeckMotion.swift Tests/DeckAndSweepChecks.swift -o /tmp/AurisDeck && /tmp/AurisDeck
```

## 2.0.38 合唱歌詞與單曲校正

- TTML 段落缺少開始時間時，從逐字標記推算。解析器保留巢狀文字、空格與換行。全螢幕歌詞依歌手分左右，背景和聲另起小字行，可與主唱同時亮起。點按各行會跳到該聲部開始的時間。
- 保留原文順序供整首比對。繁體顯示、翻譯補齊及快取重讀均保留聲部與時間。已驗證的舊 TTML 快取先顯示，取得相同來源且通過驗證的新版才替換。本機保存的檔案維持原樣。
- 搜尋仍可使用簡化名稱。單曲校正、喜愛、純音樂、鎖定版本及快取按來源和曲目 ID 分開。缺少穩定 ID 時使用完整歌名、藝人、專輯和四捨五入至秒的曲長。
- 舊版共用鍵沒有記錄播放來源。僅在快取通過來源驗證、完整歌名與藝人相符且曲長差距在一秒以內時，將該筆設定移到第一個符合的曲目。無法確認的舊資料保留，該曲需重新校正。
- 實機檢查可在錄音室版設定 +300 ms，現場版設定 −200 ms。切換來源並重開 App，確認校正值和純音樂標記互不影響。合唱時測試暫停、回拖與切換繁體顯示。

離線測試可在專案根目錄執行。

```sh
swiftc Shared/Models/LyricModels.swift Shared/Engine/{LyricsParser,SyncClockEngine}.swift iOSApp/Services/{ImportedLyrics,LyricMatch,LyricTranslator}.swift Tests/LyricsRolesAndKeysChecks.swift -o /tmp/AurisLyrics && /tmp/AurisLyrics
```

## 2.0.37 Spotify 藝人頁與 Apple Music 播放模式

- Spotify 模式下，主頁「藝人頁」使用目前曲目的第一位藝人 ID。優先開 Spotify App，無法開啟時前往同一位藝人的 Spotify 網頁。未取得有效 ID 時顯示「Spotify 搜尋」。切回 Apple Music 後仍使用原本的藝人連結。
- 全螢幕播放器進度條下方會顯示「Apple Music 串流模式」。這是播放來源標示，無法據此判定當下網路流量或輸出音質。受保護的離線下載也可能顯示此模式。有本機資產網址、無保護且非雲端的曲目顯示「Apple Music 本機音訊」。畫面空間足夠時會附上目錄支援的格式。
- 實機檢查請切換 Spotify 與 Apple Music，測試多人合作曲、暫停和換歌。確認進度條在直向、橫向、歌詞和封面模式下的時間與服務標籤皆可閱讀。

```sh
xcrun swiftc Shared/Models/LyricModels.swift iOSApp/Services/PlaybackPresentation.swift Tests/PlaybackPresentationChecks.swift -o /tmp/AurisPresentation && /tmp/AurisPresentation
```

## 2.0.36 首頁播放器入口與月牙修正

- 點首頁收音機上排的封面、歌名或藝人，直接進入大封面。點「即時歌詞」、字幕、翻譯或下方進度條，直接進入歌詞頁。「連結 Spotify」仍會開啟設定。
- 沒有可用歌詞時顯示封面。從字幕區開啟時，歌詞載入後自動顯示。從封面區開啟則維持封面，仍可按引號切到歌詞。橫向可在「⋯」選單切換。啟動時自動開啟與佇列的入口維持原規則。
- 外觀切換器的月牙由兩條圓弧接成一個封閉輪廓，避免在缺口處留下白色弧線。保留日蝕金邊與光暈。
- 實機驗收請來回點兩個入口，試試無歌詞、延遲載入、橫向、減少動態效果與 VoiceOver。深色模式下確認月牙缺口透明。

```sh
swiftc iOSApp/Views/PlayerEntry.swift Tests/PlayerEntryChecks.swift -o /tmp/AurisEntry && /tmp/AurisEntry
```

## 2.0.35 透明導覽與黑膠暫停動畫

- 主頁與設定保留獨立玻璃按鈕，按鈕中間可以看到捲動內容。滑到底時系統會按實際按鈕高度保留空間。
- 「設定 → 外觀 → 顯示模式」改用 136 × 52 pt 的日夜控制。日蝕使用漸淡的金色光暈和沿邊移動的星芒，保留點按、拖曳及跟隨系統。
- 黑膠辨識藝人預覽圖內建的白色或透明圓框，符合條件時裁至圓形相片邊緣。不覆寫原圖。一般照片仍採用人臉構圖。
- 播放時中央相片跟著盤面旋轉。暫停後唱臂回到右側、盤面縮至 95.5%，從全速約 0.38 秒滑停。繼續播放時從原角度加速，唱臂依曲目進度落下。此效果僅改變畫面，不延遲音樂控制。低耗電模式降至每秒 15 幀，減少動態效果時直接切換。
- 實機檢查請快速切換暫停與播放、跳轉至曲尾，並核對亮色與暗色模式的底部最後一列。用 BESTie 等圓形來源和一般團體照比對黑膠中央裁切，在日夜控制中間停留檢查光暈邊緣。

## 2.0.34 日蝕外觀切換

在「設定 → 外觀」點左側太陽切到淺色，點右側月亮切到深色。也可左右拖曳玻璃滑塊，光芒會收成金色日蝕再露出月牙。放開後才提交外觀。開啟下方「跟隨系統」就會配合 iPhone 自動切換。關閉時保留目前顏色。沿用既有的 `lf_appearance` 偏好，播放器維持固定深色。

- iOS 26 採用 SwiftUI 原生互動式 Liquid Glass。舊版改用系統材質。開啟「降低透明度」時使用實色滑塊。開啟「減少動態效果」時取消自動滑動轉場。
- 實機檢查請在設定頁快速連點、慢拖、折返和上下捲動，確認捲動不改變主題。打開「跟隨系統」後切換 iPhone 深淺色，再手動指定外觀並重新啟動。以 VoiceOver 檢查淺色、深色及跟隨系統三個操作。

在專案根目錄執行動畫參數及拖曳判定測試。

```sh
swiftc iOSApp/Views/EclipseMotion.swift Tests/EclipseMotionChecks.swift -o /tmp/AurisEclipse && /tmp/AurisEclipse
```

## 2.0.33 主頁字幕與藝人黑膠

- 首頁以歌詞起始時間換句，原文和翻譯一起上滑 0.16 秒。重複句以行號辨識，暫停和「減少動態效果」採靜態切換。播放器時間不再額外扣掉本機音訊工作階段的延遲。既有校正保留，若先前曾刻意調快，請先核對「設定 → 一般設定 → 全域歌詞延遲」。正值提前、負值延後。
- 從藝人卡右下角調色盤或「設定 → 外觀 → 藝人黑膠」即時預覽。可選經典、透明、流體、亮粉或極光，另有七種預設色及自訂選色。外觀偏好套用至所有藝人，預設為薄荷色流體。外圈播放時每 20 秒旋轉一圈。預覽會自動示範旋轉。
- 流體、亮粉與極光可感應手機傾斜與晃動，僅在可見且啟用時使用 Core Motion，不儲存或上傳動作資料。關閉「隨手機晃動」可保留播放旋轉。低耗電模式降低更新率，開啟「減少動態效果」會停止旋轉與感應。
- 實機驗收請比對手機喇叭、藍牙耳機和外部播放裝置。測試換歌、暫停、倒轉、快速連句及翻譯晚到的情況。確認滑離黑膠、開啟播放器或進入背景時停止感應，重開 App 保留自訂外觀。

在 Mac 專案根目錄執行時間、動態和圓形裁切測試。

```sh
xcrun swiftc Shared/Models/LyricModels.swift Shared/Engine/SyncClockEngine.swift iOSApp/Services/ArtistFraming.swift iOSApp/Services/VinylMotion.swift Tests/VinylAndTimingChecks.swift -o /tmp/AurisVinyl && /tmp/AurisVinyl
```

## 2.0.32 升級說明

本版僅封裝 iOS 主程式，歌詞顯示與翻譯可在「設定 → 歌詞顯示」調整。裝置個別校正值改存 App 本機，舊版共用區的數值不會自動轉移。全域、單曲與「為 CarPlay 單獨設定延遲」的設定維持原儲存方式。

## 首頁與收音機

- 自動配對使用來源回傳的歌名、藝人、曲長（誤差最多 3 秒）。無法核對時顯示專輯。僅提供 TTML 的來源須有另一份已核對歌詞佐證。舊版未核對的線上快取不再載入。本機保存的歌詞另行保留。
- 點播放器「⋯ → 歌詞錯誤，改看專輯」可記住單曲選擇。要重試請點「⋯ → 恢復這首歌的歌詞配對」。此版本將已回報的 AMILI〈麻克與林送夫〉預設為專輯模式。

- 首頁使用純文字 AurisMUSIC 字標。播放器在歌詞載入前、沒有可顯示的文字或標記純音樂時，會顯示大封面與播放控制。可從「⋯」重新搜尋歌詞。前奏和間奏仍保留歌詞畫面。

- 「藝人頁」依照播放來源開啟藝人資料。「提供者」的「查看作品」開啟目前歌曲或收錄專輯，無法確認時以藝人與歌名搜尋 Apple Music。藝人卡片已移除粉絲數。

- 底部左邊是主頁，右邊是設定。兩顆獨立按鈕在 iOS 26 使用系統玻璃樣式，舊版使用半透明材質。分享分頁已移除。
- 點「設定 → 外觀 → 收音機配色」選擇六款預設色或任意不透明顏色。選色立即套用並儲存。機身標籤跟著亮度切換黑白，按鍵與歌詞視窗使用獨立底色。要復原可點「還原預設酒紅色」。
- 點按收音機的標籤、燈號或圖示可操作隨機、播放／暫停、上一首與下一首。每顆按鍵使用獨立 UIKit 按鈕，觸控範圍包含燈號與文字。藝人卡僅調色盤按鈕可變更黑膠外觀。識歌模式無法控制環境音源。
- 點上方歌詞視窗進入播放器。直向大封面模式可從整張封面或留白處下滑回主頁。歌詞列表、播放進度條與音量條仍可正常捲動或拖曳。

## 自 v2.0.12 升級注意事項

- **Spotify 使用者請重新授權一次。** 舊版查詢部分歌詞時可能把存取權杖送至第三方。如果曾使用此功能，建議先到 Spotify 帳戶管理應用程式，撤銷當時授權的 App 存取權。更新後首次啟動會移除原有 UserDefaults 權杖。新授權存在本機 Keychain，解除綁定時刪除。Beautiful Lyrics 僅在 Spotify 模式用公開曲目 ID 嘗試匿名查詢，要求授權時略過。所有歌詞服務均不接收 Spotify 權杖。
- 使用 Spotify Premium 且有作用中的可控裝置時，點歌詞和拖動時間軸會送出跳轉，播放器回報後才更新位置。無法跳轉時有提示。識歌模式仍只能校正本機歌詞。
- Apple Music 的「目錄支援」代表該曲目 ID 的目錄資訊，實際串流音質取決於系統播放端。查不到目錄格式時仍保留播放模式。音訊波形為視覺動畫。
- 主頁保留復古收音機與藝人卡。點收音機歌詞視窗進入播放器。網路欄優先顯示 iOS 可讀取的實體介面下載速率估算，包含 Apple Music、Spotify 與其他軟體，無法拆分各自流量。介面切換、計數不可用或取樣不足時，改標「App 資料」，只計近一秒完成的歌詞、翻譯、藝人資料及圖片網路回應（1 MB = 1,000,000 bytes）。App 資料不計快取或外部音樂串流。點按可檢查累計流量與歌詞服務延遲。
- 藝人資料使用 MusicKit、iTunes、Deezer 和 Wikipedia，歌名與藝人名稱可能用於線上查詢。已有 Apple Music 權限時優先使用目錄藝人圖，取不到則依序嘗試 Wikidata 連結的 Spotify 藝人圖、YouTube 頻道預覽、同名 Deezer 圖片、維基百科及專輯封面。無法確認平台 ID 時跳過該來源。唱片中央使用裝置端 Vision 偵測照片中的臉部位置，盡量讓多人合照的臉部落在圓形內。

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

使用安裝 Xcode 的 Mac 可在專案根目錄執行下列歌詞解析與舊版資料相容測試。測試檔位於 App 來源目錄之外。

```sh
xcrun swiftc -parse-as-library Shared/Models/LyricModels.swift Shared/Engine/LyricsParser.swift iOSApp/Services/ImportedLyrics.swift Tests/ImportChecks.swift -o /tmp/AurisMUSIC-ImportChecks
/tmp/AurisMUSIC-ImportChecks
```

在 iPhone 上測試時，請確認切換封面後重新啟動 App 會保留選擇、清除快取後重新播放會復原本機歌詞。開啟及關閉隨機播放，檢查清單和系統音樂 App 的狀態是否一致。

## 外觀

在「設定 → 外觀」選擇「跟隨系統」、「淺色」或「深色」。第一次使用會跟隨 iPhone 的外觀，之後會記住你的選擇。首頁與設定一起切換，專輯封面保留原色。

## 主要功能

- 中文歌只顯示原文，略過自動翻譯與內建譯文。

- 歌詞下緣提早淡出，手動捲動時放寬可視範圍。直向歌詞右上角以三根底部對齊的小音柱顯示低、中、高頻，顏色隨專輯調整。音波不會啟動麥克風。系統音樂庫允許讀取的本機無保護音檔透過 FFT 分析（35–250 Hz、250–2000 Hz、2–15 kHz）。串流、受保護曲目與其他無法讀取的音源採用播放進度和歌詞時間模擬，並非實測頻譜。

- 支援 **Apple Music**、**Spotify** 連線播放，以及 **ShazamKit** 環境識歌模式（辨識到曲目後會自動關閉麥克風，歌快結束前再喚醒）。
- 歌詞搜尋會把曲目資料傳給 Better Lyrics、LRCLIB、網易雲、QQ 音樂、酷狗和酷我。Spotify 模式另嘗試匿名 Beautiful Lyrics。第三方介面可能因地區、授權或格式異動而失效。
- 先比對歌名、主要藝人及片長（容許 3 秒），再依片長誤差、逐字時間、內建翻譯排序。未找到誤差 1 秒內的結果時，透過 iTunes 台美日韓目錄核對相同曲目 ID，再用別名重試最多兩組。無可靠結果仍顯示專輯。可點「⋯ → 重新搜尋歌詞」略過快取。
- 全螢幕提詞機採動態封面光暈背景與 Liquid Glass 介面，支援雙語繁中翻譯、橫向分割畫面、間奏三點過場動畫，以及歌名緩停跑馬燈。
- 提供實驗性的 macOS 懸浮條目標。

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

- iOS App 預設 Bundle ID 為 `com.yehzack.lyricsflowz`。使用自己的帳號簽署時，請在 `project.yml` 設定 `DEVELOPMENT_TEAM` 和主程式的 Bundle ID。
- Spotify 串接不需要改程式碼，建置完成後直接到 App 內的「設定」填入自己的 Client ID 並登入即可。

### Windows（GitHub Actions 雲端打包）

沒有 Mac 也可以透過內建的 GitHub Actions 工作流程編譯未簽署 `.ipa`，再搭配 Sideloadly 安裝到 iPhone，詳細步驟請看專案根目錄的 `WINDOWS_BUILD_GUIDE.md`。

## 關於

- 開發者：小豆漿 YehZACK
- 聯絡信箱：yehzack0111@gmail.com

## 音樂服務圖示

Apple Music、Spotify 和 Shazam 的標誌取自 [Simple Icons](https://github.com/simple-icons/simple-icons/tree/bdb4f106a53f2468024038146b41b590200caa87/icons) 的 `applemusic.svg`、`spotify.svg` 和 `shazam.svg`。專案保留原始向量路徑，另加入配色和底板。圖庫採用 [CC0 1.0](https://github.com/simple-icons/simple-icons/blob/bdb4f106a53f2468024038146b41b590200caa87/LICENSE.md)。各品牌商標屬其權利人所有，僅用於識別所連結的服務。

## 2.0.27 播放器轉場驗收

- iOS 18 起，點首頁收音機顯示區開啟播放器，再點頂端短桿或向下滑回首頁。從佇列進入、開機自動進入、iOS 17 及「減少動態效果」沿用一般全螢幕轉場。
- 長歌播放到中段，點小封面放大，再點歌詞鍵，快速來回十次。檢查當前句、音量、進度條和控制列。拉動歌詞後切到封面，跨過兩句再回來。確認可回到當前句，沒有回頂部再跳下來。
- 測試直式封面、方形封面、無歌詞、橫向、快速切歌、取消下滑和暫停。換歌後確認背景套用最新封面。
- 真機用相同機型、歌曲與電源模式，比較 2.0.26 和 2.0.27 的 Release 版本。在 Xcode 選 Product → Profile，分別錄製 SwiftUI 和 Animation Hitches。對照卡頓時間、長時間的 View Body 計算、主執行緒圖像處理及 SwiftUI 更新原因。記錄首次開啟及重複切換的差異。
- Apple 參考文件 https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance

## 2.0.28 首頁驗收

- 右上角顯示 LRCLIB 首頁 HTTPS 回應時間中位數和下載速率。首頁開啟時約每 30 秒重新量測，計費、低數據或低耗電模式約每 60 秒。點開看最近一次結果或重新測量。切換網路時清除舊值，斷線顯示破折號。
- 播放且未離線時，音樂來源旁顯示橘色同步燈。CD 每 4 秒一圈，暫停後保留角度。確認切到設定、全螢幕或背景會停動，開啟「減少動態效果」後兩者維持靜態。
- 以小螢幕、橫向和放大字級捲動到首頁最底，確認佇列說明與「開啟播放器」可見。兩個玻璃按鈕浮在內容上方，中間沒有實色橫條。

## 2.0.29 同步狀態圖示

首頁來源標籤使用 20 pt 微型黑膠，播放時順時針每 8 秒一圈。Apple Music 使用珊瑚紅光環，Spotify 使用翡翠綠，Shazam 使用寶藍。暫停、離開首頁及開啟「減少動態效果」時停止轉動。右方橘燈與收音機內每 4 秒一圈的 CD 保留。
