# Goblin Eye Enemy Radar

![Version](https://img.shields.io/badge/version-0.39.0-3fb950)
![WoW Forever](https://img.shields.io/badge/WoW%20Forever-1.60.1-c69b3a)
![License](https://img.shields.io/badge/license-MIT-blue)

Goblin Eye Enemy Radar is an enemy radar for **World of Warcraft: Forever**. It shows nearby enemies in one compact window, with their health, estimated range, level, class or creature type and current casts. Rows are numbered to match markers over the enemies' nameplates, and outside combat you can click a row to target that enemy.

![Goblin Eye Enemy Radar preview](GoblinEyeRadarPreview.png)

*Simulated encounter from an earlier layout.*

## Features

- **Stable combat rows.** Up to 20 same-size rows in one fixed-width column, sorted by estimated range outside combat. During a fight, enemies stay in their slots and a departed enemy leaves an empty spot.
- **Click to target.** Rows are secure targeting buttons. Same-named NPCs are grouped, and clicking a member row moves through the copies the game can identify.
- **Numbered nameplates.** Each row's number also appears over its enemy's nameplate. Hovering a row pulses the row and puts gold brackets, a ring and an arrow on the matching nameplate.
- **Armor colors.** Enemy players are colored by armor type: green for cloth, yellow-green for leather, orange for mail and red for plate. In battlegrounds and arenas, where WoW hides classes, the class comes from the scoreboard.
- **Range estimates.** Distance comes from your character's learned hostile spells and is shown as a band, such as `~20–30 yd`. A small arrow shows the gap closing or opening.
- **Enemy power.** A thin mana, energy or rage strip under each health bar.
- **Players and attackers stay listed.** A crowd of near mobs never hides an enemy player or anything targeting you: they take the farthest mobs' rows, and in a full fight the lowest mob row. The voice hears every enemy in view, row or not.
- **Your target stays listed.** The enemy you have selected is never pushed off a full list. If every row is held during a fight, its name, health and cast show above the title strip until a row opens.
- **On you.** Rows of enemies targeting you get a red **ON YOU** badge and edge; a strip above the title counts them. Outnumbered by two or more, the title shows the odds, such as `1v3`.
- **Healer watch.** Healers are found automatically from WoW's group role, the battleground scoreboard (spec, or healing well above damage) or a teammate's habit of targeting teammates. When two or more enemy players target one healer, their rows show **On healer** and the title strip shows the count. Other enemies on a teammate show `→` and the name.
- **Reinforcements.** When three or more new enemy players appear within a few seconds (one, mid-fight in the open world), the title strip shows `+3 incoming`.
- **Voice.** Opt-in, private and terse. Warnings cut in: `Ash on you`, `3 on you`. Cautions take turns, at most three per 30 seconds: `2 on healer`, `1 incoming`, `Ash back`, `Ash vanished`, `3 on Ash`. Calls speak only when things get worse.
- **Death recap.** After a death to enemy players, a small card: killing blow (when WoW reveals it), damage taken by player, who had you targeted and the fight length.
- **Casts aimed at you.** `→ YOU` on a cast bar when WoW reports that the spell is aimed at you, separate from the enemy having you selected.
- **Alerts.** A banner and sound when an enemy player comes into view, plus warnings when someone is targeting you, is behind you or vanishes nearby (possible stealth). Supported rare and treasure markers can also alert.
- **Grudge list.** Players who had you targeted or damaged you before you died, with how many times.
- **Options page.** Every setting lives in **Options → AddOns → Goblin Eye**.

## Install

1. Download `GoblinEyeEnemyRadar.zip` from the newest [release](../../releases).
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns`, which gives you an `AddOns/GoblinEyeTargetWatch` folder.
3. Restart WoW and enable **Goblin Eye Enemy Radar** on the AddOns screen.
4. Turn on **enemy nameplates**. The radar only sees enemies that have a nameplate.

## Commands

| Command | What it does |
| --- | --- |
| `/gewatch` | Show or hide the window |
| `/gewatch options` | Open the options page |
| `/gewatch targets` or `/gewatch all` | All enemies, with clickable rows |
| `/gewatch players` | Enemy players only |
| `/gewatch radar` | Display only (no clicking) |
| `/gewatch status` | Nameplate setting, plate counts, visible rows and nameplate height limits |
| `/gewatch distance` | Show WoW's current nameplate distance settings |
| `/gewatch spares <0-12>` | Extra targeting buttons for enemies that join mid-fight |
| `/gewatch alarm on\|off` | Turn all alerts on or off |
| `/gewatch speech on\|off` | Turn the private voice on or off |
| `/gewatch rares on\|off` | Turn rare and treasure alerts on or off |
| `/gewatch grudges` | List players linked to your deaths |
| `/gewatch grudges clear` | Clear the grudge list |
| `/gewatch reset` | Move the window back to its default position |

The full guide, covering colors, range readings, alerts and the voice, is in the [addon README](goblin-eye-staging/integrations/target-watch/README.md).

## Limits

WoW Forever restricts what addons can read about enemies:

- No exact distances or positions, so range is an estimate and there is no direction arrow.
- During combat, WoW locks the prepared targeting buttons. An enemy without a matching prepared button may have a track-only row. You can target it from its world nameplate.
- When several enemies share a name, a name-based action can select any of them. Clicking a member row cycles through the copies the game can identify.

## Repository layout

| Path | Contents |
| --- | --- |
| `goblin-eye-staging/integrations/target-watch/GoblinEyeTargetWatch/` | Addon source (the code that ships) |
| `goblin-eye-staging/integrations/target-watch/README.md` | Full user guide |
| `GoblinEyeEnemyRadar.zip` | Packaged build |
| `goblin-eye-target-watch.patch` | The addon as a patch against the upstream Goblin Eye repository |
| `tests/radar.lua` | Mock-client test suite |
| `tools/build.py` | Builds the ZIP and patch and runs the tests |
| `curseforge/` | Listing text and project icon |
| `PVPassist/` | Original starter addon |
| `plugin/` | Recursive Discovery prompting plugin (separate project) |

## Development

Run the tests with Neovim's bundled LuaJIT:

```sh
nvim --headless -u NONE -i NONE -n -l tests/radar.lua
```

To build, run `py -3.10 tools/build.py`. The script checks the `.toc` version, builds `GoblinEyeEnemyRadar.zip`, runs the test suites against the extracted package and regenerates the patch. It expects a checkout of the upstream `Goblin-Eye` repository next to this one, plus a local range-review test fixture.

## License

[MIT](LICENSE)
