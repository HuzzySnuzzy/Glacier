-- Script: LightingServer
-- Parent: Glacier1
--
-- Console control of Lighting. Server-side because Lighting is a replicated
-- service: set it here and every client gets it for free, with no remote of
-- our own and no chance of two players seeing different weather.
--
--   light                     what everything is set to now
--   light clocktime 6.5       set one property
--   light ambient 40 40 55    Color3 properties take r g b, 0-255
--   light_preset night        a whole look at once
--   light_reset               back to what the place was published with
--
-- ONE COMMAND, NOT TWENTY. Lighting has a few dozen properties across itself
-- and its effects; a command each would bury the console's autocomplete under
-- names nobody types twice. `light <property> <value>` reaches all of them and
-- reads the type off the property itself.

local Lighting          = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))

-- DEV TOOLS' REGION PREVIEW (plugin/RegionPreview) puts the regions' looks
-- on Lighting in Studio, and notes the place's own values first in
-- ServerStorage.GlacierLightingBase (by region field attribute). A place
-- played or saved with the preview on carries the note: the place's own
-- lighting is put back from it here -- before light_reset takes what the
-- place shipped with, and before any region looks -- and an Atmosphere, Sky
-- or Clouds it made for a region (GlacierRegionPreview) goes.
do
	local note = game:GetService("ServerStorage"):FindFirstChild("GlacierLightingBase")
	if note then
		local okF, fields = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("RegionFields", 5))
		if okF and type(fields) == "table" and type(fields.groups) == "table" then
			for _, group in ipairs(fields.groups) do
				local obj = group.target == "Lighting" and Lighting
					or (group.target == "Clouds" and workspace.Terrain or Lighting):FindFirstChildOfClass(group.target)
				if obj and obj:GetAttribute("GlacierRegionPreview") ~= true and type(group.fields) == "table" then
					for _, field in ipairs(group.fields) do
						local v = note:GetAttribute(field.attr)
						if v ~= nil then pcall(function() obj[field.prop] = v end) end
					end
				end
			end
		end
		note:Destroy()
	end
	for _, holder in ipairs({ Lighting, workspace.Terrain }) do
		for _, child in ipairs(holder:GetChildren()) do
			if child:GetAttribute("GlacierRegionPreview") == true then child:Destroy() end
		end
	end
end

--=====================================================================
-- WHAT MAY BE TOUCHED
--=====================================================================
-- An allow-list, not "anything on Lighting". Half the service is read-only or
-- deprecated, and a typo that lands on the wrong property is a confusing way
-- to spend an evening. Keys are what you type; the value is the real property
-- and, where it is not on Lighting itself, the effect class holding it.

local PROPERTIES = {
	-- time and sun
	clocktime      = { prop = "ClockTime" },
	timeofday      = { prop = "TimeOfDay" },
	latitude       = { prop = "GeographicLatitude" },

	-- light levels
	brightness     = { prop = "Brightness" },
	ambient        = { prop = "Ambient" },
	outdoorambient = { prop = "OutdoorAmbient" },
	exposure       = { prop = "ExposureCompensation" },
	envdiffuse     = { prop = "EnvironmentDiffuseScale" },
	envspecular    = { prop = "EnvironmentSpecularScale" },
	colorshift_top = { prop = "ColorShift_Top" },
	colorshift_bot = { prop = "ColorShift_Bottom" },

	-- shadows
	shadows        = { prop = "GlobalShadows" },
	shadowsoftness = { prop = "ShadowSoftness" },
	technology     = { prop = "Technology", readOnly = true },

	-- fog
	fogstart       = { prop = "FogStart" },
	fogend         = { prop = "FogEnd" },
	fogcolor       = { prop = "FogColor" },

	-- effects, created on demand so a place without them still works
	atmosphere_density = { prop = "Density",  effect = "Atmosphere" },
	atmosphere_offset  = { prop = "Offset",   effect = "Atmosphere" },
	atmosphere_haze    = { prop = "Haze",     effect = "Atmosphere" },
	atmosphere_glare   = { prop = "Glare",    effect = "Atmosphere" },
	atmosphere_color   = { prop = "Color",    effect = "Atmosphere" },
	atmosphere_decay   = { prop = "Decay",    effect = "Atmosphere" },
	bloom_intensity    = { prop = "Intensity", effect = "BloomEffect" },
	bloom_threshold    = { prop = "Threshold", effect = "BloomEffect" },
	bloom_size         = { prop = "Size",      effect = "BloomEffect" },
	blur               = { prop = "Size",      effect = "BlurEffect" },
	cc_brightness      = { prop = "Brightness", effect = "ColorCorrectionEffect" },
	cc_contrast        = { prop = "Contrast",   effect = "ColorCorrectionEffect" },
	cc_saturation      = { prop = "Saturation", effect = "ColorCorrectionEffect" },
	cc_tint            = { prop = "TintColor",  effect = "ColorCorrectionEffect" },
	sunrays_intensity  = { prop = "Intensity",  effect = "SunRaysEffect" },
	sunrays_spread     = { prop = "Spread",     effect = "SunRaysEffect" },
}

-- The values the place was published with, captured before anything is
-- changed. This is what light_reset restores -- not a hardcoded "default",
-- which would be someone else's idea of what this map should look like.
local shipped = {}

local function holderFor(entry, create)
	if not entry.effect then return Lighting end

	local found = Lighting:FindFirstChildOfClass(entry.effect)
	if found or not create then return found end

	local made = Instance.new(entry.effect)
	made.Parent = Lighting
	return made
end

local function readValue(entry)
	local holder = holderFor(entry, false)
	if not holder then return nil end
	local ok, value = pcall(function() return holder[entry.prop] end)
	return ok and value or nil
end

do
	for key, entry in pairs(PROPERTIES) do
		shipped[key] = readValue(entry)
	end
end

--=====================================================================
-- VALUES
--=====================================================================

-- Coerced to whatever the property already is, so the console can hand this
-- strings and Roblox still gets a Color3 where it wants one.
local function coerce(current, text)
	local wanted = typeof(current)

	if wanted == "number" then
		local n = tonumber(text)
		if not n then return nil, "expected a number" end
		return n

	elseif wanted == "boolean" then
		local lower = string.lower(text)
		if lower == "1" or lower == "true" then return true end
		if lower == "0" or lower == "false" then return false end
		return nil, "expected true or false"

	elseif wanted == "Color3" then
		-- r g b, 0-255, which is how anyone reads a colour off a palette.
		local r, g, b = string.match(text, "(%d+)[%s,]+(%d+)[%s,]+(%d+)")
		if not r then return nil, "expected three numbers, 0-255" end
		return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))

	elseif wanted == "string" then
		return text

	elseif wanted == "EnumItem" then
		return nil, "not settable from the console"
	end

	return nil, ("cannot set a %s"):format(wanted)
end

local function show(value)
	if typeof(value) == "Color3" then
		return ("%d %d %d"):format(
			math.floor(value.R * 255 + 0.5),
			math.floor(value.G * 255 + 0.5),
			math.floor(value.B * 255 + 0.5))
	end
	return tostring(value)
end

-- Returns ok, applied | reason.
local function setProperty(key, text)
	local entry = PROPERTIES[key]
	if not entry then return false, ("no lighting property '%s'"):format(tostring(key)) end
	if entry.readOnly then return false, ("'%s' is read-only"):format(key) end

	local holder = holderFor(entry, true)
	if not holder then return false, ("could not create a %s"):format(tostring(entry.effect)) end

	local current = holder[entry.prop]
	local value, why = coerce(current, text)
	if value == nil then return false, ("%s: %s"):format(key, why) end

	local ok, err = pcall(function() holder[entry.prop] = value end)
	if not ok then return false, tostring(err) end

	return true, value
end

--=====================================================================
-- PRESETS
--=====================================================================
-- Whole looks rather than a property at a time, because that is how anyone
-- actually uses this: you want "night", not eleven numbers.

-- REALISTIC, for Future lighting (the place's Technology, default.project.
-- json): sunlight and moonlight that cast real shadows, a dim indoor ambient
-- so rooms are lit by their lights, an Atmosphere for the air (haze and the
-- colour of the distance -- Fog is ignored once there is one), and a light
-- grade (bloom, contrast, a warm or cold tint, sun rays). Each time of day
-- sets the whole look, so going from one to another leaves nothing behind.
local PRESETS = {
	day = {
		clocktime = "14", brightness = "3", ambient = "25 25 28", outdoorambient = "120 125 135",
		exposure = "0", envdiffuse = "1", envspecular = "1", shadowsoftness = "0.15",
		atmosphere_density = "0.32", atmosphere_offset = "0.25", atmosphere_color = "199 203 214",
		atmosphere_decay = "106 115 128", atmosphere_glare = "0.1", atmosphere_haze = "1.2",
		bloom_intensity = "0.6", bloom_threshold = "1.6", bloom_size = "24",
		cc_brightness = "0", cc_contrast = "0.08", cc_saturation = "0.06", cc_tint = "255 250 244",
		sunrays_intensity = "0.02", sunrays_spread = "0.35",
	},
	dawn = {
		clocktime = "6.3", brightness = "2", ambient = "22 22 28", outdoorambient = "105 100 115",
		exposure = "0.1", envdiffuse = "1", envspecular = "1", shadowsoftness = "0.2",
		atmosphere_density = "0.36", atmosphere_offset = "0.2", atmosphere_color = "210 190 200",
		atmosphere_decay = "110 100 130", atmosphere_glare = "0.4", atmosphere_haze = "1.6",
		bloom_intensity = "0.7", bloom_threshold = "1.5", bloom_size = "28",
		cc_brightness = "0", cc_contrast = "0.08", cc_saturation = "0.04", cc_tint = "250 240 240",
		sunrays_intensity = "0.05", sunrays_spread = "0.4",
	},
	dusk = {
		clocktime = "17.8", brightness = "2.2", ambient = "25 20 22", outdoorambient = "120 95 85",
		exposure = "0.1", envdiffuse = "1", envspecular = "1", shadowsoftness = "0.2",
		atmosphere_density = "0.38", atmosphere_offset = "0.2", atmosphere_color = "230 180 150",
		atmosphere_decay = "120 80 90", atmosphere_glare = "0.6", atmosphere_haze = "1.8",
		bloom_intensity = "0.8", bloom_threshold = "1.4", bloom_size = "30",
		cc_brightness = "0", cc_contrast = "0.1", cc_saturation = "0.08", cc_tint = "255 235 215",
		sunrays_intensity = "0.06", sunrays_spread = "0.45",
	},
	night = {
		clocktime = "0", brightness = "0.4", ambient = "8 9 14", outdoorambient = "28 32 45",
		exposure = "0.3", envdiffuse = "1", envspecular = "1", shadowsoftness = "0.3",
		atmosphere_density = "0.35", atmosphere_offset = "0.25", atmosphere_color = "40 46 60",
		atmosphere_decay = "12 14 22", atmosphere_glare = "0", atmosphere_haze = "0.6",
		bloom_intensity = "0.9", bloom_threshold = "1.2", bloom_size = "24",
		cc_brightness = "0", cc_contrast = "0.12", cc_saturation = "-0.15", cc_tint = "215 225 255",
		sunrays_intensity = "0", sunrays_spread = "0.35",
	},
	-- Weather and the rest: changes on top of whatever time it is.
	foggy = {
		atmosphere_density = "0.6", atmosphere_offset = "0", atmosphere_haze = "3",
		atmosphere_color = "170 175 180", atmosphere_decay = "150 155 160", atmosphere_glare = "0",
		brightness = "1.6", outdoorambient = "130 132 136", sunrays_intensity = "0", cc_saturation = "-0.1",
	},
	clear = {
		atmosphere_density = "0.25", atmosphere_haze = "0.5", blur = "0", fogstart = "0", fogend = "100000",
	},
	dark = {
		clocktime = "0", brightness = "0", outdoorambient = "0 0 0", ambient = "0 0 0", exposure = "0",
		atmosphere_color = "0 0 0", atmosphere_decay = "0 0 0", atmosphere_haze = "0", sunrays_intensity = "0",
	},
}

local function presetNames()
	local out = {}
	for name in pairs(PRESETS) do table.insert(out, name) end
	table.sort(out)
	return table.concat(out, ", ")
end

-- The looks there are, for screens that list them (the mod menu).
pcall(function() ReplicatedStorage:SetAttribute("GlacierLightPresets", (presetNames():gsub(" ", ""))) end)

--=====================================================================
-- COMMANDS
--=====================================================================
-- REPLICATED, so a client console forwards them here rather than trying to
-- set Lighting locally -- which would work for exactly one player and then be
-- overwritten by the next replication.

local FLAG = Config.FCVAR.REPLICATED

local function reply(ctx, text)
	if ctx and type(ctx.reply) == "function" then ctx.reply(text) else print(text) end
end

Config.Command("light", {
	args = { "string?", "rest?" },
	flag = FLAG,
	help = "show or set a lighting property: light clocktime 6.5 | light ambient 40 40 55",
	run = function(ctx, key, value)
		if not key then
			local keys = {}
			for name in pairs(PROPERTIES) do table.insert(keys, name) end
			table.sort(keys)

			local lines = {}
			for _, name in ipairs(keys) do
				local current = readValue(PROPERTIES[name])
				table.insert(lines, ("%-20s %s"):format(name,
					current ~= nil and show(current) or "-"))
			end
			reply(ctx, table.concat(lines, "\n"))
			return true
		end

		key = string.lower(key)
		-- The nearest property name: `light clock 6` is clocktime.
		key = Config.Match(key, PROPERTIES, "lighting property") or key

		if not value then
			local entry = PROPERTIES[key]
			if not entry then return false, ("no lighting property '%s'"):format(key) end
			local current = readValue(entry)
			reply(ctx, ("%s = %s"):format(key, current ~= nil and show(current) or "-"))
			return true
		end

		local ok, result = setProperty(key, value)
		if not ok then return false, result end

		reply(ctx, ("[light] %s = %s"):format(key, show(result)))
		return true
	end,
})

-- A whole look, over `fade` seconds (0: at once). Numbers and colours ease
-- there; the clock goes FORWARD to its hour (the short or the long way round,
-- never back through the afternoon); anything else is set at the start.
-- Returns ok, and the properties that could not be set.
local clockTween = nil
local function applyPreset(name, fade)
	local preset = type(name) == "string" and PRESETS[string.lower(name)]
	if not preset then return false, { ("no preset '%s' (have: %s)"):format(tostring(name), presetNames()) } end
	fade = math.max(tonumber(fade) or 0, 0)
	local info = TweenInfo.new(fade, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local failures = {}
	for key, text in pairs(preset) do
		local entry = PROPERTIES[key]
		local holder = entry and not entry.readOnly and holderFor(entry, true)
		if not holder then
			table.insert(failures, ("%s: not settable"):format(key))
		else
			local current = holder[entry.prop]
			local value, why = coerce(current, text)
			if value == nil then
				table.insert(failures, ("%s: %s"):format(key, tostring(why)))
			elseif fade > 0 and key == "clocktime" then
				if clockTween then clockTween:Cancel() end
				local start = Lighting.ClockTime
				local ahead = (value - start) % 24
				local t = Instance.new("NumberValue")
				t.Changed:Connect(function(v) Lighting.ClockTime = (start + v) % 24 end)
				clockTween = TweenService:Create(t, info, { Value = ahead })
				clockTween.Completed:Connect(function() t:Destroy() end)
				clockTween:Play()
			elseif fade > 0 and (type(value) == "number" or typeof(value) == "Color3") then
				local ok = pcall(function()
					TweenService:Create(holder, info, { [entry.prop] = value }):Play()
				end)
				if not ok then table.insert(failures, key .. ": could not ease it") end
			else
				local ok, err = pcall(function() holder[entry.prop] = value end)
				if not ok then table.insert(failures, ("%s: %s"):format(key, tostring(err))) end
			end
		end
	end
	return #failures == 0, failures
end

-- For other scripts: Glacier.LightPreset(name, fade) (the dev map's moon
-- and sun, a pack's day cycle).
Registry.Lighting = {
	Preset = applyPreset,
	Presets = function()
		local out = {}
		for name in pairs(PRESETS) do table.insert(out, name) end
		table.sort(out)
		return out
	end,
}

Config.Command("light_preset", {
	args = { "string?", "number?" },
	flag = FLAG,
	help = "apply a whole look, eased over N seconds if given: light_preset dusk 5 -- " .. presetNames(),
	run = function(ctx, name, fade)
		if not name then
			reply(ctx, "[light] presets: " .. presetNames())
			return true
		end

		name = Config.Match(name, PRESETS, "preset") or name
		if not PRESETS[string.lower(name)] then
			return false, ("no preset '%s' (have: %s)"):format(name, presetNames())
		end
		local _, failures = applyPreset(name, fade)
		reply(ctx, ("[light] %s%s%s"):format(string.lower(name),
			(tonumber(fade) or 0) > 0 and (" over %gs"):format(fade) or "",
			#failures > 0 and ("  (" .. table.concat(failures, "; ") .. ")") or ""))
		return true
	end,
})

Config.Command("light_reset", {
	args = {},
	flag = FLAG,
	help = "restore the lighting the place was published with",
	run = function(ctx)
		local n = 0
		for key, value in pairs(shipped) do
			local entry = PROPERTIES[key]
			if value ~= nil and not entry.readOnly then
				local holder = holderFor(entry, false)
				if holder and pcall(function() holder[entry.prop] = value end) then
					n += 1
				end
			end
		end
		reply(ctx, ("[light] restored %d propert%s"):format(n, n == 1 and "y" or "ies"))
		return true
	end,
})
