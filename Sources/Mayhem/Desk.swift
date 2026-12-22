import ScreenCaptureKit
import SwiftUI
import MayhemCore

@MainActor final class Desk: ObservableObject {
    private let historyURL = URL.applicationSupportDirectory.appending(path:"Frostline/offers-" + Catalog.shared.version + ".json")
    private(set) var history = OfferHistory()
    private var canSaveHistory = true
    @Published var historyWarning: String?
    private func learn(_ row:[String]) {
        guard state.mode == .live, let seconds = state.seconds,
              let me = Catalog.shared.champion(state.teams.allies[0]),
              history.record(row,champion:me.id,start:lastGameStart ?? (Date().timeIntervalSince1970-seconds),
                             round:state.hand.picks.count+1), canSaveHistory else { return }
        do { try history.save(historyURL); historyWarning = nil }
        catch { historyWarning = "Offer history could not be saved" }
    }

    private var foldTimer: Task<Void, Never>?
    @Published var state = Session() {
        didSet {
            var next = layout
            next.update(from: oldValue, to: state)
            if next != layout { layout = next }
        }
    }
    @Published var layout = OverlayLayout() {
        didSet {
            if layout.height != oldValue.height { resize() }
            if layout.pendingFold != oldValue.pendingFold {
                foldTimer?.cancel()
                if layout.pendingFold {
                    foldTimer = Task { [weak self] in
                        do { try await Task.sleep(for: .seconds(8)) } catch { return }
                        self?.layout.finishReading()
                    }
                }
            }
        }
    }
    var compact: Bool { !layout.team }
    @Published var opacity = UserDefaults.standard.object(forKey: "panelOpacity") as? Int ?? 85 {
        didSet { UserDefaults.standard.set(opacity, forKey: "panelOpacity") }
    }
    @Published var panelHeight: CGFloat = 944
    @Published var scanning = false
    @Published var request = ScanRequest()
    @Published var showingLast = false
    var actionTitle: String {
        if needsAccess { return "Share display" }
        if preparing { return "Preparing OCR…" }
        if scanning { return "Reading…" }
        if request.pending { return "Scan queued" }
        if state.mode == .live && automatic { return active ? "Scanning automatically" : "Scan on return" }
        return "Scan cards"
    }
    var liveHint: String? {
        guard state.mode == .live, !needsAccess else { return nil }
        if request.pending { return active ? "Checking the next game frames…" : "Scan queued. Return to League with the cards open." }
        if showingLast { return "Last confirmed cards · Watching for changes" }
        if automatic && state.hand.offers.contains("") && note == nil {
            return "Auto-scan is on. Leave the cards visible in League."
        }
        return nil
    }
    @Published var preparing = true
    @Published var issue: String?
    @Published var stale = false
    @Published var status = "Looking for League…"
    @Published var shortcutWarning = false
    var resize: () -> Void = {}
    var hide: () -> Void = {}
    private let client = LiveClient()
    private var revision = 0
    private var monitorState = MatchMonitor()
    private var lastGameStart: Double?
    @Published var reconnecting = false

    private enum PollIssue: Error { case clockJump }
    func start() {
        do { history = try OfferHistory.load(historyURL) }
        catch {
            canSaveHistory = false
            historyWarning = "History unreadable · Learning in memory only"
        }
        startWatching()
        Task {
            _ = await Task.detached(priority: .utility) { try? Reader.prepare() }.value
            preparing = false
        }
        Task {
            while !Task.isCancelled {
                if state.mode == .live {
                    let version = revision
                    do {
                        let snapshot = try await client.fetch()
                        if revision == version {
                            guard let game = monitorState.accept(snapshot,state) else {
                                throw PollIssue.clockJump
                            }
                            if state.seconds != nil && (game.teams != state.teams || game.seconds < (state.seconds ?? 0) - 5) {
                                discardScan()
                                stats = CaptureStats()
                            }
                            lastGameStart = Date().timeIntervalSince1970 - game.seconds
                            state.update(game)
                            status = "Connected"
                            reconnecting = false
                        }
                    } catch {
                        if revision == version {
                            let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Capture.gameID).isEmpty
                            let ended = error is PollIssue ? false : monitorState.failed(running:running)
                            reconnecting = state.seconds != nil && !ended
                            if !reconnecting {
                                if state.seconds != nil {
                                    discardScan()
                                    selected = nil
                                    stats = CaptureStats()
                                    needsAccess = !CGPreflightScreenCaptureAccess()
                                    state.update(nil)
                                    await SharedFeed.current.stop()
                                }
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
        tracker = Tracker(); target = nil; note = nil
        request = ScanRequest()
        showingLast = false
        revision += 1
        issue = nil
        stale = false
        scanning = false
    }
    func changeMode(_ next: Mode) {
        discardScan()
        layout = OverlayLayout()
        state.switchTo(next)
        stats = CaptureStats()
        foregroundChanged()
        status = "Looking for League…"
        monitorState = MatchMonitor()
        reconnecting = false
    }
    func editChampion(_ i: Int, _ name: String) {
        if state.mode == .live {
            let old = state
            changeMode(.manual)
            state.teams = old.teams
            state.hand = old.hand
            state.shop = old.shop
        }
        if i < 5 { state.teams.allies[i] = name } else { state.teams.enemies[i-5] = name }
    }

    func scan(file: URL? = nil) {
        layout.cards = true
        if file == nil && needsAccess { grant(); return }
        guard !scanning else { return }
        guard state.mode != .demo else { issue = "Switch to Live or Manual to scan your cards."; return }
        if file == nil && NSRunningApplication.runningApplications(withBundleIdentifier: Capture.gameID).isEmpty {
            stale = true
            issue = Capture.Problem.missing.localizedDescription
            return
        }
        if file == nil && state.mode == .live {
            request.queue()
            issue = nil
            note = nil
            return
        }
        let version = revision
        scanning = true
        issue = nil
        Task {
            defer { if version == revision { scanning = false } }
            do {
                let result = try await Capture.read(file: file, selected: selected)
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

    @Published var automatic = true
    @Published var needsAccess = false
    @Published var note: String?
    var restart: () -> Void = {}
    private var selected: SCContentFilter?
    private let picker = WindowPicker()
    private var tracker = Tracker()
    private var target: (CardRow, CGRect)?
    private var monitor: Any?
    private var active: Bool {
        state.mode == .live && (automatic || request.pending) &&
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Capture.gameID
    }
    @Published var captureState: String?
    @Published var stats = CaptureStats()

    @objc private func foregroundChanged() {
        if !active {
            if target != nil { showingLast = true }
            target = nil
            tracker = Tracker()
            Task { await SharedFeed.current.stop() }
        }
    }
    func grant(display: Bool = true) {
        picker.onPick = { [weak self] filter in
            guard let self else { return }
            guard let filter else { self.issue = "Sharing failed. Check Screen Recording."; return }
            if display {
                guard filter.style == .display else { self.issue = "Select the display running League."; return }
            } else {
                guard #available(macOS 15.2, *), filter.includedWindows.count == 1,
                      filter.includedWindows.first?.owningApplication?.bundleIdentifier == Capture.gameID else {
                    self.issue = "Use Share display for fullscreen League."
                    return
                }
            }
            self.discardScan()
            self.stats = CaptureStats()
            self.selected = filter
            self.needsAccess = false
            self.automatic = true
            self.captureState = nil
        }
        picker.present(display: display)
    }
    func toggleAuto() {
        automatic.toggle()
        foregroundChanged()
        discardScan()
    }

    private func startWatching() {
        needsAccess = !CGPreflightScreenCaptureAccess()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(foregroundChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, self.active, let (row, frame) = self.target,
                  let location = event.cgEvent?.location, frame.contains(location) else { return }
            let point = CGPoint(x: (location.x-frame.minX)/frame.width, y: (location.y-frame.minY)/frame.height)
            if let slot = row.slot(at: point, aspect: frame.width/frame.height) {
                self.tracker.click(slot, at: ProcessInfo.processInfo.systemUptime)
            }
        }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(target == nil ? 650 : 270))

                guard active, !needsAccess, !preparing else {
                    await SharedFeed.current.stop()
                    captureState = selected == nil ? nil : "Auto · Standby"
                    target = nil
                    tracker = Tracker()
                    continue
                }
                guard !scanning else { continue }
                if request.pending && !request.shouldRead(gameReady: LeagueSurface.current != nil) { continue }
                let version = revision
                do {
                    let result = try await Capture.observe(selected, previous: state.hand.offers)
                    guard version == revision, active, !scanning else { continue }
                    captureState = selected?.style == .display ? "Display active" : "Window active"
                    stats.record(hasCards: result.0?.titles.contains("") == false)
                    issue = nil
                    let requested = request.pending
                    let count = state.hand.picks.count
                    tracker.observe(result.0?.titles, at: ProcessInfo.processInfo.systemUptime, hand: &state.hand)
                    if let confirmed = tracker.confirmed { learn(confirmed) }
                    request.processed(found: tracker.visible && result.0 != nil)
                    if requested && !request.pending && result.0 == nil {
                        note = "No complete row yet. Leave the cards open in League."
                    }
                    if let row = result.0, tracker.visible {
                        showingLast = false
                        target = (row, result.1)
                        issue = nil
                        stale = false
                        note = nil
                    } else if let hidden = result.0?.titles.firstIndex(of: "") {
                        target = nil
                        showingLast = false
                        note = "Card \(hidden + 1) obscured · Showing its last confirmed title"
                    } else if !tracker.visible {
                        if target != nil && state.hand.picks.count == count { showingLast = true }
                        target = nil
                        if state.hand.picks.count > count {
                            showingLast = false
                            note = "Detected pick · " + (state.hand.picks.last ?? "")
                            stale = false
                        }
                    }
                } catch {
                    guard version == revision, active, !(error is CancellationError) else { continue }
                    if let problem = error as? Capture.Problem, problem == .waiting {
                        captureState = "Waiting for frames"
                        continue
                    }
                    tracker = Tracker()
                    target = nil
                    captureState = nil
                    if let problem = error as? Capture.Problem, problem == .wrongDisplay {
                        issue = problem.localizedDescription
                        continue
                    }
                    await SharedFeed.current.stop()
                    guard version == revision else { continue }
                    selected = nil
                    needsAccess = true
                    let code = (error as NSError).code
                    issue = "Capture stopped (\(code)). Select a source from the ••• menu."
                    if state.hand.offers.contains("") { stale = true }
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }
}
