import SwiftUI

struct DeadlineBoard: View {
    @ObservedObject var store: PlanStore
    let palette: BoardPalette
    let isActive: Bool
    @State private var draft: DeadlineDraft?
    @State private var filter: DeadlineFilter = .all
    private let columns = [GridItem(.adaptive(minimum: 235), spacing: 12, alignment: .top)]

    var body: some View {
        let all = store.plan.orderedDeadlines
        let deadlines = all.filter(filter.includes)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 3) {
                ForEach(DeadlineFilter.allCases, id: \.self) { item in
                    BoardFilterButton(label: item.rawValue, selected: filter == item, palette: palette) {
                        filter = item
                    }
                }
                Spacer()
                Text("\(deadlines.count) 项")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(palette.muted)
                    .padding(.trailing, 7)
                BoardAddButton(label: "添加 DDL", palette: palette) { open() }
                    .disabled(!store.isReady)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            if store.errorMessage != nil {
                BoardError(store: store, palette: palette)
                    .padding(.horizontal, 18)
            }

            if deadlines.isEmpty, store.isReady {
                BoardEmptyState(icon: "clock", message: filter.emptyMessage, palette: palette)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(deadlines) { deadline in
                            DeadlineCard(
                                deadline: deadline,
                                palette: palette,
                                isActive: isActive,
                                edit: { open(deadline) },
                                toggle: { store.toggleDeadline(deadline.id) }
                            )
                        }
                    }
                    .disabled(!store.isReady)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas)
        .sheet(item: $draft) { presented in
            VStack(alignment: .leading, spacing: 12) {
                DeadlineForm(draft: presented, store: store, palette: palette) { added in
                    if added && filter == .completed { filter = .all }
                    draft = nil
                }
                if let message = store.errorMessage {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.warning)
                }
            }
            .padding(18)
            .frame(width: 360)
            .onExitCommand { draft = nil }
        }
    }

    private func open(_ deadline: PlanDeadline? = nil) {
        let nextHour = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
        draft = DeadlineDraft(
            original: deadline,
            title: deadline?.title ?? "",
            dueAt: deadline?.dueAt ?? nextHour,
            showsCountdown: deadline?.showsCountdown ?? true,
            linkText: deadline?.link?.absoluteString ?? ""
        )
    }
}

private enum DeadlineFilter: String, CaseIterable {
    case all = "全部"
    case pending = "待完成"
    case completed = "已完成"

    func includes(_ deadline: PlanDeadline) -> Bool {
        switch self {
        case .all: true
        case .pending: !deadline.isDone
        case .completed: deadline.isDone
        }
    }

    var emptyMessage: String {
        switch self {
        case .all: "点「＋」添加截止事项"
        case .pending: "暂无待完成的事项"
        case .completed: "暂无已完成的事项"
        }
    }
}

private struct DeadlineCard: View {
    @Environment(\.readingStyle) private var reading
    let deadline: PlanDeadline
    let palette: BoardPalette
    let isActive: Bool
    let edit: () -> Void
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: edit) {
                    Text(deadline.title)
                        .font(.system(size: reading.size + 4, weight: .semibold))
                        .lineSpacing(reading.lineGap - 1)
                        .foregroundStyle(deadline.isDone ? palette.muted : palette.ink)
                        .strikethrough(deadline.isDone)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑 \(deadline.title)")
                .help(deadline.title)

                VStack(spacing: 4) {
                    Button(action: toggle) {
                        Image(systemName: deadline.isDone ? "checkmark.square.fill" : "square")
                            .font(.system(size: 18))
                            .foregroundStyle(deadline.isDone ? palette.success : palette.checkBorder)
                            .frame(width: 26, height: 27)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(deadline.isDone ? "恢复 \(deadline.title)" : "完成 \(deadline.title)")
                    .help(deadline.isDone ? "取消完成" : "标记完成")

                    if let value = deadline.link, let link = PlanDeadline.webLink(value.absoluteString) {
                        Link(destination: link) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(palette.accent)
                                .frame(width: 26, height: 27)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("打开链接 \(deadline.title)")
                        .help(link.absoluteString)
                    }
                }
                .buttonStyle(.plain)
            }
            .frame(height: (reading.size + 4) * 3.9 + (reading.lineGap - 1) * 2, alignment: .top)

            Rectangle().fill(palette.line).frame(height: 1)

            Text(deadline.dateLabel)
                .font(.system(size: reading.size - 1))
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 22, alignment: .leading)
                .accessibilityLabel("截止时间 \(deadline.dateLabel)")

            Group {
                if deadline.isDone {
                    Label("已完成", systemImage: "checkmark.circle")
                        .font(reading.title)
                        .foregroundStyle(palette.success)
                } else if !deadline.showsCountdown {
                    Text(deadline.dueAt, format: .dateTime.weekday(.wide).locale(Locale(identifier: "zh_CN")))
                        .font(reading.body)
                        .foregroundStyle(palette.muted)
                } else if isActive {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let time = DeadlineCountdown(dueAt: deadline.dueAt, now: context.date)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(time.statusLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .fixedSize()
                            Text(time.durationLabel)
                                .font(.system(size: reading.size + 7, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        .foregroundStyle(palette.warning)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .background(
                            palette.warning.opacity(time.isOverdue ? 0.14 : 0.08),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(time.label)
                    }
                } else {
                    Color.clear
                }
            }
            .frame(height: 36)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .modifier(BoardCard(palette: palette))
    }
}

private struct DeadlineForm: View {
    @Environment(\.readingStyle) private var reading
    @State var draft: DeadlineDraft
    @ObservedObject var store: PlanStore
    let palette: BoardPalette
    let close: (_ added: Bool) -> Void
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        let linkText = draft.linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        let link = PlanDeadline.webLink(linkText)
        let invalidLink = !linkText.isEmpty && link == nil
        let conflict = draft.original.map { !store.plan.deadlineItems.contains($0) } ?? false
        let editingID = conflict ? nil : draft.original?.id

        VStack(alignment: .leading, spacing: 12) {
            Text(draft.original == nil ? "添加 DDL" : "编辑 DDL")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            TextField("会议、交稿或长期待办", text: $draft.title)
                .font(reading.body)
                .accessibilityLabel("事项名称")
                .focused($titleFocused)
            DatePicker("截止时间", selection: $draft.dueAt, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
            VStack(alignment: .leading, spacing: 4) {
                Text("链接（选填）")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.muted)
                TextField("链接（选填）", text: $draft.linkText, prompt: Text("https://…"))
                    .font(.system(size: 13))
                    .accessibilityLabel("链接（选填）")
                if invalidLink {
                    Text("请输入以 http:// 或 https:// 开头的网址")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.warning)
                }
            }
            Toggle("显示倒计时", isOn: $draft.showsCountdown)
            HStack {
                if let id = editingID {
                    Button("删除", role: .destructive) { confirmDelete = true }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.warning)
                        .confirmationDialog("删除这条截止事项？", isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button("删除 DDL", role: .destructive) {
                                if store.removeDeadline(id) { close(false) }
                            }
                        }
                }
                Spacer()
                Button("取消") { close(false) }
                    .keyboardShortcut(.cancelAction)
                Button(conflict ? "另存为新事项" : "保存") {
                    if store.saveDeadline(
                        draft.title,
                        dueAt: draft.dueAt,
                        showsCountdown: draft.showsCountdown,
                        link: link,
                        editing: editingID
                    ) {
                        close(editingID == nil)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(invalidLink || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .controlSize(.small)
        }
        .task {
            await Task.yield()
            if !Task.isCancelled { titleFocused = true }
        }
    }
}

private struct DeadlineDraft: Identifiable {
    let id = UUID()
    let original: PlanDeadline?
    var title: String
    var dueAt: Date
    var showsCountdown: Bool
    var linkText: String
}
