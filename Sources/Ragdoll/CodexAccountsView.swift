import SwiftUI
import RagdollCore

struct CodexAccountsView: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedID: String?

    private var selected: CodexAccount? {
        model.codexAccounts.first { $0.id == selectedID } ?? model.codexAccounts.first { $0.isCurrent } ?? model.codexAccounts.first
    }
    private var busy: Bool { model.codexAccountsBusy || model.codexLoginInProgress || model.warmingCodexHome != nil }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    summaryStrip
                    if model.codexLoginInProgress {
                        HStack(spacing: 12) {
                            ProgressView().controlSize(.small)
                            Text("正在等待浏览器完成 OpenAI 登录授权…")
                                .font(.callout)
                                .foregroundStyle(.primary)
                            Spacer()
                            Button("取消登录") {
                                model.cancelCodexLogin()
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RagdollTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(RagdollTheme.accent.opacity(0.35), lineWidth: 1)
                        )
                    }
                    if let error = model.codexAccountsError {
                        BannerNotice(text: error + " 当前显示的数据可能尚未更新，请刷新检查。", icon: "exclamationmark.triangle.fill", tint: RagdollTheme.warning)
                    }
                    if let message = model.codexAccountsMessage {
                        BannerNotice(text: message, icon: "checkmark.circle.fill", tint: RagdollTheme.positive)
                    }
                    if model.codexAccounts.isEmpty {
                        Card(padding: 28, cornerRadius: 14) {
                            HStack(spacing: 12) {
                                Image(systemName: model.codexAccountsBusy ? "arrow.triangle.2.circlepath" : "person.crop.circle.badge.plus")
                                    .font(.title2)
                                    .foregroundStyle(.secondary)
                                Text(model.codexAccountsBusy ? "正在读取账号…" : "暂无已保存的 ChatGPT 账号。点击“添加账号”通过浏览器登录，或在完成本机 Codex 登录后刷新。")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if geometry.size.width >= 1000 {
                        HStack(alignment: .top, spacing: 18) {
                            accountList
                            detail.frame(width: 390)
                        }
                    } else {
                        accountList
                        detail
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("自动激活会在当前窗口刷新后发送一次 hello，消耗少量额度。保持 Ragdoll 运行，或启用独立后台服务以便退出后继续；休眠期间不发送，恢复后检查。推理失败或进程中断后暂停，检查结果后关闭再开启。")
                        Text("账号凭据仅保存在本机 Ragdoll 私有目录，不写入数据库或 Git 备份。切换后自动退出并重新打开 ChatGPT（Codex 桌面端），会中断运行中的任务。独立 CLI 进程请手动重新打开。")
                    }
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                }
                .padding(28)
                .frame(maxWidth: 1420, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(RagdollTheme.canvas)
        .navigationTitle("Codex 账号")
        .task {
            await model.manageCodexAccounts("list")
            if model.codexAccountsError == nil { await model.manageCodexAccounts("refresh") }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Codex 账号")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Text("切换本机账号，查看 5 小时与周额度，并管理刷新后自动激活与定时发送。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 10) {
                if model.codexAccountsBusy && !model.codexLoginInProgress {
                    ProgressView().controlSize(.small).accessibilityLabel("正在处理账号")
                }
                Button {
                    Task { await model.loginCodexAccount() }
                } label: {
                    Label("添加账号", systemImage: "person.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
                Button {
                    Task { await model.manageCodexAccounts("refresh") }
                } label: {
                    Label("刷新额度", systemImage: "arrow.clockwise")
                }
                .disabled(busy)
            }
        }
    }

    private var summaryStrip: some View {
        let total = model.codexAccounts.count
        let available = model.codexAccounts.filter { $0.usageError == nil && !$0.exhausted && $0.fiveHour != nil }.count
        let exhausted = model.codexAccounts.filter(\.exhausted).count
        let attention = model.codexAccounts.filter { $0.usageError != nil }.count

        return Card(padding: 0, cornerRadius: 14) {
            HStack(spacing: 0) {
                summaryCell("账号数", value: total, tint: RagdollTheme.accent)
                Divider().padding(.vertical, 12)
                summaryCell("可用账号", value: available, tint: RagdollTheme.positive)
                Divider().padding(.vertical, 12)
                summaryCell("额度耗尽", value: exhausted, tint: RagdollTheme.warning)
                Divider().padding(.vertical, 12)
                summaryCell("需处理", value: attention, tint: RagdollTheme.danger)
            }
        }
    }

    private func summaryCell(_ title: String, value: Int, tint: Color) -> some View {
        HStack(spacing: 10) {
            Circle().fill(tint).frame(width: 8, height: 8)
            Text(title).font(.callout).foregroundStyle(.secondary)
            Spacer()
            Text(value, format: .number)
                .font(.system(size: 20, weight: .semibold).monospacedDigit())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private var accountList: some View {
        VStack(spacing: 14) {
            ForEach(model.codexAccounts) { account in
                let isSelected = selected?.id == account.id
                let hasSchedule = model.codexMessageStates[account.id]?.enabled == true
                Card(padding: 20, cornerRadius: 14) {
                    VStack(alignment: .leading, spacing: 16) {
                        Button { selectedID = account.id } label: {
                            VStack(alignment: .leading, spacing: 14) {
                                identity(account, hasSchedule: hasSchedule)
                                HStack(alignment: .top, spacing: 20) {
                                    quota("5 小时使用率", window: account.fiveHour, stale: account.usageError != nil)
                                    quota("周使用率", window: account.oneWeek, stale: account.usageError != nil)
                                }
                                .padding(14)
                                .background(RagdollTheme.recessed.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("查看 \(account.displayName) 的额度")

                        HStack(spacing: 10) {
                            Text(account.isCurrent ? "当前登录账号" : "已保存登录")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("重新登录") {
                                Task { await model.loginCodexAccount(reloginID: account.id) }
                            }
                            .disabled(busy)

                            Button("切换") {
                                Task { await model.manageCodexAccounts("switch", id: account.id) }
                            }
                            .disabled(busy || account.isCurrent)

                            Button {
                                Task { await model.manageCodexAccounts("warmup", id: account.id) }
                            } label: {
                                Label("激活 5h 窗口", systemImage: "flame")
                            }
                            .disabled(busy)

                            Button("移除", role: .destructive) {
                                Task { await model.manageCodexAccounts("remove", id: account.id) }
                            }
                            .disabled(busy || account.isCurrent)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("窗口刷新后自动激活", isOn: Binding(
                                get: { model.codexAutoStates[account.id]?.enabled == true },
                                set: { model.setCodexAutoActivation(account.id, enabled: $0) }
                            ))
                            .toggleStyle(.switch)
                            .controlSize(.small)

                            if let state = model.codexAutoStates[account.id], state.enabled {
                                Text(state.message)
                                    .font(.caption)
                                    .foregroundStyle(state.nextCheck == nil ? RagdollTheme.warning : .secondary)
                                    .textSelection(.enabled)
                                if let next = state.nextCheck {
                                    Text("下次检查：\(next.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(isSelected ? RagdollTheme.accent : .clear, lineWidth: 1.5)
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var detail: some View {
        if let account = selected {
            Card(padding: 20, cornerRadius: 14) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("账号详情").font(.system(size: 15, weight: .semibold))
                            Spacer()
                            if let time = account.fetchedAt {
                                Text("更新于 \(Date(timeIntervalSince1970: time).formatted(date: .omitted, time: .shortened))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text(account.displayName)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .textSelection(.enabled)
                    }

                    if let error = account.usageError {
                        BannerNotice(text: error, icon: "exclamationmark.triangle", tint: RagdollTheme.warning)
                    }

                    Divider()

                    CodexMessageScheduleView(account: account)
                        .id(account.id)
                }
            }
        }
    }

    private func identity(_ account: CodexAccount, hasSchedule: Bool) -> some View {
        let stateTint: Color = account.usageError != nil ? RagdollTheme.warning : account.exhausted ? RagdollTheme.warning : account.isCurrent ? RagdollTheme.accent : RagdollTheme.positive
        return HStack(spacing: 12) {
            Text(String(account.displayName.prefix(1)).uppercased())
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(RagdollTheme.accent)
                .frame(width: 42, height: 42)
                .background(RagdollTheme.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    StatusTag(text: account.planType.isEmpty ? "套餐未知" : account.planType.uppercased(), tint: RagdollTheme.sealSlate)
                    StatusTag(text: account.state, tint: stateTint)
                    if hasSchedule {
                        StatusTag(text: "已设发送计划", tint: RagdollTheme.accent)
                    }
                }
                Text(account.displayName)
                    .font(.system(size: 14.5, weight: .semibold))
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 4)
            if account.isCurrent {
                StatusTag(text: "当前", tint: RagdollTheme.accent, prominent: true)
                    .accessibilityLabel("当前账号")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quota(_ title: String, window: CodexAccount.Window?, stale: Bool) -> some View {
        let ratio = window.map { $0.usedPercent / 100 } ?? 0
        let barTint: Color = window?.exhausted == true ? RagdollTheme.danger : ratio >= 0.8 ? RagdollTheme.warning : RagdollTheme.accent
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Text(window.map { "\($0.usedPercent.formatted(.number.precision(.fractionLength(0...1))))%" } ?? "未知")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
            }
            if let window {
                MeterBar(ratio: ratio, tint: barTint, height: 6)
                Text("剩余 \((100 - window.usedPercent).formatted(.number.precision(.fractionLength(0...1))))%\(stale ? "（尚未更新）" : "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if let reset = window.resetAt, reset > Date().timeIntervalSince1970 {
                    Text("重置：\(Date(timeIntervalSince1970: reset).formatted(date: .numeric, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text("等待服务端更新窗口").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                MeterBar(ratio: 0, tint: RagdollTheme.sealSlate, height: 6)
                Text("尚未取得额度").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
