-- ModuleScript: Zombies/Gear -- d-pad right and left
--
--   RIGHT  the gun in your hands, if it is a special one with another way of
--          firing (Loot's specials: `alt` in its `set`), changes over to it,
--          or back. Any other gun: a TRIP MINE at your feet.
--   LEFT   what the easter egg has you carrying goes where it goes, if you
--          are beside it (Quest); else you are told what it is.
--
-- TRIP MINES are bought once off a wall (a ZombieWallBuy whose Weapon is
-- TripMines) and are yours until you are out: MINES.carry of them, filled up
-- again every round. One stands where it is put, its red line out in front;
-- the first zombie through it, or right by it, sets it off. No blast of
-- theirs hurts a player. Yours past MINES.out, the oldest is taken up.
--
-- THE OTHER WAY OF FIRING is a weapon of its own, made from the gun the
-- first time (Glacier.DeriveWeapon): `alt = { name, scale, set }`, over the
-- numbers it has -- upgraded, or with your camo on. What is in the magazine
-- stays in it.
--
-- The HUD reads the player's ZombieMines: how many are left, nil with none
-- bought.

local Gear = {}
Gear.__index = Gear

Gear.WEAPON = "TripMines"       -- what a wall buy's Weapon calls them
Gear.NAME = "Trip Mines"
local MINES = {
	carry = 2, out = 6,
	arm = 1,                    -- seconds before it is live
	reach = 9, wide = 2.6,      -- studs: its line, and how near it counts
	radius = 17,                -- the blast's
	damage = 1500, perRound = 100,
}
Gear.MINES = MINES
local ITEM_REACH = 10           -- studs: near enough to put a quest item in
local ALT = "_Alt"              -- the other way's class: the gun's, and this

function Gear.IsMines(name)
	return type(name) == "string" and string.lower((string.gsub(name, "[%s_]", ""))) == "tripmines"
end

function Gear.new(env)
	return setmetatable({ env = env, mines = {}, down = {}, busy = {} }, Gear)
end

--=====================================================================
-- TRIP MINES
--=====================================================================

function Gear:publish(plr)
	if plr.Parent then plr:SetAttribute("ZombieMines", self.mines[plr]) end
end

-- Off a wall buy: true when that is what it sells.
function Gear:OnWallBuy(plr, wb, at)
	if not Gear.IsMines(wb.weapon) then return false end
	local env = self.env
	local have = self.mines[plr]
	if have and have >= MINES.carry then
		env.deny(plr, "You have all you can carry", at)
		return true
	end
	if not env.spend(plr, have and wb.ammoCost or wb.cost, at) then return true end
	self.mines[plr] = MINES.carry
	self:publish(plr)
	env.sound("zombies_purchase", at)
	env.event(plr, "bought", Gear.NAME)
	if not have then env.event(plr, "note", "Trip Mines: two a round") end
	return true
end

local function part(parent, name, size, cf, colour, material, clear)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, cf, colour, material
	p.Transparency = clear or 0
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end

-- One, standing on the floor at `cf` (its front, the way it looks).
function Gear.Build(cf)
	local model = Instance.new("Model")
	model.Name = "TripMine"
	local dark, green = Color3.fromRGB(34, 36, 38), Color3.fromRGB(74, 84, 58)
	local body = part(model, "Body", Vector3.new(1.1, 0.62, 0.26), cf * CFrame.new(0, 0.62, 0), green, Enum.Material.Metal)
	for _, x in ipairs({ -0.4, 0.4 }) do
		part(model, "Leg", Vector3.new(0.07, 0.34, 0.07), cf * CFrame.new(x, 0.16, 0), dark, Enum.Material.Metal)
	end
	part(model, "Head", Vector3.new(0.26, 0.2, 0.2), cf * CFrame.new(0, 1.02, 0), dark, Enum.Material.Metal)
	local eye = part(model, "Eye", Vector3.new(0.12, 0.1, 0.06), cf * CFrame.new(0, 1.02, -0.12), Color3.fromRGB(90, 20, 16), Enum.Material.SmoothPlastic)
	local line = part(model, "Line", Vector3.new(0.035, 0.035, MINES.reach), cf * CFrame.new(0, 1.02, -MINES.reach / 2 - 0.12), Color3.fromRGB(255, 40, 30), Enum.Material.Neon, 1)
	model.PrimaryPart = body
	return model, eye, line
end

function Gear:take(i)
	local mine = table.remove(self.down, i)
	if mine then mine.model:Destroy() end
end

function Gear:Plant(plr)
	local env = self.env
	local n = self.mines[plr]
	if not n then
		env.deny(plr, "No special equipment: Trip Mines are on a wall somewhere")
		return false
	end
	if n < 1 then
		env.deny(plr, "No mines left: more next round")
		return false
	end
	local at, look = env.positionOf(plr), env.facing(plr)
	local floor = at and look and env.floor(at + look * 2.4)
	-- (Off a ledge, or in the wall: at their own feet.)
	if not floor or math.abs(floor.Y - at.Y) > 5 then floor = at and env.floor(at) end
	if not floor then
		env.deny(plr, "Not here")
		return false
	end
	local model, eye, line = Gear.Build(CFrame.lookAt(floor, floor + look))
	model.Parent = env.folder()
	self.mines[plr] = n - 1
	self:publish(plr)
	table.insert(self.down, { plr = plr, model = model, eye = eye, line = line, at = floor, look = look, live = env.now() + MINES.arm })
	env.sound("door_unlock", floor)
	local theirs, oldest = 0, nil
	for i, mine in ipairs(self.down) do
		if mine.plr == plr then
			theirs = theirs + 1
			oldest = oldest or i
		end
	end
	if theirs > MINES.out then self:take(oldest) end
	return true
end

-- Whether someone at `pos` (their middle) is through its line, or at it.
function Gear.Trips(mine, pos)
	local to = pos - mine.at
	if math.abs(to.Y) > 6 then return false end
	local x, z = to.X, to.Z
	local along = math.min(math.max(x * mine.look.X + z * mine.look.Z, 0), MINES.reach)
	x, z = x - mine.look.X * along, z - mine.look.Z * along
	return x * x + z * z <= MINES.wide * MINES.wide
end

function Gear:blow(i)
	local env, mine = self.env, self.down[i]
	self:take(i)
	pcall(env.G.Explode, mine.at + Vector3.new(0, 1, 0), {
		grade = "medium", radius = MINES.radius, damage = MINES.damage + MINES.perRound * math.max(env.round(), 1),
		selfDamage = 0, teamDamage = 0, attacker = mine.plr.Parent and mine.plr or nil, cause = "mine", normal = Vector3.new(0, 1, 0),
	})
end

-- Several times a second: live ones, and who is through them.
function Gear:Step()
	if #self.down == 0 then return end
	local env = self.env
	local now, places = env.now(), {}
	for _, model in ipairs(env.zombies()) do
		local pos = (tonumber(model:GetAttribute("Health")) or 0) > 0 and env.zombieAt(model)
		if pos then table.insert(places, pos) end
	end
	for i = #self.down, 1, -1 do
		local mine = self.down[i]
		if now >= mine.live then
			if not mine.lit then
				mine.lit = true
				mine.eye.Color, mine.eye.Material = Color3.fromRGB(255, 60, 40), Enum.Material.Neon
				mine.line.Transparency = 0.45
			end
			for _, pos in ipairs(places) do
				if Gear.Trips(mine, pos) then
					self:blow(i)
					break
				end
			end
		end
	end
end

-- A round starts: filled up, for those who have them.
function Gear:NewRound()
	for plr in pairs(self.mines) do
		self.mines[plr] = MINES.carry
		self:publish(plr)
	end
end

--=====================================================================
-- THE OTHER WAY OF FIRING
--=====================================================================

-- The gun in their hands: slot, item, its numbers. Nil: none.
function Gear:held(plr)
	local env = self.env
	local okA, slot = pcall(env.G.ActiveSlot, plr)
	local okI, item = pcall(env.G.GetSlot, plr, okA and slot or 0)
	if not (okA and okI and type(item) == "table" and item.class and env.isGun(item.class)) then return nil end
	return slot, item, env.ItemRegistry.Stats(item.class) or {}
end

-- The class of its other way: made the first time. (Back, from that one.)
function Gear:other(class, stats)
	if type(stats.altOf) == "string" then return stats.altOf end
	local alt = stats.alt
	if type(alt) ~= "table" then return nil end
	local to = class .. ALT
	local made = self.env.ItemRegistry.Class(to)
	if made then return made end
	local set = {}
	for k, v in pairs(type(alt.set) == "table" and alt.set or {}) do set[k] = v end
	set.altOf = class
	local ok, got, why = pcall(self.env.G.DeriveWeapon, class, to, {
		scale = type(alt.scale) == "table" and alt.scale or nil, set = set,
		name = type(alt.name) == "string" and alt.name or nil,
	})
	if ok and got then return got end
	warn(("[Zombies] %s has no other way of firing after all: %s"):format(class, tostring(ok and why or got)))
	return nil
end

-- Over to it, or back. False when it has none.
function Gear:Switch(plr, backOnly)
	local G = self.env.G
	local slot, item, stats = self:held(plr)
	if not slot or (backOnly and type(stats.altOf) ~= "string") then return false end
	local to = self:other(item.class, stats)
	if not to then return false end
	local ammo, reserve = item.ammo, item.reserve
	pcall(G.ClearSlot, plr, slot)
	local ok, gave = pcall(G.GiveWeapon, plr, to, nil, slot)
	if not (ok and gave) then
		pcall(G.GiveWeapon, plr, item.class, nil, slot)
	end
	local okN, now = pcall(G.GetSlot, plr, slot)
	if okN and type(now) == "table" then now.ammo, now.reserve = ammo, reserve end
	pcall(G.SetActiveSlot, plr, slot)
	pcall(G.PushInventory, plr)
	return ok and gave == true
end

-- As it is without it: before it goes in the Upgrader.
function Gear:Plain(plr) return self:Switch(plr, true) end

--=====================================================================
-- THE D-PAD
--=====================================================================

-- RIGHT.
function Gear:Use(plr)
	local env = self.env
	if not (env.playing() and env.standing(plr)) then return false end
	local now = env.now()
	if (self.busy[plr] or 0) > now then return false end
	self.busy[plr] = now + 0.45
	local slot, _, stats = self:held(plr)
	if slot and (type(stats.altOf) == "string" or type(stats.alt) == "table") then return self:Switch(plr) end
	return self:Plant(plr)
end

-- LEFT.
function Gear:Item(plr)
	local env = self.env
	if not (env.playing() and env.standing(plr)) then return false end
	local quest, at = env.quest(), env.positionOf(plr)
	local item = quest and quest.items[plr]
	if not item then
		env.deny(plr, "You are not carrying anything")
		return false
	end
	local rec = at and quest:PlaceFor(plr, at, ITEM_REACH)
	if rec then return quest:OnUsed(plr, rec.inst) end
	env.event(plr, "note", ("%s: use it where it goes"):format(item))
	return false
end

-- They are out, or gone: what they had with them. (Those set down stay.)
function Gear:Out(plr)
	self.mines[plr], self.busy[plr] = nil, nil
	self:publish(plr)
end

function Gear:Reset()
	for i = #self.down, 1, -1 do self:take(i) end
	for plr in pairs(self.mines) do self:Out(plr) end
end

return Gear
