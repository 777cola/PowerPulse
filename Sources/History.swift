import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct SampleRow {
    var ts: Date
    var percent: Int
    var wall: Double
    var system: Double
    var battery: Double
    var charging: Bool
    var temp: Double?
    var adapterW: Double
    var adapterMax: Double
}

struct SessionStats {
    var wh: Double = 0
    var avgW: Double = 0
    var peakW: Double = 0
    var seconds: Double = 0
    var isActive = false
}

struct DayStat {
    var date: Date
    var wh: Double
    var peakW: Double
    var seconds: Double
}

// MARK: - 历史存储（SQLite，跨天保留）

final class HistoryStore {
    static let shared = HistoryStore()

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.autumnpants.powerpulse.db", qos: .utility)
    private var customPath: String?
    private var lastWrite = Date.distantPast
    private var lastCharging = false
    private var lastPlugged = false
    private var lastWall = Double.nan
    private var lastBattery = Double.nan
    private var lastPercent = -1

    private static let dayParser: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        return f
    }()

    init(path: String? = nil) {
        self.customPath = path
    }

    deinit {
        if let handle = db {
            sqlite3_close(handle)
            db = nil
        }
    }

    private var _dbPath: String {
        if let customPath { return customPath }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PowerPulse/history.db").path
    }

    var dbPath: String {
        queue.sync { _dbPath }
    }

    var isOpen: Bool {
        queue.sync { db != nil }
    }

    func open(path: String? = nil) {
        queue.sync {
            if let path { self.customPath = path }
            if self.db != nil { return }
            let targetPath = self._dbPath
            let dir = (targetPath as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            guard sqlite3_open(targetPath, &self.db) == SQLITE_OK else {
                if let bad = self.db {
                    sqlite3_close(bad)
                    self.db = nil
                }
                return
            }
            self.exec("PRAGMA busy_timeout=2000;")
            self.exec("""
            CREATE TABLE IF NOT EXISTS samples(
              ts REAL PRIMARY KEY, percent INTEGER, wall REAL, system REAL,
              battery REAL, charging INTEGER, temp REAL, adapter_w REAL, adapter_max REAL);
            CREATE INDEX IF NOT EXISTS idx_ts ON samples(ts);
            CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT);
            """)
            self.exec("PRAGMA journal_mode=WAL;")
            self.exec("PRAGMA wal_autocheckpoint=200;")
        }
    }

    func close() {
        queue.sync {
            if let handle = self.db {
                sqlite3_close(handle)
                self.db = nil
            }
        }
    }

    private func exec(_ sql: String) {
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    // MARK: 写入

    func record(_ s: PowerSnapshot, adapter: AdapterInfo?) {
        // 以前每 2 秒写一条，一天 2 万行，而 7 天图是按小时聚合的——纯浪费磁盘和唤醒。
        // 现在：插拔/充放切换立刻写；功率挪动 1.5W 以上或电量变了才写；其余 30 秒兜底一条。
        let now = Date()
        let isCharging = s.isCharging
        let isPluggedIn = s.isPluggedIn
        let wallW = s.wallW
        let systemUsageW = s.systemUsageW
        let batteryW = s.batteryW
        let percent = s.percent
        let temperature = s.temperature
        let sampleTs = s.timestamp.timeIntervalSince1970
        let adapterW = adapter?.negotiatedW ?? 0
        let adapterMax = adapter?.maxW ?? 0

        queue.async { [weak self] in
            guard let self, self.db != nil else { return }
            let stateChanged = isCharging != self.lastCharging || isPluggedIn != self.lastPlugged
            let elapsed = now.timeIntervalSince(self.lastWrite)
            let moved = abs(wallW - self.lastWall) >= 1.5
                || abs(batteryW - self.lastBattery) >= 1.5
                || percent != self.lastPercent
            let due = elapsed >= 30
            guard stateChanged || (elapsed >= 5 && (moved || due)) else { return }
            self.lastWrite = now
            self.lastCharging = isCharging
            self.lastPlugged = isPluggedIn
            self.lastWall = wallW
            self.lastBattery = batteryW
            self.lastPercent = percent

            let sql = "INSERT OR REPLACE INTO samples(ts,percent,wall,system,battery,charging,temp,adapter_w,adapter_max) VALUES(?,?,?,?,?,?,?,?,?);"
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(self.db, sql, -1, &st, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(st) }
            sqlite3_bind_double(st, 1, sampleTs)
            sqlite3_bind_int(st, 2, Int32(percent))
            sqlite3_bind_double(st, 3, wallW)
            sqlite3_bind_double(st, 4, systemUsageW)
            sqlite3_bind_double(st, 5, batteryW)
            sqlite3_bind_int(st, 6, isCharging ? 1 : 0)
            if let temp = temperature {
                sqlite3_bind_double(st, 7, temp)
            } else {
                sqlite3_bind_null(st, 7)
            }
            sqlite3_bind_double(st, 8, adapterW)
            sqlite3_bind_double(st, 9, adapterMax)
            sqlite3_step(st)
        }
    }

    // MARK: 读取

    private func _recent(minutes: Int) -> [SampleRow] {
        guard self.db != nil else { return [] }
        let since = Date().timeIntervalSince1970 - Double(minutes * 60)
        var out: [SampleRow] = []
        var st: OpaquePointer?
        let sql = "SELECT ts,percent,wall,system,battery,charging,temp,adapter_w,adapter_max FROM samples WHERE ts>=? ORDER BY ts;"
        guard sqlite3_prepare_v2(self.db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_double(st, 1, since)
        while sqlite3_step(st) == SQLITE_ROW {
            out.append(SampleRow(
                ts: Date(timeIntervalSince1970: sqlite3_column_double(st, 0)),
                percent: Int(sqlite3_column_int(st, 1)),
                wall: sqlite3_column_double(st, 2),
                system: sqlite3_column_double(st, 3),
                battery: sqlite3_column_double(st, 4),
                charging: sqlite3_column_int(st, 5) == 1,
                temp: sqlite3_column_type(st, 6) == SQLITE_NULL ? nil : sqlite3_column_double(st, 6),
                adapterW: sqlite3_column_double(st, 7),
                adapterMax: sqlite3_column_double(st, 8)))
        }
        return out
    }

    func recent(minutes: Int = 60) -> [SampleRow] {
        queue.sync { _recent(minutes: minutes) }
    }

    private func _lastSessionRows() -> [(ts: Date, w: Double)] {
        guard db != nil else { return [] }
        var stmt: OpaquePointer?
        let sql = "SELECT ts,battery,charging FROM samples ORDER BY ts DESC LIMIT 43200;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        var rows: [(ts: Date, w: Double)] = []
        var started = false
        var prevTs: Date?
        while sqlite3_step(stmt) == SQLITE_ROW {
            let ts = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 0))
            let w = sqlite3_column_double(stmt, 1)
            let ch = sqlite3_column_int(stmt, 2) == 1
            if !started {
                if !ch { continue }        // 跳过最近的非充电样本，往前找上一段充电
                started = true
            } else {
                if !ch { break }           // 这段充电结束
                if let p = prevTs, p.timeIntervalSince(ts) > 180 { break }
            }
            prevTs = ts
            rows.append((ts, w))
        }
        return rows.reversed()
    }

    /// 最近一次充电会话的采样点（时间正序）。
    func lastSessionRows() -> [(ts: Date, w: Double)] {
        queue.sync { _lastSessionRows() }
    }

    static func computeSessionStats(rows: [(ts: Date, w: Double)], now: Date = Date()) -> SessionStats {
        var st = SessionStats()
        guard let newest = rows.last else { return st }
        var secs = 0.0
        for i in 1..<rows.count {
            let dt = rows[i].ts.timeIntervalSince(rows[i - 1].ts)
            if dt > 0 && dt <= 90 {
                st.wh += rows[i].w * dt / 3600
                secs += dt
            }
        }
        st.seconds = secs
        st.peakW = rows.map(\.w).max() ?? 0
        st.avgW = secs > 0 ? st.wh * 3600 / secs : 0
        st.isActive = now.timeIntervalSince(newest.ts) < 180
        return st
    }

    func computeSessionStats(rows: [(ts: Date, w: Double)], now: Date = Date()) -> SessionStats {
        Self.computeSessionStats(rows: rows, now: now)
    }

    func currentSession() -> SessionStats {
        let rows = lastSessionRows()
        return Self.computeSessionStats(rows: rows)
    }

    private func _daily(days: Int) -> [DayStat] {
        guard db != nil, days > 0 else { return [] }
        var out: [DayStat] = []
        let cal = Calendar.current
        let startDay = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date()))
            ?? cal.startOfDay(for: Date()).addingTimeInterval(-Double((days - 1) * 86400))
        let since = startDay.timeIntervalSince1970
        var st: OpaquePointer?
        let sql = """
        WITH s AS (
            SELECT ts, charging, battery,
                   LAG(ts) OVER (ORDER BY ts) AS prev,
                   LAG(charging) OVER (ORDER BY ts) AS prev_ch
            FROM samples WHERE ts >= ?
        )
        SELECT strftime('%Y-%m-%d', ts, 'unixepoch', 'localtime') AS d,
               SUM(CASE WHEN charging=1 AND prev_ch=1 AND prev IS NOT NULL AND (ts-prev)>0 AND (ts-prev)<=90
                        THEN battery*(ts-prev)/3600.0 ELSE 0 END) AS wh,
               MAX(CASE WHEN charging=1 THEN battery ELSE 0 END) AS peak,
               SUM(CASE WHEN charging=1 AND prev_ch=1 AND prev IS NOT NULL AND (ts-prev)>0 AND (ts-prev)<=90
                        THEN (ts-prev) ELSE 0 END) AS dur
        FROM s GROUP BY d ORDER BY d;
        """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_double(st, 1, since)
        while sqlite3_step(st) == SQLITE_ROW {
            guard let c = sqlite3_column_text(st, 0) else { continue }
            let ds = String(cString: c)
            guard let date = Self.dayParser.date(from: ds) else { continue }
            out.append(DayStat(date: date,
                               wh: sqlite3_column_double(st, 1),
                               peakW: sqlite3_column_double(st, 2),
                               seconds: sqlite3_column_double(st, 3)))
        }
        // 补齐没有记录的日子，保证柱状图连续
        var filled: [DayStat] = []
        for i in 0..<days {
            guard let day = cal.date(byAdding: .day, value: -(days - 1 - i), to: cal.startOfDay(for: Date())) else { continue }
            if let hit = out.first(where: { cal.isDate($0.date, inSameDayAs: day) }) {
                filled.append(hit)
            } else {
                filled.append(DayStat(date: day, wh: 0, peakW: 0, seconds: 0))
            }
        }
        return filled
    }

    /// 近 N 天聚合
    func daily(days: Int = 7) -> [DayStat] {
        queue.sync { _daily(days: days) }
    }

    func loadHistorySummary(days: Int = 7, completion: @escaping (SessionStats, [(ts: Date, w: Double)], [DayStat]) -> Void) {
        queue.async { [weak self] in
            let rows = self?._lastSessionRows() ?? []
            let session = Self.computeSessionStats(rows: rows)
            let dayStats = self?._daily(days: days) ?? []
            DispatchQueue.main.async {
                completion(session, rows, dayStats)
            }
        }
    }

    // MARK: 维护

    /// 把 WAL 合并回主库，避免 -wal 文件无限长
    func checkpoint() {
        queue.async { [weak self] in
            guard let self, self.db != nil else { return }
            self.exec("PRAGMA wal_checkpoint(TRUNCATE);")
        }
    }

    func checkpointSync() {
        queue.sync {
            guard self.db != nil else { return }
            self.exec("PRAGMA wal_checkpoint(TRUNCATE);")
        }
    }

    func prune(days: Int) {
        guard days > 0 else { return }
        let cut = Date().timeIntervalSince1970 - Double(days * 86400)
        queue.async { [weak self] in
            guard let self, self.db != nil else { return }
            var st: OpaquePointer?
            if sqlite3_prepare_v2(self.db, "DELETE FROM samples WHERE ts < ?;", -1, &st, nil) == SQLITE_OK {
                sqlite3_bind_double(st, 1, cut)
                sqlite3_step(st)
            }
            sqlite3_finalize(st)
        }
    }

    func clear() {
        queue.async { [weak self] in
            guard let self, self.db != nil else { return }
            self.exec("DELETE FROM samples;")
            self.exec("VACUUM;")
            self.lastWrite = .distantPast
            self.lastCharging = false
            self.lastPlugged = false
            self.lastWall = Double.nan
            self.lastBattery = Double.nan
            self.lastPercent = -1
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .ppHistoryCleared, object: nil)
            }
        }
    }

    enum ExportResult {
        case ok(URL)
        case empty
        case failed(String)
    }

    private static func writeCSV(rows: [SampleRow]) -> ExportResult {
        guard !rows.isEmpty else { return .empty }
        let f = DateFormatter()
        f.dateFormat = "yyyy/MM/dd HH:mm:ss"
        var lines: [String] = []
        lines.reserveCapacity(rows.count + 1)
        lines.append("time,percent,wall_w,system_w,battery_w,charging,temp_c,adapter_w,adapter_max_w")
        for r in rows {
            let tempStr = r.temp.map { String(format: "%.2f", $0) } ?? ""
            lines.append("\(f.string(from: r.ts)),\(r.percent),\(String(format: "%.2f", r.wall)),\(String(format: "%.2f", r.system)),\(String(format: "%.2f", r.battery)),\(r.charging ? 1 : 0),\(tempStr),\(String(format: "%.1f", r.adapterW)),\(String(format: "%.1f", r.adapterMax))")
        }
        let csv = lines.joined(separator: "\n") + "\n"
        let url = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PowerPulse-\(Int(Date().timeIntervalSince1970)).csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return .ok(url)
        } catch {
            // 没权限（下载目录 TCC）或磁盘满，别再返回一个不存在的路径
            return .failed(error.localizedDescription)
        }
    }

    func exportCSV() -> ExportResult {
        let rows = recent(minutes: 60 * 24 * 365)
        return Self.writeCSV(rows: rows)
    }

    func exportCSVAsync(completion: @escaping (ExportResult) -> Void) {
        queue.async { [weak self] in
            let rows = self?._recent(minutes: 60 * 24 * 365) ?? []
            let res = Self.writeCSV(rows: rows)
            DispatchQueue.main.async {
                completion(res)
            }
        }
    }
}
