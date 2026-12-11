-- ModuleScript: BulletScopeTools
-- The Weapons tab's "Bullet & scope" section, for the picked weapon:
--
--   BULLET   flies (sv_ballistics) or hitscan; its speed, drop, size and
--            how long it lasts; how it looks -- a small sphere, or a model
--            (the selected one, copied into the pack's Assets) -- its colour
--            and trail; how often a round is a tracer. With how far a round
--            drops at a few ranges, from its speed and drop.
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

local BulletScopeTools = {}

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
	local sec = UI.Section(body, "Bullet & scope", true)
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
		UI.Label(r1, model and ("model " .. model) or "a small sphere", { width = UDim.new(0, 150) })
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
		if model then
			UI.Button(r1, "Sphere", function()
				local ok, err = deps.removeField("bullet.model")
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

	-- ---- the scope ----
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
