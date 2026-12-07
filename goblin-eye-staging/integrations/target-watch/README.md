# Goblin Eye Enemy Radar

Enemy Radar lists the enemies WoW Forever exposes through nameplates, in estimated range order outside combat, with click-to-target rows. Each row shows the enemy's name, estimated distance, a health bar, level and class or creature type, and an active cast or channel. The window is one page of up to 36 rows, three columns of twelve; by default extra columns grow toward the screen center. Each row draws its own bar, so a row that is not in use leaves no visible box. The header counts every detected enemy.

1. Copy the `GoblinEyeTargetWatch` folder into `World of Warcraft/_forever_/Interface/AddOns`.
2. Restart WoW and enable **Goblin Eye Enemy Radar** on the AddOns screen.
3. Turn on enemy nameplates in WoW. `/gewatch targets` (or `/gewatch all`) shows clickable rows, `/gewatch players` lists only enemy players, and `/gewatch radar` is a display-only view. On first entering the world outside combat the addon requests Blizzard's Show Offscreen Nameplates setting, which keeps enemies behind the camera listed. You can change it later in WoW.

The radar only sees enemies that have a nameplate, so the nameplate distance is its reach. On each login outside combat the addon requests 100 yards for both the general and player nameplate distance settings, when the client permits changes, and keeps higher settings. `/gewatch distance` shows the values WoW kept; `/gewatch distance <yards>` (20–200) requests another reach. Actual detection depends on the client, terrain and unit type. Hostile focus, bosses and arena opponents are listed even beyond nameplate range.

If enemy nameplates are switched off while the radar is shown, it turns them back on outside combat and says so once per session; with the radar hidden (`/gewatch`), the setting is left alone. After a reload, the radar also checks active nameplate tokens once a second. Use `/gewatch status` to see the enemy-nameplate setting, detected and attackable plate counts, and the number of visible rows.

Drag the title strip between fights to move the window. `/gewatch` toggles it, and `/gewatch reset` restores its position. Visibility, position, the view and every option are saved per character.

## Options

Open **Options → AddOns → Goblin Eye**, or type `/gewatch options`. The page covers showing the radar and what it lists (all enemies, enemy players only, or display-only); window scale (50–150%), position lock, which way extra columns grow and a position reset; detection distance and ready rows; whether to turn enemy nameplates back on; numbers above nameplates and the hover effect (full, brackets only, or none); alerts, alert sound, rare and treasure alerts, the stealth warning and its range, how long before the same player alerts again, and player alerts in battlegrounds and arenas; exact clicks; and the grudge list. Window changes made during a fight apply when it ends. The slash commands still work.

## Targeting from the window

Same-named NPCs appear together in an expanded card. Its heading shows their name once, and each member has its own world number, health, range and cast. Groups spanning columns repeat their heading. Single enemies use their usual row.

Click a row to select a contact through an available unit reference or by name. Rows with a prepared unit or unique-name action keep their targeting button even with experimental clicks enabled. Shared names cannot identify an individual enemy. **Cycle same-named packs** is on by default. Outside combat, clicks on any member row share a cycle through the copies identified by focus, boss, arena, pet or group targets. Unidentified copies get one shared exact-name selection in that cycle. **Pack · name only** means WoW chooses a matching copy. Combat freezes the buttons, so prepared pack rows use the exact-name action. The gold stripe follows the actual target. Disabling pack cycling restores the individual row actions.

With pack cycling and experimental clicks off, **Shared name · any copy** targets a matching enemy chosen by WoW. With the experiment on, shared names alone do not bind a row. **Previous target** recalls your last target.

**Exact clicks (experimental).** Off by default and unreliable: a click can reach a different enemy, and while the option is on, enemies without a row lose their own nameplate click area. Outside instances, the addon requests a 512 × 256 area for eligible enemy plates outside combat, keeps the visible bar at its original size and anchors its click area to the row. A gold outline means the pointer reached the intended enemy, red means it reached another unit and grey means it reached none. The probe log records the immediate and delayed dimensions. To test screen-sized coverage, run `/gewatch sizeprobe` outside combat in the open world. It asks the client for a larger size, restores the global setting immediately, and uses the accepted dimensions on eligible plates for this session. The probe log records the actual plate and visible bar after 0.25 seconds. The client determines which clicks reach the enemy.

The list closes gaps as enemies leave, including during combat. WoW locks targeting buttons during a fight. A prepared button stays clickable when its position is still in the compact list. If its enemy has to move into an earlier position, the row tracks that enemy and you can target it from its world nameplate. Normal row targeting returns after combat.

Before a fight, the addon can prepare extra buttons for names seen in the last ten minutes. A matching arrival can use one of these buttons if its position is in the visible list. Use `/gewatch spares <0-12>` to set how many to prepare. The header counts all detected contacts, including those beyond the 36 visible positions.

Match a row to the outlined number above the enemy’s nameplate. Hovering pulses the row’s armor-colored glow. Gold brackets close around the nameplate, a ring expands, an arrow bounces, and the number grows. Your current target has white lettering on an opaque dark background and a narrow gold stripe. Hovering an empty position has no visual effect. Right-click a row to pin it, and right-click again to release it.

The title strip has a pulsing green light and a thin green underline. Each row has a dark gradient and a colored left edge. An orange bar shows an active cast or channel.

## Colors

Unselected rows use the contact color for their name, details, number and health strip. The selected row keeps the contact color on its health strip. Enemy players are colored by armor, from squishy to tough: an even gradient from green for cloth (mage, priest, warlock) through yellow-green for leather (rogue, druid) and orange for mail (hunter, shaman) to red for plate (warrior, paladin). WoW hides enemy players' classes from addons, in and out of fights. Every zone uses the same armor colors. The addon uses the readable unit class or a class already observed for the same GUID or full name. In battlegrounds and arenas, where WoW hides every enemy's class, it reads each player's class from the scoreboard, matching by exact name, or by first name when no one else in the match shares it with a different class. The scoreboard is forgotten when you leave. It can also use the class ID or the game’s color curve where WoW allows them. White means that the class is still unknown. The row also displays the hidden class name, such as Warrior or Mage, which WoW lets an addon show without reading it. NPCs use the game's difficulty color for that mob relative to your character. Elite and rare ranks appear as text. These cues don't measure current armor, specialization or time to kill.

## Alerts

When an enemy player comes into view, a banner zooms in near the top of the screen with their name and class in their armor color, accent lines in the same color and a raid-warning sound, then fades out. The dark banner zooms in, shows colored accent lines, then fades. It adds **targeting you** or **behind you** when WoW reports it. The same player alerts again only after two minutes out of view (adjustable in the options); players already around when you log in, reload or change zones are noted without an alert. When a living enemy player within 30 yards (adjustable) suddenly drops off the radar, the banner says they **vanished**, which usually means stealth. Bounty markers, treasure markers and minimap icons identified as rares or treasures can trigger one banner per marker. `/gewatch rares off` silences rares and treasures. `/gewatch alarm off` mutes all new banners and sounds. In battlegrounds and arenas, player alerts are off by default, since a big fight would alert constantly; turn them on in the options. Bounty, rare and treasure alerts still work there. Alerts never add rows: the list only shows enemies that are there.

A row shows **Targeting you** in red when that enemy has you targeted, and **Behind camera** when the client reports it. When you die, enemy players who had you targeted are remembered, along with up to three damage contributors the meter identifies as players. These are possible attackers. The meter does not identify who landed the final blow. Their rows show **Death history** with the number of recorded encounters. Entries saved by older versions retain their original counts. `/gewatch grudges` lists them, `/gewatch grudges clear` forgets them, and `/gewatch alarm on` re-enables alerts.

## Reading enemy distance

- **~20–30 yd** means your spell range checks place that enemy between the displayed estimates.
- **≤ 30 yd** or **> 20 yd** means the checks supplied one bound. Enemies beyond your longest spell show as more than that distance.
- **Range unknown** means there are no usable results or the checks disagree.

Range estimates use your learned hostile spells, chosen automatically, so their spacing varies by character; melee reach and unit size can shift the effective edges. WoW Forever does not give addons exact distances or positions for enemies, so there is no direction arrow.

See [Blizzard's UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534/1) and [the Forever API reference](https://wowaddons.gg/forever-api).
