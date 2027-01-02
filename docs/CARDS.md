# Cards

In a game of Zombies a **card machine** gives you a card, one of the five on
your Zombies class. D-pad up (or Z), and it comes up in your hand, turns over,
burns away from its corner, and does what it says. A picture of every one:
`assets/cards`.

| | |
|---|---|
| Which cards, odds, prices, missions | `ReplicatedStorage/GlacierModules/CardSettings` |
| The rules (plain Lua, `tools/test_cards.lua`) | `GlacierModules/Cards` |
| Who has what, every draw | `Glacier1/CardServer` |
| The menu | `Player/CardMenu` (main menu, **CARDS**) |
| The card burning in the hand | `Player/CardHand` |
| The card you hold, prices, what each one does | Zombies' `Gamemodes/Zombies/Cards` |
| The card machines | Zombies' `Gamemodes/Zombies/CardMachine`; drawn by `Systems/Zombies/CardMachines` |
| The pictures | `GlacierModules/CardImages` |

## Three sorts

- **Common cards never run out.** Everyone has all seven, from the start.
  They are never drawn, won or bought.
- **Uncommon, rare, epic and legendary cards are used up.** One is gone each
  time you take it out of a machine. One you have run out of keeps its place in
  the class and can come out again as soon as you get another; until then the
  machine has one card fewer to draw from.
- **Exotic cards are kept for good**, however often you burn them, and are
  only for fun: they change how the dead look and sound for everyone in the
  game for two minutes, and help nobody.

## The cards

| Card | | Does |
|---|---|---|
| Loose Change | common | 500 points |
| Spare Rounds | common | the gun in your hands filled |
| Thick Coat | common | half the damage, 60 s |
| Tailwind | common | a fifth faster, 60 s |
| Boarded In | common | every window boarded up |
| Steady Hand | common | no kick, 60 s |
| Full Pockets | common | your grenades filled, and two over |
| Slick Mags | uncommon | reloads twice as fast, 90 s |
| Keen Eye | uncommon | kills to the head pay 100 more, 60 s |
| Haggle | uncommon | the next thing you buy costs half |
| Cold Snap | uncommon | zombies within 34 studs frozen, 8 s |
| Field Medic | uncommon | you revive in a moment, 180 s |
| Long Night | uncommon | the next break is 25 s longer |
| Whiteout | rare | no zombie sees you, 15 s |
| Glass Jaw | rare | One Hit |
| Payday | rare | Double Pay |
| Supply Drop | rare | Full Reload |
| Bulwark | rare | a whole shield, or yours mended |
| Avalanche | epic | the Blast |
| On the House | epic | a perk you have not got |
| Cold Forge | epic | the gun in your hands upgraded |
| Not Today | epic | go down and get up by yourself, perks kept, 180 s |
| The Works | legendary | every perk |
| Dead of Winter | legendary | every zombie frozen, 20 s, those that come too |
| Sunrise | legendary | everyone back up, the ones out as well. Can be burnt lying down |
| Featherweight | exotic | the dead float away |
| Haymaker | exotic | killed zombies fly ten times as hard |
| Porcelain | exotic | zombies shatter as they die |
| Disco Dead | exotic | the dead go through every colour |
| Party Popper | exotic | kills go off in confetti |
| Helium | exotic | zombies' voices are high |

## The card machine

You go in with **no card**. A card machine gives you one: use it, and one of
the five on your class comes out, turns over, and stands there **for you
alone**.

- **The first pull of a round is free.** The next costs 1250 points, the one
  after it 2500, then 3750, and so on, for each player by their own pulls,
  until the new round (`sv_zombies_card_cost`, `sv_zombies_card_step`). The
  price on the screen is yours. A Haggle halves the next one.
- **You have 10 seconds to take it** (`sv_zombies_card_time`). Left there, the
  machine takes it back. It is **not used up**: you have as many as before.
  The pull is gone, and what it cost.
- **Taking it is what uses it up** (one fewer of it, unless it is a common or
  an Exotic). As you do, it comes up on the screen for 6 seconds: the card
  turned over, its name and rarity, what it does, how long it lasts and what
  burns it (`Systems/Zombies/CardPop`; `STAYS`). Burn it and that goes at once.
- **You hold one card.** Another takes its place, and the one you held is gone.
- All of your five come out once before any comes again, and never the one in
  your hand.
- Bleed out, and the card in your hand is lost with your guns and perks. Going
  down and getting up again, or a Second Wind, keeps it.
- A machine sees to one player at a time. Companion soldiers leave it alone.

`sv_zombies_cards` (the lobby's **Card Machines** rule) says how many pulls each
player has a round: any number (-1), so many, or none (0).

**On a map**: any part or model tagged `ZombieCardMachine`. `Face` says which
side its screen is on; in a model, the part named `Screen` has it. Dev Tools >
Zombies > On the map puts one down. **A map with no card machine has no cards.**
The Depot has five: by the start, on the lake shore, in the Undercroft, on the
Hill and on the Rooftops. They are on the minimap, `MapColor` and
`NoMinimapIcon` as for a perk machine.

## Burning it

D-pad up or Z burns the card in your hand. It is on the screen, in the pouch on
top of the device your ammo is in ([ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md), The d-pad).

- One that would do nothing is not spent: Cold Snap with no zombie near, On
  the House with every perk, Boarded In on a map with no windows. You are told
  why. If it comes to nothing as it burns (the gun put away), it is back in
  your hand.
- One that lasts shows its seconds at the bottom of the screen.

## Getting them

- **Playing.** At the end of a game, by the rounds *you* lasted: a card at 5,
  two at 10, three at 15, up to five at 30, with a rare or an epic among them
  from 15 and 25. They are dealt on the game over screen.
- **Distilling.** Essence comes from playing (30 a match, 15 more for a win, 5
  a round of Zombies; less on custom servers, as credits). 100 of it distils
  into one random card. The odds are on the page, every time: 56% uncommon,
  28% rare, 12% epic, 4% legendary, and one in fifteen is an epic at least.
- **Choosing.** Every card that can be drawn can be had outright for a set
  price in Essence instead: 120, 250, 600 or 1800.
- **Melting** one you do not want gives some Essence back.
- **Exotics**, by a mission of their own (each is on its card in the menu), or
  from the developers:

| Exotic | How |
|---|---|
| Featherweight | finish a map's easter egg |
| Haymaker | 250 kills hand to hand |
| Porcelain | 1,000 kills to the head |
| Disco Dead | 25 teammates revived |
| Party Popper | reach round 25 by playing (starting there does not count) |
| Helium | given by the developers |

`card_award <player> <card> [n]` in the console gives one for good. Only the
experience's developers can use it, on any server, official ones too; the mod
menu's DATA page does the same, and takes them away ([SAVES.md](SAVES.md)). The
cheats `card_give` and `essence_give` are for trying things out: a live server
with cheats on saves nobody's cards.

## Never for money

Nothing here is sold for Robux, nor for anything Robux buys, and no player can
give, sell or swap a card. That is what keeps the random draw clear of both
sets of rules it could fall under:

- **Roblox** asks for odds, and closes random items to some players, when they
  are paid for with Robux or with something Robux buys
  ([paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)).
  These are not; the odds are shown anyway.
- **The Netherlands**: the regulator's objection to loot boxes was to prizes
  that can be traded for money
  ([its 2018 study](https://kansspelautoriteit.nl/publish/library/17/study_into_loot_boxes_-_a_treasure_or_a_burden_-_eng.pdf)).
  Cards belong to one account and cannot leave it, and cost nothing to play for.

This is how it was designed, not legal advice. **If you ever sell Essence or
cards, set `paid = true` in CardSettings**: the draw then closes for everyone
Roblox's PolicyService says may not be sold one. Have it looked at first.

## Adding one

1. A line in `CardSettings.cards`: `id`, `rarity`, `name`, `text`, and
   `seconds` if it lasts. Put it last, so the others keep their pictures, and
   give it an `image` of its own.
2. What it does, in `Gamemodes/Zombies/Cards`: `DO.<id> = function(self, plr,
   env, card)`. Return `false, "why"` if it came to nothing. `CAN.<id>` says
   why it cannot be burnt now; `END.<id>` takes off what lasted.
3. `tools/test_zombies_cards.lua` (in Glacier-Enfrosted, run by its check) burns every card there is, and works the machines.

An Exotic for a mission of your own: a line in `CardSettings.missions`, and
`Glacier.CardMission(plr, what, n)` where it is done.

## The pictures

`assets/cards/cards_1.png`, `cards_2.png` and `cards_3.png`, fifteen to a
sheet, the shared back after the last (`tools/art/cards.py` draws them), are
uploaded, their ids in `CardImages.SHEETS` in that order. After drawing them
again, upload them and put the new ids there; at 0 a plain card in its rarity's
colour stands in. The two sounds, `assets/sounds/card_pull.ogg` and
`card_burn.ogg`, are in `SoundKeys` (`card_pull`, `card_burn`).
