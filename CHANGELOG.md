# RC Diablo Orbs 2.1.9.2

- **WoW Forever:** combo points (Rogue, and Druid in Cat Form) keep showing on the 5 segments around the health orb in combat. The game hides the count there; when it hides its percentage too, the orbs now count them from your own casts: a builder (Sinister Strike, Claw, Shred, Shank...) adds one, a finisher (Eviscerate, Rip, Ferocious Bite...) spends them all, and a new target starts from 0. Out of combat the game's own count is used again.

# RC Diablo Orbs 2.1.9.1

- **WoW Forever and Retail:** no more "blocked from an action only available to the Blizzard UI" popup. The addon used to move the Blizzard player frame off screen and take its scripts away; on the modern UI that frame belongs to Edit Mode, and touching it upset the Blizzard UI. It's now only faded out and made click-through.
- **WoW Forever and Retail:** the orbs now start a little higher up, above the modern action bars instead of behind them. Shift+drag them wherever you like; the game remembers the spot.
- **Battle Rez panel:** with it switched off (or with nobody dead), it no longer sits invisible on screen blocking mouse clicks, so turning with the mouse works there again. Out of combat it's really hidden now; it's only put back (invisible) as combat starts while you're in a group.
- **Power bar:** combo points now show as 5 separate bars, not 4 (the 5th was drawn on top of the 1st).
- **Power bar:** it's drawn above the Angel and Demon artwork, so the artwork no longer covers part of it.
- Options: `/rcm` (or `/rcdiablo`, `/diabloorbs`) or the minimap button.

# RC Diablo Orbs 2.1.9.0

- **WoW Forever and Retail:** fixed the "GetDebuffDataByIndex(): Auras cannot be accessed when secret" error spam in combat. The game now refuses to let addons read your target's debuffs during a fight; the DoT tracker shows nothing then instead of erroring, and picks up again out of combat.
- **WoW Forever and Retail:** the mana orb's percentage showed 0. It asked the game for the percentage the wrong way, got a fraction like 0.25 back, and rounded it down. It shows the real percentage now (energy, rage and combo points too).

## RC Diablo Orbs 2.1.8.9

- **WoW Forever:** fixed the "PlayerModel:SetModel(): Invalid model file" error at login. The orb glow uses a spell effect that Forever's game files don't have, so the glow is now skipped there instead of erroring. The other clients keep the glow.

## RC Diablo Orbs 2.1.8.8

- **WoW Forever and Retail:** the orbs now go down with your health and mana in combat. Before, they could stay full in a fight while the number on them dropped, because the game hides exact health and power from addons in combat. The orbs now let the game draw the fill from the hidden values, so it always matches. The pet orb works the same way.
- **Every client:** the swirls now only show over the filled part of the orb. The empty top stays dark, so you can see your health or mana level at a glance.

## RC Diablo Orbs 2.1.8.7

- **WoW Forever** is now listed on CurseForge, so the CurseForge app offers it to Forever players. (The addon already worked on Forever since 2.1.8.5.)

## RC Diablo Orbs 2.1.8.6

- **Wrath Titan Reforged supported** (client 3.80), checked in the Chinese game language.
- Warlock resources (Soul Shards, Burning Embers, Demonic Fury) are now detected in every game language; they looked spells up by their English names.
- Release jobs updated to GitHub's newer Node 24 actions (no more Node.js 20 warning).

## RC Diablo Orbs 2.1.8.5

Works on every WoW client: Retail (Midnight), MoP Classic, Cata, Wrath, TBC Anniversary, Classic Era and WoW Forever.

- **Retail and WoW Forever:** the orbs keep working in combat. These clients hide your exact health and power from addons during combat; the orbs now fill from the game's readable percentage instead, and the numbers on them still show.
- **Retail:** fixed errors at login (spell and aura functions Retail removed, and the combat log, which Retail no longer lets addons use). This also brings back the DoT tracker and the Battle Rez panel there.
- **Retail:** Demon Hunter and Evoker no longer break the addon at login, and have their own orb colors.
- **Retail:** Warlocks track Soul Shards in every spec.
- **Classic Era and WoW Forever:** now supported (new TOC files).
- Class detection works in every game language, not just English.
- Combo points, Holy Power, Chi and Soul Shards keep updating in combat on Retail and WoW Forever.
- Tooltips, the DoT tracker and the Battle Rez panel no longer error on values Retail and WoW Forever hide in combat.
- Fixed the options window sliders using an old function some clients no longer have.
