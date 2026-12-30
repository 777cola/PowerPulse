import Foundation

// MARK: - 语言

enum Lang: String, CaseIterable {
    case zh, tw, en
    var short: String {
        switch self { case .zh: return "简"; case .tw: return "繁"; case .en: return "EN" }
    }
    var full: String {
        switch self { case .zh: return "简体中文"; case .tw: return "繁體中文"; case .en: return "English" }
    }
    var next: Lang {
        switch self { case .zh: return .tw; case .tw: return .en; case .en: return .zh }
    }
}

/// 三语文案。用结构体而不是字典，缺漏会在编译期暴露。
struct Tri {
    let zh: String, tw: String, en: String
    init(_ zh: String, _ tw: String, _ en: String) { self.zh = zh; self.tw = tw; self.en = en }
    func v(_ l: Lang) -> String {
        switch l { case .zh: return zh; case .tw: return tw; case .en: return en }
    }
}

enum S {
    // 面板标题
    static let powerFlow = Tri("功率流", "功率流", "Power Flow")
    static let monitor = Tri("系统监控", "系統監控", "System")
    static let history = Tri("充电历史", "充電歷史", "History")
    static let adapter = Tri("充电器", "充電器", "Adapter")
    static let settings = Tri("设置", "設定", "Settings")

    // 功率流与指标卡
    static let wall = Tri("墙插输出", "牆插輸出", "Wall")
    static let systemUse = Tri("系统功耗", "系統功耗", "System")
    static let chargePower = Tri("充电功率", "充電功率", "Charging")
    static let batteryOut = Tri("电池输出", "電池輸出", "Battery")
    static let battery = Tri("电池", "電池", "Battery")

    static let charging = Tri("充电中", "充電中", "Charging")
    static let discharging = Tri("放电中", "放電中", "On battery")
    static let plugged = Tri("外接电源", "外接電源", "Plugged in")
    static let full = Tri("已充满", "已充滿", "Full")
    static let system = Tri("系统", "系統", "Mac")
    static let charge = Tri("充电", "充電", "Charge")
    static let idle = Tri("待机", "待機", "Idle")

    static let remaining = Tri("预计可用", "預計可用", "Time left")
    static let toFull = Tri("预计充满", "預計充滿", "To full")
    static let supplement = Tri("电池在补充", "電池在補充", "Battery assisting")
    static let supplementShort = Tri("电池补充", "電池補充", "Assist")

    // 电池健康与温度条
    static let health = Tri("健康", "健康", "Health")
    static let cyclesUnit = Tri("次循环", "次循環", "cycles")
    static let cold = Tri("偏低", "偏低", "Cold")
    static let normal = Tri("正常", "正常", "Normal")
    static let warm = Tri("偏热", "偏熱", "Warm")
    static let hot = Tri("过热", "過熱", "Hot")

    // 充电器体检
    static let liveLoad = Tri("实时负载", "即時負載", "Load")
    static let liveVolts = Tri("实时电压", "即時電壓", "Voltage")
    static let liveAmps = Tri("实时电流", "即時電流", "Current")
    static let negotiatedTier = Tri("协商上限", "協商上限", "Negotiated")
    static let gear = Tri("档位", "檔位", "gear")
    static let draw = Tri("取电", "取電", "drawing")
    static let pdoTable = Tri("PD 档位", "PD 檔位", "PDO table")
    static let noAdapter = Tri("未检测到充电器", "未偵測到充電器", "No charger detected")
    static let plugHint = Tri("插上充电器，这里会显示实时输入功率与支持档位", "插上充電器，這裡會顯示即時輸入功率與支援檔位", "Plug in to see live input power and PD tiers")
    static let wirelessCharging = Tri("无线充电，功率不可控", "無線充電，功率不可控", "Wireless charging")
    static let vThermal = Tri("电池温度偏高，系统已在降功率保护", "電池溫度偏高，系統已在降功率保護", "Battery too warm — charging power reduced")
    static let vThermalGeneric = Tri("系统正在温控限充，温度稳定后恢复", "系統正在溫控限充，溫度穩定後恢復", "Thermal limit active — charging speed reduced")
    static let vCold = Tri("电池温度偏低，系统已在限制充电功率，回暖后恢复", "電池溫度偏低，系統已在限制充電功率，回暖後恢復", "Battery too cold — charging limited until warm")
    static let vColdPaused = Tri("电池温度过低，系统已暂停充电，回暖后恢复", "電池溫度過低，系統已暫停充電，回暖後恢復", "Battery too cold — charging paused until warm")
    static let vSlow = Tri("充电速度受限，可能是线材或充电头档位不够", "充電速度受限，可能是線材或充電頭檔位不夠", "Charging speed limited — cable or adapter tier")
    static let vTaper = Tri("后段充电，功率会逐步下降，属正常", "後段充電，功率會逐步下降，屬正常", "Late-stage charging — power tapers off by design")
    static let vFull = Tri("接近充满，功率自然降低", "接近充滿，功率自然降低", "Nearly full — power tapers off")
    static let vShort = Tri("充电器带不动整机，差的 %.1f W 由电池补", "充電器帶不動整機，差的 %.1f W 由電池補", "Charger can't keep up — %.1f W from battery")
    static let vGood = Tri("满功率协商，充电套装一切正常", "滿功率協商，充電套裝一切正常", "Negotiated at full power — kit is fine")
    static let vLimited = Tri("当前协商 %.0fW，低于套装上限 %.0fW", "當前協商 %.0fW，低於套裝上限 %.0fW", "Negotiated %.0fW, below kit max %.0fW")

    // 系统监控
    static let mem = Tri("内存", "記憶體", "Memory")
    static let pressureNormal = Tri("压力正常", "壓力正常", "Normal")
    static let pressureWarn = Tri("内存吃紧", "記憶體吃緊", "Warning")
    static let pressureCrit = Tri("内存告急", "記憶體告急", "Critical")
    static let energyTitle = Tri("耗电排行", "耗電排行", "Energy use")
    static let energyScope = Tri("用户进程 CPU", "使用者程序 CPU", "User CPU")
    static let energyHint = Tri("等待采样用户进程能耗…", "等待取樣使用者程序能耗…", "Sampling user process energy…")
    static let appWebKit = Tri("Safari 网页", "Safari 網頁", "Safari Web")
    static let appICloud = Tri("iCloud 同步", "iCloud 同步", "iCloud Sync")
    static let appSpotlight = Tri("聚焦索引", "Spotlight 索引", "Spotlight")
    static let appPhotos = Tri("照片分析", "照片分析", "Photos Analysis")
    static let appWindowMgr = Tri("窗口管理", "視窗管理", "Window Manager")
    static let appNotifCenter = Tri("通知中心", "通知中心", "Notification Center")
    static let appWidgets = Tri("桌面小组件", "桌面小工具", "Widgets")
    static let appBgTransfer = Tri("后台网络传输", "背景網路傳輸", "Background Transfers")
    static let cpuLoad = Tri("负载", "負載", "Load")
    static let powerCurve = Tri("系统功耗曲线", "系統功耗曲線", "System power")
    static let chargeCurve = Tri("充电功率曲线", "充電功率曲線", "Charging power")
    static let cpuCurve = Tri("CPU 占用曲线", "CPU 佔用曲線", "CPU load")
    static let current = Tri("当前", "當前", "now")

    // 充电历史
    static let thisSession = Tri("最近一次充电", "最近一次充電", "Last session")
    static let activeSession = Tri("进行中", "進行中", "Live")
    static let totalIn = Tri("累计充入", "累計充入", "Energy in")
    static let avgPower = Tri("平均功率", "平均功率", "Avg power")
    static let peakPower = Tri("峰值功率", "峰值功率", "Peak")
    static let duration = Tri("时长", "時長", "Duration")
    static let last7 = Tri("近 7 天", "近 7 天", "Last 7 days")
    static let dailyWh = Tri("每天充入 (Wh)", "每天充入 (Wh)", "Daily Wh")
    static let noRecord = Tri("暂无记录", "暫無記錄", "No data yet")
    static let exportCSV = Tri("导出 CSV", "匯出 CSV", "Export CSV")
    static let exportFailed = Tri("导出失败", "匯出失敗", "Export failed")

    // 台式机
    static let noBattery = Tri("这台 Mac 没有电池", "這台 Mac 沒有電池", "No battery on this Mac")
    static let mainsShort = Tri("整机直接取电", "整機直接取電", "Straight off the mains")

    // 通知文案
    static let nLowTitle = Tri("电量偏低", "電量偏低", "Battery low")
    static let nFullTitle = Tri("已充满", "已充滿", "Fully charged")
    static let nUnplugTitle = Tri("已切换到电池", "已改用電池", "On battery")
    static let nCritTitle = Tri("电量告急", "電量告急", "Battery critical")
    static let nCritBody = Tri("%d%% 剩余，马上要关机了", "%d%% 剩餘，馬上要關機了", "%d%% left")
    static let nLowBody = Tri("%d%% 剩余，记得充电", "%d%% 剩餘，記得充電", "%d%% left")
    static let nFullBody = Tri("可以拔掉电源了，有利于电池健康", "可以拔掉電源了，有利於電池健康", "Unplug to save battery health")
    static let nUnplugBody = Tri("预计可用 %@", "預計可用 %@", "Estimated %@")
    static let nHeatTitle = Tri("电池偏热", "電池偏熱", "Battery is warm")
    static let nHeatBody = Tri("电池 %.1f℃，建议通风", "電池 %.1f℃，建議通風", "Battery at %.1f°C — let it breathe")
    static let nSlowTitle = Tri("充电功率偏低", "充電功率偏低", "Charging looks slow")
    static let nSlowBody = Tri("只协商到 %.0fW（上限 %.0fW）", "只協商到 %.0fW（上限 %.0fW）", "Negotiated %.0fW of %.0fW")

    // 设置
    static let general = Tri("通用", "一般", "General")
    static let alerts = Tri("提醒", "提醒", "Alerts")
    static let autostart = Tri("开机自启", "開機自啟", "Launch at login")
    static let language = Tri("语言", "語言", "Language")
    static let interval = Tri("采样间隔", "取樣間隔", "Sample rate")
    static let retention = Tri("历史保留", "歷史保留", "Keep history")
    static let menuBarShows = Tri("菜单栏显示", "選單列顯示", "Menu bar")
    static let notifyLow = Tri("低电量提醒", "低電量提醒", "Low battery alert")
    static let notifyFull = Tri("充满提醒", "充滿提醒", "Full charge alert")
    static let notifyUnplug = Tri("拔电提醒", "拔電提醒", "Unplug alert")
    static let notifyHeat = Tri("电池高温提醒", "電池高溫提醒", "Battery heat alert")
    static let notifyAnomaly = Tri("充电异常提醒", "充電異常提醒", "Charging anomaly")
    static let heatThreshold = Tri("高温阈值", "高溫閾值", "Heat threshold")
    static let forever = Tri("永久", "永久", "Forever")
    static let days = Tri("天", "天", "days")
    static let checkUpdate = Tri("检查更新", "檢查更新", "Updates")
    static let upToDate = Tri("已是最新", "已是最新", "Up to date")
    static let checkFailed = Tri("检查失败", "檢查失敗", "Check failed")
    static let quit = Tri("退出", "結束", "Quit")
    static let reset = Tri("清空历史", "清空歷史", "Clear")
    static let confirmReset = Tri("确认清空？", "確認清空？", "Confirm?")
    static let resetDone = Tri("已清空", "已清空", "Cleared")

    static let pctAndW = Tri("百分比 + 功率", "百分比 + 功率", "Percent + watts")
    static let pctOnly = Tri("仅百分比", "僅百分比", "Percent only")
    static let wOnly = Tri("仅功率", "僅功率", "Watts only")
    static let iconOnly = Tri("仅图标", "僅圖示", "Icon only")
}

// MARK: - 格式化工具

func fmtW(_ v: Double, decimals: Int = 0) -> String {
    decimals == 0 ? String(format: "%.0f", v) : String(format: "%.\(decimals)f", v)
}

func fmtDuration(_ seconds: Double) -> String {
    let m = Int(seconds / 60)
    if m <= 0 { return "<1 min" }
    if m < 60 { return "\(m) min" }
    return "\(m / 60)h \(m % 60)m"
}

func fmtClock(_ minutes: Int, _ lang: Lang = Settings.shared.lang) -> String {
    // 65535 这类哨兵值表示系统算不出剩余时间，别当真排成 1092:15
    if minutes <= 0 || minutes >= 1440 { return "—" }
    if minutes < 60 { return "\(minutes) min" }
    let h = minutes / 60, m = minutes % 60
    return lang == .en ? "\(h)h \(m)m" : "\(h) 小时 \(m) 分"
}
