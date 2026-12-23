# ARAMuse · personal ARAM Mayhem companion

## Goal

During an English-language Mayhem match on macOS 14+, compare three or four visible offers in a glance, with a plan for the two lineups. All recommendations are advisory. Keep everything local, work without model servers or cloud accounts and don't intercept game input.

## Acceptance criteria

- **C1 · Coverage.** Ship a versioned offline Data Dragon roster and OP.GG Mayhem snapshot with source links, rarity, overall tier and featured pairings. Keep tier distinct from probability. Unlisted champions and offers must never silently map to other entries.
- **C2 · Teams.** Read Riot's read-only Live Client Data API on loopback. Resolve the active player by Riot ID or unambiguous legacy name, then order allies with self first regardless of side. Reject partial, ambiguous and invalid snapshots. Support editing both teams and the player without League. Clear stale live advice on disconnect. No player identifiers on disk.
- **C3 · Sight.** On demand, read only the League game window with ScreenCaptureKit. Use local Vision OCR and match three or four distinct horizontally aligned titles in screen order. Tolerate minor errors in long names, reject low-confidence, ambiguous and partial rows. Never silently fill missing slots. Allow manual correction and imported screenshots. Never save or transmit captures. Automatic scanning runs only in Live while League is foreground.
- **C4 · Advice.** Evaluate champion fit, featured pairings, global tier, allies, threats and previously chosen augments. Explain the strongest option and alternatives with readable evidence. Compare each rerollable slot against the same-rarity pool, excluding seen options. Show a sensible backup, respect spent rolls and allow passing. No invented win odds or hidden enemy information. Provide matchup tactics and alternative for different compositions.
- **C5 · Session.** Expose an always-on-top panel and global show/hide and scan shortcuts without taking focus on capture. Retain slot identity through rerolls, record chosen augments locally for subsequent rounds, and reset between games. Offer a labeled, isolated demo. Permission denial or missing client must leave manual mode usable.
- **C6 · Delivery.** Build a locally signed app without Xcode project setup. Run deterministic engine, fixture, real Vision and packaged-app smoke checks. Document manual verification steps for live components.

## Scope and tradeoffs

Use native Swift, SwiftUI/AppKit, ScreenCaptureKit and Vision. A deterministic strategy engine gives immediate comparisons with no LLM dependency. Estimated game odds, gold graphs, automated decisions, input injection, opponent tracking and unreviewed patch installation are out of scope for this build. The game client supplies teams because the scoreboard usually shows portraits, not champion names. The game window must be visible for a scan. No Riot endorsement or policy approval assumed.

## References

- https://developer.riotgames.com/docs/lol (Live Client Data, Data Dragon and game integrity)
- https://op.gg/lol/modes/aram-mayhem (Mayhem tiers and example champion pairings)
- https://wiki.leagueoflegends.com/en-us/ARAM%3A_Mayhem (per-slot rerolls, exclusions and golden rolls)

## Hands-free Live mode

While the game is foreground and macOS has granted capture, read the League window automatically. Confirm repeated rows before marking changed slots spent. Infer a pick only from a click inside a visible card followed by sustained disappearance. Never guess from disappearance alone. Discard click candidates on a changed row, timeout or loss of focus. Reopening the app must restore its panel. Expose restart, capture recovery and pause controls.

## Fullscreen Mac and custom match acceptance

Offer a display grant for games absent from the window picker. Capture the central band of a selected display only while the League game is foreground and occupies that display. Ignore utility windows. Do not retain pixels or expose unrelated displays. Show active scan status even without detected cards. Support undersized KIWI practice teams with blank slots and no invented opponents.

## Capture authorization recovery

A picker grant must use its original SCContentFilter with SCStream. No separate screenshot requests using a picker grant. Discard old frames when sharing changes, focus leaves League or scanning pauses. Do not retry a denied grant in a loop. Display the actual error code, number of processed frames and count of detected rows separately from game API status.

## Focus and overlay regression

Recheck the game window level after fullscreen transitions and keep visible panels above it without raising a panel hidden by the user. Queue desktop scan requests until a valid game surface returns. Keep prior confirmed advice labeled during OCR gaps. Recover the same row immediately after focus changes. Expose the automatic scan state and stop suggesting that an active watcher needs a manual scan.

## Partial reroll visibility

After a confirmed row, two repeated, aligned known titles with one unchanged anchor may update one changed slot even while a dialog hides the third title. Preserve and label the obscured title as unverified. Partial rows cannot initialize a round, count as complete reads, or confirm picks.

## Item shopping and offer previews

- Build one active shopping plan from the player, confirmed or recorded picks, six inventory slots, current gold, enemy champions and observed enemy equipment. Refresh with the existing four-second API poll. A missing gold value must remain unknown.
- Preview each offer independently by adding only that title to recorded picks. Show the resulting build direction and item path before choosing. An unpicked card never changes the active buy. A changed or recorded pick must immediately recompute the active plan.
- Use versioned map 12 recipes and prices, credit each owned component once, skip completed or mutually exclusive purchases and respect six slots, including upgrades at full inventory. Show an affordable recipe step or how much to save. Use a fallback role build when no special augment interaction is known.
- Show the current target, cost, build path, inventory and explanation in the expanded panel. Keep Next Buy visible in compact view. Show previews when Augments is expanded. Constrain the panel to available screen height. Never buy or sell in League.

## In-game overlay

- Give a new live roster eight seconds to read before folding the team and strategy section. Respect manual reopening through subsequent polls. A recorded pick with no offers folds both sections. Reopen offers on a new row or manual scan, without disturbing the team section. Reset on mode or match changes.
- Resize the actual window to match visible content. Leave both disclosure controls, purchase guidance and pick corrections accessible. Keep capture failures visible. Persist background opacity separately from text and icons.
- Distinguish live gold from recipe costs. Without a frontline on a known five-player lineup, prefer a defensive option for fragile carries. Do not infer missing protection from an incomplete roster.

## Stable settings menu

All five opacity options (40%, 55%, 70%, 85%, Off for fully opaque) must be directly selectable in the main menu with the current value marked. Live scan, gold and roster updates must not rebuild the menu.

## Hybrid item recommendations
- Use patch-matched OP.GG ARAM Mayhem individual item and boot tables only. Preserve published pick rate, win rate and games for each champion and item. Never assign a combination or completed item rate to a component.
- Blend observed popularity and sample-adjusted win evidence with champion compatibility, owned components, offers, recorded picks and matchup counters. Reject Shieldbow on Trundle even under defensive augments. Missing data keeps contextual recommendations available without invented percentages.
- Show the target's evidence inline and make the reasoning and sample available for every target in previews and Next Buy, including in the folded view.

## Augment evidence and rolling builds
- Retain champion-specific OP.GG tiers and popularity when available. Never label a performance score as win rate. Explain score contributions from champion fit, equipment, enemies and previous augments.
- For each available roll report the share of unseen same-rarity catalog entries that strictly beat the slot and the best offer. Model a weighted draw, handle golden rarity and spent slots, and state limitations.
- Keep three upcoming items inline. Show up to six compatible future purchases in details. Purchases advance the plan and six finished slots end it.

## Source consensus and local offer learning
- Merge patch-matched METAsrc and Mobalytics grades into champion fit with capped positive bonuses for published top lists. Report contributing grades. Missing rows are neutral.
- Record confirmed live cards once per match, including rejected offers, replacements and aligned partial changes. Persist only local game metadata and titles. Repeated frames, manual imports and Demo do not train the model.
- Use a conservative champion prior, adjusted by same-champion and rarity observations. Emphasize matching rounds and replacements. Keep missing cards possible, exclude seen titles, and show weighted slot and best-card odds with sample-based confidence and limits.

## Live match continuity
Keep the last valid roster, inventory, picks, capture selection and scan counters across failed reads while League is running. Mark stale data. Require two polls with League absent before ending a disconnected session. Ignore transient roster changes, ordering and a single clock rollback. Confirm a new match with a second advancing lower clock.

## Build strategies
- Adaptive is the default. High Roll can chase speculative offers. Allow one champion-specific pin, independent of risk mode. Never force purchases or clicks. Show conflicts, progress, mandatory groups, substitutes, item direction and fallback.
- Validate a local editable JSON catalog against the offline snapshot. Reject unknown cards, items, champions and ambiguous groups. Exclude the historical 26.23 lab trios without rewriting edited files.
- Estimate viable and ideal completion separately using bounded reproducible simulations over four choices. Account for seen cards, held offers, spent and golden rerolls, champion weights and local history. Never report a simulated completion fraction as win rate.
- Keep anonymous local attempts including picks, offered cards, equipment, progress, abandonment, optional final KDA and result. Only confirmed results affect future scoring, with small samples shrunk toward neutral. Manual and Demo cannot train. Allow correcting previous results when the API misses game end.

## Timing and economy
- Read optional level, ranks, haste, health, respawn and alive counts. Show a near/ready purchase or a timed window without clearing the session on missing stats. Suppress stale calls.
- Use rank-specific cooldowns and item/augment haste, model skill-specific haste once, allow interval and haste targets and scripted refunds. Unsupported spells must not become instant casts.
- Gate anvils by cost, level, reserve and shop opportunity. Compare net haste of the next item against the post-reset gap. Estimate success using observed best haste including zeros, never infer a guaranteed reward.
- Advise waiting when outnumbered, at risk of losing scaling or lacking information. Never treat death as mandatory. Allow optional validated timing objects in the user's existing JSON without overwriting edits.

## ARAMuse identity and Game Plan
Use ARAMuse for the app, product, menus and help. Share one original mark across the app icon, overlay and monochrome status item. Migrate the original preferences, panel position and support files once as described below.
Game Plan should identify a build direction, an augment to take or seek, and the next spike using current rank, timer or net purchase cost. Distinguish offers from recorded picks, honor a pinned build and show a fallback if the plan becomes impossible. Stale game data must not produce a live buy call.

## Header controls
The hide button must accept clicks anywhere within a 36 × 32 pt rectangle centered on the minus, including blank space above and below it. Keep dragging confined to the title. Show hover feedback and expose a Hide panel accessibility label.
All overlay buttons share a minimum 36 × 32 pt rectangular target with hover feedback. Preserve larger controls and native menu tracking. Keep adjacent controls separate in expanded and folded layouts.

## Session display selection
A display chosen before a game stays in memory across consecutive matches. Stop the stream on focus loss, pause and match end. Clear counters and game state on match end, retaining only the display selection, never a departed window. Resume Live auto-scan on the next foreground game without prompting. An explicit stop or rejected grant must require a new choice even with broader screen access. Do not persist picker grants on disk.

## Compact control and panel edge
The diagonal arrows collapse both Game Plan and Augments from any expanded or partial layout. When both are folded, the arrows reopen both. Manual changes cancel any queued roster fold. Keep the individual disclosures and new-offer reopening independent. Use a short, soft outer shadow centered on all four sides with transparent margins and no system shadow or perimeter stroke. Shadow strength must stay fixed across all background opacity settings without affecting interior opacity.

## ARAMuse migration and first launch
Before initializing the live app, copy and verify all legacy support files and import missing preferences into local.aramhelper.ARAMuse, mapping the window frame to ARAMusePanel. Keep the originals intact. Never replace conflicting files or rerun a completed migration. Stop startup on verification failure. Request missing Screen Recording access once before gameplay, never during a running match or preview. Keep the display picker available independently.

## Patch-backed decision support
1. Keep community data separate from editable strategies. Accept only matching patch pages with known champions, augments and items. Preserve source links and distinguish actual combinations from single-card evidence, alternatives and unverifiable sets. Quarantine stale lab entries.
2. Explain trigger, payoff and conflict rules including item-dependent effects. Provide empower and quest advice. Rank multiple champion build directions using both teams, owned gear and actual picks. Respect pins and display competing completion estimates.
3. Plan quest components in order, account for merged rewards, and avoid early scaling advice in the last round. Compare rerolls against the best retained card by weighted expected score gain. Respect per-slot availability and golden upgrades.
4. Learn from completed and partial attempts separately and compare previously untemplated pairs against same-champion single-card and baseline results. Use sample thresholds and shrinkage, keep unknown outcomes and demos out of outcome estimates.
5. Provide a reproducible Riot version check and staged META, guide and combo refresh with validation, failed-update protection, opt-in scheduling and no changes to user history.
6. Start one asynchronous champion lookup at the first accepted Live game snapshot. Respect a persistent opt-out, the one-minute cooldown and match boundaries. Manual and Demo require an explicit request. Send only the champion ID as game context. Accept compatible core or combo results independently. Validate patch, date, item IDs and card identities, retain attribution, and keep remote data in memory only.

## Windows
On Windows x64, start a native topmost overlay with a local Swift process sharing the Mac decision engine. Support Demo without League, manual corrections, authenticated loopback roster and inventory reads, foreground-only English OCR, confirmed rerolls, inferred picks and per-user learning. Keep frames in memory. Test the executable protocol with synthetic Live transitions and a Windows OCR fixture. Build and run the existing Mac app independently.

## Four-card selection
Detect centered rows of three or four unique titles. Keep all slots in display order for ranking, shopping previews, learning, reroll tracking and click inference. A missing outer title on a four-card screen must never shift the indices. Reset slot state on a layout change and return to three empty slots after a pick. Simulate all visible offers while keeping one selection per round.
