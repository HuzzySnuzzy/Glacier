-- ModuleScript: Hooks
--
-- THE HOOKS TAB: sections that packs add to Dev Tools themselves. A pack
-- with a DevTools ModuleScript (ServerStorage.Packs.<pack>.DevTools) gets
-- its own part of this tab, drawn by its own code -- the Zombies pack's
-- Mystery Crate, Upgrader, power-ups and icons, for one. A pack that is not
-- here adds nothing, so what you see is what is installed in this place.
--
-- A DevTools module returns:
--
--   {
--     Title = "Zombies",                 -- optional: the pack's name otherwise
--     Render = function(body, ctx) end,  -- adds its sections to body
--   }
--
-- and Render gets, in ctx:
--
--   pack          the pack (ServerStorage.Packs.<name>)
--   module        its DevTools ModuleScript (the one in the place)
--   plugin        the plugin (OpenScript, GetMouse, settings, ...)
--   setStatus(text, isError)   the line at the foot of Dev Tools
--   rebuild()     draw the tab again (after a change)
--   UI, History, Registry, Maps, ScenePreview, SoundWriter   Dev Tools'
--                 own kits: widgets, one-Ctrl+Z changes, the packs' tags and
--                 definitions, the map being edited, the preview in the
--                 3D view's corner (owner "hooks"), and hearing a sound id
--                 (SoundWriter.Preview(id, onResult, volume))
--
-- The plugin runs a COPY of the module, required again only when its code
-- (or a module inside it) changes -- so what a section is in the middle of
-- editing survives the tab redrawing after every click. It runs in Studio
-- only, with the plugin's rights: a pack is code, so only install packs you
-- trust. The game never runs it (PackServer leaves DevTools where it is).
--
-- Plain Lua 5.1, as the plugin is; a DevTools module is best written that
-- way too, for tools/check_place.py.

local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local Registry = require(script.Parent.Registry)
local Maps = require(script.Parent.Maps)
local ScenePreview = require(script.Parent.ScenePreview)
local SoundWriter = require(script.Parent.SoundWriter)

local Hooks = {}

local plugin

function Hooks.Init(p)
	plugin = p
end

local TEMPLATE = [[
-- ModuleScript: %s/DevTools
--
-- This pack's own sections on Glacier Dev Tools' Hooks tab. Studio runs it
-- (the plugin requires a copy); the game never does. ctx carries the pack,
-- the plugin, setStatus, rebuild, and Dev Tools' kits (UI, History,
-- Registry, Maps, ScenePreview) -- see the plugin's Hooks module.

local state = { clicks = 0 }   -- kept while the tab redraws

return {
	Render = function(body, ctx)
		local UI = ctx.UI
		local sec = UI.Section(body, ctx.pack.Name .. ": tools", true)
		UI.Label(sec, "Sections of your own go here.", { small = true, dim = true })
		local row = UI.Row(sec)
		UI.Button(row, "Click me", function()
			state.clicks = state.clicks + 1
			ctx.setStatus(("Clicked %%d times"):format(state.clicks))
			ctx.rebuild()
		end, { width = 110 })
	end,
}
]]

--=====================================================================
-- LOADING
--=====================================================================

-- [module] = { key = its code, hooks = table, error = text, copy = Instance }
-- (Held strongly: a weak key on an Instance can go while the Instance is
-- still there, and with it what a pack's section was editing.)
local cache = {}

-- Its code and every module inside it, so a change anywhere loads it again.
local function codeKey(module)
	local parts = {}
	local ok = pcall(function()
		table.insert(parts, module.Source)
		for _, d in ipairs(module:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then
				table.insert(parts, d:GetFullName() .. "\0" .. d.Source)
			end
		end
	end)
	return ok and table.concat(parts, "\1") or tostring(os.clock())
end

local function load(module)
	local key = codeKey(module)
	local hit = cache[module]
	if hit and hit.key == key then return hit.hooks, hit.error end
	if hit and hit.copy then pcall(function() hit.copy:Destroy() end) end
	local copy = module:Clone()
	local ok, result = pcall(require, copy)
	local entry = { key = key, copy = copy }
	if not ok then
		entry.error = tostring(result)
	elseif type(result) ~= "table" or type(result.Render) ~= "function" then
		entry.error = "it should return a table with a Render function"
	else
		entry.hooks = result
	end
	cache[module] = entry
	return entry.hooks, entry.error
end

local function packs()
	local out = {}
	local folder = ServerStorage:FindFirstChild("Packs")
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("Folder") or child:IsA("Model") then table.insert(out, child) end
		end
	end
	table.sort(out, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
	return out
end

local function devToolsOf(pack)
	local m = pack:FindFirstChild("DevTools")
	if m and m:IsA("ModuleScript") then return m end
	return nil
end

-- A pack's name, big, over its sections.
local function banner(body, text, sub)
	local row = UI.Row(body, 34)
	row.BackgroundTransparency = 0
	row.BackgroundColor3 = UI.Color("Titlebar")
	row.BorderSizePixel = 0
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = row
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(0.6, 0, 1, 0)
	title.LayoutOrder = 1
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 20
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = UI.Color("BrightText")
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = string.upper(text)
	title.Parent = row
	local s = Instance.new("TextLabel")
	s.BackgroundTransparency = 1
	s.Size = UDim2.new(0.4, -6, 1, 0)
	s.LayoutOrder = 2
	s.Font = Enum.Font.SourceSans
	s.TextSize = 13
	s.TextXAlignment = Enum.TextXAlignment.Right
	s.TextColor3 = UI.Color("DimmedText")
	s.TextTruncate = Enum.TextTruncate.AtEnd
	s.Text = sub or ""
	s.Parent = row
end

local function addTemplate(pack, ctx)
	local made = nil
	local ok, why = History.Record("Glacier: DevTools for " .. pack.Name, function()
		local m = Instance.new("ModuleScript")
		m.Name = "DevTools"
		m.Source = string.format(TEMPLATE, pack.Name)
		m.Parent = pack
		made = m
	end)
	if ok and made then
		Selection:Set({ made })
		pcall(function() plugin:OpenScript(made) end)
		ctx.setStatus("Gave " .. pack.Name .. " a DevTools module -- its sections show on this tab")
	else
		ctx.setStatus("Could not add it: " .. tostring(why), true)
	end
	ctx.rebuild()
end

--=====================================================================
-- THE TAB
--=====================================================================

function Hooks.Render(body, ctx)
	local top = UI.Row(body)
	UI.Button(top, "Reload hooks", function()
		for m, entry in pairs(cache) do
			if entry.copy then pcall(function() entry.copy:Destroy() end) end
			cache[m] = nil
		end
		ctx.setStatus("Ran every pack's DevTools again")
		ctx.rebuild()
	end, { width = 120 })
	UI.Label(body, "What the packs in this place add to Dev Tools (each pack's DevTools module). A pack that is not installed here adds nothing.", { small = true, dim = true })

	-- A DevTools module gone from the place is forgotten.
	for m, entry in pairs(cache) do
		if not m.Parent then
			if entry.copy then pcall(function() entry.copy:Destroy() end) end
			cache[m] = nil
		end
	end

	local without = {}
	local shown = 0
	for _, pack in ipairs(packs()) do
		local module = devToolsOf(pack)
		if not module then
			table.insert(without, pack)
		else
			shown = shown + 1
			local hooks, err = load(module)
			local title = (hooks and type(hooks.Title) == "string" and hooks.Title ~= "") and hooks.Title or pack.Name
			banner(body, title, "from " .. pack.Name)
			if hooks then
				local kit = {
					pack = pack,
					module = module,
					plugin = plugin,
					setStatus = ctx.setStatus,
					rebuild = ctx.rebuild,
					UI = UI,
					History = History,
					Registry = Registry,
					Maps = Maps,
					ScenePreview = ScenePreview,
					SoundWriter = SoundWriter,
				}
				local ok, why = pcall(hooks.Render, body, kit)
				if not ok then
					UI.Label(body, pack.Name .. "'s DevTools stopped with an error: " .. tostring(why), { small = true, color = "ErrorText" })
				end
			else
				UI.Label(body, pack.Name .. "'s DevTools did not load: " .. tostring(err), { small = true, color = "ErrorText" })
				local row = UI.Row(body)
				UI.Button(row, "Open it", function()
					pcall(function() plugin:OpenScript(module) end)
				end, { width = 90 })
			end
		end
	end

	if shown == 0 then
		UI.Label(body, "No pack here has any. Install one that does (the Zombies pack, from the Packs tab), or give one of yours a DevTools module below.", { small = true, dim = true })
	end
	if #without > 0 then
		local sec = UI.Section(body, "Add hooks to a pack", true)
		UI.Label(sec, "A DevTools ModuleScript in a pack draws that pack's own sections here: a Render function given the pack and Dev Tools' widget kit. Studio only; the game leaves it alone.", { small = true, dim = true })
		for _, pack in ipairs(without) do
			local row = UI.Row(sec)
			UI.Label(row, pack.Name, { width = UDim.new(0, 170) })
			UI.Button(row, "Add DevTools", function() addTemplate(pack, ctx) end, { width = 110 })
		end
	end
end

-- Leaving the tab: what a pack put in the 3D view's corner comes down, and
-- each pack's own Leave runs (what it left in the world, like markers).
function Hooks.Leave()
	pcall(function() ScenePreview.Hide("hooks") end)
	for _, entry in pairs(cache) do
		if entry.hooks and type(entry.hooks.Leave) == "function" then pcall(entry.hooks.Leave) end
	end
end

return Hooks
