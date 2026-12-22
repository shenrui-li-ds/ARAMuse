import Foundation

public enum Migration {
    private static let marker = "ARAMuseMigrationV1"
    // Use the identifiers written by older builds so the one-time import can find them.
    private static let previousAppName = "Frostline"

    public static func run(root: URL, legacy: [String:Any]? = nil, defaults: UserDefaults) throws {
        guard !defaults.bool(forKey:marker) else { return }
        let fm = FileManager.default
        let source = root.appending(path:previousAppName)
        let target = root.appending(path:"ARAMuse")
        if fm.fileExists(atPath:source.path) {
            try fm.createDirectory(at:target,withIntermediateDirectories:true)
            for file in try fm.contentsOfDirectory(at:source,includingPropertiesForKeys:nil) {
                let destination = target.appending(path:file.lastPathComponent)
                if !fm.fileExists(atPath:destination.path) {
                    let staging = root.appending(path:".ARAMuse-" + UUID().uuidString)
                    defer { try? fm.removeItem(at:staging) }
                    try fm.copyItem(at:file,to:staging)
                    try verify(file,staging)
                    try fm.moveItem(at:staging,to:destination)
                }
                try verify(file,destination)
            }
        }
        let previousDomain = "local.aramhelper." + previousAppName
        let previousFrameKey = "NSWindow Frame " + previousAppName + "Panel"
        let previousSettings = legacy ?? defaults.persistentDomain(forName:previousDomain) ?? [:]
        for (key,value) in previousSettings {
            let name = key == previousFrameKey ? "NSWindow Frame ARAMusePanel" : key
            guard defaults.object(forKey:name) == nil else { continue }
            defaults.set(value,forKey:name)
            guard let saved = defaults.object(forKey:name) as? NSObject, saved.isEqual(value) else {
                throw failure(name)
            }
        }
        defaults.set(true,forKey:marker)
    }

    private static func verify(_ original: URL, _ copy: URL) throws {
        guard FileManager.default.contentsEqual(atPath:original.path,andPath:copy.path) else {
            throw failure(original.lastPathComponent)
        }
    }

    private static func failure(_ name: String) -> NSError {
        NSError(domain:"ARAMuse.Migration",code:1,userInfo:[NSLocalizedDescriptionKey:
            "ARAMuse could not verify \(name) during migration. Your original files are intact. Check for conflicting files before reopening."])
    }
}
