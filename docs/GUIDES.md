# Decision data and maintenance

The offline snapshot targets Data Dragon 16.24.1 and community patch 26.24. The [Riot version list](https://ddragon.leagueoflegends.com/api/versions.json) is the release signal. Version numbers are checked separately for each provider. These checks establish that names, IDs and versions agree. They cannot establish that every card is available to a particular champion, that every interaction works in game, or that a combo wins more often.

## Guide review

All six articles in the [ARAM Pick guide index](https://arampick.com/en/guides/) were reviewed. The importer consumes structured relationships on champion pages. The mechanics below are explicit Swift rules. A guide change still needs human review.

| Guide | What ARAMuse does | What to verify in game |
| --- | --- | --- |
| [Beginner guide](https://arampick.com/en/guides/beginners-guide/) | Reassesses the build after a pick, gives hints for selected empower cards and anticipates quest commitments. | A skill priority is only a suggestion. Check spell targeting and hit reliability. |
| [Augment combos](https://arampick.com/en/guides/augment-combos/) | Scores triggers such as attack frequency, repeated spell hits, critical strikes, CC and shielding. Flags conflicting conversions, health cuts and lost range. Double Tap considers owned on-hit items. | Actual proc behavior and cooldowns can vary. |
| [Build types](https://arampick.com/en/guides/build-types/) | Scores 347 paths across 10 types with 694 path-specific trap associations. Ranks current picks, purchases, team context and strategy items. | With no evidence, the first guide path breaks ties. Pin the intended path if it differs. |
| [Mayhem items](https://arampick.com/en/guides/mayhem-items/) | Plans Wooglet’s Witchcap, Void Immolation and Ultra Hydra parts and stops buying them after a merge. Also covers Heartsteel, takedowns for Urf’s Champion, build-specific items and anvil budgeting. | Quest completion, shopping phase, transformed IDs and anvil rolls may require a manual check. |
| [Reroll and tempo](https://arampick.com/en/guides/reroll-and-tempo/) | Rewards early stackers, considers core gear, raises late defensive value into dive and discounts slow final-round payoffs. Holds the best card and compares the expected gain of each available reroll. | The [Mayhem rules](https://wiki.leagueoflegends.com/en-us/ARAM%3A_Mayhem) give separate slot rerolls. The model assigns no carryover value. |
| [Role matchups](https://arampick.com/en/guides/role-matchups/) | Weighs frontline count, allied protection, dive, sustained damage, follow-up and anti-heal. | The roster describes available tools. The engine cannot predict who will peel or engage. |

[Drain and Tanky Aatrox](https://arampick.com/en/champions/aatrox/) illustrate why a trap belongs to a path. Drain flags Dual Wield and Archmage. Tanky flags Glass Cannon and Big Shot. A trap subtracts 12 fit points, increasing to 24 on a pinned or well-supported path. Most warnings identify the incompatible path. Selected cards have additional mechanical explanations. Stronger evidence can still outweigh a warning.

## Combos and evidence

[Data: arammayhem.com](https://arammayhem.com/) · [Downloadable data](https://arammayhem.com/data/) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). ARAMuse transforms the export by matching champion and augment identifiers, normalizing names, checking rarity where supplied, deduplicating and separating single-card evidence. The December 21, 2026 release yielded 155 two-to-four-card templates across 91 champions and 260 single-card signals. Of 645 records, 195 failed identity checks and 35 more exceeded the four ordinary picks. The 23 editable starter strategies remain separate. The old 26.23 lab entries are ignored when reading prior installations.

For example, the [Aurelion Sol listing](https://arammayhem.com/combo/aurelionsol-shrink-engine-946/) requires Shrink Engine, Phenomenal Evil, Infinite Recursion and Recursion. In Manual choose Aurelion Sol, open Adaptive and pin that combo. Recording three cards and offering the fourth makes completion possible immediately. Missing an irreplaceable card forces a pivot. Completion odds assume the player pursues the plan. They measure card acquisition only.

On the first accepted Live snapshot of each game ARAMuse automatically checks for champion evidence, even if you open the app mid-game. The default is on. Clear **Adaptive → Check online at the start of each live game** to opt out across launches. Repeated polls, rerolls and transient disconnects do not trigger another check. Manual and Demo only check when asked. Returning to Live starts a new detection session.

Automatic checks and **Adaptive → Check online** call [the public MCP endpoint](https://arammayhem.com/use-with-ai/) directly using two read-only tools from the [connection guide](https://github.com/arammayhem/arammayhem-mcp). No bridge or model process runs. Requests contain a champion ID, English locale, protocol fields and a combo limit. As with any HTTPS request the service can see network metadata. Screenshots, summoner names, teammates, opponents, offers, purchases and history stay local.

The app allows one check per minute. A new game during cooldown queues a check. Leaving the match cancels queued work and discards stale responses. If a lookup fails, use Check online to retry. Results are ephemeral and clear on champion, mode or match change. Only matching patches, dates at least as new as the bundle and recognized IDs are accepted. A partial response can still supply either compatible combos or core builds. Local strategies take precedence over remote IDs. Editorial tiers label community ideas. Set-level rates appear separately with the data date and any reported last change to the core rows. These rates do not feed individual item scores. The offline planner continues during slow or failed requests.

## Newly released content

The match lookup can add compatible combinations of known cards and show core sets of known purchasable items. It cannot add a new card to OCR, download a recipe or infer a mechanic. A catalog refresh and rebuild imports named OP.GG Mayhem augments and Data Dragon map 12 items. A recognized card gets general scoring even without a champion row. New interactions need rules or sufficient observations. Unknown item IDs occupy inventory space without granting recipe credit.

## Local learning

The planner shortlists up to three applicable strategies. It simulates 800 drafts for each, then accounts for completion chance, inventory, overlap, risk and conflicts. For each strategy, completed and partial attempts get separate scores of 8 × (wins − losses) / (labeled attempts + 12). The planner blends these by simulated completion probability. A single match may contribute to several attempts.

For previously unlisted pairs, ARAMuse compares labeled same-champion games with both picks, each alone and neither. Each group receives 12 prior observations at the smoothed champion baseline. The interaction is the both-card rate minus the two single-card rates plus the neither rate. At least five results in **each** group are required for any adjustment. One supported interaction per candidate contributes up to eight points in either direction. Sparse, missing or misread picks and build selection bias can skew these observational estimates. Unknown results, Manual and Demo cannot train the model.

## Patch workflow

From the repository root with Swift 6+, Node.js (tested on 26) and curl:

1. Run `node scripts/update.mjs` to compare the source catalog with Riot. Use `node scripts/update.mjs --refresh` to download and validate a candidate including champion kits, sprites, items, OP.GG Mayhem champion, item and augment tables, ARAM Pick paths and traps, and the ARAMMayhem release. Inputs are reused for six hours. Append `--fresh` to bypass that cache.
2. Review `.build/patches/<version>/inputs/report.json` and `stage/Sources/MayhemCore/Resources` under that version. Unknown combos are listed by reason. Review new guide slugs, changed mechanics, source dates and the diff. If a source is behind or validation fails, wait for matching data or repair the importer. Active resources stay intact.
3. Optional METAsrc and Mobalytics grades require a separately obtained current export. Put `grades.jsonl` in the version directory using [the import format](../scripts/rankings.mjs) alongside `grades-version.json` containing e.g. `{"version":"16.24.1"}`. Without this input, a same-version refresh keeps existing grades. A new version starts with no extra grades.
4. Run `node scripts/update.mjs --refresh --apply` to stage again, test and replace the source resources. The previous directory is kept as `previous-<timestamp>` under the version directory. This backup is inside the disposable build cache. Use Git for long-term rollback. Run `git diff --stat`, `swift test` and `./scripts/build.sh`. Quit and reopen the app between games. Ad-hoc builds can require renewed Screen Recording permission.
5. For an optional live service test use `ARAMUSE_NETWORK_TEST=1 swift test --filter communityLiveSmoke`. It queries Aurelion Sol. Normal tests run offline.

**Optional scheduling.** Use a daily job with the repository as the working directory and `node scripts/update.mjs --auto`. For example, a user crontab entry on an Apple silicon Mac with Homebrew Node could be

```cron
20 10 * * * cd "$HOME/Documents/GitHub/aram-helper" && /opt/homebrew/bin/node scripts/update.mjs --auto >> "$HOME/Library/Logs/ARAMuse-update.log" 2>&1
```

The job checks Riot on each run. It stages the first time it sees a version and again after seven days without validation. It never applies resources, rebuilds the app or edits personal files. Scheduling is opt-in. Ensure the scheduler has access to the working directory. Close other updates before running manually.
