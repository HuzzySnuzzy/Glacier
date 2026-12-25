# Medals

Win something and its medal crosses the top of your screen: in from the right, a
moment in the middle, out to the left with the next one behind it. Several at
once go by quickly; the last stays about two seconds. Multiplayer and Zombies
give them, and any mode or pack can.

Settings > HUD > Medals (`cl_medals`) turns them off, for you. They wait while
a menu is up. The sound is the `medal` key, and how loud is Settings > Audio >
Medals and rank ups. To look at one: `medal_show triple` in the console, or
`medal_show` for a few.

A medal's edge says how good it is: iron, copper, silver, gold, ice, black ice.

## Multiplayer

| Medal | | Won for |
| --- | --- | --- |
| Headshot (`headshot`) | iron | A kill with a shot to the head |
| Longshot (`longshot`) | copper | A kill from a long way off |
| Cold Steel (`melee`) | iron | A kill with a blade |
| Thin Ice (`thinice`) | copper | A kill with next to no health left |
| Shattered (`blast`) | iron | A kill with an explosion |
| Double Kill (`double`) | iron | Two kills, one right after the other |
| Triple Kill (`triple`) | copper | Three |
| Quad Kill (`quad`) | silver | Four |
| Penta Kill (`penta`) | gold | Five |
| Avalanche (`avalanche`) | ice | Six, and every one after that |
| Cold Streak (`streak5`) | copper | Five kills without dying (+250 XP) |
| Blizzard (`streak10`) | silver | Ten (+500 XP) |
| Whiteout (`streak15`) | gold | Fifteen (+750 XP) |
| Ice Age (`streak20`) | ice | Twenty (+1,000 XP) |
| Absolute Zero (`streak25`) | ice | Twenty-five (+1,000 XP) |
| Nuclear Winter (`streak30`) | black ice | Thirty (+1,000 XP) |
| Endless Winter (`streak31`) | black ice | Every kill after thirty (+100 XP each) |
| First Strike (`first`) | silver | The first kill of the match |
| Payback (`payback`) | iron | You got the one who got you |
| Comeback (`comeback`) | copper | A kill after three deaths without one |
| Meltdown (`meltdown`) | silver | You ended somebody's streak of five or more |
| Defender (`defender`) | copper | A kill in defence of what your side holds |
| Assault (`assault`) | copper | You killed one of those holding an objective |
| Bomb Planted (`planted`) | copper | You planted the bomb |
| Bomb Defused (`defused`) | silver | You made it safe |
| Captured (`captured`) | copper | You took an objective |
| Clutch (`clutch`) | ice | The last of your side, against two or more, and you won the round |
| Final Kill (`final`) | gold | The kill that won the match |
| Intercepted (`carrier`) | copper | You stopped the one with the bomb |

- "One right after the other" is within 4 seconds (`Medals.SOON`); a long way is
  120 studs (`Medals.LONG`); next to no health is 20% (`Medals.LOW`).
- A streak says what it is for under its name (`say` in `Medals.List`), and pays
  XP on top of the kill's own: how much is under that.
  Half when the kill that made it was a bot's, as a bot is worth half; half in a
  custom game, as everything is. The bomb's blast in Search and Destroy counts
  towards none of these. The amounts are each medal's `xp` in `Medals.List`; what
  one of it pays is `medal` in `CareerSettings.pay`.
- Clutch says how many there were: "1 v 3". Only in modes with rounds.
- Bots win none, but count: killing one that has five without dying is a
  Meltdown. A kill of your own side wins nothing.

## Zombies

| Medal | | Won for |
| --- | --- | --- |
| Pile-Up (`pileup`) | copper | Five of them in one go |
| Landslide (`landslide`) | silver | Ten in one go |
| Wipeout (`wipeout`) | ice | Twenty, and every ten after that |
| Lifeline (`lifeline`) | copper | You got somebody back up |
| Untouched (`untouched`) | silver | A whole round without a scratch |
| Holding Out (`rounds`) | silver | Every five rounds you live to see |
| Lights On (`power`) | iron | You turned the power on |
| Last One Down (`last`) | iron | The last of a round |
| Exterminator (`exterminator`) | gold | 100, 250, 500, 1000 kills in one game |
| Sharpshooter (`sharpshooter`) | silver | Ten kills in a row, all to the head |

- "In one go" is each kill within 1.25 seconds of the last (`Medals.TOGETHER`).
- Untouched and Holding Out are for whoever was in the round from its start
  and is still up at its end.

## From a mode or a pack (server)

```lua
Glacier.Medal(plr, "captured", "Flag B")          -- one of these, words under it
Glacier.Medal(plr, { name = "Goal", mark = "G",   -- your own
	tier = 4, image = "rbxassetid://123", say = "From behind the line" })
Glacier.On("Medal", function(plr, medal, note) end)
```

`tier` is 1 (iron) to 6 (black ice); without `image` it is a disc with `mark` on it; `say`
is a few words under its name. A
bot, or somebody who has left, gets none, and it says false.

When they are won is in `GlacierModules/Medals` too, to use as it is:

```lua
local kills = Glacier.Medals.Versus()             -- players against players
for _, id in ipairs(kills:Kill(killer, victim, { t = os.clock(), head = true })) do
	Glacier.Medal(killer, id)
end
kills:Forget(plr)                                 -- when they leave

local horde = Glacier.Medals.Horde()              -- against a horde
for _, won in ipairs(horde:Kill(plr, { t = os.clock(), head = true })) do
	Glacier.Medal(plr, won.id, won.note)
end
```

Make a new one for each match. Tell `Versus` of every death, with `killer` nil
when it was nobody's: that is what ends a streak.

## Their pictures

`assets/hud/medals.png` and `medals2.png` (36 on each, six across), drawn by
`tools/art/medals.py` in the order of `Medals.List`. Upload them and put their ids
in `GlacierModules/MedalImages`, `SHEET` and `SHEET2`; at 0 each on that sheet is a
disc with its mark on it. To add one: a line at the end of the list, its sign in
`tools/art/medals.py`, and draw the second sheet again (`--sheet 2`).

`tools/test_medals.lua` tests the rules and the order they go by in.
