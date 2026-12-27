# Zombies

A round-based survival pack (`src/ServerStorage/Packs/Zombies/`). Waves of
the dead come out of the dark and tear the boards off the windows. Each round
brings more of them, and they take more killing. Points for every hit, kill
and board put back buy guns off the walls, doors into the rest of the map,
and, once someone throws the power switch, perks.

**The lobby.** Before a game starts, and again after game over, nobody is on
the map: everyone sees the Zombies lobby in place of the main menu
(`Systems/Zombies/Lobby`):

- **Left:** ZOMBIES, and the menu under it.
  - **READY UP**, everyone's own (CANCEL READY once you are): see
    *Readying up* below.
  - **MAP:** the maps with zombie spawns -- a pack loaded (or taken out)
    while the lobby is up adds (or takes away) its maps there and then.
  - **CUSTOM RULES** (below), in categories -- THE GAME, ZOMBIES, PLAYERS,
    SOLDIERS -- a page each. A category says how many of its rules the host
    has changed ("2 CHANGED"). The **MYSTERY CRATE** is among them: each
    gun In or Out, ALL IN / ALL OUT, and UPGRADED WEAPONS on or off
    (whether upgraded guns come out too). It starts from the pack's Loot,
    and the host's changes last as long as the server runs.
  - **GAME MODE** (admins; not in a match from the main menu): the engine's
    Packs page, to play something else.
  - **CREATE A CLASS:** five classes for Zombies alone (docs/HUB.md): the
    pistol you start with, its camo and three attachments, and an ability.
    What of it counts is the host's **Starting Class** rule
    (`sv_zombies_class`): all of it, as shipped.
    As the game starts everyone picks which of the five to go in with
    (`sv_zombies_class_time`); what is in one is only changed here.
  - **GUNSMITH:** your guns, in the lobby's own look (its font and colours
    over the moving background) and in tabs by sort -- Pistols, SMGs, Rifles,
    Shotguns, LMGs, Snipers, Launchers, Special (Q / E or LB / RB). Every gun
    loaded is listed; pick one and put
    attachments and a camo on it, with the gun shown as it will be and what
    that does to its numbers. That gun comes to you that way whenever you
    get it: off a wall, out of the crate, as your starting gun, from the
    Upgrader. It is kept in your save for the whole game (docs/ATTACHMENTS.md,
    Presets). Only what is unlocked at the gun's level (docs/WEAPON_LEVELS.md)
    and what is for you counts. Guns can't be changed during a game: the
    gunsmith key (N) does nothing there (`sv_gunsmith 0`), so this is where
    you set them.
  - **STORE**, **BARRACKS:** weapons and camos for credits; your rank, clan
    tag and record (docs/CAREER.md). Rounds and kills here pay for them.
  - **OPTIONS:** the engine's settings, opened over the lobby.
  - **LEAVE GAME:** to the main menu, when the game was started from there.
- **Bottom left:** what the highlighted line does.
- **Right:** who is here, the host marked, and the companion soldiers that
  will come in (Companion Soldiers). Before each name is a ball: red, or
  green and glowing once they're ready (soldiers always are). Over it, how
  many are ready of how many it takes, and the countdown once it runs.
- **Behind it:** an image, `sv_zombies_lobby_image`: 129017123346368, the
  orange ice and corrupted Earth (blank leaves it dark). The repo has it in `art/`: orange ice breaking up in
  front of a corrupted Earth. `zombies_lobby_backdrop_1024.png` is the size
  Roblox keeps (images are cut down to 1024 across), and
  `zombies_lobby_backdrop.png` is 1920x1080. Upload one as an image and
  put its id in `sv_zombies_lobby_image`. `tools/art/zombies_backdrop.py`
  draws it as an SVG (another seed number gives another arrangement), and
  `tools/art/render.js` turns that into a PNG.

**The background moves** (`GlacierModules/MenuBackdrop`). It is the picture in
layers, back to front:

| Layer | What | How it moves |
|---|---|---|
| sky | space and the corrupted Earth | drifts slowly |
| halo | the Earth's sick green rim, two hex rings, the orange glow the ice stands in | rings turn opposite ways; rim and glow breathe |
| back | the tall shards behind | |
| mid | chips of ice flung out from the Earth; seven crystal slivers orbiting it | slivers fade as they pass behind it |
| front | the shards in front | a glint sweeps over them now and then |
| fore | embers rising, sparks, big chips drifting past close up, out of focus | |

Each layer shifts with the mouse by its depth, so the picture has depth to
it. On a controller or a phone it sways slowly instead.

**It moves to the music** (the title songs' loudness, `MenuMusic.Loudness`):

- The louder it gets, the brighter the glows, the faster the rings and
  slivers turn, the faster the chips fly and the embers rise.
- **On the beat**, the rings and the front shards kick and sparks flash, and
  on the first beat of every four the glint sweeps.

The beat comes from `GlacierModules/BeatTracker`, which works it out from
the song's loudness:

1. It hears each hit: a jump in loudness well over the usual jump lately.
2. It finds the tempo the gaps between the last eight seconds of hits fit
   best (80 to 175 BPM). Hard hits like a kick drum count for more than
   hats.
3. It finds where on that tempo the beat falls, and how sure it is.

Once it's sure, usually a few seconds into a song, the pulses come on that
beat grid. They stay in time through a quiet bar or a missed hit, and never
fire twice for one beat. Before that, or through a breakdown or silence,
each hit pulses instead. A new song starts it over. If the pulses look
early or late against what you hear, `BeatTracker.LEAD` fires them that many
seconds early (0 as shipped). `tools/test_beat_tracker.lua` checks it on
made-up songs (90, 100, 128 and 150 BPM, kicks left out, silence).

Settings > Graphics > **Moving menu backgrounds** (`cl_menu_fx`) off keeps
it still.

**The layers are images to upload.** `art/zombies_lobby/` has them, cut from
the same picture:

- `sky.png`
- `ice_back.png` and `ice_front.png` (see-through)
- `sprites.png`: a 4x4 sheet of the particles (8 ice chips, 4 crystal
  slivers, an ember, a spark, a soft glow, a hex ring)

They're uploaded, and their ids are in `GlacierModules/MenuArt`'s `zombies` (sky
125738956720810, ice_back 138802143883054, ice_front 92801462694609, sprites
102252819486805). To swap one, upload the new PNG (View > Asset Manager >
Bulk Import) and paste its id there. Set an id to 0 to go without it: with
any of the three layers missing, the one picture stands in for all three
(the rings, chips and embers still over it); without the sprites, the
particles are plain shapes and the engine's glare pictures. To draw them
again: `python3 tools/art/zombies_backdrop.py --layer sky` (or `ice_back`,
`ice_front`, `sprites`), then `node tools/art/render.js in.svg out.png`
(`--transparent` for all but the sky; `1024 1024` for the sprites).

The layers and the Earth's rings go only with the picture they were cut
from (MenuArt's `base`, the default `sv_zombies_lobby_image`). A lobby
image of your own gets the embers, sparks and glow, and nothing laid over
it.

**The music fades:** each song fades in as it starts and out as it stops,
and one title song crosses into the next over its last three seconds
(`Music.FADE_IN`, `FADE_OUT`, `CROSS`).

To get around:

| | Keyboard | Controller | Mouse |
|---|---|---|---|
| Choose a line | Up and down arrows | D-pad or stick | Point |
| Pick it | Enter | A | Click |
| Go back | Backspace | B | |
| Change a rule | Left and right | D-pad left and right | Click forward, right-click back |

MAP, and each map in its list, shows that map's picture (its `MapImage`)
beside the menu. A map with a picture of it from above (`MapTopDown`) has a
TOP-DOWN VIEW line under the list, which anyone can open: it fills the
screen until a click or back. Everyone sees the same lobby, and only the host and admins
can change the map and the rules. On a server with neither in it, anyone
can.

**From the main menu** (docs/HUB.md), ZOMBIES has a page of its own, in this
look: FIND A MATCH (pick a map, and you are sent to an official match on it
that is still under round 6, or to a new lobby if there is none), the server
browser, and CUSTOM GAME. A party goes in together ([HUB.md](HUB.md#parties)).
- **Custom:** whoever made it is the host, and the lobby is theirs.
- **Official:** nobody is. The map is the one that was picked and cannot be
  changed in the lobby, the rules are the usual ones and only to be read, up to four play, and half of those
  here ready is enough. Past round 5 (`sv_zombies_late_round`) nobody new is
  sent to it; after game over it is open again.

**Readying up.** Everyone picks READY UP when they're set. Once at least
three in four are ready (`sv_zombies_ready_share`, 0.75), counting the
companion soldiers that will come in as ready, a countdown runs
(`sv_zombies_countdown`, 10 seconds), and at 0 everyone in the server goes
in together. At least one real player has to be ready: soldiers alone never
start it.

| Here | Ready needed |
|---|---|
| 1 player | 1, and the game starts at once (no countdown) |
| 1 player + soldiers | 1, then the countdown |
| 2 players | 2 |
| 3 players | 3 |
| 4 players | 3 |
| 2 players + 2 soldiers | 1 player (with the soldiers, 3 of 4) |

Someone cancelling, or joining, so that too few are ready calls the
countdown off. The start brings up the map's loading screen for everyone
(its picture and a bar along the bottom) and puts everyone in behind it;
another map is loaded first. If it can't load, everyone is told, and readies
up again. A player who joins after the start gets the usual join screen and
comes in when the next round starts. Once the game is under way, the main
menu is the usual one again.

**Custom rules:**

| Category | Rule | Cvar | Default |
|---|---|---|---|
| **The Game** | Starting Round | `sv_zombies_start_round` | 1 |
|  | Starting Points | `sv_zombies_start_points` | 500 |
|  | Power | `sv_zombies_power_start` | find the switch |
|  | Movement Tricks | `mv_tricks` | on (README, Movement tricks) |
|  | Time Between Rounds | `sv_zombies_break` | 12 s |
| **Zombies** | Zombie Health | `sv_zombies_health` | x1 |
|  | Zombies At Once | `sv_zombies_max_alive` | 24 |
|  | Hidden Spawns | `sv_zombies_hidden_spawns` | on |
|  | Slow Motion | `sv_zombies_last_slowmo` | on |
|  | Special Rounds | `sv_zombies_specials` | on |
| **Players** | Card Machines | `sv_zombies_cards` | any number of pulls a round ([CARDS.md](CARDS.md)) |
|  | Health Regeneration | `sv_zombies_regen` | on |
|  | Last Stand | `sv_zombies_laststand` | on |
|  | Bleed-Out Time | `sv_zombies_bleedout` | 30 s |
|  | Revive Time | `sv_zombies_revive_time` | 3 s |
|  | Character Voices | `sv_zombies_voices` | on |
| **Soldiers** | Companion Soldiers | `sv_zombies_bot` | none (0-4; the console takes up to 8) |
|  | Soldier Leaves The Last Zombie | `sv_zombies_bot_spare_last` | on |
|  | Soldiers Play On | `sv_zombies_bot_carry_on` | on |
|  | Soldiers as the Four | `sv_zombies_bot_characters` | on |

A rule's category is its `group` in the mode's `RULES` (`Gamemodes/Zombies`):
the lobby makes a page for each name it finds there, in that order. A page
too long for the screen (the Mystery Crate, with many guns) scrolls.

The lobby steps each rule through a set list of values. The console sets
any value, and the lobby shows that value too. RESET TO DEFAULTS puts every
rule back. `sv_zombies_lobby 0` turns the lobby off: the game starts as soon
as someone joins, as it used to. From the console:

```
gamemode Zombies
```

It plays on the current map if that map has zombie spawns, else it loads
`sv_zombies_map` (**Zombies_Depot**, the pack's own), then waits in the
lobby. The pack ships OFF: nothing loads until it's chosen. On the main menu's
**Packs** page the host installs Zombies, picks a map and presses Start (or
`pack_load Zombies`). For testing in Studio, tick Dev Tools' Autoload on
the pack: installed at Play, the server starts Zombies on its own, loading
Zombies_Depot if the start map has no zombie spawns (its PackInfo's
`Gamemode`; `mp_packmode 0` keeps Custom).

**Zombies_Depot is an engine example** (its `OnlyFor` attribute is
`"examples"`): only the players in `OnlyFor.EXAMPLES` see it in the lobby,
and it is loaded only while one of them is in the server. Without them,
Zombies plays the first map with zombie spawns that someone here may play.
Take the attribute off to open it to everyone (docs/PACKS.md, Only for some
players).

## How a game goes

- **Rounds.** A short break, then a round: a number of zombies (more each
  round, half again for each extra player), a few on the map at a time
  (`sv_zombies_max_alive`, 24). When the last one dies the round is over and
  the next break begins. Walkers only through round 5
  (`sv_zombies_runners_after`), then runners -- about a third on round 6,
  more each round, all of them by round 11 -- and sprinters only after
  round 6 (`sv_zombies_sprinters_after`): a few on round 7, more on round
  8, about a third of them from round 9. Health follows Call of Duty's curve -- 150 on round 1,
  100 more a round to 950 on round 9, then `950 * 1.1^(round - 9) - 10`
  (1035 on round 10, 2700 on round 20, 7020 on round 30) -- in full by
  default (`sv_zombies_health` 1), which is what the weapons are balanced
  for (Weapon balance, below); 0.5 halves it (75 on round 1, 125 on round 2). Each
  number is a setting (below), with an optional cap. A zombie's legs and arms take full
  damage, as in Call of Duty (CS's legs take 0.75); a headshot is still 4x.
- **Their faces** are long dead, and their **eyes glow** amber, in the dark
  too (an ice zombie's blue), until they die. The pictures are
  `assets/faces`, their ids in `GlacierModules/FaceImages` (docs/NPC.md, A
  face of your own).
- **The last zombie.** When the round has none left to come and one left
  standing, that one glows orange for everyone, seen through walls. Past
  round 10 (`sv_zombies_last_sprint_after`) it also runs flat out
  (`sv_zombies_last_speed`, 22). A crawler stays crawling, but glows. Killed
  by a player or a soldier, it falls in slow motion (`sv_zombies_last_slowmo`),
  longer on a special round.
- **Special rounds.** Every few rounds, a round of something else
  (`Gamemodes/Zombies/Specials`; `sv_zombies_specials`, and the lobby's
  Special Rounds, turn them off). The default is the **Ice Round**:
  - the first falls on round 5, 6 or 7, then one every 4 to 6 rounds (a
    game started later has its first a few rounds in);
  - **ice zombies**: pale blue ice from head to foot, cold air coming off
    them. They **walk, but fast** (13-15 studs a second, a runner's pace),
    and they are **brittle**: a tenth of the round's usual health (at
    least 40: 55 on round 5, about 100 on round 10, 270 on round 20). Hits
    throw ice, not blood;
  - 6 per player the first time, 2 more each time after (up to 16), coming
    in quicker than usual (0.6 s apart);
  - they **shatter like glass** when they die: shards of every part, thrown
    the way the shot went, with the sound of breaking glass -- no body, no
    pool;
  - **the last one drops a Full Reload**, whatever killed it (out of reach,
    it drifts over to its killer);
  - the round is announced by name, the round counter turns ice blue while
    it lasts, and the world goes cold: a blue tint, strong as it starts,
    settling to a chill, gone when the round is;
  - **a dense freezing fog rolls in** as it starts (over 12 seconds) and back
    out after it (9): pale blue and close, with banks of mist drifting along
    the floor (a special round's `weather`, `Glacier.SetWeather`; Options,
    Advanced, World: Ground fog turns the mist off on your screen).

  The round still counts: the round after is one higher, and back to the
  usual zombies. Add your own in Specials' `ROUNDS`: a name, the NPC kind
  its zombies are (any kind -- one of any shape made in Dev Tools, a hound
  with its own run and bite), when it comes, how many, their health, what
  the last one leaves, its colours. Several are taken in turn.
- **Melee** (V, R3 on a controller) does 150 here, so at the default
  health a zombie dies to one swing on round 1, two on round 2, three on
  round 3 (at x0.5: one on rounds 1 and 2, two on rounds 3 to 5).
- **The round** is shown bottom left: rounds one to five as tally marks,
  the fifth struck through the other four, then the number. A new round
  blinks it white a few times before it settles back to red, with the
  round's sound.
- **Crawlers.** Shoot a zombie's legs enough (40% of its health taken in
  them, `sv_zombies_crawler_legs`) or catch it in a blast it lives through
  (half the time, `sv_zombies_crawler_blast`), and its legs are gone: it
  drops face down and drags itself at you at 4 studs a second
  (`sv_zombies_crawler_speed`), with your prone animations, blood under
  its hips. It still bites, and it still climbs in at a window. Keep the
  last one of a round crawling about while you go shopping, as you would
  in the classics. `sv_zombies_crawlers` 0 turns them off.
- **Going down.** With a teammate (another player, or the companion below),
  a lethal hit puts you **down** instead: you lie on your back with your
  gun and crawl, the zombies leave you be, and you lose your perks. A red
  cross over you shows your teammates where you are, through walls. One of
  them holding use on you for `sv_zombies_revive_time` (3 s) gets you up.
  Nobody in `sv_zombies_bleedout` (30 s) and you bleed out. While someone
  is reviving you (holding use on you, or the companion at it) the
  bleed-out **waits**, and you see who it is with their progress in green;
  if they stop it goes on from where it was. Once you're up, zombies leave
  you be for `sv_zombies_revive_grace` (2 s) -- no chasing, no biting, no
  swipes through a window -- so you can get out of the crowd. While down you can't use
  anything. **No friendly fire**: teammates' rounds, knives and grenades
  don't hurt you (`mp_friendlyfire`).
- **Out.** Bled out, or killed with nobody to get you up (alone), you are
  out until the next round starts, when everyone out comes back. Second
  Wind sends you back as your double to revive yourself, even alone (see
  Second Wind, below). Out, you watch the others (the engine's spectating: the
  mouse buttons or the bumpers switch who, Space or A the view), the
  companion soldiers among them. When nobody is left on their feet --
  players and soldiers alike -- the game is over: after a few seconds it
  starts again from round 1, with the map reset (boards up, doors shut,
  power off) and everyone's points and perks gone. A soldier on its feet
  gets a downed player up, and with every player out it plays on while you
  watch it, and you're all back at the next round (Soldiers Play On,
  `sv_zombies_bot_carry_on`; off, the game ends with the last player). It
  then finishes the round's last zombie itself.
- **Health comes back** a few seconds after you were last hurt
  (`sv_zombies_regen`).
- **Switching guns.** Q (Triangle on a controller, Y on an Xbox one) goes
  round your guns in order: first, second, the third if you have Third Hand,
  and back to the first. Put away a shield and you have the gun you had before
  it.
- **Pausing.** With every player's pause menu up, the game slows down and
  stops: zombies, bleeding out, power-ups, the crate, the break between
  rounds. It goes on as soon as any one of you resumes. Alone, that is just
  pausing. The menu says GAME PAUSED, or how many of you are ("1 OF 3
  PAUSED"). Someone who is out and watching counts too. `sv_pause_all 0` turns
  it off.
- **Grenades.** You start each life with two dev nades (G throws one),
  topped up to two at each break.
- **Game over** slows down as the last of you falls, then shows everyone the end screen: GAME OVER, the rounds you
  survived, and every player's and soldier's tally -- points earned, kills,
  headshots, downs, revives -- best score first, your own row lit. Under it,
  the best round on this map, kept in the host's world save, with NEW BEST
  when you beat it. It goes when the lobby (or the next game) comes up.

## The four

Every player is one of four characters (`Gamemodes/Zombies/Cast`), the
first four players each a different one, a fifth sharing. Your character's
name is beside your points, and theirs is in the list over it. Four
countries, and every cliche about each played for laughs -- with no
swearing: each curses the clean way where they're from. None of them knows what's really going on. They
found themselves here, and they're here to fight their way out.

| | From | Who | How they talk |
|---|---|---|---|
| **Einar** Grimstad | the US (Minnesota) | Hunting guide, Norwegian grandpa | Few words, all dry. Guns, football, hotdish, freedom, strong coffee, no idea what a metre is. "Uff da", "ope". Calls Gerrit "Professor" |
| **Maude** "Mad Maude" Rafferty | Australia | Stunt pilot, flying circus | Loud, cocky, counts her kills, a flamin' this and a crikey that. Drop bears, beer, a barbie. "Yank"/"Cowboy", "Big Fella", "Clogs" |
| **Horst** "Der Bär" Pfefferkorn | Germany (Bavaria) | Circus strongman | Gentle giant: polite even to zombies, always hungry, a stickler for order and being on time, announces his jokes. Beer, sausage, Mutti and Oma. Curses in German ("So ein Mist!", "Donnerwetter!") |
| **Gerrit** Hoogendijk | the Netherlands | Optics engineer at Helderlicht (made up), Eindhoven | Builds chip-printing machines. Tall, blunt, precise, careful with every cent; bikes, cheese, liquorice, rain. Explains everything with science. Curses in Dutch ("Potverdorie!", "sukkel") |

**They talk** (`Gamemodes/Zombies/Voice`, lines in `Lines`): as subtitles
for now, the speaker's name in their colour, seen by anyone within 100
studs. When it happens to them:

- **perks**: a taste as it goes down -- bitter, gross, amazing -- a burp, a
  roar (Iron Hide). Each perk its own line, or a general reaction;
- **the Mystery Crate**: what they make of what came out (something strange,
  a rare one, or junk) and the crate moving on;
- the Upgrader, wall guns, doors, the power, traps, the teleporter,
  each power-up, the easter egg ("did that just glow?");
- the round starting (who they are, the first round of a game; the Ice
  Round has its own), the round over, the last zombie, a crawler;
- kills now and then: headshots, melee, three at once;
- badly hurt, going down, the nearest teammate calling it ("Horst's down!"),
  the revive and the thanks;
- no points for something; game over; an idle thought in a break.

**The soldiers too**: a companion soldier (The companion, below) becomes
one of the four no player is -- the players always come first. With two
players and two soldiers, everyone is someone; with four players, the
soldiers keep their own names (one who is a friend of yours does anyway). A player who joins later, or asks for a
character (`zombies_character`), takes it from the soldier who had it, and
that soldier takes another nobody is, or goes back to its own name. A
soldier who is one is called it, behind the crew's tag ("[GLCR] Einar"),
in the character's colour, over its head, on the points and in chat, and
talks like a player: its kills, buys, perks, doors, power-ups, going down,
reviving and being revived, and banter with you (and with another soldier,
when a player is near enough to hear). Its chat lines about those it then
leaves to the voice. `sv_zombies_bot_characters 0` (the lobby's Soldiers as
the Four) keeps them soldiers.

**Banter**: two of them close together (22 studs), nothing near them,
everyone quiet: now and then a little exchange between those two, line by
line. Each pair has its own.

**Kept natural**: lines are dealt like cards, so every line of a moment is
said once, shuffled, before any comes round again, and never the same one twice
running. Each moment has a chance and a cooldown per speaker: a kill gets a
word about one in eight, at most every 30 seconds; a perk always. Small talk
waits for everyone to have been quiet 7 seconds; nobody starts a line
mid-line unless it matters (going down, a perk, the crate). Banter is at most
every 100 seconds, the same two not again for 5 minutes. All of it is at the
top of `Voice` (`MOMENTS`, the `BANTER_` numbers).

**No swearing**: every line is clean, so nothing gets flagged. Each of
them curses the way their country does it politely: Maude's flamin',
crikey, strewth and mongrel; Einar's dagnabbit, heck and jeez Louise;
Horst's Mist, Donnerwetter and ach du meine Güte; Gerrit's potverdorie,
verdorie, tjonge and sukkel. `tools/test_zombies_lines.lua` fails on any
line with a swear in it (`Gamemodes/Zombies/Bleep` has the list, English,
German, Dutch and a few more), and a swear that slips into a line of your
own shows as `#@$%` all the same.

**Recordings**: a line can be text (`"Down you go."`) or text and its
audio (`{ text = "Down you go.", sound = 1234567890 }`). One with a sound
plays it from the speaker's body (your own in your ears; a soldier's from
its own), with the subtitle as ever. Add them line by line in `Lines`; the
rest stay subtitles. The first batch is in: every character's intro, kill
and three-at-once lines (57: Maude's second intro, her "Cop that!" kill
and her "Flamin' ripper!" were reworded clean, and wait for new takes).
They're played well over the rest: your own a little louder still, a
teammate's full up to 24 studs and fading gently out to 160. While one
plays -- yours, or one said near you -- the rest of the game's sound dips
(the engine's `Sounds.Duck`) and comes back after. Settings > Audio:
Voices (`snd_voices`) sets how loud they are; Quieter under voices
(`snd_voice_ducking`, on) turns the dip on and off, and How quiet
(`snd_voice_duck`, 50%; Advanced) how low the rest goes.

**Your own lines**: each moment is a list per character in `Lines`, `{name}`
standing for a teammate's name where there is one (downs and revives). The
test checks every character has every moment.

`zombies_character einar|maude|horst|gerrit` is yours (whoever had them takes
yours). `sv_zombies_voices 0` (the lobby's Character Voices) keeps them quiet.

## The companion

With `sv_zombies_bot` set to a number (Companion Soldiers in the lobby; 0,
none, by default), that many soldiers come in at the first break, however
many players there are. Each plays as another player would, starting with `sv_zombies_start_points` and the
starting pistol. It's the NPC kind `zombies_survivor` (dress it in Dev
Tools' NPCs tab). Each has its own name behind the crew's tag, `[GLCR]`
(Glacier; `sv_zombies_bot_tag`), "[GLCR] Voss", "[GLCR] Harlow", and its own
colour: over its head the tag is in Glacier's blue and the name in its
colour; in chat and on the points the tag is blue and the name its own colour. One back from
bleeding out keeps its name and colour. `sv_zombies_bot_name` set names
them all that instead ("[GLCR] Soldier", "[GLCR] Soldier 2").

**A friend first:** while somebody playing has a friend who is offline, a
soldier is them: their name behind "[BOT]" ("[BOT] Frostbyte"), so nobody
takes what it says for theirs, in their own avatar. It keeps that name
whichever of the four it talks as. If the friend comes in, it is somebody else
from the next break, with its points kept. `sv_bot_friends 0`, or a
`sv_zombies_bot_name`, and none are ([HUB.md](HUB.md#friends)).

- **Fights** on its own: it sees, shoots, and backs off zombies that get
  close, away from all of them rather than the one in front. Your rounds
  and its don't hurt each other. And it fights like one of you:
  - **your back first**: of the zombies it can see, one on you comes before
    the nearest -- above all one on you while you're down;
  - **the knife** for one on top of it (your knife's 150, a melee kill's
    points), the zombie shoved back a step;
  - **swap or reload**: its magazine dry, it weighs it up. With time to
    reload before a zombie gets to it, it reloads. Without, it draws the gun
    it carries (the one it had before its last wall buy) -- if that can do
    some harm: a starting pistol against a round 20 zombie can't, so it
    reloads and backs away instead. It goes back to its own gun as soon as
    there's room to, and reloads early, nearly out, while they're far off;
  - **topped up** when it's quiet, before the next lot come;
  - **grenades**, two a round as yours: into a crowd of four or more, 10 to
    38 studs off, never near you (and its blast never hurts you);
  - **sharper as the rounds go up**: more in the head (35% on round 1, 65%
    by round 25) and a steadier aim. It's tougher than you:
  250 health (`sv_zombies_bot_health`), 400 with Iron Hide, and it heals
  when unhurt for a few seconds, as you do.
- **Earns points** as you do: hits, kills (head and melee bonuses), and
  boards it puts back. Its points show under yours.
- **Takes power-ups** as you do, by walking into them, and goes for one
  lying within 60 studs that it can get to ("Grabbing it!") once nothing
  is on it. While it leaves each round's last zombie to you
  (`sv_zombies_bot_spare_last`), it leaves **Blast** alone -- it would kill
  that zombie and end the round before you choose to.
- **Spends them** while it's quiet -- or in a fight with no zombie within 20
  studs, firing on the way and breaking off if one gets within 6 -- keeping
  250 back, in this order:
  1. the best gun on a wall it can afford that beats its own by 15% or more,
     judged by how good it is, not by its price. The gun it had goes on its
     body, slung on its back or holstered on its hip, as yours would (one
     kept)
  2. Iron Hide, once there's power
  3. **a door that's due**: it opens the map up as the rounds go, so it
     isn't cornered in the first room. One door open by round 2, two by
     round 4, three by round 6 and so on, counting the ones you open. Behind
     that, it buys the next door (one onto somewhere new, nearest what it
     wants) before anything below, down to its last point, and saves for it
     if it's short
  4. **its gun upgraded** at the upgrade machine, wherever on the map it is,
     as you would (5000, or the machine's Cost): it says "Upgrading my
     Glock.", waits by the machine while it works, and comes away with the
     better gun ("Got the Glock Mk II!"). A gun that's already upgraded it
     keeps. From round 6 on it **saves up** for this, rather than spending
     on the perks below ("Saving up to upgrade my gun."); a better gun off
     the wall still comes first, and then it upgrades that one
  5. the other perks, once there's power (Second Wind, Quickhands, Rapid
     Round, Fleet Foot)
  6. the power switch, wherever it is, when perks or the upgrade machine
     need it and the power is off
  7. a door, when one is in the way of something it wants and has the
     points for (the shut door nearest that thing), or, from round 2, when
     there's nothing left it can get to that it wants
  8. boards, last: its zone's windows with boards down, a few at a time
     with a rest between, while boards still pay this round

  **How it judges a gun:** the damage it keeps up through a magazine and
  a reload, at the pace the soldier fires, times the share of the time
  spent firing rather than reloading. So a gun that hits hard but mostly
  reloads is poor. The Base pack's, best first: Negev ~122, AK-47 ~87,
  Glock ~45, M4A1 ~40, USP ~36, Hellock ~9, Flintlock ~5. Starting with the
  Glock, it saves for the AK-47 or the Negev.

  **Overrun** (four or more zombies within 14 studs) with a shut door within
  30 studs that it can pay for, it opens that and gets out through it ("Too
  many! Getting this door open!").

  It shops within 90 studs of its zone (doors, the power switch and the
  upgrade machine anywhere). It
  works out whether it can get to each thing with the doors as they are
  (again whenever a door opens), and gives up for a minute on anything it
  can't reach in 25 s.
- **Leaves the last zombie of each round to you** (`sv_zombies_bot_spare_last`):
  it won't shoot it or turn on it, and steps out of its way when it gets
  close, so you can finish it or keep it about while you get ready. It
  says so in chat when it starts ("Last one's yours."). If you're down,
  it does what it has to.
- **Knife it to ask.** Knife a gun on the wall, a perk machine or a shut
  door and the soldier gets tempted, quietly. After 3 to 6 knifes (a random
  number per item that it doesn't tell you) it says in chat "Alright, I'll
  get the M4A1." and buys it first thing when it's quiet. That
  comes before its own shopping, and it spends down to its last point,
  reserve and all. Short of points, it says how many it needs and saves up
  for two minutes. A minute without another knife and the count starts
  over. A gun worse than the one it has takes more talking into, up to
  2.5 times the knifes (8 to 15 for a Flintlock or Hellock over a Glock),
  and it gives in with "Fine, the Flintlock, if you say so." It tells
  you if it can't use the thing (Third Hand), already has it, needs the
  power first, or can't get to it. A gun you asked for it keeps: it won't
  swap it back for the better one it had.
- **Goes down as you do**, onto its back, and **keeps shooting** the zombies
  it can see from there until someone gets it up or it bleeds out.
- **Gets you up** when you're down ("Hold on, Alex!"). **One soldier goes to
  each of you**, the nearest that can be there in time; the rest keep
  fighting, and with no player on their feet one always does. Nobody goes
  to someone a player is already getting up. It fires on the way there. It
  won't walk into a crowd: with more than two or three zombies round you (one, if
  it's the last on its feet) it shoots them off you first, from 20 studs
  ("Clearing them off you first!"), and it takes more of a chance when you
  have little time left. It kneels beside you, not on top of you, and one
  within 5.5 studs makes it fight first; it then carries on where it got to
  rather than starting over.
- **Holds a zone each round.** At the start of every round each soldier
  picks an open part of the map (a `Zone`, from the windows' Zone
  attribute) and keeps to it: it strolls about between that zone's
  windows, boards them, and shops from there. The crew spread out, one to
  a zone where there are enough to go round, in areas not far from you,
  at random each round; it says
  which ("I'll hold the Yard.") when there was a choice. A zone it can't
  get to (a door shut) it swaps for another. Someone down, and it still
  comes running. On a map with no windows it keeps near you instead,
  never in your face: 6 studs off (out to 12), stepping back if you walk
  up to it.
- **Down itself**, you get it up: hold use on it. Bled out, it comes back
  at the next break with its points, the pistol, and no perks.
- **Leaves** at the next break if `sv_zombies_bot` is turned down (the
  last ones go first). Turned up, more come in at the next break.
- **More of them:** any `zombies_survivor` spawned on the map while Zombies
  runs (by hand, a spawner, `npc_spawn zombies_survivor`) joins the crew
  within two seconds ("Reporting in."). Each one has its own name and
  colour, points, perks, gun and knife-to-ask, with its
  name over its head and its points on the HUD. They revive you and each
  other, and each keeps near the nearest of you. Knifing a buyable tempts
  the nearest of them. One spawned by hand that dies is gone; the mode's
  own comes back next round. A new game (everyone down) clears the crew.
- **Talks in chat**, as a teammate would: its name in red, after a moment
  (as long as it takes to say it, never on the instant). It only speaks
  when it's about to do something ("Going for the AK-47.", "Getting Iron
  Hide.", "Opening the way to the Lake.", "I'll get the power on.", "Up you
  get.") or to say why it can't ("Need 1400 for the AK-47, saving up.").
  It doesn't repeat itself about the same thing within a minute and a half.

## Points

| For | Points |
|---|---|
| Starting | 500 (`sv_zombies_start_points`) |
| A hit on a zombie | 10 (once per shot for each zombie it hits: a shotgun's pellets in one zombie pay once, a round through three pays three times) |
| A kill | 50 |
| A kill in the head | 100 |
| A kill with a melee | 130 |
| A board put back | 10 (500 a round at most) |

The HUD counts the rounds as World at War does: marks scratched in blood
bottom left, five and five more, then figures from eleven. The first comes
up in the middle of the screen under "Round" and goes down to its corner;
after that the count goes white and back as a round is survived, and blinks
as the next begins. Only a special round is announced by name.

It shows your points bottom right in a splash of blood, and everyone else's above yours,
a row each, every name in its colour (a soldier's tag in Glacier's blue,
its name in its own colour; red while down, grey while out). Every gain
bursts off the score it went to -- yours and each teammate's, as in Call
of Duty's zombies: out to the left in a little arc, swelling as it leaves
and shrinking as it fades, bigger and brighter the more it is (a hundred
and up glows orange); a spend drops away in red. Everyone
else's name floats over their head, as in Call of Duty's zombies, in a
colour of their own (white, blue, yellow, green, by the order they're in
the game), and the companion's in grey. Names show through walls (up to 160
studs) so you can find each other, and turn red while someone is down. Hold Tab and
the scoreboard ranks everyone by points, with kills and downs beside them.

## What to spend them on

Buying is a hold: a quarter of a second on the use key (E, or X on a controller; the
Upgrader, traps and the teleporter take 0.4),
a bar filling under the prompt, so nobody spends 3000 points by brushing a
key.

- **Wall buys.** A gun on the wall: hold use to buy it, or ammo for it once you
  carry it (half the price). You carry two guns. Buying a third replaces
  the one in your hands (Third Hand lets you carry three).
  **Ammo for an upgraded gun:** if what you carry is the wall's gun
  upgraded (by the Upgrader, the crate, or into another weapon, like the
  Flintlock into the Hellock), the wall sells you its ammo and your gun
  stays upgraded. That costs `sv_zombies_upgraded_ammo_cost` (4500), or the
  wall's own `UpgradedAmmoCost`. A companion soldier with the upgraded gun
  doesn't buy the plain one either.
- **Trip mines.** A wall buy whose `Weapon` is `TripMines` (1000 on the
  Depot's Platform). Two, filled up every round until you are out; d-pad right
  or B sets one down where you look (THE D-PAD, below).
- **Doors.** A door opens the way into another area. Its zombie spawns and
  windows only come alive once it is open.
- **Perks**, from a machine, once the power is on. Four at most; going
  down loses them.

| Perk | Cost | Does |
|---|---|---|
| Iron Hide | 2500 | 250 health instead of 100 |
| Quickhands | 3000 | reload twice as fast (the engine's `ReloadSpeed` attribute) |
| Rapid Round | 2000 | fire a third faster (a class bonus) |
| Fleet Foot | 2000 | run faster (`MoveScale`), and sprint twice as long (`SprintTime`) |
| Third Hand | 4000 | carry a third gun |
| Second Wind | 1500 | when you go down, you come back as your double to revive yourself (once) |

**Second Wind.** Go down with it -- alone too: with it you go down rather
than die -- and you are up again at once as your double, tinted blue, a
short run away (in sight of where you fell, with no zombie near), with
the starting pistol and grenades, no other perks and your points as they
are. Your body stays lying where you fell, a blue cross over it. Get back
to it and revive it (hold use, as on a teammate) -- or a teammate or a
soldier can -- before the time runs out (`sv_zombies_secondwind_time`, 45
s; REVIVE YOURSELF counts it down at the bottom), and you are back in your
body where it lay, with your guns and rounds as you had them, your other
perks and full health. Second Wind is spent. Out of time, or killed as
your double, and you are out until the next round. While you are the
double you count as on your feet. (The soldiers' Second Wind is the plain
kind: up again where they fell.)

- **The power switch.** Thrown once (hold use). The perk machines start
  working and the map's `ZombieLight`s come on. On a map with no switch,
  the power is on from the start.
- **The Mystery Crate** (950). Hold use: its lid opens and guns rise out of
  it, one after another, slower and slower, then it settles on one, which
  floats there and sinks slowly back in while you can take it. Idle, it
  shows nothing. It never gives a gun you already have or a melee
  weapon. The guns in it are the host's choice in the lobby (MYSTERY
  CRATE), starting from the pack's Loot. With UPGRADED WEAPONS on, each
  gun's upgrade can come out too, a quarter as often as the gun itself.
  That's another weapon where Loot names one (the Flintlock's is the
  Hellock), or the gun made better (Mk II). A gun that another one upgrades
  into, like the Hellock, comes out only that way. You have 10 seconds to take it, and only you
  can. It's at one place at a time, with a beam of light up into the sky
  to find it by. After 4 goes it may move on (a 1 in 4 chance each go):
  your points come back, it vanishes, and it turns up at another of its
  places, beam and all.
- **Special weapons** come only from the Mystery Crate, less often than
  a gun (`crate.specials`, a quarter as often), and you carry one at a time
  (the crate won't give you another while you have one). Two come with the
  pack, made when a game starts from guns the Base pack has, so they look
  like them:
  - **Arc Pistol** (from the USP): a hit for 1200 sends lightning jumping
    on to the next zombie in sight, and the next -- eight jumps, 16 studs
    each, none weaker than the first. Every zombie it strikes is shocked:
    it stands crackling in place for 2.5 seconds, can't swipe or tear
    boards, and burns for 3 seconds at 35% of its full health a second (or
    400, whichever is more) -- whatever the round, it doesn't get up. Six
    shots a magazine, 42 spare.
  - **Gale Cannon** (from the M4A1): no bullet -- a cone of force 28 degrees
    either side, 24 studs long, that hits everything in it for 1500 (less at
    the far end) and launches it: the dead fly as bodies, and the ones that
    live sail through the air, land, and stagger before they come back.

  Make your own in Dev Tools (Special weapons, below), or give any gun
  module `special = true`. What a special weapon can do is the engine's
  (`chain`, `blast`, `shock`, or a `projectile` with an explosion for a
  splash on impact): see docs/BULLETS.md, Special weapons. The Upgrader takes them
  too (Arc Pistol Mk II keeps its lightning).
- **Each map its own crate.** Loot's `crate.maps` gives a map a list of its
  own, used instead of `crate.weapons` on that map (Dev Tools: pick the map
  above the crate's gun list).
- **The knife.** Loot's `knife.default` is the knife everyone starts each
  life with (a melee weapon's module name: its model, swing and
  `meleeDamage` on the quick melee; blank, the engine's `sv_melee_knife`;
  the pack ships with the Bayonet),
  and `knife.maps` a map's own over that. Dev Tools: Hooks > Zombies >
  Knife. **A knife on a wall buy** (a wall buy whose `Weapon` is a melee
  weapon) changes yours instead of taking a gun slot -- no ammo to buy --
  until you are out; you start the next life with the map's again.
- **The starting weapon.** Loot's `start.default` is the gun everyone (and
  every companion soldier) starts each life with: **M1911** as shipped. It
  can be a gun's module name or several with commas, and the first one
  installed is used. `start.maps` gives a map its own over that. If none of
  them is installed, `sv_zombies_start_weapon` (glock, USP) is used.
  Dev Tools: Hooks > Zombies > Starting weapon, which also says whether
  each one is installed. The starting pistol of your own Zombies class
  (`sv_zombies_class`, docs/HUB.md) goes before it.
- **The Upgrader** (5000, needs the power). On the Depot it is in the room
  the teleporter goes to, and nowhere else. Hold use with a gun in your
  hands: the gun slides into it, it works on it for 4 seconds, and the
  upgraded gun slides back out and waits there. **Take it within 30
  seconds** (use), or it's gone; only you can. It goes back in the slot it
  came from if that's still empty, full. Sent back by the teleporter with a
  gun still in it, you have it in your hands, upgraded. Upgraded means one of two things:
  - **Another weapon**, if Loot names one for that gun (`to`).
  - **The same gun, better**: by default twice the damage, half as big
    again a magazine, twice the reserve, twice a launcher's blast, a
    tenth faster, reloads 15% quicker, named "Mk II".

  An upgraded gun can't be upgraded again. The Flintlock becomes the Hellock
  (Loot: `flintlock = { to = "hellock" }`).

  **It comes back as you set it up** (your GUNSMITH preset for that gun) and
  in the **Obsidian camo** over your own: black volcanic glass with glowing
  cracks in it, light running along them, **in a colour rolled for each
  upgrade**: red, purple, green, yellow, blue or orange (the pack's
  `Camos/Obsidian`). The gun slides out of the machine in that colour, a
  light of it over it, and keeps it. It is a **hidden** camo: never in the
  gunsmith, only on upgraded guns (or from the mod menu), and it stays on --
  the gunsmith can't swap it. Its muzzle flash and tracers are in its colour
  too (the engine's `fxColor`). Every upgraded gun wears it: the crate's, and
  your soldiers'. Loot's `upgrade.camo` names another (`"Obsidian_Red"`:
  always red; `"Upgraded"`: the orange hex grid on violet; `""`: none), and a
  gun's own entry can say its own
  (`flintlock = { to = "hellock", camo = "Gold" }`). The copy is made with the
  engine's `Glacier.DeriveWeapon` the first time, and looks like the gun it
  came from.

  **Its shot:** an upgraded gun fires with the upgraded sound,
  10998895498, heard by you and everyone near: the pack's sound key
  `fire_upgraded` (in its `Sounds` module), Loot's `upgrade.sound`. Unless
  another is given: the gun's own `sound` in Loot's `upgrade.weapons` (Dev
  Tools, Hooks: Zombies, Upgrader: its shot), or a `FireUpgraded` in its
  weapon module (`{ id = ..., netKey = ... }`; Dev Tools' Weapons tab lists
  it with the gun's other sounds) --
  each a sound key, or an id (you hear an id; everyone else hears
  `fire_upgraded`, unless it is made a key, as Dev Tools does). A gun that
  becomes another weapon fires as that weapon does.

### Traps

A **trap** is a handle on a wall (`ZombieTrap`) and the floor it covers:
trigger zones (the engine's `Trigger` parts, invisible in play) with the
same `Trap` name. Hold use on the handle and pay (1000; needs the power):
for 25 seconds every zombie that walks into a zone dies -- nobody's kill,
no points, as in the classics -- and a player or a soldier in one takes 40
a second. Then it rests for 60 seconds. Electric ones throw sparks and blue
light over their zones while they run; `Kind` "fire" throws flames.
Everything is an attribute on the handle (`Cost`, `Duration`, `Cooldown`,
`Power`, `HurtPerSecond`, `Kind`). A zone is any trigger: put down more
than one with the same `Trap` name for a longer stretch.

The Depot's is in the yard: the zone is the lane from the start's door to
the roundhouse door, over a metal grate, and the handle is on the wall
beside it.

### The teleporter

A **teleporter** is a pad (`ZombieTeleporter`) and three things with the
same `Teleporter` name: a **mainframe** (`ZombieMainframe`) where it's
linked, where it **sends you** (`ZombieTeleportDest`, facing the way it
faces; more than one and you spread over them), and the **scene's
camera** (`ZombieTeleportCamera`).

1. **Link it.** With the power on, hold use on the pad: you have
   `LinkTime` (30) seconds to reach the mainframe and hold use there. The
   time left counts down on everyone's screen and over the mainframe itself
   (through walls, red for the last five seconds). Miss it and the link
   times out -- try again. (A teleporter with no mainframe
   starts linked.) Each trip spends the link: link it again before the
   next (`Relink`, on; off, it stays linked for the game).
2. **Go.** Hold use on the pad -- it's free (a map can set a `Cost`). It
   warms up for 3 seconds: everyone standing on it (within `Radius`, 6
   studs) goes. While it warms up the players on the pad are **sheltered**:
   nothing hurts them, and while someone else is still out there (a player
   off the pad, a soldier) the zombies leave them be and go for the others.
   With everyone on the pad, the zombies come for it -- and any zombie that
   reaches the pad burns up, as in a trap (nobody's kill, no points). The screen
   flashes white and everyone going sees the scene -- the view from the
   camera part, out of its front, for `SceneTime` (2.5 s) -- while they're
   moved; then they're there. Set the camera up to look at something worth
   seeing.
3. **Back.** After `Duration` (25 s) another flash and a short look, and
   they're back **at the spawn** (the pad, on a map with no spawn points),
   sheltered the same way for `ShelterTime` (3 s) to find their feet. It
   rests for `Cooldown` (60 s).

`Reward` "powerup" leaves a power-up waiting where you arrive. On the
Depot, the pad is on the turntable in the middle of the roundhouse and the
mainframe up on the lake's far shore (40 seconds to get there), so open the
lake door first. It sends you to a sealed room off the map for 35 seconds,
where the **Upgrader** is.

**The soldiers use it too**, when the only way to an Upgrader is by
teleporter. One that wants its gun upgraded and has the points goes to the
pad, links it, runs to the mainframe and back, and goes; there it upgrades
its gun (they take turns at the machine) and is sent back with everyone
else. Any soldier with the points gets on as you go, if it can be there
before it goes, and one that starts a trip says so, so you can get on with
it. **A link you made is left for you** for a minute and a half. They save
up for it (`bot.SAVE_UP` rounds in), open the doors in the way, and turn
the power on first. What a soldier decides is `SoldierSense.Trip`; the
going is `bot.trip`, `bot.hopOn` and `bot.away` in the mode.

### Crafting and the shield

Some things are **built**: their parts lie round the map, and once the team
has found every one, anyone builds it at a **workbench**. After that anyone
takes one from that bench, as often as they like, all game. What can be
built is the pack's `Gamemodes/Zombies/Craftables` (plain data -- Dev
Tools writes it, below); a map says where its parts and benches are:

- **`CraftPart`** -- a part to find: `Craftable` (its id, e.g. `shield`)
  and `Part` (which part, e.g. `body`). Hold use on it to pick it up: it's
  the whole team's, everyone's **parts box** lights it ("Shield parts", on
  the left of the screen, a cell for each part; it flashes as one is found,
  and goes once it's built), and they say something about it. Put several
  spots down for one part and one of them, picked at random each game,
  holds it. An **invisible** part is only a spot: the part's look is put on
  it (below). Anything you can see is its own look.
- **`CraftBench`** -- a workbench. `Craftable` limits it to one thing
  (empty: anything). With every part found, hold use on it (`buildTime`, 3
  s) and it's built there: the finished thing stands on the bench at its
  `CraftSpot` attachment (else on top), and everyone hears who built it.
  Then hold use (`takeTime`) to take one (`cost` points, 0 by default).

Each entry in `Craftables`: `name`, its `parts` (1 to 6, `{ id, name }`),
what it `gives` -- `"shield"` (the shield below) or a weapon's name (handed
to you as a gun is) -- `buildTime`, `takeTime` and `cost`. Its **looks**
are in the pack's `Assets/Craftables/<id>`: `Finished` (the whole thing, as
it stands on a bench) and `Parts/<part id>` (each part, shown on a spot).
With none of its own, the shield uses its weapon model and that model's
`Body`, `Top` and `Bottom`.

**The shield** (the weapon `ZombieShield`, the pack's `Weapons`) is built
from three parts -- body, top and bottom -- and goes in **slot 4**: key 4,
or **d-pad down** on a controller (the `zombies_shield` command: up, or back
to your gun).

- **Held**, it takes zombies' blows from in front of you (about 72 degrees
  either side) -- they land on it, not you. In first person it's held as the
  Knife is (`holdLike`; give it a `grip` to hold it another way), and it
  doesn't aim down sights. **Fire bashes**: it's shoved forward and every
  zombie within 6.5 studs in front of you (about 70 degrees either side) is
  hurt (150, the knife's) and thrown back, reeling for a moment
  (`shield.bash`: `damage`, `range`, `cone`, `stagger`).
- **Carried**, it's flat on your back (over a slung gun) and takes blows
  from behind.
- **Every blow wears it down** (`shield.durability`, 1500, on the weapon):
  each one it takes clangs (`zombies_shield_block`), throws sparks where it
  landed, and flashes and shakes your shield bar. At nothing it **breaks**
  (`zombies_shield_break`, "Your shield broke") and is gone. Take another
  from the bench. Its strength shows bottom right, over the points, and goes
  gold then red as it wears.

The numbers are the weapon's `shield` table: `durability`, `front` (how far
round in front it covers, as a dot: 0.3), `back` (covers you from behind on
your back), `behind` (0.4), `lets` (the share of a blocked blow that still
gets through, 0) and `bashPush` (30). Its sounds are the pack's
`zombies_shield_block` and `zombies_shield_break`. Blocking is the engine's
damage guard (`Glacier.AddDamageGuard`); the shield on your back is the
engine's body gear (README, *Gear on the body*: `holster = "back_shield"`).

On the Depot the workbench is in the Gatehouse by the start, the body on the
Platform's pallets, the top on the Yard's drums, and the bottom either on
the Roundhouse bench or the lake's bench.

**In Dev Tools** (Hooks: Zombies, Craftables): each craftable with its parts
and how many spots the map has, and

- **New craftable** -- an id, a name, what it gives, and how many parts (1
  to 6). It's written into `Craftables` with its parts named (`part1`,
  `part2`, ...), and a **sample** goes where you look: a workbench with a
  box for each part standing on it where the built thing will stand. Shape
  the parts there (keep each one's name), then
- **Store looks** -- keeps them in the pack (`Assets/Craftables/<id>`):
  the whole as it stands on the bench, and each part on its own.
- **Edit looks** -- the stored looks (or boxes) back on a sample bench.
- **Part spots** -- an invisible marker for each part where you look,
  selected, to move where they're found. **Select spots** finds them again.
- **Workbench** -- a bench for it, with its `CraftSpot`.
- **Gives** -- what taking one hands you.

### The d-pad

On the pad's d-pad, or the keys Z, 4, B and N (docs/CONTROLLER.md). On a touch
screen the dial's own four keys are the buttons: tap them (docs/MOBILE.md).

**The device in the corner** has it and your ammo in one, as Black Ops 3's: a
block of ice with the ammo glowing in it (red as it runs low, your lethal
grenades and a pocket for tactical ones), the gun's name on a plate over it,
clamped to a dial. Each of the dial's plates lights up while there is something
to use there, the card's in its rarity's colour, the shield's going yellow and
red. The windows beside them have the mines left and how much of the shield.
The card in your hand stands in the pouch on top, its name on the front. In the
middle is a ball of energy, alive all the time; it flares as you fire, and while
a card burns it takes the card's colour, the lights round it going out one by
one and the seconds in the window on top. Your points stand beside the pouch.

Its pictures are `assets/hud/dial.png` and `core.png`, and the lettering's
`hudfont.png`. Upload them and put the ids in `GlacierModules/DialImages`
(`SHEET`, `CORE`) and `HudFont` (`SHEET`): **till the first two are there a plain
cross stands beside the engine's own ammo.** The device is the engine's
(`GlacierModules/HudDevice`); `Systems/Zombies/Dial` says what is on it.

- **Up, your card** burns. You have one from a **card machine**: the first pull
  of a round is free, and each after it dearer. All of it: [CARDS.md](CARDS.md).
- **Down, the shield**, or back to your gun.
- **Right, special equipment.** A **trip mine** at your feet: live after a
  second, its red line 9 studs out in front; the first zombie through it sets
  off a blast of 1500, and 100 more each round, 17 studs round, that hurts no
  player. Six of yours can be out. With a special gun in your hands it changes
  how the gun fires instead: the **Arc Pistol**'s Storm (slower, sixteen jumps,
  further apart) and the **Gale Cannon**'s Lance (narrow, twice as far). That is
  the `alt` in a special's `set` (`Gamemodes/Zombies/Loot`): `{ name, scale,
  set }` over its numbers. An upgraded one has it too.
- **Left, the quest item** you carry goes in where it goes, if you are beside
  it; else you are told what it is.

`Gamemodes/Zombies/Gear` is the mines, the other way of firing and the item;
`Systems/Zombies/Pad` has the commands: `zombies_card`,
`zombies_shield`, `zombies_gear`, `zombies_item`.

### Power-ups

Now and then a zombie killed by a player or the companion drops one: 3%
a kill, at most 4 a round. It hovers where the zombie fell for 25 seconds
(blinking for the last 5): a mesh in shining neon, turning, bobbing and
rocking, in a glow -- a light that breathes, a soft cloud about it and
sparks drifting up -- green unless set otherwise. One dropped by a zombie
killed outside, before it climbed in, would be out of reach: it drifts
slowly (4 studs a second) through the wall to where its killer stood, and
its 25 seconds start once it gets there. Walk into it and it works for
everyone:

| Power-up | Does |
|---|---|
| Full Reload | every gun full, grenades topped up |
| One Hit | zombies die to one hit, for 30 seconds |
| Double Pay | points twice over, for 30 seconds (not the easter egg's or a power-up's own) |
| Blast | every zombie on the map gone, 400 points each (no drops from it) |
| Boards Up | every window boarded, 200 points each |
| Bargain | the Mystery Crate for 10, for 30 seconds |

Each one's mesh and colour, and the size and glow they share, are in Loot's
`powerups` (`looks`, `size`, `glow`; Dev Tools edits them, below). Roblox
reads each mesh's true size when the game starts, so `size` fits any mesh;
one that can't be read is shown as uploaded. With no mesh, a glowing box
with its name over it.

A timed one's seconds left show at the bottom of the screen.

### Loot: what they hold

The crate's guns, the upgrades and the power-ups are plain data in
`Gamemodes/Zombies/Loot`, which the pack's own sections on **Dev Tools'
Hooks tab** edit (the pack's `DevTools` module; with the pack not in the
place, they aren't there):

- **Mystery Crate:** its cost, when it may move on, whether upgraded guns
  come out too (`upgraded`, off by default), and each gun in it with a
  weight (how often it comes up against the rest). Tick none and it holds
  every installed gun, the same. The host can change both in the lobby.
  **Every map / Depot / ...** above the list picks whose list you're
  editing: every map's, or one map's own (used instead on that map; a `*`
  marks a map that has one). The special weapons are in the list too.
- **Special weapons:** how often they come out (against a gun), and each:
  the gun it's **made from**, **its name**, **what it does** (chain,
  blast or none) and its numbers -- damage, magazine, fire rate, reload,
  and the jumps, jump reach and how much each jump keeps (chain) or the
  cone, reach, throw and lift (blast) -- and **Shock** on or off, with how
  long it stuns, how long it burns and how hard. **Add a special weapon** starts a new one
  with lightning.
- **Upgrader:** its cost, the name it adds (" Mk II"), how much better every
  gun gets (times each number: damage, magazine, reserve, fire rate, reload
  times, blast damage), and per gun: **becomes** another weapon's name, or
  its own upgraded **name**. The line under each gun shows what it would
  become ("AK-47 Mk II: dmg 36>72 mag 30>45..."). **Shot** (every upgraded
  gun) and each gun's **its shot**: a sound key, or an id -- an id is
  written into the pack's `Sounds` as a key on Save (`fire_upgraded`, or
  `fire_upgraded_<gun>` for one gun), so everyone near hears it. **Play**
  plays it.
- **Power-ups:** the chance a kill, the most a round, how long one lies
  there, how long a timed one lasts, and which are on. And how each looks:
  a **mesh id** shown in neon of its **colour** (click the square), with
  the **size** (studs, the longest way) and the **glow** (the colour of the
  light and sparks) shared. **See** puts one in the corner of the 3D view;
  **Show them where I look** puts all six in the world, glowing and turning
  as in a game, for a minute (not saved with the place).
- **Icons:** an image id for each perk, and for each thing the easter egg
  has you carry (every `Gives` on the maps' egg parts is listed). The HUD
  shows your perks as these icons, low on the left under the chat, with
  what you carry after them, edged in gold. With no icon it shows the
  initials on the perk's colour. The repo has a set for the six perks in
  `art/perks/` (`_sheet.png` shows them all, big and at the HUD's size):
  each a crystal gem -- a hexagon with a bevelled edge of lit ice,
  see-through round it -- with its perk's sign in front of the lobby
  backdrop's orange ice, glowing in its perk's colour. (A perk with no icon
  shows as a round badge with its initials.) They're uploaded, and their
  ids are the pack's defaults (Loot's `icons.perks`); redraw one, upload it
  and put its new id here.
  `tools/art/perk_icons.py` draws them (another seed, another arrangement
  of the ice; `node tools/art/render.js` makes the PNGs).
- **On the map:** put down a crate place, an upgrader, a card machine, a **trap** (its
  handle and one zone, linked by a new name) or a **teleporter** (the pad,
  a mainframe beside it, where it sends you and the scene's camera looking
  at the pad -- all with a new name; move them where they belong) where the
  camera looks (into the selected folder, or the map being edited), and
  select the ones there. Their settings are attributes on the trap's
  handle and the teleporter's pad (the Tag tab lists them).
- **Your own models** (also under On the map):
  - **Swap for my model:** select a machine on the map (anything with a
    Zombie tag: a crate place, the upgrader, a perk, the power switch, a
    wall buy, a door...) and your own model, then Swap. Yours takes its
    place: its name, tags, attributes and points (`WeaponSpot`, `LidHinge`,
    `GunIn`, `GunInside`, `GunOut`, carried over where yours has none). It
    is anchored and given a PrimaryPart, and the old one goes. One Ctrl+Z
    puts it back. If yours already stands by the old one it stays where it
    is; otherwise it's put where the old one stood, on the same floor,
    turned the same way.
  - **Place points:** on the selected crate place or upgrader, a marker for
    each of its points, where it has them or where the game would put
    them: the crate's WeaponSpot (where guns float) and LidHinge (when it
    has a `Lid`), the upgrader's GunIn, GunInside and GunOut. Move and turn
    them with Studio's tools; the cone is the way a gun lies (the
    attachment's yellow arrow). **Play** shows the machine at work with
    them as they are -- the lid opening, guns rising and floating and
    sinking, or a gun sliding in and out -- using the crate's own Open
    animation or Lid when it has one. **Save points** writes them as
    Attachments in it (one Ctrl+Z); **Cancel** leaves it as it was. The
    markers are never saved with the place, and go when you leave the
    Hooks tab.

Save writes the file (one Ctrl+Z). It's read when a game of Zombies starts.

## Barricades

**Where this lives:** what a zombie does here (walking to its window,
tearing the boards, swiping through, climbing in, hunting, growling, going
back when stuck) is the pack's own zombie behaviour,
`Behaviors/Zombie.luau`. Edit it there. Dev Tools' NPCs tab opens it from
any zombie kind (Behaviour). docs/NPC.md, Behaviours, has what it can call.

Once in and hunting, zombies move as a horde: one shared route, but all
over it, wall to wall (`fill`), each on its own line, so the faster ones
come past the slower. They run shoulder to shoulder (a light nudge apart
instead of the window queue's room) and fan out round you inside 14 studs
(`HUNT_TUNE` at the top of the behaviour). One that ends up outside a window
comes in by it like the rest; one with a wall between it and the window is
in the next room, not outside, and just comes after you. A zombie counts as in only
once its climb over the sill has finished, and boards come off only from
outside a window.

A window is a gap the zombies come in by, with boards across it (six,
unless set otherwise). Every zombie has its own window: it walks there from
its spawn, stands outside tearing a board off every second or so, and only
once every board is gone climbs in over the sill and comes for you. All of
it is posed on every screen, with no animation to make (Player/BodyPose's
acts): at the boards it claws at them, arms by turns, leaning in; for each
board it reaches in with both hands and yanks it back, and the board comes
off on the yank; over the sill it leans across, hands down, a knee up, legs
over, and drops in. The Depot's windows have a waist-high sill to climb.
They come over **one at a time**: once a zombie starts its climb the
window is taken for about two seconds, and the others crowd at the gap and
wait their turn, so a pack bunched at one window spills in one by one. A
zombie that ends up hunting from **outside** (beside a window, looking in)
is sent to that window to come in properly, and one that stands still
hunting for 10 seconds with nobody in reach goes back and comes again from
a spawn. A
zombie at the boards **swipes through the gap**, boards up or not, at
anyone standing right behind the window on the inside (within about 4
studs): its swing, its bite sound and its melee damage (40), every 1.4
seconds. Rebuilding is not safe. Soldiers **see through** the windows
(they are tagged `SeeThrough`), so they spot and shoot zombies outside.
Players put boards back by holding use: one goes up almost at once, then
another every half second for as long as you hold, 10 points each. Boards
back up before it climbs keep it out there. Rounds and melee go straight
through the boards and the gap, so you can shoot or knife zombies on the
other side. The gap stays solid for players: nobody climbs out.

Every gun aims down its sights with alt fire (`sv_ads`): its `Aim`
animation if it has one, held at the sights and played backwards out, or an
iron sight placed for you (docs/BULLETS.md, Aiming down the sights).

Zombies never jump (`jumps = false`): a ledge or a box more than a step
high keeps them off it. Runners and sprinters play the run animation;
walkers walk.

**Who it goes for.** With more than one of you about (soldiers count), a
zombie goes for whoever is the shortest *way* off -- on foot, round the
walls and over the jump pads -- not whoever is nearest in a straight line.
Somebody it has no way to comes last. Between two about as far off it stays
with the one it is after.

**Back out through the barrier.** A zombie inside with nobody to get to
does not stand about or vanish: it goes to a window, pulls the boards off
from inside and climbs out, one at a time.
- *You are outside* (out of bounds, in their yard): it comes out by the
  window that leads to you and hunts you there. Go back in, and it climbs
  back in after you. One only just arrived that finds you in its yard leaves
  the window be and comes for you.
- *Nobody can be got to* (up on something, out on a ledge no route goes to):
  it goes where it can see you and waits; with nowhere to see you from it
  stands lost (`IdleConfused`, its id goes in `ANIM_IDLE_CONFUSED` at the top
  of the zombie kinds). `sv_zombies_stranded` seconds (12; 0 never) after it
  found it can't reach you, out it climbs and walks home to its spawn. It
  waits there and comes in again as soon as somebody can be reached; after 45
  seconds, with nobody looking, another comes from a different spawn in its
  place.
- *Everybody is too far off* (`sv_zombies_far`, 110 studs; twice that on foot;
  0 never) 45 seconds or more after it spawned: home the same way, and it
  comes again from a spawn near you.

On a map with no windows, or with none it can get to, it comes back from a
spawn on the spot. (`Gamemodes/Zombies/WindowWays` knows which window leads
where; `Behaviors/Zombie` does the rest.) One stuck while hunting (still within 4 studs of
where it was 6 seconds ago, no one in reach -- wedged, or jittering in a
corner) comes back from a spawn too; not one frozen by the mod menu, one
after no one, or one watching somebody it can't reach.
And a last net under all of that: one that hasn't moved 3 studs in 60
seconds with nobody within 12 -- wedged in a wall or a ceiling by a blast
(the Gale Cannon's), thrown somewhere it can't get out of, or dead without
its death counted -- goes back to a spawn and another comes in its place;
among the last three of a round, after 20 seconds. A round never hangs on a
zombie nobody can find (the server's output says where it was). A thrown
NPC that hasn't landed 4 seconds on is no longer thrown, and thinks again.
They block you as columns: no standing on a head, no jumping over one, and
a zombie pushing into you never shoves you through a wall. Cornered by
them, you can't slip through: kill your way out. They keep a little room
between each other (the engine's `sv_npc_crowd`), so a crowd at a window
queues a few studs back, and the ones behind count as at the window too.
One that gets no further than 3 studs in 4 seconds on its way to its window
(standing still, or pacing along a wall) is helped up to the gap if it's close, given a fresh route if it's far, and after two of
those sent back to a spawn. One simply waiting its turn is left alone.

**Out of sight.** A zombie only comes in at a spawn no player can see
(`sv_zombies_hidden_spawns`, on): a line from each player's eyes to the
spawn at a zombie's waist and head, seeing through glass, clips and a
window's pane (Transparency 0.5 or more). The nearest hidden spawns are
used first. With every spawn in someone's view (out in the open), none
comes for six seconds, then the one furthest from everyone, so a round
can't stall. Put spawns behind cover, round a corner, or in a doorway out
of the play area.

Which window: a spawn's `Window` attribute names it (`Window1`, or
`Window1,Window2` for a choice of two), else the spawn uses its nearest
window. In Dev Tools, select a spawn: the Tag tab lists every
`ZombieWindow` in the map as a button (click to add or take one out;
**Nearest** clears it), and the debug view's **Links** draws a pink line
from each spawn to its window(s), a dimmer one to the nearest when it names
none, labels every window with its name, and shows a name that matches no
window in red (Check flags it too). A zombie that can't reach its window within a minute is sent back
and spawns again. A map with no windows has zombies come straight for you.

Boards go across the window part's widest side and up its tallest, however
the part is turned, so a window rotated a quarter turn is boarded properly.

A zombie climbing in turns to face the way it climbs: from where it
stands, over the sill, to where it lands.

**Windows are player clips.** Each window part carries the `PlayerClip`
attribute and tag: players and zombies stop at it, rounds go through it,
and Dev Tools' debug view draws it with the other clips. The game adds both
when the match starts, so a window placed by hand works without them. (It is
not a `PlayerOnlyClip`: zombies would then walk straight through.)

**Wall windows** (`Style` = `Wall`): no boards. The gap is filled with
chunks of the wall beside it -- its material and colour, found either side
of the hole, as thick as that wall -- laid in rows of two like bricks.
`Boards` says how many chunks. Zombies knock them through from the middle
out, each one falling into the room as rubble that fades; players put them
back from the outside in, the same way as boards, for the same points.

## Making a map

**The quick way: Dev Tools > Hooks > Zombies > Make a map** (the pack's
`DevTools/MapMaker`). Every piece goes where the camera looks, into the map
being edited (or the folder selected), set up as the game reads it,
selected so you can move it with Studio's tools, and undone with one
Ctrl+Z:

- **Create map** (type a name): `Zombies_<name>` in the pack's Maps
  folder, open to edit, with a floor and four player spawns.
- **Zone**: the zone new windows and spawns belong to. Start is the first
  room; type a new one (or pick one a door opens) for the rooms behind
  doors.
- **Window here**: stand *inside* and look at a wall. If the wall is one
  plain block part, the window's gap is cut out of it for you (it is split
  round the gap, keeping its look). The window fills the gap, its zombie
  spawn goes 16 studs outside it, behind a cover wall it comes round.
  **Wall window** does the same as a wall window (`Style` = `Wall`): the
  window part takes the wall's look, so you can see what it will be.
  **Spawn for window** adds another spawn for the window selected.
- **Which way windows face**: while the section is open, a red arrow
  points out of every window in the open map to the side its zombies come
  from -- worked out exactly as the game does it, and kept up to date as you
  move windows and spawns. Facing the wrong way? Select the window and
  **Flip selected**: its `Outside` is set to the other side and the arrow
  turns amber (set by hand). **Auto** lets the game decide again.
  **Arrows: on/off** hides them. They are never saved or played.
  Teleporters get theirs too: a **blue** arrow out of each camera part
  (where the scene looks as you go) and a **green** one out of each
  destination (the way you face arriving). Turn the part to aim it.
- **Door here**: the same with a door's gap. Set what it costs and the
  zone it **opens** first.
- **Wall buy here** (the gun's module name and its price), **Perk machine**
  (click the perk's name to change it), **Power switch**, **Player spawn**,
  **Dig spawn** (zombies rise out of the ground there, inside the map).
- **Players only / NPCs only / See-through**: turns the selected parts into
  invisible walls only players stop at (keep players in or off something),
  walls only zombies and soldiers stop at, or parts soldiers see through.
- **Check this map**: what would go wrong, each with a button to select the
  parts. It flags no player spawn, no zombie spawns, a spawn naming a
  window that isn't there, a window no spawn uses, a zone no door opens, a
  door that opens nothing, a wall buy selling a gun no pack has, and a
  perk name that doesn't exist.

The crate places, upgrader, traps and teleporter are under **On the map**
in the same hooks. Save the map as any other (Dev Tools > Maps), and give
it a picture for the lobby (its `MapImage`, and `MapTopDown` for one of it
from above).

Or by hand: tag the parts with Dev Tools' Tag tab, which offers each of
these tags with its attributes (the pack's `MapTags`):

| Tag | What it is | Attributes |
|---|---|---|
| `spawn_any` | where players come in (the engine's) | |
| `ZombieSpawn` | where zombies come from: outside, out of sight | `Zone` (Start), `Window` (the window(s) its zombies go to; else the nearest), `Dig` (they rise out of the ground here; with a `Window`, then to that window; without, straight for you) |
| `ZombieWindow` | a part filling a gap in a wall, as thick as the wall. The side nearer a zombie spawn counts as outside, unless `Outside` says otherwise. A player clip | `Boards` (6), `Style` (empty: boards; `Wall`: chunks of the wall), `Outside` (empty: worked out; `Front`: the part's front, -Z; `Back`: the other side), `Zone` |
| `ZombieWallBuy` | a gun on the wall | `Weapon` (a weapon's class, or `TripMines`), `Cost`, `AmmoCost`, `UpgradedAmmoCost` (ammo for it upgraded; else `sv_zombies_upgraded_ammo_cost`), `MapColor` (its icon's colour on the minimap), `NoMinimapIcon` (true: not on it) |
| `ZombieDoor` | a part or model that goes when bought | `Cost`, `Opens` (the zone behind it; a door between two zones names both, by a comma) |
| `ZombiePerk` | a perk machine | `Perk` (ironhide, quickhands, rapidround, fleetfoot, thirdhand, secondwind), `Cost`, `MapColor`, `NoMinimapIcon` |
| `ZombiePower` | the power switch | `Grid` (an engine power grid to turn on with it) |
| `ZombieLight` | lights that come on with the power | |
| `ZombieCardMachine` | gives a player a card of their class ([CARDS.md](CARDS.md#the-card-machine)) | `Face` (the side its screen is on), `MapColor`, `NoMinimapIcon` |
| `ZombieCrate` | a place the Mystery Crate can be | `Start` (where it starts; else any), `Cost` |
| `ZombieUpgrader` | the Upgrader | `Cost` (5000), `Power` (waits for the power) |

**How the crate and the Upgrader move.** Every screen draws it (the pack's
`Systems/Zombies/Machines`); the map's own parts are never moved for anyone.

- **The crate's lid**, opening while it rolls and offers, closing after:
  1. its own animation: an `AnimationController` (or `Humanoid`) in the
     crate's model, with an `Animation` named `Open` (and one named `Close`,
     else Open is just stopped). The model needs joints for it, like any
     animated rig;
  2. else a part or model named `Lid`, turned up 105 degrees about its
     `LidHinge` attachment (its yellow arrow is the hinge), else about its
     back edge (the long side, on its +Z or +X side);
  3. else one made for it: a lid the box's own colour on its top, with a
     dark inside and a soft light coming up from under it. A plain box part
     works.
- **The guns float** at a `WeaponSpot` attachment in it, lying along its
  yellow arrow; else 1.6 studs over its middle, along its long side. An
  upgrade that comes out wears the camo you will get, its colour rolled.
- **The Upgrader's slide**: attachments in the machine -- `GunIn` (where the
  gun starts, in front of it), `GunInside` (in it), `GunOut` (where the
  upgraded gun waits; else GunIn). The gun lies along each one's yellow
  arrow. Without them it slides out of the machine's Front face, at its
  middle, lying across it. The machine itself never moves. In its last 5
  seconds the waiting gun slides back in.
| `ZombieTrap` | a trap's handle; its zones are `Trigger` parts with the same `Trap` | `Trap`, `Cost` (1000), `Duration` (25), `Cooldown` (60), `Power`, `HurtPerSecond` (40), `Kind` (electric, fire) |
| `ZombieTeleporter` | a teleporter's pad | `Teleporter` (its name), `Cost` (0: free), `Power`, `LinkTime` (30), `Warmup` (3), `Radius` (6), `SceneTime` (2.5), `Duration` (25), `Cooldown` (60), `ShelterTime` (3), `Reward`, `Relink` (true) |
| `JumpPad` | the engine's jump pad (README, Jump pads); here it can open a zone | `Opens`: the zone it lands in, when only pads go there |
| `ZombieMainframe` | where a teleporter is linked (none: linked from the start) | `Teleporter` |
| `ZombieTeleportDest` | where a teleporter sends you | `Teleporter` |
| `ZombieTeleportCamera` | the teleport's scene: seen from here, out of its front | `Teleporter` |
| `ZombieEgg` | one thing to do for the map's easter egg (below) | `Step`, `Action`, and the rest below |
| `ZombieEggReward` | what the easter egg gives, once it is done | `Points`, `Perks`, `Weapon`, `Label`, `Hint` |

**Zones** tie it together. Everything starts in `Start`. A door's `Opens`
names another zone, and that zone's spawns join in once the door is
bought. **A door between two zones names both** (`Roundhouse, Yard`): on a
loop, a door can be reached from either side, and one naming only the far
zone, bought from behind, opened the zone you were already in -- the one
you walked into stayed dead. The first named is the one messages use.
**Somewhere only a jump pad goes** has no door to name it, so the pads that
land there do (`Opens` on the pad): the zone comes alive once someone has
landed in it. Zombies and soldiers take the pads after you (NPCs plan routes
over them), and zombies above you climb over the edge and drop, up to 30
studs. An
invisible blocker (`NPCClip`, `PlayerOnlyClip`, any part you can't see)
round something usable doesn't stop the use key reaching it. Leave a few studs of floor clear on both sides of a window: zombies
stand outside it to tear the boards and land inside it when they climb in.

**Zombies_Depot** is a rail freight depot at night, on several levels. The
start opens both ways, each wing opens into the roundhouse in the middle,
and from there and the wings the rest: a sunken coalyard west, a terraced
hill east, the lake north, tunnels under it all, and three places overhead
that **only a jump pad reaches**. From above:
`art/maps/Zombies_Depot_TopDown.png`.

| Area | Zone | Way in | Barricades | In it |
|---|---|---|---|---|
| The gatehouse (start) | `Start` | | 4 | USP and M4A1 on the walls, the Mystery Crate's first spot, the foreman's locker; a door west and a door east, a card machine |
| The platform | `Platform` | gatehouse's west door, 750 | 4 | a boxcar on the loading lane to run round, Quickhands and Second Wind, the Glock and flintlock |
| The yard | `Yard` | gatehouse's east door, 750 | 4 | Iron Hide, the AK-47, the truck and a container, the trap, the pad up to the Rooftops |
| The roundhouse | `Roundhouse` | the platform's door or the yard's, 1000 each | 2 | the hub: a turntable with the teleporter on it, four pillars to circle round, Fleet Foot, the Negev |
| The lake | `Lake` | roundhouse's north door, 1250 | 4 | a pond with a dock, the Hellock; the far shore a terrace 7 up with two ramps: the teleporter's mainframe, a pad up to the Viaduct, a card machine by the way in |
| The coalyard | `Coalyard` | platform's west door, 1000 | 4 | an apron with the M1911, two ramps down to the coal pit (12 down), heaps to run up and over, the pad up to the Tipple |
| The undercroft | `Undercroft` | from the coal pit or the hill, 1250 each | 4 | tunnels 12 under the map and a chamber below the roundhouse: a generator and four pillars to circle, the M4A1 again, a card machine |
| The hill | `Hill` | yard's east door, 1000 | 7 | an apron, a terrace 8 up and a top 18 up, two ramps to each; the **power switch** on the signal box at the top, Rapid Round, a pad up to the Viaduct, a ramp down to the undercroft, a card machine on the terrace |
| The rooftops | `Rooftops` | **jump pads**: the yard's, the Tipple's, the Viaduct's | 3 | the platform's, the gatehouse's and the roundhouse's roofs, joined (13 up, and 17 with ramps); the M14, a card machine by the hut |
| The viaduct | `Viaduct` | **jump pads**: the hill's, the lake's | 2, one at each end | a broken railway bridge 26 up over the lake: a boxcar to circle, Third Hand, the RPG-7 |
| The tipple | `Tipple` | **jump pads**: the coal pit's, the Rooftops' | 3 | a coal loading house on legs over the pit, 14 up: the hopper to circle, a balcony, the Trench Gun |

Each is a named region too (`Area_...`), which is what the minimap says under
it; a few have more than one name in them (the Coal Pit, the Far Shore, the
Hilltop).

Each place overhead has two pads out: the Rooftops to the Tipple and the
yard, the Tipple to the Rooftops and the coalyard, the Viaduct to the
Rooftops and the lake.

Two loops on the ground: gatehouse, platform, roundhouse, yard; and the
long one by the coalyard, the undercroft and the hill. The whole map is made
by `tools/build_depot.py`: change the layout there and run it again rather
than editing the JSON by hand, then run **`tools/check_depot.py`**, which
walks it and says what doesn't work (a zone nothing leads to, a pad that
lands in a wall, a barricade its zombies can't get to, a way out of the
map, a way up without a pad). `tools/check_place.py` runs it too.

**Ramps** are wedges tagged `slope`: the engine's ClipBrush gives each a
flush, invisible brush to walk on, and hidden steps inside keep its sides
solid. `ramp()` in the script makes one.

The lake is open ground in a fence: a knee-deep shelf (you wade) round a
deep pool (you swim, and so do zombies, though they go round when they can),
with a dock out over it. Get out of the pool by holding Space and W at an
edge.

**Nobody leaves the map.** The rooms have roofs. Over the fences, invisible
player-only clip walls rise to 60 studs with a lid over the top, so no jump,
Super Jump or climb gets you out (rounds and zombies pass through them; UFO
mode still flies through, as it's meant to); the same along the edges
overhead, so nobody jumps off a roof or the Viaduct. A jump pad's flight
goes through them. Windows stop players too.

**Dig spawns** (`ZombieSpawn` with `Dig` ticked): a zombie rises out of the
ground there, clawing its way up over a couple of seconds in a puff of
dirt, leaving a mound that fades. Then:

- **In the map** (its `Window` left empty): put it where players can
  stand, and its zombies come straight for you.
- **Outside** (its `Window` names one): they go to that window like any
  other, tear the boards and climb in. Tick `Dig` on a window spawn and its
  zombies come up out of the ground instead of from behind the cover.

They are used once their zone is open, like any spawn, and can sit in
plain sight (that is the point). A window still takes its outside side from
the ordinary spawns, so a dig spawn inside never turns one round. The Depot
has eight inside: one in the Yard, three by the Lake, two in the Coalyard and
two on the Hill.

Every window spawn names its window (`Window` on it) and has a wall in front of it
(`Cover_...`), so zombies come out from behind cover, and a worn dirt path
(`Path_...`, not solid) from the spawn round its wall to its window. It has
other clips to try (invisible; Dev Tools' debug view draws them): a
**player-only clip** over the truck's roof (players can't camp there;
zombies walk through), and **NPC clips** a stud out round the boxcar, the
truck, the container, the signal box, the pallets, the heavy things in the
other areas (zombies walk round them instead of snagging; players
walk through). Its lamps glare (`LightGlare`; the indoor ones
`soft`), the yard's floodlights flare too (`LensFlare`), and the lamps and
lamp posts cast no shadow, so they never hide their own light. The
platform's back-lane lamps, the yard's floodlights and the roundhouse's big
lamps come on with the power. Its wall buys
name the Base pack's guns (`USP`, `M4A1`, `ak47`, `flintlock`, `negev`,
`glock`, `hellock`, `M1911`, `M-14`, `M1897_Trench_Gun`, `RPG-7`). A gun that
isn't installed reads "(not installed)" and can't be bought. The Mystery
Crate starts in the gatehouse, by the north wall, and moves between there
and a spot in every other area but the roundhouse -- opened or not: its beam
of light shows where. The Upgrader is in the teleporter's room, on a dais between two coils: its
`GunIn`, `GunInside` and `GunOut` attachments slide guns in from the room's
side.
Its weather is a heavy downpour (`Weather` = `downpour`), all game but for an
ice round. Its pictures are set: the splash (`MapImage` 118119011711709) and it
from above (`MapTopDown` 133858391771275).

**Its pictures**, all drawn from its own parts, in `art/maps`:

| File | What | Made with |
|---|---|---|
| `Zombies_Depot_Splash.png` (and `_Large`) | the splash: a comic page of the pack's four and the dead in the map's own places | `tools/art/depot_splash.py` |
| `Zombies_Depot_TopDown.png` | the map from above, its levels, prices and pads | `tools/art/topdown_map.py` |
| `Zombies_Depot.png` | a night view of the earlier, smaller Depot | `tools/art/map_image.py` |

To use one in the game, upload it and put its id on the map's `MapImage` or
`MapTopDown` (Dev Tools' Maps tab, Picture and Top-down; and in
`tools/build_depot.py`, or the next build puts the old one back).

## The easter egg

A map's easter egg is a chain of steps, all tagged on the map: every part
tagged **`ZombieEgg`** is one thing to do. Its `Step` number says which step
it belongs to. Every part of a step has to be done before the next step
starts, and a part does nothing until its step comes. When the last step is
done, every **`ZombieEggReward`** appears, and each player can take it once
with +use. A new game puts it all back. The quest code is
`Gamemodes/Zombies/Quest`.

| Attribute | |
|---|---|
| `Step` | 1, 2, 3... the order the steps come in (gaps are fine) |
| `Action` | **use**: hold use on it (`Label` is the prompt, `Hold` the seconds). **shoot**: shoot it until it breaks (`Health`, 1). **knife**: melee it (a knife landing within 2.5 studs of it counts too, as the knife's swing passes through parts that don't collide). **souls**: kill zombies near it, `Souls` of them (10) within `Radius` studs (12); it's an invisible marker the souls fly into |
| `Order` | within a step, the order its parts must be done in. One done out of turn undoes the step's ordered parts, so start again |
| `Gives` | (use) taking it, the player carries this ("Fuse"), one thing at a time, shown on their HUD |
| `Needs` | (use) only someone carrying this can do it, and it's used up |
| `Power` | only works once the power is on |
| `Hidden` | not there (unseen, nothing to hit) until its step comes |
| `Hint` | said to everyone in chat, and on the HUD, when it's done |
| `Intro` | said when its step starts: the clue to it (never for step 1) |

The reward: `Points` (to each player who takes it), `Perks` (`all`, or perk
names), `Weapon` (a comma list; the first installed is given), `Label` (the
prompt), `Hint` (said when the egg is done). With
`sv_zombies_egg_progress` on, each finished step shows "Something has
changed (2 / 6)". Turn it off to keep players guessing. `zombies_egg` (a
cheat, and the mod menu's Zombies page) does the step under way, to test
the next one.

Dev Tools' Tag tab offers both tags with these attributes. **Zombies_Depot's
egg is "The Night Shift"** (spoilers):

1. **Three signal canisters.** Shoot the orange cans on top of the
   gatehouse cabinet, on the front of the truck's roof in the yard, and on
   the roof of the boxcar on the platform.
2. **The foreman's radio.** With the power on, hold use on the radio on the
   roundhouse bench, by the lake door.
3. **Feed the lake.** Kill 12 zombies near the end of the dock. Their souls
   fly into the water.
4. **The fuse.** It surfaces at the end of the dock. Take it.
5. **The breaker.** Fit the fuse in the breaker on the platform's north
   wall.
6. **The shift lights.** Knife the four lamps in order: red (the platform's
   south wall), blue (the yard's lamp post), green (the roundhouse's west
   wall), yellow (the lake's lamp post by the door). One out of order and
   the four start over.

**The reward:** the foreman's locker opens in the gatehouse, by the north
wall. Each
player who opens it gets 5,000 points, every perk, and the Railgun (the
Negev if the Railgun isn't installed). All of it is one box part each,
named `Egg...`, to replace with your own models.

Every part of the egg that gets done (shot until it vanishes, used, knifed,
fed) plays `zombies_egg`, the egg's chime, where it is.

### The hidden song

Each map can hide a song. Parts tagged **`ZombieSongEgg`** (put three on a
map) have no prompt and no outline: hold use on one for a moment and it
chimes (`zombies_egg`) for whoever found it. Find all of them in one game
and the song plays for everyone. Each can be found once a game; a new game
hides them again and stops the song. The code is `Gamemodes/Zombies/Song`.

| Attribute | On | |
|---|---|---|
| `Song` | the map's folder | the song's id (blank: `rbxassetid://131238313348302`) |

Zombies_Depot's three (spoilers): small dark-red boxes on the floor, one
in the gatehouse, one in the yard and one in the roundhouse. Each is one
box part, named `SongEgg_...`, to replace with your own model.

### Title music

The lobby plays a title song while it's up: the first one of a session is
one of three openers, picked at random; after that, songs come from the
rest in a shuffled order, each crossing into the next, until the game
starts (when it fades out). The lists are at the top of
`GlacierModules/MenuMusic`. The music slider
(`snd_music`, Settings > Audio) sets how loud both the title songs and the
hidden song are.

## Sounds

The pack's own sound keys are in its `Sounds` module; change an id there
(or in Dev Tools) and the sound changes everywhere:

| Key | When | |
|---|---|---|
| `zombie_growl` | each zombie, every 5 to 11 seconds (no more than two a moment across the horde) | three growls, one at random |
| `zombie_bite` | a zombie's hit, and its swipe through a window | three bites |
| `zombies_round_start` | a new round, on every screen | ten seconds, fading itself out |
| `zombies_purchase` | anything bought: a wall gun, its ammo, a perk, a door, the easter egg's reward | |
| `zombies_door` | a door's debris clearing as it opens | played at 0.35 speed with the lows cut (`speed`, `eq`) |
| `fire_upgraded` | an upgraded gun's shot | |
| `zombies_egg` | a part of the easter egg done, and a hidden song part found | |
| `zombies_box_gone` | the mystery box leaving for somewhere else | |

Medals for kills in one go, a revive, a round unhurt and more: docs/MEDALS.md.

The heartbeat when you are low (and while you are down) is the engine's
`heartbeat`, a loop.

## Settings

| Cvar | Default | |
|---|---|---|
| `sv_zombies_map` | Zombies_Depot | the map loaded when the current one has no zombie spawns; the lobby's MAP sets it |
| `sv_zombies_lobby` | true | wait in the lobby until enough are ready, and go back there after game over (0: start when someone joins) |
| `sv_zombies_countdown` | 10 | the lobby's countdown, in seconds, once enough are ready (0: in at once) |
| `sv_zombies_ready_share` | 0.75 | how many have to be ready to start the countdown (companion soldiers count, always ready) |
| `sv_zombies_lobby_image` | (blank) | the lobby's background image id (blank: dark) |
| `sv_zombies_start_round` | 1 | the round a game starts on |
| `sv_zombies_power_start` | false | the power on from the start, with no switch to find |
| `sv_zombies_egg_progress` | true | the easter egg says "Something has changed (2 / 6)" as each step is done |
| `sv_zombies_start_points` | 500 | |
| `sv_zombies_start_weapon` | glock,USP | if none of Loot's starting weapons (M1911) is installed: the first of these that is |
| `sv_zombies_class` | sidearm | what of their class (docs/HUB.md) players start each life with: `pistol` (nothing: the map's own), `sidearm` (the pistol of their Zombies class, with its attachments and camo, and its ability), `all` (and the guns, blade and grenade of their multiplayer class) |
| `sv_zombies_class_time` | 20 | seconds everyone has to pick a class as a game starts, which it does once all have (0: nobody is asked; they go in with the one they used last) |
| `sv_zombies_late_round` | 5 | the main menu sends nobody new to a game past this round (0: always) |
| `sv_zombies_break` | 12 | seconds between rounds |
| `sv_zombies_max_alive` | 24 | zombies on the map at once (the engine's `sv_npc_max` caps it too) |
| `sv_zombies_regen` | true | health back after a few seconds unhurt |
| `sv_zombies_laststand` | true | with a teammate, a lethal hit puts you down to be revived (0: straight out) |
| `sv_zombies_bleedout` | 30 | seconds down before you bleed out |
| `sv_zombies_revive_time` | 3 | seconds a teammate holds use to get you up |
| `sv_zombies_revive_grace` | 2 | seconds zombies leave you be once you're up |
| `sv_zombies_secondwind_time` | 45 | seconds your double has to revive your body (Second Wind) |
| `sv_zombies_crawlers` | true | zombies lose their legs (shot away, blown off) and crawl on |
| `sv_zombies_crawler_legs` | 0.4 | the share of a zombie's health taken in the legs that takes them off |
| `sv_zombies_crawler_blast` | 0.5 | the chance a blast it lives through takes its legs |
| `sv_zombies_crawler_speed` | 4 | studs a second a crawler drags itself |
| `sv_zombies_runners_after` | 5 | running zombies only on rounds past this one (walkers before) |
| `sv_zombies_sprinters_after` | 6 | sprinting zombies only on rounds past this one |
| `sv_zombies_last_sprint` | true | the round's last zombie runs flat out (a crawler stays crawling) |
| `sv_zombies_last_sprint_after` | 10 | ...only on rounds past this one (0: every round) |
| `sv_zombies_last_speed` | 22 | studs a second it runs at |
| `sv_zombies_last_highlight` | true | the round's last zombie glows orange, seen through walls by everyone |
| `sv_zombies_last_slowmo` | true | the round's last zombie, and all a Blast catches, fall in slow motion (`sv_slowmo 0`: no slow motion at all, game over's too) |
| `sv_pause_all` | true (the engine's own is off) | everyone's pause menu up: the game stops until one of them resumes |
| `sv_zombies_cards` | -1 | pulls each player has at the card machines a round; -1 any number, 0 the machines are off |
| `sv_zombies_card_cost` | 1250 | what the second pull of a round costs (the first is free) |
| `sv_zombies_card_step` | 1250 | and how much more each one after it |
| `sv_zombies_card_time` | 10 | seconds a card stands in the machine for you to take |
| `sv_zombies_specials` | true | special rounds now and then (the Ice Round); 0 never |
| `sv_zombies_voices` | true | the four talk (subtitles; audio once recorded); 0 quiet |
| `sv_zombies_bot_characters` | true | companion soldiers become whichever of the four no player is (players first) and talk like them |
| `sv_zombies_bot` | 0 | how many companion soldiers come in (up to 8) |
| `sv_zombies_bot_name` | (blank) | what they're called: blank, each its own name off a list |
| `sv_zombies_bot_tag` | [GLCR] | in front of their names (blank: none) |
| `sv_zombies_bot_health` | 250 | its health (yours is 100); Iron Hide adds 150 |
| `sv_zombies_bot_spare_last` | true | it leaves each round's last zombie to you (unless you're down, or none of you is standing) |
| `sv_zombies_bot_carry_on` | true | every player out, the soldiers on their feet play on while you watch them (off: the game ends) |

| `sv_zombies_health_start` | 150 | health on round 1 |
| `sv_zombies_health_add` | 100 | more each round, rounds 2-9 |
| `sv_zombies_health_mult` | 1.1 | times this each round from round 10 |
| `sv_zombies_health_cap` | 0 | the most it gets to (0: no cap) |
| `sv_zombies_health` | 1 | all of it, as a share (the full curve by default, as the weapons are balanced for) |

**The classic feel.** While the mode runs it sets the engine up to play like
classic Call of Duty zombies, and puts every value back when it stops:

| Cvar | Zombies | Engine default | |
|---|---|---|---|
| `mp_shiftsprint` | 1 | -1 (each player's choice) | Shift sprints, Alt walks slowly, for everyone |
| `sv_movescale` | 0.8 | 1 | a run at about 200 units, not CS's 250 |
| `sv_sprintspeed` | 34 | 29.1 | sprint 1.5 times a run |
| `sv_sprint_time` | 4 | 0 (no limit) | seconds of sprint before you're winded |
| `sv_sprint_recharge` | 2.5 | 3 | seconds to get it all back |
| `sv_sprint_min` | 1 | 1 | sprint needed back, and the key pressed again, before you can go again |
| `sv_duckspeed` | 14.5 | 7.5 | crouch-walk at about two thirds of a run |
| `sv_jump_impulse` | 22.7 | 24.4 | jumps 3.5 studs high (39 units) |
| `sv_accelerate` / `sv_friction` | 8 / 5 | 5 / 4 | up to speed, and stopped, sooner |
| `sv_airaccelerate` | 3 | 10 | next to no air strafing |
| `sv_falldamage_safe` / `_fatal` | 41 / 63 | 52.7 / 93.1 | a fall of 128 units starts to hurt, 300 kills |
| `sv_tagging` / `_time` | 0.8 / 0.3 | 0.55 / 0.4 | a swipe slows you a little, briefly |
| `mp_friendlyfire` | false | false | |
| `sv_dropWeapons` | false | true | no dropping guns: you swap them at a wall buy or the crate |
| `sv_select_empty` | false | true | an empty slot can't be chosen (number key, scroll, last slot, the wheel's hands down); empty hands go onto a gun |
| `mp_slotrules` / `mp_slots` / `mp_slots_shown` | free / 5 / 4 | strict / 4 / all | any gun in any of slots 1-3 (two guns, three with Third Hand), the shield in 4, grenades in 5 -- a pocket off the hotbar, thrown with G (the HUD counts them) |

It also turns off `mp_autorespawn` and `sv_dropOnDeath`. Change any of these
in the `SETTINGS` table at the top of `Gamemodes/Zombies` (`Zombies/init.luau`).

**Sounds** are engine sound keys: a `SOUND` table at the top of
`Gamemodes/Zombies` (boards, buying, doors, power, perks) and `CUE` at the
top of the HUD (`Systems/Zombies/Client`, round start and end, game over).
Point them at sound keys of your own (a pack `Sounds` module).

The zombies are three NPC kinds, `zombie`, `zombie_runner` and
`zombie_sprinter`, defined when the mode starts. Dress them in Dev Tools'
NPCs tab.

## Weapon balance

Zombies has its own weapon numbers, `Gamemodes/Zombies/Balance` (by
pack/weapon, only what differs from the weapon modules), put on when the
mode starts and taken off when it stops (`Glacier.ApplyWeaponBalance`):
more damage than multiplayer where the zombies' health needs it, big
reserves, the crate's guns going through a line of zombies
(`collateral`, with 2.5 `penetration` for each body), and the starting
knife's (`meleeDamage`, Bayonet) killing outright on round 1. An upgraded gun gets its gun's numbers here times
what the Upgrader gives it. A special weapon keeps the numbers Loot gives
it (`set`), whatever its base gun's are here. Edit the module in Dev Tools >
Weapons > Balance with **Zombies** picked (the module's comment has the reasoning), or by hand.
`docs/balance/zombies_balance_1.txt` lists every base-pack weapon as
Zombies had it at first, with hits to kill a zombie on rounds 1, 5, 10 and
20; `zombies_balance_2.txt` and `zombies_balance_3.txt` (the MP40) are what has
changed since, and why.

## Cheats

The pack's own commands (its `Commands` module), with `sv_cheats 1`, and as
the **Zombies Mods** page in the mod menu, right after Main Mods (VIP and
up): Points, Perks, Power-Ups, Round Editor, Zombie Options (kill, freeze,
bring to your crosshair, no more spawns, headless, all walk / run / sprint,
a zombies-left counter), Mystery Crate (never moves, move now, price), Map
Options (power, doors, boards, upgrade the gun you hold, easter egg) and
Revive / Down. The switches go off for each new game.

| Command | |
|---|---|
| `zombies_points <n> [player]` | points |
| `zombies_skip` | end this round (every zombie gone) |
| `zombies_round <n>` | the next round to start |
| `zombies_power` | turn the power on |
| `zombies_doors` | open every door |
| `zombies_perk <perk\|all> [player]` | a perk, free |
| `zombies_boards` | every window boarded up again |
| `zombies_egg` | the easter egg's step under way, done |
| `zombies_powerup <kind> [player]` | a power-up at your feet: fullreload, onehit, doublepay, blast, boardsup, bargain |
| `zombies_crate` | the Mystery Crate moves on now |
| `zombies_setpoints <n\|start\|max> [player]` | points set outright (start: the starting points) |
| `zombies_perksoff [player]` | every perk taken away |
| `zombies_perklimit [on\|off]` | no perk limit (or the usual again) |
| `zombies_roundby <n>` | the round so many on, or back (`-1`) |
| `zombies_killall` | every zombie on the map dead; the round goes on |
| `zombies_freeze [on\|off]` | every zombie stands still until let go, and every one that comes |
| `zombies_bring <x> <y> <z>` | every zombie put down at a point (the menu: where you aim) |
| `zombies_spawns [on\|off]` | no more zombies come until it is on again |
| `zombies_headless [on\|off]` | zombies' heads hidden (still there to be shot) |
| `zombies_speed <walk\|run\|sprint\|ice\|round>` | every zombie from now walks, runs or sprints (or is an ice zombie) |
| `zombies_character <einar\|maude\|horst\|gerrit>` | be one of the four (whoever had them takes yours) |
| `zombies_special [ice]` | the next round is a special round (none named: the next in turn). Mod menu: Round Editor, Special Round Next |
| `zombies_cratestay [on\|off]` | the Mystery Crate never moves on by itself |
| `zombies_crateprice <n>` | what the Mystery Crate costs |
| `zombies_upgrade [player]` | the gun in their hands upgraded, as the Upgrader would |
| `zombies_revive [player\|all]` | back on their feet |
| `zombies_down [player]` | down, as if the last hit landed |
| `zombies_blood [seconds] [player]` | no zombie goes for them a while (30) |

The Mystery Crate never rolls the empty-hands placeholder "Non" from the
early builds, nor any weapon module with `hidden = true`
(`ItemRegistry.Hidden`); neither does the mod menu's Random Weapon.

## Not here

The game mode is `Gamemodes/Zombies/init.luau`, with modules beside it:
- `Quest`: the easter egg.
- `CardMachine`: the card machines; `Cards`: the card in your hand and what each does; `Gear`: trip mines, a gun's other way of firing.
- `Powerups`.
- `Crate`: the Mystery Crate.
- `Upgrader`.
- `Loot`: their data.

Each is its own module, so more can be added the same way.
