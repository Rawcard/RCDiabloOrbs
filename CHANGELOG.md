# RC Diablo Orbs 2.1.9.3

- DoT tracker: added Insect Swarm, Siphon Life, Explosive Shot, Ignite, Pyroblast, Deadly Poison and the older Deep Wounds; debuffs are matched by the game's own spell name (so "Curse of Agony" and translated clients work).
- DoT tracker: druid Bear Form bleeds (Lacerate, Thrash) are tracked, and a debuff's stack count shows on its icon.
- **Extra Power orb** from Mistra's Diablo Orbs: a small orb beside the mana orb with rage in its left half and energy in its right. On by default for druids; `/rcm ep`, the options page or the orb window switch it. Shift+drag to move it.
- WoW Forever / Retail: the orbs now start at the bottom of the screen, where Mistra's did (orbs you have already moved stay where they are).
- WoW Forever / Retail: the orb glow is drawn from the addon's own swirl pictures (the fog model shows as a white shape there). `/rcm glowtune` sets its strength.
- `/rcm` opens the options page, or the original orb window if "Use the original orb window" is ticked there; `/rcm window` always toggles the orb window.
- Every option of the orb window is now also on the game's Options > AddOns page (orbs, pet orb, power tracker, sizes, rotation, max stack sound, background). The orb window keeps the color and texture editing.
- The addon is in the minimap's addon menu: left click opens the options page, right click the orb window.
- Track Combat: ticking the box out of combat no longer turns the health orb red; the combat colors only show during a fight.
- Druids: the mana orb follows the form by the form itself (Cat Form energy, Bear Form rage), so it no longer stays on mana after logging in shifted or when forms sit in a different slot.
- Power tracker Rotate and Scale now also work for the number box (rotation turns it around the mana orb), and a dragged position is remembered.
- DoT tracker on WoW Forever / Retail: in a fight, where the game hides which debuff is which, the boxes show your debuffs on the target with the game-drawn timer instead of going blank.
- `/rcm debug` prints what the game reports for form, resources and the DoT tracker.
- **A page in the game's Options:** RC Diablo Orbs is now listed under Options > AddOns, like other addons. The glow, swirl style and power tracker style are set there with checkboxes, and a button opens the orb window. `/rcm options` opens the page, and so does the new "More options..." button under the orb window.
- **Smooth Animate** in the orb window does something again: switched off, the orbs jump straight to the new level. It was ignored before (the orbs always slid), and the box forgot its setting after a reload.
- The **Max Stack Sound** also plays for the number box when your combo points fill up.
- **Mistra's power number box is back:** Rogues and Druids (and Paladins, Warlocks, Priests and Monks on the clients where they have a class resource) get the small box beside the mana orb again, with the number of combo points in it, flashing when full. Shift+drag moves it. To use the segments around the health orb instead, type `/rcm power`; type it again to switch back. "Use Power Tracker" in the options turns either one on and off.
- **WoW Forever and Retail: no more "blocked from an action only available to the Blizzard UI" popup at login.** The Battle Rez panel tried to listen to the combat log, which those clients forbid; the attempt alone put the popup up. It's no longer attempted there (the panel finds deaths another way).
- **WoW Forever and Retail, Druids:** fixed the "attempt to compare local 'value' (a secret number value)" error when pointing at the health orb in combat. Druids now get the game's own unit tooltip there, like every other class.
- The addon also set itself up again every time any other addon loaded, Blizzard's own load-on-demand ones included, at login and in combat. That re-did the Blizzard player frame, the orb scales and the pet orb at moments the game doesn't allow. It now sets up once, when it loads itself.
- If the game still blocks something, the addon now names the blocked action in chat, and `/rcm blocked` lists the last few with where they came from, so it can be reported.
- **Mistra's orb glow is back:** the drifting fog over the health and mana orbs. `/rcm glow` turns it off and on. On WoW Forever and Retail it's off unless you turn it on: the effect loads there now (by file ID; the old path gave "Invalid model file"), but those clients draw it as a white patch across the bottom of the orb rather than a soft fog.
- **Swirls are back to Mistra's style:** they turn over the whole orb and fade as it empties, on every client. To get the newer style back (swirls only over the filled part), type `/rcm swirls`; type it again to switch back.
- **WoW Forever and Retail:** in combat the orbs slide to a new level instead of jumping, as they do out of combat.
- **WoW Forever and Retail:** in combat the swirls fade with the fill level when the game allows it; before, they stayed at full brightness for the whole fight.
- **Druids:** the mana orb picks its Bear or Cat colors from the resource in use (rage or energy). It used to go by the form's slot number, which is different for a druid who hasn't learned every form yet, so Cat Form could keep the mana colors.
- `/rcm help` lists the commands.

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
