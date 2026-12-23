-- Script: MoverServer
-- Parent: Glacier1
--
-- MOVERS (ReplicatedStorage.GlacierModules.Movers: lifts, platforms, doors, carousels) and
-- what a world KEEPS of its props.
--
-- Movers: each gets its home (MoverHome, where it was placed) when it
-- arrives, and is placed on its path every frame here, as on every client.
-- A "toggle" mover is used to send it to its other end -- a door, a lift on
-- a button -- and gets the Usable tag for that unless MoverUse is false; its
-- prompt says MoverVerbs ("Open,Close": the verb to send it out, then back).
-- A CALL BUTTON is any Usable that names a mover -- an ObjectValue child
-- named "Mover" pointing at it, or a CallMover attribute with its name (the
-- nearest mover of that name: beside the button first, then further out) --
-- and using it sends that mover to MoverGoTo (0 home, 1 the far end), or to
-- its other end when MoverGoTo is not set.
--
-- SAVED STATE (SaveState = true on the thing; the world's save, SaveServer):
--   a toggle mover        the end it was left at -- a door left open stays open
--   anything Usable       the attributes named in SaveAttributes ("On,Locked"),
--                         then its Behavior's server.OnRestore(ctx) runs, to
--                         make it look the part
-- Kept by SaveId when it has one, else by where it is in the world
-- (Workspace.Map.Wing.Door3) -- so give two things of the same name and place
-- a SaveId each, or rename one. Duplicates are warned about.
--
-- LOCKED ON ONE SIDE (MoverLocked, MoverUnlockSide: see Movers): a press
-- from the unlock side unlocks it (it opens from both sides after that); a
-- press from the other is refused before it is accepted (a UseGuard), with
-- MoverLockedText. A call button cannot open a locked mover unless it has
-- MoverUnlock = true -- a security console: it unlocks it, and sends it on if
-- it has a MoverGoTo. With SaveState, being unlocked is kept too.
--
-- SOUNDS, on a toggle mover (a door; a lift on call):
--   Open    it starts toward its far end       Shut    it got back home
--   Close   it starts back home                Locked  a use was refused
--   Unlock / Lock   its lock changed           Stop    it arrived anywhere
-- Each plays the SoundKeys key door_<what> (placeholders until swapped
-- there), or the key named by MoverSound<What> on the mover -- "none" for
-- silence. Stop has no default. MoverSounds = false: none of them. A call
-- button or card reader that is refused plays its own MoverSoundLocked, or
-- door_locked.
--
-- Glacier.MoverSet(x, at), Glacier.MoverToggle(x), Glacier.MoverAt(x),
-- Glacier.MoverLock(x, locked).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Movers    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Movers"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local PropBehavior = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PropBehavior"))
local Registry  = require(script.Parent:WaitForChild("Registry"))

local USE_TAG = "GlacierUse"
local SECTION = "props"   -- the world save's section for saved props

local function inWorld(inst) return inst:IsDescendantOf(workspace) end

local function verbsOf(mover)
	local text = mover:GetAttribute("MoverVerbs")
	if type(text) ~= "string" or text == "" then text = "Open,Close" end
	local out, back = string.match(text, "^%s*([^,]-)%s*,%s*(.-)%s*$")
	return out or text, back or text
end

-- The prompt says what using it would do now.
local function updateVerb(mover)
	if (mover:GetAttribute("MoverMode") or "loop") ~= "toggle" then return end
	if mover:GetAttribute("MoverUse") == false then return end
	local out, back = verbsOf(mover)
	local at = tonumber(mover:GetAttribute("MoverAt")) or 0
	-- Locked: each client shows Unlock or Locked by which side it is on;
	-- this is only what a client that cannot tell would show.
	if mover:GetAttribute("MoverLocked") == true then
		mover:SetAttribute("UseVerb", "Locked")
		return
	end
	mover:SetAttribute("UseVerb", at >= 0.5 and back or out)
end

--=====================================================================
-- SOUNDS
--=====================================================================

local DEFAULT_SOUND = {
	Open = "door_open", Close = "door_close", Shut = "door_shut",
	Locked = "door_locked", Unlock = "door_unlock", Lock = "door_lock",
}

local function centreOf(inst)
	if inst:IsA("Model") then return (inst:GetBoundingBox()).Position end
	if inst:IsA("BasePart") then return inst.Position end
	return nil
end

-- `what`: Open, Close, Shut, Locked, Unlock, Lock or Stop.
local function sound(inst, what)
	if inst:GetAttribute("MoverSounds") == false then return end
	local key = inst:GetAttribute("MoverSound" .. what)
	if key == nil then key = DEFAULT_SOUND[what] end
	if type(key) ~= "string" or key == "" or key == "none" then return end
	if not SoundKeys.Defs[key] then
		warn(("[Movers] %s: MoverSound%s %q is not a SoundKeys key"):format(inst:GetFullName(), what, key))
		return
	end
	local at = centreOf(inst)
	if at then Glacier.SoundKeyAt(key, at) end
end

-- Once it gets where it is going, if it is still going there then: Shut on
-- getting home, Stop on getting anywhere. On the shared clock, so it keeps
-- time with host_timescale.
local function soundOnArrival(mover, since, dur, to)
	task.spawn(function()
		while Movers.TimeOf(mover, GameClock.Shared()) < since + dur do
			task.wait(0.05)
			if mover:GetAttribute("MoverSince") ~= since or not mover.Parent then return end
		end
		if to <= 0 then sound(mover, "Shut") end
		sound(mover, "Stop")
	end)
end

--=====================================================================
-- MOVING
--=====================================================================

local API = {}
local placed = setmetatable({}, { __mode = "k" })   -- [toggle mover] = how the map had it: { at, locked }

-- Where along its path a mover is now (0 home .. 1 the far end).
function API.At(mover)
	return Movers.Alpha(mover, GameClock.Shared())
end

-- Send a toggle mover to `at` (0 or 1, or anything between), from wherever
-- it is now. `instant`: be there already (a restored save).
function API.Set(mover, at, instant)
	if typeof(mover) ~= "Instance" then return false, "not a mover" end
	mover = Movers.Of(mover) or mover
	if (mover:GetAttribute("MoverMode") or "loop") ~= "toggle" then
		return false, "only a toggle mover is sent somewhere"
	end
	at = math.clamp(tonumber(at) or 0, 0, 1)
	-- On its own clock, which stands still while it is held (no power).
	local now = Movers.TimeOf(mover, GameClock.Shared())
	local here = instant and at or Movers.Alpha(mover, GameClock.Shared())
	local heading = tonumber(mover:GetAttribute("MoverAt")) or 0
	mover:SetAttribute("MoverFrom", here)
	mover:SetAttribute("MoverAt", at)
	mover:SetAttribute("MoverSince", instant and -1e9 or now)
	updateVerb(mover)
	-- Set off: heard only when it is somewhere new it is heading (sent again
	-- the way it was already going, it carries on quietly).
	if not instant and math.abs(at - here) > 1e-3 then
		if math.abs(at - heading) > 1e-3 then sound(mover, at > here and "Open" or "Close") end
		local time = math.max(tonumber(mover:GetAttribute("MoverTime")) or 3, 0.01)
		soundOnArrival(mover, now, time * math.max(math.abs(at - here), 0.05), at)
	end
	return true
end

-- Locked (true) or unlocked (false). `quiet`: no sound (a restored save).
function API.Lock(mover, locked, quiet)
	if typeof(mover) ~= "Instance" then return false, "not a mover" end
	mover = Movers.Of(mover) or mover
	local was = mover:GetAttribute("MoverLocked") == true
	mover:SetAttribute("MoverLocked", locked == true)
	updateVerb(mover)
	if not quiet and was ~= (locked == true) then sound(mover, locked and "Lock" or "Unlock") end
	return true
end

-- Stopped where it is (true), or carrying on (false): its own clock stands
-- still while it is held (Movers.TimeOf). PowerServer holds a mover that
-- needs power while its grid is off.
function API.Hold(mover, held)
	if typeof(mover) ~= "Instance" then return false, "not a mover" end
	mover = Movers.Of(mover) or mover
	local now = GameClock.Shared()
	local at = tonumber(mover:GetAttribute("MoverHeldAt"))
	if held and not at then
		mover:SetAttribute("MoverHeldAt", now)
	elseif not held and at then
		local lost = (tonumber(mover:GetAttribute("MoverHeldFor")) or 0) + (now - at)
		mover:SetAttribute("MoverHeldFor", lost)
		mover:SetAttribute("MoverHeldAt", nil)
	end
	return true
end

-- To its other end (the end it is not heading for).
function API.Toggle(mover)
	if typeof(mover) ~= "Instance" then return false, "not a mover" end
	mover = Movers.Of(mover) or mover
	local at = tonumber(mover:GetAttribute("MoverAt")) or 0
	return API.Set(mover, at >= 0.5 and 0 or 1)
end

-- Every toggle mover -- the doors, the lifts on a button -- at the end the map
-- had it at, and locked if it was, without a sound.
function API.Home()
	for mover, was in pairs(placed) do
		if mover.Parent and inWorld(mover) then
			API.Lock(mover, was.locked, true)
			API.Set(mover, was.at, true)
		end
	end
end

Registry.Movers = API

local function setUpMover(mover)
	if not inWorld(mover) then return end
	if typeof(mover:GetAttribute("MoverHome")) ~= "CFrame" then
		local home = Movers.PivotOf(mover)
		if not home then
			warn(("[Movers] %s is a %s: a mover is a Part or a Model"):format(mover:GetFullName(), mover.ClassName))
			return
		end
		mover:SetAttribute("MoverHome", home)
	end
	-- Across its doorway, worked out once at home (Movers.FacingOf).
	if mover:GetAttribute("MoverAxis") == nil then
		local size = mover:IsA("BasePart") and mover.Size or select(2, mover:GetBoundingBox())
		mover:SetAttribute("MoverAxis", size.X < size.Z and "X" or "Z")
	end
	-- A mover that physics could push about would fight its path.
	local parts = mover:IsA("BasePart") and { mover } or mover:GetDescendants()
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and not part.Anchored then part.Anchored = true end
	end
	if (mover:GetAttribute("MoverMode") or "loop") == "toggle" then
		if mover:GetAttribute("MoverAt") == nil then
			mover:SetAttribute("MoverAt", 0)
			mover:SetAttribute("MoverFrom", 0)
			mover:SetAttribute("MoverSince", -1e9)
		end
		-- (Before the world's save puts it anywhere.)
		if not placed[mover] then
			placed[mover] = { at = tonumber(mover:GetAttribute("MoverAt")) or 0, locked = mover:GetAttribute("MoverLocked") == true }
		end
		if mover:GetAttribute("MoverUse") ~= false and not CollectionService:HasTag(mover, USE_TAG) then
			CollectionService:AddTag(mover, USE_TAG)
		end
		updateVerb(mover)
	end
end

-- Placed every frame, as each client places it (a client's own copy is
-- what it draws and stands on; this one is what NPCs and bullets meet).
RunService.Heartbeat:Connect(function()
	Movers.StepAll()
end)

--=====================================================================
-- SAVED STATE
--=====================================================================

local saved = {}        -- [inst] = id: everything with SaveState, in the world now
local byId = {}         -- [id] = inst, to catch two with one id

local function saveIdOf(inst)
	local id = inst:GetAttribute("SaveId")
	if type(id) == "string" and id ~= "" then return id end
	return inst:GetFullName()
end

local function attrsOf(inst)
	local list = inst:GetAttribute("SaveAttributes")
	local out = {}
	if type(list) == "string" then
		for name in string.gmatch(list, "[^,%s]+") do table.insert(out, name) end
	end
	return out
end

local function restore(inst, entry)
	if type(entry) ~= "table" then return end
	if Movers.Of(inst) == inst and (inst:GetAttribute("MoverMode") or "loop") == "toggle"
		and type(entry.at) == "number" then
		API.Set(inst, entry.at, true)
	end
	if Movers.Of(inst) == inst and type(entry.locked) == "boolean" then
		API.Lock(inst, entry.locked, true)
	end
	if type(entry.attrs) == "table" then
		local any = false
		for _, name in ipairs(attrsOf(inst)) do
			local v = entry.attrs[name]
			if v ~= nil then
				inst:SetAttribute(name, v)
				any = true
			end
		end
		if any then
			PropBehavior.Call(inst, "server", "OnRestore",
				{ instance = inst, Glacier = Glacier, restored = entry.attrs })
		end
	end
end

local function track(inst)
	if inst:GetAttribute("SaveState") ~= true or not inWorld(inst) or saved[inst] then return end
	local id = saveIdOf(inst)
	local other = byId[id]
	if other and other ~= inst and other.Parent then
		warn(("[Save] two things are saved as %q -- give one a SaveId (or rename it), or they share one state"):format(id))
	end
	saved[inst] = id
	byId[id] = inst
	local world = Registry.Save and Registry.Save.World(SECTION)
	if world then restore(inst, world[id]) end
end

local function untrack(inst)
	local id = saved[inst]
	if not id then return end
	saved[inst] = nil
	if byId[id] == inst then byId[id] = nil end
end

local function write(world)
	for inst, id in pairs(saved) do
		if inst.Parent then
			local entry = {}
			if Movers.Of(inst) == inst and (inst:GetAttribute("MoverMode") or "loop") == "toggle" then
				entry.at = tonumber(inst:GetAttribute("MoverAt")) or 0
				entry.locked = inst:GetAttribute("MoverLocked") == true
			end
			local names = attrsOf(inst)
			if #names > 0 then
				entry.attrs = {}
				for _, name in ipairs(names) do
					local v = inst:GetAttribute(name)
					local t = type(v)
					if t == "string" or t == "number" or t == "boolean" then entry.attrs[name] = v end
				end
			end
			world[id] = entry
		end
	end
end

--=====================================================================
-- ARRIVING, AND BEING USED
--=====================================================================

local function arrived(inst)
	if not inWorld(inst) then return end
	if CollectionService:HasTag(inst, Movers.TAG) then setUpMover(inst) end
	track(inst)
end

for _, tag in ipairs({ Movers.TAG, USE_TAG }) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst) task.defer(arrived, inst) end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(untrack)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do task.defer(arrived, inst) end
end

-- Glacier.On errors until the signal's owner has made it; start order is
-- not fixed, so tried for a while.
local function onSignal(name, fn)
	task.spawn(function()
		local deadline = os.clock() + 20
		repeat
			if pcall(Glacier.On, name, fn) then return end
			task.wait(0.25)
		until os.clock() > deadline
		warn(("[Movers] signal %s never appeared"):format(name))
	end)
end

-- The mover a call button names, or nil.
local function calledBy(inst)
	local link = inst:FindFirstChild("Mover")
	if link and link:IsA("ObjectValue") and link.Value then return link.Value end
	local name = inst:GetAttribute("CallMover")
	if type(name) ~= "string" or name == "" then return nil end
	local scope = inst.Parent
	while scope and scope ~= game do
		for _, mover in ipairs(CollectionService:GetTagged(Movers.TAG)) do
			if mover.Name == name and mover:IsDescendantOf(scope) then return mover end
		end
		scope = scope.Parent
	end
	return nil
end

-- Refused before it is accepted: a locked mover from the wrong side, and a
-- call button for a locked mover that cannot unlock it.
Registry.UseGuards = Registry.UseGuards or {}
table.insert(Registry.UseGuards, function(_plr, inst, at)
	local called = calledBy(inst)
	if called then
		if called:GetAttribute("MoverLocked") == true and inst:GetAttribute("MoverUnlock") ~= true then
			return Movers.LockedText(called)
		end
		return nil
	end
	local mover = Movers.Of(inst)
	if mover and Movers.LockFor(mover, at) == "locked" then return Movers.LockedText(mover) end
	return nil
end)

-- A refused use (locked, no keycard, no power) of a door or of a button that
-- calls one: the button's own sound if it names one, else the door's.
Registry.UseRefusedHooks = Registry.UseRefusedHooks or {}
table.insert(Registry.UseRefusedHooks, function(_plr, inst)
	local mover = Movers.Of(inst)
	if mover and (mover:GetAttribute("MoverMode") or "loop") == "toggle" then
		sound(mover, "Locked")
		return
	end
	local called = calledBy(inst)
	if called then
		if inst:GetAttribute("MoverSoundLocked") ~= nil or inst:GetAttribute("MoverSounds") ~= nil then
			sound(inst, "Locked")
		else
			local at = centreOf(inst)
			if at and called:GetAttribute("MoverSounds") ~= false then
				local key = called:GetAttribute("MoverSoundLocked")
				if key == nil then key = DEFAULT_SOUND.Locked end
				if type(key) == "string" and SoundKeys.Defs[key] then Glacier.SoundKeyAt(key, at) end
			end
		end
	end
end)

onSignal("Used", function(plr, inst)
	if typeof(inst) ~= "Instance" then return end
	-- A call button (or a console that unlocks it).
	local called = calledBy(inst)
	if called then
		local goTo = inst:GetAttribute("MoverGoTo")
		if called:GetAttribute("MoverLocked") == true then
			if inst:GetAttribute("MoverUnlock") ~= true then return end
			API.Lock(called, false)
			if type(goTo) ~= "number" then return end   -- it only unlocks
		end
		if type(goTo) == "number" then API.Set(called, goTo) else API.Toggle(called) end
		return
	end
	-- The mover itself (or a part of it).
	local mover = Movers.Of(inst)
	if mover and (mover:GetAttribute("MoverMode") or "loop") == "toggle"
		and mover:GetAttribute("MoverUse") ~= false then
		local lock = Movers.LockFor(mover, Glacier.PositionOf(plr, "player"))
		if lock == "unlock" then
			API.Lock(mover, false)
			Glacier.Tell(plr, "Unlocked -- it opens from both sides now")
		elseif lock == "open" then
			API.Toggle(mover)
		end
	end
end)

-- For PowerServer: the mover a button calls, and saving a thing that was
-- marked SaveState after it arrived.
API.CalledBy = calledBy
API.Track = track

onSignal("SaveLoaded", function(plr)
	if plr ~= nil then return end
	local world = Registry.Save and Registry.Save.World(SECTION)
	if not world then return end
	for inst, id in pairs(saved) do restore(inst, world[id]) end
end)

onSignal("Saving", function(plr)
	if plr ~= nil then return end
	local world = Registry.Save and Registry.Save.World(SECTION)
	if world then write(world) end
end)

--=====================================================================
-- CONSOLE
--=====================================================================

Config.Command("mover_list", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "every mover: its mode, where along its path it is, and whether it is saved",
	run = function(ctx)
		local lines = {}
		for _, inst in ipairs(CollectionService:GetTagged(Movers.TAG)) do
			if inWorld(inst) then
				table.insert(lines, ("  %-40s %-6s at %.2f%s"):format(inst:GetFullName(),
					tostring(inst:GetAttribute("MoverMode") or "loop"), API.At(inst),
					saved[inst] and "  saved" or ""))
			end
		end
		table.sort(lines)
		if ctx and ctx.reply then
			ctx.reply(#lines > 0 and table.concat(lines, "\n") or "[movers] none in the world")
		end
		return true
	end,
})
