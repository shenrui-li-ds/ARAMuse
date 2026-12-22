import AppKit
import ScreenCaptureKit
import MayhemCore

enum Capture {
    static let gameID = "com.riotgames.LeagueofLegends.GameClient"

    enum Problem: LocalizedError {
        case missing, unclear, file, permission
        var errorDescription: String? {
            switch self {
            case .missing: return "No visible League game. Open a match or import an image."
            case .unclear: return "Couldn’t read three cards. Check the slots or scan again."
            case .file: return "Couldn’t read this file. Try PNG or JPEG."
            case .permission: return "Allow Screen Recording for Frostline, then reopen it."
            }
        }
    }

    static func read(file: URL?) async throws -> [String] {
        let image: CGImage
        if let file {
            guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw Problem.file }
            image = cg
        } else {
            guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
                throw Problem.permission
            }
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let games = content.windows.filter {
                $0.owningApplication?.bundleIdentifier == gameID && $0.frame.width >= 600 && $0.frame.height >= 400
            }
            guard let game = games.max(by: { $0.frame.width < $1.frame.width }) else { throw Problem.missing }
            let filter = SCContentFilter(desktopIndependentWindow: game)
            let config = SCStreamConfiguration()
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let scale = min(2560 / game.frame.width, CGFloat(filter.pointPixelScale))
            config.width = Int(game.frame.width * scale)
            config.height = Int(game.frame.height * scale)
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        guard let titles = try Reader.scan(image) else { throw Problem.unclear }
        return titles
    }
}
