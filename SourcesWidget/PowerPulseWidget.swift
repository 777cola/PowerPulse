import SwiftUI
import WidgetKit

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        var s = WidgetSnapshot()
        s.percent = 72; s.charging = true; s.plugged = true
        s.wallW = 48; s.systemW = 9; s.batteryW = 39
        s.adapterW = 60; s.adapterMax = 60; s.temp = 33.5
        s.timeToFull = 64; s.health = 92.9
        return Entry(date: Date(), snap: s)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), snap: .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let entry = Entry(date: Date(), snap: .load())
        // 主 app 在状态变化时会主动 reload；这里兜底每 5 分钟一次
        let next = Calendar.current.date(byAdding: .minute, value: 5, to: Date()) ?? Date().addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - 视图

struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    @Environment(\.colorScheme) private var scheme

    private var s: WidgetSnapshot { entry.snap }

    /// 台式机没有电池，任何 0% 都是假的
    private var percentText: String { s.hasBattery ? "\(s.percent)" : "—" }

    private var accent: Color {
        if !s.hasBattery { return .blue }
        if s.charging && s.percent >= 100 && s.batteryW < 1 { return .purple }
        if s.charging { return .green }
        if s.plugged && s.draining { return .orange }
        if s.plugged { return .purple }
        return s.percent < 10 ? .red : .primary
    }

    var body: some View {
        Group {
            switch family {
            case .systemMedium: medium
            default: small
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: s.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent)
                Text(s.stateText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            if s.hasBattery {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(percentText)
                        .font(.system(size: 40, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("%")
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(s.systemW > 0.2 ? "\(Int(s.systemW.rounded()))" : "—")
                        .font(.system(size: 40, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    if s.systemW > 0.2 {
                        Text("W")
                            .font(.system(size: 15, weight: .regular, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            if s.hasBattery {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(accent)
                    Text("\(Int(s.plugged ? s.wallW.rounded() : s.systemW.rounded())) W")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                    Spacer(minLength: 0)
                    Text(s.plugged ? s.text.gear(Int(s.adapterW), Int(s.adapterMax)) : s.text.rest(s.timeToEmpty))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(s.text.noBattery)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: s.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(accent)
                Text(s.stateText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                if s.hasBattery {
                    Text(s.plugged ? s.text.kitMax(Int(s.adapterMax)) : s.text.health(String(format: "%.0f", s.health)))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if s.hasBattery {
                    Text(percentText)
                        .font(.system(size: 34, weight: .light, design: .rounded))
                        .monospacedDigit()
                    Text("%")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(.secondary)
                } else {
                    Text(s.systemW > 0.2 ? "\(Int(s.systemW.rounded()))" : "—")
                        .font(.system(size: 34, weight: .light, design: .rounded))
                        .monospacedDigit()
                    if s.systemW > 0.2 {
                        Text("W")
                            .font(.system(size: 14, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if s.hasBattery {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(s.text.wall(Int(s.wallW.rounded())))
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                        Text(s.text.system(Int(s.systemW.rounded())))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(s.systemW > 0.2 ? s.text.system(Int(s.systemW.rounded())) : "—")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            // 电量条（台式机没有）
            if s.hasBattery {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous).fill(Color.primary.opacity(0.09))
                        Capsule(style: .continuous).fill(accent.opacity(0.75))
                            .frame(width: max(geo.size.width * CGFloat(min(max(s.percent, 0), 100)) / 100, 4))
                    }
                }
                .frame(height: 6)
            }
            HStack(spacing: 4) {
                Text(batteryLine)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                if let temp = s.temp {
                    Text(String(format: "%.1f ℃", temp))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// 电池这一行：在充就说充进去多少，在放就说放出来多少，再加上剩余时间
    private var batteryLine: String {
        guard s.hasBattery else { return s.text.noBattery }
        let w = String(format: "%.1f", s.batteryW)
        if s.charging && !(s.percent >= 100 && s.batteryW < 1) {
            return s.text.into(w, s.text.toFull(s.timeToFull))
        }
        if s.plugged && !s.draining {
            return s.percent >= 99 ? s.text.full : s.text.pluggedIn
        }
        return s.text.out(w, s.text.rest(s.timeToEmpty))
    }
}

// MARK: - Widget
// 多个 @Widget 放在一个 bundle 里；这是 SwiftUI 只有装了 Xcode 才能编译的原因。

struct PowerPulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PowerPulseWidget", provider: Provider()) { entry in
            WidgetView(entry: entry)
                .containerBackground(.regularMaterial, for: .widget)
        }
        .configurationDisplayName("PowerPulse")
        .description(LocalizedStringResource("widget.description", defaultValue: "Battery level, live wattage, and charger tiers"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct PowerPulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        PowerPulseWidget()
    }
}
