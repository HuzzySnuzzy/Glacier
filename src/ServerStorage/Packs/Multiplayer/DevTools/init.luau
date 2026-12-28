-- ModuleScript: Multiplayer/DevTools
--
-- THE MULTIPLAYER PACK'S PART OF GLACIER DEV TOOLS (its Hooks tab): a map
-- made ready for every mode, without typing a tag.
--
--   New map        a map in the pack's Maps folder (MP_<name>), open to edit
--   Fill in        measures the open map's floor and puts down whatever it
--                  has none of: both sides' spawns, spawns for everyone,
--                  hardpoints, flags, bomb sites (Layout decides where), a
--                  death barrier under it all.
--                  What is there already stays as it is. Move what you like
--                  afterwards; Ctrl+Z takes it all back
--   Put down       one at a time where the camera looks, facing as you do
--   On the map     how many of each there are, and all of a kind selected
--   About it       its name, the two sides' names, its pictures, whether
--                  official servers play it
--   Check          which modes it can be played in, and what is wrong, each
--                  with the parts to select
--   Markers        everything outlined and named in the 3D view while this
--                  is open (in the game none of it is seen, but the bomb
--                  sites)
--
-- Dev Tools runs a copy of this (Studio only; the game never does) and hands
-- it its widget kit in ctx: see the plugin's Hooks module. Plain Lua 5.1, as
-- the plugin is. docs/MULTIPLAYER.md.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")

local Layout = require(script.Layout)

local UI, History, Maps   -- Dev Tools' kits, from ctx each time it draws

local Tab = {}
Tab.Title = "Multiplayer"

local UP = Vector3.new(0, 1, 0)
local BLUE, RED, WHITE = Color3.fromRGB(90, 160, 255), Color3.fromRGB(255, 90, 80), Color3.fromRGB(235, 235, 235)
local AMBER, GREEN, ORANGE = Color3.fromRGB(255, 200, 60), Color3.fromRGB(110, 220, 130), Color3.fromRGB(255, 140, 50)

-- Everything the modes read off a map. spawn: the side it is; zone: wide
-- and long, 8 tall; `attr` numbers or letters them.
local KINDS = {
	{ tag = "spawn_CT",     name = "Spawn_CT",  label = "First side's spawn",  short = "FIRST SIDE", colour = BLUE,  spawn = true },
	{ tag = "spawn_T",      name = "Spawn_T",   label = "Second side's spawn", short = "SECOND SIDE", colour = RED,  spawn = true },
	{ tag = "spawn_FFA",    name = "Spawn_FFA", label = "Free for All spawn",  short = "FREE FOR ALL", colour = AMBER, spawn = true },
	{ tag = "spawn_any",    name = "Spawn_Any", label = "Anyone's spawn",      short = "ANYONE", colour = WHITE, spawn = true },
	{ tag = "mp_hardpoint", name = "Hardpoint", label = "Hardpoint",           short = "HARDPOINT", colour = AMBER, size = 24, attr = "Order" },
	{ tag = "mp_flag",      name = "Flag",      label = "Flag",                short = "FLAG", colour = GREEN, size = 16, attr = "Letter" },
	{ tag = "mp_bombsite",  name = "BombSite",  label = "Bomb site",           short = "BOMB SITE", colour = ORANGE, attr = "Site" },
}
local BY_TAG = {}
for _, k in ipairs(KINDS) do BY_TAG[k.tag] = k end

local state = {
	newName = "",
	marks = true,
	problems = nil,   -- the last check: { { text, parts, bad } }
	map = nil,        -- and the map it was of
}

--=====================================================================
-- THE MAP
--=====================================================================

local function inMap(map, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(map) then table.insert(out, inst) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function freeName(parent, base)
	local i = 1
	while parent:FindFirstChild(base .. "_" .. i, true) do i = i + 1 end
	return base .. "_" .. i
end

-- The next number or letter none of these has: 1, 2... or A, B...
local function nextOf(kind, parts)
	local used = {}
	for _, p in ipairs(parts) do used[tostring(p:GetAttribute(kind.attr))] = true end
	for i = 1, 200 do
		local v = kind.attr == "Order" and i or string.char(64 + math.min(i, 26))
		if not used[tostring(v)] or i >= 26 and kind.attr ~= "Order" then return v end
	end
	return 1
end

local function make(kind, map, floor, look, wide)
	local p = Instance.new("Part")
	p.Name = freeName(map, kind.name)
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Color = kind.colour
	local lift
	if kind.spawn then
		p.Size, lift = Vector3.new(3, 0.3, 3), 0.15
	elseif kind.size then
		p.Size, lift = Vector3.new(wide or kind.size, 8, wide or kind.size), 4
	else
		-- Something to blow up: a crate, till you put your own there.
		p.Size, lift = Vector3.new(4, 4, 4), 2
	end
	local at = floor + UP * lift
	p.CFrame = CFrame.lookAt(at, at + look)
	if kind.tag == "mp_bombsite" then
		p.Material = Enum.Material.WoodPlanks
	else
		-- Not seen, stood on or shot at: the markers show it here.
		p.Transparency, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = 1, false, false, false, false
	end
	if kind.attr then p:SetAttribute(kind.attr, nextOf(kind, inMap(map, kind.tag))) end
	p.Parent = map
	CollectionService:AddTag(p, kind.tag)
	return p
end

local function solidOnly(map)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map, workspace.Terrain }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- A spot for each place in the map somebody can stand: a grid of rays down
-- through it (every floor under each, five at most).
local function measure(map)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	local any = false
	for _, d in ipairs(map:GetDescendants()) do
		-- (Sky, sea and safety floors far bigger than anything walked are
		-- left out of the size, not of the floor.)
		if d:IsA("BasePart") and d.CanCollide and d.Size.X < 900 and d.Size.Z < 900 then
			local cf, h = d.CFrame, d.Size / 2
			local r, u, l = cf.RightVector * h.X, cf.UpVector * h.Y, cf.LookVector * h.Z
			local ext = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X),
				math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
			lo = Vector3.new(math.min(lo.X, d.Position.X - ext.X), math.min(lo.Y, d.Position.Y - ext.Y), math.min(lo.Z, d.Position.Z - ext.Z))
			hi = Vector3.new(math.max(hi.X, d.Position.X + ext.X), math.max(hi.Y, d.Position.Y + ext.Y), math.max(hi.Z, d.Position.Z + ext.Z))
			any = true
		end
	end
	if not any then return nil, "this map has nothing to stand on" end
	local step = math.max(4, math.ceil(math.sqrt((hi.X - lo.X) * (hi.Z - lo.Z) / 6000)))
	local params = solidOnly(map)
	local spots = {}
	local ways = {}
	for i = 0, 15 do
		local a = i * math.pi / 8
		table.insert(ways, Vector3.new(math.cos(a), 0, math.sin(a)))
	end
	for i = 0, math.floor((hi.X - lo.X) / step) do
		for j = 0, math.floor((hi.Z - lo.Z) / step) do
			local x, z, from = lo.X + (i + 0.5) * step, lo.Z + (j + 0.5) * step, hi.Y + 5
			for _ = 1, 5 do
				local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, lo.Y - 5 - from, 0), params)
				if not hit then break end
				from = hit.Position.Y - 0.5
				-- (Level enough to walk, and room to stand up in.)
				if hit.Normal.Y > 0.72 and not workspace:Raycast(hit.Position + UP * 0.2, UP * 5.6, params) then
					local clear, open = 12, {}
					for n, way in ipairs(ways) do
						-- (By turns at the knee and at the chest.)
						local side = workspace:Raycast(hit.Position + UP * (n % 2 == 1 and 1.3 or 3), way * 12, params)
						local d = side and side.Distance or 12
						clear = math.min(clear, d)
						table.insert(open, { x = way.X, z = way.Z, d = d })
					end
					for n, w in ipairs(open) do w.d = math.min(w.d, open[n % 16 + 1].d + 1, open[(n - 2) % 16 + 1].d + 1) end
					if clear > 1.2 then
						table.insert(spots, { x = x, y = hit.Position.Y, z = z, i = i, j = j, clear = clear, level = hit.Normal.Y > 0.97, ways = open })
					end
				end
			end
		end
	end
	local links = Layout.Link(spots, function(a, b)
		local p = Vector3.new(a.x, a.y + 3, a.z)
		return not workspace:Raycast(p, Vector3.new(b.x, b.y + 3, b.z) - p, params)
	end)
	-- The floor played on: where a spawn already is, or the biggest.
	local near
	for _, k in ipairs(KINDS) do
		local first = k.spawn and inMap(map, k.tag)[1]
		if first and not near then near = { x = first.Position.X, y = first.Position.Y, z = first.Position.Z } end
	end
	return { spots = spots, links = links, step = step, low = lo.Y, ground = Layout.Ground(spots, links, near) }
end

--=====================================================================
-- WHAT THE BUTTONS DO
--=====================================================================

local function openMap(ctx)
	local map = Maps.Current()
	if not map then ctx.setStatus("Open a map first (or make one)", true) end
	return map
end

local function newMap(ctx)
	local name = string.match(state.newName or "", "^%s*(.-)%s*$")
	if name == "" then
		ctx.setStatus("Type the map's name first", true)
		return
	end
	if not string.find(name, "^MP_") then name = "MP_" .. name end
	local ok, why = Maps.New(name, ctx.pack and ctx.pack:FindFirstChild("Maps"))
	if not ok then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	state.problems = nil
	ctx.setStatus(name .. " is open to build. When its walls stand, press Fill in what is missing")
	ctx.rebuild()
end

local function fillIn(ctx)
	local map = openMap(ctx)
	if not map then return end
	local floor, why = measure(map)
	local plan
	if floor then plan, why = Layout.Plan(floor.ground, floor.links) end
	if not plan then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	local made, said = {}, {}
	local ok, err = History.Record("Glacier: fill in a multiplayer map", function()
		local function put(tag, list, size)
			if #inMap(map, tag) > 0 or #list == 0 then return end
			local kind = BY_TAG[tag]
			for _, e in ipairs(list) do
				local s = e.spot or e
				local look = e.look and Vector3.new(e.look.x, 0, e.look.z) or Vector3.new(0, 0, -1)
				local wide = size
				table.insert(made, make(kind, map, Vector3.new(s.x, s.y, s.z), look, wide))
			end
			table.insert(said, #list .. " " .. string.lower(kind.short) .. (kind.spawn and " spawns" or #list > 1 and "s" or ""))
		end
		put("spawn_CT", plan.ct)
		put("spawn_T", plan.t)
		put("spawn_FFA", plan.ffa)
		put("spawn_any", plan.any)
		put("mp_hardpoint", plan.hardpoints, 24)
		put("mp_flag", plan.flags, 16)
		put("mp_bombsite", plan.sites)
		-- Whoever gets out of it falls to this, not for good.
		if #inMap(map, "DeathBarrier") == 0 then
			local p = Instance.new("Part")
			p.Name = freeName(map, "DeathBarrier")
			p.Anchored, p.CanCollide, p.CanQuery, p.CastShadow, p.Transparency = true, false, false, false, 1
			p.Size = Vector3.new(2048, 8, 2048)
			p.CFrame = CFrame.new(plan.ct[1].spot.x, floor.low - 40, plan.ct[1].spot.z)
			p:SetAttribute("BarrierFor", "all")
			p:SetAttribute("BarrierCause", "fell out of the world")
			p.Parent = map
			CollectionService:AddTag(p, "DeathBarrier")
			table.insert(said, "a death barrier under it")
		end
	end)
	if not ok then
		ctx.setStatus("Could not: " .. tostring(err), true)
		return
	end
	state.problems = nil
	if #said == 0 then
		ctx.setStatus("Nothing is missing: this map has some of everything")
	else
		Selection:Set(made)
		ctx.setStatus("Put down " .. table.concat(said, ", ") .. ". Move what you like; Ctrl+Z takes them back")
	end
	ctx.rebuild()
end

local function putDown(ctx, kind)
	local map = openMap(ctx)
	local cam = workspace.CurrentCamera
	if not (map and cam) then return end
	local hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 600, solidOnly(map))
	if not hit or hit.Normal.Y < 0.7 then
		ctx.setStatus("Look at the floor where it goes", true)
		return
	end
	local v = cam.CFrame.LookVector
	local look = Vector3.new(v.X, 0, v.Z)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
	-- (Zones and bomb sites square with the map, not with you.)
	if not kind.spawn then
		look = math.abs(look.X) > math.abs(look.Z) and Vector3.new(look.X > 0 and 1 or -1, 0, 0) or Vector3.new(0, 0, look.Z > 0 and 1 or -1)
	end
	local part
	local ok, why = History.Record("Glacier: add a " .. string.lower(kind.label), function() part = make(kind, map, hit.Position, look) end)
	if not (ok and part) then
		ctx.setStatus("Could not: " .. tostring(why), true)
		return
	end
	Selection:Set({ part })
	state.problems = nil
	local as = kind.attr and " (" .. tostring(part:GetAttribute(kind.attr)) .. ")" or ""
	ctx.setStatus("Put down " .. part.Name .. as .. (kind.size and ": scale it to the area to hold, its bottom on the floor" or ""))
	ctx.rebuild()
end

-- An attribute of the map's, undoably. "" takes it off.
local function setAttr(map, key, value)
	if value == "" then value = nil end
	if map:GetAttribute(key) == value then return end
	History.Record("Glacier: " .. key .. " of " .. map.Name, function() map:SetAttribute(key, value) end)
end

--=====================================================================
-- THE CHECK
--=====================================================================

-- The pack's modes, as its PackInfo lists them.
local function modes(pack)
	local info = pack and pack:FindFirstChild("PackInfo")
	if not info then return {} end
	local ok, got = pcall(function() return require(info:Clone()) end)
	return ok and type(got) == "table" and type(got.Hub) == "table" and got.Hub.Modes or {}
end

local function check(ctx, map)
	local out = {}
	local function say(text, parts, bad) table.insert(out, { text = text, parts = parts or {}, bad = bad ~= false }) end
	local has = {}
	for _, k in ipairs(KINDS) do has[k.tag] = inMap(map, k.tag) end

	-- WHICH MODES it can be played in.
	local can, cannot = {}, {}
	for _, mode in ipairs(modes(ctx.pack)) do
		local missing
		for _, need in ipairs(mode.Needs or {}) do
			local any = false
			for _, tag in ipairs(type(need) == "table" and need or { need }) do
				if #(has[tag] or inMap(map, tag)) > 0 then any = true end
			end
			if not any and not missing then missing = type(need) == "table" and need[1] or need end
		end
		if missing then
			table.insert(cannot, mode.Name .. " (no " .. (BY_TAG[missing] and string.lower(BY_TAG[missing].label) or missing) .. ")")
		else
			table.insert(can, mode.Name)
		end
	end
	if #can > 0 then say("Can be played: " .. table.concat(can, ", "), nil, false) end
	if #cannot > 0 then say("Not yet: " .. table.concat(cannot, ", ")) end

	-- HOW MANY.
	local function few(tag, n, why)
		local c = #has[tag]
		if c > 0 and c < n then say(("%d %s%s: %d or more is better%s"):format(c, string.lower(BY_TAG[tag].label), c == 1 and "" or "s", n, why or ""), has[tag]) end
	end
	few("spawn_CT", 6, " (six a side)")
	few("spawn_T", 6, " (six a side)")
	few("spawn_FFA", 8)
	few("mp_hardpoint", 3, ", or it hardly moves")
	few("mp_flag", 3)
	few("mp_bombsite", 2)
	if (#has.spawn_CT > 0) ~= (#has.spawn_T > 0) then
		say("One side has spawns of its own and the other has none", #has.spawn_CT > 0 and has.spawn_CT or has.spawn_T)
	end

	-- TWO WITH THE SAME number or letter.
	for _, k in ipairs(KINDS) do
		local seen = {}
		for _, p in ipairs(k.attr and has[k.tag] or {}) do
			local v = p:GetAttribute(k.attr)
			if v ~= nil and seen[tostring(v)] then
				say(("%s and %s are both %s %s"):format(seen[tostring(v)].Name, p.Name, string.lower(k.label), tostring(v)), { seen[tostring(v)], p })
			elseif v ~= nil then
				seen[tostring(v)] = p
			end
		end
	end

	-- RAMPS nobody can walk up: the engine takes a solid wedge for a box
	-- until it has the slope tag (ClipBrush).
	local flat = {}
	for _, d in ipairs(map:GetDescendants()) do
		if d:IsA("WedgePart") and d.CanCollide and not CollectionService:HasTag(d, "slope") then table.insert(flat, d) end
	end
	if #flat > 0 then
		say(("%d solid wedge%s without the slope tag: nobody can walk up one (Tag tab, Clip brush)"):format(#flat, #flat == 1 and "" or "s"), flat)
	end

	-- WHERE THEY ARE: on the floor that is played on, joined to the rest.
	local params = solidOnly(map)
	local floor = measure(map)
	if floor then
		local on = {}
		for _, s in ipairs(floor.ground) do on[s] = true end
		for _, k in ipairs(KINDS) do
			for _, p in ipairs(has[k.tag]) do
				local foot = p.Position - UP * (p.Size.Y / 2)
				local reach = k.spawn and floor.step * 1.6 or floor.step * 1.6 + math.max(p.Size.X, p.Size.Z) / 2
				local best
				for _, s in ipairs(floor.spots) do
					if on[s] and math.abs(s.y - foot.Y) < 4 then
						local x, z = s.x - foot.X, s.z - foot.Z
						local d = math.sqrt(x * x + z * z)
						if d < reach and (not best or d < best) then best = d end
					end
				end
				if not best then
					say(p.Name .. " is not on the floor the rest of the map is on: in a wall, in the air, or cut off", { p })
				elseif k.spawn then
					local eye = foot + UP * 3
					if workspace:Raycast(foot + UP * 0.4, UP * 5.4, params) then
						say(p.Name .. " has something over it: nobody can stand there", { p })
					elseif workspace:Raycast(eye, p.CFrame.LookVector * 5, params) then
						say(p.Name .. " faces a wall: turn it (its front is the way you look)", { p })
					end
				end
			end
		end
	end
	-- NOBODY SHOULD SEE the other side from where they start.
	for _, a in ipairs(has.spawn_CT) do
		local seen
		for _, b in ipairs(has.spawn_T) do
			local from, to = a.Position + UP * 4, b.Position + UP * 4
			if not seen and not workspace:Raycast(from, to - from, params) then seen = b end
		end
		if seen then
			say(("%s and %s can see each other: put something between the two sides"):format(a.Name, seen.Name), { a, seen })
			break
		end
	end

	if #inMap(map, "DeathBarrier") == 0 then say("No DeathBarrier under it: whoever gets out falls for good (Fill in puts one there)", nil, false) end
	if not map:GetAttribute("MapImage") then say("No picture for the menus yet (About it, below)", nil, false) end
	return out
end

--=====================================================================
-- MARKERS: everything outlined and named in the 3D view
--=====================================================================
-- Not saved, not played (Archivable off); kept up to date as you move things.

local marks = { folder = nil, conn = nil, since = 0, by = {} }

local function drawMark(part, kind)
	local m = marks.by[part]
	if not (m and m.box.Parent) then
		if not (marks.folder and marks.folder.Parent) then
			marks.folder = Instance.new("Folder")
			marks.folder.Name = "GlacierMatchMarkers"
			marks.folder.Archivable = false
			marks.folder.Parent = workspace
		end
		m = {}
		m.box = Instance.new("BoxHandleAdornment")
		m.box.Adornee = part
		m.box.Transparency = kind.spawn and 0.35 or 0.8
		m.box.ZIndex = 1
		m.box.Parent = marks.folder
		m.line = Instance.new("SelectionBox")
		m.line.Adornee = part
		m.line.LineThickness = 0.06
		m.line.Parent = marks.folder
		if kind.spawn then
			m.tip = Instance.new("ConeHandleAdornment")
			m.tip.Adornee = part
			m.tip.Radius, m.tip.Height = 0.8, 2.2
			-- (Its point is +Z; the front of a part is -Z.)
			m.tip.CFrame = CFrame.new(0, 1.2, -1.2) * CFrame.Angles(0, math.pi, 0)
			m.tip.Parent = marks.folder
		end
		m.board = Instance.new("BillboardGui")
		m.board.Adornee = part
		m.board.Size = UDim2.fromOffset(160, 22)
		m.board.AlwaysOnTop = true
		m.board.MaxDistance = kind.spawn and 160 or 600
		m.text = Instance.new("TextLabel")
		m.text.Size = UDim2.fromScale(1, 1)
		m.text.BackgroundTransparency = 1
		m.text.Font = Enum.Font.GothamBold
		m.text.TextSize = kind.spawn and 11 or 15
		m.text.TextStrokeTransparency = 0.3
		m.text.Parent = m.board
		m.board.Parent = marks.folder
		marks.by[part] = m
	end
	m.box.Size = part.Size
	m.box.Color3, m.line.Color3, m.text.TextColor3 = kind.colour, kind.colour, kind.colour
	if m.tip then m.tip.Color3 = kind.colour end
	m.board.StudsOffsetWorldSpace = UP * (part.Size.Y / 2 + (kind.spawn and 4 or 2))
	local v = kind.attr and part:GetAttribute(kind.attr)
	m.text.Text = kind.short .. (v ~= nil and " " .. tostring(v) or "")
end

local function refreshMarks()
	local map, seen = Maps and Maps.Current(), {}
	if map then
		for _, k in ipairs(KINDS) do
			for _, p in ipairs(inMap(map, k.tag)) do
				drawMark(p, k)
				seen[p] = true
			end
		end
	end
	for p, m in pairs(marks.by) do
		if not seen[p] then
			for _, piece in ipairs({ m.box, m.line, m.board, m.tip }) do piece:Destroy() end
			marks.by[p] = nil
		end
	end
end

local function showMarks(on)
	if on then
		if not marks.conn then
			marks.conn = RunService.Heartbeat:Connect(function(dt)
				marks.since = marks.since + dt
				if marks.since >= 0.4 then
					marks.since = 0
					local ok, err = pcall(refreshMarks)
					if not ok then warn("[Multiplayer Dev Tools] markers: " .. tostring(err)) end
				end
			end)
		end
		pcall(refreshMarks)
	else
		if marks.conn then marks.conn:Disconnect() end
		marks.conn = nil
		if marks.folder then pcall(function() marks.folder:Destroy() end) end
		marks.folder, marks.by = nil, {}
	end
end

-- Leaving the Hooks tab (or Dev Tools closing): the markers come down.
function Tab.Leave()
	showMarks(false)
end

--=====================================================================
-- THE TAB
--=====================================================================

local function field(sec, map, label, key, hint, asId)
	local row = UI.Row(sec)
	UI.Label(row, label, { width = UDim.new(0, 110) })
	local box = UI.TextBox(row, hint, UDim.new(1, -120))
	box.Text = tostring(map:GetAttribute(key) or "")
	box.FocusLost:Connect(function()
		local v = string.match(box.Text, "^%s*(.-)%s*$")
		-- (A picture: its id, however it was pasted.)
		if asId and v ~= "" then v = "rbxassetid://" .. (string.match(v, "%d+") or v) end
		setAttr(map, key, v)
	end)
end

function Tab.Render(body, ctx)
	UI, History, Maps = ctx.UI, ctx.History, ctx.Maps
	local map = Maps.Current()
	if state.map ~= map then state.map, state.problems = map, nil end
	showMarks(state.marks)

	local sec = UI.Section(body, "Set up a map", false)
	UI.Label(sec, map and ("Working on " .. map.Name .. ".") or "No map open. Make one here, or open one in Dev Tools > Maps.", { small = true, dim = true })
	local r0 = UI.Row(sec)
	UI.Label(r0, "New map", { width = UDim.new(0, 70) })
	local box = UI.TextBox(r0, "its name", UDim.new(0, 150))
	box.Text = state.newName
	box.FocusLost:Connect(function() state.newName = box.Text end)
	UI.Button(r0, "Create map", function() newMap(ctx) end, { width = 100, kind = "go" })
	if not map then return end

	UI.Button(sec, "Fill in what is missing", function() fillIn(ctx) end, { kind = "go" })
	UI.Label(sec, "Works out from the floor where both sides start, the hardpoints, the flags, the bomb sites and the spawns, and puts down what this map has none of. What is there already is left alone. A big map takes a second or two. Under a roof? Put one spawn on the floor first, so it knows which floor.",
		{ small = true, dim = true })

	UI.Label(sec, "Or one at a time, where the camera looks (a spawn faces the way you do):", { small = true, dim = true })
	local row
	for i, k in ipairs(KINDS) do
		if i % 2 == 1 then row = UI.Row(sec) end
		UI.Button(row, k.label, function() putDown(ctx, k) end, { width = 160 })
	end
	local rm = UI.Row(sec)
	UI.Button(rm, state.marks and "Markers: on" or "Markers: off", function()
		state.marks = not state.marks
		showMarks(state.marks)
		ctx.rebuild()
	end, { width = 110, active = state.marks })
	UI.Button(rm, "Check this map", function()
		state.problems = check(ctx, map)
		local bad = 0
		for _, p in ipairs(state.problems) do if p.bad then bad = bad + 1 end end
		ctx.setStatus(bad == 0 and "Nothing wrong found" or (bad .. " thing" .. (bad == 1 and "" or "s") .. " to look at"), bad > 0)
		ctx.rebuild()
	end, { width = 130, kind = "go" })
	for _, p in ipairs(state.problems or {}) do
		UI.Item(sec, (p.bad and "! " or "") .. p.text, { small = true, color = p.bad and "WarningText" or "DimmedText" },
			#p.parts > 0 and function() Selection:Set(p.parts) end or nil)
	end

	local on = UI.Section(body, "On the map", false)
	for _, k in ipairs(KINDS) do
		local parts = inMap(map, k.tag)
		local r = UI.Row(on)
		UI.Label(r, #parts .. "  " .. k.label .. (#parts == 1 and "" or "s"), { width = UDim.new(0, 190), dim = #parts == 0 })
		if #parts > 0 then UI.Button(r, "Select", function() Selection:Set(parts) end, { width = 70 }) end
	end

	local about = UI.Section(body, "About it", false)
	field(about, map, "Name", "DisplayName", "as the menus say it")
	field(about, map, "First side", "TeamCT", "Northwatch")
	field(about, map, "Second side", "TeamT", "Redline")
	field(about, map, "Picture", "MapImage", "image id, 1024 x 576", true)
	field(about, map, "Top-down", "MapTopDown", "image id", true)
	local official = map:GetAttribute("HubOfficial") ~= false
	UI.Button(about, official and "Official servers: play it" or "Official servers: custom games only", function()
		setAttr(map, "HubOfficial", official and false or nil)
		ctx.rebuild()
	end, { active = official })
	UI.Label(about, "The first side defends the bomb sites in the first rounds of Search and Destroy.", { small = true, dim = true })
end

return Tab
