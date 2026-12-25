-- ModuleScript: WeaponsTab
--
-- THE WEAPONS TAB: make a weapon, tune it, and see where it sits.
--
--   WEAPON        pick one: every weapon module in a pack (ServerStorage.
--                 Packs/<pack>/Weapons) or the place's own
--                 (ReplicatedStorage.Weapons), or the module selected in
--                 the Explorer.
--   PREVIEW       where the game puts it (WeaponPreview): from the eyes,
--                 from beside you with your head and torso, and on the body
--                 others see -- posed by any of its animations, at any
--                 moment, or played.
--   POSITION      move and turn it: viewmodelOffset (first person, on top
--                 of the player's own settings) and the body's arms --
--                 bodyOffset, bodyOffsetRight, bodyOffsetLeft. The preview
--                 follows as you nudge; Save writes them into the module.
--   STATS         its numbers, as written in its module: change one and
--                 press Enter, and that value -- only that -- is rewritten
--                 (WeaponSource). slot and ammoType cycle through what the
--                 engine knows.
--   NEW WEAPON    a whole module from a name and a kind (pistol, SMG,
--                 rifle, shotgun, LMG, sniper, melee), into a pack's
--                 Weapons folder, with its model (the Model selected, or a
--                 placeholder box) and its fire sound key in the pack's
--                 Sounds.
--   AMMO CLASSES  the engine's and each pack's; add one to a pack's Ammo
--                 module, checked first.
--
-- Every write is one Studio undo step.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local UI = require(script.Parent.UI)
local Registry = require(script.Parent.Registry)
local CodeIndex = require(script.Parent.CodeIndex)
local Editor = require(script.Parent.Editor)
local SoundWriter = require(script.Parent.SoundWriter)
local AssetKind = require(script.Parent.AssetKind)
local WeaponSource = require(script.Parent.WeaponSource)
local WeaponPreview = require(script.Parent.WeaponPreview)
local AnimRig = require(script.Parent.AnimRig)
local CraftTools = require(script.Parent.CraftTools)
local BulletScopeTools = require(script.Parent.BulletScopeTools)
local MuzzleTools = require(script.Parent.MuzzleTools)
local GunsmithPoints = require(script.Parent.GunsmithPoints)
local ScenePreview = require(script.Parent.ScenePreview)
local HeldView = require(script.Parent.HeldView)
local ShotTest = require(script.Parent.ShotTest)
local Balance = require(script.Parent.Balance)
local History = require(script.Parent.History)

local WeaponsTab = {}

local state = {
	module = nil,
	search = "",
	view = "eyes",
	anim = "Idle",
	playing = false,
	corner = nil,           -- "held" or "gun" in the 3D view's corner, picked by hand; nil: held while Position is open
	offsets = nil,          -- { vm, both, right, left } = { x, y, z, rx, ry, rz }
	saved = nil,            -- the same, as the module has them
	form = { name = "", pack = nil, kind = "rifle", fireId = "", ammo = nil },
	ammoForm = { pack = nil, key = "", name = "", short = "", carry = "120", box = "30", replaces = false },
	itemForm = { name = "", pack = nil, kind = "heal", heal = "25", class = "ranged", gearSlot = "body" },
	mode = "weapons",   -- the Weapons tab, or the Items tab (the same sections, for items)
	moduleByMode = {},
	moveStep = 0.05,
	turnStep = 5,
	roles = setmetatable({}, { __mode = "k" }),    -- [weapon model] = { [piece key] = "held" | "moves" | "fixed" }
	pick = {},          -- [table field] = the slot its add list has chosen
	customName = {},    -- [table field] = a name typed for "Other..."
	dropOpen = nil,     -- the table field whose list is open
	recoil = nil,       -- the pattern being edited: { module, points = { {x, y} }, selected, dirty }
}

local OFFSET_FIELDS = {
	{ id = "vm", field = "viewmodelOffset", label = "First person", help = "The weapon and arms in your view, on top of the player's own viewmodel settings. x right, y up, z back (toward you)." },
	{ id = "both", field = "bodyOffset", label = "Body: both arms", help = "Both arms and the gun on the body others see, in the torso's space." },
	{ id = "right", field = "bodyOffsetRight", label = "Body: right arm", help = "The right arm (and the gun in its hand) only, on top of both arms." },
	{ id = "left", field = "bodyOffsetLeft", label = "Body: left arm", help = "The left arm only, on top of both arms." },
	{ id = "holster", field = "holsterOffset", label = "Holster", help = "Where it sits on the body carried but not held, on top of its spot (below): slung on the back, on a hip. Watch it in the Holster view." },
}

-- What the Stats section offers, in this order: path, kind, note.
local STAT_FIELDS = {
	{ "slot", "slot", "which hotbar slot it takes" },
	{ "price", "number", "credits it costs to own (0: everybody has it; unset: GlacierModules.CareerSettings' price for it)" },
	{ "ammoType", "ammo", "the ammo class it reloads from" },
	{ "isAuto", "bool", "fires while the button is held" },
	{ "fireMode", "firemode", "\"charge\": hold to charge, let go to fire; \"burst\": one pull, a burst" },
	{ "burst.count", "number", "rounds in a burst (2..10; 3)", "burst" },
	{ "burst.delay", "number", "seconds after a burst before the next pull is taken (0.3)", "burst" },
	{ "charge.time", "number", "seconds to a full charge", "charge" },
	{ "charge.minimum", "number", "of a full charge to fire at all (0..1); let go sooner and it cancels", "charge" },
	{ "charge.damageMin", "number", "damage at the minimum, times damage (0..1); full charge does all of it", "charge" },
	{ "charge.maxHold", "number", "seconds held full before it fires itself; 0: as long as you like", "charge" },
	{ "fireRate", "number", "rounds a minute" },
	{ "magSize", "number", "rounds in a magazine (math.huge: melee)" },
	{ "maxReserve", "number", "rounds it comes with" },
	{ "reloadTime", "number", "seconds (with rounds left)" },
	{ "reloadTimeEmpty", "number", "seconds from empty (unset: reloadTime); animation ReloadEmpty" },
	{ "chamber", "bool", "a round in the chamber: reloaded with rounds left it holds magSize + 1" },
	{ "reloadStyle", "reloadstyle", "\"shell\": one round at a time, a shot stops it" },
	{ "reloadStartTime", "number", "seconds before the first round goes in (0.4)", "shell" },
	{ "shellTime", "number", "seconds for each round (0.5)", "shell" },
	{ "reloadFinishTime", "number", "seconds after the last before it fires (0.35)", "shell" },
	{ "holsterSound", "text", "the rattle on each step while it's slung or holstered: a sound key or asset id (unset: gear_rattle; \"\": none)" },
	{ "holsterJiggle", "number", "how much it swings on the body, times (1; 0: still)" },
	{ "loadedRound.part", "text", "the round you see in the gun (a part or Model's name, a rocket): hidden once fired, back as it reloads" },
	{ "loadedRound.marker", "text", "the reload animation's event where that round is back in (unset: when the reload ends)" },
	{ "pellets", "number", "rounds in one shot -- a shotgun's pellets (unset: 1); damage is each one's" },
	{ "pelletSpread", "number", "degrees the pellets spread round the shot (3)" },
	{ "equipTime", "number", "seconds after drawing before it fires" },
	{ "damage", "number", "per hit, before armour and falloff" },
	{ "range", "number", "studs" },
	{ "falloffStart", "number", "studs before damage drops" },
	{ "falloffEnd", "number", "studs where it reaches falloffMin" },
	{ "falloffMin", "number", "share of damage left at falloffEnd" },
	{ "armorRatio", "number", "how much armour lets through (higher: more)" },
	{ "piercesHelmet", "bool", "headshots ignore a helmet" },
	{ "maxPlayerSpeed", "number", "studs/second while held" },
	{ "penetration", "number", "power through walls and bodies: studs of wood; a body costs 2.5 (BulletPath)" },
	{ "collateral", "number", "bodies one round goes through at most (unset: sv_collateral_max); 0: none" },
	{ "recoil.scale", "number", "the whole pattern, scaled" },
	{ "accuracy.base", "number", "cone standing still, radians" },
	{ "accuracy.moving", "number", "added at full run" },
	{ "accuracy.air", "number", "added in the air" },
	{ "accuracy.crouchMul", "number", "times this crouched" },
	{ "accuracy.perShot", "number", "added per shot in a burst" },
	{ "accuracy.max", "number", "the cone at its widest" },
	{ "accuracy.recovery", "number", "radians a second it settles" },
}

local SLOTS = { "primary", "secondary", "melee", "any" }

--=====================================================================
-- FINDING THINGS
--=====================================================================

-- An item's numbers (the Items tab's Stats).
local ITEM_STAT_FIELDS = {
	{ "slot", "slot", "which hotbar slot it takes" },
	{ "useTime", "number", "seconds a use takes -- the trigger uses it (unset: it is only held)" },
	{ "maxPlayerSpeed", "number", "studs/second while held" },
	{ "material", "number", "scrap it is worth at an engineer's depot (DroneDepot)" },
	{ "survival.stack", "number", "how many fit in one slot (survival packs)" },
}

local function packRoots()
	local out = {}
	local packs = Registry.PacksFolder()
	if packs then
		for _, root in ipairs(packs:GetChildren()) do table.insert(out, root) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

-- Every weapon (or, in the Items tab, item) module: { module, label }.
local function weaponModules()
	local out = {}
	local seen = {}
	local function from(folder, where)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not seen[d] and not d:FindFirstAncestorWhichIsA("ModuleScript") then
				seen[d] = true
				table.insert(out, { module = d, label = d.Name .. "  (" .. where .. ")" })
			end
		end
	end
	local folderName = state.mode == "items" and "Items" or "Weapons"
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild(folderName), root.Name) end
	local contentRoot = ReplicatedStorage:FindFirstChild("GlacierContent")
	if contentRoot then from(contentRoot:FindFirstChild(folderName), "GlacierContent") end
	from(ReplicatedStorage:FindFirstChild(folderName), "ReplicatedStorage")
	table.sort(out, function(a, b) return a.label:lower() < b.label:lower() end)
	return out
end

-- How it looks: a Model beside the module with its name, or inside it, or
-- at the ReplicatedStorage root.
local function modelFor(module)
	if not module then return nil end
	local parent = module.Parent
	if parent then
		for _, c in ipairs(parent:GetChildren()) do
			if c ~= module and c.Name == module.Name and c:IsA("Model") then return c end
		end
	end
	local inside = module:FindFirstChildWhichIsA("Model")
	if inside then return inside end
	local rs = ReplicatedStorage:FindFirstChild(module.Name)
	if rs and rs:IsA("Model") then return rs end
	return nil
end

-- Its table, from a fresh copy (require keeps the first one it ran).
local function loadStats(module)
	local copy = module:Clone()
	local ok, result = pcall(require, copy)
	copy:Destroy()
	if not ok then return nil, tostring(result) end
	if type(result) ~= "table" then return nil, "it does not return a table" end
	return result
end

-- The ammo classes: the engine's (ReplicatedStorage.GlacierModules.AmmoTypes) and every
-- pack's Ammo module. { {key, name, short, carry, box, owner} }, and
-- [key] = owner.
local function ammoClasses()
	local list, owner = {}, {}
	local module = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("AmmoTypes")
	local engine = nil
	if module and module:IsA("ModuleScript") then
		local ok, t = pcall(require, module:Clone())
		if ok and type(t) == "table" and type(t.List) == "function" then
			local ok2, l = pcall(t.List)
			if ok2 then engine = l end
		end
	end
	if not engine then
		engine = {}
		for _, key in ipairs(WeaponSource.ENGINE_AMMO) do table.insert(engine, { key = key, name = key, carry = 0, box = 0 }) end
	end
	local byKey = {}
	for _, def in ipairs(engine) do
		local entry = { key = def.key, name = def.name, short = def.short, carry = def.carry, box = def.box, owner = "engine" }
		table.insert(list, entry)
		byKey[def.key] = entry
		owner[def.key] = "engine"
	end
	for _, root in ipairs(packRoots()) do
		local m = root:FindFirstChild("Ammo")
		if m and m:IsA("ModuleScript") then
			local ok, t = pcall(require, m:Clone())
			if ok and type(t) == "table" then
				local keys = {}
				for k in pairs(t) do table.insert(keys, k) end
				table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
				for _, k in ipairs(keys) do
					local def = t[k]
					if type(def) == "table" then
						local taken = owner[k]
						if not taken or def.replaces == true then
							local entry = byKey[k]
							if not entry then
								entry = { key = k }
								table.insert(list, entry)
								byKey[k] = entry
							else
								-- A pack's replacement: its values, and whose it was.
								entry.replaced = entry.owner
							end
							entry.name, entry.short, entry.carry, entry.box = def.name, def.short, def.carry, def.box
							entry.owner, entry.root = root.Name, root
							owner[k] = root.Name
						end
					end
				end
			end
		end
	end
	return list, owner
end

--=====================================================================
-- OFFSETS
--=====================================================================

local function toOffset(v)
	if typeof(v) == "Vector3" then return { v.X, v.Y, v.Z, 0, 0, 0 } end
	if typeof(v) == "CFrame" then
		local rx, ry, rz = v:ToEulerAnglesXYZ()
		local function r(n) return math.floor(n * 10000 + 0.5) / 10000 end
		return { r(v.X), r(v.Y), r(v.Z), r(math.deg(rx)), r(math.deg(ry)), r(math.deg(rz)) }
	end
	return { 0, 0, 0, 0, 0, 0 }
end

local function toCFrame(o)
	return CFrame.new(o[1], o[2], o[3]) * CFrame.Angles(math.rad(o[4]), math.rad(o[5]), math.rad(o[6]))
end

local function same(a, b)
	for i = 1, 6 do
		if math.abs((a[i] or 0) - (b[i] or 0)) > 1e-6 then return false end
	end
	return true
end

local function copyOffsets(o)
	local out = {}
	for k, v in pairs(o) do out[k] = { v[1], v[2], v[3], v[4], v[5], v[6] } end
	return out
end

--=====================================================================
-- WRITING
--=====================================================================

-- The module's text replaced, as one undo step; made (under `parent`, as
-- `name`) when `module` is nil. Returns ok, the module or why.
local function writeModule(module, parent, name, text, label)
	local recording = nil
	pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: " .. label) end)
	local ok = false
	if not module then
		module = Instance.new("ModuleScript")
		module.Name = name
		ok = pcall(function() module.Source = text end)
		if ok then module.Parent = parent end
	else
		ok = pcall(function()
			game:GetService("ScriptEditorService"):UpdateSourceAsync(module, function() return text end)
		end)
		if not ok then ok = pcall(function() module.Source = text end) end
	end
	if recording then
		pcall(function()
			ChangeHistoryService:FinishRecording(recording,
				ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
		end)
	end
	CodeIndex.Invalidate()
	if not ok then return false, "Studio would not let the module be written" end
	return true, module
end

local function setField(module, path, literal)
	local text = CodeIndex.SourceOf(module) or ""
	local new, why = WeaponSource.Set(text, path, literal)
	if not new then return false, why end
	if new == text then return true end
	return writeModule(module, nil, nil, new, module.Name .. "." .. path)
end


--=====================================================================
-- BALANCE: every pack's weapons, as text (plugin/Balance)
--=====================================================================
-- Write: every weapon's numbers into one script (ServerStorage.
-- GlacierWeaponBalance), a line a weapon, and open it -- copy it out (say,
-- to an assistant to balance), paste the edited lines back over it.
-- Check: what the lines would change. Apply: change them, one Ctrl+Z.

local BALANCE_SCRIPT = "GlacierWeaponBalance"

-- Every weapon module: [id] = module, and the ids in order. id: pack/name.
local function balanceTargets()
	local byId, order = {}, {}
	local function from(folder, where)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") then
				local id = where .. "/" .. d.Name
				if not byId[id] then
					byId[id] = d
					table.insert(order, id)
				end
			end
		end
	end
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild("Weapons"), root.Name) end
	from(ReplicatedStorage:FindFirstChild("Weapons"), "ReplicatedStorage")
	return byId, order
end

-- Its numbers: loaded, or -- one that won't load on its own -- as written.
local function balanceStats(module)
	local stats = loadStats(module)
	if stats then return stats end
	local text = CodeIndex.SourceOf(module) or ""
	local parsed = WeaponSource.Parse(text)
	if not parsed then return nil end
	local t = {}
	for _, f in ipairs(Balance.FIELDS) do
		local e = parsed.fields[f[1]]
		if e and e.valueEnd >= e.valueStart then
			local written = string.match(string.sub(text, e.valueStart, e.valueEnd), "^%s*(.-)%s*$")
			local v = Balance.ParseFor(f[1], written)
			if v ~= nil then
				Balance.Put(t, f[1], v)
			end
		end
	end
	return t
end

-- WHOSE NUMBERS: the weapon modules' (every mode), or a game mode's own --
-- its Balance module, beside its code (Gamemodes/<Mode>/Balance: Zombies'),
-- which only it uses while it runs (Glacier.ApplyWeaponBalance). A mode's
-- sheet shows each weapon as that mode has it; Apply keeps what differs.
local function balanceModes()
	local out = {}
	for _, root in ipairs(packRoots()) do
		local gm = root:FindFirstChild("Gamemodes")
		for _, mode in ipairs(gm and gm:GetChildren() or {}) do
			if mode:IsA("ModuleScript") or mode:IsA("Folder") then
				table.insert(out, { name = mode.Name, owner = mode, pack = root.Name })
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

local function currentMode()
	local want = state.balanceMode
	if not want or want == "" then return nil end
	for _, m in ipairs(balanceModes()) do
		if m.name == want then return m end
	end
	return nil
end

local function modeModule(mode, make)
	local m = mode.owner:FindFirstChild("Balance")
	if m and m:IsA("ModuleScript") then return m end
	if not make then return nil end
	local ok, made = writeModule(nil, mode.owner, "Balance", Balance.ModeSource(mode.name, {}), mode.name .. " balance")
	return ok and made or nil
end

-- The mode's table ({ ["Pack/Weapon"] = fields }), by id lowercased too.
local function modeProfile(mode)
	local module = mode and modeModule(mode, false)
	local t = module and loadStats(module)
	local profile, lower = {}, {}
	for id, fields in pairs(type(t) == "table" and t or {}) do
		if type(id) == "string" and type(fields) == "table" then
			profile[id] = fields
			lower[id:lower()] = id
		end
	end
	return profile, lower
end

local function balanceScript(make)
	local ServerStorage = game:GetService("ServerStorage")
	local mode = currentMode()
	local name = mode and (BALANCE_SCRIPT .. "_" .. mode.name) or BALANCE_SCRIPT
	local s = ServerStorage:FindFirstChild(name)
	if not s and make then
		s = Instance.new("ModuleScript")
		s.Name = name
		s.Parent = ServerStorage
	end
	return s
end

-- What the engine knows and the sheet uses, as it is now.
local function balanceRules()
	local modules = ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage
	local function fresh(name)
		local ok, got = pcall(function() return require(modules:FindFirstChild(name):Clone()) end)
		return ok and type(got) == "table" and got or nil
	end
	-- The notes count a headshot as the weapon's class does.
	Balance.LimbDamage = fresh("LimbDamage")
	-- A gun with no price of its own costs what the engine's list says. (A
	-- clone has nothing beside it: the list is handed to it.)
	local career, settings = fresh("Career"), fresh("CareerSettings")
	if career and settings then
		career.Use(settings)
		career.Loadouts = fresh("Loadouts") or false
	end
	Balance.Career = career and settings and career or nil
end

local function writeBalance()
	balanceRules()
	local byId, order = balanceTargets()
	local mode = currentMode()
	local profile, lower = modeProfile(mode)
	local entries, failed = {}, {}
	for _, id in ipairs(order) do
		local stats = Balance.Priced(byId[id].Name, balanceStats(byId[id]))
		if stats then
			if mode then
				local key = profile[id] and id or lower[id:lower()]
				stats = Balance.Overlay(stats, key and profile[key] or nil)
			end
			table.insert(entries, { id = id, stats = stats })
		else
			table.insert(failed, id)
		end
	end
	local text = Balance.Format(entries)
	if mode then
		text = ("MODE %s -- %s's own numbers, used only while it runs; the weapon modules\n"):format(mode.name, mode.name)
			.. ("are not changed (Apply keeps what differs in %s's Balance module).\n"):format(mode.name) .. text
	end
	local source = "--[==[\n" .. text .. "\n]==]\nreturn nil\n"
	local script = balanceScript(true)
	local ok = pcall(function()
		game:GetService("ScriptEditorService"):UpdateSourceAsync(script, function() return source end)
	end)
	if not ok then ok = pcall(function() script.Source = source end) end
	if ok and plugin then pcall(function() plugin:OpenScript(script) end) end
	state.balanceReport = {
		lines = {
			ok and ("Wrote %d weapons to ServerStorage.%s and opened it: Ctrl+A, Ctrl+C to copy it out."):format(#entries, script.Name)
				or "Studio would not let the script be written.",
		},
		bad = failed,
	}
end

-- What the script's lines would change: { changes = { { module, id, diff } }, problems }.
local function readBalance()
	local script = balanceScript(false)
	local mode = currentMode()
	if not script then
		return nil, ("No %s yet: press Write first."):format(mode and (BALANCE_SCRIPT .. "_" .. mode.name) or BALANCE_SCRIPT)
	end
	local profile, lower = modeProfile(mode)
	local text = CodeIndex.SourceOf(script) or script.Source
	local entries, problems = Balance.ParseText(text)
	if #entries == 0 then return nil, "No weapon lines in it (pack/weapon: field=value ...)." end
	balanceRules()
	local byId = balanceTargets()
	local out = {}
	local lowerIds = {}
	for id, module in pairs(byId) do lowerIds[id:lower()] = module end
	for _, e in ipairs(entries) do
		local module = byId[e.id] or lowerIds[e.id:lower()]
		if not module then
			table.insert(problems, { line = e.line, text = ("%s: no such weapon here"):format(e.id) })
		else
			local stats = Balance.Priced(module.Name, balanceStats(module))
			-- A mode's: against the weapon as that mode has it.
			local key = mode and (profile[e.id] and e.id or lower[e.id:lower()]) or nil
			local seen = (mode and stats) and Balance.Overlay(stats, key and profile[key] or nil) or stats
			local diff = seen and Balance.Diff(seen, e.values, mode ~= nil) or {}
			if #diff > 0 then
				table.insert(out, { module = module, id = key or e.id, diff = diff, stats = stats, values = e.values })
			end
		end
	end
	return { changes = out, problems = problems, mode = mode, profile = profile }
end

local function describeChanges(result)
	local lines = {}
	local count = 0
	for _, c in ipairs(result.changes) do
		local parts = {}
		for _, d in ipairs(c.diff) do
			count = count + 1
			table.insert(parts, ("%s %s > %s"):format(d.path, tostring(Balance.Value(d.from) or "unset"), Balance.Value(d.to)))
		end
		table.insert(lines, c.id .. ": " .. table.concat(parts, ", "))
	end
	return lines, count
end

local function applyBalance()
	local result, why = readBalance()
	if not result then
		state.balanceReport = { lines = { why }, bad = {} }
		return
	end
	-- A MODE'S: its Balance module rewritten with what now differs from
	-- the weapon modules; the modules themselves are not touched.
	if result.mode then
		local profile = result.profile
		local fields = 0
		for _, c in ipairs(result.changes) do
			profile[c.id] = Balance.ModeFields(c.stats or {}, profile[c.id], c.values)
			fields = fields + #c.diff
		end
		local module = modeModule(result.mode, true)
		local bad = {}
		if not module then
			table.insert(bad, ("could not make %s's Balance module"):format(result.mode.name))
		else
			local ok = writeModule(module, nil, nil, Balance.ModeSource(result.mode.name, profile), result.mode.name .. " balance")
			if not ok then table.insert(bad, ("%s's Balance module could not be written"):format(result.mode.name)) end
		end
		for _, p in ipairs(result.problems) do table.insert(bad, ("line %d: %s"):format(p.line, p.text)) end
		state.balanceReport = {
			lines = { ("Applied %d change%s to %s's own numbers (%s's Balance module); the weapon modules are as they were."):format(
				fields, fields == 1 and "" or "s", result.mode.name, result.mode.name) },
			bad = bad,
		}
		return
	end
	local written, fields, bad = 0, 0, {}
	local token = History.Begin("Glacier: weapon balance")
	for _, c in ipairs(result.changes) do
		local text = CodeIndex.SourceOf(c.module) or ""
		local new = text
		for _, d in ipairs(c.diff) do
			local t, err = WeaponSource.Set(new, d.path, Balance.Literal(d.to))
			if t then
				new = t
				fields = fields + 1
			else
				table.insert(bad, ("%s: %s (%s)"):format(c.id, d.path, tostring(err)))
			end
		end
		if new ~= text then
			local ok = writeModule(c.module, nil, nil, new, c.id .. " balance")
			if ok then written = written + 1 else table.insert(bad, c.id .. ": could not be written") end
		end
	end
	History.Finish(token, true)
	for _, p in ipairs(result.problems) do table.insert(bad, ("line %d: %s"):format(p.line, p.text)) end
	state.balanceReport = {
		lines = { ("Applied %d change%s to %d weapon%s (one Ctrl+Z undoes it all)."):format(
			fields, fields == 1 and "" or "s", written, written == 1 and "" or "s") },
		bad = bad,
	}
end

local function balanceSection(body, ctx)
	local sec = UI.Section(body, "Balance: every pack's weapons", true)
	UI.Label(sec, "Every weapon's numbers as text, a line a weapon. Write puts them in a script and opens it: copy it out (to balance it yourself, or have it balanced), paste the edited lines back over it, then Check and Apply.", { dim = true, small = true })
	-- Whose numbers: the weapon modules', or a game mode's own.
	local modes = balanceModes()
	if #modes > 0 then
		local mr = UI.Row(sec)
		local current = currentMode()
		UI.Button(mr, "Weapon modules (every mode)", function()
			state.balanceMode = nil
			state.balanceReport = nil
			ctx.rebuild()
		end, { width = 190, kind = current == nil and "go" or "plain" })
		for _, m in ipairs(modes) do
			local mode = m
			UI.Button(mr, mode.name .. " only", function()
				state.balanceMode = mode.name
				state.balanceReport = nil
				ctx.rebuild()
			end, { width = 120, kind = (current and current.name == mode.name) and "go" or "plain" })
		end
		UI.Label(sec, current
			and ("%s's own numbers: written as %s has each weapon; Apply keeps only what differs from the weapon modules, in %s's Balance module, used while %s runs."):format(current.name, current.name, current.name, current.name)
			or "The weapon modules themselves: every mode uses these, unless a mode has its own.", { dim = true, small = true })
	end
	local r = UI.Row(sec)
	UI.Button(r, "Write and open", function()
		writeBalance()
		ctx.rebuild()
	end, { width = 130 })
	UI.Button(r, "Check", function()
		local result, why = readBalance()
		if not result then
			state.balanceReport = { lines = { why }, bad = {} }
		else
			local lines, count = describeChanges(result)
			table.insert(lines, 1, count == 0 and "Nothing would change." or ("%d change%s:"):format(count, count == 1 and "" or "s"))
			local bad = {}
			for _, p in ipairs(result.problems) do table.insert(bad, ("line %d: %s"):format(p.line, p.text)) end
			state.balanceReport = { lines = lines, bad = bad }
		end
		ctx.rebuild()
	end, { width = 80, kind = "plain" })
	UI.Button(r, "Apply", function()
		applyBalance()
		ctx.rebuild()
	end, { width = 80, kind = "go" })
	local report = state.balanceReport
	if report then
		for _, line in ipairs(report.lines or {}) do UI.Label(sec, line, { small = true }) end
		for _, line in ipairs(report.bad or {}) do UI.Label(sec, line, { small = true, color = "ErrorText" }) end
	end
end

--=====================================================================
-- SECTIONS
--=====================================================================

local function pickSection(body, ctx)
	local sec = UI.Section(body, state.mode == "items" and "Item" or "Weapon", false)
	local row = UI.Row(sec)
	local box = UI.TextBox(row, "search weapons", UDim.new(1, -170))
	box.Text = state.search
	box.FocusLost:Connect(function()
		state.search = box.Text
		ctx.rebuild()
	end)
	UI.Button(row, "Use selected", function()
		local sel = Selection:Get()[1]
		if sel and sel:IsA("ModuleScript") then
			state.module, state.offsets = sel, nil
			ctx.rebuild()
		else
			ctx.setStatus("Select a weapon's ModuleScript in the Explorer first", true)
		end
	end, { width = 90 })
	UI.Button(row, "Open", function()
		if state.module then Editor.Open(state.module) end
	end, { width = 60 })

	local list = weaponModules()
	local q = state.search:lower()
	local shown = 0
	for _, w in ipairs(list) do
		if q == "" or string.find(w.label:lower(), q, 1, true) then
			shown = shown + 1
			if shown <= 40 then
				local current = (w.module == state.module)
				UI.Item(sec, (current and "> " or "") .. w.label, { color = current and "BrightText" or nil, small = true }, function()
					state.module, state.offsets = w.module, nil
					state.anim = "Idle"
					ctx.rebuild()
				end)
			end
		end
	end
	if #list == 0 then
		UI.Label(sec, state.mode == "items"
			and "No items yet: none in a pack's Items folder or ReplicatedStorage.Items. Make one below, or load a pack (Packs tab)."
			or "No weapons yet: none in a pack's Weapons folder or ReplicatedStorage.Weapons. Make one below, or load a pack (Packs tab).", { dim = true, small = true })
	elseif shown > 40 then
		UI.Label(sec, ("...and %d more -- search to narrow"):format(shown - 40), { dim = true, small = true })
	end
end

local function animNames(stats)
	local names, seen = {}, {}
	for _, set in ipairs({ stats.viewmodelAnims, stats.puppetAnims }) do
		if type(set) == "table" then
			for name in pairs(set) do
				if not seen[name] then
					seen[name] = true
					table.insert(names, name)
				end
			end
		end
	end
	table.sort(names, function(a, b)
		if a == "Idle" then return true end
		if b == "Idle" then return false end
		return a < b
	end)
	return names
end

-- The offsets being edited, as the previews take them.
local function offsetFrames()
	local out = {}
	for _, f in ipairs(OFFSET_FIELDS) do
		if state.offsets and state.offsets[f.id] then out[f.id] = toCFrame(state.offsets[f.id]) end
	end
	return out
end

-- THE 3D VIEW'S CORNER: the weapon by itself, swinging round -- or HELD
-- (HeldView), every nudge seen as it is made, while the Position section is
-- open or once a view of it is picked.
local cornerFor = nil   -- what it is drawn for: { name, stats, model, mode }

local function drawCorner()
	local c = cornerFor
	if not c then
		ScenePreview.Hide("weapons")
		return
	end
	if not c.model then
		ScenePreview.Show("weapons", nil, c.name .. ": no model beside it to show")
		return
	end
	local held = state.corner == "held" or (state.corner == nil and UI.IsOpen("Position"))
	if held and c.stats and state.offsets then
		HeldView.Show("weapons", c.stats, c.model, {
			title = c.name .. "  --  held, live", view = state.view, anim = state.anim, playing = state.playing,
			offsets = offsetFrames(),
			onView = function(view)
				if view == "gun" then
					state.corner = "gun"
					drawCorner()
				else
					state.view, state.corner = view, "held"
					HeldView.Look(view)
					if state.preview then state.preview:SetView(view) end
				end
			end,
		})
		return
	end
	-- Held as the game holds it: upright, barrel forward (the same pose the
	-- shot test uses), swung around its side.
	local ok, pose = pcall(ShotTest.Held, c.model)
	ScenePreview.Show("weapons", c.model, c.mode == "items" and "item" or "weapon", {
		pivot = ok and pose or nil,
		sway = math.rad(50),
	})
end

-- An offset moved: both previews, turned to a view it shows in.
local function pushOffsets(field)
	local view = HeldView.For(field, state.view)
	if view ~= state.view then
		state.view = view
		if state.preview then state.preview:SetView(view) end
	end
	if not HeldView.On() then
		state.corner = "held"
		drawCorner()
	end
	HeldView.Look(view)
	local frames = offsetFrames()
	if state.preview then state.preview:SetOffsets(frames) end
	HeldView.Push(frames)
end

local function previewSection(body, ctx, stats)
	local sec = UI.Section(body, "Preview")
	UI.Label(sec, "Also in the corner of the 3D view, where it stays in sight as you scroll: pick a view here or there.", { dim = true, small = true })
	local views = UI.Row(sec)
	for _, v in ipairs(HeldView.VIEWS) do
		UI.Button(views, v[2], function()
			state.view, state.corner = v[1], "held"
			ctx.rebuild()
		end, { width = 60, active = state.view == v[1] })
	end

	local holder = UI.Block(sec)
	local preview = WeaponPreview.new(holder, 280)
	state.preview = preview
	preview:SetWeapon(stats, modelFor(state.module))
	preview:SetView(state.view)
	preview:SetOffsets(offsetFrames())

	local names = animNames(stats)
	if #names == 0 then
		UI.Label(sec, "No animations of its own (viewmodelAnims is empty): shown in the rest pose. In game it uses the shared set.", { dim = true, small = true })
		preview:LoadAnim(nil)
	else
		if not table.find(names, state.anim) then state.anim = names[1] end
		preview:LoadAnim(state.anim)
		local grid = UI.Grid(sec, 70, 22)
		for _, name in ipairs(names) do
			UI.Button(grid, name, function()
				state.anim = name
				ctx.rebuild()
			end, { active = state.anim == name })
		end
		local play = UI.Row(sec)
		UI.Button(play, state.playing and "Stop" or "Play", function()
			state.playing = not state.playing
			ctx.rebuild()
		end, { width = 60, active = state.playing })
		local function to(t)
			preview:SetTime(t)
			HeldView.SetTime(t)
		end
		UI.Button(play, "<", function() to(preview.time - 0.05) end, { width = 30 })
		UI.Button(play, ">", function() to(preview.time + 0.05) end, { width = 30 })
		UI.Button(play, "Start", function() to(0) end, { width = 50 })
		preview:SetPlaying(state.playing)
	end
end

-- One spinner: [-] value [+], nudging offset[i] by step.
local function spinner(row, get, set, step)
	UI.Button(row, "-", function() set(get() - step) end, { width = 18 })
	local box = UI.TextBox(row, "0", UDim.new(0, 46))
	box.Text = WeaponSource.Number(get())
	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n then set(n) else box.Text = WeaponSource.Number(get()) end
	end)
	UI.Button(row, "+", function() set(get() + step) end, { width = 18 })
	return box
end

local function positionSection(body, ctx, stats)
	-- (Opened or folded: the corner goes over to the weapon held, or back.)
	local sec = UI.Section(body, "Position", nil, nil, function()
		state.corner = nil
		drawCorner()
	end)
	UI.Label(sec, "Nudge and watch it move in the corner of the 3D view, which turns to the view that shows what you nudge. Then Save. Move is studs, Turn is degrees.", { dim = true, small = true })
	local steps = UI.Row(sec)
	UI.Label(steps, "Step", { width = UDim.new(0, 34), small = true })
	for _, s in ipairs({ 0.01, 0.05, 0.1, 0.5 }) do
		UI.Button(steps, WeaponSource.Number(s), function()
			state.moveStep = s
			ctx.rebuild()
		end, { width = 40, active = state.moveStep == s })
	end
	for _, s in ipairs({ 1, 5, 15 }) do
		UI.Button(steps, s .. "°", function()
			state.turnStep = s
			ctx.rebuild()
		end, { width = 36, active = state.turnStep == s })
	end

	for _, f in ipairs(OFFSET_FIELDS) do
		local group = UI.Block(sec)
		local o = state.offsets[f.id]
		local changed = not same(o, state.saved[f.id])
		UI.Label(group, f.label .. (changed and "  (not saved)" or "") .. "  --  " .. f.field, { bold = true, small = true })
		UI.Label(group, f.help, { dim = true, small = true })
		local boxes = {}
		local function row(title, first, step)
			local r = UI.Row(group)
			UI.Label(r, title, { width = UDim.new(0, 34), small = true })
			for i = first, first + 2 do
				local box
				box = spinner(r, function() return o[i] end, function(v)
					o[i] = math.floor(v * 10000 + 0.5) / 10000
					if boxes[i] then boxes[i].Text = WeaponSource.Number(o[i]) end
					pushOffsets(f.id)
				end, step)
				boxes[i] = box
			end
		end
		row("Move", 1, state.moveStep)
		row("Turn", 4, state.turnStep)
	end

	-- WHERE IT IS CARRIED (BodyGear): its `holster` spot, written at once.
	do
		local GearPoints = WeaponPreview.GearPoints
		local own = type(stats) == "table" and stats.holster or nil
		if own == false then own = "none" end
		local probe = {}
		for k, v in pairs(type(stats) == "table" and stats or {}) do
			if k ~= "holster" then probe[k] = v end
		end
		local auto = GearPoints.SpotFor(probe)
		UI.Label(sec, "Holster spot  --  holster" .. (own == nil and ("  (auto: " .. tostring(auto or "none") .. ")") or ""), { bold = true, small = true })
		local spots = UI.Row(sec)
		for _, sp in ipairs(GearPoints.SPOTS) do
			UI.Button(spots, sp.label, function()
				local text = CodeIndex.SourceOf(state.module) or ""
				local new, why
				if sp.value == nil then
					new, why = WeaponSource.Remove(text, "holster")
				else
					new, why = WeaponSource.Set(text, "holster", WeaponSource.Literal(sp.value))
				end
				if not new then
					ctx.setStatus("holster: " .. tostring(why), true)
					return
				end
				if new ~= text then writeModule(state.module, nil, nil, new, state.module.Name .. ".holster") end
				state.view, state.corner = "holster", "held"
				ctx.setStatus("holster: " .. sp.label)
				ctx.rebuild()
			end, { width = 74, active = own == sp.value })
		end
	end

	local actions = UI.Row(sec)
	UI.Button(actions, "Save to module", function()
		local wrote = {}
		for _, f in ipairs(OFFSET_FIELDS) do
			if not same(state.offsets[f.id], state.saved[f.id]) then
				local ok, why = setField(state.module, f.field, WeaponSource.Literal(state.offsets[f.id]))
				if not ok then
					ctx.setStatus(f.field .. ": " .. tostring(why), true)
					return
				end
				table.insert(wrote, f.field)
			end
		end
		state.offsets = nil
		ctx.setStatus(#wrote > 0 and ("Saved " .. table.concat(wrote, ", ")) or "Nothing changed")
		ctx.rebuild()
	end, { width = 120, active = true })
	UI.Button(actions, "Revert", function()
		state.offsets = nil
		ctx.rebuild()
	end, { width = 70 })
	UI.Button(actions, "Zero all", function()
		for _, f in ipairs(OFFSET_FIELDS) do state.offsets[f.id] = { 0, 0, 0, 0, 0, 0 } end
		ctx.rebuild()
	end, { width = 70 })
	UI.Label(sec, "In a running game the body offsets also take weapon_bodyoffset in the console (sv_cheats 1).", { dim = true, small = true })
end

local function statsSection(body, ctx, stats, fields)
	local sec = UI.Section(body, "Stats")
	UI.Label(sec, "As written in the module. Change a value and press Enter: only that value is rewritten.", { dim = true, small = true })
	local text = CodeIndex.SourceOf(state.module) or ""
	local parsed, why = WeaponSource.Parse(text)
	if not parsed then
		UI.Label(sec, "Cannot read this module: " .. tostring(why), { color = "ErrorText" })
		return
	end
	local classes = ammoClasses()
	local charging = WeaponSource.Get(text, "fireMode") == "\"charge\""
	local bursting = WeaponSource.Get(text, "fireMode") == "\"burst\""
	local shelling = WeaponSource.Get(text, "reloadStyle") == "\"shell\""
	local only = { charge = charging, burst = bursting, shell = shelling }
	for _, f in ipairs(fields or STAT_FIELDS) do
		local path, kind, note = f[1], f[2], f[3]
		local written = WeaponSource.Get(text, path)
		-- Charge, burst and shell settings: only for a weapon that does that.
		if not (f[4] and not only[f[4]]) then
			local r = UI.Row(sec)
			UI.Label(r, path, { width = UDim.new(0, 130), small = true })
			local function write(literal)
				local ok, err = setField(state.module, path, literal)
				if ok then
					ctx.setStatus(("%s = %s"):format(path, literal))
				else
					ctx.setStatus(path .. ": " .. tostring(err), true)
				end
				ctx.rebuild()
			end
			if kind == "bool" then
				local on = written == "true"
				UI.Button(r, written and (on and "true" or written) or "(not set)", function()
					write(on and "false" or "true")
				end, { width = 90, active = on })
			elseif kind == "slot" or kind == "ammo" or kind == "firemode" or kind == "reloadstyle" then
				local options = {}
				if kind == "slot" then
					options = SLOTS
				elseif kind == "firemode" then
					options = { "none", "charge", "burst" }
				elseif kind == "reloadstyle" then
					options = { "none", "shell" }
				else
					table.insert(options, "none")
					for _, c in ipairs(classes) do table.insert(options, c.key) end
				end
				local current = written and string.match(written, "^[\"'](.-)[\"']$") or (written == "nil" and "none") or written
				UI.Button(r, current or "(not set)", function()
					local index = table.find(options, current) or 0
					local nextOne = options[index % #options + 1]
					if nextOne == "none" then write("nil") else write(string.format("%q", nextOne)) end
				end, { width = 90 })
			elseif kind == "text" then
				-- A name: written as a string; emptied, taken out.
				local shown = written and (string.match(written, "^[\"'](.-)[\"']$") or written) or ""
				local box = UI.TextBox(r, "(not set)", UDim.new(0, 90))
				box.Text = shown
				box.FocusLost:Connect(function(enter)
					if not enter then return end
					local t = box.Text:match("^%s*(.-)%s*$")
					if t == shown then return end
					if t == "" then write("nil") else write(string.format("%q", t)) end
				end)
			else
				local box = UI.TextBox(r, "(not set)", UDim.new(0, 90))
				box.Text = written or ""
				box.FocusLost:Connect(function(enter)
					if not enter then return end
					local t = box.Text:match("^%s*(.-)%s*$")
					if t == (written or "") then return end
					if t == "" then
						box.Text = written or ""
						return
					end
					if not tonumber(t) and t ~= "math.huge" then
						ctx.setStatus(path .. " takes a number", true)
						box.Text = written or ""
						return
					end
					write(t)
				end)
			end
			UI.Label(r, note, { width = UDim.new(1, -230), dim = true, small = true })
		end
	end
	if charging then
		UI.Label(sec, "A charge weapon also takes the sounds ChargeStart, ChargeReady and ChargeCancel and the animation Charge (Animations & sounds, above).", { dim = true, small = true })
	end
	if shelling then
		UI.Label(sec, "A shell-by-shell reload takes the animations ReloadStart, ReloadShell (each round) and ReloadEnd and the same sounds (Animations & sounds, above); any missing are skipped, and with no ReloadShell, Reload plays for each round.", { dim = true, small = true })
	end
end

-- DAMAGE BY LIMB (ReplicatedStorage.GlacierModules.LimbDamage): what a hit on each part of
-- a body counts, times the weapon's damage -- written as
-- limbDamage = { Head = 4, ... }. A limb left empty takes the weapon's
-- class's (its ammo type's) default, shown greyed in the box.
local function limbSection(body, ctx, stats)
	local sec = UI.Section(body, "Damage by limb", true)
	local found = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("LimbDamage")
	local okLD, LD = false, nil
	if found and found:IsA("ModuleScript") then okLD, LD = pcall(require, found) end
	if not (okLD and type(LD) == "table" and LD.KEYS) then
		UI.Label(sec, "ReplicatedStorage.GlacierModules.LimbDamage is not in the place (sync the engine).", { small = true, color = "ErrorText" })
		return
	end
	local text = CodeIndex.SourceOf(state.module) or ""
	local class = LD.ClassOf(stats)
	UI.Label(sec, ("Times the damage, for a hit on each part. Empty: its class's -- %s -- in grey. Press Enter to write it. A game mode's own rule (Zombies hits legs in full) is over the class's, never over what you write here.")
		:format(class and ("\"" .. class .. "\" (its ammo type)") or "none, so Counter-Strike's"), { small = true, dim = true })
	local function write(new, what)
		if not new then
			ctx.setStatus(tostring(what), true)
			return
		end
		if new ~= text then
			local ok, err = writeModule(state.module, nil, nil, new, state.module.Name .. " - limb damage")
			if not ok then
				ctx.setStatus(tostring(err), true)
				return
			end
		end
		ctx.setStatus(what)
		ctx.rebuild()
	end
	for _, key in ipairs(LD.KEYS) do
		local path = "limbDamage." .. key
		local written = WeaponSource.Get(text, path)
		local r = UI.Row(sec)
		UI.Label(r, LD.PART[key], { width = UDim.new(0, 90), small = true })
		local box = UI.TextBox(r, tostring(LD.Default(stats, key)), UDim.new(0, 60))
		box.Text = written or ""
		box.FocusLost:Connect(function(enter)
			if not enter then return end
			local t = string.match(box.Text, "^%s*(.-)%s*$")
			if t == (written or "") then return end
			if t == "" then
				local new, why = WeaponSource.Remove(text, path)
				write(new, new and (LD.PART[key] .. ": the class's again") or why)
			elseif not tonumber(t) or tonumber(t) < 0 then
				box.Text = written or ""
				ctx.setStatus(LD.PART[key] .. " takes a number, 0 or more", true)
			else
				local new, why = WeaponSource.Set(text, path, t)
				write(new, new and (("%s = %s"):format(path, t)) or why)
			end
		end)
		UI.Label(r, written and "this weapon's" or "class default", { dim = true, small = true, width = UDim.new(1, -170) })
	end
	local r = UI.Row(sec)
	UI.Button(r, "All back to the class's", function()
		local new, why = WeaponSource.Remove(text, "limbDamage")
		write(new, new and "limbDamage taken out: the class's for every limb" or why)
	end, { width = 170 })
end

-- KNIFE TRAIL (ReplicatedStorage.GlacierModules.KnifeTrail): a melee weapon's swing leaves
-- a streak between two attachments on its blade, TrailTip and TrailBase, on
-- the weapon's own model. Made from the game's own guess, then moved here
-- (or with Studio's Move tool: Select).
local function trailSection(body, ctx)
	local sec = UI.Section(body, "Knife trail", true)
	local model = state.module and modelFor(state.module)
	if not model then
		UI.Label(sec, "This weapon has no model to put the trail's points on.", { small = true, color = "ErrorText" })
		return
	end
	local found = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("KnifeTrail")
	local okKT, KT = false, nil
	if found and found:IsA("ModuleScript") then okKT, KT = pcall(require, found) end
	if not (okKT and type(KT) == "table" and KT.Find) then
		UI.Label(sec, "ReplicatedStorage.GlacierModules.KnifeTrail is not in the place (sync the engine).", { small = true, color = "ErrorText" })
		return
	end
	UI.Label(sec, "Its swing leaves a streak between two points on the blade: TrailTip (the point) and TrailBase (back along it), attachments on the blade's part. Without them the game guesses each time: the end of the knife furthest from the grip, and a third of the way back.", { small = true, dim = true })
	local tip, base = KT.Find(model)
	local function where(att)
		if not att then return "not set (guessed in game)" end
		local p = att.Position
		return ("%s  (%s, %s, %s)"):format(att.Parent and att.Parent.Name or "?",
			WeaponSource.Number(math.floor(p.X * 100 + 0.5) / 100), WeaponSource.Number(math.floor(p.Y * 100 + 0.5) / 100),
			WeaponSource.Number(math.floor(p.Z * 100 + 0.5) / 100))
	end
	UI.Label(sec, "Tip: " .. where(tip), { small = true })
	UI.Label(sec, "Base: " .. where(base), { small = true })
	local r = UI.Row(sec)
	UI.Button(r, (tip or base) and "Guess them again" or "Make them", function()
		-- Where the hand holds it: its handle's GripAttachment, else the handle.
		local handle = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		local grip = handle and handle:FindFirstChild("GripAttachment")
		local hand = (grip and grip:IsA("Attachment") and grip.WorldPosition) or (handle and handle.Position) or nil
		local ok, why = History.Record("Glacier: knife trail points on " .. model.Name, function()
			if tip then tip:Destroy() end
			if base then base:Destroy() end
			KT.Points(model, hand)
		end)
		local t = KT.Find(model)
		if ok and t then Selection:Set({ t }) end
		ctx.setStatus(ok and "TrailTip and TrailBase made on the blade -- move them (Select, then Studio's Move tool) or nudge them below" or tostring(why), not ok)
		ctx.rebuild()
	end, { width = 140, kind = (tip or base) and nil or "go" })
	if tip then UI.Button(r, "Select tip", function() Selection:Set({ tip }) end, { width = 80 }) end
	if base then UI.Button(r, "Select base", function() Selection:Set({ base }) end, { width = 86 }) end
	if tip or base then
		UI.Button(r, "Remove", function()
			History.Record("Glacier: remove knife trail points", function()
				if tip then tip:Destroy() end
				if base then base:Destroy() end
			end)
			ctx.setStatus("Trail points removed: the game guesses them again")
			ctx.rebuild()
		end, { width = 70, kind = "danger" })
	end
	-- Nudged in its part's own space (studs; Position's Step above).
	local step = state.moveStep or 0.05
	local function nudge(label, att)
		if not att then return end
		local row = UI.Row(sec)
		UI.Label(row, label, { width = UDim.new(0, 34), small = true })
		for axis = 1, 3 do
			spinner(row, function()
				local p = att.Position
				return axis == 1 and p.X or axis == 2 and p.Y or p.Z
			end, function(v)
				local p = att.Position
				local x, y, z = p.X, p.Y, p.Z
				if axis == 1 then x = v elseif axis == 2 then y = v else z = v end
				History.Record("Glacier: move " .. att.Name, function() att.Position = Vector3.new(x, y, z) end)
				ctx.rebuild()
			end, step)
		end
	end
	nudge("Tip", tip)
	nudge("Base", base)
end

-- ANIMATE: a rig in the workspace to animate this weapon on in Studio's
-- Animation Editor, holding it as the game does (AnimRig).
local HOW = {
	attachment = "held at its GripAttachment, as in game",
	module = "held at the module's grip, as in game",
	placed = "it has no grip yet -- the arms are out ahead: move the weapon (selected) into the right hand, then press Lock grip (the arms go back down, the grip as you set it)",
}

local function animateSection(body, ctx, stats)
	local sec = UI.Section(body, "2. Animation rig")
	local model = (state.module and modelFor(state.module)) or state.rigModel
	local name = (model and model.Name) or (state.module and state.module.Name)
	local rig = (name and AnimRig.Find(name)) or AnimRig.FromSelection()

	local function build(m, st)
		local made, how = AnimRig.Build(m, st)
		if not made then
			ctx.setStatus(tostring(how), true)
		else
			ctx.setStatus(("%s: %s"):format(made.Name, HOW[how] or tostring(how)), how == "placed")
		end
		ctx.rebuild()
	end

	if not rig then
		UI.Label(sec, "Builds the game's first-person arms in the workspace, in front of the camera, with this weapon in the right hand -- held where the game holds it -- and puts the camera at the eyes. Then animate it in the Animation Editor.", { dim = true, small = true })
		if model then
			local pieces = AnimRig.Pieces(model)
			local moving = 0
			for _, p in ipairs(pieces) do
				if p.joint then moving = moving + 1 end
			end
			if moving == 0 and #pieces > 0 then
				UI.Label(sec, "None of its parts move yet: step 1 first (unless nothing on it should, a knife). Applying it later remakes the rig's copy anyway.", { color = "WarningText", small = true })
			end
		end
		local row = UI.Row(sec)
		if model then
			UI.Button(row, "Make animation rig", function() build(model, stats) end, { width = 150, active = true })
		elseif state.module then
			UI.Label(sec, state.module.Name .. " has no model beside it (a Model of the same name).", { color = "ErrorText", small = true })
		end
		UI.Button(row, "From selected model", function()
			local sel = Selection:Get()[1]
			if sel and sel:IsA("Model") then
				build(sel, nil)
			else
				ctx.setStatus("Select the weapon's Model first", true)
			end
		end, { width = 140 })
		return
	end

	local locked = AnimRig.Locked(rig)
	UI.Label(sec, ("%s -- %s"):format(rig.Name, locked and "the weapon is held" or "the weapon is loose: move it into the hand"),
		{ color = locked and "BrightText" or "WarningText" })
	local row = UI.Row(sec)
	if locked then
		UI.Button(row, "Move weapon", function()
			local ok, why = AnimRig.Unlock(rig)
			ctx.setStatus(ok and "Loose, the arms out ahead -- move the weapon (selected), then Lock grip" or tostring(why), not ok)
			ctx.rebuild()
		end, { width = 110 })
	else
		UI.Button(row, "Lock grip here", function()
			local ok, why = AnimRig.LockGrip(rig)
			ctx.setStatus(ok and ("Grip locked -- " .. tostring(why)) or tostring(why), not ok)
			ctx.rebuild()
		end, { width = 120, active = true })
	end
	UI.Button(row, "Eyes", function()
		AnimRig.Eyes(rig)
	end, { width = 60 })
	UI.Button(row, "Select", function()
		Selection:Set({ rig })
	end, { width = 60 })
	UI.Button(row, "Remove", function()
		AnimRig.Remove(rig)
		ctx.setStatus("Rig removed")
		ctx.rebuild()
	end, { width = 70 })
	UI.Label(sec, "Lock grip here: where the weapon sits now becomes where the hand holds it -- a GripAttachment on its handle, on this copy and on the weapon's own model, so the game holds it there too.", { dim = true, small = true })
	UI.Label(sec, "Then: Avatar tab > Animation Editor > click the rig. Animate, publish, and put each id in the module's viewmodelAnims (Idle, Equip, Fire, Reload, Inspect...). Keyframe the arms and the weapon (its WeaponGrip joint).", { dim = true, small = true })
end

-- MOVING PARTS: which of the weapon's parts the Animation Editor can move
-- (AnimRig.Rig), ticked here and applied to the weapon's own model.
-- The weapon Model a selection is in: the one selected, or the outermost
-- Model around a selected part (not a magazine inside it), never a rig.
local function selectedWeaponModel()
	local sel = Selection:Get()[1]
	local found = nil
	local node = sel
	while node and node ~= game and node ~= workspace do
		if node:IsA("Model") then
			if node:GetAttribute("GlacierAnimRig") then return nil end
			found = node
		elseif found then
			break
		end
		node = node.Parent
	end
	return found
end

-- Redrawn when the weapon being made animatable changes shape (a part put
-- in a Model, renamed, added): the list is of what is there now.
local watch = { model = nil, conns = {}, queued = false }
local function watchModel(model, ctx)
	for _, c in ipairs(watch.conns) do c:Disconnect() end
	watch.conns, watch.model = {}, model
	if not model then return end
	local function soon()
		if watch.queued then return end
		watch.queued = true
		task.delay(0.3, function()
			watch.queued = false
			if watch.model == model then ctx.rebuild() end
		end)
	end
	table.insert(watch.conns, model.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") or d:IsA("Model") then soon() end
	end))
	table.insert(watch.conns, model.DescendantRemoving:Connect(function(d)
		if d:IsA("BasePart") or d:IsA("Model") then soon() end
	end))
	for _, d in ipairs(model:GetChildren()) do
		table.insert(watch.conns, d:GetPropertyChangedSignal("Name"):Connect(soon))
	end
end

local ROLE_TEXT = { held = "Held", moves = "Moves", fixed = "Fixed" }

local function movingSection(body, ctx)
	local model = (state.module and modelFor(state.module)) or state.rigModel
	if model and not model.Parent then
		state.rigModel = nil
		model = nil
	end
	local rig = (model and AnimRig.Find(model.Name)) or AnimRig.FromSelection()
	if not model and rig then model = AnimRig.SourceOf(rig) end
	if rig and AnimRig.SourceOf(rig) ~= model then rig = nil end
	watchModel(model, ctx)

	local sec = UI.Section(body, "1. Make it animatable")
	UI.Label(sec, "A weapon is animatable when one piece is HELD -- the hand grips it and the rest hangs off it (the body, the frame) -- each piece that MOVES (a bolt, a magazine, a slide) is joined to it by a Motor6D the Animation Editor can key, and everything else is FIXED (welded).", { dim = true, small = true })
	UI.Label(sec, "A piece is what is directly in the weapon: a part, or a Model. A Model is one piece -- put parts that move together in one (a magazine and its rounds; a body of many unions).", { dim = true, small = true })
	if not model then
		local row = UI.Row(sec)
		UI.Button(row, "Use selected model", function()
			local m = selectedWeaponModel()
			if m then
				state.rigModel = m
				state.roles[m] = nil
			else
				ctx.setStatus("Select the weapon's Model, or a part of it, first", true)
			end
			ctx.rebuild()
		end, { width = 140, active = true })
		UI.Label(sec, "Pick a weapon above, or select its Model (anywhere: the workspace, a pack).", { dim = true, small = true })
		return
	end

	local head = UI.Row(sec)
	UI.Label(head, model:GetFullName(), { width = UDim.new(1, -70), small = true, bold = true })
	if state.rigModel == model and not state.module then
		UI.Button(head, "Clear", function()
			state.rigModel = nil
			ctx.rebuild()
		end, { width = 60 })
	end

	local pieces = AnimRig.Pieces(model)
	if #pieces == 0 then
		UI.Label(sec, model.Name .. " has no parts.", { color = "ErrorText", small = true })
		return
	end
	local roles = state.roles[model]
	if roles then
		-- Pieces that came or went since: guessed for, or forgotten.
		local guess = nil
		for _, p in ipairs(pieces) do
			if not roles[p.key] then
				guess = guess or AnimRig.Roles(model, pieces)
				roles[p.key] = guess[p.key] == "held" and "fixed" or guess[p.key]
			end
		end
	else
		roles = AnimRig.Roles(model, pieces)
		state.roles[model] = roles
	end

	if AnimRig.IsRigged(model) then
		local movers = {}
		for _, p in ipairs(pieces) do
			if p.joint then table.insert(movers, p.name) end
		end
		local heldName = model.PrimaryPart and model.PrimaryPart.Name or "?"
		UI.Label(sec, ("Animatable: held by %s; moves: %s"):format(heldName, #movers > 0 and table.concat(movers, ", ") or "nothing"),
			{ color = "BrightText", small = true })
	else
		UI.Label(sec, "Not animatable yet: choose a role for each piece and press Make animatable.", { color = "WarningText", small = true })
	end

	-- One row a piece: its name (click: select it) and its role.
	local heldCount, names = 0, {}
	for _, p in ipairs(pieces) do
		local role = roles[p.key] or "fixed"
		if role == "held" then heldCount = heldCount + 1 end
		if role == "moves" then names[p.part.Name] = (names[p.part.Name] or 0) + 1 end
		local row = UI.Row(sec)
		local label = p.name .. (p.isModel and ("  [%d parts]"):format(#p.parts) or "")
		local nameButton = UI.Button(row, label, function()
			Selection:Set({ p.inst })
		end, { left = true })
		nameButton.Size = UDim2.new(1, -198, 1, 0)
		nameButton.TextTruncate = Enum.TextTruncate.AtEnd
		nameButton.TextSize = 13
		for _, r in ipairs({ "held", "moves", "fixed" }) do
			UI.Button(row, ROLE_TEXT[r], function()
				if r == "held" then
					for k, v in pairs(roles) do
						if v == "held" then roles[k] = "fixed" end
					end
				end
				roles[p.key] = r
				ctx.rebuild()
			end, { width = 60, active = role == r })
		end
	end
	if heldCount ~= 1 then
		UI.Label(sec, "Choose one piece as Held.", { color = "WarningText", small = true })
	end
	for name, n in pairs(names) do
		if n > 1 then
			UI.Label(sec, ("%d moving pieces are named %q: animations find a joint by its part's name -- rename them."):format(n, name), { color = "WarningText", small = true })
		end
	end

	local row = UI.Row(sec)
	UI.Button(row, "Make animatable", function()
		local ok, why = AnimRig.Rig(model, roles, rig)
		ctx.setStatus(ok and (model.Name .. ": " .. tostring(why)) or tostring(why), not ok)
		if ok then state.roles[model] = nil end
		ctx.rebuild()
	end, { width = 130, active = heldCount == 1 })
	UI.Button(row, "Selected move", function()
		local marked = 0
		for _, inst in ipairs(Selection:Get()) do
			local key = AnimRig.PieceKeyOf(inst, pieces, model)
			if not key and rig then
				local copy = AnimRig.WeaponOf(rig)
				key = copy and AnimRig.PieceKeyOf(inst, pieces, copy)
			end
			if key and roles[key] ~= "held" then
				roles[key] = "moves"
				marked = marked + 1
			end
		end
		ctx.setStatus(marked > 0 and ("%d set to move -- Make animatable to apply"):format(marked) or "Select pieces of the weapon first", marked == 0)
		ctx.rebuild()
	end, { width = 110 })
	UI.Button(row, "Guess", function()
		state.roles[model] = AnimRig.Guess(model)
		ctx.rebuild()
	end, { width = 60 })
	UI.Label(sec, "Guess: Held is what is named like a body or frame (else the biggest piece); Moves is what is named like Mag, Bolt, Slide, Trigger, Release, Charging, Hammer... Make animatable again any time to change it.", { dim = true, small = true })
end

-- ANIMATIONS & SOUNDS: the module's viewmodelAnims and sounds, one row
-- each (its asset id: change it and press Enter; Play; x to take it out),
-- and a list to add one from.
local ANIM_SLOTS = { "Idle", "Walk", "Jump", "Equip", "Fire", "Reload", "ReloadEmpty", "ReloadStart", "ReloadShell", "ReloadEnd", "Inspect", "Charge",
	"ScopeIn", "ScopeIdle", "ScopeFire", "ScopeOut", "Aim", "AimIdle", "AimWalk", "FireAim" }
local ANIM_LOOPED = { Idle = true, Walk = true, Jump = true, ScopeIdle = true, AimIdle = true, AimWalk = true }
local SOUND_SLOTS = { "Fire", "FireDistant", "FireUpgraded", "DryFire", "Reload", "ReloadEmpty", "ReloadStart", "ReloadShell", "ReloadEnd", "Equip", "Inspect", "ChargeStart", "ChargeReady", "ChargeCancel", "ScopeIn", "ScopeOut", "AimIn", "AimOut" }
local SLOT_NOTE = {
	Idle = "held still", Walk = "while moving", Jump = "in the air", Equip = "drawing it",
	Fire = "each shot", FireDistant = "a shot heard far off, past its range (none: Fire, muffled)",
	FireUpgraded = "each shot once upgraded (Zombies' Upgrader; none: the game's upgraded shot)", Reload = "reloading", Inspect = "inspecting (F)", Charge = "while charging (charge weapons)",
	DryFire = "the trigger on an empty gun", ChargeStart = "the wind-up as a charge starts, cut off on release",
	ChargeReady = "fully charged", ChargeCancel = "let go too soon", ScopeIn = "aiming in", ScopeOut = "aiming out",
	ScopeIdle = "held while scoped in", ScopeFire = "each shot while scoped in",
	Aim = "aiming down the sights: played once going in and held on its last frame, backwards coming out",
	AimIdle = "held while aimed down the sights (none: the arms are frozen while aimed)",
	AimWalk = "walking while aimed down the sights (none: AimIdle, or frozen)",
	FireAim = "each shot aimed down the sights (none: no fire animation while aimed)",
	AimIn = "a sound as you aim (the animation is Aim, above)", AimOut = "a sound as you stop aiming",
}
local SLOTS = { viewmodelAnims = ANIM_SLOTS, sounds = SOUND_SLOTS }
local ASK_FOR = 4          -- seconds Roblox has to say what an id is; then it is taken as given
local OTHER = "Other..."

local function assetId(text)
	local digits = string.match(text or "", "(%d%d%d%d+)")
	return digits and ("rbxassetid://" .. digits) or nil
end

local function idOf(v)
	if type(v) == "table" then return v.id end
	if type(v) == "string" then return v end
	return nil
end

local function makeAnim(name)
	return function(literal)
		if ANIM_LOOPED[name] then return "{ id = " .. literal .. ", looped = true }" end
		return "{ id = " .. literal .. ", looped = false, priority = Enum.AnimationPriority.Action3 }"
	end
end

local function makeSound()
	return function(literal) return "{ id = " .. literal .. ", volume = 0.6 }" end
end

local function rewrite(ctx, label, change)
	local text = CodeIndex.SourceOf(state.module) or ""
	local new, why = change(text)
	if not new then
		ctx.setStatus(tostring(why), true)
		return
	end
	if new ~= text then
		local ok, err = writeModule(state.module, nil, nil, new, state.module.Name .. "." .. label)
		if not ok then
			ctx.setStatus(tostring(err), true)
			return
		end
	end
	ctx.setStatus("Wrote " .. label)
	ctx.rebuild()
end

-- `go()` once `id` is known to be what the slot wants. One that is not is
-- refused, with what it is and where it goes, and is put in that slot's box.
local function checked(ctx, id, field, slot, go)
	local module, settled = state.module, false
	local function finish(kind, name)
		if settled then return end
		settled = true
		if state.module ~= module then return end      -- another weapon by now
		local why, other, to = AssetKind.Refuse(kind, name, field, slot, SLOTS)
		if not why then
			go()
			return
		end
		ctx.setStatus(why, true)
		if to then
			state.pick[other] = to
			state.paste = { field = other, slot = to, id = id }
			ctx.rebuild()
		end
	end
	ctx.setStatus("Checking the id...")
	task.delay(ASK_FOR, finish)
	task.spawn(function() finish(AssetKind.Of(id)) end)
end

local function mediaSection(body, ctx, stats)
	local sec = UI.Section(body, "Animations & sounds")
	UI.Label(sec, "Paste an asset id (a number, rbxassetid://..., or a link to it) and press Enter. Add one from the list.", { dim = true, small = true })

	local function group(title, field, slots, make, isSound)
		UI.Label(sec, title, { bold = true, small = true })
		local current = type(stats[field]) == "table" and stats[field] or {}
		local names = {}
		for _, n in ipairs(slots) do
			if current[n] ~= nil then table.insert(names, n) end
		end
		local extra = {}
		for n in pairs(current) do
			if type(n) == "string" and not table.find(slots, n) then table.insert(extra, n) end
		end
		table.sort(extra)
		for _, n in ipairs(extra) do table.insert(names, n) end

		for _, n in ipairs(names) do
			local r = UI.Row(sec)
			UI.Label(r, n, { width = UDim.new(0, 92), small = true })
			local was = idOf(current[n]) or ""
			local box = UI.TextBox(r, "asset id", UDim.new(1, isSound and -262 or -166))
			box.Text = was
			box.FocusLost:Connect(function(enter)
				if not enter or box.Text == was then return end
				local id = assetId(box.Text)
				if not id then
					ctx.setStatus("Not an asset id -- paste a number, or rbxassetid://...", true)
					box.Text = was
					return
				end
				checked(ctx, id, field, n, function()
					rewrite(ctx, field .. "." .. n, function(text)
						return WeaponSource.SetEntryId(text, field .. "." .. n, id, make(n))
					end)
				end)
			end)
			if isSound then
				-- Its volume: what you hear of it, and everyone else too.
				local volWas = type(current[n]) == "table" and tonumber(current[n].volume) or nil
				local vol = UI.TextBox(r, "0.5", UDim.new(0, 46))
				vol.Text = volWas and WeaponSource.Number(volWas) or ""
				vol.FocusLost:Connect(function(enter)
					if not enter then return end
					local v = tonumber(vol.Text)
					if not v then
						ctx.setStatus("Volume: a number, 0 to 10 (0.5 if left empty)", true)
						vol.Text = volWas and WeaponSource.Number(volWas) or ""
						return
					end
					v = math.clamp(v, 0, 10)
					if volWas and math.abs(v - volWas) < 1e-6 then return end
					rewrite(ctx, field .. "." .. n .. ".volume", function(text)
						return WeaponSource.SetEntryNumber(text, field .. "." .. n, "volume", v)
					end)
				end)
				UI.Button(r, "Play", function()
					local v = tonumber(vol.Text) or volWas or 0.5
					local ok, why = SoundWriter.Preview(idOf(current[n]), function(played, message)
						ctx.setStatus(message .. (" at volume %s"):format(WeaponSource.Number(v)), not played)
					end, v)
					if ok then ctx.setStatus("Loading " .. n .. "...") else ctx.setStatus(tostring(why), true) end
				end, { width = 40 })
			end
			UI.Button(r, "x", function()
				rewrite(ctx, field .. "." .. n .. " (removed)", function(text)
					return WeaponSource.Remove(text, field .. "." .. n)
				end)
			end, { width = 28 })
		end
		if #names == 0 then UI.Label(sec, "(none)", { dim = true, small = true }) end

		-- The add row: what (a list), its id, Add.
		local missing = {}
		for _, n in ipairs(slots) do
			if current[n] == nil then table.insert(missing, n) end
		end
		table.insert(missing, OTHER)
		local chosen = state.pick[field]
		if not chosen or not table.find(missing, chosen) then chosen = missing[1] end
		state.pick[field] = chosen
		local r = UI.Row(sec)
		UI.Button(r, chosen .. "  v", function()
			state.dropOpen = (state.dropOpen ~= field) and field or nil
			ctx.rebuild()
		end, { width = 120, left = true })
		local nameBox = nil
		if chosen == OTHER then
			nameBox = UI.TextBox(r, "name", UDim.new(0, 80))
			nameBox.Text = state.customName[field] or ""
			nameBox.FocusLost:Connect(function() state.customName[field] = nameBox.Text end)
		end
		local idBox = UI.TextBox(r, "asset id", UDim.new(1, chosen == OTHER and -268 or -182))
		-- (One just refused in the other half: ready to Add here.)
		local paste = state.paste
		if paste and paste.field == field and paste.slot == chosen then idBox.Text = paste.id end
		UI.Button(r, "Add", function()
			local name = chosen
			if chosen == OTHER then
				name = (nameBox and nameBox.Text or ""):match("^%s*(.-)%s*$")
				if not name:match("^[%a_][%w_]*$") then
					ctx.setStatus("Give it a name: letters, digits and _, starting with a letter", true)
					return
				end
			end
			local id = assetId(idBox.Text)
			if not id then
				ctx.setStatus("Paste its asset id first", true)
				return
			end
			checked(ctx, id, field, name, function()
				state.paste = nil
				state.customName[field] = nil
				state.dropOpen = nil
				rewrite(ctx, field .. "." .. name, function(text)
					return WeaponSource.SetEntryId(text, field .. "." .. name, id, make(name))
				end)
			end)
		end, { width = 50, active = true })
		if state.dropOpen == field then
			for _, o in ipairs(missing) do
				UI.Item(sec, "      " .. o .. (SLOT_NOTE[o] and ("  --  " .. SLOT_NOTE[o]) or ""),
					{ small = true, color = o == chosen and "BrightText" or nil }, function()
						state.pick[field] = o
						state.dropOpen = nil
						ctx.rebuild()
					end)
			end
		end
	end

	group("Animations (viewmodelAnims)", "viewmodelAnims", ANIM_SLOTS, makeAnim, false)
	group("Sounds", "sounds", SOUND_SLOTS, makeSound, true)
	UI.Label(sec, "The box after a sound's id is its volume (0.5 when empty): yours, and what others hear of it. Others hear a sound only when it has a netKey (a sound key, as Fire's fire_<weapon>): set that in the module.", { dim = true, small = true })
end

-- RECOIL: the pattern as a spray (each shot's pull on the aim, degrees:
-- right, up), dragged or nudged point by point, made from a preset or
-- reshaped, then saved into recoil.pattern; and the camera's kick on the
-- first shot (recoil.firstShotKick: the view only).
local function round(v) return math.floor(v * 20 + 0.5) / 20 end

local PRESETS = {
	{ "Climb", function(n)
		local out = {}
		for i = 1, n do
			local k = i - 1
			table.insert(out, { 0, math.min(k, 8) * 0.9 + math.max(0, k - 8) * 0.15 })
		end
		return out
	end },
	{ "S-curve", function(n)
		local out = {}
		for i = 1, n do
			local k = i - 1
			table.insert(out, { 2.5 * math.sin(k / n * math.pi * 2) * math.min(1, k / 6), 7 * (1 - math.exp(-k / 5)) + 0.08 * k })
		end
		return out
	end },
	{ "Zigzag", function(n)
		local out = {}
		for i = 1, n do
			local k = i - 1
			local side = (k % 2 == 0) and -0.6 or 0.6
			table.insert(out, { side * math.min(1, k / 4) + k * 0.03, 6 * (1 - math.exp(-k / 6)) })
		end
		return out
	end },
	{ "Kick", function()
		return { { 0, 0 }, { 0, 3.5 }, { 0.3, 5 }, { 0.6, 6 } }
	end },
}

local function recoilSection(body, ctx, stats)
	if tonumber(stats.magSize) == math.huge or (tonumber(stats.range) or 500) < 20 then return end   -- melee
	local sec = UI.Section(body, "Recoil")
	local work = state.recoil
	if not work or work.module ~= state.module then
		work = { module = state.module, points = {}, selected = nil, dirty = false }
		local rec = type(stats.recoil) == "table" and stats.recoil or {}
		if type(rec.pattern) == "table" then
			for _, v in ipairs(rec.pattern) do
				if typeof(v) == "Vector2" then table.insert(work.points, { v.X, v.Y }) end
			end
		end
		if #work.points == 0 then work.points = { { 0, 0 } } end
		state.recoil = work
	end
	local pts = work.points
	pts[1] = { 0, 0 }   -- the first round goes where you aim

	UI.Label(sec, "Where each shot of a burst pulls the aim, in degrees (right, up), drawn as the spray looks. The first is the crosshair: the first round goes where you aim. Drag a point, or click one and nudge it.", { dim = true, small = true })

	-- THE SPRAY.
	local holder = UI.Row(sec, 250)
	local canvas = Instance.new("Frame")
	canvas.Size = UDim2.new(1, 0, 1, 0)
	canvas.BackgroundColor3 = UI.Color("InputFieldBackground")
	canvas.BorderColor3 = UI.Color("InputFieldBorder")
	canvas.ClipsDescendants = true
	canvas.Parent = holder

	local function line(color, z)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.ZIndex = z
		f.Parent = canvas
		return f
	end
	local axisX = line(UI.Color("DimmedText"), 1)
	local axisY = line(UI.Color("DimmedText"), 1)
	axisX.BackgroundTransparency, axisY.BackgroundTransparency = 0.6, 0.6
	local scaleLabel = Instance.new("TextLabel")
	scaleLabel.BackgroundTransparency = 1
	scaleLabel.TextColor3 = UI.Color("DimmedText")
	scaleLabel.TextSize = 12
	scaleLabel.Font = Enum.Font.SourceSans
	scaleLabel.TextXAlignment = Enum.TextXAlignment.Left
	scaleLabel.Size = UDim2.fromOffset(200, 14)
	scaleLabel.Position = UDim2.fromOffset(6, 4)
	scaleLabel.ZIndex = 4
	scaleLabel.Parent = canvas

	local fit = nil
	local function computeFit()
		local w, h = canvas.AbsoluteSize.X, canvas.AbsoluteSize.Y
		if w < 20 then w = 300 end
		if h < 20 then h = 250 end
		local maxX, minY, maxY = 1, 0, 2
		for _, p in ipairs(pts) do
			maxX = math.max(maxX, math.abs(p[1]))
			minY = math.min(minY, p[2])
			maxY = math.max(maxY, p[2])
		end
		local scale = math.min((w - 30) / (2 * maxX), (h - 34) / (maxY - minY))
		fit = { cx = w / 2, oy = h - 14 + minY * scale, scale = scale, w = w, h = h }
	end
	local function toPx(p) return Vector2.new(fit.cx + p[1] * fit.scale, fit.oy - p[2] * fit.scale) end
	local function toDeg(px) return { round((px.X - fit.cx) / fit.scale), round((fit.oy - px.Y) / fit.scale) } end

	local dots, links = {}, {}
	local fields = {}
	local function redraw()
		if not fit then computeFit() end
		axisX.Position = UDim2.fromOffset(fit.w / 2, fit.oy)
		axisX.Size = UDim2.fromOffset(fit.w, 1)
		axisY.Position = UDim2.fromOffset(fit.cx, fit.h / 2)
		axisY.Size = UDim2.fromOffset(1, fit.h)
		scaleLabel.Text = ("%d shots  --  1 degree = %d px"):format(#pts, math.floor(fit.scale + 0.5))
		for i, p in ipairs(pts) do
			local pos = toPx(p)
			local d = dots[i]
			if d then
				d.Position = UDim2.fromOffset(pos.X, pos.Y)
				d.BackgroundColor3 = (i == work.selected and Color3.fromRGB(255, 170, 60))
					or (i == 1 and Color3.fromRGB(120, 220, 120)) or Color3.fromRGB(235, 235, 235)
			end
			local l = links[i]
			if l and i > 1 then
				local a = toPx(pts[i - 1])
				local delta = pos - a
				l.Size = UDim2.fromOffset(math.max(delta.Magnitude, 1), 2)
				l.Position = UDim2.fromOffset((a.X + pos.X) / 2, (a.Y + pos.Y) / 2)
				l.Rotation = math.deg(math.atan2(delta.Y, delta.X))
			end
		end
		if fields.update then fields.update() end
	end

	local dragging = nil
	local function moveTo(input)
		if not dragging or input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		local at = Vector2.new(input.Position.X, input.Position.Y) - canvas.AbsolutePosition
		pts[dragging] = toDeg(at)
		work.dirty = true
		redraw()
	end
	local function stopDrag()
		if not dragging then return end
		dragging = nil
		computeFit()
		redraw()
	end
	canvas.InputChanged:Connect(moveTo)
	canvas.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then stopDrag() end
	end)
	canvas.MouseLeave:Connect(stopDrag)
	for i = 1, #pts do
		if i > 1 then
			local l = line(Color3.fromRGB(150, 150, 150), 2)
			l.InputChanged:Connect(moveTo)
			links[i] = l
		end
		local d = Instance.new("TextButton")
		d.Text = (i % 5 == 0) and tostring(i) or ""
		d.TextSize = 9
		d.TextColor3 = Color3.new(0, 0, 0)
		d.AutoButtonColor = false
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.fromOffset(i % 5 == 0 and 14 or 10, i % 5 == 0 and 14 or 10)
		d.BorderSizePixel = 0
		d.ZIndex = 3
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = d
		d.Parent = canvas
		d.MouseButton1Down:Connect(function()
			work.selected = i
			if i > 1 then dragging = i end
			redraw()
		end)
		d.MouseButton1Up:Connect(stopDrag)
		d.InputChanged:Connect(moveTo)
		dots[i] = d
	end
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		computeFit()
		redraw()
	end)

	-- THE PICKED POINT: its numbers, nudged.
	local pick = UI.Row(sec)
	local pickLabel = UI.Label(pick, "", { width = UDim.new(0, 62), small = true })
	local xBox = UI.TextBox(pick, "right", UDim.new(0, 56))
	local yBox = UI.TextBox(pick, "up", UDim.new(0, 56))
	local function nudge(dx, dy)
		local i = work.selected
		if not i or i == 1 then return end
		pts[i] = { round(pts[i][1] + dx), round(pts[i][2] + dy) }
		work.dirty = true
		computeFit()
		redraw()
	end
	UI.Button(pick, "<", function() nudge(-0.1, 0) end, { width = 26 })
	UI.Button(pick, ">", function() nudge(0.1, 0) end, { width = 26 })
	UI.Button(pick, "^", function() nudge(0, 0.1) end, { width = 26 })
	UI.Button(pick, "v", function() nudge(0, -0.1) end, { width = 26 })
	fields.update = function()
		local i = work.selected
		if i and pts[i] then
			pickLabel.Text = "Shot " .. i
			xBox.Text = WeaponSource.Number(pts[i][1])
			yBox.Text = WeaponSource.Number(pts[i][2])
		else
			pickLabel.Text = "(click one)"
			xBox.Text, yBox.Text = "", ""
		end
	end
	local function typed()
		local i = work.selected
		if not i or i == 1 then
			fields.update()
			return
		end
		local x, y = tonumber(xBox.Text), tonumber(yBox.Text)
		if x and y then
			pts[i] = { round(x), round(y) }
			work.dirty = true
			computeFit()
		end
		redraw()
	end
	xBox.FocusLost:Connect(typed)
	yBox.FocusLost:Connect(typed)
	task.defer(function()
		computeFit()
		redraw()
	end)

	-- SHAPING: points added and taken out, the whole spray reshaped, or
	-- made from a preset.
	local function reshape(fn)
		fn()
		pts[1] = { 0, 0 }
		work.dirty = true
		if work.selected and work.selected > #pts then work.selected = nil end
		ctx.rebuild()
	end
	local r1 = UI.Row(sec)
	UI.Button(r1, "Add shot", function()
		reshape(function()
			local n = #pts
			local last, prev = pts[n], pts[n - 1] or { 0, 0 }
			table.insert(pts, { round(last[1] + (last[1] - prev[1]) * 0.5), round(last[2] + math.max(last[2] - prev[2], 0.2) * 0.5) })
		end)
	end, { width = 70 })
	UI.Button(r1, "Remove last", function()
		reshape(function() if #pts > 1 then table.remove(pts) end end)
	end, { width = 86 })
	UI.Button(r1, "Delete shot", function()
		reshape(function()
			if work.selected and work.selected > 1 then table.remove(pts, work.selected) end
			work.selected = nil
		end)
	end, { width = 80 })
	UI.Button(r1, "Mirror", function()
		reshape(function() for _, p in ipairs(pts) do p[1] = -p[1] end end)
	end, { width = 56 })
	local r2 = UI.Row(sec)
	UI.Button(r2, "Narrower", function() reshape(function() for _, p in ipairs(pts) do p[1] = round(p[1] * 0.8) end end) end, { width = 70 })
	UI.Button(r2, "Wider", function() reshape(function() for _, p in ipairs(pts) do p[1] = round(p[1] * 1.25) end end) end, { width = 56 })
	UI.Button(r2, "Lower", function() reshape(function() for _, p in ipairs(pts) do p[2] = round(p[2] * 0.8) end end) end, { width = 56 })
	UI.Button(r2, "Higher", function() reshape(function() for _, p in ipairs(pts) do p[2] = round(p[2] * 1.25) end end) end, { width = 56 })
	UI.Button(r2, "Smooth", function()
		reshape(function()
			local copy = {}
			for i, p in ipairs(pts) do copy[i] = { p[1], p[2] } end
			for i = 2, #pts - 1 do
				pts[i] = { round((copy[i - 1][1] + 2 * copy[i][1] + copy[i + 1][1]) / 4), round((copy[i - 1][2] + 2 * copy[i][2] + copy[i + 1][2]) / 4) }
			end
		end)
	end, { width = 60 })
	local r3 = UI.Row(sec)
	UI.Label(r3, "Start from:", { width = UDim.new(0, 70), small = true })
	for _, preset in ipairs(PRESETS) do
		UI.Button(r3, preset[1], function()
			local mag = tonumber(stats.magSize)
			local n = (#pts > 2 and #pts) or ((mag and mag < math.huge) and mag) or 30
			n = math.clamp(n, 5, 40)
			reshape(function()
				local made = preset[2](n)
				table.clear(pts)
				for i, p in ipairs(made) do pts[i] = { round(p[1]), round(p[2]) } end
			end)
		end, { width = 64 })
	end

	local r4 = UI.Row(sec)
	UI.Button(r4, "Save pattern", function()
		local text = CodeIndex.SourceOf(state.module) or ""
		local indent = WeaponSource.IndentOf(text, "recoil.pattern")
			or ((WeaponSource.IndentOf(text, "recoil") or "\t") .. "\t")
		local ok, why = setField(state.module, "recoil.pattern", WeaponSource.PatternLiteral(pts, indent))
		if ok then
			state.recoil = nil
			ctx.setStatus(("Saved a %d-shot pattern"):format(#pts))
		else
			ctx.setStatus("recoil.pattern: " .. tostring(why), true)
		end
		ctx.rebuild()
	end, { width = 100, active = work.dirty })
	UI.Button(r4, "Revert", function()
		state.recoil = nil
		ctx.rebuild()
	end, { width = 60 })
	UI.Label(r4, work.dirty and "unsaved changes" or "as saved", { width = UDim.new(1, -176), small = true,
		color = work.dirty and "WarningText" or "DimmedText" })

	-- THE FIRST-SHOT KICK: the camera only.
	UI.Label(sec, "First-shot kick", { bold = true, small = true })
	UI.Label(sec, "The camera jolts on the first shot -- every shot of a semi-auto, the first of each burst of an automatic -- and eases back. The view only: the round goes where you aimed, so first-shot accuracy stays. Off by default -- on, a sniper feels heavy.", { dim = true, small = true })
	local text = CodeIndex.SourceOf(state.module) or ""
	local kick = tonumber(WeaponSource.Get(text, "recoil.firstShotKick") or "")
	local on = kick ~= nil and kick ~= 0
	local k1 = UI.Row(sec)
	UI.Button(k1, on and "On" or "Off", function()
		local ok, why = setField(state.module, "recoil.firstShotKick", on and "0" or "2.5")
		if not ok then ctx.setStatus(tostring(why), true) end
		ctx.rebuild()
	end, { width = 60, active = on })
	UI.Label(k1, on and ("kicks %s degrees up"):format(WeaponSource.Number(kick)) or "no kick: the camera stays still on a first shot", { width = UDim.new(1, -70), small = true })
	if on then
		local function numberRow(path, label, note)
			local r = UI.Row(sec)
			UI.Label(r, label, { width = UDim.new(0, 130), small = true })
			local was = WeaponSource.Get(text, path) or ""
			local box = UI.TextBox(r, "(not set)", UDim.new(0, 60))
			box.Text = was
			box.FocusLost:Connect(function(enter)
				if not enter or box.Text == was then return end
				local n = tonumber(box.Text)
				if not n then
					ctx.setStatus(label .. " takes a number", true)
					box.Text = was
					return
				end
				local ok, why = setField(state.module, path, WeaponSource.Number(n))
				if not ok then ctx.setStatus(tostring(why), true) end
				ctx.rebuild()
			end)
			UI.Label(r, note, { width = UDim.new(1, -200), dim = true, small = true })
		end
		numberRow("recoil.firstShotKick", "Up", "degrees the view kicks up")
		numberRow("recoil.firstShotKickYaw", "Sideways", "degrees, either way at random (unset: none)")
		numberRow("recoil.kickRecover", "Settles in", "seconds back to where you aimed (unset: 0.3)")
	end
end


-- A model already in a pack's folder (Weapons, Items) with no module of its
-- own yet: a new weapon or item of that name is made for it -- its module
-- only, the model left as it is.
local function modelOnly(folder, name)
	if not (folder and type(name) == "string" and name ~= "") then return nil end
	local model = nil
	for _, c in ipairs(folder:GetChildren()) do
		if c.Name == name then
			if c:IsA("ModuleScript") then return nil end
			if c:IsA("Model") or c:IsA("BasePart") then model = c end
		end
	end
	return model
end

-- Every model in `folder` with no module beside it.
local function lonelyModels(folder)
	local out = {}
	if not folder then return out end
	for _, c in ipairs(folder:GetChildren()) do
		if (c:IsA("Model") or c:IsA("BasePart")) and modelOnly(folder, c.Name) == c then
			table.insert(out, c)
		end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

-- The rows that offer them: one button each, putting its name in the form.
local function lonelyRow(sec, ctx, folder, f, what)
	local lonely = lonelyModels(folder)
	if #lonely == 0 then return end
	UI.Label(sec, ("Models in %s with no module yet -- pick one to make its %s:"):format(folder:GetFullName(), what),
		{ small = true, dim = true })
	local grid = UI.Grid(sec, 104, 22)
	for _, m in ipairs(lonely) do
		UI.Button(grid, m.Name, function()
			f.name = m.Name
			ctx.rebuild()
		end, { active = f.name == m.Name })
	end
end

-- The model a new one gets: the one already there, a copy of the selected
-- one, or a placeholder box -- and its line in the form.
local function modelLine(sec, f, name, folderName)
	local sel = Selection:Get()[1]
	local selModel = (sel and sel:IsA("Model")) and sel or nil
	local folder = f.pack and f.pack:FindFirstChild(folderName)
	-- The selected model already sits in the pack's folder with no module:
	-- it is the one, by its own name.
	if selModel and folder and selModel.Parent == folder and modelOnly(folder, selModel.Name)
		and (f.name == nil or f.name == "") then
		f.name = selModel.Name
		name.Text = f.name
	end
	local adopt = modelOnly(folder, f.name)
	UI.Label(sec, adopt and ("Its model: %s, already in %s.%s -- only its module is made"):format(adopt.Name, f.pack.Name, folderName)
		or selModel and ("Its model: a copy of the selected " .. selModel.Name)
		or "Its model: a placeholder box (select a Model first to use that instead)", { dim = true, small = true })
	return selModel, folder
end

local function newWeaponSection(body, ctx)
	local sec = UI.Section(body, "New weapon", state.module ~= nil)
	local f = state.form
	local roots = packRoots()
	if not f.pack or not f.pack.Parent then f.pack = roots[1] end

	local r1 = UI.Row(sec)
	UI.Label(r1, "Name", { width = UDim.new(0, 70) })
	local name = UI.TextBox(r1, "e.g. MP5", UDim.new(1, -76))
	name.Text = f.name
	name.FocusLost:Connect(function()
		local typed = name.Text:match("^%s*(.-)%s*$")
		if typed ~= f.name then
			f.name = typed
			ctx.rebuild()
		end
	end)

	local r2 = UI.Row(sec)
	UI.Label(r2, "Pack", { width = UDim.new(0, 70) })
	UI.Button(r2, f.pack and f.pack.Name or "(no packs -- ServerStorage.Packs)", function()
		if #roots == 0 then return end
		local i = table.find(roots, f.pack) or 0
		f.pack = roots[i % #roots + 1]
		ctx.rebuild()
	end, { width = 220 })

	UI.Label(sec, "Kind -- where its numbers start:", { small = true, dim = true })
	local grid = UI.Grid(sec, 70, 22)
	for _, k in ipairs(WeaponSource.KINDS) do
		UI.Button(grid, k.label, function()
			f.kind = k.key
			f.ammo = nil
			ctx.rebuild()
		end, { active = f.kind == k.key })
	end
	local kind = WeaponSource.Kind(f.kind)

	if not kind.melee then
		local classes = ammoClasses()
		local r3 = UI.Row(sec)
		UI.Label(r3, "Ammo", { width = UDim.new(0, 70) })
		local current = f.ammo or kind.ammoType
		UI.Button(r3, current, function()
			local options = { "none" }
			for _, c in ipairs(classes) do table.insert(options, c.key) end
			local i = table.find(options, current) or 0
			f.ammo = options[i % #options + 1]
			ctx.rebuild()
		end, { width = 120 })
		UI.Label(r3, "none: it keeps a reserve of its own", { dim = true, small = true, width = UDim.new(1, -200) })
	end

	local r4 = UI.Row(sec)
	UI.Label(r4, "Fire sound", { width = UDim.new(0, 70) })
	local fire = UI.TextBox(r4, "sound id (optional)", UDim.new(1, -76))
	fire.Text = f.fireId
	fire.FocusLost:Connect(function() f.fireId = fire.Text:match("^%s*(.-)%s*$") end)

	lonelyRow(sec, ctx, f.pack and f.pack:FindFirstChild("Weapons"), f, "module")
	local selModel = modelLine(sec, f, name, "Weapons")

	UI.Button(sec, "Create weapon", function()
		f.name = name.Text:match("^%s*(.-)%s*$")
		f.fireId = fire.Text:match("^%s*(.-)%s*$")
		if not WeaponSource.ValidName(f.name) then
			ctx.setStatus("A name is letters, digits, _ and -, starting with a letter", true)
			return
		end
		if not f.pack then
			ctx.setStatus("There is no pack to put it in: make ServerStorage.Packs/<YourPack> first (Packs tab)", true)
			return
		end
		local folder = f.pack:FindFirstChild("Weapons")
		-- A model of that name with no module: made for it. A module: taken.
		local existingModel = modelOnly(folder, f.name)
		if folder and folder:FindFirstChild(f.name) and not existingModel then
			ctx.setStatus(f.pack.Name .. " already has a weapon called " .. f.name, true)
			return
		end
		local fireId = nil
		if f.fireId ~= "" then
			fireId = CodeIndex.CleanSoundId(f.fireId)
			if not fireId then
				ctx.setStatus(f.fireId .. " is not a sound id: a number, or rbxassetid://number", true)
				return
			end
		end
		local fireKey = "fire_" .. f.name:gsub("[^%w_]", "_")
		local source = WeaponSource.Template({
			name = f.name, kind = f.kind, ammoType = f.ammo, fireId = fireId, fireKey = fireKey,
		})
		local recording = nil
		pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: new weapon " .. f.name) end)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Weapons"
			folder.Parent = f.pack
		end
		local module = Instance.new("ModuleScript")
		module.Name = f.name
		local ok = pcall(function() module.Source = source end)
		if ok then module.Parent = folder end
		local model
		if existingModel then
			model = existingModel   -- left where it is, as it is
		elseif selModel then
			model = selModel:Clone()
		else
			model = Instance.new("Model")
			local part = Instance.new("Part")
			part.Name = "Handle"
			part.Size = kind.melee and Vector3.new(0.3, 0.3, 2.4) or Vector3.new(0.35, 0.7, 2.6)
			part.Color = Color3.fromRGB(60, 62, 66)
			part.Material = Enum.Material.Metal
			part.Anchored = true
			part.CanCollide = false
			part.Parent = model
			model.PrimaryPart = part
		end
		if model ~= existingModel then
			model.Name = f.name
			if ok then model.Parent = folder end
		end
		if recording then
			pcall(function()
				ChangeHistoryService:FinishRecording(recording,
					ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
			end)
		end
		if not ok then
			ctx.setStatus("Studio would not let the module be written", true)
			return
		end
		-- Its fire sound, as a key in the pack's Sounds, so others hear it.
		local said = "Made " .. module:GetFullName()
			.. (existingModel and (" for the " .. existingModel.Name .. " model already there") or "")
		-- Checked as the Code tab's Sounds checks one: a key the engine or
		-- another pack already has is left alone.
		if fireId then
			local check = SoundWriter.Check({ key = fireKey, ids = fireId, volume = "0.85", range = "250" },
				CodeIndex.PackName(f.pack), CodeIndex.Get())
			if check.ok then
				local okSound, why = SoundWriter.Write(f.pack, fireKey, check.line)
				said = said .. (okSound and (" and sound key " .. fireKey) or (" (sound key not written: " .. tostring(why) .. ")"))
			else
				said = said .. " (sound key not written: " .. table.concat(check.errors, " ") .. ")"
			end
		end
		state.module, state.offsets = module, nil
		f.name, f.fireId = "", ""
		ctx.setStatus(said)
		Editor.Open(module)
		ctx.rebuild()
	end, { active = true })
end

-- Whether a pack's items carry Entropy-style `survival` blocks: its new
-- items are written the same way.
local function packUsesSurvival(pack)
	local items = pack and pack:FindFirstChild("Items")
	if not items then return false end
	for _, d in ipairs(items:GetDescendants()) do
		if d:IsA("ModuleScript") then
			local src = CodeIndex.SourceOf(d) or ""
			if string.find(src, "survival%s*=%s*{") then return true end
		end
	end
	return false
end

local function cycle(list, current)
	local i = table.find(list, current) or 0
	return list[i % #list + 1]
end

local function newItemSection(body, ctx)
	local sec = UI.Section(body, "New item", state.module ~= nil)
	local f = state.itemForm
	local roots = packRoots()
	if not f.pack or not f.pack.Parent then f.pack = roots[1] end

	local r1 = UI.Row(sec)
	UI.Label(r1, "Name", { width = UDim.new(0, 70) })
	local name = UI.TextBox(r1, "e.g. Medkit", UDim.new(1, -76))
	name.Text = f.name
	name.FocusLost:Connect(function()
		local typed = name.Text:match("^%s*(.-)%s*$")
		if typed ~= f.name then
			f.name = typed
			ctx.rebuild()
		end
	end)

	local r2 = UI.Row(sec)
	UI.Label(r2, "Pack", { width = UDim.new(0, 70) })
	UI.Button(r2, f.pack and f.pack.Name or "(no packs -- ServerStorage.Packs)", function()
		if #roots == 0 then return end
		f.pack = cycle(roots, f.pack)
		ctx.rebuild()
	end, { width = 220 })
	local survival = packUsesSurvival(f.pack)
	UI.Label(sec, survival and "This pack's items carry survival blocks (category, stack, consume...): so will this one."
		or "Written with the engine's own hooks (this pack's items carry no survival blocks).", { dim = true, small = true })

	UI.Label(sec, "Kind:", { small = true, dim = true })
	local grid = UI.Grid(sec, 84, 22)
	for _, k in ipairs(WeaponSource.ITEM_KINDS) do
		UI.Button(grid, k.label, function()
			f.kind = k.key
			ctx.rebuild()
		end, { active = f.kind == k.key })
	end
	local kind = WeaponSource.ItemKind(f.kind)
	UI.Label(sec, kind.note, { dim = true, small = true })

	if kind.key == "heal" then
		local r3 = UI.Row(sec)
		UI.Label(r3, "Heals", { width = UDim.new(0, 70) })
		local heal = UI.TextBox(r3, "25", UDim.new(0, 60))
		heal.Text = f.heal
		heal.FocusLost:Connect(function() f.heal = heal.Text end)
		UI.Label(r3, "health a use gives back", { dim = true, small = true, width = UDim.new(1, -140) })
	elseif kind.key == "gear" then
		local r3 = UI.Row(sec)
		UI.Label(r3, "Class", { width = UDim.new(0, 70) })
		UI.Button(r3, f.class, function()
			f.class = cycle(WeaponSource.CLASSES, f.class)
			ctx.rebuild()
		end, { width = 90 })
		UI.Label(r3, "Worn on", { width = UDim.new(0, 56) })
		UI.Button(r3, f.gearSlot, function()
			f.gearSlot = cycle(WeaponSource.GEAR_SLOTS, f.gearSlot)
			ctx.rebuild()
		end, { width = 90 })
	end

	lonelyRow(sec, ctx, f.pack and f.pack:FindFirstChild("Items"), f, "module")
	local selModel = modelLine(sec, f, name, "Items")

	UI.Button(sec, "Create item", function()
		f.name = name.Text:match("^%s*(.-)%s*$")
		if not WeaponSource.ValidName(f.name) then
			ctx.setStatus("A name is letters, digits, _ and -, starting with a letter", true)
			return
		end
		if not f.pack then
			ctx.setStatus("There is no pack to put it in: make ServerStorage.Packs/<YourPack> first (Packs tab)", true)
			return
		end
		local folder = f.pack:FindFirstChild("Items")
		-- A model of that name with no module: made for it. A module: taken.
		local existingModel = modelOnly(folder, f.name)
		if folder and folder:FindFirstChild(f.name, true) and not existingModel then
			ctx.setStatus(f.pack.Name .. " already has an item called " .. f.name, true)
			return
		end
		local source = WeaponSource.ItemTemplate({
			name = f.name, kind = f.kind, survival = survival, heal = tonumber(f.heal) or 25,
			class = f.class, gearSlot = f.gearSlot,
		})
		local recording = nil
		pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: new item " .. f.name) end)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Items"
			folder.Parent = f.pack
		end
		local module = Instance.new("ModuleScript")
		module.Name = f.name
		local ok = pcall(function() module.Source = source end)
		if ok then module.Parent = folder end
		local model
		if existingModel then
			model = existingModel   -- left where it is, as it is
		elseif selModel then
			model = selModel:Clone()
		else
			model = Instance.new("Model")
			local part = Instance.new("Part")
			part.Name = "Handle"
			part.Size = Vector3.new(0.8, 0.5, 0.8)
			part.Color = Color3.fromRGB(150, 150, 155)
			part.Material = Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.Parent = model
			model.PrimaryPart = part
		end
		if model ~= existingModel then
			model.Name = f.name
			if ok then model.Parent = folder end
		end
		if recording then
			pcall(function()
				ChangeHistoryService:FinishRecording(recording,
					ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
			end)
		end
		CodeIndex.Invalidate()
		if not ok then
			ctx.setStatus("Studio would not let the module be written", true)
			return
		end
		state.module, state.offsets = module, nil
		f.name = ""
		ctx.setStatus("Made " .. module:GetFullName()
			.. (existingModel and (" for the " .. existingModel.Name .. " model already there") or ""))
		Editor.Open(module)
		ctx.rebuild()
	end, { active = true })
end

local function ammoSection(body, ctx)
	local sec = UI.Section(body, "Ammo classes", true)
	local classes, owner = ammoClasses()
	local a = state.ammoForm
	local roots = packRoots()
	if not a.pack or not a.pack.Parent then a.pack = roots[1] end
	UI.Label(sec, "A gun's ammoType names one of these. Every gun of a class reloads from the player's one pool of it. Click one to change it.", { dim = true, small = true })

	-- Each class: click to load it into the form below.
	for _, c in ipairs(classes) do
		local r = UI.Row(sec)
		local whose = c.owner == "engine" and "engine" or c.owner
		if c.replaced then whose = whose .. " (over " .. c.replaced .. "'s)" end
		UI.Button(r, ("%s  ·  %s"):format(c.key, tostring(c.name or c.key)), function()
			a.key, a.name, a.short = c.key, tostring(c.name or ""), tostring(c.short or "")
			a.carry, a.box = tostring(c.carry or ""), tostring(c.box or "")
			if c.root and c.root.Parent then
				-- A pack's own: changed where it is.
				a.pack = c.root
				a.replaces = c.replaced ~= nil
			else
				-- The engine's: changed by a pack putting its own over it.
				a.replaces = true
			end
			ctx.rebuild()
		end, { width = 190, active = a.key == c.key, kind = "plain" })
		UI.Label(r, ("carry %s, box %s  --  %s"):format(tostring(c.carry), tostring(c.box), whose),
			{ small = true, dim = true, width = UDim.new(1, -200) })
	end

	local editing = owner[a.key ~= nil and a.key or ""]
	local ownsIt = editing ~= nil and a.pack ~= nil and editing == a.pack.Name
	local title
	if editing == nil then
		title = "Add a class to a pack:"
	elseif ownsIt then
		title = ("Change %s (%s's):"):format(a.key, editing)
	else
		title = ("Change %s -- a pack puts its own over %s's:"):format(a.key, editing)
	end
	local rt = UI.Row(sec)
	UI.Label(rt, title, { bold = true, small = true, width = UDim.new(1, -80) })
	if a.key ~= "" then
		UI.Button(rt, "New", function()
			a.key, a.name, a.short, a.carry, a.box, a.replaces = "", "", "", "120", "30", false
			ctx.rebuild()
		end, { width = 70, kind = "plain" })
	end
	local r1 = UI.Row(sec)
	UI.Label(r1, "Pack", { width = UDim.new(0, 50) })
	UI.Button(r1, a.pack and a.pack.Name or "(no packs)", function()
		if #roots == 0 then return end
		local i = table.find(roots, a.pack) or 0
		a.pack = roots[i % #roots + 1]
		ctx.rebuild()
	end, { width = 200 })
	local function box(row, label, field, placeholder, width)
		UI.Label(row, label, { width = UDim.new(0, 50), small = true })
		local b = UI.TextBox(row, placeholder, UDim.new(0, width))
		b.Text = a[field]
		b.FocusLost:Connect(function() a[field] = b.Text:match("^%s*(.-)%s*$") end)
		return b
	end
	local r2 = UI.Row(sec)
	box(r2, "Key", "key", "plasma", 90)
	box(r2, "Name", "name", "Plasma Cells", 130)
	local r3 = UI.Row(sec)
	box(r3, "Short", "short", "PL", 50)
	box(r3, "Carry", "carry", "60", 50)
	box(r3, "Box", "box", "20", 50)
	local r4 = UI.Row(sec)
	UI.Button(r4, a.replaces and "Replace: on" or "Replace: off", function()
		a.replaces = not a.replaces
		ctx.rebuild()
	end, { width = 100, active = a.replaces })
	UI.Label(r4, "on: change a class the engine or another pack already has", { dim = true, small = true, width = UDim.new(1, -110) })
	local verb = "Add ammo class"
	if ownsIt then verb = "Save " .. a.key
	elseif editing ~= nil then verb = ("Put %s over it in %s"):format(a.key, a.pack and a.pack.Name or "a pack") end
	UI.Button(sec, verb, function()
		local check = WeaponSource.CheckAmmo(a, owner, a.pack and a.pack.Name)
		if #check.errors > 0 then
			ctx.setStatus(table.concat(check.errors, " "), true)
			return
		end
		if not a.pack then
			ctx.setStatus("No pack to add it to (ServerStorage.Packs)", true)
			return
		end
		local module = a.pack:FindFirstChild("Ammo")
		if module and not module:IsA("ModuleScript") then
			ctx.setStatus(a.pack.Name .. ".Ammo is a " .. module.ClassName .. ", not a ModuleScript", true)
			return
		end
		local text = module and (CodeIndex.SourceOf(module) or "") or ""
		local new, why = WeaponSource.Upsert(text, check.def.key, WeaponSource.AmmoEntry(check.def), WeaponSource.AMMO_TEMPLATE)
		if not new then
			ctx.setStatus(why, true)
			return
		end
		local ok, result = writeModule(module, a.pack, "Ammo", new, "ammo " .. check.def.key)
		if not ok then
			ctx.setStatus(result, true)
			return
		end
		ctx.setStatus(("%s %s in %s.Ammo"):format(ownsIt and "Saved" or "Added", check.def.key, a.pack.Name))
		if not ownsIt and editing == nil then a.key, a.name, a.short = "", "", "" end
		ctx.rebuild()
	end, { active = true, kind = "go" })

	-- A pack's own can go: an override goes back to what it covered.
	if ownsIt then
		UI.Button(sec, ("Remove %s from %s"):format(a.key, a.pack.Name), function()
			local module = a.pack:FindFirstChild("Ammo")
			if not (module and module:IsA("ModuleScript")) then return end
			local text = CodeIndex.SourceOf(module) or ""
			local new, why = WeaponSource.Remove(text, a.key)
			if not new then
				ctx.setStatus(why, true)
				return
			end
			local ok, result = writeModule(module, a.pack, "Ammo", new, "remove ammo " .. a.key)
			if not ok then
				ctx.setStatus(result, true)
				return
			end
			ctx.setStatus(("Removed %s from %s.Ammo"):format(a.key, a.pack.Name))
			a.key, a.name, a.short = "", "", ""
			ctx.rebuild()
		end, { kind = "danger" })
	end
end

function WeaponsTab.Render(body, ctx, mode)
	mode = mode == "items" and "items" or "weapons"
	if state.mode ~= mode then
		-- Each tab keeps its own pick.
		state.moduleByMode[state.mode] = state.module
		state.module = state.moduleByMode[mode]
		state.mode = mode
		state.offsets, state.recoil = nil, nil
	end
	if state.module and not state.module.Parent then state.module, state.offsets = nil, nil end
	if state.preview then
		state.preview:Destroy()
		state.preview = nil
	end

	pickSection(body, ctx)

	-- The weapon over the 3D view, as the Props tab shows props (drawCorner,
	-- once its offsets are read).
	cornerFor = state.module and { name = state.module.Name, model = modelFor(state.module), mode = mode } or nil

	if state.module then
		local stats, err = loadStats(state.module)
		if not stats then
			UI.Label(body, ("%s does not load: %s"):format(state.module.Name, tostring(err)), { color = "ErrorText" })
			drawCorner()
		else
			state.saved = {}
			for _, f in ipairs(OFFSET_FIELDS) do state.saved[f.id] = toOffset(stats[f.field]) end
			if not state.offsets then state.offsets = copyOffsets(state.saved) end
			cornerFor.stats = stats
			previewSection(body, ctx, stats)
			positionSection(body, ctx, stats)
			drawCorner()
			movingSection(body, ctx)
			animateSection(body, ctx, stats)
			-- 3. Where its rounds and cases leave it: guns only.
			local melee = stats.slot == "melee" or (tonumber(stats.range) or 500) < 20
			if mode ~= "items" and not melee and stats.projectile == nil then
				MuzzleTools.Section(body, ctx, modelFor(state.module))
			end
			-- 4. Where it takes attachments, and which (guns only).
			if mode ~= "items" and not melee then
				GunsmithPoints.Section(body, ctx, modelFor(state.module), stats, {
					setField = function(path, literal) return setField(state.module, path, literal) end,
					removeField = function(path)
						local text = CodeIndex.SourceOf(state.module) or ""
						local new, why = WeaponSource.Remove(text, path)
						if not new then return false, why end
						if new == text then return true end
						return writeModule(state.module, nil, nil, new, state.module.Name .. " - " .. path)
					end,
				})
			end
			mediaSection(body, ctx, stats)
			if mode == "items" then
				statsSection(body, ctx, stats, ITEM_STAT_FIELDS)
			else
				recoilSection(body, ctx, stats)
				BulletScopeTools.Section(body, ctx, {
					setField = function(path, literal) return setField(state.module, path, literal) end,
					removeField = function(path)
						local text = CodeIndex.SourceOf(state.module) or ""
						local new, why = WeaponSource.Remove(text, path)
						if not new then return false, why end
						if new == text then return true end
						return writeModule(state.module, nil, nil, new, state.module.Name .. " - " .. path)
					end,
				}, state.module)
				statsSection(body, ctx, stats)
				limbSection(body, ctx, stats)
				if type(stats) == "table" and stats.slot == "melee" then trailSection(body, ctx) end
			end
		end
	else
		drawCorner()
		movingSection(body, ctx)
		animateSection(body, ctx, nil)
	end

	-- Armour, sets and recipes (CraftTools).
	local deps = {
		packRoots = packRoots,
		cycle = cycle,
		packUsesSurvival = packUsesSurvival,
		writeModule = writeModule,
		select = function(module)
			state.module, state.offsets = module, nil
		end,
	}
	CraftTools.RecipeSection(body, ctx, deps, state.module)

	if mode == "items" then
		newItemSection(body, ctx)
		CraftTools.ArmourSection(body, ctx, deps)
		CraftTools.SetsSection(body, ctx, deps)
	else
		newWeaponSection(body, ctx)
		ammoSection(body, ctx)
		balanceSection(body, ctx)
	end
end

return WeaponsTab
