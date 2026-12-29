import SwiftUI
import ImageIO
import ToolsetCore

struct HistoryView: View {
    @ObservedObject var history: History
    weak var panel: LauncherPanel?
    let paste: (Clip) -> Void
    @State private var selection: URL?

    private var current: Clip? {
        history.clips.first { $0.id == selection } ?? history.clips.first
    }

    var body: some View {
        HStack(spacing: 0) {
            if let clip = current {
                list.frame(width: 310)
                    .background(Color.primary.opacity(0.035))
                Divider()
                preview(clip).id(clip.id).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Clipboard is empty", systemImage: "clipboard")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.onAppear {
            panel?.moveSelection = { delta in
                let clips = history.clips
                guard !clips.isEmpty else { return }
                let index = clips.firstIndex { $0.id == selection } ?? 0
                selection = clips[max(0, min(clips.count - 1, index + delta))].id
            }
            panel?.openSelection = { if let current { paste(current) } }
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(history.clips) { clip in
                        let active = current?.id == clip.id
                        Button { selection = clip.id } label: {
                            HStack(spacing: 10) {
                                if clip.image {
                                    ClipThumbnail(url: clip.id)
                                } else {
                                    Image(systemName: "text.alignleft").frame(width: 30)
                                        .foregroundStyle(active ? Color.white : .secondary)
                                }
                                Text(verbatim: clip.title).lineLimit(1)
                                Spacer(minLength: 0)
                            }.padding(.horizontal, 10).frame(height: 42).foregroundStyle(active ? Color.white : .primary)
                                .background(active ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 10)
            }.padding(.vertical, 12).onChange(of: current?.id) { if let current { proxy.scrollTo(current.id) } }
        }
    }

    @ViewBuilder private func preview(_ clip: Clip) -> some View {
        if clip.image, let image = NSImage(contentsOf: clip.id) {
            Image(nsImage: image).resizable().scaledToFit().padding(16)
        } else if !clip.image, let text = try? String(contentsOf: clip.id, encoding: .utf8) {
            ScrollView {
                Text(verbatim: text).font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(18)
            }
        } else {
            Text("Preview unavailable")
        }
    }
}

private struct ClipThumbnail: View {
    let url: URL
    @State private var thumbnail: CGImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 2).resizable().scaledToFit()
            } else {
                Image(systemName: "photo")
            }
        }
        .frame(width: 30, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .task(id: url) {
            thumbnail = await Task.detached(priority: .utility) { [url] () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 60
                ] as CFDictionary)
            }.value
        }
    }
}
