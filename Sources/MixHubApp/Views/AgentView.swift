import MixHubCore
import SwiftUI

struct AgentView: View {
    @Environment(HubStore.self) private var store
    @State private var confirm = false
    @FocusState private var composing: Bool
    private var chat: AgentChat { store.chat }

    var body: some View {
        @Bindable var model = chat
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Agent").font(.largeTitle.bold())
                Spacer()
                Picker("Client", selection: $model.kind) {
                    Text("Codex").tag(AIProviderKind.codex)
                    Text("Claude Code").tag(AIProviderKind.claude)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 205)
                .disabled(chat.busy)
                .onChange(of: chat.kind) { _, _ in
                    chat.selectedModelFlag = nil
                    chat.clear()
                }

                Picker("Model", selection: $model.selectedModelFlag) {
                    Text("CLI Default").tag(String?.none)
                    if let activeProvider = store.state.providers.first(where: { $0.kind == chat.kind }) {
                        ForEach(activeProvider.enabledModels.filter { $0.cliModelFlag != nil }) { item in
                            Text("\(item.displayName) [\(item.tier.label)]").tag(item.cliModelFlag)
                        }
                    }
                }
                .labelsHidden()
                .frame(width: 170)
                .disabled(chat.busy)
                .help("Optional --model flag for this Agent session")

                Button {
                    chat.clear()
                } label: {
                    Label("New chat", systemImage: "square.and.pencil")
                }
                .disabled(chat.busy)
            }
            .padding(20)
            Divider()
            transcript
            if let error = chat.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).textSelection(.enabled).padding(.horizontal)
            }
            if let proposal = chat.proposal {
                review(proposal)
            } else {
                composer
            }
        }
        // The split view probes its minimum size at zero width. Give wrapping text
        // a usable width during that pass so it cannot force the whole window offscreen.
        .frame(minWidth: 540, maxWidth: .infinity)
        .confirmationDialog("Apply destructive workspace changes?", isPresented: $confirm) {
            Button("Apply all changes", role: .destructive) { chat.resolve(store, apply: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This proposal removes data or resets your workspace. This cannot be undone.")
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if chat.messages.isEmpty { welcome }
                    ForEach(chat.messages) { line in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                if !line.fromUser {
                                    Image(systemName: line.author == "MixHub" ? "sparkles" : chat.kind.symbolName)
                                        .font(.caption)
                                        .foregroundStyle(line.author == "MixHub" ? Color.accentColor : chat.kind.accentColor)
                                }
                                Text(line.author).font(.caption.bold()).foregroundStyle(.secondary)
                            }
                            formattedMessage(line.text).textSelection(.enabled)
                                .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            if !line.fromUser && line.author != "MixHub" {
                                Label(
                                    line.calls.isEmpty ? "No MixHub tools used" : line.calls.joined(separator: " → "),
                                    systemImage: "wrench.and.screwdriver"
                                )
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .background(
                            line.fromUser ? Color.accentColor.opacity(0.1) : Color(nsColor: .controlBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                        .frame(maxWidth: .infinity, alignment: line.fromUser ? .trailing : .leading)
                    }
                    if chat.running {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let elapsed = chat.startedAt.map { max(0, Int(context.date.timeIntervalSince($0))) } ?? 0
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Image(systemName: chat.kind.symbolName)
                                        .font(.caption)
                                        .foregroundStyle(chat.kind.accentColor)
                                    Text(chat.kind.defaultName)
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("Thinking…")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Text("\(elapsed)s")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: 790)
                .padding(.horizontal, 24).padding(.top, 20)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: chat.messages.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 32)).foregroundStyle(Color.accentColor)
            Text("What should we work on?").font(.title.bold())
            if let project = store.project(for: store.selectedProjectID) {
                Label(project.name, systemImage: "folder").foregroundStyle(.secondary)
            }
            Text("Ask about your workspace or prepare changes. You review every draft before it’s saved.")
                .foregroundStyle(.secondary).padding(.bottom, 10)
            example("moon.stars", "What’s queued tonight and which models will handle it?")
            example("folder.badge.gearshape", "Scan my selected project and queue its bug findings.")
            example("lightbulb", "Add an idea for a weekly release checklist.")
            example(
                "gauge.with.dots.needle.67percent", "Set the Codex reserve to 25% and redistribute tonight’s queue.")
        }
        .padding(.vertical, 14)
    }

    private func example(_ symbol: String, _ text: String) -> some View {
        Button {
            chat.prompt = text
            composing = true
        } label: {
            HStack {
                Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 24)
                Text(text).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }

    private var composer: some View {
        @Bindable var model = chat
        let installed = store.state.providers.contains { $0.kind == chat.kind && $0.isCLIInstalled }
        return VStack(alignment: .leading, spacing: 10) {
            if !installed {
                Label(
                    "Install \(chat.kind.defaultExecutableName) and sign in, or select another client.",
                    systemImage: "exclamationmark.triangle"
                ).foregroundStyle(.orange)
            }
            if let path = chat.folder {
                HStack {
                    Label(URL(fileURLWithPath: path).lastPathComponent, systemImage: "folder")
                    Button("Remove") { chat.folder = nil }.buttonStyle(.link)
                }
            }
            HStack(alignment: .bottom, spacing: 12) {
                Button {
                    chat.folder = store.pickLocalFolder() ?? chat.folder
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .help("Choose a project folder for this request")
                .disabled(chat.running)

                TextField(chat.running ? "Waiting for \(chat.kind.defaultName)…" : "Ask MixHub…", text: $model.prompt, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...5).focused($composing)
                    .onSubmit { if installed && !chat.running { send() } }
                    .padding(.vertical, 5)
                    .disabled(chat.running)

                if chat.running {
                    Button {
                        chat.stop()
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .help("Stop generating (Esc)")
                } else {
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title)
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .help("Send (⌘ Return)")
                    .disabled(!installed || chat.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(12)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(chat.running ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.22))
            )
            Text(
                "Uses your \(chat.kind.defaultName) CLI quota. Prompts, recent chat and requested workspace data including scan findings may be sent to the provider. Switching clients clears chat."
            )
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 790)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }

    private func formattedMessage(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(verbatim: text)
    }

    private func send() {
        chat.send(state: store.state, selectedProjectID: store.selectedProjectID)
    }

    private func review(_ proposal: AgentProposal) -> some View {
        let draft = proposal.session
        let queued = draft.state.workItems.filter { $0.status == .queuedForNightShift }
        return VStack(alignment: .leading, spacing: 12) {
            Divider()
            HStack {
                Label("Review draft · \(draft.changes.count)", systemImage: "checklist").font(.headline)
                Spacer()
                Button("Discard") { chat.resolve(store, apply: false) }
                Button(draft.destructive ? "Review & apply…" : "Apply changes") {
                    if draft.destructive { confirm = true } else { chat.resolve(store, apply: true) }
                }.buttonStyle(.borderedProminent).tint(draft.destructive ? .red : .accentColor)
                    .disabled(proposal.base != store.state || !store.scanningProjectIDs.isEmpty)
            }
            if proposal.base != store.state {
                Text("The workspace changed. Discard this draft and ask again.").foregroundStyle(.orange)
            } else if !store.scanningProjectIDs.isEmpty {
                Text("Waiting for active project scans to finish.").foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(draft.changes.indices, id: \.self) { i in
                        Text(verbatim: "\(i + 1). " + draft.changes[i]).textSelection(.enabled)
                        Divider()
                    }
                    Text("Night Shift after redistribution · \(queued.count)").font(.headline)
                    ForEach(queued) { item in
                        let provider = draft.state.providers.first { $0.id == item.assignedProviderID }
                        Text(
                            "\(item.title) → \(provider?.displayName ?? "Unassigned") · \(item.assignedModelName ?? item.routingReason ?? "")"
                        )
                        .font(.callout)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 190)
        }.padding(.horizontal, 20).padding(.bottom, 16)
    }
}
