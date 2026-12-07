# Handoff: Goblin Eye Target Watch (same-name exact clicks)

## Goal
The user clicks a row in the addon's enemy list and must target **that exact mob**, even when several mobs share its name, **in combat**. They click only the window: no camera moves, no Tab cycling, no external programs or macros (ban risk).

## Code
- Addon: `goblin-eye-staging/integrations/target-watch/GoblinEyeTargetWatch/` (version 0.34.5 in the .toc)
  - `HitZones.lua`: the exact-click experiment (nameplate hit-test points and stacking bounds moved onto rows)
  - `TargetWatch.lua`: the window, rows, row binding (`/targetexact Name` for same-name mobs), click log
  - `Targets.lua`: secure buttons, one per unit token
  - `Options.lua`: options page; `exactStrip` is the "Exact clicks" option
- Tests: `nvim --headless -u NONE -i NONE -n -l tests/radar.lua`
- Build: `py -3.10 tools/build.py`. Paths inside were written for the old scratchpad, so check them. It asserts the .toc version, builds `GoblinEyeEnemyRadar.zip`, runs both suites and checks the patch.
- Install: extract the ZIP into `D:/World of Warcraft/_forever_/Interface/AddOns`, then compare the bytes.
- In-game logs: `D:/World of Warcraft/_forever_/WTF/Account/314679015#1/91/Hair-Do/SavedVariables/GoblinEyeTargetWatch.lua`, written on `/reload`.
  - `probeLog`: hover and click results, plus the geometry probe
  - `ladderLog`: row clicks, requested vs. actual
  - `errorLog`: errors

## Proven dead (in-game logs; don't retry)
- Secure target on `nameplateN`, whether `/target nameplateN` or `type=target unit=nameplateN`: refused.
- Macro conditionals don't see nameplate units.
- Hovering a unit button with `unit=nameplateN` never sets mouseover.
- `/targetexact Name` picks WoW's choice of copy.
- `/click` on a clicker whose `clickbutton` is `plate.UnitFrame`: refused.
- `C_NamePlate.SetNamePlateSize` caps at 512x256, and the bars look huge. The user rejected it.
- Camera tricks and external helpers: rejected by the user.
- `GetPoint`/`GetCenter` on plates: refused.
- `MouseIsOver` global: missing (use `region:IsMouseOver()`).

## The lead (0.34.4, 22:30 log)
`plate:SetAllHitTestPoints(rowHelper)` plus `plate:SetStackingBoundsFrame(rowHelper)` produced the first exact hits ever: hovering row 02 gave mouseover = its exact mob 3 times, and one click targeted it.

It is unreliable. Most hovers reach nothing, and clicks often land on a **different same-named mob**. The user's report: "picks a random same name mob", and "the first click works, then they all fail".

Geometry probe:
- `plate:SetSize()` and `SetScale()` are accepted (the size reads back 1140x425).
- The plate has 1 anchor point and the UnitFrame has 2; none can be read.

## Next steps
1. Have the user test 0.34.5. Each hover logs:
   - which token it reached
   - whether the cursor is inside that mob's own plate frame
   - whether the helper sits on that row

   That separates "the row reaches the mob" from "the mob's plate happened to be behind the row".
2. Catch WoW resetting the area. Add `hooksecurefunc(plate, "SetHitTestPoints" | "SetAllHitTestPoints" | "ClearAllHitTestPoints" | "SetStackingBoundsFrame", ...)` and re-apply ours on the same tick. The `CanChangeHitTestPoints` doc allows a change when untainted code changes them on the same tick, and that may work in combat. Also re-check each second outside combat via `GetHitTestPoints`.
3. If the clamp turns out to be the plate frame's rect: enlarge the plate with `plate:SetSize`, which is accepted, so its rect covers the window. Keep the visible bar normal by re-anchoring or counter-scaling `plate.UnitFrame` outside combat. Keep stacking sane through `SetStackingBoundsFrame`. Make sure an enlarged plate never keeps a whole-screen click area.
4. Overlap: work out which plate wins when several plates' areas cover one row.
5. A deep-research prompt is in the chat history. Its questions: what "nameplate bounds" means, how Blizzard_NamePlates 12.x uses these APIs, plate anchor points.

## User preferences
- Terse replies.
- Armor colors, not class colors.
- Window-only targeting.
- No GUID or player-info "lookups".
- Never claim the problem is impossible; keep testing one logged experiment per round.
