import SwiftUI
import ToolsetCore

struct MessageLauncher: View {
    @ObservedObject var library: MessageLibrary
    weak var panel: LauncherPanel?
    let use: (Message, Bool) -> Void
    let manage: () -> Void
    @State private var query = ""
    @State private var index = 0
    @State private var editor: Message?
    @FocusState private var focused: Bool

    var body: some View {
        let results = library.matches(query)
        let selected = results.indices.contains(index) ? results[index] : nil
        let pins = library.pins
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                TextField("Search messages, groups or content", text: $query)
                    .textFieldStyle(.plain).font(.title3).focused($focused)
                Button { editor = Message() } label: { Image(systemName: "plus") }.help("New message (⌘N)")
                Button(action: manage) { Image(systemName: "gearshape") }.help("Manage messages (⌘,)")
            }.buttonStyle(.glass).padding(16)
            Divider()
            if results.isEmpty {
                ContentUnavailableView {
                    Label(library.items.isEmpty ? "No saved messages" : "No matching messages", systemImage: "text.bubble")
                } actions: { Button("New Message…") { editor = Message() } }
            } else {
                HStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { i, item in
                                    Button { index = i; focused = true } label: {
                                        HStack {
                                            Image(systemName: item.pinned ? "star.fill" : "text.bubble")
                                            VStack(alignment: .leading) {
                                                Text(item.name).fontWeight(.medium)
                                                Text(item.group.isEmpty ? "Ungrouped" : item.group).font(.caption).opacity(0.8)
                                            }.lineLimit(1)
                                            Spacer()
                                            if let n = pins.firstIndex(of: item) { Text("⌘\(n + 1)") }
                                        }.padding(10).contentShape(Rectangle())
                                            .foregroundStyle(index == i ? Color.white : .primary)
                                            .background(index == i ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 12))
                                    }.buttonStyle(.plain).id(i)
                                }
                            }.padding(8)
                        }.onChange(of: index) { proxy.scrollTo(index) }
                        .onChange(of: query) { proxy.scrollTo(0, anchor: .top) }
                    }.frame(width: 295)
                    Divider()
                    if let selected {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(selected.name).font(.headline).lineLimit(1)
                                Spacer()
                                Button("Edit") { editor = selected }.help("Edit (⌘E)")
                                Button("Insert") { use(selected, true) }
                            }
                            ScrollView {
                                Text(verbatim: selected.content).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
                            }.id(selected.id)
                        }.padding(18)
                    }
                }
            }
            Divider()
            HStack {
                Text("\(results.count) of \(library.items.count)")
                Spacer()
                Text("↑↓ Select     ⌘N New     ⌘E Edit     ⌘C Copy     ↩ Insert")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 9)
        }.frame(width: 820, height: 480)
        .sheet(item: $editor, onDismiss: { focused = true }) { MessageEditor(library: library, item: $0) }
        .onChange(of: query) { index = 0 }
        .onChange(of: library.items) { index = 0 }
        .onAppear {
            focused = true
            panel?.moveSelection = { step in index = max(0, min(index + step, library.matches(query).count - 1)) }
            panel?.openSelection = { if let item = current() { use(item, true) } }
            panel?.command = { key in
                switch key {
                case ",": manage()
                case "n": editor = Message()
                case "e": editor = current()
                case "c": if let item = current() { use(item, false) }
                default:
                    guard let n = Int(key), library.pins.indices.contains(n - 1) else { return false }
                    use(library.pins[n - 1], true)
                }
                return true
            }
        }
    }

    private func current() -> Message? {
        let list = library.matches(query)
        return list.indices.contains(index) ? list[index] : nil
    }
}
