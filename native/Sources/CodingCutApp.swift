import AppKit
import AVKit
import CoreText
import ImageIO
import PDFKit
import SwiftUI

private let paper = Color.white
private let ink = Color(white: 0.10)
private let shade = Color(white: 0.38)
private let sidebar = Color(white: 0.965)
private let ruleColor = Color(white: 0.89)
private let selectedGray = Color(white: 0.90)

@main
struct CodingCutApp: App {
    @StateObject private var library = LibraryModel()

    var body: some Scene {
        Window("VM Workbench", id: "workspace") {
            WorkspaceView(library: library)
                .preferredColorScheme(.light)
                .frame(minWidth: 780, minHeight: 515)
        }
        .defaultSize(width: 1180, height: 786)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开素材库…", action: library.chooseLibrary)
                    .keyboardShortcut("o")
                Button("刷新素材库", action: library.refresh)
                    .keyboardShortcut("r")
            }
        }
    }
}

struct WorkspaceView: View {
    @ObservedObject var library: LibraryModel
    @State private var query = ""
    @State private var filter: AssetKind?
    @State private var visitedFolder: [String]?
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private let refreshClock = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(ruleColor).frame(height: 1)
            HStack(spacing: 0) {
                assetLibrary.frame(width: 348)
                Rectangle().fill(ruleColor).frame(width: 1)
                if let entry = library.selected {
                    AssetDetail(entry: entry).id(entry.id)
                } else {
                    emptyDetail
                }
            }
        }
        .background(paper)
        .foregroundStyle(ink)
        .tint(ink)
        .onReceive(refreshClock) { _ in library.refresh() }
        .onChange(of: library.root) {
            query = ""
            filter = nil
            visitedFolder = nil
        }
        .alert("删除失败", isPresented: Binding(
            get: { library.deletionError != nil },
            set: { if !$0 { library.deletionError = nil } }
        )) {
            Button("知道了") { library.deletionError = nil }
        } message: {
            Text(library.deletionError ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
            Text("VM Workbench")
                .font(.system(size: 20, weight: .bold))
                .tracking(-0.65)
                .accessibilityAddTraits(.isHeader)
            Rectangle().fill(ruleColor).frame(width: 1, height: 18).padding(.horizontal, 2)
            Image(systemName: "folder").font(.system(size: 13)).foregroundStyle(shade)
            Text(library.root?.lastPathComponent ?? "选择本地素材库")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(shade)
                .lineLimit(1)
                .help(library.root?.path ?? "")
            Spacer(minLength: 10)
            Button("打开库", systemImage: "folder", action: library.chooseLibrary)
                .buttonStyle(WorkbenchButton())
                .help("选择本地素材库")
        }
        .padding(.horizontal, 21)
        .frame(height: 60)
    }

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var categoryRoot: [String] {
        guard let filter else { return [] }
        let names = filter == .image ? [filter.label, "图片与道具"] : [filter.label]
        return names.map { [$0] }.first { library.snapshot.folders.contains($0) } ?? []
    }

    private var currentFolder: [String] {
        let root = categoryRoot
        var path = visitedFolder ?? root
        guard path.starts(with: root) else { return root }
        while path.count > root.count && !library.snapshot.folders.contains(path) { path.removeLast() }
        return path
    }

    private var currentDirectory: URL? {
        guard let root = library.root else { return nil }
        return currentFolder.reduce(root) { $0.appendingPathComponent($1, isDirectory: true) }
    }

    private var visibleEntries: [LibraryEntry] {
        if searchTerm.isEmpty && !categoryRoot.isEmpty { return library.entries }
        return library.entries.filter { entry in filter == nil || entry.kind == filter }
    }

    private var folderCards: [FolderCardInfo] {
        guard searchTerm.isEmpty else { return [] }
        let parent = currentFolder
        let entries = visibleEntries
        return library.snapshot.folders.compactMap { path -> FolderCardInfo? in
            guard path.count == parent.count + 1, path.starts(with: parent) else { return nil }
            let contents = entries.filter { $0.folder.starts(with: path) }
            if filter != nil && categoryRoot.isEmpty && contents.isEmpty { return nil }
            let first = contents.first { $0.folder == path } ?? contents.first
            return FolderCardInfo(path: path, count: contents.count, cover: first)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var assetCards: [LibraryEntry] {
        guard !searchTerm.isEmpty else {
            let current = currentFolder
            return visibleEntries.filter { $0.folder == current }
        }
        return visibleEntries.filter { entry in
            [entry.name, entry.group, entry.summary, entry.source].compactMap { $0 }.contains {
                $0.localizedCaseInsensitiveContains(searchTerm)
            }
        }
    }

    private var folderNavigation: some View {
        HStack(spacing: 7) {
            if searchTerm.isEmpty && currentFolder.count > categoryRoot.count {
                Button {
                    visitedFolder = Array(currentFolder.dropLast())
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 25, height: 25)
                        .background(paper, in: RoundedRectangle(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ruleColor) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回上级文件夹")
                .help("返回上级文件夹")
            }
            Text(searchTerm.isEmpty
                 ? (currentFolder.isEmpty ? "文件夹" : currentFolder.joined(separator: " / "))
                 : "搜索结果")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(shade)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 27)
        .padding(.horizontal, 17)
        .padding(.bottom, 7)
    }

    private var libraryGrid: some View {
        let folders = folderCards
        let assets = assetCards
        return ScrollView {
            if folders.isEmpty && assets.isEmpty {
                Text(library.root == nil ? "打开一个文件夹开始" : searchTerm.isEmpty ? "这个文件夹还没有素材" : "没有匹配的素材")
                    .font(.system(size: 13))
                    .foregroundStyle(shade)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                    ForEach(folders) { folder in
                        FolderGridCard(folder: folder, library: library) {
                            visitedFolder = folder.path
                        }
                    }
                    ForEach(assets) { entry in
                        AssetGridCard(entry: entry,
                                      subtitle: searchTerm.isEmpty ? entry.kind.label : entry.group,
                                      library: library)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 17)
            }
        }
        .id(currentFolder)
    }

    private var assetLibrary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("素材库").font(.system(size: 18, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(library.entries.count) 项").font(.caption).foregroundStyle(shade)
            }
            .padding(.horizontal, 18)
            .padding(.top, 21)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(shade)
                TextField("搜索素材", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("搜索素材")
                if !query.isEmpty {
                    Button("清除搜索", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(shade)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 35)
            .background(paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(ruleColor) }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            ScrollView(.horizontal) {
                HStack(spacing: 3) {
                    filterButton(nil)
                    ForEach(AssetKind.allCases, id: \.self) { kind in filterButton(kind) }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 12)
            .padding(.bottom, 10)

            folderNavigation
            libraryGrid
            Rectangle().fill(ruleColor).frame(height: 1)
            Button {
                if let folder = currentDirectory { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "externaldrive").font(.system(size: 12))
                    Text(currentDirectory?.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") ?? "本地文件夹")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11))
                .foregroundStyle(shade)
                .padding(.horizontal, 16)
                .frame(height: 39)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(currentDirectory == nil)
            .help(currentDirectory?.path ?? "")
        }
        .background(sidebar)
    }

    private func filterButton(_ kind: AssetKind?) -> some View {
        Button(kind?.label ?? "全部") {
            filter = kind
            visitedFolder = nil
        }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background(filter == kind ? ink : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(filter == kind ? paper : shade)
            .buttonStyle(.plain)
            .accessibilityAddTraits(filter == kind ? .isSelected : [])
    }

    private var emptyDetail: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder")
                .font(.system(size: 31, weight: .light))
                .foregroundStyle(shade)
            Text(library.scanError == nil ? "打开一个素材库" : "无法读取这个文件夹")
                .font(.title2.weight(.semibold))
            Text(library.scanError ?? "选择一个文件夹，查看里面的动效、媒体和拆解笔记。")
                .foregroundStyle(shade)
            Button("选择文件夹", systemImage: "folder", action: library.chooseLibrary)
                .buttonStyle(WorkbenchButton(prominent: true))
                .padding(.top, 5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FolderGridCard: View {
    let folder: FolderCardInfo
    @ObservedObject var library: LibraryModel
    let open: () -> Void
    @State private var showsDeleteConfirmation = false

    var body: some View {
        Button(action: open) {
            LibraryCard(title: folder.name, subtitle: "\(folder.count) 项", active: false) {
                FolderThumbnail(entry: folder.cover)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开文件夹 " + folder.name)
        .accessibilityValue("\(folder.count) 项")
        .overlay {
            RightClickTarget { showsDeleteConfirmation = true }
        }
        .popover(isPresented: $showsDeleteConfirmation, arrowEdge: .trailing) {
            DeleteConfirmation(title: "是否删除文件夹？", name: folder.name,
                               detail: "文件夹及其中所有内容将移入废纸篓。") {
                showsDeleteConfirmation = false
            } confirm: {
                showsDeleteConfirmation = false
                library.deleteFolder(folder.path)
            }
        }
    }
}

private struct AssetGridCard: View {
    let entry: LibraryEntry
    let subtitle: String
    @ObservedObject var library: LibraryModel
    @State private var showsDeleteConfirmation = false

    var body: some View {
        Button {
            library.selection = entry.id
        } label: {
            LibraryCard(title: entry.name,
                        subtitle: subtitle,
                        active: library.selection == entry.id) {
                AssetThumbnail(entry: entry)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开 " + entry.name)
        .accessibilityAddTraits(library.selection == entry.id ? .isSelected : [])
        .overlay {
            RightClickTarget { showsDeleteConfirmation = true }
        }
        .popover(isPresented: $showsDeleteConfirmation, arrowEdge: .trailing) {
            DeleteConfirmation(title: "是否删除素材？", name: entry.name, detail: nil) {
                showsDeleteConfirmation = false
            } confirm: {
                showsDeleteConfirmation = false
                library.delete(entry)
            }
        }
    }
}

private struct DeleteConfirmation: View {
    let title: String
    let name: String
    let detail: String?
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(shade)
                .lineLimit(2)
            if let detail {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(shade)
            }
            HStack(spacing: 8) {
                Button("取消", action: cancel)
                    .buttonStyle(WorkbenchButton())
                Button("确认", action: confirm)
                    .buttonStyle(WorkbenchButton(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 220, alignment: .leading)
    }
}

private struct RightClickTarget: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> RightClickView {
        RightClickView()
    }

    func updateNSView(_ view: RightClickView, context: Context) {
        view.action = action
    }
}

private final class RightClickView: NSView {
    var action: (() -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
    }

    override func rightMouseDown(with event: NSEvent) {
        action?()
    }
}

private struct WorkbenchButton: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(prominent ? paper : ink)
            .padding(.horizontal, 11)
            .frame(height: 33)
            .background(prominent ? ink.opacity(configuration.isPressed ? 0.78 : 1) : sidebar,
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(prominent ? Color.clear : ruleColor) }
    }
}

private struct FolderCardInfo: Identifiable {
    let path: [String]
    let count: Int
    let cover: LibraryEntry?

    var id: [String] { path }
    var name: String { path.last ?? "" }
}

private struct LibraryCard<Cover: View>: View {
    let title: String
    let subtitle: String
    let active: Bool
    @ViewBuilder var cover: Cover
    @State private var hovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cover
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.top, 8)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(shade)
                .lineLimit(1)
                .padding(.top, 4)
        }
        .padding(7)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(active ? selectedGray : hovered ? Color(white: 0.98) : paper, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(active ? shade : ruleColor) }
        .contentShape(RoundedRectangle(cornerRadius: 9))
        .onHover { hovered = $0 }
        .help(title)
    }
}

private struct FolderThumbnail: View {
    let entry: LibraryEntry?

    var body: some View {
        if let entry {
            AssetThumbnail(entry: entry)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(paper)
                        .padding(4)
                        .background(ink.opacity(0.72), in: RoundedRectangle(cornerRadius: 4))
                        .padding(5)
                }
        } else {
            Color(white: 0.94)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    Text("暂无素材")
                        .font(.system(size: 11))
                        .foregroundStyle(shade)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

private enum ThumbnailContent {
    case image(NSImage)
    case excerpt([String], isCode: Bool)
    case waveform([Float])
    case font(String)
}

private final class CachedThumbnail {
    let content: ThumbnailContent
    init(_ content: ThumbnailContent) { self.content = content }
}

private struct AssetThumbnail: View {
    let entry: LibraryEntry
    @State private var content: ThumbnailContent?

    private static let cache: NSCache<NSString, CachedThumbnail> = {
        let cache = NSCache<NSString, CachedThumbnail>()
        cache.countLimit = 120
        return cache
    }()

    private var key: String {
        [entry.id, entry.thumbnail?.path, entry.preview?.path, entry.notes?.path,
         entry.modified.map { String($0.timeIntervalSince1970) }]
            .compactMap { $0 }.joined(separator: "\u{1F}")
    }

    var body: some View {
        Color(white: 0.94)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay { preview }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
            .task(id: key) { await load() }
    }

    @ViewBuilder private var preview: some View {
        switch content {
        case .image(let image):
            Image(nsImage: image).resizable().scaledToFill()
        case .excerpt(let lines, let isCode):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(line)
                        .font(.system(size: index == 0 ? 10 : 8,
                                      weight: index == 0 ? .semibold : .regular,
                                      design: isCode ? .monospaced : .default))
                        .foregroundStyle(index == 0 ? ink : shade)
                        .lineLimit(1)
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .waveform(let peaks):
            Canvas { context, size in
                guard !peaks.isEmpty else { return }
                let spacing = size.width / CGFloat(peaks.count)
                var path = Path()
                for (index, peak) in peaks.enumerated() {
                    let x = spacing * (CGFloat(index) + 0.5)
                    let halfHeight = max(1, size.height * 0.38 * CGFloat(peak))
                    path.move(to: CGPoint(x: x, y: size.height / 2 - halfHeight))
                    path.addLine(to: CGPoint(x: x, y: size.height / 2 + halfHeight))
                }
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
            }
            .padding(.horizontal, 10)
        case .font(let name):
            Text("Aa 字")
                .font(.custom(name, size: 28))
                .foregroundStyle(ink)
        case nil:
            Image(systemName: entry.kind.icon)
                .font(.system(size: 23))
                .foregroundStyle(shade)
        }
    }

    @MainActor private func load() async {
        let cacheKey = key as NSString
        content = nil
        if let cached = Self.cache.object(forKey: cacheKey) {
            content = cached.content
            return
        }

        var seen: Set<URL> = []
        let candidates = [entry.thumbnail, entry.preview, entry.notes].compactMap { $0 }.filter { seen.insert($0).inserted }
        for file in candidates {
            if Task.isCancelled { return }
            guard let loaded = await makePreview(for: file) else { continue }
            if Task.isCancelled { return }
            content = loaded
            Self.cache.setObject(CachedThumbnail(loaded), forKey: cacheKey)
            return
        }
    }

    @MainActor private func makePreview(for file: URL) async -> ThumbnailContent? {
        switch AssetKind.file(file) {
        case .image:
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: 360] as CFDictionary
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
                .map { .image(NSImage(cgImage: $0, size: .zero)) }
        case .video:
            let asset = AVURLAsset(url: file)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 360, height: 240)
            let duration = (try? await asset.load(.duration))?.seconds ?? 0
            let time = duration.isFinite && duration > 0 ? min(1, duration * 0.22) : 0
            let frame = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
            return frame.map { .image(NSImage(cgImage: $0.image, size: .zero)) }
        case .audio:
            return await Task.detached(priority: .utility) { audioPeaks(file) }.value
                .map { .waveform($0) }
        case .font:
            return previewFontName(file).map { .font($0) }
        case .note, .code:
            if file.pathExtension.lowercased() == "pdf" {
                return PDFDocument(url: file)?.page(at: 0)
                    .map { .image($0.thumbnail(of: CGSize(width: 320, height: 240), for: .cropBox)) }
            }
            let lines = await Task.detached(priority: .utility) { documentExcerpt(file) }.value
            return lines.isEmpty ? nil : .excerpt(lines, isCode: AssetKind.file(file) == .code)
        default:
            return nil
        }
    }
}

private func documentExcerpt(_ url: URL) -> [String] {
    guard let reader = try? FileHandle(forReadingFrom: url) else { return [] }
    defer { try? reader.close() }
    guard let prefix = try? reader.read(upToCount: 5_000) else { return [] }
    let lines = String(decoding: prefix, as: UTF8.self).components(separatedBy: .newlines)
    let markdown = url.pathExtension.lowercased() == "md"
    let first = markdown && lines.first == "---" ? (lines.dropFirst().firstIndex(of: "---").map { $0 + 1 } ?? 0) : 0
    return Array(lines.dropFirst(first).lazy
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
        .prefix(5)
        .map { line in
            if markdown && line.hasPrefix("#") {
                return String(line.drop(while: { $0 == "#" || $0 == " " }))
            }
            return line
        })
}

private func audioPeaks(_ url: URL) -> [Float]? {
    guard let audio = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false) else { return nil }
    let sampleCount = min(audio.length, 384_000)
    guard sampleCount > 0,
          let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(sampleCount)),
          (try? audio.read(into: buffer)) != nil, let samples = buffer.floatChannelData else { return nil }
    let frames = Int(buffer.frameLength)
    guard frames > 0 else { return nil }
    let bars = min(32, frames)
    let peaks = (0..<bars).map { bar -> Float in
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            for frame in (bar * frames / bars)..<((bar + 1) * frames / bars) {
                let sample = samples[channel][frame]
                if sample.isFinite { peak = max(peak, abs(sample)) }
            }
        }
        return peak
    }
    let maxPeak = peaks.max() ?? 0
    return maxPeak > 0 ? peaks.map { $0 / maxPeak } : peaks
}

private func previewFontName(_ url: URL) -> String? {
    guard let font = CGDataProvider(url: url as CFURL).flatMap(CGFont.init), let name = font.postScriptName else { return nil }
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    return name as String
}

private enum DetailTab: String, CaseIterable {
    case preview = "预览"
    case notes = "说明"
    case files = "文件"
}

private struct AssetDetail: View {
    let entry: LibraryEntry
    @State private var tab: DetailTab = .preview
    @State private var detailFile: URL?

    private var document: URL? { detailFile ?? entry.notes }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(entry.group, systemImage: entry.kind.icon)
                            .font(.system(size: 12))
                            .foregroundStyle(shade)
                        Text(entry.name).font(.system(size: 30, weight: .bold))
                            .tracking(-0.5)
                            .accessibilityAddTraits(.isHeader)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 12)
                    if entry.isDemo {
                        Text("模板演示").font(.caption.weight(.medium))
                            .padding(.vertical, 5).padding(.horizontal, 8)
                            .background(sidebar, in: RoundedRectangle(cornerRadius: 5))
                    }
                    Button("在访达中显示", systemImage: "arrow.up.forward.square") {
                        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(WorkbenchButton())
                    .help("在访达中显示")
                }

                HStack(spacing: 8) {
                    ForEach(DetailTab.allCases, id: \.self) { option in
                        Button(option.rawValue) { tab = option }
                            .font(.system(size: 13, weight: tab == option ? .semibold : .medium))
                            .foregroundStyle(tab == option ? ink : shade)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(tab == option ? sidebar : .clear, in: RoundedRectangle(cornerRadius: 6))
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tab == option ? .isSelected : [])
                    }
                }
                Rectangle().fill(ruleColor).frame(height: 1)

                switch tab {
                case .preview: preview
                case .notes: notes
                case .files: files
                }
            }
            .frame(maxWidth: 1000)
            .padding(.horizontal, 36)
            .padding(.vertical, 25)
            .frame(maxWidth: .infinity)
        }
        .background(paper)
        .onAppear {
            if entry.preview == nil && entry.notes != nil { tab = .notes }
        }
    }

    @ViewBuilder private var preview: some View {
        if let url = entry.preview, let kind = AssetKind.file(url) {
            switch kind {
            case .video, .audio:
                PlayerSection(url: url, kind: kind, poster: entry.thumbnail, shots: entry.shots)
                    .id(url.path + String(entry.modified?.timeIntervalSince1970 ?? 0))
            case .image:
                if let image = NSImage(contentsOf: url) {
                    Image(nsImage: image)
                        .resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 490)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .accessibilityLabel(entry.name)
                } else { unavailable("无法预览这个图片文件。") }
            case .font:
                FontSample(url: url, name: entry.name)
            default:
                unavailable("这个条目的预览文件可在「文件」里查看。")
            }
        } else {
            unavailable("这个条目还没有可播放的预览。")
        }
        metadata
    }

    @ViewBuilder private var notes: some View {
        if let document {
            DocumentContent(url: document)
        } else if let summary = entry.summary {
            Text(summary).textSelection(.enabled)
        } else {
            unavailable("这里还没有拆解说明。")
        }
        metadata
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let summary = entry.summary, tab == .preview { Text(summary).font(.system(size: 14)) }
            if let time = entry.sourceTime { Label(time, systemImage: "clock").font(.system(size: 12)).foregroundStyle(shade) }
            if let source = entry.source { Text(source).font(.system(size: 12)).foregroundStyle(shade) }
            if let license = entry.license { Text(license).font(.system(size: 12)).foregroundStyle(shade) }
        }
        .lineSpacing(4)
        .textSelection(.enabled)
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(entry.files, id: \.self) { file in
                HStack(spacing: 10) {
                    Image(systemName: (AssetKind.file(file) ?? .code).icon)
                        .foregroundStyle(shade)
                        .frame(width: 17)
                    Text(displayPath(file)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 10)
                    if [.note, .code].contains(AssetKind.file(file)), file.pathExtension != "pdf" {
                        Button("查看") { detailFile = file; tab = .notes }
                            .buttonStyle(WorkbenchButton())
                    }
                    Button("在访达中显示", systemImage: "arrow.up.forward.square") {
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(WorkbenchButton())
                    .help("在访达中显示 " + file.lastPathComponent)
                }
                .font(.system(size: 13))
                .padding(.vertical, 5)
                Divider()
            }
        }
    }

    private func displayPath(_ file: URL) -> String {
        let prefix = entry.url.path + "/"
        return file.path.hasPrefix(prefix) ? String(file.path.dropFirst(prefix.count)) : file.lastPathComponent
    }

    private func unavailable(_ text: String) -> some View {
        Label(text, systemImage: "doc.text")
            .font(.system(size: 13))
            .foregroundStyle(shade)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(sidebar, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct DocumentContent: View {
    let url: URL
    @State private var content: String?

    var body: some View {
        Group {
            if let content {
                Text(richText(content))
                    .font(url.pathExtension == "md" ? .system(size: 14) : .system(size: 13, design: .monospaced))
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("可在访达中打开此文件。").foregroundStyle(shade)
            }
        }
        .task(id: url) {
            guard url.pathExtension.lowercased() != "pdf" else { return }
            content = await Task.detached {
                guard let reader = try? FileHandle(forReadingFrom: url) else { return nil as String? }
                defer { try? reader.close() }
                guard let data = try? reader.read(upToCount: 220_000) else { return nil }
                return String(decoding: data, as: UTF8.self)
            }.value
        }
    }

    private func richText(_ value: String) -> AttributedString {
        guard url.pathExtension.lowercased() == "md" else { return AttributedString(value) }
        return (try? AttributedString(markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(value)
    }
}

private struct FontSample: View {
    let url: URL
    let name: String
    @State private var postScriptName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("把想法变成画面")
                .font(postScriptName.map { .custom($0, size: 43) } ?? .system(size: 43))
            Text("VM Workbench 0123456789")
                .font(postScriptName.map { .custom($0, size: 28) } ?? .system(size: 28))
            Text(postScriptName ?? name).foregroundStyle(shade)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(25)
        .background(sidebar, in: RoundedRectangle(cornerRadius: 9))
        .task(id: url) {
            postScriptName = previewFontName(url)
        }
    }
}

private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.showsFullScreenToggleButton = true
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) { view.player = player }
}

private struct PlayerSection: View {
    let url: URL
    let kind: AssetKind
    let poster: URL?
    let shots: [Shot]
    @State private var player = AVPlayer()
    @State private var started = false
    @State private var playError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            ZStack {
                Color(white: 0.065)
                PlayerSurface(player: player)
                if !started {
                    if let poster, let image = NSImage(contentsOf: poster) {
                        Image(nsImage: image).resizable().scaledToFit().allowsHitTesting(false)
                    } else if kind == .audio {
                        Image(systemName: "waveform").font(.system(size: 72, weight: .ultraLight))
                            .foregroundStyle(paper.opacity(0.12)).allowsHitTesting(false)
                    }
                    Button {
                        started = true
                        player.play()
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 21, weight: .semibold))
                            .offset(x: 1)
                            .foregroundStyle(ink)
                            .frame(width: 55, height: 55)
                            .background(paper, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind == .audio ? "播放音频" : "播放视频")
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: kind == .audio ? 142 : 344)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { note in
                if note.object as? AVPlayerItem === player.currentItem { playError = true }
            }

            if playError { Text("这个文件暂时无法播放。").font(.caption).foregroundStyle(shade) }
            if !shots.isEmpty { progress }
        }
        .task(id: url) { player.replaceCurrentItem(with: AVPlayerItem(url: url)) }
        .onDisappear { player.pause() }
    }

    private var progress: some View {
        let duration = shots.map(\.end).max() ?? 0
        let playable = shots.filter(\.isPlayable).count
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("制作进度").font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(playable) / \(shots.count) 个镜头可播放")
                    .font(.system(size: 12)).foregroundStyle(shade)
            }
            GeometryReader { bounds in
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 3).fill(ruleColor)
                    ForEach(Array(shots.enumerated()), id: \.offset) { _, shot in
                        let unit = bounds.size.width / max(1, duration)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(shot.isPlayable ? shade : Color(white: 0.72))
                            .frame(width: max(1, (shot.end - shot.start) * unit - 2))
                            .offset(x: shot.start * unit)
                            .help(shot.name + " · " + shot.statusText)
                    }
                }
            }
            .frame(height: 9)
            .accessibilityHidden(true)
            HStack {
                Text("00:00")
                Spacer()
                Text(timestamp(duration))
            }
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(shade)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 218), spacing: 15)], spacing: 5) {
                ForEach(Array(shots.enumerated()), id: \.offset) { _, shot in
                    Button {
                        started = true
                        player.seek(to: CMTime(seconds: shot.start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill").font(.system(size: 10))
                            Text(shot.name).lineLimit(1)
                            Spacer(minLength: 3)
                            Text(timestamp(shot.start)).font(.system(size: 11, design: .monospaced)).foregroundStyle(shade)
                            Text(shot.statusText).font(.system(size: 10)).padding(4)
                                .background(sidebar, in: RoundedRectangle(cornerRadius: 4))
                        }
                        .font(.system(size: 12))
                        .frame(height: 30)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!shot.isPlayable)
                }
            }
        }
    }

    private func timestamp(_ value: Double) -> String {
        let time = Int(value.rounded(.down))
        return String(format: "%02d:%02d", time / 60, time % 60)
    }
}
