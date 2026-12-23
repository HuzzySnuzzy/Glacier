-- ModuleScript: Player/ClassMenu
--
-- YOUR CLASSES (GlacierModules.Loadouts; LoadoutServer keeps them): the five
-- kits you go in with, looked at, chosen and changed. One screen of its own,
-- in the look of the menu it is opened over -- the main menu, Zombies'
-- lobby, a pack's -- which leaves its background up behind it:
--
--   Glacier.OpenClasses(theme)   theme.look: "glacier" or "zombies" (colours)
--   Glacier.ClassesOpen()        so the menu under it can hide its own lines
--
-- The numbers on a gun's card are the gun's own (after sv_ balance), and the
-- gun on it is dressed as you have it in the gunsmith. A change is sent as
-- it is made, and is what you have from the next time a mode gives you a
-- class: your next spawn in multiplayer, the next game in Zombies.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Config       = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local OnlyFor      = require(Modules:WaitForChild("OnlyFor"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local Loadouts     = require(Modules:WaitForChild("Loadouts"))
local MenuScreen   = require(Modules:WaitForChild("MenuScreen"))
local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local GunLevels    = require(script.Parent:WaitForChild("GunLevels"))

local ClassMenu = {}
ClassMenu.Changed = Instance.new("BindableEvent")   -- your classes, or the one chosen

local plr = Players.LocalPlayer

local mine = Loadouts.Clean(nil)   -- { list, at }
local presets = {}                 -- your guns as the gunsmith has them
local remote, smithRemote = nil, nil
local screen = nil
local theme = nil

local function upper(s) return string.upper(tostring(s or "")) end

local function send(...)
	if remote then remote:FireServer(...) end
end

--=====================================================================
-- WHAT THERE IS
--=====================================================================

-- What there is to pick from here; made again when it is a second old.
local stock, stockAt = nil, -math.huge
local function available()
	if stock and os.clock() - stockAt < 1 then return stock end
	local banned = Loadouts.Banned(Config.sv_class_banned)
	stock = Loadouts.Available(ItemRegistry.All(), function(class, stats)
		return banned[string.lower(class)] == true or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats)
	end)
	stockAt = os.clock()
	return stock
end

local function nameOf(class)
	if class == nil then return "None" end
	local stats = ItemRegistry.Stats(class)
	local shown = type(stats) == "table" and type(stats.name) == "string" and stats.name ~= "" and stats.name or class
	return (string.gsub(shown, "_", " "))
end

local function round(v, places)
	local k = 10 ^ (places or 0)
	local n = math.floor(v * k + 0.5) / k
	return n == math.floor(n) and tostring(math.floor(n)) or tostring(n)
end

-- The gun, blade or grenade's own card.
local function itemCard(class)
	if not class then return { title = "NOTHING", lines = { { "Nothing goes here." } } } end
	local s = ItemRegistry.Stats(class)
	if type(s) ~= "table" then return { title = upper(nameOf(class)) } end
	local lines = {}
	local function line(label, value) table.insert(lines, { label, value }) end
	local damage, rate = tonumber(s.damage), tonumber(s.fireRate)
	if type(s.throwable) == "table" then
		if type(s.description) == "string" and s.description ~= "" then table.insert(lines, { s.description }) end
	else
		if damage and damage > 0 then
			local pellets = tonumber(s.pellets) or 1
			line("Damage", pellets > 1 and ("%s x %d"):format(round(damage, 1), pellets) or round(damage, 1))
		end
		if rate then line(s.slot == "melee" and "Swings a minute" or "Rounds a minute", round(rate)) end
		if tonumber(s.magSize) and s.magSize < math.huge then
			local reserve = tonumber(s.maxReserve)
			line("Magazine", round(s.magSize) .. (reserve and reserve < math.huge and (" / " .. round(reserve)) or ""))
		end
		if tonumber(s.reloadTime) and s.reloadTime > 0 then line("Reload", round(s.reloadTime, 1) .. " s") end
		if s.slot ~= "melee" and rate then line("Fire", s.isAuto and "Automatic" or "One a click") end
		if tonumber(s.maxPlayerSpeed) then line("Speed held", round(s.maxPlayerSpeed, 1)) end
		if s.slot ~= "melee" and rate and GunLevels.On() then
			local _, level = GunLevels.Get(class)
			line("Weapon level", tostring(level))
		end
	end
	local p = presets[class] or {}
	local dressed = Gunsmith.ClassFor(class, p.attached or {}, p.camo)
	return { title = upper(nameOf(class)), gun = class, attached = p.attached, camo = p.camo, key = dressed, lines = lines }
end

--=====================================================================
-- FOR THE MENUS THAT SHOW THEM
--=====================================================================

function ClassMenu.Classes() return mine.list end
function ClassMenu.Chosen() return mine.at end

-- Class `i` as this server would give it.
function ClassMenu.Resolved(i)
	return Loadouts.Resolve(mine.list[i] or {}, i, available())
end

function ClassMenu.Choose(i)
	if not mine.list[i] or i == mine.at then return end
	mine.at = i
	send("choose", i)
	ClassMenu.Changed:Fire()
end

function ClassMenu.CardFor(i)
	local r = ClassMenu.Resolved(i)
	local p = r.primary and presets[r.primary] or {}
	local lines = {}
	for _, part in ipairs(Loadouts.PARTS) do table.insert(lines, { part.label, nameOf(r[part.key]) }) end
	return { title = upper(r.name), gun = r.primary or r.secondary, attached = p and p.attached, camo = p and p.camo,
		key = tostring(i) .. tostring(p and p.camo), lines = lines }
end

--=====================================================================
-- PAGES
--=====================================================================

local pages = {}

local function change(i, part, value)
	local class = mine.list[i]
	class[part] = value
	send("set", i, class)
	ClassMenu.Changed:Fire()
end

pages.main = function(page)
	page.title, page.subtitle, page.accent = "CLASSES", "THE SAME FIVE IN EVERY GAME", MenuScreen.Accent(theme and theme.look or "glacier")
	page.backdrop = "world"
	page.heading = "PICK ONE"
	for i, class in ipairs(mine.list) do
		page:Add({ text = ("%d   %s"):format(i, upper(class.name)), value = i == mine.at and "CHOSEN" or "", card = ClassMenu.CardFor(i),
			desc = i == mine.at and "The one you go in with. Pick it to change it." or "Pick it to go in with it, or to change it.",
			press = function() screen:Open("class", i) end })
	end
	page:Add({ text = "GUNSMITH", gap = true, desc = "Attachments and a camo on each of your guns: every class has them so.",
		press = function() pcall(G.OpenGunsmith, "presets", theme) end })
	page:Back("BACK")
end

pages.class = function(page)
	local i = page.arg
	local class, r = mine.list[i], ClassMenu.Resolved(i)
	page.heading = ("CLASS %d"):format(i)
	page:Add({ text = i == mine.at and "CHOSEN" or "GO IN WITH THIS", card = ClassMenu.CardFor(i),
		desc = i == mine.at and "This is the class you go in with." or "Your class from the next time you go in.",
		press = function()
			ClassMenu.Choose(i)
			screen:Refresh()
		end })
	page:Add({ text = "NAME", value = upper(class.name), card = ClassMenu.CardFor(i), gap = true, desc = "What you call it.", step = function(by)
		local at = table.find(Loadouts.NAMES, class.name) or 1
		change(i, "name", Loadouts.NAMES[(at - 1 + by) % #Loadouts.NAMES + 1])
		screen:Refresh()
	end })
	for _, part in ipairs(Loadouts.PARTS) do
		local picked = class[part.key]
		local missing = picked ~= nil and picked ~= "none" and picked ~= r[part.key]
		page:Add({ text = upper(part.label), value = upper(nameOf(r[part.key])), card = itemCard(r[part.key]), disabled = #available()[part.key] == 0,
			why = "There is nothing for it here",
			desc = missing and ("Your %s is not in this game, so you have the %s here."):format(nameOf(picked), nameOf(r[part.key]))
				or ("Pick its %s."):format(string.lower(part.label)),
			press = function() screen:Open("pick", { i, part.key }) end })
	end
	page:Back()
end

pages.pick = function(page)
	local i, key = page.arg[1], page.arg[2]
	local r = ClassMenu.Resolved(i)
	local label = key
	for _, part in ipairs(Loadouts.PARTS) do if part.key == key then label = part.label end end
	page.heading = upper(label)
	for _, class in ipairs(available()[key]) do
		page:Add({ text = upper(nameOf(class)), small = true, value = r[key] == class and "CARRIED" or "", card = itemCard(class),
			desc = r[key] == class and "What this class has now." or ("Put it in class %d."):format(i),
			press = function()
				change(i, key, class)
				screen:Back()
			end })
	end
	if key ~= "primary" then
		page:Add({ text = "NONE", small = true, value = r[key] == nil and "CARRIED" or "", desc = "Go in without one.", press = function()
			change(i, key, "none")
			screen:Back()
		end })
	end
	page:Back()
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function ClassMenu.IsOpen() return screen ~= nil and screen.showing end

function ClassMenu.Close()
	if screen then screen:Hide() end
end

function ClassMenu.Open(with)
	if with == false then return ClassMenu.Close() end
	theme = type(with) == "table" and with or { look = "glacier" }
	send("get")
	if smithRemote then smithRemote:FireServer("presets") end
	screen:Show("main")
	screen.cursor = mine.at
	screen:Refresh()
end

function ClassMenu.Init()
	local playerGui = plr:WaitForChild("PlayerGui")
	screen = MenuScreen.new({
		-- Over the menus (49), under the gunsmith (60).
		name = "GlacierClassMenu", order = 52, pages = pages, onBack = ClassMenu.Close,
		covered = function()
			local ok, smith = pcall(G.GunsmithOpen)
			return (ok and smith) or G.SettingsOpen()
		end,
		step = function()
			local ok, smith = pcall(G.GunsmithOpen)
			screen:SetBare(ok and smith == true)
		end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(ClassMenu.Open)

	-- It goes when the menu it is over goes.
	local menu = playerGui:WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not menu.Enabled then ClassMenu.Close() end
	end)
	Config.OnChange("sv_class_banned", function() stock = nil end)

	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
		remote = remotes:WaitForChild("GlacierClasses", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(what, got)
			if what ~= "classes" then return end
			local fresh = Loadouts.Clean(got)
			-- (An echo of a change of ours changes nothing on the screen.)
			local same = fresh.at == mine.at
			for i, class in ipairs(fresh.list) do
				for k in pairs({ name = true, primary = true, secondary = true, melee = true, grenade = true }) do
					same = same and class[k] == mine.list[i][k]
				end
			end
			if same then return end
			mine = fresh
			if screen.showing then screen:Refresh() end
			ClassMenu.Changed:Fire()
		end)
		send("get")
	end)
	task.spawn(function()
		smithRemote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GunsmithRequest", 60)
		if not smithRemote then return end
		smithRemote.OnClientEvent:Connect(function(what, got)
			if what ~= "presets" or type(got) ~= "table" then return end
			presets = got
			if screen.showing then screen:Refresh() end
			ClassMenu.Changed:Fire()
		end)
		smithRemote:FireServer("presets")
	end)
end

return ClassMenu
