# The body: `avi_` settings

Everything to do with a body people see -- the puppet, the avatar laid over it, what it
wears and carries, how it falls -- is a setting that begins with `avi_`. `cvarlist avi_` in
the console lists them all with what they are now, and typing `avi_` suggests them.

**Whose**: *player* is each player's own, for their own screen, and kept with their
settings (most are on the Settings menu too). *Server* is the game's, the same for
everybody: the console of its host, Dev Tools, or a pack's mode while it runs
(`Glacier.Set("avi_r15", true)`, [PACKS.md](PACKS.md)).

## How it stands and moves

| Setting | Default | Whose | |
|---|---|---|---|
| `avi_facevelocity` | 1 | player | with the free camera (scrolled out), the body is turned the way you are really moving: a glide, the curve of a hop, a slide. 0: the way you press. How you move is the same either way ([CAMERA.md](CAMERA.md)) |
| `avi_look` | 1 | player | arms and heads aim where their player looks |
| `avi_lean` | 12 | server | degrees a body leans into its movement |
| `avi_leanrate` | 6 | server | how quickly it gets there |
| `avi_plantfeet` | 1 | player | feet stand on the floor in whatever pose plays |
| `avi_armsonly` | 1 | player | a weapon's poses move the arms only, so a crouch or a jump shows under them |
| `avi_weaponanims` | 1 | player | bodies play the weapon's own animations, as your arms on screen do |
| `avi_noturn` | 0 | player | 1: bodies are not turned to where their player faces (for a look at a pose) |
| `avi_hide` | 0 | player | 1: bodies are not drawn |

## R15, and the avatar's own animations ([R15.md](R15.md))

| Setting | Default | Whose | |
|---|---|---|---|
| `avi_r15` | 0 | server | every body in the world is seen on R15 |
| `avi_r15_npcs` | 1 | server | 0: players only |
| `avi_anims` | 0 | server | on R15, a player moves with their own avatar's animations |
| `avi_animspeed` | 1 | server | times how fast those play |
| `avi_footik` | 1 | server | on R15, feet are on the ground there is under each, on slopes and stairs, whichever animation plays; what a round hits goes with it |
| `avi_spawneffects` | 0 | server | a player's Roblox Plus spawn effect plays |

## Your own, and close to the camera

| Setting | Default | Whose | |
|---|---|---|---|
| `avi_firstperson` | 3 | player | what you see of yourself in first person: 0 nothing, 1 legs, 2 legs and arms, 3 arms (with empty hands) |
| `avi_spectate_body` | 0 | player | spectating in first person: the watched player's whole body, not just the arms |
| `avi_fadeoutdist` | 1 | player | first person: arms, and what is on them, fade this many studs from the camera, and are gone at two fifths of it. 0: never |
| `avi_fadeoutdist_third` | 4 | player | the same from outside, for all of you, with `avi_nearview` on |
| `avi_nearview` | 0 | player | what of you is right at the camera goes see-through in third person, and the arms on a weapon in first |
| `avi_seethrough` | 0 | player | third person: you go see-through while you are in the way of the camera or of what you aim at |
| `avi_seethrough_dist` | 5 | player | ...the camera nearer than this many studs |
| `avi_seethrough_amount` | 0.75 | player | ...this much: 0 solid, 1 gone |
| `avi_seethrough_inside` | 0.95 | player | ...and this much with the camera inside you, whether `avi_seethrough` is on or not |

## What is worn and carried

| Setting | Default | Whose | |
|---|---|---|---|
| `avi_holsters` | 1 | server | guns not in the hand are shown on backs and hips |
| `avi_holster_anims` | 1 | player | a gun is put away and drawn by hand |
| `avi_gear_looks` | 1 | server | worn gear's clothes and accessories go on the body |
| `avi_gear_jiggle` | 1 | player | slung guns and worn gear swing |
| `avi_gear_jiggle_scale` | 1 | player | ...times this much |
| `avi_gear_sounds` | 1 | player | ...and rattle on each step |
| `avi_tail_sway` | 1 | player | how much tails sway, 0 to 2 |
| `avi_ear_move` | 1 | player | how much ears move, 0 to 2 |
| `avi_hide_handheld` | 1 | server | an accessory in the hand is out of sight while the hand holds something |
| `avi_breath` | 1 | player | breath shows in the cold, 0 to 2 ([REGIONS.md](REGIONS.md)) |
| `avi_weather` | 0 | player | rain, water and frost show on everyone, not only on your own arms and gun |

## Falling down

| Setting | Default | Whose | |
|---|---|---|---|
| `avi_ragdolls` | 1 | player | the dead fall as bodies do. 0: a death animation |
| `avi_ragdoll_time` | 10 | player | seconds one lies there |
| `avi_ragdoll_max` | 10 | player | the most at once |
| `avi_ragdoll_force` | 1 | player | how hard the killing blow throws one |
| `avi_ragdoll_friction` | 1 | player | stiffness in the joints; 0 swings freely |
| `avi_ragdoll_command` | 1 | server | players may go limp with `ragdoll` |

## What is not in here

The arms and the gun on your screen (`vm_`, `viewmodel_`), the camera (`cl_camera_`,
`sv_camera_`, `cl_thirdperson_collide`, `cl_deathcam`), how you move (`mv_`, `sv_`), names
over heads (`cl_names`, `sv_names`) and blood (`cl_gore`, `sv_blood`).

## The names before Glacier 1.6

These settings had other names, and those still work wherever a name is given: settings a
player saved, binds, the console (which says the new name), and packs made before. Write the
new one: an old name is in no list. The table is `RENAMED` in `GlacierModules/Config`;
a cvar renamed later goes in there too, and `tools/test_names.lua` checks it.

| Before | Now |
|---|---|
| `cl_lookPose` | `avi_look` |
| `mv_puppetLean` | `avi_lean` |
| `mv_puppetLeanRate` | `avi_leanrate` |
| `cl_plantFeet` | `avi_plantfeet` |
| `cl_puppetArmsOnly` | `avi_armsonly` |
| `cl_sharedWeaponAnims` | `avi_weaponanims` |
| `cl_noOrient` | `avi_noturn` |
| `cl_hidepuppet` | `avi_hide` |
| `roblox_r15` | `avi_r15` |
| `roblox_r15_npcs` | `avi_r15_npcs` |
| `roblox_avataranims` | `avi_anims` |
| `roblox_animspeed` | `avi_animspeed` |
| `roblox_spawneffects` | `avi_spawneffects` |
| `cl_firstPersonBody` | `avi_firstperson` |
| `spec_firstPersonBody` | `avi_spectate_body` |
| `cl_nearview` | `avi_nearview` |
| `cl_thirdperson_fade` | `avi_seethrough` |
| `cl_thirdperson_fadedist` | `avi_seethrough_dist` |
| `cl_thirdperson_fadeamount` | `avi_seethrough_amount` |
| `cl_thirdperson_fadeinside` | `avi_seethrough_inside` |
| `sv_holsters` | `avi_holsters` |
| `cl_holster_anims` | `avi_holster_anims` |
| `sv_gear_looks` | `avi_gear_looks` |
| `cl_gear_jiggle` | `avi_gear_jiggle` |
| `cl_gear_jiggle_scale` | `avi_gear_jiggle_scale` |
| `cl_gear_sounds` | `avi_gear_sounds` |
| `cl_tail_sway` | `avi_tail_sway` |
| `cl_ear_move` | `avi_ear_move` |
| `sv_hide_handheld` | `avi_hide_handheld` |
| `cl_weather_bodies` | `avi_weather` |
| `cl_ragdolls` | `avi_ragdolls` |
| `cl_ragdoll_time` | `avi_ragdoll_time` |
| `cl_ragdoll_max` | `avi_ragdoll_max` |
| `cl_ragdoll_force` | `avi_ragdoll_force` |
| `cl_ragdoll_friction` | `avi_ragdoll_friction` |
| `sv_ragdoll_command` | `avi_ragdoll_command` |
