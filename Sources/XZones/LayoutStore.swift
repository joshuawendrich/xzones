import Foundation
import os
import XZonesCore

/// Which layout each screen uses. This is the macOS equivalent of FancyZones' AppliedLayouts.json,
/// stored in ~/Library/Application Support/XZones/layouts.json.
@MainActor
final class LayoutStore {
    private struct FileContents: Codable {
        var version = 1
        var screens: [String: LayoutSettings] = [:]
    }

    private var contents = FileContents()
    private let fileURL: URL
    private let log = Logger(subsystem: "com.joshuawendrich.xzones", category: "LayoutStore")

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        fileURL = support.appending(path: "XZones/layouts.json")
        load()
    }

    func layout(forScreen screenID: String) -> LayoutSettings {
        contents.screens[screenID] ?? .default
    }

    func setLayout(_ layout: LayoutSettings, forScreen screenID: String) {
        contents.screens[screenID] = layout
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            contents = try JSONDecoder().decode(FileContents.self, from: data)
        } catch {
            // A broken file shouldn't stop the app. Defaults apply until the user picks a layout,
            // which overwrites the file.
            log.error("Could not read \(self.fileURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            // .atomic writes to a temp file and renames it, so a crash never leaves a half-written file.
            try encoder.encode(contents).write(to: fileURL, options: .atomic)
        } catch {
            log.error("Could not save layouts: \(error.localizedDescription, privacy: .public)")
        }
    }
}
