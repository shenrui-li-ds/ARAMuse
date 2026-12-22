import AppKit
import ScreenCaptureKit
import MayhemCore

enum Capture {
    static let gameID = "com.riotgames.LeagueofLegends.GameClient"

    enum Problem: LocalizedError {
        case missing, unclear, file, permission, wrongDisplay, waiting
        var errorDescription: String? {
            switch self {
            case .waiting: return "Stream open · Waiting for a fresh game frame."
            case .wrongDisplay: return "Return to fullscreen League on the shared display."
            case .missing: return "No visible League game. Open a match or import an image."
            case .unclear: return "Couldn’t read three cards. Check the slots or scan again."
            case .file: return "Couldn’t read this file. Try PNG or JPEG."
            case .permission: return "Allow Screen Recording for Frostline, then reopen it."
            }
        }
    }

    static func read(file: URL?, selected: SCContentFilter? = nil) async throws -> [String] {
        if let file {
            guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw Problem.file }
            guard let row = try Reader.scan(cg) else { throw Problem.unclear }
            return row
        }
        guard let row = try await observe(selected).0 else { throw Problem.unclear }
        return row.titles
    }

    static func observe(_ selected: SCContentFilter?, previous: [String] = []) async throws -> (CardRow?, CGRect) {
        let filter: SCContentFilter
        let frame: CGRect
        let config = SCStreamConfiguration()
        var sharedDisplay: CGRect?
        if let selected, selected.style == .display {
            let display: CGRect
            if #available(macOS 15.2, *), let screen = selected.includedDisplays.first {
                display = screen.frame
            } else {
                guard NSScreen.screens.count == 1 else { throw Problem.wrongDisplay }
                display = CGDisplayBounds(CGMainDisplayID())
            }
            guard let crop = DisplayCrop.band(game: LeagueSurface.current?.frame, display: display) else { throw Problem.wrongDisplay }
            filter = selected
            config.sourceRect = crop
            sharedDisplay = display
            frame = crop.offsetBy(dx: display.minX, dy: display.minY)
        } else if let selected, #available(macOS 15.2, *),
           let window = selected.includedWindows.first,
           window.owningApplication?.bundleIdentifier == gameID {
            filter = selected
            frame = window.frame
        } else {
            guard CGPreflightScreenCaptureAccess() else { throw Problem.permission }
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let games = content.windows.filter {
                $0.owningApplication?.bundleIdentifier == gameID && $0.frame.width >= 600 && $0.frame.height >= 400
            }
            guard let game = games.max(by: { $0.frame.width < $1.frame.width }) else { throw Problem.missing }
            let layers = games.filter { $0.frame == game.frame }
            if layers.count > 1, let display = content.displays.first(where: { $0.frame == game.frame }) {
                filter = SCContentFilter(display: display, including: layers)
            } else {
                filter = SCContentFilter(desktopIndependentWindow: game)
            }
            frame = game.frame
        }
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let scale = min(2304 / frame.width, CGFloat(filter.pointPixelScale))
        config.width = Int(frame.width * scale)
        config.height = Int(frame.height * scale)
        let image: CGImage
        if selected != nil {
            image = try await SharedFeed.current.next(filter, config, display: sharedDisplay)
        } else {
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        if let sharedDisplay, LeagueSurface.current?.frame != sharedDisplay { throw Problem.wrongDisplay }
        return (try Reader.detectLive(image, croppedDisplay: sharedDisplay != nil, previous: previous), frame)
    }
}

final class WindowPicker: NSObject, SCContentSharingPickerObserver {
    var onPick: ((SCContentFilter?) -> Void)?
    func present(display: Bool) {
        let picker = SCContentSharingPicker.shared
        var options = SCContentSharingPickerConfiguration()
        options.allowedPickerModes = display ? [.singleDisplay] : [.singleWindow]
        picker.defaultConfiguration = options
        picker.remove(self)
        picker.add(self)
        picker.isActive = true
        picker.present(using: display ? .display : .window)
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        DispatchQueue.main.async { self.onPick?(filter) }
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {}
    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        DispatchQueue.main.async { self.onPick?(nil) }
    }
}
