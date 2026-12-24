-- ModuleScript: Entropy_Station/Server
--
-- Everything that changes the world, decided here and only here: what is in
-- each bag and box, what gets crafted, what gets built and where, doors and
-- lamps, hunger and thirst. The client asks (Shared.REMOTE_ACTION) and is
-- told the result (Shared.REMOTE_STATE); it never decides.
--
-- WHAT LIVES WHERE
--   bags        one per player, Shared.BAG_SIZE stacks, lost into a dropped
--               bag on death
--   boxes       storage crates, loot boxes, dropped bags -- containers in the
--               world, keyed by their Model or Part
--   drops       a stack lying on the ground: a clone of the item's model,
--               picked up with +use
--   builds      what players placed, in workspace.EntropyBuilds, owned by
--               whoever placed it (OwnerId)
--
-- Every world interaction goes through the engine's +use: things here are
-- tagged GlacierUse, with UseVerb/UseLabel for the prompt, and arrive back
-- through Glacier.On("Used") once the engine has checked range.

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local HttpService = game:GetService("HttpService")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Water = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local Regions = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
-- GAME TIME (host_timescale) for everything that happens over time here:
-- needs, breath, sickness, refills, how long a drop lies. The rate limits on
-- what a client sends stay on the real clock.
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local Shared = require(script.Parent:WaitForChild("Shared"))

local Server = {}
Server.LastSpot = {}         -- [Player] = the CFrame they last stood at alive, facing; nil once dead (saved: SAVES)

local USE_TAG = "GlacierUse"
local DROP_LIFE = 600       -- seconds a stack or a dropped bag lies on the ground
local LOOT_SLOTS = 8

-- LOOT TABLES, by the LootTable attribute on a EntropyLoot box. Each roll
-- picks one entry by weight: { class, min, max, weight }.
local LOOT = {
	storage = { rolls = { 2, 4 }, entries = {
		{ "ScrapMetal", 1, 3, 30 }, { "Pipe", 1, 1, 10 }, { "Tape", 1, 2, 12 },
		{ "Plastic", 1, 2, 15 }, { "Wire", 1, 2, 15 }, { "Cloth", 1, 2, 10 },
	} },
	office = { rolls = { 1, 3 }, entries = {
		{ "Circuit", 1, 1, 15 }, { "Battery", 1, 1, 15 }, { "Plastic", 1, 2, 20 },
		{ "Wire", 1, 2, 20 }, { "Tape", 1, 1, 15 }, { "Cloth", 1, 2, 15 },
	} },
	kitchen = { rolls = { 1, 3 }, entries = {
		{ "RationBar", 1, 2, 30 }, { "CannedFood", 1, 1, 25 }, { "WaterBottle", 1, 2, 35 },
		{ "Plastic", 1, 1, 10 },
	} },
	medical = { rolls = { 1, 2 }, entries = {
		{ "Bandage", 1, 2, 40 }, { "Cloth", 1, 3, 35 }, { "FirstAidKit", 1, 1, 5 },
		{ "WaterBottle", 1, 1, 20 },
	} },
}

local G                       -- the Glacier facade, from the system context
local stateRemote, actionRemote
local buildsFolder, dropsFolder

local bags = {}               -- [Player] = box
local needs = {}              -- [Player] = { hunger, thirst }
local opened = {}             -- [Player] = the container Instance they have open
local lastPos = {}            -- [Player] = where they last stood alive
local lastAction = {}         -- [Player] = os.clock(), for the rate limit
local boxes = setmetatable({}, { __mode = "k" })     -- [Instance] = box
local dropInst = setmetatable({}, { __mode = "k" })  -- [drop Model] = the slot's inst, for one particular thing
local refillAt = setmetatable({}, { __mode = "k" })  -- [loot Instance] = GameClock.Now()
local stripped = setmetatable({}, { __mode = "k" })  -- [junk Instance] = true while it is stripped
local sleeping = {}           -- [Player] = { bed, rate, frozenWas } while asleep
local spawnBed = {}           -- [Player] = the bed they last lay down in
local skills = {}             -- [Player] = { [skill] = xp }
local worn = {}               -- [Player] = { [gear slot] = class }
local seen = {}               -- [Player] = { [class] = true }: what they have picked up (DISCOVERY)
local effects = {}            -- [Player] = { soiledUntil, sickUntil }
local drankAt = {}            -- [Player] = os.clock() of their last sip
local wake                    -- forward: THE FACILITY, below
-- RESEARCH IS THE FACILITY'S, not one person's: what anyone has analyzed,
-- everyone can make -- as in Abiotic Factor, where the team learns together.
local known = {}              -- [class] = true

--=====================================================================
-- STATE TO THE CLIENT
--=====================================================================

local function folder(name)
	local f = workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = workspace
	end
	return f
end

local function bagOf(plr)
	local bag = bags[plr]
	if not bag then
		bag = Shared.NewBox(Shared.BAG_SIZE)
		bags[plr] = bag
	end
	return bag
end

-- 100 is fine, 0 is trouble, for all four: fed, watered, rested, and a
-- bladder that is not about to give out.
local function freshNeeds()
	return { hunger = 100, thirst = 100, fatigue = 100, bladder = 100 }
end

local function needsOf(plr)
	local n = needs[plr]
	if not n then
		n = freshNeeds()
		needs[plr] = n
	end
	return n
end

local function effectsOf(plr)
	local e = effects[plr]
	if not e then
		e = { soiledUntil = 0, sickUntil = 0 }
		effects[plr] = e
	end
	return e
end

local function skillsOf(plr)
	local s = skills[plr]
	if not s then
		s = {}
		for _, name in ipairs(Shared.SKILLS) do s[name] = 0 end
		skills[plr] = s
	end
	return s
end

-- What the HUD lists under the bars.
local function statusOf(plr)
	local n, e, now = needsOf(plr), effectsOf(plr), GameClock.Now()
	local list = {}
	if sleeping[plr] then table.insert(list, "Asleep") end
	if n.fatigue <= 0 then table.insert(list, "Exhausted")
	elseif n.fatigue <= 15 then table.insert(list, "Tired") end
	if n.bladder <= 20 then table.insert(list, "Desperate") end
	if now < e.soiledUntil then table.insert(list, "Soiled") end
	if now < e.sickUntil then table.insert(list, "Sick") end
	return list
end

-- false for an empty slot, never nil: a nil inside an array does not
-- survive a remote.
local function serialize(box)
	local slots = {}
	for i = 1, box.size do
		local s = box.slots[i]
		-- A particular weapon's magazine and reserve ride along, for the
		-- details panel; nothing else is told about the instance.
		slots[i] = s and { s.class, s.count, s.inst and tonumber(s.inst.ammo) or nil,
			s.inst and tonumber(s.inst.reserve) or nil } or false
	end
	return { size = box.size, slots = slots }
end

--=====================================================================
-- GEAR: worn, not held -- its class bonuses while it is on
--=====================================================================

local function wornOf(plr)
	local w = worn[plr]
	if not w then
		w = {}
		worn[plr] = w
	end
	return w
end

local GEAR_SLOTS = { head = true, body = true, legs = true, accessory = true }

local function gearSlotOf(info)
	local slot = info and info.gear and tostring(info.gear.slot or "body")
	return GEAR_SLOTS[slot] and slot or "body"
end

-- On the engine's side too (GearServer): the piece's bonuses, a full
-- armour set's, and the piece's look on the body.
local function applyGear(plr, slot, class)
	local ok, err = pcall(G.Wear, plr, slot, class)
	if not ok then warn("[Entropy Station] wearing: " .. tostring(err)) end
end

--=====================================================================
-- DISCOVERY: a recipe shows up once you have picked up what it takes
--=====================================================================

local function seenOf(plr)
	local s = seen[plr]
	if not s then
		s = {}
		seen[plr] = s
	end
	return s
end



local function discoveryMode()
	local mode = Config.Get("sv_entropy_discovery")
	if mode == false then return "off" end
	return (mode == "all" or mode == "off") and mode or "any"
end

-- Everything they hold: the bag and the hands.
local function carriedClasses(plr)
	local out = {}
	local bag = bags[plr]
	if bag then
		for i = 1, bag.size do
			local s = bag.slots[i]
			if s then out[s.class] = true end
		end
	end
	for i = 1, Inventory.ActiveCount() do
		local slot = G.GetSlot(plr, i)
		if slot and slot.class then out[slot.class] = true end
	end
	return out
end

-- Anything new in their bag or hands is seen; the recipes that opens are
-- sent to them as a queue of notices (unless `quiet`: a save put back).
-- Returns how many it opened.
local function discover(plr, quiet)
	local s = seenOf(plr)
	local new = {}
	for class in pairs(carriedClasses(plr)) do
		if not s[class] then table.insert(new, class) end
	end
	if #new == 0 then return 0 end
	local mode = discoveryMode()
	local before = Shared.KnownRecipes(s, mode)
	for _, class in ipairs(new) do s[class] = true end
	if mode == "off" or quiet then return 0 end
	local after = Shared.KnownRecipes(s, mode)
	local opened = {}
	for class, recipe in pairs(after) do
		if not before[class] then
			-- Which of the new things opened it, for the notice.
			local via = nil
			for _, input in ipairs(recipe.inputs) do
				for _, n in ipairs(new) do
					if n == input.class then via = via or Shared.Name(n) end
				end
			end
			table.insert(opened, { class = recipe.class, name = recipe.name, via = via or "", station = recipe.station or "" })
		end
	end
	table.sort(opened, function(a, b) return a.name < b.name end)
	if #opened > 0 and stateRemote then stateRemote:FireClient(plr, "unlocked", opened) end
	return #opened
end

local function push(plr)
	local container
	local open = opened[plr]
	if open and boxes[open] then
		container = serialize(boxes[open])
		container.label = open:GetAttribute("UseLabel") or open.Name
	end
	discover(plr)
	local n = needsOf(plr)
	local research = {}
	for class in pairs(known) do table.insert(research, class) end
	local seenList = {}
	for class in pairs(seenOf(plr)) do table.insert(seenList, class) end
	stateRemote:FireClient(plr, "state", {
		bag = serialize(bagOf(plr)),
		container = container,
		needs = {
			on = Config.Get("sv_entropy_needs") ~= false,
			hunger = math.floor(n.hunger + 0.5),
			thirst = math.floor(n.thirst + 0.5),
			fatigue = math.floor(n.fatigue + 0.5),
			bladder = math.floor(n.bladder + 0.5),
			sleeping = sleeping[plr] ~= nil,
			status = statusOf(plr),
		},
		research = research,
		researchOn = Config.Get("sv_entropy_research") ~= false,
		skills = skillsOf(plr),
		worn = wornOf(plr),
		seen = seenList,
		discovery = discoveryMode(),
	})
end

-- WHAT Server.Start NEEDS of gear and discovery, in one table: Start is
-- close to the most upvalues a function can hold.
local gearHooks = {
	-- Gone: what they had on and had found.
	forget = function(plr)
		worn[plr], seen[plr] = nil, nil
	end,
	-- Hands change without a push of ours (a gun picked up off the floor,
	-- the engine's own drops): a look at everyone once a second, as well.
	start = function()
		task.spawn(function()
			while true do
				task.wait(1)
				for _, plr in ipairs(Players:GetPlayers()) do
					if bags[plr] and discover(plr) > 0 then push(plr) end
				end
			end
		end)
	end,
}

-- Everyone looking into this container sees what the last one took.
local function pushViewers(inst)
	for plr, open in pairs(opened) do
		if open == inst then push(plr) end
	end
end

local function toast(plr, text, isError)
	stateRemote:FireClient(plr, "toast", text, isError == true)
end

-- Glacier.On, waiting for a signal whose owner has not run yet rather than
-- failing this whole start at the first one.
local function on(signal, fn)
	for _ = 1, 100 do
		local ok, conn = pcall(G.On, signal, fn)
		if ok then return conn end
		task.wait(0.1)
	end
	warn("[Entropy Station] signal " .. signal .. " never appeared; that part is off")
	return nil
end

-- WHERE A PLAYER IS, on the server: their puppet's root. The client moves
-- its own hull and syncs the puppet, so the server's RawBody stays wherever
-- they spawned -- measuring from it put every bench out of reach and every
-- drop at the spawn point. nil while they are dead.
local function bodyOf(plr)
	if not G.IsAlive(plr) then return nil end
	local puppet = G.PuppetOf(plr)
	local root = puppet and puppet.PrimaryPart
	return root
end

--=====================================================================
-- DROPS ON THE GROUND
--=====================================================================

local function dropLabel(class, count)
	local name = Shared.Name(class)
	return count > 1 and ("%s x%d"):format(name, count) or name
end

-- A copy of the item's model, made inert: anchored, not solid, no lights,
-- and none of its tags -- a ladder lying on the floor is not climbable.
local function inert(model)
	local all = model:GetDescendants()
	table.insert(all, model)
	for _, d in ipairs(all) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do
			CollectionService:RemoveTag(d, tag)
		end
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = true   -- +use has to be able to see it
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
end

-- The floor under a point, or a little below it if there is none.
local function groundAt(position, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
	return hit and hit.Position or (position - Vector3.new(0, 3, 0))
end

-- A step in front of where the player faces.
local function groundNear(root)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 1e-3 then flat = flat.Unit end
	return groundAt(root.Position + flat * 3, { root.Parent, dropsFolder })
end

local function spawnDrop(class, count, ground)
	local template = ItemRegistry.Model(class)
	local model
	if template then
		model = template:Clone()
	else
		model = Instance.new("Model")
		local part = Instance.new("Part")
		part.Size = Vector3.new(1, 1, 1)
		part.Parent = model
	end
	inert(model)
	model.Name = "Drop_" .. class
	model:SetAttribute("EntropyKind", "drop")
	model:SetAttribute("EntropyItem", class)
	model:SetAttribute("EntropyCount", count)
	model:SetAttribute("UseVerb", "Pick up")
	model:SetAttribute("UseLabel", dropLabel(class, count))

	local _, size = Shared.Footprint(model)
	local frame = Shared.BoxFrame(ground + Vector3.new(0, size.Y / 2, 0), math.random(0, 359))
	model:PivotTo(Shared.PivotFor(model, frame))
	model.Parent = dropsFolder
	CollectionService:AddTag(model, USE_TAG)

	GameClock.Delay(DROP_LIFE, function()
		if model.Parent then model:Destroy() end
	end)
	return model
end

-- Into the bag, and whatever does not fit onto the floor at their feet.
local function give(plr, class, count)
	local added = Shared.Add(bagOf(plr), class, count)
	if added > 0 then toast(plr, ("+%d %s"):format(added, Shared.Name(class))) end
	if added < count then
		local body = bodyOf(plr)
		if body then
			spawnDrop(class, count - added, groundNear(body))
			toast(plr, "Your bag is full -- the rest is on the floor", true)
		end
	end
	push(plr)
	return added
end

-- Into the bag without a toast each -- for a handful of things at once
-- that get one toast between them. What does not fit goes on the floor.
local function stow(plr, class, count)
	local added = Shared.Add(bagOf(plr), class, count)
	if added < count then
		local body = bodyOf(plr)
		if body then spawnDrop(class, count - added, groundNear(body)) end
	end
	return count
end

--=====================================================================
-- SKILLS
--=====================================================================
-- Doing a thing makes you better at it (Shared.SkillLevel). One perk each:
--   Crafting     each level, a 4% chance a craft gives one material back
--   Reclamation  each level, an 8% chance of one more of each salvaged part
--   Cooking      each level, cooked food fills 5% more, and raw food is 8%
--                less likely to make you sick

local function levelOf(plr, skill)
	return Shared.SkillLevel(skillsOf(plr)[skill])
end

-- The level on everyone's card over this player's head (Shared.PlayerLevel),
-- as a Player attribute: those replicate to every client.
local function publishLevel(plr)
	plr:SetAttribute(Shared.LEVEL_ATTR, Shared.PlayerLevel(skillsOf(plr)))
end

local function addXP(plr, skill, amount)
	local s = skillsOf(plr)
	local before = Shared.SkillLevel(s[skill])
	s[skill] = (s[skill] or 0) + amount
	local after = Shared.SkillLevel(s[skill])
	if after > before then
		publishLevel(plr)
		toast(plr, ("%s is now level %d -- you are level %d"):format(skill, after, Shared.PlayerLevel(s)))
	end
end

--=====================================================================
-- CONDITIONS
--=====================================================================
-- What the body is going through, and what it does to you. The slow is the
-- engine's MoveScale player attribute, which Physics multiplies into speed.

local function updateMoveScale(plr)
	local n, e, now = needsOf(plr), effectsOf(plr), GameClock.Now()
	local scale = 1
	if Config.Get("sv_entropy_needs") ~= false then
		if n.fatigue <= 0 then scale *= 0.7 elseif n.fatigue <= 15 then scale *= 0.85 end
		if now < e.soiledUntil then scale *= 0.85 end
		if now < e.sickUntil then scale *= 0.9 end
	end
	scale = math.floor(scale * 100 + 0.5) / 100
	-- Its own share of MoveScale (the engine's modifiers): a perk or a mod
	-- menu speed from elsewhere is kept, not overwritten.
	G.SetModifier(plr, "entropy_needs", "MoveScale", scale < 1 and scale or nil)
end

-- A puddle where they stand, for a while.
local function puddle(plr, colour, lifetime)
	local body = bodyOf(plr)
	if not body then return end
	local hull = body.Parent and body.Parent.Parent
	local ground = groundAt(body.Position, { hull, dropsFolder, buildsFolder })
	local p = Instance.new("Part")
	p.Name = "Puddle"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.05, 3 + math.random(), 3 + math.random())
	p.CFrame = CFrame.new(ground + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Color = colour
	p.Material = Enum.Material.Glass
	p.Transparency = 0.35
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = dropsFolder
	GameClock.Debris(p, lifetime)
end

-- Held it too long.
local function accident(plr)
	local n = needsOf(plr)
	n.bladder = 70
	effectsOf(plr).soiledUntil = GameClock.Now() + 90
	puddle(plr, Color3.fromRGB(222, 205, 80), 45)
	toast(plr, "You couldn't hold it in...", true)
	local body = bodyOf(plr)
	for _, other in ipairs(Players:GetPlayers()) do
		local theirs = other ~= plr and bodyOf(other)
		if theirs and body and (theirs.Position - body.Position).Magnitude < 40 then
			toast(other, plr.DisplayName .. " had an accident")
		end
	end
	updateMoveScale(plr)
end

local function makeSick(plr, seconds)
	local e = effectsOf(plr)
	e.sickUntil = math.max(e.sickUntil, GameClock.Now()) + seconds
	toast(plr, "Your stomach turns. That was a mistake.", true)
	updateMoveScale(plr)
end

local function pickUp(plr, model)
	local class = model:GetAttribute("EntropyItem")
	local count = tonumber(model:GetAttribute("EntropyCount")) or 1
	if type(class) ~= "string" then return end

	local added = Shared.Add(bagOf(plr), class, count, dropInst[model])
	if added == 0 then
		toast(plr, "Your bag is full", true)
		return
	end
	toast(plr, ("+%d %s"):format(added, Shared.Name(class)))
	local left = count - added
	if left > 0 then
		model:SetAttribute("EntropyCount", left)
		model:SetAttribute("UseLabel", dropLabel(class, left))
	else
		model:Destroy()
	end
	push(plr)
end

--=====================================================================
-- CONTAINERS
--=====================================================================

local function containerBox(inst)
	local box = boxes[inst]
	if not box then
		box = Shared.NewBox(tonumber(inst:GetAttribute("EntropySlots")) or LOOT_SLOTS)
		boxes[inst] = box
	end
	return box
end

local function rollLoot(inst, box)
	local def = LOOT[inst:GetAttribute("LootTable") or "storage"] or LOOT.storage
	local total = 0
	for _, entry in ipairs(def.entries) do total += entry[4] end
	for _ = 1, math.random(def.rolls[1], def.rolls[2]) do
		local pick = math.random() * total
		for _, entry in ipairs(def.entries) do
			pick -= entry[4]
			if pick <= 0 then
				Shared.Add(box, entry[1], math.random(entry[2], entry[3]))
				break
			end
		end
	end
end

local function openContainer(plr, inst)
	local box = containerBox(inst)

	-- A loot box fills the first time anyone looks in, and again once its
	-- refill time has passed since the last fill.
	if CollectionService:HasTag(inst, Shared.TAG_LOOT) then
		local now = GameClock.Now()
		if now >= (refillAt[inst] or 0) then
			rollLoot(inst, box)
			local wait = tonumber(inst:GetAttribute("RefillTime"))
				or tonumber(Config.Get("sv_entropy_loot_refill")) or 300
			refillAt[inst] = now + wait
		end
	end

	opened[plr] = inst
	push(plr)
	stateRemote:FireClient(plr, "open", "container")
end

local function closeContainer(plr)
	if opened[plr] then
		opened[plr] = nil
		push(plr)
	end
end

-- The two containers a player can reach into: their bag, and whatever they
-- have open. Anything else they name is refused.
local function boxFor(plr, kind)
	if kind == "bag" then return bagOf(plr), nil end
	if kind == "box" then
		local open = opened[plr]
		if open and boxes[open] then return boxes[open], open end
	end
	return nil, nil
end

local function changed(plr, inst)
	if inst then pushViewers(inst) end
	if not inst or opened[plr] ~= inst then push(plr) end
end

-- DRAG AND DROP: a stack (or `amount` of it) from one slot to another, in
-- the same container or across. Into an empty slot it moves; onto the same
-- thing it tops that stack up; onto something else the two swap places --
-- whole stacks only, a part of a stack cannot be swapped.
local function move(plr, fromKind, fromIndex, toKind, toIndex, amount)
	local src, srcInst = boxFor(plr, fromKind)
	local dst, dstInst = boxFor(plr, toKind)
	if not (src and dst and fromIndex and toIndex) then return end
	if toIndex < 1 or toIndex > dst.size then return end
	if src == dst and fromIndex == toIndex then return end

	local slot = src.slots[fromIndex]
	if not slot then return end
	amount = math.clamp(math.floor(amount or slot.count), 1, slot.count)

	local target = dst.slots[toIndex]
	if not target then
		if amount == slot.count then
			dst.slots[toIndex] = slot
			src.slots[fromIndex] = nil
		else
			dst.slots[toIndex] = { class = slot.class, count = amount }
			slot.count -= amount
		end
	elseif target.class == slot.class and (Shared.Info(slot.class) or { stack = 1 }).stack > 1 then
		local info = Shared.Info(slot.class)
		local put = math.min(info.stack - target.count, amount)
		if put <= 0 then return end
		target.count += put
		slot.count -= put
		if slot.count <= 0 then src.slots[fromIndex] = nil end
	else
		if amount ~= slot.count then return end
		dst.slots[toIndex], src.slots[fromIndex] = slot, target
	end

	if srcInst then pushViewers(srcInst) end
	changed(plr, dstInst)
end

-- QUICK MOVE: to wherever it fits on the other side -- bag to the open
-- container, container to bag. Shift-click moves the stack, ctrl-click one.
local function quick(plr, fromKind, index, amount)
	local src, srcInst = boxFor(plr, fromKind)
	local dst, dstInst = boxFor(plr, fromKind == "bag" and "box" or "bag")
	local slot = src and index and src.slots[index]
	if not (slot and dst) then return end

	amount = math.clamp(math.floor(amount or slot.count), 1, slot.count)
	local moved = Shared.Add(dst, slot.class, amount, slot.inst)
	if moved == 0 then
		toast(plr, fromKind == "box" and "Your bag is full" or "That is full", true)
		return
	end
	slot.count -= moved
	if slot.count <= 0 then src.slots[index] = nil end
	changed(plr, srcInst or dstInst)
end

-- TAKE ALL: everything in the open container that fits into the bag.
local function takeAll(plr)
	local box, inst = boxFor(plr, "box")
	if not box then return end
	local bag = bagOf(plr)
	local full = false
	for i = 1, box.size do
		local slot = box.slots[i]
		if slot then
			local moved = Shared.Add(bag, slot.class, slot.count, slot.inst)
			slot.count -= moved
			if slot.count <= 0 then box.slots[i] = nil else full = true end
		end
	end
	if full then toast(plr, "Your bag is full", true) end
	changed(plr, inst)
end

-- STORE MATCHING: every stack in the bag of something the container already
-- holds goes in with it -- topping up its stacks, then into free slots.
local function storeMatching(plr)
	local box, inst = boxFor(plr, "box")
	if not box then return end
	local bag = bagOf(plr)
	local present = {}
	for i = 1, box.size do
		local slot = box.slots[i]
		if slot then present[slot.class] = true end
	end
	local any = false
	for i = 1, bag.size do
		local slot = bag.slots[i]
		if slot and present[slot.class] then
			local moved = Shared.Add(box, slot.class, slot.count, slot.inst)
			if moved > 0 then any = true end
			slot.count -= moved
			if slot.count <= 0 then bag.slots[i] = nil end
		end
	end
	if not any then toast(plr, "Nothing in your bag matches what is in there") end
	changed(plr, inst)
end

-- SPLIT: half the stack into the first free slot of the same container.
local function split(plr, kind, index)
	local box, inst = boxFor(plr, kind)
	local slot = box and index and box.slots[index]
	if not slot or slot.count < 2 then return end
	for i = 1, box.size do
		if not box.slots[i] then
			local half = math.floor(slot.count / 2)
			box.slots[i] = { class = slot.class, count = half }
			slot.count -= half
			changed(plr, inst)
			return
		end
	end
	toast(plr, "No free slot to split into", true)
end

local function sortBox(plr, kind)
	local box, inst = boxFor(plr, kind)
	if not box then return end
	Shared.Sort(box)
	changed(plr, inst)
end

-- What a player was carrying, left where they fell.
local function dropBag(plr, position)
	local bag = bags[plr]
	if not bag or Shared.IsEmpty(bag) then return end

	local model = Instance.new("Model")
	model.Name = plr.Name .. "Bag"
	local part = Instance.new("Part")
	part.Name = "Box"
	part.Size = Vector3.new(2, 1.4, 1.4)
	part.Color = Color3.fromRGB(110, 80, 50)
	part.Material = Enum.Material.Fabric
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.7, 0))
	part.Parent = model
	model:SetAttribute("EntropyKind", "container")
	model:SetAttribute("UseVerb", "Open")
	model:SetAttribute("UseLabel", plr.Name .. "'s bag")
	boxes[model] = bag
	bags[plr] = nil
	model.Parent = dropsFolder
	CollectionService:AddTag(model, USE_TAG)

	GameClock.Delay(DROP_LIFE, function()
		if model.Parent then model:Destroy() end
	end)
end

--=====================================================================
-- THINGS IN THE WORLD
--=====================================================================

local function toggleDoor(model)
	local closed = model:GetAttribute("ClosedPivot")
	if typeof(closed) ~= "CFrame" then
		closed = model:GetPivot()
		model:SetAttribute("ClosedPivot", closed)
	end
	local open = not model:GetAttribute("Open")

	-- Swung about its own left edge, measured from its bounding box, so a
	-- real door model hinges the same way the placeholder does.
	local rel, size = Shared.Footprint(model)
	local boxClosed = closed * rel
	local hinge = boxClosed * CFrame.new(-size.X / 2, 0, 0)
	local boxNow = open and (hinge * CFrame.Angles(0, math.rad(90), 0) * hinge:Inverse() * boxClosed)
		or boxClosed
	model:PivotTo(boxNow * rel:Inverse())
	model:SetAttribute("Open", open)
	model:SetAttribute("UseVerb", open and "Close" or "Open")
end

local function toggleLamp(model)
	local on = not model:GetAttribute("LampOn")
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") then d.Enabled = on end
	end
	model:SetAttribute("LampOn", on)
	model:SetAttribute("UseVerb", on and "Turn off" or "Turn on")
end

-- A box or bench a MAP put there: made usable on arrival.
local function setUpLoot(inst)
	if not inst:IsDescendantOf(workspace) then return end
	inst:SetAttribute("EntropyKind", "container")
	if inst:GetAttribute("UseVerb") == nil then inst:SetAttribute("UseVerb", "Search") end
	if inst:GetAttribute("UseLabel") == nil then inst:SetAttribute("UseLabel", inst.Name) end
	CollectionService:AddTag(inst, USE_TAG)
end

local function setUpStation(inst)
	if not inst:IsDescendantOf(workspace) or inst:GetAttribute("EntropyKind") then return end
	inst:SetAttribute("EntropyKind", "station")
	if inst:GetAttribute("UseVerb") == nil then inst:SetAttribute("UseVerb", "Craft") end
	if inst:GetAttribute("UseLabel") == nil then
		inst:SetAttribute("UseLabel", tostring(inst:GetAttribute("Station") or inst.Name))
	end
	CollectionService:AddTag(inst, USE_TAG)
end

--=====================================================================
-- ACTIONS
--=====================================================================

local function takeFromSlot(box, index, n)
	local slot = box.slots[index]
	slot.count -= n
	if slot.count <= 0 then box.slots[index] = nil end
end

-- What eating, drinking or applying one does. Shared by Use in the bag and
-- by using it from your hands, so the two cannot differ.
local function applyConsume(plr, info)
	if not (info and info.consume) or not bodyOf(plr) then return false end
	local c = info.consume
	if tonumber(c.heal) then G.Heal(plr, tonumber(c.heal)) end
	local n = needsOf(plr)
	local cook = levelOf(plr, "Cooking")
	local hunger = tonumber(c.hunger) or 0
	-- A good cook gets more out of cooked food.
	if c.cooked and hunger > 0 then hunger *= 1 + 0.05 * cook end
	local thirst = tonumber(c.thirst) or 0
	n.hunger = math.clamp(n.hunger + hunger, 0, 100)
	n.thirst = math.clamp(n.thirst + thirst, 0, 100)
	-- What goes in must come out: drink most of all.
	n.bladder = math.clamp(n.bladder - math.max(thirst, 0) * 0.5 - math.max(hunger, 0) * 0.15, 0, 100)
	-- Raw meat, and the like.
	local chance = tonumber(c.sickChance)
	if chance and math.random() < chance * math.max(1 - 0.08 * cook, 0.1) then
		makeSick(plr, 45)
	end
	return true
end

local function consume(plr, index)
	local slot = bagOf(plr).slots[index]
	local info = slot and Shared.Info(slot.class)
	if not applyConsume(plr, info) then return end
	takeFromSlot(bagOf(plr), index, 1)
	toast(plr, "Used " .. info.name)
	-- An empty bottle, a wrapper: what is left.
	if info.returns and ItemRegistry.Class(info.returns) then stow(plr, info.returns, 1) end
	push(plr)
end

local function drop(plr, index, all)
	local bag = bagOf(plr)
	local slot = bag.slots[index]
	local body = bodyOf(plr)
	if not (slot and body) then return end
	local n = all and slot.count or 1
	local class, inst = slot.class, slot.inst
	takeFromSlot(bag, index, n)
	local model = spawnDrop(class, n, groundNear(body))
	if model and inst then dropInst[model] = inst end
	push(plr)
end

--=====================================================================
-- HANDS: the engine's hotbar slots
--=====================================================================
-- With free slot rules (which this pack turns on) any item goes in any hand
-- slot, as a STACK: ten bandages in slot 4 are one item with a count of 10.
-- With strict rules only things that can be held go, one at a time, into
-- the slot they belong in.

local function itemOpts(item)
	return { id = item.id, ammo = item.ammo, reserve = item.reserve, data = item.data, count = item.count }
end

-- A held item as a bag slot's inst: only for one thing that does not stack.
local function instOf(item)
	local info = item and Shared.Info(item.class)
	if not (info and info.stack == 1 and (item.count or 1) == 1) then return nil end
	return { id = item.id, ammo = item.ammo, reserve = item.reserve, data = item.data }
end

-- A bag slot as GiveWeapon options: its own magazine and identity when it
-- is one particular thing, otherwise just how many.
local function slotOpts(class, n, inst)
	if inst and n == 1 then
		return { id = inst.id, ammo = inst.ammo, reserve = inst.reserve, data = inst.data, count = 1 }
	end
	return { count = n }
end

local function handsState(plr)
	local state = { slots = {} }
	for i = 1, Inventory.ActiveCount() do state.slots[i] = G.GetSlot(plr, i) end
	return state
end

-- Take `n` from a hand slot's stack; the slot empties on the last one.
local function takeFromHand(plr, hand, n)
	local held = G.GetSlot(plr, hand)
	if not held then return end
	if n >= (held.count or 1) then
		G.TakeSlot(plr, hand)
	else
		held.count = (held.count or 1) - n
		G.PushInventory(plr)
	end
end

-- Bag or container slot -> hand slot (the one named, or the first empty).
local function toHand(plr, kind, index, hand, amount)
	local src, inst = boxFor(plr, kind)
	local slot = src and index and src.slots[index]
	local info = slot and Shared.Info(slot.class)
	if not (info and bodyOf(plr)) then return end

	local free = Inventory.FreeSlots()
	if not free and not info.equip then
		toast(plr, info.name .. " cannot be held", true)
		return
	end
	local n = free and math.clamp(math.floor(amount or slot.count), 1, slot.count) or 1

	if hand and not Inventory.CanUseSlot(info.class, hand) then
		if free then return end
		hand = nil   -- strict: it goes where it belongs instead
	end
	local target = hand or Inventory.SlotFor(info.class, G.ActiveSlot(plr), handsState(plr))
	if not target then return end

	local inst = slot.inst
	local held = G.GetSlot(plr, target)
	if held and held.class == info.class and free and info.stack > 1 then
		-- The same thing in hand: top that stack up.
		local put = math.min(info.stack - (held.count or 1), n)
		if put <= 0 then
			toast(plr, "That stack is full", true)
			return
		end
		held.count = (held.count or 1) + put
		slot.count -= put
		if slot.count <= 0 then src.slots[index] = nil end
		G.PushInventory(plr)
		changed(plr, inst)
		return target
	end

	if held then
		-- Something else in that hand: it goes where this came from when
		-- this leaves that slot empty, otherwise into the bag.
		local back = { class = held.class, count = held.count or 1, inst = instOf(held) }
		if n == slot.count then
			src.slots[index] = nil
			G.TakeSlot(plr, target)
			src.slots[index] = back
		else
			local after = Shared.Copy(bagOf(plr))
			if src == bagOf(plr) then after.slots[index].count -= n end
			if Shared.Room(after, back.class) < back.count then
				toast(plr, "No room for what you are holding", true)
				return
			end
			slot.count -= n
			G.TakeSlot(plr, target)
			Shared.Add(bagOf(plr), back.class, back.count, back.inst)
		end
	else
		slot.count -= n
		if slot.count <= 0 then src.slots[index] = nil end
	end

	local ok, why = G.GiveWeapon(plr, info.class, slotOpts(info.class, n, inst), target)
	if not ok then
		Shared.Add(src, info.class, n, inst)
		toast(plr, tostring(why), true)
	end
	changed(plr, inst)
	return ok and target or nil
end

-- Into your hands AND out: what the bag's Place does. Holding a thing that
-- can be built is how it gets built (the client shows where); there is
-- nothing else to switch on.
local function hold(plr, kind, index)
	local target = toHand(plr, kind, index)
	if target then
		G.SetActiveSlot(plr, target)
		G.PushInventory(plr)
	end
end

-- Hand slot -> bag or container: into the slot named (empty: it goes there;
-- the same thing: tops it up; something else: they swap), or wherever it
-- fits.
local function fromHand(plr, hand, kind, index, amount)
	hand = hand or G.ActiveSlot(plr)
	local held = hand and G.GetSlot(plr, hand)
	local dst, inst = boxFor(plr, kind or "bag")
	if not (held and dst) then return end
	local info = Shared.Info(held.class)
	if not info then return end
	local have = held.count or 1
	local n = math.clamp(math.floor(amount or have), 1, have)
	local inst = n == have and instOf(held) or nil

	local target = index and index >= 1 and index <= dst.size and dst.slots[index] or nil
	if index and index >= 1 and index <= dst.size and not target then
		dst.slots[index] = { class = info.class, count = n, inst = inst }
		takeFromHand(plr, hand, n)
	elseif target and target.class == info.class and info.stack > 1 then
		local put = math.min(info.stack - target.count, n)
		if put <= 0 then
			toast(plr, "That stack is full", true)
			return
		end
		target.count += put
		takeFromHand(plr, hand, put)
	elseif target then
		if n ~= have then return end
		local into = target
		dst.slots[index] = { class = info.class, count = n, inst = inst }
		G.TakeSlot(plr, hand)
		local ok = G.GiveWeapon(plr, into.class, slotOpts(into.class, into.count, into.inst), hand)
		if not ok then
			-- It cannot go in that hand (strict rules): undo.
			dst.slots[index] = into
			G.GiveWeapon(plr, info.class, itemOpts(held), hand)
		end
	else
		local moved = Shared.Add(dst, info.class, n, inst)
		if moved == 0 then
			toast(plr, kind == "box" and "That is full" or "Your bag is full", true)
			return
		end
		takeFromHand(plr, hand, moved)
		if moved < n then toast(plr, "Not all of it fit", true) end
	end
	changed(plr, inst)
end

-- Hand slot -> hand slot: the same thing merges, different things swap.
local function moveHand(plr, a, b)
	if not (a and b) or a == b then return end
	local A, B = G.GetSlot(plr, a), G.GetSlot(plr, b)
	if not A then return end
	local infoA = Shared.Info(A.class)
	if B and B.class == A.class and Inventory.FreeSlots() and infoA and infoA.stack > 1 then
		local info = infoA
		local put = math.min(info.stack - (B.count or 1), A.count or 1)
		if put > 0 then
			B.count = (B.count or 1) + put
			takeFromHand(plr, a, put)
			G.PushInventory(plr)
		end
		return
	end
	if not Inventory.CanUseSlot(A.class, b) or (B and not Inventory.CanUseSlot(B.class, a)) then
		toast(plr, "That does not fit there", true)
		return
	end
	-- What you were holding stays in your hands, at its new slot: dragged
	-- from a to b, or swapped out of b into a.
	local active = G.ActiveSlot(plr)
	local follow = (active == a and b) or (active == b and B and a) or nil
	local takenA = G.TakeSlot(plr, a)
	local takenB = B and G.TakeSlot(plr, b)
	G.GiveWeapon(plr, takenA.class, itemOpts(takenA), b)
	if takenB then G.GiveWeapon(plr, takenB.class, itemOpts(takenB), a) end
	-- Pushed, because SetActiveSlot alone only tells the server -- the
	-- client would keep holding whatever TakeSlot fell back to, and the two
	-- would disagree about which gun is being fired.
	if follow then
		G.SetActiveSlot(plr, follow)
		G.PushInventory(plr)
	end
end

local function useHand(plr, hand)
	local held = hand and G.GetSlot(plr, hand)
	local info = held and Shared.Info(held.class)
	if not applyConsume(plr, info) then return end
	takeFromHand(plr, hand, 1)
	toast(plr, "Used " .. info.name)
	if info.returns and ItemRegistry.Class(info.returns) then stow(plr, info.returns, 1) end
	push(plr)
end

local function craft(plr, class)
	local recipe = type(class) == "string" and Shared.Recipe(class)
	local body = bodyOf(plr)
	if not (recipe and body) then return end

	if recipe.station and not Shared.StationsNear(body.Position, Shared.REACH)[recipe.station] then
		toast(plr, ("You need to be at a %s"):format(recipe.station), true)
		return
	end
	if not Shared.Discovered(recipe, seenOf(plr), discoveryMode()) then
		toast(plr, "You have not found what that takes yet", true)
		return
	end
	local lock = Shared.LockedBy(recipe, known, Config.Get("sv_entropy_research") ~= false)
	if lock then
		toast(plr, ("Analyze a %s at a Research Bench first"):format(Shared.Name(lock)), true)
		return
	end
	local after, why = Shared.AfterCraft(bagOf(plr), recipe)
	if not after then
		toast(plr, why == "full" and "No room in your bag" or "Missing materials", true)
		return
	end
	bags[plr] = after
	toast(plr, recipe.count > 1 and ("Made %d %s"):format(recipe.count, recipe.name) or ("Made " .. recipe.name))

	-- Cooking at a stove, crafting anywhere else.
	local skill = recipe.station == "Stove" and "Cooking" or "Crafting"
	addXP(plr, skill, 10)
	if skill == "Crafting" then
		local lvl = levelOf(plr, "Crafting")
		if lvl > 0 and math.random() < lvl * 0.04 then
			local input = recipe.inputs[math.random(1, #recipe.inputs)]
			if Shared.Add(bags[plr], input.class, 1) > 0 then
				toast(plr, ("Saved a %s"):format(Shared.Name(input.class)))
			end
		end
	end
	push(plr)
end

local function finite(v)
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e5
end

-- One of what is in that hand used up. The last one is topped up from the
-- bag when the bag has more, so a stack of walls goes down one after another
-- with no trip to the backpack in between.
local function spendHeld(plr, hand, info)
	local held = G.GetSlot(plr, hand)
	if not held then return end
	if (held.count or 1) > 1 then
		held.count = (held.count or 1) - 1
		G.PushInventory(plr)
		return
	end
	local more = Shared.Remove(bagOf(plr), info.class, Inventory.FreeSlots() and info.stack or 1)
	if more > 0 then
		held.count = more
		G.PushInventory(plr)
	else
		-- The last one: your hands stay empty rather than reaching for a gun
		-- (TakeSlot's fallback), so the next right click can pack it back up.
		local wasActive = G.ActiveSlot(plr) == hand
		G.TakeSlot(plr, hand)
		if wasActive then
			G.SetActiveSlot(plr, hand)
			G.PushInventory(plr)
		end
	end
end

-- A BUILD of `info`, owned by `ownerId`, put where pivotFor(model) says:
-- placing does this, and so does a saved world putting its builds back. Its
-- BuildId is how a save knows it (a bed someone wakes in). Returns the
-- model, or nil when the item has no model.
local function makeBuild(info, ownerId, pivotFor, buildId)
	local template = ItemRegistry.Model(info.class)
	if not template then return nil end
	local model = template:Clone()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = true
			d.CanQuery = true
		end
	end
	model:PivotTo(pivotFor(model))
	model.Name = info.class
	model:SetAttribute("EntropyItem", info.class)
	model:SetAttribute("OwnerId", ownerId)
	model:SetAttribute("UseLabel", info.name)
	CollectionService:AddTag(model, Shared.TAG_BUILT)

	local p = info.place
	local usable = true
	if p.door then
		model:SetAttribute("EntropyKind", "door")
		model:SetAttribute("UseVerb", "Open")
		model:SetAttribute("ClosedPivot", model:GetPivot())
	elseif tonumber(p.storage) then
		model:SetAttribute("EntropyKind", "container")
		model:SetAttribute("EntropySlots", tonumber(p.storage))
		model:SetAttribute("UseVerb", "Open")
		boxes[model] = Shared.NewBox(tonumber(p.storage))
	elseif p.bed then
		model:SetAttribute("EntropyKind", "bed")
		model:SetAttribute("UseVerb", "Sleep")
		if tonumber(p.restRate) then model:SetAttribute("RestRate", tonumber(p.restRate)) end
	elseif p.toilet then
		model:SetAttribute("EntropyKind", "toilet")
		model:SetAttribute("UseVerb", "Use")
	elseif p.lamp then
		model:SetAttribute("EntropyKind", "lamp")
		model:SetAttribute("LampOn", true)
		model:SetAttribute("UseVerb", "Turn off")
	elseif p.station then
		model:SetAttribute("EntropyKind", "station")
		model:SetAttribute("UseVerb", "Craft")
	else
		usable = false
	end
	if type(p.station) == "string" then
		model:SetAttribute("Station", p.station)
		CollectionService:AddTag(model, Shared.TAG_STATION)
	end
	if usable then CollectionService:AddTag(model, USE_TAG) end
	-- AN ENGINEER'S (EngineerServer): a drone station, a turret site its
	-- drones build on, a depot everyone fills.
	if p.droneStation then
		pcall(G.EngineerAdopt, model, "station", ownerId)
	elseif p.turretSite then
		if type(p.turret) == "string" then model:SetAttribute("Weapon", p.turret) end
		pcall(G.EngineerAdopt, model, "site", ownerId)
	elseif p.depot then
		CollectionService:AddTag(model, "DroneDepot")
	end

	model:SetAttribute("BuildId", (type(buildId) == "string" and buildId ~= "") and buildId
		or HttpService:GenerateGUID(false))
	model.Parent = buildsFolder
	return model
end

-- PLACING IS DONE FROM THE HANDS: what is held in `hand`, if it can be
-- built, goes down at `center`. There is no build mode to be in; the client
-- shows where it would go for as long as you hold it. `class` is what the
-- client thinks it is placing -- a slot that changed under the click places
-- nothing rather than the wrong thing.
local function place(plr, hand, class, center, yaw)
	hand = hand or G.ActiveSlot(plr)
	local held = hand and G.GetSlot(plr, hand)
	local info = held and Shared.Info(held.class)
	local body = bodyOf(plr)
	if not (info and info.place and body and finite(center)) then return end
	if type(class) == "string" and ItemRegistry.Class(class) ~= info.class then return end

	local template = ItemRegistry.Model(info.class)
	if not template then
		toast(plr, info.name .. " has no model to place", true)
		return
	end

	local step = tonumber(info.place.rotate) or 15
	yaw = (math.floor((tonumber(yaw) or 0) / step + 0.5) * step) % 360

	local _, size = Shared.Footprint(template)
	if (center - body.Position).Magnitude > Shared.BUILD_REACH + size.Magnitude / 2 then
		toast(plr, "Too far away", true)
		return
	end
	local frame = Shared.BoxFrame(center, yaw)
	if Shared.Blocked(frame, size, { dropsFolder }) or Shared.PlayerInside(frame, size) then
		toast(plr, "Something is in the way", true)
		return
	end
	-- An engineer's station or turret site: theirs to have, and no more of
	-- them than their gear allows.
	local kind = info.place.droneStation and "station" or info.place.turretSite and "site" or nil
	if kind then
		local ok, can, why = pcall(G.EngineerCan, plr, kind)
		if not ok or not can then
			toast(plr, (ok and why) or "Engineers are not running", true)
			return
		end
	end

	spendHeld(plr, hand, info)
	makeBuild(info, plr.UserId, function(model) return Shared.PivotFor(model, frame) end)
	push(plr)
end

-- Your own build, back into your bag. A crate has to be emptied first.
local function demolish(plr, model)
	if typeof(model) ~= "Instance" or not CollectionService:HasTag(model, Shared.TAG_BUILT) then return end
	if not model:IsDescendantOf(buildsFolder) then return end
	local body = bodyOf(plr)
	if not body then return end
	if model:GetAttribute("OwnerId") ~= plr.UserId then
		toast(plr, "That is not yours", true)
		return
	end
	local center = Shared.CenterOf(model)
	local _, size = Shared.Footprint(model)
	if not center or (center - body.Position).Magnitude > Shared.BUILD_REACH + size.Magnitude / 2 then
		toast(plr, "Too far away", true)
		return
	end
	local box = boxes[model]
	if box and not Shared.IsEmpty(box) then
		toast(plr, "Empty it first", true)
		return
	end
	-- PACKED UP, it goes back into your hands when they hold the same kit
	-- with room on the stack, or are empty: pick a crate up, walk, put it
	-- down. Otherwise into the bag.
	local class = model:GetAttribute("EntropyItem")
	local info = Shared.Info(class)
	if not info then return end
	local hand = G.ActiveSlot(plr)
	local held = hand and G.GetSlot(plr, hand)
	local topUp = held and held.class == info.class and Inventory.FreeSlots()
		and (held.count or 1) < info.stack
	local intoEmpty = not held and hand and Inventory.CanUseSlot(info.class, hand)
	if not (topUp or intoEmpty) and Shared.Room(bagOf(plr), class) < 1 then
		toast(plr, "No room in your bag", true)
		return
	end

	for viewer, open in pairs(opened) do
		if open == model then closeContainer(viewer) end
	end
	for sleeper, s in pairs(sleeping) do
		if s.bed == model then wake(sleeper, "Your bed is gone") end
	end
	for owner, bed in pairs(spawnBed) do
		if bed == model then spawnBed[owner] = nil end
	end
	model:Destroy()
	if topUp then
		held.count = (held.count or 1) + 1
		G.PushInventory(plr)
		toast(plr, "+1 " .. info.name)
	elseif intoEmpty and G.GiveWeapon(plr, info.class, { count = 1 }, hand) then
		G.SetActiveSlot(plr, hand)
		G.PushInventory(plr)
		toast(plr, "+1 " .. info.name)
	else
		give(plr, class, 1)
	end
end

--=====================================================================
-- THE FACILITY: beds, toilets, water, junk, research
--=====================================================================

local function boundsOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	if inst:IsA("Model") then
		local ok, cf, size = pcall(inst.GetBoundingBox, inst)
		if ok then return cf, size end
	end
	return nil
end

-- Where a body lies on a bed: its top, a hull's half-height up.
local function bedSpot(bed)
	local cf, size = boundsOf(bed)
	if not cf then return nil end
	return CFrame.new(cf.Position + Vector3.new(0, size.Y / 2 + 2.6, 0))
end

function wake(plr, why)
	local s = sleeping[plr]
	if not s then return end
	sleeping[plr] = nil
	-- Its own share of Frozen: an admin's freeze holds through waking up.
	G.SetModifier(plr, "entropy_sleep", "Frozen", nil)
	plr:SetAttribute("Sleeping", nil)
	if why then toast(plr, why) end
	updateMoveScale(plr)
	push(plr)
end

-- SLEEP: lie down and the night goes by -- energy comes back at the bed's
-- rate (RestRate: a bed twice a sleeping bag's), and the world goes on
-- without you. Getting hurt wakes you, and so does using the bed again.
-- Wherever you last lay down is where you wake up after dying.
local function sleep(plr, bed)
	if sleeping[plr] then
		wake(plr, "You get up")
		return
	end
	local spot = bedSpot(bed)
	if not (spot and bodyOf(plr)) then return end
	spawnBed[plr] = bed
	local n = needsOf(plr)
	if n.fatigue >= 95 then
		toast(plr, "You're not tired -- but this is where you'll wake up now")
		push(plr)
		return
	end
	sleeping[plr] = {
		bed = bed,
		rate = tonumber(bed:GetAttribute("RestRate")) or 1,
	}
	G.SetModifier(plr, "entropy_sleep", "Frozen", true)
	plr:SetAttribute("Sleeping", true)
	G.Move(plr, spot)
	toast(plr, "You lie down. Use the bed again to get up.")
	updateMoveScale(plr)
	push(plr)
end

local function useToilet(plr)
	local n = needsOf(plr)
	if n.bladder >= 90 then
		toast(plr, "You don't need to go")
		return
	end
	n.bladder = 100
	toast(plr, "Much better.")
	push(plr)
end

-- WATER: fills every empty bottle you carry, or else a drink straight
-- from the tap.
local function useWater(plr, source)
	if not bodyOf(plr) then return end
	local bag = bagOf(plr)
	local empties = Shared.Count(bag, "EmptyBottle")
	if empties > 0 and ItemRegistry.Class("WaterBottle") then
		local taken = Shared.Remove(bag, "EmptyBottle", empties)
		local filled = Shared.Add(bag, "WaterBottle", taken)
		if filled < taken then Shared.Add(bag, "EmptyBottle", taken - filled) end
		toast(plr, ("Filled %d bottle%s"):format(filled, filled == 1 and "" or "s"))
		push(plr)
		return
	end
	local now = os.clock()
	if now - (drankAt[plr] or 0) < 0.8 then return end
	drankAt[plr] = now
	applyConsume(plr, { name = "Water", consume = { thirst = 25 } })
	toast(plr, ("You drink from the %s"):format(tostring(source:GetAttribute("UseLabel") or "tap"):lower()))
	push(plr)
end

-- WHAT JUNK IS MADE OF, by its SalvageKind attribute: { class, min, max,
-- chance }. Something always comes off it.
local SALVAGE = {
	electronics = { { "Plastic", 1, 2, 1 }, { "Wire", 1, 2, 0.9 }, { "Circuit", 1, 1, 0.35 }, { "Battery", 1, 1, 0.15 } },
	furniture = { { "ScrapMetal", 1, 3, 1 }, { "Cloth", 1, 2, 0.6 }, { "Pipe", 1, 1, 0.4 } },
	appliance = { { "ScrapMetal", 2, 3, 1 }, { "Wire", 1, 2, 0.8 }, { "Battery", 1, 1, 0.3 }, { "Pipe", 1, 1, 0.3 } },
	junk = { { "ScrapMetal", 1, 2, 1 }, { "Plastic", 1, 1, 0.5 } },
}

local function reclaim(plr, n)
	local lvl = levelOf(plr, "Reclamation")
	if lvl > 0 and math.random() < lvl * 0.08 then return n + 1 end
	return n
end

-- TAKING AN ITEM APART (Salvage, in the bag): its `salvage` parts.
local function salvageItem(plr, index)
	local bag = bagOf(plr)
	local slot = bag.slots[index]
	local info = slot and Shared.Info(slot.class)
	if not (info and info.salvage and bodyOf(plr)) then return end
	takeFromSlot(bag, index, 1)
	local got = {}
	for _, entry in ipairs(info.salvage) do
		local class = type(entry[1]) == "string" and ItemRegistry.Class(entry[1])
		if class then
			local n = reclaim(plr, math.max(1, math.floor(tonumber(entry[2]) or 1)))
			stow(plr, class, n)
			table.insert(got, ("%d %s"):format(n, Shared.Name(class)))
		end
	end
	addXP(plr, "Reclamation", 6)
	toast(plr, ("Took apart a %s: %s"):format(info.name, #got > 0 and table.concat(got, ", ") or "nothing useful"))
	push(plr)
end

local function hideJunk(inst, hidden)
	local parts = inst:IsA("BasePart") and { inst } or inst:GetDescendants()
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") then
			if hidden then
				part:SetAttribute("JunkWas", ("%s,%s,%s"):format(part.Transparency, tostring(part.CanCollide), tostring(part.CanQuery)))
				part.Transparency, part.CanCollide, part.CanQuery = 1, false, false
			else
				local was = part:GetAttribute("JunkWas")
				if type(was) == "string" then
					local t, c, q = was:match("^([^,]+),([^,]+),([^,]+)$")
					part.Transparency = tonumber(t) or 0
					part.CanCollide = c == "true"
					part.CanQuery = q == "true"
					part:SetAttribute("JunkWas", nil)
				end
			end
		end
	end
	if hidden then
		CollectionService:RemoveTag(inst, USE_TAG)
	else
		CollectionService:AddTag(inst, USE_TAG)
	end
end

-- STRIPPING JUNK in the world: parts off it, and it is gone until
-- sv_entropy_salvage_refill has passed.
local function stripJunk(plr, inst)
	if stripped[inst] or not bodyOf(plr) then return end
	local def = SALVAGE[tostring(inst:GetAttribute("SalvageKind") or "junk")] or SALVAGE.junk
	local got = {}
	for i, entry in ipairs(def) do
		local class = ItemRegistry.Class(entry[1])
		if class and (math.random() < entry[4] or (i == 1 and #got == 0)) then
			local n = reclaim(plr, math.random(entry[2], entry[3]))
			stow(plr, class, n)
			table.insert(got, ("%d %s"):format(n, Shared.Name(class)))
		end
	end
	addXP(plr, "Reclamation", 12)
	toast(plr, ("Stripped the %s: %s"):format(tostring(inst:GetAttribute("UseLabel") or inst.Name):lower(),
		#got > 0 and table.concat(got, ", ") or "nothing useful"))
	stripped[inst] = true
	hideJunk(inst, true)
	GameClock.Delay(math.max(tonumber(Config.Get("sv_entropy_salvage_refill")) or 600, 5), function()
		if inst.Parent then
			stripped[inst] = nil
			hideJunk(inst, false)
		end
	end)
	push(plr)
end

local function pushAll()
	for _, other in ipairs(Players:GetPlayers()) do push(other) end
end

-- RESEARCH: an advanced part analyzed at a Research Bench (used up in the
-- process) unlocks every recipe that needs it, for everybody.
local function analyze(plr, index)
	local bag = bagOf(plr)
	local slot = bag.slots[index]
	local info = slot and Shared.Info(slot.class)
	local body = bodyOf(plr)
	if not (info and body) then return end
	if not info.research then
		toast(plr, "There's nothing to learn from that", true)
		return
	end
	if known[info.class] then
		toast(plr, "You already know what that's for")
		return
	end
	if not Shared.StationsNear(body.Position, Shared.REACH).Research then
		toast(plr, "You need to be at a Research Bench", true)
		return
	end
	takeFromSlot(bag, index, 1)
	known[info.class] = true
	local unlocked = {}
	for _, recipe in ipairs(Shared.Recipes()) do
		for _, input in ipairs(recipe.inputs) do
			if input.class == info.class and not Shared.LockedBy(recipe, known, true) then
				table.insert(unlocked, recipe.name)
				break
			end
		end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		toast(other, ("%s analyzed a %s%s"):format(other == plr and "You" or plr.DisplayName, info.name,
			#unlocked > 0 and (" -- unlocked " .. table.concat(unlocked, ", ")) or ""))
	end
	pushAll()
end

-- A fixture a MAP put there, made usable on arrival.
local function setUpFixture(kind, verb)
	return function(inst)
		if not inst:IsDescendantOf(workspace) or inst:GetAttribute("EntropyKind") then return end
		inst:SetAttribute("EntropyKind", kind)
		if inst:GetAttribute("UseVerb") == nil then inst:SetAttribute("UseVerb", verb) end
		if inst:GetAttribute("UseLabel") == nil then inst:SetAttribute("UseLabel", inst.Name) end
		CollectionService:AddTag(inst, USE_TAG)
	end
end

-- On from the bag; whatever was in that slot goes back in the bag.
local function wear(plr, index)
	local bag = bagOf(plr)
	local s = index and bag.slots[index]
	local info = s and Shared.Info(s.class)
	if not (info and info.gear) then return end
	local slot = gearSlotOf(info)
	local w = wornOf(plr)
	local old = w[slot]
	takeFromSlot(bag, index, 1)
	if old then
		if Shared.Room(bag, old) < 1 then
			Shared.Add(bag, info.class, 1)
			toast(plr, "No room in your bag for what you have on", true)
			push(plr)
			return
		end
		Shared.Add(bag, old, 1)
	end
	w[slot] = info.class
	applyGear(plr, slot, info.class)
	toast(plr, "Wearing " .. info.name)
	push(plr)
end

local function takeOff(plr, slot)
	local w = wornOf(plr)
	local class = type(slot) == "string" and w[slot]
	if not class then return end
	local bag = bagOf(plr)
	if Shared.Room(bag, class) < 1 then
		toast(plr, "No room in your bag", true)
		return
	end
	Shared.Add(bag, class, 1)
	w[slot] = nil
	applyGear(plr, slot, nil)
	push(plr)
end

--=====================================================================
-- THE STATION'S PAGE (the main menu's Entropy Station button, Manage.luau)
--=====================================================================
-- What anyone can see about this world, and what they may do to it:
--
--   everyone   see whose world it is and how saving goes; Unstuck (back to
--              their bed, or a spawn -- once a minute); start their own
--              character over
--   admins     save now
--   the host   make and unmake admins (kept with this world), and wipe
--              the world: builds, research, searched containers, doors --
--              the map starts over. Everyone's character is theirs to keep,
--              unless the host wipes them too.

local unstuckAt = {}   -- [Player] = os.clock() they may use it again
local nameCache = {}   -- [UserId] = name, for a world owner who is not here

local function nameOf(userId)
	if not userId then return nil end
	local here = Players:GetPlayerByUserId(userId)
	if here then return here.DisplayName end
	if nameCache[userId] == nil then
		local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		nameCache[userId] = ok and name or ("#" .. tostring(userId))
	end
	return nameCache[userId]
end

local function manageInfo(plr)
	local ok, status = pcall(G.SaveStatus)
	status = ok and type(status) == "table" and status or {}
	local okSaved, saved = pcall(G.SavedAdmins)
	saved = okSaved and type(saved) == "table" and saved or {}
	local okGrant, canGrant = pcall(G.CanMakeAdmins, plr)
	local okMap, _, map = pcall(G.CurrentMap)
	local research = 0
	for _ in pairs(known) do research += 1 end
	local players = {}
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(players, { name = p.Name, display = p.DisplayName, id = p.UserId,
			host = G.IsHost(p), admin = G.IsAdmin(p), saved = saved[p.UserId] ~= nil })
	end
	local away = {}
	for id, name in pairs(saved) do
		if not Players:GetPlayerByUserId(id) then table.insert(away, { id = id, name = tostring(name) }) end
	end
	local host = G.Host()
	return {
		owner = nameOf(status.worldOwner), ownerIsYou = status.worldOwner == plr.UserId,
		host = host and host.DisplayName or nil,
		youHost = G.IsHost(plr), youAdmin = G.IsAdmin(plr),
		canGrant = okGrant and canGrant == true and G.IsAdmin(plr),
		mode = status.mode, held = status.worldHeld == true, why = status.worldWhy,
		savedAgo = tonumber(status.worldSavedAt) and (os.time() - status.worldSavedAt) or nil,
		map = okMap and map or nil, builds = buildsFolder and #buildsFolder:GetChildren() or 0, research = research,
		players = players, away = away,
		unstuckIn = math.max(math.ceil((unstuckAt[plr] or 0) - os.clock()), 0),
	}
end

local function unstuck(plr)
	if not G.IsAlive(plr) then return toast(plr, "You're not in the world -- join first", true) end
	local now = os.clock()
	if (unstuckAt[plr] or 0) > now then
		return toast(plr, ("Unstuck again in %d s"):format(math.ceil(unstuckAt[plr] - now)), true)
	end
	if sleeping[plr] then wake(plr) end
	local bed = spawnBed[plr]
	local spot = bed and bed.Parent and bedSpot(bed)
	if not spot then
		local ok, cf = pcall(G.GetSpawnPoint, plr)
		spot = ok and typeof(cf) == "CFrame" and cf or nil
	end
	if not spot then return toast(plr, "Nowhere to put you -- this map has no spawn", true) end
	unstuckAt[plr] = now + 60
	closeContainer(plr)
	G.Move(plr, spot)
	toast(plr, bed and bed.Parent and "Back at your bed" or "Back at a spawn")
end

local function manage(plr, op, arg)
	local admin = G.IsAdmin(plr)
	local host = G.IsHost(plr)
	if op == "info" then
		-- below
	elseif op == "save" then
		if not admin then return toast(plr, "Only an admin can save", true) end
		task.spawn(function()
			local ok = pcall(G.SaveNow)
			toast(plr, ok and "Saved" or "Couldn't save", not ok)
			stateRemote:FireClient(plr, "manage", manageInfo(plr))
		end)
		return
	elseif op == "unstuck" then
		unstuck(plr)
	elseif op == "resetme" then
		if not Server.ResetPlayer then return toast(plr, "Saves aren't ready yet", true) end
		Server.ResetPlayer(plr)
		toast(plr, "Your character starts over -- join when you're ready")
	elseif op == "wipe" or op == "wipeall" then
		if not host then return toast(plr, "Only the host can wipe their world", true) end
		if not Server.WipeWorld then return toast(plr, "Saves aren't ready yet", true) end
		Server.WipeWorld(op == "wipeall")
		for _, p in ipairs(Players:GetPlayers()) do
			toast(p, op == "wipeall" and "The host wiped the world and everyone's characters -- a fresh start"
				or "The host wiped the world -- a fresh start")
		end
	elseif op == "admin" or op == "unadmin" then
		local okGrant, canGrant = pcall(G.CanMakeAdmins, plr)
		if not (okGrant and canGrant and admin) then return toast(plr, "Only the host can make admins", true) end
		local id = tonumber(arg)
		if not id then return end
		if op == "admin" then
			local target = Players:GetPlayerByUserId(id)
			if not target then return toast(plr, "They're not here", true) end
			G.MakeAdmin(target)
			toast(plr, target.DisplayName .. " is an admin")
			toast(target, plr.DisplayName .. " made you an admin")
		else
			if G.IsHost(Players:GetPlayerByUserId(id)) then return toast(plr, "The host is always an admin", true) end
			G.RemoveAdmin(id)
			toast(plr, "No longer an admin: " .. tostring(nameOf(id)))
			local target = Players:GetPlayerByUserId(id)
			if target then toast(target, "You're no longer an admin") end
		end
	else
		return
	end
	stateRemote:FireClient(plr, "manage", manageInfo(plr))
end

local ACTIONS = {
	manage = function(plr, op, arg) manage(plr, op, arg) end,
	use = function(plr, index) consume(plr, tonumber(index)) end,
	wear = function(plr, index) wear(plr, tonumber(index)) end,
	takeoff = function(plr, slot) takeOff(plr, slot) end,
	salvage = function(plr, index) salvageItem(plr, tonumber(index)) end,
	analyze = function(plr, index) analyze(plr, tonumber(index)) end,
	drop = function(plr, index, all) drop(plr, tonumber(index), all == true) end,
	equip = function(plr, index, hand) toHand(plr, "bag", tonumber(index), tonumber(hand)) end,
	stash = function(plr, hand, index) fromHand(plr, tonumber(hand), "bag", tonumber(index)) end,
	tohand = function(plr, kind, index, hand, n)
		toHand(plr, kind == "box" and "box" or "bag", tonumber(index), tonumber(hand), tonumber(n))
	end,
	fromhand = function(plr, hand, kind, index, n)
		fromHand(plr, tonumber(hand), kind == "box" and "box" or "bag", tonumber(index), tonumber(n))
	end,
	movehand = function(plr, a, b) moveHand(plr, tonumber(a), tonumber(b)) end,
	usehand = function(plr, hand) useHand(plr, tonumber(hand)) end,
	move = function(plr, fk, fi, tk, ti, n) move(plr, fk, tonumber(fi), tk, tonumber(ti), tonumber(n)) end,
	quick = function(plr, fk, fi, n) quick(plr, fk, tonumber(fi), tonumber(n)) end,
	takeall = function(plr) takeAll(plr) end,
	storematch = function(plr) storeMatching(plr) end,
	split = function(plr, kind, index) split(plr, kind, tonumber(index)) end,
	sort = function(plr, kind) sortBox(plr, kind) end,
	close = function(plr) closeContainer(plr) end,
	craft = function(plr, class) craft(plr, class) end,
	hold = function(plr, kind, index) hold(plr, kind == "box" and "box" or "bag", tonumber(index)) end,
	place = function(plr, hand, class, center, yaw) place(plr, tonumber(hand), class, center, yaw) end,
	demolish = function(plr, model) demolish(plr, model) end,
	sync = function(plr) push(plr) end,
}

--=====================================================================
-- START
--=====================================================================

--=====================================================================
-- SOLDIERS AND ZEDS
--=====================================================================
-- Hostile NPCs, run by the engine (NPCServer): spawned with its own command,
-- `npc_create soldier [count] [roam]` / `npc_create zed [count]`, or
-- Glacier.SpawnNPC from a map or a mode.
--
-- Both have the body a player has, with the players' animations: nothing
-- dressed on, nothing posed (the engine's NPC rule).
--
-- A SOLDIER patrols its patch (roam studs round where it was spawned; out
-- of a fight no further than leash, in one wherever it goes, and back after),
-- sees only ahead and hears only close: come up
-- behind one crouched or with the walk key and it will not know you are
-- there. Each carries one of these, at random; a weapon this server does
-- not have installed is skipped.
local SOLDIER_WEAPONS = { "USP", "M4A1", "Glock" }

-- What else a dead one might leave besides its gun: { class, chance }.
local SOLDIER_LOOT = {
	{ "RationBar", 0.35 },
	{ "Bandage", 0.3 },
	{ "WaterBottle", 0.2 },
}

local function defineSoldier()
	if type(G.DefineNPC) ~= "function" then
		warn("[Entropy Station] this engine has no NPCs -- soldiers are off")
		return
	end
	local ok, err = pcall(G.DefineNPC, "soldier", {
		displayName = "Soldier",
		-- Shouts as it spots you and calls its side in.
		sounds = { alert = "soldier_alert" },
		-- In uniform (catalog ids; Dev Tools' NPCs tab changes it, and can
		-- add more for variety -- one each, at random).
		look = {
			shirt = { 88799608902488 },
			pants = { 12893371045 },
			accessories = { 122980582819130 },   -- the helmet
			-- People: one of these each.
			skin = { "#ffdbac", "#f1c27d", "#e0ac69", "#c68642", "#8d5524", "#5c3a1e" },
		},
		-- Human: it goes for every zed in sight, as it does for you.
		faction = "human",
		hunts = { "zombie" },
		health = 100,
		armor = 40,
		weapons = SOLDIER_WEAPONS,
		walkSpeed = 9,
		runSpeed = 16,
		senses = "sight",
		sight = 140,        -- a standing player; crouched, 60% of it
		fov = 110,          -- ahead only
		noticeTime = 0.9,   -- seconds to spot someone close and dead ahead
		hearing = 12,       -- a running player's footsteps; crouched / walking, a fraction
		gunHearing = 120,
		roam = 35,
		leash = 90,
		reaction = 0.45,
		spread = 1.4,         -- sharp at a still target; a sprinter crossing its sights is
		                      -- another matter (trackLag)
		damageScale = 0.5,    -- against players
		npcDamageScale = 1,   -- against zeds: the whole round
		dropWeapon = false,   -- its gun is dropped below, as this pack's own item
		-- Its gun on the ground where it fell, and maybe something else.
		onDeath = function(npc)
			if not dropsFolder then return end
			local at = groundAt(npc.root.Position, { npc.model, dropsFolder, buildsFolder })
			if npc.weapon then spawnDrop(npc.weapon, 1, at) end
			for _, entry in ipairs(SOLDIER_LOOT) do
				if ItemRegistry.Class(entry[1]) and math.random() < entry[2] then
					spawnDrop(entry[1], 1, at + Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10))
				end
			end
		end,
	})
	if not ok then warn("[Entropy Station] soldier: " .. tostring(err)) end
end

-- ZEDS: the dead. They always know where the closest player is, through any
-- wall, and come for them -- the engine's pathfinding takes them round
-- whatever is in the way, and a crowd spreads round you rather than
-- queueing. Each rolls its own pace, so a horde has walkers and runners. A
-- blow at arm's length; headshots count four times, as for anyone. Same
-- body and animations as a player, like every NPC.
local ZED_LOOT = {
	{ "Cloth", 0.3 },
	{ "ScrapMetal", 0.2 },
	{ "Tape", 0.1 },
}
-- And, half the time, meat. Cook it.
local ZED_MEAT_CHANCE = 0.5
local function defineZed()
	local ok, err = pcall(G.DefineNPC, "zed", {
		displayName = "Zombie",
		-- In what is left of their clothes (catalog ids; Dev Tools' NPCs tab).
		look = {
			shirt = { 124985938421281 },
			pants = { 81137689855035 },
			-- Dead a while: grey-greens, one each.
			skin = { "#7f8c6e", "#6b8e4e", "#8a9a7b", "#4f6b3a" },
		},
		-- A zombie: soldiers are as much meat as you are.
		faction = "zombie",
		hunts = { "human" },
		health = 150,
		senses = "omniscient",
		walkSpeed = 7,
		runSpeed = { 8, 18 },     -- walkers to runners
		melee = { damage = 34, range = 3.2, cooldown = 1.1, windup = 0.3 },
		sounds = { melee = "zed_swipe" },
		roam = 0,
		-- The players' animations, as every NPC body has. To give zeds a
		-- shamble and a swipe of their own, swap them by asset id:
		-- animations = { Walk = "rbxassetid://...", Melee = "rbxassetid://..." },
		corpseTime = 8,
		onDeath = function(npc)
			if not dropsFolder then return end
			local at = groundAt(npc.root.Position, { npc.model, dropsFolder, buildsFolder })
			if ItemRegistry.Class("MysteryMeat") and math.random() < ZED_MEAT_CHANCE then
				spawnDrop("MysteryMeat", 1, at)
			end
			for _, entry in ipairs(ZED_LOOT) do
				if ItemRegistry.Class(entry[1]) and math.random() < entry[2] then
					spawnDrop(entry[1], 1, at + Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10))
					break
				end
			end
		end,
	})
	if not ok then warn("[Entropy Station] zed: " .. tostring(err)) end
end

-- SAVES, started from Server.Start once the engine is in hand (G).
local function startSaves()
	--=================================================================
	-- SAVES (the engine's SaveServer): kept between sessions, in section
	-- "Entropy_Station" of each save.
	--
	-- A PLAYER'S: the hotbar and the bag (a particular gun's magazine with
	-- it), needs, being soiled or sick, skills, the bed they wake in, and
	-- where they stood (alive, on which map, facing which way). Put back as
	-- they first spawn after joining -- where they stood, if it's on this map
	-- and still clear; else their bed.
	-- THE WORLD'S: every build on each map (where, whose, a crate's
	-- contents, a door left open, a lamp left off), the facility's research,
	-- and what is left in the map's containers someone has searched (which
	-- refill on their own clock again from when they are put back). Doors
	-- and switches a MAP places keep themselves (SaveState: MoverServer).
	--=================================================================
	local SAVE = "Entropy_Station"
	local hotbarCache = {}     -- [Player] = the hotbar as last read (the engine may let go of it first as they leave)
	local ammoCache = {}       -- [Player] = their ammo pools as last read, the same way
	local function poolOf(plr)
		local ok, pool = pcall(G.AmmoPool, plr)
		return ok and pool or nil
	end
	local left = {}            -- [Player] = true once their save is written on leaving
	local pendingPlayer = {}   -- [Player] = their saved state, to put back as they spawn
	local restoredMaps = {}    -- [map] = true once its builds are back: only then is it saved over
	local orphans = {}         -- [map] = { build records with no model to put back: kept, not lost }
	local savedLoot = {}       -- [id] = slots, a searched container's contents to put back as it arrives

	local function mapName()
		local ok, _, name = pcall(G.CurrentMap)
		return (ok and type(name) == "string" and name ~= "") and name or "map"
	end

	local function cfOut(cf)
		return { cf:GetComponents() }
	end
	local function cfIn(t)
		if type(t) ~= "table" or #t ~= 12 then return nil end
		for i = 1, 12 do if type(t[i]) ~= "number" then return nil end end
		return CFrame.new(table.unpack(t))
	end

	local function slotOut(slot)
		if not slot then return false end
		local out = { c = slot.class, n = slot.count or 1 }
		if slot.inst then
			out.a = tonumber(slot.inst.ammo)
			out.r = tonumber(slot.inst.reserve)
		end
		return out
	end
	local function slotIn(t)
		if type(t) ~= "table" or type(t.c) ~= "string" then return nil end
		local info = Shared.Info(t.c)
		if not info then return nil end
		local inst = nil
		if t.a ~= nil or t.r ~= nil then inst = { ammo = tonumber(t.a), reserve = tonumber(t.r) } end
		return { class = info.class, count = math.max(math.floor(tonumber(t.n) or 1), 1), inst = inst }
	end
	local function boxOut(box)
		local out = {}
		for i = 1, box.size do out[i] = slotOut(box.slots[i]) end
		return out
	end
	local function boxIn(box, list)
		if type(list) ~= "table" then return end
		for i = 1, box.size do box.slots[i] = slotIn(list[i]) end
	end

	-- The hotbar, as plain slots; nil when the engine no longer has it.
	local function hotbarOf(plr)
		local out, any = {}, false
		for i = 1, Inventory.ActiveCount() do
			local ok, item = pcall(G.GetSlot, plr, i)
			if not ok then return nil end
			if item then
				any = true
				out[i] = { c = item.class, n = item.count or 1, a = tonumber(item.ammo), r = tonumber(item.reserve) }
			else
				out[i] = false
			end
		end
		return out, any
	end

	-- PLAYER --------------------------------------------------------------

	local function writePlayer(plr)
		local section = G.PlayerSave(plr, SAVE)
		if not section or left[plr] then return end
		local hands = hotbarOf(plr)
		if hands then
			hotbarCache[plr] = hands
			ammoCache[plr] = poolOf(plr) or ammoCache[plr]
		end
		local now = GameClock.Now()
		local e = effectsOf(plr)
		local bed = spawnBed[plr]
		section.v = 1
		section.hands = hotbarCache[plr] or {}
		section.ammo = ammoCache[plr] or {}   -- rounds by ammo class (AmmoTypes)
		section.bag = boxOut(bagOf(plr))
		section.needs = table.clone(needsOf(plr))
		section.soiled = math.max(e.soiledUntil - now, 0)
		section.sick = math.max(e.sickUntil - now, 0)
		section.skills = table.clone(skillsOf(plr))
		section.worn = table.clone(wornOf(plr))
		local seenList = {}
		for class in pairs(seenOf(plr)) do table.insert(seenList, class) end
		section.seen = seenList
		section.bed = (bed and bed.Parent) and bed:GetAttribute("BuildId") or nil
		-- WHERE THEY STAND, alive, on this map: where they come back.
		local body = bodyOf(plr)
		local at = (body and body.CFrame) or Server.LastSpot[plr]
		if at and G.IsAlive(plr) ~= false then
			local _, yaw = at:ToEulerAnglesYXZ()
			section.spot = { map = mapName(), p = { at.X, at.Y, at.Z }, yaw = yaw }
		else
			section.spot = nil
		end
	end

	local function restorePlayer(plr, data)
		if type(data) ~= "table" or data.v == nil then return end
		-- The hotbar: each saved slot back where it was.
		if type(data.hands) == "table" then
			for i = 1, Inventory.ActiveCount() do
				local t = data.hands[i]
				local slot = slotIn(t)
				if slot then
					if G.GetSlot(plr, i) then G.TakeSlot(plr, i) end
					G.GiveWeapon(plr, slot.class, slotOpts(slot.class, slot.count,
						(t.a ~= nil or t.r ~= nil) and { ammo = tonumber(t.a), reserve = tonumber(t.r) } or nil), i)
				end
			end
			G.PushInventory(plr)
		end
		-- Their rounds, by ammo class -- after the guns, which may have
		-- brought a few of their own.
		if type(data.ammo) == "table" then
			for key, n in pairs(data.ammo) do
				if type(key) == "string" and type(n) == "number" then pcall(G.GiveAmmo, plr, key, n) end
			end
		end
		boxIn(bagOf(plr), data.bag)
		if type(data.needs) == "table" then
			local n = needsOf(plr)
			for k, v in pairs(data.needs) do
				if n[k] ~= nil and type(v) == "number" then n[k] = math.clamp(v, 0, 100) end
			end
		end
		local e, now = effectsOf(plr), GameClock.Now()
		e.soiledUntil = now + math.max(tonumber(data.soiled) or 0, 0)
		e.sickUntil = now + math.max(tonumber(data.sick) or 0, 0)
		if type(data.skills) == "table" then
			local sk = skillsOf(plr)
			for name, xp in pairs(data.skills) do
				if type(xp) == "number" then sk[name] = math.max(xp, 0) end
			end
		end
		-- What they had picked up before, and what they carry now: known,
		-- without a notice for each.
		if type(data.seen) == "table" then
			local s = seenOf(plr)
			for _, class in ipairs(data.seen) do
				if type(class) == "string" then s[class] = true end
			end
		end
		discover(plr, true)
		-- What they had on, back on (and its bonuses with it).
		if type(data.worn) == "table" then
			local w = wornOf(plr)
			for slot, class in pairs(data.worn) do
				local info = type(class) == "string" and Shared.Info(class)
				if GEAR_SLOTS[slot] and info and info.gear then
					w[slot] = info.class
					applyGear(plr, slot, info.class)
				end
			end
		end
		-- WHERE THEY LEFT OFF, on the same map, if it is still a place to
		-- stand: ground under it, nothing solid in it. Ahead of the bed,
		-- which is where they wake after dying.
		local resumed = false
		local spot = data.spot
		if type(spot) == "table" and spot.map == mapName() and type(spot.p) == "table"
			and type(spot.p[1]) == "number" and type(spot.p[2]) == "number" and type(spot.p[3]) == "number" then
			local pos = Vector3.new(spot.p[1], spot.p[2], spot.p[3])
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { dropsFolder, G.PuppetOf(plr) and G.PuppetOf(plr).Parent or dropsFolder }
			pcall(function() params.RespectCanCollide = true end)
			local ground = workspace:Raycast(pos, Vector3.new(0, -12, 0), params)
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Exclude
			op.FilterDescendantsInstances = params.FilterDescendantsInstances
			pcall(function() op.RespectCanCollide = true end)
			local blocked = #workspace:GetPartBoundsInBox(CFrame.new(pos + Vector3.new(0, 0.5, 0)), Vector3.new(1.6, 3, 1.6), op) > 0
			if ground and not blocked and G.IsAlive(plr) then
				G.Move(plr, CFrame.new(pos) * CFrame.Angles(0, tonumber(spot.yaw) or 0, 0))
				resumed = true
				toast(plr, "Back where you left off")
			end
		end
		-- The bed they last lay down in, if it is still in the world: they
		-- wake there.
		if type(data.bed) == "string" then
			for _, model in ipairs(buildsFolder:GetChildren()) do
				if model:GetAttribute("BuildId") == data.bed then
					spawnBed[plr] = model
					local bedAt = bedSpot(model)
					if bedAt and G.IsAlive(plr) and not resumed then
						G.Move(plr, bedAt)
						toast(plr, "You wake up in your bed")
					end
					break
				end
			end
		end
		hotbarCache[plr] = hotbarOf(plr)
		ammoCache[plr] = poolOf(plr)
		publishLevel(plr)
		updateMoveScale(plr)
		push(plr)
	end

	local function tryRestore(plr)
		local data = pendingPlayer[plr]
		if data and G.IsAlive(plr) then
			pendingPlayer[plr] = nil
			local ok, err = pcall(restorePlayer, plr, data)
			if not ok then warn("[Entropy Station] putting back " .. plr.Name .. ": " .. tostring(err)) end
		end
	end

	local function playerLoaded(plr)
		local section = G.PlayerSave(plr, SAVE)
		if section and section.v ~= nil then
			pendingPlayer[plr] = table.clone(section)
			task.defer(tryRestore, plr)
		end
	end

	-- WORLD ---------------------------------------------------------------

	local function buildOut(model)
		local info = Shared.Info(model:GetAttribute("EntropyItem"))
		if not info then return nil end
		local closed = model:GetAttribute("ClosedPivot")
		local rec = {
			id = model:GetAttribute("BuildId"),
			c = info.class,
			o = model:GetAttribute("OwnerId"),
			p = cfOut(typeof(closed) == "CFrame" and closed or model:GetPivot()),
		}
		if model:GetAttribute("Open") == true then rec.open = true end
		-- A depot's store, and a turret standing on a site (EngineerServer).
		if tonumber(model:GetAttribute("Materials")) then rec.mats = model:GetAttribute("Materials") end
		if model:GetAttribute("TurretBuilt") == true then rec.turret = true end
		if model:GetAttribute("LampOn") == false then rec.lampOff = true end
		if boxes[model] then rec.box = boxOut(boxes[model]) end
		return rec
	end

	local function restoreBuilds(map)
		if restoredMaps[map] then return end
		local world = G.WorldSave(SAVE)
		if not world then return end
		restoredMaps[map] = true
		local list = type(world.builds) == "table" and world.builds[map]
		if type(list) ~= "table" then return end
		orphans[map] = {}
		for _, rec in ipairs(list) do
			local info = type(rec) == "table" and Shared.Info(rec.c)
			local pivot = type(rec) == "table" and cfIn(rec.p)
			local model = info and info.place and pivot
				and makeBuild(info, tonumber(rec.o) or 0, function() return pivot end, rec.id)
			if model then
				if rec.box and boxes[model] then boxIn(boxes[model], rec.box) end
				if rec.open then toggleDoor(model) end
				if rec.lampOff then toggleLamp(model) end
				if tonumber(rec.mats) then model:SetAttribute("Materials", tonumber(rec.mats)) end
				if rec.turret == true then model:SetAttribute("TurretBuilt", true) end
			elseif type(rec) == "table" then
				table.insert(orphans[map], rec)
			end
		end
	end

	local function lootId(inst)
		local id = inst:GetAttribute("SaveId")
		return (type(id) == "string" and id ~= "") and id or inst:GetFullName()
	end

	local function restoreLoot(inst)
		local slots = savedLoot[lootId(inst)]
		if not slots then return end
		savedLoot[lootId(inst)] = nil
		boxIn(containerBox(inst), slots)
		local wait = tonumber(inst:GetAttribute("RefillTime")) or tonumber(Config.Get("sv_entropy_loot_refill")) or 300
		refillAt[inst] = GameClock.Now() + wait
	end

	local function worldLoaded()
		local world = G.WorldSave(SAVE)
		if not world then return end
		if type(world.research) == "table" then
			for _, class in ipairs(world.research) do
				local info = type(class) == "string" and Shared.Info(class)
				if info then known[info.class] = true end
			end
		end
		local map = mapName()
		local loot = type(world.loot) == "table" and world.loot[map]
		if type(loot) == "table" then
			for id, slots in pairs(loot) do savedLoot[id] = slots end
			for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_LOOT)) do
				if inst:IsDescendantOf(workspace) then restoreLoot(inst) end
			end
		end
		restoreBuilds(map)
		for _, plr in ipairs(Players:GetPlayers()) do push(plr) end
	end

	local function writeWorld()
		local world = G.WorldSave(SAVE)
		if not world then return end
		world.v = 1
		local research = {}
		for class in pairs(known) do table.insert(research, class) end
		table.sort(research)
		world.research = research
		local map = mapName()
		if restoredMaps[map] then
			world.builds = type(world.builds) == "table" and world.builds or {}
			local list = {}
			for _, model in ipairs(buildsFolder:GetChildren()) do
				local rec = model:GetAttribute("EntropyItem") and buildOut(model)
				if rec then table.insert(list, rec) end
			end
			for _, rec in ipairs(orphans[map] or {}) do table.insert(list, rec) end
			world.builds[map] = list
		end
		world.loot = type(world.loot) == "table" and world.loot or {}
		local loot = type(world.loot[map]) == "table" and world.loot[map] or {}
		for inst, box in pairs(boxes) do
			if CollectionService:HasTag(inst, Shared.TAG_LOOT) and inst:IsDescendantOf(workspace) and refillAt[inst] then
				loot[lootId(inst)] = boxOut(box)
			end
		end
		for id, slots in pairs(savedLoot) do
			if loot[id] == nil then loot[id] = slots end   -- not arrived this session: kept
		end
		world.loot[map] = loot
	end

	-- WIRING --------------------------------------------------------------

	task.spawn(function()
		on("SaveLoaded", function(plr)
			if plr == nil then worldLoaded() else playerLoaded(plr) end
		end)
		on("Saving", function(plr)
			local ok, err
			if plr == nil then ok, err = pcall(writeWorld) else ok, err = pcall(writePlayer, plr) end
			if not ok then warn("[Entropy Station] saving: " .. tostring(err)) end
		end)
		-- Saves already loaded before this pack started.
		if G.WorldSave(SAVE) then worldLoaded() end
		for _, plr in ipairs(Players:GetPlayers()) do
			if G.PlayerSave(plr, SAVE) then playerLoaded(plr) end
		end
	end)
	on("PlayerSpawned", function(plr)
		if typeof(plr) == "Instance" and plr:IsA("Player") then task.defer(tryRestore, plr) end
	end)
	on("PlayerKilled", function(victim)
		-- What they held lies where they fell now: not theirs to rejoin with.
		if typeof(victim) == "Instance" and victim:IsA("Player") then
			hotbarCache[victim] = {}
			ammoCache[victim] = {}   -- their rounds went with them
		end
	end)
	on("MapChanged", function()
		task.defer(function()
			local map = mapName()
			restoredMaps[map] = nil
			restoreBuilds(map)
		end)
	end)
	CollectionService:GetInstanceAddedSignal(Shared.TAG_LOOT):Connect(function(inst)
		task.defer(function()
			if inst:IsDescendantOf(workspace) then restoreLoot(inst) end
		end)
	end)
	-- The hotbar, kept fresh: as a player leaves the engine may let go of it
	-- before their save is written.
	task.spawn(function()
		while true do
			task.wait(2)
			for _, plr in ipairs(Players:GetPlayers()) do
				if G.IsAlive(plr) then
					local hands = hotbarOf(plr)
					if hands then
						hotbarCache[plr] = hands
						ammoCache[plr] = poolOf(plr) or ammoCache[plr]
					end
				end
			end
		end
	end)
	-- A CHARACTER STARTING OVER: what they carry, wear, know and need,
	-- their skills, their bed and where they stood -- in their save and in
	-- this session. They are taken out of the world (nothing is dropped)
	-- and join again fresh.
	Server.ResetPlayer = function(plr)
		local section = G.PlayerSave(plr, SAVE)
		if section then table.clear(section) end
		pendingPlayer[plr] = nil
		hotbarCache[plr], ammoCache[plr] = {}, {}
		Server.LastSpot[plr] = nil
		closeContainer(plr)
		if sleeping[plr] then wake(plr) end
		for slot in pairs(wornOf(plr)) do applyGear(plr, slot, nil) end
		bags[plr], needs[plr], effects[plr], skills[plr] = nil, nil, nil, nil
		worn[plr], seen[plr], spawnBed[plr] = nil, nil, nil
		for class, n in pairs(poolOf(plr) or {}) do pcall(G.TakeAmmo, plr, class, n) end
		pcall(G.Unload, plr)
		-- The join screen, so Join puts them in fresh.
		local showJoin = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ShowJoinUI")
		if showJoin then showJoin:FireClient(plr, true) end
		publishLevel(plr)
		updateMoveScale(plr)
		push(plr)
		pcall(G.SaveNow, plr)
	end

	-- A FRESH WORLD: every build, the research, what containers hold, doors
	-- and switches -- the save keeps only who the host made admin -- and the
	-- map loaded again. With everyone: each character here starts over too.
	Server.WipeWorld = function(everyone)
		table.clear(known)
		table.clear(savedLoot)
		table.clear(orphans)
		table.clear(spawnBed)
		for p in pairs(opened) do closeContainer(p) end
		for inst in pairs(boxes) do
			if CollectionService:HasTag(inst, Shared.TAG_LOOT) then
				boxes[inst] = nil
				refillAt[inst] = nil
			end
		end
		buildsFolder:ClearAllChildren()
		dropsFolder:ClearAllChildren()
		pcall(G.WipeWorldSave, { admins = true })
		if everyone then
			for _, p in ipairs(Players:GetPlayers()) do Server.ResetPlayer(p) end
		end
		local map = mapName()
		restoredMaps[map] = nil
		local ok, why = pcall(G.LoadMap, map)
		if not ok then warn("[Entropy Station] reloading the map after a wipe: " .. tostring(why)) end
		for _, p in ipairs(Players:GetPlayers()) do push(p) end
		-- Written once the map is back, so the wipe sticks even if the
		-- server closes before the next save.
		task.delay(5, function() pcall(G.SaveNow) end)
	end

	Server.WritePlayerSave = function(plr)
		pcall(writePlayer, plr)
		left[plr] = true
		task.delay(10, function()
			left[plr], hotbarCache[plr], pendingPlayer[plr] = nil, nil, nil
			ammoCache[plr] = nil
		end)
	end
end

function Server.Start(ctx)
	G = ctx.Glacier
	Shared.DefineCvars(Config)

	-- TEN FREE SLOTS: anything in any hand slot, as a stack. Off with
	-- sv_entropy_hotbar 0 for a mode that wants the engine's own rules.
	if Config.Get("sv_entropy_hotbar") ~= false then
		Config.Set("mp_slots", 10)
		Config.Set("mp_slotrules", "free")
	end

	-- EVERY WEAPON CAN BE DROPPED -- a pipe or a knife as well as a gun --
	-- and dying drops everything in your hands where you fell, as your bag
	-- is (dropBag, below).
	Config.Set("sv_dropWeapons", true)
	Config.Set("sv_dropMelee", true)
	Config.Set("sv_dropOnDeath", true)
	Config.Set("sv_dropAllOnDeath", true)

	-- Names over heads are this pack's own cards, with the level on them.
	Config.Set("sv_names", "off")
	-- No minimap: its worlds are built from pieces all round you, all the time.
	Config.Set("sv_minimap", "off")

	-- EVERY WORLD HAS A HOST: in a public server too, the first player in
	-- hosts when no admin is here. The world saved is theirs, and the host
	-- is an admin of it (`admin <name>` makes others admins, kept in it).
	Config.Set("sv_host_public", true)

	-- EVERYONE IS ON ONE SIDE: a healer's bolts mend any player they reach,
	-- and turrets and stealth count every player a friend (mp_coop).
	Config.Set("mp_coop", true)

	-- CROUCH SPRINTING, as survival games have it: the sprint key works
	-- crouched too (the engine's mv_crouchSprint). Off with
	-- sv_entropy_crouchsprint 0.
	if Config.Get("sv_entropy_crouchsprint") ~= false then
		Config.Set("mv_crouchSprint", true)
	end

	-- NO GROUND STRAFING: the engine's SGS (mv_groundStrafe) lifts you off
	-- the floor for a split second every time you duck, which is a speed
	-- trick for a shooter and a stumble in a survival game.
	-- sv_entropy_groundstrafe 1 keeps it.
	Config.Set("mv_groundStrafe", Config.Get("sv_entropy_groundstrafe") == true)

	-- Food and medicine are used from the hands with the trigger, through
	-- the engine's own item path (ItemServer). Their modules say useTime;
	-- what using one DOES is this pack's, so the hook is attached here.
	for class, stats in pairs(ItemRegistry.All()) do
		local info = Shared.Info(class)
		if info and info.consume and not ItemRegistry.ServerHook(stats, "OnUse") then
			stats.server = type(stats.server) == "table" and stats.server or {}
			stats.server.OnUse = function(user)
				return applyConsume(user, Shared.Info(class)) and "consume" or false
			end
		end
	end

	stateRemote = G.EnsureRemote(Shared.REMOTE_STATE, "RemoteEvent")
	actionRemote = G.EnsureRemote(Shared.REMOTE_ACTION, "RemoteEvent")
	buildsFolder = folder("EntropyBuilds")
	dropsFolder = folder("EntropyDrops")
	-- Stacks and bags lying about are LOOSE to the engine: a round goes
	-- through and knocks them about, and they are never ground to stand on.
	dropsFolder:SetAttribute("GlacierLoose", true)

	actionRemote.OnServerEvent:Connect(function(plr, op, ...)
		local fn = type(op) == "string" and ACTIONS[op]
		if not fn then return end
		-- Twenty a second is faster than any hand clicks a menu.
		local now = os.clock()
		if lastAction[plr] and now - lastAction[plr] < 0.05 then return end
		lastAction[plr] = now
		-- Indices arrive as whatever the client sent; every action re-reads
		-- the slot it names and does nothing if it is not what it should be.
		fn(plr, ...)
	end)

	on("Used", function(plr, inst)
		local kind = inst:GetAttribute("EntropyKind")
		-- Asleep, the only thing you can do is get up.
		if sleeping[plr] then
			wake(plr, "You get up")
			return
		end
		if kind == "drop" then pickUp(plr, inst)
		elseif kind == "container" then openContainer(plr, inst)
		elseif kind == "door" then toggleDoor(inst)
		elseif kind == "lamp" then toggleLamp(inst)
		elseif kind == "bed" then sleep(plr, inst)
		elseif kind == "toilet" then useToilet(plr)
		elseif kind == "water" then useWater(plr, inst)
		elseif kind == "salvage" then stripJunk(plr, inst)
		elseif kind == "station" then stateRemote:FireClient(plr, "open", "craft")
		end
	end)

	for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_LOOT)) do setUpLoot(inst) end
	CollectionService:GetInstanceAddedSignal(Shared.TAG_LOOT):Connect(setUpLoot)
	for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_STATION)) do setUpStation(inst) end
	CollectionService:GetInstanceAddedSignal(Shared.TAG_STATION):Connect(setUpStation)
	-- The facility's fixtures, from the map.
	for tag, fixture in pairs({
		[Shared.TAG_WATER] = setUpFixture("water", "Drink"),
		[Shared.TAG_TOILET] = setUpFixture("toilet", "Use"),
		[Shared.TAG_BED] = setUpFixture("bed", "Sleep"),
		[Shared.TAG_SALVAGE] = setUpFixture("salvage", "Salvage"),
	}) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do fixture(inst) end
		CollectionService:GetInstanceAddedSignal(tag):Connect(fixture)
	end

	-- Hurt in your sleep: you are awake.
	on("Damaged", function(model)
		local victim, kind = G.Identify(model)
		if kind == "player" and sleeping[victim] then wake(victim, "Something hits you -- you're awake!") end
	end)

	on("PlayerJoined", function(plr) push(plr) end)
	on("PlayerSpawned", function(plr)
		if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return end
		needs[plr] = freshNeeds()
		effects[plr] = nil
		if sleeping[plr] then wake(plr) end
		updateMoveScale(plr)
		-- WAKING UP IN YOUR BED: wherever you last lay down, if it is still
		-- there. A beat after the spawn, so the spawn's own placement is done.
		local bed = spawnBed[plr]
		if bed and bed.Parent then
			task.delay(0.3, function()
				local spot = bed.Parent and bedSpot(bed)
				if spot and plr.Parent and G.IsAlive(plr) then
					G.Move(plr, spot)
					toast(plr, "You wake up in your bed")
				end
			end)
		end
		push(plr)
	end)
	on("PlayerKilled", function(victim)
		if typeof(victim) ~= "Instance" or not victim:IsA("Player") then return end
		closeContainer(victim)
		Server.LastSpot[victim] = nil   -- dead: they come back at their bed or a spawn, not here
		local at = lastPos[victim]
		if at then dropBag(victim, groundAt(at, { dropsFolder, buildsFolder })) end
		push(victim)
	end)
	-- Soldiers and zeds, for npc_create. Off the start thread: the engine's
	-- NPC server may still be starting.
	task.spawn(function()
		defineSoldier()
		if type(G.DefineNPC) == "function" then defineZed() end
	end)

	-- A new map is somewhere else: what was built on the old one goes with it.
	on("MapChanged", function()
		buildsFolder:ClearAllChildren()
		dropsFolder:ClearAllChildren()
		for plr in pairs(opened) do closeContainer(plr) end
	end)
	-- Everyone's level on their card, from the start: the pack can be
	-- loaded with people already in the server.
	for _, plr in ipairs(Players:GetPlayers()) do publishLevel(plr) end
	Players.PlayerAdded:Connect(publishLevel)
	Players.PlayerRemoving:Connect(function(plr)
		-- Their save first (SAVES, below), while all of this is still here.
		if Server.WritePlayerSave then Server.WritePlayerSave(plr) end
		bags[plr], needs[plr], opened[plr], lastPos[plr], lastAction[plr] = nil, nil, nil, nil, nil
		Server.LastSpot[plr] = nil
		sleeping[plr], spawnBed[plr], skills[plr], effects[plr], drankAt[plr] = nil, nil, nil, nil, nil
		gearHooks.forget(plr)
	end)
	gearHooks.start()

	-- Hunger, thirst, and containers that someone walked away from.
	task.spawn(function()
		local tick = 0
		while true do
			GameClock.Wait(1)   -- a game second: slow motion, slow hunger
			tick += 1
			local needsOn = Config.Get("sv_entropy_needs") ~= false
			local hungerRate = 100 / math.max((tonumber(Config.Get("sv_entropy_hunger_minutes")) or 30) * 60, 1)
			local thirstRate = 100 / math.max((tonumber(Config.Get("sv_entropy_thirst_minutes")) or 20) * 60, 1)
			local fatigueRate = 100 / math.max((tonumber(Config.Get("sv_entropy_fatigue_minutes")) or 45) * 60, 1)
			local restRate = 100 / math.max(tonumber(Config.Get("sv_entropy_sleep_seconds")) or 30, 1)
			local bladderRate = 100 / math.max((tonumber(Config.Get("sv_entropy_bladder_minutes")) or 30) * 60, 1)

			for _, plr in ipairs(Players:GetPlayers()) do
				local body = bodyOf(plr)
				if body then
					lastPos[plr] = body.Position
					Server.LastSpot[plr] = body.CFrame

					local open = opened[plr]
					if open then
						local at = open.Parent and Shared.CenterOf(open)
						if not at or (at - body.Position).Magnitude > Shared.REACH + 4 then
							closeContainer(plr)
						end
					end

					if needsOn then
						local n = needsOf(plr)
						n.hunger = math.max(n.hunger - hungerRate, 0)
						n.thirst = math.max(n.thirst - thirstRate, 0)

						-- ENERGY: drains awake, comes back asleep.
						local s = sleeping[plr]
						if s then
							n.fatigue = math.min(n.fatigue + restRate * s.rate, 100)
							if n.fatigue >= 100 then
								wake(plr, "You wake up rested")
							elseif not s.bed.Parent then
								wake(plr, "Your bed is gone")
							end
						else
							n.fatigue = math.max(n.fatigue - fatigueRate, 0)
						end

						-- THE BLADDER: fills on its own, and with everything you drink.
						n.bladder = math.max(n.bladder - bladderRate, 0)
						if n.bladder <= 0 then accident(plr) end

						-- FOOD POISONING: hungry and thirsty faster, and now and then
						-- it all comes back up.
						if GameClock.Now() < effectsOf(plr).sickUntil then
							n.hunger = math.max(n.hunger - 0.3, 0)
							n.thirst = math.max(n.thirst - 0.5, 0)
							if tick % 10 == 0 then
								n.hunger = math.max(n.hunger - 6, 0)
								n.thirst = math.max(n.thirst - 8, 0)
								puddle(plr, Color3.fromRGB(130, 150, 60), 30)
								toast(plr, "You throw up", true)
							end
						end

						if (n.hunger <= 0 or n.thirst <= 0) and tick % 3 == 0 then
							G.Damage(plr, tonumber(Config.Get("sv_entropy_starve_damage")) or 2,
								{ cause = n.hunger <= 0 and "hunger" or "thirst" })
						end
						updateMoveScale(plr)
					end
					if tick % 2 == 0 then push(plr) end
				end
			end
		end
	end)

	-- THE BACKPACK COUNTS for anything the engine asks you to have or give
	-- up -- an interactable's UseRequires / UseConsumes: a keycard in the bag
	-- opens the door as well as one in hand. The hotbar is the engine's own.
	G.AddItemSource("Entropy backpack", {
		Count = function(who, class) return Shared.Count(bagOf(who), class) end,
		Take = function(who, class, n)
			local taken = Shared.Remove(bagOf(who), class, n)
			if taken > 0 then push(who) end
			return taken
		end,
	})

	-- BREATH. Your head under water -- the engine's Water (tagged parts and
	-- Terrain), at the head of the server's copy of your body -- or in a
	-- region with no air (World_Oxygen false: a vented room, outside the
	-- hull) spends it over sv_entropy_breath_seconds; with air again, it
	-- refills over sv_entropy_breath_refill. Empty and still without, you
	-- drown or suffocate: sv_entropy_drown_damage a second until you are
	-- out. Published as Shared.BREATH_ATTR for your HUD. A fresh life starts
	-- full.
	task.spawn(function()
		local STEP = 0.25
		local breath = {}      -- [Player] = 0..1
		local drownClock = {}  -- [Player] = seconds empty under water
		Players.PlayerRemoving:Connect(function(who) breath[who], drownClock[who] = nil, nil end)
		while true do
			GameClock.Wait(STEP)   -- STEP game seconds: held breath lasts longer in slow motion
			local seconds = tonumber(Config.Get("sv_entropy_breath_seconds")) or 15
			local refill = math.max(tonumber(Config.Get("sv_entropy_breath_refill")) or 3, 0.1)
			for _, who in ipairs(Players:GetPlayers()) do
				local b = breath[who] or 1
				local root = bodyOf(who)
				local under = false
				if seconds > 0 and root then
					local head = root.Parent and root.Parent:FindFirstChild("Head")
					local at = (head and head:IsA("BasePart")) and head.Position or (root.Position + Vector3.new(0, 1.5, 0))
					under = Water.Contains(at + Vector3.new(0, 0.2, 0)) or not Regions.OxygenAt(at)
				end
				if not root then
					b, drownClock[who] = 1, nil
				elseif under then
					b = math.max(b - STEP / seconds, 0)
					if b <= 0 then
						drownClock[who] = (drownClock[who] or 0) + STEP
						if drownClock[who] >= 1 then
							drownClock[who] -= 1
							G.Damage(who, tonumber(Config.Get("sv_entropy_drown_damage")) or 10,
								{ cause = Regions.OxygenAt(root.Position) and "drowning" or "suffocation" })
						end
					end
				else
					b = math.min(b + STEP / refill, 1)
					drownClock[who] = nil
				end
				if breath[who] ~= b then
					breath[who] = b
					who:SetAttribute(Shared.BREATH_ATTR, math.floor(b * 100 + 0.5) / 100)
				end
			end
		end
	end)

	startSaves()

	local FCVAR = Config.FCVAR
	Config.Command("entropy_give", {
		args = { "string", "number?" },
		flag = FCVAR.REPLICATED + FCVAR.CHEAT,
		help = "put items in your bag: entropy_give ScrapMetal 10",
		run = function(cmdCtx, what, count)
			local plr = cmdCtx and cmdCtx.player
			if not plr then return false, "run it from a player's console" end
			-- The nearest item name: `entropy_give scrap 10`.
			local class, why = ItemRegistry.Find(what)
			local info = class and Shared.Info(class)
			if not info then return false, why or ("no item called " .. tostring(what)) end
			give(plr, info.class, math.max(1, math.floor(count or 1)))
			return true
		end,
	})
	Config.Command("entropy_clearbuilds", {
		args = {},
		flag = FCVAR.REPLICATED + FCVAR.CHEAT,
		help = "remove everything players have built, and everything on the ground",
		run = function()
			buildsFolder:ClearAllChildren()
			dropsFolder:ClearAllChildren()
			return true
		end,
	})

	print("[Entropy Station] started")
end

return Server
