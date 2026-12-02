import SwiftUI
import AppKit
import RagdollCore

struct SessionUsageView: View {
    @EnvironmentObject var model: AppModel
    @State private var copiedField: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            searchBar
            if let day = model.heatmapFilter {
                HStack(spacing: 8) {
                    StatusTag(text: day.formatted(date: .abbreviated, time: .omitted), tint: RagdollTheme.accent)
                    Text("仅显示当天有记录的会话")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("清除日期筛选") { model.heatmapFilter = nil }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(RagdollTheme.accent)
                }
            }
            HSplitView {
                sessionList
                    .frame(minWidth: 280, idealWidth: 340, maxWidth: 440)
                detailPane
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(28)
        .background(RagdollTheme.canvas)
        .navigationTitle("会话用量")
        .onChange(of: model.query) { _, _ in
            do { try model.reload() } catch { model.error = error.localizedDescription }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("会话用量")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Text("\(model.filtered.count) 个会话")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                Picker("来源", selection: $model.source) {
                    Text("全部来源").tag("all")
                    ForEach(Array(Set(model.sessions.map(\.source))).sorted(), id: \.self) { Text(sourceName($0)).tag($0) }
                }
                .labelsHidden()
                .frame(width: 158)
                Picker("项目", selection: $model.project) {
                    Text("全部项目").tag("")
                    ForEach(model.projects, id: \.self) { Text(URL(fileURLWithPath: $0).lastPathComponent).tag($0) }
                }
                .labelsHidden()
                .frame(width: 164)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            TextField("搜索会话名称、项目或会话 ID", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
            if !model.query.isEmpty {
                Button {
                    model.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(RagdollTheme.border, lineWidth: 0.75)
        )
    }

    private var sessionList: some View {
        List(selection: $model.selectedID) {
            ForEach(model.filtered) { session in
                let effectiveSource = session.nativeSource ?? session.source
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 6) {
                        Text(session.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .lineLimit(2)
                        Spacer(minLength: 6)
                        Text(recentSessionDateLabel(Date(timeIntervalSince1970: session.updated / 1000)))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                    }
                    HStack(spacing: 6) {
                        SourceBadge(source: effectiveSource, compact: true)
                        Text(session.projectName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(session.usage.isEmpty ? "用量未知" : compact(session.tokens))
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(session.usage.isEmpty ? .tertiary : .secondary)
                    }
                }
                .padding(.vertical, 5)
                .tag(session.id)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(RagdollTheme.border, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.trailing, 6)
    }

    @ViewBuilder private var detailPane: some View {
        Group {
            if let session = model.filtered.first(where: { $0.id == model.selectedID }) {
                details(session)
            } else {
                ContentUnavailableView("选择会话查看 Token 明细", systemImage: "chart.bar.doc.horizontal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(RagdollTheme.border, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.leading, 6)
    }

    private func details(_ session: Session) -> some View {
        let effectiveSource = session.nativeSource ?? session.source
        let breakdown = TokenBreakdown(usage: session.usage)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        SourceBadge(source: effectiveSource)
                        Text("更新于 \(Date(timeIntervalSince1970: session.updated / 1000).formatted())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(session.title)
                        .font(.system(size: 20, weight: .bold))
                        .tracking(-0.3)
                        .textSelection(.enabled)

                    VStack(alignment: .leading, spacing: 6) {
                        metaRow(label: "项目", value: session.project.isEmpty ? "未关联项目" : session.project, copyKey: "project-\(session.id)")
                        metaRow(label: "标识", value: session.nativeID, copyKey: "id-\(session.id)")
                    }
                    .padding(12)
                    .background(RagdollTheme.recessed.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(session.usage.isEmpty ? "用量未知" : "\(session.tokens.formatted()) Token")
                            .font(.system(size: 26, weight: .semibold))
                            .tracking(-0.4)
                            .monospacedDigit()
                        Spacer()
                        if breakdown.cacheRead > 0 {
                            StatusTag(text: "缓存读取 \(formatPercent(breakdown.cacheReadShare))", tint: RagdollTheme.positive)
                        }
                    }

                    TokenBreakdownBar(breakdown: breakdown, height: 8)

                    HStack(spacing: 10) {
                        breakdownCell("输入", count: breakdown.input, share: breakdown.share(of: breakdown.input), color: RagdollTheme.tokenInput)
                        breakdownCell("输出", count: breakdown.output, share: breakdown.share(of: breakdown.output), color: RagdollTheme.tokenOutput)
                        breakdownCell("缓存读取", count: breakdown.cacheRead, share: breakdown.share(of: breakdown.cacheRead), color: RagdollTheme.tokenCacheRead)
                        breakdownCell("缓存写入", count: breakdown.cacheWrite, share: breakdown.share(of: breakdown.cacheWrite), color: RagdollTheme.tokenCacheWrite)
                    }
                }
                .padding(16)
                .background(RagdollTheme.recessed.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(RagdollTheme.border, lineWidth: 0.75)
                )

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("用量记录").font(.system(size: 14.5, weight: .semibold))
                        Spacer()
                        Text("\(session.usage.count) 条")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(session.usage) { usage in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(usage.model.isEmpty ? "未知模型" : usage.model)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(RagdollTheme.recessed, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    Text(Date(timeIntervalSince1970: usage.time / 1000).formatted())
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(usage.tokens.formatted()) Token")
                                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                                }
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 4), alignment: .leading, spacing: 6) {
                                    usageStat("输入", usage.input, color: RagdollTheme.tokenInput)
                                    usageStat("输出", usage.output, color: RagdollTheme.tokenOutput)
                                    usageStat("缓存读取", usage.cacheRead, color: RagdollTheme.tokenCacheRead)
                                    usageStat("缓存写入", usage.cacheWrite, color: RagdollTheme.tokenCacheWrite)
                                }
                            }
                            .padding(.vertical, 6)
                            Divider()
                        }
                    }
                }

                if !session.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(session.warnings.enumerated()), id: \.offset) { _, warning in
                            BannerNotice(text: warning, icon: "exclamationmark.triangle", tint: RagdollTheme.warning)
                        }
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func metaRow(label: String, value: String, copyKey: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
                copiedField = copyKey
                Task {
                    try? await Task.sleep(for: .seconds(1.4))
                    if copiedField == copyKey { copiedField = nil }
                }
            } label: {
                Image(systemName: copiedField == copyKey ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11))
                    .foregroundStyle(copiedField == copyKey ? RagdollTheme.positive : .secondary)
            }
            .buttonStyle(.plain)
            .help("复制\(label)")
        }
    }

    private func breakdownCell(_ title: String, count: Int, share: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(count.formatted())
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(formatPercent(share))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(RagdollTheme.border, lineWidth: 0.5)
        )
    }

    private func usageStat(_ label: String, _ value: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color.opacity(0.8)).frame(width: 5, height: 5)
            Text(label).foregroundStyle(.secondary)
            Text(value.formatted()).monospacedDigit().foregroundStyle(.primary)
        }
        .font(.caption)
    }
}
