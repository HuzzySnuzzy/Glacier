-- ModuleScript: ReplicatedStorage.GlacierModules.ItemRegistry
-- Name -> definition resolution, in one place, for client and server alike.
--
-- This is the old WeaponRegistry with the word "weapon" taken out of it, and
-- that is the whole idea: a weapon is an item that happens to have a fire
-- rate. An apple, a torch and a pickaxe resolve through exactly the same
-- lookup, sit in the same inventory, and are authored as the same kind of
-- ModuleScript -- so nothing downstream needs a second code path for
-- "things that are not guns".
--
-- CANONICAL CLASS is the ModuleScript's own name. It is what inventory items
-- store, what the world model lookup uses, and what should be persisted --
-- never the lowercase `name`, which is only a display/netKey string.
--
-- SOURCES. Every ModuleScript under any registered source folder is an item,
-- and folders nest, so Items/Food/Apple is found without anything being told
-- about Food. ReplicatedStorage.Items and ReplicatedStorage.Weapons are
-- registered by default; AddSource takes any other folder, which is what a
-- plugin will hand it. Modules that appear later -- a live-authored file, a
-- pack that finished replicating, a plugin folder parented at runtime -- are
-- picked up by the ChildAdded watch rather than needing a restart.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- (Content folders and models: GlacierContent and GlacierAssets, then the root.)
local Content = require(script.Parent:WaitForChild("Content"))
local HandlePart = require(script.Parent:WaitForChild("HandlePart"))
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local ItemRegistry = {}

local statsByClass = {}   -- "AK47" -> definition table
local classByAlias = {}   -- "ak47" -> "AK47"
local moduleByClass = {}  -- "AK47" -> its ModuleScript (for Derive)
local sources = {}        -- [Instance] = true, so a folder is never watched twice
local built = false

-- DERIVED ITEMS (Derive, below): a copy of an item's module, made at run
-- time, whose numbers are changed as it is loaded -- on the server and on
-- every client alike, from what the copy carries in its attributes:
--   DeriveOf       the item it was made from
--   DeriveChanges  JSON: { scale = { [path] = factor }, set = { [path] = value },
--                  name = "its display name" }
-- A path is a field, or fields with dots ("accuracy.base"). Only numbers
-- scale; whole numbers that count things (magSize, maxReserve, pellets)
-- stay whole, rounded up. It looks like the item it came from (heldModel)
-- unless it says otherwise.
local WHOLE = { magSize = true, maxReserve = true, pellets = true }

local function pathOf(t, path)
	local parts = string.split(path, ".")
	for i = 1, #parts - 1 do
		local nextT = t[parts[i]]
		if type(nextT) ~= "table" then return nil end
		t = nextT
	end
	return t, parts[#parts]
end

-- One set of changes; `before` (the changes the item it came from was made
-- with, when that one was derived too -- a special weapon upgraded) first.
local function applyChanges(s, changes, depth)
	if type(changes) ~= "table" then return end
	if type(changes.before) == "table" and depth < 8 then applyChanges(s, changes.before, depth + 1) end
	for path, factor in pairs(type(changes.scale) == "table" and changes.scale or {}) do
		local t, key = pathOf(s, path)
		if t and type(t[key]) == "number" and type(factor) == "number" then
			local v = t[key] * factor
			if WHOLE[key] and v ~= math.huge then v = math.ceil(v - 1e-6) end
			t[key] = v
		end
	end
	for path, value in pairs(type(changes.set) == "table" and changes.set or {}) do
		local t, key = pathOf(s, path)
		if t then t[key] = value end
	end
	if type(changes.name) == "string" and changes.name ~= "" then s.name = changes.name end
end

-- Changes laid over a copy of an item's stats (a preview: Gunsmith).
function ItemRegistry.ApplyChanges(s, changes)
	applyChanges(s, changes, 0)
	return s
end

local function applyDerive(mod, s)
	local base = mod:GetAttribute("DeriveOf")
	if type(base) ~= "string" or rawget(s, "derivedFrom") ~= nil then return end
	local ok, changes = pcall(function()
		return HttpService:JSONDecode(tostring(mod:GetAttribute("DeriveChanges") or "{}"))
	end)
	if not ok or type(changes) ~= "table" then changes = {} end
	applyChanges(s, changes, 0)
	-- It looks like what it came from: that one's held model (a derived one
	-- has one), else that one's own model.
	if s.heldModel == nil then
		local baseStats = statsByClass[base]
		s.heldModel = (baseStats and baseStats.heldModel) or base
	end
	s.derivedFrom = base
end

local function ingest(mod)
	local ok, s = pcall(require, mod)
	if not (ok and type(s) == "table") then
		warn(("[ItemRegistry] '%s' failed to load: %s"):format(mod.Name, tostring(s)))
		return
	end
	applyDerive(mod, s)
	moduleByClass[mod.Name] = mod

	statsByClass[mod.Name] = s
	classByAlias[mod.Name:lower()] = mod.Name

	if type(s.name) == "string" and s.name ~= "" then
		local alias = s.name:lower()
		local clash = classByAlias[alias]
		-- A derived one keeping its gun's name (with attachments, a camo):
		-- the name still finds the gun itself.
		if clash and clash ~= mod.Name and mod:GetAttribute("DeriveOf") ~= nil then return end
		if clash and clash ~= mod.Name then
			warn(("[ItemRegistry] '%s' and '%s' both claim the name '%s'.")
				:format(clash, mod.Name, s.name))
		end
		classByAlias[alias] = mod.Name
	end
end

-- Declared before scan() so the two can recurse into each other: a source
-- folder holding a folder is itself a source.
local scan

-- Registers a folder of item modules. Safe to call twice with the same folder
-- -- a plugin that re-registers on reload must not end up with two ChildAdded
-- connections, or every later module would be ingested twice.
function ItemRegistry.AddSource(folder)
	if typeof(folder) ~= "Instance" then return false end
	if sources[folder] then return true end
	sources[folder] = true

	scan(folder)

	folder.ChildAdded:Connect(function(child)
		if child:IsA("ModuleScript") then
			ingest(child)
		elseif child:IsA("Folder") then
			ItemRegistry.AddSource(child)
		end
	end)

	return true
end

function scan(folder)
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("ModuleScript") then
			ingest(child)
		elseif child:IsA("Folder") then
			ItemRegistry.AddSource(child)
		end
	end
end

-- The default sources, added on first use rather than at require time: this
-- module is required from both VMs during startup, and a folder that has not
-- replicated yet would be silently empty forever.
-- GlacierItems: the engine's own (the dev nade).
local DEFAULT_SOURCES = { "Items", "Weapons", "GlacierItems" }

local function build()
	if built then return end
	built = true

	-- In ReplicatedStorage.GlacierContent (packs install there), and the
	-- place's own at the root.
	for _, name in ipairs(DEFAULT_SOURCES) do
		for _, folder in ipairs(Content.Folders(name)) do ItemRegistry.AddSource(folder) end
	end

	-- Content arrives in packs, installed by the server after startup, and a
	-- client may build before the folders have replicated. A default folder
	-- that turns up later is watched from then on, instead of the registry
	-- staying empty for the session.
	local function watch(parent)
		parent.ChildAdded:Connect(function(child)
			if child:IsA("Folder") and table.find(DEFAULT_SOURCES, child.Name) then
				ItemRegistry.AddSource(child)
			end
		end)
	end
	watch(ReplicatedStorage)
	local root = Content.Root()
	if root then
		watch(root)
	else
		local conn
		conn = ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name ~= Content.FOLDER then return end
			conn:Disconnect()
			watch(child)
			for _, folder in ipairs(child:GetChildren()) do
				if folder:IsA("Folder") and table.find(DEFAULT_SOURCES, folder.Name) then ItemRegistry.AddSource(folder) end
			end
		end)
	end
end

-- Returns canonicalClass, definition -- or nil for an unknown name.
function ItemRegistry.Resolve(name)
	if type(name) ~= "string" or name == "" then return nil end
	build()

	local class = statsByClass[name] and name or classByAlias[name:lower()]
	if not class then return nil end
	return class, statsByClass[class]
end

-- A name TYPED by someone -- a console command's argument -- to the nearest
-- class: exactly, then one starting with it, containing it, or with its
-- letters in order (Config.Match); display names count too, so `give ak`
-- is the AK-47. Resolve above stays exact: it is what the network and the
-- inventory use, where an unknown name has to stay unknown.
-- Returns class, stats -- or nil, a reason listing some of what there is.
function ItemRegistry.MatchNames()
	build()
	local names = {}
	for class, stats in pairs(statsByClass) do
		names[class] = class
		local display = type(stats) == "table" and stats.name
		if type(display) == "string" and display ~= "" and names[display] == nil then
			names[display] = class
		end
	end
	return names
end

function ItemRegistry.Find(query)
	local class, stats = ItemRegistry.Resolve(query)
	if class then return class, stats end
	if type(query) ~= "string" or query == "" then return nil, "expected an item or weapon name" end
	local names = ItemRegistry.MatchNames()
	local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
	local match, why = Config.Match(query, names, "item or weapon")
	if not match then return nil, why end
	return names[match], statsByClass[names[match]]
end

function ItemRegistry.Stats(name)
	local _, s = ItemRegistry.Resolve(name)
	return s
end

function ItemRegistry.Class(name)
	local class = ItemRegistry.Resolve(name)
	return class
end

-- The knife that name is (sv_melee_knife's, a player's own), or the first of
-- the usual ones where it is not installed. nil: neither, or no name -- the
-- built-in one.
function ItemRegistry.KnifeClass(name)
	name = tostring(name or "")
	if name == "" then return nil end
	return ItemRegistry.Class(name) or ItemRegistry.Class("Bayonet") or ItemRegistry.Class("Knife")
end

-- THE BLADE IN YOUR HANDS: `name`'s class if it is a melee weapon with
-- something to hold (not bare hands), which the quick melee then swings. nil:
-- a gun, a grenade, nothing.
function ItemRegistry.BladeOf(name)
	local class, stats = ItemRegistry.Resolve(name)
	if not class or type(stats) ~= "table" or stats.slot ~= "melee" or stats.throwable ~= nil then return nil end
	if ItemRegistry.Hidden(class) or not ItemRegistry.HeldModel(class) then return nil end
	return class
end

--=====================================================================
-- BEHAVIOUR
--=====================================================================
-- An item's behaviour lives on the definition in two tables, split by which
-- VM is allowed to run them:
--
--   server = { OnUse = function(plr, item, ctx) ... end, ... }
--   client = { OnUseStart = ..., OnRender = ..., ... }
--
-- The split is the contract, not a suggestion. The server table is the only
-- thing that may change the world -- health, inventory, anything another
-- player can observe -- and the client table is prediction and presentation.
-- An item that heals from its client hook heals nobody, and one that tries is
-- easier to spot when the tables say which side it is on.
--
-- Both are optional at every level: no table, no hook, not a function -- all
-- three answer nil, so a caller never has to write the same three checks.

local function hookOf(stats, side, name)
	if type(stats) ~= "table" then return nil end
	local tbl = stats[side]
	if type(tbl) ~= "table" then return nil end
	local fn = tbl[name]
	return type(fn) == "function" and fn or nil
end

function ItemRegistry.ServerHook(stats, name)
	return hookOf(stats, "server", name)
end

function ItemRegistry.ClientHook(stats, name)
	return hookOf(stats, "client", name)
end

-- What the item DOES when you press the trigger.
--
--   "fire"  a weapon: it has a rate of fire and goes through the shot path
--   "throw" a grenade (`throwable = { ... }`): pin out on the press, thrown
--           on the release (Player/Throwables, GrenadeServer)
--   "use"   anything else that declares a use: an apple, a torch, a medkit
--   nil     inert -- carried and drawn, and the trigger does nothing
--
-- Derived rather than declared, so an item author states the numbers they
-- actually have and never has to keep a `kind` field in step with them. An
-- explicit `kind` still wins, for the one item that is both.
function ItemRegistry.Action(stats)
	if type(stats) ~= "table" then return nil end
	if type(stats.throwable) == "table" then return "throw" end
	if stats.kind == "weapon" then return "fire" end
	if type(stats.fireRate) == "number" then return "fire" end
	if type(stats.useTime) == "number" or ItemRegistry.ServerHook(stats, "OnUse") then
		return "use"
	end
	return nil
end

-- The visual model, which lives in ReplicatedStorage.GlacierAssets (or the
-- root: the place's own) rather than in the item folder, named with the
-- canonical class.
function ItemRegistry.Model(name)
	local class, stats = ItemRegistry.Resolve(name)
	if not class then return nil end
	local m = Content.Find(class)
	if m and m:IsA("Model") then return m end
	-- A derived item looks like the one it was made from.
	if type(stats) == "table" and type(stats.derivedFrom) == "string" and stats.derivedFrom ~= class then
		return ItemRegistry.Model(stats.derivedFrom)
	end
	return nil
end

-- WHAT YOUR HANDS SHOW: the world model, unless the item names another model
-- at the ReplicatedStorage root to hold instead (`heldModel = "EntropyKit"`).
-- A workbench is carried as a packed kit, not as a table at arm's length in
-- front of the camera. The viewmodel and the puppet both ask here.
function ItemRegistry.HeldModel(name)
	local _, stats = ItemRegistry.Resolve(name)
	if type(stats) == "table" and type(stats.heldModel) == "string" then
		local m = Content.Find(stats.heldModel)
		if m and m:IsA("Model") then return m end
	end
	return ItemRegistry.Model(name)
end

-- THE PART OF A HELD MODEL THE HAND CLOSES ON (GlacierModules/HandlePart):
-- ask this, never "its first part", which on a client is any of them.
ItemRegistry.HandleOf = HandlePart.Of

-- HELD LIKE ANOTHER: the weapon whose first-person hold an item borrows --
-- its viewmodel animations and the way its hand closes on it. An item says
-- so with `holdLike = "Knife"` (the Pipe Club does: it swings the Knife's
-- animations). One with no viewmodel animations of its own falls back to
-- `fallback` (cl_holdlike): without it the arms hang at your sides in the
-- plain idle and whatever is in the hand is below the screen.
function ItemRegistry.HoldLike(name, fallback)
	local class, stats = ItemRegistry.Resolve(name)
	if not class or type(stats) ~= "table" then return nil end
	local ref = stats.holdLike
	if ref == nil and stats.viewmodelAnims == nil then ref = fallback end
	if type(ref) ~= "string" or ref == "" then return nil end
	local refClass = ItemRegistry.Class(ref)
	if not refClass or refClass == class then return nil end
	return refClass
end

-- The reference's hold, read off its model once: its handle part's name,
-- and how far the whole model runs along each axis of its grip (the fist)
-- -- which way the blade goes, and how much is behind the hand.
local holdCache = setmetatable({}, { __mode = "k" })
local function holdOf(refClass)
	local template = ItemRegistry.HeldModel(refClass)
	if not template then return nil end
	local cached = holdCache[template]
	if cached ~= nil then return cached or nil end
	local handle = HandlePart.Of(template)
	local att = handle and handle:FindFirstChild("GripAttachment")
	if not (att and att:IsA("Attachment")) then
		holdCache[template] = false
		return nil
	end
	local grip = handle.CFrame * att.CFrame
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, part in ipairs(template:GetDescendants()) do
		if part:IsA("BasePart") then
			local cf = grip:ToObjectSpace(part.CFrame)
			local h = part.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local c = cf * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)
						lo, hi = lo:Min(c), hi:Max(c)
					end
				end
			end
		end
	end
	local hold = { handleName = handle.Name, lo = lo, hi = hi }
	holdCache[template] = hold
	return hold
end

local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local function comp(v, i) return i == 1 and v.X or (i == 2 and v.Y or v.Z) end
-- Axis indices longest first.
local function byLength(size)
	local order = { 1, 2, 3 }
	table.sort(order, function(a, b) return comp(size, a) > comp(size, b) end)
	return order
end

-- The item's box held as the reference is: its longest side along the
-- reference's longest (the blade, out of the fist the same way), its second
-- along the reference's second, and the hand as far along it, in proportion,
-- as the reference's hand is along its own -- or where the item says it
-- closes: `at` (its holdAt), a point in the handle's own space.
local function heldLike(handle, hold, at)
	local refSize = hold.hi - hold.lo
	local refOrder = byLength(refSize)
	local k, m = refOrder[1], refOrder[2]
	local hiK, loK = comp(hold.hi, k), comp(hold.lo, k)
	local s = (hiK >= -loK) and 1 or -1               -- the blade's side of the fist
	local behind = (s > 0) and -loK or hiK            -- how much is behind the hand
	local total = math.max(hiK - loK, 1e-3)

	local size = handle.Size
	local order = byLength(size)
	local j, n = order[1], order[2]
	local length = comp(size, j)

	-- The grip point, in the handle's space: centred across, and along the
	-- length at the reference's proportion from the back end (-j).
	local along = -length / 2 + length * math.clamp(behind / total, 0, 1)
	local p = at or AXES[j] * along

	-- The grip frame's axes, in the handle's space: grip k is the item's
	-- +j times s (the blade side), grip m the item's +n, the third by the
	-- right-hand rule.
	local cols = {}
	cols[k] = AXES[j] * s
	cols[m] = AXES[n]
	if not cols[1] then cols[1] = cols[2]:Cross(cols[3])
	elseif not cols[2] then cols[2] = cols[3]:Cross(cols[1])
	else cols[3] = cols[1]:Cross(cols[2]) end
	return CFrame.fromMatrix(p, cols[1], cols[2], cols[3])
end

-- AS BUILT, WITH NOTHING ANIMATING IT: a clone of a gun for a body -- in
-- someone's hands (a body plays only the ARMS of a gun's animations), on a
-- back or a hip, in an NPC's hands. A gun's moving pieces (its mag, slide,
-- bolt) hang on Motor6Ds, and with no animation a Motor6D puts its part at
-- C0 * C1:Inverse() from the other -- which on many models is not where the
-- piece was built: the animations carry it there, so the first-person gun
-- (always animated) looks right while every other copy has pieces missing
-- or out of place. So every joint inside the model is set to rest where its
-- parts were built -- exactly as Studio shows the model:
--   * a Motor6D, Weld, ManualWeld or Snap: its C0 from the parts' places
--     now (C1 kept);
--   * a WeldConstraint: made again, so it holds them as they are now, not
--     at an offset it kept from before;
--   * a joint reaching OUTSIDE the model -- to a part of whatever it was
--     copied from (a rig in the workspace, the pack in ServerStorage) -- is
--     cut: on the server it pinned a piece across the map, or held it to
--     nothing so it fell away, while your own screen (which can't see
--     ServerStorage) had it right. HoldTogether then welds that piece to
--     the gun where it was built. Said once per model in the output.
-- Before anything moves them: on a fresh clone, before HoldTogether.
-- Returns the joints cut (their descriptions).
local outsideWarned = {}
function ItemRegistry.RestAsBuilt(model)
	local cut = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			local p0, p1 = d.Part0, d.Part1
			local in0 = p0 ~= nil and p0:IsDescendantOf(model)
			local in1 = p1 ~= nil and p1:IsDescendantOf(model)
			if (p0 and not in0) or (p1 and not in1) then
				table.insert(cut, ("%s (%s: %s to %s)"):format(d.Name, d.ClassName,
					p0 and p0:GetFullName() or "nothing", p1 and p1:GetFullName() or "nothing"))
				d:Destroy()
			elseif in0 and in1 then
				if d:IsA("WeldConstraint") then
					if d.Enabled then
						local w = Instance.new("WeldConstraint")
						w.Name = d.Name
						w.Part0 = p0
						w.Part1 = p1
						w.Parent = d.Parent
						d:Destroy()
					end
				else
					d.C0 = p0.CFrame:ToObjectSpace(p1.CFrame) * d.C1
					if d:IsA("Motor6D") then d.Transform = CFrame.identity end
				end
			end
		end
	end
	if #cut > 0 and not outsideWarned[model.Name] then
		outsideWarned[model.Name] = true
		warn(("[Weapons] %s: %d joint%s in its model reach outside it, to what it was copied from -- cut on the copies bodies hold and wear (each piece welded where it was built). Fix the model: Dev Tools, Weapons, 1. Make it animatable, on its own model. %s")
			:format(model.Name, #cut, #cut == 1 and "" or "s", table.concat(cut, "; ")))
	end
	return cut
end

-- DOES A BODY ANIMATE THE GUN IN ITS HANDS? A body (yours in third person,
-- everyone else's view of you, an NPC's) plays an arms-only copy of the
-- weapon's animations, and that copy still keys what hangs off the arm: the
-- grip joint and the gun's own moving pieces. First-person animations are
-- made for the viewmodel's joints, not a body's -- played there they turned
-- the gun over in the hand and threw pieces of it off (an M1911's frame
-- gone, an M14's barrel across the map). So by default a body holds the gun
-- STILL, as built, in its GripAttachment: its grip a Weld, its moving
-- pieces welded (StillPieces). A weapon with body animations of its own
-- (puppetAnims) is animated as they say; `bodyAnimatesGun = true` or false
-- on the module decides either way.
function ItemRegistry.BodyAnimatesGun(name)
	local _, stats = ItemRegistry.Resolve(name)
	if type(stats) ~= "table" then return false end
	if stats.bodyAnimatesGun ~= nil then return stats.bodyAnimatesGun == true end
	return type(stats.puppetAnims) == "table" and next(stats.puppetAnims) ~= nil
end

-- STILL: a copy's own Motor6Ds made Welds, holding the same (C0, C1). An
-- Animator moves Motor6Ds only, and matches them by their parts' names --
-- a gun's Slide or Mag is named the same on every gun -- so a copy on a
-- body is never moved by an animation meant for something else. After
-- RestAsBuilt, before HoldTogether.
function ItemRegistry.StillPieces(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") then
			local w = Instance.new("Weld")
			w.Name = d.Name
			w.Part0 = d.Part0
			w.Part1 = d.Part1
			w.C0 = d.C0
			w.C1 = d.C1
			w.Parent = d.Parent
			d:Destroy()
		end
	end
end

-- WELDED AS BUILT: every joint and constraint in a fresh copy taken out,
-- and each of its parts welded straight to `handle` where the model has it
-- -- the layout Studio, the Dev Tools preview and the Mystery Crate show
-- (they pin every part where it is stored). A copy a body holds still or
-- wears is laid out this way: whatever the model's own joints and
-- constraints say (a piece hung from something else, a constraint pulling
-- toward a rig, an offset kept from before), nothing in it can carry a piece
-- off -- the M1911's Body and the M14's Barrel were left hundreds of studs
-- away. Call it before the copy is in the world. A part stored far from the
-- handle (past FAR studs) is said once per model: then it is the model the
-- game loaded that has it there.
local FAR = 25
local farWarned = {}
function ItemRegistry.WeldAsBuilt(model, handle)
	handle = handle or HandlePart.Of(model)
	if not handle then return end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then d:Destroy() end
	end
	local base = handle.CFrame
	local far = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			if d ~= handle then
				local offset = base:ToObjectSpace(d.CFrame)
				if offset.Position.Magnitude > FAR then
					table.insert(far, ("%s %.0f studs"):format(d.Name, offset.Position.Magnitude))
				end
				local w = Instance.new("Weld")
				w.Name = "AsBuilt"
				w.Part0 = handle
				w.Part1 = d
				w.C0 = offset
				w.Parent = d
			end
		end
	end
	if #far > 0 and not farWarned[model.Name] then
		farWarned[model.Name] = true
		warn(("[Weapons] %s: in the model the game loaded, %s from its handle (%s) -- shown there on bodies. Check that model (its pack, or the published pack asset).")
			:format(model.Name, table.concat(far, ", "), handle.Name))
	end
end

-- WHAT HOLDS EACH PIECE: a report of `model`'s parts (a weapon's held model,
-- not a copy) -- what each is joined to, whether that is outside the model,
-- whether it is anchored or unseen, and how far its joint would put it from
-- where it was built. For the console's weapon_joints.
function ItemRegistry.JointReport(model, handle)
	local lines = {}
	handle = handle or HandlePart.Of(model)
	local function short(inst)
		if not inst then return "nothing" end
		if inst:IsDescendantOf(model) then return inst.Name end
		return "OUTSIDE " .. inst:GetFullName()
	end
	local joints, partCount = {}, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then partCount += 1 end
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			local p0, p1 = d.Part0, d.Part1
			local off = nil
			if d:IsA("JointInstance") and p0 and p1 then
				local at = p0.CFrame * d.C0 * d.C1:Inverse()
				off = (at.Position - p1.Position).Magnitude
			end
			table.insert(joints, { d = d, p0 = p0, p1 = p1, off = off })
		end
	end
	table.insert(lines, ("%s: held by %s; %d parts, %d joints; GripAttachment %s")
		:format(model.Name, handle and handle.Name or "nothing", partCount, #joints,
			(handle and handle:FindFirstChild("GripAttachment")) and "yes" or "no"))
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local how = {}
			for _, j in ipairs(joints) do
				if j.p0 == d or j.p1 == d then
					local other = (j.p0 == d) and j.p1 or j.p0
					local text = ("%s %s %s"):format(j.d.ClassName, j.p0 == d and "to" or "from", short(other))
					if j.off and j.p1 == d and j.off > 0.05 then text = text .. (" (puts it %.2f studs from where it was built)"):format(j.off) end
					if j.d:IsA("WeldConstraint") and not j.d.Enabled then text = text .. " (off)" end
					table.insert(how, text)
				end
			end
			local flags = {}
			if d == handle then table.insert(flags, "HELD") end
			if d.Anchored then table.insert(flags, "anchored") end
			if d.Transparency >= 0.95 then table.insert(flags, "unseen") end
			table.insert(lines, ("  %s [%s]%s: %s"):format(d.Name, d.ClassName,
				#flags > 0 and (" " .. table.concat(flags, ", ")) or "",
				#how > 0 and table.concat(how, "; ") or "NOT JOINED (welded where built by HoldTogether)"))
		end
	end
	return lines
end

-- READY TO HOLD: a clone of a model about to be jointed to a hand. A
-- Motor6D cannot move an ANCHORED part -- it stays where it is and the hand
-- moves without it -- and a model saved for the world is anchored (every
-- placeholder box is). So all of it is unanchored, and whatever is not
-- already joined to the handle comes along with it instead of falling off
-- the gun (half a pistol in an NPC's hand):
--   * the model's own joints (welds, Motor6Ds, weld constraints) are
--     followed part to part, and what they reach from the handle is held
--     already -- a slide on its Motor6D keeps moving, not pinned by a weld;
--   * each group of parts joined to each other but not to the handle (a
--     loose part is a group of one) gets ONE weld, at its root -- the part
--     no Motor6D in it moves -- so its own animated joints still work;
--   * a group joined to something outside the model (a rig's joint to the
--     mag) is left to that.
function ItemRegistry.HoldTogether(model, handle)
	local links, moved, outside = {}, {}, {}
	local function link(a, b)
		links[a] = links[a] or {}
		links[b] = links[b] or {}
		table.insert(links[a], b)
		table.insert(links[b], a)
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			local ok, p0, p1, on = pcall(function() return d.Part0, d.Part1, d.Enabled end)
			if ok and p0 and p1 and on ~= false then
				link(p0, p1)
				if d:IsA("Motor6D") then moved[p1] = true end
				if not p0:IsDescendantOf(model) then outside[p1] = true end
				if not p1:IsDescendantOf(model) then outside[p0] = true end
			end
		end
	end
	local seen = {}
	-- Everything joined to `first` inside the model: its parts, whether any
	-- is held from outside, and its root.
	local function group(first)
		local parts, fromOutside, root = {}, false, nil
		seen[first] = true
		local queue = { first }
		while #queue > 0 do
			local part = table.remove(queue)
			table.insert(parts, part)
			if outside[part] then fromOutside = true end
			if not root and not moved[part] then root = part end
			for _, other in ipairs(links[part] or {}) do
				if not seen[other] and other:IsDescendantOf(model) then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
		return parts, fromOutside, root or first
	end
	if handle then group(handle) end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if handle and not seen[d] then
				local _, fromOutside, root = group(d)
				if not fromOutside then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = handle
					weld.Part1 = root
					weld.Parent = handle
				end
			end
			d.Anchored = false
		end
	end
end

-- WHERE THE HAND HOLDS IT: the grip joint's C1 -- the point (and turn) in
-- the held model's `handle` part that sits in the fist. `armGrip` is the
-- arm's grip CFrame (its RightGripAttachment); `view` is "viewmodel" or
-- "puppet"; `fallback` is cl_holdlike, for the viewmodel.
--
--   1. a GripAttachment on the handle: real art says where it is held.
--   2. the item's `grip` (a CFrame in the handle's space, what a
--      GripAttachment would say): set it in the module, no Studio needed.
--   3. neither -- a placeholder box. The puppet holds it at its centre, as
--      always. The viewmodel holds it LIKE ANOTHER (HoldLike): as that
--      weapon is held.
--   4. nothing to hold it like: by one end, the rest out past the fist.
--
-- In the viewmodel, an item held like another also gets, as a second value,
-- that weapon's handle name, for the caller to give this handle whichever
-- of 1-3 placed it: that weapon's animations move the part of that name.
-- WHERE A BODY HOLDS IT, moved: on the module, CFrames (or Vector3s,
-- position only) in the TORSO's space (x right, y up, z back):
--
--   bodyOffset        both arms, and so the weapon in them, together
--   bodyOffsetRight   the right arm only (the weapon is in it), on top
--   bodyOffsetLeft    the left arm only, on top
--
-- Each arm is moved by its own, then bodyOffset under it. To leave an arm
-- where its animation has it, leave bodyOffset unset and give only the other
-- arm its own.
--
-- For a weapon whose first-person animations hold it where a body's arms
-- should not be. Bodies only -- your own in third person, everyone else's
-- view of you, an NPC's; the viewmodel never. The server puts each arm's on
-- the held model (BodyOffsetRight / BodyOffsetLeft attributes) and every
-- client's LookPose moves that shoulder by it. A live override (the
-- console's weapon_bodyoffset[_left|_right], on the server) wins while it
-- runs.
local bodyOverrides = {}   -- [class] = { both, left, right } (false: explicitly none)
local BODY_FIELD = { both = "bodyOffset", left = "bodyOffsetLeft", right = "bodyOffsetRight" }
ItemRegistry.BODY_FIELD = BODY_FIELD

local function asOffset(o)
	if typeof(o) == "CFrame" then return o end
	if typeof(o) == "Vector3" then return CFrame.new(o) end
	return nil
end

-- One of them ("both", "left", "right") as set -- override, else module --
-- or nil where it is not set.
function ItemRegistry.BodyOffsetPart(name, part)
	part = BODY_FIELD[part] and part or "both"
	local class, stats = ItemRegistry.Resolve(name)
	local over = class and bodyOverrides[class]
	if over and over[part] ~= nil then return over[part] end
	return asOffset(type(stats) == "table" and stats[BODY_FIELD[part]] or nil)
end

-- What each arm is moved by: its own on top of bodyOffset (either unset is
-- nothing). Returns right, left.
function ItemRegistry.ArmOffsets(name)
	local both = ItemRegistry.BodyOffsetPart(name, "both") or CFrame.identity
	local right = (ItemRegistry.BodyOffsetPart(name, "right") or CFrame.identity) * both
	local left = (ItemRegistry.BodyOffsetPart(name, "left") or CFrame.identity) * both
	return right, left
end

function ItemRegistry.BodyOffset(name)
	return ItemRegistry.BodyOffsetPart(name, "both") or CFrame.identity
end

-- A live override for one part ("both" by default); nil clears that part
-- (back to the module's); part "all" clears every one.
function ItemRegistry.SetBodyOffset(name, cf, part)
	local class = ItemRegistry.Resolve(name)
	if not class then return false end
	if part == "all" then
		bodyOverrides[class] = nil
		return true
	end
	part = BODY_FIELD[part] and part or "both"
	local over = bodyOverrides[class] or {}
	over[part] = (typeof(cf) == "CFrame") and cf or nil
	bodyOverrides[class] = next(over) and over or nil
	return true
end

-- The held model told each arm's offset, for every client's LookPose.
function ItemRegistry.MarkBodyOffsets(holding, name)
	local right, left = ItemRegistry.ArmOffsets(name)
	holding:SetAttribute("BodyOffsetRight", right)
	holding:SetAttribute("BodyOffsetLeft", left)
end

local function gripBase(name, handle, armGrip, view, fallback)
	local hold = nil
	if view == "viewmodel" then
		local ref = ItemRegistry.HoldLike(name, fallback)
		hold = ref and holdOf(ref)
	end
	local rename = hold and hold.handleName or nil
	local att = handle and handle:FindFirstChild("GripAttachment")
	if att and att:IsA("Attachment") then return att.CFrame, rename end
	local _, stats = ItemRegistry.Resolve(name)
	if type(stats) == "table" and typeof(stats.grip) == "CFrame" then return stats.grip, rename end
	if view ~= "viewmodel" or not (handle and handle:IsA("BasePart")) or typeof(armGrip) ~= "CFrame" then
		return CFrame.identity
	end
	if hold then
		local at = type(stats) == "table" and typeof(stats.holdAt) == "Vector3" and stats.holdAt or nil
		return heldLike(handle, hold, at), rename
	end
	-- Out of the fist is the arm's -Y (its hand end), in the handle's space.
	local out = armGrip.Rotation:VectorToObjectSpace(Vector3.new(0, -1, 0))
	local size = handle.Size
	local extent = math.abs(out.X) * size.X + math.abs(out.Y) * size.Y + math.abs(out.Z) * size.Z
	local inset = math.min(0.4, extent * 0.25)   -- how much of it is in the fist
	return CFrame.new(-out * math.max(extent / 2 - inset, 0))
end

-- HOW A BODY'S HAND HOLDS IT, turned: `bodyGrip` on the module, a CFrame in
-- its grip's space -- the gun moved and turned by it in a body's hand (yours
-- in third person, everyone else's view of you, an NPC's), never in your
-- own first-person hands, nor on a back or a hip. For a gun the first-person
-- animations hold the right way up and a body upside down or askew:
-- CFrame.Angles(0, 0, math.rad(180)) turns it over. A live override (the
-- console's weapon_bodygrip, on the server) wins while it runs.
local bodyGrips = {}   -- [class] = CFrame (false: explicitly none)

function ItemRegistry.BodyGrip(name)
	local class, stats = ItemRegistry.Resolve(name)
	if class and bodyGrips[class] ~= nil then return bodyGrips[class] or nil end
	return asOffset(type(stats) == "table" and stats.bodyGrip or nil)
end

-- A live override; nil goes back to the module's.
function ItemRegistry.SetBodyGrip(name, cf)
	local class = ItemRegistry.Resolve(name)
	if not class then return false end
	if typeof(cf) == "CFrame" then bodyGrips[class] = cf else bodyGrips[class] = nil end
	return true
end

-- view "puppet": a body's hand (bodyGrip on top); "gear": where a body
-- wears it (its frame for a back or a hip: no bodyGrip).
local function gripFor(name, handle, armGrip, view, fallback)
	local c1, rename = gripBase(name, handle, armGrip, view, fallback)
	if view == "puppet" then
		local turn = ItemRegistry.BodyGrip(name)
		if turn then c1 = c1 * turn:Inverse() end
	end
	return c1, rename
end

-- The grip joint's C1 for `name` held in `handle` at `armGrip`, for a
-- "viewmodel" or a body ("puppet"), and the name the held part should take
-- (holdLike). (A body's bodyOffset moves the arms, not the grip: above.)
function ItemRegistry.GripFor(name, handle, armGrip, view, fallback)
	return gripFor(name, handle, armGrip, view, fallback)
end

function ItemRegistry.All()
	build()
	return statsByClass
end

-- KEPT OUT OF EVERY LIST a player picks or rolls from (the Mystery Crate,
-- random and give-all, the mod menu's weapons, the gunsmith's guns): the
-- empty-hands placeholder "Non" from the early builds (and "None"), and any
-- module with `hidden = true` -- a dev test gun, say. It still loads, and a
-- console `give` still finds it by name.
local PLACEHOLDERS = { non = true, none = true }

function ItemRegistry.Hidden(name)
	local class, stats = ItemRegistry.Resolve(name)
	class = class or name
	if type(class) == "string" and PLACEHOLDERS[string.lower(class)] then return true end
	if type(stats) ~= "table" then return false end
	if stats.hidden == true or stats.devOnly == true then return true end
	-- An upgraded or kitted copy of a hidden gun is hidden too.
	local base = ItemRegistry.BaseOf(class)
	return base ~= nil and base ~= class and PLACEHOLDERS[string.lower(base)] == true
end

-- The class a loaded definition table is (the server's damage carries the
-- table, not the name), or nil.
function ItemRegistry.ClassOf(stats)
	if type(stats) ~= "table" then return nil end
	build()
	for class, s in pairs(statsByClass) do
		if s == stats then return class end
	end
	return nil
end

-- WHAT IT WAS MADE FROM, all the way back: an upgraded gun (or one with
-- attachments) to the gun it started as. Itself for one not derived.
function ItemRegistry.BaseOf(name)
	local class, stats = ItemRegistry.Resolve(name)
	if not class then return nil end
	local seen = {}
	while type(stats) == "table" and type(stats.derivedFrom) == "string" and not seen[class] do
		seen[class] = true
		local from, fromStats = ItemRegistry.Resolve(stats.derivedFrom)
		if not from then break end
		class, stats = from, fromStats
	end
	return class
end

-- Whether a SPECIAL weapon (one made with `special = true` among its `set`:
-- the Zombies pack's Arc Pistol) was given this field as a number of its
-- own when it was made, not its gun's. Also true of a copy of one (upgraded,
-- kitted). Server.
function ItemRegistry.OwnField(name, path)
	local class = ItemRegistry.Resolve(name)
	local mod = class and moduleByClass[class]
	local json = mod and mod:GetAttribute("DeriveChanges")
	if type(json) ~= "string" then return false end
	local ok, changes = pcall(function() return HttpService:JSONDecode(json) end)
	local depth = 0
	while ok and type(changes) == "table" and depth < 9 do
		local set = changes.set
		if type(set) == "table" and set.special == true then
			for own in pairs(set) do
				if path == own or string.sub(path, 1, #own + 1) == own .. "." then return true end
			end
		end
		changes = changes.before
		depth += 1
	end
	return false
end

-- One gun, however it has been changed since: an upgraded M4A1 is still an
-- M4A1 (a wall buy sells it ammo, not a new one).
function ItemRegistry.SameFamily(a, b)
	local ba, bb = ItemRegistry.BaseOf(a), ItemRegistry.BaseOf(b)
	return ba ~= nil and ba == bb
end

-- A NEW ITEM FROM AN OLD ONE (server): a copy of `base`'s module named
-- `class`, beside it, with `changes` (see DERIVED ITEMS above) -- an
-- upgraded gun, say. It replicates, so every client loads the same copy.
-- Returns the class (at once, if it is there already), or nil and why.
-- Told of every copy Derive makes (server): fn(class, baseClass). The
-- weapon tuning server scales a mode's balance onto upgraded and kitted
-- copies by it.
ItemRegistry.DerivedHooks = {}

function ItemRegistry.Derive(base, class, changes)
	if RunService:IsClient() then return nil, "Derive is server-only" end
	if type(class) ~= "string" or class == "" then return nil, "no name for it" end
	build()
	if statsByClass[class] then return class end
	local baseClass = ItemRegistry.Resolve(base)
	local mod = baseClass and moduleByClass[baseClass]
	if not mod or not mod.Parent then return nil, ("there is no item called %s"):format(tostring(base)) end
	-- Made from one that was made too: its changes go first (`before`), as
	-- the copy is loaded from the same module source as it was.
	changes = table.clone(type(changes) == "table" and changes or {})
	local prior = mod:GetAttribute("DeriveChanges")
	if type(prior) == "string" and prior ~= "" then
		local okPrior, decoded = pcall(function() return HttpService:JSONDecode(prior) end)
		if okPrior and type(decoded) == "table" then changes.before = decoded end
	end
	local okJson, json = pcall(function() return HttpService:JSONEncode(changes) end)
	if not okJson then return nil, "its changes are not plain data" end
	local copy = mod:Clone()
	copy.Name = class
	copy:SetAttribute("DeriveOf", baseClass)
	copy:SetAttribute("DeriveChanges", json)
	copy.Parent = mod.Parent
	ingest(copy)
	if not statsByClass[class] then return nil, "the copy did not load" end
	for _, fn in ipairs(ItemRegistry.DerivedHooks) do
		task.spawn(pcall, fn, class, baseClass)
	end
	return class
end

return ItemRegistry
