import SwiftUI
import MayhemCore

@MainActor final class Desk: ObservableObject {
    @Published var state = Session()
    @Published var compact = false
    @Published var scanning = false
    @Published var preparing = true
    @Published var issue: String?
    @Published var stale = false
    @Published var status = "Looking for League…"
    @Published var shortcutWarning = false
    var resize: () -> Void = {}
    var hide: () -> Void = {}
    private let client = LiveClient()
    private var revision = 0
    private var misses = 0

    func start() {
        Task {
            _ = await Task.detached(priority: .utility) { try? Reader.prepare() }.value
            preparing = false
        }
        Task {
            while !Task.isCancelled {
                if state.mode == .live {
                    let version = revision
                    do {
                        let game = try await client.fetch()
                        if revision == version {
                            if state.seconds != nil && (game.teams != state.teams || game.seconds < (state.seconds ?? 0) - 5) {
                                discardScan()
                            }
                            state.update(game)
                            status = "Connected"
                            misses = 0
                        }
                    } catch {
                        if revision == version {
                            misses += 1
                            if state.seconds == nil || misses >= 2 {
                                if state.seconds != nil { discardScan() }
                                state.update(nil)
                                if error is DecodingError || !(error is URLError) {
                                    status = "Incomplete roster · use Manual"
                                } else if let urlError = error as? URLError, urlError.code == .cannotConnectToHost {
                                    status = "Waiting for a match"
                                } else {
                                    status = "Client unavailable · try Manual"
                                }
                            } else { status = "Reconnecting…" }
                        }
                    }
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    func discardScan() {
        revision += 1
        issue = nil
        stale = false
        scanning = false
    }
    func changeMode(_ next: Mode) {
        discardScan()
        state.switchTo(next)
        status = "Looking for League…"
        misses = 0
    }
    func editChampion(_ i: Int, _ name: String) {
        if state.mode == .live {
            let old = state
            changeMode(.manual)
            state.teams = old.teams
            state.hand = old.hand
        }
        if i < 5 { state.teams.allies[i] = name } else { state.teams.enemies[i-5] = name }
    }

    func scan(file: URL? = nil) {
        guard !scanning else { return }
        guard state.mode != .demo else { issue = "Switch to Live or Manual to scan your cards."; return }
        if file == nil && NSRunningApplication.runningApplications(withBundleIdentifier: Capture.gameID).isEmpty {
            stale = true
            issue = Capture.Problem.missing.localizedDescription
            return
        }
        let version = revision
        scanning = true
        issue = nil
        Task {
            defer { if version == revision { scanning = false } }
            do {
                let result = try await Capture.read(file: file)
                guard version == revision else { return }
                state.hand.receive(result)
                stale = false
            } catch {
                guard version == revision else { return }
                issue = error.localizedDescription
                stale = true
            }
        }
    }
    func loadImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png,.jpeg,.heic,.tiff]
        panel.allowsMultipleSelection = false
        panel.level = .floating
        if panel.runModal() == .OK, let file = panel.url { scan(file: file) }
    }
}
