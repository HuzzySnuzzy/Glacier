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

-- Events in the Animation Editor's own saves (ServerStorage.RBX_ANIMSAVES)
-- of this weapon's rig ("<weapon>Anim"), in a save named like `anim` (a
-- "glock reload" for Reload): what was last edited, published or not.
local function savedEvents(weaponName, anim)
	local out = {}
	local saves = game:GetService("ServerStorage"):FindFirstChild("RBX_ANIMSAVES")
	if not saves then return out end
	local w, a = string.lower(weaponName), string.lower(anim)
	for _, holder in ipairs(saves:GetChildren()) do
		if string.find(string.lower(holder.Name), w, 1, true) == 1 then
			for _, ks in ipairs(holder:GetChildren()) do
				if ks:IsA("KeyframeSequence") and string.find(string.lower(ks.Name), a, 1, true) then
					local seen = {}
					for _, kf in ipairs(ks:GetKeyframes()) do
						local ok, markers = pcall(function() return kf:GetMarkers() end)
						for _, m in ipairs(ok and markers or {}) do
							if not seen[m.Name] then
								seen[m.Name] = true
								table.insert(out, { name = m.Name, time = kf.Time, anim = anim, saved = ks.Name })
							end
						end
						if kf.Name ~= "Keyframe" and kf.Name ~= "" and not seen[kf.Name] then
							seen[kf.Name] = true
							table.insert(out, { name = kf.Name, time = kf.Time, anim = anim, saved = ks.Name })
						end
					end
				end
			end
		end
	end
	return out
end

-- Every event `animNames` have: in the published animation (as read this
-- session) and in the Animation Editor's saves. found = { name, time, anim,
-- saved? }, one per name; reading: still being read; missing: no id at all.
local function eventsFor(text, module, animNames, ctx)
	local found, byName, reading, missing = {}, {}, false, true
	local function add(e)
		if byName[e.name] then return end
		byName[e.name] = e
		table.insert(found, e)
	end
	for _, name in ipairs(animNames) do
		local id = animId(text, name)
		if id then
			missing = false
			local events = WeaponPreview.EventsOf(id, function() ctx.rebuild() end)
			if events == nil then
				reading = true
			else
				for _, e in ipairs(events) do add({ name = e.name, time = e.time, anim = name }) end
			end
		end
		for _, e in ipairs(savedEvents(module.Name, name)) do add(e) end
	end
	table.sort(found, function(a, b) return a.time < b.time end)
	return found, reading, missing, byName
end

-- A note when some events are only in the editor's saves.
local function savedNote(sec, found)
	for _, e in ipairs(found) do
		if e.saved then
			UI.Label(sec, "\"saved\": in the Animation Editor's save, not in the published animation as read -- publish it "
				.. "(then Re-read events) for the game to reach it.", { small = true, color = "WarningText" })
			return
		end
	end
end

-- Read the published animations again: one published over since.
local function rereadButton(parent, text, animNames, ctx)
	return UI.Button(parent, "Re-read events", function()
		for _, name in ipairs(animNames) do WeaponPreview.Forget(animId(text, name)) end
		ctx.setStatus("Reading the animation's events again...")
		ctx.rebuild()
	end, { kind = "plain" })
end

local GRAVITY = 72.7   -- sv_gravity's default, for the drop table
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

--=====================================================================
-- WHAT DOESN'T APPLY: greyed, with why
--=====================================================================
-- A setting another one makes pointless (a flying round's speed on a
-- hitscan gun, the scope's picture with no overlay) is shown greyed out,
-- under one line saying which setting above turns it off and what to change
-- to use it; clicking a greyed one says so again instead of changing it.

local function snapshot(sec)
	local set = {}
	for _, child in ipairs(sec:GetChildren()) do set[child] = true end
	return set
end

local function blocked(sec, reason)
	UI.Label(sec, "Greyed out below -- " .. reason, { small = true, color = "WarningText" })
end

-- Greys every row built into `sec` since `before`, and puts a shield over
-- each that answers a click with `reason`.
local function lockNew(sec, before, reason, ctx)
	for _, child in ipairs(sec:GetChildren()) do
		if not before[child] and child:IsA("GuiObject") then
			local all = child:GetDescendants()
			table.insert(all, child)
			for _, d in ipairs(all) do
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					d.TextTransparency = math.max(d.TextTransparency, 0.45)
					if d:IsA("TextBox") then d.TextEditable = false end
					if d:IsA("TextButton") then d.AutoButtonColor = false end
				elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then
					d.ImageTransparency = math.max(d.ImageTransparency, 0.5)
				end
				if d:IsA("GuiObject") and d.BackgroundTransparency < 1 then
					d.BackgroundTransparency = math.max(d.BackgroundTransparency, 0.5)
				end
			end
			-- A shield over each control (never the row itself: its list
			-- layout would put the shield first and push the rest out of
			-- sight), answering a click with why.
			for _, d in ipairs(all) do
				if d:IsA("TextButton") or d:IsA("TextBox") or d:IsA("ImageButton") then
					local shield = Instance.new("TextButton")
					shield.Name = "Locked"
					shield.Text = ""
					shield.BackgroundTransparency = 1
					shield.Position = UDim2.fromOffset(-6, -3)
					shield.Size = UDim2.new(1, 12, 1, 6)
					shield.ZIndex = 50
					shield.Parent = d
					shield.MouseButton1Click:Connect(function() ctx.setStatus("Greyed out -- " .. reason, true) end)
				end
			end
		end
	end
end

-- A small picture of an image id, in a row.
local function inlineThumb(row, image)
	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromOffset(20, 20)
	thumb.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	thumb.BorderSizePixel = 0
	thumb.ScaleType = Enum.ScaleType.Fit
	thumb.Image = image or ""
	thumb.Parent = row
	return thumb
end

-- The weapon's world model: inside its module, beside it, or at the
-- ReplicatedStorage root.
local function modelOf(module)
	local inside = module:FindFirstChildWhichIsA("Model")
	if inside then return inside end
	-- Beside it, of the same name: looked for among all its siblings, as the
	-- first child by that name is usually the module itself.
	if module.Parent then
		for _, c in ipairs(module.Parent:GetChildren()) do
			if c ~= module and c.Name == module.Name and c:IsA("Model") then return c end
		end
	end
	local root = game:GetService("ReplicatedStorage"):FindFirstChild(module.Name)
	if root and root:IsA("Model") then return root end
	return nil
end

-- THE MAG, found as Player/Shells finds it: a moving part's joint named
-- Mag... (the part it moves, or the mag Model that heads), else the biggest
-- Model or part named like a mag.
local MAG_WORDS = { "magazine", "mag", "clip", "drum" }
local NOT_MAG = { "release", "catch", "well", "button", "lever", "magnif", "magnet" }

local function isMagName(name)
	name = string.lower(name)
	for _, w in ipairs(NOT_MAG) do
		if string.find(name, w, 1, true) then return false end
	end
	for _, w in ipairs(MAG_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

local function volumeOf(inst)
	if inst:IsA("BasePart") then return inst.Size.X * inst.Size.Y * inst.Size.Z end
	local v = 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then v = v + d.Size.X * d.Size.Y * d.Size.Z end
	end
	return v
end

local function magIn(gun)
	for _, d in ipairs(gun:GetDescendants()) do
		if d:IsA("Motor6D") and isMagName(d.Name) and d.Part1 and d.Part1:IsDescendantOf(gun) then
			local holder = d.Part1.Parent
			if holder and holder:IsA("Model") and holder ~= gun and isMagName(holder.Name) then return holder end
			return d.Part1
		end
	end
	local best, bestV = nil, -1
	for _, d in ipairs(gun:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("BasePart")) and isMagName(d.Name) then
			local v = volumeOf(d) * (d:IsA("Model") and 1.01 or 1)
			if v > bestV then best, bestV = d, v end
		end
	end
	return best
end

-- What to offer as the mag: the gun's nested Models, and parts named like
-- a mag (at most 16).
local function magCandidates(gun)
	local out, seen = {}, {}
	for _, d in ipairs(gun:GetDescendants()) do
		if #out >= 16 then break end
		if (d:IsA("Model") or (d:IsA("BasePart") and isMagName(d.Name))) and not seen[d.Name] then
			seen[d.Name] = true
			table.insert(out, d)
		end
	end
	return out
end

--=====================================================================
-- THE SCOPE ON SCREEN (a preview over Studio's view)
--=====================================================================

local scopePreview = nil   -- the ScreenGui while shown

local function hideScope()
	if scopePreview then scopePreview:Destroy() end
	scopePreview = nil
end

-- As Player/Scope draws it: a square scale x the screen's height, the
-- picture or the plain lens in it, black past it when sideBars.
local function showScope(image, scale, sideBars)
	hideScope()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlacierScopePreview"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1000
	local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local size = math.floor(math.min(view.X, view.Y) * scale)
	local square = Instance.new("Frame")
	square.AnchorPoint = Vector2.new(0.5, 0.5)
	square.Position = UDim2.fromScale(0.5, 0.5)
	square.Size = UDim2.fromOffset(size, size)
	square.BackgroundTransparency = 1
	square.ClipsDescendants = true
	square.Parent = gui
	if image then
		local pic = Instance.new("ImageLabel")
		pic.Size = UDim2.fromScale(1, 1)
		pic.BackgroundTransparency = 1
		pic.ScaleType = Enum.ScaleType.Fit
		pic.Image = image
		pic.Parent = square
	else
		local lens = Instance.new("Frame")
		lens.AnchorPoint = Vector2.new(0.5, 0.5)
		lens.Position = UDim2.fromScale(0.5, 0.5)
		lens.Size = UDim2.fromScale(0.94, 0.94)
		lens.BackgroundTransparency = 1
		lens.Parent = square
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = lens
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.new(0, 0, 0)
		edge.Thickness = math.ceil(size * 0.25)
		edge.Parent = lens
		for _, horizontal in ipairs({ true, false }) do
			local line = Instance.new("Frame")
			line.BorderSizePixel = 0
			line.BackgroundColor3 = Color3.new(0, 0, 0)
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = UDim2.fromScale(0.5, 0.5)
			line.Size = horizontal and UDim2.new(1, 0, 0, 1) or UDim2.new(0, 1, 1, 0)
			line.Parent = lens
		end
	end
	if sideBars then
		local w = math.max(math.ceil((view.X - size) / 2), 0) + 1
		local h = math.max(math.ceil((view.Y - size) / 2), 0) + 1
		local bars = {
			{ Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(0, w, 1, 0), view.X > size },
			{ Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.new(0, w, 1, 0), view.X > size },
			{ Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, h), view.Y > size },
			{ Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, h), view.Y > size },
		}
		for _, b in ipairs(bars) do
			if b[4] then
				local bar = Instance.new("Frame")
				bar.BorderSizePixel = 0
				bar.BackgroundColor3 = Color3.new(0, 0, 0)
				bar.AnchorPoint, bar.Position, bar.Size = b[1], b[2], b[3]
				bar.Parent = gui
			end
		end
	end
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 0)
	close.Position = UDim2.new(0.5, 0, 0, 12)
	close.Size = UDim2.fromOffset(260, 26)
	close.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.GothamMedium
	close.TextSize = 13
	close.Text = "Scope preview -- click to close"
	close.Parent = gui
	close.MouseButton1Click:Connect(hideScope)
	gui.Parent = game:GetService("CoreGui")
	scopePreview = gui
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
	local shown = written and WeaponSource.Unquote(written)
	if shown then
		if string.match(shown, "^%d+$") then shown = "rbxassetid://" .. shown end
		inlineThumb(r, shown)
	end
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

-- A COLOUR ROW: the colour as written (or the default, greyed), and a
-- picker that opens under it; "Use this colour" writes it and closes it.
local pickers = {}   -- [module path .. field] = { open, color }

local function readColour(text, path)
	local v = WeaponSource.Get(text, path)
	if type(v) ~= "string" then return nil end
	local r, g, b = v:match("fromRGB%(%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*%)")
	if r then return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b)) end
	r, g, b = v:match("Color3%.new%(%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*%)")
	if r then return Color3.new(tonumber(r), tonumber(g), tonumber(b)) end
	local hex = v:match("fromHex%(%s*[\"']#?(%x%x%x%x%x%x)[\"']")
	if hex then
		return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
	end
	return nil
end

local function rgbOf(c)
	return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
end

local function colourRow(sec, text, module, path, default, deps, ctx)
	local written = readColour(text, path)
	local shown = written or default
	local key = module:GetFullName() .. "|" .. path
	local p = pickers[key]
	local function toggle()
		if p and p.open then
			p.open = false
		else
			pickers[key] = { open = true, color = shown }
		end
		ctx.rebuild()
	end
	local row = UI.Row(sec)
	UI.Label(row, path, { width = UDim.new(0, 130), small = true })
	UI.Swatch(row, shown, toggle)
	UI.Button(row, (p and p.open) and "Close" or "Pick colour...", toggle, { width = 100 })
	local r, g, b = rgbOf(shown)
	UI.Label(row, ("%d, %d, %d%s"):format(r, g, b, written and "" or " (default)"),
		{ small = true, dim = not written, width = UDim.new(0, 120) })
	if written then
		UI.Button(row, "Default", function()
			local ok, err = deps.removeField(path)
			if pickers[key] then pickers[key].open = false end
			ctx.setStatus(ok and (path .. ": back to the default") or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 70 })
	end
	if p and p.open then
		UI.ColorPicker(sec, p.color, function(c) p.color = c end, function(c)
			local cr, cg, cb = rgbOf(c)
			local ok, err = deps.setField(path, ("Color3.fromRGB(%d, %d, %d)"):format(cr, cg, cb))
			p.open = false
			ctx.setStatus(ok and ("%s: %d, %d, %d"):format(path, cr, cg, cb) or tostring(err), not ok)
			ctx.rebuild()
		end, "Use this colour")
	end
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


--=====================================================================
-- PROJECTILE: a launched round (a grenade launcher, a rocket, a bow)
--=====================================================================
-- `projectile = { ... }` on the module: it flies its own flight instead of
-- a bullet, and with `explode` goes off where it lands (Glacier1.Explosions).
-- The explosion's settings live in one table, projectile.explode, read and
-- written whole here.
local GRADES = { "small", "medium", "large" }
local GRADE_SIZE = { small = "10 studs, 55 damage", medium = "20 studs, 98 damage", large = "32 studs, 160 damage" }
local EXPLODE_NUMBERS = { "radius", "damage", "selfDamage", "falloff", "armorRatio" }

local function readExplode(literal)
	if type(literal) ~= "string" then return nil end
	if trim(literal) == "true" then return {} end
	if not string.match(literal, "^%s*{") then return nil end
	local e = {}
	e.grade = string.match(literal, "grade%s*=%s*[\"']([%a]+)[\"']")
	for _, k in ipairs(EXPLODE_NUMBERS) do
		e[k] = tonumber(string.match(literal, "%f[%w_]" .. k .. "%s*=%s*(%-?[%d%.]+)"))
	end
	e.onExpire = string.match(literal, "onExpire%s*=%s*false") == nil
	return e
end

local function explodeLiteral(e)
	local parts = {}
	if e.grade then table.insert(parts, ("grade = %q"):format(e.grade)) end
	for _, k in ipairs(EXPLODE_NUMBERS) do
		if e[k] then table.insert(parts, k .. " = " .. WeaponSource.Number(e[k])) end
	end
	if e.onExpire == false then table.insert(parts, "onExpire = false") end
	return #parts > 0 and ("{ " .. table.concat(parts, ", ") .. " }") or "{}"
end

local function projectileBlock(sec, text, deps, ctx, module)
	UI.Label(sec, "PROJECTILE", { small = true, bold = true })

	numberRow(sec, text, "projectile.speed", "120", "studs/s it flies at (under power, with a motor)", deps, ctx)
	numberRow(sec, text, "projectile.gravity", "0.5", "share of gravity it falls by: 0 flies straight (a rocket)", deps, ctx)
	numberRow(sec, text, "projectile.radius", "0.25", "how fat it is, for hitting", deps, ctx)
	numberRow(sec, text, "projectile.life", "3", "seconds before it is gone (or goes off)", deps, ctx)
	numberRow(sec, text, "projectile.pierce", "0", "bodies it goes through before it stops", deps, ctx)
	UI.Label(sec, "ROCKET MOTOR -- leaves the tube slowly, coasts, then lights and drives up to its speed (a flame and smoke trail from its tail). Leave launchSpeed empty for none.",
		{ dim = true, small = true })
	numberRow(sec, text, "projectile.launchSpeed", "(none)", "studs/s it leaves the tube at; below speed gives it a motor (an RPG-7: about 30)", deps, ctx)
	numberRow(sec, text, "projectile.ignite", "0.15", "seconds it coasts before the motor lights", deps, ctx)
	numberRow(sec, text, "projectile.thrust", "(to speed in 0.35 s)", "studs/s it gains each second once lit", deps, ctx)

	-- ---- its look ----
	UI.Label(sec, "WHAT FLIES", { small = true, bold = true })
	local raw = WeaponSource.Get(text, "projectile.model")
	local named = WeaponSource.Unquote(raw)
	local r0 = UI.Row(sec)
	UI.Label(r0, "Looks like", { width = UDim.new(0, 130), small = true })
	UI.Label(r0, named == "self" and "the weapon's own model" or named and ("model " .. named) or "a glowing ball",
		{ width = UDim.new(0, 170) })
	UI.Button(r0, "Use selected model", function()
		local sel = Selection:Get()[1]
		if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
			ctx.setStatus("Select a Model or a part to be what it fires first (a rocket, a bolt, a grenade)", true)
			return
		end
		local pack = module and packOf(module)
		if not pack then
			ctx.setStatus("This weapon is not in a pack: put the model at the ReplicatedStorage root and type its name into projectile.model", true)
			return
		end
		local assets = pack:FindFirstChild("Assets")
		if not assets then
			assets = Instance.new("Folder")
			assets.Name = "Assets"
			assets.Parent = pack
		end
		local name = module.Name .. "Projectile"
		local old = assets:FindFirstChild(name)
		if old and old ~= sel then old:Destroy() end
		local copy = sel:Clone()
		if not copy then
			ctx.setStatus("That can't be copied (Archivable is off)", true)
			return
		end
		copy.Name = name
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide = true, false
			elseif d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
		end
		if copy:IsA("BasePart") then copy.Anchored, copy.CanCollide = true, false end
		copy.Parent = assets
		local ok, err = deps.setField("projectile.model", string.format("%q", name))
		ctx.setStatus(ok and ("It fires: %s (copied to %s.Assets). Turn it nose first in the Bullets tab if it flies sideways."):format(name, pack.Name)
			or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 130 })
	if named ~= "self" then
		UI.Button(r0, "Weapon's own", function()
			local ok, err = deps.setField("projectile.model", '"self"')
			ctx.setStatus(ok and "It fires its own model (a thrown knife, a grenade)" or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 100 })
	end
	if raw ~= nil then
		UI.Button(r0, "Glowing ball", function()
			local ok, err = deps.removeField("projectile.model")
			ctx.setStatus(ok and "It fires a glowing ball" or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 100, kind = "danger" })
	end
	if named and named ~= "self" then
		local pack = module and packOf(module)
		local assets = pack and pack:FindFirstChild("Assets")
		local found = (assets and assets:FindFirstChild(named)) or game:GetService("ReplicatedStorage"):FindFirstChild(named)
		if not found then
			UI.Label(sec, ("No %s in the pack's Assets (or ReplicatedStorage): it will fly a glowing ball until there is. Select the model and press Use selected model."):format(named),
				{ small = true, color = "ErrorText" })
		end
	end
	if raw == nil then
		numberRow(sec, text, "projectile.size", "(radius x 2)", "how big the ball looks", deps, ctx)
		if module then
			colourRow(sec, text, module, "projectile.color", Color3.fromRGB(255, 235, 170), deps, ctx)
		end
	end

	-- ---- explosion on impact ----
	UI.Label(sec, "EXPLOSION ON IMPACT", { small = true, bold = true })
	local e = readExplode(WeaponSource.Get(text, "projectile.explode"))
	local function write(new)
		local ok, err = deps.setField("projectile.explode", explodeLiteral(new))
		ctx.setStatus(ok and ("projectile.explode = " .. explodeLiteral(new)) or tostring(err), not ok)
		ctx.rebuild()
	end
	local r1 = UI.Row(sec)
	UI.Label(r1, "Explodes", { width = UDim.new(0, 130), small = true })
	UI.Button(r1, e and "where it lands" or "no", function()
		if e then
			local ok, err = deps.removeField("projectile.explode")
			ctx.setStatus(ok and "It no longer explodes" or tostring(err), not ok)
			ctx.rebuild()
		else
			write({ grade = "medium" })
		end
	end, { width = 180, active = e ~= nil })
	UI.Label(r1, e and "a blast where it hits -- the fireball, the bang, the mark, the damage" or "it only hurts what it hits",
		{ width = UDim.new(1, -320), dim = true, small = true })
	if not e then return end

	local r2 = UI.Row(sec)
	UI.Label(r2, "Size", { width = UDim.new(0, 130), small = true })
	for _, g in ipairs(GRADES) do
		UI.Button(r2, g, function()
			e.grade = g
			write(e)
		end, { width = 70, active = (e.grade or "medium") == g })
	end
	UI.Label(sec, ("%s: the look and sound, and %s unless set below."):format(e.grade or "medium", GRADE_SIZE[e.grade or "medium"]),
		{ dim = true, small = true })

	local notes = {
		radius = "studs it reaches (unset: the size's)",
		damage = "hit points at its centre (unset: the size's)",
		selfDamage = "share of it you take from your own (0.85)",
		falloff = "how fast damage falls with distance (1.4; higher: sharper)",
		armorRatio = "share that gets past body armour (unset: small 0.6, medium 0.75, large 1 = all)",
	}
	for _, k in ipairs(EXPLODE_NUMBERS) do
		local r = UI.Row(sec)
		UI.Label(r, "explode." .. k, { width = UDim.new(0, 130), small = true })
		local box = UI.TextBox(r, k == "selfDamage" and "0.85" or (k == "falloff" and "1.4" or "(the size's)"), UDim.new(0, 90))
		box.Text = e[k] and WeaponSource.Number(e[k]) or ""
		box.FocusLost:Connect(function(enter)
			if not enter then return end
			local t = trim(box.Text)
			if t == "" then
				if e[k] == nil then return end
				e[k] = nil
				write(e)
				return
			end
			local v = tonumber(t)
			if not v then
				ctx.setStatus("explode." .. k .. " takes a number", true)
				box.Text = e[k] and WeaponSource.Number(e[k]) or ""
				return
			end
			if e[k] == v then return end
			e[k] = v
			write(e)
		end)
		UI.Label(r, notes[k], { width = UDim.new(1, -230), dim = true, small = true })
	end
	local r3 = UI.Row(sec)
	UI.Label(r3, "In the air", { width = UDim.new(0, 130), small = true })
	UI.Button(r3, e.onExpire and "goes off" or "fizzles", function()
		e.onExpire = not e.onExpire
		write(e)
	end, { width = 90, active = e.onExpire })
	UI.Label(r3, "when its life runs out before it hits anything", { width = UDim.new(1, -230), dim = true, small = true })
end

function BulletScopeTools.Section(body, ctx, deps, module)
	local sec = UI.Section(body, "Bullet, shells, flash & scope", true)
	local text = CodeIndex.SourceOf(module) or ""
	if not WeaponSource.Parse(text) then
		UI.Label(sec, "Cannot read this module.", { color = "ErrorText" })
		return
	end

	local melee = WeaponSource.Get(text, "slot") == '"melee"' or (tonumber(WeaponSource.Get(text, "range")) or 500) < 20
	local thrown = WeaponSource.Get(text, "projectile") ~= nil

	-- ---- what it shoots: bullets that fly, hitscan, or a projectile ----
	UI.Label(sec, "WHAT IT SHOOTS", { small = true, bold = true })
	local hitscan = WeaponSource.Get(text, "ballistic") == "false"
	local blockReason = melee and "it's a blade (slot \"melee\", or a range under 20), so nothing flies out of it or is thrown."
		or nil
	if blockReason then blocked(sec, blockReason) end
	local bulletBefore = snapshot(sec)
	local shoots = thrown and "projectile" or (hitscan and "hitscan" or "fly")
	local SHOOTS = {
		{ key = "fly", label = "Bullets", note = "Bullets that fly and drop, taking time to arrive; through and off things (penetration, ricochet). sv_ballistics 0 makes every gun hitscan." },
		{ key = "hitscan", label = "Hitscan", note = "Bullets that arrive at once, drawn down their whole path (a trail, or a beam)." },
		{ key = "projectile", label = "Projectile", note = "A launched round -- a grenade launcher, a rocket, a bow: slower, dropping, and it can explode where it lands." },
	}
	local r0 = UI.Row(sec)
	UI.Label(r0, "It shoots", { width = UDim.new(0, 130), small = true })
	local noteFor = ""
	for _, choice in ipairs(SHOOTS) do
		if choice.key == shoots then noteFor = choice.note end
		UI.Button(r0, choice.label, function()
			if choice.key == shoots then return end
			local ok, err = true, nil
			if choice.key == "projectile" then
				ok, err = deps.setField("projectile", "{ speed = 120, gravity = 0.5 }")
				if ok and hitscan then deps.removeField("ballistic") end
			else
				if thrown then ok, err = deps.removeField("projectile") end
				if ok then
					if choice.key == "hitscan" then ok, err = deps.setField("ballistic", "false")
					elseif hitscan then ok, err = deps.removeField("ballistic") end
				end
			end
			ctx.setStatus(ok and ("It shoots: " .. choice.label) or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 90, active = choice.key == shoots })
	end
	UI.Label(sec, noteFor, { dim = true, small = true })

	if thrown and not melee then
		-- A projectile: only its own settings, nothing a bullet has.
		projectileBlock(sec, text, deps, ctx, module)
	else
	UI.Label(sec, "BULLET", { small = true, bold = true })

	local flyReason = (not blockReason and hitscan)
		and "it shoots Hitscan (they arrive at once), so nothing flies: speed, drop, drag, life and look don't apply. Pick Bullets above to use them." or nil
	if flyReason then blocked(sec, flyReason) end
	local flyBefore = snapshot(sec)
	do
		numberRow(sec, text, "bullet.speed", "2200", "studs/s it leaves at (sv_bullet_speed)", deps, ctx)
		numberRow(sec, text, "bullet.drop", "1", "of gravity: 0 flies straight (sv_bullet_drop)", deps, ctx)
		numberRow(sec, text, "bullet.drag", "0.2", "air drag: share of its speed lost a second (sv_bullet_drag); pistol ~0.45, rifle 0.2, sniper 0.1", deps, ctx)
		numberRow(sec, text, "bullet.life", "3", "seconds before it is gone", deps, ctx)
		local namedRound = WeaponSource.Unquote(WeaponSource.Get(text, "bullet.model"))
		if namedRound and not flyReason then
			blocked(sec, ("it flies its own model (%s), so the plain sphere's size and colour don't apply. Press Sphere below to use them."):format(namedRound))
		end
		local sphereBefore = snapshot(sec)
		numberRow(sec, text, "bullet.size", "0.12", "the sphere's size, studs", deps, ctx)
		if namedRound and not flyReason then
			lockNew(sec, sphereBefore, ("it flies its own model (%s), so the sphere's size doesn't apply. Press Sphere to use it."):format(namedRound), ctx)
		end

		-- How far it falls.
		local speed = tonumber(WeaponSource.Get(text, "bullet.speed")) or 2200
		local drop = tonumber(WeaponSource.Get(text, "bullet.drop")) or 1
		local drag = math.clamp(tonumber(WeaponSource.Get(text, "bullet.drag")) or 0.2, 0, 0.95)
		local k = drag > 0 and -math.log(1 - drag) or 0
		local bits = {}
		for _, range in ipairs({ 100, 300, 600 }) do
			-- With drag it slows on the way (x = v (1 - e^-kt) / k), and it
			-- falls as a thing falls through air.
			local t
			if k > 1e-6 then
				local frac = k * range / math.max(speed, 1)
				t = frac < 1 and -math.log(1 - frac) / k or nil
			else
				t = range / math.max(speed, 1)
			end
			if not t then
				table.insert(bits, ("%d studs: never gets there"):format(range))
			else
				local g = GRAVITY * drop
				local fall = k > 1e-6 and (g / k * t - g / (k * k) * (1 - math.exp(-k * t))) or 0.5 * g * t * t
				local left = k > 1e-6 and math.exp(-k * t) or 1
				table.insert(bits, ("%d studs: %.2fs, drops %.1f, %d%% speed"):format(range, t, fall, math.floor(left * 100 + 0.5)))
			end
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
		local colorBefore = snapshot(sec)
		colourRow(sec, text, module, "bullet.color", Color3.fromRGB(255, 225, 170), deps, ctx)
		if namedRound and not flyReason then
			lockNew(sec, colorBefore, ("it flies its own model (%s), which keeps its own colours. Press Sphere to colour a sphere."):format(namedRound), ctx)
		end
		boolRow(sec, text, "bullet.trail", true, "a faint streak behind it (tracer rounds always glow)", deps, ctx)
	end
	if flyReason then lockNew(sec, flyBefore, flyReason, ctx) end
	numberRow(sec, text, "tracer.chance", "1", "how often a round is a tracer (0..1): it glows and streaks", deps, ctx)
	numberRow(sec, text, "tracer.width", "0.05", "a tracer's streak, studs", deps, ctx)
	-- A hitscan shot is drawn down its whole path at once: a faint trail
	-- that fades, or the weapon's beam.
	if hitscan and not blockReason then
		UI.Label(sec, "HITSCAN BEAM", { small = true, bold = true })
		UI.Label(sec, "A hitscan shot is drawn down its whole path at once. Set nothing here: a faint trail that fades (bullet.trail, cl_bullet_trails). Set any of these: a beam, in place of the tracer.",
			{ dim = true, small = true })
		colourRow(sec, text, module, "beam.color", Color3.fromRGB(255, 225, 170), deps, ctx)
		numberRow(sec, text, "beam.width", "0.12", "how thick, studs", deps, ctx)
		numberRow(sec, text, "beam.life", "0.6", "seconds it takes to fade", deps, ctx)
		numberRow(sec, text, "beam.transparency", "0.1", "how see-through it starts (0..0.95)", deps, ctx)
		boolRow(sec, text, "beam.glow", true, "neon: it glows", deps, ctx)
		boolRow(sec, text, "beam.shrink", true, "it thins as it fades", deps, ctx)
		if WeaponSource.Get(text, "beam") then
			local rb = UI.Row(sec)
			UI.Button(rb, "No beam", function()
				local ok, err = deps.removeField("beam")
				ctx.setStatus(ok and "beam: removed -- a faint trail again" or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 90, kind = "danger" })
		end
	end
	end   -- bullets, not a projectile
	if blockReason then lockNew(sec, bulletBefore, blockReason, ctx) end

	-- ---- spent shells ----
	UI.Label(sec, "SHELLS", { small = true, bold = true })
	if blockReason then blocked(sec, blockReason) end
	local shellsBefore = snapshot(sec)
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
		local found, reading, missing, byName = eventsFor(text, module, animNames, ctx)
		local grid = UI.Grid(sec, 140, 22)
		UI.Button(grid, key == "fire" and "(the moment it fires)" or "(as it starts)", function()
			local ok, err = deps.setField("shells." .. key, sideLiteral({ count = side.count, delay = side.delay }))
			ctx.setStatus(ok and ("shells." .. key .. ": no event") or tostring(err), not ok)
			ctx.rebuild()
		end, { active = side.marker == nil })
		if side.marker and not byName[side.marker] and not reading then
			UI.Button(grid, side.marker .. " (not found)", function()
				ctx.setStatus(("No event %q in its animation as read -- Re-read events after publishing, or check the name"):format(side.marker), true)
			end, { active = true })
		end
		for _, e in ipairs(found) do
			UI.Button(grid, ("%s (%s %.2fs%s)"):format(e.name, e.anim, e.time, e.saved and ", saved" or ""), function()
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
		if not missing then rereadButton(grid, text, animNames, ctx) end
		savedNote(sec, found)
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
	if fireSide then sideRows("fire", fireSide, { "Fire", "FireAim", "ScopeFire" }) end
	if reloadSide then sideRows("reload", reloadSide, { "Reload" }) end

	local noShells = (not blockReason and mode == "none")
		and "\"Throws shells\" is set to never. Pick when it throws them (on each shot, on each reload) to use these." or nil
	if noShells then blocked(sec, noShells) end
	local lookBefore = snapshot(sec)
	do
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
		if shellModel and not noShells then
			blocked(sec, ("it throws its own case model (%s), which keeps its own size and colours."):format(shellModel))
		end
		local brassBefore = snapshot(sec)
		colourRow(sec, text, module, "shells.color", Color3.fromRGB(205, 165, 75), deps, ctx)
		numberRow(sec, text, "shells.size", "0.22", "the brass cylinder's length, studs", deps, ctx)
		if shellModel and not noShells then
			lockNew(sec, brassBefore, ("it throws its own case model (%s), which keeps its own size and colours."):format(shellModel), ctx)
		end
		numberRow(sec, text, "shells.speed", "8", "studs/s they leave at", deps, ctx)
		numberRow(sec, text, "shells.spin", "6", "turns a second, end over end (0: none)", deps, ctx)
		numberRow(sec, text, "shells.life", "20", "seconds they lie there", deps, ctx)
		numberRow(sec, text, "shells.fade", "1.5", "seconds of that spent fading out", deps, ctx)
		-- The tink as one lands: a sound key (shell_drop: seven at random) or
		-- an id; blank, the game's (sv_shell_sound); None, silent.
		local soundSrc = WeaponSource.Get(text, "shells.sound")
		local silent = soundSrc == "false"
		local r8 = UI.Row(sec)
		UI.Label(r8, "Landing sound", { width = UDim.new(0, 130), small = true })
		local snd = UI.TextBox(r8, "the game's (shell_drop)", UDim.new(0, 150))
		snd.Text = silent and "" or (WeaponSource.Unquote(soundSrc) or "")
		snd.FocusLost:Connect(function(enter)
			if not enter then return end
			local v = trim(snd.Text)
			if v:match("^%d+$") then v = "rbxassetid://" .. v end
			local ok, err
			if v == "" then ok, err = deps.removeField("shells.sound")
			else ok, err = deps.setField("shells.sound", string.format("%q", v)) end
			ctx.setStatus(ok and ("Shells land with " .. (v == "" and "the game's sound (sv_shell_sound)" or v)) or tostring(err), not ok)
			ctx.rebuild()
		end)
		UI.Button(r8, silent and "Silent" or "None", function()
			local ok, err
			if silent then ok, err = deps.removeField("shells.sound")
			else ok, err = deps.setField("shells.sound", "false") end
			ctx.setStatus(ok and (silent and "Shells land with the game's sound" or "Shells land silently") or tostring(err), not ok)
			ctx.rebuild()
		end, { width = 60, active = silent })
		UI.Label(sec, "Where from: an Attachment named ShellEject on the weapon's model -- they fly along its yellow arrow, "
			.. "a little up. Without one, out of the gun's right side.", { dim = true, small = true })
	end
	if noShells then lockNew(sec, lookBefore, noShells, ctx) end
	if blockReason then lockNew(sec, shellsBefore, blockReason, ctx) end

	-- ---- the magazine drop ----
	UI.Label(sec, "MAGAZINE DROP", { small = true, bold = true })
	if blockReason then blocked(sec, blockReason) end
	local magBefore = snapshot(sec)
	local magWritten = WeaponSource.Get(text, "magDrop")
	local dropsMag = magWritten ~= nil and magWritten ~= "false" and magWritten ~= "nil"
	local rm = UI.Row(sec)
	UI.Label(rm, "Drops its mag", { width = UDim.new(0, 130), small = true })
	UI.Button(rm, dropsMag and "on reload" or "never", function()
		local ok, err
		if dropsMag then
			ok, err = deps.removeField("magDrop")
		else
			ok, err = deps.setField("magDrop", "{ speed = 1.5 }")
		end
		ctx.setStatus(ok and (dropsMag and "Mag drop: off" or "Mag drop: on reload -- a copy of its mag falls as the reload finishes")
			or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = dropsMag })
	local noMag = (not blockReason and not dropsMag) and "\"Drops its mag\" is set to never. Set it to drop one to use these." or nil
	if noMag then blocked(sec, noMag) end
	local magRowsBefore = snapshot(sec)
	do
		local marker = WeaponSource.Unquote(WeaponSource.Get(text, "magDrop.marker"))
		local named = WeaponSource.Unquote(WeaponSource.Get(text, "magDrop.part"))
		UI.Label(sec, marker and ("When: as the Reload animation reaches \"" .. marker .. "\"") or "When: as the reload finishes",
			{ small = true, dim = true })
		-- The Reload animation's events, to pick from.
		local events, reading, missing, byName = eventsFor(text, module, { "Reload" }, ctx)
		local grid = UI.Grid(sec, 140, 22)
		UI.Button(grid, "(as it finishes)", function()
			local ok, err = deps.removeField("magDrop.marker")
			ctx.setStatus(ok and "magDrop: as the reload finishes" or tostring(err), not ok)
			ctx.rebuild()
		end, { active = marker == nil })
		if marker and not byName[marker] and not reading then
			UI.Button(grid, marker .. " (not found)", function()
				ctx.setStatus(("No event %q in its Reload animation as read -- Re-read events after publishing, or check the name"):format(marker), true)
			end, { active = true })
		end
		for _, e in ipairs(events) do
			UI.Button(grid, ("%s (%.2fs%s)"):format(e.name, e.time, e.saved and ", saved" or ""), function()
				local ok, err = deps.setField("magDrop.marker", string.format("%q", e.name))
				ctx.setStatus(ok and ("magDrop at the event " .. e.name) or tostring(err), not ok)
				ctx.rebuild()
			end, { active = marker == e.name })
		end
		if not missing then rereadButton(grid, text, { "Reload" }, ctx) end
		savedNote(sec, events)
		if missing and #events == 0 then
			UI.Label(sec, "It has no Reload animation yet (Animations & sounds, above): its mag drops as the reload finishes.",
				{ dim = true, small = true })
		elseif reading then
			UI.Label(sec, "Reading its Reload animation's events...", { dim = true, small = true })
		elseif #events == 0 then
			UI.Label(sec, "Its Reload animation has no events. In the Animation Editor: right-click the timeline, Add Animation "
				.. "Event (MagOut, say), publish -- then pick it here.", { dim = true, small = true })
		end
		local rt = UI.Row(sec)
		UI.Label(rt, "or an event named", { width = UDim.new(0, 130), small = true })
		local typed = UI.TextBox(rt, "MagOut", UDim.new(0, 110))
		typed.Text = marker or ""
		typed.FocusLost:Connect(function(enter)
			if not enter then return end
			local name = trim(typed.Text)
			local ok, err
			if name == "" then
				ok, err = deps.removeField("magDrop.marker")
			else
				ok, err = deps.setField("magDrop.marker", string.format("%q", name))
			end
			ctx.setStatus(ok and ("magDrop" .. (name ~= "" and (" at the event " .. name) or ": as the reload finishes"))
				or tostring(err), not ok)
			ctx.rebuild()
		end)

		-- Which part is the mag: named, or found as the game finds it.
		local gun = modelOf(module)
		local found, how = nil, nil
		if gun and named then
			found = gun:FindFirstChild(named, true)
			how = found and "named" or "named, but the model has nothing called that"
		elseif gun then
			found = magIn(gun)
			how = found and "found by itself" or "none found by itself -- pick it"
		end
		UI.Label(sec, ("The mag: %s (%s)"):format(found and found.Name or (named or "?"), how or "the weapon has no model"),
			{ small = true, color = found and "BrightText" or "WarningText" })
		if gun then
			local candidates = magCandidates(gun)
			if #candidates > 0 then
				local pick = UI.Grid(sec, 140, 22)
				for _, c in ipairs(candidates) do
					UI.Button(pick, c.Name .. (c:IsA("Model") and " (model)" or ""), function()
						local ok, err = deps.setField("magDrop.part", string.format("%q", c.Name))
						ctx.setStatus(ok and ("magDrop.part: " .. c.Name) or tostring(err), not ok)
						ctx.rebuild()
					end, { active = found == c })
				end
			end
			local rp = UI.Row(sec)
			UI.Button(rp, "Use selected part", function()
				local sel = Selection:Get()[1]
				if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
					ctx.setStatus("Select the mag (a part, or the Model it is) in the weapon's model first", true)
					return
				end
				local mine = gun:FindFirstChild(sel.Name, true)
				if not mine then
					ctx.setStatus(("%s has nothing called %s"):format(gun.Name, sel.Name), true)
					return
				end
				local ok, err = deps.setField("magDrop.part", string.format("%q", sel.Name))
				ctx.setStatus(ok and ("magDrop.part: " .. sel.Name) or tostring(err), not ok)
				ctx.rebuild()
			end, { width = 130 })
			if named then
				UI.Button(rp, "Find it by itself", function()
					local ok, err = deps.removeField("magDrop.part")
					ctx.setStatus(ok and "magDrop.part: found by itself" or tostring(err), not ok)
					ctx.rebuild()
				end, { width = 120 })
			end
		end
		numberRow(sec, text, "magDrop.speed", "1.5", "studs/s it is pushed down as it leaves", deps, ctx)
		numberRow(sec, text, "magDrop.tumble", "5", "radians/s it turns end over end as it falls (0: none)", deps, ctx)
		numberRow(sec, text, "magDrop.life", "20", "seconds it lies there", deps, ctx)
		numberRow(sec, text, "magDrop.fade", "1.5", "seconds of that spent fading out", deps, ctx)
		UI.Label(sec, "A copy of the mag falls from wherever it is in the gun at that moment, then settles with the shells. "
			.. "The mag in the gun stays as the animation has it.", { dim = true, small = true })
	end
	if noMag then lockNew(sec, magRowsBefore, noMag, ctx) end
	if blockReason then lockNew(sec, magBefore, blockReason, ctx) end

	-- ---- the scope ----
	-- ---- the muzzle flash ----
	UI.Label(sec, "MUZZLE FLASH", { small = true, bold = true })
	local flashOff = WeaponSource.Get(text, "muzzleFlash") == "false"
	local flashTable = WeaponSource.Get(text, "muzzleFlash") ~= nil and not flashOff
	if (melee or thrown) and not flashTable and not flashOff then
		UI.Label(sec, (melee and "A blade" or "A thrown weapon") .. " doesn't flash unless it has settings here: setting "
			.. "any of them gives it one.", { small = true, color = "ErrorText" })
	end
	local rf = UI.Row(sec)
	UI.Label(rf, "Muzzle flash", { width = UDim.new(0, 130), small = true })
	UI.Button(rf, flashOff and "none" or "flashes", function()
		local ok, err
		if flashOff then ok, err = deps.removeField("muzzleFlash") else ok, err = deps.setField("muzzleFlash", "false") end
		ctx.setStatus(ok and (flashOff and "Muzzle flash on" or "No muzzle flash") or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = not flashOff })
	if flashOff then blocked(sec, "\"Muzzle flash\" is set to none. Turn it on to use these.") end
	local flashBefore = snapshot(sec)
	local gunModel = modelOf(module)
	local muzzleAtt = gunModel and gunModel:FindFirstChild("MuzzleAttachment", true)
	local ownFlash = false
	if muzzleAtt then
		for _, d in ipairs(muzzleAtt:GetChildren()) do
			if d:IsA("ParticleEmitter") and not d:GetAttribute("GlacierFlash") then ownFlash = true end
		end
	end
	do
		UI.Label(sec, "Every gun flashes unless it says otherwise; a blade, or a weapon whose shot is a thrown or flying "
			.. "thing, only when it has settings here. It sits at the model's MuzzleAttachment (at its handle without one).",
			{ dim = true, small = true })
		if ownFlash and not flashOff then
			blocked(sec, ("its MuzzleAttachment (%s) holds ParticleEmitters of its own -- they are the flash, so the built "
				.. "flash's colour, size, smoke and images don't apply (time, light and chance still do)."):format(gunModel.Name))
		end
		local builtBefore = snapshot(sec)
		colourRow(sec, text, module, "muzzleFlash.color", Color3.fromRGB(255, 196, 120), deps, ctx)
		numberRow(sec, text, "muzzleFlash.size", "1", "times its style's flash", deps, ctx)
		-- WHICH KIND OF FLASH: by its class unless one is picked.
		local written = WeaponSource.Get(text, "muzzleFlash.style")
		local style = written and string.lower(WeaponSource.Unquote(written) or written)
		for i, names in ipairs({ { false, "pistol", "smg", "rifle", "lmg" }, { "shotgun", "sniper", "heavy", "energy" } }) do
			local r = UI.Row(sec)
			UI.Label(r, i == 1 and "muzzleFlash.style" or "", { width = UDim.new(0, 130), small = true })
			for _, name in ipairs(names) do
				UI.Button(r, name or "by class", function()
					local ok, err
					if name then
						ok, err = deps.setField("muzzleFlash.style", string.format("%q", name))
					else
						ok, err = deps.removeField("muzzleFlash.style")
					end
					ctx.setStatus(ok and ("Flashes like " .. (name and ("a " .. name) or "its class")) or tostring(err), not ok)
					ctx.rebuild()
				end, { width = 66, active = (name or nil) == style })
			end
		end
		numberRow(sec, text, "muzzleFlash.jet", "1", "times its style's flame out of the barrel (0: none)", deps, ctx)
		numberRow(sec, text, "muzzleFlash.side", "1", "times the flame out of its sides (a rifle's, an LMG's, a sniper's)", deps, ctx)
		numberRow(sec, text, "muzzleFlash.sparks", "1", "times its style's sparks", deps, ctx)
		numberRow(sec, text, "muzzleFlash.gas", "1", "times its style's smoke", deps, ctx)
		numberRow(sec, text, "muzzleFlash.dust", "1", "times the dust its blast raises off the ground (0: none)", deps, ctx)
		if ownFlash and not flashOff then lockNew(sec, builtBefore, "the model's own emitters in its MuzzleAttachment are the flash.", ctx) end
		numberRow(sec, text, "muzzleFlash.time", "0.05", "seconds the flash and its light last", deps, ctx)
		numberRow(sec, text, "muzzleFlash.light", "10", "how far its light reaches, studs (0: no light)", deps, ctx)
		numberRow(sec, text, "muzzleFlash.brightness", "4", "the light's brightness", deps, ctx)
		numberRow(sec, text, "muzzleFlash.chance", "1", "of a shot flashing (0..1)", deps, ctx)
		local imagesBefore = snapshot(sec)
		boolRow(sec, text, "muzzleFlash.smoke", true, "a wisp of smoke after each shot", deps, ctx)
		imageRow(sec, text, "muzzleFlash.texture", "the flash's core image", false, deps, ctx)
		imageRow(sec, text, "muzzleFlash.star", "the spiky flare over it (false: none)", true, deps, ctx)
		if ownFlash and not flashOff then lockNew(sec, imagesBefore, "the model's own emitters in its MuzzleAttachment are the flash.", ctx) end
		UI.Label(sec, "Your own design: put ParticleEmitters (and lights) inside the gun model's MuzzleAttachment. "
			.. "Each emitter then emits its EmitCount attribute (1 when unset) per shot and each light comes on for "
			.. "`time`, in place of the built flash.", { dim = true, small = true })
	end
	if flashOff then lockNew(sec, flashBefore, "\"Muzzle flash\" is set to none. Turn it on to use these.", ctx) end

	UI.Label(sec, "ALT FIRE: SIGHTS OR SCOPE", { small = true, bold = true })
	local hasScope = WeaponSource.Get(text, "scope") ~= nil
	if melee then blocked(sec, "it's a blade, so alt fire can't zoom.") end
	local scopeBefore = snapshot(sec)
	local r3 = UI.Row(sec)
	UI.Label(r3, "Alt fire", { width = UDim.new(0, 130), small = true })
	-- Each press the next: the engine's way (sv_ads), down the sights (ads), a scope,
	-- never (ads = false). A scope wins over ads (WeaponScope.Of).
	local ads = WeaponSource.Get(text, "ads")
	local aims = not hasScope and ads ~= nil and ads ~= "false" and ads ~= "nil"
	local never = not hasScope and ads == "false"
	UI.Button(r3, hasScope and "zooms (scope)" or aims and "aims down sights" or never and "never aims" or "aims (default)", function()
		local ok, err, said
		if hasScope then
			ok, err = deps.removeField("scope")
			if ok then ok, err = deps.setField("ads", "false") end
			said = "Never aims, in any mode"
		elseif aims then
			ok, err = deps.setField("scope", "{ zoom = { 40 }, overlay = false, sensitivity = 0.7, spread = 0.6 }")
			if ok then ok, err = deps.removeField("ads") end
			said = "A scope: alt fire zooms in"
		elseif never then
			ok, err = deps.removeField("ads")
			said = "The engine's way: aims down its sights, unless a mode turns sv_ads off"
		else
			ok, err = deps.setField("ads", "{ zoom = 60, time = 0.2, sensitivity = 0.8 }")
			said = "Alt fire aims down its sights in every mode, with its own numbers"
		end
		ctx.setStatus(ok and said or tostring(err), not ok)
		ctx.rebuild()
	end, { width = 180, active = hasScope or aims })
	if not hasScope then
		UI.Label(sec, "Press to change: aims by default (sv_ads), aims down sights with its own numbers, a scope (a sniper's picture, or a plain zoom), never.",
			{ dim = true, small = true })
		if aims then
			numberRow(sec, text, "ads.zoom", "0.85 of yours", "field of view aimed (lower: closer)", deps, ctx)
			numberRow(sec, text, "ads.time", "0.2", "seconds to aim in", deps, ctx)
			numberRow(sec, text, "ads.sensitivity", "0.8", "look speed aimed, times this", deps, ctx)
			numberRow(sec, text, "ads.spread", "0", "the gun's standing spread aimed, times this (0: on the sights)", deps, ctx)
			numberRow(sec, text, "ads.moveSpread", "1", "the spread moving adds, aimed, times this", deps, ctx)
			numberRow(sec, text, "ads.hipSpread", "1", "inaccuracy from the hip, times this", deps, ctx)
			numberRow(sec, text, "ads.distance", "as at the hip", "studs from the eye the sight comes to", deps, ctx)
			UI.Label(sec, "It looks along the top of the gun (its model needs a MuzzleAttachment). To aim by a point of its own, put an "
				.. "Attachment named AimAttachment on the model, on top at the back, level with the barrel's line. An Aim animation, if it has one, is used instead.",
				{ dim = true, small = true })
		end
		if melee then lockNew(sec, scopeBefore, "it's a blade, so alt fire can't zoom.", ctx) end
		hideScope()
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
	local noOverlay = not overlay and "\"scope.overlay\" is off (an iron sight or red dot: no picture over the screen). Turn it on to use these." or nil
	if noOverlay then blocked(sec, noOverlay) end
	local overlayBefore = snapshot(sec)
	do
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
		if current then inlineThumb(r5, string.match(current, "^%d+$") and ("rbxassetid://" .. current) or current) end
		UI.Label(r5, "square, the middle clear", { width = UDim.new(1, -340), dim = true, small = true })
		numberRow(sec, text, "scope.scale", "1", "the picture's size: 1 is the screen's height, 1.2 bigger, 0.8 smaller", deps, ctx)
		boolRow(sec, text, "scope.hideViewmodel", true, "the gun out of sight while in", deps, ctx)
		boolRow(sec, text, "scope.sideBars", true, "black past the picture's square, either side; off: the world shows there", deps, ctx)
		local rp = UI.Row(sec)
		UI.Label(rp, "Preview", { width = UDim.new(0, 130), small = true })
		local function showNow()
			local image = current and (string.match(current, "^%d+$") and ("rbxassetid://" .. current) or current) or nil
			local scale = math.clamp(tonumber(WeaponSource.Get(text, "scope.scale")) or 1, 0.2, 3)
			showScope(image, scale, WeaponSource.Get(text, "scope.sideBars") ~= "false")
		end
		UI.Button(rp, scopePreview and "Hide from the screen" or "Show on the screen", function()
			if scopePreview then hideScope() else showNow() end
			ctx.rebuild()
		end, { width = 180, active = scopePreview ~= nil })
		UI.Label(rp, "over Studio's view, as the game draws it", { width = UDim.new(1, -320), dim = true, small = true })
		-- Kept up to date while shown: a changed image or scale shows at once.
		if scopePreview and overlay then showNow() end
	end
	if noOverlay then
		lockNew(sec, overlayBefore, noOverlay, ctx)
		hideScope()
	end
	numberRow(sec, text, "scope.sensitivity", overlay and "0.45" or "0.7", "look speed while in, times this", deps, ctx)
	numberRow(sec, text, "scope.spread", overlay and "0.25" or "0.6", "inaccuracy while in, times this", deps, ctx)
	numberRow(sec, text, "scope.hipSpread", "1", "inaccuracy out of it, times this (a sniper: 4)", deps, ctx)
	numberRow(sec, text, "scope.time", "0.15", "seconds to zoom in", deps, ctx)
	boolRow(sec, text, "scope.unscopeOnFire", false, "a bolt action: out after each shot, back in when ready", deps, ctx)
	UI.Label(sec, "Animations ScopeIn, ScopeIdle (looped, held while in), ScopeFire and ScopeOut, and sounds ScopeIn and "
		.. "ScopeOut, come from Animations & sounds above. The crosshair hides while in.", { dim = true, small = true })
	if melee then lockNew(sec, scopeBefore, "it's a blade, so alt fire can't zoom.", ctx) end
end

return BulletScopeTools
