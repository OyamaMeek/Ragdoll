import SwiftUI
import RagdollCore

enum Page: String, CaseIterable, Identifiable {
    case home = "首页", sessions = "会话用量", accounts = "Codex 账号", settings = "设置"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: "square.grid.2x2"
        case .sessions: "chart.bar.doc.horizontal"
        case .accounts: "person.2"
        case .settings: "slider.horizontal.3"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var page: Page? = .home

    var body: some View {
        Group {
            if model.needsArchiveSetup {
                onboardingView
            } else {
                NavigationSplitView {
                    sidebar
                        .navigationSplitViewColumnWidth(min: 192, ideal: 218, max: 256)
                } detail: {
                    Group {
                        switch page ?? .home {
                        case .home: DashboardView { page = .sessions }
                        case .sessions: SessionUsageView()
                        case .accounts: CodexAccountsView()
                        case .settings: SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RagdollTheme.canvas)
                    .toolbar {
                        ToolbarItemGroup {
                            if (page ?? .home) == .home {
                                ArchivePublishButton()
                            }
                            if page == .accounts {
                                EmptyView()
                            } else if model.scanning {
                                ProgressView().controlSize(.small)
                            } else {
                                Button { Task { await model.refresh() } } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .help("刷新本地用量")
                                .disabled(!model.ready)
                            }
                        }
                    }
                }
            }
        }
        .tint(RagdollTheme.accent)
        .alert("操作未完成", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("好", role: .cancel) { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
    }

    private var onboardingView: some View {
        ZStack {
            RagdollTheme.canvas.ignoresSafeArea()
            Card(padding: 32, cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 14) {
                        RagdollMark(size: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("欢迎使用 Ragdoll").font(.system(size: 22, weight: .bold)).tracking(-0.3)
                            Text("本地 AI Token 用量账本与 Git 归档").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("设置 Git 用量仓库").font(.headline)
                        Text("请选择保存会话 Token 用量的专用 Git 仓库，也可以选择空目录自动初始化。应用会先恢复仓库中的历史用量，再扫描本机新增记录。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("仅保存会话元数据与 Token 明细，源日志保持只读", systemImage: "lock.shield")
                        Label("本地提交需已配置 Git 姓名与邮箱；远端推送可在设置中启用", systemImage: "arrow.triangle.branch")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    HStack {
                        Button("选择或创建 Git 仓库…") { model.chooseArchive() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(model.loadingArchive)
                        if model.loadingArchive {
                            ProgressView().controlSize(.small).padding(.leading, 8)
                        }
                    }
                }
            }
            .frame(maxWidth: 500)
            .padding(32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                RagdollMark(size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Ragdoll")
                        .font(.system(size: 16, weight: .bold))
                        .tracking(-0.3)
                    Text("用量账本")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 12)

            List(Page.allCases, selection: $page) { item in
                Label(item.rawValue, systemImage: item.icon)
                    .font(.system(size: 13.5, weight: page == item ? .semibold : .regular))
                    .padding(.vertical, 4)
                    .tag(item)
            }
            .listStyle(.sidebar)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.loadingArchive ? RagdollTheme.accent : model.ready ? RagdollTheme.positive : RagdollTheme.warning)
                        .frame(width: 7, height: 7)
                    Text(model.loadingArchive ? "正在读取" : model.ready ? "本地运行" : "未连接")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(model.sessions.count) 会话")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(model.status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !model.archiveLoaded && !model.loadingArchive {
                    Button("重新读取仓库") { Task { await model.launch() } }
                        .font(.system(size: 11.5, weight: .medium))
                        .buttonStyle(.link)
                }
            }
            .padding(12)
            .background(RagdollTheme.recessed.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(RagdollTheme.border, lineWidth: 0.75)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
            .padding(.top, 6)
        }
    }
}

struct ArchivePublishButton: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.archivePublishPending {
                button.buttonStyle(.borderedProminent)
            } else {
                button
            }
        }
        .disabled(!model.archiveLoaded || model.scanning || model.archiving)
    }

    private var button: some View {
        Button(model.settings.archiveRemote == nil ? "提交用量" : "提交并推送") {
            Task { await model.archiveNow(commitAndPush: true) }
        }
    }
}

func sourceName(_ source: String) -> String {
    switch source {
    case "codex": "Codex"
    case "claude": "Claude Code"
    case "dsh": "DeepSeek Harness"
    case "antigravity": "Antigravity"
    case "desktop": "历史聊天用量"
    case "acp": "历史 ACP 用量"
    default: source
    }
}

func compact(_ value: Int) -> String { value.formatted(.number.notation(.compactName)) }
func money(_ value: Double) -> String { value.formatted(.currency(code: "USD")) }
