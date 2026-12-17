-- Script: GunsmithServer
-- ATTACHMENTS AND CAMOS on players' guns (ReplicatedStorage.Gunsmith;
-- docs/ATTACHMENTS.md).
--
-- A gun with attachments is a gun of its own, made the first time it is
-- asked for: its model built (Gunsmith.Build) and put beside the others in
-- ReplicatedStorage, then its module derived (ItemRegistry.Derive) -- in that
-- order, so a client that loads the module finds its model there. Changing
-- them swaps the gun in its slot for that one, its rounds kept (no more
-- than the new magazine holds).
--
-- Players ask through the gunsmith (the GunsmithRequest remote, the N menu) or the
-- console (attach, camo, attachments) -- while sv_attachments / sv_camos
-- allow. A game mode changes them whatever those say (Glacier.SetAttachments,
-- Glacier.GunWith).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config       = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("Inventory"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("Gunsmith"))
local OnlyFor      = require(ReplicatedStorage:WaitForChild("OnlyFor"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry     = require(script.Parent:WaitForChild("Registry"))

local FCVAR = Config.FCVAR

local Remote = Glacier.EnsureRemote("GunsmithRequest", "RemoteEvent")

local API = {}

-- The gun with them on: its class, made the first time (model, then module).
function API.GunWith(gun, attached, camo)
	local base = ItemRegistry.Class(gun)
	if not base then return nil, ("there is no gun called %s"):format(tostring(gun)) end
	attached = type(attached) == "table" and attached or {}
	local clean = {}
	for _, slot in ipairs(Gunsmith.SLOTS) do
		local name = attached[slot]
		if type(name) == "string" and name ~= "" then
			local a = Gunsmith.Attachment(name)
			if not a then return nil, ("there is no attachment called %s"):format(name) end
			if a.slot ~= slot then return nil, ("the %s is not a %s"):format(a.label, string.lower(Gunsmith.SLOT_LABEL[slot])) end
			clean[slot] = a.name
		end
	end
	if type(camo) == "string" and camo ~= "" then
		local c = Gunsmith.Camo(camo)
		if not c then return nil, ("there is no camo called %s"):format(camo) end
		camo = c.name
	else
		camo = nil
	end
	local class = Gunsmith.ClassFor(base, clean, camo)
	if class == base then return base end
	if ItemRegistry.Stats(class) then return class end
	if not ReplicatedStorage:FindFirstChild(class) then
		local okB, model, why = pcall(Gunsmith.Build, base, clean, camo, class)
		if not (okB and model) then return nil, tostring(okB and why or model) end
		model.Parent = ReplicatedStorage
	end
	local okC, changes = pcall(Gunsmith.Changes, base, clean, camo, class)
	if not okC then return nil, tostring(changes) end
	return ItemRegistry.Derive(base, class, changes)
end

-- The gun in a player's slot changed. attached: { [slot] = name | false };
-- camo: name | false | nil (as it is). `forced`: a game mode's say, past
-- sv_attachments / sv_camos. Returns the new class, or nil and why.
function API.Set(plr, slot, attached, camo, forced)
	local lifecycle = Registry.Lifecycle
	if not lifecycle then return nil, "not ready" end
	slot = Inventory.SlotIndex(slot) or lifecycle.ActiveSlot(plr)
	local item = lifecycle.GetSlot(plr, slot)
	if type(item) ~= "table" then return nil, "nothing in that slot" end
	local state = Gunsmith.StateOf(item.class)
	if not state then return nil, "that is not a gun" end
	local now = table.clone(state.attached)
	local changedAttach = false
	for _, s in ipairs(Gunsmith.SLOTS) do
		local want = type(attached) == "table" and attached[s] or nil
		if want == false or want == "" then
			if now[s] then changedAttach = true end
			now[s] = nil
		elseif type(want) == "string" then
			local ok, why = Gunsmith.Fits(item.class, want)
			if not ok then return nil, why end
			local a = Gunsmith.Attachment(want)
			if a.slot ~= s then return nil, ("the %s is not a %s"):format(a.label, string.lower(Gunsmith.SLOT_LABEL[s])) end
			if now[s] ~= a.name then changedAttach = true end
			now[s] = a.name
		end
	end
	local camoNow = state.camo
	local changedCamo = false
	if camo == false or camo == "" then
		changedCamo = camoNow ~= nil
		camoNow = nil
	elseif type(camo) == "string" then
		local c = Gunsmith.Camo(camo)
		if not c then return nil, ("there is no camo called %s"):format(camo) end
		changedCamo = camoNow ~= c.name
		camoNow = c.name
	end
	if not forced then
		if changedAttach and Config.Values.sv_attachments == false then return nil, "Attachments can't be changed here" end
		if changedCamo and Config.Values.sv_camos == false then return nil, "Camos can't be changed here" end
		-- Only what is for them (OnlyFor): one that isn't is not there.
		for _, s in ipairs(Gunsmith.SLOTS) do
			local name = now[s]
			if name and name ~= state.attached[s] then
				local a = Gunsmith.Attachment(name)
				if a and not OnlyFor.Allows(plr, a.def) then
					return nil, ("there is no attachment called %s"):format(name)
				end
			end
		end
		if camoNow and camoNow ~= state.camo then
			local c = Gunsmith.Camo(camoNow)
			if c and not OnlyFor.Allows(plr, c.def) then
				return nil, ("there is no camo called %s"):format(camoNow)
			end
		end
		-- Only what the gun's level has unlocked (WeaponXPServer).
		local levels = Registry.WeaponXP
		if levels then
			for _, s in ipairs(Gunsmith.SLOTS) do
				local name = now[s]
				if name and name ~= state.attached[s] then
					local ok, need = levels.Unlocked(plr, state.base, "attachment", name)
					if not ok then
						local a = Gunsmith.Attachment(name)
						local label = a and a.label or name
						return nil, need and ("%s unlocks at level %d"):format(label, need) or (label .. " is locked")
					end
				end
			end
			if camoNow and camoNow ~= state.camo then
				local ok, need = levels.Unlocked(plr, state.base, "camo", camoNow)
				if not ok then
					local c = Gunsmith.Camo(camoNow)
					local label = (c and c.label or camoNow) .. " camo"
					return nil, need and ("%s unlocks at level %d"):format(label, need) or (label .. " is locked")
				end
			end
		end
	end
	if not (changedAttach or changedCamo) then return item.class end

	local class, why = API.GunWith(state.base, now, camoNow)
	if not class then return nil, why end
	if class == item.class then return class end
	-- The same gun, its rounds kept (no more than its magazine now holds).
	local stats = ItemRegistry.Stats(class) or {}
	local mag = tonumber(stats.magSize)
	local ammo = tonumber(item.ammo) or 0
	if mag and mag ~= math.huge then ammo = math.min(ammo, mag) end
	local wasActive = lifecycle.ActiveSlot(plr) == slot
	lifecycle.TakeSlot(plr, slot)
	local ok, got = lifecycle.GiveWeapon(plr, class, {
		id = item.id, ammo = ammo, reserve = item.reserve, data = item.data, count = item.count,
	}, slot)
	if not ok then
		-- Put back as it was.
		lifecycle.GiveWeapon(plr, item.class, {
			id = item.id, ammo = item.ammo, reserve = item.reserve, data = item.data, count = item.count,
		}, slot)
		return nil, tostring(got)
	end
	if wasActive then lifecycle.SetActiveSlot(plr, slot) end
	lifecycle.PushInventory(plr)
	return class
end

Registry.Gunsmith = API

-- THE GUNSMITH (the client's menu) asks: ("set", slot, attached, camo).
local asked = {}
Remote.OnServerEvent:Connect(function(plr, op, slot, attached, camo)
	local now = os.clock()
	if asked[plr] and now - asked[plr] < 0.15 then return end
	asked[plr] = now
	if op ~= "set" then return end
	if type(attached) ~= "table" then attached = {} end
	if camo ~= nil and camo ~= false and type(camo) ~= "string" then camo = nil end
	local class, why = API.Set(plr, slot, attached, camo, false)
	if class then
		Remote:FireClient(plr, "done", class)
	else
		Remote:FireClient(plr, "refused", tostring(why or "That can't be done"))
	end
end)
Players.PlayerRemoving:Connect(function(plr) asked[plr] = nil end)

-- THE CONSOLE: the gun in your hands.
local function reply(ctx, text, bad)
	if ctx and ctx.reply then ctx.reply(text, bad) end
end

Config.Command("attach", {
	args = { "string", "string?" },
	flag = FCVAR.REPLICATED,
	help = "put an attachment on the gun in your hands: attach RedDot | attach none optic (attachments lists them)",
	run = function(ctx, what, slotName)
		local plr = ctx.player
		if not plr then return false, "players only" end
		local attached = {}
		if string.lower(what) == "none" then
			local s = slotName and string.lower(slotName)
			if s == nil or s == "all" then
				for _, slot in ipairs(Gunsmith.SLOTS) do attached[slot] = false end
			elseif Gunsmith.POINT[s] then
				attached[s] = false
			else
				return false, ("%s is not a slot (%s)"):format(tostring(slotName), table.concat(Gunsmith.SLOTS, ", "))
			end
		else
			local a = Gunsmith.Attachment(what)
			if not a then return false, ("there is no attachment called %s"):format(what) end
			attached[a.slot] = a.name
		end
		local class, why = API.Set(plr, nil, attached, nil, false)
		if not class then return false, why end
		reply(ctx, "now: " .. class)
		return true
	end,
})

Config.Command("camo", {
	args = { "string" },
	flag = FCVAR.REPLICATED,
	help = "a camo on the gun in your hands: camo Tiger | camo none (attachments lists them)",
	run = function(ctx, what)
		local plr = ctx.player
		if not plr then return false, "players only" end
		local camo = string.lower(what) == "none" and false or what
		local class, why = API.Set(plr, nil, {}, camo, false)
		if not class then return false, why end
		reply(ctx, "now: " .. class)
		return true
	end,
})

Config.Command("attachments", {
	args = {},
	flag = FCVAR.REPLICATED,
	help = "what goes on the gun in your hands, and the camos",
	run = function(ctx)
		local plr = ctx.player
		local lifecycle = Registry.Lifecycle
		if not (plr and lifecycle) then return false, "players only" end
		local item = lifecycle.GetSlot(plr, lifecycle.ActiveSlot(plr))
		if type(item) ~= "table" then return false, "nothing in your hands" end
		local options = Gunsmith.OptionsFor(item.class)
		local slots = Gunsmith.SlotsFor(item.class)
		local state = Gunsmith.StateOf(item.class) or { attached = {} }
		for _, slot in ipairs(Gunsmith.SLOTS) do
			if slots[slot] then
				local names = {}
				for _, a in ipairs(options[slot] or {}) do
					if OnlyFor.Allows(plr, a.def) then table.insert(names, a.name) end
				end
				reply(ctx, ("%s%s: %s"):format(Gunsmith.SLOT_LABEL[slot],
					state.attached[slot] and (" [" .. state.attached[slot] .. "]") or "",
					#names > 0 and table.concat(names, ", ") or "(none fit)"))
			end
		end
		local camos = {}
		for _, c in ipairs(Gunsmith.Camos()) do
			if OnlyFor.Allows(plr, c.def) then table.insert(camos, c.name) end
		end
		reply(ctx, "Camos: " .. (#camos > 0 and table.concat(camos, ", ") or "(none installed)"))
		return true
	end,
})
