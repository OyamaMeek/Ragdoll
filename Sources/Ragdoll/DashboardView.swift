import SwiftUI
import RagdollCore

struct DashboardView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var showSessions: () -> Void
    @State private var budget = ""
    @State private var heatmapYear = Calendar.current.component(.year, from: Date())
    @State private var hoveredDay: Date?
    @State private var useDeepSeekOffPeakRate = false
    @State private var hoveringDeepSeek = false

    private var hasActiveFilter: Bool { !model.project.isEmpty || model.source != "all" }

    var body: some View {
        let stats = model.dashboard
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                telemetryStrip(stats)
                if model.settings.showWeeklyBudget == true {
                    weeklyBudgetCard(stats)
                }
                heatmapCard(stats)
                HStack(alignment: .top, spacing: 18) {
                    projectsCard(stats)
                    recentSessionsCard
                }
                Text("成本按当前价格表估算，不代表实际账单。未知价格、不同服务层级、长上下文和缓存时长可能影响结果。")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
            .padding(28)
            .frame(maxWidth: 1420, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(RagdollTheme.canvas)
        .onAppear {
            budget = model.settings.weeklyBudget.map { String($0) } ?? ""
            model.heatmapFilter = nil
            model.query = ""
            do { try model.reload() } catch { model.error = error.localizedDescription }
        }
        .onChange(of: heatmapYear) { hoveredDay = nil }
        .onChange(of: model.project) { hoveredDay = nil }
        .onChange(of: model.source) { hoveredDay = nil }
        .onDisappear { hoveredDay = nil }
        .navigationTitle("首页")
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("活动概览")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Text(Date.now.formatted(.dateTime.year().month().day().weekday()))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                if hasActiveFilter {
                    Button("清除筛选") {
                        model.project = ""
                        model.source = "all"
                    }
                    .buttonStyle(.borderless)
                    .font(.callout)
                    .foregroundStyle(RagdollTheme.accent)
                }
                Picker("项目", selection: $model.project) {
                    Text("全部项目").tag("")
                    ForEach(model.projects, id: \.self) { Text(URL(fileURLWithPath: $0).lastPathComponent).tag($0) }
                }
                .labelsHidden()
                .frame(width: 164)
                Picker("来源", selection: $model.source) {
                    Text("全部来源").tag("all")
                    ForEach(["codex", "claude", "dsh", "antigravity", "desktop", "acp"], id: \.self) { Text(sourceName($0)).tag($0) }
                }
                .labelsHidden()
                .frame(width: 158)
            }
        }
    }

    private func telemetryStrip(_ stats: Dashboard) -> some View {
        HStack(spacing: 14) {
            Card(padding: 0, cornerRadius: 14) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("估算总成本")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            if stats.events > 0 && stats.pricedEvents == stats.events {
                                StatusTag(text: "全量定价", tint: RagdollTheme.positive)
                            }
                        }
                        Text(stats.pricedEvents > 0 ? money(stats.cost) : "未知")
                            .font(.system(size: 30, weight: .semibold))
                            .tracking(-0.6)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Text("\(stats.pricedEvents.formatted())/\(stats.events.formatted()) 条用量已定价")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider().padding(.vertical, 16)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("总 Token")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(compact(stats.tokens))
                            .font(.system(size: 25, weight: .semibold))
                            .tracking(-0.4)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Text(stats.missingUsageSessions > 0 ? "\(stats.missingUsageSessions) 个会话缺少用量" : "全部会话均含用量")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Divider().padding(.vertical, 16)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("已索引会话")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(stats.sessions.formatted())
                            .font(.system(size: 25, weight: .semibold))
                            .tracking(-0.4)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Text("\(stats.events.formatted()) 条用量记录")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(20)
                    .frame(maxWidth: 220, alignment: .leading)
                }
            }

            deepSeekEstimatorTile(stats)
                .frame(width: 292)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func deepSeekEstimatorTile(_ stats: Dashboard) -> some View {
        let cost = useDeepSeekOffPeakRate ? stats.deepSeekFlashOffPeakCostCNY : stats.deepSeekFlashPeakCostCNY
        let estimate = stats.events > 0 ? "约 \(cost.formatted(.currency(code: "CNY")))" : "暂无用量"
        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 1.0)) {
                useDeepSeekOffPeakRate.toggle()
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("DeepSeek V4.1 Flash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        ratePill("峰价", active: !useDeepSeekOffPeakRate)
                        ratePill("谷价", active: useDeepSeekOffPeakRate)
                    }
                    .padding(2)
                    .background(RagdollTheme.recessed, in: Capsule())
                }
                Text(estimate)
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.4)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
                HStack(spacing: 5) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .medium))
                    Text(useDeepSeekOffPeakRate ? "人民币谷价参考，点击切回峰价" : "人民币峰价参考，点击切换谷价")
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(hoveringDeepSeek ? RagdollTheme.accent.opacity(0.45) : RagdollTheme.border, lineWidth: hoveringDeepSeek ? 1 : 0.75)
            )
            .shadow(color: RagdollTheme.shadow, radius: 6, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(InteractivePressStyle())
        .onHover { hoveringDeepSeek = $0 }
        .accessibilityHint(useDeepSeekOffPeakRate ? "切换到峰价" : "切换到谷价")
    }

    private func ratePill(_ label: String, active: Bool) -> some View {
        Text(label)
            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
            .foregroundStyle(active ? Color.white : .secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(active ? RagdollTheme.accent : .clear, in: Capsule())
    }

    private func weeklyBudgetCard(_ stats: Dashboard) -> some View {
        let ratio = model.settings.weeklyBudget.flatMap { $0 > 0 ? stats.weeklyCost / $0 : nil }
        let barTint = stats.alert == "exceeded" ? RagdollTheme.danger : stats.alert == "warning" ? RagdollTheme.warning : RagdollTheme.accent
        return Card(padding: 18, cornerRadius: 14) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("每周预算").font(.system(size: 14, weight: .semibold))
                        if stats.alert == "exceeded" {
                            StatusTag(text: "已达到预算", tint: RagdollTheme.danger)
                        } else if stats.alert == "warning" {
                            StatusTag(text: "超过 80%", tint: RagdollTheme.warning)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(model.settings.weeklyBudget.map { "\(money(stats.weeklyCost)) / \(money($0))" } ?? "尚未设置预算")
                            .font(.system(size: 19, weight: .semibold))
                            .monospacedDigit()
                        if let ratio {
                            Text(formatPercent(ratio))
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(barTint)
                        }
                    }
                    Text("滚动 168 小时，仅计可定价用量，80% 与 100% 提醒")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                if let ratio {
                    MeterBar(ratio: ratio, tint: barTint, height: 7)
                        .frame(maxWidth: 220)
                }
                HStack(spacing: 8) {
                    TextField("预算 USD", text: $budget)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 108)
                    Button("保存") { saveBudget() }
                    if model.settings.weeklyBudget != nil {
                        Button("清除") {
                            model.settings.weeklyBudget = nil
                            budget = ""
                            model.persistSettings()
                        }
                    }
                }
            }
        }
    }

    private func heatmapCard(_ stats: Dashboard) -> some View {
        let years = activityYears(stats)
        return Card(padding: 20, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Token 活跃度")
                            .font(.system(size: 15, weight: .semibold))
                        Text(heatmapYear == Calendar.current.component(.year, from: Date()) ? "过去一年" : "\(String(heatmapYear)) 年")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(years, id: \.self) { year in
                            let selected = heatmapYear == year
                            Button {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 1.0)) {
                                    heatmapYear = year
                                }
                            } label: {
                                Text(String(year))
                                    .font(.system(size: 12, weight: selected ? .semibold : .medium).monospacedDigit())
                                    .foregroundStyle(selected ? Color.white : .secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(selected ? RagdollTheme.accent : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(String(year)) 年热力图")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(3)
                    .background(RagdollTheme.recessed, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                heatmap(stats).zIndex(1)

                HStack {
                    Text("按本地日期统计，点击任意方格查看当天会话")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 4) {
                        Text("少")
                        ForEach(0..<5) { level in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(activityColor(level))
                                .frame(width: 11, height: 11)
                        }
                        Text("多")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Token 用量由少到多，共五级")
                }
            }
        }
    }

    private func projectsCard(_ stats: Dashboard) -> some View {
        let topProjects = Array(stats.projects.prefix(8))
        let maxTokens = Double(max(stats.projects.first?.tokens ?? 1, 1))
        let totalTokens = Double(max(stats.tokens, 1))
        return Card(padding: 20, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("项目活动").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if !stats.projects.isEmpty {
                        Text("\(stats.projects.count) 个项目")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                if topProjects.isEmpty {
                    empty("尚无项目记录", icon: "folder")
                } else {
                    VStack(spacing: 4) {
                        ForEach(topProjects) { project in
                            Button {
                                model.project = project.id
                                showSessions()
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(RagdollTheme.accent.opacity(0.85))
                                        Text(project.id.isEmpty ? "未关联项目" : URL(fileURLWithPath: project.id).lastPathComponent)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .lineLimit(1)
                                        Spacer(minLength: 8)
                                        Text(compact(project.tokens))
                                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                        Text(project.pricedEvents > 0 ? money(project.cost) : "未知")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .frame(minWidth: 56, alignment: .trailing)
                                    }
                                    MeterBar(ratio: Double(project.tokens) / maxTokens, tint: RagdollTheme.accent, height: 4.5)
                                    HStack {
                                        Text("\(project.sessions) 个会话")
                                        Spacer()
                                        if stats.tokens > 0 {
                                            Text("占总用量 \(formatPercent(Double(project.tokens) / totalTokens))")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .hoverRow(cornerRadius: 8)
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(InteractivePressStyle(scale: 0.992))
                        }
                    }
                    .padding(.horizontal, -10)
                }
            }
        }
    }

    private var recentSessionsCard: some View {
        Card(padding: 20, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("最近会话").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button("全部") { showSessions() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(RagdollTheme.accent)
                }
                if model.filtered.isEmpty {
                    empty("等待本地会话", icon: "tray")
                } else {
                    VStack(spacing: 4) {
                        ForEach(Array(model.filtered.prefix(6))) { session in
                            let effectiveSource = session.nativeSource ?? session.source
                            Button {
                                model.select(session.id)
                                showSessions()
                            } label: {
                                HStack(alignment: .center, spacing: 10) {
                                    Circle()
                                        .fill(RagdollTheme.sourceColor(effectiveSource))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(session.title)
                                            .font(.system(size: 13.5, weight: .medium))
                                            .lineLimit(1)
                                        HStack(spacing: 8) {
                                            Text(sourceName(effectiveSource))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            Text(session.projectName)
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                            if !session.usage.isEmpty {
                                                Text(compact(session.tokens))
                                                    .font(.caption.monospacedDigit())
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 8)
                                    Text(recentSessionDateLabel(Date(timeIntervalSince1970: session.updated / 1000)))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .hoverRow(cornerRadius: 8)
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(InteractivePressStyle(scale: 0.992))
                        }
                    }
                    .padding(.horizontal, -10)
                }
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "externaldrive.badge.checkmark")
                        .font(.system(size: 12))
                        .foregroundStyle(model.archivePublishPending ? RagdollTheme.accent : .secondary)
                    Text(model.archiveStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if model.archivePublishPending {
                        StatusTag(text: "待提交", tint: RagdollTheme.accent)
                    }
                }
            }
        }
    }

    func saveBudget() {
        guard let value = Double(budget), value.isFinite, value > 0 else {
            model.error = "请输入大于零的预算金额"
            return
        }
        model.settings.weeklyBudget = value
        model.persistSettings()
    }

    func heatmap(_ stats: Dashboard) -> some View {
        let weeks = Analytics.heatmapWeeks(year: heatmapYear)
        let maximum = max(weeks.flatMap { $0 }.compactMap { $0 }.map { stats.dailyTokens[$0, default: 0] }.max() ?? 0, 1)
        return GeometryReader { geometry in
            let size = max(10, min(18, (geometry.size.width - 42) / CGFloat(max(weeks.count, 1)) - 4))
            ScrollView(.horizontal) {
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow {
                        Color.clear.frame(width: 32, height: 18)
                        ForEach(weeks.indices, id: \.self) { week in
                            let dates = weeks[week].compactMap { $0 }
                            let month = dates.first { Calendar.current.component(.day, from: $0) == 1 } ?? (week == 0 ? dates.first : nil)
                            Text(month.map { $0.formatted(.dateTime.month(.abbreviated)) } ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize()
                                .frame(width: size, alignment: .leading)
                        }
                    }
                    ForEach(0..<7) { day in
                        GridRow {
                            Text([1: "周一", 3: "周三", 5: "周五"][day] ?? "")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: size, alignment: .leading)
                            ForEach(weeks.indices, id: \.self) { week in
                                if let date = weeks[week][day] {
                                    let value = stats.dailyTokens[date, default: 0]
                                    let level = value == 0 ? 0 : min(4, Int(ceil(4 * Double(value) / Double(maximum))))
                                    let isHovered = hoveredDay == date
                                    Button {
                                        model.heatmapFilter = date
                                        showSessions()
                                    } label: {
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .fill(activityColor(level))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .stroke(isHovered ? Color.primary.opacity(0.65) : .clear, lineWidth: 1.25)
                                            )
                                            .frame(width: size, height: size)
                                    }
                                    .buttonStyle(.plain)
                                    .onHover { hovering in
                                        if hovering { hoveredDay = date }
                                        else if hoveredDay == date { hoveredDay = nil }
                                    }
                                    .anchorPreference(key: ActivityCellAnchor.self, value: .bounds) { hoveredDay == date ? $0 : nil }
                                    .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted))，\(value) Token，查看当天会话")
                                } else {
                                    Color.clear.frame(width: size, height: size).accessibilityHidden(true)
                                }
                            }
                        }
                    }
                }
            }
            .onScrollPhaseChange { _, _ in hoveredDay = nil }
            .overlayPreferenceValue(ActivityCellAnchor.self) { anchor in
                GeometryReader { proxy in
                    if let anchor, let date = hoveredDay {
                        let cell = proxy[anchor]
                        ActivityTooltip(date: date, tokens: stats.dailyTokens[date, default: 0])
                            .fixedSize()
                            .offset(x: min(max(cell.midX - 96, 0), max(proxy.size.width - 196, 0)), y: cell.maxY + 8)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .frame(height: 180)
    }

    func activityYears(_ stats: Dashboard) -> [Int] {
        Array(Set(stats.dailyTokens.keys.map { Calendar.current.component(.year, from: $0) } + [Calendar.current.component(.year, from: Date()), heatmapYear])).sorted(by: >)
    }

    func activityColor(_ level: Int) -> Color {
        if level == 0 { return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.05) }
        let greens = [
            Color(red: 33 / 255, green: 110 / 255, blue: 57 / 255),
            Color(red: 56 / 255, green: 150 / 255, blue: 75 / 255),
            Color(red: 101 / 255, green: 190 / 255, blue: 103 / 255),
            Color(red: 155 / 255, green: 233 / 255, blue: 168 / 255)
        ]
        return greens[level - 1]
    }

    func empty(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 110)
    }
}

func recentSessionDateLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
    if calendar.isDate(date, inSameDayAs: now) { return "今天" }
    let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
    if calendar.isDate(date, inSameDayAs: yesterday) { return "昨日" }
    if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) { return "本周" }
    if calendar.isDate(date, equalTo: now, toGranularity: .month) { return "本月" }
    return date.formatted(Date.FormatStyle(date: .numeric, time: .omitted, locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone))
}

private struct ActivityCellAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = nextValue() ?? value }
}

struct ActivityTooltip: View {
    let date: Date
    let tokens: Int
    var dateText: String { date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN"))) }
    var tokenText: String { "\(tokens.formatted(.number.notation(.compactName).locale(Locale(identifier: "zh_CN")))) 个 Token" }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(dateText)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(tokenText)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
        }
        .frame(width: 172, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(RagdollTheme.borderStrong, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
