# Frostline

Personal ARAM Mayhem companion for macOS 14+. The native Swift app runs locally. Its floating panel shows both teams, a fight plan, a fallback plan and three augment comparisons with item previews and a shopping plan. Use **Demo** to simulate rerolls without League or permissions.

<img src="docs/demo.png" width="420" alt="The demo ranks Critical Rhythm for Jinx and compares a reroll of Tank Engine.">

## Use in a match

1. Open `dist/Frostline.app` before you queue. The mountain icon in the menu bar shows or hides the panel and lets you quit. Drag the header to move the panel. The diagonal arrows toggle compact view. On first launch Apple Vision can take tens of seconds to prepare. It uses synthetic text at startup.
2. Use English game text and preferably borderless windowed mode. **Live** checks Riot’s local game endpoint every four seconds. Check that your portrait comes first in the top row. If the client is unavailable, select **Manual** and click the portraits to search both teams. Press Return to select the first match. Editing a live portrait switches to Manual with a copy of the current lineup. Switching mode with the tabs starts over.
3. On a Mac, fullscreen League may be absent from the window list. Use Command + Tab to reach the desktop if the overlay is hidden. Click **Share display** or press Control + Option + S while capture is unconfigured. Select the display running League in the macOS picker, approve sharing, then return to the game. Look for **Display active** after a successful frame. If the panel stays hidden, try Borderless at the full display resolution. Use the header menu to change sources or choose a specific League window on macOS 15.2+. Grants may end on restart. The mountain menu includes **Restart Frostline**.
4. Return to League. Live checks for cards automatically when the game is foreground, even with the panel hidden. Use Control + Option + F to show or hide it. Use the header menu to pause automatic scanning. Control + Option + S still scans once. Import accepts a screenshot. Manual and Demo do not scan automatically.
5. Play normally. Two matching reads confirm a row. Changed titles mark spent rerolls. A click inside a recognized card followed by two missing rows within three seconds records an inferred pick. Check the picked count and hover it for history. Fast clicks, dropped frames, focus changes and hidden cards can lead to missed or mistaken inferences. Use the card menu to record an unconfirmed pick or flag a golden reroll. The next entirely different trio starts a new round. Use **Edit picks** to correct the history without resetting the session.
6. Each card previews up to three build targets if you pick it. The gold amount is the remaining cost of the first target after component credit. Hover for item names. **Next Buy** uses only recorded picks and shows a component or finished item, the price, and any gold still needed. In Demo, use a card’s **••• → Record pick & clear cards** to see the plan change.
7. The header **•••** resets the session. In Live, a match clock reset, roster change or two consecutive failed refreshes also clear a previously connected game. Quit to stop background team refresh and release shortcuts.

## During a fight

The team plan folds eight seconds after a live roster loads. Recording a pick with no remaining offers folds both sections. New offers or a manual scan open Augments again. Click **Team** or **Augments** to toggle either section. Scanning continues while folded. Open **•••** and click a percentage directly under **Background opacity**. Choose from 55%, 70%, 85% (default), or 100%. Only the background changes.

<img src="docs/picked.png" width="420" alt="After a pick, Frostline shows the next purchase, build, inventory and recorded picks.">

The gold balance comes from the last live poll, rounded down. The ≈ symbol marks a calculated purchase price. Riot’s player items endpoint lists owned items. It does not quote the current checkout cost of a new purchase. Augment scores consider allied frontline, enemy dives, poke and durability. Item rules also account for a missing allied frontline on a full roster when suggesting protection for marksmen and mages.

## Data and limits

- Live refreshes your gold, inventory and enemy equipment with the team data. Manual mode freezes any copied equipment. The bag shows occupied slots together, counting a stack once and ignoring trinkets. Unknown items take space but give no recipe credit.
- Shopping uses local rules for champion roles, selected augment interactions, enemy defenses, damage and healing. Some cards share a fallback path. The estimates use [Data Dragon 16.24.1 map 12 items](https://ddragon.leagueoflegends.com/cdn/16.24.1/data/en_US/item.json) and can miss mode-specific prices, restrictions, transformations and discounts. Affordable refers to gold only. Check shop access and prices in League. Frostline never buys or sells.

- **Live** uses [Riot’s Live Client Data API](https://developer.riotgames.com/docs/lol#game-client-api) at `https://127.0.0.1:2999/liveclientdata/allgamedata`. The app pins [Riot’s local CA](https://static.developer.riotgames.com/docs/lol/riotgames.pem) for this connection, refuses redirects and keeps team data in memory. No keys, login or external model server are needed. Use this mode only for Mayhem. Custom KIWI games may have empty team slots, including solo practice. Other five-versus-five modes may also return valid rosters.
- Display sharing grants access to the chosen display. Frostline requests its central 58% by height while League is foreground and matches the full display bounds. Other overlays in that band may be visible. The display path discards a frame if focus changes during capture. The separate window path targets League windows. Vision processes text locally. The app does not store frames or clicks or transmit screen data. While a card row is visible, left clicks are compared to its three regions. Quit to stop capture.
- The bundled snapshot contains 173 champions and 259 named augments. [Data Dragon 16.24.1](https://ddragon.leagueoflegends.com/cdn/16.24.1/data/en_US/champion.json) supplies roles, range and portraits. [OP.GG Mayhem](https://op.gg/lol/modes/aram-mayhem) supplies tiers and featured champion pairings. Unnamed entries were omitted. Patches may change names, pool eligibility and balance. The offline catalog does not auto-update.
- **Card Why?** explains the fit score. Overall tier sets the base. OP.GG champion tier and popularity, role fit, featured pairings, teams, gear, and recorded picks adjust it. Champion evidence is available for 24,144 pairings in the patch 16.24 [Mayhem augment snapshot](https://op.gg/lol/modes/aram-mayhem/trundle/augments). Popularity is the source's raw score. Missing or zero-popularity entries fall back to general rules. See [Coach.swift](Sources/MayhemCore/Coach.swift) for the weights and supported synergies.
- Reroll percentages model equally likely draws among unseen entries of the target rarity. Golden rolls advance one rarity. The inline percentage counts cards that strictly improve that slot. Why? also shows the fraction beating the current best. Advice preserves the best offer and only suggests a roll above 55% improvement with at least one potential winner. Actual game eligibility and weights are unknown.
- **Build · Why?** shows up to six upcoming purchases subject to slots, owned parts and compatibility. Three stay visible inline. Inventory updates recompute the order. No items are sold automatically.
- To refresh champion scores save each English OP.GG /lol/modes/aram-mayhem/<lowercase champion ID>/augments page as <lowercase champion ID>.html, then run `node scripts/augment-stats.mjs DIRECTORY` before testing and rebuilding.
- This version does not estimate hidden economy, win odds or cooldowns. No LLM is used. It offers alternatives and leaves game actions to you. Review [Riot’s game integrity guidance](https://developer.riotgames.com/docs/lol#game-integrity) before use. This personal project is unaffiliated with Riot Games and OP.GG. League of Legends and champion imagery belong to Riot Games.

## Build and verify

Use the Apple command-line tools with Swift Testing (Swift 6 or newer). The app has no third-party package dependencies. The build produces an ad-hoc signed local bundle in the ignored dist directory.

```sh
swift test
./scripts/build.sh
open dist/Frostline.app
```

For the optional additional OCR integration test, use the [League wiki selection screen](https://wiki.leagueoflegends.com/en-us/ARAM%3A_Mayhem). The example is downloaded only for testing.

```sh
sample="$(mktemp)"
curl -fsSL https://wiki.leagueoflegends.com/en-us/images/ARAM_Mayhem_augment_selection_screen.png -o "$sample"
MAYHEM_SAMPLE="$sample" swift test
dist/Frostline.app/Contents/MacOS/Frostline --preview /tmp/frostline-demo.png
```

The [spec](docs/SPEC.md) describes acceptance criteria. Tests cover team ordering, disconnects, roster coverage, OCR, choice ranking, history and reroll state. For live acceptance, check the ten portraits against a match, scan a visible round, rescan one changed slot, toggle the panel while League retains focus, then confirm the roster clears after the game. Live game capture and the client TLS handshake require a running game. A screenshot import tests recognition independently.

## Refresh the offline catalog

Node.js is only used by the maintainer import script. Verify the OP.GG page and Data Dragon cover the same patch. Inspect the diff and run tests after import. If either source changes format, update the importer before rebuilding.

```sh
work="$(mktemp -d)"
version=16.24.1
curl -fsSL "https://ddragon.leagueoflegends.com/cdn/$version/data/en_US/champion.json" -o "$work/may-champs.json"
curl -fsSL "https://ddragon.leagueoflegends.com/cdn/$version/img/sprite/champion[0-5].png" -o "$work/may-sprite#1.png"
curl -fsSL https://op.gg/lol/modes/aram-mayhem -o "$work/may-op.html"
node scripts/catalog.mjs "$work"
curl -fsSL "https://ddragon.leagueoflegends.com/cdn/$version/data/en_US/item.json" -o "$work/may-items.json"
curl -fsSL "https://ddragon.leagueoflegends.com/cdn/$version/img/sprite/item[0-8].png" -o "$work/may-item#1.png"
node scripts/items.mjs "$work"
git diff --stat
swift test
./scripts/build.sh
```

## Capture checks

The panel counts frames analyzed by Vision and successful three-card reads. These counts persist when you switch away from League, so you can check them on the desktop. A rising frame count with zero reads means the app has images but has not matched a complete row. A stopped or zero frame count is a separate capture issue. Keep the game in front and on the selected display. Automatic scans stop when focus leaves League.

The picker path uses a ScreenCaptureKit stream tied to the selected source. Share display can work independently of the system-wide Screen Recording switch. A fresh picker selection may be required after restarting. If a capture error occurs, note the numeric code. Frostline stops the failed stream instead of automatically reopening the picker.

The default personal build uses ad-hoc signing. Its designated code requirement changes when the binary changes, so an enabled Settings entry may correspond to an older build. If a persistent code-signing identity is available, set FROSTLINE_SIGN_IDENTITY to its name or fingerprint when running scripts/build.sh. This uses the existing signing identity and does not change macOS privacy settings.

## Switching away during a game

Live mode watches automatically. **Scan on return** queues a scan until League is foreground, then tries up to eight actual frames. The desktop does not consume attempts. During recognition gaps the previous confirmed cards remain available with a last-confirmed label. A recorded pick or Next round still clears the row. Keep the game borderless at desktop resolution if exclusive fullscreen prevents other windows from appearing. The panel checks League’s layer twice a second and after Space changes. Control + Option + F still deliberately hides it.

## Item evidence

Click **Why?** under a preview or Next Buy for each target’s reasoning, pick rate, win rate and games. The inline values follow the first finished target, even when the next purchase is a component. The offline snapshot covers 173 champions from the English [OP.GG Mayhem item tables](https://op.gg/lol/modes/aram-mayhem/trundle/items), patch 16.24. Boots and regular items use their own source tables. Rates describe observed games, including completion bias. They are neither conditioned on a given augment nor forecasts of your next game.

Ranking starts with role and champion rules and includes commonly observed items (10+ games and at least 10% pick rate for eligible additional candidates). It adjusts for augment interactions, team threats and inventory. The statistical score adds up to 20 points for popularity and ±10 for win rate relative to 50%, weighted by games divided by games plus 40. These weights are heuristics. Missing entries contribute zero. Explicit compatibility and inventory checks take precedence.

To refresh, save each English OP.GG page from /lol/modes/aram-mayhem/<lowercase champion ID>/items as <lowercase champion ID>.items in one directory. Run `node scripts/mayhem-stats.mjs DIRECTORY` after refreshing the catalog. Inspect coverage and update snapshot-specific checks when the patch changes. The importer ignores starter bundles and build combinations. Run Swift tests and rebuild. The app never fetches public stats during a match.
