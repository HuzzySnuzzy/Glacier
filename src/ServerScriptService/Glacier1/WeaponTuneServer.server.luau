-- Script: WeaponTuneServer
-- Parent: Glacier1
--
-- The other half of the weapon editor. A weapon module's table is cached per
-- VM, so an edit made on a client changes that client's copy and nothing else
-- -- the server would still validate hits against the shipped numbers, and
-- every other player would see the old weapon. Edits therefore go through
-- here: applied to the server's copy, then broadcast so every client applies
-- the same one.
--
-- ADMIN AND CHEAT GATED. This rewrites weapon damage for everybody on the
-- server; it is a tuning tool for a developer in a test session, not something
-- to leave open. Requests from a non-admin are dropped, and sv_cheats must be
-- on -- the same bar the rest of the loadout commands sit behind.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local WeaponTuning = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponTuning"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))

local ensureRemote = Glacier.EnsureRemote

-- Client -> server: "set this field". Server -> client: "apply this field".
-- One remote, two directions, because the payload is identical in both.
local WeaponTune = ensureRemote("WeaponTune")

--=====================================================================
-- ADMIN
--=====================================================================
-- Glacier1's console handler owns the admin list, and it is not exported. The
-- console path is already gated there, so an edit typed as a command is
-- covered; this remote is the one that needs its own check, and it uses the
-- same rule the console does: an admin, with cheats on.
local Registry = require(script.Parent:WaitForChild("Registry"))

local function isAdmin(plr)
	-- Glacier1 publishes the same rule its console handler uses, so a person
	-- who can type wedit_set can also use the panel. Without it the two would
	-- disagree and the panel would refuse edits the console accepted.
	if type(Registry.IsAdmin) == "function" then return Registry.IsAdmin(plr) end

	-- Glacier1 has not run yet, or is an older copy. Studio only: a solo test
	-- session is the whole audience there, and a live server gets nothing
	-- rather than an open door.
	return game:GetService("RunService"):IsStudio()
end

local function allowed(plr)
	if not Config.Get("sv_cheats") then return false, "sv_cheats must be 1" end
	if not isAdmin(plr) then return false, "not an admin" end
	return true
end

--=====================================================================
-- APPLY
--=====================================================================

-- Returns ok, reason. Applies here and pushes to every client, including the
-- one that asked -- it applied nothing locally, so this is what makes its own
-- edit take effect and keeps every VM agreeing on one value.
--
-- `create`: as WeaponTuning.Set's. A field the weapon does not have is added
-- only when it is in the lab's schema, or a mod (already checked) says so.
local function apply(class, path, value, create)
	local ok, result = WeaponTuning.Set(class, path, value, create)
	if not ok then return false, result end

	WeaponTune:FireAllClients("set", class, path, result)
	return true, result
end

-- Restored here, and every client restores its own: an ADDED field's
-- original is "none", which cannot be sent as a value.
local function resetField(class, path)
	local ok, result = WeaponTuning.Reset(class, path)
	if not ok then return false, result end

	WeaponTune:FireAllClients("reset", class, path)
	return true, result
end

local function resetAll(class)
	local n = 0
	for _, path in ipairs(WeaponTuning.ChangedPaths(class)) do
		if resetField(class, path) then n += 1 end
	end
	return n
end

local rng = Random.new()

-- A mod on or off (nil: the other way). Returns ok, message.
local function setMod(class, mod, on)
	local canonical = WeaponRegistry.Class(class)
	if not canonical then return false, ("no weapon named %s"):format(tostring(class)) end
	if mod.roll then
		local edits = WeaponTuning.ModEdits(canonical, mod, rng)
		local n = 0
		for path, value in pairs(edits) do
			if apply(canonical, path, value, true) then n += 1 end
		end
		return n > 0, ("%s: %s rolled (%d fields)"):format(tostring(canonical), mod.name, n)
	end

	if on == nil then on = not WeaponTuning.ModOn(canonical, mod) end
	local edits = WeaponTuning.ModEdits(canonical, mod)
	if next(edits) == nil then
		return false, ("%s does not fit %s"):format(mod.name, tostring(canonical))
	end
	local n = 0
	for path, value in pairs(edits) do
		if on then
			if apply(canonical, path, value, true) then n += 1 end
		elseif WeaponTuning.IsChanged(canonical, path) then
			if resetField(canonical, path) then n += 1 end
		end
	end
	return true, ("%s: %s %s"):format(tostring(canonical), mod.name, on and "on" or "off")
end

--=====================================================================
-- A MODE'S OWN BALANCE
--=====================================================================
-- A game mode's numbers for weapons while it runs -- Zombies' are not
-- multiplayer's -- set through the same path as an edit, so every screen
-- and the server agree, and a player who joins later gets them too:
--
--   Glacier.ApplyWeaponBalance("Zombies", { ak47 = { damage = 50, maxReserve = 300 } })
--   Glacier.ClearWeaponBalance("Zombies")   -- back to the weapon modules'
--
-- A key may be "Pack/weapon", as Dev Tools' Balance sheet writes it. A copy
-- of a balanced gun (an upgraded one, one with attachments: ItemRegistry.
-- Derive) gets the same numbers, scaled as it scaled its gun's: the copy's
-- own number over its gun's shipped one. A special weapon's own numbers
-- (ItemRegistry.OwnField) are not its gun's, and stay as written. (The
-- weapon lab's Reset puts these back too.)
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local balances = {}   -- [source] = { profile = { [class] = { [path] = value } }, set = { [class] = { [path] = true } } }

local function finite(n) return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge end

local function balanceSet(b, class, path, value)
	local ok = apply(class, path, value, true)
	if ok then
		b.set[class] = b.set[class] or {}
		b.set[class][path] = true
	end
	return ok
end

-- A copy of a balanced gun: its gun's numbers, scaled as the copy is.
local function balanceCopy(b, class)
	local base = ItemRegistry.BaseOf(class)
	local fields = base and base ~= class and b.profile[base]
	if not fields then return 0 end
	local n = 0
	for path, value in pairs(fields) do
		local mine, theirs = WeaponTuning.Base(class, path), WeaponTuning.Base(base, path)
		local v = value
		if ItemRegistry.OwnField(class, path) then
			v = nil
		elseif finite(value) and finite(mine) and finite(theirs) and theirs ~= 0 then
			v = value * (mine / theirs)
			if math.floor(value) == value and math.abs(v) >= 1 then v = math.floor(v + 0.5) end
		elseif mine ~= theirs then
			v = nil   -- the copy has its own (a switch it turned): left as it is
		end
		if v ~= nil and balanceSet(b, class, path, v) then n += 1 end
	end
	return n
end

local BalanceAPI = {}

function BalanceAPI.Clear(source)
	local b = balances[source]
	if not b then return 0 end
	balances[source] = nil
	local n = 0
	for class, paths in pairs(b.set) do
		for path in pairs(paths) do
			if WeaponTuning.IsChanged(class, path) and resetField(class, path) then n += 1 end
		end
	end
	return n
end

-- Returns how many fields it set, and the weapons it could not find.
function BalanceAPI.Apply(source, profile)
	if type(source) ~= "string" or type(profile) ~= "table" then return 0, {} end
	BalanceAPI.Clear(source)
	local b = { profile = {}, set = {} }
	balances[source] = b
	local missing, n = {}, 0
	for key, fields in pairs(profile) do
		local name = tostring(key):match("([^/]+)$") or tostring(key)
		local class = ItemRegistry.Class(name)
		if class and type(fields) == "table" then
			b.profile[class] = fields
			for path, value in pairs(fields) do
				if type(path) == "string" and balanceSet(b, class, path, value) then n += 1 end
			end
		elseif type(fields) == "table" then
			table.insert(missing, tostring(key))
		end
	end
	for class in pairs(ItemRegistry.All()) do n += balanceCopy(b, class) end
	-- Weapons whose pack is still loading: tried again for a while.
	if #missing > 0 then
		task.spawn(function()
			local left = table.clone(missing)
			for _ = 1, 30 do
				task.wait(2)
				if balances[source] ~= b or #left == 0 then return end
				for i = #left, 1, -1 do
					local key = left[i]
					local class = ItemRegistry.Class(key:match("([^/]+)$") or key)
					local fields = profile[key]
					if class then
						table.remove(left, i)
						b.profile[class] = fields
						for path, value in pairs(fields) do
							if type(path) == "string" then balanceSet(b, class, path, value) end
						end
						for other in pairs(ItemRegistry.All()) do
							if ItemRegistry.BaseOf(other) == class and other ~= class then balanceCopy(b, other) end
						end
					end
				end
			end
		end)
	end
	return n, missing
end

function BalanceAPI.Active(source) return balances[source] ~= nil end

-- New copies (an upgrade, a gun kitted mid-game) while a balance is on.
table.insert(ItemRegistry.DerivedHooks, function(class)
	for _, b in pairs(balances) do balanceCopy(b, class) end
end)

Registry.WeaponBalance = BalanceAPI

WeaponTune.OnServerEvent:Connect(function(plr, action, class, path, value)
	local can, why = allowed(plr)
	if not can then
		Glacier.Tell(plr, ("[wedit] %s"):format(why), true)
		return
	end

	if type(class) ~= "string" then return end

	-- The panel shows what it set; only a refusal is worth a console line
	-- (a slider dragged across would otherwise print forty of them).
	if action == "set" then
		if type(path) ~= "string" then return end
		local ok, result = apply(class, path, value)
		if not ok then Glacier.Tell(plr, ("[wedit] %s"):format(tostring(result)), true) end

	elseif action == "reset" then
		if type(path) ~= "string" then return end
		local ok, result = resetField(class, path)
		if not ok then Glacier.Tell(plr, ("[wedit] %s"):format(tostring(result)), true) end

	elseif action == "resetall" then
		-- Each field on its own rather than ResetAll, so every client is told
		-- about every field -- ResetAll only fixes this VM.
		local n = resetAll(class)
		Glacier.Tell(plr, ("[wedit] %s: %d field%s restored"):format(class, n, n == 1 and "" or "s"))

	elseif action == "mod" then
		local mod = WeaponTuning.FindMod(path)
		if not mod then
			Glacier.Tell(plr, ("[wedit] no mod called %s"):format(tostring(path)), true)
			return
		end
		local on = nil
		if value == true or value == false then on = value end
		local ok, message = setMod(class, mod, on)
		Glacier.Tell(plr, "[wedit] " .. message, not ok)
	end
end)

-- A player who joins after an edit has the shipped numbers. Replayed on spawn
-- rather than on join: the client's weapon modules may not be required yet
-- when PlayerAdded fires, and applying to a table nothing has loaded does
-- nothing at all.
Players.PlayerAdded:Connect(function(plr)
	task.delay(4, function()
		if not plr.Parent then return end
		for _, class in ipairs(WeaponTuning.ChangedClasses()) do
			for _, path in ipairs(WeaponTuning.ChangedPaths(class)) do
				local value = WeaponTuning.Get(class, path)
				if value ~= nil then
					WeaponTune:FireClient(plr, "set", class, path, value)
				end
			end
		end
	end)
end)

--=====================================================================
-- COMMANDS
--=====================================================================
-- The panel is the comfortable way in; these are the same thing without a UI,
-- and they are what a bind or an alias can reach.

local FLAG = Config.FCVAR.REPLICATED + Config.FCVAR.CHEAT

local function reply(ctx, text)
	if ctx and type(ctx.reply) == "function" then ctx.reply(text) else print(text) end
end

local function heldClass(ctx, given)
	if given and given ~= "" then
		-- The nearest weapon name: `wedit_set damage 40 ak`.
		local ItemRegistry = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
		return ItemRegistry.Find(given) or given
	end
	local plr = ctx and ctx.player
	local class = plr and Glacier.HeldClass(plr)
	return class
end

Config.Command("wedit_set", {
	args = { "string", "string", "string?" },
	flag = FLAG,
	help = "set a field on a weapon: wedit_set damage 42 [class]",
	run = function(ctx, path, value, class)
		class = heldClass(ctx, class)
		if not class then return false, "not holding a weapon, and no class given" end

		local ok, result = apply(class, path, value)
		if not ok then return false, result end

		reply(ctx, ("[wedit] %s.%s = %s"):format(class, path, tostring(result)))
		return true
	end,
})

Config.Command("wedit_reset", {
	args = { "string?", "string?" },
	flag = FLAG,
	help = "restore one field, or the whole weapon when no field is given",
	run = function(ctx, path, class)
		class = heldClass(ctx, class)
		if not class then return false, "not holding a weapon, and no class given" end

		if not path then
			local n = resetAll(class)
			reply(ctx, ("[wedit] %s: restored %d field%s"):format(class, n, n == 1 and "" or "s"))
			return true
		end

		local ok, result = resetField(class, path)
		if not ok then return false, result end
		reply(ctx, ("[wedit] %s.%s restored to %s"):format(class, path, tostring(result)))
		return true
	end,
})

Config.Command("wedit_mod", {
	args = { "string", "string?", "string?" },
	flag = FLAG,
	help = "turn a weapon lab mod on or off: wedit_mod rocket [on|off] [class] (wedit_mods lists them)",
	run = function(ctx, name, state, class)
		local mod = WeaponTuning.FindMod(name)
		if not mod then return false, ("no mod called %s -- wedit_mods lists them"):format(tostring(name)) end
		-- `wedit_mod rocket ak47`: a class where the state would be.
		local on = nil
		if state == "on" or state == "1" or state == "true" then on = true
		elseif state == "off" or state == "0" or state == "false" then on = false
		elseif state and state ~= "" then class = state end
		class = heldClass(ctx, class)
		if not class then return false, "not holding a weapon, and no class given" end
		local ok, message = setMod(class, mod, on)
		if not ok then return false, message end
		reply(ctx, "[wedit] " .. message)
		return true
	end,
})

Config.Command("wedit_mods", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "list the weapon lab's mods",
	run = function(ctx)
		local lines = {}
		for _, mod in ipairs(WeaponTuning.MODS) do
			table.insert(lines, ("  %-12s %s -- %s"):format(mod.id, mod.name, mod.text))
		end
		reply(ctx, "[wedit] mods (wedit_mod <id> [on|off]):\n" .. table.concat(lines, "\n"))
		return true
	end,
})

Config.Command("wedit_export", {
	args = { "string?" },
	flag = Config.FCVAR.REPLICATED,
	help = "print the changed fields as Lua, ready to paste into the module",
	run = function(ctx, class)
		local classes = class and { class } or WeaponTuning.ChangedClasses()
		if #classes == 0 then return false, "nothing has been changed" end

		local out = {}
		for _, name in ipairs(classes) do
			local text = WeaponTuning.Export(name)
			if text then table.insert(out, text) end
		end

		if #out == 0 then return false, "nothing has been changed" end
		reply(ctx, table.concat(out, "\n\n"))
		return true
	end,
})
