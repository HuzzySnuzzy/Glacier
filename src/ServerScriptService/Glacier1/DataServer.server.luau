-- Script: DataServer
-- A PLAYER'S SAVE, SEEN AND CHANGED BY A DEVELOPER (the mod menu's DATA pages,
-- ModMenu/DataPages; docs/SAVES.md, "Changing someone's save"). What can be
-- changed is GlacierModules.DataEdit.
--
-- FOR THE DEVELOPERS ONLY (OnlyFor.DEVELOPERS), whatever the server, its host
-- or its cheats: every single thing asked is checked here. Nobody else is
-- answered at all, and there is no console command for any of it.
--
-- WHEREVER THEY ARE. A save belongs to the server its player is on, which
-- writes it whole, so that is where it is changed:
--   here         at once, and saved a moment later
--   elsewhere    that server is told (MessagingService) and does it
--   nowhere      in the DataStore itself
-- One who has never played has no save, and is not given one.
--
-- Each change is printed in the server's log: who, whose, what it is now.

local HttpService       = game:GetService("HttpService")
local MessagingService  = game:GetService("MessagingService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Career       = require(Modules:WaitForChild("Career"))
local Cards        = require(Modules:WaitForChild("Cards"))
local DataEdit     = require(Modules:WaitForChild("DataEdit"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local OnlyFor      = require(Modules:WaitForChild("OnlyFor"))
local WeaponXP     = require(Modules:WaitForChild("WeaponXP"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry     = require(script.Parent:WaitForChild("Registry"))

Cards.Use(require(Modules:WaitForChild("CardSettings")))

local TOPIC = "GlacierData"
local SAVE_AFTER = 2           -- seconds after the last change, so many are one
local ANSWER = 8               -- seconds another server has to say it is done
local WAITING = 30             -- things asked for and not done yet, at most

local Remote = Glacier.EnsureRemote("GlacierData", "RemoteEvent")

--=====================================================================
-- THE GAME, FOR DataEdit
--=====================================================================

local function isGun(stats)
	return type(stats) == "table" and (type(stats.fireRate) == "number" or type(stats.magSize) == "number")
end

local lib = { Career = Career, Cards = Cards, WeaponXP = WeaponXP }

-- The gun it was made from; whether that is bought.
function lib.gun(name)
	local class = type(name) == "string" and ItemRegistry.Class(name) or nil
	class = class and (ItemRegistry.BaseOf(class) or class)
	if not class then return nil end
	return class, Career.GunPrice(class, ItemRegistry.Stats(class)) > 0
end

function lib.camo(name)
	local c = type(name) == "string" and Gunsmith.Camo(name)
	if not c then return nil end
	return c.name, Career.CamoPrice(c.def) ~= nil
end

function lib.guns()
	local out = {}
	for class, stats in pairs(ItemRegistry.All()) do
		if isGun(stats) and not ItemRegistry.Hidden(class) and ItemRegistry.BaseOf(class) == class then table.insert(out, class) end
	end
	return out
end

function lib.sold(kind)
	local out = {}
	if kind == "camo" then
		for _, c in ipairs(Gunsmith.Camos()) do
			if Career.CamoPrice(c.def) then table.insert(out, c.name) end
		end
		return out
	end
	for class, stats in pairs(ItemRegistry.All()) do
		if not ItemRegistry.Hidden(class) and ItemRegistry.BaseOf(class) == class and Career.GunPrice(class, stats) > 0 then
			table.insert(out, class)
		end
	end
	return out
end

--=====================================================================
-- ONE WHO IS HERE
--=====================================================================

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local function viewHere(plr)
	local save = Registry.Save
	return DataEdit.View({
		career = copy(save.Player(plr, "career")), cards = copy(save.Player(plr, "cards")), weaponXP = copy(save.Player(plr, "weaponXP")),
	}, lib)
end

local OWNERS = { career = "Career", cards = "Cards", weaponXP = "WeaponXP" }     -- in the Registry

local function changeHere(plr, what, key, value)
	local section = DataEdit.Section(what)
	local owner = section and Registry[OWNERS[section]]
	if not section then return false, "that cannot be changed" end
	if not (owner and owner.Change) or not Registry.Save.PlayerLoaded(plr) then return false, "their save has not loaded yet" end
	local ok, said = owner.Change(plr, function(s)
		return DataEdit.Do(what, DataEdit.Clean(section, s, lib), key, value, lib)
	end)
	if ok == nil then return false, "their save has not loaded yet" end
	return ok, said
end

local function kept() return Registry.Save.Status().mode == "datastore" end

-- Written once the changes stop coming. `done(ok)`
local saving = {}
local function saveSoon(plr, done)
	local turn = {}
	saving[plr] = turn
	task.delay(SAVE_AFTER, function()
		if saving[plr] ~= turn then return end
		saving[plr] = nil
		if plr.Parent == Players then done(Registry.Save.SaveNow(plr)) end
	end)
end
Players.PlayerRemoving:Connect(function(plr) saving[plr] = nil end)      -- (saved as they go: SaveServer)

--=====================================================================
-- ONE ON ANOTHER SERVER
--=====================================================================

local asked = {}      -- [token] = fn(ok, said)

local function publish(message)
	return (pcall(function() MessagingService:PublishAsync(TOPIC, message) end))
end

local function changeThere(job, dev, id, what, key, value)
	local token = HttpService:GenerateGUID(false)
	local answer = nil
	asked[token] = function(ok, said) answer = { ok, said } end
	local sent = publish({ to = job, back = Registry.Save.Job, token = token, by = dev.UserId, id = id, what = what, key = key, value = value })
	local deadline = os.clock() + ANSWER
	while sent and not answer and os.clock() < deadline do task.wait(0.1) end
	asked[token] = nil
	if not answer then return false, "the server they are on did not answer: try again in a moment" end
	return answer[1] == true, tostring(answer[2])
end

local function heard(message)
	local d = type(message) == "table" and message.Data
	if type(d) ~= "table" or not Registry.Save or d.to ~= Registry.Save.Job then return end
	if d.answer then
		local fn = asked[d.answer]
		if fn then fn(d.ok, d.said) end
		return
	end
	-- (Only this game's servers can send one; and who asked is looked at again.)
	if not OnlyFor.IsDeveloper(d.by) then return end
	local plr = Players:GetPlayerByUserId(tonumber(d.id) or 0)
	local ok, said = false, "they have just left that server: try again in a moment"
	if plr then
		ok, said = changeHere(plr, d.what, d.key, d.value)
		if ok then
			print(("[Data] %s: %s's save, %s: %s"):format(tostring(d.by), plr.Name, tostring(d.what), tostring(said)))
			if not Registry.Save.SaveNow(plr) then ok, said = false, "changed, but it could not be saved there" end
		end
	end
	publish({ to = d.back, answer = d.token, ok = ok, said = said })
end

task.spawn(function()
	for try = 1, 5 do
		if pcall(function() return MessagingService:SubscribeAsync(TOPIC, heard) end) then return end
		task.wait(try * 5)
	end
end)

--=====================================================================
-- WHAT A DEVELOPER ASKS
--=====================================================================

local function say(dev, text, bad) Remote:FireClient(dev, "say", text, bad == true) end

local WHY = {
	none = "they have never played: there is no save to change",
	store = "Roblox's DataStore did not answer: try again",
}

-- Everything the pages show of one player.
local function look(dev, id)
	local plr = Players:GetPlayerByUserId(id)
	if plr then
		if not Registry.Save.PlayerLoaded(plr) then return Remote:FireClient(dev, "none", id, "their save has not loaded yet") end
		return Remote:FireClient(dev, "data", id, viewHere(plr), Registry.Save.PlayerSaving(plr) and (kept() and "here" or "memory") or "unkept")
	end
	local data, more = Registry.Save.Peek(id)
	if not data then return Remote:FireClient(dev, "none", id, WHY[more] or tostring(more)) end
	Remote:FireClient(dev, "data", id, DataEdit.View(data, lib), more and "elsewhere" or kept() and "away" or "memory")
end

local function change(dev, id, what, key, value)
	local plr = Players:GetPlayerByUserId(id)
	local ok, said
	if plr then
		ok, said = changeHere(plr, what, key, value)
		if ok then
			saveSoon(plr, function(written)
				if dev.Parent ~= Players then return end
				if not written then say(dev, "Not saved: this server is not keeping their save", true)
				elseif kept() then say(dev, "Saved") end
			end)
		end
	else
		local section = DataEdit.Section(what)
		if not section then return say(dev, "that cannot be changed", true) end
		local wrote, why, job = Registry.Save.Edit(id, function(data)
			data[section] = DataEdit.Clean(section, data[section], lib)
			ok, said = DataEdit.Do(what, data[section], key, value, lib)
		end)
		if why == "busy" then ok, said = changeThere(job, dev, id, what, key, value)
		elseif not wrote then ok, said = false, WHY[why] or tostring(why) end
	end
	if ok then print(("[Data] %s (%d): %d's save, %s: %s"):format(dev.Name, dev.UserId, id, what, tostring(said))) end
	say(dev, tostring(said), not ok)
	look(dev, id)
end

-- Someone by their user name or their id.
local function find(dev, text)
	local id = tonumber(text)
	local ok, got = pcall(function()
		if id then return Players:GetNameFromUserIdAsync(id) end
		return Players:GetUserIdFromNameAsync(text)
	end)
	if not ok or got == nil then return say(dev, "There is nobody called " .. text, true) end
	local name = id and got or text
	id = id or got
	if not id or not name then return end
	Remote:FireClient(dev, "found", id, name)
end

-- One at a time, in the order they were asked for.
local lines = setmetatable({}, { __mode = "k" })
local function inTurn(dev, fn, ...)
	local line = lines[dev]
	if not line then
		line = {}
		lines[dev] = line
	end
	if #line >= WAITING then return say(dev, "One thing at a time", true) end
	table.insert(line, table.pack(fn, ...))
	if line.running then return end
	line.running = true
	while #line > 0 do
		local job = table.remove(line, 1)
		local ok, why = pcall(job[1], table.unpack(job, 2, job.n))
		if not ok then
			warn("[Data] " .. tostring(why))
			say(dev, "That did not work: see the server's log", true)
		end
	end
	line.running = nil
end

local function userId(v)
	v = tonumber(v)
	return v and v == v and v % 1 == 0 and math.abs(v) < 2 ^ 53 and v or nil
end

Remote.OnServerEvent:Connect(function(dev, op, a, what, key, value)
	if not OnlyFor.IsDeveloper(dev) then return end
	if not Registry.Save then return say(dev, "Saves are not up yet", true) end
	if op == "find" then
		if type(a) == "string" and #a <= 40 then inTurn(dev, find, dev, a) end
		return
	end
	local id = userId(a)
	if not id then return end
	if op == "look" then
		inTurn(dev, look, dev, id)
	elseif op == "set" and type(what) == "string" and (type(value) == "number" or type(value) == "boolean" or value == nil) then
		inTurn(dev, change, dev, id, what, type(key) == "string" and string.sub(key, 1, 80) or nil, value)
	end
end)
