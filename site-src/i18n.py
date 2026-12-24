# -*- coding: utf-8 -*-
"""PowerPulse 官网三语文案（简体中文 / 繁體中文 / English）。

口吻对齐作者已发布的 PowerPulse 官网与 v2.1.7 / v2.1.8 Release 正文：
书面语为主、直入事实、数字明确，自然带出「其实 / 就是 / 像是 / 等等」，
不用破折号、不用分号、正文不设问、不堆砌口语套话与营销腔。
"""

K = {}

def add(key, zh=None, hant=None, yue=None, en=None):
    K[key] = {"zh": zh, "hant": hant, "yue": yue or hant, "en": en}

# ── 导航与通用 ──
add("skip", "跳到主要内容", "跳到主要內容", None, "Skip to content")
add("nav_colors", "颜色说明", "顏色說明", None, "Colors")
add("nav_panels", "五个面板", "五個面板", None, "Panels")
add("nav_anatomy", "解剖图", "解剖圖", None, "Anatomy")
add("nav_inside", "数据来源", "資料來源", None, "Inside")
add("nav_dl", "下载", "下載", None, "Download")
add("foot_feedback", "反馈", "回報問題", None, "Issues")

# ── Hero ──
add("title",
    "PowerPulse 3.0.0 · macOS 菜单栏电源监控",
    "PowerPulse 3.0.0 · macOS 選單列電源監控",
    None,
    "PowerPulse 3.0.0 · macOS menu bar power monitor")
add("meta_desc",
    "实时采样，将墙插输出、系统功耗和电池充放拆开显示。",
    "即時取樣，將壁插輸出、系統功耗和電池充放拆開顯示。",
    None,
    "Live sampling that separates wall output, system draw, and battery flow.")
add("eyebrow",
    "macOS 菜单栏工具 · 3.0.0",
    "macOS 選單列工具 · 3.0.0",
    None,
    "macOS menu bar utility · 3.0.0")
add("h1_1", "菜单栏里，", "選單列裡，", None, "Every watt,")
add("h1_2", "看清每一瓦。", "看清每一瓦。", None, "right in the menu bar.")
add("hero_sub",
    "实时采样，将墙插输出、系统功耗和电池充放拆开显示。",
    "即時取樣，將壁插輸出、系統功耗和電池充放拆開顯示。",
    None,
    "Live sampling that separates wall output, system draw, and battery flow.")
add("cta_dl", "下载 3.0.0", "下載 3.0.0", None, "Download 3.0.0")
add("cta_src", "查看源码", "檢視原始碼", None, "View source")
add("m1", "每秒采样", "每秒取樣", None, "1 s sampling")
add("m2", "无第三方依赖", "無第三方相依", None, "No dependencies")
add("m3", "常驻空闲 CPU", "常駐閒置 CPU", None, "Idle CPU")
add("cap_left", "实时 · 墙插 = 系统 + 电池", "即時 · 壁插 = 系統 + 電池", None, "Live · Wall = System + Battery")
add("cap_right", "Apple Silicon · macOS 14+", "Apple Silicon · macOS 14+", None, "Apple Silicon · macOS 14+")

# ── 01 颜色说明 ──
add("c_h2",
    "菜单栏与功率流的颜色说明",
    "選單列與功率流的顏色說明",
    None,
    "What each color means")
add("c_p",
    "不用打开面板，看菜单栏里电池图标的颜色就能判断当前的供电状态。",
    "不用打開面板，看選單列裡電池圖示的顏色就能判斷目前的供電狀態。",
    None,
    "Read the current power state straight from the menu bar battery color without opening the popover.")
add("cb_h3", "菜单栏电池五种颜色", "選單列電池五種顏色", None, "Five menu bar battery colors")
add("cb_p",
    "点击右侧切换深色和浅色菜单栏背景，直接看离电图标的黑白适配效果。",
    "點擊右側切換深色和淺色選單列背景，直接看離電圖示的黑白適配效果。",
    None,
    "Switch between dark and light menu bar backgrounds on the right to see how the unplugged icon adapts.")
add("bar_dark", "深色菜单栏", "深色選單列", None, "Dark menu bar")
add("bar_light", "浅色菜单栏", "淺色選單列", None, "Light menu bar")

add("c1_t", "绿色加闪电", "綠色加閃電", None, "Green + bolt")
add("c1_tag", "正在充电", "正在充電", None, "Charging")
add("c1_p",
    "插着电源且电量未满，电流确实往电池里充，图标中间带一根白色闪电，右侧显示墙插的实时取电功率。",
    "插著電源且電量未滿，電流確實往電池裡充，圖示中間帶一根白色閃電，右側顯示壁插的即時取電功率。",
    None,
    "Plugged in with positive current entering the battery. Displays a white bolt inside the icon next to live wall draw.")

add("c2_t", "紫色", "紫色", None, "Purple")
add("c2_tag", "插电直供 / 已充满", "插電直供 / 已充滿", None, "Full / Direct power")
add("c2_p",
    "充到 100% 进入涓流维护，或者是系统开启优化电池充电暂停充入，整机完全由墙插供电，电池本身静置在 0 W。",
    "充到 100% 進入涓流維護，或者是系統開啟最佳化電池充電暫停充入，整機完全由壁插供電，電池本身靜置在 0 W。",
    None,
    "At 100% trickle maintenance or paused by Optimized Battery Charging (such as 80%). Wall power runs the whole Mac while the battery sits at 0 W.")

add("c3_t", "橙色", "橙色", None, "Orange")
add("c3_tag", "电池补充供电", "電池補充供電", None, "Battery assisting")
add("c3_p",
    "插着充电器但是输出不够整机负载，像是用 18 W 或者 30 W 充电头跑高负载时，电池会反向放电一起补上缺口。",
    "插著充電器但是輸出不夠整機負載，像是用 18 W 或者 30 W 充電頭跑高負載時，電池會反向放電一起補上缺口。",
    None,
    "Plugged in, but system draw exceeds charger output (such as an 18 W or 30 W adapter under load). The battery discharges to cover the shortfall.")

add("c4_t", "白色 / 黑色", "白色 / 黑色", None, "White / Black")
add("c4_tag", "离电正常 · ≥ 10%", "離電正常 · ≥ 10%", None, "On battery · ≥ 10%")
add("c4_p",
    "拔电使用且电量在 10% 及以上，图标会跟着菜单栏明暗自动切换，深色背景显示白色，浅色背景显示黑色，右侧显示整机放电功率。",
    "拔電使用且電量在 10% 及以上，圖示會跟著選單列明暗自動切換，深色背景顯示白色，淺色背景顯示黑色，右側顯示整機放電功率。",
    None,
    "Running unplugged at 10% or above. Draws white on dark menu bars and black on light menu bars alongside live discharge wattage.")

add("c5_t", "红色", "紅色", None, "Red")
add("c5_tag", "低电量 · < 10%", "低電量 · < 10%", None, "Low battery · < 10%")
add("c5_p",
    "拔电使用且电量降到 10% 以下才会变红，10% 到 20% 之间仍保持黑白原色。",
    "拔電使用且電量降到 10% 以下才會變紅，10% 到 20% 之間仍保持黑白原色。",
    None,
    "Turns red strictly below 10% while unplugged; 10–20% stays neutral monochrome.")

add("fl_h3", "功率流面板的四条色带", "功率流面板的四條色帶", None, "Four bands inside Power Flow")
add("fl_formula", "墙插输出 = 系统功耗 + 电池净功率", "壁插輸出 = 系統功耗 + 電池淨功率", None, "Wall = System + Battery")

add("b_purple_t", "紫色 · 墙插输入", "紫色 · 壁插輸入", None, "Purple · Wall input")
add("b_purple_p",
    "充电器实际输进机器的直流功率，在 Mac Studio、Mac mini 这类无电池的台式机上，也用紫色表示整机供电。",
    "充電器實際輸進機器的直流功率，在 Mac Studio、Mac mini 這類無電池的桌上型機上，也用紫色表示整機供電。",
    None,
    "Measured DC power entering the Mac from the charger. Also represents direct mains power on battery-less Macs such as Mac Studio and Mac mini.")

add("b_blue_t", "蓝色 · 系统功耗", "藍色 · 系統功耗", None, "Blue · System load")
add("b_blue_p",
    "CPU、GPU、屏幕和内存等整机负载消耗的功率，插电时单独拆出这一路，不和充电功率混算。",
    "CPU、GPU、螢幕和記憶體等整機負載消耗的功率，插電時單獨拆出這一路，不和充電功率混算。",
    None,
    "Power consumed by CPU, GPU, display, and memory combined, separated cleanly from battery charging when plugged in.")

add("b_green_t", "绿色 · 电池充入", "綠色 · 電池充入", None, "Green · Battery charge")
add("b_green_p",
    "墙插输出扣掉系统功耗之后，实际充进电池的净功率，充满静置后收成一根细线。",
    "壁插輸出扣掉系統功耗之後，實際充進電池的淨功率，充滿靜置後收成一根細線。",
    None,
    "Net wattage entering the battery after system draw is subtracted. Collapses to an idle line once full or paused.")

add("b_orange_t", "橙色 · 电池放电与补电", "橙色 · 電池放電與補電", None, "Orange · Discharge / Assist")
add("b_orange_p",
    "拔电时显示单条橙色流向，插着小功率充电器带不动时，它会和墙插紫色带一起汇流到系统节点。",
    "拔電時顯示單條橙色流向，插著小功率充電器帶不動時，它會和壁插紫色帶一起匯流到系統節點。",
    None,
    "Single orange band while running unplugged, or paired with the purple wall band feeding System together when a weak charger needs help.")

# ── 02 五个面板 ──
add("s1_h2", "五个面板，把电源和负载拆开看", "五個面板，把電源和負載拆開看", None, "Five panels, each focused on one view")
add("s1_p",
    "导航栏固定在顶部，各个面板按内容自适应高度，但是切换时按钮位置始终不动。点开菜单栏后窗口直接获得焦点，单击就能切页面，也可以按数字键 1 到 5 切换。",
    "導覽列固定在頂部，各個面板依內容自適應高度，但是切換時按鈕位置始終不動。點開選單列後視窗直接獲得焦點，單擊就能切頁面，也可以按數字鍵 1 到 5 切換。",
    None,
    "Navigation stays fixed at the top so buttons never jump between panels of different heights. Clicking the menu bar focuses the popover immediately so tabs switch on the first click, or use keys 1–5.")

add("tab_a", "功率流", "功率流", None, "Power Flow")
add("tab_b", "系统监控", "系統監控", None, "System")
add("tab_c", "充电历史", "充電歷史", None, "History")
add("tab_d", "充电器", "充電器", None, "Adapter")
add("tab_e", "设置", "設定", None, "Settings")

add("t1_h3", "功率流", "功率流", None, "Power Flow")
add("t1_p",
    "把墙插、系统、电池三路功率和底部充电器条放在同一屏里。正常充电时充电器分成系统和电池两路，充电器带不动整机时，充电器和电池一起喂系统。",
    "把壁插、系統、電池三路功率和底部充電器條放在同一屏裡。正常充電時充電器分成系統和電池兩路，充電器帶不動整機時，充電器和電池一起餵系統。",
    None,
    "Puts wall, system, and battery power alongside the bottom charger bar in one view. Charging splits into System and Battery; if the charger cannot keep up, both feed System together.")
add("t1_f1",
    "每秒直接读硬件传感器，不像系统电池信息隔 30 到 60 秒才更新，负载变化和拔插都能立刻反映出来",
    "每秒直接讀硬體感測器，不像系統電池資訊隔 30 到 60 秒才更新，負載變化和拔插都能立刻反映出來",
    None,
    "Samples hardware sensors once a second rather than waiting 30–60 s for system battery telemetry")
add("t1_f2",
    "底部充电器条显示当前协商档位与取电进度，点一下直接跳进充电器详情页",
    "底部充電器條顯示目前協商檔位與取電進度，點一下直接跳進充電器詳情頁",
    None,
    "Bottom adapter bar shows negotiated gear and live load, and jumps straight to Adapter on click")
add("t1_f3",
    "拔电或者在台式机上运行时，用不到的区块会自动隐藏，面板高度同步收紧",
    "拔電或者在桌上型機上執行時，用不到的區塊會自動隱藏，面板高度同步收緊",
    None,
    "Hides unused sections unplugged or on desktop Macs and tightens panel height automatically")

add("t2_h3", "系统监控", "系統監控", None, "System Monitor")
add("t2_p",
    "把硬件负载和电池状态放在同一页，上方是 CPU、GPU 和内存压力，下方紧接电池健康度、循环次数与当前温度，再往下是近 5 分钟功耗曲线和应用耗电排行。",
    "把硬體負載和電池狀態放在同一頁，上方是 CPU、GPU 和記憶體壓力，下方緊接電池健康度、循環次數與目前溫度，再往下是近 5 分鐘功耗曲線和應用耗電排行。",
    None,
    "Combines CPU, GPU, and memory pressure with battery health, cycle count, temperature, a 5-minute power curve, and an app-grouped energy ranking.")
add("t2_f1",
    "电池健康、循环次数和温度显示在负载卡片下方，悬停可查看实际满容量与设计容量（mAh）",
    "電池健康、循環次數和溫度顯示在負載卡片下方，懸停可檢視實際滿容量與設計容量（mAh）",
    None,
    "Battery health, cycles, and temperature sit below system load, with actual vs. design mAh on hover")
add("t2_f2",
    "耗电排行按应用路径把同一个 .app 下的子进程合并，像是 WebKit、iCloud 同步、聚焦索引等等系统服务也会显示成可读名称",
    "耗電排行依應用路徑把同一個 .app 下的子程序合併，像是 WebKit、iCloud 同步、聚焦索引等等系統服務也會顯示成可讀名稱",
    None,
    "Groups helper processes under their parent .app and turns macOS background daemons into readable names")
add("t2_f3",
    "能耗超过 1000 mW 自动换算成 W 显示，每行配有独立进度条，不需要 root 权限",
    "能耗超過 1000 mW 自動換算成 W 顯示，每行配有獨立進度條，不需要 root 權限",
    None,
    "Auto-scales from mW to W with dedicated per-app bars, requiring zero root privileges")

add("t3_h3", "充电历史", "充電歷史", None, "Charging History")
add("t3_p",
    "记录最近一次充电的充入量（Wh）、平均功率、峰值功率和时长，下方配近 7 天每天的充入柱状图。数据存在本地 SQLite 数据库里，随时可以导出 CSV。",
    "記錄最近一次充電的充入量（Wh）、平均功率、峰值功率和時長，下方配近 7 天每天的充入長條圖。資料存在本機 SQLite 資料庫裡，隨時可以匯出 CSV。",
    None,
    "Logs Wh added, average watts, peak watts, and duration for your latest charge alongside a 7-day bar chart, stored in local SQLite with CSV export.")
add("t3_f1",
    "充入量按真实时间间隔加权积分，超过 90 秒的休眠断档不计入，合盖一晚不会把 Wh 算虚高",
    "充入量依真實時間間隔加權積分，超過 90 秒的休眠斷檔不計入，闔蓋一晚不會把 Wh 算虛高",
    None,
    "Time-weighted integration skips sleep gaps over 90 seconds so overnight sessions never inflate Wh totals")
add("t3_f2",
    "拔掉电源后，最近一次完整的充电曲线依然保留，不会变成暂无记录",
    "拔掉電源後，最近一次完整的充電曲線依然保留，不會變成暫無記錄",
    None,
    "Retains the last completed charging curve even after unplugging")
add("t3_f3",
    "导出 CSV 在后台执行不阻塞界面，空库或者目标目录不可写时会直接提示原因",
    "匯出 CSV 在背景執行不阻塞介面，空庫或者目標目錄不可寫時會直接提示原因",
    None,
    "Runs CSV export in the background and reports empty history or write errors directly")

add("t4_h3", "充电器", "充電器", None, "Adapter")
add("t4_p",
    "顶部显示当前墙插取电占套装上限的实时负载比例，下方拆出实时电压、实时电流和协商上限三张卡片，再列出充电器上报的全部 PD 档位与跑不满的原因。",
    "頂部顯示目前壁插取電佔套裝上限的即時負載比例，下方拆出即時電壓、即時電流和協商上限三張卡片，再列出充電器上報的全部 PD 檔位與跑不滿的原因。",
    None,
    "Displays live wall draw against kit capacity at the top, followed by real-time voltage, current, and negotiated cap cards, the full PD tier table, and a clear charge verdict.")
add("t4_f1",
    "实时电压、电流和协商上限并排展示，如果因为线材或接口原因未握手到最高档位，协商上限会用橙色标出",
    "即時電壓、電流和協商上限並排展示，如果因為線材或介面原因未握手到最高檔位，協商上限會用橙色標出",
    None,
    "Shows live voltage, current, and negotiated cap side by side, highlighting the cap in orange whenever negotiation falls below kit max")
add("t4_f2",
    "完整列出充电器上报的 5V、9V、12V、15V、20V 各组 PD 档位，并高亮当前运行的那一档",
    "完整列出充電器上報的 5V、9V、12V、15V、20V 各組 PD 檔位，並高亮目前執行的那一檔",
    None,
    "Lists every advertised PDO tier from 5 V to 20 V and highlights the active tier in green")
add("t4_f3",
    "功率跑不满时，结合电量、温度和慢充标记直接给出原因，像是后段涓流、温控限流或者线材规格不够等等",
    "功率跑不滿時，結合電量、溫度和慢充標記直接給出原因，像是後段涓流、溫控限流或者線材規格不夠等等",
    None,
    "Combines charge level, temperature, and slow-charge flags into a plain explanation such as taper, thermal limits, or cable limits")

add("t5_h3", "设置", "設定", None, "Settings")
add("t5_p",
    "按 macOS 系统设置的分组方式排开，通用选项和通知开关一屏全部可见。打开弹窗后按 Command 加逗号可直接进设置，按 Esc 关闭。",
    "依 macOS 系統設定的分組方式排開，通用選項和通知開關一屏全部可見。打開彈窗後按 Command 加逗號可直接進設定，按 Esc 關閉。",
    None,
    "Grouped like macOS System Settings with every option visible at once. Press Command-, to open Settings or Esc to dismiss.")
add("t5_f1",
    "菜单栏支持百分比加功率、仅百分比、仅功率和仅图标四种模式，切换后立即生效",
    "選單列支援百分比加功率、僅百分比、僅功率和僅圖示四種模式，切換後立即生效",
    None,
    "Four menu bar styles (percentage + watts, percentage only, watts only, icon only) that apply immediately")
add("t5_f2",
    "低电量、充满、拔电、电池高温和充电异常五类通知均带防抖迟滞，阈值附近不会反复弹窗",
    "低電量、充滿、拔電、電池高溫和充電異常五類通知均帶防抖遲滯，門檻附近不會反覆彈窗",
    None,
    "Five configurable alerts with hysteresis so values near a threshold never trigger repeated notifications")
add("t5_f3",
    "内置简体中文、繁體中文和 English 三套文案，开机自启走系统原生的登录项管理",
    "內建簡體中文、繁體中文和 English 三套文案，開機自啟走系統原生的登入項目管理",
    None,
    "Built-in Simplified Chinese, Traditional Chinese, and English UI with native macOS Login Items")

# ── 03 解剖图 ──
add("s2_h2", "把软件拆成一台实验台仪器", "把軟體拆成一台實驗台儀器", None, "The software, drawn as a machine")
add("s2_p",
    "测电流的分流器、读数的指针表、走纸记录曲线、每秒跳一格的棘轮、报信的铜铃，每个模块都对应这台仪器上的一个零件。可以直接在图上拖动。",
    "量電流的分流器、讀數的指針錶、走紙記錄曲線、每秒跳一格的棘輪、報信的銅鈴，每個模組都對應這台儀器上的一個零件。可以直接在圖上拖動。",
    None,
    "A shunt turning current into voltage, a needle meter reading it, a strip recorder drawing the curve, a 1-second ratchet, and an alarm bell. Drag the load below to test it.")
add("fig_cap", "Fig 1 · PowerPulse 功率实验台 · 可直接交互", "Fig 1 · PowerPulse 功率實驗台 · 可直接互動", None, "Fig 1 · Power bench · interactive")
add("fig_open", "单独打开 ↗", "單獨開啟 ↗", None, "Open on its own ↗")
add("key1",
    "橙色零件负责动作，包括指针、记录笔、铃锤和每秒跳一格的采样棘轮",
    "橙色零件負責動作，包括指針、記錄筆、鈴錘和每秒跳一格的取樣棘輪",
    None,
    "Orange moving parts: the needle, pen, hammer, and 1 s ratchet")
add("key2",
    "蓝色通路是分流器和采样线圈，把真实电流变成读数送进表盘",
    "藍色通路是分流器和取樣線圈，把真實電流變成讀數送進錶盤",
    None,
    "Blue sense path: shunt and sampling coil feeding readings into the dial")
add("key3",
    "灰白部分是铸铁台面、支脚、刻度尺与铭牌",
    "灰白部分是鑄鐵檯面、支腳、刻度尺與銘牌",
    None,
    "Cast bench plate, feet, rule, and nameplate")

# ── 04 数据来源与开销 ──
add("s4_h2", "数据从哪来", "資料從哪來", None, "Where the numbers come from")
add("s4_p",
    "不猜、不估算，全部读系统自己的寄存器。下面列的是各个模块的取数来源，以及软件本身的资源占用。",
    "不猜、不估算，全部讀系統自己的暫存器。下面列的是各個模組的取數來源，以及軟體本身的資源佔用。",
    None,
    "No estimates. Every figure is read from macOS hardware registers. Below are the exact interfaces and measured app overhead.")
add("rows_h1", "模块", "模組", None, "Module")
add("rows_h2", "取数来源", "取數來源", None, "How it's read")

add("r1_dt", "墙插输入", "壁插輸入", None, "Wall input")
add("r1_dd",
    "AppleSMC <code>PDTR</code>（<code>VD0R × ID0R</code> 实时直流输入），读不到时回退 <code>SystemPowerIn</code> 或 <code>系统 + 电池</code>",
    "AppleSMC <code>PDTR</code>（<code>VD0R × ID0R</code> 即時直流輸入），讀不到時回退 <code>SystemPowerIn</code> 或 <code>系統 + 電池</code>",
    None,
    "AppleSMC <code>PDTR</code> (live <code>VD0R × ID0R</code> DC-in), falling back to <code>SystemPowerIn</code> or <code>System + Battery</code>")
add("r2_dt", "电池与系统", "電池與系統", None, "Battery & system")
add("r2_dd",
    "1 Hz SMC <code>B0AC × B0AV</code> 物理检流，插电时系统功耗取同拍 <code>PDTR − B0W</code> 避开 <code>PSTR</code> 约 1 秒延迟，循环次数与温度读 <code>AppleSmartBattery</code>",
    "1 Hz SMC <code>B0AC × B0AV</code> 物理檢流，插電時系統功耗取同拍 <code>PDTR − B0W</code> 避開 <code>PSTR</code> 約 1 秒延遲，循環次數與溫度讀 <code>AppleSmartBattery</code>",
    None,
    "Direct 1 Hz SMC <code>B0AC × B0AV</code> shunt; plugged-in system draw takes same-tick <code>PDTR − B0W</code> to avoid <code>PSTR</code>'s ~1 s lag; cycles and temp from <code>AppleSmartBattery</code>")
add("r3_dt", "充电器信息", "充電器資訊", None, "Adapter")
add("r3_dd",
    "IOKit <code>AdapterDetails</code> 与 <code>UsbHvcMenu</code> 读协商档位和完整 PDO 表，实时电压电流取 SMC <code>VD0R</code> 与 <code>ID0R</code>",
    "IOKit <code>AdapterDetails</code> 與 <code>UsbHvcMenu</code> 讀協商檔位和完整 PDO 表，即時電壓電流取 SMC <code>VD0R</code> 與 <code>ID0R</code>",
    None,
    "IOKit <code>AdapterDetails</code> and <code>UsbHvcMenu</code> for negotiated gear and PDO tiers, plus live SMC <code>VD0R</code> and <code>ID0R</code>")
add("r4_dt", "进程耗电", "程序耗電", None, "Process energy")
add("r4_dd",
    "<code>rusage_info_v6</code> 的 <code>ri_energy_nj</code> 相邻差分换算成 mW 和 W，再按 <code>proc_pidpath</code> 归并到父级 .app，不需要 root",
    "<code>rusage_info_v6</code> 的 <code>ri_energy_nj</code> 相鄰差分換算成 mW 和 W，再依 <code>proc_pidpath</code> 歸併到父級 .app，不需要 root",
    None,
    "Differenced <code>ri_energy_nj</code> from <code>rusage_info_v6</code> converted to mW/W and grouped by parent <code>.app</code> via <code>proc_pidpath</code>, no root")
add("r5_dt", "历史存储", "歷史儲存", None, "History store")
add("r5_dd",
    "本地 SQLite 配合 WAL 模式，功率有明显变化才写入，一天约 3000 行，默认保留 30 天并自动清理",
    "本機 SQLite 配合 WAL 模式，功率有明顯變化才寫入，一天約 3000 行，預設保留 30 天並自動清理",
    None,
    "Local SQLite + WAL writing only on meaningful power deltas (~3,000 rows/day), pruning after 30 days")
add("r6_dt", "界面与小组件", "介面與小工具", None, "UI & Widget")
add("r6_dd",
    "纯 AppKit 手绘，没有第三方依赖，桌面小组件通过 WidgetKit 读取主程序节流写下的共享快照",
    "純 AppKit 手繪，沒有第三方相依，桌面小工具透過 WidgetKit 讀取主程式節流寫下的共享快照",
    None,
    "Pure AppKit with zero third-party dependencies; desktop widget reads throttled snapshots through WidgetKit")

add("side_h3", "它自己也得省电", "它自己也得省電", None, "It has to be frugal too")
add("side_dt1", "弹窗关闭（常驻）", "彈窗關閉（常駐）", None, "Popover closed")
add("side_dt2", "常驻内存", "常駐記憶體", None, "Idle memory")
add("side_dt3", "展开功率流动画", "展開功率流動畫", None, "Flow animation open")
add("side_dt4", "采样间隔", "取樣間隔", None, "Sampling interval")
add("side_note",
    "关闭弹窗时功率流动画立刻停止，菜单栏图标按电量与颜色缓存，息屏后采样降到 15 秒一次，保住充电记录的同时尽量省电。",
    "關閉彈窗時功率流動畫立刻停止，選單列圖示依電量與顏色快取，息屏後取樣降到 15 秒一次，保住充電記錄的同時盡量省電。",
    None,
    "Animations stop as soon as the popover closes, menu bar icons are cached by state, and screen sleep drops polling to 15 s.")

add("priv_h3", "数据都在本机", "資料都在本機", None, "Everything stays local")
add("priv_p",
    "不联网，没有账号，没有遥测，只有手动点检查更新时才会连一次 GitHub 查版本号。所有记录留在本地 Application Support 目录，卸载时把应用和数据一起删掉即可。",
    "不聯網，沒有帳號，沒有遙測，只有手動點檢查更新時才會連一次 GitHub 查版本號。所有記錄留在本機 Application Support 目錄，移除時把應用和資料一起刪掉即可。",
    None,
    "Offline by default with no account or telemetry, contacting GitHub only when you click Check for Updates. Uninstall by deleting the app and its Application Support folder.")

# ── 05 安装与下载 ──
add("dl_h2", "装上，就一直在菜单栏里", "裝上，就一直在選單列裡", None, "Install once, live in the menu bar")
add("dl_p",
    "免安装器，解压拖进应用程序就能用。用下面这行终端命令安装不会带隔离标记，首次打开不会被系统拦截。",
    "免安裝器，解壓拖進應用程式就能用。用下面這行終端機命令安裝不會帶隔離標記，首次開啟不會被系統攔截。",
    None,
    "No installer — drag into Applications, or run the one-line command below so macOS skips the quarantine prompt.")
add("dl_note",
    "笔记本看功率流、电池健康与充电器体检，台式机（Mac Studio、Mac mini、Mac Pro）没有电池，整机功率直接向 SMC 读。浏览器直接下载的包采用 ad-hoc 签名未公证，首次打开如果被拦，去系统设置里的隐私与安全性点一次仍要打开即可。",
    "筆電看功率流、電池健康與充電器體檢，桌上型機（Mac Studio、Mac mini、Mac Pro）沒有電池，整機功率直接向 SMC 讀。瀏覽器直接下載的包採用 ad-hoc 簽章未公證，首次開啟如果被攔，去系統設定裡的隱私權與安全性點一次仍要打開即可。",
    None,
    "Laptops get full power flow, battery health, and adapter checks; desktops (Mac Studio, Mac mini, Mac Pro) read total draw from the SMC. Browser downloads are ad-hoc signed: allow once in System Settings → Privacy & Security.")
add("dl_cmd", "一行命令安装或升级（终端下载不带隔离标记）：", "一行命令安裝或升級（終端機下載不帶隔離標記）：", None, "Install or upgrade in one line (no quarantine flag):")
add("copy_btn", "复制命令", "複製命令", None, "Copy")
add("copy_ok", "已复制", "已複製", None, "Copied")
add("dl_btn", "下载 3.0.0", "下載 3.0.0", None, "Download 3.0.0")
add("build_summary", "从源码构建", "從原始碼建置", None, "Build from source")
add("build_c1", "# 需要 macOS 14+ 与命令行工具（xcode-select --install）", "# 需要 macOS 14+ 與命令列工具（xcode-select --install）", None, "# Requires macOS 14+ and Command Line Tools")
add("build_c2", "# 产出 PowerPulse.app 与桌面小组件", "# 產出 PowerPulse.app 與桌面小工具", None, "# Produces PowerPulse.app with the embedded widget")

# 台湾习惯用词兜底：墙插 → 壁插
for _v in K.values():
    _v["hant"] = _v["hant"].replace("牆插", "壁插")

LANGS = ["zh", "hant", "yue", "en"]
for key, val in K.items():
    for lang in LANGS:
        assert val[lang] is not None, (key, lang)
