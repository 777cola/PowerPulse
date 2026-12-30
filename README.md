<div align="center">

<img src="docs/img/appicon.png" width="84" alt="PowerPulse">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/wordmark-dark.png">
  <img src="docs/img/wordmark-light.png" width="200" alt="PowerPulse">
</picture>

<br>

<b>菜单栏里，看清每一瓦。</b>

<sub>macOS 14+ · Apple Silicon · 纯 AppKit · 无第三方依赖</sub>

<br><br>

<p>
  <a href="https://powerpulse.qijunhao.xyz"><b>官网</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/777cola/PowerPulse/releases"><b>下载</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/777cola/PowerPulse/issues"><b>反馈</b></a>
</p>

<p>
  <img src="https://img.shields.io/github/v/release/777cola/PowerPulse?label=&style=flat-square&color=1A4B8C" alt="release">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-1A4B8C?style=flat-square" alt="macOS 14+">
  <img src="https://img.shields.io/badge/MIT-E86C00?style=flat-square" alt="MIT">
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/readme-flow-dark.png">
  <img src="docs/img/readme-flow-light.png" width="640" alt="功率流">
</picture>

</div>

实时采样，将墙插输出、系统功耗和电池充放拆开显示。

## 安装

```bash
curl -fsSL https://powerpulse.qijunhao.xyz/install.sh | bash
```

这条命令会查最新版本、下载压缩包、解压到 `/Applications` 并直接启动，后续升级重跑同一条即可。终端下载不带 `com.apple.quarantine` 隔离标记，首次打开不会被 Gatekeeper 拦住。如果从浏览器下载压缩包，见下方[打不开怎么办](#打不开怎么办)。

## 三个数始终对得上

PowerPulse 每秒直接读取一次硬件传感器，把整机供电拆成三个独立的数：

| 项目 | 读数来源 | 含义 |
|---|---|---|
| **墙插** | SMC `PDTR`（`VD0R × ID0R` 实时直流输入，回退 `SystemPowerIn` 或 `系统 + 电池`） | 充电器实际输进机器的功率 |
| **系统** | 插电时取同拍 `PDTR − B0W`（回退 `PSTR` 或 `SystemLoad`），离电等于电池输出 | CPU、GPU、屏幕和内存等整机负载消耗的功率 |
| **电池** | 1 Hz SMC `B0AC × B0AV` 直接物理检流（回退 `PDTR − PSTR` 或 `BatteryData`） | 充电时充入电池，放电或补电时输出，满电静置为 0 |

**墙插 = 系统 + 电池。** 墙插和电池都直接取自 1 Hz 物理检流，避开了 SMC `PSTR` 约 1 秒的固件管线延迟和系统电池信息 30 到 60 秒的慢刷新，三路同系数平滑并带状态防抖，负载波动时三个数依然对得上。

## 颜色说明

不用打开面板，看菜单栏里电池图标的颜色就能判断当前的供电状态：

| 菜单栏电池颜色 | 状态 | 说明 |
|---|---|---|
| **绿色加闪电** | 正在充电 | 插着电源且电量未满，电流确实往电池里充，右侧显示墙插实时功率 |
| **紫色** | 插电直供 / 已充满 | 充到 100% 进入涓流维护，或开启优化电池充电暂停充入，整机完全由墙插供电 |
| **橙色** | 电池补充供电 | 插着充电器但是输出不够整机负载，像是用 18 W 或 30 W 充电头跑高负载时，电池反向补缺口 |
| **白色 / 黑色** | 离电正常（≥ 10%） | 拔电正常使用，随菜单栏壁纸明暗自动切换黑白，右侧显示整机放电功率 |
| **红色** | 低电量（< 10%） | 拔电且电量降到 10% 以下才变红，10% 到 20% 之间保持黑白原色 |

功率流面板里的四条色带保持同一套语义：**紫色**是墙插输入（无电池台式机也用紫色表示整机供电），**蓝色**是系统功耗，**绿色**是电池充入，**橙色**是电池放电与补充供电。

## 五个面板

导航栏固定在弹窗顶部，切换面板时按钮位置不动，底边平滑伸缩。点击菜单栏展开后窗口立刻获得焦点，单击就能切页面，也可以用键盘快捷键 `1`–`5` 切换、`⌘,` 进设置、`Esc` 关闭弹窗。

| 面板 | 看什么 |
|---|---|
| **功率流** | 墙插、系统、电池三路实时流向，四张核心瓦数卡，以及底部可点击直达充电器页的取电进度条 |
| **系统监控** | CPU / GPU / 内存压力，电池健康度、循环次数与当前温度（悬停看 mAh 容量），近 5 分钟功耗曲线，以及按 `.app` 与常见系统服务归并的耗电排行 |
| **充电历史** | 最近一次充电的充入量（Wh）、平均与峰值功率、时长，近 7 天柱状图，以及后台异步 CSV 导出 |
| **充电器** | 墙插取电占套装上限的实时负载比例，实时电压 / 实时电流 / 协商上限三张卡片，完整 PD 档位表，以及跑不满的原因说明 |
| **设置** | 采样间隔、历史保留、五类带防抖的通知开关、菜单栏四种显示模式、三语切换与开机自启 |

<table>
<tr>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/img/readme-monitor-dark.png"><img src="docs/img/readme-monitor-light.png" width="270" alt="系统监控"></picture><br><sub>系统监控</sub></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/img/readme-history-dark.png"><img src="docs/img/readme-history-light.png" width="270" alt="充电历史"></picture><br><sub>充电历史</sub></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/img/readme-adapter-dark.png"><img src="docs/img/readme-adapter-light.png" width="270" alt="充电器"></picture><br><sub>充电器</sub></td>
</tr>
</table>

## 充电器体检

插上电源之后，充电器面板直接读出当前供电组合的真实状态：

- **实时负载**，用当前墙插取电除以充电器套装上限，不再停在永远 100% 的静态档位占比
- **实时电参数**，直接读取 SMC 的 `VD0R` 与 `ID0R` 显示实时电压电流，协商上限低于充电头最大能力时用橙色标出
- **完整 PD 档位**，列出 `UsbHvcMenu` 上报的 5V / 9V / 12V / 15V / 20V 档位表，高亮当前运行的那一档
- **原因判断**，结合电量、温度与系统慢充标记直接给出结论，像是后段涓流、温控限流或者线材拖后腿等等

macOS 不对外暴露线材的 e-marker 芯片信息，因此只能通过「充电头档位表上限 vs 实际协商档位」来判断是不是线材限制了功率。

## 自身资源占用

用来测功耗的小工具自己不能太费电：

| 状态 | CPU | 内存 |
|---|---|---|
| 弹窗关闭（常驻） | **0.4%** | 20 MB |
| 系统监控 / 历史 / 充电器 / 设置 | 0.4–0.8% | 62–74 MB |
| 功率流（带动画） | 2–3.5% | 126 MB |

关闭弹窗时功率流动画会立刻停下来，菜单栏图标按电量、颜色和明暗做缓存，息屏后采样自动降到 15 秒一次，保住充电记录的同时尽量省电。功率流动画打开时系统会为窗口保留合成缓存，如果习惯长期挂在菜单栏看数字，看完切到静态页或直接合上弹窗即可。

## 数据都在本机

平时完全在本地运行，不建账号，不上传数据，也没有遥测，只有在设置里手动点「检查更新」时才会请求一次 GitHub Releases 查版本号。

- 历史库：`~/Library/Application Support/PowerPulse/history.db`（SQLite + WAL，默认保留 30 天）
- 偏好配置：`~/Library/Preferences/com.autumnpants.powerpulse.plist`
- 小组件快照：App Group 容器，未签名运行时回退到 `Application Support`

卸载方式：退出 App，删掉 `/Applications/PowerPulse.app` 以及上面对应的本地数据目录即可。

## 打不开怎么办

发布包使用 ad-hoc 签名，没有 Apple 公证，通过浏览器下载的压缩包首次打开会被系统拦一次：

1. **系统设置**：双击提示无法验证后，打开「系统设置 → 隐私与安全性」拉到底部点「仍要打开」。macOS 15 起右键打开已无法绕过，只能走这里。
2. **终端移除隔离标记**：执行 `xattr -dr com.apple.quarantine /Applications/PowerPulse.app`，执行一次即可。
3. **一行脚本安装**：直接用最上方 `curl` 命令安装，不会带隔离标记。

未公证的原因是 Developer ID 证书需要每年 99 美元的付费开发者账号。如果你有自己的证书，构建时传入 `IDENTITY="Developer ID Application: ..." NOTARY_PROFILE=powerpulse ./build_app.sh` 即可打出正式签名并公证的包。

## 已知限制

| 限制 | 说明 |
|---|---|
| **Intel Mac** | 预编译包仅含 arm64，Intel 机型可修改 `build_app.sh` 里的 `-target` 自行编译 |
| **iPhone 电池** | 读取需要 `libimobiledevice`，当前版本未集成 |
| **线材 e-marker** | macOS 不暴露该字段，只能通过协商档位与充电头上限差值推断 |
| **台式机** | Mac Studio / mini / Pro 没有 `AppleSmartBattery`，整机功率直接向 SMC 读取（`PSTR` / `PDTR`，无需 root），读不到时自动回退显示 CPU 占用，同时隐藏历史与充电器页 |

<details>
<summary><b>从源码构建</b></summary>

<br>

需要 macOS 14+ 和命令行工具（`xcode-select --install`），不需要 Xcode 工程，也没有 CocoaPods 或 SPM 依赖：

```bash
git clone https://github.com/777cola/PowerPulse.git
cd PowerPulse
./build_app.sh      # 产出 PowerPulse.app，小组件已打进 PlugIns/
open PowerPulse.app
```

本机编译出来的 App 不带隔离标记，可以直接双击打开。

</details>

<details>
<summary><b>数据从哪来</b></summary>

<br>

| 数据 | 来源 |
|---|---|
| 墙插功率 | AppleSMC `PDTR`（`VD0R × ID0R` 实时直流输入），回退 `SystemPowerIn` 或 `系统 + 电池` |
| 电池功率、循环次数、温度 | 1 Hz SMC `B0AC × B0AV` 物理检流（回退 `PDTR − PSTR` 或 `AppleSmartBattery`），温度读 `AppleSmartBatteryPack.BatteryData` 或 `TB0T` |
| 充电器协商档位与 PD 表 | IOKit `AdapterDetails`、`UsbHvcMenu`，实时电压电流取 SMC `VD0R` 与 `ID0R` |
| 系统 / 整机功率 | 笔记本插电取同拍 `PDTR − B0W`（回退 `PSTR` 或 `SystemLoad`），台式机取 `PSTR` / `PDTR` |
| 进程能耗 | `rusage_info_v6` 的 `ri_energy_nj` 相邻差分，结合 `proc_pidpath` 归并到父级 `.app`，不需要 root |
| 系统负载 | `host_statistics`、`IOAccelerator`、`kern.memorystatus_vm_pressure_level` |

全部读取系统寄存器与内核接口，没有估算拟合。

</details>

<details>
<summary><b>项目结构与自检</b></summary>

<br>

```
Sources/
  main.swift                应用生命周期编排、弹窗聚焦与 CLI 入口
  DesignSystem.swift        设计常量、同心圆角公式与连续曲率超椭圆路径
  Localization.swift        简体 / 繁體 / English 三语文案与格式化
  Settings.swift            UserDefaults 持久化与通知名
  Models.swift              PowerSnapshot / AdapterInfo / TelemetrySnapshot 数据模型
  PowerMath.swift           纯函数功率守恒、平滑防抖、电量与应用级能耗聚合
  SMCPower.swift            AppleSMC 1 Hz 功率读取（PDTR / PSTR / VD0R / ID0R / B0AC×B0AV）
  Sampler.swift             单队列串行采样器与 5 分钟环形缓冲
  History.swift             SQLite + WAL 存储、时间加权统计与异步 CSV 导出
  Services.swift            通知迟滞防抖、开机自启、更新检查与插拔监听
  WidgetBridge.swift        小组件快照节流推送
  Components.swift          同心连续圆角卡片、GroupedCard、StatusBadge、顶部滑块 TabBar
  Charts.swift              平滑折线图、7 天柱状图与进度条
  FlowView.swift            功率流视图（静态层缓存 + 30fps 粒子层 + 减弱动态适配）
  PanelNow.swift            功率流首页（可点击充电器条与动态高度）
  PanelMonitor.swift        系统监控页（负载与内存压力、电池健康/循环/温度、5 分钟曲线、应用耗电排行）
  PanelHistory.swift        充电历史页（进行中状态标记与异步 CSV 导出）
  PanelAdapter.swift        充电器页（实时负载、实时电压/电流/协商上限三卡、PD 档位表）
  PanelSettings.swift       设置页（系统设置风格分组卡片与登录项同步）
  PopoverController.swift   顶对齐零跳动弹窗骨架、外观强同步与键盘快捷键
  StatusBarController.swift 菜单栏状态项与深浅色自适应电池图标
  SelfTest.swift            163 项核心单测、离屏渲染与布局溢出巡检
SourcesWidget/
  WidgetSnapshot.swift      主程序与小组件共享快照
  PowerPulseWidget.swift    WidgetKit 时间线与视图
```

主程序内置离屏渲染与无界面测试，改完代码可直接用命令回归验证：

```bash
./PowerPulse.app/Contents/MacOS/PowerPulse --derive-test                  # 163 项核心单测与布局回归
./PowerPulse.app/Contents/MacOS/PowerPulse --selftest /tmp/pp --dark --plugged
./PowerPulse.app/Contents/MacOS/PowerPulse --selftest /tmp/pp --dark --supplement
./PowerPulse.app/Contents/MacOS/PowerPulse --selftest /tmp/pp --dark --nobattery
./PowerPulse.app/Contents/MacOS/PowerPulse --export                       # 验证 CSV 导出
./PowerPulse.app/Contents/MacOS/PowerPulse --smc-probe                    # 列出 SMC 电源相关键
```

</details>

## 变更

| 版本 | 内容 |
|---|---|
| **3.0.2** | 修低温下充电器页报「电池温度偏高」并补齐整条低温链路（#3：电池 4.8 ℃ 时系统监控显示正常、充电器页却报偏高）：温度模型改用可选值，支持 0 ℃ 及零下补码读数，历史库与小组件同步兼容，系统监控页补齐 10 ℃ 以下蓝色「偏低」状态，充电器页限充结论按低于 15 ℃ 偏低、35 ℃ 及以上偏高、常温区间或读不到温度给中性温控三路区分，并补上低温拒充暂停提示与长结论动态高度适配，核心自检扩充至 163 项 |
| **3.0.0** | 按职责拆分为 22 个模块并重构界面与取数：导航栏固定到顶部，切换面板平滑缩放、展开即聚焦单击直切，全量改用递进式同心圆角与连续曲率超椭圆，电池健康/循环/温度整合进系统监控，耗电排行按 `.app` 与常见系统服务归并并自动换算 `mW/W`，充电器页改用实时负载与实时电压/电流/协商上限三栏卡，低电量红标阈值改为 `< 10%`。同时修掉 2.1.8 及以前的四类问题（#2：低电量重复弹窗、英文切充电器页闪退、macOS 27 深浅色发白、耗电排行空白），并改为 1 Hz SMC `PDTR` / `B0AC×B0AV` 直接检流加迟滞防抖，解决满电波动跳色与深色菜单栏离电图标发黑 |
| **2.1.8** | 修长时间运行后瓦数卡在旧值（#1：充电器显示 8W、界面挂 22W、重启 App 才恢复）：SMC 的「上次好读数」原来无限沿用，现在只留 3 秒，句柄失效后自动重开，后台待久了被 App Nap 压慢采样时唤醒重置，打开面板先真读一次 |
| **2.1.7** | 修充电方向反了：插着电、电流明明往电池里灌，系统报 `IsCharging=0`，界面画成「电池输出」，改为按电流正负判方向。墙插不再显示适配器合约值，改成「系统 + 电池」恒等，挡掉遥测 `uint64` 回绕与负 `PSTR` |
| **2.1.6** | 台式机支持功率流动画，隐藏无电池机型永远为空的「充电历史」「充电器」两页 |
| **2.1.5** | 修合盖休眠导致「累计充入」虚高（超过 90 秒断档不积分），拔电后保留最近一次充电曲线，修采样间隔修改不生效与换包登录项自愈 |
| **2.1.4** | 修快充时报 0 W：改问 SMC 的 `PDTR` / `PSTR` 和顶层 `BatteryPower`，插电时系统功耗取残差 |
| **2.1.3** | 小组件同步切换语言并识别补充供电状态，历史库改为变化写入（一天约 3000 行），修升级后短暂显示 0% |
| **2.1.2** | 状态卡改为状态加电量大字，补充供电汇流线改弧线，体检结论直接给功率缺口，高温提醒覆盖离电场景 |
| **2.1.1** | 区分充电、补充供电、离电三种功率流向，挡掉系统 65535 哨兵值导致的异常充满时间 |
| **2.1.0** | 新增台式机支持，修菜单栏双图标与 100% 仍报剩余充满时间，系统监控补 5 分钟时间刻度 |
| **2.0.0** | 纯 AppKit 重写，新增充电器识别、体检结论、SQLite 历史、通知、桌面小组件与三语界面 |
| **1.0.x** | SwiftUI 初版，基础电量与功率显示 |

## License

MIT © AutumnPants

---

<div align="center">

<h2>PowerPulse <sub>English</sub></h2>

<b>Every watt, right in the menu bar.</b>

<sub>macOS 14+ · Apple Silicon · pure AppKit · no dependencies</sub>

<br><br>

<p>
  <a href="https://powerpulse.qijunhao.xyz/en/"><b>Website</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/777cola/PowerPulse/releases"><b>Download</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/777cola/PowerPulse/issues"><b>Feedback</b></a>
</p>

</div>

Live sampling that separates wall output, system draw, and battery flow.

### Install

```bash
curl -fsSL https://powerpulse.qijunhao.xyz/install.sh | bash
```

Fetches the latest release, unpacks it into `/Applications`, and launches it. Re-run to upgrade. Downloads via `curl` carry no `com.apple.quarantine` flag, so Gatekeeper never blocks launch.

### Three numbers that always reconcile

| | Reading | Meaning |
|---|---|---|
| **Wall** | SMC `PDTR` (live `VD0R × ID0R` DC-in, fallback `SystemPowerIn` or `System + Battery`) | Power actually delivered into the Mac by the charger |
| **System** | Same-tick `PDTR − B0W` when plugged in (fallback `PSTR` or `SystemLoad`); equals battery draw unplugged | Power consumed by CPU, GPU, display, and memory |
| **Battery** | 1 Hz SMC `B0AC × B0AV` direct shunt (fallback `PDTR − PSTR` or `BatteryData`) | Positive while charging, negative while discharging or assisting, 0 at idle |

**Wall = System + Battery.** Both wall and battery readings come from direct 1 Hz shunts (avoiding SMC `PSTR`'s ~1 s pipeline lag and 30–60 s IOKit polling) with shared smoothing and state hysteresis so brief load spikes never trigger false color switches.

### Color guide

| Menu bar battery color | State | Meaning |
|---|---|---|
| **Green + bolt** | Charging | Plugged in with positive net current entering the battery alongside live wall draw |
| **Purple** | Full / Direct power | At 100% trickle maintenance or paused by Optimized Charging; wall power runs the whole Mac |
| **Orange** | Battery assisting | Plugged in, but system draw exceeds adapter capacity (such as an 18 W or 30 W charger under load) |
| **White / Black** | On battery (≥ 10%) | Adapts automatically to dark or light menu bar backgrounds next to live discharge watts |
| **Red** | Low battery (< 10%) | Turns red strictly below 10% while unplugged |

Power Flow bands match the same palette: **Purple** for wall input (and direct mains on desktop Macs), **Blue** for system draw, **Green** for battery charging, and **Orange** for discharging or assisting.

### Panels

Navigation stays pinned at the top so buttons never jump between panels of different heights. Opening from the menu bar focuses the popover immediately so tabs switch on the first click, or use `1`–`5`, `⌘,`, and `Esc`.

| Panel | Shows |
|---|---|
| **Power Flow** | Live routing between wall, system, and battery, four wattage cards, and a clickable bottom charger bar |
| **System** | CPU / GPU / memory pressure, battery health, cycles, and temperature (hover for mAh), 5-minute power curve, and app-grouped energy ranking |
| **History** | Latest session Wh, average/peak watts, duration, 7-day bars, and background CSV export |
| **Adapter** | Live wall load against kit capacity, real-time voltage, current, and negotiated cap cards, full PD tier table, and slow-charge verdict |
| **Settings** | Sampling interval, retention, five hysteresis alerts, four menu bar styles, language, and native Login Items |

### Overhead

| State | CPU | Memory |
|---|---|---|
| Popover closed | **0.4%** | 20 MB |
| Static panel | 0.4–0.8% | 62–74 MB |
| Power Flow (animated) | 2–3.5% | 126 MB |

Animations stop the moment the popover closes, menu bar icons are cached by state, and screen sleep drops polling to 15 s.

### Privacy

Runs locally with no account, cloud sync, or telemetry, contacting GitHub only when you click Check for Updates.

- `~/Library/Application Support/PowerPulse/history.db`
- `~/Library/Preferences/com.autumnpants.powerpulse.plist`

Uninstall by quitting the app and deleting `/Applications/PowerPulse.app` along with those two paths.

### Gatekeeper

Ad-hoc signed, **not notarized**. Browser downloads are blocked once by macOS: use the `curl` command above, open **System Settings → Privacy & Security → Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/PowerPulse.app`.

Notarization requires a paid Apple Developer account (USD 99/yr). With one: `IDENTITY="Developer ID Application: ..." NOTARY_PROFILE=powerpulse ./build_app.sh`.

### Known limits

| Limit | Note |
|---|---|
| **Intel Mac** | Prebuilt binary is arm64 only; adjust `-target` in `build_app.sh` to build for Intel |
| **iPhone battery** | Requires `libimobiledevice`, not included |
| **Cable e-marker** | Not exposed by macOS; inferred by comparing negotiated gear against adapter max |
| **Desktops** | No `AppleSmartBattery`; whole-system draw comes from SMC (`PSTR` / `PDTR`, no root), falling back to CPU load |

<details>
<summary><b>Build from source</b></summary>

<br>

```bash
git clone https://github.com/777cola/PowerPulse.git
cd PowerPulse && ./build_app.sh && open PowerPulse.app
```

No Xcode project or package manager required. Headless checks:

```bash
./PowerPulse.app/Contents/MacOS/PowerPulse --derive-test
./PowerPulse.app/Contents/MacOS/PowerPulse --selftest /tmp/pp --dark --plugged
./PowerPulse.app/Contents/MacOS/PowerPulse --export
```

</details>

### License

MIT © AutumnPants
