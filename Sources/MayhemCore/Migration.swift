import Foundation

public enum Migration {
    private static let marker = "ARAMuseMigrationV1"

    public static func run(root: URL, legacy: [String:Any], defaults: UserDefaults) throws {
        guard !defaults.bool(forKey:marker) else { return }
        let fm = FileManager.default
        let source = root.appending(path:"Frostline")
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
        for (key,value) in legacy {
            let name = key == "NSWindow Frame FrostlinePanel" ? "NSWindow Frame ARAMusePanel" : key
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
            "Could not verify \(name). Your Frostline originals are intact. Check for conflicting ARAMuse files before reopening."])
    }
}
