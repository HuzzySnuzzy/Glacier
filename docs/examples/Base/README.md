# The old Base pack

This was the repo's built-in starter pack. The core content now comes from the
**Glacier1 Base Pack** on Roblox (asset 126380397734028, listed in
`src/ServerScriptService/Glacier1/PackList.luau`), so this folder is no longer
built into the place.

It is kept as reference: `Weapons/ak47.luau` and `Items/Apple.luau` document
every field a weapon or item module can have, and `Items/` still has the
Flashbang, HEGrenade, SmokeGrenade and Torch, which the core pack does not
carry. To use any of them, copy the module (with a Model of the same name)
into a pack's `Weapons/` or `Items/` -- see docs/PACKS.md.
