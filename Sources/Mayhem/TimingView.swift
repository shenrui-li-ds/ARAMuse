import SwiftUI
import MayhemCore

private typealias Field<T> = SwiftUI.State<T>
private let sea = Color(red:0.41,green:0.94,blue:0.81)
private let hint = Color(red:0.72,green:0.79,blue:0.90)

struct TimingView: View {
    @ObservedObject var desk: Desk
    let plan: ShoppingPlan?
    @Field private var showing = false
    @Field private var target = ""
    @Field private var stackText = ""
    @Field private var gain = ""
    private var c: Combat { desk.state.combat }
    private var rule: TimingRule { desk.timingRule }
    var body: some View {
        let report = Tempo.evaluate(desk.state,plan,rule,desk.rolls,desk.reconnecting)
        Button { showing.toggle() } label: {
            HStack(spacing:6) {
                Image(systemName:"timer")
                Text(report.title).bold().foregroundStyle(report.ready ? .yellow : sea)
                Spacer(minLength:2)
                if !desk.reconnecting {
                    Text(report.alert ? report.reset : (c.haste.map { "\(Int($0)) AH · Cooldowns and anvils" } ?? "Cooldowns and anvils"))
                        .foregroundStyle(hint)
                }
                Image(systemName:"chevron.down")
            }.font(.system(size:11)).lineLimit(1).minimumScaleFactor(0.82)
                .frame(maxWidth:.infinity,minHeight:16).contentShape(Rectangle())
        }.help(report.reset).popover(isPresented:$showing) {
            ScrollView {
                VStack(alignment:.leading,spacing:10) {
                    Text("Timing · " + report.title).font(.headline).foregroundStyle(sea)
                    Text(report.reset).bold()
                    if let a = c.allyAlive, let e = c.enemyAlive {
                        Text("Alive · \(a) allies / \(e) enemies" + (c.enemyBack.map { " · Enemy back in \(Int(ceil($0)))s" } ?? ""))
                    }
                    Text("Check the shop and wave in League. Avoid giving away shutdowns.").foregroundStyle(hint)
                    Divider()
                    Text("Cooldowns · " + (c.haste.map { "\(Int($0)) general AH" } ?? "Waiting for haste")).bold()
                    ForEach(report.spells,id:\.key) { spell in
                        HStack {
                            Text(spell.key).bold().foregroundStyle(spell.key == rule.spell ? sea : .white)
                            Text(String(format:"%.1fs base · %.0f AH",spell.base,spell.effective)).foregroundStyle(hint)
                            Spacer()
                            Text(String(format:"≈ %.2fs",spell.seconds)).monospacedDigit()
                        }
                    }
                    if let key = rule.spell, let t = rule.targetSeconds {
                        Text(String(format:"%@ target %.2fs · Assumed refund %.2fs",key,t,rule.refundSeconds ?? 0))
                    }
                    Text("Rank estimates only. Charges, special scaling, resource limits and random refunds can change actual timing.").font(.caption).foregroundStyle(hint)
                    HStack {
                        TextField("Target AH",text:$target).frame(width:90)
                        Button("Set") { desk.targetAH = Int(target); target = "" }.disabled(!(1...2000).contains(Int(target) ?? 0))
                        if let t = desk.targetAH { Text("\(t) AH") }
                        Button("Use strategy") { desk.targetAH = nil }
                    }
                    if desk.state.hand.picks.contains("Shrink Engine") {
                        HStack {
                            TextField("Stacks",text:$stackText).frame(width:80)
                            Button("Set current stacks") { desk.state.combat.stacks = Int(stackText); stackText = "" }
                                .disabled(!(0...500).contains(Int(stackText) ?? -1))
                        }
                    }
                    Divider()
                    Text("Shopping and anvils").bold()
                    ForEach(report.details,id:\.self) { Text($0).foregroundStyle(hint) }
                    Text(report.anvil).foregroundStyle(sea).bold()
                    Text("Record the largest haste offer per anvil, including 0 when none appears. Estimates assume independent rolls like your local sample.").font(.caption)
                    HStack {
                        TextField("Best AH",text:$gain).frame(width:70)
                        Button("Log") { if let n = Int(gain) { desk.rolls.append(n); gain = "" } }
                            .disabled(!(0...200).contains(Int(gain) ?? -1))
                        Button("No AH") { desk.rolls.append(0) }
                        Button("Undo") { desk.rolls.removeLast() }.disabled(desk.rolls.isEmpty)
                    }
                    Text("\(desk.rolls.count) local rolls" + (desk.rolls.last.map { " · Last offer +\($0) AH" } ?? "")).foregroundStyle(hint)
                }.font(.system(size:12)).buttonStyle(OverlayButtonStyle()).textFieldStyle(.roundedBorder)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(16)
            }.frame(width:370,height:520).preferredColorScheme(.dark)
        }
    }
}
