# Emberfall (prototype)

A Roblox action-RPG combat prototype: homing sword combos, air juggles, dodge rolls,
glide, parries, lock-on, a real-time command menu, spells and items, played on the
player's own avatar with fully custom animations.

It has a main menu and two maps. In **Kindlewick Town** you start with a jump, a basic
slash and lock-on, fight round after round, find items in chests, and equip them to earn
the other skills. In the **Training Arena** you own every item, start with every skill
equipped, and the targets are practice dummies. The main menu also lists your past runs, and a run can
be saved at the shop and continued later.

## Run it

Open `Emberfall.rbxlx` in Roblox Studio and press **Play** (F5). The editor view starts
empty because both maps are built by script when the game starts. The main menu comes up
first: **Continue Run**, **New Run** or **Training Arena**.

To check you are on the current build, look under the title on the main menu: it should
read **v0.13**. If Studio already had the file open when it was rebuilt, close that window
and choose **Don't Save**, then open the file again. Saving that window would put the old
build back.

To keep your runs between play tests, install the save plugin once (see
[Saving](#saving)):

```bash
python tools/studio_saves/install.py
```

## Controls

The main menu shows this list too.

| Input | Action | Gamepad |
| --- | --- | --- |
| Left click / Enter | Run the selected menu command. The cursor rests on Attack. Attacks dash to far enemies\* | X |
| Mouse wheel / Up, Down | Move the menu cursor | D-pad up, down |
| Backspace | Close the spell or item list | B |
| 1 2 3 4 | Cast the spell on that key. With the Magic list open, put the highlighted spell on that key instead | Hold LT + X, Y, B, RB |
| Space | Jump. Press again in the air to double jump\*. Press and hold in the air to glide\* | A |
| Q | Dodge roll on the ground, air dash in the air\* | B |
| F | Guard\*. Time it to parry; parried Wisp shots fly back | LB |
| Z | Lance strike\*: a long dash and thrust at the enemy you target | RB |
| X | Scythe sweep\*: a low sweep all the way round | RT |
| R | Lock on or release | Right stick click |
| I / O | Zoom the camera | |
| E | Open a chest, or talk to the shopkeeper, the outfitter or a stand in the Training Arena | Y |
| M | Ask to leave for the main menu | Select |
| H | Show or hide the controls list | |

\* These need their item equipped (see below). The Training Arena starts with them all equipped.

You can also click menu rows and shortcut cells directly. After a spell or item, the
cursor returns to Attack. On the main menu and the death screen, click a choice or use
W / S and Enter.

## Kindlewick Town

An original town built as a hub: small districts joined by short passages, with slopes,
a sunken canal, and rooftops you can climb onto and glide between. The name of each
district appears as you walk into it.

| District | What's there |
| --- | --- |
| Hearth Square | Where you start. The Great Hearth in the middle, stalls, and crates up to the roofs |
| Chandlers' Rise | The sloped street north, up to Millcrest |
| Millcrest | High ground with the windmill and an orchard. Low roofs are one hop away |
| The Overlook | A ledge above the canal: a long glide down |
| Tinker's Alley | A narrow lane west, with awnings to jump across |
| Coopers' Yard | An enclosed yard with a loading deck, and a ramp up to Millcrest |
| Quayside and Sluice Canal | Through the arch east: ramps down to the water, two bridges, boats |
| Gate Road and Wharf Lane | South to the town gate and its wall walk, then round to the canal |

### What you start with, and items

A run starts with a jump, the basic slashes (three on the ground, two in the air) and
lock-on. Every other skill comes from an item, and only while that item is equipped. That
includes the dash: without the Lance Art, an attack only turns toward an enemy within 12
studs and steps in, and anything farther off is out of reach.

| Item | What it gives |
| --- | --- |
| Fire Charm | Fire: a bolt that homes in on the target |
| Blizzard Charm | Blizzard: a cone of ice across everything in front of you |
| Wind Charm | Wind: a burst around you that throws enemies back and into the air |
| Thunder Charm | Thunder: a bolt from above onto the enemy you are targeting |
| Stop Charm | Stop: a cone that freezes enemies where they stand for 4 seconds |
| Defend Charm | Defend: a bubble that takes the next 2 hits for you |
| Cure Charm | Cure: restores 55 HP |
| Tumbler's Boots | Dodge roll and air dash (Q) |
| Warden's Bracer | Guard and parry (F) |
| Lark Feather | Double jump |
| Kite Cloak | Glide |
| Duelist's Sash | The spinning finisher at the end of the ground combo |
| Swallow Ring | The somersault smash at the end of the air combo |
| Dagger Art | Combo art: every swing of the ground and air combos is 40% faster and does 25% less damage |
| Greatsword Art | Combo art: every swing is 28% slower and does 60% more damage, with a harder shove |
| Lance Art | Your attacks dash to an enemy up to 32 studs away, and leap up to one overhead. Also the Lance strike (Z): a dash to an enemy up to 70 studs away, then a thrust for 26 damage, ready again after 2.5 seconds |
| Scythe Art | Scythe sweep (X): 16 damage to everything within 18 studs. An enemy it defeats drops 50% more XP. Ready again after 3 seconds |
| Wand Art | Spells cost 30% less MP |
| Staff Art | Spells are 30% stronger: damage, Cure's healing and how long Stop lasts. Defend's bubble takes 1 more hit |
| Last Ember | A blow that would defeat you leaves you at half HP instead, safe for 2.5 seconds. It is used up: gone from your inventory, though you can find another |
| Hearthglow Locket | HP comes back by itself: 1.5% of your full HP each second |
| Moonwick Lantern | MP comes back twice as fast (6 a second instead of 3) |

Damage figures are for level 1; your attack grows with your level.

- **Combo arts.** Only one of the Dagger Art and the Greatsword Art can be equipped. If
  you find the second while the first is on, it waits in your inventory even when a slot
  is free, and Wick will not put it on until you take the other off.
- **Lance and Scythe** are attacks of their own, not part of the combo: press the key any
  time you could attack, including in the air and straight out of a swing. When you have
  them, each shows beside the spell keys with its key and whether it is ready.
- **The Last Ember** also saves you from falling out of the town: you are put back at
  the square.

- **Boxes of gold.** A wooden box with a gold band appears somewhere in town every 20 to
  34 seconds, until 5 are waiting. Hit one with anything (a swing, the Lance, the Scythe,
  or Blizzard, Wind or Thunder) and it breaks, spilling coins: 50 gold 55% of the time,
  100 gold 35%, 500 gold 10%. Boxes stay until they are broken.
- **Item chests** (blue, under a column of light) appear every minute and a half to two
  and a half minutes, and a message names the district. Walk up and press **E**: the chest
  offers three items you do not have yet. Pick one to keep. Nothing can hurt you while you
  choose. One nobody opens is gone after 2 minutes.
- **The shop's items.** Each shop visit, Tallow also sells two items you do not have yet,
  for 1200 gold each. There is one of each, so it is gone once bought.
- **Inventory.** Everything you get is kept for the rest of the run; there is no limit.
- **Equipping.** While you fight, empty slots fill themselves: an item you pick up goes
  straight into a free slot and works at once, and so does the oldest waiting item when
  you earn a new slot. With every slot full, new items wait in your inventory. Swapping
  items around is done at the shop: talk to **Wick the Outfitter** (press **E** at the
  stand right of the counter) and click the items you want. A slot you leave empty is
  filled again when you walk back into town.
- **Slots.** You can equip 3 items at the start of a run, and 1 more for every 5 rounds cleared.
- **Spell keys.** Equipped charms take the 1 to 4 keys as you equip them. With more than
  four, the rest are cast from the Magic list. To choose which four are on the keys, open
  Magic, move to a spell and press the key you want it on.

How a run works:

- **Rounds.** Enemies come in rounds. Round 1 has 3 enemies and each round adds one, up
  to 16. Defeat them all to clear the round; the next begins 4 seconds later. They arrive
  in small groups near you and find their own way around buildings and up the ramps.
- **Scaling.** Enemies are created at your level. Each level gives them 8% more health
  and 4% harder hits; your own attack grows 10% a level, so levelling up pulls you ahead.
  Lantern Wisps join at level 2 and Thornbacks at level 4.
- **XP and gold.** A defeated enemy leaves blue XP orbs and gold coins on the ground.
  Nothing is yours until you walk over to them; close by, they drift toward you. They
  blink and fade after 40 seconds. Green and teal orbs (health and magic) still fly to you.
- **Levels.** Enough XP raises your level: more health, more magic and more attack, and
  your HP and MP are refilled.
- **The shop.** When round 5, 10, 15 and so on is cleared, you get 6 seconds to gather
  what is left and are then taken to Wick & Tallow, a walled yard where nothing attacks.
  Arriving refills HP and MP. **Tallow**, at the counter, sells things to drink (see the
  table below) and two items (1200 gold each). **Wick**, at the stand to the right,
  equips your items. When you are ready, walk through the orange door in the
  south wall: you are back in Hearth Square and the next round begins. To stop for now,
  walk through the blue door in the west wall instead (see [Saving](#saving)).
- **The panel in the top-left** shows your level and the XP still needed, the round and
  how many enemies are left in it, enemies defeated, rounds cleared, time alive, gold, and
  how many items you have found and equipped. The clock rests while you are in the shop
  or choosing from an item chest.
- **Boss rounds.** Rounds 11, 22, 33 and so on are boss rounds. The round is announced,
  and 3 seconds later you are taken to **The Cinder Ring**, a walled arena of its own.
  A few seconds after you arrive the boss appears, with its health bar across the top
  of the screen. Beat it and the round is cleared: you get 6 seconds to gather what it
  dropped, and are then taken to the shop. Being defeated there ends the run, as anywhere.
  See [Bosses](#bosses).
- **Dying.** Choose **Restart from Level 1** or **Main Menu**. Either way the run is added
  to **Your Runs** on the main menu: level reached, enemies defeated, rounds cleared and
  time alive, best run first. Leaving with M does not list the run. A new run starts
  with no items.

What Tallow has to drink, and when. The new ones are used from the Items menu like a
Potion, and appear there once you carry one.

| Drink | Restores | Price | In stock | Most you can carry |
| --- | --- | --- | --- | --- |
| Potion | 50 HP | 40 gold | Always | 9 |
| Ether | 40 MP | 60 gold | Always | 9 |
| Mega Potion | 100 HP | 90 gold | Once you have cleared 10 rounds | 9 |
| Mega Ether | 80 MP | 130 gold | Once you have cleared 10 rounds | 9 |
| Elixir | All your HP and MP | 300 gold | Once you have cleared 15 rounds | 5 |

A level 1 Brambling has 40 HP, a Lantern Wisp 28 and a Thornback 125.

## Bosses

The two bosses take turns: Briarheart in the first boss round, the Great Lantern in the
second, Briarheart again in the third, and so on. Every boss a run faces is stronger than
the one before: 20% more health and 10% harder blows for each boss already fought, on
top of the usual growth with your level. It drops more XP and gold to match.

| | Briarheart | Great Lantern |
| --- | --- | --- |
| What it is | A great mound of bramble with an ember for a heart | An iron lantern the size of a cart, floating low |
| Health at level 1, first time | 600 | 500 |
| How it fights | Walks right up to you | Keeps a little way off |

Each attack shows where it will land before it does: the boss glows orange while it
winds up, and a red mark on the ground fills in until the moment it lands.

| Attack | Who | What to do |
| --- | --- | --- |
| Swipe: a lunge and a blow at anyone close | Briarheart | Back off, roll through it, or guard: a parried Swipe staggers it |
| Slam / Flare: a shockwave all round it | Both | Jump over it as the mark fills, or roll through it |
| Thorns / Embers: marks under you and around you, which erupt | Both | Step out of the marks, or roll |
| Volley: a fan of five shots | Great Lantern | Get out of line, or guard one back at it |
| Seedlings / Wicks: calls up two Bramblings or two Lantern Wisps | Both | Deal with them, or ignore them and hit the boss |

Below half its health a boss is **enraged**: it attacks faster, and a message says so.
A boss is not knocked back or juggled by your attacks, and Stop holds it for under a third
of the usual time.

## Saving

**Saving a run.** In the shop yard, walk through the blue **Save and Quit to Menu** door
in the west wall (or press M there and choose **Save and Quit**). The run is saved as it
stands and you go to the main menu. A run can only be saved in the shop.

**Continuing.** On the main menu, **Continue Run** shows the saved run (level, rounds
cleared, gold, items, time) and picks it up in the shop yard with everything it had:
level and XP, gold, potions and ethers, every item found and which are equipped, the
equip slots, the run clock, and this visit's shop items. Walk out through the orange door
and the next round begins.

**What happens to the save:**

- It stays until the run ends. Continuing does not use it up.
- Leaving mid-round (M, or closing the game) loses only what was earned since the save;
  Continue Run goes back to it.
- When the run ends in defeat, the run goes on **Your Runs** and the save is deleted.
- **New Run** with a run saved asks first, because starting one deletes the save.

**Where runs are kept.** The saved run and **Your Runs** are kept after you leave the
game. The corner of the **Your Runs** panel says where:

| What it says | When | Where |
| --- | --- | --- |
| Runs are kept on Roblox | The place is published (and, in Studio, API access is on) | A Roblox DataStore |
| Runs are kept on this computer | Playing the place file in Studio with the save plugin installed | Studio's plugin settings |
| Runs are not kept after you leave | Neither of the above | Nowhere: lost when the play test stops |

The place file is not published, so in Studio it needs the save plugin. Install it once
(and again after a rebuild that changes it); Studio windows that are already open need
reopening to load it:

```bash
python tools/studio_saves/install.py
```

To remove it, add `remove`. Your saved data stays in Studio's settings, so installing it
again brings the saves back.

To use Roblox's own saving instead, publish the place (File > Publish to Roblox; it can
stay private), then in Game Settings > Security switch on **Enable Studio Access to API
Services**. That part has not been tried yet.

## Training Arena

| Target | Where | What it's for |
| --- | --- | --- |
| Training Dummy (group of 3) | Left of spawn | Spin finisher, Blizzard, Wind and Stop hitting several at once |
| Training Dummy (single) | Right of spawn | Combos and lock-on |
| Hover Dummy | Straight ahead, high up | Leaping attacks and air combos |
| Sparring Dummy | Far right | Swings when you walk up: practice guard, dodge, Cure and Potions |
| Sparring Wisp | Far back-left | Shoots when you get close: practice dodging and parrying shots |

Dummies heal and return to their spots after 4 seconds without being hit, and respawn
if destroyed. Enemies flash orange just before they attack. There is no XP here.

Two stands are behind the spawn pad (turn round when you arrive). Press **E** at either:

- **Equipment** (on the right as you face them). You own all 22 items here and can equip as many
  as you like. Click an item to put it on or take it off. You start with every item that
  gives a skill or a spell equipped, so every move works. The two combo arts and the five
  passive items start off; put them on to try them. Only one combo art can be on at a time.
- **Supplies** (on the left). Potions, Ethers, Mega Potions, Mega Ethers and Elixirs, all free
  and all in stock, up to the most you can carry.

What you equip and carry lasts until you leave the arena or are defeated. The Last Ember
is only taken off when it saves you here, so you can put it back on.
To get enemy waves in the arena, set `Config.Waves.Enabled = true`.

## Animations

Every pose is made in code, so no animation assets need uploading.

| Action | What plays | Defined in |
| --- | --- | --- |
| Standing | Low ready stance, blade held forward, slow breathing | `Locomotion.luau` |
| Running | Forward lean with the blade trailing behind to the side | `Locomotion.luau` |
| Jump, fall, landing | Tucked rise, open fall, landing crouch | `Locomotion.luau` |
| Double jump | Forward flip | `Clips.Flip` |
| Glide | Arms spread, body pitched forward | `Clips.Glide` |
| Ground combo | Slash, backhand, overhead chop, spinning finisher | `Clips.Ground1`–`Ground4` |
| Air combo | Two diagonal cuts, then a somersault smash | `Clips.Air1`–`Air3` |
| Lance strike | Blade couched at the hip for the dash, then a deep lunge with the arm locked straight | `Clips.LanceThrust` |
| Scythe sweep | A crouch and one full turn with the blade held low and wide | `Clips.ScytheSweep` |
| Dodge roll / air dash | Tucked somersault / flat forward dive | `Clips.Roll`, `Clips.AirDash` |
| Guard / parry | Blade raised across the body / a swat that knocks the blow aside | `Clips.Guard`, `Clips.Parry` |
| Fire, Blizzard, Thunder, Cure | Thrust, sweep, blade to the sky, blade aloft with hand to chest | `Clips.CastFire` … `CastCure` |
| Wind, Stop, Defend | A full turn with the blade overhead, free hand thrust out, blade held upright in both hands | `Clips.CastWind`, `CastStop`, `CastDefend` |
| Potion, Ether | Free hand to the mouth, head back | `Clips.Drink` |
| Taking a hit | Recoil | `Clips.Flinch` |

The sword and the crouch depths scale to the avatar's height, so short and tall avatars
get the same look. Turn that off with `Config.Weapon.FitToAvatar`.

## Change it

| To change | Edit |
| --- | --- |
| Speeds, jump height, cooldowns, spells, items, enemies, sword size | `src/shared/Config.luau` |
| How far an attack dashes with the Lance Art, and how near an enemy must be without it | `SoftRange` and `NearRange` in `Config.Targeting` |
| XP needed per level, and what each level gives | `Config.Leveling` in `Config.luau` |
| The items, their names, what each one gives, whether empty slots fill themselves, the starting slots and how fast slots are earned | `Config.Gear` |
| How fast and how strong the Dagger and Greatsword combos are; the Lance and Scythe cooldowns, the Lance's reach, the Scythe's XP bonus; what the Wand and Staff do | `Config.Arts` |
| How much HP the Last Ember leaves you, and how fast the Locket and the Lantern restore HP and MP | `Config.Keepsakes` |
| The Lance and Scythe attacks: damage, reach, timing | `Moves.Lance` and `Moves.Scythe` in `src/shared/Moves.luau` |
| How much stronger enemies get with each level | `Config.Town.Scaling` |
| How often boxes of gold appear, how many wait at once, and the gold odds | `Config.Boxes` |
| How often item chests appear, how many, and how many items one offers | `Config.Chests` |
| How much health enemies have | `MaxHP` for each enemy in `Config.Enemies` |
| Spell costs, damage, reach and cooldowns, and which spells start on the keys | `Config.Spells` and `Config.Shortcuts` |
| Round sizes, pauses, which enemies appear, how they scale | `Config.Town` in `Config.luau` |
| XP and gold per enemy, how long pickups last, how close you must be | `Config.Enemies` and `Config.Drops` |
| How often the shop comes, its prices, how many items it sells and for how much, and how many rounds before it stocks each drink | `Config.Shop` |
| What each drink restores and how many you can carry | `Config.Items` |
| The names on the Training Arena's two stands | `Config.Training` |
| How many runs the main menu lists | `Config.Runs` |
| What a saved run holds, and how it is put back | `src/server/Saves.luau` |
| Which rounds are boss rounds, the bosses' order, how much stronger each one gets, when they are enraged | `Config.Bosses` |
| Each boss's health, damage and attacks | `Briarheart` and `GreatLantern` in `Config.Enemies` |
| How a boss chooses and lands its attacks | `src/server/Bosses.luau` |
| The boss arena | `addBossArena` in `src/server/Town.luau` |
| Where runs are kept (DataStore, Studio plugin, or nowhere) | `src/server/Store.luau` and `Config.Saves` |
| The save door and the shop yard | `src/server/Town.luau` |
| The town's streets, buildings and props, and the shop yard | `src/server/Town.luau` |
| District names and where they begin | `Config.Town.Districts` |
| Combo length, damage, timing, knockback | `src/shared/Moves.luau` |
| Attack, dodge, guard, spell and item animations | `src/shared/Clips.luau` |
| Idle, run, jump and fall | `src/client/Locomotion.luau` |
| The main menu, runs list, shop and equip screens, chest choice, death screen and leave prompt | `src/client/Menus.luau` |
| What item chests look like and what opening one does | `src/server/Chests.luau` |
| What boxes of gold look like and what breaks them | `src/server/Boxes.luau` |
| What each spell does to enemies | `src/server/Combat.luau` |
| The controls list (main menu and in game) | `src/client/ControlsInfo.luau` |
| The command menu | `src/client/CommandMenu.luau` |
| The run panel (level, XP, round, kills, time, gold, items) | `src/client/HUD.luau` |
| How large the interface is drawn | `src/client/Fit.luau` |
| The weapon's shape | `src/server/Weapon.luau` |
| Enemy and dummy looks and behavior | `src/server/Enemies.luau` |
| The training arena and its two stands | `src/server/Arena.luau` |

After editing, rebuild the place file. The project also follows Rojo's layout
(`default.project.json`) if you prefer live sync.

```bash
python tools/build_place.py
```

## Automated play test

This plays the game by itself in a separate Studio window and reports what really
happened: it works the menus, performs every action on your avatar and measures each
joint, casts every spell at the dummies, then walks the town end to end and plays it
(starting with no skills, item chests, a box of gold, rounds, XP and gold left on the
ground, the shop trip, buying, what each drink restores, equipping items, the door back,
the skills those items give, dying, and the runs list). It prints the results and saves sheets of screenshots. The full run takes about
seven minutes. It adds a temporary plugin to Studio and removes it when done;
`tools/selftest/run.py` explains each step. The test keeps its own saves, apart from
yours, so it never touches your saved run or your run list.

```bash
python tools/selftest/run.py
```

Add `town` or `animations` to run only that half. Add `boss` to test boss rounds instead
(about two and a half minutes): taken to the arena at round 11, each attack landing and
each one avoided, enraged, beaten, the shop, the second boss stronger, and defeat in the
arena. Add `arts` to test the weapon arts and
keepsakes instead (about four minutes): the Lance and Scythe attacks and the two stands
in the Training Arena, then a run in town that breaks boxes of gold and measures what
each of those nine items does.
Add `saves` to test saving instead: it
plays two Studio sessions one after the other. The first ends one run in defeat and
saves another at the shop's save door; the second, in a fresh Studio, checks both are
still there, continues the saved run, and starts a new one.

## Known limits

- Other players see your movement, weapon and enemy reactions, but not your custom poses.
- Built for one player. Several players can be in town at once, but enemy numbers and
  levels follow the highest-level player there.
- A run can only be saved in the shop. Leaving mid-round goes back to the last save.
- Round 11 comes straight after the shop visit at round 10, so the first boss is faced
  right after shopping. Change `Config.Bosses.Every` to move boss rounds.
- With several players, everyone in town is taken to the arena together, and the boss is
  set by whoever has fought the most bosses and is the highest level.
- Items can only be swapped at the shop. Out in the town, new items only go into empty slots.
- The Scythe Art's extra XP is only for enemies the sweep itself defeats, not for every
  enemy defeated while it is equipped.
- The sword looks the same whichever art is equipped; only the moves change.
- Boxes and item chests appear at the same spots enemies do, never on rooftops.
- You can walk through a box of gold; it is not solid.
- A Fire bolt flies past a box. Blizzard, Wind and Thunder break boxes they cover.
- An item chest's choice belongs to whoever opens it. Gold from a box goes to whoever
  walks over the coins.
- Saving to a Roblox DataStore (a published place) is written but untested. Saving
  through the Studio plugin is tested across two Studio sessions.
- One saved run per player.
- Rounds belong to the town, not to each player. With several players, everyone shares
  the round and goes to the shop together.
- Enemies cannot jump or climb, so a rooftop is a safe place to rest. Wisps can still
  shoot you there.
- Tested in Studio on an R15 avatar. R6 avatars are supported in code but untested.
- Tested with keyboard and mouse. The gamepad buttons are set up but untested.
- No mobile touch controls yet.
- Swings have no sound yet, because Roblox's built-in audio has no suitable effect.
- Publishing: keep the original weapon, enemies and town. Sora, Keyblades and other
  Kingdom Hearts material belong to Disney and Square Enix, and using them can get a
  game taken down.
