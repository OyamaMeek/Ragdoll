import SwiftUI
import RagdollCore

struct CodexMessageScheduleView: View {
    @EnvironmentObject var model: AppModel
    let account: CodexAccount
    @State private var project = ""
    @State private var sessionID = ""
    @State private var text = ""

    private var state: CodexScheduledMessage.State? { model.codexMessageStates[account.id] }
    private var waiting: Bool { state?.enabled == true }
    private var sessions: [Session] { model.codexMessageSessions.filter { $0.project == project } }
    private var projects: [String] { model.codexMessageProjects }
    private var canSchedule: Bool {
        !model.codexAccountsBusy && model.warmingCodexHome == nil && account.isCurrent && account.usageError == nil &&
        (account.fiveHour?.resetAt ?? 0) > Date().timeIntervalSince1970 &&
        sessions.contains(where: { $0.id == sessionID }) && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("下次额度刷新后发送一次")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                if waiting {
                    StatusTag(text: "等待发送", tint: RagdollTheme.accent)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("项目").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Picker("项目", selection: $project) {
                        Text("选择项目").tag("")
                        ForEach(projects, id: \.self) { path in Text(path).tag(path) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("会话").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Picker("会话", selection: $sessionID) {
                        Text("选择会话").tag("")
                        ForEach(sessions) { session in Text("\(session.title) (\(session.nativeID.prefix(8)))").tag(session.id) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("发送内容").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 76, maxHeight: 116)
                            .padding(6)
                            .accessibilityLabel("额度刷新后发送的消息")
                        if text.isEmpty {
                            Text("输入额度刷新后要发送给原会话的消息…")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(RagdollTheme.recessed.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(RagdollTheme.border, lineWidth: 0.75)
                    )
                }
            }
            .disabled(waiting)

            HStack {
                if waiting {
                    Button("取消计划") { model.cancelCodexMessage(account.id) }
                } else {
                    Button("设置一次性发送") {
                        model.scheduleCodexMessage(account.id, sessionID: sessionID, text: text)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSchedule)
                }
                Spacer()
            }

            if let state {
                VStack(alignment: .leading, spacing: 4) {
                    if waiting {
                        Text("目标：\(state.target.title)")
                            .font(.caption.weight(.medium))
                            .textSelection(.enabled)
                        Text(state.target.project)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                    Text(state.message)
                        .font(.caption)
                        .foregroundStyle(waiting && state.nextCheck == nil ? RagdollTheme.warning : .secondary)
                        .textSelection(.enabled)
                    if let next = state.nextCheck {
                        Text("预计检查：\(next.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RagdollTheme.recessed.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if !account.isCurrent {
                Text("请先切换到此账号。发送时仍需保持为桌面端当前登录。")
                    .font(.caption)
                    .foregroundStyle(RagdollTheme.warning)
            }
            if projects.isEmpty {
                Text("尚无可选的桌面端 Codex 会话，请先完成本机用量扫描。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("只发送一次，由桌面端原会话按原设置继续执行；消息会消耗额度。保持 Ragdoll 运行或启用后台服务，电脑休眠时会延后。结果不明时先查看原会话，再取消并重新设置。")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .onAppear { restoreSelection() }
        .onChange(of: state?.generation) { _, _ in restoreSelection() }
        .onChange(of: project) { _, _ in
            if !sessions.contains(where: { $0.id == sessionID }) { sessionID = "" }
        }
    }

    private func restoreSelection() {
        guard let target = state?.target else { return }
        project = target.project
        sessionID = model.codexMessageSessions.first(where: { $0.nativeID == target.nativeID && $0.home == target.home })?.id ?? ""
        text = target.text
    }
}
