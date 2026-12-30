-- ModuleScript: NameTags
-- Parent: Player
--
-- NAMES OVER HEADS, on your screen only (cl_names): emblem, clan tag, name.
--
--   YOUR OWN SIDE   whenever they are in your view, in pale blue; fainter
--                   behind a wall, and with distance. (Everybody, in a co-op
--                   game: mp_coop.)
--   ANYBODY ELSE    in red, and only somebody you can see -- no wall and no
--                   smoke between -- who is close (sv_names_near) or under
--                   your crosshair (as far as sv_names_range). It stays a
--                   moment after the crosshair has left them.
--
--   YOUR FRIENDS    (Roblox's: GlacierModules.FriendMark) have FRIEND beside
--                   their name, and it in green when they are on your side.
--
-- The mod menu's ESP Names draws the same line over everybody (NameTags.Line,
-- Fill), and these are off meanwhile: Glacier.EspNames.
--
-- Players, and bots playing as one (BotPlayer on the body, its name in
-- SpectateName). Nobody dead, nobody Invisible (the mod menu), and not whoever
-- you are spectating: the spectator's line says who that is.
--
-- sv_names is the mode's say: "all", "friends" (your own side alone) or "off"
-- (Zombies and Entropy Station draw their own).
--
-- Plain Lua 5.1 (tools/test_nametags.lua runs it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local UpsideDown = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local Emblems = require(Modules:WaitForChild("Emblems"))
local FriendMark = require(Modules:WaitForChild("FriendMark"))
local GrenadeDefs = require(Modules:WaitForChild("GrenadeDefs"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Spectate = require(script.Parent.Spectate)
local Cutscene = require(script.Parent.Cutscene)

local NameTags = {}

local plr = Players.LocalPlayer

local OURS = Color3.fromRGB(150, 208, 255)
local THEIRS = Color3.fromRGB(232, 78, 58)
local DOWN = Color3.fromRGB(255, 170, 70)       -- one of yours, waiting for help
local EVERY = 0.1                   -- seconds from one look round to the next
local MATE_RANGE = 600              -- studs
local FAR_FROM, FAR_TO, FAR = 60, 240, 0.5      -- fainter with distance, down to this
local BEHIND = 0.4                  -- how solid through a wall
local KEEP = 0.35                   -- seconds after the crosshair has left them
local FADE_IN, FADE_OUT = 10, 5     -- a second

local folder
local tags = {}         -- [body] = { gui, label, emblem, goal, alpha, keep, mark }
local lookAt = 0
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

--=====================================================================
-- WHOSE, AND HOW SOLID
--=====================================================================

-- 0..1. `clear`: nothing between; `aimed`: under the crosshair.
function NameTags.Solid(mate, distance, clear, aimed, near, range)
	if mate then
		if distance > MATE_RANGE then return 0 end
		local far = math.clamp((distance - FAR_FROM) / (FAR_TO - FAR_FROM), 0, 1)
		return (clear and 1 or BEHIND) * (1 - (1 - FAR) * far)
	end
	if not clear then return 0 end
	return (distance <= near or aimed and distance <= range) and 1 or 0
end

-- Whether a line of aim passes over a body: within a shoulder's width of the
-- line from its feet to its head, a little more far away.
function NameTags.Aimed(eye, look, feet, head)
	for i = 0, 4 do
		local v = feet + (head - feet) * (i / 4) - eye
		local along = v:Dot(look)
		if along > 0 and (v - look * along).Magnitude <= 1.2 + along * 0.006 then return true end
	end
	return false
end

-- The clouds of smoke there are now: { { at, radius } }.
local function smokes()
	local out, now = {}, workspace:GetServerTimeNow()
	local thrown = workspace:FindFirstChild("Grenades")
	for _, part in ipairs(thrown and thrown:GetChildren() or {}) do
		if part:GetAttribute("Smoke") == true then
			local radius = GrenadeDefs.SmokeRadius({
				smokeRadius = part:GetAttribute("SmokeRadius"), smokeTime = part:GetAttribute("SmokeTime"), smokeBloom = part:GetAttribute("SmokeBloom"),
			}, now - (tonumber(part:GetAttribute("SmokeStarted")) or now))
			if radius > 0 then table.insert(out, { at = part.Position, radius = radius }) end
		end
	end
	return out
end

-- What is never in the way: bodies, what is held, effects, guns on the floor.
local function setIgnored()
	local ignore = {}
	local function add(inst) if inst then table.insert(ignore, inst) end end
	add(workspace.CurrentCamera)
	add(State.viewmodel)
	for _, name in ipairs({ "NPCs", "BulletFX", "Ragdolls", "WeaponDrops", "Grenades", "Shells" }) do add(workspace:FindFirstChild(name)) end
	for _, p in ipairs(Players:GetPlayers()) do add(workspace:FindFirstChild(p.UserId .. "RawBody")) end
	params.FilterDescendantsInstances = ignore
end

-- Nothing solid between: glass and what cannot be seen are looked through.
local function clearTo(eye, at)
	local from = eye
	for _ = 1, 5 do
		local way = at - from
		if way.Magnitude < 0.1 then return true end
		local hit = workspace:Raycast(from, way, params)
		if not hit then return true end
		if hit.Instance.Transparency < 0.4 then return false end
		from = hit.Position + way.Unit * 0.05
	end
	return false
end

--=====================================================================
-- DRAWN
--=====================================================================

-- What colour a name is.
function NameTags.Colour(mate, down, friend)
	if not mate then return THEIRS end
	return down and DOWN or friend and FriendMark.COLOUR or OURS
end

-- An emblem, a name and FRIEND in a row, in the middle of what it is put in.
function NameTags.Line(parent, height)
	local row = Instance.new("Frame")
	row.BackgroundTransparency, row.Size = 1, UDim2.new(1, 0, 0, height)
	local side = Instance.new("UIListLayout")
	side.FillDirection, side.HorizontalAlignment, side.VerticalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
	side.SortOrder, side.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 3)
	side.Parent = row
	row.Parent = parent
	local emblem = Emblems.Make(row, nil, height - 2, { LayoutOrder = 1 })
	local friend = FriendMark.Make(row, { LayoutOrder = 3 })
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency, label.LayoutOrder = 1, 2
	label.Size, label.AutomaticSize = UDim2.fromScale(0, 1), Enum.AutomaticSize.X
	label.Font, label.TextSize = HudImages.Look.font, 19
	label.Parent = row
	return { label = label, emblem = emblem, friend = friend }
end

-- `who`: what its rank and tag are on (a player, or a bot's body).
function NameTags.Fill(line, who, name, mate, down)
	local mark = Emblems.MarkOf(who)
	local key = Emblems.Key(mark)
	if line.mark ~= key then
		line.mark = key
		Emblems.Set(line.emblem, mark)
	end
	local text = Emblems.Name(name, mark)
	if line.label.Text ~= text then line.label.Text = text end
	local friend = FriendMark.Is(who)
	line.label.TextColor3 = NameTags.Colour(mate, down, friend)
	line.friend.Visible = friend
end

local OVER_HEAD = 1.9        -- studs from the middle of a head to the name over it

local function make()
	if not (folder and folder.Parent) then
		folder = Instance.new("Folder")
		folder.Name = "GlacierNames"
		folder.Parent = plr:WaitForChild("PlayerGui")
	end
	local gui = Instance.new("BillboardGui")
	gui.Name, gui.Enabled = "Name", false
	gui.Size, gui.StudsOffset = UDim2.fromOffset(260, 22), Vector3.new(0, OVER_HEAD, 0)
	gui.AlwaysOnTop, gui.LightInfluence, gui.ResetOnSpawn = true, 0, false
	local tag = NameTags.Line(gui, 22)
	tag.gui, tag.goal, tag.alpha, tag.keep = gui, 0, 0, 0
	gui.Parent = folder
	return tag
end

local function drop(body)
	tags[body].gui:Destroy()
	tags[body] = nil
end

-- One body: how solid its name should be from here on. `who`: what its rank
-- and tag are on (the player, or a bot's body).
local function look(body, puppet, who, name, mate, view, now, seen)
	local head = puppet:FindFirstChild("Head")
	if not head or puppet:GetAttribute("Dead") == true or (tonumber(puppet:GetAttribute("Health")) or 1) <= 0 then return end
	local at = head.Position
	local way = at - view.eye
	local distance = way.Magnitude
	-- Behind you: as it was, and nothing more to work out.
	if way:Dot(view.look) <= 0 and distance > 3 then
		if tags[body] then
			tags[body].goal = 0
			seen[body] = true
		end
		return
	end
	local torso = puppet:FindFirstChild("Torso") or puppet:FindFirstChild("HumanoidRootPart")
	local middle = torso and torso.Position or at
	local aimed, wanted = false, mate and distance <= MATE_RANGE
	if not mate and distance <= math.max(view.near, view.range) then
		aimed = NameTags.Aimed(view.aim, view.look, middle + (middle - at) * 1.6, at)
		wanted = distance <= view.near or aimed or tags[body] ~= nil and now < tags[body].keep
	end
	local clear = false
	if wanted then
		clear = clearTo(view.eye, at) or clearTo(view.eye, middle)
		for _, s in ipairs(clear and view.smokes or {}) do
			if GrenadeDefs.SmokeBlocks(s.at, s.radius, view.eye, at) then clear = false end
		end
	end
	local solid = NameTags.Solid(mate, distance, clear, aimed, view.near, view.range)
	local tag = tags[body]
	if solid <= 0 and not tag then return end
	if not tag then
		tag = make()
		tags[body] = tag
	end
	if not mate then
		if solid > 0 then
			tag.keep = now + KEEP
		elseif clear and now < tag.keep then
			solid = 1
		end
	end
	tag.goal = solid
	seen[body] = true
	if tag.gui.Adornee ~= head then tag.gui.Adornee = head end
	-- (Past the top of the head: the other way as you see it, if one of you is upside down.)
	local root = puppet.PrimaryPart
	local up = root and UpsideDown.OnItsHead(root.CFrame) ~= view.over and -OVER_HEAD or OVER_HEAD
	if tag.up ~= up then
		tag.up = up
		tag.gui.StudsOffset = Vector3.new(0, up, 0)
	end
	NameTags.Fill(tag, who, name, mate, puppet:GetAttribute("Downed") == true or who:GetAttribute("Downed") == true)
end

local function lookRound(now, rule)
	local seen = {}
	local cam = workspace.CurrentCamera
	local eye = cam.CFrame.Position
	-- (Over the shoulder, the shot leaves your eyes and not the camera.)
	local mine = State.isThirdPerson and State.playerBody
	local view = {
		eye = eye, look = cam.CFrame.LookVector, over = UpsideDown.OnItsHead(cam.CFrame), smokes = smokes(),
		aim = mine and mine.Position + Flip.Eyes() or eye,
		near = tonumber(Config.Values.sv_names_near) or 0, range = tonumber(Config.Values.sv_names_range) or 0,
	}
	setIgnored()
	local coop = Config.Values.mp_coop == true
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= plr and p ~= Spectate.target and p:GetAttribute("Invisible") ~= true then
			local body = workspace:FindFirstChild(p.UserId .. "RawBody")
			local puppet = body and body:FindFirstChild("Puppet")
			local mate = coop or Glacier.SameSide(plr, p)
			if puppet and (mate or rule == "all") then look(body, puppet, p, p.DisplayName, mate, view, now, seen) end
		end
	end
	local npcs = workspace:FindFirstChild("NPCs")
	for _, body in ipairs(npcs and npcs:GetChildren() or {}) do
		local puppet = body:FindFirstChild("Puppet")
		if puppet and body ~= Spectate.target and puppet:GetAttribute("BotPlayer") == true then
			local name = puppet:GetAttribute("SpectateName")
			local mate = Glacier.SameSide(plr, puppet)
			if type(name) == "string" and (mate or rule == "all") then look(body, puppet, puppet, name, mate, view, now, seen) end
		end
	end
	for body, tag in pairs(tags) do
		if not body.Parent then
			drop(body)
		elseif not seen[body] then
			tag.goal = 0
		end
	end
end

-- Every frame: a look round ten times a second, and the fading.
function NameTags.Update(dt)
	local rule = string.lower(tostring(Config.Values.sv_names or "off"))
	local on = (rule == "all" or rule == "friends") and Config.Values.cl_names ~= false and Config.Values.cl_hud ~= false
		and not Glacier.EspNames and not State.menuOpen and not Cutscene.Active() and not Glacier.ClassesOpen()
	if not on then
		if next(tags) then for body in pairs(tags) do drop(body) end end
		return
	end
	local now = os.clock()
	if now >= lookAt then
		lookAt = now + EVERY
		lookRound(now, rule)
	end
	for _, tag in pairs(tags) do
		local a = tag.alpha
		if a < tag.goal then
			a = math.min(a + FADE_IN * dt, tag.goal)
		elseif a > tag.goal then
			a = math.max(a - FADE_OUT * dt, tag.goal)
		end
		if a ~= tag.alpha then
			tag.alpha = a
			tag.gui.Enabled = a > 0
			tag.label.TextTransparency, tag.label.TextStrokeTransparency = 1 - a, 1 - 0.65 * a
			tag.emblem.ImageTransparency = 1 - a
			tag.friend.TextTransparency, tag.friend.TextStrokeTransparency = 1 - a, 1 - 0.6 * a
		end
	end
end

return NameTags
