-- ModuleScript: BulletScopeTools
-- The Weapons tab's "Bullet & scope" section, for the picked weapon:
--
--   BULLET   flies (sv_ballistics) or hitscan; its speed, drop, size and
--            how long it lasts; how it looks -- a small sphere, or a model
--            (the selected one, copied into the pack's Assets) -- its colour
--            and trail; how often a round is a tracer. With how far a round
--            drops at a few ranges, from its speed and drop.
--   FLASH    the muzzle flash: on or off, its colour, size, time, light,
--            smoke, chance and images (or the model's own emitters).
--   SCOPE    on or off; zoom levels; the overlay (a picture over the screen,
--            the weapon's own image or a plain lens) or none (an iron sight,
--            a red dot); look speed, spread in and out, zoom time, a bolt
--            action's out-after-each-shot.
--
-- Everything is written into the module as the Stats section writes:
-- only the value changed (WeaponSource).

local Selection = game:GetService("Selection")

local UI = require(script.Parent.UI)
local CodeIndex = require(script.Parent.CodeIndex)
local Registry = require(script.Parent.Registry)
local WeaponSource = require(script.Parent.WeaponSource)
local WeaponPreview = require(script.Parent.WeaponPreview)

local BulletScopeTools = {}

local SHELL_COLOURS = {
	{ "brass", 205, 165, 75 }, { "steel", 170, 172, 178 }, { "red hull", 170, 40, 35 }, { "green hull", 60, 110, 60 },
}

-- One side of `shells` (fire or reload) as written: { marker, count, delay }.
local function readSide(text)
	if not text then return nil end
	if text == "true" then return { count = 1, delay = 0 } end
	return {
		marker = string.match(text, "marker%s*=%s*\"([^\"]*)\""),
		count = tonumber(string.match(text, "count%s*=%s*([%d%.]+)")) or 1,
		delay = tonumber(string.match(text, "delay%s*=%s*([%d%.]+)")) or 0,
	}
end

local function sideLiteral(side)
	local parts = {}
	if side.marker and side.marker ~= "" then table.insert(parts, "marker = " .. string.format("%q", side.marker)) end
	table.insert(parts, "count = " .. WeaponSource.Number(math.max(math.floor(side.count or 1), 1)))
	if (side.delay or 0) > 0 then table.insert(parts, "delay = " .. WeaponSource.Number(side.delay)) end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- The animation id the module gives `name`, as the preview loads it.
local function animId(text, name)
	local v = WeaponSource.Get(text, "viewmodelAnims." .. name)
	local digits = v and string.match(v, "(%d%d%d%d+)")
	return digits and ("rbxassetid://" .. digits) or nil
end

local GRAVITY = 72.7   -- sv_gravity's default, for the drop table
local COLOURS = {
	{ "warm", 255, 225, 170 }, { "white", 245, 245, 245 }, { "red", 255, 90, 70 },
	{ "green", 110, 255, 120 }, { "blue", 120, 190, 255 }, { "violet", 200, 130, 255 },
}

local function trim(s) return (tostring(s or ""):match("^%s*(.-)%s*$")) end

-- The pack a module is in (the folder under ServerStorage.Packs), or nil.
local function packOf(module)
	local packs = Registry.PacksFolder()
	local node = module
	while node and node.Parent do
		if node.Parent == packs then return node end
		node = node.Parent
	end
	return nil
end

local function numberRow(sec, text, path, placeholder, note, deps, ctx)
	local r = UI.Row(sec)
	UI.Label(r, path, { width = UDim.new(0, 130), small = true })
	local box = UI.TextBox(r, placeholder, UDim.new(0, 90))
	local written = WeaponSource.Get(text, path)
	box.Text = written or ""
	box.FocusLost:Connect(function(enter)
		if not enter then return end
		local t = trim(box.Text)
		if t == (written or "") then return end
		if t == "" then
			local ok, err = deps.removeField(path)
			ctx.setStatus(ok and (path .. " back to its default") or tostring(err), not ok)
			ctx.rebuild()
			return
		end
		if not tonumber(t) then
			ctx.setStatus(path .. " takes a number", true)
			box.Text = written or ""
			return
		end
		local ok, err = deps.setField(path, t)
		ctx.setStatus(ok and ("%s = %s"):format(path, t) or (path .. ": " .. tostring(err)), not ok)
		ctx.rebuild()
	end)
	UI.Label(r, note, { width = UDim.new(1, -230), dim = true, small = true })
end

-- An image id: a number, rbxassetid://n or rbxasset://...; empty for the
-- default, `false` (where allowed) for none.
local function imageRow(sec, text, path, note, allowNone, deps, ctx)
	local r = UI.Row(sec)
	UI.Label(r, path, { width = UDim.new(0, 130), small = true })
	local box = UI.TextBox(r, "default", UDim.new(0, 150))
	local written = WeaponSource.Get(text, path)
	box.Text = written and (WeaponSource.Unquote(written) or written) or ""
	box.FocusLost:Connect(function(enter)
		if not enter then return end
		local t = trim(box.Text)
		local ok, err, what
		if t == "" then
			ok, err = deps.removeField(path)
			what = path .. " back to its default"
		elseif t == "false" and allowNone then
			ok, err = deps.setField(path, "false")
			what = path .. ": none"
		else
			local id = t:match("^(%d+)$") or t:match("^rbxassetid://(%d+)$")
			local value = id and ("rbxassetid://" .. id) or (t:match("^rbxasset://[%w_%./%-]+$") and t) or nil
			if not value then
				ctx.setStatus(path .. " takes an image id (a number or rbxassetid://number)", true)
				box.Text = written and (WeaponSource.Unquote(written) or written) or ""
				return
			end
			ok, err = deps.setField(path, string.format("%q", value))
			what = path .. " = " .. value
		end
		ctx.setStatus(ok and what or tostring(err), not ok)
		ctx.rebuild()
	end)
	UI.Label(r, note, { width = UDim.new(1, -290), dim = true, small = true })
end

local FLASH_COLOURS = {
	{ "fire", 255, 196, 120 }, { "yellow", 255, 228, 150 }, { "white", 245, 245, 245 },
	{ "red", 255, 110, 80 }, { "plasma", 140, 200, 255 }, { "green", 140, 255, 150 },
}

local function boolRow(sec, text, path, default, note, deps, ctx)
	local r = UI.Row(sec)
	UI.Label(r, path, { width = UDim.new(0, 130), small = true })
	local written = WeaponSource.Get(text, path)
	local on
	if written == "true" then on = true elseif written == "false" then on = false else on = default end
	UI.Button(r, (on and "on" or "off") .. (written and "" or " (default)"), function()
		local ok, err = deps.setField(path, on and "false" or "true")
		ctx.setStatus(ok and ("%s = %s"):format(path, tostring(not on)) or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 90, active = on })
	UI.Label(r, note, { width = UDim.new(1, -230), dim = true, small = true })
end

function BulletScopeTools.Section(body, ctx, deps, module)
	local sec = UI.Section(body, "Bullet, shells, flash & scope", true)
	local text = CodeIndex.SourceOf(module) or ""
	if not WeaponSource.Parse(text) then
		UI.Label(sec, "Cannot read this module.", { color = "ErrorText" })
		return
	end

	-- ---- the bullet ----
	UI.Label(sec, "BULLET", { small = true, bold = true })
	local hitscan = WeaponSource.Get(text, "ballistic") == "false"
	local r0 = UI.Row(sec)
	UI.Label(r0, "Its rounds", { width = UDim.new(0, 130), small = true })
	UI.Button(r0, hitscan and "arrive at once (hitscan)" or "fly and drop", function()
		local ok, err
		if hitscan then ok, err = deps.removeField("ballistic") else ok, err = deps.setField("ballistic", "false") end
		ctx.setStatus(ok and (hitscan and "Rounds fly (with sv_ballistics on)" or "Rounds are hitscan") or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = not hitscan })
	UI.Label(sec, "Flying rounds go through and off things as hitscan ones do (penetration, ricochet). A blade never flies; "
		.. "sv_ballistics 0 makes every gun hitscan.", { dim = true, small = true })

	if not hitscan then
		numberRow(sec, text, "bullet.speed", "2200", "studs/s it leaves at (sv_bullet_speed)", deps, ctx)
		numberRow(sec, text, "bullet.drop", "1", "of gravity: 0 flies straight (sv_bullet_drop)", deps, ctx)
		numberRow(sec, text, "bullet.life", "3", "seconds before it is gone", deps, ctx)
		numberRow(sec, text, "bullet.size", "0.12", "the sphere's size, studs", deps, ctx)

		-- How far it falls.
		local speed = tonumber(WeaponSource.Get(text, "bullet.speed")) or 2200
		local drop = tonumber(WeaponSource.Get(text, "bullet.drop")) or 1
		local bits = {}
		for _, range in ipairs({ 100, 300, 600 }) do
			local t = range / math.max(speed, 1)
			table.insert(bits, ("%d studs: %.2fs, drops %.1f"):format(range, t, 0.5 * GRAVITY * drop * t * t))
		end
		UI.Label(sec, table.concat(bits, "   |   "), { dim = true, small = true })

		-- Its look: the sphere, or a model.
		local model = WeaponSource.Unquote(WeaponSource.Get(text, "bullet.model"))
		local r1 = UI.Row(sec)
		UI.Label(r1, "Looks like", { width = UDim.new(0, 130), small = true })
		local sphere = WeaponSource.Get(text, "bullet.model") == "false"
		UI.Label(r1, sphere and "a small sphere" or model and ("model " .. model)
			or "the game's round (sv_bullet_model)", { width = UDim.new(0, 150) })
		UI.Button(r1, "Use selected model", function()
			local sel = Selection:Get()[1]
			if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
				ctx.setStatus("Select a Model or a part to be the bullet first", true)
				return
			end
			local pack = packOf(module)
			if not pack then
				ctx.setStatus("This weapon is not in a pack: put the model at the ReplicatedStorage root and type its name into bullet.model", true)
				return
			end
			local assets = pack:FindFirstChild("Assets")
			if not assets then
				assets = Instance.new("Folder")
				assets.Name = "Assets"
				assets.Parent = pack
			end
			local name = module.Name .. "Bullet"
			local old = assets:FindFirstChild(name)
			if old then old:Destroy() end
			local copy = sel:Clone()
			copy.Name = name
			for _, d in ipairs(copy:GetDescendants()) do
				if d:IsA("BasePart") then d.Anchored, d.CanCollide = true, false end
			end
			if copy:IsA("BasePart") then copy.Anchored, copy.CanCollide = true, false end
			copy.Parent = assets
			local ok, err = deps.setField("bullet.model", string.format("%q", name))
			ctx.setStatus(ok and ("Bullet model: %s (in %s.Assets; its front faces the way it flies)"):format(name, pack.Name)
				or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 130 })
		if model or sphere then
			UI.Button(r1, "Default", function()
				local ok, err = deps.removeField("bullet.model")
				ctx.setStatus(ok and "Bullet: the game's round (sv_bullet_model), or a sphere without one" or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 60 })
		end
		if not sphere then
			UI.Button(r1, "Sphere", function()
				local ok, err = deps.setField("bullet.model", "false")
				ctx.setStatus(ok and "Bullet: a small sphere" or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 60 })
		end
		local r2 = UI.Row(sec)
		UI.Label(r2, "bullet.color", { width = UDim.new(0, 130), small = true })
		for _, c in ipairs(COLOURS) do
			UI.Swatch(r2, Color3.fromRGB(c[2], c[3], c[4]), function()
				local ok, err = deps.setField("bullet.color", ("Color3.fromRGB(%d, %d, %d)"):format(c[2], c[3], c[4]))
				ctx.setStatus(ok and ("bullet.color: " .. c[1]) or tostring(err), not ok)
				ctx.rebuild()
			end)
		end
		boolRow(sec, text, "bullet.trail", true, "a faint streak behind it (tracer rounds always glow)", deps, ctx)
		numberRow(sec, text, "tracer.chance", "1", "how often a round is a tracer (0..1): it glows and streaks", deps, ctx)
		numberRow(sec, text, "tracer.width", "0.05", "a tracer's streak, studs", deps, ctx)
	end

	-- ---- spent shells ----
	UI.Label(sec, "SHELLS", { small = true, bold = true })
	local fireSide = readSide(WeaponSource.Get(text, "shells.fire"))
	local reloadSide = readSide(WeaponSource.Get(text, "shells.reload"))
	local mode = (fireSide and reloadSide) and "both" or fireSide and "fire" or reloadSide and "reload" or "none"
	local r6 = UI.Row(sec)
	UI.Label(r6, "Throws shells", { width = UDim.new(0, 130), small = true })
	local MODES = { "none", "fire", "reload", "both" }
	local LABEL = { none = "never", fire = "on each shot", reload = "on each reload", both = "on shots and reloads" }
	UI.Button(r6, LABEL[mode], function()
		local nextMode = MODES[(table.find(MODES, mode) or 1) % #MODES + 1]
		local wantFire = nextMode == "fire" or nextMode == "both"
		local wantReload = nextMode == "reload" or nextMode == "both"
		local ok, err = true, nil
		if wantFire and not fireSide then ok, err = deps.setField("shells.fire", "{ count = 1 }")
		elseif not wantFire and fireSide then ok, err = deps.removeField("shells.fire") end
		if ok and wantReload and not reloadSide then ok, err = deps.setField("shells.reload", "{ count = 1 }")
		elseif ok and not wantReload and reloadSide then ok, err = deps.removeField("shells.reload") end
		if ok and nextMode == "none" then ok, err = deps.removeField("shells") end
		ctx.setStatus(ok and ("Shells: " .. LABEL[nextMode]) or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = mode ~= "none" })

	-- Each side: which animation event throws them (or the moment itself),
	-- how many, how long after.
	local function sideRows(key, side, animNames)
		local title = key == "fire" and "On a shot" or "On a reload"
		UI.Label(sec, title .. (side.marker and (": when the animation reaches \"" .. side.marker .. "\"")
			or (key == "fire" and ": the moment it fires" or ": as the reload starts")), { small = true, dim = true })
		-- The events its animation(s) have, to pick from.
		local found, reading, missing = {}, false, true
		for _, name in ipairs(animNames) do
			local id = animId(text, name)
			if id then
				missing = false
				local events = WeaponPreview.EventsOf(id, function() ctx.rebuild() end)
				if events == nil then
					reading = true
				else
					for _, e in ipairs(events) do table.insert(found, { name = e.name, time = e.time, anim = name }) end
				end
			end
		end
		local grid = UI.Grid(sec, 140, 22)
		UI.Button(grid, key == "fire" and "(the moment it fires)" or "(as it starts)", function()
			local ok, err = deps.setField("shells." .. key, sideLiteral({ count = side.count, delay = side.delay }))
			ctx.setStatus(ok and ("shells." .. key .. ": no event") or tostring(err), not ok)
			ctx.rebuild()
		end, { active = side.marker == nil })
		for _, e in ipairs(found) do
			UI.Button(grid, ("%s (%s %.2fs)"):format(e.name, e.anim, e.time), function()
				local ok, err = deps.setField("shells." .. key, sideLiteral({ marker = e.name, count = side.count, delay = side.delay }))
				ctx.setStatus(ok and ("shells." .. key .. " at the event " .. e.name) or tostring(err), not ok)
				ctx.rebuild()
			end, { active = side.marker == e.name })
		end
		if reading then
			UI.Label(sec, "Reading its animation's events...", { dim = true, small = true })
		elseif missing then
			UI.Label(sec, ("It has no %s animation yet (Animations & sounds, above): its shells come at the moment.")
				:format(table.concat(animNames, " / ")), { dim = true, small = true })
		elseif #found == 0 then
			UI.Label(sec, "Its animation has no events. In the Animation Editor: right-click the timeline, Add Animation Event "
				.. "(name it Eject, say), publish -- then pick it here.", { dim = true, small = true })
		end
		local r = UI.Row(sec)
		UI.Label(r, "or an event named", { width = UDim.new(0, 130), small = true })
		local typed = UI.TextBox(r, "Eject", UDim.new(0, 90))
		typed.Text = side.marker or ""
		typed.FocusLost:Connect(function(enter)
			if not enter then return end
			local name = trim(typed.Text)
			local ok, err = deps.setField("shells." .. key, sideLiteral({ marker = name ~= "" and name or nil,
				count = side.count, delay = side.delay }))
			ctx.setStatus(ok and ("shells." .. key .. (name ~= "" and (" at the event " .. name) or ": no event")) or tostring(err), not ok)
			ctx.rebuild()
		end)
		UI.Label(r, "count", { width = UDim.new(0, 36), small = true })
		local count = UI.TextBox(r, "1", UDim.new(0, 32))
		count.Text = tostring(side.count)
		count.FocusLost:Connect(function(enter)
			if not enter or not tonumber(count.Text) then return end
			local ok, err = deps.setField("shells." .. key, sideLiteral({ marker = side.marker, count = tonumber(count.Text), delay = side.delay }))
			ctx.setStatus(ok and ("shells." .. key .. ": " .. count.Text .. " each time") or tostring(err), not ok)
			ctx.rebuild()
		end)
		UI.Label(r, "delay", { width = UDim.new(0, 36), small = true })
		local delay = UI.TextBox(r, "0", UDim.new(0, 36))
		delay.Text = tostring(side.delay or 0)
		delay.FocusLost:Connect(function(enter)
			if not enter or not tonumber(delay.Text) then return end
			local ok, err = deps.setField("shells." .. key, sideLiteral({ marker = side.marker, count = side.count, delay = tonumber(delay.Text) }))
			ctx.setStatus(ok and ("shells." .. key .. ": " .. delay.Text .. "s after") or tostring(err), not ok)
			ctx.rebuild()
		end)
	end
	if fireSide then sideRows("fire", fireSide, { "Fire", "ScopeFire" }) end
	if reloadSide then sideRows("reload", reloadSide, { "Reload" }) end

	if mode ~= "none" then
		local shellModel = WeaponSource.Unquote(WeaponSource.Get(text, "shells.model"))
		local r7 = UI.Row(sec)
		UI.Label(r7, "A shell looks like", { width = UDim.new(0, 130), small = true })
		local cylinder = WeaponSource.Get(text, "shells.model") == "false"
		UI.Label(r7, cylinder and "a brass cylinder" or shellModel and ("model " .. shellModel)
			or "the game's case (sv_shell_model)", { width = UDim.new(0, 150) })
		UI.Button(r7, "Use selected model", function()
			local sel = Selection:Get()[1]
			if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
				ctx.setStatus("Select a Model or a part to be the shell first", true)
				return
			end
			local pack = packOf(module)
			if not pack then
				ctx.setStatus("This weapon is not in a pack: put the model at the ReplicatedStorage root and type its name into shells.model", true)
				return
			end
			local assets = pack:FindFirstChild("Assets")
			if not assets then
				assets = Instance.new("Folder")
				assets.Name = "Assets"
				assets.Parent = pack
			end
			local name = module.Name .. "Shell"
			local old = assets:FindFirstChild(name)
			if old then old:Destroy() end
			local copy = sel:Clone()
			copy.Name = name
			copy.Parent = assets
			local ok, err = deps.setField("shells.model", string.format("%q", name))
			ctx.setStatus(ok and ("Shell model: %s (in %s.Assets)"):format(name, pack.Name) or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 130 })
		if shellModel or cylinder then
			UI.Button(r7, "Default", function()
				local ok, err = deps.removeField("shells.model")
				ctx.setStatus(ok and "Shells: the game's case (sv_shell_model), or a brass cylinder without one" or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 60 })
		end
		if not cylinder then
			UI.Button(r7, "Brass", function()
				local ok, err = deps.setField("shells.model", "false")
				ctx.setStatus(ok and "Shells: a brass cylinder" or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 50 })
		end
		local r8 = UI.Row(sec)
		UI.Label(r8, "shells.color", { width = UDim.new(0, 130), small = true })
		for _, c in ipairs(SHELL_COLOURS) do
			UI.Swatch(r8, Color3.fromRGB(c[2], c[3], c[4]), function()
				local ok, err = deps.setField("shells.color", ("Color3.fromRGB(%d, %d, %d)"):format(c[2], c[3], c[4]))
				ctx.setStatus(ok and ("shells.color: " .. c[1]) or tostring(err), not ok)
				ctx.rebuild()
			end)
		end
		numberRow(sec, text, "shells.size", "0.22", "the brass cylinder's length, studs", deps, ctx)
		numberRow(sec, text, "shells.speed", "8", "studs/s they leave at", deps, ctx)
		numberRow(sec, text, "shells.life", "20", "seconds they lie there", deps, ctx)
		numberRow(sec, text, "shells.fade", "1.5", "seconds of that spent fading out", deps, ctx)
		UI.Label(sec, "Where from: an Attachment named ShellEject on the weapon's model -- they fly along its yellow arrow, "
			.. "a little up. Without one, out of the gun's right side.", { dim = true, small = true })
	end

	-- ---- the scope ----
	-- ---- the muzzle flash ----
	UI.Label(sec, "MUZZLE FLASH", { small = true, bold = true })
	local flashOff = WeaponSource.Get(text, "muzzleFlash") == "false"
	local rf = UI.Row(sec)
	UI.Label(rf, "Muzzle flash", { width = UDim.new(0, 130), small = true })
	UI.Button(rf, flashOff and "none" or "flashes", function()
		local ok, err
		if flashOff then ok, err = deps.removeField("muzzleFlash") else ok, err = deps.setField("muzzleFlash", "false") end
		ctx.setStatus(ok and (flashOff and "Muzzle flash on" or "No muzzle flash") or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = not flashOff })
	if not flashOff then
		UI.Label(sec, "Every gun flashes unless it says otherwise; a blade, or a weapon whose shot is a thrown or flying "
			.. "thing, only when it has settings here. It sits at the model's MuzzleAttachment (at its handle without one).",
			{ dim = true, small = true })
		local rc = UI.Row(sec)
		UI.Label(rc, "muzzleFlash.color", { width = UDim.new(0, 130), small = true })
		for _, c in ipairs(FLASH_COLOURS) do
			UI.Swatch(rc, Color3.fromRGB(c[2], c[3], c[4]), function()
				local ok, err = deps.setField("muzzleFlash.color", ("Color3.fromRGB(%d, %d, %d)"):format(c[2], c[3], c[4]))
				ctx.setStatus(ok and ("muzzleFlash.color: " .. c[1]) or tostring(err), not ok)
				ctx.rebuild()
			end)
		end
		numberRow(sec, text, "muzzleFlash.size", "1", "times a rifle's flash", deps, ctx)
		numberRow(sec, text, "muzzleFlash.time", "0.05", "seconds the flash and its light last", deps, ctx)
		numberRow(sec, text, "muzzleFlash.light", "10", "how far its light reaches, studs (0: no light)", deps, ctx)
		numberRow(sec, text, "muzzleFlash.brightness", "4", "the light's brightness", deps, ctx)
		numberRow(sec, text, "muzzleFlash.chance", "1", "of a shot flashing (0..1)", deps, ctx)
		boolRow(sec, text, "muzzleFlash.smoke", true, "a wisp of smoke after each shot", deps, ctx)
		imageRow(sec, text, "muzzleFlash.texture", "the flash's core image", false, deps, ctx)
		imageRow(sec, text, "muzzleFlash.star", "the spiky flare over it (false: none)", true, deps, ctx)
		UI.Label(sec, "Your own design: put ParticleEmitters (and lights) inside the gun model's MuzzleAttachment. "
			.. "Each emitter then emits its EmitCount attribute (1 when unset) per shot and each light comes on for "
			.. "`time`, in place of the built flash.", { dim = true, small = true })
	end

	UI.Label(sec, "SCOPE", { small = true, bold = true })
	local hasScope = WeaponSource.Get(text, "scope") ~= nil
	local r3 = UI.Row(sec)
	UI.Label(r3, "Alt fire", { width = UDim.new(0, 130), small = true })
	UI.Button(r3, hasScope and "zooms (scope)" or "does nothing here", function()
		local ok, err
		if hasScope then
			ok, err = deps.removeField("scope")
		else
			ok, err = deps.setField("scope", "{ zoom = { 40 }, overlay = false, sensitivity = 0.7, spread = 0.6 }")
		end
		ctx.setStatus(ok and (hasScope and "No scope" or "A scope: alt fire zooms in") or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = hasScope })
	if not hasScope then
		UI.Label(sec, "Give it a scope for a zoom on alt fire: a sniper's with a picture over the screen, or an iron sight or red dot.",
			{ dim = true, small = true })
		return
	end

	local r4 = UI.Row(sec)
	UI.Label(r4, "scope.zoom", { width = UDim.new(0, 130), small = true })
	local zoomText = WeaponSource.Get(text, "scope.zoom") or ""
	local levels = {}
	for n in string.gmatch(zoomText, "[%d%.]+") do table.insert(levels, n) end
	local zoom = UI.TextBox(r4, "40, 15", UDim.new(0, 90))
	zoom.Text = table.concat(levels, ", ")
	zoom.FocusLost:Connect(function(enter)
		if not enter then return end
		local out = {}
		for n in string.gmatch(zoom.Text, "[%d%.]+") do
			if tonumber(n) and tonumber(n) >= 1 and tonumber(n) <= 120 then table.insert(out, WeaponSource.Number(tonumber(n))) end
		end
		if #out == 0 then
			ctx.setStatus("scope.zoom: field of view for each press, 1..120 (\"40, 15\": two steps in)", true)
			return
		end
		local ok, err = deps.setField("scope.zoom", "{ " .. table.concat(out, ", ") .. " }")
		ctx.setStatus(ok and ("scope.zoom = { " .. table.concat(out, ", ") .. " }") or tostring(err), not ok)
		ctx.rebuild()
	end)
	UI.Label(r4, "field of view at each press; then out", { width = UDim.new(1, -230), dim = true, small = true })

	boolRow(sec, text, "scope.overlay", false, "a picture over the screen (a sniper's); off: an iron sight / red dot", deps, ctx)
	local overlay = WeaponSource.Get(text, "scope.overlay") == "true"
	if overlay then
		local r5 = UI.Row(sec)
		UI.Label(r5, "scope.image", { width = UDim.new(0, 130), small = true })
		local current = WeaponSource.Unquote(WeaponSource.Get(text, "scope.image"))
		local img = UI.TextBox(r5, "image id (empty: a plain lens)", UDim.new(0, 180))
		img.Text = current and (string.match(current, "(%d+)") or current) or ""
		img.FocusLost:Connect(function(enter)
			if not enter then return end
			local id = string.match(img.Text, "(%d%d%d+)")
			local ok, err
			if trim(img.Text) == "" then
				ok, err = deps.removeField("scope.image")
			elseif id then
				ok, err = deps.setField("scope.image", string.format("%q", "rbxassetid://" .. id))
			else
				ctx.setStatus("scope.image: an image's asset id (or its link)", true)
				return
			end
			ctx.setStatus(ok and "scope.image set" or tostring(err), not ok)
			ctx.rebuild()
		end)
		UI.Label(r5, "square, the middle clear", { width = UDim.new(1, -320), dim = true, small = true })
		boolRow(sec, text, "scope.hideViewmodel", true, "the gun out of sight while in", deps, ctx)
		boolRow(sec, text, "scope.sideBars", true, "black past the picture's square, either side; off: the world shows there", deps, ctx)
	end
	numberRow(sec, text, "scope.sensitivity", overlay and "0.45" or "0.7", "look speed while in, times this", deps, ctx)
	numberRow(sec, text, "scope.spread", overlay and "0.25" or "0.6", "inaccuracy while in, times this", deps, ctx)
	numberRow(sec, text, "scope.hipSpread", "1", "inaccuracy out of it, times this (a sniper: 4)", deps, ctx)
	numberRow(sec, text, "scope.time", "0.15", "seconds to zoom in", deps, ctx)
	boolRow(sec, text, "scope.unscopeOnFire", false, "a bolt action: out after each shot, back in when ready", deps, ctx)
	UI.Label(sec, "Animations ScopeIn, ScopeIdle (looped, held while in), ScopeFire and ScopeOut, and sounds ScopeIn and "
		.. "ScopeOut, come from Animations & sounds above. The crosshair hides while in.", { dim = true, small = true })
end

return BulletScopeTools
