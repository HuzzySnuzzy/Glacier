-- ModuleScript: Interact
-- Parent: Player (the LocalScript's module folder)
--
-- WHAT +USE WOULD DO RIGHT NOW -- decided once, shown to the player, and
-- acted on by whoever owns the thing.
--
-- Before this there was no such answer. The vehicle code scanned for a car,
-- the pickup code asked the server for the nearest weapon, and each of them
-- ate the keypress if it liked what it found. Two consequences, and both are
-- what "+use is broken" meant:
--
--   NOTHING TOLD YOU. A press either did something or did not, and the
--   difference between "there is nothing here", "it is two studs too far" and
--   "your rifle slot is full" was a silence you had to guess at.
--
--   NEAREST-BY-DISTANCE IS NOT WHAT YOU MEANT. Two guns a foot apart on the
--   floor, and which one you got came down to centimetres of standing
--   position rather than to the one you were looking at.
--
-- So: you point at a thing. The nearest thing you are pointing at is the
-- target, exactly one target exists at a time, it says what it is and what
-- pressing the key will do to it, and every consumer of +use asks HERE
-- rather than deciding for itself.
--
-- AIM COMES FROM THE CAMERA, REACH COMES FROM THE BODY. They are different
-- points and conflating them is a bug in both directions: in third person the
-- camera sits well behind you, so measuring reach from it would shorten your
-- arms as you pulled the camera back -- and the SERVER measures range from
-- the body, so a client that measured from the camera would offer things the
-- server then refuses.
--
-- ADDING A NEW KIND OF INTERACTION is a source:
--
--   Interact.AddSource("doors", function(add, ctx)
--       for _, door in ipairs(myDoors) do
--           add({ instance = door, verb = "Open", command = "+use",
--                 onUse = function() openIt(door) end })
--       end
--   end)
--
-- and anything tagged GlacierUse in CollectionService is already one, with
-- its label and verb read off its own attributes -- which is the hook a
-- plugin wants and the reason this is a registry rather than three branches.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local State = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Input = require(script.Parent.Input)
local FreeLook = require(script.Parent:WaitForChild("FreeLook"))

local plr = Players.LocalPlayer

local Interact = {}

local ItemList = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemList"))
local Movers = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Movers"))
local Power = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Power"))
local LOOK = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudImages")).Look
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))

-- The tag a plugin puts on anything it wants +use to reach.
Interact.TAG = "GlacierUse"

local function num(v, fallback)
	local n = tonumber(v)
	return n or fallback
end

-- WHERE YOU ARE LOOKING, and it is NOT workspace.CurrentCamera.
--
-- This is the same aim the bullets use -- Weapons builds its shot from
-- exactly these two lines -- and using anything else is how the label ends up
-- describing something other than what the crosshair is over.
--
-- The camera was the first attempt and it was wrong twice over. It has the
-- viewbob baked into it, which must never move a bullet and must not move a
-- prompt either; and reading it here reported an eye over a thousand studs
-- from the player, which made every candidate in the world either behind them
-- or wide of the aim. Weapons already says so in as many words above
-- eyePosition, and this is the second thing to learn it the hard way.
--
-- So: the body's position plus the eye height, and the yaw and pitch the
-- engine actually steers with. Through Recoil.aimCFrame rather than rebuilt
-- from sin and cos, because the angle convention in this engine has been got
-- wrong five times and there is no reason for a sixth.
--
-- Recoil punch is deliberately NOT applied. Bullets travel along the punched
-- angle; a prompt that jittered off its target under recoil would be reading
-- the number for a different question.
local LOOSE = 3      -- studs, with the camera loose

local function aimFrom()
	local body = State.playerBody
	if not (body and body.Parent) then return nil end

	-- Interpolated between physics ticks exactly as the shot is, so the aim
	-- does not lag the picture at frame rates that are not a multiple of the
	-- tick.
	local base = (State.curBodyPos and State.prevBodyPos)
		and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha or 1)
		or (body:IsA("BasePart") and body.Position or body:GetPivot().Position)

	local eye = base + Flip.Eyes()
	-- (The camera loose: what is ahead of you, whichever way it looks -- and
	-- whatever the cursor is on, second.)
	local ahead = FreeLook.Ahead()
	local look = ahead or Recoil.aimCFrame(eye, State.cameraX or 0, State.cameraY or 0,
		Vector2.zero, State.upsideDown).LookVector

	-- REACH is measured from the body and AIM from the eye, which are a head's
	-- height apart. The server measures range from the body, so a client that
	-- measured from the eye would offer things the server then refuses.
	return eye, look, base, ahead and FreeLook.Cursor() and FreeLook.Look() or nil
end

--=====================================================================
-- THE PICK
--=====================================================================

-- WHICH OF THESE IS THE PLAYER POINTING AT, and of those, which is nearest.
--
-- Pure, and separated from everything that gathers candidates or draws
-- labels, because it is the only part with any geometry in it and geometry is
-- where this engine's bugs live. It can be run against a table of made-up
-- positions with no Workspace in the room.
--
-- A candidate needs `position` and `radius`; everything else is carried
-- through untouched for the caller.
--
--   eye, look   where the CAMERA is and which way it faces
--   from        where the BODY is -- range is measured from here, see above
--
-- The test is a cylinder around the aim ray rather than an angle, because an
-- angle is the wrong shape for this: a fixed cone is a dinner plate at ten
-- studs and a pinhead at one, so a rifle at your feet becomes impossible to
-- look at while a distant one snaps on from halfway across the room. A
-- candidate qualifies when the aim ray passes within its own radius plus a
-- little -- which is "you are pointing at it" at every distance.
--
-- Ranked by SURFACE distance, not centre distance. A car and a cartridge case
-- ranked by their centres would have the car lose while you stand against its
-- door, which is not what "closest" means to the person standing there.
-- ONE JUDGEMENT, used by the pick and by the report.
--
-- Returns a verdict string and, when it is "ok", how good the candidate is.
-- Kept as one function on purpose: a report that recomputed the rules would
-- drift from them, and a report that disagrees with the thing it is reporting
-- on is worse than no report -- it sends you looking in the wrong place.
-- `loose`: studs more off the line than that (nobody points with their body).
local function judge(c, eye, look, from, range, slack, loose)
	local radius = num(c.radius, 1)

	-- REACH, from the body -- and a candidate may state its own, in both how
	-- far and how measured.
	--
	-- A car is the case. The server measures to the chassis BOX and this would
	-- measure to a sphere around it, which for a van is four studs of
	-- disagreement -- and every stud of it is a prompt offering something the
	-- server then refuses, which is worse than no prompt. So the vehicle
	-- source hands over the same number the server will compute, and its own
	-- cvar to check it against.
	local reach = num(c.reach, (c.position - from).Magnitude - radius)
	local limit = num(c.range, range)
	if reach > limit then
		return ("out of reach (%.1f > %.1f studs)"):format(reach, limit)
	end

	-- AIM, from the camera.
	local to = c.position - eye
	local along = to:Dot(look)

	-- Behind you is never a target. Allowed to be slightly negative so
	-- something you are standing inside still counts.
	if along <= -radius then return "behind you" end

	local perpendicular = (to - look * along).Magnitude
	local allowance = radius + num(c.slack, slack) + (loose or 0)
	if perpendicular > allowance then
		return ("not pointing at it (%.1f off, needs %.1f)")
			:format(perpendicular, allowance)
	end

	-- NEAREST AND MOST POINTED AT: how far off the aim counts twice what
	-- the distance does, so of two guns side by side the one the crosshair
	-- is on wins, not the one a foot nearer your boots.
	return "ok", math.max(reach, 0) + perpendicular * 2
end

function Interact.Pick(candidates, eye, look, from, opts)
	opts = opts or {}
	local range = num(opts.range, 12)
	local slack = num(opts.slack, 1.5)

	local best, bestScore
	for _, c in ipairs(candidates) do
		local verdict, score = judge(c, eye, look, from, range, slack, opts.loose)
		if verdict == "ok" and (not bestScore or score < bestScore) then
			best, bestScore = c, score
		end
	end

	return best, bestScore
end

-- Every candidate and what happened to it. What `use_report` prints, and the
-- answer to "there is no prompt and I cannot tell why" -- which, on a system
-- whose whole failure mode is silence, is not a luxury.
function Interact.Explain(candidates, eye, look, from, opts)
	opts = opts or {}
	local range = num(opts.range, 12)
	local slack = num(opts.slack, 1.5)

	local out = {}
	for _, c in ipairs(candidates) do
		local verdict, score = judge(c, eye, look, from, range, slack, opts.loose)
		table.insert(out, { candidate = c, verdict = verdict, score = score })
	end
	return out
end

--=====================================================================
-- SOURCES
--=====================================================================

local sources = {}       -- ordered, so the list is stable between frames

-- Replaces a source of the same name rather than stacking a second copy of
-- it: a module that is required twice -- which happens in Studio -- would
-- otherwise offer everything it owns twice over.
function Interact.AddSource(name, fn)
	if type(name) ~= "string" or type(fn) ~= "function" then return end
	for _, entry in ipairs(sources) do
		if entry.name == name then entry.fn = fn return end
	end
	table.insert(sources, { name = name, fn = fn })
end

function Interact.RemoveSource(name)
	for i, entry in ipairs(sources) do
		if entry.name == name then table.remove(sources, i) return end
	end
end

--=====================================================================
-- MEASURING A CANDIDATE
--=====================================================================

-- Cached per instance and held WEAKLY, because a pickup is destroyed the
-- moment somebody takes it and a strong key here would keep the model -- and
-- everything welded to it -- alive for as long as the session.
local sizeCache = setmetatable({}, { __mode = "k" })

-- HOW BIG IT IS, measured once. Only the size is cached: where a thing is
-- changes -- a dropped rifle rolls, a car drives off -- and caching that is
-- exactly how a prompt ends up naming something that has left.
local function radiusOf(instance)
	local cached = sizeCache[instance]
	if cached then return cached end

	local radius
	if instance:IsA("BasePart") then
		radius = instance.Size.Magnitude * 0.5
	elseif instance:IsA("Model") then
		-- GetBoundingBox throws on a model with no parts in it, which a
		-- half-replicated drop briefly is.
		local ok, _, size = pcall(function()
			local c, s = instance:GetBoundingBox()
			return c, s
		end)
		if ok and size then radius = size.Magnitude * 0.5 end
	end

	if not radius then return nil end
	sizeCache[instance] = radius
	return radius
end

-- Where a candidate is NOW, with the radius measured once.
local function poseOf(instance)
	if not (instance and instance.Parent) then return nil end

	local radius = radiusOf(instance)
	if not radius then return nil end

	if instance:IsA("BasePart") then return instance.Position, radius end
	return instance:GetPivot().Position, radius
end

--=====================================================================
-- BUILT-IN SOURCES
--=====================================================================

-- A NAME A PLAYER RECOGNISES. The class is what the code calls it; an item
-- may declare something friendlier, and a model may have been renamed by
-- whoever placed it.
local function displayName(class)
	if type(class) ~= "string" or class == "" then return "item" end
	local stats = ItemRegistry.Stats(class)
	if type(stats) == "table" and type(stats.displayName) == "string" then
		return stats.displayName
	end
	return class
end

-- WEAPONS AND ITEMS ON THE GROUND. Found by the attribute the drop server
-- stamps on them rather than by a table this file would have to be told
-- about, so a drop made by anything at all is reachable.
Interact.AddSource("pickups", function(add)
	local folder = workspace:FindFirstChild("WeaponDrops")
	if not folder then return end

	for _, object in ipairs(folder:GetChildren()) do
		if object:GetAttribute("GlacierPickup") then
			local class = object:GetAttribute("Class")
			add({
				instance = object,
				kind = "pickup",
				command = "+use",
				verb = "Pick up",
				label = displayName(class),
				class = class,
				-- Things on the floor lie close together: less slack.
				slack = math.min(num(Config.cl_useSlack, 1.5), 0.6),
			})
		end
	end
end)

-- ANYTHING A PLUGIN TAGGED. Its own attributes decide what the prompt says,
-- so adding a door or a ladder or a vending machine is a tag and two strings
-- rather than a change in here.
Interact.AddSource("tagged", function(add)
	for _, object in ipairs(CollectionService:GetTagged(Interact.TAG)) do
		-- Tagged instances are global; the ones in ReplicatedStorage or in
		-- somebody's Backpack are not in the world and must not be offered.
		-- Nor one that is not yours to use just now (Glacier.MayUse).
		if object:IsDescendantOf(workspace) and Glacier.MayUse(plr, object) then
			local verb = object:GetAttribute("UseVerb") or "Use"
			-- A DOOR LOCKED ON ONE SIDE says which side you are on: Unlock
			-- from the side it opens from, Locked from the other (Movers).
			if object:GetAttribute("MoverLocked") == true and CollectionService:HasTag(object, Movers.TAG) then
				local body = State.playerBody
				verb = Movers.LockFor(object, body and body.Position) == "unlock" and "Unlock" or "Locked"
			end
			-- No power: said before it is pressed, not only after.
			local blocked = Power.Blocked(object)
			if blocked then verb = Power.DeniedText(object) end
			-- What it is called may be each player's own (what it costs THEM):
			-- an attribute of theirs, named by UseLabelFrom.
			local from = object:GetAttribute("UseLabelFrom")
			local own = type(from) == "string" and plr:GetAttribute(from) or nil
			add({
				instance = object,
				kind = "tagged",
				command = "+use",
				verb = verb,
				label = own or object:GetAttribute("UseLabel") or object.Name,
				-- (Said as it is, with no "Press E to" before it.)
				said = blocked or verb == "Locked",
			})
		end
	end
end)

--=====================================================================
-- LINE OF SIGHT
--=====================================================================

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

-- A WALL IS SOMETHING YOU COULD WALK INTO.
--
-- Without this the very first thing the ray hits is the weapon in your own
-- hands: the viewmodel is parented to the Camera, which is where this ray
-- starts, so it sat about a stud out and reported every rifle, every car and
-- every door in the world as being behind something. No prompt, anywhere,
-- ever -- and no way to tell that from the feature simply not working.
--
-- The same reasoning the movement and vehicle casts already use. Effects,
-- viewmodels and decoration are not geometry, and a sight test that treats
-- them as geometry is a sight test that always says no.
losParams.RespectCanCollide = true

-- Where bodies are (Ragdoll.Folder: corpses; NPCServer; EngineerServer).
local BODY_FOLDERS = { "NPCs", "Ragdolls", "Drones", "Turrets" }

-- Can we actually see it, or is there a wall in the way?
--
-- One cast, against the WINNER only. Casting per candidate would be a cast
-- per dropped weapon per frame for a test that changes the answer roughly
-- never -- and the case it exists for is singular: a rifle on the far side of
-- a door you are looking through the gap of.
local function visible(instance, eye, position)
	if Config.cl_useLos == false then return true end

	-- The camera, because the viewmodel hangs off it and a collidable one
	-- would get past RespectCanCollide above. Belt and braces on purpose:
	-- this is the failure that took the whole feature down, and it did it
	-- silently.
	local ignore = { instance }
	if State.playerBody then table.insert(ignore, State.playerBody) end
	if State.playerPuppet then table.insert(ignore, State.playerPuppet) end

	-- A pickup lying on the floor is not a wall. The whole drops folder is
	-- excluded rather than the winner alone, so two rifles side by side do not
	-- occlude each other and neither ever wins.
	local drops = workspace:FindFirstChild("WeaponDrops")
	if drops then table.insert(ignore, drops) end
	-- Nor is a body: a living NPC, a corpse fallen as a ragdoll, another
	-- player, a drone or a turret. Each moves or goes in a moment, and one
	-- standing (or lying) between you and a door is not a reason it can't be
	-- used -- you could reach past it.
	for _, name in ipairs(BODY_FOLDERS) do
		local folder = workspace:FindFirstChild(name)
		if folder then table.insert(ignore, folder) end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr then
			local body = workspace:FindFirstChild(other.UserId .. "RawBody")
			if body then table.insert(ignore, body) end
		end
	end

	losParams.FilterDescendantsInstances = ignore

	local delta = position - eye
	local distance = delta.Magnitude
	if distance < 1e-3 then return true end

	-- An INVISIBLE blocker is not a wall to reach past: a clip that keeps
	-- NPCs or players out (NPCClip, PlayerOnlyClip, a PlayerClip brush), or
	-- any part you cannot see. One built round a thing to keep zombies off
	-- it -- the Depot's power switch -- hid it from the use key from every
	-- side but straight on. Looked past, a few deep.
	local hit = workspace:Raycast(eye, delta, losParams)
	for _ = 1, 4 do
		local part = hit and hit.Instance
		if not (part and part:IsA("BasePart")) then break end
		local seeThrough = part.Transparency >= 0.99
			or CollectionService:HasTag(part, "NPCClip") or CollectionService:HasTag(part, "PlayerOnlyClip")
			or part:GetAttribute("PlayerClip") == true
		if not seeThrough then break end
		table.insert(ignore, part)
		losParams.FilterDescendantsInstances = ignore
		hit = workspace:Raycast(eye, delta, losParams)
	end
	-- Short of the surface by a margin: the cast is aimed at the CENTRE of the
	-- thing, so its own near face would otherwise count as a wall for anything
	-- the filter missed.
	return not hit or (hit.Distance >= distance - 1)
end

--=====================================================================
-- THE PROMPT
--=====================================================================

local gui, panel, label, bar
local fit                 -- its UIScale: smaller on a phone (TouchHud)
local holdTimeFor   -- HOLDING TO USE, below: the prompt says "Hold" by it

local function build()
	if gui then return end

	gui = Instance.new("ScreenGui")
	gui.Name = "UsePrompt"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- Under the console and the menu, over the crosshair.
	gui.DisplayOrder = 51
	gui.Parent = plr:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	-- BELOW the crosshair, not on it. A label centred on the aim point covers
	-- the thing it is describing.
	panel.Position = UDim2.new(0.5, 0, 0.5, 42)
	panel.Size = UDim2.new(0, 10, 0, 30)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundTransparency = 1
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui
	fit = Instance.new("UIScale")
	fit.Parent = panel
	local function place()
		local plan = TouchHud.Now()
		pcall(function() gui.ScreenInsets = plan and Enum.ScreenInsets.DeviceSafeInsets or Enum.ScreenInsets.None end)
		if plan then
			TouchHud.Put(panel, fit, plan.prompt)
		else
			panel.Position, fit.Scale = UDim2.new(0.5, 0, 0.5, 42), 1
		end
	end
	TouchHud.Connect(place)
	place()

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = panel

	label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(0, 0, 1, 0)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Font = LOOK.font
	label.TextSize = 25
	label.TextColor3 = LOOK.text
	label.TextStrokeTransparency = 0.45
	label.RichText = true
	label.Text = ""
	label.Parent = panel

	-- HOLD: fills along the bottom of the prompt while the key is held.
	bar = Instance.new("Frame")
	bar.Name = "Hold"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.new(0, 0, 1, 3)
	bar.Size = UDim2.new(0, 0, 0, 3)
	bar.BackgroundColor3 = LOOK.key
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.ZIndex = 2
	bar.Parent = panel
end

-- THE KEY AS IT IS BOUND RIGHT NOW, not as it was shipped. A prompt that says
-- E to somebody who moved use to F is worse than no prompt: it is a wrong
-- answer to the one question it was put there to answer. And on the device
-- in your hands: Y (or Triangle) on a controller, E on a keyboard.
local function keyText(command)
	if Input.KeyMark then return Input.KeyMark(command) end
	local keys = Input.GetKeysFor and Input.GetKeysFor(command)
	if type(keys) ~= "table" or #keys == 0 then return nil end
	return string.upper(tostring(keys[1]))
end

local function escape(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- WHAT IT TAKES (UseRequires, UseConsumes): "needs Keycard · uses Battery x2".
-- Kept per attribute text, so a prompt held on screen does not parse it
-- every frame.
local termsCache = {}
local function itemTerms(inst)
	local req, con = inst:GetAttribute("UseRequires"), inst:GetAttribute("UseConsumes")
	if req == nil and con == nil then return "" end
	local key = tostring(req) .. "\0" .. tostring(con)
	local hit = termsCache[key]
	if hit then return hit end
	local parts = {}
	for _, pair in ipairs({ { req, "needs " }, { con, "uses " } }) do
		local list, unknown = ItemList.Parse(pair[1])
		local text = ItemList.Describe(list)
		if #unknown > 0 then
			text = text ~= "" and (text .. ", " .. table.concat(unknown, ", ")) or table.concat(unknown, ", ")
		end
		if text ~= "" then table.insert(parts, pair[2] .. text) end
	end
	hit = table.concat(parts, "  \u{00B7}  ")
	termsCache[key] = hit
	return hit
end

-- WHY IT WAS REFUSED, said in the prompt for a moment: the server came back
-- with "Needs Keycard" (UseServer, UseResult). Weapons hands it over.
local denial = nil   -- { instance, text, untilT }
function Interact.Deny(instance, text)
	if typeof(instance) ~= "Instance" or type(text) ~= "string" or text == "" then return end
	denial = { instance = instance, text = text, untilT = os.clock() + 2.5 }
end

function Interact.PromptText(target)
	if not target then return "" end

	local what = target.label
	local verb = tostring(target.verb or "Use")
	local phrase = escape((what and what ~= "") and (verb .. " " .. tostring(what)) or verb)
	-- A price at the end of it ("Ammo -- 500"), as Call of Duty has them.
	phrase = phrase:gsub("%s+%-%-%s+(%d+)$", "  [Cost: %1]")

	-- A tagged thing that takes items says which: in amber, or -- just after
	-- a refusal -- why, in red.
	local extra = ""
	if target.kind == "tagged" and target.instance then
		if denial and denial.instance == target.instance and os.clock() < denial.untilT then
			extra = ('  <font color="#ff7a6a">%s</font>'):format(escape(denial.text))
		else
			local terms = itemTerms(target.instance)
			if terms ~= "" then extra = ('  <font color="#ffbf6a">(%s)</font>'):format(escape(terms)) end
		end
	end

	-- On a controller the use key is the reload one (+usereload), if that
	-- is where it is.
	local command = target.command or "+use"
	local key = nil
	if command == "+use" and Input.UsingPad and Input.UsingPad() and Input.KeyMark then
		key = Input.KeyMark("+usereload", true)
	end
	-- On a touch screen: the USE button.
	if Input.UsingTouch and Input.UsingTouch() and Input.KeyMark then
		key = Input.KeyMark(command, true) or key
	end
	key = key or keyText(command)
	-- UNBOUND IS SAID OUT LOUD rather than shown as an empty bracket. "[ ] Pick
	-- up AK-47" reads as a rendering fault; this reads as the thing to fix.
	if not key then
		return ("%s -- no key bound"):format(phrase) .. extra
	end
	if target.said then return phrase .. extra end
	local pad = Input.UsingPad and Input.UsingPad() and command == "+use"
	local how = command == "+use" and holdTimeFor(target, pad) > 0 and "Hold" or "Press"
	return ('%s <font color="%s">%s</font> to %s'):format(how, LOOK.keyHex, escape(key), phrase:sub(1, 1):lower() .. phrase:sub(2)) .. extra
end

--=====================================================================
-- UPDATE
--=====================================================================

local target = nil
local nextScanAt = 0
local scratch = {}

-- WHAT THE CROSSHAIR IS ACTUALLY ON: a ray straight down the aim that can
-- only hit the candidates. When it lands on one in reach, that one is the
-- target, whatever the slack around its neighbours says -- the accurate
-- answer first, the forgiving one (the cylinder, Interact.Pick) only when
-- the ray misses everything.
local directParams = RaycastParams.new()
directParams.FilterType = Enum.RaycastFilterType.Include
local function aimedAt(candidates, eye, look, from, range)
	if #candidates == 0 then return nil end
	local list = table.create(#candidates)
	for i, c in ipairs(candidates) do list[i] = c.instance end
	directParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(eye, look * (range + 12), directParams)
	if not hit then return nil end
	for _, c in ipairs(candidates) do
		if hit.Instance == c.instance or hit.Instance:IsDescendantOf(c.instance) then
			local limit = num(c.range, range)
			local reach = num(c.reach, (hit.Position - from).Magnitude)
			if reach <= limit then return c end
			return nil
		end
	end
	return nil
end

--=====================================================================
-- HOLDING TO USE
--=====================================================================
-- The use key is HELD: what you look at is used once it has been down
-- long enough, a bar filling under the prompt meanwhile. Looking away
-- starts it over on whatever you look at next; letting go stops it.
--
--   cl_use_hold          seconds, for everything (0: a plain press)
--   UseHold (attribute)  a thing's own: a wall buy 0.25, a barricade 0.2
--   UseHoldFaster        the player attribute it is divided by (ReviveSpeed)
--   UseRepeat            seconds: still held after it fires, it fires again
--                        this often (boarding up a window)
--
-- THE CONTROLLER'S SQUARE (+usereload) is reload as well: a quick tap
-- reloads, a hold uses -- and with nothing to use in front of you it
-- reloads the moment it goes down.

local TAP = 0.2           -- a press shorter than this is a tap (as long as the pad's shortest hold: no dead zone between)
local PAD_MIN_HOLD = 0.2  -- +usereload always needs a hold, or every tap would also use

local hold = nil          -- { pressedAt, startedAt, instance, need, fired, nextRepeat, reloadTap, reloaded }

function holdTimeFor(t, pad)
	if not t then return 0 end
	local own = t.instance and tonumber(t.instance:GetAttribute("UseHold"))
	local need = own or num(t.hold, num(Config.cl_use_hold, 0.2))
	-- One of the holder's own that makes it shorter: UseHoldFaster names the
	-- player attribute (Zombies' downed teammate: ReviveSpeed).
	local faster = own and t.instance:GetAttribute("UseHoldFaster")
	if type(faster) == "string" then need = need / math.max(num(Players.LocalPlayer:GetAttribute(faster), 1), 0.05) end
	need = math.clamp(need, 0, 15)
	if pad then need = math.max(need, PAD_MIN_HOLD) end
	return need
end

-- HOLDING, TOLD (UseHoldTell on the thing: a downed teammate, so their
-- bleed-out waits and they see you coming): the server hears when a hold on
-- it starts and when it stops (UseServer).
local holdingRemote = nil
local told = nil
local function tell(instance)
	if instance == told then return end
	holdingRemote = holdingRemote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("UseHolding")
	if holdingRemote then
		if told then holdingRemote:FireServer(told, false) end
		if instance then holdingRemote:FireServer(instance, true) end
	end
	told = instance
end

local stepHoldInner   -- (below)
local function stepHold(now)
	stepHoldInner(now)
	local held = hold and not hold.reloaded and hold.instance or nil
	if held and held:GetAttribute("UseHoldTell") ~= true then held = nil end
	tell(held)
end

function stepHoldInner(now)
	if not State.useHeld then
		if hold then
			-- A quick tap of the controller's square: reload.
			if hold.reloadTap and not hold.fired and not hold.reloaded and now - hold.pressedAt < TAP then
				State.reloadRequested = true
			end
			hold = nil
		end
		return
	end

	if not hold then
		hold = { pressedAt = now, reloadTap = State.useHoldReload == true }
		-- Square with nothing to use: a reload, straight away.
		if hold.reloadTap and not target then
			State.reloadRequested = true
			hold.reloaded = true
			return
		end
	end
	if hold.reloaded then return end

	local current = target and target.instance or nil
	if current ~= hold.instance then
		-- Looked at something else (or at nothing): start over on it.
		hold.instance = current
		hold.startedAt = now
		hold.fired = false
		hold.nextRepeat = nil
		hold.need = holdTimeFor(target, hold.reloadTap)
	end
	if not current then return end

	if not hold.fired then
		if now - hold.startedAt >= hold.need then
			hold.fired = true
			State.useRequested = true
			local again = tonumber(current:GetAttribute("UseRepeat"))
			hold.nextRepeat = (again and again > 0) and (now + again) or nil
		end
	elseif hold.nextRepeat and now >= hold.nextRepeat then
		State.useRequested = true
		hold.nextRepeat = now + (tonumber(current:GetAttribute("UseRepeat")) or 0.5)
	end
end

-- How far along the hold is, 0..1, for the bar; nil when not holding.
function Interact.HoldProgress()
	if not (hold and hold.instance and target and target.instance == hold.instance) then return nil end
	if hold.fired then return hold.nextRepeat and 1 or nil end
	if (hold.need or 0) <= 0 then return nil end
	return math.clamp((os.clock() - hold.startedAt) / hold.need, 0, 1)
end

-- HOW MUCH BETTER a new candidate has to be before it takes the prompt off
-- the one that has it. Two rifles at almost the same distance would otherwise
-- swap the label back and forth as you breathe on the mouse.
local HYSTERESIS = 0.85

local function gather(ctx)
	table.clear(scratch)

	local function add(candidate)
		if type(candidate) ~= "table" then return end
		local position, radius = poseOf(candidate.instance)
		if not position then return end
		candidate.position = candidate.position or position
		candidate.radius = candidate.radius or radius
		table.insert(scratch, candidate)
	end

	for _, entry in ipairs(sources) do
		-- One broken source must not take the whole prompt down with it --
		-- especially once these come from plugins.
		local ok, why = pcall(entry.fn, add, ctx)
		if not ok then
			warn(("[Interact] source %q errored: %s"):format(entry.name, tostring(why)))
		end
	end

	return scratch
end

-- What happened to the candidate the player most likely meant: the nearest
-- one, whether or not it qualified. Reported when nothing won, because "three
-- things nearby and none of them chosen" is the state that needs a reason.
local function nearestVerdict(candidates, ctx, opts)
	if #candidates == 0 then return "nothing nearby" end

	local closest, closestDistance
	for _, c in ipairs(candidates) do
		local d = (c.position - ctx.from).Magnitude
		if not closestDistance or d < closestDistance then
			closest, closestDistance = c, d
		end
	end

	local report = Interact.Explain({ closest }, ctx.eye, ctx.look, ctx.from, opts)
	return ("%s: %s"):format(tostring(closest.label), report[1].verdict)
end

function Interact.Update(deltaTime)
	build()

	local now = os.clock()
	local rate = math.max(num(Config.cl_useRate, 20), 1)

	-- THE PRESS FRAME IS ALWAYS FRESH.
	--
	-- Scanning at twenty a second is right for a label -- it does not need
	-- your frame rate -- but it is wrong for the one frame the key goes down,
	-- where a target up to fifty milliseconds old is a flick of the mouse ago.
	-- Both consumers run later in the same frame than this does, so forcing
	-- the scan here is enough to make what you pressed and what you were
	-- pointing at the same thing.
	if State.useRequested then nextScanAt = 0 end

	if now >= nextScanAt then
		nextScanAt = now + 1 / rate

		local body = State.playerBody
		-- SEATED IS NOT A TIME FOR PROMPTS. The vehicle source already
		-- excludes the car you are in, and offering the rifle lying beside it
		-- would be offering something you cannot reach from the seat.
		if State.inVehicle then
			target = nil
		elseif not (body and body.Parent) then
			-- No body: nothing to point with, and a prompt left on screen
			-- through a death is a prompt nobody trusts again. Aliveness is
			-- the body's presence here because that is what the rest of the
			-- client uses to decide whether it is drawing a player at all.
			target = nil
		else
			local eye, look, from, cursor = aimFrom()
			local ctx = { eye = eye, look = look, from = from }

			local candidates = gather(ctx)
			local opts = {
				range = num(Config.sv_pickupRange, 12),
				slack = num(Config.cl_useSlack, 1.5),
				loose = FreeLook.Ahead() and LOOSE or nil,
			}

			local best, score
			local direct = cursor and aimedAt(candidates, ctx.eye, cursor, from, opts.range)
				or aimedAt(candidates, ctx.eye, ctx.look, from, opts.range)
			if direct then
				best = direct
				local _, s = Interact.Pick({ direct }, ctx.eye, ctx.look, from, opts)
				score = s or 0
			else
				best, score = Interact.Pick(candidates, ctx.eye, ctx.look, from, opts)
			end

			-- The one we already had keeps it unless the new one is clearly
			-- better AND we can see it -- or the crosshair is right on the
			-- new one.
			if best and target and best.instance ~= target.instance and best ~= direct then
				local _, hadScore = Interact.Pick({ target }, ctx.eye, ctx.look, from, opts)
				if hadScore and score and score > hadScore * HYSTERESIS then
					best = target
				end
			end

			-- WHY THERE IS NO PROMPT, published rather than worked out later.
			--
			-- Everything here fails by showing nothing, which is also what it
			-- does when there is genuinely nothing to use -- so "it is not
			-- working" and "you are not pointing at anything" look identical
			-- from the outside. The debug HUD shows this line, and it is the
			-- difference between a screenshot answering the question and a
			-- screenshot raising it.
			local why
			if best and not visible(best.instance, ctx.eye, best.position) then
				best = nil
				why = "behind something"
			elseif not best then
				why = nearestVerdict(candidates, ctx, opts)
			end

			target = best

			State.useScans = (State.useScans or 0) + 1
			State.useCandidates = #candidates
			State.useTarget = best
				and ("%s %s"):format(best.kind or "?", tostring(best.label))
				or nil
			State.useWhy = why
		end
	end

	stepHold(now)

	--------------------------------------------------------------
	-- DRAW
	--------------------------------------------------------------
	-- The TARGET is kept whatever this says. Turning the labels off is a
	-- preference about the screen, not about whether +use works -- and a
	-- setting that quietly disabled picking things up would be a bug report
	-- nobody could connect to the checkbox they ticked.
	-- Nor over an open menu: the prompt's gui sits above the menu's, and
	-- "[E] Open crate" hanging over the pause menu is a key that does nothing
	-- there (menus are modal).
	-- A SECRET (UseHidden): it works, held as long as anything, but nothing
	-- on the screen says so -- you have to know it is there.
	local secret = target and target.instance and typeof(target.instance) == "Instance"
		and target.instance:GetAttribute("UseHidden") == true
	if not target or secret or Config.cl_usePrompts == false or Input.IsModal() then
		panel.Visible = false
		return
	end

	ButtonIcons.Write(label, Interact.PromptText(target))
	panel.Visible = true
	local progress = Interact.HoldProgress()
	bar.Visible = progress ~= nil
	if progress then bar.Size = UDim2.new(progress, 0, 0, 3) end
end

-- The current target, or nil. What Weapons and Vehicle ask instead of each
-- running their own scan and each eating the keypress.
function Interact.Target()
	return target
end

-- The target IF it is of this kind, which is what a consumer actually wants
-- to know: Vehicle asks for a vehicle, Weapons asks for a pickup, and neither
-- has to inspect a table it did not build.
function Interact.TargetOfKind(kind)
	if target and target.kind == kind then return target end
	return nil
end

function Interact.Init()
	build()
end

--=====================================================================
-- CONSOLE
--=====================================================================

-- WHY THERE IS NO PROMPT.
--
-- Everything here fails by showing nothing, which is the same thing it does
-- when there is genuinely nothing to use -- and the same thing it did when a
-- line-of-sight test was quietly stopped by the player's own viewmodel. One
-- command that lists every candidate and what happened to it is the
-- difference between that being a five-second answer and an afternoon.
Config.Command("use_report", {
	args = {},
	help = "list what +use can see, and why each candidate did or did not win",
	run = function(ctx)
		local body = State.playerBody
		if not (body and body.Parent) then
			ctx.reply("[use] no body")
			return
		end
		if State.inVehicle then
			ctx.reply("[use] seated -- prompts are off while you are in a car")
			return
		end

		local eye, look, from = aimFrom()
		local ctxInfo = { eye = eye, look = look, from = from }

		local candidates = gather(ctxInfo)
		local opts = {
			range = num(Config.sv_pickupRange, 12),
			slack = num(Config.cl_useSlack, 1.5),
			loose = FreeLook.Ahead() and LOOSE or nil,
		}

		local lines = {
			("[use] %d candidate%s   prompts %s   sight check %s"):format(
				#candidates, #candidates == 1 and "" or "s",
				Config.cl_usePrompts == false and "OFF" or "on",
				Config.cl_useLos == false and "off" or "ON"),
		}

		for _, entry in ipairs(Interact.Explain(candidates, ctxInfo.eye,
			ctxInfo.look, from, opts)) do
			local c = entry.candidate
			local verdict = entry.verdict

			-- The sight test is only run on the winner in the real update --
			-- one cast, not one per rifle on the floor -- but the report runs
			-- it on everything, because "it qualified and then something was
			-- in the way" is exactly the state that has no other symptom.
			if verdict == "ok" and not visible(c.instance, ctxInfo.eye, c.position) then
				verdict = "BEHIND SOMETHING"
			end

			table.insert(lines, ("  %-9s %-22s %s"):format(
				c.kind or "?", tostring(c.label or c.instance.Name), verdict))
		end

		if #candidates == 0 then
			table.insert(lines,
				"  nothing offered -- no drops, no cars with a free seat, " ..
				"nothing tagged " .. Interact.TAG .. " near you")
		end

		local current = Interact.Target()
		table.insert(lines, ("  target: %s"):format(
			current and ButtonIcons.Plain(Interact.PromptText(current)):gsub("<[^>]->", "") or "none"))

		ctx.reply(table.concat(lines, "\n"))
	end,
})

return Interact
