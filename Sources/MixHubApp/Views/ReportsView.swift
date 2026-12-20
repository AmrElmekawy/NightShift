import MixHubCore
import SwiftUI
import UniformTypeIdentifiers

private struct ReportSelection: Equatable {
    let query: ReportQuery
    let workspace: UUID
    let attempts: UUID
    let refresh: UUID
}

private struct ActivitySelection: Identifiable {
    let row: ReportRow
    let timeline: [ReportRow]
    let revision: UUID
    var id: UUID { row.id }
}

struct ReportsView: View {
    @Environment(HubStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var snapshot: ReportSnapshot?
    @State private var choices: [ReportFilter: [String: String]] = [:]
    @State private var selected: ActivitySelection?
    @State private var refresh = UUID()
    @State private var loaded: ReportSelection?
    @State private var error: String?
    @State private var confirmClear = false
    @State private var exportError: String?
    @State private var calendar = Calendar.current
    private var reports: ReportStore { store.reports }
    private var query: ReportQuery {
        get { reports.showingAttention ? reports.attention : reports.history }
        nonmutating set {
            if reports.showingAttention { reports.attention = newValue } else { reports.history = newValue }
        }
    }
    private var selection: ReportSelection {
        ReportSelection(
            query: query, workspace: store.state.history.revision, attempts: reports.revision, refresh: refresh)
    }
    private var events: [ActivityEvent] { store.state.history.events + reports.standalone }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            filters
            if let warning = reports.warning {
                HStack {
                    Text(warning).font(.caption)
                    Button("Retry") { reports.retry() }
                }
            }
            if let error {
                ContentUnavailableView("Check your date range", systemImage: "calendar", description: Text(error))
            } else if let snapshot, loaded == selection {
                results(snapshot)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20).frame(
            minWidth: 620, maxWidth: .infinity, minHeight: 400, maxHeight: .infinity, alignment: .topLeading
        )
        .task(id: selection) { await update(selection) }
        .onChange(of: phase) { if phase == .active { refreshCalendar() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshCalendar() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refreshCalendar() }
        .onAppear {
            refreshCalendar()
            if let id = reports.focusedEvent {
                reports.focusedEvent = nil
                if let row = ReportService.rows(events).first(where: { $0.id == id }) { show(row) }
            }
        }
        .sheet(item: $selected) { detail in
            ActivityDetailView(row: detail.row, timeline: detail.timeline, revision: detail.revision)
        }
        .alert(
            "Export failed", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })
        ) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .confirmationDialog(
            "Clear past activity and private answers? Open blockers will be kept.", isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("Clear history", role: .destructive) { store.clearHistory() }
        }
    }

    private var header: some View {
        @Bindable var model = reports
        return HStack(spacing: 14) {
            Text("Reports").font(.largeTitle.bold())
            Picker("View", selection: $model.showingAttention) {
                Text("History").tag(false)
                Text("Needs attention (\(store.state.history.open.count))").tag(true)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 286)
            Spacer()
            if !reports.showingAttention {
                Menu("Export") {
                    Button("Markdown…") { export(.md) }
                    Button("CSV…") { export(.csv) }
                }.fixedSize().disabled(reports.warning != nil || loaded != selection || snapshot?.rows.isEmpty != false)
            }
            Menu {
                Button("Clear history…", role: .destructive) { confirmClear = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Report options")
        }
    }

    private var filters: some View {
        @Bindable var model = reports
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                if !reports.showingAttention {
                    Picker("Period", selection: $model.history.period) {
                        ForEach(ReportPeriod.allCases, id: \.self) { p in Text(p.label).tag(p) }
                    }.labelsHidden().frame(width: 155)
                    YesterdayButton(reports: reports).fixedSize()
                }
                TextField("Search tasks or projects", text: Binding(get: { query.text }, set: { query.text = $0 }))
                    .textFieldStyle(.roundedBorder)
                Menu("Filters") {
                    ForEach(ReportFilter.allCases.filter { !reports.showingAttention || $0 == .projectIDs }, id: \.self)
                    { group in
                        Menu(group.label) {
                            let choices = self.choices[group] ?? [:]
                            ForEach(choices.keys.sorted(), id: \.self) { key in
                                Toggle(
                                    choices[key] ?? key,
                                    isOn: Binding(
                                        get: { query.filters[group]?.contains(key) == true },
                                        set: { _ in toggle(group, key) }))
                            }
                        }
                    }
                }.fixedSize()
                Button("Reset") {
                    if reports.showingAttention {
                        reports.attention.filters = [:]
                        reports.attention.text = ""
                    } else {
                        reports.history = ReportQuery()
                    }
                }
            }
            if query.period == .custom {
                HStack {
                    DatePicker("From", selection: $model.history.from, displayedComponents: .date)
                    DatePicker("Through", selection: $model.history.through, displayedComponents: .date)
                }.fixedSize()
            }
            if query.filters.values.contains(where: { !$0.isEmpty }) {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(ReportFilter.allCases, id: \.self) { group in
                            ForEach((query.filters[group] ?? []).sorted(), id: \.self) { value in
                                Button {
                                    toggle(group, value)
                                } label: {
                                    Label(
                                        "\(group.label) · \(choices[group]?[value] ?? value)",
                                        systemImage: "xmark.circle.fill")
                                }.controlSize(.small)
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }
    }

    private nonisolated static func options(_ group: ReportFilter, events: [ActivityEvent], projects: [Project])
        -> [String: String]
    {
        var choices: [String: String] = [:]
        switch group {
        case .projectIDs:
            choices["unlinked"] = "Unlinked"
            for project in projects { choices[project.id.uuidString] = project.name }
        case .outcomes:
            for outcome in Outcome.allCases { choices[outcome.rawValue] = outcome.label }
        case .resolutions: return ["open": "Open", "resolved": "Resolved", "none": "Not applicable"]
        case .providerIDs:
            choices["unknown"] = "Unknown"
            for p in AIProviderKind.allCases { choices[p.rawValue] = p.defaultName }
        default: break
        }
        for event in events {
            let row = ReportRow(event: event, resolution: "none")
            let key = row.key(group)
            if choices[key] == nil { choices[key] = row.label(group) }
        }
        return choices
    }

    private func toggle(_ group: ReportFilter, _ key: String) {
        if query.filters[group]?.contains(key) == true {
            query.filters[group]?.remove(key)
        } else {
            query.filters[group, default: []].insert(key)
        }
    }

    @ViewBuilder private func results(_ result: ReportSnapshot) -> some View {
        if !reports.showingAttention {
            HStack(spacing: 12) {
                metric("Tasks completed", result.completed, .completed, "checkmark.circle.fill", .green)
                metric("Usage stops", result.stops, .usageStopped, "pause.circle.fill", .orange)
                metric("Questions raised", result.raised, .inputRequested, "questionmark.circle.fill", .indigo)
            }
        }
        HStack {
            Text(
                reports.showingAttention
                    ? "Showing \(result.rows.count) of \(result.open) open questions · Oldest first"
                    : "\(result.rows.count) events · \(calendar.timeZone.identifier)")
            Spacer()
            if !reports.showingAttention {
                Button(query.oldest ? "Oldest first ↑" : "Newest first ↓") { query.oldest.toggle() }.buttonStyle(.plain)
            }
        }.font(.callout).foregroundStyle(.secondary)
        Divider()
        if result.rows.isEmpty {
            ContentUnavailableView(
                reports.showingAttention
                    ? (result.open == 0 ? "No open questions" : "No matching questions")
                    : (events.isEmpty ? "No activity recorded yet" : "No matching activity"),
                systemImage: "tray",
                description: Text(
                    reports.showingAttention
                        ? "Questions appear here until answered or withdrawn."
                        : "Try another period or reset filters. Mark a task done from its status menu to record a completion."
                ))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(grouped(result), id: \.day) { section in
                        Text(section.day.formatted(date: .complete, time: .omitted)).font(.headline).padding(
                            .vertical, 6)
                        ForEach(section.rows) { row in
                            Button {
                                show(row)
                            } label: {
                                ActivityRow(row: row, attention: reports.showingAttention)
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }.padding(.trailing, 10)
            }
        }
        if !reports.showingAttention && !result.undated.isEmpty {
            DisclosureGroup("Older Done tasks · \(result.undated.count) without dates, excluded from totals") {
                ScrollView {
                    ForEach(result.undated) { task in
                        Text("\(task.title) · \(task.project)").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(maxHeight: 88)
            }.font(.caption)
        }
        Text("History recorded since \(result.coverage.formatted()) · Open blockers survive history clearing.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func grouped(_ result: ReportSnapshot) -> [(day: Date, rows: [ReportRow])] {
        let groups = Dictionary(grouping: result.rows) { calendar.startOfDay(for: $0.event.occurredAt) }
        return groups.keys.sorted(by: { query.oldest || query.attention ? $0 < $1 : $0 > $1 }).map {
            ($0, groups[$0] ?? [])
        }
    }

    private func metric(_ label: String, _ value: Int, _ kind: Outcome, _ symbol: String, _ color: Color) -> some View {
        let active = query.filters[.outcomes] == [kind.rawValue]
        return Button {
            query.filters[.outcomes] = active ? [] : [kind.rawValue]
        } label: {
            HStack {
                Image(systemName: symbol).font(.title2).foregroundStyle(color)
                VStack(alignment: .leading) {
                    Text("\(value)").font(.title2.bold().monospacedDigit())
                    Text(label).font(.callout).lineLimit(1)
                }
                Spacer()
            }.padding(12).background(color.opacity(active ? 0.2 : 0.08), in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).accessibilityLabel("\(label), \(value)").accessibilityHint("Filter by this outcome")
    }

    private func show(_ row: ReportRow) {
        let timeline = ReportService.rows(events).filter {
            if let id = row.event.task?.id { return $0.event.task?.id == id }
            return $0.event.attemptID == row.event.attemptID
        }.sorted { ($0.event.occurredAt, $0.event.sequence) < ($1.event.occurredAt, $1.event.sequence) }
        selected = ActivitySelection(row: row, timeline: timeline, revision: store.state.history.revision)
    }

    private func refreshCalendar() {
        let next = Calendar.current
        if next.timeZone != calendar.timeZone {
            reports.history.from =
                next.date(from: calendar.dateComponents([.year, .month, .day], from: reports.history.from))
                ?? reports.history.from
            reports.history.through =
                next.date(from: calendar.dateComponents([.year, .month, .day], from: reports.history.through))
                ?? reports.history.through
        }
        calendar = next
        refresh = UUID()
    }

    private func update(_ key: ReportSelection) async {
        let history = store.state.history
        let attempts = reports.standalone
        let zone = calendar
        let warnings = reports.warning.map { [$0] } ?? []
        error = nil
        let projects = store.state.projects
        let rebuild = loaded?.workspace != key.workspace || loaded?.attempts != key.attempts
        let work = Task.detached(priority: .userInitiated) {
            var updated: [ReportFilter: [String: String]] = [:]
            if rebuild {
                let events = history.events + attempts
                for group in ReportFilter.allCases {
                    try Task.checkCancellation()
                    updated[group] = Self.options(group, events: events, projects: projects)
                }
            }
            let result = try ReportService.query(
                key.query, history: history, standalone: attempts, warnings: warnings, calendar: zone)
            return (result, updated)
        }
        do {
            let value = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: {
                work.cancel()
            }
            guard !Task.isCancelled, selection == key else { return }
            snapshot = value.0
            if rebuild { choices = value.1 }
            loaded = key
        } catch {
            if !Task.isCancelled && selection == key { self.error = error.localizedDescription }
        }
    }

    private func export(_ format: ReportExporter.Format) {
        guard let snapshot, reports.warning == nil, loaded == selection else { return }
        let panel = NSSavePanel()
        panel.message = "Includes task titles and project names. Private answers and notes are excluded."
        panel.nameFieldStringValue = "MixHub-activity." + format.rawValue
        panel.allowedContentTypes = [UTType(filenameExtension: format.rawValue) ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do { try await Task.detached { try ReportExporter.write(snapshot, format: format, to: url) }.value } catch {
                exportError = error.localizedDescription
            }
        }
    }
}

private struct ActivityRow: View {
    @Environment(HubStore.self) private var store
    let row: ReportRow
    let attention: Bool
    private var event: ActivityEvent { row.event }

    var body: some View {
        HStack(spacing: 12) {
            Text(event.occurredAt, style: .time).font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(
                width: 82, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title).font(.headline).lineLimit(2)
                Text(
                    [event.task?.project ?? "Unlinked", event.actor.label, event.provider?.defaultName, event.model]
                        .compactMap {
                            $0
                        }.joined(separator: " · ")
                )
                .font(.caption).foregroundStyle(.secondary)
                if attention, let q = store.state.history.questions.first(where: { $0.id == event.questionID }) {
                    Text(q.question).lineLimit(2)
                    Text("Waiting \(q.openedAt, style: .relative)").font(.caption).foregroundStyle(.secondary)
                } else if let note = event.note, !note.isEmpty {
                    Text(note).font(.caption).lineLimit(1)
                } else if let reason = event.reason {
                    Text(reason).font(.caption).lineLimit(2)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(attention ? "Answer" : event.outcome.label).font(.callout.bold())
                    .foregroundStyle(
                        event.outcome == .completed
                            ? Color.green : row.resolution == "open" ? Color.orange : Color.accentColor)
                if row.resolution != "none" && !attention {
                    Text(row.resolution.capitalized).font(.caption).foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }.padding(.vertical, 7).contentShape(Rectangle())
    }
}

// Keep the date shortcut available to AppKit keyboard navigation even when search has focus.
private struct YesterdayButton: NSViewRepresentable {
    let reports: ReportStore
    @MainActor final class Coordinator: NSObject {
        let reports: ReportStore
        init(_ reports: ReportStore) { self.reports = reports }
        @objc func selectYesterday() { reports.history.period = .yesterday }
    }
    func makeCoordinator() -> Coordinator { Coordinator(reports) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(
            title: "Yesterday", target: context.coordinator, action: #selector(Coordinator.selectYesterday))
        button.keyEquivalent = "y"
        button.keyEquivalentModifierMask = [.command]
        button.setAccessibilityLabel("Yesterday")
        button.toolTip = "Yesterday (⌘Y)"
        return button
    }
    func updateNSView(_ view: NSButton, context: Context) {}
}
