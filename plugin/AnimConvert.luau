-- ModuleScript: AnimConvert
--
-- R15 ANIMATIONS IN, R6 ONES OUT (the Anims tab): where they are fetched
-- from, where the made ones go, and putting those on Roblox. R15ToR6 does the
-- converting.
--
--   AnimConvert.IdsIn(text)            every asset id in what was pasted
--   AnimConvert.FromId(id)             { { name, source, from }, ... }, or nil, why. Yields.
--   AnimConvert.FromInstances(list)    the same from things in the place: animations,
--                                      Animation objects, and any inside what is
--                                      picked (an Animate script, a rig's own saves)
--   AnimConvert.R6Body()               the game's own R6 rig as a body, or nil
--   AnimConvert.Save(entries)          into ServerStorage.R6Animations; one Ctrl+Z
--   AnimConvert.Publish(kfs, new)      its asset id (the one it has, unless new); or
--                                      nil, why, and whether Roblox's own upload
--                                      window was opened. Yields.
--
-- Plain Lua 5.1 (the plugin's rule).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Selection = game:GetService("Selection")

local AssetKind = require(script.Parent.AssetKind)
local History = require(script.Parent.History)
local R15ToR6 = require(script.Parent.R15ToR6)

local AnimConvert = {}

AnimConvert.FOLDER = "R6Animations"
AnimConvert.FROM = "ConvertedFrom"        -- attributes on a made one: what it was made from,
AnimConvert.ID = "AnimationId"            -- and its id once it is on Roblox

local ANIMATION = 24
-- Things that hold animations rather than being one: a model, a bundle's
-- climb, death, fall, idle, jump, run, swim, walk and pose, an emote.
local HOLDS = { [10] = true, [48] = true, [49] = true, [50] = true, [51] = true, [52] = true, [53] = true, [54] = true, [55] = true, [56] = true, [61] = true }
local MOST = 60               -- animations taken from one selection

local plugin_ = nil
function AnimConvert.Init(plugin)
	plugin_ = plugin
end

function AnimConvert.IdsIn(text)
	local out, seen = {}, {}
	for digits in string.gmatch(tostring(text or ""), "%d+") do
		local n = #digits >= 5 and tonumber(digits)
		if n and not seen[n] then
			seen[n] = true
			table.insert(out, n)
		end
	end
	return out
end

local function trimmed(name)
	return (string.match(tostring(name or ""), "^%s*(.-)%s*$"))
end

-- One animation by its id, as an AnimationClip.
local function fetch(id)
	local ok, clip = pcall(function()
		return game:GetService("AnimationClipProvider"):GetAnimationClipAsync("rbxassetid://" .. id)
	end)
	if ok and clip then return clip end
	return nil, "Roblox would not give animation " .. id .. " (" .. tostring(clip) .. "). Someone else's may be private."
end

-- An Animation object's name, or its holder's where its own says nothing
-- (Animate keeps "WalkAnim" in "walk", but "Animation1" in "idle").
local function nameFor(inst)
	local name = trimmed(inst.Name)
	if string.match(name, "^Animation%d*$") and inst.Parent and inst.Parent ~= game then
		return trimmed(inst.Parent.Name) .. (string.match(name, "%d+$") and (" " .. string.match(name, "%d+$")) or "")
	end
	return name ~= "" and name or "Animation"
end

-- Every animation in these things, each once: { { name, clip } or { name, id } }.
local function found(list)
	local out, seen = {}, {}
	local function take(inst)
		if #out >= MOST or seen[inst] then return end
		seen[inst] = true
		if inst:IsA("AnimationClip") then
			table.insert(out, { name = nameFor(inst), clip = inst })
		elseif inst:IsA("Animation") then
			local id = tonumber(string.match(inst.AnimationId, "(%d+)"))
			if id and not seen[id] then
				seen[id] = true
				table.insert(out, { name = nameFor(inst), id = id })
			end
		end
	end
	for _, inst in ipairs(list) do
		take(inst)
		for _, d in ipairs(inst:GetDescendants()) do
			take(d)
			-- (What the Animation Editor saved for a rig: its AnimSaves points
			-- to them.)
			if d:IsA("ObjectValue") and d.Name == "AnimSaves" and d.Value then
				for _, s in ipairs(d.Value:GetDescendants()) do take(s) end
			end
		end
	end
	return out
end

local function fetched(list)
	local out, why = {}, nil
	for _, a in ipairs(list) do
		if a.clip then
			table.insert(out, { name = a.name, source = a.clip, from = a.clip:GetFullName() })
		else
			local clip, err = fetch(a.id)
			if clip then
				table.insert(out, { name = a.name, source = clip, from = tostring(a.id) })
			else
				why = err
			end
		end
	end
	if #out == 0 then return nil, why end
	return out, why
end

function AnimConvert.FromId(id)
	local kind, title = AssetKind.Of(id)
	if kind == ANIMATION or kind == nil then
		local clip, err = fetch(id)
		if clip then return { { name = trimmed(title or ("Animation " .. id)), source = clip, from = tostring(id) } } end
		if kind == ANIMATION then return nil, err end
	end
	if kind and not HOLDS[kind] then
		return nil, ("%d is %s%s, not an animation."):format(id, AssetKind.Wrong(kind, "animation") or "something else", title and (' ("' .. title .. '")') or "")
	end
	local ok, got = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
	if not ok or type(got) ~= "table" then return nil, ("Roblox would not give %d (%s)."):format(id, tostring(got)) end
	local list = found(got)
	if #list == 0 then return nil, ("There is no animation in %d%s."):format(id, title and (' ("' .. title .. '")') or "") end
	if title then
		for _, a in ipairs(list) do a.name = #list == 1 and trimmed(title) or (trimmed(title) .. " " .. a.name) end
	end
	return fetched(list)
end

function AnimConvert.FromInstances(list)
	local got = found(list)
	if #got == 0 then return nil, "There is no animation in what is selected. Select an Animation, a KeyframeSequence, a CurveAnimation, or something with one inside (an Animate script, a rig)." end
	return fetched(got)
end

function AnimConvert.R6Body()
	local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
	local rig = (assets and assets:FindFirstChild("R6Rig")) or ReplicatedStorage:FindFirstChild("R6Rig")
	if not (rig and rig:IsA("Model")) then return nil end
	return (R15ToR6.BodyOf(rig, R15ToR6.StandardR6()))
end

-- `entries`: { { name, from, kfs }, ... }. One made before from the same thing
-- is replaced, and keeps its id; another's name is not taken.
function AnimConvert.Save(entries)
	return History.Record(#entries == 1 and ("R6 animation: " .. entries[1].name) or (#entries .. " R6 animations"), function()
		local folder = ServerStorage:FindFirstChild(AnimConvert.FOLDER)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = AnimConvert.FOLDER
			folder.Parent = ServerStorage
		end
		local made = {}
		for _, e in ipairs(entries) do
			for _, old in ipairs(folder:GetChildren()) do
				if old:GetAttribute(AnimConvert.FROM) == e.from then
					e.kfs:SetAttribute(AnimConvert.ID, old:GetAttribute(AnimConvert.ID))
					old.Parent = nil
				end
			end
			local name, n = e.name, 2
			while folder:FindFirstChild(name) do
				name = e.name .. " " .. n
				n = n + 1
			end
			e.kfs.Name = name
			e.kfs:SetAttribute(AnimConvert.FROM, e.from)
			e.kfs.Parent = folder
			table.insert(made, e.kfs)
		end
		Selection:Set(made)
	end)
end

-- Roblox's own window for the selection, where the plugin may not upload.
local function byHand(kfs)
	return (pcall(function()
		Selection:Set({ kfs })
		plugin_:SaveSelectedToRoblox()
	end))
end

-- An animation plays only in games of whoever owns it: a group's place, the
-- group's.
function AnimConvert.Publish(kfs, new)
	local options = { Name = string.sub(kfs.Name, 1, 50), Description = "R6, made from an R15 animation with Glacier Dev Tools" }
	local over = not new and kfs:GetAttribute(AnimConvert.ID)
	if over then
		-- (A new version takes no other option.)
		options = { UpdateTarget = over }
	elseif game.CreatorType == Enum.CreatorType.Group and game.CreatorId > 0 then
		options.CreatorId, options.CreatorType = game.CreatorId, Enum.AssetCreatorType.Group
	end
	local ok, got = pcall(function()
		return game:GetService("AssetService"):CreatePlatformContentAsync(kfs, Enum.AssetType.Animation, options)
	end)
	if ok then
		local id = tonumber(string.match(tostring(got.Uri), "(%d+)"))
		if id then
			kfs:SetAttribute(AnimConvert.ID, "rbxassetid://" .. id)
			return id
		end
		return nil, "Roblox took it but gave no id back: look in the Toolbox, under Creations > Animations."
	end
	local code = type(got) == "table" and got.Code or nil
	local said = type(got) == "table" and tostring(got.Message or got.Code) or tostring(got)
	if code == "RateLimited" then
		return nil, ("Roblox lets only so many through a minute: try again in %d seconds."):format(tonumber(got.RetryAfter) or 60)
	elseif code == "PermissionDenied" or code == "ContentRejected" or code == "TooLarge" or code == "UploadFailed" then
		return nil, "Roblox did not take it: " .. said
	end
	-- Not allowed to (or an older Studio, that cannot): by hand.
	if byHand(kfs) then
		return nil, "Studio does not let plugins upload yet, so its own upload window is open: publish it there, as an Animation. To have this button do it, turn on \"Allow Local Plugins To Create Assets\" in Studio's settings.", true
	end
	return nil, "It could not be uploaded (" .. said .. "). Right-click it in the Explorer > Save to Roblox."
end

return AnimConvert
