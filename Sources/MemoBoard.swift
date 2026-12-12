import AppKit
import SwiftUI

struct MemoBoard: View {
    @Environment(\.readingStyle) private var reading
    @ObservedObject var store: PlanStore
    let palette: BoardPalette
    let isActive: Bool
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var selection: PlanMemo?
    @State private var isWriting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isWriting {
                MemoEditor(store: store, palette: palette, memo: selection, isActive: isActive) {
                    isWriting = false
                }
            } else {
                HStack(spacing: 10) {
                    BoardSearchField(label: "搜索随记", palette: palette, query: $query, focus: $searchFocused)
                    BoardAddButton(label: "新建随记", palette: palette) {
                        query = ""
                        selection = nil
                        isWriting = true
                    }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!store.isReady)
                    .help("新建随记（⌘N）")
                }
                memoList
            }
            BoardError(store: store, palette: palette)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas)
        .onChange(of: isActive) { _, active in
            if !active { searchFocused = false }
        }
    }

    private var memoList: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = store.plan.memoItems.filter { term.isEmpty || $0.text.localizedStandardContains(term) }
        let days = Dictionary(grouping: matches, by: { Calendar.autoupdatingCurrent.startOfDay(for: $0.createdAt) })

        return ScrollViewReader { proxy in
            ScrollView {
                if days.isEmpty {
                    BoardEmptyState(
                        icon: term.isEmpty ? "square.and.pencil" : "magnifyingglass",
                        message: term.isEmpty ? "点「＋」写下第一条随记" : "没有找到相关随记",
                        palette: palette
                    )
                } else {
                    LazyVStack(alignment: .leading, spacing: reading.itemInset - 3) {
                        ForEach(days.keys.sorted(by: >), id: \.self) { date in
                            Text(date.formatted(.dateTime.year().month().day().weekday().locale(Locale(identifier: "zh_CN"))))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.muted)
                                .padding(.top, 7)
                                .padding(.leading, 2)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(days[date, default: []].sorted { $0.createdAt > $1.createdAt }) { memo in
                                memoRow(memo, term: term).id(memo.id)
                            }
                        }
                    }
                }
            }
            .onAppear {
                if let selection {
                    proxy.scrollTo(selection.id)
                    self.selection = nil
                }
            }
            .onChange(of: term) { _, _ in
                if let firstDay = days.keys.max() { proxy.scrollTo(firstDay, anchor: .top) }
            }
        }
    }

    private func memoRow(_ memo: PlanMemo, term: String) -> some View {
        let lines = memo.text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(maxSplits: 1, whereSeparator: \.isNewline)
        let title = lines.first.map(String.init) ?? "空白随记"
        return Button {
            selection = memo
            isWriting = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(matchingExcerpt(in: title, term: term) ?? title)
                        .font(reading.title)
                        .lineSpacing(reading.lineGap)
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                    if lines.count > 1 {
                        let body = String(lines[1])
                        Text(matchingExcerpt(in: body, term: term) ?? body)
                            .font(.system(size: reading.size - 1))
                            .lineSpacing(reading.lineGap)
                            .foregroundStyle(palette.muted)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(memo.createdAt, format: .dateTime.hour().minute().locale(Locale(identifier: "zh_CN")))
                    .font(reading.caption)
                    .monospacedDigit()
                    .foregroundStyle(palette.muted)
            }
            .padding(.vertical, reading.itemInset)
            .padding(.horizontal, reading.itemInset + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(BoardCard(palette: palette))
    }
}

private struct MemoEditor: View {
    @Environment(\.readingStyle) private var reading
    @ObservedObject var store: PlanStore
    let palette: BoardPalette
    let isActive: Bool
    let close: () -> Void
    @State private var saved: PlanMemo?
    @State private var text: String
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    @FocusState private var focused: Bool

    init(store: PlanStore, palette: BoardPalette, memo: PlanMemo?, isActive: Bool, close: @escaping () -> Void) {
        self.store = store
        self.palette = palette
        self.isActive = isActive
        self.close = close
        _saved = State(initialValue: memo)
        _text = State(initialValue: memo?.text ?? "")
    }

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var changed: Bool { !empty && text != saved?.text }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if persist() { close() } else { confirmDiscard = true }
                } label: {
                    Label("全部随记", systemImage: "chevron.left")
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accent)

                Spacer()
                if empty, let saved, !saved.text.isEmpty {
                    Button("恢复原文") { text = saved.text }
                        .help("保留上次保存的正文")
                } else if changed, let saved, !store.plan.memoItems.contains(saved) {
                    Button("另存为新随记") {
                        if let copy = store.addMemo(text) {
                            self.saved = copy
                            saveFailed = false
                        }
                    }
                } else if changed, saveFailed {
                    Button("重试保存") { _ = persist() }
                } else if saved != nil || changed {
                    Text(changed ? "正在保存…" : "已保存")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.muted)
                }
                if saved != nil {
                    Button { confirmDelete = true } label: { Image(systemName: "trash") }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.muted)
                        .accessibilityLabel("删除随记")
                        .help("删除随记")
                }
            }
            .frame(minHeight: 28)

            VStack(alignment: .leading, spacing: 10) {
                Text(saved?.createdAt ?? .now, format: .dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN")))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                    .padding(.leading, 5)
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .font(.system(size: reading.size + 1))
                        .lineSpacing(reading.lineGap + 2)
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .focused($focused)
                        .accessibilityLabel("随记正文")
                    if text.isEmpty {
                        Text("写下此刻的想法…")
                            .font(.system(size: reading.size + 1))
                            .foregroundStyle(palette.muted)
                            .padding(.horizontal, 5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(reading.itemInset + 2)
            .modifier(BoardCard(palette: palette))
        }
        .task(id: isActive) {
            if isActive {
                await Task.yield()
                guard !Task.isCancelled else { return }
                focused = true
            } else {
                focused = false
            }
        }
        .task(id: text) {
            guard changed else { return }
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            _ = persist()
        }
        .onChange(of: isActive) { _, active in
            if !active { _ = persist() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.willCloseNotification),
                   NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification))) { _ in
            _ = persist()
        }
        .confirmationDialog("删除这条随记？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                guard let saved, store.removeMemo(saved) else { return }
                close()
            }
        }
        .alert("有修改尚未保存", isPresented: $confirmDiscard) {
            Button("继续编辑", role: .cancel) {}
            Button("放弃修改并返回", role: .destructive, action: close)
        }
    }

    private func persist() -> Bool {
        guard changed else { return true }
        if var original = saved {
            guard store.saveMemo(text, replacing: original) else {
                saveFailed = true
                return false
            }
            original.text = text
            saved = original
        } else {
            guard let newMemo = store.addMemo(text) else {
                saveFailed = true
                return false
            }
            saved = newMemo
        }
        saveFailed = false
        return true
    }
}
