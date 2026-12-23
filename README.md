# ARAMuse

<img src="docs/icon.png" width="96" alt="ARAMuse app icon">

**Game Plan** suggests a build style, an augment to favor or watch for, and the next purchase or cooldown breakpoint. Open **Tactics** for matchup advice. **Timing** stays visible when Game Plan folds.

Personal ARAM Mayhem companion for macOS 14+ and Windows x64. Both overlays use the same local Swift recommendation engine and patch data. Try **Demo** to explore a sample match without League.

<img src="docs/demo.png" width="420" alt="The demo ranks Critical Rhythm for Jinx and compares a reroll of Tank Engine.">

## Windows setup

To use a prebuilt copy, install the x64 [Visual C++ runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe) and the [Swift toolchain](https://www.swift.org/install/windows/). Sign in to GitHub, open a successful [Windows run](https://github.com/shenrui-li-ds/ARAMuse/actions/workflows/windows.yml), download **ARAMuse-windows-x64** under **Artifacts**, extract the entire ZIP and launch `ARAMuse.exe`. This package includes .NET and English OCR.

### Build from a clone

Use an x64 Windows PC. For a source build, install Git, the Windows SDK and C++ tools, Swift and the .NET 8 SDK. If you have Visual Studio 2022 already, use Visual Studio Installer to add the C++ desktop workload and Windows 11 SDK. The [Swift Windows installation guide](https://www.swift.org/install/windows/) lists the components. For a fresh setup run these commands in PowerShell.

```powershell
winget install -e --id Git.Git
winget install -e --id Microsoft.VisualStudio.2022.Community --source winget --custom "--add Microsoft.VisualStudio.Component.Windows11SDK.22621 --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.VC.Tools.ARM64"
winget install -e --id Swift.Toolchain --source winget
winget install -e --id Microsoft.DotNet.SDK.8
```

Open a fresh PowerShell window. If you already cloned ARAMuse, run the last command from the repo root.

```powershell
git clone https://github.com/shenrui-li-ds/ARAMuse.git
cd ARAMuse
.\Start-Windows.cmd
```

The first build downloads Tesseract and a checksum-verified English OCR model. Start subsequent sessions with `dist\Windows\ARAMuse.exe`. Keep its directory together. After pulling changes, close the app and rerun `Start-Windows.cmd`.

With Swift 6.4.4 and Visual Studio 2022 Build Tools, the default Swift build can fail to find `stdlib.h`. The Windows script loads the x64 compiler environment and selects SwiftPM’s native build system. Swift 6.4.4 warns that this option is deprecated. If a future Swift release removes it, revisit both Swift commands in `Windows/build.ps1`.

### Play on Windows

1. Choose **Demo** to try the panel. Each card previews up to three build targets and the remaining cost of the first target. Click **Build · Why?** to inspect the full path, or click the card title for the reasoning and choose **Yes** to record it. Select the portraits to enter a manual roster, with your champion first.
2. For a match, choose **Live**, leave **••• → Scan cards** checked, and set League to English and **Borderless**. Drag the logo to move the overlay. Click **Game Plan** or **Augments** to fold a section, or use the diagonal arrow for both. **Timing** and **Next Buy** stay visible. Right-click anywhere to change opacity or open the other settings.
3. Live polls the local Riot client every four seconds. **Online** enables a champion-ID lookup on game detection. While League is in front, the app reads a band of the visible screen containing the card titles. It processes pixels locally in memory. Two matching reads confirm offers. While tracking a confirmed row, Windows sends mouse events to the overlay. The overlay checks left clicks against the three or four card regions while League has focus. Two missing reads or two matching reads of an entirely new row can confirm a pick. Fast picks before confirmation can still be missed. Use **Edit picks** to correct them.
4. Press **Ctrl+Alt+F** to minimize or restore the overlay without taking focus from League. Live polling and card scanning continue while minimized. The shortcut is global while ARAMuse runs. Close any open ARAMuse dialogs first. If the menu says **Shortcut unavailable**, use the taskbar instead.
5. **Next Buy** shows the recommended component or finished item, estimated price and gold gap. Hover icons for names. **Build** shows the next three targets and **Bag** shows six inventory slots. A question mark represents an unknown item. Click the strategy bar to change risk, path or strategy. **Timing** and **Tactics** show cooldown and matchup advice.

Windows uses the same bundled item images and champion portraits as macOS. Open **•••** and choose **40%**, **55%**, **70%**, **85%** or **Off (100%)** directly under **Overlay opacity**. A checkmark shows the current setting. Opacity affects the whole panel. Screenshot import, the scan-once shortcut, manual golden reroll marking, history editing and anvil sample entry are still Mac-specific.

Windows stores editable strategies and patch-specific learning under `%LOCALAPPDATA%\ARAMuse`. To bring existing history over, close both apps and copy `strategies.json`, `offers-*.json` and `builds-*.json` from `~/Library/Application Support/ARAMuse/` before first launch. Back up existing files first. Each computer learns independently.

## macOS first launch and upgrades

Quit the previous build and open `dist/ARAMuse.app` before queuing. ARAMuse uses `local.aramhelper.ARAMuse` for its macOS identity and preferences. If you upgrade from an older installation, the first launch imports missing preferences and the panel position. It copies your edited strategies, backups and learning history to `~/Library/Application Support/ARAMuse/` and leaves the original files in place. ARAMuse verifies the migration and runs it only once.

If a file conflicts or verification fails, startup stops. Back up both folders and move the conflicting destination file aside before retrying. After migration, edit only the ARAMuse copy.

On the first launch with League gameplay closed, ARAMuse requests Screen Recording access if needed. An upgrade from an older installation may require granting access again. Approve **ARAMuse** in **System Settings → Privacy & Security → Screen & System Audio Recording** and quit and reopen if macOS asks. To revisit this later, use **••• → Screen Recording settings…**. Automatic setup runs once. You can also use the display picker without granting system-wide access.

## Use in a match on macOS

1. Open `dist/ARAMuse.app` before you queue. The spark icon in the menu bar shows or hides the panel and lets you quit. Drag the header to move the panel. The diagonal arrows collapse Game Plan and Augments together. Click again to expand both. Timing and Next Buy stay visible. On first launch Apple Vision can take tens of seconds to prepare. It uses synthetic text at startup.
2. Use English game text and preferably borderless windowed mode. **Live** checks Riot’s local game endpoint every four seconds. Check that your portrait comes first in the top row. If the client is unavailable, select **Manual** and click the portraits to search both teams. Press Return to select the first match. Editing a live portrait switches to Manual with a copy of the current lineup. Switching mode with the tabs starts over.
3. Before queuing, choose **••• → Share game display** in Live and select the display you play on. If capture is unconfigured, **Share display** or Control + Option + S also opens the picker. A display works even when fullscreen League is missing from the window list. Leave ARAMuse open across games.
4. Return to League. Live checks for cards automatically when the game is foreground, even with the panel hidden. Use Control + Option + F to show or hide it. Use the header menu to pause automatic scanning. Control + Option + S still scans once. Import accepts a screenshot. Manual and Demo do not scan automatically.
5. Play normally. Two matching reads confirm a row. Changed titles mark spent rerolls. A click inside a recognized card followed by two missing rows within three seconds records an inferred pick. Check the picked count and hover it for history. Fast clicks, dropped frames, focus changes and hidden cards can lead to missed or mistaken inferences. Use the card menu to record an unconfirmed pick or flag a golden reroll. The next entirely different row starts a new round. Use **Edit picks** to correct the history without resetting the session.
6. Each card previews up to three build targets if you pick it. The gold amount is the remaining cost of the first target after component credit. Hover for item names. **Next Buy** uses only recorded picks and shows a component or finished item, the price, and any gold still needed. In Demo, use a card’s **••• → Record pick & clear cards** to see the plan change.
7. **••• → Reset session** clears match state and keeps your display selection. In Live, a confirmed clock reset or two failed polls with the League game process absent also clear a previously connected game. Quit to stop background team refresh and release shortcuts.

## During a fight

The Game Plan folds eight seconds after a live roster loads. Recording a pick with no remaining offers folds both sections. New offers or a manual scan open Augments again. Click **Game Plan** or **Augments** to toggle either section. Scanning continues while folded. Open **•••** and click an option directly under **Background opacity**. Choose from 40%, 55%, 70%, 85% (default), or **Off** (fully opaque). Only the background changes.

<img src="docs/picked.png" width="420" alt="After a pick, ARAMuse shows the next purchase, build, inventory and recorded picks.">

The gold balance comes from the last live poll, rounded down. The ≈ symbol marks a calculated purchase price. Riot’s player items endpoint lists owned items. It does not quote the current checkout cost of a new purchase. Augment scores consider allied frontline, enemy dives, poke and durability. Item rules also account for a missing allied frontline on a full roster when suggesting protection for marksmen and mages.

## Data and limits

- Live refreshes your gold, inventory and enemy equipment with the team data. Manual mode freezes any copied equipment. The bag shows occupied slots together, counting a stack once and ignoring trinkets. Unknown items take space but give no recipe credit.
- Shopping uses local rules for champion roles, selected augment interactions, enemy defenses, damage and healing. Some cards share a fallback path. The estimates use [Data Dragon 16.24.1 map 12 items](https://ddragon.leagueoflegends.com/cdn/16.24.1/data/en_US/item.json) and can miss mode-specific prices, restrictions, transformations and discounts. Affordable refers to gold only. Check shop access and prices in League. ARAMuse never buys or sells.

- **Live** uses [Riot’s Live Client Data API](https://developer.riotgames.com/docs/lol#game-client-api) at `https://127.0.0.1:2999/liveclientdata/allgamedata`. The app pins [Riot’s local CA](https://static.developer.riotgames.com/docs/lol/riotgames.pem) for this connection, refuses redirects and keeps team data in memory. No keys, login or external model server are needed. Use this mode only for Mayhem. Custom KIWI games may have empty team slots, including solo practice. Other five-versus-five modes may also return valid rosters.
- Display sharing grants access to the chosen display. ARAMuse requests its central 58% by height while League is foreground and matches the full display bounds. Other overlays in that band may be visible. The display path discards a frame if focus changes during capture. The separate window path targets League windows. Vision processes text locally. The app does not store frames or clicks or transmit screen data. While a card row is visible, left clicks are compared to the detected card regions. Quit to stop capture.
- The bundled snapshot contains 173 champions and 259 named augments. [Data Dragon 16.24.1](https://ddragon.leagueoflegends.com/cdn/16.24.1/data/en_US/champion.json) supplies roles, range and portraits. [OP.GG Mayhem](https://op.gg/lol/modes/aram-mayhem) supplies tiers and featured champion pairings. Unnamed entries were omitted. Patches may change names, pool eligibility and balance. The [patch updater](docs/GUIDES.md) checks Riot and stages new snapshots separately from the running app.
- **Card Why?** explains the fit score. Overall tier sets the base. OP.GG champion tier and popularity, role fit, featured pairings, teams, gear, and recorded picks adjust it. Champion evidence is available for 23,936 pairings in the patch 16.24 [Mayhem augment snapshot](https://op.gg/lol/modes/aram-mayhem/trundle/augments). Popularity is the source's raw score. Missing entries fall back to the other signals. See [Coach.swift](Sources/MayhemCore/Coach.swift) for the weights and supported synergies.
- Reroll percentages model weighted draws among unseen entries of the target rarity. Golden rolls advance one rarity. The inline percentage estimates a strict improvement to that slot. Why? also shows the chance to beat your best offer and the expected gain in fit points. Hold the best card. The suggested slot maximizes the average improvement over that card across possible replacements. Zero expected gain means hold.
- **Build · Why?** shows up to six upcoming purchases subject to slots, owned parts and compatibility. Three stay visible inline. Inventory updates recompute the order. No items are sold automatically.
- This version estimates cooldowns but cannot see hidden economy or forecast a match outcome. No LLM is used. It offers alternatives and leaves game actions to you. Review [Riot’s game integrity guidance](https://developer.riotgames.com/docs/lol#game-integrity) before use. This personal project is unaffiliated with Riot Games and OP.GG. League of Legends and champion imagery belong to Riot Games.

## Build and verify on macOS

Use the Apple command-line tools with Swift Testing (Swift 6 or newer). The app has no third-party package dependencies. The build produces an ad-hoc signed local bundle in the ignored dist directory.

```sh
swift test
./scripts/build.sh
open dist/ARAMuse.app
```

For the optional additional OCR integration test, use the [League wiki selection screen](https://wiki.leagueoflegends.com/en-us/ARAM%3A_Mayhem). The example is downloaded only for testing.

```sh
sample="$(mktemp)"
curl -fsSL https://wiki.leagueoflegends.com/en-us/images/ARAM_Mayhem_augment_selection_screen.png -o "$sample"
MAYHEM_SAMPLE="$sample" swift test
dist/ARAMuse.app/Contents/MacOS/ARAMuse --preview /tmp/aramuse-demo.png
```

The [spec](docs/SPEC.md) describes acceptance criteria. Tests cover team ordering, disconnects, roster coverage, OCR, choice ranking, history and reroll state. For live acceptance, check the ten portraits against a match, scan a visible round, rescan one changed slot, toggle the panel while League retains focus, then confirm the roster clears after the game. Live game capture and the client TLS handshake require a running game. A screenshot import tests recognition independently.

## Refresh the offline catalog

Run from the repo root with Node.js, curl and Swift installed. These are maintainer commands. The installed app works without Node.js.

```sh
node scripts/update.mjs                  # Compare bundled and Riot versions
node scripts/update.mjs --refresh        # Stage and test, leaving the bundle alone
node scripts/update.mjs --refresh --apply  # Revalidate, back up and replace source resources
./scripts/build.sh
```

See [source coverage and update instructions](docs/GUIDES.md) for rejection reports, optional scheduling, grade imports and attribution. Restart ARAMuse between matches after rebuilding.

## One display selection across games

**Display · Standby** means ARAMuse remembers the display in memory with the capture stream stopped. Bring fullscreen League to the front on that display. **Display active** appears after the first successful frame. If it stays in standby, check Live mode, automatic scanning, and whether League fills the selected display. Try Borderless at full display resolution.

Switching away stops the stream. When a match ends, ARAMuse clears the roster, picks and frame counters, keeping the display choice. The next foreground game on that display starts a fresh stream automatically. No manual scan is needed. A specific League window belongs to one match and may need to be selected again.

- **Pause automatic scanning** keeps the selection for later. You can still request a scan.
- **Stop sharing** clears the selection and stops capture until you choose a source again during this launch. It leaves macOS privacy settings unchanged.
- **Share game display** changes displays. After quitting, restarting, or a rejected grant, select the display again to use this mode. ARAMuse never saves the picker selection to disk.

## Capture checks

The panel counts frames analyzed by Vision and successful three- or four-card reads. These counts persist when you switch away from League, so you can check them on the desktop. A rising frame count with zero reads means the app has images but has not matched a complete row. A stopped or zero frame count is a separate capture issue. Keep the game in front and on the selected display. Automatic scans stop when focus leaves League.

The picker path uses a ScreenCaptureKit stream tied to the selected source. Share display can work independently of the system-wide Screen Recording switch. If a capture error occurs, note the numeric code. ARAMuse stops the failed stream instead of automatically reopening the picker.

The default personal build uses ad-hoc signing. Its designated code requirement changes when the binary changes, so an enabled Settings entry may correspond to an older build. If a persistent code-signing identity is available, set ARAMUSE_SIGN_IDENTITY to its name or fingerprint when running scripts/build.sh. This uses the existing signing identity and does not change macOS privacy settings.

## Switching away during a game

Live mode watches automatically. **Scan on return** queues a scan until League is foreground, then tries up to eight actual frames. The desktop does not consume attempts. During recognition gaps the previous confirmed cards remain available with a last-confirmed label. A recorded pick or Next round still clears the row. Keep the game borderless at desktop resolution if exclusive fullscreen prevents other windows from appearing. The panel checks League’s layer twice a second and after Space changes. Control + Option + F still deliberately hides it.

## Item evidence

Click **Why?** under a preview or Next Buy for each target’s reasoning, pick rate, win rate and games. The inline values follow the first finished target, even when the next purchase is a component. The offline snapshot covers 173 champions from the English [OP.GG Mayhem item tables](https://op.gg/lol/modes/aram-mayhem/trundle/items), patch 16.24. Boots and regular items use their own source tables. Rates describe observed games, including completion bias. They are neither conditioned on a given augment nor forecasts of your next game.

Ranking starts with role and champion rules and includes commonly observed items (10+ games and at least 10% pick rate for eligible additional candidates). It adjusts for augment interactions, team threats and inventory. The statistical score adds up to 20 points for popularity and ±10 for win rate relative to 50%, weighted by games divided by games plus 40. These weights are heuristics. Missing entries contribute zero. Explicit compatibility and inventory checks take precedence.

The updater imports individual items and boots separately. Optional online core builds display their own set-level figures in Adaptive.

## Champion rankings and learned offers

On patch 16.24, [METAsrc](https://www.metasrc.com/lol/mayhem/champions/soraka/build) adds published top grades for 173 champions and [Mobalytics](https://mobalytics.gg/lol/champions/soraka/mayhem-builds) for 167. Fiora, Nunu, Rengar, Rumble, Zac and Zyra use the available sources. These top lists are partial. S+, S and A add 5, 4 and 2 fit points per source. The card’s **Why?** lists the contributing grades. An absent grade contributes zero. Refresh with `node scripts/rankings.mjs FILE.jsonl` using the format in that script and only matching patch data.

Riot's exact draw weights are unknown. The starting model uses presence in OP.GG's champion list as a weak eligibility signal, independent of tier and popularity. Listed cards and locally seen cards get relative weight 1, missing ones 0.8. Three unobserved mana augments on known manaless champions get 0.1. These assumptions avoid excluding a card based solely on missing data. The model distributes 50 initial observations over the remaining pool, then adds local evidence for this champion and rarity. Rerolls count fully, opening offers count 40%, and other rounds get a further 75% discount. Tier grades affect scores only.

Confidence describes evidence volume, not prediction accuracy. Low means fewer than 30 recorded replacement cards for that champion, rarity and round. Medium starts at 30 and High at 200. Round is inferred from recorded picks. Missed scans, missed picks and OCR errors can affect learning.

Live mode saves one observation per distinct confirmed title per match, including rejected cards. The patch-specific file in `~/Library/Application Support/ARAMuse/` contains champion IDs, augment titles, rarity, round, replacement flags and the latest estimated match start for deduplication. It contains no player names or screenshots. Manual entries, imports and Demo do not train it. Quit ARAMuse and remove the relevant offers file to clear history.

## Build strategies

Click **Adaptive** above the cards, or next to Augments when folded. Select a risk setting and optionally pin a build. Consistent mostly rewards completed combinations. Adaptive follows your recorded picks and visible opportunities. High Roll gives missing pieces and longer combos more weight. A pin locks the strategy being evaluated for that champion. Switches of champion, mode or match clear it. Unpin to resume detection. The app starts in Adaptive.

- **Build paths** shows 347 paths for 173 champions across ten build types. Pin one to prioritize its shopping list and warnings, independently of a card strategy. For example, switch Aatrox between Drain and Tanky and open **Why?** on Glass Cannon. The penalty follows the path. Adaptive compares up to three card strategies and shows alternatives in the same popover.
- **Live** automatically checks online once when it detects your champion. Disable this under **Adaptive → Check online at the start of each live game**. **Check online** remains available for manual refreshes in any mode. Only the champion ID is sent as game data to [ARAMMayhem’s read-only service](https://arammayhem.com/use-with-ai/). The planner can use validated combos for this session. Core win and pick rates describe a whole item set. No key, bridge, LLM or connection is needed for offline play.
- **Watch** means a build is available but the shopping plan stays flexible. **Pursue** favors the build. **Ready** means one card from every required group is recorded. **Pivot** indicates a conflict, too few remaining slots or no successful simulations. A pivot removes the strategy bonus. None of these states establishes an infinite loop. Mana, cooldowns, stacks and access to targets still matter.
- For a quick trial, choose Manual, set Miss Fortune first, pin Make It Rain, then enter Vulnerability and Magic Missile in successive rounds. Record each through its card menu. The E path favors Blackfire Torch. Taking Back To Basics disables R.
- The 23 curated templates include local adaptations of [ARAM Pick combos](https://arampick.com/en/guides/augment-combos/), [Miss Fortune E poke](https://talk.op.gg/s/lol/champion-builds/7243510), [Marksmage](https://arammayhem.com/augments/marksmage/), [Bread And Butter](https://arammayhem.com/augments/bread-and-butter/), [Locke](https://arammayhem.com/build/locke/) and the supplied Ashe and Karthus examples. They cover 173 champions. The 26.24 snapshot adds 155 validated multi-card community templates across 91 champions and 260 single-card signals. The previous 26.23 trial rows are retired. [Data: arammayhem.com](https://arammayhem.com/) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), filtered and mapped to local IDs.
- Simulation uses four ordinary selections. It evaluates all three or four visible offers, holds one useful card, tries remaining eligible rerolls, then takes one card. It excludes seen cards, respects spent and marked golden rolls, and samples three future offers per round with one reroll per slot. The future rarity mix uses local opening counts for each round with 12 starting observations per rarity. Champion weights follow the reroll model. The simulator runs 800 reproducible trials pursuing the selected strategy. Ideal means the first choice in each group and all optional cards. Results are approximate, including 0 observed. Special extra choices, transmutations, future golden rolls, unobserved game restrictions and fight execution are outside the model.
- **History** stores live attempts, risk, observed offers, picks, inventory changes, viability time, pivots, last KDA and available end results in a patch-specific builds file under ~/Library/Application Support/ARAMuse. No summoner IDs or images are included. If League closes before GameEnd arrives, leave Unknown or choose Win or Loss. Only labeled games contribute to a bounded adjustment per champion and strategy. The planner separately weighs completed and incomplete results according to simulated completion odds. Pair estimates additionally compare both cards against each card alone and neither. See [learning safeguards](docs/GUIDES.md). Several attempts may share one match outcome. This is a preference adjustment, not causal evidence. Demo and Manual are excluded.

### Editing builds

Use **Show JSON in Finder** to reveal ~/Library/Application Support/ARAMuse/strategies.json. Edit the local copy, save, then click **Reload catalog**. The app copies the [bundled starter file](Sources/MayhemCore/Resources/strategies.json) only when absent. Invalid changes leave the last valid catalog active.

Each entry needs a unique stable id, name, champion names, groups of interchangeable cards, extras, avoid, items, fallback and source. The optional loop field describes repeated actions. Use exact catalog names and numeric item IDs. Empty items keep the normal planner. A lab- prefix marks experimental entries. The first card per group and all extras must fit four slots. Avoid renaming IDs when tuning builds because history uses them.

## Timing and shopping

Open the timer above the scrollable area. It stays available when Game Plan and Augments fold. It uses the latest four-second poll, so check the wave, bounty, shop and scoreboard yourself. Reconnection pauses timing advice. A reset window is an opportunity to shop on a natural reset, never a command to die. The app does not control League.

- **Power spikes.** Steel Your Heart prioritizes Heartsteel even over the strategy path. The timer credits recipe parts once, respects available slots and shows the remaining cost. After purchase, verify Heartsteel quest stacks in League. Other alerts use the strategy item or next build target.
- **Cooldowns.** The calculator reads learned ranks and general AH. It applies the corresponding Bread augment, Ultimate Recursion, listed flat ultimate haste on items and the Purist - Caster modifier. The model uses base seconds × 100 / (100 + applicable haste), then subtracts only an explicitly configured refund. Zero or missing base cooldowns are omitted. This is a static estimate, not a live cooldown countdown. Charges, transformations, random Archmage refunds, cast locks, resources and patch-specific overrides can invalidate a loop. Set a general haste goal for the current session or use the strategy target.
- **Anvils.** Log the best AH offered for each purchased stat anvil, including No AH for a miss, whether you picked haste or not. Undo removes the latest entry. Local samples are stored in ARAMuse preferences. After ten samples, the calculator convolves their observed distribution for independent rolls and looks for a 75% chance of closing the gap within budget. It will suggest trying rolls at 50% or better when they don't displace a ready haste item. This is a heuristic with small-sample uncertainty. A qualifying affordable build item, part or Glowing Mote takes precedence. General item haste calculations subtract consumed components. Stop rolling as soon as the target is reached.
- **Reset risk.** An automatically detected Shrink Engine pick starts the estimate at zero. Enter the count after a death or a missed pick, or to correct the estimate. Confirmed takedown changes update that baseline until another death or missing score. Estimated loss rounds up 65% of stacks at 8 haste each. The planner holds when risk is unknown, you have stacks at risk, are above 35% health, enemies return within ten seconds or your remaining team would be outnumbered. It cannot see waves, shutdowns, exact shop access or incoming damage.

### Editable timing conditions

Use Adaptive → Show JSON in Finder. Add an optional timing object to a strategy and click Reload catalog. For example, these are planning assumptions for Miss Fortune, not guaranteed game breakpoints.

```json
{
  "timing": {
    "spell": "E", "targetSeconds": 5,
    "item": 2503, "warnGold": 250,
    "minLevel": 6, "startSeconds": 120, "endSeconds": 1500,
    "anvilLevel": 9, "anvilCost": 750, "reserve": 300,
    "maxRolls": 4, "minAllies": 2
  }
}
```

The rule is active for pinned or started strategies outside Pivot. Spell can be Q, W, E or R. Optional baseSeconds overrides the rank table and refundSeconds models a fixed refund per cycle. Use targetHaste for a general AH target. When combined, both goals apply. Item is a Data Dragon ID. Times are game seconds. Reserve is gold protected from anvil purchases. maxRolls is capped at 12. minAllies is the required surviving ally count after leaving. stackGoal sets a minimum Shrink Engine count for a reset. Steel Your Heart takes priority over purchase windows. Unspecified fields use the defaults in Timing.swift. The editable file is separate from the bundled starter file.

To refresh the offline table run `node scripts/cooldowns.mjs CHAMPION_DIRECTORY ITEM_JSON` with individual English Data Dragon champion files named by ID and the same version as the catalog.
