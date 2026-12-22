-- Script: PowerServer
-- Parent: Glacier1
--
-- POWER GRIDS (ReplicatedStorage.GlacierModules.Power has the whole picture): which grids
-- are on, the switches that decide it, and what losing it does.
--
--   grids      every code a region, a switch or a powered thing names; its
--              state a BoolValue in ReplicatedStorage.GlacierContent.PowerGrids
--   switches   PowerBreaker (all on) and PowerSource (any one running) --
--              Usable: a press throws it, or repairs it while PowerBroken
--              (taking PowerRepair's items: "Fuse", "Wire x2"). Their state
--              is kept in the world's save (SaveState, unless set false).
--   effects    lights out (PowerEmergency ones on), NeedsPower things
--              refused, NeedsPower movers held where they are, PowerHide
--              parts gone (a laser fence, a hologram), a sound for
--              everyone standing on the grid as it goes and comes back
--
-- Glacier.SetPower(grid, on | nil), Glacier.PowerOn(grid), Glacier.GridOf(x),
-- signal PowerChanged(grid, on). Console: power_list, power_set, power_rescan.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local Power     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Power"))
local Regions   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
local Movers    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Movers"))
local ItemList  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemList"))
local Registry  = require(script.Parent:WaitForChild("Registry"))

local F = Config.FCVAR
local USE_TAG = "GlacierUse"
local SECTION = "power"   -- the world save's section: grids a script set

local folder = Power.Folder(true)

local changedEvent = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPowerChanged")
if not changedEvent then
	changedEvent = Instance.new("BindableEvent")
	changedEvent.Name = "OnPowerChanged"
	changedEvent.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

local function inWorld(inst) return inst:IsDescendantOf(workspace) end

-- Glacier.On errors until the signal's owner has made it; start order is
-- not fixed, so tried for a while.
local function onSignal(name, fn)
	task.spawn(function()
		local deadline = os.clock() + 20
		repeat
			if pcall(Glacier.On, name, fn) then return end
			task.wait(0.25)
		until os.clock() > deadline
		warn(("[Power] signal %s never appeared"):format(name))
	end)
end

--=====================================================================
-- GRIDS
--=====================================================================

local grids = {}       -- [code] = { code, value = BoolValue, forced = nil | bool, why }
local switches = {}    -- [switch] = its grid (or false: on none)
local lights = {}      -- [Light] = { grid, emergency, was, part, material }
local held = {}        -- [mover] = its grid: movers that need power
local hidden = {}      -- [part] = { grid, transparency, collide }: PowerHide parts

local function gridEntry(code)
	code = Power.Clean(code)
	if not code then return nil end
	local g = grids[code]
	if not g then
		local v = folder:FindFirstChild(code)
		if not (v and v:IsA("BoolValue")) then
			v = Instance.new("BoolValue")
			v.Name = code
			v.Value = true
			v.Parent = folder
		end
		g = { code = code, value = v, forced = nil, why = "on" }
		grids[code] = g
	end
	return g
end

local function live(switch)
	return switch:GetAttribute("PowerOn") ~= false and switch:GetAttribute("PowerBroken") ~= true
end

-- On or off, and why.
local function compute(code)
	local g = grids[code]
	if g and g.forced ~= nil then
		return g.forced, g.forced and "held on by a script" or "cut by a script"
	end
	local sources, running = 0, 0
	for switch, grid in pairs(switches) do
		if grid == code and switch.Parent then
			if CollectionService:HasTag(switch, Power.BREAKER_TAG) and not live(switch) then
				return false, ("breaker %s is %s"):format(switch.Name,
					switch:GetAttribute("PowerBroken") == true and "broken" or "off")
			end
			if CollectionService:HasTag(switch, Power.SOURCE_TAG) then
				sources += 1
				if live(switch) then running += 1 end
			end
		end
	end
	if sources > 0 and running == 0 then
		return false, sources == 1 and "its generator is not running" or "none of its generators is running"
	end
	if sources > 0 then return true, ("%d of %d generators running"):format(running, sources) end
	return true, "on"
end

--=====================================================================
-- EFFECTS
--=====================================================================

-- Lights that are carried, worn or driven are not the building's: a
-- flashlight, a car's headlights, an NPC's lamp.
local function portable(light)
	local npcs = workspace:FindFirstChild("NPCs")
	local x = light.Parent
	while x and x ~= workspace do
		if x:IsA("Tool") or x:FindFirstChildOfClass("Humanoid") then return true end
		if npcs and x == npcs then return true end
		if x:IsA("Model") then
			if x.Name:match("RawBody$") or Players:GetPlayerFromCharacter(x) then return true end
			local ok, isVehicle = pcall(Glacier.IsVehicle, x)
			if ok and isVehicle then return true end
		end
		x = x.Parent
	end
	return false
end

local function applyLight(light, info)
	if not light.Parent then return end
	local on = Power.IsOn(info.grid)
	local lit
	if info.emergency then
		lit = not on
	else
		lit = on and info.was
	end
	if light.Enabled ~= lit then light.Enabled = lit end
	if info.part and info.part.Parent then
		local glow = info.emergency and not on or (not info.emergency and on)
		local want = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
		if info.part.Material ~= want then info.part.Material = want end
	end
end

local function trackLight(light)
	if not (light:IsA("Light") and inWorld(light)) then return end
	if Power.Inherited(light, "PowerIgnore") == true or portable(light) then
		lights[light] = nil
		return
	end
	local grid = Power.GridOf(light)
	if not grid then lights[light] = nil return end
	gridEntry(grid)
	local info = lights[light]
	if not info then
		local part = light.Parent
		info = {
			-- Its own switch-state, as the map has it, while the grid is on.
			was = light.Enabled,
			part = (part and part:IsA("BasePart") and part.Material == Enum.Material.Neon) and part or nil,
		}
		lights[light] = info
	end
	info.grid = grid
	info.emergency = Power.IsEmergency(light)
	-- An emergency lamp's glass: Neon in a blackout, dull otherwise.
	if info.emergency and info.part == nil then
		local part = light.Parent
		if part and part:IsA("BasePart") and (part:GetAttribute("PowerEmergency") ~= nil
			or CollectionService:HasTag(part, Power.EMERGENCY_TAG)) then
			info.part = part
		end
	end
	applyLight(light, info)
end

local function applyHide(part, info)
	if not part.Parent then return end
	local on = Power.IsOn(info.grid)
	local t = on and info.transparency or 1
	if part.Transparency ~= t then part.Transparency = t end
	local c = on and info.collide or false
	if part.CanCollide ~= c then part.CanCollide = c end
end

local function trackHide(part)
	if not (part:IsA("BasePart") and inWorld(part) and part:GetAttribute("PowerHide") == true) then
		hidden[part] = nil
		return
	end
	local grid = Power.GridOf(part)
	if not grid then hidden[part] = nil return end
	gridEntry(grid)
	local info = hidden[part]
	if not info then
		info = { transparency = part.Transparency, collide = part.CanCollide }
		hidden[part] = info
	end
	info.grid = grid
	applyHide(part, info)
end

local function applyMover(mover)
	local grid = held[mover]
	if grid == nil then return end
	local api = Registry.Movers
	if api and api.Hold then api.Hold(mover, not Power.IsOn(grid)) end
end

local function trackMover(mover)
	if not inWorld(mover) then return end
	if Power.NeedsPower(mover) then
		held[mover] = Power.GridOf(mover) or false
		if held[mover] then gridEntry(held[mover]) end
		applyMover(mover)
	elseif held[mover] ~= nil then
		held[mover] = nil
		local api = Registry.Movers
		if api and api.Hold then api.Hold(mover, false) end
	end
end

-- A grid going or coming back is heard by everyone standing on it.
local function announce(code, on)
	for _, plr in ipairs(Players:GetPlayers()) do
		local ok, at = pcall(Glacier.PositionOf, plr, "player")
		if ok and typeof(at) == "Vector3" and Power.GridAt(at) == code then
			pcall(Glacier.SoundKeyAt, on and "power_up" or "power_down", at)
		end
	end
end

local function recompute(code, quiet)
	local g = gridEntry(code)
	if not g then return end
	local on, why = compute(g.code)
	g.why = why
	if g.value.Value == on then return end
	g.value.Value = on
	for light, info in pairs(lights) do
		if info.grid == g.code then applyLight(light, info) end
	end
	for mover, grid in pairs(held) do
		if grid == g.code then applyMover(mover) end
	end
	for part, info in pairs(hidden) do
		if info.grid == g.code then applyHide(part, info) end
	end
	if not quiet then announce(g.code, on) end
	changedEvent:Fire(g.code, on)
end

local function recomputeAll(quiet)
	for code in pairs(grids) do recompute(code, quiet) end
end

--=====================================================================
-- SWITCHES
--=====================================================================

local function paintSwitch(switch)
	switch:SetAttribute("UseVerb", Power.VerbOf(switch))
end

local function setUpSwitch(switch)
	if not inWorld(switch) then return end
	local grid = Power.GridOf(switch)
	if not grid then
		warn(("[Power] %s is a switch on no grid: give it PowerGrid, or stand it in a region with Power_Grid"):format(switch:GetFullName()))
	end
	switches[switch] = grid or false
	if grid then gridEntry(grid) end

	if switch:GetAttribute("PowerOn") == nil then switch:SetAttribute("PowerOn", true) end
	-- Kept in the world's save unless the map says otherwise: a breaker
	-- thrown stays thrown, a generator repaired stays repaired.
	if switch:GetAttribute("SaveState") == nil then switch:SetAttribute("SaveState", true) end
	local names = switch:GetAttribute("SaveAttributes")
	names = type(names) == "string" and names or ""
	for _, want in ipairs({ "PowerOn", "PowerBroken" }) do
		if not string.find("," .. names:gsub("%s", "") .. ",", "," .. want .. ",", 1, true) then
			names = names == "" and want or (names .. "," .. want)
		end
	end
	switch:SetAttribute("SaveAttributes", names)

	paintSwitch(switch)
	if switch:GetAttribute("PowerUse") ~= false and not CollectionService:HasTag(switch, USE_TAG) then
		CollectionService:AddTag(switch, USE_TAG)
	end
	-- Saved now rather than whenever the tag reaches MoverServer, and
	-- painted again after: the save may have just thrown it.
	local api = Registry.Movers
	if api and api.Track then pcall(api.Track, switch) end
	paintSwitch(switch)
	if grid then recompute(grid) end
end

local function watchSwitch(switch)
	if switches[switch] ~= nil then return end
	setUpSwitch(switch)
	for _, attr in ipairs({ "PowerOn", "PowerBroken" }) do
		switch:GetAttributeChangedSignal(attr):Connect(function()
			paintSwitch(switch)
			local grid = switches[switch]
			if grid then recompute(grid) end
		end)
	end
	switch:GetAttributeChangedSignal("PowerVerbs"):Connect(function() paintSwitch(switch) end)
end

local function forgetSwitch(switch)
	local grid = switches[switch]
	switches[switch] = nil
	if grid then recompute(grid) end
end

--=====================================================================
-- FINDING EVERYTHING
--=====================================================================

-- Every grid named anywhere: the regions', the switches', the powered
-- things'. Run when regions arrive (a map loads) and on power_rescan.
local function rescan()
	for _, region in ipairs(Regions.All()) do
		gridEntry(region:GetAttribute("Power_Grid"))
	end
	for switch in pairs(switches) do
		local grid = Power.GridOf(switch)
		switches[switch] = grid or false
		if grid then gridEntry(grid) end
	end
	for light in pairs(lights) do
		if light.Parent then trackLight(light) else lights[light] = nil end
	end
	for part in pairs(hidden) do
		if part.Parent then trackHide(part) else hidden[part] = nil end
	end
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("Light") then
			if not lights[inst] then trackLight(inst) end
		elseif inst:IsA("BasePart") and not hidden[inst] and inst:GetAttribute("PowerHide") == true then
			trackHide(inst)
		end
	end
	for _, mover in ipairs(CollectionService:GetTagged(Movers.TAG)) do trackMover(mover) end
	recomputeAll(true)
end

local rescanQueued = false
local function rescanSoon()
	if rescanQueued then return end
	rescanQueued = true
	task.delay(0.5, function()
		rescanQueued = false
		rescan()
	end)
end

-- Lights arriving with a map, a build, a pack: in batches.
local pendingLights = {}
local lightsQueued = false
workspace.DescendantAdded:Connect(function(inst)
	if not (inst:IsA("Light") or (inst:IsA("BasePart") and inst:GetAttribute("PowerHide") == true)) then return end
	pendingLights[inst] = true
	if lightsQueued then return end
	lightsQueued = true
	task.delay(0.25, function()
		lightsQueued = false
		local batch = pendingLights
		pendingLights = {}
		for inst in pairs(batch) do
			if inst:IsA("Light") then trackLight(inst) else trackHide(inst) end
		end
	end)
end)
workspace.DescendantRemoving:Connect(function(inst)
	if lights[inst] then lights[inst] = nil end
	if hidden[inst] then hidden[inst] = nil end
end)

for _, tag in ipairs({ Power.SOURCE_TAG, Power.BREAKER_TAG }) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst) task.defer(watchSwitch, inst) end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(forgetSwitch)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do task.defer(watchSwitch, inst) end
end
CollectionService:GetInstanceAddedSignal(Movers.TAG):Connect(function(inst) task.defer(trackMover, inst) end)
CollectionService:GetInstanceRemovedSignal(Movers.TAG):Connect(function(inst) held[inst] = nil end)
CollectionService:GetInstanceAddedSignal(Regions.Fields.TAG):Connect(rescanSoon)
CollectionService:GetInstanceAddedSignal(Power.EMERGENCY_TAG):Connect(rescanSoon)
CollectionService:GetInstanceRemovedSignal(Regions.Fields.TAG):Connect(rescanSoon)
task.defer(rescan)

--=====================================================================
-- USING THINGS
--=====================================================================

-- Refused before it is accepted: anything that needs power and has none
-- (or calls a mover that does), and a broken switch without what mends it.
Registry.UseGuards = Registry.UseGuards or {}
table.insert(Registry.UseGuards, function(plr, inst)
	if Power.Blocked(inst) then return Power.DeniedText(inst) end
	local mover = Movers.Of(inst)
	if mover and mover ~= inst and Power.Blocked(mover) then return Power.DeniedText(mover) end
	local api = Registry.Movers
	local called = api and api.CalledBy and api.CalledBy(inst)
	if called and Power.Blocked(called) then return Power.DeniedText(called) end

	local switch = Power.SwitchOf(inst)
	if switch and switch:GetAttribute("PowerBroken") == true then
		local repair = switch:GetAttribute("PowerRepair")
		if type(repair) ~= "string" or repair == "" then
			local text = switch:GetAttribute("PowerBrokenText")
			return type(text) == "string" and text ~= "" and text or "Broken"
		end
		local list, unknown = ItemList.Parse(repair)
		local missing = {}
		for _, entry in ipairs(list) do
			local have = Glacier.CountItem(plr, entry.class)
			if have < entry.count then
				table.insert(missing, { class = entry.class, count = entry.count - have })
			end
		end
		for _, name in ipairs(unknown) do table.insert(missing, { class = name, name = name, count = 1 }) end
		if #missing > 0 then return "Needs " .. ItemList.Describe(missing) end
	end
	return nil
end)

onSignal("Used", function(plr, inst)
	if typeof(inst) ~= "Instance" then return end
	local switch = Power.SwitchOf(inst)
	if not switch or switch:GetAttribute("PowerUse") == false then return end
	if switch:GetAttribute("PowerBroken") == true then
		-- The guard has already seen they have it.
		local list = ItemList.Parse(switch:GetAttribute("PowerRepair"))
		for _, entry in ipairs(list) do Glacier.TakeItem(plr, entry.class, entry.count) end
		switch:SetAttribute("PowerBroken", false)
		switch:SetAttribute("PowerOn", true)
		Glacier.Tell(plr, "Repaired")
	else
		switch:SetAttribute("PowerOn", switch:GetAttribute("PowerOn") == false)
	end
	local at = Power.CentreOf(switch)
	if at then pcall(Glacier.SoundKeyAt, "power_switch", at) end
end)

--=====================================================================
-- SAVED STATE: grids a script set (switches are kept with the props)
--=====================================================================

local function restoreForced()
	local world = Registry.Save and Registry.Save.World(SECTION)
	if type(world) ~= "table" or type(world.forced) ~= "table" then return end
	for code, on in pairs(world.forced) do
		if type(on) == "boolean" then
			local g = gridEntry(code)
			if g then g.forced = on end
		end
	end
	recomputeAll(true)
end

onSignal("SaveLoaded", function(plr)
	if plr == nil then restoreForced() end
end)

onSignal("Saving", function(plr)
	if plr ~= nil then return end
	local world = Registry.Save and Registry.Save.World(SECTION)
	if not world then return end
	local forced = {}
	for code, g in pairs(grids) do
		if g.forced ~= nil then forced[code] = g.forced end
	end
	world.forced = forced
end)
task.defer(restoreForced)

--=====================================================================
-- API
--=====================================================================

local API = {}

-- true: on whatever its switches say; false: cut; nil: back to its switches.
function API.Set(grid, on)
	local g = gridEntry(grid)
	if not g then return false, "no such grid" end
	if on ~= nil and type(on) ~= "boolean" then return false, "on must be true, false or nil" end
	g.forced = on
	recompute(g.code)
	return true
end

function API.IsOn(grid) return Power.IsOn(grid) end

function API.Why(grid)
	local g = grids[Power.Clean(grid) or ""]
	return g and g.why or "on"
end

function API.Grids()
	local out = {}
	for code in pairs(grids) do table.insert(out, code) end
	table.sort(out)
	return out
end

API.Rescan = rescan
Registry.Power = API

--=====================================================================
-- CONSOLE
--=====================================================================

Config.Command("power_list", {
	args = {},
	flag = F.REPLICATED,
	help = "every power grid: on or off and why, and what is on it",
	run = function(ctx)
		local lines = {}
		for _, code in ipairs(API.Grids()) do
			local g = grids[code]
			local regionsOn, nSwitch, nLight, nMover = 0, 0, 0, 0
			for _, region in ipairs(Regions.All()) do
				if Power.Clean(region:GetAttribute("Power_Grid")) == code then regionsOn += 1 end
			end
			for _, grid in pairs(switches) do if grid == code then nSwitch += 1 end end
			for _, info in pairs(lights) do if info.grid == code then nLight += 1 end end
			for _, grid in pairs(held) do if grid == code then nMover += 1 end end
			table.insert(lines, ("  %-14s %-4s %s  -- %d regions, %d switches, %d lights, %d powered movers"):format(
				code, g.value.Value and "ON" or "OFF", g.why or "", regionsOn, nSwitch, nLight, nMover))
		end
		if ctx and ctx.reply then
			ctx.reply(#lines > 0 and table.concat(lines, "\n") or "[power] no grids: set Power_Grid on a region")
		end
		return true
	end,
})

Config.Command("power_set", {
	args = { "string", "string?" },
	flag = F.REPLICATED + F.CHEAT,
	help = "power_set <grid> on|off|auto -- hold a grid on, cut it, or hand it back to its switches",
	run = function(ctx, grid, state)
		state = tostring(state or ""):lower()
		local on
		if state == "on" or state == "1" then on = true
		elseif state == "off" or state == "0" then on = false
		elseif state == "auto" or state == "" then on = nil
		else return false, "state is on, off or auto" end
		local ok, why = API.Set(grid, on)
		if not ok then return false, why end
		if ctx and ctx.reply then
			ctx.reply(("[power] %s is %s (%s)"):format(grid, Power.IsOn(grid) and "ON" or "OFF", API.Why(grid)))
		end
		return true
	end,
})

Config.Command("power_rescan", {
	args = {},
	flag = F.REPLICATED + F.CHEAT,
	help = "find every grid, switch, light and powered mover again (after moving regions about)",
	run = function(ctx)
		rescan()
		if ctx and ctx.reply then ctx.reply(("[power] %d grids"):format(#API.Grids())) end
		return true
	end,
})
