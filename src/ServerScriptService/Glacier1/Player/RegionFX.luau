-- ModuleScript: Player/RegionFX
--
-- WHAT THE REGION YOU ARE IN LOOKS AND SOUNDS LIKE, on your screen only
-- (ReplicatedStorage.GlacierModules.Regions; the fields are ReplicatedStorage.GlacierModules.RegionFields).
-- Every STEP it asks for the stack where your camera is and, for each field,
-- the value the stack gives:
--
--   LIGHTING, ATMOSPHERE, SKY  faded into over cl_region_fade -- numbers and
--     colours smoothly, ClockTime the short way round, switches and textures
--     at once. A property no region sets is left to the place (and to
--     whatever else changes it: the server's light presets). One a region
--     took over goes back to what it was when the region lets go; if the
--     server changes it meanwhile, that becomes what it goes back to. An
--     Atmosphere or Sky the place does not have is made for the region, and
--     removed again after.
--   AMBIENCE  a loop, crossfaded when it changes (the same loop carries on
--     across regions that share it), and every OneShotMin..OneShotMax
--     seconds a one-shot from the list. Volume: cl_ambience_volume x volume.
--   THE NAME  Regions.Changed(displayName, region) when it changes -- for a
--     pack to show (Entropy Station does).
--
--   WEATHER ON TOP  RegionFX.Overlay(props, share): values laid over whatever
--     the region or the place has, by a share (Player/Weather rolls a fog in
--     and out with it). What is under it is kept apart, so a region fading
--     meanwhile fades what is under, and the weather goes on over that; when
--     the share is 0 again, what is under is put back.
--
-- cl_regions 0 lets go of everything. region_info prints where you are.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local AssetId = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AssetId"))
local Temperature = require(ReplicatedStorage.GlacierModules:WaitForChild("Temperature"))
local State = require(script.Parent.State)
local SoundClock = require(script.Parent:WaitForChild("SoundClock"))

local RegionFX = {}

local STEP = 0.15

local Regions, Fields, Power
local started = false

--=====================================================================
-- VALUES
--=====================================================================

local function content(v)
	if type(v) ~= "string" then return AssetId.Resolve(v) end
	local id = AssetId.Resolve(v)
	if id then return id end
	local trimmed = v:match("^%s*(.-)%s*$")
	if trimmed:match("^rbxasset") or trimmed:match("^https?://") then return trimmed end
	return nil
end

local function convert(field, raw)
	local t = field.type
	if t == "number" then return tonumber(raw) end
	if t == "Color3" then return typeof(raw) == "Color3" and raw or nil end
	if t == "boolean" then return type(raw) == "boolean" and raw or nil end
	if t == "content" then return content(raw) end
	if raw == nil then return nil end
	return tostring(raw)
end

local function same(a, b)
	if typeof(a) == "number" and typeof(b) == "number" then return math.abs(a - b) < 1e-3 end
	if typeof(a) == "Color3" and typeof(b) == "Color3" then
		return math.abs(a.R - b.R) < 0.002 and math.abs(a.G - b.G) < 0.002 and math.abs(a.B - b.B) < 0.002
	end
	return a == b
end

local function instant(kind)
	return kind == "boolean" or kind == "content" or kind == "string"
end

local function lerp(e, a, b, t)
	if e.kind == "Color3" and typeof(a) == "Color3" and typeof(b) == "Color3" then return a:Lerp(b, t) end
	if e.kind == "number" and type(a) == "number" and type(b) == "number" then
		if e.clock then
			local d = ((b - a + 12) % 24) - 12
			return (a + d * t) % 24
		end
		return a + (b - a) * t
	end
	return b
end

--=====================================================================
-- MANAGED PROPERTIES
--=====================================================================

local managed = {}   -- [obj] = { [prop] = { base, from, to, t0, fade, done, release, kind, clock, lastWrite } }
local created = {}   -- [className] = the Atmosphere / Sky made for a region

-- WEATHER ON TOP (RegionFX.Overlay): what each property it covers is
-- underneath (and what it last wrote there).
local below = {}          -- [obj] = { [prop] = { value, wrote } }
local overlayMade = {}    -- [className] = the Atmosphere or Clouds made for the weather alone

-- A property as it is under the weather: what the region or the place has.
local function rawOf(obj, prop)
	local per = below[obj]
	local b = per and per[prop]
	local cur = obj[prop]
	if b and b.wrote ~= nil and same(cur, b.wrote) then return b.value end
	return cur
end

local function blend(a, b, w)
	if typeof(a) == "Color3" and typeof(b) == "Color3" then return a:Lerp(b, w) end
	if type(a) == "number" and type(b) == "number" then return a + (b - a) * w end
	if w >= 0.5 then return b end
	return a
end

-- The place's Atmosphere, Sky or Clouds (the ones that show), or nil.
local function placesOwn(name)
	if name == "Lighting" then return Lighting end
	if name ~= "Clouds" then return Lighting:FindFirstChildOfClass(name) end
	for _, child in ipairs(workspace.Terrain:GetChildren()) do
		if child:IsA("Clouds") and child.Enabled then return child end
	end
	return nil
end

local function makeTarget(name, from)
	local obj = Instance.new(name)
	obj.Name = from .. name
	-- From nothing: starts as no atmosphere, or a clear sky, and fades in.
	if name == "Atmosphere" then
		obj.Density, obj.Offset, obj.Haze, obj.Glare = 0, 0, 0, 0
	elseif name == "Clouds" then
		obj.Cover, obj.Density = 0, 0
	end
	obj.Parent = name == "Clouds" and workspace.Terrain or Lighting
	return obj
end

local function targetOf(name, create)
	local obj = placesOwn(name)
	if obj or not create then return obj end
	obj = makeTarget(name, "GlacierRegion")
	created[name] = obj
	return obj
end

local function write(obj, prop, value, e)
	pcall(function() obj[prop] = value end)
	e.lastWrite = obj[prop]
	-- Under the weather: this is what is under it now (the weather goes
	-- back on over it on its next step).
	local b = below[obj] and below[obj][prop]
	if b then
		b.value = e.lastWrite
		b.wrote = nil
	end
end

local function entryFor(obj, prop)
	local per = managed[obj]
	if not per then
		per = {}
		managed[obj] = per
	end
	local e = per[prop]
	if not e then
		local cur = rawOf(obj, prop)
		e = { base = cur, from = cur, to = cur, t0 = 0, fade = 0, done = true, lastWrite = cur }
		per[prop] = e
	end
	return e
end

-- Each frame: fades in progress, a step further.
local function stepFades()
	local now = GameClock.Now()
	for obj, per in pairs(managed) do
		if obj.Parent == nil then
			managed[obj] = nil
		else
			for prop, e in pairs(per) do
				if not e.done then
					-- Changed by someone else since our last write: that is the
					-- place's value now, to go back to.
					local raw = rawOf(obj, prop)
					if not same(raw, e.lastWrite) then e.base = raw end
					local a = e.fade > 0 and math.clamp((now - e.t0) / e.fade, 0, 1) or 1
					local s = a * a * (3 - 2 * a)
					write(obj, prop, lerp(e, e.from, e.to, s), e)
					if a >= 1 then
						e.done = true
						if e.release then per[prop] = nil end
					end
				end
			end
			if next(per) == nil then managed[obj] = nil end
		end
	end
	-- An Atmosphere, Sky or Clouds made for a region, nobody's any more.
	for name, obj in pairs(created) do
		if not managed[obj] then
			-- The weather still over it: the weather's to remove.
			if below[obj] then overlayMade[name] = obj else obj:Destroy() end
			created[name] = nil
		end
	end
end

-- NO POWER: where your grid is off (Power), the place's light is taken
-- down by its Power_Dark (0.7) -- ambient toward black, the sun dimmer, the
-- exposure lower -- faded like any other change of region. Lights on the
-- grid are switched off by the server; this is the room around them.
local DARKEN = { Ambient = "colour", OutdoorAmbient = "colour", Brightness = "scale", ExposureCompensation = "stops" }

local function darknessOf(stack)
	if not Power then return 0 end
	local grid = Regions.Value(stack, "Power_Grid")
	if not Power.Clean(grid) or Power.IsOn(grid) then return 0 end
	local amount = tonumber((Regions.Value(stack, "Power_Dark")))
	if amount == nil then amount = 0.7 end
	return math.clamp(amount, 0, 1)
end

local function darken(how, value, dark)
	if how == "colour" and typeof(value) == "Color3" then return value:Lerp(Color3.new(), dark) end
	if how == "scale" and type(value) == "number" then return value * (1 - dark) end
	if how == "stops" and type(value) == "number" then return value - 2 * dark end
	return value
end

local function applyLook(stack, fade)
	local now = GameClock.Now()
	local dark = darknessOf(stack)
	for _, group in ipairs(Fields.groups) do
		if group.target ~= "Ambience" and not group.world then
			for _, field in ipairs(group.fields) do
				local raw = Regions.Value(stack, field.attr)
				local want = nil
				if raw ~= nil then want = convert(field, raw) end
				local how = group.target == "Lighting" and dark > 0 and DARKEN[field.prop]
				if how then
					-- From what it would be with the power on: the region's
					-- value, or the place's own one underneath.
					local per = managed[Lighting]
					local held = per and per[field.prop]
					local base = want
					if base == nil then base = held and held.base or rawOf(Lighting, field.prop) end
					want = darken(how, base, dark)
				end
				local obj = targetOf(group.target, want ~= nil)
				local per = obj and managed[obj]
				local e = per and per[field.prop]
				if obj and (want ~= nil or e) then
					e = e or entryFor(obj, field.prop)
					-- Someone else changed it while we held it: theirs is the
					-- value to go back to, and ours goes straight back on.
					if e.done and not same(rawOf(obj, field.prop), e.lastWrite) then
						e.base = rawOf(obj, field.prop)
						if want ~= nil then write(obj, field.prop, want, e) end
					end
					local goal = want
					if goal == nil then goal = e.base end
					if not same(goal, e.to) or (e.done and not same(rawOf(obj, field.prop), goal)) then
						e.kind = field.type
						e.clock = field.prop == "ClockTime"
						e.from = rawOf(obj, field.prop)
						e.to = goal
						e.t0 = now
						e.fade = instant(field.type) and 0 or fade
						e.done = false
						e.release = want == nil
					end
				end
			end
		end
	end
end

--=====================================================================
-- AMBIENCE
--=====================================================================

local loop = nil        -- { sound, id, from, to, t0, fade, level }
local fadingOut = {}    -- { sound, from, t0, fade }
local oneShots = { key = nil, ids = {}, nextAt = math.huge }

local function master()
	return (tonumber(Config.cl_ambience_volume) or 1) * (tonumber(Config.volume) or 1)
end

local function newSound(id, looped)
	local s = Instance.new("Sound")
	s.Name = "GlacierAmbience"
	s.SoundId = id
	s.Looped = looped
	s.Volume = 0
	SoundClock.Set(s, 1)   -- slow motion lowers it, as every other sound
	s.Parent = SoundService
	return s
end

local function stepAmbience()
	local now = GameClock.Now()
	local m = master()
	if loop then
		local a = loop.fade > 0 and math.clamp((now - loop.t0) / loop.fade, 0, 1) or 1
		loop.level = loop.from + (loop.to - loop.from) * a
		loop.sound.Volume = loop.level * m
	end
	for i = #fadingOut, 1, -1 do
		local f = fadingOut[i]
		local a = f.fade > 0 and math.clamp((now - f.t0) / f.fade, 0, 1) or 1
		f.sound.Volume = f.from * (1 - a) * m
		if a >= 1 then
			f.sound:Destroy()
			table.remove(fadingOut, i)
		end
	end
end

-- A field's value from the stack, and nothing else. Regions.Value also
-- returns the region it came from, and that second value, passed straight
-- into tonumber, is read as tonumber's number base.
local function valueOf(stack, attr)
	local v = Regions.Value(stack, attr)
	return v
end

local function rand(lo, hi)
	if hi < lo then lo, hi = hi, lo end
	return lo + math.random() * (hi - lo)
end

local function applySound(stack, fade)
	local now = GameClock.Now()
	local id = content(valueOf(stack, "Ambience_Loop"))
	local volume = tonumber(valueOf(stack, "Ambience_LoopVolume")) or 0.5

	if (loop and loop.id) ~= id then
		if loop then
			table.insert(fadingOut, { sound = loop.sound, from = loop.level, t0 = now, fade = fade })
			loop = nil
		end
		if id then
			local s = newSound(id, true)
			s:Play()
			loop = { sound = s, id = id, from = 0, to = volume, t0 = now, fade = fade, level = 0 }
		end
	elseif loop and not same(loop.to, volume) then
		loop.from, loop.to, loop.t0, loop.fade = loop.level, volume, now, fade
	end

	-- ONE-SHOTS: a fresh list starts its own clock.
	local list = valueOf(stack, "Ambience_OneShots")
	local key = type(list) == "string" and list or nil
	local lo = tonumber(valueOf(stack, "Ambience_OneShotMin")) or 20
	local hi = tonumber(valueOf(stack, "Ambience_OneShotMax")) or 45
	if key ~= oneShots.key then
		oneShots.key = key
		oneShots.ids = {}
		for piece in string.gmatch(key or "", "[^,;%s]+") do
			local resolved = content(piece)
			if resolved then table.insert(oneShots.ids, resolved) end
		end
		oneShots.nextAt = #oneShots.ids > 0 and now + rand(lo, hi) or math.huge
	end
	if #oneShots.ids > 0 and now >= oneShots.nextAt then
		oneShots.nextAt = now + rand(math.max(lo, 1), math.max(hi, 1))
		local s = newSound(oneShots.ids[math.random(1, #oneShots.ids)], false)
		s.Volume = (tonumber(valueOf(stack, "Ambience_OneShotVolume")) or 0.5) * master()
		s.Ended:Connect(function() s:Destroy() end)
		s:Play()
		GameClock.Debris(s, 60)
	end
end

--=====================================================================
-- THE LOOP
--=====================================================================

local lastName = nil
local firstApply = true

local function point()
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position or nil
end

local function update()
	local stack = {}
	if Config.cl_regions ~= false then
		local at = point()
		if at then stack = Regions.Stack(at) end
	end
	-- The first look is put on at once: nothing should be seen fading in
	-- from the place's own lighting as you join.
	local fade = firstApply and 0 or math.max(tonumber(Config.cl_region_fade) or 2, 0)
	firstApply = false
	applyLook(stack, fade)
	applySound(stack, fade)

	local name, region = Regions.Value(stack, "DisplayName")
	name = type(name) == "string" and name or ""
	-- For the debug HUD: the named region you are in, and how many you are in.
	State.regionName = name
	State.regionDepth = #stack
	State.regionOxygen = Regions.Value(stack, "World_Oxygen") ~= false
	State.regionTemperature = Regions.TemperatureOf(stack)   -- (Player/Heat)
	State.regionWind = { Regions.WindOf(stack) }             -- (Player/Wind)
	if name ~= lastName then
		lastName = name
		Regions.FireChanged(name, region)
	end
end

--=====================================================================
-- WEATHER ON TOP
--=====================================================================

local function overlayTarget(name)
	local obj = placesOwn(name)
	if obj then return obj end
	obj = makeTarget(name, "GlacierWeather")
	overlayMade[name] = obj
	return obj
end

-- `props` ({ Atmosphere = { Density = 0.8, Color = ... }, Clouds = {...} })
-- laid over what is there, each by its share of `shares` (0..1, by the same
-- names); nil, or nothing with a share, puts it all back.
-- Call it every frame while it changes: a region fading meanwhile is
-- covered again each time.
function RegionFX.Overlay(props, shares)
	local live = {}
	if type(props) == "table" and type(shares) == "table" then
		for targetName, set in pairs(props) do
			local share = math.clamp(tonumber(shares[targetName]) or 0, 0, 1)
			local obj = type(set) == "table" and share > 0 and overlayTarget(targetName) or nil
			if obj then
				local per = below[obj] or {}
				below[obj] = per
				live[obj] = live[obj] or {}
				for prop, value in pairs(set) do
					local okRead, cur = pcall(function() return obj[prop] end)
					if okRead then
						local b = per[prop]
						if not b then
							b = { value = cur }
							per[prop] = b
						elseif b.wrote == nil or not same(cur, b.wrote) then
							b.value = cur
						end
						local v = blend(b.value, value, share)
						pcall(function() obj[prop] = v end)
						b.wrote = obj[prop]
						live[obj][prop] = true
					end
				end
			end
		end
	end
	-- Let go of: back to what is under it.
	for obj, per in pairs(below) do
		for prop, b in pairs(per) do
			if not (live[obj] and live[obj][prop]) then
				if obj.Parent and b.wrote ~= nil and same(obj[prop], b.wrote) then
					pcall(function() obj[prop] = b.value end)
				end
				per[prop] = nil
			end
		end
		if next(per) == nil then below[obj] = nil end
	end
	-- The weather's own Atmosphere or Clouds, done with (and no region's).
	for name, obj in pairs(overlayMade) do
		if not below[obj] and not managed[obj] then
			obj:Destroy()
			overlayMade[name] = nil
		end
	end
end

function RegionFX.Init()
	if started then return end
	started = true
	Regions = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
	Fields = Regions.Fields
	local ok, power = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("Power", 10))
	Power = ok and power or nil
	RunService.Heartbeat:Connect(function()
		stepFades()
		stepAmbience()
	end)
	while true do
		local ok, err = pcall(update)
		if not ok then warn("[RegionFX] " .. tostring(err)) task.wait(2) end
		task.wait(STEP)
	end
end

-- Where you are, what each region in the stack is, and what it sets.
Config.Command("region_info", {
	args = {},
	help = "where your camera is: the region stack (top first) and what is taken from each",
	run = function(ctx)
		if not Regions then ctx.reply("regions are not running") return end
		local at = point()
		local stack = at and Regions.Stack(at) or {}
		local lines = { ("at %s"):format(at and ("%.0f %.0f %.0f"):format(at.X, at.Y, at.Z) or "?") }
		for i, region in ipairs(stack) do
			local label = region:GetAttribute("DisplayName")
			table.insert(lines, ("  %d. %s%s"):format(i, region:GetFullName(),
				(type(label) == "string" and label ~= "") and ('  "' .. label .. '"') or ""))
		end
		for _, group in ipairs(Fields.groups) do
			for _, field in ipairs(group.fields) do
				local v, from = Regions.Value(stack, field.attr)
				if v ~= nil then
					table.insert(lines, ("    %s = %s  (%s)"):format(field.attr, tostring(v), from.Name))
				end
			end
		end
		ctx.reply(table.concat(lines, "\n"))
	end,
})

return RegionFX
