-- ModuleScript: ReplicatedStorage.GlacierModules.Inventory
-- Slot contents as ITEMS, not class-name strings.
--
-- The bug this exists to kill: ammo used to be a player-level field
-- (State.currentAmmo) that loadWeaponStats overwrote from stats.magSize on
-- every slot change. Ammo is a property of the WEAPON INSTANCE, not of the
-- player holding it -- which is also precisely what makes drop/pickup work,
-- since a dropped rifle has to remember it was on its last eight rounds.
--
-- AUTHORITY: on the client this is a PREDICTION. The server owns the real
-- inventory and pushes corrections; nothing here should be treated as
-- trustworthy by server code that receives it over a remote.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))
local AmmoTypes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AmmoTypes"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Inventory = {}

--=====================================================================
-- THE SLOTS
--=====================================================================
-- ONE list, and everything else about slots is derived from it: the count,
-- the numeric constants, the console spellings, the wire format's length and
-- the order a loadout fills. Adding a slot is a line here and nothing else,
-- which is the point -- the previous three hard-coded constants were fine
-- while everything you could hold was a gun.
--
-- `key` is what a loadout spec calls the slot ({ primary = "AK47" }), and
-- `aliases` are the extra spellings the console accepts.
Inventory.SLOTS = {
	{ key = "primary" },
	{ key = "secondary", aliases = { "pistol" } },
	{ key = "melee",     aliases = { "knife" } },
	-- Where an item that is not a weapon goes: a torch, food, a tool. Named
	-- for what it is FOR rather than what it is, because "the fourth slot"
	-- stops being a useful name the moment there is a fifth.
	{ key = "utility",   aliases = { "gear", "tool", "item" } },
	-- Six more, unnamed, for a hotbar of ten. How many are in play is
	-- mp_slots; a CS-style mode leaves it at four and never sees these.
	{ key = "slot5" }, { key = "slot6" }, { key = "slot7" },
	{ key = "slot8" }, { key = "slot9" }, { key = "slot10" },
}

Inventory.SLOT_COUNT = #Inventory.SLOTS

-- Names, for messages. Built from the list rather than restated.
Inventory.SLOT_NAMES = {}
local NAME_TO_SLOT = {}

for index, slot in ipairs(Inventory.SLOTS) do
	Inventory.SLOT_NAMES[index] = slot.key
	NAME_TO_SLOT[slot.key] = index
	for _, alias in ipairs(slot.aliases or {}) do
		NAME_TO_SLOT[alias] = index
	end
	-- SLOT_PRIMARY, SLOT_UTILITY and friends, so callers read as they did.
	Inventory["SLOT_" .. slot.key:upper()] = index
end

--=====================================================================
-- ITEMS
--=====================================================================

-- id is assigned by the SERVER. A client-minted id is fine for a predicted
-- pickup but must be replaced by the server's on confirmation, or two clients
-- can end up believing they hold the same rifle.
local nextLocalId = 0
local function localId()
	nextLocalId += 1
	return "L" .. nextLocalId
end

-- A per-instance bag. Anything that belongs to THIS weapon rather than to its
-- class lives here -- a skin, attachments, a kill count, an editor override --
-- and it travels with the item through serialisation, a drop and a pickup.
--
-- Copied rather than referenced, or two items built from the same opts table
-- would share one bag and editing either would edit both.
local function copyData(source)
	local out = {}
	if type(source) ~= "table" then return out end
	for key, value in pairs(source) do
		out[key] = (type(value) == "table") and copyData(value) or value
	end
	return out
end

Inventory.CopyData = copyData

-- How many slots are in play (mp_slots), and whether anything may go in any
-- of them (mp_slotrules "free"). Read live, so a mode can change them.
function Inventory.ActiveCount()
	local n = math.floor(tonumber(Config.Values.mp_slots) or 4)
	return math.clamp(n, 1, Inventory.SLOT_COUNT)
end

-- How many are SHOWN (mp_slots_shown): on the hotbar and the wheel, and
-- taken by their keys. Never more than are in play.
function Inventory.ShownCount()
	local all = Inventory.ActiveCount()
	local n = math.floor(tonumber(Config.Values.mp_slots_shown) or 0)
	if n <= 0 then return all end
	return math.min(n, all)
end

function Inventory.FreeSlots()
	return Config.Values.mp_slotrules == "free"
end

-- opts: { ammo, reserve, id, data, count }. Omitted ammo/reserve start full;
-- count is how many of it the slot holds -- a stack of bandages is one item
-- with a count, and a rifle is one item with a count of 1.
function Inventory.NewItem(name, opts)
	local class, stats = WeaponRegistry.Resolve(name)
	if not class then
		warn("[Inventory] unknown weapon: " .. tostring(name))
		return nil
	end

	opts = opts or {}

	-- A knife has no magSize. Leaving ammo nil would make Weapons.Update read
	-- it as zero and dry-fire forever, so mark the item instead and let the
	-- fire path skip the ammo check entirely.
	local usesAmmo = type(stats.magSize) == "number"

	return {
		-- The id is the weapon's IDENTITY. Carried through a drop and a pickup
		-- rather than minted fresh, so the rifle you throw down is the same
		-- rifle when someone takes it -- which is what lets anything else keyed
		-- on the item survive the round trip.
		id       = opts.id or localId(),
		class    = class,
		usesAmmo = usesAmmo,
		ammo     = usesAmmo and (opts.ammo    or stats.magSize)    or 0,
		reserve  = usesAmmo and (opts.reserve or stats.maxReserve) or 0,
		count    = math.max(1, math.floor(tonumber(opts.count) or 1)),
		data     = copyData(opts.data),
	}
end

-- Per-instance field access, so callers do not have to know whether the bag
-- exists yet.
function Inventory.GetData(item, key)
	if not (item and item.data) then return nil end
	return item.data[key]
end

function Inventory.SetData(item, key, value)
	if not item then return nil end
	if not item.data then item.data = {} end
	item.data[key] = value
	return value
end

function Inventory.Stats(item)
	return item and WeaponRegistry.Stats(item.class) or nil
end

-- A GUN, as the switch key means it: not a blade, nor what is thrown, a
-- shield, or anything with no trigger to pull (a bandage, a plank).
function Inventory.IsGun(item)
	local s = Inventory.Stats(item)
	return type(s) == "table" and type(s.fireRate) == "number" and s.throwable == nil
		and s.shield == nil and s.slot ~= "melee"
end

--=====================================================================
-- SLOTS
--=====================================================================

local function slots(state)
	if not state.slots then state.slots = {} end
	return state.slots
end

-- Bumped on every structural change. Visuals watches this alongside
-- activeSlot, so dropping a rifle and picking up a different one into the
-- SAME slot still rebuilds the model and track sets.
local function touch(state)
	state.inventoryRev = (state.inventoryRev or 0) + 1
end

function Inventory.Get(state, slot)
	return slots(state)[slot]
end

-- THE NEXT GUN, for the switch key (Input: nextgun): the guns carried, in the
-- order of their slots and round again -- first, second, first; or, with a
-- third, first, second, third, first. Empty slots and everything that is not a
-- gun are passed over. Something else in hand (a knife, a shield): back to
-- `last`, the gun held before it. `past`: on from `last` all the same (a
-- grenade is being thrown: that gun is only out of sight for the moment).
-- nil: there is no other gun.
function Inventory.NextGun(state, last, past)
	local count = Inventory.ShownCount()
	local function gun(i)
		return i ~= nil and i >= 1 and i <= count and Inventory.IsGun(Inventory.Get(state, i))
	end
	local at = state.activeSlot
	if not gun(at) then
		if gun(last) and not past then return last end
		at = gun(last) and last or 0
	end
	for step = 1, count do
		local i = (at - 1 + step) % count + 1
		if gun(i) then return i ~= state.activeSlot and i or nil end
	end
	return nil
end

function Inventory.Active(state)
	return slots(state)[state.activeSlot]
end

function Inventory.Set(state, slot, item)
	slots(state)[slot] = item
	touch(state)
	-- A gun of an ammo class brings its rounds to the player's pool for that
	-- class as it is taken; what does not fit stays with the gun.
	Inventory.AbsorbReserve(state, item)
	return item
end

function Inventory.Clear(state, slot)
	local old = slots(state)[slot]
	slots(state)[slot] = nil
	touch(state)
	return old
end

-- HOW MANY OF A THING ONE SLOT HOLDS: the item's `stack` (or a survival
-- pack's survival.stack), else 1. Grenades stack; a rifle does not.
function Inventory.StackOf(name)
	local _, stats = WeaponRegistry.Resolve(name)
	if type(stats) ~= "table" then return 1 end
	local n = tonumber(stats.stack)
		or (type(stats.survival) == "table" and tonumber(stats.survival.stack))
		or 1
	return math.max(math.floor(n), 1)
end

function Inventory.Give(state, slot, name, opts)
	local item = Inventory.NewItem(name, opts)
	if not item then return nil end
	return Inventory.Set(state, slot, item)
end

--=====================================================================
-- AMMO POOLS
--=====================================================================
-- A weapon whose module names an `ammoType` (AmmoTypes: pistol, smg, ar,
-- shotgun, lmg, sniper, and any a pack adds) reloads from the PLAYER'S pool
-- of that type, shared by every gun of the class: state.ammoPool[type].
-- What a gun of that kind still carries of its own (item.reserve -- the
-- rounds it came with that did not fit in the pool) is spent after the pool.
--
-- A weapon without ammoType keeps its own reserve on the item, exactly as
-- before; none of this touches it.
--
-- The pool lives on the inventory, so it goes where the inventory goes:
-- gone with it on death, cleared with it on unload, pushed to the client
-- with it (InventorySync's ammoPool).

function Inventory.AmmoType(item)
	if not (item and item.usesAmmo) then return nil end
	return AmmoTypes.Of(WeaponRegistry.Stats(item.class))
end

function Inventory.Pool(state)
	if type(state.ammoPool) ~= "table" then state.ammoPool = {} end
	return state.ammoPool
end

function Inventory.AmmoOf(state, key)
	return math.max(0, math.floor(tonumber(Inventory.Pool(state)[key]) or 0))
end

-- Adds up to n rounds of a type, no further than the type can be carried.
-- Returns how many went in.
function Inventory.AddAmmo(state, key, n)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 or not AmmoTypes.Def(key) then return 0 end
	local pool = Inventory.Pool(state)
	local have = Inventory.AmmoOf(state, key)
	local room = math.max(0, AmmoTypes.Carry(key) - have)
	local add = math.min(n, room)
	if add > 0 then pool[key] = have + add end
	return add
end

-- Takes up to n rounds of a type; returns how many it took.
function Inventory.TakeAmmo(state, key, n)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 then return 0 end
	local have = Inventory.AmmoOf(state, key)
	local take = math.min(n, have)
	if take > 0 then Inventory.Pool(state)[key] = have - take end
	return take
end

-- An item of an ammo class hands its own reserve to the pool, as much as
-- fits. Called as an item enters a slot (Set), on the server and in a
-- client's prediction alike; a server push does not call it (ApplyAll),
-- so nothing is counted twice.
function Inventory.AbsorbReserve(state, item)
	local key = Inventory.AmmoType(item)
	if not key then return 0 end
	local own = math.max(0, math.floor(tonumber(item.reserve) or 0))
	if own <= 0 then return 0 end
	local added = Inventory.AddAmmo(state, key, own)
	item.reserve = own - added
	return added
end

-- WHAT A WEAPON CAN RELOAD FROM: the pool and its own leftover, for a gun
-- of an ammo class; its own reserve for any other.
function Inventory.Reserve(state, item)
	if not item then return 0 end
	local key = Inventory.AmmoType(item)
	local own = math.max(0, math.floor(tonumber(item.reserve) or 0))
	if not key then return own end
	return Inventory.AmmoOf(state, key) + own
end

-- Moves up to n rounds out of what a weapon reloads from -- the pool first,
-- then its own -- and returns how many. The CALLER puts them in the
-- magazine. The one reload rule, used by the client's prediction and the
-- server's reload alike, so the two cannot disagree.
function Inventory.TakeReserve(state, item, n)
	if not item then return 0 end
	n = math.max(0, math.floor(tonumber(n) or 0))
	local key = Inventory.AmmoType(item)
	local taken = 0
	if key then taken = Inventory.TakeAmmo(state, key, n) end
	local own = math.max(0, math.floor(tonumber(item.reserve) or 0))
	local more = math.min(n - taken, own)
	item.reserve = own - more
	return taken + more
end

-- THE ROUNDS OF A GUN LYING THERE (`from`, its item) for one you carry of the
-- same kind: into what that reloads from, as much as fits -- its pool (an ammo
-- class), else its own reserve, up to its module's maxReserve. The loose
-- ones go first, then those in its magazine. Returns how many, and the pool's
-- key. The server's; the client is told, and does Gained.
function Inventory.TakeRounds(state, item, from)
	local stats = Inventory.Stats(item)
	local size = type(stats) == "table" and tonumber(stats.magSize) or nil
	if not size or size == math.huge or type(from) ~= "table" then return 0 end
	local function whole(v) return math.max(0, math.floor(tonumber(v) or 0)) end
	local loose, loaded = whole(from.reserve), whole(from.ammo)
	if loose + loaded <= 0 then return 0 end
	local key, took = Inventory.AmmoType(item), 0
	if key then
		took = Inventory.AddAmmo(state, key, math.min(loose + loaded, 1e6))
	else
		local own, most = whole(item.reserve), tonumber(stats.maxReserve) or 0
		took = own < most and math.min(loose + loaded, most - own) or 0
		item.reserve = own + took
	end
	local spare = math.min(took, loose)
	from.reserve, from.ammo = loose - spare, loaded - (took - spare)
	return took, key
end

-- What TakeRounds gave, on the client: added to what it has, never a count of
-- the server's -- shots it has not heard of yet would come back as rounds.
function Inventory.Gained(state, slot, key, n)
	n = math.max(0, math.floor(tonumber(n) or 0))
	local item, active = Inventory.Get(state, slot), Inventory.Active(state)
	if key then
		n = Inventory.AddAmmo(state, key, n)
	elseif item then
		item.reserve = (tonumber(item.reserve) or 0) + n
	end
	if active and (key and Inventory.AmmoType(active) == key or not key and active == item) then
		state.reserveAmmo = (tonumber(state.reserveAmmo) or 0) + n
	end
	return item
end

-- The pool as it goes on the wire, and back: { [type] = count }, positive
-- whole numbers of known types only.
function Inventory.SerializePool(state)
	local out = {}
	for key, n in pairs(Inventory.Pool(state)) do
		n = math.floor(tonumber(n) or 0)
		if n > 0 then out[key] = n end
	end
	return out
end

function Inventory.ApplyPool(state, packet)
	local pool = {}
	if type(packet) == "table" then
		for key, n in pairs(packet) do
			n = math.floor(tonumber(n) or 0)
			if type(key) == "string" and n > 0 then pool[key] = n end
		end
	end
	state.ammoPool = pool
end

--=====================================================================
-- SLOT RULES
--=====================================================================
-- A weapon module declares `slot = "primary" | "secondary" | "melee"`, or
-- "any" (equivalently: leaves the field out) when it fits anywhere. A weapon
-- with a designated slot can ONLY go there -- `primary glock` is refused
-- rather than quietly parked in the rifle slot.
--
-- Numbers are accepted too, so a module can say slot = 2 if it prefers.

-- "secondary" | 2 | "2" -> 2. Anything else (including "any" and nil) -> nil.
function Inventory.SlotIndex(value)
	if type(value) == "number" then
		local i = math.floor(value)
		return (i >= 1 and i <= Inventory.SLOT_COUNT) and i or nil
	end
	if type(value) ~= "string" then return nil end

	local lower = string.lower(value)
	if lower == "any" or lower == "" then return nil end

	local numeric = tonumber(lower)
	if numeric then return Inventory.SlotIndex(numeric) end
	return NAME_TO_SLOT[lower]
end

function Inventory.SlotName(slot)
	return Inventory.SLOT_NAMES[slot] or ("slot " .. tostring(slot))
end

-- The slot a class is LOCKED to, or nil when it may go anywhere. nil is
-- returned for an unknown class as well; callers resolve the class first.
function Inventory.DesignatedSlot(name)
	local _, stats = WeaponRegistry.Resolve(name)
	if not stats then return nil end
	return Inventory.SlotIndex(stats.slot)
end

-- Returns ok, reason. The reason names both slots, since "can't do that" on a
-- console leaves you guessing which end was wrong.
function Inventory.CanUseSlot(name, slot)
	if type(slot) ~= "number" or slot < 1 or slot > Inventory.ActiveCount() then
		return false, ("there is no slot %s"):format(tostring(slot))
	end
	if Inventory.FreeSlots() then return true end
	local designated = Inventory.DesignatedSlot(name)
	if not designated or designated == slot then return true end

	local class = WeaponRegistry.Class(name) or name
	return false, ("%s only fits the %s slot, not %s")
		:format(tostring(class), Inventory.SlotName(designated), Inventory.SlotName(slot))
end

-- Which slot a class belongs in, so pickup doesn't need the caller to know.
--
-- `hint` is a PREFERENCE, not a demand -- typically the player's active slot,
-- so `give` swaps what you're holding. A designated slot always wins over it:
-- `give glock` while holding a rifle means "put this pistol where pistols go",
-- not "refuse, because you're holding the rifle".
--
-- A caller stating a slot it actually requires (the primary/secondary/melee
-- commands) validates with CanUseSlot first -- that is the demand, and it is
-- the one that errors on a mismatch.
--
-- Returns slot | nil, reason.
-- `state` (optional) is the inventory it is going into: with free slots the
-- answer is its first EMPTY slot, so picking something up never swaps out
-- what you hold while there is room beside it.
function Inventory.SlotFor(name, hint, state)
	local _, stats = WeaponRegistry.Resolve(name)
	if not stats then return nil, ("unknown weapon: " .. tostring(name)) end

	if Inventory.FreeSlots() then
		-- POCKETS (slots past mp_slots_shown) are for what is thrown, never
		-- held: a grenade goes in one first, and anything else never does.
		local all, count = Inventory.ActiveCount(), Inventory.ShownCount()
		local thrown = type(stats.throwable) == "table"
		if state then
			for i = thrown and count + 1 or all + 1, all do
				if not Inventory.Get(state, i) then return i end
			end
			for i = 1, count do
				if not Inventory.Get(state, i) then return i end
			end
		end
		local h = Inventory.SlotIndex(hint)
		return (h and h <= count) and h or 1
	end

	return Inventory.SlotIndex(stats.slot)
		or Inventory.SlotIndex(hint)
		or Inventory.SLOT_PRIMARY
end
--=====================================================================
-- LOADOUTS
--=====================================================================

-- THE EMPTY SLOT, as a loadout spells it. Loadouts cross remotes as tables of
-- names, where a nil would collapse the table's shape, so "nothing here" is
-- written "Non" (WeaponCommandsServer, GunGame) -- or none, "-" or "". It
-- means NO ITEM, not the Non weapon: giving that one filled every slot of a
-- fresh spawn with a "Non" nobody asked for.
local EMPTY_NAMES = { non = true, none = true, ["-"] = true, [""] = true }

function Inventory.IsEmptyName(name)
	return type(name) == "string" and EMPTY_NAMES[string.lower(name:match("^%s*(.-)%s*$"))] == true
end

-- spec: { primary = "AK47", secondary = "Glock", melee = "Knife" }
-- Any omitted slot is left EMPTY, not left alone -- a loadout is a complete
-- statement of what the player carries, so a round-start kit can't silently
-- inherit last round's rifle.
--
-- Each entry may also be a table: { class = "AK47", ammo = 12, reserve = 30 }.
function Inventory.ApplyLoadout(state, spec)
	if type(spec) ~= "table" then return end

	-- By slot KEY, or by position. Read off the slot list, so a loadout can
	-- fill a slot that was added after this function was written.
	local byIndex = {}
	for index, slot in ipairs(Inventory.SLOTS) do
		byIndex[index] = spec[slot.key] or spec[index]
	end

	local s = slots(state)
	for i = 1, Inventory.SLOT_COUNT do
		local entry = byIndex[i]
		if Inventory.IsEmptyName(entry) or (type(entry) == "table" and Inventory.IsEmptyName(entry.class)) then
			s[i] = nil
		elseif type(entry) == "string" then
			s[i] = Inventory.NewItem(entry)
		elseif type(entry) == "table" then
			s[i] = Inventory.NewItem(entry.class, entry)
		else
			s[i] = nil
		end
	end

	-- Clear the legacy strings, or MigrateLegacy overwrites this next frame.
	state.primary, state.secondary, state.melee = nil, nil, nil

	-- The kit's ammo, and only the kit's: a loadout is the whole of what
	-- the player carries, rounds included. Each gun of an ammo class brings
	-- what it came with to the pool.
	state.ammoPool = {}
	for i = 1, Inventory.SLOT_COUNT do
		if s[i] then Inventory.AbsorbReserve(state, s[i]) end
	end

	touch(state)

	-- Select the best slot the player actually has, rather than assuming 1.
	local want = state.activeSlot
	if not s[want] then
		want = Inventory.SLOT_PRIMARY
		for i = 1, Inventory.SLOT_COUNT do
			if s[i] then want = i break end
		end
	end
	state.activeSlot = want

	Inventory.Pull(state)
end

--=====================================================================
-- LIVE STATE BRIDGE
--=====================================================================
-- State.currentAmmo / State.reserveAmmo stay the live working values, so the
-- HUD, Crosshair and anything else reading them needs no change. They are a
-- CACHE of the active item, not the truth.

function Inventory.Pull(state)
	local item = Inventory.Active(state)
	if not item then
		state.currentAmmo, state.reserveAmmo = 0, 0
		return nil
	end
	state.currentAmmo = item.ammo
	state.reserveAmmo = Inventory.Reserve(state, item)
	return item
end

-- Call after ANY mutation of currentAmmo/reserveAmmo. Cheap (two writes), and
-- calling it eagerly rather than only on unequip means a mid-swap or a
-- disconnect can't silently discard a magazine.
function Inventory.Push(state)
	local item = Inventory.Active(state)
	if not item then return end
	item.ammo    = state.currentAmmo or 0
	-- A gun of an ammo class reloads through TakeReserve, which spends the
	-- pool and its own leftover where they are; state.reserveAmmo is their
	-- SUM, for the HUD, and writing it back would turn the pool into the
	-- gun's own rounds.
	if not Inventory.AmmoType(item) then
		item.reserve = state.reserveAmmo or 0
	end
end

--=====================================================================
-- WIRE FORMAT
--=====================================================================

function Inventory.Serialize(item)
	if not item then return nil end
	return {
		id = item.id, class = item.class,
		ammo = item.ammo, reserve = item.reserve,
		count = (item.count or 1) > 1 and item.count or nil,
		-- Copied on the way out as well: the receiver owns its copy, and a
		-- serialised packet that shared the live table would let a client
		-- mutate the server's item by editing what it was handed.
		data = next(item.data or {}) and copyData(item.data) or nil,
	}
end

function Inventory.Deserialize(packet)
	if type(packet) ~= "table" then return nil end
	return Inventory.NewItem(packet.class, {
		id = packet.id, ammo = packet.ammo, reserve = packet.reserve,
		data = packet.data, count = packet.count,
	})
end

function Inventory.SerializeAll(state)
	local out = {}
	for i = 1, Inventory.SLOT_COUNT do
		out[i] = Inventory.Serialize(slots(state)[i]) or false
	end
	return out
end

-- A server push is a CORRECTION, not necessarily a change of weapon.
--
-- This used to rebuild every slot and touch() unconditionally, which bumps
-- inventoryRev -- and Visuals reads that as "this slot holds something else
-- now" and replays the draw animation. Once the server started pushing after a
-- reload, that meant the gun re-equipped itself every time you reloaded.
--
-- A slot whose id and class are unchanged is the SAME weapon with new counts,
-- so its numbers are written in place and nothing is rebuilt. Only a genuine
-- swap -- a different weapon, or an empty slot filling -- is structural.
function Inventory.ApplyAll(state, packet)
	if type(packet) ~= "table" then return end

	local s = slots(state)
	local structural = false
	local recounted = false

	for i = 1, Inventory.SLOT_COUNT do
		local entry = (type(packet[i]) == "table") and packet[i] or nil
		local existing = s[i]

		if not entry then
			if existing then
				s[i] = nil
				structural = true
			end
		elseif existing and existing.id == entry.id and existing.class == entry.class then
			existing.ammo    = entry.ammo or existing.ammo
			existing.reserve = entry.reserve or existing.reserve
			if entry.data then existing.data = copyData(entry.data) end
			-- The same stack with a different count (a bandage used out of
			-- ten) is not a new item, but it is not the same number either.
			-- Counted separately from inventoryRev, which would replay the
			-- draw animation for it.
			local count = math.max(1, math.floor(tonumber(entry.count) or 1))
			if (existing.count or 1) ~= count then
				existing.count = count
				recounted = true
			end
		else
			s[i] = Inventory.Deserialize(entry)
			structural = true
		end
	end

	-- Or MigrateLegacy rebuilds from the stale strings next frame and wipes
	-- whatever the server just told us we have.
	state.primary, state.secondary, state.melee = nil, nil, nil

	if structural then touch(state) end
	if recounted then state.inventoryCountRev = (state.inventoryCountRev or 0) + 1 end
	Inventory.Pull(state)
end
--=====================================================================
-- LEGACY BRIDGE
--=====================================================================
-- Whatever currently assigns State.primary / .secondary / .melee as strings
-- keeps working: those are read once and converted. Delete this, and the call
-- in Visuals.Update, once the loadout path writes items directly.

function Inventory.MigrateLegacy(state)
	-- The three legacy string fields only ever covered the three original
	-- slots; anything past them was never expressible this way.
	local legacy = { state.primary, state.secondary, state.melee }
	local s = slots(state)
	local changed = false

	for i = 1, Inventory.SLOT_COUNT do
		local name = legacy[i]
		if type(name) == "string" and name ~= "" then
			local class = WeaponRegistry.Class(name)
			-- Only rebuild when the class actually differs, or a loadout
			-- string left in place would wipe the item's ammo every frame.
			if class and (not s[i] or s[i].class ~= class) then
				s[i] = Inventory.NewItem(class)
				changed = true
			end
		elseif s[i] and name == "" then
			s[i] = nil
			changed = true
		end
	end

	if changed then touch(state) end
	return changed
end

return Inventory