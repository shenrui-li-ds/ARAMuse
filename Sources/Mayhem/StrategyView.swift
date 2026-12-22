import SwiftUI
import MayhemCore
private typealias StrategyState<T> = SwiftUI.State<T>

private let accent = Color(red:0.41,green:0.94,blue:0.81)
private let muted = Color(red:0.70,green:0.78,blue:0.89)

struct StrategyView: View {
    @ObservedObject var desk: Desk
    @StrategyState private var showing = false
    @StrategyState private var journal = false
    private var player: String { desk.state.teams.allies[0] }
    private var choices: [Strategy] { desk.catalog.filter { $0.champions.contains(player) } }
    var body: some View {
        Button { showing.toggle() } label: {
            HStack(spacing:5) {
                Image(systemName:desk.pin == nil ? "scope" : "pin.fill")
                Text(desk.risk.rawValue)
                if desk.layout.cards {
                    if let plan = desk.strategy {
                        Text(plan.build.name).foregroundStyle(.white).lineLimit(1)
                        Spacer(minLength:1)
                        Text("\(plan.progress)/\(plan.build.groups.count) · " + plan.status).foregroundStyle(muted)
                    } else {
                        Text("Explore builds").foregroundStyle(muted)
                        Spacer()
                    }
                }
                Image(systemName:"chevron.down").font(.caption2)
            }.font(.system(size:11,weight:.semibold)).foregroundStyle(accent)
                .padding(.horizontal,desk.layout.cards ? 10:0).frame(height:32)
                .background(accent.opacity(desk.layout.cards ? 0.08:0),in:RoundedRectangle(cornerRadius:7))
        }.help("Strategy, risk and match history")
            .popover(isPresented:$showing) { details }
    }
    private var details: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(journal ? "Match history" : (player.isEmpty ? "Build strategies" : player + " builds")).font(.headline)
                Spacer()
                Button(journal ? "Strategies" : "History") { journal.toggle() }.foregroundStyle(accent)
            }
            if let warning = desk.buildWarning { Text(warning).foregroundStyle(.orange) }
            if journal { history } else {
                Picker("Risk",selection:$desk.risk) {
                    ForEach(Risk.allCases,id:\.self) { mode in Text(mode.rawValue).tag(mode) }
                }.pickerStyle(.segmented).labelsHidden()
                Text(desk.risk == .highRoll ? "Chase rare combinations, including experimental trios." : desk.risk == .adaptive ? "Follow your picks. Keep a fallback while the build is uncertain." : "Favor standalone cards and completed combinations.")
                    .foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                ScrollView {
                    VStack(alignment:.leading,spacing:10) {
                        if let plan = desk.strategy { summary(plan) }
                        Text("Pin a strategy").font(.headline)
                        if choices.isEmpty { Text("Choose your champion to browse builds.") }
                        ForEach(choices) { build in
                            Button { desk.pin = desk.pin == build.id ? nil : build.id } label: {
                                VStack(alignment:.leading,spacing:4) {
                                    HStack {
                                        Text(build.name).bold()
                                        Spacer()
                                        Text(desk.pin == build.id ? "Unpin" : "Pin").foregroundStyle(accent)
                                    }
                                    Text(build.loop ?? "Experimental · previous patch").foregroundStyle(muted)
                                    Text(build.ideal.joined(separator:" · ")).font(.caption)
                                }.padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))
                            }.buttonStyle(OverlayButtonStyle())
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.frame(height:365)
                HStack {
                    Button("Show JSON in Finder") { desk.openCatalog() }
                    Spacer()
                    Button("Reload catalog") { desk.reloadCatalog() }
                }
            }
        }.padding(16).frame(width:368).font(.system(size:12)).preferredColorScheme(.dark)
    }
    @ViewBuilder private func summary(_ p:StrategyPlan) -> some View {
        let b = p.build
        Text(b.name + " · " + p.status).font(.headline).foregroundStyle(accent)
        if let loop = b.loop { Text(loop).bold() }
        ForEach(b.groups.indices,id:\.self) { i in
            let hit = b.groups[i].first(where:p.picks.contains)
            Label(hit ?? b.groups[i].joined(separator:" or "),systemImage:hit == nil ? "circle":"checkmark.circle.fill")
                .foregroundStyle(hit == nil ? muted : accent)
        }
        if !b.extras.isEmpty { Text("Optional · " + b.extras.joined(separator:" · ")) }
        if !b.avoid.isEmpty { Text("Conflicts · " + b.avoid.joined(separator:" · ")).foregroundStyle(.orange) }
        Text("Viable " + p.odds.label(p.odds.viable) + "    Ideal " + p.odds.label(p.odds.ideal)).bold()
        Text("800 simulated drafts chasing this build. Ideal uses the first card in each group plus optional cards. Completion measures cards only. Check haste, resources and uptime before relying on a loop.").font(.caption).foregroundStyle(muted)
        Text(b.fallback)
        let targets = b.items.compactMap(ShopItem.get).map(\.name)
        if !targets.isEmpty { Text(targets.joined(separator:" → ")).foregroundStyle(muted) }
        Text(b.source).font(.caption).foregroundStyle(muted)
        let tries = desk.book.games.filter { $0.champion == player && $0.attempts.contains(b.id) }
        let known = tries.filter { $0.result != nil }
        Text("\(tries.count) tries · \(tries.filter{$0.completed.contains(b.id)}.count) viable · \(known.filter{$0.result == "Win"}.count) wins / \(known.count) known · Score \(p.learned)").font(.caption)
        Divider()
    }
    private var history: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:10) {
                Text("If the game closed before the result arrived, select it here. Unknown results do not affect recommendations.").foregroundStyle(muted)
                if desk.book.games.isEmpty { Text("No live matches recorded.") }
                ForEach(desk.book.games.reversed()) { g in
                    Divider()
                    Text(g.champion + " · " + Date(timeIntervalSince1970:g.start).formatted(date:.abbreviated,time:.shortened)).bold()
                    if let kda = g.kda { Text("Last KDA · " + kda) }
                    ForEach(g.attempts,id:\.self) { id in
                        let title = desk.catalog.first { $0.id == id }?.name ?? id
                        if let seconds = g.reached[id] {
                            Text("Reached at " + String(format:"%d:%02d",seconds/60,seconds%60)).foregroundStyle(accent)
                        }
                        Text(title + (g.completed.contains(id) ? " · Viable" : g.abandoned.contains(id) ? " · Pivoted" : " · Incomplete"))
                    }
                    Text(g.picks.joined(separator:" · ")).foregroundStyle(muted)
                    Text(g.inventory.compactMap(ShopItem.get).map(\.name).joined(separator:" · ")).font(.caption)
                    Text("\(g.offers.count) cards observed").help(g.offers.joined(separator:" · "))
                    HStack {
                        ForEach(["Win","Loss","Unknown"],id:\.self) { value in
                            Button(value) { desk.setResult(g.id,value == "Unknown" ? nil : value) }
                                .foregroundStyle((g.result ?? "Unknown") == value ? accent : muted).buttonStyle(OverlayButtonStyle())
                        }
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.frame(height:405)
    }
}
