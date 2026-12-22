import AppKit
import MayhemCore

/// Window Server coordinates, in points. Fullscreen League can present two
/// coincident surfaces at a much higher level than ordinary floating panels.
struct LeagueSurface {
    let frame: CGRect
    let level: Int

    static var current: LeagueSurface? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == Capture.gameID,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in windows where w["kCGWindowOwnerPID"] as? Int32 == app.processIdentifier {
            guard let bounds = w["kCGWindowBounds"] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 600, rect.height >= 400,
                  let layer = w["kCGWindowLayer"] as? Int else { continue }
            return LeagueSurface(frame: rect, level: layer)
        }
        return nil
    }
}
