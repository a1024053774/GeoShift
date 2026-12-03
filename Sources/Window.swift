import AppKit
import SwiftUI

// The command-line SDK exposes SwiftUI.State as a macro but does not ship its
// SwiftUIMacros plugin, so state uses the public SwiftUICore property-wrapper
// spelling. Remove these aliases once the command-line tools include that plugin.
private typealias TextState = SwiftUICore.State<String>
private typealias FlagState = SwiftUICore.State<Bool>

extension MainPanel {
    var title: String {
        switch self {
        case .overview: "概览"
        case .location: "系统定位"
        case .timeZone: "时区"
        case .appearance: "外观"
        case .menuBar: "菜单栏"
        case .general: "通用"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .location: "mappin.and.ellipse"
        case .timeZone: "globe"
        case .appearance: "circle.lefthalf.filled"
        case .menuBar: "menubar.rectangle"
        case .general: "gearshape"
        }
    }
}

extension View {
    /// The one card surface used across the window, so every page reads as one family.
    func cardBackground(cornerRadius: CGFloat = 12) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.quinary))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
    }
}

struct DongbaWindow: View {
    @ObservedObject var controller: AppDelegate
    @ObservedObject var location: LocationModel

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<MainPanel?>(
                get: { controller.activePanel },
                set: { if let panel = $0 { controller.activePanel = panel } }
            )) {
                Section {
                    ForEach([MainPanel.overview, .location, .timeZone, .appearance], id: \.self) { panel in
                        NavigationLink(value: panel) { Label(panel.title, systemImage: panel.symbol) }
                    }
                }
                Section("设置") {
                    ForEach([MainPanel.menuBar, .general], id: \.self) { panel in
                        NavigationLink(value: panel) { Label(panel.title, systemImage: panel.symbol) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            page.navigationTitle(controller.activePanel.title)
        }
    }

    @ViewBuilder private var page: some View {
        switch controller.activePanel {
        case .overview: OverviewPage(controller: controller, location: location)
        case .location: LocationPane(model: location)
        case .timeZone: TimeZonePage(controller: controller)
        case .appearance: AppearancePage(controller: controller)
        case .menuBar: MenuBarPage(controller: controller)
        case .general: GeneralPage(controller: controller)
        }
    }
}

// MARK: - Overview

private struct OverviewPage: View {
    @ObservedObject var controller: AppDelegate
    @ObservedObject var location: LocationModel

    var body: some View {
        let now = Date()
        let actual = ZonePreference.actualTimeZone()
        let system = TimeZone.current
        let coordinate = ZoneLocation.resolved(for: actual, at: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    ClockCard(role: "实际时区", symbol: "location.fill", zone: actual, now: now, note: nil, badge: nil)
                    ClockCard(
                        role: "伪装时区",
                        symbol: "theatermasks.fill",
                        zone: system,
                        now: now,
                        note: relationText(ChinaClock.dayShift(at: now, shown: system, reference: actual)),
                        badge: ChinaClock.lagText(actual: actual, disguise: system, at: now)
                    )
                }
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Label("今日外观", systemImage: controller.currentAppearance == .light ? "sun.max.fill" : "moon.fill")
                            .font(.headline)
                        Text(controller.appearanceControl == .automatic ? "自动（日出日落）" : "手动\(controller.appearanceControl.label)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(controller.appearanceDescription).font(.callout).foregroundStyle(.secondary)
                    }
                    DayTimelineBar(timeline: SolarDay.timeline(on: now, timeZone: actual, coordinate: coordinate), now: now, zone: actual)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground()
                LocationCard(controller: controller, location: location)
                if let error = controller.settingsError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(24)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
    }

    private func relationText(_ shift: Int) -> String? {
        switch shift {
        case 0: nil
        case -1: "前一天"
        case 1: "后一天"
        default: shift < 0 ? "前 \(-shift) 天" : "后 \(shift) 天"
        }
    }
}

private struct ClockCard: View {
    let role: String
    let symbol: String
    let zone: TimeZone
    let now: Date
    let note: String?
    let badge: String?

    var body: some View {
        let choice = ZoneCatalog.choice(identifier: zone.identifier, at: now)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(role, systemImage: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let badge { Pill(text: badge, tint: .orange) }
            }
            Text(ChinaClock.timeText(at: now, timeZone: zone))
                .font(.system(size: 46, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .padding(.top, 2)
            Text([ChinaClock.dateText(at: now, timeZone: zone), note].compactMap { $0 }.joined(separator: " · "))
                .font(.body.weight(.medium))
            Text("\(choice.place) · \(choice.offset)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

private struct LocationCard: View {
    @ObservedObject var controller: AppDelegate
    @ObservedObject var location: LocationModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 28))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("系统定位").font(.headline)
                    if location.busy { Pill(text: "处理中", tint: .blue) }
                    else if location.hasError { Pill(text: "需要处理", tint: .orange) }
                    else if location.verified { Pill(text: "已核验", tint: .green) }
                }
                if location.hasError {
                    Text(location.message).font(.callout).foregroundStyle(.secondary)
                } else if let point = location.currentLocation {
                    Text(String(format: "%.6f, %.6f", locale: Locale(identifier: "en_US_POSIX"), point.coordinate.latitude, point.coordinate.longitude))
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } else {
                    Text("等待定位读数…").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("打开地图") { controller.activePanel = .location }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

private struct Pill: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .foregroundStyle(tint)
            .background(tint.opacity(0.15), in: Capsule())
    }
}

/// A 24-hour bar in the actual time zone: light and dark spans, sunrise and sunset above, hours below.
private struct DayTimelineBar: View {
    let timeline: DayTimeline
    let now: Date
    let zone: TimeZone

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                ForEach(Array(timeline.marks.enumerated()), id: \.offset) { _, mark in
                    Text("\(mark.appearance == .light ? "日出" : "日落") \(ChinaClock.timeText(at: mark.date, timeZone: zone))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: clamped(geometry.size.width * mark.fraction, width: geometry.size.width, margin: 40),
                                  y: geometry.size.height / 2)
                }
            }
            .frame(height: 16)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    ForEach(Array(timeline.segments.enumerated()), id: \.offset) { _, segment in
                        Rectangle()
                            .fill(segment.appearance == .light ? Color.orange.opacity(0.45) : Color.indigo.opacity(0.5))
                            .frame(width: max(geometry.size.width * (segment.end - segment.start), 0), height: 12)
                            .offset(x: geometry.size.width * segment.start)
                    }
                }
                .frame(width: geometry.size.width, height: 12, alignment: .leading)
                .clipShape(Capsule())
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: 3, height: 22)
                        .offset(x: geometry.size.width * timeline.fraction(of: now) - 1.5)
                        .help("现在 \(ChinaClock.timeText(at: now, timeZone: zone))")
                }
                .frame(height: geometry.size.height)
            }
            .frame(height: 22)
            GeometryReader { geometry in
                ForEach(timeline.ticks, id: \.hour) { tick in
                    Text("\(tick.hour):00")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                        .position(x: clamped(geometry.size.width * tick.fraction, width: geometry.size.width, margin: 16),
                                  y: geometry.size.height / 2)
                }
            }
            .frame(height: 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(timeline.marks.map {
            "\($0.appearance == .light ? "日出" : "日落") \(ChinaClock.timeText(at: $0.date, timeZone: zone))"
        }.joined(separator: "，"))
    }

    private func clamped(_ x: Double, width: Double, margin: Double) -> Double {
        min(max(x, margin), max(width - margin, margin))
    }
}

// MARK: - Time zones

private struct TimeZonePage: View {
    @ObservedObject var controller: AppDelegate

    var body: some View {
        let now = Date()
        let actual = ZonePreference.actualTimeZone()
        let system = TimeZone.current
        let groups = controller.availableZones
        Form {
            Section {
                ZoneRow(zone: actual, now: now, groups: groups) { controller.changeActualZone($0) }
            } header: {
                Text("实际时区")
            } footer: {
                Text("菜单栏时钟和自动外观按这个时区计算，不改 Mac 的系统时区和定位。")
            }
            Section {
                ZoneRow(zone: system, now: now, groups: groups) { controller.changeSystemZone($0) }
            } header: {
                Text("伪装时区")
            } footer: {
                Text("即 Mac 的系统时区，系统时钟会跟着改。确认后需要输入管理员密码。")
            }
            Section("对照") {
                LabeledContent("实际", value: ChinaClock.zoneLine(at: now, timeZone: actual))
                LabeledContent("伪装", value: ChinaClock.zoneLine(at: now, timeZone: system))
                LabeledContent("时差", value: ChinaClock.lagText(actual: actual, disguise: system, at: now).map { "伪装\($0)" } ?? "没有时差")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ZoneRow: View {
    let zone: TimeZone
    let now: Date
    let groups: [ZoneGroup]
    let onPick: (String) -> Void
    @FlagState private var picking = false

    var body: some View {
        let choice = ZoneCatalog.choice(identifier: zone.identifier, at: now)
        LabeledContent {
            Button {
                picking = true
            } label: {
                Label("更改…", systemImage: "magnifyingglass")
            }
            .popover(isPresented: $picking, arrowEdge: .bottom) {
                ZoneSearchList(selected: zone.identifier, groups: groups) { identifier in
                    picking = false
                    // Let the popover close before the confirmation alert opens.
                    DispatchQueue.main.async { onPick(identifier) }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(choice.place)  \(choice.offset)").font(.body.weight(.medium))
                Text(ZoneCatalog.localizedName(for: zone.identifier) ?? zone.identifier)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ZoneSearchList: View {
    let selected: String
    let groups: [ZoneGroup]
    let onPick: (String) -> Void
    @TextState private var query = ""

    var body: some View {
        let shown = ZoneCatalog.filter(groups, query: query)
        VStack(spacing: 0) {
            // The popover inherits the grouped form's environment, which would right-align
            // a titled field; hide the label and align the text explicitly.
            TextField("搜索时区", text: $query, prompt: Text("搜索城市或时区，例如 纽约、Tokyo"))
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .textFieldStyle(.roundedBorder)
                .padding(12)
            Divider()
            if shown.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    List {
                        ForEach(shown, id: \.key) { group in
                            Section(group.title) {
                                ForEach(group.zones, id: \.identifier) { zone in
                                    Button {
                                        onPick(zone.identifier)
                                    } label: {
                                        ZoneSearchRow(zone: zone, selected: zone.identifier == selected)
                                    }
                                    .buttonStyle(.plain)
                                    .id(zone.identifier)
                                }
                            }
                        }
                    }
                    .listStyle(.inset)
                    .onAppear { proxy.scrollTo(selected, anchor: .center) }
                }
            }
        }
        .frame(width: 360, height: 440)
    }
}

private struct ZoneSearchRow: View {
    let zone: ZoneChoice
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(zone.place)
                if let local = ZoneCatalog.localizedName(for: zone.identifier) {
                    Text(local).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(zone.offset).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Image(systemName: "checkmark")
                .foregroundStyle(.tint)
                .opacity(selected ? 1 : 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @ObservedObject var controller: AppDelegate

    var body: some View {
        let now = Date()
        let actual = ZonePreference.actualTimeZone()
        let coordinate = ZoneLocation.resolved(for: actual, at: now)
        let place = ZoneCatalog.choice(identifier: actual.identifier, at: now).place
        let automatic = controller.appearanceControl == .automatic
        let system = controller.systemAppearance
        let target = controller.currentAppearance
        Form {
            Section {
                Picker("外观模式", selection: Binding(
                    get: { controller.appearanceControl },
                    set: { controller.selectAppearanceControl($0) }
                )) {
                    ForEach(AppearanceControl.allCases) { control in Text(control.label).tag(control) }
                }
                .pickerStyle(.segmented)
                LabeledContent("当前", value: system.label)
                if let problem = controller.appearanceError
                    ?? (system == target ? nil : "系统外观是\(system.label)，按设置应为\(target.label)。") {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                LabeledContent("下次切换", value: automatic ? controller.appearanceDescription : "手动模式不自动切换")
            } footer: {
                Text("自动模式按实际时区城市的日出日落切换，城市坐标来自系统的 zone.tab。")
            }
            Section("今天 · \(place)") {
                DayTimelineBar(timeline: SolarDay.timeline(on: now, timeZone: actual, coordinate: coordinate), now: now, zone: actual)
                    .padding(.vertical, 6)
                LabeledContent("城市坐标", value: String(format: "%.2f, %.2f", coordinate.latitude, coordinate.longitude))
            }
            Section {
                LabeledContent {
                    Button("打开自动化设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("系统权限")
                        Text("切换外观需要允许 GeoShift 控制「系统事件」。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Menu bar

private struct MenuBarPage: View {
    @ObservedObject var controller: AppDelegate

    var body: some View {
        let now = Date()
        let actual = ZonePreference.actualTimeZone()
        let system = TimeZone.current
        let appearance = controller.currentAppearance
        let selected = controller.menuBarStyle
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        Spacer(minLength: 0)
                        Image(systemName: "wifi")
                        Image(systemName: "battery.75percent")
                        MenuBarSample(
                            style: selected,
                            text: ChinaClock.menuBarText(style: selected, at: now, actual: actual, system: system),
                            appearance: appearance
                        )
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1))
                        Text(ChinaClock.zoneLine(at: now, timeZone: system)).monospacedDigit()
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(.bar, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text("高亮处是 GeoShift，右边是系统时钟（伪装时区）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } header: {
                Text("预览")
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(MenuBarStyle.allCases) { style in
                        StyleOption(
                            style: style,
                            text: ChinaClock.menuBarText(style: style, at: now, actual: actual, system: system),
                            appearance: appearance,
                            selected: style == selected
                        ) {
                            controller.selectMenuBarStyle(style)
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("样式")
            } footer: {
                Text("紧凑样式里的 +1 或 −1 表示实际时区已是系统时钟的后一天或前一天，同一天时不显示。完整的日期、星期和城市在下拉菜单第一行和悬停提示里。")
            }
        }
        .formStyle(.grouped)
    }
}

/// A SwiftUI stand-in for the status item, used for previews only.
private struct MenuBarSample: View {
    let style: MenuBarStyle
    let text: MenuBarText
    let appearance: DayAppearance

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: appearance == .light ? "sun.max" : "moon")
            switch style {
            case .compact, .full:
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(text.time)
                    if let badge = text.dayBadge {
                        Text(badge).font(.system(size: 9, weight: .semibold)).baselineOffset(5)
                    }
                }
            case .twoLine:
                VStack(spacing: -1) {
                    Text(text.caption ?? "").font(.system(size: 9, weight: .medium))
                    Text(text.time).font(.system(size: 11, weight: .semibold))
                }
            case .iconOnly:
                EmptyView()
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }
}

private struct StyleOption: View {
    let style: MenuBarStyle
    let text: MenuBarText
    let appearance: DayAppearance
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                MenuBarSample(style: style, text: text, appearance: appearance)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(.bar, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                HStack(spacing: 6) {
                    Text(style.label).font(.headline)
                    if style == .compact {
                        Text("默认").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                }
                Text(style.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.08) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(style.label)，\(style.detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - General

private struct GeneralPage: View {
    @ObservedObject var controller: AppDelegate

    var body: some View {
        Form {
            Section {
                Toggle("登录时启动 GeoShift", isOn: Binding(
                    get: { controller.loginEnabled },
                    set: { controller.setLoginEnabled($0) }
                ))
            } footer: {
                Text("关闭窗口后 GeoShift 仍留在菜单栏，可从菜单栏或按 ⌘O 重新打开窗口。")
            }
            if let error = controller.settingsError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            Section("关于") {
                LabeledContent("版本", value: version)
                LabeledContent("地名搜索", value: "OpenStreetMap Nominatim")
                Link("OpenStreetMap 版权与许可", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
            }
            Section {
                Button("退出 GeoShift", role: .destructive) { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
