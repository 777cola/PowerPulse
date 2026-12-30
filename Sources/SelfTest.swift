import AppKit
import Foundation
import SQLite3

// MARK: - 自动化测试、离线渲染与布局溢出巡检

enum SelfTest {
    private static func dbg(_ s: String) {
        FileHandle.standardError.write(("[selftest] " + s + "\n").data(using: .utf8)!)
    }

    /// 递归找出超出父视图边界的控件
    static func auditOverflow(_ v: NSView, path: String = "") -> [String] {
        var out: [String] = []
        if v is NSScrollView || v is NSClipView { return [] }
        for sub in v.subviews where !sub.isHidden {
            let f = sub.frame
            let b = v.bounds
            let name = String(describing: type(of: sub))
            let tol: CGFloat = 3
            let escaped = f.maxX > b.width + tol || f.minX < -tol || f.maxY > b.height + tol || f.minY < -tol
            if escaped {
                out.append("\(path)/\(name) frame=\(f) parent=\(b.size)")
            }
            out += auditOverflow(sub, path: path + "/" + name)
        }
        return out
    }

    // MARK: --derive-test

    static func runDeriveTests() -> Never {
        var fails = 0
        func check(_ name: String, _ cond: Bool, _ detail: String = "") {
            if !cond { fails += 1 }
            print("\(cond ? "✓" : "✗") \(name)\(detail.isEmpty ? "" : ": \(detail)")")
        }
        func near(_ name: String, _ got: Double, _ want: Double) {
            let ok = abs(got - want) <= 0.06
            if !ok { fails += 1 }
            print("\(ok ? "✓" : "✗") \(name): \(String(format: "%.2f", got)) (期望 \(String(format: "%.2f", want)))")
        }

        // 0. 同心圆角几何公式验证
        check("Design·同心 tabRadius = 10 - 2.5 = 7.5", abs(D.tabRadius - 7.5) < 0.01)
        check("Design·同心 headerPillRadius = 22 - 14 = 8", abs(D.headerPillRadius - 8) < 0.01)
        check("Design·同心 innerPillRadius = 12 - 6 = 6", abs(D.innerPillRadius - 6) < 0.01)
        check("Design·innerRadius 最小值钳位", abs(D.innerRadius(outer: 8, padding: 10, min: 4) - 4) < 0.01)

        // 1. PowerMath 基础与同拍能量守恒
        near("电池·顶层优先", PowerMath.pickBattery(top: 44.3, ampereVolt: 10.0, telemetry: 21.3) ?? -1, 44.3)
        near("电池·amp=0 volt>0 返回 0", PowerMath.pickBattery(top: nil, ampereVolt: 0.0, telemetry: 21.3) ?? -1, 0.0)
        near("电池·缺顶层与amp回退遥测", PowerMath.pickBattery(top: nil, ampereVolt: nil, telemetry: 21.3) ?? -1, 21.3)
        near("遥测溢出·丢弃", PowerMath.pickBattery(top: nil, ampereVolt: nil, telemetry: 1.8446744e16) ?? -1, -1)
        near("负 PSTR·丢弃", PowerMath.sanePositive(-4.3) ?? -1, -1)
        near("超量程·丢弃", PowerMath.sane(1.8e16) ?? -1, -1)

        let cs1 = PowerMath.chargeState(signedBatteryW: 6.3, flag: false)
        check("方向·flag=0 +6.3W 充电", cs1.charging && !cs1.draining)
        let cs2 = PowerMath.chargeState(signedBatteryW: -6.3, flag: true)
        check("方向·flag=1 -6.3W 放电非充", !cs2.charging && cs2.draining)
        let cs3 = PowerMath.chargeState(signedBatteryW: 0.1, flag: true)
        check("方向·flag=1 +0.1W 涓流充", cs3.charging && !cs3.draining)
        let cs4 = PowerMath.chargeState(signedBatteryW: 0.1, flag: false)
        check("方向·flag=0 +0.1W 静置", !cs4.charging && !cs4.draining)
        let cs5 = PowerMath.chargeState(signedBatteryW: -0.3, flag: true)
        check("方向·死区 -0.3W flag=1 不误判充放", !cs5.charging && !cs5.draining)

        var deadSnap = PowerSnapshot()
        deadSnap.hasBattery = true; deadSnap.isPluggedIn = true
        deadSnap.isCharging = false; deadSnap.batteryDraining = false; deadSnap.batteryW = 0.3
        near("快照·死区静置 batteryChargeW=0", deadSnap.batteryChargeW, 0)
        near("快照·死区静置 batteryDischargeW=0", deadSnap.batteryDischargeW, 0)

        var unplugSnap = PowerSnapshot()
        unplugSnap.hasBattery = true; unplugSnap.isPluggedIn = false
        unplugSnap.isCharging = false; unplugSnap.batteryW = 8.5
        near("快照·拔电 batteryDischargeW", unplugSnap.batteryDischargeW, 8.5)

        var supSnap = PowerSnapshot()
        supSnap.hasBattery = true; supSnap.isPluggedIn = true
        supSnap.isCharging = false; supSnap.batteryDraining = true; supSnap.batteryW = 6.8
        near("快照·补充供电 batteryDischargeW", supSnap.batteryDischargeW, 6.8)

        var thermSnap = PowerSnapshot()
        thermSnap.temperature = nil; check("温度分级·nil 读不到归 0", thermSnap.thermalLevel == 0)
        thermSnap.temperature = -2.5; check("温度分级·-2.5℃ 偏低", thermSnap.thermalLevel == -1)
        thermSnap.temperature = 0.0; check("温度分级·0℃ 偏低", thermSnap.thermalLevel == -1)
        thermSnap.temperature = 4.8; check("温度分级·4.8℃ 偏低", thermSnap.thermalLevel == -1)
        thermSnap.temperature = 10.0; check("温度分级·10℃ 正常", thermSnap.thermalLevel == 0)
        thermSnap.temperature = 31.0; check("温度分级·31℃ 正常", thermSnap.thermalLevel == 0)
        thermSnap.temperature = 36.5; check("温度分级·36.5℃ 偏热", thermSnap.thermalLevel == 1)
        thermSnap.temperature = 41.2; check("温度分级·41.2℃ 过热", thermSnap.thermalLevel == 2)

        // 温度原始值解析（0.01 ℃ 整型、补码负温、无效哨兵）
        near("温度解析·480 -> 4.8℃", Sampler.parseCentiCelsius(NSNumber(value: 480)) ?? -999, 4.8)
        near("温度解析·0 -> 0.0℃", Sampler.parseCentiCelsius(NSNumber(value: 0)) ?? -999, 0.0)
        near("温度解析·-250 -> -2.5℃", Sampler.parseCentiCelsius(NSNumber(value: -250)) ?? -999, -2.5)
        near("温度解析·64位补码 -250 -> -2.5℃", Sampler.parseCentiCelsius(NSNumber(value: UInt64(bitPattern: -250))) ?? -999, -2.5)
        near("温度解析·16位零扩展 0xFF06 -> -2.5℃", Sampler.parseCentiCelsius(NSNumber(value: 0xFF06)) ?? -999, -2.5)
        check("温度解析·-27315 哨兵丢弃", Sampler.parseCentiCelsius(NSNumber(value: -27315)) == nil)
        check("温度解析·0xFFFF 哨兵丢弃", Sampler.parseCentiCelsius(NSNumber(value: 0xFFFF)) == nil)
        check("温度解析·nil 返回 nil", Sampler.parseCentiCelsius(nil) == nil)
        var trickleSnap = PowerSnapshot()
        trickleSnap.isCharging = true; trickleSnap.percent = 100; trickleSnap.batteryW = 0.4
        check("快照·100% 涓流识别 isTrickleFull", trickleSnap.isTrickleFull && trickleSnap.statusTextKey.en == "Full")

        near("墙插·dcIn 优先", PowerMath.pickWall(dcIn: 27.9, telemetry: 25.7, plugged: true,
                                                 system: 6.1, battery: 12.6, draining: false, adapterMax: 60), 27.9)
        near("墙插·回退 telemetry", PowerMath.pickWall(dcIn: nil, telemetry: 25.7, plugged: true,
                                                     system: 6.1, battery: 12.6, draining: false, adapterMax: 60), 25.7)
        near("墙插·回退 system+battery", PowerMath.pickWall(dcIn: nil, telemetry: nil, plugged: true,
                                                          system: 6.1, battery: 12.6, draining: false, adapterMax: 60), 18.7)
        near("墙插·回退 system-battery 补充供电", PowerMath.pickWall(dcIn: nil, telemetry: nil, plugged: true,
                                                                system: 9.2, battery: 6.8, draining: true, adapterMax: 60), 2.4)
        near("墙插·adapterMax 封顶 sum", PowerMath.pickWall(dcIn: nil, telemetry: nil, plugged: true,
                                                          system: 30, battery: 28, draining: false, adapterMax: 45), 45)
        near("墙插·实测 dcIn 不受低报 adapterMax 误裁", PowerMath.pickWall(dcIn: 60, telemetry: 25, plugged: true,
                                                                   system: 10, battery: 10, draining: false, adapterMax: 45), 60)
        var plugNoPstr = PowerSnapshot()
        plugNoPstr.hasBattery = true; plugNoPstr.isPluggedIn = true
        plugNoPstr.isCharging = true; plugNoPstr.systemLoadW = 0; plugNoPstr.batteryW = 42.0
        near("系统功耗·插电 PSTR 失效不把充电功率当系统负载", plugNoPstr.systemUsageW, 0)

        let rChg = PowerMath.reconcile(plugged: true, dcIn: 52.3, pstr: 12.8, smcBat: 39.5, ioBat: 10.0, telIn: 0, telLoad: 0, adapterMax: 60)
        near("同拍守恒·正常快充 wall", rChg.wall, 52.3)
        near("同拍守恒·正常快充 sys", rChg.system, 12.8)
        near("同拍守恒·正常快充 bat=B0W", rChg.signedBat, 39.5)

        // 复现 100% 满电点菜单栏时 PSTR 滞后 1 秒的真实硬件现场：PDTR 跳到 10.2W，PSTR 仍在上拍 8.7W，B0W=0
        let rFullSpike = PowerMath.reconcile(plugged: true, dcIn: 10.2, pstr: 8.7, smcBat: 0.0, ioBat: 0.0, telIn: 9.3, telLoad: 9.8, adapterMax: 18)
        near("满电抗抖·PSTR滞后1秒不误报假充电 bat=0", rFullSpike.signedBat, 0.0)
        near("满电抗抖·系统功耗直接跟实时PDTR", rFullSpike.system, 10.2)
        let rFullDrop = PowerMath.reconcile(plugged: true, dcIn: 8.4, pstr: 10.2, smcBat: 0.0, ioBat: 0.0, telIn: 9.3, telLoad: 9.8, adapterMax: 18)
        near("满电抗抖·负载回落不误报假补电 bat=0", rFullDrop.signedBat, 0.0)
        near("满电抗抖·回落实时系统功耗", rFullDrop.system, 8.4)

        // 迟滞防抖验证：临界区 ±0.6W 不触发新状态，已进入状态则在 ±0.3W 处保持
        let hIdle = PowerMath.chargeState(signedBatteryW: -0.6, flag: false, wasCharging: false, wasDraining: false)
        check("迟滞防抖·-0.6W 不误触发橙色补电", !hIdle.charging && !hIdle.draining)
        let hKeepDrain = PowerMath.chargeState(signedBatteryW: -0.5, flag: false, wasCharging: false, wasDraining: true)
        check("迟滞防抖·补电中 -0.5W 保持橙色", !hKeepDrain.charging && hKeepDrain.draining)
        let hExitDrain = PowerMath.chargeState(signedBatteryW: -0.2, flag: false, wasCharging: false, wasDraining: true)
        check("迟滞防抖·回到 -0.2W 退出补电", !hExitDrain.charging && !hExitDrain.draining)

        let rSup = PowerMath.reconcile(plugged: true, dcIn: 16.2, pstr: 21.0, smcBat: -4.8, ioBat: -18.0, telIn: 16.2, telLoad: 26.8, adapterMax: 18)
        near("同拍守恒·18W补电不受旧IOKit(-18W)干扰", rSup.signedBat, -4.8)
        near("同拍守恒·18W补电 wall-sys-bat=0", rSup.wall - rSup.system - rSup.signedBat, 0)

        let rBat = PowerMath.reconcile(plugged: false, dcIn: nil, pstr: 9.2, smcBat: -9.5, ioBat: -18.0, telIn: nil, telLoad: nil)
        near("同拍守恒·离电优先1Hz SMC B0W", rBat.system, 9.5)
        near("同拍守恒·离电 signedBat", rBat.signedBat, -9.5)

        let rNoPs = PowerMath.reconcile(plugged: true, dcIn: 50.0, pstr: nil, smcBat: 38.0, ioBat: 38.0, telIn: nil, telLoad: nil, adapterMax: 60)
        near("同拍守恒·缺PSTR反推系统功耗", rNoPs.system, 12.0)

        let testSm = Smoother(alpha: 0.55)
        let seq: [(Double, Double)] = [(16.2, -18.0), (16.2, -18.0), (16.2, -4.8), (16.2, 2.7), (16.2, 0.0)]
        var maxErr = 0.0
        for (pd, b0) in seq {
            let r = PowerMath.reconcile(plugged: true, dcIn: pd, pstr: 25.0, smcBat: b0, ioBat: -18.0, telIn: nil, telLoad: nil)
            let sw = testSm.smooth("w", r.wall)
            let ss = testSm.smooth("s", r.system)
            let sb = testSm.smooth("b", r.signedBat)
            maxErr = max(maxErr, abs(sw - ss - sb))
        }
        check("同拍守恒·骤变平滑全程零误差", maxErr < 0.001, String(format: "maxErr=%.6f", maxErr))
        near("墙插·未插电为 0", PowerMath.pickWall(dcIn: 27.9, telemetry: 25.7, plugged: false,
                                               system: 8.9, battery: 8.9, draining: true, adapterMax: 60), 0)
        near("墙插·死区静置不加放电", PowerMath.pickWall(dcIn: nil, telemetry: nil, plugged: true,
                                                   system: 6.1, battery: 0, draining: false, adapterMax: 60), 6.1)
        near("墙插·丢弃停更卡死的遥测", PowerMath.pickWall(dcIn: nil, telemetry: 45.0, plugged: true,
                                                     system: 8.0, battery: 0.0, draining: false, adapterMax: 60), 8.0)

        let t = Date()
        near("旧值·3 秒内沿用", PowerMath.sticky(22, since: t.addingTimeInterval(-2), now: t) ?? -1, 22)
        near("旧值·超过 3 秒作废", PowerMath.sticky(22, since: t.addingTimeInterval(-30), now: t) ?? -1, -1)
        near("旧值·从未读到", PowerMath.sticky(nil, since: .distantPast, now: t) ?? -1, -1)

        check("电量百分比·100分制", PowerMath.batteryPercent(current: 88, max: 100) == 88)
        check("电量百分比·mAh 比例换算", PowerMath.batteryPercent(current: 2500, max: 5000) == 50)
        check("电量百分比·max=0 回退", PowerMath.batteryPercent(current: 75, max: 0) == 75)
        check("电量百分比·边界钳位", PowerMath.batteryPercent(current: 120, max: 100) == 100 && PowerMath.batteryPercent(current: -5, max: 100) == 0)

        check("充满时间·补充供电归 0", PowerMath.estimateTimeToFull(isCharging: false, percent: 80, batteryW: 6.8,
                                                            currentMah: 2000, fullMah: 4000, voltageMV: 12000, systemAvgToFull: 180) == 0)
        check("充满时间·100% 归 0", PowerMath.estimateTimeToFull(isCharging: true, percent: 100, batteryW: 10,
                                                            currentMah: 4000, fullMah: 4000, voltageMV: 12000, systemAvgToFull: 5) == 0)
        let estMins = PowerMath.estimateTimeToFull(isCharging: true, percent: 50, batteryW: 30,
                                                     currentMah: 2000, fullMah: 4000, voltageMV: 12000, systemAvgToFull: 99)
        check("充满时间·正常计算", estMins == 48, "got \(estMins)")
        check("充满时间·超 1440 分钟归 0", PowerMath.estimateTimeToFull(isCharging: true, percent: 10, batteryW: 0.6,
                                                                currentMah: 500, fullMah: 5000, voltageMV: 12000, systemAvgToFull: 2000) == 0)
        check("充满时间·65535 不泄漏", PowerMath.estimateTimeToFull(isCharging: true, percent: 50, batteryW: 0,
                                                              currentMah: 2000, fullMah: 4000, voltageMV: 12000, systemAvgToFull: 65535) == 0)

        // 1c. 进程耗电按 .app / 语义后台服务聚合与单位格式化
        check("进程名清理·去 com.apple. 前缀", PowerMath.cleanProcessName("com.apple.WebKit.WebContent") == "WebKit.WebContent")
        let grouped = PowerMath.groupProcessEnergyWithPaths([
            ("Antigravity Helper", "/Applications/Antigravity.app/Contents/Frameworks/Antigravity Helper.app/Contents/MacOS/Antigravity Helper", 120),
            ("language_server", "/Applications/Antigravity.app/Contents/Resources/bin/language_server", 280),
            ("com.apple.WebKit.WebContent", nil, 150),
            ("com.apple.WebKit.GPU", nil, 50),
            ("bird", nil, 40),
            ("idle", nil, 0.4),
        ], limit: 2)
        check("进程能耗聚合·同.app与WebKit自动归并",
              grouped.count == 2 && grouped[0].name == "Antigravity" && grouped[0].processCount == 2 && abs(grouped[0].milliwatts - 400) < 0.01 &&
              grouped[1].name == "@webkit" && grouped[1].processCount == 2 && abs(grouped[1].milliwatts - 200) < 0.01)
        check("进程名可读映射·@webkit 中英切换",
              PowerMath.displayAppName("@webkit", lang: .zh) == "Safari 网页" &&
              PowerMath.displayAppName("@webkit", lang: .en) == "Safari Web")
        check("能耗单位格式化·mW/W 自动切换",
              PowerMath.formatEnergy(184) == "184 mW" && PowerMath.formatEnergy(1350) == "1.4 W")

        // 2. 格式化文案与 AdapterInfo.verdict
        let origLang = Settings.shared.lang
        let origLow = Settings.shared.notifyLow
        let origFull = Settings.shared.notifyFull
        let origUnplug = Settings.shared.notifyUnplug
        let origHeat = Settings.shared.notifyHeat
        let origAnom = Settings.shared.notifyAnomaly
        let origHeatTh = Settings.shared.heatThreshold
        defer {
            Settings.shared.lang = origLang
            Settings.shared.notifyLow = origLow
            Settings.shared.notifyFull = origFull
            Settings.shared.notifyUnplug = origUnplug
            Settings.shared.notifyHeat = origHeat
            Settings.shared.notifyAnomaly = origAnom
            Settings.shared.heatThreshold = origHeatTh
        }

        let limitedAdapter = AdapterInfo(negotiatedW: 30, volts: 15, amps: 2, maxW: 60)
        near("Adapter·实际负载率 10.2W/30W", AdapterInfo(negotiatedW: 30, volts: 12, amps: 2.5, maxW: 30).loadRatio(wallW: 10.2), 0.34)
        var genericAdapter = AdapterInfo(negotiatedW: 30, volts: 12, amps: 2.5, maxW: 30)
        genericAdapter.name = "pd charger"
        check("Adapter·过滤通用占位名 pd charger", genericAdapter.displayName == nil)
        check("Adapter·保留真实名称", AdapterInfo.demoAdapter().displayName == "60W USB-C Power Adapter")
        var chgSnap = PowerSnapshot()
        chgSnap.hasBattery = true; chgSnap.isPluggedIn = true; chgSnap.isCharging = true; chgSnap.percent = 50
        for l in Lang.allCases {
            Settings.shared.lang = l
            let v = limitedAdapter.verdict(snap: chgSnap)
            check("verdict[\(l.rawValue)]", v.text.contains("30") && v.text.contains("60"), v.text)
            let lowStr = String(format: S.nLowBody.v(l), 18)
            let critStr = String(format: S.nCritBody.v(l), 9)
            check("nLowBody[\(l.rawValue)]", lowStr.contains("18%") && !lowStr.contains("e+"), lowStr)
            check("nCritBody[\(l.rawValue)]", critStr.contains("9%") && !critStr.contains("e+"), critStr)
        }
        // 温度限充按冷 / 温控中 / 热三路分开，含 0℃/零下与低温暂停充电（#3）
        for l in Lang.allCases {
            Settings.shared.lang = l
            var t = chgSnap
            t.thermallyLimited = 1; t.temperature = 4.8
            let cold = limitedAdapter.verdict(snap: t)
            check("verdict·4.8℃ 限充报偏低[\(l.rawValue)]", cold.text == S.vCold.v(l) && cold.level == 1, cold.text)
            t.temperature = 0.0
            let zero = limitedAdapter.verdict(snap: t)
            check("verdict·0℃ 限充报偏低[\(l.rawValue)]", zero.text == S.vCold.v(l) && zero.level == 1, zero.text)
            t.temperature = -2.5
            let subzero = limitedAdapter.verdict(snap: t)
            check("verdict·-2.5℃ 限充报偏低[\(l.rawValue)]", subzero.text == S.vCold.v(l) && subzero.level == 1, subzero.text)
            t.temperature = 22.0
            let mid = limitedAdapter.verdict(snap: t)
            check("verdict·22℃ 限充报中性温控[\(l.rawValue)]", mid.text == S.vThermalGeneric.v(l) && mid.level == 1, mid.text)
            t.temperature = nil
            let missing = limitedAdapter.verdict(snap: t)
            check("verdict·读不到温度报中性温控[\(l.rawValue)]", missing.text == S.vThermalGeneric.v(l) && missing.level == 1, missing.text)
            t.temperature = 38
            let warmLim = limitedAdapter.verdict(snap: t)
            check("verdict·38℃ 限充报偏高[\(l.rawValue)]", warmLim.text == S.vThermal.v(l) && warmLim.level == 2, warmLim.text)
            t.thermallyLimited = 0; t.temperature = 43
            let hotOver = limitedAdapter.verdict(snap: t)
            check("verdict·43℃ 未置标记仍报偏高[\(l.rawValue)]", hotOver.text == S.vThermal.v(l) && hotOver.level == 2, hotOver.text)
            t.thermallyLimited = 0; t.temperature = 8
            let calm = limitedAdapter.verdict(snap: t)
            check("verdict·8℃ 正常充电不报温度[\(l.rawValue)]",
                  calm.text != S.vCold.v(l) && calm.text != S.vColdPaused.v(l)
                  && calm.text != S.vThermal.v(l) && calm.text != S.vThermalGeneric.v(l), calm.text)
            var coldPause = chgSnap
            coldPause.isCharging = false; coldPause.notChargingReason = 128; coldPause.percent = 50; coldPause.temperature = 4.8
            let paused = limitedAdapter.verdict(snap: coldPause)
            check("verdict·4.8℃ 拒充报低温暂停[\(l.rawValue)]", paused.text == S.vColdPaused.v(l) && paused.level == 1, paused.text)
            coldPause.percent = 98; coldPause.notChargingReason = 1
            let fullCold = limitedAdapter.verdict(snap: coldPause)
            check("verdict·98% 满电低温不误报暂停[\(l.rawValue)]", fullCold.text == S.vFull.v(l) && fullCold.level == 0, fullCold.text)
        }
        Settings.shared.lang = origLang

        // 3. Notifier 迟滞逻辑
        Settings.shared.notifyLow = true
        Settings.shared.notifyHeat = true
        Settings.shared.heatThreshold = 35
        Settings.shared.notifyFull = true
        Settings.shared.notifyUnplug = false
        Settings.shared.notifyAnomaly = true

        var fired: [(String, String, String)] = []
        Notifier.shared.resetForTesting()
        Notifier.shared.onPostForTest = { title, body, id in fired.append((title, body, id)) }

        var deskSnap = PowerSnapshot()
        deskSnap.hasBattery = false; deskSnap.percent = 0; deskSnap.isPluggedIn = false
        Notifier.shared.evaluate(deskSnap, adapter: nil, lang: .en)
        check("Notifier·台式机无告警", fired.isEmpty, "count=\(fired.count)")

        var batSnap = PowerSnapshot()
        batSnap.hasBattery = true; batSnap.isPluggedIn = false; batSnap.isCharging = false
        batSnap.percent = 20; batSnap.temperature = 30
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·20% 触发一次 low", fired.map(\.2) == ["low"])
        batSnap.percent = 18
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.percent = 22
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·18%/22% 迟滞不重复触发", fired.count == 1)
        batSnap.percent = 26
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.percent = 20
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·>25% 重武装后再次触发 low", fired.map(\.2) == ["low", "low"])

        fired.removeAll()
        batSnap.percent = 10
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.percent = 12
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·10%/12% crit 只触发一次", fired.map(\.2) == ["crit"])
        batSnap.percent = 16
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.percent = 10
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·>15% 重武装后再次触发 crit", fired.map(\.2) == ["crit", "crit"])

        Notifier.shared.resetForTesting()
        fired.removeAll()
        Notifier.shared.onPostForTest = { title, body, id in fired.append((title, body, id)) }
        batSnap.percent = 9
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.percent = 12
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·冷启动<=10%仅发 crit 不双响", fired.map(\.2) == ["crit"])

        fired.removeAll()
        batSnap.percent = 50; batSnap.isPluggedIn = true; batSnap.temperature = 35
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.isPluggedIn = false
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.temperature = nil
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.temperature = 35
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·高温拔电或读不到温度不重置", fired.map(\.2) == ["heat"])
        batSnap.temperature = 31
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        batSnap.temperature = 35
        Notifier.shared.evaluate(batSnap, adapter: nil, lang: .en)
        check("Notifier·降温后高温重武装", fired.map(\.2) == ["heat", "heat"])
        Notifier.shared.resetForTesting()

        // 4. Energy delta
        let e0 = Date()
        check("EnergyDelta·curr<=prev 丢弃", PowerMath.energyDeltaMW(prevNJ: 100, prevAt: e0, currNJ: 100, now: e0.addingTimeInterval(5)) == nil)
        check("EnergyDelta·dt<=0.5 丢弃", PowerMath.energyDeltaMW(prevNJ: 100, prevAt: e0, currNJ: 200_000_000, now: e0.addingTimeInterval(0.4)) == nil)
        near("EnergyDelta·精确毫瓦", PowerMath.energyDeltaMW(prevNJ: 1_000_000_000, prevAt: e0, currNJ: 6_000_000_000, now: e0.addingTimeInterval(5)) ?? -1, 1000.0)

        // 5. HistoryStore 隔离测试 + 并发回归
        let tmpPath = "/tmp/pp_derive_\(UUID().uuidString).db"
        defer {
            try? FileManager.default.removeItem(atPath: tmpPath)
            try? FileManager.default.removeItem(atPath: tmpPath + "-wal")
            try? FileManager.default.removeItem(atPath: tmpPath + "-shm")
        }
        let st1 = HistoryStore.computeSessionStats(rows: [
            (e0, 10.0),
            (e0.addingTimeInterval(5), 10.0),
            (e0.addingTimeInterval(35), 40.0),
        ], now: e0.addingTimeInterval(40))
        near("History·时间加权 avgW", st1.avgW, 1250.0 / 35.0)

        let stGap = HistoryStore.computeSessionStats(rows: [
            (e0, 20.0),
            (e0.addingTimeInterval(30), 20.0),
            (e0.addingTimeInterval(150), 60.0),
        ], now: e0.addingTimeInterval(160))
        near("History·>90s 断档不计入时长", stGap.seconds, 30.0)
        near("History·>90s 断档不计入Wh", stGap.wh, 20.0 * 30.0 / 3600.0)

        let hs = HistoryStore(path: tmpPath)
        hs.open()
        hs.close()
        var seedDb: OpaquePointer?
        if sqlite3_open(tmpPath, &seedDb) == SQLITE_OK, let seedDb {
            let dayMid = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600 * 12).timeIntervalSince1970
            let rowsToInsert: [(Double, Double, Int)] = [
                (dayMid - 86400 - 20, 30.0, 1),
                (dayMid - 86400, 30.0, 1),
                (dayMid - 10, 0.0, 0),
                (dayMid, 50.0, 1),
                (dayMid + 30, 40.0, 1),
                (dayMid + 180, 60.0, 1),
            ]
            for r in rowsToInsert {
                let sql = "INSERT INTO samples(ts,percent,wall,system,battery,charging,temp,adapter_w,adapter_max) VALUES(\(r.0),80,\(r.1),10,\(r.1),\(r.2),30,60,60);"
                sqlite3_exec(seedDb, sql, nil, nil, nil)
            }
            sqlite3_close(seedDb)
        }
        hs.open()
        let sessRows = hs.lastSessionRows()
        check("History·>180s 会话切分", sessRows.count == 3, "count=\(sessRows.count)")
        let dayStats = hs.daily(days: 7)
        near("History·daily 跳变与断档边界", dayStats.last?.wh ?? -1, 40.0 * 30.0 / 3600.0)
        near("History·daily 峰值", dayStats.last?.peakW ?? -1, 60.0)
        hs.close()

        let badStore = HistoryStore(path: "/dev/null/impossible/test.db")
        badStore.open()
        check("History·无效路径安全关闭句柄", !badStore.isOpen)

        var asyncExportEmpty = false
        badStore.exportCSVAsync { res in
            if case .empty = res { asyncExportEmpty = true }
        }
        let expDeadline = Date(timeIntervalSinceNow: 1.5)
        while !asyncExportEmpty && Date() < expDeadline {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        check("History·异步 exportCSVAsync 空库返回 .empty", asyncExportEmpty)

        let concPath = "/tmp/pp_concurrent_\(UUID().uuidString).db"
        defer {
            try? FileManager.default.removeItem(atPath: concPath)
            try? FileManager.default.removeItem(atPath: concPath + "-wal")
            try? FileManager.default.removeItem(atPath: concPath + "-shm")
        }
        let concStore = HistoryStore(path: concPath)
        concStore.open()
        var concDone = 0
        let concBase = Date()
        DispatchQueue.concurrentPerform(iterations: 40) { i in
            if i % 2 == 0 {
                var s = PowerSnapshot()
                s.hasBattery = true; s.isPluggedIn = true; s.isCharging = (i % 4 == 0)
                s.percent = 50 + (i % 40); s.wallW = 20 + Double(i % 25)
                s.systemLoadW = 10; s.batteryW = 10 + Double(i % 15)
                s.timestamp = concBase.addingTimeInterval(Double(i))
                concStore.record(s, adapter: nil)
            } else {
                concStore.loadHistorySummary(days: 7) { _, _, _ in concDone += 1 }
            }
        }
        let concDeadline = Date(timeIntervalSinceNow: 3.0)
        while concDone < 20 && Date() < concDeadline {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        concStore.checkpointSync()
        concStore.close()
        check("History·并发 record/loadHistorySummary/checkpoint", concDone == 20, "done=\(concDone)/20")

        // History 温度 NULL / 0℃ / 零下往返校验
        let tempPath = "/tmp/pp_temp_\(UUID().uuidString).db"
        defer {
            try? FileManager.default.removeItem(atPath: tempPath)
            try? FileManager.default.removeItem(atPath: tempPath + "-wal")
            try? FileManager.default.removeItem(atPath: tempPath + "-shm")
        }
        let tempStore = HistoryStore(path: tempPath)
        tempStore.open()
        let nowT = Date()
        for (idx, tv) in [(0, Optional<Double>.none), (1, Optional(0.0)), (2, Optional(-2.5))] {
            var s = PowerSnapshot()
            s.hasBattery = true; s.isPluggedIn = true; s.isCharging = (idx % 2 == 0)
            s.percent = 50 + idx; s.wallW = 10 + Double(idx) * 5; s.temperature = tv
            s.timestamp = nowT.addingTimeInterval(Double(idx - 2))
            tempStore.record(s, adapter: nil)
        }
        let tRows = tempStore.recent(minutes: 10)
        tempStore.close()
        let tempLabels = tRows.map { row in row.temp.map { String($0) } ?? "nil" }
        check("History·温度 nil/0℃/-2.5℃ 原样落盘读取",
              tRows.count == 3 && tRows[0].temp == nil && tRows[1].temp == 0.0 && tRows[2].temp == -2.5,
              "temps=\(tempLabels)")

        let dsInput = (0..<120).map(Double.init)
        let dsOut = HistoryPanel.downsample(dsInput, maxPoints: 60)
        check("HistoryPanel·downsample 保留首尾", dsOut.count == 60 && dsOut.first == 0 && dsOut.last == 119)

        // 6. WidgetSnapshot & UpdateChecker & 动态面板高度
        var trickle = WidgetSnapshot()
        trickle.hasBattery = true; trickle.charging = true; trickle.plugged = true
        trickle.percent = 100; trickle.batteryW = 0.4; trickle.lang = "en"
        check("Widget·100% 涓流状态为 Full", trickle.stateText == trickle.text.full && trickle.symbolName == "battery.100")

        var deskW = WidgetSnapshot()
        deskW.hasBattery = false; deskW.plugged = true; deskW.draining = false; deskW.lang = "en"; deskW.temp = nil
        check("Widget·台式机状态为 Direct power", deskW.stateText == deskW.text.directPower)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        if let data = try? enc.encode(deskW), let round = try? dec.decode(WidgetSnapshot.self, from: data) {
            check("Widget·JSON 往返保真(含 temp=nil)", round.hasBattery == false && round.plugged == true && round.draining == false && round.temp == nil)
        } else {
            check("Widget·JSON 往返保真(含 temp=nil)", false)
        }
        var coldW = WidgetSnapshot(); coldW.temp = -2.5
        if let data = try? enc.encode(coldW), let round = try? dec.decode(WidgetSnapshot.self, from: data),
           let rt = round.temp, abs(rt - (-2.5)) < 0.01 {
            check("Widget·零下温度往返保真", true)
        } else {
            check("Widget·零下温度往返保真", false)
        }

        check("UpdateChecker·normalizeTag v2.1.8", UpdateChecker.normalizeTag("v2.1.8") == "2.1.8")
        check("UpdateChecker·normalizeTag v2.1.8-dev", UpdateChecker.normalizeTag("v2.1.8-dev") == "2.1.8-dev")
        check("UpdateChecker·normalizeTag V2.2.0", UpdateChecker.normalizeTag("V2.2.0") == "2.2.0")

        let deskSettings = SettingsPanel(hasBattery: false)
        let lapSettings = SettingsPanel(hasBattery: true)
        check("SettingsPanel·台式机紧凑高度", deskSettings.preferredHeight < lapSettings.preferredHeight,
              "desk=\(deskSettings.preferredHeight) lap=\(lapSettings.preferredHeight)")

        let nowPanel = NowPanel()
        nowPanel.refresh(telemetry: TelemetrySnapshot(power: .demoPlugged(), adapter: .demoAdapter()))
        let hPlugged = nowPanel.preferredHeight
        var batOnly = PowerSnapshot.demoPlugged(); batOnly.isPluggedIn = false; batOnly.isCharging = false
        nowPanel.refresh(telemetry: TelemetrySnapshot(power: batOnly, adapter: nil))
        let hUnplugged = nowPanel.preferredHeight
        var deskOnly = PowerSnapshot(); deskOnly.hasBattery = false; deskOnly.isPluggedIn = true; deskOnly.desktopW = 14
        nowPanel.refresh(telemetry: TelemetrySnapshot(power: deskOnly, adapter: nil))
        let hDesk = nowPanel.preferredHeight
        check("NowPanel·动态高度 插电>离电>=台式机", hPlugged > hUnplugged && hUnplugged >= hDesk,
              "plugged=\(hPlugged) unplugged=\(hUnplugged) desk=\(hDesk)")

        // 7. Icon.tinted sourceIn alpha preservation check (dark & light)
        for (apName, label) in [(NSAppearance.Name.darkAqua, "dark"), (.aqua, "light")] {
            if let ap = NSAppearance(named: apName) {
                var maxAlpha: UInt8 = 0
                ap.performAsCurrentDrawingAppearance {
                    if let img = Icon.tinted("checkmark.seal", color: D.tertiary, size: 12),
                       let tiff = img.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff) {
                        for y in 0..<rep.pixelsHigh {
                            for x in 0..<rep.pixelsWide {
                                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                                    let a = UInt8(min(max(c.alphaComponent * 255, 0), 255))
                                    if a > maxAlpha { maxAlpha = a }
                                }
                            }
                        }
                    }
                }
                check("Icon.tinted[\(label)]·tertiary 保留半透明不发黑", maxAlpha > 20 && maxAlpha < 140, "maxAlpha=\(maxAlpha)")
            }
        }

        // 8. 菜单栏离电电池图标颜色回归校验（NSTextAttachment 不吃 isTemplate，深色菜单栏必须是白色、浅色必须是黑色）
        func sampleCenterLuminance(_ img: NSImage) -> Double {
            guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return -1 }
            let cx = rep.pixelsWide / 3, cy = rep.pixelsHigh / 2
            guard let c = rep.colorAt(x: cx, y: cy)?.usingColorSpace(.sRGB) else { return -1 }
            return Double(0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent)
        }
        let darkBatImg = StatusBarController.batteryImage(percent: 99, color: .labelColor, bolt: false, isDark: true)
        let lightBatImg = StatusBarController.batteryImage(percent: 99, color: .labelColor, bolt: false, isDark: false)
        let darkLum = sampleCenterLuminance(darkBatImg)
        let lightLum = sampleCenterLuminance(lightBatImg)
        check("StatusBar·深色菜单栏离电电池为白色", !darkBatImg.isTemplate && darkLum > 0.75, String(format: "lum=%.2f", darkLum))
        check("StatusBar·浅色菜单栏离电电池为黑色", !lightBatImg.isTemplate && lightLum >= 0 && lightLum < 0.25, String(format: "lum=%.2f", lightLum))

        // 9. StatusBadge 垂直居中回归校验（禁止 NSStackView 垂直拉伸 NSTextField 导致文字顶偏）
        let badgeHost = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 32))
        let testBadge = StatusBadge(symbol: "thermometer.medium", text: "29.8℃ · 正常", color: D.green, fontSize: 9.5)
        badgeHost.addSubview(testBadge)
        NSLayoutConstraint.activate([
            testBadge.leadingAnchor.constraint(equalTo: badgeHost.leadingAnchor),
            testBadge.centerYAnchor.constraint(equalTo: badgeHost.centerYAnchor),
        ])
        badgeHost.layoutSubtreeIfNeeded()
        if let row = testBadge.subviews.first as? NSStackView,
           let tf = row.arrangedSubviews.compactMap({ $0 as? NSTextField }).first {
            let tfInBadge = tf.convert(tf.bounds, to: testBadge)
            let notStretched = tf.bounds.height <= tf.intrinsicContentSize.height + 0.5
            let centered = abs(tfInBadge.midY - testBadge.bounds.midY) <= 0.5
            check("StatusBadge·文本不拉伸且垂直居中", notStretched && centered,
                  String(format: "h=%.1f intrinsic=%.1f midY=%.2f badgeMidY=%.2f",
                         tf.bounds.height, tf.intrinsicContentSize.height, tfInBadge.midY, testBadge.bounds.midY))
        } else {
            check("StatusBadge·文本不拉伸且垂直居中", false, "missing stack/label")
        }

        // 10. PopoverController 高度过渡零跳动校验（任意中间高度下顶部导航栏严格锁定 y=0）
        let pc = PopoverController()
        pc.select(1) // MonitorPanel (537pt)
        var topLocked = true
        var badReport = ""
        for midH in [CGFloat(345), 400, 460, 537] {
            pc.container.setFrameSize(NSSize(width: D.width, height: midH))
            pc.container.needsLayout = true
            pc.container.layoutSubtreeIfNeeded()
            let topRect = pc.topChromeFrameInContainer
            let panelOrigin = pc.panels[1].convert(NSPoint.zero, to: pc.container)
            if abs(topRect.minY) > 0.5 || abs(panelOrigin.y - topRect.maxY) > 0.5 {
                topLocked = false
                badReport = "h=\(midH) top=\(topRect) panelY=\(panelOrigin.y)"
                break
            }
        }
        check("Popover·过渡中间高度顶部导航零跳动", topLocked, badReport)

        // 11. 首次点击穿透校验（非 key 窗口下单击导航栏或可点按卡片即可直接生效，无需先点一次聚焦）
        let testTab = TabBar(items: [TabBar.Item(symbol: "cpu", title: S.monitor)])
        let clickCard = Card(content: NSView())
        let plainCard = Card(content: NSView())
        clickCard.onClick = {}
        check("TabBar·首次点击直接响应无需聚焦", testTab.acceptsFirstMouse(for: nil))
        check("Card·可点击卡片首次点击直接响应", clickCard.acceptsFirstMouse(for: nil) && !plainCard.acceptsFirstMouse(for: nil))

        // 12. 语言切换重建后立即回填当前面板（不因 prev==idx 早退闪空）
        let pcLang = PopoverController()
        pcLang.select(0)
        var unpSnap = PowerSnapshot(); unpSnap.hasBattery = true; unpSnap.isPluggedIn = false; unpSnap.batteryW = 10; unpSnap.systemLoadW = 10; unpSnap.percent = 70
        pcLang.refresh(telemetry: TelemetrySnapshot(power: unpSnap, adapter: nil))
        let hBeforeRebuild = pcLang.panels[0].preferredHeight
        pcLang.rebuild()
        let hAfterRebuild = pcLang.panels[0].preferredHeight
        check("Popover·语言重建立即回填当前面板高度", abs(hBeforeRebuild - 212) < 0.5 && abs(hAfterRebuild - 212) < 0.5,
              "before=\(hBeforeRebuild) after=\(hAfterRebuild)")

        // 13. AdapterPanel 无 PD 档位时收紧高度不留空框 + 两行低温结论动态增高
        let ap = AdapterPanel()
        var noPdoAdapter = AdapterInfo(); noPdoAdapter.negotiatedW = 15; noPdoAdapter.maxW = 15; noPdoAdapter.volts = 5; noPdoAdapter.amps = 3; noPdoAdapter.isWireless = true
        var plugSnap = PowerSnapshot(); plugSnap.hasBattery = true; plugSnap.isPluggedIn = true; plugSnap.wallW = 12; plugSnap.systemLoadW = 8; plugSnap.batteryW = 4; plugSnap.isCharging = true
        ap.refresh(telemetry: TelemetrySnapshot(power: plugSnap, adapter: noPdoAdapter))
        let hNoPdo = ap.preferredHeight
        var withPdoAdapter = noPdoAdapter; withPdoAdapter.isWireless = false; withPdoAdapter.pdos = [AdapterPDO(volts: 5, amps: 3), AdapterPDO(volts: 9, amps: 3), AdapterPDO(volts: 20, amps: 3)]
        ap.refresh(telemetry: TelemetrySnapshot(power: plugSnap, adapter: withPdoAdapter))
        let hWithPdo = ap.preferredHeight
        check("AdapterPanel·无PD档位时隐藏档位卡片并收紧高度", hNoPdo < hWithPdo && hNoPdo <= 200,
              "noPdo=\(hNoPdo) withPdo=\(hWithPdo)")
        Settings.shared.lang = .zh
        var coldPlugSnap = plugSnap; coldPlugSnap.thermallyLimited = 1; coldPlugSnap.temperature = 4.8
        ap.refresh(telemetry: TelemetrySnapshot(power: coldPlugSnap, adapter: withPdoAdapter))
        let hColdZh = ap.preferredHeight
        Settings.shared.lang = .en
        var taperSnap = plugSnap; taperSnap.percent = 85
        ap.refresh(telemetry: TelemetrySnapshot(power: taperSnap, adapter: withPdoAdapter))
        let hLongEn = ap.preferredHeight
        check("AdapterPanel·长结论动态预留高度", hColdZh > hWithPdo && hLongEn >= hWithPdo,
              "single=\(hWithPdo) zh=\(hColdZh) en=\(hLongEn)")
        Settings.shared.lang = origLang

        print(fails == 0 ? "全部通过" : "FAIL: \(fails) 项不符")
        exit(fails == 0 ? 0 : 1)
    }

    // MARK: --widget-text

    static func runWidgetText() -> Never {
        for lang in ["zh", "tw", "en"] {
            let t = WText(lang: lang)
            print("--- \(lang) ---")
            print("状态: \(t.charging) / \(t.full) / \(t.pluggedIn) / \(t.discharging) / \(t.assisting) / \(t.directPower)")
            print("档位: \(t.gear(52, 60))  \(t.kitMax(60))  \(t.health("92"))")
            print("功率: \(t.wall(52))  \(t.system(12))")
            print("电池: \(t.into("39.5", t.toFull(64)))")
            print("      \(t.out("6.8", t.rest(182)))")
            print("无电池: \(t.noBattery)   时间: \(t.rest(0)) | \(t.rest(65535)) | \(t.rest(5))")
            var cases: [(String, WidgetSnapshot)] = []
            func mk(_ name: String, _ build: (inout WidgetSnapshot) -> Void) {
                var w = WidgetSnapshot(); w.lang = lang; build(&w); cases.append((name, w))
            }
            mk("充电 87%") { $0.percent = 87; $0.charging = true; $0.plugged = true }
            mk("满电静置") { $0.percent = 100; $0.plugged = true }
            mk("补充供电") { $0.percent = 43; $0.plugged = true; $0.draining = true }
            mk("电池放电") { $0.percent = 62 }
            mk("台式机") { $0.hasBattery = false; $0.plugged = true }
            print("状态映射: " + cases.map { "\($0.0)→\($0.1.stateText)" }.joined(separator: " · "))
        }
        exit(0)
    }

    // MARK: --selftest 离屏渲染与溢出检查

    static func renderPanels(to dir: String) -> Never {
        dbg("boot")
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--dark") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        } else if CommandLine.arguments.contains("--light") {
            NSApp.appearance = NSAppearance(named: .aqua)
        }

        let pc = PopoverController()
        dbg("popover built")

        HistoryStore.shared.open()
        var (power, adapter) = Sampler.shared.sampleOnce()
        if CommandLine.arguments.contains("--supplement") {
            power = .demoSupplement()
            adapter = .demoWeakAdapter()
        } else if CommandLine.arguments.contains("--cold") {
            power = .demoPlugged()
            power.wallW = 8.2
            power.systemLoadW = 6.4
            power.batteryW = 1.8
            power.dcInVolts = 20.1
            power.dcInAmps = 0.41
            power.temperature = 4.8
            power.thermallyLimited = 1
            adapter = .demoAdapter()
        } else if CommandLine.arguments.contains("--plugged") {
            power = .demoPlugged()
            adapter = .demoAdapter()
        }
        if CommandLine.arguments.contains("--nobattery") {
            power = PowerSnapshot()
            power.hasBattery = false
            power.isPluggedIn = true
            let reading = SMCPower.systemWattsReading()
            let dw = reading?.watts ?? 0
            power.desktopW = dw
            power.desktopSource = reading?.key ?? "PSTR"
            power.wallW = dw
            power.systemLoadW = dw
            adapter = nil
        }

        _ = Sampler.shared.systemOnce()
        var prevEnergy: [Int32: (nj: UInt64, at: Date)] = [:]
        _ = Sampler.sampleProcessEnergy(prev: &prevEnergy)
        Thread.sleep(forTimeInterval: 1.5)
        let stats = Sampler.shared.systemOnce()
        let energy = Sampler.sampleProcessEnergy(prev: &prevEnergy)
        let telemetry = TelemetrySnapshot(power: power, adapter: adapter, stats: stats, energy: energy, curve: [])

        print("battery: \(power.percent)% charging=\(power.isCharging) plugged=\(power.isPluggedIn)")
        let tempText = power.temperature.map { String(format: "%.1fC", $0) } ?? "—"
        print(String(format: "power: wall=%.1fW system=%.1fW battery=%.1fW temp=%@",
                     power.wallW, power.systemUsageW, power.batteryW, tempText))
        print(String(format: "health: %.1f%% cycles=%d design=%dmAh actual=%dmAh",
                     power.healthPercent, power.cycleCount, power.designCapacity, power.fullCapacity))
        print(String(format: "sys: cpu=%.0f%% gpu=%.0f%% mem=%.1f/%.0fGB pressure=%d",
                     stats.cpu, stats.gpu, stats.memUsedGB, stats.memTotalGB, stats.pressure))
        if let a = adapter {
            print(String(format: "adapter: negotiated=%.0fW max=%.0fW %.0fV %.1fA pdos=%d",
                         a.negotiatedW, a.maxW, a.volts, a.amps, a.pdos.count))
            print("adapter-name: \(a.name.isEmpty ? "(none)" : a.name) / desc=\(a.adapterDescription)")
            print("verdict: \(a.verdict(snap: power).text)")
        } else {
            print("adapter: none")
        }
        print("energy: " + energy.prefix(3).map { "\($0.name)(\($0.processCount)) \(Int($0.milliwatts))mW" }.joined(separator: ", "))

        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        pc.setHasBattery(power.hasBattery)

        func render(_ tag: String) {
            var overflowReport: [(Int, [String])] = []
            for i in pc.visibleTabs {
                pc.select(i)
                pc.refresh(telemetry: telemetry)
                if let hp = pc.panels[i] as? HistoryPanel {
                    let deadline = Date(timeIntervalSinceNow: 0.5)
                    while hp.isLoadingHistory && Date() < deadline {
                        RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
                    }
                    RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
                }
                let size = NSSize(width: D.width, height: pc.panelsHeight(i))
                pc.container.setFrameSize(size)
                pc.container.needsLayout = true
                pc.container.layoutSubtreeIfNeeded()
                let issues = auditOverflow(pc.panels[i])
                if !issues.isEmpty { overflowReport.append((i, issues)) }
                if let rep = pc.container.bitmapImageRepForCachingDisplay(in: pc.container.bounds) {
                    pc.container.cacheDisplay(in: pc.container.bounds, to: rep)
                    if let data = rep.representation(using: .png, properties: [:]) {
                        let prefix = CommandLine.arguments.contains("--dark") ? "dark-" : "light-"
                        let path = "\(dir)/\(prefix)\(tag)-\(i).png"
                        try? data.write(to: URL(fileURLWithPath: path))
                    }
                }
            }
            print("[render] \(tag) container.subviews=\(pc.container.subviews.count)")
            for (i, issues) in overflowReport {
                print("  ⚠️ panel\(i) overflow \(issues.count):")
                issues.prefix(6).forEach { print("     \($0)") }
            }
        }

        let originalLang = Settings.shared.lang
        defer { Settings.shared.lang = originalLang }
        for lang in Lang.allCases {
            Settings.shared.lang = lang
            pc.rebuild()
            render(lang.rawValue)
        }

        Settings.shared.lang = Lang.allCases[0]
        pc.rebuild()
        let before = pc.container.subviews.count
        for _ in 0..<6 { pc.rebuild() }
        print("[rebuild] 7 次重建后 container.subviews \(before) -> \(pc.container.subviews.count)（应相等）")
        render("final")
        print("wrote panels to \(dir)")
        dbg("done")
        exit(0)
    }

    // MARK: --statusbar 菜单栏像素级离屏渲染

    static func renderStatusBar(to dir: String) -> Never {
        let isDark = CommandLine.arguments.contains("--dark")
        NSApp.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let ap = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance.currentDrawing()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        if CommandLine.arguments.contains("--nobattery") {
            let watts = SMCPower.systemWatts()
            let demos: [String] = (watts.map { [String(format: "%.0f W", $0)] } ?? []) + ["7%", "38%", "86%"]
            for labelText in demos {
                var plug: NSImage?
                ap.performAsCurrentDrawingAppearance {
                    plug = Icon.tinted("powerplug.fill", color: .labelColor, size: 13)
                }
                let t = NSMutableAttributedString()
                if let plug {
                    let att = NSTextAttachment()
                    att.image = plug
                    t.append(NSAttributedString(attachment: att))
                }
                t.append(NSAttributedString(string: labelText, attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                    .foregroundColor: NSColor.labelColor,
                ]))
                let sz = t.size()
                let W = Int(ceil(sz.width)) + 12, H = 22
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W * 2, pixelsHigh: H * 2,
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                 isPlanar: false, colorSpaceName: .deviceRGB,
                                                 bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                rep.size = NSSize(width: W, height: H)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                ap.performAsCurrentDrawingAppearance {
                    if !CommandLine.arguments.contains("--alpha") {
                        (isDark ? NSColor.black : NSColor(white: 0.94, alpha: 1)).setFill()
                        NSRect(x: 0, y: 0, width: W, height: H).fill()
                    }
                    t.draw(at: NSPoint(x: 6, y: (CGFloat(H) - sz.height) / 2 + 1))
                }
                NSGraphicsContext.restoreGraphicsState()
                if let data = rep.representation(using: .png, properties: [:]) {
                    let safe = labelText.replacingOccurrences(of: " ", with: "")
                    try? data.write(to: URL(fileURLWithPath: dir + "/status-desktop-\(safe).png"))
                }
                print("[status] desktop-\(labelText) size=\(sz)")
            }
            exit(0)
        }

        let cases: [(String, Int, Double, Bool, Bool)] = [
            ("87-52w", 87, 52, true, true),
            ("45-12w", 45, 12, true, true),
            ("100-0w", 100, 0, false, false),
        ]
        for (name, pct, w, ch, plug) in cases {
            let color: NSColor = ch ? .systemGreen : (plug ? .systemPurple : .labelColor)
            let img = StatusBarController.cachedBatteryImage(percent: pct, color: color, bolt: ch, isDark: isDark)
            let title = StatusBarController.statusTitle(percent: pct, watts: w, charging: ch,
                                                        plugged: plug, mode: .pctAndW, image: img)
            let sz = title.size()
            let W = Int(ceil(sz.width)) + 12, H = 22
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W * 2, pixelsHigh: H * 2,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                             isPlanar: false, colorSpaceName: .deviceRGB,
                                             bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = NSSize(width: W, height: H)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            ap.performAsCurrentDrawingAppearance {
                if !CommandLine.arguments.contains("--alpha") {
                    (isDark ? NSColor.black : NSColor(white: 0.94, alpha: 1)).setFill()
                    NSRect(x: 0, y: 0, width: W, height: H).fill()
                }
                title.draw(at: NSPoint(x: 6, y: (CGFloat(H) - sz.height) / 2 + 1))
            }
            NSGraphicsContext.restoreGraphicsState()
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: dir + "/status-\(name).png"))
            }
            print("[status] \(name) textSize=\(sz) imageSize=\(img.size)")
        }
        exit(0)
    }
}
