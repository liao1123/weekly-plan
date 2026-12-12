import SwiftUI

struct IdeaBoard: View {
    @ObservedObject var store: PlanStore
    var isActive = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.readingStyle) private var reading
    @FocusState private var captureFocused: Bool
    @FocusState private var searchFocused: Bool
    @State private var searching = false
    @State private var query = ""
    @State private var capture = ""
    @State private var filter: IdeaStatus?
    @State private var editing: PlanIdea?
    @State private var lastOpened: UUID?
    @State private var rowFrames: [UUID: CGRect] = [:]
    @State private var viewportSize: CGSize = .zero
    @GestureState private var dropTarget: UUID?
    @Namespace private var listSpace

    private var palette: BoardPalette { BoardPalette(dark: scheme == .dark) }

    private var visibleIdeas: [PlanIdea] {
        store.plan.ideaItems.reversed().filter { $0.matches(status: filter, query: query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let editing {
                IdeaEditor(store: store, original: editing, palette: palette) { self.editing = nil }
                    .id(editing.id)
            } else {
                if searching {
                    HStack(spacing: 10) {
                        BoardSearchField(
                            label: "搜索 Idea、验证方法和结果", palette: palette,
                            query: $query, focus: $searchFocused
                        )
                        .task(id: isActive) {
                            await Task.yield()
                            if !Task.isCancelled { searchFocused = isActive }
                        }
                        Button("取消") {
                            query = ""
                            searching = false
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.accent)
                        .keyboardShortcut(.cancelAction)
                    }
                } else {
                    captureBox
                }
                if !store.plan.ideaItems.isEmpty || searching {
                    filterBar
                }
                ideaList
            }
            BoardError(store: store, palette: palette)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas)
    }

    private var filterBar: some View {
        HStack(spacing: 2) {
            BoardFilterButton(label: "全部", selected: filter == nil, palette: palette) {
                filter = nil
            }
            ForEach(IdeaStatus.allCases, id: \.self) { status in
                BoardFilterButton(label: status.label, selected: filter == status, palette: palette) {
                    filter = status
                }
            }
            Spacer(minLength: 1)
            if !searching {
                Button {
                    captureFocused = false
                    searching = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .frame(width: 30, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("f", modifiers: .command)
                .accessibilityLabel("搜索 Idea")
                .help("搜索 Idea（⌘F）")
            }
        }
    }

    private var captureBox: some View {
        HStack(spacing: 10) {
            TextField("记下一条 Idea", text: $capture, axis: .vertical)
                .textFieldStyle(.plain)
                .font(reading.body)
                .lineSpacing(reading.lineGap)
                .foregroundStyle(palette.ink)
                .lineLimit(1...4)
                .padding(.vertical, 4)
                .focused($captureFocused)
                .task(id: isActive) {
                    await Task.yield()
                    if !Task.isCancelled { captureFocused = isActive }
                }
                .accessibilityLabel("新的 Idea")

            BoardAddButton(label: "添加 Idea", palette: palette) {
                guard store.addIdea(capture) else { return }
                capture = ""
                if filter != .pending { filter = nil }
                captureFocused = true
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!store.isReady || capture.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("添加 Idea（⌘↩）")
        }
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .modifier(BoardCard(palette: palette))
    }

    private var ideaList: some View {
        let ideas = visibleIdeas
        return ScrollViewReader { proxy in
            ScrollView {
                if ideas.isEmpty {
                    let emptyLabel = filter == nil ? "还没有 Idea" : "这个状态下暂无 Idea"
                    BoardEmptyState(icon: searching ? "magnifyingglass" : "lightbulb",
                                    message: query.isEmpty ? emptyLabel : "没有找到相关 Idea",
                                    palette: palette)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(ideas) { idea in
                            Group {
                                if ideas.count > 1, store.isReady {
                                    reorderableRow(idea)
                                } else {
                                    ideaRow(idea)
                                }
                            }
                            .id(idea.id)
                            if idea.id != ideas.last?.id { Divider() }
                        }
                    }
                    .modifier(BoardCard(palette: palette))
                }
            }
            .coordinateSpace(.named(listSpace))
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { viewportSize = $0 }
            .onAppear {
                if let lastOpened {
                    proxy.scrollTo(lastOpened)
                    self.lastOpened = nil
                }
            }
            .onChange(of: query) { _, _ in
                if let first = ideas.first { proxy.scrollTo(first.id, anchor: .top) }
            }
            .onChange(of: filter) { _, _ in
                if let first = ideas.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    private func reorderableRow(_ idea: PlanIdea) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 28, height: 32)
                .contentShape(Rectangle())
                .gesture(reorderGesture(for: idea.id))
                .help("拖动调整优先级")
                .accessibilityLabel("拖动调整优先级")
                .padding(.leading, 6)

            ideaRow(idea)
        }
        .background(dropTarget == idea.id ? palette.blueWash : Color.clear)
        .onGeometryChange(for: CGRect.self, of: { [listSpace] geometry in
            geometry.frame(in: .named(listSpace))
        }) { frame in
            rowFrames[idea.id] = frame
        }
        .onDisappear { rowFrames.removeValue(forKey: idea.id) }
    }

    private func reorderGesture(for id: UUID) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(listSpace))
            .updating($dropTarget) { value, target, _ in
                target = destination(at: value.location, dragging: id)
            }
            .onEnded { value in
                guard let target = destination(at: value.location, dragging: id) else { return }
                withAnimation(.easeInOut(duration: 0.18)) {
                    _ = store.moveIdea(id, to: target, matching: filter, query: query)
                }
            }
    }

    private func destination(at location: CGPoint, dragging id: UUID) -> UUID? {
        guard CGRect(origin: .zero, size: viewportSize).contains(location) else { return nil }
        return rowFrames.first { $0.key != id && $0.value.contains(location) }?.key
    }

    private func ideaRow(_ idea: PlanIdea) -> some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleMatch = matchingExcerpt(in: idea.title, term: term)
        let statusColor = switch idea.status {
        case .pending: palette.muted
        case .testing: palette.accent
        case .verified: palette.success
        }
        return Button {
            lastOpened = idea.id
            editing = idea
        } label: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(titleMatch ?? idea.title)
                        .font(reading.title)
                        .lineSpacing(reading.lineGap)
                        .foregroundStyle(palette.ink)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if titleMatch == nil, !term.isEmpty {
                        Group {
                            if let method = matchingExcerpt(in: idea.verificationPlan, term: term) {
                                Text("验证方法 · \(method)")
                            } else if let result = matchingExcerpt(in: idea.verificationResult, term: term) {
                                Text("验证结果 · \(result)")
                            }
                        }
                        .font(.system(size: reading.size - 1))
                        .lineSpacing(reading.lineGap)
                        .foregroundStyle(palette.muted)
                        .lineLimit(2)
                    }
                    Text(idea.createdAt.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN"))))
                        .font(reading.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(idea.status.label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(statusColor)
                    .fixedSize()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(statusColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.muted)
                    .padding(.top, 6)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
                .padding(.vertical, reading.itemInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("编辑 Idea 和验证记录")
    }
}

private struct IdeaEditor: View {
    @Environment(\.readingStyle) private var reading
    @ObservedObject var store: PlanStore
    let original: PlanIdea
    let palette: BoardPalette
    let close: () -> Void

    @State private var draft: PlanIdea
    @State private var confirmDelete = false

    init(store: PlanStore, original: PlanIdea, palette: BoardPalette, close: @escaping () -> Void) {
        self.store = store
        self.original = original
        self.palette = palette
        self.close = close
        _draft = State(initialValue: original)
    }

    var body: some View {
        let conflict = !store.plan.ideaItems.contains(original)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("编辑 Idea")
                    .font(reading.heading)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !conflict {
                    Button("删除", role: .destructive) { confirmDelete = true }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.warning)
                }
                Button("取消", action: close)
                    .keyboardShortcut(.cancelAction)
                Button(conflict ? "另存为新 Idea" : "保存") {
                    let saved = conflict ? store.addIdea(draft.title, details: draft)
                                         : store.saveIdea(draft, replacing: original)
                    if saved { close() }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("保存（⌘↩）")
            }
            .controlSize(.small)

            if conflict {
                Text("原想法已在别处修改或删除。另存会保留当前的验证状态、方法和结果。")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.warning)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    field("想法", placeholder: "写下想法", text: $draft.title, lines: 1...4)
                    Picker("验证状态", selection: $draft.status) {
                        ForEach(IdeaStatus.allCases, id: \.self) { status in
                            Text(status.label).tag(status)
                        }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    field("验证方法", placeholder: "要做的实验、对照或下一步", text: $draft.verificationPlan, lines: 2...6)
                    field("验证结果", placeholder: "结论、指标或证据链接", text: $draft.verificationResult, lines: 2...6)
                }
            }
        }
        .confirmationDialog("删除这条 Idea？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除 Idea", role: .destructive) {
                if store.removeIdea(original) { close() }
            }
        }
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>, lines: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.muted)
            TextField(placeholder, text: text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(reading.body)
                .lineSpacing(reading.lineGap)
                .foregroundStyle(palette.ink)
                .lineLimit(lines)
                .accessibilityLabel(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(reading.itemInset)
        .modifier(BoardCard(palette: palette))
    }
}
