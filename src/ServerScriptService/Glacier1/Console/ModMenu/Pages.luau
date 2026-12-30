-- ModuleScript: Pages (ModMenu)
--
-- EVERY PAGE OF THE MOD MENU: Main Mods, Aimbot, Weapons, Bullets, Fun,
-- Models, Teleport, Visions, Messages, Sounds, Game Modes, Players, All
-- Players, Lobby / Host, Customization, and each pack's own. Moved out of
-- ModMenu as it was, unchanged; ModMenu hands over what the pages use
-- (ctx) and gets back the Pages table it opens Pages.main from.

local CollectionService = game:GetService("CollectionService")

return function(ctx)
	local ADMIN, BAD, COHOST, COLOUR_ORDER, COMBOS, COMBO_ORDER = ctx.ADMIN, ctx.BAD, ctx.COHOST, ctx.COLOUR_ORDER, ctx.COMBOS, ctx.COMBO_ORDER
	local Config, Glacier, GrenadeDefs, HOST, ItemRegistry, LEVEL_NAMES = ctx.Config, ctx.Glacier, ctx.GrenadeDefs, ctx.HOST, ctx.ItemRegistry, ctx.LEVEL_NAMES
	local Mods, Players, ReplicatedStorage, State, THEME_ORDER, VERIFIED = ctx.Mods, ctx.Players, ctx.ReplicatedStorage, ctx.State, ctx.THEME_ORDER, ctx.VERIFIED
	local VIP, VISIONS, VISION_ORDER, VehicleDefs, WeaponTuning, Workspace = ctx.VIP, ctx.VISIONS, ctx.VISION_ORDER, ctx.VehicleDefs, ctx.WeaponTuning, ctx.Workspace
	local action, choice, cvarNumber, defaultOf, exec, feed = ctx.action, ctx.choice, ctx.cvarNumber, ctx.defaultOf, ctx.exec, ctx.feed
	local givables, heldClass, levelOf, list, myLevel, myPuppet = ctx.givables, ctx.heldClass, ctx.levelOf, ctx.list, ctx.myLevel, ctx.myPuppet
	local paintPanel, plr, positionOf, say, server, setProMod = ctx.paintPanel, ctx.plr, ctx.positionOf, ctx.say, ctx.server, ctx.setProMod
	local setpos, splitAttribute, sub, toggle, ui, menu = ctx.setpos, ctx.splitAttribute, ctx.sub, ctx.toggle, ctx.ui, ctx.menu
	local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))


	local Pages = {}
	local savedPosition = nil   -- Save / Load Position (Main Mods, Teleport Menu)

	local function me(name) return plr:GetAttribute(name) == true end
	local function selfFlag(label, attribute)
		return toggle(label, function() return me(attribute) end, function()
			server("self", attribute)
		end)
	end
	local function selfScale(label, attribute, options)
		return choice(label, options, function() return tonumber(plr:GetAttribute(attribute)) or 1 end, function(v)
			server("self", attribute, v)
		end)
	end
	local function localFlag(label, key, onChange)
		return toggle(label, function() return Mods[key] == true end, function(on)
			Mods[key] = on
			if onChange then onChange(on) end
			say(label, on)
		end)
	end
	local function times(list)
		local out = {}
		for _, v in ipairs(list) do table.insert(out, { label = (v == 1 and "x1  (normal)" or ("x" .. tostring(v))), value = v }) end
		return out
	end

	-- Where the crosshair meets the world, or nil.
	local function aimPoint()
		local cam = Workspace.CurrentCamera
		if not cam then return nil end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = {}
		local body = Workspace:FindFirstChild(tostring(plr.UserId) .. "RawBody")
		if body then table.insert(ignore, body) end
		if plr.Character then table.insert(ignore, plr.Character) end
		local puppet = myPuppet()
		if puppet then table.insert(ignore, puppet) end
		for _, name in ipairs({ "BulletFX", "NPCs", "Ragdolls", "ModMenuFX" }) do
			local f = Workspace:FindFirstChild(name)
			if f then table.insert(ignore, f) end
		end
		params.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 2000, params)
		return hit and hit.Position or nil, hit and hit.Normal or nil
	end

	local function atCrosshair(op, arg)
		return function()
			local at = aimPoint()
			if at then server("world", op, at, arg) else say("Aim at something") end
		end
	end

	--=====================================================================
	-- 1. MAIN MODS
	--=====================================================================

	local FOVS = {
		{ label = "65", value = 65 }, { label = "80  (default)", value = 80 }, { label = "90", value = 90 },
		{ label = "100", value = 100 }, { label = "110", value = 110 }, { label = "120", value = 120 },
	}
	local GRAVITIES = {
		{ label = "Normal", value = 1 }, { label = "Low", value = 0.4 }, { label = "Moon", value = 0.16 },
		{ label = "Zero", value = 0 }, { label = "Heavy", value = 2 },
	}

	function Pages.mainMods()
		return { title = "Main Mods", items = {
			toggle("God Mode", function()
				local p = myPuppet()
				return p and p:GetAttribute("God") == true
			end, function(on)
				exec("god")
				say("God Mode", on)
			end),
			toggle("Demi-God", function()
				local p = myPuppet()
				return p and p:GetAttribute("Buddha") == true
			end, function(on)
				exec("buddha")
				say("Demi-God", on)
			end),
			selfFlag("Infinite Ammo", "InfiniteAmmo"),
			selfFlag("Unlimited Reserve", "InfiniteReserve"),
			selfFlag("Infinite Equipment", "InfiniteGrenades"),
			toggle("No Clip", function() return State.noclip == true end, function(on)
				exec("noclip")
				say("No Clip", on)
			end),
			-- Hold the grenade key to fly the way you look (Effects: UFO).
			toggle("UFO Mode", function() return Mods.ufo == true end, function(on)
				ctx.setUfo(on)
				say("UFO Mode", on)
				if on then
					local keys = ctx.Input.GetKeysFor("+grenade")
					local names = {}
					for _, k in ipairs(keys) do table.insert(names, string.upper(k)) end
					feed(("Hold %s to fly"):format(#names > 0 and table.concat(names, " / ") or "the grenade key"))
				end
			end),
			selfFlag("Invisibility", "Invisible"),
			toggle("Third Person", function() return State.isThirdPerson == true end, function(on)
				State.isThirdPerson = on
				say("Third Person", on)
			end),
			selfScale("Speed", "ModSpeed", times({ 1, 2, 5, 10 })),
			selfScale("Super Jump", "JumpScale", times({ 1, 2, 4, 8 })),
			selfFlag("No Recoil", "NoRecoil"),
			selfFlag("No Spread", "NoSpread"),
			selfFlag("Rapid Fire", "RapidFire"),
			selfFlag("Full Auto", "FullAuto"),
			selfFlag("Super Rapid Fire", "SuperFire"),
			selfFlag("Auto Reload", "AutoReload"),
			selfFlag("Auto Drop Shot", "AutoProne"),
			action("Clone Yourself", function() server("do", "clone") end),
			action("Dead Clone", function() server("do", "deadclone") end),
			action("Save Position", function()
				savedPosition = positionOf(plr)
				say(savedPosition and "Position saved" or "No body to save the position of")
			end),
			action("Load Position", function()
				if savedPosition then
					setpos(savedPosition)
					say("Position loaded")
				else
					say("Nothing saved yet")
				end
			end),
			selfScale("Gravity", "GravityScale", GRAVITIES),
			toggle("Upside Down", function() return Glacier.IsUpsideDown(plr) end, function(on)
				exec("upsidedown")
				say("Upside Down", on)
			end),
			selfFlag("Unlimited Stamina", "NoStamina"),
			selfFlag("Auto Revive", "AutoRevive"),
			localFlag("Show Coordinates", "showCoords"),
			localFlag("Show FPS", "showFps"),
			action("Flashlight", function()
				State.flashlightRequested = true
				say("Flashlight toggled")
			end),
			action("Heal", function() exec("heal") say("Healed") end),
			action("Ragdoll", function() exec("ragdoll") say("Ragdolled") end),
			action("Respawn", function() exec("respawn") say("Respawned") end),
			action("Suicide", function() exec("kill") say("Goodbye") end),
		} }
	end

	--=====================================================================
	-- 2. AIMBOT
	--=====================================================================

	function Pages.aimbot()
		return { title = "Aimbot", items = {
			selfFlag("Aimbot", "Aimbot"),
			localFlag("Unfair Aimbot", "unfair"),
			choice("Aim Target", { { label = "Head", value = "Head" }, { label = "Chest", value = "Chest" }, { label = "Feet", value = "Feet" } },
				function() return Mods.aimAt end, function(v)
					Mods.aimAt = v
					say(("Aiming at: %s"):format(v))
				end),
			localFlag("Required ADS", "adsOnly"),
			localFlag("Auto Shoot", "autoShoot"),
			localFlag("Visible Check", "visibleCheck"),
			localFlag("Trickshot Aimbot (in the air)", "trickshot"),
		} }
	end

	--=====================================================================
	-- 3. WEAPONS
	--=====================================================================

	local CLASS_NAMES = {
		ar = "Rifles", smg = "SMGs", lmg = "LMGs", shotgun = "Shotguns", sniper = "Snipers", pistol = "Pistols",
		rocket = "Launchers", launcher = "Launchers", explosive = "Launchers", melee = "Melee",
	}

	local function weaponGroups()
		local weapons = givables()
		local groups, order = {}, {}
		for _, e in ipairs(weapons) do
			local stats = ItemRegistry.Stats(e.class)
			local key = type(stats) == "table" and (stats.ammoType or (stats.projectile and "launcher") or stats.slot) or nil
			local name = CLASS_NAMES[tostring(key)] or (key and (tostring(key):gsub("^%l", string.upper))) or "Other"
			if not groups[name] then
				groups[name] = {}
				table.insert(order, name)
			end
			table.insert(groups[name], e)
		end
		table.sort(order)
		return groups, order
	end

	-- Weapons swap the gun in your hands (the server's "give"); items go
	-- where a console give puts them.
	local function giveFrom(title, entries, asItem)
		return function()
			return list(title, entries, function(e)
				if asItem then
					exec("give " .. e.class)
					say(("Given: %s"):format(e.label))
				else
					server("give", e.class)
				end
			end, "Nothing to give")
		end
	end

	function Pages.giveWeapons()
		local groups, order = weaponGroups()
		local items = {}
		for _, name in ipairs(order) do
			table.insert(items, { kind = "sub", label = name, page = giveFrom(name, groups[name]),
				current = function() return tostring(#groups[name]) end })
		end
		if #items == 0 then table.insert(items, action("No weapons", function() end)) end
		return { title = "Give Weapon", items = items }
	end

	function Pages.mods()
		local items = {}
		if not heldClass() then
			table.insert(items, action("Hold a weapon first", function() end))
		end
		for _, mod in ipairs(WeaponTuning.MODS) do
			if mod.roll then
				table.insert(items, action(mod.name, function()
					exec("wedit_mod " .. mod.id)
					say(mod.name .. ": rolled")
				end))
			else
				table.insert(items, toggle(mod.name, function()
					local held = heldClass()
					return held ~= nil and WeaponTuning.ModOn(held, mod)
				end, function(on)
					exec(("wedit_mod %s %s"):format(mod.id, on and "on" or "off"))
					say(mod.name, on)
				end))
			end
		end
		table.insert(items, action("Reset This Weapon", function() exec("wedit_reset") say("Weapon reset") end))
		return { title = "Weapon Mods", items = items }
	end

	function Pages.grenades()
		local entries = {}
		for kind in pairs(GrenadeDefs.KINDS or {}) do table.insert(entries, { label = kind }) end
		table.sort(entries, function(a, b) return a.label < b.label end)
		local page = list("Equipment", entries, function(e)
			exec("nade_throw " .. e.label)
			say(("Thrown: %s"):format(e.label))
		end, "No grenades")
		table.insert(page.items, 1, action("Give Dev Nades x16", function() exec("give dev_nade 16") say("Dev Nades x16") end))
		return page
	end

	local function upgradeAll()
		local mod = WeaponTuning.FindMod and WeaponTuning.FindMod("upgrade")
		if not mod then return say("No upgrade mod") end
		local done, seen = 0, {}
		local okInv, Inventory = pcall(require, ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
		if not okInv then return say("No inventory") end
		for slot = 1, 10 do
			local item = Inventory.Get(State, slot)
			local class = item and item.class
			local stats = class and ItemRegistry.Stats(class)
			if class and not seen[class] and type(stats) == "table" and (stats.fireRate or stats.magSize) then
				seen[class] = true
				if not WeaponTuning.ModOn(class, mod) then
					exec(("wedit_mod upgrade on %s"):format(class))
					done += 1
				end
			end
		end
		say(("Upgraded %d weapon%s"):format(done, done == 1 and "" or "s"))
	end

	-- THE GUN IN YOUR HANDS: its camo, and what is in each of its slots
	-- (ReplicatedStorage.GlacierModules.Gunsmith) -- put on at once, past the mode's own
	-- rules and the gun's level; only what is for you (OnlyFor).
	local Gunsmith = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
	local OnlyFor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
	local function heldState()
		local class = heldClass()
		return class and Gunsmith.StateOf(class) or nil, class
	end

	function Pages.camos()
		local state = heldState()
		local items = {}
		if not state then
			table.insert(items, action("Hold a gun first", function() end))
			return { title = "Camos", items = items }
		end
		table.insert(items, action(state.camo == nil and "None  (on)" or "None", function() server("gun", "camo", false) end))
		for _, c in ipairs(Gunsmith.Camos()) do
			if OnlyFor.Allows(plr, c.def) then
				local on = state.camo == c.name
				local moving = Gunsmith.Moves(c.def) and "  (moving)" or ""
				table.insert(items, action(c.label .. moving .. (on and "  (on)" or ""), function()
					server("gun", "camo", c.name)
				end))
			end
		end
		return { title = "Camos", items = items }
	end

	function Pages.attachSlot(slot)
		return function()
			local state, class = heldState()
			local items = {}
			if not state then
				table.insert(items, action("Hold a gun first", function() end))
				return { title = Gunsmith.SLOT_LABEL[slot], items = items }
			end
			local on = state.attached[slot]
			table.insert(items, action(on == nil and "None  (on)" or "None", function() server("gun", "attach", false, slot) end))
			for _, a in ipairs((Gunsmith.OptionsFor(class))[slot] or {}) do
				if OnlyFor.Allows(plr, a.def) then
					table.insert(items, action(a.label .. (on == a.name and "  (on)" or ""), function()
						server("gun", "attach", a.name, slot)
					end))
				end
			end
			return { title = Gunsmith.SLOT_LABEL[slot], items = items }
		end
	end

	function Pages.attachments()
		local state, class = heldState()
		local items = {}
		if not state then
			table.insert(items, action("Hold a gun first", function() end))
			return { title = "Attachments", items = items }
		end
		local slots = Gunsmith.SlotsFor(class)
		for _, slot in ipairs(Gunsmith.SLOTS) do
			if slots[slot] then
				table.insert(items, { kind = "sub", label = Gunsmith.SLOT_LABEL[slot], page = Pages.attachSlot(slot),
					current = function()
						local now = heldState()
						local a = now and now.attached[slot] and Gunsmith.Attachment(now.attached[slot])
						return a and a.label or "None"
					end })
			end
		end
		if #items == 0 then table.insert(items, action("This gun takes no attachments", function() end)) end
		return { title = "Attachments", items = items }
	end

	-- SPECIALS (special = true in a module: the crate's wonder weapons) and
	-- every gun as it comes UPGRADED (given, then the weapon lab's upgrade).
	local function specials()
		local out = {}
		for class, st in pairs(ItemRegistry.All()) do
			if type(st) == "table" and st.special == true and not (ItemRegistry.Hidden and ItemRegistry.Hidden(class)) then
				local shown = (type(st.name) == "string" and st.name ~= "") and st.name or class
				table.insert(out, { class = class, label = shown })
			end
		end
		table.sort(out, function(a, b) return string.lower(a.label) < string.lower(b.label) end)
		return out
	end

	function Pages.upgradedWeapons()
		local groups, order = weaponGroups()
		local items = {}
		for _, name in ipairs(order) do
			local entries = groups[name]
			table.insert(items, { kind = "sub", label = name, current = function() return tostring(#entries) end,
				page = function()
					return list(name .. " (Upgraded)", entries, function(e) server("give", e.class, true) end, "Nothing to give")
				end })
		end
		if #items == 0 then table.insert(items, action("No weapons", function() end)) end
		return { title = "Upgraded Weapons", items = items }
	end

	function Pages.weapons()
		local items = {}
		-- The classes first, each its own page (Rifles, SMGs, Pistols...).
		local groups, order = weaponGroups()
		for _, name in ipairs(order) do
			table.insert(items, { kind = "sub", label = name, page = giveFrom(name, groups[name]),
				current = function() return tostring(#groups[name]) end })
		end
		local more = {
			sub("Specials / Wonder Weapons", function()
				return list("Specials / Wonder Weapons", specials(), function(e) server("give", e.class) end,
					"No special weapons here yet")
			end),
			sub("Upgraded Weapons", Pages.upgradedWeapons),
			sub("Camos", Pages.camos),
			sub("Attachments", Pages.attachments),
			action("Drop Current Weapon", function() server("do", "drop") end),
			action("Take All Weapons", function() exec("noweapons") say("Weapons taken") end),
			action("Random Weapon", function() server("do", "random") end),
			action("Give All Weapons", function() server("do", "giveall") end),
			sub("Give Item", function()
				local _, its = givables()
				return giveFrom("Give Item", its, true)()
			end),
			sub("Equipment", Pages.grenades),
			action("Pack-a-Punch Current Weapon", function()
				if not heldClass() then return say("Hold a weapon first") end
				exec("wedit_mod upgrade on")
				say("Weapon upgraded")
			end),
			action("Upgrade All Weapons", upgradeAll),
			action("Death Machine", function()
				if not heldClass() then return say("Hold a weapon first") end
				exec("wedit_mod minigun on")
				if not me("InfiniteAmmo") then server("self", "InfiniteAmmo", true) end
				say("Death Machine", true)
			end),
			sub("Weapon Mods", Pages.mods),
			action("Refill Ammo", function() exec("give_ammo all") say("Max Ammo") end),
			action("Open Weapon Lab", function()
				menu.close()
				exec("wedit")
			end),
		}
		for _, item in ipairs(more) do table.insert(items, item) end
		return { title = "Weapons", items = items }
	end

	--=====================================================================
	-- MULTIPLAYER MODS
	--=====================================================================
	-- What there is of the classic multiplayer page here: trickshots and
	-- your guns' levels (WeaponXP). (No killstreaks: the engine has none.)

	function Pages.multiplayer()
		return { title = "Multiplayer Mods", items = {
			sub("Trickshot Options", function()
				return { title = "Trickshot Options", items = {
					localFlag("Trickshot Aimbot (in the air)", "trickshot"),
					action("Platform Spawner", function() server("do", "platform") end),
					localFlag("Visible Check", "visibleCheck"),
					action("Save Bot Position (yours)", function()
						savedPosition = positionOf(plr)
						say(savedPosition and "Position saved" or "No body to save the position of")
					end),
					action("Bots to Crosshair", atCrosshair("bringbots")),
				} }
			end),
			sub("Stats / Weapon Levels", function()
				return { title = "Stats / Weapon Levels", items = {
					action("Max Held Weapon Level", function() exec("weapon_xp_max") end),
					action("Unlock All (every gun maxed)", function() exec("weapon_xp_max all") end),
					action("Reset Held Weapon Level", function() exec("weapon_xp_reset") end),
					action("Reset All Weapon Levels", function() exec("weapon_xp_reset all") end),
				} }
			end),
		} }
	end

	--=====================================================================
	-- 4. BULLETS
	--=====================================================================

	local BULLETS = {
		{ "normal", "Normal Bullets" }, { "explosive", "Explosive Bullets" }, { "rocket", "Rocket Bullets" },
		{ "nuke", "Nuke Gun" }, { "molotov", "Molotov Bullets" }, { "lightning", "Lightning Bullets" },
		{ "magic", "Magic Bullets" }, { "teleport", "Teleport Gun" }, { "delete", "Delete Gun" },
		{ "model", "Spawn Object Gun" }, { "gravity", "Gravity Gun" }, { "npc", "NPC Spawn Gun" },
		{ "quake", "Earthquake Gun" },
	}
	local MODELS = { "crate", "barrel", "wall", "ramp", "tower", "platform", "ball" }

	-- THE PACKS' PROPS (every pack's Assets/Props, as the server lists them in
	-- ReplicatedStorage's GlacierProps): browsed like Dev Tools' Props tab -- a
	-- pack, then its folders, then the props.
	local function propTree()
		local root = { folders = {}, order = {}, props = {} }
		local raw = ReplicatedStorage:GetAttribute("GlacierProps")
		if type(raw) ~= "string" then return root end
		for path in string.gmatch(raw, "[^\n]+") do
			local parts = string.split(path, "/")
			local node = root
			for i = 1, #parts - 1 do
				local name = parts[i]
				if not node.folders[name] then
					node.folders[name] = { folders = {}, order = {}, props = {} }
					table.insert(node.order, name)
				end
				node = node.folders[name]
			end
			table.insert(node.props, { label = parts[#parts], path = path })
		end
		return root
	end

	local function countProps(node)
		local n = #node.props
		for _, child in pairs(node.folders) do n += countProps(child) end
		return n
	end

	-- A page of one shelf: its folders, then its props. `onPick(path, label)`;
	-- `current(path)` marks the one in use, when there is one.
	local function shelfPage(title, node, onPick, current, extra)
		return function()
			local items = {}
			for _, item in ipairs(extra or {}) do table.insert(items, item) end
			table.sort(node.order)
			for _, name in ipairs(node.order) do
				local child = node.folders[name]
				table.insert(items, { kind = "sub", label = name, page = shelfPage(name, child, onPick, current),
					current = function() return tostring(countProps(child)) end })
			end
			table.sort(node.props, function(a, b) return a.label < b.label end)
			for _, prop in ipairs(node.props) do
				if current then
					table.insert(items, { kind = "option", label = prop.label,
						current = function() return current(prop.path) end,
						run = function() onPick(prop.path, prop.label) end })
				else
					table.insert(items, action(prop.label, function() onPick(prop.path, prop.label) end))
				end
			end
			if #items == 0 then table.insert(items, action("No props in any pack's Assets/Props", function() end)) end
			return { title = title, items = items }
		end
	end

	local function basicShapes(onPick, current)
		local items = {}
		for _, m in ipairs(MODELS) do
			local label = (m:gsub("^%l", string.upper))
			if current then
				table.insert(items, { kind = "option", label = label, current = function() return current(m) end,
					run = function() onPick(m, label) end })
			else
				table.insert(items, action(label, function() onPick(m, label) end))
			end
		end
		return { title = "Basic Shapes", items = items }
	end

	function Pages.bullets()
		local items = {}
		for _, b in ipairs(BULLETS) do
			local id, label = b[1], b[2]
			table.insert(items, { kind = "option", label = label,
				current = function()
					local mode = plr:GetAttribute("BulletMode")
					return (mode == nil and id == "normal") or mode == id
				end,
				run = function() server("self", "BulletMode", id) end })
		end
		local function gunModel() return plr:GetAttribute("BulletModel") or "crate" end
		local function setGunModel(path) server("self", "BulletModel", path) end
		local function isGunModel(path) return gunModel() == path end
		table.insert(items, { kind = "sub", label = "Model Gun Fires",
			current = function() return (string.match(gunModel(), "([^/]+)$")) end,
			page = shelfPage("Model Gun Fires", propTree(), setGunModel, isGunModel, {
				sub("Basic Shapes", function() return basicShapes(setGunModel, isGunModel) end),
			}) })
		local kinds = {}
		for _, k in ipairs(splitAttribute("GlacierNPCKinds")) do table.insert(kinds, { label = k, value = k }) end
		if #kinds > 0 then
			table.insert(items, choice("NPC Gun Spawns", kinds, function() return plr:GetAttribute("BulletNPC") or kinds[1].value end,
				function(v) server("self", "BulletNPC", v) end))
		end
		return { title = "Bullets / Projectiles", items = items }
	end

	--=====================================================================
	-- 5. FUN
	--=====================================================================

	-- Slowest to fastest.
	local SLOWMO = {
		{ label = "0.05x", value = 0.05 }, { label = "0.1x", value = 0.1 }, { label = "0.25x", value = 0.25 },
		{ label = "0.5x", value = 0.5 }, { label = "0.75x", value = 0.75 }, { label = "1x  (normal)", value = 1 },
		{ label = "1.5x", value = 1.5 }, { label = "2x", value = 2 }, { label = "3x", value = 3 }, { label = "5x", value = 5 },
	}

	local function kindList(title, onPick)
		return function()
			local entries = {}
			for _, k in ipairs(splitAttribute("GlacierNPCKinds")) do table.insert(entries, { label = k, kind = k }) end
			return list(title, entries, onPick, "No NPC kinds known")
		end
	end

	function Pages.spawnNPC()
		local page = kindList("Spawn NPC", function(e)
			exec("npc_create " .. e.kind .. " 1")
			say(("Spawned: %s"):format(e.kind))
		end)()
		table.insert(page.items, action("Kill All NPCs", function() exec("npc_kill") say("Every NPC killed") end))
		table.insert(page.items, action("Clear All NPCs", function() exec("npc_clear") say("Every NPC removed") end))
		return page
	end

	function Pages.vehicles()
		local names, seen = {}, {}
		for name in pairs(VehicleDefs.Classes or {}) do
			if not seen[name] then seen[name] = true table.insert(names, name) end
		end
		local contentRoot = ReplicatedStorage:FindFirstChild("GlacierContent")
		local folder = (contentRoot and contentRoot:FindFirstChild("Vehicles")) or ReplicatedStorage:FindFirstChild("Vehicles")
		if folder then
			for _, m in ipairs(folder:GetChildren()) do
				if m:IsA("Model") and not seen[m.Name] then seen[m.Name] = true table.insert(names, m.Name) end
			end
		end
		table.sort(names)
		local entries = {}
		for _, n in ipairs(names) do table.insert(entries, { label = n }) end
		return list("Ride a Vehicle", entries, function(e)
			exec("vehicle_spawn " .. e.label)
			say(("Spawned: %s"):format(e.label))
		end, "No vehicles")
	end

	local SKY_TEXTS = { "GLACIER", "MODDED BY THE HOST", "HELLO WORLD", "GG", "ENTROPY STATION", "LOBBY" }

	function Pages.fun()
		local skyTexts = {}
		for _, t in ipairs(SKY_TEXTS) do table.insert(skyTexts, { label = t }) end
		table.insert(skyTexts, 1, { label = plr.DisplayName })
		return { title = "Fun Menu", items = {
			choice("Game Speed", SLOWMO, function() return cvarNumber("host_timescale", 1) end, function(v)
				exec("host_timescale " .. v)
				say(("Time: %sx"):format(tostring(v)))
			end),
			selfFlag("Jetpack (hold jump)", "Jetpack"),
			selfFlag("Human Torch", "Torch"),
			action("Disco Mode", function() server("world", "disco") end),
			action("Earthquake", function() server("world", "earthquake") end),
			action("Rain Explosions", function() server("world", "rainexplode") end),
			action("Grenade Rain at Crosshair", atCrosshair("rain")),
			action("Artillery Strike at Crosshair", atCrosshair("artillery")),
			action("Napalm Strike at Crosshair", atCrosshair("napalm")),
			action("Kamikaze Plane at Crosshair", atCrosshair("kamikaze")),
			action("Nuke at Crosshair", atCrosshair("nuke")),
			sub("NPC Strike at Crosshair", kindList("NPC Strike", function(e)
				local at = aimPoint()
				if at then server("world", "npcstrike", at, e.kind) else say("Aim at something") end
			end)),
			action("Fireworks", atCrosshair("fireworks")),
			action("Blood Fountain", atCrosshair("blood")),
			action("Spinning Models", function() server("do", "spin") end),
			action("Spawn Stairway to Heaven", atCrosshair("stairway")),
			action("Spawn Skybase", function() server("world", "skybase") end),
			action("Spawn Bunker", atCrosshair("bunker")),
			sub("Spawn Sky Text", function()
				return list("Sky Text", skyTexts, function(e)
					local at = aimPoint()
					if at then server("world", "skytext", at, e.label) else say("Aim at something") end
				end)
			end),
			sub("Spawn NPC", Pages.spawnNPC),
			sub("Ride a Vehicle", Pages.vehicles),
			action("Care Package at Crosshair", atCrosshair("carepackage")),
			action("AI Ignores You (30s)", function() server("do", "aiblood") end),
			sub("Model Menu", Pages.models),
			sub("Sounds Menu", Pages.sounds),
		} }
	end

	--=====================================================================
	-- 6. MODELS
	--=====================================================================

	local LOOKS = { "default", "zombie", "ghost", "gold", "shadow", "neon", "chrome" }

	function Pages.models()
		local looks = {}
		for _, l in ipairs(LOOKS) do table.insert(looks, { label = (l:gsub("^%l", string.upper)), value = l }) end
		local function putDown(path)
			local at = aimPoint()
			if at then server("world", "model", at, path) else say("Aim at something") end
		end
		return { title = "Model Menu", items = {
			choice("Change Player Model", looks, function() return plr:GetAttribute("ModLook") or "default" end,
				function(v) server("self", "Look", v) end),
			sub("Spawn Model at Crosshair", shelfPage("Spawn Model", propTree(), putDown, nil, {
				sub("Basic Shapes", function() return basicShapes(putDown) end),
			})),
			action("Delete All Spawned Models", function() server("world", "clearbuilds") end),
		} }
	end

	--=====================================================================
	-- 7. TELEPORT
	--=====================================================================

	function Pages.teleportPlayers()
		local entries = {}
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= plr then table.insert(entries, { label = other.DisplayName, player = other }) end
		end
		return list("Teleport to Player", entries, function(e)
			local pos = e.player.Parent and positionOf(e.player)
			if pos then
				setpos(pos + Vector3.new(0, 1, 0))
				say(("Teleported to %s"):format(e.label))
			else
				say(("%s has no body to go to"):format(e.label))
			end
		end, "Nobody else is here")
	end

	-- The map's spawn points (its spawn_ tags), its middle, and high above it.
	function Pages.locations()
		local entries = {}
		for _, tag in ipairs(CollectionService:GetAllTags()) do
			if string.sub(tag, 1, 6) == "spawn_" then
				for i, part in ipairs(CollectionService:GetTagged(tag)) do
					if part:IsA("BasePart") then
						local name = (tag:sub(7):gsub("^%l", string.upper))
						table.insert(entries, { label = ("Spawn: %s %d"):format(name, i), at = part.Position + Vector3.new(0, 4, 0) })
					end
				end
			end
		end
		table.sort(entries, function(a, b) return a.label < b.label end)
		-- The live map (MapServer tags it; it keeps its own name), a Folder
		-- or a Model.
		local map = CollectionService:GetTagged("GlacierMap")[1]
		if map and map:IsDescendantOf(Workspace) then
			local ModelAxis = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ModelAxis"))
			local cf, size = ModelAxis.Box(map)
			table.insert(entries, { label = "Map Centre (on top)", at = cf.Position + Vector3.new(0, size.Y / 2 + 4, 0) })
			table.insert(entries, { label = "Out of Map (above it)", at = cf.Position + Vector3.new(0, size.Y / 2 + 120, 0) })
		end
		return list("Map Locations", entries, function(e)
			setpos(e.at)
			say(("Teleported: %s"):format(e.label))
		end, "No spawn points on this map")
	end

	function Pages.teleport()
		return { title = "Teleport Menu", items = {
			action("Teleport to Crosshair", function()
				local at, normal = aimPoint()
				if at then
					setpos(at + (normal or Vector3.yAxis) * 2 + Vector3.new(0, 3, 0))
					say("Teleported")
				else
					say("Nothing there to stand on")
				end
			end),
			action("Teleport to Sky", function() server("do", "sky") end),
			action("Save Position", function()
				savedPosition = positionOf(plr)
				say(savedPosition and "Position saved" or "No body to save the position of")
			end),
			action("Load Position", function()
				if savedPosition then
					setpos(savedPosition)
					say("Position loaded")
				else
					say("Nothing saved yet")
				end
			end),
			sub("Teleport to Player", Pages.teleportPlayers),
			action("Teleport All to Me", function() server("all", "bring") end),
			sub("Map Locations", Pages.locations),
		} }
	end

	--=====================================================================
	-- 8. VISIONS
	--=====================================================================

	function Pages.visions()
		local items = {}
		for _, id in ipairs(VISION_ORDER) do
			table.insert(items, { kind = "option", label = VISIONS[id].label,
				current = function() return Mods.vision == id end,
				run = function()
					Mods.vision = id
					say(("Vision: %s"):format(VISIONS[id].label))
				end })
		end
		return { title = "Visions", items = items }
	end

	-- VISUALS: how the screen looks -- visions, the field of view, seeing
	-- through walls, the HUD, and text you put up for everyone.
	function Pages.visualsMenu()
		return { title = "Visuals", items = {
			{ kind = "sub", label = "Visions", page = Pages.visions,
				current = function() return VISIONS[Mods.vision] and VISIONS[Mods.vision].label or "Default" end },
			choice("FOV Slider", FOVS, function() return cvarNumber("fov", 80) end, function(v)
				Config.Set("fov", v)
				say(("FOV: %d"):format(v))
			end),
			localFlag("ESP / Wallhack", "wallhack"),
			localFlag("ESP Boxes", "espBoxes"),
			localFlag("ESP Names", "espNames"),
			toggle("Hide HUD", function() return Config.Get("cl_hud") == false end, function(on)
				Config.Set("cl_hud", not on)
				say("Hide HUD", on)
			end),
			toggle("Pro Mod (no sway / bob)", function() return Mods.proMod end, function(on)
				setProMod(on)
				say("Pro Mod", on)
			end),
			sub("Text Spawner", Pages.messages),
		} }
	end

	--=====================================================================
	-- 9. MESSAGES
	--=====================================================================

	local PRESETS = {
		"Welcome to the lobby!", "Modded by the host", "Don't forget to have fun", "GG everyone",
		"Glacier Engine", "Stay frosty", "Hold aim + inspect for the menu", "Lobby closing soon",
	}

	local function typeMessage(style)
		return action("Type Your Own...", function()
			menu.ask("Type a message, Enter to send", function(text) server("message", style, text:sub(1, 140)) end)
		end)
	end

	local function presetPage(title, style)
		return function()
			local items = { typeMessage(style) }
			for _, p in ipairs(PRESETS) do
				table.insert(items, action(p, function() server("message", style, p) end))
			end
			return { title = title, items = items }
		end
	end

	function Pages.messages()
		return { title = "Text Spawner", items = {
			sub("Typewriter Text", presetPage("Typewriter Text", "typewriter")),
			sub("Print Message to All", presetPage("Print to All", "print")),
			action("Flashing Welcome Message", function()
				server("message", "flash", ("Welcome to %s's lobby"):format(plr.DisplayName))
			end),
			sub("Flashing Message", presetPage("Flashing Message", "flash")),
			toggle("Scrolling Ticker Text", function() return ui.tickerBar.Visible end, function(on)
				if on then
					server("message", "ticker", ("%s's lobby  ·  Glacier Engine  ·  Hold aim + inspect for the menu  ·  Have fun"):format(plr.DisplayName))
				else
					server("message", "tickeroff", "")
				end
			end),
			sub("Custom Ticker", presetPage("Custom Ticker", "ticker")),
		} }
	end

	--=====================================================================
	-- 10. SOUNDS
	--=====================================================================

	function Pages.sounds()
		local keys = {}
		for key, def in pairs(SoundKeys.Defs) do
			if type(def) == "table" and def.ids and #def.ids > 0 and not def.loop and not key:match("__") then
				table.insert(keys, { label = key })
			end
		end
		table.sort(keys, function(a, b) return a.label < b.label end)
		local page = list("Sounds Menu", keys, function(e)
			server("sound", e.label)
		end, "No sounds")
		table.insert(page.items, 1, action("Stop All Sounds", function() server("sound", "stop") end))
		return page
	end

	--=====================================================================
	-- 11. GAME MODES
	--=====================================================================

	function Pages.gamemodes()
		local names = {}
		local raw = Workspace:GetAttribute("GlacierGamemodes")
		if type(raw) == "string" then
			for n in string.gmatch(raw, "[^,]+") do table.insert(names, { label = n }) end
		end
		local page = list("Game Modes", names, function(e)
			server("gamemode", e.label)
			say(("Game mode: %s"):format(e.label))
		end, "No game modes")
		table.insert(page.items, action("Restart This Game Mode", function() exec("gamemode_restart") say("Restarting") end))
		return page
	end

	--=====================================================================
	-- 12. PLAYERS
	--=====================================================================
	-- Each player -- you too -- and what can be done to them. The server
	-- checks your level against theirs for every one of these.

	local function targetPuppet(p)
		local ok, puppet = pcall(Glacier.PuppetOf, p)
		return ok and puppet or nil
	end

	local function onPlayer(p, op, arg)
		if not p.Parent then return say("They left") end
		server("player", p.UserId, op, arg)
	end

	function Pages.verify(p)
		return function()
			local items = {}
			local mine = myLevel()
			for level = 0, COHOST do
				if level < mine and (mine >= COHOST or level <= VIP) then
					table.insert(items, { kind = "option", label = LEVEL_NAMES[level],
						current = function() return levelOf(p) == level end,
						run = function() onPlayer(p, "access", level) end })
				end
			end
			if #items == 0 then table.insert(items, action("You cannot verify anyone", function() end)) end
			return { title = "Verify " .. p.DisplayName, items = items }
		end
	end

	function Pages.giveTo(p)
		return function()
			local weapons = givables()
			return list("Give " .. p.DisplayName, weapons, function(e)
				onPlayer(p, "give", e.class)
			end, "Nothing to give")
		end
	end

	function Pages.playerPage(p)
		return function()
			local isMe = p == plr
			local items = {}
			if not isMe then
				table.insert(items, { kind = "sub", label = "Verification", page = Pages.verify(p),
					current = function() return LEVEL_NAMES[levelOf(p)] end })
			end
			local more = {
				toggle("Give God Mode", function()
					local puppet = targetPuppet(p)
					return puppet ~= nil and puppet:GetAttribute("God") == true
				end, function() onPlayer(p, "god") end),
				toggle("Give Demi-God", function()
					local puppet = targetPuppet(p)
					return puppet ~= nil and puppet:GetAttribute("Buddha") == true
				end, function() onPlayer(p, "buddha") end),
				toggle("Give Infinite Ammo", function() return p:GetAttribute("InfiniteAmmo") == true end,
					function() onPlayer(p, "infammo") end),
				toggle("Give Unlimited Reserve", function() return p:GetAttribute("InfiniteReserve") == true end,
					function() onPlayer(p, "infreserve") end),
				toggle("Give Aimbot", function() return p:GetAttribute("Aimbot") == true end,
					function() onPlayer(p, "aimbot") end),
				action("Give All Weapons", function() onPlayer(p, "giveall") end),
				sub("Give Weapon", Pages.giveTo(p)),
				action("Teleport to Me", function() onPlayer(p, "bring") end),
				action("Teleport to Them", function() onPlayer(p, "goto") end),
				toggle("Freeze", function() return p:GetAttribute("Frozen") == true end,
					function() onPlayer(p, "freeze") end),
				toggle("Upside Down", function() return Glacier.IsUpsideDown(p) end,
					function() onPlayer(p, "upsidedown") end),
				action("Blind Player", function() onPlayer(p, "blind") end),
				action("Send to Sky", function() onPlayer(p, "launch") end),
				action("Heal", function() onPlayer(p, "heal") end),
				action("Respawn", function() onPlayer(p, "respawn") end),
				action("Kill Player", function() onPlayer(p, "kill") end),
				action("Blow Them Up", function() onPlayer(p, "explode") end),
				action("Drop Their Weapon", function() onPlayer(p, "drop") end),
				action("Take Weapons", function() onPlayer(p, "strip") end),
				toggle("Make Them Invisible", function() return p:GetAttribute("Invisible") == true end,
					function() onPlayer(p, "invisible") end),
				toggle("AI Ignores Them", function() return p:GetAttribute("NPCIgnore") == true end,
					function() onPlayer(p, "npcignore") end),
				sub("Spawn NPC on Them", kindList("Spawn on " .. p.DisplayName, function(e)
					onPlayer(p, "npc", e.kind)
				end)),
				action("Print Their Info", function() onPlayer(p, "info") end),
			}
			for _, item in ipairs(more) do table.insert(items, item) end
			if not isMe and myLevel() >= COHOST then
				table.insert(items, action("Kick Player", function() onPlayer(p, "kick") end))
			end
			if not isMe and myLevel() >= HOST then
				table.insert(items, action("Make Them Host", function() onPlayer(p, "makehost") end))
			end
			return { title = isMe and (p.DisplayName .. " (You)") or p.DisplayName, items = items }
		end
	end

	function Pages.players()
		local items = {}
		local everyone = Players:GetPlayers()
		table.sort(everyone, function(a, b)
			if (a == plr) ~= (b == plr) then return a == plr end
			return levelOf(a) > levelOf(b)
		end)
		if myLevel() >= ADMIN then
			table.insert(items, sub("All Players", Pages.allPlayers))
		end
		for _, p in ipairs(everyone) do
			table.insert(items, { kind = "sub", label = p == plr and (p.DisplayName .. "  (You)") or p.DisplayName,
				page = Pages.playerPage(p), current = function() return LEVEL_NAMES[levelOf(p)] end })
		end
		return { title = "Players Menu", items = items }
	end

	--=====================================================================
	-- 13. ALL PLAYERS
	--=====================================================================

	function Pages.allPlayers()
		local function all(label, op)
			return action(label, function() server("all", op) end)
		end
		local items = {
			all("All God Mode", "god"),
			all("All Infinite Ammo", "infammo"),
			action("All Verified", function() server("allaccess", VERIFIED) end),
			action("All VIP", function() server("allaccess", VIP) end),
			action("Unverify All", function() server("allaccess", 0) end),
			all("Kill All", "kill"),
			all("Freeze All", "freeze"),
			toggle("Everyone Upside Down", function() return Config.Values.sv_upsidedown == true end, function(on)
				exec("sv_upsidedown " .. (on and "1" or "0"))
				say("Everyone Upside Down", on)
			end),
			all("Teleport All to Me", "bring"),
			all("Teleport All to Sky", "launch"),
			all("Heal All", "heal"),
			all("Respawn All", "respawn"),
			all("Blow Up All", "explode"),
			all("Take All Weapons", "strip"),
			toggle("AI Ignores All Players", function() return Config.ai_ignoreplayers == true end,
				function() server("do", "aiignore") end),
			toggle("Show AI Routes", function() return Config.ai_showpaths == true end,
				function() server("do", "aipaths") end),
		}
		if myLevel() >= COHOST then
			table.insert(items, action("Kick All", function() server("kickall") end))
		end
		return { title = "All Players Menu", items = items }
	end

	--=====================================================================
	-- 14. LOBBY / HOST
	--=====================================================================

	function Pages.lobby()
		local gravity = defaultOf("sv_gravity", 72.7)
		local speed = defaultOf("sv_maxspeed", 22.7)
		local jump = defaultOf("sv_jump_impulse", 24.4)
		local function scaled(label, key, base, options)
			local opts = {}
			for _, o in ipairs(options) do table.insert(opts, { label = o[1], value = o[2] }) end
			return choice(label, opts, function() return cvarNumber(key, base) / base end, function(v)
				exec(("%s %s"):format(key, tostring(base * v)))
				say(("%s: x%s"):format(label, tostring(v)))
			end)
		end
		local presets = splitAttribute("GlacierLightPresets")
		local looks = {}
		for _, p in ipairs(presets) do table.insert(looks, { label = p }) end
		local maps = {}
		local folder = ReplicatedStorage:FindFirstChild("Maps")
		if folder then
			for _, m in ipairs(folder:GetChildren()) do table.insert(maps, { label = m.Name }) end
		end
		table.sort(maps, function(a, b) return a.label < b.label end)
		local items = {
			scaled("Gravity", "sv_gravity", gravity, { { "Normal", 1 }, { "Low", 0.4 }, { "Moon", 0.16 }, { "Heavy", 2 } }),
			choice("Timescale", SLOWMO, function() return cvarNumber("host_timescale", 1) end, function(v)
				exec("host_timescale " .. v)
				say(("Time: %sx"):format(tostring(v)))
			end),
			scaled("Jump Height Editor", "sv_jump_impulse", jump, { { "x1  (normal)", 1 }, { "x1.5", 1.5 }, { "x2", 2 }, { "x3", 3 } }),
			scaled("Speed Editor", "sv_maxspeed", speed, { { "x1  (normal)", 1 }, { "x1.5", 1.5 }, { "x2", 2 }, { "x3", 3 } }),
			toggle("Pause Game", function() return Workspace:GetAttribute("ModMenuPaused") ~= nil end,
				function() server("lobby", "pause") end),
			action("Fast Restart", function() exec("mp_restartgame 1") say("Fast restart") end),
			action("Restart Map", function() server("lobby", "restartmap") end),
			action("End Game", function() server("lobby", "endgame") end),
			sub("Change Map", function()
				return list("Change Map", maps, function(e)
					exec("changelevel " .. e.label)
					say(("Loading %s"):format(e.label))
				end, "No maps")
			end),
			sub("Lighting", function()
				return list("Lighting", looks, function(e)
					exec(("light_preset %s 2"):format(e.label))
					say(("Lighting: %s"):format(e.label))
				end, "No lighting presets known")
			end),
			sub("Change Gamemode", Pages.gamemodes),
			sub("Bots", function()
				return { title = "Bots", items = {
					sub("Spawn Bot", Pages.spawnNPC),
					action("Kick All Bots", function() exec("npc_clear") say("Every bot removed") end),
					toggle("Freeze Bots", function() return Workspace:GetAttribute("ModMenuBotsFrozen") == true end,
						function() server("do", "freezebots") end),
					action("Bots to Crosshair", atCrosshair("bringbots")),
					toggle("AI Ignores All Players", function() return Config.ai_ignoreplayers == true end,
						function() server("do", "aiignore") end),
					toggle("Show AI Routes", function() return Config.ai_showpaths == true end,
						function() server("do", "aipaths") end),
				} }
			end),
			action("Clear Dropped Weapons", function() exec("cleardrops") say("Drops cleared") end),
			action("Delete All Spawned Models", function() server("world", "clearbuilds") end),
			action("Respawn Everyone", function() exec("respawn all") say("Everyone respawned") end),
		}
		if myLevel() >= COHOST then
			table.insert(items, 5, toggle("Anti-Join", function() return Workspace:GetAttribute("ModMenuAntiJoin") == true end,
				function() server("lobby", "antijoin") end))
		end
		if myLevel() >= HOST then
			table.insert(items, 6, toggle("Lock Menu for Others", function() return Workspace:GetAttribute("ModMenuLocked") == true end,
				function() server("lobby", "lockmenu") end))
		end
		return { title = "Lobby / Host Menu", items = items }
	end

	--=====================================================================
	-- 15. MENU CUSTOMIZATION
	--=====================================================================

	local function optionsOf(order)
		local out = {}
		for _, v in ipairs(order) do
			table.insert(out, { label = (v:gsub("^%l", string.upper)), value = v })
		end
		return out
	end

	local CUSTOM_KEYS = { "cl_modmenu_theme", "cl_modmenu_bar", "cl_modmenu_bg", "cl_modmenu_title", "cl_modmenu_text",
		"cl_modmenu_side", "cl_modmenu_alpha", "cl_modmenu_anim", "cl_modmenu_sounds", "cl_modmenu_hints",
		"cl_modmenu_freeze", "cl_modmenu_scroll" }
	local SCROLL_SPEEDS = {
		{ label = "Slow", value = 0.12 }, { label = "Normal", value = 0.07 }, { label = "Fast", value = 0.04 },
	}

	function Pages.settings()
		local function colours(label, key, withTheme)
			local order = {}
			if withTheme then table.insert(order, "theme") end
			for _, n in ipairs(COLOUR_ORDER) do table.insert(order, n) end
			return choice(label, optionsOf(order), function() return Config.Get(key) end, function(v)
				Config.Set(key, v)
				paintPanel()
			end)
		end
		local alphas = {}
		for _, a in ipairs({ 0, 0.15, 0.28, 0.45, 0.6, 0.75 }) do
			table.insert(alphas, { label = ("%d%%"):format(math.floor((1 - a) * 100 + 0.5)), value = a })
		end
		return { title = "Menu Settings", items = {
			choice("Menu Theme", optionsOf(THEME_ORDER), function() return Config.Get("cl_modmenu_theme") end, function(v)
				Config.Set("cl_modmenu_theme", v)
			end),
			colours("Scrollbar Color", "cl_modmenu_bar", true),
			colours("Background Color", "cl_modmenu_bg", false),
			colours("Title Color", "cl_modmenu_title", true),
			colours("Text Color", "cl_modmenu_text", false),
			choice("Menu Position", optionsOf({ "left", "center", "right" }), function() return Config.Get("cl_modmenu_side") end, function(v)
				Config.Set("cl_modmenu_side", v)
				menu.place(true)
			end),
			choice("Menu Shader", alphas, function() return cvarNumber("cl_modmenu_alpha", 0.28) end, function(v)
				Config.Set("cl_modmenu_alpha", v)
				paintPanel()
			end),
			toggle("Menu Animations", function() return Config.Get("cl_modmenu_anim") ~= false end, function(on)
				Config.Set("cl_modmenu_anim", on)
			end),
			choice("Scroll Speed", SCROLL_SPEEDS, function() return cvarNumber("cl_modmenu_scroll", 0.07) end, function(v)
				Config.Set("cl_modmenu_scroll", v)
			end),
			toggle("Toggle Instructions", function() return Config.Get("cl_modmenu_hints") ~= false end, function(on)
				Config.Set("cl_modmenu_hints", on)
			end),
			toggle("Freeze Controls When Open", function() return Config.Get("cl_modmenu_freeze") == true end, function(on)
				Config.Set("cl_modmenu_freeze", on)
			end),
			toggle("Sound On/Off", function() return Config.Get("cl_modmenu_sounds") ~= false end, function(on)
				Config.Set("cl_modmenu_sounds", on)
			end),
			choice("Default Binds (Open With)", optionsOf(COMBO_ORDER), function() return Config.Get("cl_modmenu_combo") end, function(v)
				Config.Set("cl_modmenu_combo", v)
				local c = COMBOS[v]
				if c then say(("Opens with %s + %s"):format(c[3], c[4])) end
			end),
			action("Reset to Default", function()
				for _, k in ipairs(CUSTOM_KEYS) do
					local ok, v = pcall(Config.GetDefault, k)
					if ok then Config.Set(k, v) end
				end
				paintPanel()
				menu.place(true)
				say("Menu reset")
			end),
		} }
	end

	--=====================================================================
	-- PACKS' PAGES
	--=====================================================================
	-- A pack adds its own page with a Commands module (ReplicatedStorage.
	-- PackCommands): its items run console lines -- its own commands -- which
	-- the server checks against the level the pack gave each.

	local PackCommands = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackCommands"))

	local function packItems(list)
		local items = {}
		for _, it in ipairs(type(list) == "table" and list or {}) do
			if type(it) == "table" then
				local label = tostring(it.label or "?")
				if type(it.items) == "table" then
					local inner = it.items
					table.insert(items, sub(label, function() return { title = label, items = packItems(inner) } end))
				elseif type(it.run) == "string" then
					local line = it.run
					if type(it.on) == "function" then
						local on = it.on
						table.insert(items, toggle(label, function()
							local ok, v = pcall(on, plr)
							return ok and v == true
						end, function(now)
							exec(line)
							say(label, now)
						end))
					else
						table.insert(items, action(label, function()
							exec(line)
							say(label)
						end))
					end
				elseif type(it.run) == "function" then
					-- Runs here, on this screen; a console line it hands back
					-- runs as if picked (a "to crosshair" works out where).
					local fn = it.run
					local function go()
						local ok, line = pcall(fn, plr)
						if not ok then
							feed(('<font color="%s">%s</font>'):format(BAD, tostring(line)))
						elseif type(line) == "string" and line ~= "" then
							exec(line)
						end
					end
					if type(it.on) == "function" then
						local on = it.on
						table.insert(items, toggle(label, function()
							local ok, v = pcall(on, plr)
							return ok and v == true
						end, function(now)
							go()
							say(label, now)
						end))
					else
						table.insert(items, action(label, go))
					end
				end
			end
		end
		if #items == 0 then table.insert(items, action("(nothing here)", function() end)) end
		return items
	end

	-- Each page with the least level it needs; the server checks again.
	function Pages.main()
		local items = {}
		local mine = myLevel()
		local function add(level, item)
			if mine >= level then table.insert(items, item) end
		end
		-- As the classic menus had it: your own mods, then each installed
		-- pack's (Zombies Mods), multiplayer, weapons, bullets, aimbot,
		-- visuals, fun, getting about, the lobby and the players, and the
		-- menu's own settings last.
		add(VERIFIED, sub("Main Mods", Pages.mainMods))
		local okMenus, menus = pcall(PackCommands.Menus)
		for _, m in ipairs(okMenus and menus or {}) do
			local entry = m
			add(entry.level, sub(entry.title, function() return { title = entry.title, items = packItems(entry.items) } end))
		end
		add(VERIFIED, sub("Multiplayer Mods", Pages.multiplayer))
		add(VERIFIED, sub("Weapons", Pages.weapons))
		add(VERIFIED, sub("Bullets / Projectiles", Pages.bullets))
		add(VERIFIED, sub("Aimbot", Pages.aimbot))
		add(VERIFIED, sub("Visuals", Pages.visualsMenu))
		add(VIP, sub("Fun Menu", Pages.fun))
		add(VERIFIED, sub("Teleport Menu", Pages.teleport))
		add(ADMIN, sub("Lobby / Host Menu", Pages.lobby))
		add(ADMIN, sub("Players Menu", Pages.players))
		-- Players' saves (DataPages): the developers' alone.
		if ctx.isDeveloper then table.insert(items, sub("DATA", Pages.data)) end
		add(VERIFIED, sub("Menu Settings", Pages.settings))
		add(VERIFIED, action("Close Menu", function() menu.close() end))
		return { title = "Main Menu", items = items }
	end

	if ctx.isDeveloper then require(script.Parent:WaitForChild("DataPages"))(ctx, Pages) end

	return Pages
end
