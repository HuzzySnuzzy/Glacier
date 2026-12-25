-- ModuleScript: Zombies/Quest -- a map's easter egg
--
-- STEPS, TAGGED ON THE MAP. Each part (or model) tagged ZombieEgg is one
-- thing to do. Its Step says which step it belongs to: every part of a step
-- has to be done before the next step starts, and a part does nothing
-- until its step has come. All of them done, every ZombieEggReward on the
-- map appears, for each player to take once.
--
--   Step      1, 2, 3 ... the order the steps come in (gaps are fine)
--   Action    what to do to it:
--               use     hold use on it (Label: the prompt; Hold: seconds)
--               shoot   shoot it until it breaks (Health, 1 when unset)
--               knife   melee it
--               souls   kill zombies near it: Souls of them (10) within
--                       Radius studs (12). It shows nothing itself: a
--                       marker, with the souls flying into it
--   Order     within a step, the order its parts must be done in. One out
--             of turn undoes the step's ordered parts: start again
--   Gives     (use) taking it, the player carries this ("Fuse"). One thing
--             at a time; lost on a new game
--   Needs     (use) only someone carrying this can do it, and it is used up
--   Power     only works once the power is on
--   Hidden    not there (unseen, nothing to hit) until its step comes
--   Hint      said to everyone (a grey line in chat) when it is done
--   Intro     said to everyone when its step starts (the clue to it)
--
--   ZombieEggReward   Points (to each player who takes it), Perks ("all":
--                     every perk), Weapon (a weapon's name), Label, Hint
--                     (said when the egg is done). Hidden until then.
--
-- The game mode passes what this needs from it (env, below) and calls the
-- On* functions from its own handlers; a new game Resets it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Quest = {}
Quest.__index = Quest

local TAG = "ZombieEgg"
local REWARD_TAG = "ZombieEggReward"
local ITEM_ATTR = "ZombieEggItem"

-- Engine sound keys (SoundKeys): swap any for your own.
local SOUND = {
	part = "zombies_egg",    -- a part done (shot away, knifed, used): the pack's Sounds
	step = "power_up",       -- a whole step done
	wrong = "door_locked",   -- out of order, or a Need not carried
	item = "door_unlock",    -- something picked up or put in
	reward = "power_up",     -- the egg done
}

local function str(inst, name)
	local v = inst:GetAttribute(name)
	if v == nil then return nil end
	v = tostring(v)
	return v ~= "" and v or nil
end

-- Every part of a thing: itself if it is one, and every part inside it.
local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then table.insert(out, inst) end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

-- How each part looks now, to put back after hiding or lighting it.
local function snapshot(inst)
	local out = {}
	for _, p in ipairs(partsOf(inst)) do
		out[p] = { Transparency = p.Transparency, CanCollide = p.CanCollide, CanQuery = p.CanQuery,
			Material = p.Material }
	end
	return out
end

local function setHidden(rec, hidden)
	rec.hiddenNow = hidden
	for p, look in pairs(rec.look) do
		if p.Parent then
			if hidden then
				p.Transparency, p.CanCollide, p.CanQuery = 1, false, false
			else
				p.Transparency, p.CanCollide, p.CanQuery = look.Transparency, look.CanCollide, look.CanQuery
			end
		end
	end
end

local function setLit(rec, lit)
	for p, look in pairs(rec.look) do
		if p.Parent then p.Material = lit and Enum.Material.Neon or look.Material end
	end
end

-- "Tune the radio" -> "Tune", "the radio": the prompt's verb and label.
local function prompt(text)
	local verb, rest = string.match(text, "^(%S+)%s+(.+)$")
	return verb or text, rest or ""
end

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	local parts = partsOf(inst)
	return parts[1] and parts[1].Position or Vector3.zero
end

-- env (from the game mode):
--   G, tagged(map, tag), useable(inst, verb, label, on, hold),
--   sound(key, at), event(plr, ...), eventAll(...), note(text),
--   deny(plr, text, at), power() -> bool, reward(plr, rewardRecord)
function Quest.new(map, env)
	local q = setmetatable({
		env = env, map = map,
		steps = {},     -- [step number] = { records }
		order = {},     -- step numbers, in order
		byInst = {},    -- [instance] = record
		rewards = {},   -- reward records
		at = 0,         -- index into order of the step under way
		done = false,
		items = {},     -- [player] = what they carry
		taken = {},     -- [player] = true once they took the reward
	}, Quest)

	for _, inst in ipairs(env.tagged(map, TAG)) do
		local action = string.lower(str(inst, "Action") or "use")
		local rec = {
			inst = inst,
			step = tonumber(inst:GetAttribute("Step")) or 1,
			action = action,
			order = tonumber(inst:GetAttribute("Order")),
			gives = str(inst, "Gives"),
			needs = str(inst, "Needs"),
			souls = math.max(math.floor(tonumber(inst:GetAttribute("Souls")) or 10), 1),
			radius = math.max(tonumber(inst:GetAttribute("Radius")) or 12, 1),
			power = inst:GetAttribute("Power") == true,
			hidden = inst:GetAttribute("Hidden") == true,
			hint = str(inst, "Hint"),
			intro = str(inst, "Intro"),
			label = str(inst, "Label"),
			hold = tonumber(inst:GetAttribute("Hold")),
			count = 0,
			done = false,
			look = snapshot(inst),
		}
		if action == "use" then
			local verb, what = prompt(rec.label or ("Use " .. inst.Name))
			env.useable(inst, verb, what, false, rec.hold or 0.25)
		elseif action == "shoot" then
			if not CollectionService:HasTag(inst, "Destructible") then
				local hp = math.max(tonumber(inst:GetAttribute("Health")) or 1, 1)
				inst:SetAttribute("MaxHealth", hp)
				inst:SetAttribute("Health", hp)
				CollectionService:AddTag(inst, "Destructible")
			end
		elseif action == "souls" then
			-- A marker: where the souls go, and nothing to see or hit.
			for p in pairs(rec.look) do
				p.Transparency, p.CanCollide, p.CanQuery, p.CanTouch = 1, false, false, false
			end
			rec.look = snapshot(inst)
		end
		q.steps[rec.step] = q.steps[rec.step] or {}
		table.insert(q.steps[rec.step], rec)
		q.byInst[inst] = rec
	end
	for step in pairs(q.steps) do table.insert(q.order, step) end
	table.sort(q.order)

	for _, inst in ipairs(env.tagged(map, REWARD_TAG)) do
		local rec = {
			inst = inst, reward = true,
			points = math.max(math.floor(tonumber(inst:GetAttribute("Points")) or 0), 0),
			perks = str(inst, "Perks"),
			weapon = str(inst, "Weapon"),
			label = str(inst, "Label") or "Take the reward",
			hint = str(inst, "Hint"),
			look = snapshot(inst),
		}
		local verb, what = prompt(rec.label)
		env.useable(inst, verb, what, false, 0.5)
		table.insert(q.rewards, rec)
		q.byInst[inst] = rec
	end

	q:Reset()
	return q
end

-- Whether a map has an egg at all.
function Quest:Any()
	return #self.order > 0 or #self.rewards > 0
end

function Quest:stepNumber()
	return self.order[self.at]
end

-- The record for something hit: the thing tagged, or the part of one.
function Quest:recordOf(inst)
	local at = inst
	while at and at ~= self.map and at ~= workspace do
		local rec = self.byInst[at]
		if rec then return rec end
		at = at.Parent
	end
	return nil
end

function Quest:active(rec)
	if self.done or rec.reward or rec.done then return false end
	if rec.step ~= self:stepNumber() then return false end
	if rec.power and not self.env.power() then return false end
	return true
end

-- Prompts on or off, as each part's step and the power have it.
function Quest:Refresh()
	for _, list in pairs(self.steps) do
		for _, rec in ipairs(list) do
			if rec.action == "use" then
				rec.inst:SetAttribute("UseEnabled", self:active(rec) and not rec.hiddenNow)
			end
		end
	end
	for _, rec in ipairs(self.rewards) do
		rec.inst:SetAttribute("UseEnabled", self.done)
	end
end

-- Hidden parts come out when their step starts, and its Intro is said
-- (not on a new game: the first step's clue is finding it).
function Quest:enterStep(quiet)
	local step = self:stepNumber()
	local intro = nil
	for _, rec in ipairs(self.steps[step] or {}) do
		if rec.hiddenNow then setHidden(rec, false) end
		intro = intro or rec.intro
	end
	self:Refresh()
	if intro and not quiet then
		self.env.note(intro)
		self.env.eventAll("egg", "part", intro)
	end
end

-- A new game: every step undone, everything back as the map has it.
function Quest:Reset()
	-- No steps: a reward is there from the start.
	self.done = #self.order == 0
	self.at = 1
	for _, list in pairs(self.steps) do
		for _, rec in ipairs(list) do
			rec.done, rec.count = false, 0
			if rec.action == "shoot" then pcall(self.env.G.RepairProp, rec.inst) end
			if rec.action == "knife" then setLit(rec, false) end
			setHidden(rec, rec.hidden)
		end
	end
	for _, rec in ipairs(self.rewards) do setHidden(rec, not self.done) end
	for plr in pairs(self.items) do
		if plr.Parent then plr:SetAttribute(ITEM_ATTR, nil) end
	end
	table.clear(self.items)
	table.clear(self.taken)
	if #self.order > 0 then
		self:enterStep(true)
	else
		self:Refresh()
	end
end

-- The mode stopping: nothing carried, everything as the map has it.
function Quest:Clear()
	self:Reset()
	for _, list in pairs(self.steps) do
		for _, rec in ipairs(list) do setHidden(rec, false) end
	end
	for _, rec in ipairs(self.rewards) do setHidden(rec, false) end
end

local function progress()
	return Config.Get("sv_zombies_egg_progress") ~= false
end

function Quest:finish()
	self.done = true
	local hint = nil
	for _, rec in ipairs(self.rewards) do
		setHidden(rec, false)
		hint = hint or rec.hint
		self.env.sound(SOUND.reward, centreOf(rec.inst))
	end
	self:Refresh()
	self.env.eventAll("egg", "done", hint)
	if hint then self.env.note(hint) end
	if self.env.finished then self.env.finished() end
end

-- Where what they are carrying goes: the part of this step that needs it,
-- within `reach` studs of `at`; nil with none.
function Quest:PlaceFor(plr, at, reach)
	local item = self.items[plr]
	for _, rec in ipairs(item and self.steps[self:stepNumber()] or {}) do
		if rec.needs == item and self:active(rec) and (centreOf(rec.inst) - at).Magnitude <= reach then return rec end
	end
	return nil
end

function Quest:advance()
	local finished = self.at
	self.at += 1
	local total = #self.order
	local any = self.steps[self.order[finished]]
	local where = any and any[1] and centreOf(any[1].inst) or nil
	if where then self.env.sound(SOUND.step, where) end
	if self.at > total then
		self:finish()
		return
	end
	self.env.eventAll("egg", "step", progress() and finished or nil, progress() and total or nil)
	-- Somebody noticed something (the mode's Voice); they've no idea what.
	if self.env.voice then task.delay(1, function() self.env.voice(nil, "egg") end) end
	self:enterStep()
end

function Quest:complete(rec)
	rec.done = true
	self.env.sound(SOUND.part, centreOf(rec.inst))
	if rec.action == "knife" then setLit(rec, true) end
	if rec.hint then self.env.note(rec.hint) end
	self.env.eventAll("egg", "part", rec.hint)
	self:Refresh()
	for _, other in ipairs(self.steps[rec.step] or {}) do
		if not other.done then return end
	end
	self:advance()
end

-- Out of turn: the step's ordered parts undone, to be done again.
function Quest:wrong(rec)
	for _, other in ipairs(self.steps[rec.step] or {}) do
		if other.order and other.done then
			other.done, other.count = false, 0
			if other.action == "knife" then setLit(other, false) end
			if other.action == "shoot" then pcall(self.env.G.RepairProp, other.inst) end
		end
	end
	if rec.action == "shoot" then
		task.delay(1.5, function() pcall(self.env.G.RepairProp, rec.inst) end)
	end
	self.env.sound(SOUND.wrong, centreOf(rec.inst))
	self.env.eventAll("egg", "wrong")
	self:Refresh()
end

-- Whether it is this part's turn in its step's order.
function Quest:turnOf(rec)
	if not rec.order then return true end
	local lowest = math.huge
	for _, other in ipairs(self.steps[rec.step] or {}) do
		if other.order and not other.done and other.order < lowest then lowest = other.order end
	end
	return rec.order <= lowest
end

-- Done to it, by `plr` (nil from the console). False: not the time.
function Quest:try(rec, plr)
	if not self:active(rec) then return false end
	if not self:turnOf(rec) then
		self:wrong(rec)
		return true
	end
	self:complete(rec)
	return true
end

--=====================================================================
-- FROM THE GAME MODE'S HANDLERS
--=====================================================================

-- +use. True when it was the egg's, so the mode looks no further.
function Quest:OnUsed(plr, inst)
	local rec = self:recordOf(inst)
	if not rec then return false end
	local env = self.env
	if rec.reward then
		if not self.done then return true end
		if self.taken[plr] then
			env.deny(plr, "You already took it", centreOf(rec.inst))
			return true
		end
		self.taken[plr] = true
		env.reward(plr, rec)
		return true
	end
	if rec.action ~= "use" or not self:active(rec) then return true end
	if rec.needs and self.items[plr] ~= rec.needs then
		env.deny(plr, ("It needs a %s"):format(string.lower(rec.needs)), centreOf(rec.inst))
		return true
	end
	if rec.gives and self.items[plr] then
		env.deny(plr, ("You are already carrying a %s"):format(string.lower(self.items[plr])), centreOf(rec.inst))
		return true
	end
	if not self:turnOf(rec) then
		self:wrong(rec)
		return true
	end
	if rec.needs then
		self.items[plr] = nil
		plr:SetAttribute(ITEM_ATTR, nil)
		env.sound(SOUND.item, centreOf(rec.inst))
	end
	if rec.gives then
		self.items[plr] = rec.gives
		plr:SetAttribute(ITEM_ATTR, rec.gives)
		env.sound(SOUND.item, centreOf(rec.inst))
		setHidden(rec, true)
	end
	self:complete(rec)
	return true
end

-- How far `point` is from a thing's surface (0 inside it).
local function distanceTo(inst, point)
	local best = math.huge
	for _, p in ipairs(partsOf(inst)) do
		local lp = p.CFrame:PointToObjectSpace(point)
		local h = p.Size / 2
		local c = Vector3.new(math.clamp(lp.X, -h.X, h.X), math.clamp(lp.Y, -h.Y, h.Y), math.clamp(lp.Z, -h.Z, h.Z))
		best = math.min(best, (lp - c).Magnitude)
	end
	return best
end

local KNIFE_REACH = 2.5   -- studs from where the knife landed to a knife part

-- The knife landed on `inst` at `at`. On the part itself, or close by: a
-- knife's ray passes through parts that do not collide, and a thin panel on
-- a wall is easy to miss by a hair.
function Quest:OnKnifed(plr, inst, at)
	local rec = typeof(inst) == "Instance" and self:recordOf(inst) or nil
	if not (rec and rec.action == "knife") and typeof(at) == "Vector3" then
		rec = nil
		local best = KNIFE_REACH
		for _, r in ipairs(self.steps[self:stepNumber()] or {}) do
			if r.action == "knife" and not r.done then
				local d = distanceTo(r.inst, at)
				if d <= best then rec, best = r, d end
			end
		end
	end
	if rec and rec.action == "knife" then self:try(rec, plr) end
end

-- A Destructible broke. One shot out of its step's time comes back whole.
function Quest:OnBroken(inst)
	local rec = self:recordOf(inst)
	if not (rec and rec.action == "shoot") then return end
	if rec.done then return end
	if not self:try(rec) then
		task.delay(1.5, function() pcall(self.env.G.RepairProp, rec.inst) end)
	end
end

-- A zombie died at `pos`: a soul for each souls part near it.
function Quest:OnZombieKilled(pos)
	if typeof(pos) ~= "Vector3" or self.done then return end
	for _, rec in ipairs(self.steps[self:stepNumber()] or {}) do
		if rec.action == "souls" and self:active(rec) then
			local centre = centreOf(rec.inst)
			if (pos - centre).Magnitude <= rec.radius then
				rec.count += 1
				self.env.eventAll("egg", "soul", pos, centre)
				if rec.count >= rec.souls then self:try(rec) end
			end
		end
	end
end

-- A player leaving: what they carried goes back where it came from, and the
-- egg back to that step -- or it could never be finished.
function Quest:OnLeft(plr)
	local item = self.items[plr]
	self.items[plr] = nil
	self.taken[plr] = nil
	if not item or self.done then return end
	for i, step in ipairs(self.order) do
		for _, rec in ipairs(self.steps[step]) do
			if rec.gives == item and rec.done then
				rec.done = false
				setHidden(rec, false)
				if i < self.at then self.at = i end
				self.env.note(("The %s is back where it was found."):format(string.lower(item)))
				self:Refresh()
				return
			end
		end
	end
end

-- The console (zombies_egg): this step done, as if by hand.
function Quest:Skip()
	if self.done then return false, "the easter egg is already done" end
	local step = self:stepNumber()
	if not step then return false, "this map has no easter egg" end
	for _, rec in ipairs(self.steps[step] or {}) do
		if not rec.done then
			rec.done = true
			if rec.action == "knife" then setLit(rec, true) end
			if rec.gives then setHidden(rec, true) end
		end
	end
	self:advance()
	return true
end

-- Where it is: "step 3 of 6", "done", or nil with no egg.
function Quest:Status()
	if not self:Any() then return nil end
	if self.done then return "done" end
	return ("step %d of %d"):format(self.at, #self.order)
end

return Quest
