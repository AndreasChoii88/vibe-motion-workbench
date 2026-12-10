import AppKit
import Foundation
import SwiftUI

enum AssetKind: String, CaseIterable, Codable, Sendable {
    case effect, video, image, audio, font, note, code

    var label: String {
        switch self {
        case .effect: "动效"
        case .video: "视频"
        case .image: "图片"
        case .audio: "音频"
        case .font: "字体"
        case .note: "笔记"
        case .code: "源码"
        }
    }

    var icon: String {
        switch self {
        case .effect: "sparkle"
        case .video: "film"
        case .image: "photo"
        case .audio: "waveform"
        case .font: "textformat"
        case .note: "doc.text"
        case .code: "chevron.left.forwardslash.chevron.right"
        }
    }

    static func file(_ url: URL) -> Self? {
        switch url.pathExtension.lowercased() {
        case "mp4", "mov", "m4v", "webm": .video
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "tif", "tiff", "avif": .image
        case "wav", "mp3", "m4a", "aac", "aiff", "flac", "caf", "ogg": .audio
        case "ttf", "otf", "ttc": .font
        case "md", "txt", "srt", "vtt", "pdf": .note
        case "tsx", "ts", "jsx", "js", "css", "svg", "json", "py", "csv": .code
        default: nil
        }
    }
}

struct Shot: Codable, Hashable, Sendable {
    let name: String
    let start: Double
    let end: Double
    let status: String

    var statusText: String {
        switch status {
        case "approved": "已通过"
        case "rendered": "已渲染"
        case "storyboard": "已分镜"
        default: "待确认"
        }
    }

    var isPlayable: Bool { status == "approved" || status == "rendered" }
}

struct EntryManifest: Decodable, Sendable {
    var name: String?
    var kind: AssetKind?
    var category: String?
    var preview: String?
    var thumbnail: String?
    var notes: String?
    var description: String?
    var source: String?
    var license: String?
    var sourceTime: String?
    var demo: Bool?
    var featured: Bool?
    var shots: [Shot]?
}

struct LibraryEntry: Identifiable, Equatable, Sendable {
    var id: String { url.path }
    let url: URL
    let name: String
    let kind: AssetKind
    let group: String
    let folder: [String]
    let package: Bool
    let preview: URL?
    let thumbnail: URL?
    let notes: URL?
    let files: [URL]
    let summary: String?
    let source: String?
    let license: String?
    let sourceTime: String?
    let isDemo: Bool
    let isFeatured: Bool
    let shots: [Shot]
    let modified: Date?
}

struct LibrarySnapshot: Equatable, Sendable {
    var entries: [LibraryEntry] = []
    var folders: Set<[String]> = []
}

enum LibraryScanner {
    private static let resourceKeys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
    private static let descriptors = ["effect.json", "asset.json", "entry.json"]
    private static let conventionalPreviews = ["预览", "preview", "demo", "样片"]
    private static let conventionalNotes = ["说明.md", "拆解.md", "README.md", "readme.md", "notes.md"]
    private static let ignoredDirectories = ["node_modules", "build", "dist", "__pycache__"]

    static func scan(_ root: URL) throws -> LibrarySnapshot {
        let directory = root.resolvingSymlinksInPath().standardizedFileURL
        var result = LibrarySnapshot()
        try walk(directory, groups: [], into: &result)
        result.entries.sort {
            if $0.isFeatured != $1.isFeatured { return $0.isFeatured }
            return $0.group == $1.group
                ? $0.name.localizedStandardCompare($1.name) == .orderedAscending
                : $0.group.localizedStandardCompare($1.group) == .orderedAscending
        }
        return result
    }

    private static func list(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(resourceKeys), options: [.skipsHiddenFiles, .skipsPackageDescendants])
            .filter { item in
                let values = try? item.resourceValues(forKeys: resourceKeys)
                return values?.isSymbolicLink != true && !ignoredDirectories.contains(item.lastPathComponent)
            }
    }

    private static func walk(_ dir: URL, groups: [String], into result: inout LibrarySnapshot) throws {
        let items = try list(dir)
        if !groups.isEmpty, let asset = package(at: dir, items: items, groups: groups) {
            result.entries.append(asset)
            return
        }
        if !groups.isEmpty { result.folders.insert(groups) }
        for item in items {
            guard let values = try? item.resourceValues(forKeys: resourceKeys) else { continue }
            if values.isDirectory == true {
                try walk(item, groups: groups + [item.lastPathComponent], into: &result)
            } else if values.isRegularFile == true, let kind = AssetKind.file(item) {
                result.entries.append(file(item, kind: kind, groups: groups, modified: values.contentModificationDate))
            }
        }
    }

    private static func file(_ url: URL, kind: AssetKind, groups: [String], modified: Date?) -> LibraryEntry {
        let category = groups.isEmpty ? kind.label : groups.joined(separator: " / ")
        let groupKind: AssetKind = kind == .video && groups.first?.contains("动效") == true ? .effect : kind
        let showMedia = AssetKind.file(url).map { [.video, .image, .audio, .font].contains($0) } == true
        return LibraryEntry(url: url, name: url.deletingPathExtension().lastPathComponent, kind: groupKind, group: category, folder: groups,
                            package: false, preview: showMedia ? url : nil, thumbnail: kind == .image ? url : nil,
                            notes: kind == .note || kind == .code ? url : nil, files: [url], summary: nil, source: nil,
                            license: nil, sourceTime: nil, isDemo: false, isFeatured: false, shots: [], modified: modified)
    }

    private static func package(at dir: URL, items: [URL], groups: [String]) -> LibraryEntry? {
        let files = items.filter { (try? $0.resourceValues(forKeys: resourceKeys).isRegularFile) == true }
        let descriptor = descriptors.compactMap { name in files.first { $0.lastPathComponent == name } }.first
        let manifest = descriptor.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(EntryManifest.self, from: $0) }
        let foundPreview = conventionalPreviews.compactMap { name in
            files.first { item in
                item.deletingPathExtension().lastPathComponent.lowercased() == name &&
                [.video, .audio, .image].contains(AssetKind.file(item))
            }
        }.first
        guard manifest != nil || foundPreview != nil else { return nil }
        let preview = child(manifest?.preview, of: dir) ?? foundPreview
        let thumb = child(manifest?.thumbnail, of: dir)
            ?? files.first { [.image].contains(AssetKind.file($0)) && ["封面", "thumbnail", "cover", "poster"].contains($0.deletingPathExtension().lastPathComponent.lowercased()) }
        let notes = child(manifest?.notes, of: dir) ?? conventionalNotes.compactMap { name in files.first { $0.lastPathComponent == name } }.first
        let kind = manifest?.kind ?? (groups.first?.contains("动效") == true ? .effect : preview.flatMap(AssetKind.file) ?? .note)
        let category = manifest?.category ?? (groups.dropLast().isEmpty ? kind.label : groups.dropLast().joined(separator: " / "))
        let allFiles = packageFiles(in: dir)
        let shots = (manifest?.shots ?? []).filter { $0.start.isFinite && $0.end.isFinite && $0.start >= 0 && $0.end > $0.start }
        return LibraryEntry(url: dir, name: manifest?.name ?? dir.lastPathComponent, kind: kind, group: category,
                            folder: Array(groups.dropLast()), package: true,
                            preview: preview, thumbnail: thumb, notes: notes, files: allFiles, summary: manifest?.description,
                            source: manifest?.source, license: manifest?.license, sourceTime: manifest?.sourceTime,
                            isDemo: manifest?.demo == true, isFeatured: manifest?.featured == true,
                            shots: shots.sorted { $0.start < $1.start }, modified: allFiles.compactMap { (try? $0.resourceValues(forKeys: resourceKeys))?.contentModificationDate }.max())
    }

    private static func packageFiles(in root: URL) -> [URL] {
        func gather(_ dir: URL) -> [URL] {
            ((try? list(dir)) ?? []).flatMap { url -> [URL] in
                guard let values = try? url.resourceValues(forKeys: resourceKeys) else { return [] }
                if values.isDirectory == true { return gather(url) }
                return values.isRegularFile == true ? [url] : []
            }
        }
        return gather(root).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func child(_ path: String?, of root: URL) -> URL? {
        guard let path, !path.isEmpty, !path.hasPrefix("/") else { return nil }
        let url = root.appendingPathComponent(path).standardizedFileURL
        let parent = root.resolvingSymlinksInPath().path + "/"
        guard url.resolvingSymlinksInPath().path.hasPrefix(parent),
              (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return url
    }
}

@MainActor
final class LibraryModel: ObservableObject {
    @Published private(set) var root: URL?
    @Published private(set) var snapshot = LibrarySnapshot()
    @Published var selection: String?
    @Published var scanError: String?
    @Published var deletionError: String?

    private var scanID: UUID?

    init() {
        let saved = UserDefaults.standard.string(forKey: "libraryPath")
        let initial = Bundle.main.object(forInfoDictionaryKey: "CodingCutDefaultLibrary") as? String
        if let path = saved ?? initial {
            open(URL(fileURLWithPath: path, isDirectory: true))
        }
    }

    var entries: [LibraryEntry] { snapshot.entries }
    var selected: LibraryEntry? { entries.first { $0.id == selection } }

    func chooseLibrary() {
        let picker = NSOpenPanel()
        picker.title = "打开素材库"
        picker.prompt = "打开素材库"
        picker.message = "选择一个本地文件夹。VM Workbench 会读取其中的素材和拆解成果。"
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.canCreateDirectories = true
        picker.directoryURL = root?.deletingLastPathComponent()
        if picker.runModal() == .OK, let url = picker.url { open(url) }
    }

    func open(_ url: URL) {
        let normalized = url.resolvingSymlinksInPath().standardizedFileURL
        if root == normalized { refresh(); return }
        root = normalized
        snapshot = LibrarySnapshot()
        selection = nil
        scanID = nil
        scanError = nil
        UserDefaults.standard.set(normalized.path, forKey: "libraryPath")
        refresh()
    }

    func refresh() {
        guard let root, scanID == nil else { return }
        let token = UUID()
        scanID = token
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try LibraryScanner.scan(root) } }.value
            guard scanID == token else { return }
            scanID = nil
            switch result {
            case .success(let updated):
                scanError = nil
                if snapshot != updated { snapshot = updated }
                if !entries.contains(where: { $0.id == selection }) { selection = entries.first?.id }
            case .failure(let error):
                scanError = error.localizedDescription
                snapshot = LibrarySnapshot()
                selection = nil
            }
        }
    }

    func delete(_ entry: LibraryEntry) {
        guard let root, entries.contains(where: { $0.id == entry.id }) else { return }
        moveToTrash(entry.url, from: root, expectingDirectory: entry.package, folder: nil)
    }

    func deleteFolder(_ folder: [String]) {
        guard let root, !folder.isEmpty, snapshot.folders.contains(folder) else { return }
        let path = folder.reduce(root) { $0.appendingPathComponent($1, isDirectory: true) }
        moveToTrash(path, from: root, expectingDirectory: true, folder: folder)
    }

    private func moveToTrash(_ url: URL, from root: URL, expectingDirectory: Bool, folder: [String]?) {
        let path = url.standardizedFileURL
        guard path.path.hasPrefix(root.path + "/") else {
            deletionError = "文件不在当前素材库内。"
            return
        }

        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                Result {
                    let values = try path.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
                    guard values.isSymbolicLink != true,
                          expectingDirectory ? values.isDirectory == true : values.isRegularFile == true else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    try FileManager.default.trashItem(at: path, resultingItemURL: nil)
                }
            }.value
            guard self.root == root else { return }
            switch result {
            case .success:
                if let folder {
                    if selected?.folder.starts(with: folder) == true { selection = nil }
                    snapshot.entries.removeAll { $0.folder.starts(with: folder) }
                    snapshot.folders = Set(snapshot.folders.filter { !$0.starts(with: folder) })
                } else {
                    if selection == path.path { selection = nil }
                    snapshot.entries.removeAll { $0.id == path.path }
                }
                scanID = nil
                refresh()
            case .failure(let error):
                deletionError = error.localizedDescription
            }
        }
    }
}
