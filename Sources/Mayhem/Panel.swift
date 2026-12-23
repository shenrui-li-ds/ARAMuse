import SwiftUI
import MayhemCore
// Select the property wrapper on CLT installations without SwiftUIMacros.
private typealias ViewState<T> = SwiftUI.State<T>

private let mint = Color(red: 0.41, green: 0.94, blue: 0.81)
private let frost = Color(red: 0.66, green: 0.75, blue: 0.86)
private let gold = Color(red: 1, green: 0.8, blue: 0.46)
private let ink = Color(red: 0.045, green: 0.073, blue: 0.123)
private let db = Catalog.shared

private struct ControlTarget: ViewModifier {
    @ViewState private var hovering = false
    @Environment(\.isEnabled) private var enabled
    var pressed = false

    func body(content: Content) -> some View {
        content
            .frame(minWidth: 36, minHeight: 32)
            .contentShape(Rectangle())
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .fill(.white.opacity(!enabled ? 0 : pressed ? 0.22 : hovering ? 0.14 : 0))
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .opacity(enabled ? 1 : 0.5)
    }
}

struct OverlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(ControlTarget(pressed: configuration.isPressed))
    }
}

private struct Search: View {
    let champion: Bool
    let excluded: [String]
    let select: (String) -> Void
    @ViewState private var query = ""
    @FocusState private var focus: Bool
    var body: some View {
        let all = champion ? db.champions.map(\.name) : db.augments.map(\.name)
        let results = all.filter { !excluded.contains($0) && (query.isEmpty || $0.key.contains(query.key)) }
            .sorted { a,b in (a.key.hasPrefix(query.key) ? 0 : 1, a) < (b.key.hasPrefix(query.key) ? 0 : 1, b) }
        VStack(spacing: 8) {
            HStack {
                TextField(champion ? "Search champions" : "Search augments", text: $query)
                    .focused($focus).onSubmit { if let first = results.first { select(first) } }
                Button("Clear") { select("") }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(results, id: \.self) { name in
                        Button { select(name) } label: {
                            HStack {
                                if champion, let pic = db.champion(name)?.portrait {
                                    Image(decorative: pic, scale: 2)
                                }
                                Text(name)
                                Spacer()
                                if !champion { Text(db.augment(name)?.rarity ?? "").foregroundStyle(frost).font(.caption) }
                            }.padding(5).contentShape(Rectangle())
                        }.buttonStyle(OverlayButtonStyle())
                    }
                    if results.isEmpty { Text("No catalog match").foregroundStyle(frost) }
                }
            }.id(query)
        }.padding(14).frame(width: 300, height: 310)
            .onAppear { focus = true }.preferredColorScheme(.dark)
    }
}

private struct Portrait: View {
    @ObservedObject var desk: Desk
    let index: Int
    @ViewState private var editing = false
    var body: some View {
        let team = desk.state.teams.allies + desk.state.teams.enemies
        let name = team[index]
        Button { editing = true } label: {
            Group {
                if let face = db.champion(name)?.portrait {
                    Image(decorative: face, scale: 1).resizable()
                } else {
                    Image(systemName: index == 0 ? "person.fill" : "plus")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(index == 0 ? mint : frost.opacity(0.7))
                }
            }.frame(width: 37, height: 37)
                .background(.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(index == 0 ? mint : .white.opacity(0.15), lineWidth: index == 0 ? 2 : 1))
        }.buttonStyle(OverlayButtonStyle())
            .help((index == 0 ? "You · " : "") + (name.isEmpty ? "Add champion" : name) + " · Edit manually")
            .popover(isPresented: $editing) {
                Search(champion: true, excluded: team.filter { $0 != name }) {
                    desk.editChampion(index, $0)
                    editing = false
                }
            }
    }
}

private struct ItemIcon: View {
    let item: ShopItem?
    let size: CGFloat
    var body: some View {
        Group {
            if let image = item?.icon {
                Image(decorative: image, scale: 1).resizable()
            } else { Color.white.opacity(0.055) }
        }.frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
            .overlay(RoundedRectangle(cornerRadius: size * 0.2).stroke(.white.opacity(0.18)))
            .help(item.map { "\($0.name) · \($0.cost)g" } ?? "Empty slot")
    }
}

private struct EvidenceLine: View {
    let plan: ShoppingPlan
    @ViewState private var showing = false

    func rates(_ item: ShopItem) -> String {
        guard let stat = plan.stats(item) else { return "No rates in snapshot" }
        return String(format: "%.1f%% win · %.1f%% pick · %d games", stat.win, stat.pick, stat.games)
    }

    var body: some View {
        if let first = plan.path.first {
            Button { showing.toggle() } label: {
                HStack(spacing: 5) {
                    Text(rates(first)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Text("Build · Why?").foregroundStyle(mint)
                }.contentShape(Rectangle())
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(frost)
            .popover(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 11) {
                    Text("OP.GG · ARAM Mayhem · " + db.version).font(.headline)
                    Text(plan.championID + " · Upcoming purchases").foregroundStyle(frost)
                    ScrollView { VStack(alignment:.leading,spacing:10) {
                    ForEach(plan.targets) { item in
                        Divider()
                        HStack {
                            ItemIcon(item: item,size: 30)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).bold()
                                Text(rates(item)).foregroundStyle(frost)
                            }
                        }
                        Text(plan.explanation(item)).foregroundStyle(mint)
                        if let stat = plan.stats(item), stat.games < 30 {
                            Text("Small sample · Limited weight").foregroundStyle(gold)
                        } else if let stat = plan.stats(item), stat.bonus > 0 {
                            Text("Champion stats raised this item’s score").foregroundStyle(frost)
                        } else if plan.stats(item) == nil {
                            Text("Based on build rules only").foregroundStyle(frost)
                        }
                    }
                    } }.frame(height:min(390,CGFloat(plan.targets.count) * 108))
                    Text("Champion item results across augments. Boots have a separate pick rate. These rates do not predict your chance of winning.")
                        .font(.caption).foregroundStyle(frost).fixedSize(horizontal:false,vertical:true)
                }.font(.system(size:12)).padding(16).frame(width:345).preferredColorScheme(.dark)
            }
        }
    }
}

private struct ItemPreview: View {
    let plan: ShoppingPlan
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.turn.down.right").font(.system(size: 10))
            if let first = plan.path.first {
                ForEach(plan.path) { item in ItemIcon(item: item,size: 18) }
                Text(first.name).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text("≈\(plan.remaining)g").monospacedDigit().foregroundStyle(gold)
            } else {
                Text(plan.reason).lineLimit(1)
                Spacer()
            }
        }
        .font(.system(size: 11,weight: .semibold)).foregroundStyle(frost)
        .help("If picked · " + plan.reason + "\n" + plan.path.map(\.name).joined(separator: " → "))
    }
}

private struct BuildView: View {
    @ObservedObject var desk: Desk
    let plan: ShoppingPlan?
    @ViewState private var editPicks = false
    private var shop: Shop { desk.state.shop }
    var body: some View {
        VStack(alignment: .leading,spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: "basket.fill").foregroundStyle(mint)
                Text(desk.reconnecting ? "LAST BUY PLAN · RECONNECTING" : "NEXT BUY").font(.system(size: 10,weight: .bold)).tracking(1.4).foregroundStyle(frost)
                Spacer()
                Image(systemName: "circle.circle.fill").foregroundStyle(gold)
                Text(shop.gold.map { "\($0)g" } ?? "Gold unknown").foregroundStyle(gold).monospacedDigit()
            }
            if let plan, let next = plan.next {
                HStack(spacing: 10) {
                    ItemIcon(item: next,size: 40)
                    VStack(alignment: .leading,spacing: 4) {
                        HStack(spacing: 5) {
                            Text(next.name).font(.system(size: 15,weight: .bold)).lineLimit(1).minimumScaleFactor(0.76)
                            Spacer(minLength: 3)
                            Text("≈\(plan.price)g").foregroundStyle(gold).monospacedDigit()
                        }
                        let gap = plan.price - (shop.gold ?? 0)
                        HStack(spacing: 6) {
                            if shop.gold != nil {
                                Text(gap > 0 ? "Save \(gap)g" : "Affordable")
                                    .foregroundStyle(gap > 0 ? gold : mint)
                            }
                            if let goal = plan.path.first, goal.id != next.id {
                                Text("→ " + goal.name + " · target stats ↓").foregroundStyle(frost).lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }.font(.system(size: 11, weight: .semibold))
                    }
                }
                EvidenceLine(plan:plan)
                Text(plan.reason).font(.system(size: 12)).foregroundStyle(frost).lineLimit(1).minimumScaleFactor(0.78)
            } else {
                Text(plan?.reason ?? "Choose your champion to see a shopping plan.")
                    .foregroundStyle(frost).frame(height: 48)
            }
            Divider().overlay(.white.opacity(0.09))
            HStack(spacing: 6) {
                Text("Build").foregroundStyle(frost)
                ForEach(plan?.path ?? []) { item in ItemIcon(item:item,size: 23) }
                Spacer()
                Text("Bag").foregroundStyle(frost)
                ForEach(0..<6,id: \.self) { index in
                    let id = index < shop.owned.count ? shop.owned[index] : nil
                    ItemIcon(item: id.flatMap(ShopItem.get),size: 21)
                        .overlay { if let id, ShopItem.get(id) == nil { Text("?").help("Unknown item #\(id)") } }
                }
            }.font(.system(size: 11))
            HStack {
                let picks = desk.state.hand.picks
                Text(picks.isEmpty ? "No picks recorded" : picks.joined(separator:" · "))
                    .lineLimit(1).help(picks.joined(separator:" · ")).foregroundStyle(frost)
                Spacer(minLength: 4)
                Button { editPicks = true } label: {
                    Label("Edit picks",systemImage: "pencil").foregroundStyle(mint)
                }.popover(isPresented:$editPicks) {
                    VStack(alignment: .leading,spacing: 6) {
                        Text("Recorded augments").font(.headline)
                        ForEach(Array(picks.enumerated()),id: \.offset) { i, pick in
                            HStack {
                                Text(pick)
                                Spacer()
                                Button("Remove") { desk.state.hand.picks.remove(at:i) }
                            }
                        }
                        Text("Add a missed pick").foregroundStyle(frost)
                        Search(champion:false,excluded:picks) { name in
                            if !name.isEmpty { desk.state.hand.picks.append(name) }
                            editPicks = false
                        }
                    }.padding(14).frame(width: 330).preferredColorScheme(.dark)
                }
            }.font(.system(size: 11,weight: .medium))
        }.padding(13)
            .background(.white.opacity(0.05),in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.08)))
    }
}

private struct CardEvidence: View {
    let option: Option
    let card: Augment
    let odds: RollOdds?
    let champion: String
    let spent: Bool
    @ViewState private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            Text(odds.map { "≈" + $0.percent($0.improveRate) + " · " + $0.confidence + " · Why?" } ?? "Why?")
                .foregroundStyle(mint).font(.system(size: 10,weight: .semibold))
        }
        .help("Modeled chance to improve this slot · Confidence · Scoring details")
        .popover(isPresented:$open) {
            VStack(alignment:.leading,spacing:9) {
                Text(card.name).font(.headline)
                Text(champion + " · Mayhem · " + db.version).foregroundStyle(frost)
                if let stats = option.stats {
                    Text("OP.GG tier " + String(stats.tier) + " · Popularity " + String(format:"%.2f",stats.popular))
                    Text("Popularity is a score. Lower OP.GG tier numbers rank higher.").font(.caption).foregroundStyle(frost)
                } else { Text("No OP.GG champion grade").foregroundStyle(frost) }
                Divider()
                Text("Fit score " + String(option.score)).bold().foregroundStyle(mint)
                Text("Overall tier " + String(card.tier) + " · Base " + String(53 - 5 * card.tier))
                ForEach(option.reasons,id: \.self) { Text($0) }
                Divider()
                if let odds {
                    Text(odds.rarity + " reroll · " + String(odds.total) + " unseen cards").bold()
                    Text("Improve this slot  ≈" + odds.percent(odds.improveRate))
                    Text("Beat the best offer  ≈" + odds.percent(odds.bestRate))
                    Text(String(format:"Expected gain over best · +%.2f fit points",odds.expectedGain))
                    Text("Confidence · " + odds.confidence).foregroundStyle(odds.confidence == "Low" ? gold : mint)
                    Text("\(odds.samples) local offers for this champion and rarity · \(odds.matching) rerolls in this round")
                    Text("Champion listings and local offers weight unseen cards. Confidence reflects matching reroll volume. Actual eligibility and draw weights are unknown.")
                        .font(.caption).foregroundStyle(frost)
                } else { Text(spent ? "Reroll spent" : "No reroll estimate available") }
            }.font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                .padding(16).frame(width:340).preferredColorScheme(.dark)
        }
    }
}

private struct Offer: View {
    private func cardSummary(_ option: Option, _ item: Augment, _ ranking: Bool) -> String {
        guard ranking else { return "Tier " + String(item.tier) }
        if let stats = option.stats { return "Champion tier " + String(stats.tier) }
        return option.reasons.first ?? "Overall tier only"
    }
    @ObservedObject var desk: Desk
    let index: Int
    let report: Comparison
    let preview: ShoppingPlan?
    @ViewState private var editing = false

    var body: some View {
        let hand = desk.state.hand
        let option = report.options[index]
        let name = index < hand.offers.count ? hand.offers[index] : ""
        let item = db.augment(name)
        let ranking = !desk.stale && !desk.scanning && report.best != nil
        let best = ranking && report.best == index
        let roll = ranking && report.roll == index
        let accent = best ? mint : roll ? gold : frost
        VStack(spacing: 2) {
        HStack(spacing: 5) {
            Button { editing = true } label: {
                HStack(spacing: 12) {
                    Text("\(index+1)").font(.system(.body, design: .monospaced).bold())
                        .frame(width: 27, height: 30).foregroundStyle(accent)
                        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name.isEmpty ? "Add card \(index+1)" : name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(name.isEmpty ? frost : Color.white).lineLimit(1).minimumScaleFactor(0.78)
                        if let item {
                            let evidence = cardSummary(option, item, ranking)
                            Text("\(item.rarity) · \(evidence)").font(.system(size: 11)).foregroundStyle(frost)
                                .lineLimit(1).truncationMode(.tail)
                        }
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(OverlayButtonStyle())
                .help(name.isEmpty ? "Choose a card manually" : "\(name) · OP.GG tier \(item?.tier ?? 0)\n" + option.reasons.joined(separator: " · "))
                .popover(isPresented: $editing) {
                    Search(champion: false, excluded: hand.offers.filter { $0 != name }) { value in
                        desk.discardScan()
                        if desk.state.hand.offers.indices.contains(index) { desk.state.hand.offers[index] = value }
                        editing = false
                    }
                }
            if let item {
                VStack(alignment: .trailing, spacing: 3) {
                    if ranking {
                        Text(option.reasons.contains(where:{ $0.contains(" trap · ") }) ? "⚠ Trap" : best ? "Top fit" : roll ? "Reroll?" : option.fit)
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(accent)
                    }
                    if ranking {
                        CardEvidence(option:option,card:item,odds:report.odds[index],
                                     champion:desk.state.teams.allies[0],spent:hand.spent.contains(index))
                    }
                    if hand.spent.contains(index) { Text("Spent").font(.caption2).foregroundStyle(frost) }
                    else if hand.golden.contains(index) { Text("Golden").font(.caption2).foregroundStyle(gold) }
                }
                Menu {
                    Button("Record pick & clear cards") {
                        desk.discardScan()
                        desk.state.hand.choose(index)
                    }
                    Divider()
                    Button(hand.spent.contains(index) ? "Restore reroll" : "Mark reroll spent") {
                        if hand.spent.contains(index) { desk.state.hand.spent.remove(index) }
                        else { desk.state.hand.spent.insert(index); desk.state.hand.golden.remove(index) }
                    }
                    if item.rarity != "Prismatic" {
                        Button(hand.golden.contains(index) ? "Use regular reroll" : "Mark golden reroll") {
                            desk.state.hand.golden = hand.golden.contains(index) ? [] : [index]
                            desk.state.hand.spent.remove(index)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").modifier(ControlTarget()).accessibilityLabel("Card options")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("Record a pick or change the reroll")
            } else {
                Button { editing = true } label: { Image(systemName: "plus").foregroundStyle(frost) }
                    .accessibilityLabel("Add card")
            }
        }
        if let preview { VStack(spacing: 1) { ItemPreview(plan:preview); EvidenceLine(plan:preview) }.padding(.leading,38) }
        }.padding(.horizontal, 12).frame(height: preview == nil ? 70 : 123)
            .background(best ? mint.opacity(0.105) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(best ? mint.opacity(0.65) : .white.opacity(0.07)))
    }
}

// SwiftUI's hosting view consumes clicks before background dragging can begin.
// Give only the title area to AppKit, leaving the header buttons interactive.
private struct TitleHandle: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
    func makeNSView(context: Context) -> Handle {
        let handle = Handle()
        handle.toolTip = "Drag to move ARAMuse"
        return handle
    }
    func updateNSView(_ view: Handle, context: Context) {}
}

// Keep menu tracking independent of frequent OCR and inventory publications.
private struct SettingsMenu: View, Equatable {
    let desk: Desk
    let opacity: Int
    let automatic: Bool
    let needsAccess: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.desk === rhs.desk && lhs.opacity == rhs.opacity && lhs.automatic == rhs.automatic && lhs.needsAccess == rhs.needsAccess
    }

    var body: some View {
        Menu {
            Section("Background opacity") {
                ForEach([40,55,70,85,100], id: \.self) { value in
                    Button((opacity == value ? "✓ " : "") + (value == 100 ? "Off" : String(value) + "%")) { desk.opacity = value }
                }
            }
            Divider()
            Button(automatic ? "Pause automatic scanning" : "Resume automatic scanning") { desk.toggleAuto() }
            if !needsAccess { Button("Stop sharing") { desk.stopSharing() } }
            Button("Share game display") { desk.grant() }
            Button("Choose League window") { desk.grant(display: false) }
            Button("Screen Recording settings…") {
                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            Button("Restart ARAMuse") { desk.restart() }
            Button("Reset session") { desk.changeMode(desk.state.mode) }
            Button("Quit ARAMuse") { NSApp.terminate(nil) }
        } label: { Image(systemName: "ellipsis.circle").modifier(ControlTarget()).accessibilityLabel("Settings") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }
}

struct Panel: View {
    static let contentWidth: CGFloat = 420
    static let shadowInset: CGFloat = 10
    static let windowWidth = contentWidth + 2 * shadowInset
    @ObservedObject var desk: Desk
    @ViewState private var showHelp = false
    @ViewState private var tactics = false
    var body: some View {
        let session = desk.state
        let report = Coach.compare(session.teams, session.hand, shop:session.shop,history:session.mode == .live ? desk.history : OfferHistory(),strategy:desk.strategy,route:desk.route,level:session.combat.level,learned:desk.learned)
        let plans = Shopper.plans(session,strategy:desk.strategy,route:desk.route)
        VStack(alignment: .leading, spacing: 5) {
            header
            HStack(spacing: 6) {
                Button { desk.layout.toggleTeam() } label: {
                    Label("Game Plan", systemImage: desk.layout.team ? "chevron.down" : "chevron.right")
                }
                Button { desk.layout.cards.toggle() } label: {
                    Label("Augments", systemImage: desk.layout.cards ? "chevron.down" : "chevron.right")
                }
                Spacer()
                if !desk.layout.cards { StrategyView(desk:desk) }
                if !desk.layout.cards && session.mode == .live {
                    Button {
                        desk.layout.cards = true
                    } label: {
                        Text(desk.needsAccess ? "Share display" : desk.issue != nil ? "Check capture" : desk.automatic ? "Auto-scan on" : "Scan paused")
                            .foregroundStyle(desk.needsAccess || desk.issue != nil || !desk.automatic ? gold : frost)
                    }
                } else if !desk.layout.team {
                    Text(session.teams.allies[0]).foregroundStyle(frost)
                }
            }.foregroundStyle(mint).font(.system(size: 12,weight: .semibold))
            TimingView(desk:desk,plan:plans.active)
            ScrollView {
            VStack(alignment:.leading,spacing: 7) {
            if desk.layout.team {
                modeBar
                roster
                gamePlan(report,plans.active)
            }
            if desk.layout.cards {
            StrategyView(desk:desk)
            HStack {
                eyebrow("AUGMENTS")
                if session.mode == .live {
                    Text("\(desk.stats.frames) frames · \(desk.stats.rows) reads").font(.caption2).foregroundStyle(frost)
                        .help("Frames analyzed and frames with a complete row")
                }
                if !session.hand.picks.isEmpty {
                    Text("\(session.hand.picks.count) picked").font(.caption).foregroundStyle(frost)
                        .help(session.hand.picks.joined(separator: " · "))
                }
                Spacer()
                Button("Next round") {
                    desk.discardScan()
                    desk.state.hand.choose(nil)
                }.foregroundStyle(frost).disabled(session.hand.offers.allSatisfy(\.isEmpty))
                    .help("Clear the offers without recording a pick")
            }
            VStack(spacing: 7) {
                ForEach(session.hand.offers.indices, id: \.self) { i in Offer(desk: desk, index: i, report: report, preview: plans.previews[i]) }
            }
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: desk.issue != nil ? "exclamationmark.triangle" : "arrow.triangle.2.circlepath")
                Text(desk.issue ?? desk.historyWarning ?? desk.liveHint ?? desk.note ?? (desk.needsAccess && session.mode == .live ? "Share the display running fullscreen League, then return to the game." : desk.scanning ? "Reading card titles…" : session.teams.allies[0].isEmpty ? "Choose your champion in the highlighted slot." : report.rollText))
                    .font(.system(size: 12, weight: .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }.foregroundStyle(desk.issue != nil || report.roll != nil ? gold : frost)
                .frame(height: 30)
            }
            BuildView(desk: desk,plan:plans.active)
            }.padding(1)
            }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            if desk.layout.cards { actions }
        }.font(.system(size: 12, weight: .medium)).buttonStyle(OverlayButtonStyle())
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(width: Self.contentWidth, height: desk.panelHeight, alignment: .topLeading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
                ZStack {
                    ink
                    RadialGradient(colors: [mint.opacity(0.145), .clear], center: .topLeading, startRadius: 0, endRadius: 300)
                    RadialGradient(colors: [Color.indigo.opacity(0.14), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 330)
                }
                .clipShape(shape)
                .compositingGroup()
                .opacity(Double(desk.opacity) / 100)
                .background {
                    // Cut out the caster so only the exterior shadow remains.
                    shape.fill(.black)
                        .shadow(color: .black.opacity(0.34), radius: 3)
                        .overlay { shape.fill(.black).blendMode(.destinationOut) }
                        .compositingGroup()
                        .allowsHitTesting(false)
                }
            }
            .padding(Self.shadowInset)
            .foregroundStyle(.white).preferredColorScheme(.dark).tint(mint)
    }

    func eyebrow(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(frost)
    }

    var header: some View {
        HStack(spacing: 1) {
            HStack(spacing: 8) {
                Image(nsImage: Branding.logo).resizable().frame(width:32,height:32)
                (Text("ARA") + Text("Muse").foregroundColor(mint)).font(.system(size: 20, weight: .heavy, design: .rounded))
                Text(desk.layout.team ? "MAYHEM" : desk.state.mode.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(mint)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                    .font(.system(size: 11)).foregroundStyle(frost)
            }
            .overlay { TitleHandle().padding(.vertical, -10) }
            Button { showHelp.toggle() } label: { Image(systemName: "questionmark.circle") }
                .accessibilityLabel("Help")
                .popover(isPresented: $showHelp, arrowEdge: .bottom) { helpView }
            Button {
                desk.layout.toggleCompact()
            } label: {
                Image(systemName: desk.layout.isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
            }
            .accessibilityLabel(desk.layout.isCompact ? "Expand both sections" : "Collapse both sections")
            .help(desk.layout.isCompact ? "Expand Game Plan and Augments" : "Collapse Game Plan and Augments")
            Button { desk.hide() } label: {
                Image(systemName: "minus")
            }
            .accessibilityLabel("Hide panel")
            .help("Hide panel  ⌃⌥F")
            SettingsMenu(desk: desk, opacity: desk.opacity, automatic: desk.automatic, needsAccess: desk.needsAccess).equatable()
        }.font(.system(size: 14))
    }

    var modeBar: some View {
        HStack {
            HStack(spacing: 1) {
                ForEach(Mode.allCases, id: \.self) { mode in
                    let selected = mode == desk.state.mode
                    Button { if !selected { desk.changeMode(mode) } } label: {
                        Text(mode.rawValue).font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 11).frame(height: 32)
                            .foregroundStyle(selected ? Color.white : frost)
                            .background(.white.opacity(selected ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 7))
                    }.help("Start a new \(mode.rawValue) session")
                }
            }.padding(3).background(.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 9))
            Spacer()
            Circle().fill(desk.state.mode == .live && desk.state.seconds != nil ? mint : gold).frame(width: 6, height: 6)
            Text(desk.state.mode == .live ? (desk.reconnecting ? "Reconnecting…" : desk.needsAccess ? "Choose capture" : desk.captureState ?? desk.status + (desk.automatic ? " · Auto" : " · Paused")) : desk.state.mode == .demo ? "Example match" : "Offline")
                .font(.system(size: 11)).foregroundStyle(frost).lineLimit(2)
        }
    }

    var roster: some View {
        VStack(spacing: 8) {
            ForEach(0..<2, id: \.self) { side in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(side == 0 ? "YOUR TEAM" : "ENEMIES").tracking(1.2)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(side == 0 ? mint : Color(red: 1, green: 0.58, blue: 0.58))
                        if side == 0 { Text(desk.state.teams.allies[0].isEmpty ? "You first →" : desk.state.teams.allies[0])
                            .font(.system(size: 13, weight: .semibold)).lineLimit(1) }
                    }
                    Spacer()
                    ForEach(0..<5, id: \.self) { n in Portrait(desk: desk, index: n + side * 5) }
                }
            }
        }
    }

    func gamePlan(_ report: Comparison,_ shopping:ShoppingPlan?) -> some View {
        let guide = GamePlan(desk.state,desk.strategy,report,shopping,stale:desk.reconnecting, rule:desk.timingRule,catalog:desk.catalog,fit:desk.directions.first)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "scope").foregroundStyle(mint)
                eyebrow("GAME PLAN")
                Spacer()
                if desk.state.teams.allies[0].isEmpty {
                    Button("Try demo →") { desk.changeMode(.demo) }.foregroundStyle(mint)
                } else {
                    Button("Tactics ↗") { tactics.toggle() }.foregroundStyle(mint)
                        .popover(isPresented:$tactics) {
                            VStack(alignment:.leading,spacing:10) {
                                Text("Matchup tactics").font(.headline)
                                Text(report.plan)
                                Text(report.alternative).foregroundStyle(frost)
                            }.padding(16).frame(width:320).fixedSize(horizontal:false,vertical:true).preferredColorScheme(.dark)
                        }
                }
            }
            Text(guide.style).font(.system(size:15,weight:.bold)).lineLimit(1).minimumScaleFactor(0.8)
            Text(guide.action).foregroundStyle(frost).lineLimit(2).help(guide.action)
            Label(guide.spike,systemImage:"bolt.fill").foregroundStyle(gold).lineLimit(2).help(guide.spike)
        }.padding(13).frame(maxWidth: .infinity, minHeight: 111, alignment: .topLeading)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder var actions: some View {
        if desk.state.mode == .demo {
            let available = [2,1,0].first { !desk.state.hand.spent.contains($0) }
            HStack(spacing: 10) {
                Button {
                    guard let index = available else { return }
                    var offers = desk.state.hand.offers
                    offers[index] = ["Recursion","Firebrand","Scopier Weapons"][index]
                    desk.state.hand.receive(offers)
                } label: {
                    Label(available.map { "Simulate reroll #\($0+1)" } ?? "All rerolls used", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 41)
                        .background(mint, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(ink)
                }.disabled(available == nil || desk.state.hand.offers.contains(""))
                Button { desk.changeMode(.demo) } label: {
                    Text("Reset demo").frame(width: 100, height: 41)
                        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                }
            }
        } else {
            scanActions
        }
    }

    var scanActions: some View {
        HStack(spacing: 10) {
            Button { if desk.needsAccess { desk.grant() } else { desk.scan() } } label: {
                HStack(spacing: 9) {
                    Image(systemName: "viewfinder")
                    Text(desk.actionTitle).font(.system(size: 14, weight: .bold))
                    Spacer()
                    if !desk.needsAccess { Text("⌃⌥S").opacity(0.75) }
                }.padding(.horizontal, 16).frame(height: 41)
                    .background(mint, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(ink)
            }
            Button { desk.loadImage() } label: {
                Label("Import", systemImage: "photo").frame(width: 100,height: 41)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
            }.help("Read cards from an image")
        }.disabled(desk.scanning || desk.state.mode == .demo)
    }

    var helpView: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Using ARAMuse").font(.headline)
            Text("Game Plan shows build direction, augment targets and the next spike. Tactics covers team matchups. Editing a portrait switches to Manual. Changing modes starts over.")
            Text("Share game display once per launch. Live resumes when League returns. Stop sharing clears the selection. ⌃⌥S scans and ⌃⌥F toggles this panel.")
            Text("Click a card to fix a title. Use its ••• menu to record a pick or mark a golden or spent roll. Live scans automatically and infers picks from clicks. Use Next round if you skip recording a pick.")
            Text("Each card previews up to three build targets and the first target’s remaining price. Next Buy uses recorded picks only. Hover icons for names. ≈ uses Data Dragon recipes and owned components. Live gold comes from League.")
            Text("Card Why? shows source grades and weighted reroll estimates. Low, Medium and High reflect local reroll samples. Build · Why? shows upcoming purchases for up to six slots.")
            Text("Local history · \(desk.history.count) confirmed cards · This patch").foregroundStyle(mint)
            Text("Data Dragon \(db.version) · OP.GG · METAsrc · Mobalytics").foregroundStyle(frost)
            if desk.shortcutWarning { Text("A shortcut is busy. Use the menu bar or buttons.").foregroundStyle(gold) }
        }.padding(18).frame(width: 325).fixedSize(horizontal: false, vertical: true).preferredColorScheme(.dark)
    }
}
