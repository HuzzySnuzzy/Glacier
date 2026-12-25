-- ModuleScript: RegionPreview
--
-- WHAT THE REGIONS LOOK LIKE, IN STUDIO. While a map is open (Maps tab) --
-- or any region is in Workspace -- the region stack where the Studio
-- camera is goes onto Lighting, its Atmosphere and its Sky, as the game's
-- Player/RegionFX puts it on in play: the rooms the camera is in, the
-- highest Priority (then the smallest) first, then the map's default region
-- under them (the open map's own before any other), then the engine's
-- (ReplicatedStorage.GlacierContent.DefaultRegion). Numbers and colours fade over a moment,
-- ClockTime the short way round; switches and sky textures change at once.
-- So flying the camera through the map shows each place as it will look.
-- (Ambience isn't played, and no power is out in Studio.)
--
-- THE PLACE'S OWN LIGHTING IS KEPT. Before a property is first changed,
-- its own value is written down in ServerStorage.GlacierLightingBase (under
-- the field's attribute name), and an Atmosphere or Sky made for a region
-- carries the GlacierRegionPreview attribute. Closing the map, turning the
-- preview off or unloading the plugin puts every value back and removes
-- what was made. A place saved, or Play pressed, with the preview on keeps
-- the note -- and the game puts the place's own lighting back from it as it
-- starts (MapServer), so nothing of the preview is ever the place's.
--
-- CHANGING LIGHTING BY HAND while it is on: a property you change is left
-- as you set it (so a region's Capture takes what you see) until the camera
-- goes where something else is wanted. Turn the preview off to change the
-- place's own lighting: it is put back when the preview stops.
--
-- Lua 5.1 subset (see init.server).

local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Maps = require(script.Parent.Maps)
local Regions = require(script.Parent.Regions)

local RegionPreview = {}

-- Also read by MapServer (Glacier1/MapServer.server.luau). Keep in step.
RegionPreview.STASH = "GlacierLightingBase"
RegionPreview.MADE = "GlacierRegionPreview"

local SETTING = "GlacierDevTools_regionPreview"
local STEP = 0.15   -- seconds between looks at where the camera is
local FADE = 0.6    -- seconds a number or colour takes to change

local plugin = nil
local enabled = true
local conn = nil
local since = 0

-- [field attr] = { obj, prop, base, from, to, t0, fade, done, release,
--                  kind, clock, lastWrite, touched, touchedGoal }
local held = {}
local made = {}     -- [class name] = the Atmosphere / Sky made for a region
local nameHere = ""

--=====================================================================
-- VALUES
--=====================================================================

local function isSet(v)
	if v == nil then return false end
	if type(v) == "string" and string.match(v, "^%s*$") then return false end
	return true
end

-- An id as the game reads it (ReplicatedStorage.GlacierModules.AssetId.Resolve).
local function content(v)
	if type(v) == "number" then
		if not (v > 0) then return nil end
		return "rbxassetid://" .. string.format("%d", math.floor(v))
	end
	if type(v) ~= "string" then return nil end
	local t = string.match(v, "^%s*(.-)%s*$")
	if t == "" then return nil end
	if string.match(t, "^rbxassetid://%d+$") or string.match(t, "^rbxasset://") then return t end
	local bare = string.match(t, "^(%d+)$")
	if bare then return "rbxassetid://" .. bare end
	local fromUrl = string.match(t, "roblox%.com/library/(%d+)") or string.match(t, "[?&]id=(%d+)")
	if fromUrl then return "rbxassetid://" .. fromUrl end
	if string.match(t, "^https?://") then return t end
	return nil
end

local function convert(field, raw)
	local t = field.type
	if t == "number" then return tonumber(raw) end
	if t == "Color3" then
		if typeof(raw) == "Color3" then return raw end
		return nil
	end
	if t == "boolean" then
		if type(raw) == "boolean" then return raw end
		return nil
	end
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

local function read(obj, prop)
	local ok, v = pcall(function() return obj[prop] end)
	if ok then return v end
	return nil
end

local function write(e, value)
	pcall(function() e.obj[e.prop] = value end)
	e.lastWrite = read(e.obj, e.prop)
end

--=====================================================================
-- THE NOTE OF THE PLACE'S OWN
--=====================================================================

local function stash(create)
	local s = ServerStorage:FindFirstChild(RegionPreview.STASH)
	if not s and create then
		s = Instance.new("Configuration")
		s.Name = RegionPreview.STASH
		s.Parent = ServerStorage
	end
	return s
end

local function remember(attr, value)
	local s = stash(true)
	if s:GetAttribute(attr) == nil then
		pcall(function() s:SetAttribute(attr, value) end)
	end
end

local function forget(attr)
	local s = stash(false)
	if s then s:SetAttribute(attr, nil) end
end

local function isMade(obj)
	return obj ~= Lighting and obj:GetAttribute(RegionPreview.MADE) == true
end

-- Lighting, or its Atmosphere / Sky, or Terrain's Clouds (made, marked, when
-- there is none).
local function targetOf(name, create)
	if name == "Lighting" then return Lighting end
	local home = name == "Clouds" and workspace.Terrain or Lighting
	local obj = home:FindFirstChildOfClass(name)
	if obj or not create then return obj end
	local ok, inst = pcall(function() return Instance.new(name) end)
	if not ok then return nil end
	inst.Name = "GlacierRegion" .. name
	if inst:IsA("Atmosphere") then
		-- From nothing: no atmosphere at all, faded in.
		inst.Density, inst.Offset, inst.Haze, inst.Glare = 0, 0, 0, 0
	elseif inst:IsA("Clouds") then
		inst.Cover, inst.Density = 0, 0
	end
	inst:SetAttribute(RegionPreview.MADE, true)
	inst.Parent = home
	made[name] = inst
	stash(true)
	return inst
end

-- The place's own values back from a note (one left by a save or a crash
-- too), and whatever was made for a region taken out.
local function restoreNote()
	local s = stash(false)
	local F = Regions.Fields()
	if s then
		for _, group in ipairs(F.groups) do
			if not group.world and group.target ~= "Ambience" then
				local obj = targetOf(group.target, false)
				if obj and not isMade(obj) then
					for _, field in ipairs(group.fields) do
						local v = s:GetAttribute(field.attr)
						if v ~= nil then pcall(function() obj[field.prop] = v end) end
					end
				end
			end
		end
		s:Destroy()
	end
	for _, home in ipairs({ Lighting, workspace.Terrain }) do
		for _, child in ipairs(home:GetChildren()) do
			if child:GetAttribute(RegionPreview.MADE) == true then child:Destroy() end
		end
	end
	made = {}
end

--=====================================================================
-- THE STACK WHERE THE CAMERA IS
--=====================================================================

local function volume(region)
	local lo, hi = Regions.Bounds(region)
	if not lo then return math.huge end
	local s = hi - lo
	return s.X * s.Y * s.Z
end

local function stackAt(point)
	local boxes, defaults = {}, {}
	local open = Maps.Current()
	for _, region in ipairs(Regions.List()) do
		if Regions.IsDefault(region) then
			if open and region:IsDescendantOf(open) then
				table.insert(defaults, 1, region)
			else
				table.insert(defaults, region)
			end
		else
			local lo, hi = Regions.Bounds(region)
			if lo and point.X >= lo.X and point.X <= hi.X and point.Y >= lo.Y and point.Y <= hi.Y
				and point.Z >= lo.Z and point.Z <= hi.Z then
				table.insert(boxes, region)
			end
		end
	end
	table.sort(boxes, function(a, b)
		local pa, pb = tonumber(a:GetAttribute("Priority")) or 0, tonumber(b:GetAttribute("Priority")) or 0
		if pa ~= pb then return pa > pb end
		return volume(a) < volume(b)
	end)
	for _, d in ipairs(defaults) do table.insert(boxes, d) end
	local engine = Regions.EngineDefault()
	if engine then table.insert(boxes, engine) end
	return boxes
end

local function valueOf(stack, attr)
	for _, region in ipairs(stack) do
		local v = region:GetAttribute(attr)
		if isSet(v) then return v end
	end
	return nil
end

--=====================================================================
-- PUTTING IT ON
--=====================================================================

local function instant(kind)
	return kind == "boolean" or kind == "content" or kind == "string"
end

local function setGoal(e, goal, release)
	if e.touched then
		-- Changed by hand: left as it is until something else is wanted.
		if same(goal, e.touchedGoal) then return end
		e.touched = nil
	end
	e.release = release
	if same(goal, e.to) and (not e.done or same(read(e.obj, e.prop), goal)) then return end
	e.from = read(e.obj, e.prop)
	e.to = goal
	e.t0 = os.clock()
	if instant(e.kind) then e.fade = 0 else e.fade = FADE end
	e.done = false
end

local function apply(stack)
	local F = Regions.Fields()
	for _, group in ipairs(F.groups) do
		if not group.world and group.target ~= "Ambience" then
			for _, field in ipairs(group.fields) do
				local raw = valueOf(stack, field.attr)
				local want = nil
				if raw ~= nil then want = convert(field, raw) end
				local e = held[field.attr]
				if want ~= nil then
					local obj = targetOf(group.target, true)
					if obj and (not e or e.obj ~= obj) then
						local cur = read(obj, field.prop)
						if cur ~= nil then
							if not isMade(obj) then remember(field.attr, cur) end
							e = { obj = obj, prop = field.prop, base = cur, from = cur, to = cur, t0 = 0,
								fade = 0, done = true, kind = field.type, clock = field.prop == "ClockTime",
								lastWrite = cur }
							held[field.attr] = e
						else
							e = nil
						end
					end
					if e then setGoal(e, want, false) end
				elseif e then
					setGoal(e, e.base, true)
				end
			end
		end
	end
	local name = valueOf(stack, "DisplayName")
	if type(name) == "string" then nameHere = name else nameHere = "" end
end

-- Each frame: fades a step on; a hand change noticed; what is done let go.
local function stepFades()
	local t = os.clock()
	for attr, e in pairs(held) do
		if e.obj.Parent == nil then
			held[attr] = nil
		elseif not same(read(e.obj, e.prop), e.lastWrite) then
			e.touched = true
			e.touchedGoal = e.to
			e.done = true
			e.lastWrite = read(e.obj, e.prop)
		elseif not e.done then
			local a = 1
			if e.fade > 0 then a = math.min(math.max((t - e.t0) / e.fade, 0), 1) end
			write(e, lerp(e, e.from, e.to, a * a * (3 - 2 * a)))
			if a >= 1 then
				e.done = true
				if e.release then
					held[attr] = nil
					forget(attr)
				end
			end
		end
	end
	-- An Atmosphere or Sky made for a region that nothing holds now.
	for name, obj in pairs(made) do
		local used = false
		for _, e in pairs(held) do
			if e.obj == obj then used = true end
		end
		if not used then
			obj:Destroy()
			made[name] = nil
		end
	end
end

--=====================================================================
-- ON AND OFF
--=====================================================================

-- Everything put back as the place has it, at once.
function RegionPreview.Stop()
	for _, e in pairs(held) do
		if e.obj.Parent and not isMade(e.obj) then
			pcall(function() e.obj[e.prop] = e.base end)
		end
	end
	held = {}
	nameHere = ""
	restoreNote()
end

local function wanted()
	if not enabled or RunService:IsRunning() then return false end
	if Maps.Current() then return true end
	return #Regions.List() > 0
end

local function tick()
	if not wanted() then
		if next(held) ~= nil or stash(false) or next(made) ~= nil then RegionPreview.Stop() end
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then return end
	apply(stackAt(cam.CFrame.Position))
end

function RegionPreview.Init(p)
	plugin = p
	local ok, saved = pcall(function() return plugin:GetSetting(SETTING) end)
	if ok and saved == false then enabled = false end
	-- A note left behind (Studio closed or saved mid-preview): the place's
	-- own lighting back first.
	restoreNote()
	if conn then conn:Disconnect() end
	conn = RunService.Heartbeat:Connect(function(dt)
		local okStep, err = pcall(stepFades)
		if not okStep then warn("[Glacier Dev Tools] region preview: " .. tostring(err)) end
		since = since + dt
		if since >= STEP then
			since = 0
			local okTick, err2 = pcall(tick)
			if not okTick then warn("[Glacier Dev Tools] region preview: " .. tostring(err2)) end
		end
	end)
end

function RegionPreview.Unload()
	if conn then conn:Disconnect() end
	conn = nil
	RegionPreview.Stop()
end

function RegionPreview.Enabled()
	return enabled
end

function RegionPreview.SetEnabled(on)
	enabled = on == true
	pcall(function() plugin:SetSetting(SETTING, enabled) end)
	if not enabled then RegionPreview.Stop() end
end

-- The named region where the camera is ("" when none), while it runs.
function RegionPreview.NameHere()
	return nameHere
end

return RegionPreview
