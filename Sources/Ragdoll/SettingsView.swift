import SwiftUI
import RagdollCore
import ServiceManagement

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab = 0
    @State private var prices = ""
    @State private var remoteName = "origin"
    @State private var remoteBranch = "main"
    @State private var remotePreview = ""
    @State private var checkedRemote: ArchiveRemote?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                Text("设置")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                Picker("设置分类", selection: $tab) {
                    Text("数据来源").tag(0)
                    Text("Git 用量备份").tag(1)
                    Text("模型价格").tag(2)
                    Text("首页").tag(3)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch tab {
                    case 0: sources
                    case 1: archive
                    case 2: pricing
                    default: homeSettings
                    }
                }
                .frame(maxWidth: 860, alignment: .leading)
                .padding(.vertical, 6)
            }
        }
        .padding(28)
        .background(RagdollTheme.canvas)
        .navigationTitle("设置")
        .onAppear {
            do { prices = try JSONValue.encode(model.settings.prices).text } catch { model.error = error.localizedDescription }
            remoteName = model.settings.archiveRemote?.remote ?? "origin"
            remoteBranch = model.settings.archiveRemote?.branch ?? "main"
            model.pollBackground()
        }
        .onChange(of: model.settings.archivePath) { _, _ in
            checkedRemote = nil
            remotePreview = ""
        }
    }

    private var sources: some View {
        Group {
            SettingsSection(title: "本地会话目录", subtitle: "首次读取历史用量，之后自动扫描变化。仅保存会话信息和 Token 明细，源日志保持只读。") {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(model.settings.locations.enumerated()), id: \.offset) { i, location in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(RagdollTheme.sourceColor(location.source))
                                        .frame(width: 8, height: 8)
                                    Text(sourceName(location.source))
                                        .font(.system(size: 13, weight: .medium))
                                }
                                .frame(width: 144, alignment: .leading)

                                TextField("目录", text: Binding(
                                    get: { model.settings.locations[i].path },
                                    set: { model.settings.locations[i].path = $0 }
                                ))
                                .font(.system(size: 12, design: .monospaced))
                                .textFieldStyle(.roundedBorder)
                                .disabled(model.warmingCodexHome != nil)

                                Button("选择…") {
                                    if let path = model.chooseProject() { model.settings.locations[i].path = path }
                                }
                                .disabled(model.warmingCodexHome != nil)

                                if location.source == "codex" {
                                    Button {
                                        Task { await model.warmupCodex(location.path) }
                                    } label: {
                                        Label(model.warmingCodexHome == location.path ? "正在激活…" : "激活 5h 窗口", systemImage: "flame")
                                    }
                                    .disabled(!model.ready || model.warmingCodexHome != nil || model.codexAccountsBusy || location.path.isEmpty)
                                }
                            }
                            if location.source == "codex", let result = model.codexWarmupResults[location.path] {
                                Text(result)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .padding(.leading, 154)
                            }
                        }
                        if i != model.settings.locations.indices.last {
                            Divider()
                        }
                    }

                    Divider()

                    HStack(alignment: .center, spacing: 12) {
                        Text("激活使用对应 Codex 目录的 ChatGPT 登录，发送一次 hello，会消耗少量额度。已激活或额度耗尽时跳过，不会重置已有窗口。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 12)
                        Button("保存并扫描") {
                            model.persistSettings()
                            Task { await model.refresh() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.scanning)
                    }
                }
            }

            if !model.warnings.isEmpty {
                SettingsSection(title: "最近读取提示", subtitle: "扫描源目录时遇到的格式或读取提示。") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(model.warnings.suffix(15).enumerated()), id: \.offset) { _, warning in
                            Text(warning)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    private var archive: some View {
        let includedCount = model.projects.filter { !model.settings.excludedProjects.contains($0) }.count
        return Group {
            SettingsSection(title: "Git 用量自动备份", subtitle: "启动时先读取仓库中的历史用量，再检查本机新增记录。自动写入 Token 明细和活动报告，由你手动提交并推送。") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text(model.settings.archivePath.isEmpty ? "尚未选择目录" : model.settings.archivePath)
                            .font(.system(size: 12, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RagdollTheme.recessed.opacity(0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Button("选择专用仓库…") { model.chooseArchive() }
                            .disabled(model.scanning || model.archiving || model.loadingArchive)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(model.archivePublishPending ? RagdollTheme.accent : model.archiveLoaded ? RagdollTheme.positive : RagdollTheme.warning)
                            .frame(width: 7, height: 7)
                        Text(model.archiveStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    Divider()

                    HStack(spacing: 10) {
                        if let date = model.lastArchive {
                            Text("上次完成：\(date.formatted())")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if model.archiving { ProgressView().controlSize(.small) }
                        Button("立即备份用量") { Task { await model.archiveNow() } }
                            .disabled(!model.archiveLoaded || model.scanning || model.archiving)
                        ArchivePublishButton()
                    }

                    Text("自动保存采用 30 秒防抖，最长合并 5 分钟；手工修改会阻止覆盖。旧版本的会话归档及 Git 历史继续保留。首次迁移旧索引会生成 index.sqlite.before-usage 恢复副本，确认用量完整后可手动移走或删除。")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            SettingsSection(title: "远端推送", subtitle: "点击“提交并推送”时上传所选分支的全部历史，认证沿用系统 Git；失败保留本地提交，后台不会自动推送。") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("远端名称").font(.caption).foregroundStyle(.secondary)
                            TextField("origin", text: $remoteName).textFieldStyle(.roundedBorder)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("目标分支").font(.caption).foregroundStyle(.secondary)
                            TextField("main", text: $remoteBranch).textFieldStyle(.roundedBorder)
                        }
                    }

                    if !remotePreview.isEmpty {
                        Text(remotePreview)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RagdollTheme.recessed.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Text(model.syncStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    HStack(spacing: 10) {
                        Button("检查推送目标") {
                            let draft = ArchiveRemote(remote: remoteName, branch: remoteBranch)
                            let path = model.settings.archivePath
                            Task {
                                do {
                                    let preview = try await Task.detached {
                                        try ArchiveSync.preview(root: URL(fileURLWithPath: path), remote: draft.remote, branch: draft.branch)
                                    }.value
                                    guard model.settings.archivePath == path, remoteName == draft.remote, remoteBranch == draft.branch else { return }
                                    remotePreview = preview
                                    checkedRemote = draft
                                } catch {
                                    checkedRemote = nil
                                    model.error = error.localizedDescription
                                }
                            }
                        }
                        .disabled(model.settings.archivePath.isEmpty)

                        Button("保存推送目标") {
                            model.configureArchiveRemote(ArchiveRemote(remote: remoteName, branch: remoteBranch))
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.archiving || checkedRemote != ArchiveRemote(remote: remoteName, branch: remoteBranch))

                        if model.settings.archiveRemote != nil {
                            Button("移除推送目标") { model.configureArchiveRemote(nil) }
                                .disabled(model.archiving)
                        }
                    }
                }
            }

            SettingsSection(title: "独立后台服务", subtitle: "当前用户登录期间持续扫描并保存用量文件，退出 Ragdoll 后继续运行；提交与推送仅响应手动请求。需要有效的 Apple 签名与目录访问权限。") {
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(model.backgroundStatus.contains("正在运行") ? RagdollTheme.positive : RagdollTheme.sealSlate.opacity(0.5))
                            .frame(width: 7, height: 7)
                        Text(model.backgroundStatus)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(model.settings.backgroundEnabled == true ? "停用后台服务" : "启用后台服务") {
                        Task { await model.setBackground(model.settings.backgroundEnabled != true) }
                    }
                    Button("打开系统登录项") { SMAppService.openSystemSettingsLoginItems() }
                }
            }

            SettingsSection(title: "备份范围", subtitle: "取消选择的项目仍会参与统计，其后续变化不写入备份；已有备份文件保留。") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("已纳入 \(includedCount)/\(model.projects.count) 个项目")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    if model.projects.isEmpty {
                        Text("尚无可配置的项目").font(.caption).foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(model.projects, id: \.self) { project in
                                Toggle(project, isOn: Binding(
                                    get: { !model.settings.excludedProjects.contains(project) },
                                    set: { include in
                                        model.settings.excludedProjects.removeAll { $0 == project }
                                        if !include { model.settings.excludedProjects.append(project) }
                                        model.persistSettings(refreshArchive: true)
                                    }
                                ))
                                .toggleStyle(.checkbox)
                                .font(.system(size: 12, design: .monospaced))
                            }
                        }
                    }
                }
            }
        }
    }

    private var pricing: some View {
        SettingsSection(title: "模型价格（USD / 百万 Token）", subtitle: "可按实际提供方修正；没有匹配价格的模型显示未知。缓存、上下文长度、服务层级和历史调价可能影响估算。") {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    StatusTag(text: "已配置 \(model.settings.prices.count) 个模型", tint: RagdollTheme.accent)
                    Spacer()
                }
                TextEditor(text: $prices)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 400)
                    .background(RagdollTheme.recessed.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(RagdollTheme.border, lineWidth: 0.75)
                    )
                HStack {
                    Spacer()
                    Button("保存价格表") {
                        do {
                            let result = try JSONDecoder().decode([String: Price].self, from: Data(prices.utf8))
                            guard result.values.allSatisfy({ [$0.input, $0.output, $0.cacheRead, $0.cacheWrite].allSatisfy { $0.isFinite && $0 >= 0 } }) else {
                                model.error = "价格必须是非负有限数字"
                                return
                            }
                            model.settings.prices = result
                            model.persistSettings(refreshArchive: true)
                        } catch {
                            model.error = "价格表无效：\(error.localizedDescription)"
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var homeSettings: some View {
        SettingsSection(title: "首页显示选项", subtitle: "控制首页活动概览中显示的附加统计模块。") {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("显示每周预算").font(.system(size: 13.5, weight: .medium))
                    Text("在首页展示滚动 168 小时预算进度条，并在使用量达到 80% 与 100% 时显示提醒。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("显示每周预算", isOn: Binding(
                    get: { model.settings.showWeeklyBudget == true },
                    set: {
                        model.settings.showWeeklyBudget = $0
                        model.persistSettings()
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }
        }
    }
}
