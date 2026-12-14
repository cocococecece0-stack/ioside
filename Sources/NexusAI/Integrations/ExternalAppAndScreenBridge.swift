import Foundation
import UIKit

struct ExternalAppTarget: Identifiable, Hashable {
    let id: String
    let name: String
    let scheme: String
    let systemImage: String
}

/// Launches other apps by URL scheme / Shortcuts and reads screen frames
/// shared through the App Group container (written by a ReplayKit
/// Broadcast Upload Extension when the user starts a broadcast).
/// iOS sandbox rules apply: no background taps in other apps — system
/// URL schemes and share flows only.
@MainActor
enum ExternalAppBridge {
    static let presets: [ExternalAppTarget] = [
        .init(id: "settings", name: "Настройки", scheme: "App-Prefs:", systemImage: "gearshape"),
        .init(id: "files", name: "Файлы", scheme: "shareddocuments://", systemImage: "folder"),
        .init(id: "photos", name: "Фото", scheme: "photos-redirect://", systemImage: "photo.on.rectangle"),
        .init(id: "music", name: "Музыка", scheme: "music://", systemImage: "music.note"),
        .init(id: "maps", name: "Карты", scheme: "maps://", systemImage: "map"),
        .init(id: "mail", name: "Почта", scheme: "mailto:", systemImage: "envelope"),
        .init(id: "shortcuts", name: "Быстрые команды", scheme: "shortcuts://", systemImage: "command"),
        .init(id: "safari", name: "Safari (apple.com)", scheme: "https://www.apple.com", systemImage: "safari"),
    ]

    static func canOpen(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    @discardableResult
    static func open(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return true
    }

    static func runShortcut(name: String, input: String? = nil) -> Bool {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        var items = [URLQueryItem(name: "name", value: name)]
        if let input, !input.isEmpty {
            items.append(URLQueryItem(name: "input", value: input))
        }
        components.queryItems = items
        guard let url = components.url else { return false }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return true
    }

    /// Accepts "scheme://" or a stock "scheme:" and opens it if well-formed.
    static func openCustomScheme(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return false }
        let candidate = trimmed.contains("://") ? trimmed : trimmed + "://"
        guard let url = URL(string: candidate), let scheme = url.scheme, !scheme.isEmpty else { return false }
        let allowed = CharacterSet.letters.union(CharacterSet.decimalDigits).union(CharacterSet(charactersIn: "+-."))
        guard scheme.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return true
    }
}

struct LatestScreenFrame {
    let image: UIImage?
    let fileName: String
    let modifiedAt: Date?
    let metaText: String?
}

/// Reads the newest frame dropped into the shared App Group folder
/// `Frames/` by a ReplayKit Broadcast Upload Extension (separate target,
/// requires an App Group entitlement). Missing container simply yields nil.
enum ScreenFrameReader {
    static let appGroupID = "group.ai.iide.shared"

    static var framesDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("Frames", isDirectory: true)
    }

    static func latestFrame() -> LatestScreenFrame? {
        guard let directory = framesDirectory,
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return nil
        }
        let images = files.filter { ["png", "jpg", "jpeg", "heic"].contains($0.pathExtension.lowercased()) }
        guard let newest = images.max(by: {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a < b
        }) else { return nil }

        let metaURL = newest.deletingPathExtension().appendingPathExtension("json")
        let meta = (try? String(contentsOf: metaURL, encoding: .utf8))
            ?? (try? String(contentsOf: directory.appendingPathComponent("meta.json"), encoding: .utf8))
        return LatestScreenFrame(
            image: UIImage(contentsOfFile: newest.path),
            fileName: newest.lastPathComponent,
            modifiedAt: (try? newest.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? nil,
            metaText: meta
        )
    }
}
