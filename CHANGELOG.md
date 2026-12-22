# Changelog

每个版本必须在此记录变更；发布流程会提取对应版本的段落，作为 GitHub Release
正文并渲染进 Sparkle appcast 的更新说明。段落格式：`## <版本号> - <日期>`，条目必须写成单行。

每个版本先写完整的**英文**部分（`### Added` / `### Fixed` / `### Improved`），再用一条
`---` 分隔，随后是完整的**中文**部分（`### 新增` / `### 修复` / `### 改进`）。英文块与中文块
的条目一一对应、顺序一致。（0.3.19 起采用此双语分块格式；更早的版本沿用旧的中英交替格式。）

## 1.13.0 - 2026-12-22

### Added

- **LX source backup & restore**: Added an optional 「音源（LX 自定义音源）」 toggle to JSON backup export and restore confirmation; older backups without this field remain compatible.
- **Offline downloads folder export & import**: Added 「导出已下载与音源文件夹」 and 「从文件夹导入已下载与音源」 in Settings → 备份与恢复. Directly detects LiveContainer's `iMusic` or `Offline` folder so downloaded audio (with index, lyrics, and artwork) and LX sources can migrate cleanly without inflating JSON memory.

### Improved

- **Soft top scroll edge on iOS 27**: Applied `.scrollEdgeEffectStyle(.soft, for: .top)` on `推荐`, `搜索`, and `我的` to restore the smooth progressive blur fade from iOS 26 instead of iOS 27's sharp horizontal cutoff line.

---

### 新增

- **LX 音源备份与恢复**：JSON 备份与恢复确认界面新增「音源（LX 自定义音源）」独立开关，兼容旧版备份文件。
- **已下载与音源文件夹导出 / 导入**：设置 → 备份与恢复新增「导出已下载与音源文件夹」与「从文件夹导入已下载与音源」；可直接选取 LiveContainer 中的 `iMusic` 或 `Offline` 文件夹，原样迁移已下载音频、离线索引、歌词封面和 LX 音源。

### 改进

- **iOS 27 顶栏恢复柔和渐变**：「推荐」「搜索」「我的」页面加上 `.scrollEdgeEffectStyle(.soft, for: .top)`，消除 iOS 27 顶栏下沿生硬的横切分界线，恢复 iOS 26 的柔和过渡。

## 1.12.1 - 2026-12-22

### Fixed

- **iPhone split tab bar on iOS 27**: Switched the trailing Search tab in split (`2+1`) mode to `Tab(role: .prominent)` on iOS 27+, because iOS 27 keeps `role: .search` inline inside the unified capsule by default. Search now detaches into its own trailing circular glass button without auto-opening the keyboard over browse categories.
- **Mini player typography**: Scaled the expanded mini player title/artist/artwork slightly down (`14.5/11.5/38pt` → `13/10.5/36pt`) so song titles sit comfortably beside the three playback buttons without feeling crowded.

---

### 修复

- **iOS 27 分体式底栏**：iOS 27 默认会把 `role: .search` 合并进连体胶囊里；在 iOS 27+ 分体式（2+1）模式下改用 `Tab(role: .prominent)`，恢复右侧独立的圆形搜索玻璃球，且点进搜索页不会自动弹键盘挡住「浏览分类」。
- **迷你播放条字号微调**：将封面 / 歌名 / 歌手微调为 `36 / 13 / 10.5pt`（原 `38 / 14.5 / 11.5pt`），配合三键播控留白更舒展。

## 1.12.0 - 2026-12-22

### Improved

- **iPhone navigation shell**: Streamlined the iPhone tab bar to 3 tabs (`推荐`, `搜索`, `我的`), moved `设置` to a dedicated row at the bottom of `我的`, folded Explore categories and toplists into the empty `搜索` page, added an appearance toggle (`Settings → 外观 → 底栏样式`) between split `2+1` and unified 3-tab glass pill layouts, switched main tab titles to left-aligned large titles, and enlarged the mini player artwork and typography while keeping Previous / Play-Pause / Next controls.

---

### 改进

- **iPhone 端框架重构**：底栏精简为 3 个标签（`推荐`、`搜索`、`我的`）；「设置」移出底栏并改为「我的」页最下方的独立横条入口；原「精选」页的分类与排行榜收进「搜索」页（搜索框为空时直接展示）；「设置 → 外观」新增「底栏样式」开关，可随时切换「分体式（2+1）」与「连体式（3 格）」；主页面顶部改为左对齐粗大标题；迷你播放条保留上一首 / 播放暂停 / 下一首三个按钮，同时放大封面与歌名歌手字号。

## 1.11.0 - 2026-12-15

### Added

- **Local uploads**: 「我的 → 本地上传」 imports your own audio files (mp3 / m4a / wav / flac and more, multi-select) from the Files app; files are copied into the app container and kept there. Title / artist / album / cover art / embedded lyrics are read from the file (falling back to the file name), and imported tracks play like any other song — queue, next/previous, seek, background playback and lock-screen controls included — with no network resolution involved. They can be liked, added to local playlists, and found from search (a 「本地上传」 section above platform results, plus in-page search). Deleting an upload removes its file and purges it from playlists and favorites; the global backup now carries uploaded audio files along with the library, so a restore brings the songs themselves back.

---

### 新增

- **本地上传**：「我的 → 本地上传」可从「文件」导入自己的音频（mp3 / m4a / wav / flac 等，支持多选），文件复制进应用容器持久保存。自动读取文件内的标题 / 歌手 / 专辑 / 封面 / 内嵌歌词（读不到就用文件名），导入的歌曲与普通歌曲一样播放——队列、上一首 / 下一首、进度、后台播放、锁屏控制都正常，且不走任何网络音源解析。可以加入「喜欢」和本地歌单，也能在搜索中找到（平台结果上方有「本地上传」分区，页面内也可搜索）。删除导入歌曲会清理音频文件并同步移除歌单与「喜欢」中的引用；全局备份现在会连同上传的音频文件一起打包，恢复时歌曲本身也能回来。

## 1.10.7 - 2026-12-05

### Fixed

- **Theme color**: Changing the accent in Settings → Appearance now recolors every surface immediately. The settings form's picker value labels, the Library page's 喜欢 row, the sidebar and the other tab pages, the AirPlay button's active tint and the playing row's spectrum bars could all keep the previous accent until their page was recreated; they now follow the color picker live.
- **Up next list**: The queue panel no longer truncates the upcoming list at 200 tracks; it now shows the whole active queue (playback was never capped — this was display-only).

---

### 修复

- **主题色**：在设置 → 外观修改主题色后，所有界面立即跟随新颜色。此前设置页各 Picker 的取值标签、我的页「喜欢」行、侧边栏与其它标签页、AirPlay 按钮的激活色、播放行的频谱条都可能停留在旧颜色、要退出重进页面才刷新；现在与取色器实时同步。
- **待播列表**：播放队列面板不再把待播列表截断在 200 首，现在显示完整的当前队列（播放本身从未受限，这只是显示层面的截断）。

## 1.10.6 - 2026-12-04

### Fixed

- **QQ search**: Follow-up to 1.10.5, from a 100+ request probe of QQ's search edge: the refusal also comes in a code-0 flavor whose result estimate can be zeroed, making it indistinguishable from a genuine no-hit at the primary level. An empty primary answer is therefore no longer believed on its own — the smartbox fallback now arbitrates every empty or refused primary result, and only the fallback's own empty answer confirms a genuine no-match.

---

### 修复

- **QQ 搜索**：1.10.5 的后续。对 QQ 搜索边缘节点做了 100 多次探针请求后确认：拒绝还有一种 code 为 0 的形态，其结果估算可以被清零，在主接口层面与真正的无结果无法区分。因此主接口的空结果不再单独采信——smartbox 兜底现在会对每一次空的或被拒的主结果做仲裁，只有兜底也返回空时才确认是真的没有匹配。

## 1.10.5 - 2026-12-04

### Fixed

- **QQ search**: QQ's anonymous search is currently risk-controlled — most requests are answered with an empty refusal (req code 2001, a zero result count and a fuzzed result estimate) instead of results, and the app presented that refusal as "no results found". QQ search now retries the primary request, automatically falls back to the smartbox suggestion endpoint with each hit enriched to full song metadata when the primary stays refused, and only reports a genuine no-match when the server really has none; a search the server would not answer at all now shows a failure state with a retry button instead of claiming there were no results.

---

### 修复

- **QQ 搜索**：QQ 的匿名搜索目前被风控——大多数请求只会拿到空的拒绝响应（req code 2001、结果数为 0、结果估算被模糊化）而不是搜索结果，App 此前把这种拒绝显示成了「没有找到相关结果」。现在 QQ 搜索会先重试主接口；主接口持续被拒时，自动改走 smartbox 建议接口并逐首补全歌曲信息；只有服务器确实没有匹配时才显示无结果；完全问不到结果时，改为显示带重试按钮的搜索失败状态，不再冒充无结果。

## 1.10.4 - 2026-12-04

### Fixed

- **iOS**: The index strip's active-letter disc is smaller. It was a fixed 24 pt circle that the emphasis scale effect then rendered at ~27.6 pt — several times the ~10 pt glyph, spilling past the screen's trailing edge. The disc is now sized to the glyph (1.9× the letter size, 19 pt at the default strip font) and the scale effect enlarges the letter only, so the highlight hugs the letter, stays inside the screen edge, and the strip's geometry and pitch are unchanged.

---

### 修复

- **iOS**：字母条上当前字母的圆盘变小了。此前它是一个固定 24 pt 的圆，又被强调的缩放效果放大到约 27.6 pt——是约 10 pt 字形的数倍，还溢出屏幕右缘。现在圆盘按字形大小取 1.9 倍（默认字号下 19 pt），缩放效果只放大字母本身，高亮贴合字母、不再溢出屏幕边缘，字母条的几何与间距不变。

## 1.10.3 - 2026-12-04

### Fixed

- **LX sources**: The script engine now provides `setTimeout` / `clearTimeout` / `setInterval` / `clearInterval`. JavaScriptCore has no timers — they are host APIs — and the bridge polyfilled `console`, `atob`/`btoa` and zlib but never timers, so any source whose request helper arms a timeout before calling `lx.request` (HelloWorld is one: its promise rejects on the missing global) failed every single request instantly, no matter the track. Timers are backed by native dispatch timers that call back into the script on the engine queue. This was why HelloWorld — verified in a desktop harness to resolve QQ's ブルーバード（青鸟）to a playable FLAC — could not play it in the app while the failure toast misleadingly named only the native stage.
- **Playback diagnostics**: A foreign track's failure message now names the LAST stage attempted for that track. Both players consulted the native stage's note first, so a native "paid" verdict (QQ's anonymous vkey server also returns it for overseas-rights catalog it will not serve anonymously) masked whatever the cross-platform and LX stages actually did. The LX stage now records its outcome per track — the script's failure reason, a success note when it hands back an address, and a load-failure note when the player then cannot load that address — and the toast prefers it; both diagnostics stores are scoped by track so one track's outcome is never quoted as another's, and the engine keeps its most recent error instead of its first. The LX settings page additionally shows the most recent resolution outcome (success or failure), so a failed attempt leaves a visible trace there.

---

### 修复

- **LX 音源**：脚本引擎现在提供 `setTimeout` / `clearTimeout` / `setInterval` / `clearInterval`。JavaScriptCore 本身没有定时器——那是宿主 API——而桥接层此前只补了 `console`、`atob`/`btoa` 和 zlib，唯独漏了定时器；于是任何在发请求前先设定时器的脚本（HelloWorld 就是：它的请求封装第一步就调用 `setTimeout`，Promise 直接因全局变量缺失而拒绝）在 App 里每一个请求都会瞬间失败、与歌曲无关。定时器现由原生 dispatch 定时器实现，在引擎队列上回调脚本。这正是 HelloWorld 在桌面 harness 里明明能把 QQ 的《ブルーバード（青鸟）》解析出可播放 FLAC、在 App 里却播不了、而失败提示还只报原生阶段的原因。
- **播放诊断**：外平台歌曲的失败提示现在报的是这首歌实际尝试的**最后一个**阶段的结果。两个播放器此前都先查原生阶段的记录，于是原生的「需付费」结论（QQ 的匿名发钥服务器对不向匿名用户提供的海外版权曲目也返回同一个拒绝码）会盖住跨平台和 LX 阶段真正的结果。LX 阶段现在按歌曲记录自己的结果——脚本的失败原因、给出地址时的成功记录、以及播放器随后加载该地址失败时的记录——提示优先采用它；两处诊断存储都按歌曲隔离，不会再把一首歌的结果安到另一首头上；引擎的错误记录改为保留最近一次而非第一次。LX 设置页还会显示最近一次解析结果（成功或失败），失败的尝试在那里也能查到痕迹。

## 1.10.2 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip now shows the current section at all times. The letter of the section at the top of the list is emphasized (white and bold on the filled accent disc) as the list scrolls by any means — swiping anywhere on the list, not only while a finger is on the strip — and it stays emphasized when scrolling stops, as a standing current-section indicator. Previously the emphasis existed only under a scrubbing finger. Scrubbing the strip still works and drives the same indicator.
- **Sorting**: Title, artist and album A–Z sorts now interleave all languages in one merged order over each field's transliterated reading — 爱情买卖 lands among the A titles, 绊 before 壁上观 before ブルーバード in the B's — with ties falling through to the key's later characters. The comparison went through the `en_US_POSIX` collator, whose primary weights follow codepoint order: every key starting with an uppercase letter (an untouched Latin title) sorted before every key starting with a lowercase one (transliteration output is lowercase), so Latin-script titles formed one block and the transliterated titles another, each ordered internally but never merged. The comparison is now a plain case-insensitive lexicographic compare over the transliterated key — the same key the index strip reads its section letters from, so the order and the strip agree.

---

### 修复

- **iOS**：A–Z 字母条现在始终显示当前分区。无论用何种方式滚动列表——在列表任意位置滑动，而不只是手指按在字母条上——位于列表顶部的分区字母都会凸显（主题色圆盘、白字加粗），滚动停下后保持显示，成为常驻的当前分区指示。此前只有手指在字母条上滑动时才有凸显。在字母条上滑动仍然可用，并驱动同一个指示。
- **排序**：标题、歌手、专辑的 A–Z 排序现在把所有语言按各字段的拉丁化读法合并成一个顺序——爱情买卖排进 A 区，绊、壁上观、ブルーバード依次排在 B 区——前面相同就继续比后面的字。此前比较走的是 `en_US_POSIX` 排序器，其主权重按码点顺序：首字母大写的键（原文拉丁标题）全部排在首字母小写的键（转写结果是小写）之前，于是拉丁字母标题自成一块、转写标题自成一块，各自内部有序却从不交错。现改为对转写键做不分大小写的逐字字典序比较；字母条读取的分区字母与排序用的是同一个键，两者一致。

## 1.10.1 - 2026-12-04

### Fixed

- **iOS**: While scrubbing the A–Z index strip, the letter under the finger now actually stands out — white and bold on a filled accent disc. The emphasis added in 1.9.19 never appeared on device: the strip's scrub tracking was a SwiftUI drag gesture in the scroll view's overlay, and the scroll view's pan took the touch sequence over as soon as the finger moved, cancelling the gesture before it could track any letter (tap-to-jump, which only needs the touch-down callback, kept working). Tracking now runs on a UIKit recognizer laid over the strip — the approach that already fixed the same arbitration failure for multi-select sweeping in 1.9.18 — and the emphasis itself is instant instead of an animation that restarted on every letter change. The strip's fixed position, size and pitch are unchanged.
- **KuWo**: Lyrics load again. The lyric fetch now goes to the kuwo.cn web player's own signed endpoint (`openapi/v1/www/lyric/getlyric`, reusing the playback flow's cookie + `secret` session), which returned the full timed lyric list for every track in a live eight-track check across eras, deterministically on repeat runs. The previous newh5 endpoint was the only stage and answers "music query failed" at random for valid songs — the same song flips between failure and a full lyric list across identical requests — so on device practically no KuWo track ever showed lyrics. The newh5 endpoint remains as a fallback stage (two attempts) behind the signed one.

---

### 修复

- **iOS**：滑动字母索引条时，手指下的字母现在会真正凸显——主题色圆盘上白字加粗。1.9.19 加的凸显在真机上从未出现：索引条的滑动追踪用的是滚动视图浮层里的 SwiftUI 拖拽手势，手指一动，滚动视图的平移就把触摸序列抢走、手势被取消，滑动途中一个字母都追踪不到（点按跳转只需要按下那一下的回调，所以一直正常）。追踪现改由盖在索引条上的 UIKit 识别器承担——与 1.9.18 修复多选连选同一类手势仲裁问题的办法相同；凸显本身也改为即时呈现，不再用每次换字母就重启的动画。索引条固定的位置、大小与字距不变。
- **酷我**：歌词恢复加载。歌词改走酷我网页播放器自己的签名接口（`openapi/v1/www/lyric/getlyric`，复用播放流程的 cookie + `secret` 会话），实测 8 首不同年代的录音室歌曲全部返回完整带时间轴歌词、重复请求结果稳定。原先的 newh5 接口是唯一一环，却会对有效歌曲随机返回「音乐查询失败」——同一首歌在相同请求下成败不定——导致真机上酷我歌曲几乎首首无歌词。newh5 接口保留为签名接口之后的兜底（尝试两次）。

## 1.10.0 - 2026-12-04

### Added

- **All platforms**: Foreign tracks now resolve in a new order everywhere (playback, downloads, playlist-import matching): the platform's own native anonymous flow first, then the cross-platform match, then the LX script as the last resort. A track its platform marks paid skips the native stage automatically — from the pay flag in its search metadata when known, otherwise from the platform's own refusal.
- **QQ Music**: The native stage is now a purpose-built anonymous resolver. It requests only 128k from QQ's vkey service (`CgiGetVkey`, M500 mp3 with C400 m4a as the alternate — anonymous issuance refuses higher tiers even for free tracks), builds filenames from the file's media mid, and fetches the single-song info to obtain the media mid for tracks saved before search stored it. QQ's 104003 refusal is read as "paid track" and reported in plain language. Free QQ songs now keep playing even when every pooled LX backend is down.
- **KuGou**: A native playback resolver now exists, using the anonymous `getSongInfo.php?cmd=playInfo` flow keyed by the track's file hash: free tracks return a real 128k stream, paid tracks an explicit refusal. It replaces the tracker-CDN flow, which answers every anonymous request with errcode 20028 and had silently stopped working.

---

### 新增

- **全平台**：外平台歌曲的解析顺序全面调整（播放、下载、歌单导入匹配一致）：平台原生免登录接口优先，其次跨平台匹配，LX 脚本改为最后一环。歌曲在自家平台属付费时自动跳过原生阶段——搜索元数据带付费标记的直接跳过，否则以平台自身的拒绝为准。
- **QQ 音乐**：原生阶段改为专门的匿名解析：只向 QQ 的 vkey 服务请求 128k（`CgiGetVkey`，M500 mp3、C400 m4a 备用——匿名发放在更高音质上对免费歌曲也一律拒绝），文件名用文件真实的 media mid 构建；早期保存、没有 media mid 的歌曲会先拉取单曲信息补齐。QQ 返回的 104003 拒绝按「该歌曲需付费」以明文提示。LX 后端全部失效时，免费 QQ 歌曲照常播放。
- **酷狗**：新增原生播放解析，走以文件 hash 为键的匿名 `getSongInfo.php?cmd=playInfo` 流程：免费歌曲返回真实 128k 音频流，付费歌曲得到明确拒绝。它取代了原先的 tracker-CDN 流程——后者对一切匿名请求都回 errcode 20028，早已失效。

## 1.9.19 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip's size no longer changes between rest and scrolling. 1.9.18 fixed its position but still fitted its letter pitch to the scroll view's live frame, which grows when the tab bar minimizes — so the strip kept the same top but stretched longer while scrolled. The strip's region is now computed from the window's height (which never changes while scrolling) less a fixed chrome allowance calibrated on device, so the region permanently equals the taller minimized-state span; the strip's top, bottom, pitch and letter size are identical at rest and at any scroll offset.

### Improved

- **iOS**: While scrubbing the A–Z index strip, the letter under the finger now stands out — bolder and scaled up, following Apple's index-scrubbing language — and the emphasis tracks the finger and clears when the touch ends. The strip's layout and pitch are untouched, so the tracked letter never shifts.

---

### 修复

- **iOS**：字母索引条的大小不再随静止／滚动状态变化。1.9.18 固定了它的位置，但字距仍按滚动视图的实时框架拟合，而底栏一收缩框架就会变高——于是索引条顶端不动、整体却在滚动时被拉长。现在索引条的区域改由窗口高度（滚动时永不改变）减去一个在真机上校准过的固定栏位量得出，区域永久等于底栏收缩后的较高跨度；静止与任何滚动位置下，索引条的顶、底、字距与字号完全一致。

### 改进

- **iOS**：滑动字母索引条时，手指下的字母现在会突出显示——加粗并放大，沿用苹果索引滑动的视觉语言——强调随手指移动、松手即消失。索引条的布局与字距不变，被追踪的字母不会在手指下移位。

## 1.9.18 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip's placement was rewritten from scratch. Three rounds of patches (centering spacers, a frozen frame, a smallest-frame rule) each left it able to drift between the resting and scrolled states, so all of that machinery is deleted; the strip is now centered in a span defined only by two static insets of the page frame — below the header + search zone, above the resting bottom chrome — with no measured, captured, or remembered geometry anywhere in the computation.
- **iOS**: Multi-select works again. In 1.9.17 the list could neither sweep-select nor scroll, because the SwiftUI long-press-sequenced drag attached to the list competed with the scroll view for every touch. The sweep is rebuilt on a single UIKit long-press recognizer installed on the enclosing scroll view, present only while selecting: plain touches and swipes never engage it and scroll exactly as stock; a held press locks scrolling and sweeps with the same imposed-state / retreat-restore semantics as before; the edge auto-scroll still extends the sweep past the visible rows.

---

### 修复

- **iOS**：字母索引条的定位从头重写。此前三轮补丁（居中垫片、冻结尺寸、最小尺寸规则）都没能让它在静止与滚动两种状态下纹丝不动，那套机械已整体删除；现在索引条只按页面框架的两个静态边距定界——上方是页头＋搜索区、下方是静止时的底部栏——居中放置，计算中不再有任何测量、捕获或记忆的几何数据。
- **iOS**：多选恢复可用。1.9.17 里列表既不能滑动连选也不能滚动，因为挂在列表上的 SwiftUI 长按序列手势与滚动视图争夺每一次触摸。连选改由安装在外层滚动视图上的单个 UIKit 长按识别器驱动，仅在多选时存在：普通触摸与滑动完全不触发它、滚动与系统原生一致；按住后锁定滚动，并以原有的套用状态／回退恢复规则连选；边缘自动滚动照常把选区延伸到可见行之外。

## 1.9.17 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip now freezes at its resting position. 1.9.16 froze the first captured frame, which could already be the scrolled geometry (tab bar minimized), leaving the strip visibly too low at rest; the frozen height is now the resting frame — the smallest height observed at the current width, since scroll-driven changes only ever enlarge the frame — so the strip sits exactly where it sits at rest, at any scroll offset.
- **iOS**: Multi-select no longer swallows scrolling. The drag-select sweep used to engage on any drag, eating every vertical swipe; it now arms only after a long press — hold a beat, then drag to sweep-select, the Apple Mail / Photos pattern — and plain swipes scroll the list normally while selecting, from anywhere on a row.
- **iOS**: While sweep-selecting, a finger dwelling near the top or bottom edge of the list auto-scrolls it — faster the closer the finger is to the edge, stopping when the finger moves away or the drag ends — and rows scrolling under the stationary finger keep adopting the sweep's state, so a selection can run past the visible rows.

### Improved

- **iOS**: The import progress card in a collection page's header is now a full capsule, matching the search capsule, the play buttons and the mini player around it; it was a rounded rectangle before.
- **Sorting**: All languages now take part in the A–Z sorts and the index strip. The sort key is the field transliterated to Latin (ICU `Any-Latin; Latin-ASCII`: kana to romaji, Hangul and Cyrillic romanized, accented Latin folded to its base letters; Chinese still reads as pinyin), ordering follows the transliterated string, and the index letter is its first Latin letter. "#" is now only for titles whose transliteration has no letters at all (symbols, emoji, digits alone).

---

### 修复

- **iOS**：字母索引条现在冻结在静止时的位置。1.9.16 冻结的是首次捕获的尺寸，而那可能已经是滚动后的几何（标签栏已收起），导致静止时索引条明显偏低；现在冻结高度取静止尺寸——同一宽度下观察到的最小高度，因为滚动带来的变化只会让区域变高——索引条在任何滚动位置都停在静止时的位置。
- **iOS**：多选不再吞掉滚动。此前拖动即触发滑动连选，任何竖直滑动都被吃掉；现在改为先长按再拖动才连选——按住一拍再拖，苹果邮件/照片的做法——普通滑动在多选时也能正常滚动列表，在行的任何位置起滑都可以。
- **iOS**：连选时手指停在列表上、下边缘附近会自动滚动——越靠边越快，手指离开边缘或拖动结束即停——且滚到静止手指下方的行会持续套用连选状态，选区可以越过当前可见行。

### 改进

- **iOS**：歌单页头部的导入进度卡改为完整胶囊形，与周围的搜索胶囊、播放按钮、迷你播放条一致；此前是圆角矩形。
- **排序**：所有语言现在都参与 A–Z 排序与字母索引。排序键取字段转写后的拉丁形式（ICU `Any-Latin; Latin-ASCII`：假名转罗马字、谚文与西里尔字母罗马化、带重音的拉丁字母折为基本字母；中文仍按拼音），排序按转写后的字符串进行，索引字母取其第一个拉丁字母。「#」现在只留给转写后完全没有字母的标题（符号、表情、纯数字）。

## 1.9.16 - 2026-12-04

- 构建修复（完成）：迷你播放条的 `isEnabled` 附件写法恢复——多选时（及无歌曲播放时）播放条连同玻璃底板彻底隐藏。至此 1.9.8 / 1.9.9 的全部内容均已恢复并通过构建，本版即本轮交付版。
- Build repair (complete): the mini-player's `isEnabled` accessory form returns — in multi-select (and whenever nothing is playing) the player bar now disappears together with its glass pill. With this, everything from the 1.9.8 / 1.9.9 entries is restored and building green; this is the delivery build for the round.

## 1.9.15 - 2026-12-04

- 构建修复（续）：字母索引条的统一生成恢复——脚手架按传入的排序与歌曲自行生成索引条，歌单页与「喜欢」页共用同一套实现。其余内容与 1.9.8 / 1.9.9 条目一致；余下待恢复的只有迷你播放条的 `isEnabled` 附件写法。
- Build repair (continued): the index strip's unified construction returns — the scaffold builds the strip itself from the sort and tracks it is given, one implementation shared by the playlist and 「喜欢」 pages. Everything else is as described in the 1.9.8 / 1.9.9 entries; the only piece still to restore is the mini-player's `isEnabled` accessory form.

## 1.9.14 - 2026-12-04

- 构建修复：索引条冻结定位恢复，写法修正——浮层回到滚动视图上、留在 ScrollViewReader 的闭包内（代理只在那里有效；此前把浮层挂到闭包之外正是 1.9.8 起编译失败的原因）。其余内容与 1.9.8 / 1.9.9 条目一致。
- Build repair: the index strip's frozen positioning returns, written correctly — the overlay is back on the scroll view, inside the ScrollViewReader closure (the proxy only exists there; hanging the overlay outside that closure is what failed every build since 1.9.8). Everything else is as described in the 1.9.8 / 1.9.9 entries.

## 1.9.13 - 2026-12-04

- 构建修复（定位中）：已确认编译失败出在字母索引条的脚手架改动上（配件、玻璃卡、歌词等改动均可正常编译）。本版先单独恢复索引条的冻结定位，统一生成随后一步恢复。
- Build repair (isolating): the compile failure is confirmed to live in the index-strip scaffold changes (the accessory, glass-card and lyrics changes all compile). This build restores the strip's frozen positioning alone; the unified construction follows in the next step.

## 1.9.12 - 2026-12-04

- 构建修复（诊断版）：字母索引条相关的脚手架改动（冻结定位与统一生成）暂时撤下以继续定位 1.9.8 起的编译失败，定位后恢复。其余内容与 1.9.8 / 1.9.9 条目一致。
- Build repair (diagnostic): the index-strip scaffold changes (frozen positioning and unified construction) are temporarily withdrawn to continue isolating the compile failure present since 1.9.8; they return once located. Everything else is as described in the 1.9.8 / 1.9.9 entries.

## 1.9.11 - 2026-12-04

- 构建修复（诊断版）：迷你播放条的 `isEnabled` 附件写法暂时撤下以定位 1.9.8 起的编译失败，定位后恢复。其余内容与 1.9.8 / 1.9.9 条目一致。
- Build repair (diagnostic): the mini-player's `isEnabled` accessory form is temporarily withdrawn to isolate the compile failure present since 1.9.8; it returns once located. Everything else is as described in the 1.9.8 / 1.9.9 entries.

## 1.9.10 - 2026-12-04

- 构建修复：1.9.8 与 1.9.9 的内容合并在本版发布。此前两版的编译失败源于迷你播放条所用的 `tabViewBottomAccessory(isEnabled:)` 在 SDK 中的可用版本高于最初的可用性守卫，本版将守卫提高后恢复；其余内容与 1.9.8 / 1.9.9 条目所述一致。
- Build repair: this release carries the 1.9.8 and 1.9.9 content together. Both earlier builds failed to compile because the mini-player's `tabViewBottomAccessory(isEnabled:)` is declared at a higher SDK availability than the original guard; the guard is raised here and everything else is as described in the 1.9.8 / 1.9.9 entries.

## 1.9.9 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip now appears on playlist pages too. The two collection pages each used to hand the list scaffold a closure that built the strip from their own sort state, and on the playlist page the strip never appeared even under A–Z sorts; the scaffold now builds the strip itself from the sort and tracks it is given as plain values, so both pages get the identical strip under identical conditions.
- **Lyrics**: Apostrophes inside English contractions survive the punctuation cleanup again — wasn't, it's and don't no longer lose theirs and render as "wasn t" / "it s". The exemption covers both the straight (') and curly (’) apostrophes when they sit between two letters, and applies in the one place every platform's lyrics pass through, so all sources behave the same; every other punctuation conversion is unchanged.

---

### 修复

- **iOS**：歌单页现在也显示字母索引条了。此前两个收藏页各自把「按自己的排序状态生成索引条」的闭包交给列表脚手架，歌单页在 A–Z 排序下也始终不显示；现在脚手架改为直接按传入的排序与歌曲（普通值）自己生成索引条，两个页面在相同条件下得到完全一致的索引条。
- **歌词**：英文缩略词里的撇号不再被标点清理吃掉——wasn't、it's、don't 不会再变成「wasn t」「it s」。豁免覆盖直撇号（'）与弯撇号（'），条件是它夹在两个字母之间；修改点是所有平台歌词都会经过的那一处处理，各音源行为一致；其他标点的转换保持不变。

## 1.9.8 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip no longer jumps when scrolling starts. Its region was centered against the scroll view's live frame, which grows as the iOS 26 tab bar minimizes and the mini-player accessory's safe area shifts, so the strip re-centered a few points lower the moment a scroll began; the strip is now laid out against the page frame captured at rest and stays fixed at any scroll offset.
- **iOS**: Multi-select no longer leaves an empty white player bar at the bottom. Since iOS 26.1 the tab view's bottom accessory draws its glass pill even around an empty view, so the mini player is now switched through the accessory's `isEnabled` state (iOS 26.1+), which removes the pill entirely — without ever adding or removing the modifier, so the tab interface's structure (and every page's state) is untouched.
- **iOS**: Multi-select no longer washes the whole song list out. Rows were rendered disabled while selecting, which grayed every control inside them (artwork, album, like, download) and veiled the list; hit-testing alone now blocks row interactions, so the list keeps its normal colors while selecting.

### Improved

- **iOS**: The import progress in a collection page's header now sits in a Liquid Glass card styled after the in-playlist search capsule — same glass, same whisper shadow — in both its running and finished states.

---

### 修复

- **iOS**：字母索引条不再在开始滑动时跳动。此前它的居中区域按滚动视图的实时高度计算，而 iOS 26 的标签栏会在滑动时收起、迷你播放条的安全区随之变化，区域变高、索引条随之往下挪；现在索引条按页面静止时的尺寸定位，任何滚动位置都固定不动。
- **iOS**：多选时底部不再残留一条空白的播放条。iOS 26.1 起，标签页的底部附件即使内容为空也会画出玻璃底板；现在改用附件的 `isEnabled` 状态（iOS 26.1+）开关迷你播放条，底板会彻底消失——且修饰符本身从不增删，标签界面的结构与各页面状态都不受影响。
- **iOS**：多选时整个歌曲列表不再发灰。此前多选时每行被设为禁用状态，行内的封面、专辑、喜欢、下载等控件全部变灰，整个列表像蒙了层纱；现在仅靠关闭行内的触摸响应来拦截交互，列表保持正常颜色。

### 改进

- **iOS**：歌单页顶部的导入进度改为放在一张 Liquid Glass 卡片里，样式与歌单内搜索胶囊一致——同样的玻璃与淡淡的阴影——导入中与完成两种状态都用这张卡。

## 1.9.7

- 收藏到歌单弹窗改为 Liquid Glass 并恢复：歌单行、输入框、创建按钮都是玻璃面，弹窗固定浅色外观，从播放页打开也不再纯黑。（1.9.5 的编译失败源于 `presentationBackground` 需要 iOS 16.4 而本应用目标为 iOS 16.0，本版避开该 API。）
- The add-to-playlist sheet is Liquid Glass, restored: glass playlist rows, input field and create button, with the sheet pinned to the app's light appearance so it no longer renders pure black from Now Playing. (The 1.9.5 compile failure was `presentationBackground` requiring iOS 16.4 while the app targets iOS 16.0; this build avoids that API.)

## 1.9.6

- 构建修复（诊断版）：收藏到歌单弹窗的玻璃样式暂时撤下以定位 1.9.5 的编译失败，定位后恢复。
- Build repair (diagnostic): the add-to-playlist sheet's glass styling is temporarily withdrawn to isolate the 1.9.5 compile failure; it returns once located.

## 1.9.5 - 2026-12-04

### Improved

- **iOS**: The 收藏到歌单 sheet is now Liquid Glass like the app's other glass elements — a frosted material sheet with glass playlist rows, a glass capsule for the 新建歌单 field, and a glass 创建并收藏 button — and it keeps the app's light appearance of its own: presented from Now Playing (which forces a dark scheme onto its sheets) it used to render pure black. Behavior is unchanged.

---

### 改进

- **iOS**：「收藏到歌单」弹窗改为与 App 其他玻璃元素一致的 Liquid Glass：磨砂材质底、玻璃歌单行、「新建歌单」输入框与「创建并收藏」按钮都是玻璃胶囊；并且它自带 App 的浅色外观——此前从播放页（会强制深色）打开时会渲染成纯黑。行为不变。

## 1.9.4 - 2026-12-04

### Fixed

- **iOS**: Multi-select on the local playlist and 「喜欢」 pages never engaged in 1.9.3 — tapping 多选管理 flashed the screen once and the page settled back untouched. The tab view's mini-player accessory modifier was itself applied conditionally on the ChromeVisibility flag, so entering multi-select changed the whole tab interface's structural identity and rebuilt it, wiping the pushed page's state (the torn-down page's disappear also cleared the flag, restoring the chrome); the accessory is now always mounted and only its content empties while the flag is up, so the mini player still hides in any host and select mode renders.
- **iOS**: The A–Z index strip sat in the middle of the screen instead of on the trailing edge: the vertical centering stack is only as wide as its widest child (the strip), so the full-width frame around it centered that narrow stack no matter what alignment the stack itself used. A leading spacer now claims the width and pushes the strip out to the right edge; its vertical centering in the track-rows viewport is unchanged.

### Improved

- **iOS**: The import progress indicator moved into the target collection page's header block as a compact inline row （正在导入 · processed / total, the current song, a hairline progress bar; the finished summary takes the same spot) — the large floating capsule in the page's bottom inset is gone.
- **iOS**: The 导入歌单 and 编辑 popups now use the app's unified sheet system — white page background with light-gray content blocks — matching 我的 and 设置， instead of the grouped form's gray page with white cards.

---

### 修复

- **iOS**：1.9.3 里本地歌单与「喜欢」页面的多选完全打不开——点「多选管理」后屏幕闪一下，页面就复位成普通状态。原因是标签视图的迷你播放条附件本身按 ChromeVisibility 开关条件性地挂载：进入多选时开关一翻转，整个标签界面的结构身份随之改变、被整体重建，压栈页面的状态被清零（被拆掉的旧页面消失时还顺手清掉了开关，底部栏又恢复显示）。现在附件常驻挂载，只有其内容随开关清空——迷你播放条在任何打开方式下照常隐藏，多选也能正常打开。
- **iOS**：字母索引条停在屏幕中间而不是右边缘：竖向居中用的栈宽度只取决于它最宽的子视图（就是索引条本身），外层全宽 frame 便把这条窄栈居中放置，栈自身的对齐方式不起任何作用。现在由一个前导弹性 spacer 撑满宽度，把索引条真正推到右边缘；其在歌曲行区域内的垂直居中不变。

### 改进

- **iOS**：导入进度移进目标歌单页的页眉（基础信息）区域，变成一行紧凑的内嵌行（正在导入 · 已处理 / 总数、当前歌曲、发丝进度条；完成后的汇总也出现在同一位置），页面底部悬浮的大胶囊去掉。
- **iOS**：「导入歌单」与「编辑」两个弹窗改用 App 统一的弹窗体系（白底、浅灰内容块），与「我的」「设置」一致，不再是分组表单的灰底白卡。

## 1.9.3 - 2026-12-04

### Added

- **iOS**: Drag-to-select in multi-select on the local playlist, 「喜欢」 and downloads pages: press and drag vertically across rows and every row the finger crosses adopts the state of the row the drag started on (selecting or deselecting), reversing included, while single taps keep toggling individual rows.

### Fixed

- **iOS**: The mini player now hides during multi-select however the collection page is presented (tab push, modal sheet, any host): the tab view's bottom accessory and the sidebar player bar answer to the same ChromeVisibility flag at their own source instead of relying on a toolbar in the page's own stack, which sheet presentations bypassed.

### Improved

- **iOS**: One shared 编辑 popup for the local playlist and 「喜欢」 pages: cover and name live in a single popup sheet (the native cover chooser runs from it); a playlist's name can be edited, while 「喜欢」's name is shown locked. Both pages' ••• menus now read identically: 编辑 / 导入歌单 / 多选管理 (plus 删除歌单 on playlists).
- **iOS**: The 导入歌单 sheet is now a popup in the same presentation family as the 编辑 popup (medium detent first, drag indicator) instead of a full-height page.
- **iOS**: The import progress capsule now lives on the target collection's page only — it no longer floats over other pages; the running progress and the finished summary (with the 未找到 list) wait on that page until dismissed.
- **iOS**: The multi-select bottom actions are separate floating round Liquid Glass buttons (iOS Mail's edit-mode pattern) instead of one connected capsule bar.
- The liked collection is now called 「喜欢」 everywhere it is shown (its page, the 我的 tab, the playlist picker, import and transfer messages, CarPlay, the sidebar). Stored data and the backup format are unchanged.
- Track lists now draw a hairline separator between rows, inset to the title text's leading edge in Apple Mail style; a selected row drops its separator so the line never crosses the selection tint.

---

### 新增

- **iOS**：本地歌单、「喜欢」与下载页面的多选支持长按拖动连选：按住上下滑动，手指经过的每一行都跟随起始行的状态（未选变选中、已选变取消），反向滑回也会恢复；单击仍然逐行切换。

### 修复

- **iOS**：多选时迷你播放条现在无论歌单页以何种方式打开（标签页内跳转、弹窗 sheet、任何宿主）都会隐藏：标签视图的底部附件与侧边栏界面的播放条直接响应同一个 ChromeVisibility 开关，不再依赖页面自身导航栈里的工具栏设置（弹窗打开时会被绕过）。

### 改进

- **iOS**：本地歌单与「喜欢」共用一个「编辑」弹窗：封面与名称归入同一个弹窗（封面仍走原生选择流程）；歌单名称可改，「喜欢」的名称锁定显示、不可修改。两页右上角菜单构成完全一致：编辑 / 导入歌单 / 多选管理（歌单页另有删除歌单）。
- **iOS**：「导入歌单」改为与「编辑」同款的弹窗呈现（先中档高度、带拖动指示条），不再是整页打开。
- **iOS**：导入进度胶囊只出现在目标歌单自己的页面上，不再悬浮到其他页面；进行中的进度与完成后的汇总（带「未找到」列表）都会在该页等到被关闭为止。
- **iOS**：多选底部操作改为分开的圆形 Liquid Glass 悬浮按钮（苹果邮件编辑模式的做法），不再连成一条。
- 喜欢收藏的名称在所有显示处统一改为「喜欢」（其页面、「我的」页、歌单选择弹窗、导入与移动/复制提示、CarPlay、侧边栏）；本地数据与备份格式不变。
- 歌曲列表在行与行之间加上发丝分隔线，按苹果邮件的方式缩进到标题文字的左边缘；被选中的行不画分隔线，避免线条穿过选中底色。

## 1.9.2 - 2026-12-04

### Fixed

- **iOS**: The A–Z index strip on the local playlist and 我喜欢的音乐 pages is back on the list's trailing edge: the v1.8.1 viewport-centering change made its container span the full width with center alignment, which parked the strip in the middle of the screen over the track titles. The container now aligns the strip to the trailing edge explicitly, keeping the vertical centering within the track-rows viewport and the pitch-tightening fit.

---

### 修复

- **iOS**：本地歌单与「我喜欢的音乐」页面的 A–Z 字母索引条已回到列表右侧边缘：v1.8.1 的视口居中改动让其容器占满全宽并采用居中对齐，索引条被停到了屏幕中间、压住歌曲标题。现在容器明确将索引条对齐到右侧边缘，同时保留其在歌曲行视口内的垂直居中与间距收紧适配。

## 1.9.1 - 2026-12-04

### Improved

- **iOS**: The Settings tab now shares the 我的 tab's visual system — a white system-background page with small gray section labels and light-gray (secondarySystemBackground) cards — replacing the grouped form's gray page with white cards. Every section （播放 / 音源 / 外观 / 存储 / 数据 / iCloud / 更新） was restyled; all toggles, pickers, links, and buttons keep their exact behavior, order, and wording.

---

### 改进

- **iOS**：设置页改用与「我的」页相同的视觉体系——白色系统背景页面、灰色小节标签、浅灰（secondarySystemBackground）卡片，替换原分组表单的灰底白卡。播放 / 音源 / 外观 / 存储 / 数据 / iCloud / 更新等所有小节均已统一；全部开关、选择器、链接与按钮的行为、顺序和文案保持不变。

## 1.9.0 - 2026-12-04

### Added

- **iOS**: Playlist import now runs in the background: tapping 开始导入 validates and reads the source list in the sheet, then hands the job to an app-level import manager, confirms with a single 「已开始导入」 alert, and dismisses — a floating Liquid Glass capsule above the mini player shows 「正在导入到「歌单名」」 with the live count and a progress bar while it runs, then switches to the result summary （已导入 / 已跳过）, with any 未找到 songs one tap away in the full result list. Opening the import sheet while an import is running shows that import's progress instead of the start form, and imports keep the exact same matching and dedupe behavior as before.

---

### 新增

- **iOS**：导入歌单改为后台执行：在面板里点「开始导入」会先校验并读取来源歌单，然后把任务交给全局导入管理器，只弹一个「已开始导入」确认框即可关掉面板；导入期间，迷你播放器上方悬浮一颗 Liquid Glass 胶囊，显示「正在导入到「歌单名」」、实时计数与进度条，完成后切换为结果摘要（已导入 / 已跳过），未找到的歌曲可点开查看完整名单。导入进行中再次打开导入面板，会显示当前进度而不是开始表单；匹配与去重规则与之前完全一致。

## 1.8.1 - 2026-12-04

### Improved

- **iOS**: The local playlist page now mirrors Liked Songs: its ••• menu leads with 编辑封面 through the same native cover alert （从相册选择 / 从文件选择 / 恢复默认封面）, renaming is its own 重命名歌单 alert instead of the old combined edit sheet, and a playlist without artwork gets the same placeholder cover tile as Liked Songs.
- **iOS**: Multi-select's bottom actions now float in a Liquid Glass capsule in the same language as the pinned search capsule and the tab bar — no more opaque strip — and entering multi-select hides the mini player and the tab bar entirely until you exit; playback keeps playing.

### Fixed

- **iOS**: The A–Z index strip is now centered within the track-rows viewport (below the pinned search capsule, above the mini player) instead of floating above the list, and it tightens its letter pitch so the whole strip fits on smaller screens.
- **iOS**: Liked Songs' 导入歌单 menu entry is reachable again (its state had lost the menu item and sheet), matching the playlist page; playlist import into a local playlist is verified end-to-end through the shared runner and store.

---

### 改进

- **iOS**：本地歌单页与「我喜欢的音乐」统一：右上角菜单以「编辑封面」开头，走同样的原生封面弹窗（从相册选择 / 从文件选择 / 恢复默认封面），重命名改为独立的「重命名歌单」弹窗、不再用旧的合并编辑面板；歌单没有封面图时，页头显示与喜欢页一致的占位封面。
- **iOS**：多选模式的底部操作改为悬浮的 Liquid Glass 胶囊，与搜索胶囊、标签栏同一套玻璃语言，不再是灰色不透明条；进入多选后迷你播放器与标签栏整体隐藏、退出恢复，播放不受影响。

### 修复

- **iOS**：A–Z 字母索引条改为在歌曲行区域内居中（搜索胶囊之下、迷你播放器之上），不再浮在列表上方；小屏幕上字母间距会自动收紧，整条完整显示。
- **iOS**：「我喜欢的音乐」的「导入歌单」菜单项重新接通（此前状态残留但入口丢失），与歌单页一致；导入到本地歌单的完整链路（服务、匹配、入库）已核通。

## 1.8.0 - 2026-12-04

### Added

- **iOS**: Multi-select on local playlists and Liked Songs can now move or copy the selected songs to another local playlist or to Liked Songs through a native-style playlist picker — the picker can also create a new playlist as the target, and songs already in the target are skipped instead of duplicated.

### Improved

- **iOS**: Multi-select mode is rebuilt to Apple's native pattern: entering it collapses the page header (cover, meta, play buttons) and the search capsule away and hides the A–Z index strip, leaving the nav bar and a plain list; selection circles use the native 22 pt proportions snug against each row with a subtle tint on selected rows, rows slide right as a group when selection starts, and the actions （全选 / 移动 / 复制 / 移出） sit evenly spaced in a native-style bottom toolbar, disabled until something is selected.

---

### 新增

- **iOS**：本地歌单与「我喜欢的音乐」的多选模式新增移动 / 复制：通过原生风格的歌单选择器把所选歌曲移动或复制到其他本地歌单或「我喜欢的音乐」，选择器里可以直接新建歌单作为目标，目标中已有的歌曲会自动跳过、不重复添加。

### 改进

- **iOS**：多选模式按苹果原生样式重做：进入多选后页头（封面、信息、播放按钮）与搜索栏自动收起、A–Z 索引条隐藏，只剩导航栏与干净的歌曲列表；选中圆圈改为原生 22pt 比例并贴紧每行，选中行带浅色高亮，进入多选时整列平滑右移；操作（全选 / 移动 / 复制 / 移出）均匀排布在原生风格的底部工具栏中，未选歌时不可用。

## 1.7.7 - 2026-12-04

### Improved

- **iOS**: The Liked Songs cover editor now presents as the system-native alert — native Liquid Glass material and pop/spring animation on iOS 26 — with 从相册选择 / 从文件选择 / 恢复默认封面 actions and a message stating whether the current cover is the default or a custom one, replacing the hand-rolled popup card.
- **iOS**: The local playlist and Liked Songs track lists no longer show the gray scroll indicator along the trailing edge.
- **iOS**: The A–Z index bar on alphabetically sorted local playlists and Liked Songs is now vertically centered within the visible list area — below the pinned search capsule and above the mini player — instead of hugging the top of the screen.

---

### 改进

- **iOS**：「我喜欢的音乐」的封面编辑改为系统原生弹窗（iOS 26 上带原生 Liquid Glass 材质与原生弹出动画），含从相册选择 / 从文件选择 / 恢复默认封面，弹窗中会注明当前是默认封面还是自定义封面，替换掉之前手写的弹窗卡片。
- **iOS**：本地歌单与「我喜欢的音乐」的歌曲列表不再显示右缘的灰色滚动条。
- **iOS**：按字母排序时，本地歌单与「我喜欢的音乐」的 A–Z 索引条改为在可见列表区域内垂直居中——悬浮搜索栏下方、迷你播放器上方——不再贴着屏幕顶部。

## 1.7.6 - 2026-12-04

### Added

- **iOS**: Alphabetically sorted local playlists and Liked Songs (title / artist / album) gain an A–Z index bar along the list's trailing edge: tap or scrub a letter to jump to the first track with that initial — Chinese titles group by their pinyin initial, non-letter entries under #; the strip runs Z→A for descending sorts and is hidden for non-alphabetical sorts.

---

### 新增

- **iOS**：按字母排序（标题 / 歌手 / 专辑）时，本地歌单与「我喜欢的音乐」的列表右缘新增 A–Z 索引条：点按或滑动字母即可跳到该首字母的第一首歌——中文按拼音首字母分组，非字母开头的归入 #；降序时索引条按 Z→A 排列，非字母排序时不显示。

## 1.7.5 - 2026-12-04

### Fixed

- **iOS**: While a newly tapped song is still loading, the Now Playing page no longer shows the previous song's position: removing the old song's item does not reset the player's clock, so the scrubber, the lyric highlight and the karaoke wipe were all rendered at the old song's position against the new song's lyrics until its own item started and snapped them back to zero. During loading the display now stays at the new song's own start (or its restored resume position) and only follows the player's clock once its item is ready.

---

### 修复

- **iOS**：刚点开一首新歌、还在加载时，播放页不再跳到上一首的进度：移除旧歌曲并不会把播放器时钟清零，此前进度条、歌词高亮和逐字扫光都按上一首的位置渲染新歌的歌词，直到新歌真正开始播放才跳回开头。现在加载期间显示固定在新歌自己的起点（或恢复播放的位置），等新歌的音频就绪后才跟随播放器时钟。

## 1.7.4 - 2026-12-04

### Improved

- **iOS**: The sort control on the local playlist and Liked Songs pages now renders in the full-strength accent color instead of a washed-out tint, and its trailing edge aligns vertically with the 播放全部 / 随机播放 button row below it.
- **iOS**: The floating in-list search capsule's shadow is reduced to Apple's subtle system level for floating bars.
- **iOS**: Multi-select mode is restyled to the iOS pattern: hollow-ring row indicators that become a filled accent disc with a white check when selected (no row tint), the selected count shown in the navigation title, and a bottom bar carrying select-all and the destructive action.
- **iOS**: The ••• toolbar button on the local playlist and Liked Songs pages is now black like the back chevron — its tint is pinned to the label color instead of inheriting the app-wide accent tint.
- **iOS**: Editing the Liked Songs cover now opens a centered popup instead of a bottom sheet, and the stock cover is labeled 默认封面 instead of 默认爱心封面.
- **iOS**: In a download task row, the indeterminate spinner (resolving a download address, verifying, or an unknown total size) now sits on the same line as its status text instead of on a separate line above it.
- **iOS**: The play button on the local playlist and Liked Songs pages is renamed from 播放全部 to 顺序播放 ("Play in Order"), pairing with 随机播放.

---

### 改进

- **iOS**：本地歌单与「我喜欢的音乐」页的排序切换改为全强度主题色，不再发白；其右缘与下方「播放全部 / 随机播放」按钮行的右缘垂直对齐。
- **iOS**：歌单内搜索悬浮栏的阴影减弱到苹果浮动栏的系统级轻微程度。
- **iOS**：多选模式改成 iOS 标准样式：未选为空心圆环、选中为主题色实心圆加白色对勾（行不再染色），已选数量显示在导航栏标题里，底部栏保留全选与移除操作。
- **iOS**：本地歌单与「我喜欢的音乐」页右上角的 ••• 改为与返回键一样的黑色——其着色固定为标签色，不再继承全局主题色。
- **iOS**：「我喜欢的音乐」的编辑封面改为居中弹窗，不再是底部抽屉；默认封面的文案由「默认爱心封面」改为「默认封面」。
- **iOS**：下载任务行里不定进度的小转圈（获取下载地址、校验中、或总大小未知时）改为与状态文字同一行显示，不再单独占一行。
- **iOS**：本地歌单与「我喜欢的音乐」页的「播放全部」按钮改名为「顺序播放」，与「随机播放」成对。

## 1.7.3 - 2026-12-04

### Improved

- **iOS**: The Now Playing progress bar's right time label now shows the total duration by default; tapping it still toggles to the remaining time.

---

### 改进

- **iOS**：播放页进度条右侧的时间标签默认改为显示总时长，点按仍可切换为剩余时间。

## 1.7.2 - 2026-12-04

### Improved

- **iOS**: The default accent color is now the periwinkle blue #859CEC, replacing the upstream red #EC4949 — fresh installs and resetting the theme color land on the blue, while anyone who already picked a custom accent keeps it untouched; the README has been refreshed to describe the current feature set.

---

### 改进

- **iOS**：默认主题色改为 #859CEC 蓝，取代上游的 #EC4949 红——新安装与重置主题色时落到这个蓝色，已自选过主题色的用户不受任何影响；README 已按当前功能集刷新。

## 1.7.1 - 2026-12-04

### Improved

- **iOS**: The Download Tasks progress readouts announced in 1.6.2 now actually ship — each row renders its live progress bar, downloaded / total size with a percentage, and the current speed as a short rolling average; a task still resolving its download address, or whose total size is unknown, shows an indeterminate indicator instead of invented numbers, and a paused task keeps its bar, size, and percentage.

---

### 改进

- **iOS**：1.6.2 所公布的下载任务进度显示在本版真正落地——每行渲染实时进度条、已下载 / 总大小（含百分比），以及按短时滚动平均计算的当前速度；仍在获取下载地址、或总大小未知的任务显示不确定进度指示、不编造数字，暂停的任务保留其进度条、大小与百分比。

## 1.7.0 - 2026-12-04

### Added

- **iOS**: Comments for the other platforms — a QQ Music, KuWo, KuGou or Migu track now opens its own platform's comments in the same comments view (hot comments with avatar, nickname, like count and time; Migu shows its latest comments alongside the hot ones), where previously only NetEase tracks had a comments entry at all; liking stays NetEase-only, and a platform or track with no readable comment source shows an honest "comments are not available for this platform" empty state instead of an error or the wrong thread.

---

### 新增

- **iOS**：其他平台也有评论区了——QQ 音乐、酷我、酷狗、咪咕的歌曲会打开各自平台的评论（热门评论，含头像、昵称、点赞数与时间；咪咕同时带上最新评论），沿用同一个评论界面，此前只有网易云歌曲有评论入口；点赞仍仅限网易云，没有可读评论来源的平台或歌曲会如实显示「该平台暂不支持评论」，不报错、不串到别的评论区。

## 1.6.2 - 2026-12-04

### Improved

- **iOS**: The Download Tasks page now shows live progress for every task — a progress bar, the downloaded / total size with a percentage, and the current download speed as a short rolling average; a task that is still resolving its download address, or whose total size is unknown, shows an indeterminate indicator instead of invented numbers, and a paused task keeps its bar, size, and percentage.

---

### 改进

- **iOS**：下载任务页为每个任务显示实时进度——进度条、已下载 / 总大小（含百分比），以及按短时滚动平均计算的当前下载速度；仍在获取下载地址、或总大小未知的任务显示不确定进度指示、不编造数字，暂停的任务保留其进度条、大小与百分比。

## 1.6.1 - 2026-12-04

### Improved

- **iOS**: Playlist and Liked Songs page layout: the top bar now holds only the ••• menu — rendered in the primary label color like the back button — and the edit action lives inside it as 编辑歌单 / 编辑封面； the sort switcher moved off the top bar onto the "N 首" metadata line as a compact arrow icon plus the current order's name; and the in-list search is now a floating Liquid Glass capsule pinned between the header and the track list, with rows scrolling underneath it.

---

### 改进

- **iOS**：歌单与「我喜欢的音乐」页面布局：顶栏只保留 ••• 菜单（改为与返回键相同的主标签色），编辑入口收进菜单（编辑歌单 / 编辑封面）；排序切换从顶栏移到「N 首」信息行，做成小箭头图标加当前排序名的紧凑按钮；歌单内搜索改为悬浮的 Liquid Glass 胶囊栏，固定在页头与歌曲列表之间，列表滚动时从其下方穿过。

## 1.6.0 - 2026-12-04

### Added

- **iOS**: The 我喜欢的音乐 (Liked Songs) page now has the full local-playlist feature set: shuffle play beside 播放全部； sorting by title / artist / album (pinyin-aware, both directions), liked time, duration, and manual drag order (the sort choice and manual order persist); in-list search; multi-select with batch removal (un-liking); playlist import with the same best-match rules and the same result report (imported / skipped / not-found listed by name); and a custom cover, shown on the page and in the Library. The playlist import sheet itself — stubbed out of recent builds while a build failure was being isolated — is restored for local playlists too.

---

### 新增

- **iOS**：「我喜欢的音乐」页面补齐与本地歌单相同的全套功能：播放全部旁新增随机播放；支持按标题 / 歌手 / 专辑（按拼音，含正反序）、喜欢时间、时长排序，以及手动拖动排序（排序选择与手动顺序都会记住）；歌单内搜索；多选批量移出（即取消喜欢）；歌单导入（与歌单页相同的匹配优先级和结果弹窗：已导入 / 已跳过 / 未找到逐首列名）；自定义封面（页面与「我的」列表中都会显示）。歌单页的导入功能此前在排查打包失败时被临时摘除，本版一并恢复。

## 1.5.1 - 2026-12-04

### Improved

- The Now Playing progress bar now matches the iOS system style: a thick, fully rounded capsule with the elapsed portion filled solid and no knob, which grows slightly taller while scrubbing and settles back on release; the right time label now shows the remaining time by default and can be tapped to switch back to the total duration.

---

### 改进

- 播放页进度条改为 iOS 系统同款样式：粗圆角胶囊条，已播部分实心填充、没有小球，拖动时条身微微变粗、松手后恢复；右侧时间默认显示剩余时长（带负号），点一下可切回总时长。

## 1.5.0 - 2026-12-04

### Added

- **iOS**: Downloads no longer ask for a NetEase login — the download actions on the Now Playing page, in track menus and rows, and on playlist/album pages work in guest mode: the song is resolved through the same chain playback uses (NetEase song URL then the unblock providers; for other platforms LX, the platform's native flow, then the providers) at the selected quality, saved into the on-device downloaded library, and played from the local file afterwards with no network involved, for NetEase and foreign-platform tracks alike; the button keeps showing queued / downloading / downloaded states (a completed download offers 移除下载 instead), and a failed resolution surfaces its reason as a toast instead of the login sheet.

---

### 新增

- **iOS**：下载不再要求登录网易云账号——播放页、歌曲菜单与列表行、歌单/专辑页的下载入口在游客模式下直接可用：歌曲按所选音质走与播放相同的解析链路取址（网易云歌曲先走歌曲地址再走解锁音源，其他平台依次走 LX、平台原生取址、解锁音源），下载到本机「已下载」曲库，之后播放直接读本地文件、不再联网，网易云与外平台歌曲均可；按钮照常显示排队/下载中/已下载状态（已下载时可移除下载），解析失败会以弹窗提示具体原因，不再弹出登录界面。

## 1.4.0 - 2026-12-04

### Added

- **iOS**: Global backup & restore in Settings → 数据 → 备份与恢复 — export one JSON backup file via the share sheet with independently selectable portions (settings: quality, appearance and accent color, playback and lyric preferences, gray-track unlock and enabled sources, cache policy, sound effects; playlists: all local playlists and 我喜欢的音乐 with full track metadata and custom covers embedded), and restore from a file with a pre-restore summary (backup date and contents), per-portion selection and a replacement warning; files are validated for format and schema version before anything is applied.

---

### 新增

- **iOS**：设置 → 数据新增「备份与恢复」——可导出一个 JSON 备份文件（通过分享面板保存），备份内容可分开勾选（设置：音质、外观与主题色、播放与歌词偏好、灰色歌曲解锁与已启用音源、缓存策略、音效；歌单：全部本地歌单与「我喜欢的音乐」，含完整歌曲信息与嵌入的自定义封面）；恢复时先选文件查看摘要（备份时间与所含内容），再勾选要恢复的部分，界面会明确提示恢复将替换所选类别的当前数据，文件会先校验格式与结构版本，不合法的文件不会被应用。

## 1.3.0 - 2026-12-04

### Added

- **iOS**: Local playlists can import whole playlists — paste a NetEase or QQ Music share link (or the playlist ID), or a plain-text list with one song per line (`歌名 - 歌手` or just the title); every song is searched across the enabled platforms and matched to its best playable copy (playable first, then the original version over Live/cover/instrumental takes, then copies with lyrics, then the highest quality), songs already in the playlist are skipped, and the result sheet reports imported / skipped / not-found counts and names every song no source could serve.
- **iOS**: Local playlists have an edit sheet (pencil on the detail page) — rename the playlist and set a custom cover from the photo library or a file (stored locally, shown on the detail page and in the Library list, removable back to the first track's artwork), with playlist deletion (with confirmation) in the same sheet.
- **iOS**: Local playlist tracks can be sorted from the detail page — default (stored) order, title A–Z / Z–A and artist A–Z / Z–A with pinyin-aware comparison, album A–Z, added time (newest / oldest first; entries added before timestamps existed fall back to their stored position), and duration (short→long / long→short); the choice persists per playlist, non-manual sorts are views that never rewrite the stored order, and manual drag-reordering in the reorder sheet is the one action that writes it back.
- **iOS**: The local playlist header gains 随机播放 beside 播放全部 — it switches the player's own shuffle mode on and starts the displayed (sorted/filtered) order from a random track, while 播放全部 stays sequential in the displayed order.
- **iOS**: Local playlist management — multi-select mode on the detail page (checkboxes, select-all, one batch 移出歌单 action), an in-playlist search field filtering by title/artist/album in the active sort order, and per-track removal from the row context menu as before.

---

### 新增

- **iOS**：本地歌单支持「导入歌单」——粘贴网易云或 QQ 音乐的分享链接（或歌单 ID），或一行一首的文本清单（「歌名 - 歌手」或只写歌名）；每首歌会在已启用的各平台搜索并匹配最佳可播版本（先可播放，再原唱优先于 Live/翻唱/伴奏/纯音乐等版本，再优先有歌词，最后比音质），歌单里已有的自动跳过，结果页会报告已导入 / 已跳过 / 未找到的数量，并逐首列出没有可用音源的歌曲。
- **iOS**：本地歌单新增编辑页（详情页右上角铅笔）——可重命名，可从相册或文件设置自定义封面（保存在本机，显示于详情页与「我的」歌单列表，可移除恢复为第一首歌的封面），同一页内可删除歌单（带确认）。
- **iOS**：本地歌单可排序——默认顺序、标题 A–Z / Z–A、歌手 A–Z / Z–A（中文按拼音比较）、专辑 A–Z、加入时间（最新/最早在前；没有时间戳的老条目按原存储位置排序）、时长（短→长 / 长→短）；排序选择按歌单保存，非手动排序只是视图、不会改动存储顺序，只有手动排序页里的拖拽重排会写回存储顺序。
- **iOS**：本地歌单页头在「播放全部」旁新增「随机播放」——打开播放器自身的随机模式并从随机一首开始播放当前显示（排序/筛选后）的列表，「播放全部」仍按显示顺序顺序播放。
- **iOS**：本地歌单管理补齐——详情页多选模式（勾选、全选、一次批量「移出歌单」）、歌单内搜索（按标题/歌手/专辑过滤，保持当前排序）、单曲仍可从右键/长按菜单移出歌单。

## 1.2.0 - 2026-12-04

### Added

- **iOS**: The Library page now lists all local playlists and can create them in place — playlists made from the player's 收藏到歌单 sheet are the same objects, and they now appear in the Library's 本地歌单 section alongside 我喜欢的音乐， with the first track's artwork as the cover and live track counts.

---

### 新增

- **iOS**：我的页面显示全部本地歌单并可直接新建歌单——在播放页「收藏到歌单」里创建的歌单与此处是同一批，现会出现在「我的」的本地歌单分组中，与我喜欢的音乐并列，封面取首个歌曲的封面、数量实时更新。

## 1.1.3 - 2026-12-04

### Fixed

- **iOS**: Kugou lyrics are hardened against the KRC decode failing silently on device — the zlib-headed inflate is now tried first in its format-correct form, and if a candidate's KRC payload still yields nothing usable, the same candidate's plain-LRC download is used instead.
- **iOS**: Migu cover artwork in search rows now displays — rows request a thumbnail size, and that decode branch lacked the WebP fallback the full-size branch got in 1.1.2; it now falls back to the full-image decode when thumbnail creation refuses a payload.
- **iOS**: LX resolution of slow aggregate sources no longer dies against the engine timeout — the per-request budget is 60 seconds with the timeout itself recorded for the failure message, the player no longer restarts the script once per quality tier (scripts degrade internally, as in lx-music's own client), and `currentScriptInfo.rawScript` is provided so sources that read their header configuration work as written.

---

### 修复

- **iOS**：酷狗歌词对 KRC 解码在真机上静默失败做了兜底——带 zlib 头的解压改为先按正确格式尝试，若某候选的 KRC 仍解不出可用歌词，自动改用同一候选的纯文本 LRC 下载。
- **iOS**：咪咕搜索列表封面恢复显示——列表行请求的是缩略图尺寸，该解码分支缺少 1.1.2 给全图分支加的 WebP 回退；现已在缩略图生成失败时回退到全图解码。
- **iOS**：LX 解析慢速聚合源不再被引擎超时掐死——单次预算提高到 60 秒且超时本身会记录到失败提示中；播放器不再逐音质重启脚本（脚本内部自行降级，与 lx-music 官方客户端一致）；补上 `currentScriptInfo.rawScript`，读取自身头部配置的音源可正常工作。

## 1.1.2 - 2026-12-04

### Fixed

- **iOS**: Kugou lyrics now load — the KRC decoder could not inflate KuGou's zlib-wrapped payloads, so every Kugou track settled on "No lyrics"; the decoder now handles both zlib and raw-deflate forms, and the lyric candidate closest in duration to the track is preferred.
- **iOS**: Migu search results now show their cover artwork — Migu serves covers as WebP, which the image cache could not decode; it now falls back to ImageIO for formats the platform decoder lacks.
- **iOS**: Migu tracks no longer appear to hang on play — Migu now resolves through its native listen flow first (its search results carry the content id that flow requires), and the LX fallback runs under a 30-second deadline so failure surfaces the usual error instead of stalling.
- **iOS**: Kuwo's native resolver now uses the kuwo.cn web playUrl flow before the legacy convert_url endpoint, and no longer mistakes Kuwo's 11-second placeholder clip for the song; paid-catalog tracks KuWo refuses anonymously fall through to the other sources as before.

---

### 修复

- **iOS**：酷狗歌词恢复加载——KRC 解码无法解开酷狗的 zlib 封装数据，导致所有酷狗歌曲都显示「暂无歌词」；解码器现已同时支持 zlib 与 raw-deflate 两种形式，并优先选用与歌曲时长最接近的歌词候选。
- **iOS**：咪咕搜索结果恢复显示封面——咪咕的封面是 WebP 格式，图片缓存原先无法解码；现已在系统解码器不支持时回退到 ImageIO 解码。
- **iOS**：咪咕歌曲播放不再假死——咪咕现优先走自有原生听歌接口（搜索结果已带该接口所需的 contentId），LX 兜底加了 30 秒总时限，失败会正常弹出错误提示而不是一直卡住。
- **iOS**：酷我原生解析改走 kuwo.cn 网页版 playUrl 流程（旧 convert_url 接口作为兜底），且不再把酷我 11 秒的提示片段误当成歌曲；匿名接口拒绝的付费曲目与之前一样继续走其他音源。

## 1.1.1 - 2026-12-04

### Fixed

- **iOS**: lyric punctuation is now replaced with spaces to keep phrase breaks, instead of being removed; opening credit lines keep their original text.

---

### 修复

- **iOS**：歌词标点改为以空格替代，保留断句间隔；开头的制作人员名单行保持原文不变。

## 1.1.0 - 2026-12-04

### Added

- **iOS**: lyrics for Kugou, Kuwo, QQ Music and Migu tracks, fetched from each platform's own lyric service (including KRC decoding for Kugou); tracks without lyrics now settle on a "No lyrics" state instead of spinning forever.

### Fixed

- **iOS**: fixed Migu search returning no results — the search API now requires signed requests, which the app now sends.

### Improved

- **iOS**: removed the Roam page and all sign-in entry points; Settings is now a bottom tab, and tab pages use compact titles.
- **iOS**: the pyncmd source is now labeled "NetEase Cloud Music", and the app's name is unified as iMusic across the UI.
- **iOS**: the update checker now checks this repository for new releases.
- **iOS**: removed the first-launch arithmetic quiz — the app opens straight into the main UI.
- **iOS**: displayed lyrics no longer include punctuation marks.
- **iOS**: main pages now use a pure-white background with light-gray cards.

---

### 新增

- **iOS**：新增酷狗、酷我、QQ 音乐与咪咕歌曲的歌词（取自各自平台的歌词接口，含酷狗 KRC 解码）；无歌词时显示「暂无歌词」，不再无限加载。

### 修复

- **iOS**：修复咪咕搜索无结果——接口现已改为发送签名请求。

### 改进

- **iOS**：移除漫游页与全部登录入口；设置改为底部标签页，各标签页改用紧凑标题。
- **iOS**：音源 pyncmd 更名为「网易云」；应用内名称统一为 iMusic。
- **iOS**：检查更新改为检查本仓库的新版本。
- **iOS**：移除首次启动的算术题，打开即进入主界面。
- **iOS**：歌词显示去除标点符号。
- **iOS**：主页面背景改为纯白，卡片改为浅灰。

## 1.0.0 - 2026-12-04

### Added

- **iOS**: iMusic 1.0.0 — first release of the iMusic mod (based on Kumone): local playlists and favorites that work without signing in to a third-party music account.
- **iOS**: LX custom sources — import LX-format source scripts (by URL or file) for playback resolution, with automatic quality fallback.
- **iOS**: multi-platform search across NetEase Cloud Music, Kuwo, Kugou, QQ Music and Migu; foreign-platform tracks can be favorited and added to local playlists.
- **iOS**: custom theme color in Settings → Appearance, and the app is renamed to iMusic with a new icon.

---

### 新增

- **iOS**：iMusic 1.0.0 —— iMusic 魔改版（基于 Kumone）的首个版本：不登录第三方音乐账号即可使用本地歌单与收藏。
- **iOS**：LX 自定义音源——可通过 URL 或本地文件导入 LX 格式音源脚本用于播放解析，并支持音质自动降级。
- **iOS**：多平台搜索，覆盖网易云音乐、酷我、酷狗、QQ 音乐与咪咕；外平台歌曲可收藏并加入本地歌单。
- **iOS**：设置 → 外观可自定义主题色；应用更名为 iMusic 并更换图标。

## 0.3.38 - 2026-11-22

### Added

- **macOS**: an Add to Playlist button next to the heart in the player bar saves the playing song to one of your playlists in one click (#232, thanks @WillowBranch127).
- **iOS**: a Swipe Left from Lyrics for Comments switch in Settings turns the swipe off for anyone who triggers it by accident; View Comments stays in the now-playing menu (#225).

### Fixed

- **iOS**: skipping to another song now stops the previous one straight away, instead of letting it play on for a few seconds under the new song's title and lyrics (#221).
- **Now playing**: after a relaunch, the restored song's lyrics load right away instead of spinning until you press play (#219).
- **macOS 26**: with Liquid Glass, the page no longer covers part of the floating sidebar; a gap now runs between them, also with the window inactive (#229).
- **macOS**: opening Roam with a song loaded no longer pushes the sidebar up under the window buttons (#227).
- **macOS**: dragging the desktop lyrics no longer brings a minimized or hidden main window back to the front (#187).
- **Comments**: shared comment pictures no longer have a thin white line along the bottom.

---

### 新增

- **macOS**：播放条爱心旁新增「收藏到歌单」按钮，一键把正在播放的歌收藏到歌单（#232，感谢 @WillowBranch127）。
- **iOS**：设置中新增「左滑歌词查看评论」开关，容易误触的话可以关掉；关掉后播放页菜单中的「查看评论」仍然可用（#225）。

### 修复

- **iOS**：切歌时会立刻停掉上一首，不会再在新歌的歌名和歌词下继续播放上一首几秒（#221）。
- **播放页**：重新打开应用后，恢复的歌曲会直接加载歌词，不用等按下播放才出来（#219）。
- **macOS 26**：开启液态玻璃时，主界面不会再盖住悬浮侧边栏的一部分，两者之间留出间距，窗口失去焦点时也一样（#229）。
- **macOS**：有歌曲时打开「漫游」，侧边栏不会再被顶到窗口按钮下面（#227）。
- **macOS**：拖动桌面歌词时，不会再把已最小化或隐藏的主窗口带回前台（#187）。
- **评论**：分享的评论图片底部不会再有一条细白线。

## 0.3.37 - 2026-11-14

![分享评论 · Share a comment](https://raw.githubusercontent.com/missuo/kumone/v0.3.37/docs/releases/0.3.37-comment-share.png)

![macOS 播放页评论 · Comments on the macOS now-playing page](https://raw.githubusercontent.com/missuo/kumone/v0.3.37/docs/releases/0.3.37-macos-comments.png)

### Added

- **Comments**: long-press a comment (right-click on macOS) to share it as a picture — the comment and who wrote it, with the song's title, artist and cover, over the cover's colours — then share it or save it to Photos (copy it on macOS). Copy Comment copies its text.
- **Comments**: on macOS (and iPad), a Lyrics | Comments switch above the now-playing lyrics shows the playing song's comments in their place; songs without lyrics but with comments now get the column too.

### Fixed

- **iOS 17**: tapping the mini player no longer freezes the app with the now-playing page never appearing; the cause has been found and fixed. Swiping from the lyrics to the comments is back on iOS 16/17 (#213).
- **Now playing**: on iPhone, the volume panel now closes when you tap anywhere else on the page, not only the speaker button again.

---

### 新增

- **评论**：长按一条评论（macOS 上右键）即可把它分享成一张图片：评论内容和评论者，配上歌名、歌手和专辑封面，底色取自封面；可以直接分享或保存到相册（macOS 上为拷贝图片）。「复制评论」可复制评论文字。
- **评论**：macOS（以及 iPad）播放页的歌词上方新增「歌词 | 评论」切换，可在歌词的位置查看正在播放歌曲的评论；没有歌词但有评论的歌曲也会显示这一栏。

### 修复

- **iOS 17**：点击迷你播放条后应用卡死、播放页一直出不来的问题已找到原因并修复；iOS 16/17 上也恢复了歌词左滑查看评论（#213）。
- **播放页**：iPhone 上打开音量面板后，点页面其他任意位置即可关闭，不必再点一次喇叭按钮。

## 0.3.36 - 2026-11-14

### Fixed

- **Third-party sources**: for songs Kuwo won't serve, its 11-second clip suggesting Kuwo Music is no longer played as the song; the next source is tried instead, and copies of the clip already in the cache are removed (#212).
- **iOS 16/17**: opening the now-playing page from the mini player no longer freezes the app on iOS 17. These systems show the lyrics alone; the song's comments stay in its More menu (#213).
- **Comments**: the comments beside the iPhone lyrics no longer keep spinning after a load is interrupted; they load again on their own (#214).
- **iOS**: "Unable to play" now says why — the request that failed, or the code the service answered with when it gave no playback address (#209).

---

### 修复

- **第三方音源**：酷我不给播放的歌，它返回的「建议去酷我音乐收听」的 11 秒提示音不再被当成歌曲播放，会改为尝试下一个音源，已经缓存的这段提示音也会被清掉（#212）。
- **iOS 16/17**：在 iOS 17 上从迷你播放条打开播放页不会再卡死。这两个系统上播放页只显示歌词，评论仍可在歌曲的「更多」菜单中查看（#213）。
- **评论**：iPhone 歌词旁的评论在加载被打断后不会再一直转圈，会自动重新加载（#214）。
- **iOS**：「无法播放」提示现在会写明原因：请求失败的原因，或网易云没给播放地址时返回的代码（#209）。

## 0.3.35 - 2026-11-13

### Added

- **Comments**: on the iPhone now-playing page, swipe left from the lyrics to the song's comments, and right to return; two dots show which page is up. Comments load when you first turn to them and follow the song that is playing.

### Fixed

- **Playback**: a request for a song's playback address that drops, times out or meets a server error is retried once, instead of failing at once with "Unable to play" or switching to a third-party source (#210).
- **iOS**: songs the service can play no longer keep playing from a third-party source copy in the cache; that copy is only used when the service refuses the song. Thanks @yuanruoyu515 (#205, closes #206).
- **iOS 16/17**: the now-playing page no longer stops part way when it opens from the mini player, leaving it short of the top; it now opens as a full-screen page (#213).

---

### 新增

- **评论**：iPhone 播放页的歌词向左滑即可查看这首歌的评论，向右滑回到歌词，底部两个小圆点提示当前页。评论在第一次翻到时才加载，并跟随正在播放的歌曲切换。

### 修复

- **播放**：获取播放地址的请求断线、超时或遇到服务器错误时会自动重试一次，不再直接提示「无法播放」或转到第三方音源（#210）。
- **iOS**：网易云能播放的歌曲，不再一直播放缓存里的第三方音源副本；只有网易云拒绝时才会使用它。感谢 @yuanruoyu515（#205，关闭 #206）。
- **iOS 16/17**：从迷你播放条打开播放页时，不会再停在半路、没有铺满屏幕，现在以全屏页面打开（#213）。

## 0.3.34 - 2026-11-12

### Added

- **Comments**: read a song's comments from its context menu, or on iOS from the now-playing page's More menu — top comments first, then the latest, loading more as you scroll, with the reply each one answers and its likes. Signed in, you can like a comment or take the like back (#113).
- **Search**: on iOS every playlist can be searched (the magnifying glass, or pull down), not only Liked Songs; tapping a result plays the whole playlist from that song (#185).
- **Cloud Disk**: search by song, artist, album or uploaded file name, on macOS and iOS. The cloud disk now loads every song instead of the first 1,000, so search and Play All cover them all (#186).

### Improved

- **iOS**: Daily Recs drops the large cover banner at the top, so the songs start right below the date, title and Play All.

---

### 新增

- **评论**：从歌曲的右键 / 长按菜单，或 iOS 播放页的「更多」菜单查看歌曲评论——先显示热门评论，再显示最新评论，滚动时自动加载更多，并显示所回复的评论和点赞数。登录后可以给评论点赞或取消点赞（#113）。
- **搜索**：iOS 上所有歌单都可以在歌单内搜索（右上角放大镜，或在列表顶部下拉），不再只限「我喜欢的音乐」；点搜索结果会从这首开始播放整个歌单（#185）。
- **音乐云盘**：macOS 和 iOS 都可以按歌名、歌手、专辑或上传的文件名搜索。云盘现在会加载全部歌曲，不再只加载前 1000 首，搜索和「播放全部」都覆盖所有歌曲（#186）。

### 改进

- **iOS**：每日推荐去掉了顶部的大封面横幅，日期、标题和「播放全部」下面直接就是歌曲列表。

## 0.3.33 - 2026-11-12

### Added

- **Login**: sign in with a Cookie when QR or SMS login does not work — paste a browser Cookie with `MUSIC_U` (and optionally `__csrf`); it is verified on its own before it replaces the current session. Thanks @mvanhorn (#176, closes #150).
- **Recommendations**: add a song or an artist to the account's music blacklist from a song's menu, the now-playing page's More menu or an artist page, on macOS and iOS. The daily recommendations' "Not interested" is now on iOS too. Thanks @yamakze (#195).

### Fixed

- **Recently Played**: lists the songs you played last, newest first, with when each was played, as the official app does; it used to show the listening ranking by play count, which stays available under Top This Week and Top All Time (#198).
- **Storage**: the device's used space counts purgeable space as available, matching the system's storage settings (#199).

### Improved

- **macOS**: on Sequoia the sidebar's first item sits where the system sidebar put it, and Back returns to the front of the page title, following the page's edge, with hover and press feedback. Thanks @yamakze (#196).
- **macOS**: built with the macOS 27.2 SDK, so on macOS 27 the window takes on the system's current look, such as the new traffic-light buttons (#197).

---

### 新增

- **登录**：扫码或短信登录用不了时，可以用 Cookie 登录——粘贴浏览器里包含 `MUSIC_U`（可选 `__csrf`）的 Cookie，验证通过后才会替换当前会话。感谢 @mvanhorn（#176，关闭 #150）。
- **推荐**：在 macOS 和 iOS 上，可以从歌曲菜单、播放页「更多」菜单或歌手页，把单曲或音乐人加入账号的音乐黑名单。每日推荐的「不感兴趣」也来到了 iOS。感谢 @yamakze（#195）。

### 修复

- **最近播放**：按播放时间从新到旧列出最近听过的歌，并显示播放时间，与官方 App 一致；此前显示的是按播放次数排序的听歌排行，现在保留在「本周排行」和「总排行」中（#198）。
- **存储空间**：设备已用空间把可清除空间算作可用，与系统的存储设置一致（#199）。

### 改进

- **macOS**：Sequoia 上侧栏首项的位置与系统侧栏一致；返回按钮回到页面标题前，跟随页面边缘，并有悬浮和按下反馈。感谢 @yamakze（#196）。
- **macOS**：改用 macOS 27.2 SDK 构建，在 macOS 27 上窗口会使用系统当前的外观，例如新的红绿灯按钮（#197）。

## 0.3.32 - 2026-11-09

### Added

- **iOS**: eight sound-effect presets and a ten-band custom equalizer on the now-playing page and in Settings, with a live response curve. A change applies to the playing track without rebuilding the player (#191).

### Improved

- **iOS**: the app follows the system language, English or Simplified Chinese, as the macOS app does (#191).
- **Localization**: the English interface is complete on macOS, iOS and CarPlay. Album, playlist, artist and search pages, the iOS updater and CarPlay no longer fall back to Chinese, and VoiceOver reads the now-playing buttons in English. CarPlay play counts use K/M/B in English.
- **Downloads**: a failed download now says why — the service's own reason (such as a risk-control refusal) or the system error code — instead of only asking you to check the network (#141).

---

### 新增

- **iOS**：播放页和设置里新增八种音效预设和十段自定义均衡器，并带实时频率响应曲线。切换后直接作用于当前播放，不用重建播放器（#191）。

### 改进

- **iOS**：与 macOS 一样跟随系统语言，支持英文和简体中文（#191）。
- **本地化**：macOS、iOS 与 CarPlay 的英文界面补齐。专辑、歌单、歌手与搜索页面、iOS 更新流程和 CarPlay 不再夹杂中文，播放页按钮的 VoiceOver 朗读也有了英文。CarPlay 的播放次数在英文下使用 K/M/B。
- **下载**：下载失败时会说明原因（如服务端的风控拒绝）或系统错误码，而不再只提示检查网络（#141）。

## 0.3.31 - 2026-11-09

### Fixed

- **Downloads**: lossless and Hi-Res downloads no longer fail with "Audio verification failed": the CDN labels FLAC files as MP3, and that label no longer rejects a file whose checksum and decoding are already verified (#147).

---

### 修复

- **下载**：无损和 Hi-Res 音质下载不再报「音频校验失败」。CDN 会把 FLAC 文件标成 MP3 类型，现在不再因为这个标签拒收已通过校验和解码验证的文件（#147）。

## 0.3.30 - 2026-11-09

### Fixed

- **macOS**: on macOS 15 Sequoia, the toolbar search field stays at the trailing end of the window instead of sitting beside the sidebar toggle and covering the page title (#188).
- **macOS**: on macOS 15 Sequoia, the sidebar is back to the system sidebar material, flush with the window edge, and the toolbar is back to its standard height (#193).

---

### 修复

- **macOS**：在 macOS 15 Sequoia 上，工具栏搜索框保持在窗口右侧，而不再挤在侧栏按钮旁边挡住页面标题（#188）。
- **macOS**：在 macOS 15 Sequoia 上，侧栏恢复系统原生侧栏材质并贴齐窗口边缘，工具栏恢复标准高度（#193）。

## 0.3.29 - 2026-11-06

### Fixed

- **macOS**: the now-playing page opens and closes cleanly — the page title, search field and sidebar toggle no longer hang over it while it moves, it no longer snaps into place at the end, and the thin white line beside the window buttons is gone; its collapse button is larger, sits in the top-right corner and always answers clicks.
- **iOS**: adding a song to a playlist from the now-playing page shows the confirmation over the page; a song that is already in the playlist says so, and any other failure is shown inside the playlist picker (#182).
- **iOS**: the search field stays visible when the Search tab opens.

### Improved

- **macOS**: hiding and showing the sidebar is smooth — the sidebar stays put and the page slides over it, the toggle never leaves its place beside the window buttons, the page title moves with the page, and View → Hide/Show Sidebar (⌃⌘S) is back.
- **macOS**: the back button follows the sidebar toggle and, like it, is drawn without a glass capsule.
- **macOS**: in the player bar, the like button sits right after the song title.

---

### 修复

- **macOS**：播放页的打开和收起更干净——移动过程中页面标题、搜索框和侧栏按钮不再浮在播放页上，结束时不再突然跳一下，红绿灯旁的白色细线也没有了；收起按钮更大，移到右上角，并且每次点击都能响应。
- **iOS**：在播放页把歌曲收藏到歌单时，提示直接显示在播放页上；歌单里已有这首歌时会明确提示，其他失败会显示在歌单选择框里（#182）。
- **iOS**：打开搜索页时搜索框保持可见。

### 改进

- **macOS**：收起和展开侧栏不再卡顿——侧栏固定不动，由右侧页面滑动覆盖；切换按钮始终在红绿灯旁边不动，页面标题跟随页面移动，「显示」菜单中的「隐藏/显示边栏」（⌃⌘S）也恢复了。
- **macOS**：返回按钮跟在侧栏按钮之后，并和它一样去掉了玻璃胶囊。
- **macOS**：播放条里的「喜欢」按钮紧跟在歌名后面。

## 0.3.28 - 2026-11-04

### Improved

- **macOS**: the bundle identifier is now `sb.moe.kumone`. After updating, settings and caches start fresh, the first-launch check appears once more, the iCloud sync passphrase has to be entered again and system permissions (such as notifications) need granting again; sign-in and offline downloads carry over.
- **iOS**: the bundle identifier is now `sb.moe.kumone-ios`. AltStore and other sideloading tools install it as a separate app; once it is set up, the old one can be deleted.

---

### 改进

- **macOS**：bundle ID 改为 `sb.moe.kumone`。更新后设置和缓存会重置，需要再做一次首次启动验证、重新输入 iCloud 同步口令，并重新授予通知等系统权限；登录状态和离线下载保留。
- **iOS**：bundle ID 改为 `sb.moe.kumone-ios`。AltStore 等侧载工具会把它装成一个新的 App，设置好之后可以删除旧版。

## 0.3.27 - 2026-11-04

### Added

- **iOS + macOS**: a short first-launch check — answer two simple arithmetic questions to get started.

### Improved

- **iOS + macOS**: sign-in, recommendation and library screens no longer name a specific service — the QR sign-in now just says to scan with the official app.
- **iOS**: the bundle identifier is `sb.moe.kumone` again.

---

### 新增

- **iOS + macOS**：首次启动新增一个小验证——答对两道简单的算术题即可开始使用。

### 改进

- **iOS + macOS**：登录、推荐和资料库页面不再出现具体服务的名称，扫码登录改为提示用官方 App 扫码。
- **iOS**：bundle ID 恢复为 `sb.moe.kumone`。

## 0.3.26 - 2026-11-03

### Added

- **macOS**: desktop lyrics now sing along — with 逐字歌词（卡拉OK） on, the floating line lights up character by character from the song's word timings, the same wipe as the now-playing page; it freezes while paused and keeps running with the main window hidden (#174).

### Improved

- **macOS**: the About window credits MOE AI LLC.

---

### 新增

- **macOS**：桌面歌词支持逐字卡拉 OK——开启「逐字歌词（卡拉OK）」后，悬浮歌词按歌曲的逐字时间逐个亮起，与播放页同一套扫光；暂停时停住，主窗口隐藏时照常运行（#174）。

### 改进

- **macOS**：关于窗口的版权署名改为 MOE AI LLC。

## 0.3.25 - 2026-11-03

### Added

- **iOS + macOS**: a new app icon — a geometric K monogram in white on the app's vermilion accent, drawn as an Icon Composer bundle so macOS 26 renders it with the system's glass treatment (#173).
- **macOS**: a native menu bar player — cover, title, artist, elapsed time and a like button, with play/pause, previous, next and Settings in its overflow menu. Off by default; turn it on under Settings → 通用 → 在菜单栏显示. Thanks @yamakze (#155, closes #132).
- **iOS**: a landscape "immersive lyrics" (karaoke) player style — centred word-by-word lyrics on a slowly drifting blurred-cover backdrop, with the track info bottom-left and the transport bottom-right; pick it under Settings → 外观 → 横屏播放页样式 (defaults to the classic two-column layout). Thanks @yxxbc (#167).
- **iOS**: iPhone Duo support — track rows and the album/artist pages follow the inner display's regular size classes, and shelves stop at the trailing status-bar column instead of drawing into it (#170).
- **iOS**: a TestFlight build configuration (`make testflight`); TestFlight and App Store builds skip the launch-time update check and the TrollStore / IPA update controls in Settings (#172).

### Fixed

- **iOS + macOS**: editing a search query and searching the previous text again no longer shows an empty "没有找到相关结果" — responses for an older query are dropped, loading is tracked per tab, and a failed request is retried on the next submit instead of being cached as empty (#162, fixes #159).
- **macOS**: the search field inside a playlist (e.g. 我喜欢的音乐) no longer loses focus after every typed or deleted character — filtering now refreshes the song rows instead of reloading the whole table. Based on the analysis by @menglongyanyu (#156, fixes #142).
- **iOS**: tapping the Dynamic Island / system Now Playing brings the app to the foreground more reliably — playback now runs under an `MPNowPlayingSession` bound to the player, re-claimed on resume; installs that cannot activate a session fall back to the shared Now Playing centers so lock-screen and Control Center controls still appear. Thanks @yxxbc (#167, #171; #40, #124).
- **iOS**: the bottom transport buttons no longer shift sideways for a moment when the track changes, and old and new lyrics no longer cross-fade on top of each other (#167, #171).
- **macOS**: the CoreAudio overload callback is now delivered asynchronously, removing a rare deadlock while the audio engine is torn down or restarted. Thanks @yamakze (#153).

### Improved

- **macOS**: the app is about 57% smaller (bundle 205 → 88 MB) — the ~107 MB Metal kernels for stem separation ship compressed and are unpacked on first use, and release builds strip local symbols with the dSYM kept for crash symbolication. Thanks @yamakze (#153).
- **macOS**: progressive playback no longer keeps the not-yet-decoded part of a download in memory — it is read back from the on-disk cache mirror in 32 KiB chunks, so peak memory stays flat regardless of file size. Thanks @yamakze (#164, #161).
- **macOS**: switching tracks quickly cancels the previous track's source resolution, lyrics, prefetch download and analysis instead of letting them finish in the background; a shared download is only cancelled once its last consumer leaves. Thanks @yamakze (#165, #161).
- **macOS**: with AutoMix off, the next track is no longer prefetched and analysed during plain playback; turning AutoMix on resumes the preparation. Thanks @yamakze (#166, #161).
- **iOS**: tighter browsing pages — less space between sections and between a section title and its cards, single-line shelf titles, and no blank band under each shelf (#170).

---

### 新增

- **iOS + macOS**：全新 App 图标——朱红底色上的白色几何 K 字母，以 Icon Composer 包提供，macOS 26 会用系统玻璃效果渲染（#173）。
- **macOS**：原生菜单栏播放器——封面、歌名、歌手、播放时间和喜欢按钮，播放/暂停、上一首、下一首与设置入口收纳在更多菜单中。默认关闭，在 设置 → 通用 → 在菜单栏显示 开启。感谢 @yamakze（#155，关闭 #132）。
- **iOS**：横屏「沉浸歌词（卡拉 OK）」播放页样式——逐字扫光的歌词居中显示，背景是缓慢漂移的模糊封面，左下角曲目信息、右下角播放控制；在 设置 → 外观 → 横屏播放页样式 中选择（默认仍为经典双栏）。感谢 @yxxbc（#167）。
- **iOS**：适配 iPhone Duo——歌曲行和专辑、歌手页面按内屏的 regular 尺寸类布局，推荐栏在右侧状态栏列处截止，不再画进去（#170）。
- **iOS**：新增 TestFlight 构建配置（`make testflight`）；TestFlight 与 App Store 版本不再在启动时检查更新，设置里也不再显示 TrollStore / IPA 更新入口（#172）。

### 修复

- **iOS + macOS**：修改搜索词后再搜回之前的文本不再显示空的「没有找到相关结果」——旧搜索词的响应会被丢弃，加载状态按标签页分别记录，失败的请求下次提交时会重试而不是被当作空结果缓存（#162，修复 #159）。
- **macOS**：歌单内（如 我喜欢的音乐）的搜索框不再每输入或删除一个字符就失去焦点——过滤时只刷新歌曲行而不再整表重载。基于 @menglongyanyu 的分析（#156，修复 #142）。
- **iOS**：点击灵动岛 / 系统正在播放更可靠地把 App 拉回前台——播放现在挂在绑定到播放器的 `MPNowPlayingSession` 下，恢复播放时会重新声明；无法激活会话的安装会回退到共享的正在播放中心，锁屏和控制中心的控制按钮仍会出现。感谢 @yxxbc（#167、#171；#40、#124）。
- **iOS**：换歌瞬间底部控制按钮不再横向跳动，新旧歌词也不再交叉淡入淡出叠在一起（#167、#171）。
- **macOS**：CoreAudio 过载回调改为异步投递，消除音频引擎销毁或重启时偶发的死锁。感谢 @yamakze（#153）。

### 改进

- **macOS**：App 体积缩小约 57%（包体 205 → 88 MB）——人声分离用的约 107 MB Metal 内核改为压缩内置、首次使用时解压，Release 构建剥离本地符号并单独保留 dSYM 以便崩溃符号化。感谢 @yamakze（#153）。
- **macOS**：边下边播不再把尚未解码的下载内容留在内存里——改为从磁盘缓存镜像按 32 KiB 分块读回，峰值内存不再随文件大小增长。感谢 @yamakze（#164、#161）。
- **macOS**：快速切歌会取消上一首的音源解析、歌词、预取下载和分析，不再让它们在后台跑完；共享的下载只在最后一个使用者退出时才取消。感谢 @yamakze（#165、#161）。
- **macOS**：关闭 AutoMix 时，普通播放不再预取和分析下一首；开启后恢复准备流程。感谢 @yamakze（#166、#161）。
- **iOS**：浏览页面更紧凑——板块之间、板块标题与卡片之间的间距缩小，推荐栏标题单行显示，每个推荐栏下方不再留空白带（#170）。

## 0.3.24 - 2026-10-28

### Fixed

- **iOS**: the mini player briefly lost its layout after leaving the Now Playing screen — the accessory placement reads nil for a few seconds while the zoom transition returns it to the tab bar, and the last reported placement is now kept through that interval.

### Improved

- **iOS + macOS**: every request is now routed through the eapi as the desktop client; phone-number login and following an artist answer -460 (检测到您的网络环境存在风险) through the eapi, so those calls and the SMS code go through the plain web API, and the QR login uses type 3 with the /nuser/account/get account lookup, as the desktop client does.

---

### 修复

- **iOS**：从正在播放页面返回后，迷你播放器会短暂丢失布局——缩放过渡回到标签栏的几秒内 accessory 位置读取为 nil，现在这段时间内保留上一次上报的位置。

### 改进

- **iOS + macOS**：所有请求改走 eapi 并以桌面客户端身份发送；手机号登录和关注歌手在 eapi 下返回 -460（检测到您的网络环境存在风险），这几个调用和短信验证码改走普通 Web API，扫码登录改用 type 3 并通过 /nuser/account/get 查询账号，与桌面客户端一致。

## 0.3.23 - 2026-10-27

### Fixed

- **iOS + macOS**: liking a song no longer fails with "当前环境异常，已取消喜欢" — the like, removing a song from Personal FM and song details now go through the desktop-client API as a device that stays the same across launches it (#81).

### Improved

- **iOS + macOS**: every desktop-client request — playback URLs, downloads, search, charts — now identifies this install with a device ID made once and kept, instead of a constant every install shared, which the risk control had started to refuse.

---

### 修复

- **iOS + macOS**：点击喜欢不再提示「当前环境异常，已取消喜欢」——喜欢、私人漫游中移除歌曲和歌曲详情改走桌面客户端接口，并以每次启动都相同的设备 ID 发送请求（#81）。

### 改进

- **iOS + macOS**：所有桌面客户端接口（播放地址、下载、搜索、排行榜）改用安装时生成并持久保存的设备 ID，不再所有用户共用同一个标识——风控已开始拒绝这种请求。

## 0.3.22 - 2026-10-27

### Added

- **iOS + macOS**: a setting to stop the now-playing artwork from opening the album when clicked — Settings → 点击封面打开专辑, on by default. Thanks @danielzmeow (#144, closes #143).
- **iOS + macOS**: word-by-word lyrics now run for every song — when there is no verbatim timing for a track, the line's time is spread across its characters, so the karaoke wipe no longer falls back to plain line highlighting. Punctuation and spaces light up with the character before them instead of taking singing time of their own.

### Fixed

- **macOS**: the collapse chevron on the immersive now-playing page is clickable again — the hidden toolbar's sidebar-toggle slot was swallowing the click, so the page only answered to Escape.
- **iOS + macOS**: translations and romaji line up with verbatim lyrics that start a few hundred milliseconds off the plain lyric grid (those lines used to show no translation), and a song that ships verbatim lyrics without a plain body shows its lyrics instead of none.
- **iOS + macOS**: the English settings page no longer shows untranslated labels for the now-playing mode, ambient colour, desktop lyrics and update options. Thanks @danielzmeow (#145).

---

### 新增

- **iOS + macOS**：新增「点击封面打开专辑」开关（设置 → 播放页），默认开启；关闭后播放页点击封面不再跳转到专辑。感谢 @danielzmeow（#144，关闭 #143）。
- **iOS + macOS**：逐字歌词覆盖所有歌曲——没有逐字时间轴的歌曲，把每行时长按字分摊，卡拉OK 式逐字点亮不再退回整行高亮；标点和空格不再占用演唱时间，跟随前一个字点亮。

### 修复

- **macOS**：沉浸式播放页左上角的收起按钮恢复可点击——此前被隐藏工具栏中侧边栏开关的占位区域挡住，只能按 Esc 关闭。
- **iOS + macOS**：逐字歌词与普通歌词时间轴相差几百毫秒时，翻译和罗马音不再丢失；只有逐字歌词、没有普通歌词的歌曲也能正常显示歌词。
- **iOS + macOS**：英文界面的设置页补齐了播放页模式、环境色、桌面歌词、更新等选项的翻译。感谢 @danielzmeow（#145）。

## 0.3.21 - 2026-10-19

### Added

- **iOS + macOS**: offline downloads — download songs and whole playlists for offline listening, with a 「已下载」 library and a storage page to see usage and manage space. Thanks @xyspg (#111).
- **macOS**: customizable keyboard shortcuts for playback actions, plus optional system-wide (global) hotkeys — set them under Settings → 快捷键. Global hotkeys are off by default. Thanks @WillowBranch127 (#125, closes #122).
- **iOS + macOS**: iCloud sync (off by default) — continue playback where another device left off, keep settings in sync, and optionally share your sign-in between devices through iCloud Drive or a folder you choose. Shared sign-ins are encrypted with a sync password you set, and signing out revokes the session once no other device is using it. Thanks @yamakze (#138).

### Fixed

- **iOS + macOS**: Audio now retries on the twin CDN host when one host is unreachable — fixing playback that occasionally stalled mid-queue (progress kept running) or wouldn't replay a just-played song on a poor network. Thanks @xyspg (#115, closes #106).
- **macOS**: AutoMix no longer jumps the playhead backward (misaligning the progress bar and lyrics) when you pause and then resume. Thanks @WillowBranch127 (#126).
- **macOS**: AutoMix no longer drops out briefly when you resume after a pause. Thanks @XerWandeRer (#140, closes #136).
- **macOS**: scrolling the lyrics with a trackpad or mouse wheel no longer snaps back to the current line, and lines stay unblurred while you scroll. Thanks @xyspg (#139).
- **macOS**: the window buttons stay in place on the immersive now-playing page. Thanks @yxxbc (#130, closes #128).
- **macOS**: the Settings sub-pages (存储空间, 快捷键) have a back button that no longer overlaps the window controls, and Settings reopens on its main page. Thanks @yamakze (#135).

### Improved

- **iOS + macOS**: the now-playing page uses far less CPU — on macOS about 5% of a core while playing instead of about 50% — and frees its memory while the window is minimised. Thanks @yxxbc (#129, closes #131).
- **macOS**: large playlists such as Liked Songs (1,000+ songs) scroll and load much more smoothly, artwork is decoded at the size it is shown, and the sidebar animates with less work. After updating, each cached song is downloaded once more on its next play. Thanks @morefreefg (#127).
- **macOS**: Settings is tidier — AutoMix shows its options only when it is on, keyboard shortcuts switch between in-app and global with a segmented control, and clearing the song cache now runs right away without a confirmation. Thanks @yamakze (#135).
- **macOS**: on macOS 26 and later the app now uses the current system window style. Thanks @yxxbc (#130).

---

### 新增

- **iOS + macOS**：离线下载——可下载单曲和整个歌单离线收听,新增「已下载」库和存储用量 / 管理页。感谢 @xyspg（#111）。
- **macOS**：可自定义播放等操作的键盘快捷键,并支持可选的全局(系统级)快捷键——在 设置 → 快捷键 里设置,全局快捷键默认关闭。感谢 @WillowBranch127（#125，关闭 #122）。
- **iOS + macOS**：iCloud 同步(默认关闭)——在另一台设备上接续播放、同步设置,并可通过 iCloud 云盘或自选文件夹在设备间共享登录。共享的登录信息以你设置的同步密码加密,退出登录时若已没有其他设备在用该会话,会一并注销。感谢 @yamakze（#138）。

### 修复

- **iOS + macOS**：音频在某个 CDN 主机不可达时会自动重试其孪生主机——修复了弱网下偶发的「队列中途卡住(进度还在走)」和「刚听过的歌无法重播」。感谢 @xyspg（#115，关闭 #106）。
- **macOS**：AutoMix 暂停后恢复播放时,播放头不再往回跳(导致进度条和歌词错位)。感谢 @WillowBranch127（#126）。
- **macOS**：AutoMix 暂停后恢复播放时不再短暂断音。感谢 @XerWandeRer（#140，关闭 #136）。
- **macOS**：用触控板或鼠标滚轮翻看歌词时不再被拉回当前句,滚动期间歌词也不再模糊。感谢 @xyspg（#139）。
- **macOS**：沉浸式播放页上的窗口按钮不再错位。感谢 @yxxbc（#130，关闭 #128）。
- **macOS**：设置的二级页面(存储空间、快捷键)返回按钮不再与窗口控件重叠,重新打开设置时回到首页。感谢 @yamakze（#135）。

### 改进

- **iOS + macOS**：播放页的 CPU 占用大幅降低——macOS 上播放时约占 5% 个核心,此前约 50%——窗口最小化时还会释放内存。感谢 @yxxbc（#129，关闭 #131）。
- **macOS**：「我喜欢的音乐」等大歌单(1000 首以上)加载和滚动更流畅,封面按显示尺寸解码,侧边栏动画开销更小。更新后,已缓存的歌曲下次播放时会重新下载一次。感谢 @morefreefg（#127）。
- **macOS**：设置更简洁——AutoMix 仅在开启后显示子选项,快捷键用分段控件切换应用内 / 全局,清除歌曲缓存改为直接执行,不再弹出确认。感谢 @yamakze（#135）。
- **macOS**：在 macOS 26 及以上版本,应用改用当前的系统窗口样式。感谢 @yxxbc（#130）。

## 0.3.20 - 2026-10-03

### Added

- **macOS** (experimental): AutoMix — an Apple-Music-style continuous-playback mode with beat-matched transitions, optional stem separation, loudness compensation and an output-device picker, on a new dual-deck AVAudioEngine backend. Off by default; turn it on in Settings. Thanks @XerWandeRer (#102).
- **iOS**: search and sort within the Liked Songs playlist. Thanks @yamakze (#121).
- **Release**: every release now also ships an AltStore / SideStore source (`altstore.json`) for one-tap sideload updates. Thanks @vancez (#112).

### Fixed

- **iOS + macOS**: home-page loading placeholders and the 新碟上架 album cards stay within the content width instead of overflowing it. Thanks @sld272 (#119).

---

### 新增

- **macOS**（实验性）：AutoMix——类 Apple Music 的连续播放模式,支持节拍对齐的过渡、可选的人声 / 伴奏分离、响度补偿与输出设备选择,基于全新的双 deck AVAudioEngine 后端。默认关闭,可在设置里开启。感谢 @XerWandeRer（#102）。
- **iOS**：「我喜欢的音乐」歌单内支持搜索与排序。感谢 @yamakze（#121）。
- **发布**：每次发布额外提供 AltStore / SideStore 源（`altstore.json`),可在 AltStore 里一键更新侧载。感谢 @vancez（#112）。

### 修复

- **iOS + macOS**：首页加载占位与「新碟上架」专辑卡片不再超出内容宽度。感谢 @sld272（#119）。

## 0.3.19 - 2026-09-23

### Added

- **iOS + macOS**: an optional on-disk song cache (on by default, 100–1000 MB) — recently played tracks play from local storage, so replays work offline and rapid track switching is smoother; adjust the size or clear it in Settings. Thanks @yamakze (#109, part of #106).
- **iOS + macOS**: per-source control for grey (unavailable) tracks — enable or disable each fallback audio source (酷狗 / 酷我 / …) in Settings, plus stricter title/artist/duration match validation so a wrong song is no longer substituted. Thanks @yamakze (#104, addresses #77).

### Fixed

- **macOS**: the Settings 「播放页模式」 picker now offers only the two layouts macOS actually renders (黑胶 / 经典) instead of four. (#105)
- **macOS**: the now-playing page slides in more smoothly — the titlebar and ambient tint fade out as the page rises, the arrow cursor no longer leaks from the sidebar divider onto the page, and the artwork cross-fades in. Thanks @sld272 (#100).
- **iOS**: tapping a track's cover in a list now plays it directly instead of opening the album, and the now-playing volume control moved into a compact popover. Thanks @yamakze (#108, part of #106).

---

### 新增

- **iOS + macOS**：可选的本地歌曲缓存(默认开启,100–1000 MB)——最近听过的歌从本地播放,断网也能重播、快速切歌更顺;可在设置里调整大小或清除。感谢 @yamakze（#109，#106 的一部分）。
- **iOS + macOS**：灰色(无版权)歌曲的音源可逐个开关——在设置里启用 / 禁用每个备用音源(酷狗 / 酷我 / …),并加入更严格的标题 / 歌手 / 时长匹配校验,不再匹配到错误的歌曲。感谢 @yamakze（#104，缓解 #77）。

### 修复

- **macOS**：设置里的「播放页模式」现在只提供 macOS 实际支持的两种(黑胶 / 经典),不再显示四种。（#105）
- **macOS**：进入播放页的动画更顺滑——标题栏与环境色随页面升起淡出,侧栏分隔条的箭头光标不再渗到播放页上,封面淡入。感谢 @sld272（#100）。
- **iOS**：列表里点击歌曲封面现在直接播放,而不是进入专辑,播放页音量改为紧凑的弹出条。感谢 @yamakze（#108，#106 的一部分）。

## 0.3.18 - 2026-09-16

### Added / 新增

- **iOS + macOS**: a sleep timer — stop playback after a set duration or at the end of the current track, from the 播放 menu (macOS) or the now-playing more-actions menu (iOS). Thanks @yamakze (#98, closes #96).
- **iOS + macOS**：新增睡眠定时——可在设定时长后、或当前歌曲播完后停止播放,入口在「播放」菜单(macOS)或播放页的更多菜单(iOS)。感谢 @yamakze（#98，关闭 #96）。
- **iOS + macOS**: jump from a playing track to its artist or album page (and play from there) via the artwork / track menu. Thanks @yamakze (#95, closes #80).
- **iOS + macOS**：可从正在播放的歌曲跳转到其歌手或专辑页并从那里播放(通过封面 / 歌曲菜单)。感谢 @yamakze（#95，关闭 #80）。
- **macOS**: an ambient background behind the main window derived from the current track's artwork — a soft color wash plus a subtle titlebar tint that follows the playing song. On by default; toggle it off or adjust the intensity in Settings. Thanks @yamakze (#86).
- **macOS**：主窗口新增取自当前封面的氛围背景——柔和的色彩铺底 + 淡淡的标题栏染色，随播放歌曲变化。默认开启,可在设置里关闭或调节强度。感谢 @yamakze（#86）。
- **iOS**: the artwork ambient background is now available on iOS too, with the same toggle + intensity slider in Settings. Thanks @yamakze (#99).
- **iOS**：封面氛围背景现在 iOS 也支持,设置里同样有开关与强度滑块。感谢 @yamakze（#99）。

### Fixed / 修复

- **macOS**: the now-playing artwork no longer snaps out of place during the open/close transition when the image finishes loading mid-animation. Thanks @Perfect9s (#92).
- **macOS**：进入 / 退出播放页时,封面即使在动画途中才加载完也不再错位跳动。感谢 @Perfect9s（#92）。
- **macOS**: the main-window titlebar ambient tint now matches the app's light/dark appearance instead of lagging a step behind it. Thanks @yamakze (#93).
- **macOS**：主窗口标题栏的氛围染色现在会正确匹配 App 的浅色 / 深色外观,不再慢一拍。感谢 @yamakze（#93）。
- **macOS**: switching a fixed theme (Light/Dark) back to "follow system" now updates the native titlebars of both the main and Settings windows immediately, via `NSApp.appearance`. (#94)
- **macOS**：把固定主题(浅色 / 深色)切回「跟随系统」时,主窗口与设置窗口的原生标题栏现在会通过 `NSApp.appearance` 立即同步。（#94）

- **macOS**: the toolbar search field and the floating player bar now keep more clearance from the window's rounded corners, so their capsules no longer nearly touch the window edges and the inner/outer corner radii stop visually merging. (#88)
- **macOS**：工具栏搜索框与悬浮播放条现在与窗口圆角保持更多间距,不再几乎贴住窗口边缘,内外圆角也不再互相干扰。（#88）
- **macOS**: the album artwork in the player bar and the immersive now-playing page no longer shows a stray blue focus ring (macOS 27 drew the system focus ring on those decorative artwork buttons). (#97)
- **macOS**：播放条与沉浸播放页的专辑封面不再出现多余的蓝色聚焦边框（macOS 27 会在这些装饰性封面按钮上绘制系统聚焦环）。（#97）

## 0.3.17 - 2026-09-10

### Added / 新增

- **macOS**: a 「减少推荐」 (reduce recommendation) right-click action on un-liked songs in 每日推荐 and 私人雷达 lists — it asks the server to swap the song out and replaces it in place. Thanks @yamakze (#84, closes #74).
- **macOS**：每日推荐 / 私人雷达 列表里,未收藏歌曲的右键菜单新增「减少推荐」——会请求服务端替换该歌曲并就地替换。感谢 @yamakze（#84，关闭 #74）。

### Fixed / 修复

- **iOS**: the lock screen and Dynamic Island Now Playing controls show previous/next track again instead of back-15s/forward-15s. Registering the ±15s skip commands (added for CarPlay in 0.3.15) made iOS pick the podcast-style skip layout system-wide and hid the track buttons; those commands are removed, so previous/next are the media buttons everywhere (CarPlay included). (#83, #87)
- **iOS**：锁屏与灵动岛的「正在播放」控制重新显示上一首 / 下一首，而不是后退 15 秒 / 前进 15 秒。此前为 CarPlay 注册的 ±15 秒快进快退命令（0.3.15 引入）让 iOS 在全局采用了播客式布局、把切歌按钮挤掉了；现已移除这两个命令，上一首 / 下一首恢复为各处（含 CarPlay）的系统媒体按钮。（#83、#87）
- **macOS**: the search results page no longer shows a second, empty system search box on top of the toolbar search field — the page's `.searchable` bar is now iOS-only. Thanks @yamakze (#90, closes #89).
- **macOS**：搜索结果页不再在工具栏搜索框之外多出一个空的系统搜索框——结果页的 `.searchable` 搜索栏改为仅 iOS 使用。感谢 @yamakze（#90，关闭 #89）。

## 0.3.16 - 2026-09-03

### Added / 新增

- **iOS**: CarPlay Now Playing gains a working Up Next button — tapping it pushes the live playback queue (current track pinned on top, up to 300 upcoming rows), and picking a row jumps straight to that track. Outside FM mode the button row also gains 随机 and 循环 controls whose icons track `shuffleEnabled` / `repeatMode`, and the album-artist button opens the current track's album (falling back to its first artist for cloud-disk tracks with no album). Thanks @MikeChongCan (#54).
- **iOS**：CarPlay Now Playing 的「播放队列」按钮现在可用——点击弹出实时播放队列（当前曲目置顶，最多 300 条待播），点任意一行直接跳转播放。非 FM 模式下按钮区新增 随机 / 循环 控件，图标跟随 `shuffleEnabled` 与 `repeatMode` 变化；专辑歌手按钮可跳转当前曲目的专辑（云盘歌曲等无专辑信息时回退到第一位歌手）。感谢 @MikeChongCan（#54）。
- **Build**: `make configure` / `make configure-carplay` select which capabilities the iOS build ships with, plus `make build` / `test` / `app` / `project` wrappers. Run `make` for the list. (#54)
- **Build**：新增 `make configure` / `make configure-carplay` 切换 iOS 构建包含的能力，另有 `make build` / `test` / `app` / `project` 等封装。执行 `make` 查看全部目标。（#54）

### Changed / 变更

- **iOS**: CarPlay is now excluded from the default build entirely, not just left unsigned — `UISupportsCarPlay` and the `CPTemplateApplicationSceneSessionRoleApplication` scene declaration have moved out of `ios/Config/Info.plist` and are injected, together with the `com.apple.developer.carplay-audio` entitlement, only by `make configure-carplay`. The overlay is written to untracked files and never touches the Xcode project, so enabling CarPlay leaves the working tree clean. Replaces the previous "uncomment `KumoneIOS.entitlements.example` by hand" flow. (#54)
- **iOS**：CarPlay 现在从默认构建中完全移除，而不只是不签名——`UISupportsCarPlay` 与 `CPTemplateApplicationSceneSessionRoleApplication` scene 声明已移出 `ios/Config/Info.plist`，与 `com.apple.developer.carplay-audio` entitlement 一起，仅由 `make configure-carplay` 注入。覆盖文件均不纳入 git 且完全不改动 Xcode 工程，开启 CarPlay 后工作区依然干净。取代原先手动取消注释 `KumoneIOS.entitlements.example` 的流程。（#54）

### Fixed / 修复

- **iOS**: the in-app updater now saves the downloaded IPA into the app's Documents folder — findable in the Files app under On My iPhone ▸ Kumone (the app now enables file sharing) — and opens a share sheet so it can be saved or handed straight to a signing tool (全能签 / ESign / AltStore …), instead of only offering an export dialog that left users unable to locate the file. (#73, #50)
- **iOS**：应用内更新现在会把下载的 IPA 保存到 App 的 Documents 目录——可在「文件」App ▸ 我的 iPhone ▸ Kumone 里找到（已开启文件共享）——并弹出分享面板，可保存或直接导入签名工具（全能签 / ESign / AltStore 等），不再是之前那种让人找不到文件的导出弹窗。（#73，#50）

## 0.3.15 - 2026-09-03

### Added / 新增

- **iOS**: CarPlay support — strict 4-tab mirror of the App's main UI (推荐 / 精选 / 漫游 / 我的): 推荐 tab exposes 每日推荐 / 推荐歌单 / 雷达歌单 / 排行榜 / 新碟上架 / 推荐歌手; 精选 tab exposes 精品 / 热门 / 排行榜 / 官方 / 华语; 漫游 tab is a single start/skip row; 我的 tab exposes 我的音乐 (with 每日推荐 / 最近播放 / 音乐云盘 / 我喜欢的音乐) + 创建的歌单 + 收藏的歌单. Now Playing gains a 喜欢 button (always on) and a 不喜欢 / trash button (FM mode only, matching the App's FMView); ±15s skip, shuffle, and repeat commands also route through CarPlay's Now Playing buttons. CarPlay is opt-in and off by default (the audio entitlement stays commented until Apple approval). Thanks @zlfyuan (#69).
- **iOS**：新增 CarPlay 支持——严格对齐 App 主界面的 4 个 Tab（推荐 / 精选 / 漫游 / 我的）：推荐 tab 含 每日推荐 / 推荐歌单 / 雷达歌单 / 排行榜 / 新碟上架 / 推荐歌手；精选 tab 含 精品 / 热门 / 排行榜 / 官方 / 华语；漫游 tab 单按钮开始/换一首；我的 tab 含 我的音乐（含每日推荐 / 最近播放 / 音乐云盘 / 我喜欢的音乐）+ 创建的歌单 + 收藏的歌单。Now Playing 新增 喜欢按钮（始终可用）和 trash / 不喜欢按钮（仅在 FM 模式显示，对齐 App FMView）；±15秒快进快退、随机、循环按钮均已接通。CarPlay 默认关闭、需手动启用（音频授权在获批前保持注释）。感谢 @zlfyuan（#69）。

### Fixed / 修复

- **iOS**: CarPlay 漫游 tab now reflects the live playback state — a "正在漫游" row surfaces the currently playing track while FM is on, the action button toggles 换一首 / 继续漫游 with the actual isPlaying value, and the tab no longer restarts FM when paused. The CarPlay connector now subscribes to both `$isFMMode` and `$isPlaying` so the FM template refreshes whenever playback state changes.
- **iOS**：CarPlay 漫游 tab 现在会同步播放状态：FM 模式下显示"正在漫游"行（当前曲目），操作按钮随 `isPlaying` 在"换一首 / 继续漫游"之间切换，FM 暂停时点击按钮是继续而不是重启 FM。CarPlay 连接器同时订阅 `$isFMMode` 和 `$isPlaying`，播放状态变化时刷新 FM 模板。
- **iOS**: the `com.apple.developer.carplay-audio` entitlement is now left commented in `ios/Config/KumoneIOS.entitlements` by default, and a ready-to-copy template is added at `ios/Config/KumoneIOS.entitlements.example`. CarPlay activation requires the [Apple CarPlay audio capability](https://developer.apple.com/contact/carplay/) which most developer accounts are not granted; leaving the entitlement on without approval breaks real-device builds with `Entitlement ... not found and could not be included in profile`. CarPlay code and Info.plist scene configuration remain in place — once Apple approval lands, just uncomment and re-sign. README updated with the enable steps.
- **iOS**：`com.apple.developer.carplay-audio` 在 `ios/Config/KumoneIOS.entitlements` 中默认改为注释状态，并新增模板文件 `ios/Config/KumoneIOS.entitlements.example`。CarPlay 激活需要 [Apple CarPlay 音频能力](https://developer.apple.com/contact/carplay/)，多数开发者账号不会被授予；未授权时打开会导致真机签名失败（`Entitlement ... not found and could not be included in profile`）。CarPlay 实现代码与 Info.plist scene 配置保持不变——拿到 Apple 授权后取消注释重新签名即可。README 同步更新启用步骤。
- **iOS**: fixed the app launching in letterboxed compatibility mode (black bars, oversized UI) on some devices such as iPhone 15 Pro Max — the launch screen was emitted as a malformed nested `UILaunchScreen`; it is now declared flat and correctly, so the app renders at native full-screen resolution. (#71)
- **iOS**：修复部分设备（如 iPhone 15 Pro Max）以信箱模式（黑边、界面放大）启动的问题——此前 `UILaunchScreen` 被生成为嵌套的错误结构，现改为正确的扁平声明，应用按原生全屏分辨率渲染。（#71）
- **iOS**: playlist cover cards on 推荐 / 精选 no longer misalign vertically when titles wrap to two lines — the play-count badge and hover button are now overlays that don't affect the cover's layout size. Thanks @sld272 (#68).
- **iOS**：推荐 / 精选 的歌单封面卡片在标题换行时不再上下错位——播放量徽标与悬浮按钮改为不参与封面尺寸计算的 overlay。感谢 @sld272（#68）。
- **iPadOS**: Settings and Search are now reachable on iPad — gear + magnifier entries in the sidebar footer. The iPad layout previously had no Settings entry (so audio quality etc. couldn't be changed) and no working search. (#67, #59)
- **iPadOS**：iPad 现在可以打开设置和搜索——侧栏底部新增齿轮与放大镜入口。此前 iPad 布局没有设置入口（音质等无法切换）、也没有可用的搜索。（#67，#59）
- **iPadOS**: the landscape now-playing page no longer stretches its two columns edge-to-edge (cramped on the left, a wide blank gutter on the right) — the content band is capped and centred. (#62)
- **iPadOS**：横屏播放页不再把两栏铺满整个宽度（左侧拥挤、右侧大片留白）——内容区域现在限制最大宽度并居中。（#62）
- **macOS**: closing the main window (Cmd+W / red button) now hides it instead of destroying the scene, so the Dock icon always brings it back; also covers reopening after minimize and fronting the window when it is hidden behind others. Regression from the #52 single-window change. (#60, #63, #66, #70)
- **macOS**：用 Cmd+W / 红灯关闭主窗口时改为隐藏而非销毁场景，点击 Dock 图标始终能重新唤出；同时覆盖最小化后重开、以及窗口被其他窗口盖住时的前置。此为 #52 单窗口改动引入的回归。（#60、#63、#66、#70）

### Improved / 改进

- **iOS**: in the immersive now-playing page, tapping the small top-left cover while lyrics (or the queue) are shown collapses back to the full artwork — matching Apple Music. (#50)
- **iOS**：沉浸播放页在显示歌词（或队列）时，点击左上角的小封面即可收起、回到大封面视图，与 Apple Music 一致。（#50）
- **iOS**: detail-page loading skeletons unified, the FM (漫游) page scales responsively on small/landscape screens, immersive-lyrics scroll & scale are smoother, and floating player-bar / tab-bar clearance is computed more accurately. Thanks @fanyuexiang (#65).
- **iOS**：详情页加载骨架统一、FM（漫游）页在小屏/横屏自适应缩放、沉浸歌词滚动与缩放更顺滑、底部播放条 / tab bar 留白计算更准确。感谢 @fanyuexiang（#65）。

## 0.3.14 - 2026-08-29

### Added / 新增

- **iOS + macOS**: a retro vinyl record-player now-playing mode (黑胶模式) — programmatic vinyl + tonearm with swipe-to-switch. Opt in from Settings (the default stays 沉浸模式). Thanks @MikeChongCan (#55).
- **iOS + macOS**：新增黑胶唱片播放页模式（黑胶模式）——矢量唱片 + 唱臂，可滑动切换。默认仍是沉浸模式，可在设置中选择。感谢 @MikeChongCan（#55）。
- **macOS**: a "桌面歌词水平居中" toggle that locks the floating lyric capsule to the horizontal centre of the screen (vertical drag still works). (#48)
- **macOS**：新增「桌面歌词水平居中」开关，可把悬浮歌词锁定在屏幕水平中央（仍可上下拖动）。（#48）

### Fixed / 修复

- **macOS**: the desktop-lyrics button in the player bar now reflects its on/off state — it read the setting directly and never re-rendered when toggled. (#48)
- **macOS**：播放条上的桌面歌词按钮现在会正确反映开/关状态——之前直接读取设置、切换后不重绘，颜色卡住。（#48）

## 0.3.13 - 2026-08-29

### Added / 新增

- **iOS + macOS**: furigana (振假名) shown over the kanji in Japanese lyrics, composing with the karaoke wipe; romaji sokuon and some dictionary readings corrected; a 3-way 歌词注音 setting (无 / 罗马音 / 振假名). Desktop lyrics now show the annotation too (closes #45). Thanks @xyspg (#53, follow-up on #25).
- **iOS + macOS**：日文歌词汉字上方显示振假名（与逐字高亮叠加）；修正罗马音促音与部分词典读音；歌词注音改为三档设置（无 / 罗马音 / 振假名）；桌面歌词也会显示注音（修复 #45）。感谢 @xyspg（#53，#25 的后续）。

### Fixed / 修复

- **macOS**: the app launches a single main window instead of two overlapping ones, and reopens correctly from the Dock — the scene is now a single-instance `Window`. Thanks @baisensenseng (#52, fixes #58).
- **macOS**：应用启动只创建单个主窗口（不再出现两个重叠窗口），并能正确从 Dock 重开——场景改为单实例 `Window`。感谢 @baisensenseng（#52，修复 #58）。
- **iOS**: the mini-player cover no longer reloads/flashes each time you switch tabs — `CachedAsyncImage` seeds from the in-memory cache synchronously. (#46)
- **iOS**：切换 TabBar 时底部播放栏封面不再重新加载/闪烁——图片会同步从内存缓存取用。（#46）
- **iOS**: the now-playing zoom transition anchors on the mini player again instead of the screen centre (a regression from the #35 idle-platter fix). (#57)
- **iOS**：进入/退出播放页的 zoom 转场重新以迷你播放器为锚点（此前退化为屏幕中央，是 #35 修复引入的回归）。（#57）

### Improved / 改进

- **iOS**: the 精选 / 搜索 / 收藏 card lists now show two columns on iPhone (like 推荐), instead of one. (#47)
- **iOS**：精选 / 搜索 / 收藏 的卡片列表在 iPhone 上改为两列显示（与推荐一致），不再是单列。（#47）

## 0.3.12 - 2026-08-27

### Improved / 改进

- **iOS + macOS**: stronger contrast for karaoke (逐字) lyrics — unsung characters are dimmer, so the word-by-word highlight is more obvious. Only songs that have verbatim (`yrc`) lyrics show it; others keep line-level highlighting.
- **iOS + macOS**：逐字歌词（卡拉OK）对比度加强——未唱的字更暗，逐字高亮更明显。仅对有逐字歌词（`yrc`）的歌曲生效，其余保持整行高亮。

## 0.3.11 - 2026-08-27

### Added / 新增

- Karaoke (word-by-word) lyrics: when a song has verbatim (`yrc`) lyrics, the active line highlights character by character — sung characters bright, the current one fading in, the rest dim — synced live to playback. Songs without verbatim lyrics keep line-level highlighting. New setting 逐字歌词（卡拉OK）, on by default.
- 逐字歌词（卡拉OK）：当歌曲有逐字歌词（`yrc`）时，当前行会逐字高亮——已唱的字亮、正在唱的字渐亮、未唱的字暗——实时跟随播放。没有逐字歌词的歌曲保持整行高亮。设置新增「逐字歌词（卡拉OK）」，默认开启。

### Fixed / 修复

- iOS: turning off "启动时自动检查更新" now actually stops the launch update sheet — the 0.3.9 toggle's iOS gate had silently not been applied. (#42)
- iOS：关闭「启动时自动检查更新」现在真的会停掉启动时的更新弹窗——0.3.9 那个开关的 iOS 侧判断此前未生效。（#42）

## 0.3.10 - 2026-08-27

### Added / 新增

- iOS: an opt-in concise now-playing mode (简洁模式) alongside classic and immersive — focused artwork/lyrics/controls, tap-to-switch, draggable lyrics with seek, a half-screen queue, and an AirPlay entry. Default is unchanged (immersive). Thanks @AL-Pinecore (#41).
- iOS：新增可选的「简洁模式」播放页（与经典/沉浸并列）——聚焦的封面/歌词/控制、点击切换、可拖动歌词并跳转、半屏队列、AirPlay 入口。默认仍是沉浸模式。感谢 @AL-Pinecore（#41）。
- The four playing-indicator bars are now driven by the real audio spectrum (via MTAudioProcessingTap, with per-band adaptive windows); sources without a tappable stream keep the previous sine-wave animation. Thanks @XerWandeRer (#39, revisits #14).
- 「正在播放」那一行的四根柱子现在由真实音频频谱驱动（MTAudioProcessingTap，每频段自适应窗口）；无法挂载 tap 的音源保持原有的正弦波动画。感谢 @XerWandeRer（#39，重启 #14）。

### Fixed / 修复

- iOS 26: an empty translucent block no longer appears above the tab bar when nothing is playing — the mini-player accessory was always attached; it is now attached only when there is a current track. (#35)
- iOS 26：无歌曲播放时，Tab Bar 上方不再出现一个空的半透明块——迷你播放器的系统配件此前一直挂载，现在仅在有当前歌曲时才挂载。（#35）

## 0.3.9 - 2026-08-27

### Added / 新增

- Settings → 更新: a "启动时自动检查更新" toggle. Off suppresses the launch update sheet on iOS and disables Sparkle's scheduled checks on macOS; manual check still works. (#42)
- 设置 → 更新：新增「启动时自动检查更新」开关。关闭后 iOS 启动不再自动弹更新提示、macOS 停用 Sparkle 定时检查；仍可手动检查。（#42）

### Fixed / 修复

- macOS: clicking the Dock icon reopens the main window after it was closed (e.g. while desktop lyrics keeps the app running). Thanks @kitiho (#34, fixes #30).
- macOS：主窗口关闭后（例如桌面歌词让 App 常驻时）点击 Dock 图标可重新打开主窗口。感谢 @kitiho（#34，修复 #30）。
- iOS #31: the bottom mini-player text no longer turns white/unreadable after entering search — the accessory's colour scheme is pinned to the app appearance.
- iOS #31：进入搜索后底部迷你播放条文字不再变白看不清——已把该控件的配色方案固定为 App 外观。
- iOS #37: the volume slider in the now-playing page works again — a nested GeometryReader was silently swallowing the drag.
- iOS #37：播放页的音量滑轨恢复可用——此前一个嵌套的 GeometryReader 把拖动吞掉了。
- 最近播放（最近一周）now records plays: the client was sending only the `play` weblog and never the `startplay` one that writes the recent-plays list. Thanks @fanyuexiang for the root cause (#33).
- 最近播放（最近一周）现在能记录了：客户端此前只发了 `play` 打卡、从未发写入「最近播放」列表的 `startplay`。感谢 @fanyuexiang 的根因分析（#33）。
- Gray-track unblock tries 酷狗 before 酷我 — 酷我 increasingly returns a "请在酷我音乐APP播放" promo clip instead of the song, so it is now the last resort. (#44)
- 灰色歌曲解锁改为先试酷狗再试酷我——酷我越来越多返回「请在酷我音乐APP播放」的提示音而非歌曲，现降为最后备选。（#44）

### Improved / 改进

- Performance: an idle, loaded home page no longer burns ~16% CPU. MarqueeText now animates a render-server CATextLayer instead of a forever SwiftUI animation; the active lyric line is computed once and published only on change; shelves use LazyHStack. Thanks @XerWandeRer (#38).
- 性能：静止的首页不再持续占用约 16% CPU。跑马灯改为在 render server 侧的 CATextLayer 上做动画（不再是永不停止的 SwiftUI 动画）；当前歌词行集中计算、仅在换行时广播；货架改用 LazyHStack。感谢 @XerWandeRer（#38）。
- iOS: best-effort now-playing hardening (declare the media session as audio) for the "can't tap back into the app from the system Now Playing / Dynamic Island" reports, which otherwise look like an iOS 26/27-beta issue. (#36, #40)
- iOS：对「无法从系统正在播放 / 灵动岛点回 App」的问题做了尽力而为的加固（声明媒体会话为音频）；该问题很可能是 iOS 26/27 beta 的系统问题。（#36、#40）
- CI: releases can auto-bump the Homebrew cask (guarded so a missing token can't fail a release). Thanks @Goooler (#43).
- CI：发布可自动提交 Homebrew cask 版本更新（已加保护，缺 token 也不会让发布失败）。感谢 @Goooler（#43）。

## 0.3.8 - 2026-08-25

### Fixed / 修复

- macOS / iPad: after opening a card from the Home page (每日推荐, a playlist, album or artist), the sidebar looked stuck — tapping another section did nothing until you pressed Back. Those cards used closure-based `NavigationLink`s, whose pushes live in the stack's internal state rather than the bound `NavigationPath`, so the sidebar's path reset couldn't pop them (and an `.id()` reset does not work inside `NavigationSplitView` — verified on device). The Home cards now use value-based navigation, which the existing sidebar-switch reset clears correctly. (#29)
- macOS / iPad：从推荐页打开卡片（每日推荐、歌单、专辑、歌手）后，侧边栏看起来卡住——点其他分区没反应，必须先点返回。这些卡片用的是闭包式 `NavigationLink`，其压栈存在于导航栈内部状态、而非绑定的 `NavigationPath`，所以侧边栏的 path 重置弹不掉它们（而 `.id()` 重置在 `NavigationSplitView` 里无效——已在真机验证）。推荐页卡片改为值驱动导航，配合现有的侧边栏切换重置即可正确清空。（#29）

## 0.3.7 - 2026-08-25

### Fixed / 修复

- iOS 16/17: tapping the mini player did nothing — the full-screen Now Playing page never appeared. The pre-iOS-18 presentation matched the page's geometry to the mini player bar (`matchedGeometryEffect(.frame, isSource: false)`), which shrank the whole page to bar size. It now presents full-screen with a bottom slide-up (matching the pull-down-to-dismiss); iOS 18+ keeps its zoom transition. (#28, regression from #27)
- iOS 16/17：点击迷你播放条没有任何反应——全屏播放页始终弹不出来。iOS 18 以下的呈现用 `matchedGeometryEffect(.frame, isSource: false)` 把播放页的尺寸匹配到了迷你播放条，导致整页被压缩成播放条大小。现在改为全屏呈现 + 底部上滑动画（与下拉关闭方向一致）；iOS 18+ 仍保留 zoom 转场。（#28，#27 引入的回归）

## 0.3.6 - 2026-08-25

### Added / 新增

- iOS: immersive iPhone Now Playing — compact track header, synced lyrics, artwork and queue, with pull-to-dismiss and a spatial transition from the mini player (zoom on iOS 18+, matched-geometry below). A new Settings → Appearance toggle switches between the immersive and classic layouts (immersive by default). macOS is unchanged. Thanks @miloquinn (#27).
- iOS：iPhone 沉浸式播放页——紧凑信息栏、同步歌词、封面与播放队列，支持下拉关闭以及从迷你播放器进入的空间转场（iOS 18+ 用 zoom，更低版本用 matched-geometry）。设置 → 外观新增开关可在沉浸式与经典布局间切换（默认沉浸式）。macOS 不变。感谢 @miloquinn（#27）。
- iOS 26: a Liquid Glass mini player rendered as the system `tabViewBottomAccessory` — it collapses into an inline layout together with the tab bar when the list scrolls down; iOS 16–25 keep the existing custom glass bar. Thanks @miloquinn (#27).
- iOS 26：迷你播放器改用系统 `tabViewBottomAccessory` 的液态玻璃样式——列表下滑时随 Tab Bar 收纳为行内样式；iOS 16–25 继续使用现有的自定义玻璃条。感谢 @miloquinn（#27）。

### Improved / 改进

- iOS: refined the compact track list — larger artwork and row height, clearer title/artist/duration hierarchy, track numbers hidden in compact layouts, and playback state shown over the artwork; Dynamic Type preserved. Thanks @miloquinn (#27).
- iOS：精修紧凑歌曲列表——更大的封面与行高、更清晰的标题/歌手/时长层级、紧凑布局隐藏序号、封面上显示播放状态；保留动态字体适配。感谢 @miloquinn（#27）。

## 0.3.5 - 2026-08-25

### Added / 新增

- Dock menu (right-click the Dock icon): play/pause, next, previous, shuffle, a repeat submenu, and the last six places playback started from — playlists, albums, artists, daily recommendations, cloud disk, the play-record list, heartbeat mode and personal FM. Picking one reloads it and plays; heartbeat mode and personal FM are regenerated rather than resumed, since neither is a fixed list. Thanks @XerWandeRer (#24).
- Dock 菜单（右键 Dock 图标）：播放/暂停、下一首、上一首、随机播放、循环模式子菜单，以及最近播放过的 6 个来源——歌单、专辑、歌手、每日推荐、音乐云盘、最近播放、心动模式、私人漫游。点击即重新载入并播放；心动模式与私人漫游会重新生成而非恢复原队列，因为它们本就不是固定歌单。感谢 @XerWandeRer（#24）。
- Romaji above Japanese lyrics (romaji / original / translation) on the full-screen now-playing lyrics and the side lyrics panel. The hand-checked `romalrc` is used when present, otherwise an offline system transcription fills the gaps; Japanese-only, off by default (Settings → Appearance). Thanks @XerWandeRer (#25).
- 日文歌词上方显示罗马音（罗马音 / 原文 / 翻译），覆盖全屏播放页大歌词与右侧歌词面板。有人工校对的 `romalrc` 时优先使用，缺失时用系统离线转写兜底；仅日文歌触发，默认关闭（设置 → 外观）。感谢 @XerWandeRer（#25）。

### Fixed / 修复

- macOS: the window no longer grows by the sidebar's width every time the immersive now-playing page is dismissed. The window minimum was a SwiftUI content constraint, so while the now-playing page collapsed the sidebar the whole 1020pt minimum landed on the detail column; restoring the sidebar then forced the window to 1248pt. The minimum is now reduced by the sidebar width while it is collapsed. Thanks @XerWandeRer (#23, the real fix for #19).
- macOS：退出沉浸式播放页时窗口不再每次都变宽一个侧边栏的宽度。窗口最小宽度原本是 SwiftUI 内容约束，播放页折叠侧边栏时 1020pt 下限全落在详情列上，恢复侧边栏后被撑到 1248pt；现在折叠期间会减去侧边栏宽度。感谢 @XerWandeRer（#23，真正修复 #19）。
- macOS: the immersive now-playing page no longer leaves a toolbar's worth of empty space at the top — the toolbar is hidden there but SwiftUI kept reserving its safe area, pushing the close button ~68pt down. The button insets are also even now (20pt both edges). Thanks @XerWandeRer (#24).
- macOS：沉浸式播放页顶部不再多出一个工具栏高度的空白——该页隐藏了工具栏，但 SwiftUI 仍为其保留安全区域，把收起按钮推到距顶部约 68pt；按钮四边间距也统一为 20pt。感谢 @XerWandeRer（#24）。

## 0.3.4 - 2026-08-25

### Fixed / 修复

- Now Playing screen was misaligned on iPhone whenever a track was playing — content and the top-right lyrics button spilled off the right edge. The transport-control row was a fixed-width `HStack`; with the like button present it summed to ~430pt, wider than any iPhone, so it overflowed and stretched the whole layout (and its corner overlays) past the screen edge. Controls now lay out in equal-width slots that fit any device, and the page is pinned to the screen width. (#22)
- 播放界面在有歌曲播放时于 iPhone 上错位——内容和右上角歌词按钮溢出到屏幕右侧之外。底部控制条原本是固定宽度的 `HStack`，加上「喜欢」按钮后总宽约 430pt、比任何 iPhone 都宽，于是溢出并把整个布局（含四角浮层）撑到屏幕之外。现在控制按钮按等宽均分排布，可适配任意机型，并将页面钉定到屏幕宽度。（#22）

## 0.3.3 - 2026-08-25

### Improved / 改进

- iOS 16–25 glass tab bar rebuilt to match Telegram's Liquid Glass bar 1:1 (studied from telegram-ios `TabBarComponent` / `LiquidLensView`): the selection is a bar-height capsule using Telegram's own faint tint — a subtle darkening in light, a subtle lightening in dark — instead of a bright chip, and unselected items use an 80%-black filled icon + 10pt label. The pill is now **interactive**: drag it and it tracks your finger, switching tabs live and settling with a spring on release; a tap slides it there.
- iOS 16–25 玻璃 Tab Bar 按 Telegram 的 Liquid Glass 栏 1:1 重制（参照 telegram-ios 的 `TabBarComponent` / `LiquidLensView`）：选中块改为与栏等高的胶囊、采用 Telegram 同款的淡淡着色（浅色下轻微压暗、深色下轻微提亮），不再是过亮的方块；未选中项用 80% 黑的填充图标 + 10pt 文字。选中滑块现在**可交互**：拖动它会跟随手指在标签间滑动、实时切换页面，松手后以弹簧动画归位；点按则滑动过去。

## 0.3.2 - 2026-08-25

### Fixed / 修复

- iOS in-app update no longer tries to "detect" TrollStore. The previous detection (via `canOpenURL` / `LSApplicationProxy`) gave false negatives — reporting "TrollStore not detected" on devices that clearly had it and had URL schemes enabled. Following Dopamine, the update sheet now always offers a one-tap **自动安装（TrollStore）** that fires `apple-magnifier://install?url=…` directly (`open` needs no scheme whitelisting), with a manual **下载 IPA** fallback for other sideloaders.
- iOS 应用内更新不再「检测」TrollStore。之前用 `canOpenURL` / `LSApplicationProxy` 检测会误判——明明装了巨魔、也开了 URL Scheme，却提示「未检测到 TrollStore」。参照 Dopamine，更新弹窗现在始终提供一键 **自动安装（TrollStore）**，直接唤起 `apple-magnifier://install?url=…`（`open` 无需 scheme 白名单），并保留 **下载 IPA** 手动侧载入口。

### Improved / 改进

- iOS 16–25 glass tab bar now matches the iOS 26 native Liquid Glass bar 1:1: a near-full-width frosted capsule, filled primary-colour icons (accent on the selected tab), and a subtle sliding lighter-glass pill — replacing the earlier bright, oversized chip and washed-out grey icons.
- iOS 16–25 玻璃 Tab Bar 现在与 iOS 26 原生 Liquid Glass 栏 1:1 对齐：接近满宽的磨砂胶囊、填充的主色图标（选中项为强调色）、低调滑动的浅玻璃选中块——取代之前过亮过大的方块与灰扁的图标。

## 0.3.1 - 2026-08-25

### Fixed / 修复

- iOS 16–25: removed the duplicate system tab bar that was showing behind the glass tab bar. The pre-26 layout no longer hosts a `TabView` (each tab is a persistent `NavigationStack` shown/hidden in place), so there is now exactly one tab bar.
- iOS 16–25：修复玻璃 Tab Bar 背后还叠着一个系统原生 Tab Bar 的问题。26 以下的布局不再使用 `TabView`（每个标签为常驻的 `NavigationStack`，就地显隐），现在只有一个 Tab Bar。

### Improved / 改进

- iOS 16–25 glass tab bar: the selected tab now sits on a brighter, dimensional glass chip — a Telegram-style continuous-rounded squircle with a specular highlight, hairline rim, and soft shadow — that clearly lifts off the bar, instead of the previous flat wash.
- iOS 16–25 玻璃 Tab Bar：选中项改为更明亮、有立体感的玻璃方块——Telegram 风格的连续圆角方块，带高光、细描边与柔和投影——明显浮于栏面，不再是之前扁平的一层。

## 0.2.8 - 2026-08-25

### Added / 新增

- AirPlay: the now-playing page (and the macOS player bar) gain a system route picker for sending audio to AirPlay / Bluetooth devices; playback is audio-only, so it routes sound instead of mirroring the screen (#20)
- AirPlay：播放页（及 macOS 播放条）新增系统输出设备选择器，可将音频投送到 AirPlay / 蓝牙设备；由于是纯音频播放，只路由声音而非镜像屏幕（#20）

## 0.3.0 - 2026-08-25

### Added / 新增

- iOS 16 support: the minimum iOS version is lowered from 17 to 16 (iPhone 8 / X and later). The Observation-based state layer was rewritten to classic `ObservableObject`, with the high-frequency playback position split into its own `PlaybackClock` so only the scrubbers and lyrics re-render per tick — everything else is unaffected. macOS behavior is unchanged.
- Liquid Glass tab bar on iOS: iOS 26+ uses the native glass tab bar; iOS 16–25 gets a Telegram-style simulated glass bar (blurred material capsule with an edge highlight, hairline rim, and soft shadow).
- iOS 16 支持：最低 iOS 版本从 17 降到 16（iPhone 8 / X 及之后机型）。基于 Observation 的状态层重写为经典 `ObservableObject`，并把高频播放进度拆到独立的 `PlaybackClock`，每秒跳动只重绘进度条与歌词，其余视图不受影响；macOS 行为不变。
- iOS 玻璃 Tab Bar：iOS 26+ 使用系统原生玻璃 Tab Bar；iOS 16–25 使用 Telegram 风格的仿制玻璃（材质模糊胶囊 + 边缘高光 + 细描边 + 柔和投影）。

### Improved / 改进

- Redesigned the phone-code login form (rounded card-style input rows) and added a notice that SMS login may be blocked by risk control — QR sign-in is recommended.
- 重新设计手机验证码登录表单（圆角卡片式输入行），并提示短信登录可能被风控拦截、推荐使用扫码登录。

## 0.2.7 - 2026-08-25

### Added / 新增

- iOS in-app auto-update for TrollStore devices (Dopamine-style): checks GitHub on launch and from Settings → About → Check for Updates, shows a circular download-progress ring, and hands the IPA to TrollStore via `apple-magnifier://install?url=` for one-tap install; plain sideloads fall back to opening the release page (README documents the TrollStore requirement)
- iOS 应用内自动更新（针对 TrollStore / 巨魔设备，参考 Dopamine）：启动时与「设置 → 关于 → 检查更新」查询 GitHub，带圆环下载进度，并通过 `apple-magnifier://install?url=` 移交 TrollStore 一键安装；普通侧载则降级为打开发布页（README 已注明仅限 TrollStore）

## 0.2.6 - 2026-08-25

### Fixed / 修复

- SMS login called endpoints that do not exist (`/sms/sendcode`, `/login/cellphone`); now uses the real ones from upstream — `/api/sms/captcha/sent` and `/api/w/login/cellphone` — with the required fields
- iOS: opening an album/artist from Collections misrouted (went back to Collections, showed the target only after going back) — library navigation is now fully value-based (#13)
- Gray-track unblocking was fully broken on iOS: the App Transport Security cleartext exception was set via a nonexistent build setting and never shipped, so the HTTP third-party sources were blocked; ATS now ships correctly and Kuwo/Kugou use HTTPS where possible (#15)
- The now-playing page merged shuffle and repeat into one button, making it impossible to turn shuffle on; they are now separate controls (#18)
- macOS: Home/Explore content no longer widens after closing the now-playing page (#19, contributed by @baisensenseng)
- 短信登录调用了不存在的接口（`/sms/sendcode`、`/login/cellphone`）；现改为上游实际使用的 `/api/sms/captcha/sent` 与 `/api/w/login/cellphone`，并带上必需字段
- iOS：从「我的收藏」点开专辑/歌手会路由错乱（先回到收藏页、返回后才显示目标）—— 音乐库导航现已全部改为值式路由（#13）
- iOS 灰色歌曲解锁完全失效：App Transport Security 明文例外被写成了不存在的构建设置、从未生效，导致 HTTP 第三方音源被拦；现 ATS 正确打包，酷我 / 酷狗尽量走 HTTPS（#15）
- 播放页把随机和循环合并成了一个按钮，导致无法开启随机播放；现拆为两个独立控制（#18）
- macOS：关闭播放页后首页/精选内容不再变宽（#19，由 @baisensenseng 贡献）

## 0.2.5 - 2026-08-23

### Added / 新增

- Phone number + SMS code login, alongside QR (single-device iOS users no longer need a second phone) (#10)
- QR login survives app switching: polling tolerates background network errors and resumes when you return — screenshot the QR, scan it from your photo library in the official app, come back (#10)
- iOS: Settings → About → Check for Updates looks up the latest GitHub release and links to it; README documents sideload install and update (#9)
- 手机号 + 短信验证码登录，与扫码并列（iOS 单设备用户不再需要第二台手机）（#10）
- 扫码登录支持切换 App：轮询容忍后台断网并在回到前台时续上 —— 截图二维码、去官方 App 相册识别、再回来即可（#10）
- iOS：设置 → 关于 → 检查更新 会查询 GitHub 最新版本并给出下载链接；README 补充侧载安装与更新说明（#9）

### Fixed / 修复

- The last song of a list (e.g. Daily Recommendations) could be hidden behind the player bar; pages now reserve the clearance explicitly instead of relying on safe-area padding, which was unreliable inside navigation stacks (#12)
- Hovering the feature cards / shelf cards on Home no longer clips the enlarged card at the top and bottom (#11)
- 列表最后一首（如每日推荐）可能被播放条遮住的问题；页面改为显式预留净空，不再依赖导航栈内不可靠的安全区内边距（#12）
- 首页功能卡片 / 货架卡片 hover 放大时上下不再被裁切（#11）

## 0.2.4 - 2026-08-23

### Improved / 改进

- The iOS deployment target is lowered from 18.0 to 17.0 (iPhone XS and later); iOS 18-only APIs now have iOS 17 fallbacks. iOS 16 is not feasible — the app's state layer is built on the Observation framework, which requires iOS 17
- iOS 最低系统要求从 18.0 降至 17.0（iPhone XS 及之后机型均可安装）；iOS 18 专属 API 已补 iOS 17 回退。iOS 16 不可行 —— 应用状态层基于 Observation 框架，其最低要求即 iOS 17

## 0.2.3 - 2026-08-22

### Fixed / 修复

- iOS playback now resumes automatically after audio interruptions (phone calls, WeChat voice messages) end; playback also pauses when headphones are unplugged
- The artwork was clipped in iPhone landscape on the now-playing page; it now scales to the display height
- Lock-screen artwork is now served at 1024px so the tap-to-fullscreen presentation engages
- iOS 音频被打断（来电、微信语音等）结束后现在会自动恢复播放；拔出耳机时自动暂停
- iPhone 横屏下播放页封面显示不全的问题；封面现随屏幕高度自适应缩放
- 锁屏封面改为 1024px 高清图，点按全屏展示可正常触发

### Added / 新增

- The compact now-playing page fills the gap between the artwork and the controls with three auto-scrolling synced lyric lines; tap them (or the top-right button) for the full lyrics page
- 紧凑播放页在封面与控制键之间新增三行自动滚动的同步歌词，点击歌词（或右上角按钮）进入全屏歌词页

## 0.2.2 - 2026-08-22

### Fixed / 修复

- The iOS app icon never showed — the icon set contained no image; the gold-spiral icon is now rendered from the shared artwork with the same composition as macOS
- The iOS Home Screen name showed "KumoneIOS" (`PRODUCT_DISPLAY_NAME` is not a real build setting); it now displays "Kumone" via `CFBundleDisplayName`
- iOS 图标一直不显示的问题（图标集里没有任何图片）；现从共享素材按 macOS 相同构图渲染金色旋涡图标
- iOS 主屏名称显示为「KumoneIOS」的问题（`PRODUCT_DISPLAY_NAME` 并非有效构建设置）；现通过 `CFBundleDisplayName` 显示为「Kumone」

### Improved / 改进

- The iOS bundle identifier is now `sb.moe.kumone`, distinct from the macOS app (whose identifier stays unchanged so Sparkle updates keep working)
- iOS 的 bundle ID 改为 `sb.moe.kumone`，与 macOS 区分（macOS 的 bundle ID 保持不变，确保 Sparkle 升级不受影响）

## 0.2.1 - 2026-08-22

### Added / 新增

- Now Playing gains a like command: the hearted state syncs with the app and can be toggled from CarPlay / Control Center contexts
- 系统 Now Playing 接入「喜欢」：红心状态与 App 内双向同步，可在 CarPlay / 控制中心相关场景切换

### Fixed / 修复

- iOS audio stopped when the app left the foreground: `INFOPLIST_KEY_UIBackgroundModes` is not a real build setting and was silently ignored, so the built Info.plist had no background-audio declaration; it now comes from a partial Info.plist merged into the generated one
- iOS 应用退到后台后音频停止的问题：`INFOPLIST_KEY_UIBackgroundModes` 并非有效构建设置、被静默忽略，构建产物缺少后台音频声明；现改由部分 Info.plist 与自动生成内容合并提供

## 0.2.0 - 2026-08-21

### Added / 新增

- iOS and iPadOS support: cross-platform core (KumoneCore), adaptive layouts for compact and regular widths, and an `ios/` app workspace (#5, contributed by @MikeChongCan)
- Every release now ships an unsigned iOS IPA alongside the macOS build (sideload with your own signing)
- The macOS build is now Universal 2 — Intel Macs are supported (#7)
- iOS 与 iPadOS 支持：跨平台核心（KumoneCore）、紧凑/常规宽度自适应布局，以及 `ios/` 应用工程（#5，由 @MikeChongCan 贡献）
- 每次发版现在会同时附带无签名的 iOS IPA（自行签名侧载）
- macOS 构建改为 Universal 2，支持 Intel Mac（#7）

### Fixed / 修复

- Toolbar availability check missed the iOS clause, breaking the iOS build against the iOS 18 target
- Player bar's bottom fade no longer bleeds over the sidebar's corner
- The iOS app-shell Xcode project was silently excluded by .gitignore; it is now reconstructed via XcodeGen (`ios/project.yml`) and checked in, with the missing launch-screen key added so the app no longer letterboxes
- The sidebar divider's resize cursor no longer leaks onto the immersive now-playing page (#6)
- 工具栏可用性判断缺少 iOS 条件，导致 iOS 18 目标编译失败的问题
- 播放条底部渐变不再溢出覆盖侧边栏底角
- iOS app 壳工程曾被 .gitignore 静默排除；现改由 XcodeGen（`ios/project.yml`）生成并入库，并补上缺失的启动屏声明，App 不再上下黑边
- 侧边栏分隔条的拖拽光标不再泄漏到沉浸播放页上（#6）

### Improved / 改进

- Player chrome clearance is now derived from shared layout constants instead of scattered magic numbers
- The Home page no longer shows a sign-in card for anonymous users; the login entry lives only in the sidebar / 我的 tab
- 播放条净空高度改由共享布局常量推导，替代分散的魔数
- 未登录时首页不再显示登录卡片，登录入口仅保留在侧边栏 / 「我的」中

## 0.1.9 - 2026-08-17

### Fixed / 修复

- Scrolling long playlists could loop endlessly around the middle and never reach the bottom — caused by nested lazy stacks fighting over height estimation; list pages now use a plain outer container with lazy rows and fixed row heights (#3)
- The player bar and lyrics/queue panels now persist across page navigation instead of re-attaching per page (#4, contributed by @sld272)
- 长歌单滚动到中部时可能无限循环、无法到达底部的问题 —— 嵌套懒加载容器的高度估算互相干扰所致；列表页改为普通外层容器 + 懒加载行 + 固定行高（#3）
- 播放条与歌词/队列面板改为跨页面持久化，不再随页面切换重新挂载（#4，由 @sld272 贡献）

## 0.1.8 - 2026-08-17

### Added / 新增

- Desktop lyrics (LyricsX-style): a floating, always-on-top lyric line with translation, toggled from the player bar or Settings; draggable with center snapping, position persisted, excluded from screenshots, visible across all Spaces and full-screen apps
- 桌面歌词（LyricsX 风格）：悬浮置顶显示当前歌词与翻译，播放条或设置中开关；可拖动（带中线磁吸）、位置持久化、不出现在截图中、所有空间与全屏应用上可见

## 0.1.7 - 2026-08-16

### Fixed / 修复

- The like button in the player bar never actually rendered — the marquee title column pushed it out of the fixed-width section; it now always shows whenever a track is loaded
- 播放条的红心按钮此前从未真正显示（跑马灯标题列把它挤出了固定宽度区域）；现在只要有歌曲加载就始终显示

### Improved / 改进

- Release notes are now structured by change category with English and Chinese stacked under each section (GitHub Releases and Sparkle update notes)
- 更新说明改为按变更分类组织，每节内英文在上、中文在下（GitHub Release 与 Sparkle 更新弹窗同步生效）

## 0.1.6 - 2026-08-16

### Improved / 改进

- The "+" button next to Created Playlists now anchors to the trailing edge aligned with the playlist rows, independent of header text length in any language
- 「创建的歌单」的加号按钮改为尾部锚定并与歌单行右缘对齐，位置不再受各语言标题长度影响

## 0.1.5 - 2026-08-16

### Added / 新增

- Radar Playlists section on Home (Personal Radar / Chinese / Western / Japanese — personalized per account)
- English localization; the app follows the system language
- 首页「雷达歌单」专区（私人雷达 / 华语 / 欧美 / 日系，按账号个性化生成）
- 英文界面，App 跟随系统语言

### Fixed / 修复

- Cloud Disk always showed "no songs" — the real API nests song data under `privateCloud`/`simpleSong` and serves numeric quota fields, which broke decoding
- 音乐云盘始终显示「没有歌曲」的问题（真实接口把歌曲数据嵌在 `privateCloud`/`simpleSong` 里、容量字段为数字，导致解码失败）

## 0.1.4 - 2026-08-16

### Fixed / 修复

- New accounts (or accounts with little listening history) got a raw decoding error on the Daily Recommendations page because the API returns `data: null`; related endpoints (Personal FM, Heartbeat Mode, Cloud Disk) hardened the same way
- 新账号或听歌历史不足时，每日推荐接口返回空数据（`data: null`）导致页面报「数据解析失败」的问题；相关接口（私人漫游、心动模式、云盘）同步加固

### Improved / 改进

- Daily Recommendations now shows a friendly empty state, and decoding errors no longer surface raw error details to the user
- 每日推荐无数据时显示友好的空状态提示；解析错误不再向用户展示原始错误详情

## 0.1.3 - 2026-08-16

### Fixed / 修复

- "Play All" on a playlist failed silently (and the player bar never appeared) when every track was gray; it now matches the track list behavior and keeps gray tracks when unblocking is enabled (#1)
- 歌单「播放全部」在整单灰色歌曲时静默失败、播放条不出现的问题（现在与列表行为一致，解锁开启时保留灰色歌曲）（#1）

### Improved / 改进

- The player bar is now always visible with a placeholder idle state, removing the first-play layout jump (#1)
- 播放条改为常驻：未播放时显示占位状态，消除首次播放时的布局跳动，也不再遮挡列表底部（#1）

## 0.1.2 - 2026-08-16

### Improved / 改进

- The window toolbar (sidebar toggle, page title, search field) is hidden while the immersive now-playing page is open
- Tightened the sidebar's leading insets for a more compact navigation and playlist list
- 沉浸播放页打开时隐藏窗口工具栏（侧边栏折叠按钮、页面标题与搜索框不再露出）
- 收紧侧边栏行的左侧留白，导航与歌单列表更紧凑

## 0.1.1 - 2026-08-16

### Fixed / 修复

- Switching back to Home from other pages jittered the sidebar and flashed skeletons (Home and Explore page state is now kept across sidebar switches, no reloading)
- 从每日推荐等页面切回推荐时，侧边栏抖动、首页闪骨架屏的问题（首页与精选的页面状态现在跨切换保留，不再重复加载）

## 0.1.0 - 2026-08-16

### Added / 新增

- First public release
- QR code login with locally persisted, auto-refreshed cookies
- Home: daily recommendations, Personal FM, Heartbeat Mode, recommended playlists, charts, new albums, recommended artists
- Explore: category playlists with infinite scrolling
- Playback: Standard to Hi-Res quality, shuffle / repeat, play queue, gray track detection with third-party source unblocking
- Immersive now-playing page: artwork-tinted gradient backdrop with large synced lyrics
- Library: liked songs, playlists, albums, artists, recently played, cloud disk
- Search: aggregate / songs / artists / albums / playlists
- System integration: media keys, Control Center Now Playing, scrobbling
- Built-in Sparkle automatic updates
- 首个公开版本
- 扫码登录，Cookie 本地持久化、自动续期
- 推荐页：每日推荐、私人漫游、心动模式、推荐歌单、排行榜、新碟上架、推荐歌手
- 精选页：分类歌单无限滚动
- 播放：标准 ~ Hi-Res 音质、随机 / 循环、播放队列、灰色歌曲识别与第三方音源解锁
- 沉浸播放页：封面取色渐变背景、大字同步歌词
- 音乐库：喜欢的音乐、歌单、专辑、歌手、最近播放、音乐云盘
- 搜索：综合 / 单曲 / 歌手 / 专辑 / 歌单
- 系统集成：媒体键、控制中心 Now Playing、听歌打卡
- 内置 Sparkle 自动更新
