import Foundation
import AppKit

struct InstalledApp: Identifiable, Hashable {
    let id: String          // bundle path
    let name: String
    let path: String
    let bundleID: String?
}

enum InstalledApps {
    private static let lock = NSLock()
    private static var cache: [InstalledApp]? = nil
    private static let iconCache = NSCache<NSString, NSImage>()

    /// Scans standard app folders once; safe to call off the main thread.
    static func all() -> [InstalledApp] {
        lock.lock()
        if let c = cache {
            lock.unlock()
            return c
        }
        lock.unlock()

        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let roots: [String] = ["/Applications", "/System/Applications", "/System/Applications/Utilities", home]
        var seen = Set<String>()
        var out: [InstalledApp] = []
        for root in roots {
            scan(URL(fileURLWithPath: root, isDirectory: true), depth: 0, seen: &seen, into: &out)
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        lock.lock()
        cache = out
        lock.unlock()
        return out
    }

    private static func scan(_ dir: URL, depth: Int, seen: inout Set<String>, into out: inout [InstalledApp]) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsHiddenFiles]) else { return }
        for url in items {
            if url.pathExtension.lowercased() == "app" {
                let path = url.path
                if seen.contains(path) { continue }
                seen.insert(path)
                let bundle = Bundle(url: url)
                let display = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                let short = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                let fallback = url.deletingPathExtension().lastPathComponent
                var name = fallback
                if let d = display, !d.isEmpty { name = d }
                else if let s = short, !s.isEmpty { name = s }
                out.append(InstalledApp(id: path, name: name, path: path, bundleID: bundle?.bundleIdentifier))
            } else if depth < 1 {
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                    scan(url, depth: depth + 1, seen: &seen, into: &out)
                }
            }
        }
    }

    /// Apps with a regular Dock presence that are running right now (main thread).
    static func running() -> [InstalledApp] {
        let own = Bundle.main.bundleIdentifier
        var out: [InstalledApp] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  let bid = app.bundleIdentifier,
                  let url = app.bundleURL,
                  bid != own else { continue }
            let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
            out.append(InstalledApp(id: url.path, name: name, path: url.path, bundleID: bid))
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return out
    }

    static func icon(forPath path: String) -> NSImage {
        let key = path as NSString
        if let img = iconCache.object(forKey: key) { return img }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 32, height: 32)
        iconCache.setObject(img, forKey: key)
        return img
    }
}

enum ShortcutsList {
    /// Runs `/usr/bin/shortcuts list` (no shell). Call off the main thread.
    static func fetch() -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["list"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let s = String(data: data, encoding: .utf8) else { return [] }
        var names: [String] = []
        for line in s.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { names.append(t) }
        }
        return names
    }
}
