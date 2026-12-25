-- ModuleScript: Regions
--
-- The Regions tab's work. A region is a Configuration tagged GlacierRegion
-- with two corners (Min, Max attributes): a box of any size -- no part size
-- limit -- that the engine gives its own lighting, atmosphere, sky,
-- ambience and name (ReplicatedStorage.GlacierModules.Regions). Which settings exist is
-- read from the engine's ReplicatedStorage.GlacierModules.RegionFields, from a copy, so a
-- field added there shows up here.
--
-- Regions are made in the OPEN map's `Regions` folder (Maps tab), so they
-- are saved, exported and loaded with it; with no map open, in
-- Workspace.Regions. The engine's default region is
-- ReplicatedStorage.GlacierContent.DefaultRegion: it is under every map's regions, and its
-- empty ids are filled in here.
--
-- Lua 5.1 subset (see init.server).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local Lighting = game:GetService("Lighting")

local History = require(script.Parent.History)
local Maps = require(script.Parent.Maps)

local Regions = {}

local plugin

function Regions.Init(p)
	plugin = p
end

--=====================================================================
-- THE FIELDS
--=====================================================================

local FALLBACK = {
	TAG = "GlacierRegion", DEFAULT_ATTR = "IsDefault", FOLDER = "Regions",
	ENGINE_DEFAULT = "DefaultRegion", groups = {},
}

local CACHE_SECONDS = 2
local cache = nil
local cachedLive = false
local cachedAt = -math.huge

-- The engine's field list, and whether it was found.
function Regions.Fields()
	if cache and os.clock() - cachedAt < CACHE_SECONDS then return cache, cachedLive end
	local found = nil
	local module = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("RegionFields")
	if module and module:IsA("ModuleScript") then
		local copy = module:Clone()
		local ok, list = pcall(require, copy)
		copy:Destroy()
		if ok and type(list) == "table" and type(list.groups) == "table" then
			found = list
		elseif not ok then
			warn("[Glacier Dev Tools] RegionFields did not load: " .. tostring(list))
		end
	end
	cache = found or FALLBACK
	cachedLive = found ~= nil
	cachedAt = os.clock()
	return cache, cachedLive
end

--=====================================================================
-- WHERE THEY ARE
--=====================================================================

-- The folder new regions go in, and the open map (nil: Workspace).
function Regions.Container(create)
	local F = Regions.Fields()
	local map = Maps.Current()
	local parent = map or workspace
	local folder = parent:FindFirstChild(F.FOLDER)
	if not folder and create then
		folder = Instance.new("Folder")
		folder.Name = F.FOLDER
		folder.Parent = parent
	end
	return folder, map
end

function Regions.IsDefault(region)
	local F = Regions.Fields()
	return region:GetAttribute(F.DEFAULT_ATTR) == true
end

-- Every region in the world: defaults first, then by name.
function Regions.List()
	local F = Regions.Fields()
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(F.TAG)) do
		if inst:IsDescendantOf(workspace) then table.insert(out, inst) end
	end
	table.sort(out, function(a, b)
		local da, db = Regions.IsDefault(a), Regions.IsDefault(b)
		if da ~= db then return da end
		return a.Name < b.Name
	end)
	return out
end

function Regions.EngineDefault()
	local F = Regions.Fields()
	local contentRoot = ReplicatedStorage:FindFirstChild("GlacierContent")
	return (contentRoot and contentRoot:FindFirstChild(F.ENGINE_DEFAULT)) or ReplicatedStorage:FindFirstChild(F.ENGINE_DEFAULT)
end

function Regions.Bounds(region)
	local a, b = region:GetAttribute("Min"), region:GetAttribute("Max")
	if typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then return nil end
	return a:Min(b), a:Max(b)
end

--=====================================================================
-- MAKING AND SHAPING
--=====================================================================

-- Two picked corners as a box. Picked at the same height (two spots on a
-- floor), it is given `height` studs above them and one below.
function Regions.BoxFromCorners(a, b, height)
	local lo, hi = a:Min(b), a:Max(b)
	if hi.Y - lo.Y < 1 then
		lo = Vector3.new(lo.X, lo.Y - 1, lo.Z)
		hi = Vector3.new(hi.X, hi.Y + (height or 20), hi.Z)
	end
	return lo, hi
end

-- The world box round everything selected (parts and models), or nil.
function Regions.SelectionBox()
	local lo, hi = nil, nil
	for _, inst in ipairs(Selection:Get()) do
		local cf, size = nil, nil
		if inst:IsA("BasePart") then
			cf, size = inst.CFrame, inst.Size
		elseif inst:IsA("Model") then
			local ok, c, s = pcall(function() return inst:GetBoundingBox() end)
			if ok then cf, size = c, s end
		end
		if cf then
			local h = size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local p = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
						if lo then
							lo, hi = lo:Min(p), hi:Max(p)
						else
							lo, hi = p, p
						end
					end
				end
			end
		end
	end
	return lo, hi
end

-- A new region (lo, hi corners; or isDefault: the whole map). Returns it.
function Regions.Create(name, lo, hi, isDefault)
	local F = Regions.Fields()
	local region = nil
	local ok, err = History.Record("New region", function()
		local folder = Regions.Container(true)
		region = Instance.new("Configuration")
		if name and name ~= "" then
			region.Name = name
		elseif isDefault then
			region.Name = "Default"
		else
			region.Name = "Region"
		end
		region:SetAttribute("DisplayName", "")
		region:SetAttribute("Priority", 0)
		if isDefault then
			region:SetAttribute(F.DEFAULT_ATTR, true)
		else
			region:SetAttribute("Min", lo)
			region:SetAttribute("Max", hi)
		end
		CollectionService:AddTag(region, F.TAG)
		region.Parent = folder
	end)
	if not ok then return nil, err end
	return region
end

function Regions.SetBox(region, lo, hi)
	return History.Record("Region corners", function()
		region:SetAttribute("Min", lo:Min(hi))
		region:SetAttribute("Max", lo:Max(hi))
	end)
end

-- One setting; nil clears it (the stack below gives it then).
function Regions.Set(region, attr, value)
	return History.Record("Region " .. attr, function()
		region:SetAttribute(attr, value)
	end)
end

-- The map's default: this one, and no other in the same folder.
function Regions.MakeDefault(region, on)
	local F = Regions.Fields()
	return History.Record("Region default", function()
		if on and region.Parent then
			for _, other in ipairs(region.Parent:GetChildren()) do
				if other ~= region and other:GetAttribute(F.DEFAULT_ATTR) == true then
					other:SetAttribute(F.DEFAULT_ATTR, nil)
				end
			end
		end
		if on then
			region:SetAttribute(F.DEFAULT_ATTR, true)
		else
			region:SetAttribute(F.DEFAULT_ATTR, nil)
		end
	end)
end

function Regions.Delete(region)
	return History.Record("Delete region", function()
		region.Parent = nil
	end)
end

local function targetOf(name)
	if name == "Lighting" then return Lighting end
	if name == "Clouds" then return workspace.Terrain:FindFirstChildOfClass(name) end
	return Lighting:FindFirstChildOfClass(name)
end

-- Every field of a group set from what the place shows now: light it in
-- Studio, then capture it into the region.
function Regions.Capture(region, group)
	local obj = targetOf(group.target)
	if not obj then
		return false, (group.target == "Clouds" and "Workspace's Terrain has no " or "Lighting has no ") .. group.target .. " to capture"
	end
	return History.Record("Capture " .. group.name, function()
		for _, field in ipairs(group.fields) do
			local ok, value = pcall(function() return obj[field.prop] end)
			if ok then region:SetAttribute(field.attr, value) end
		end
	end)
end

function Regions.ClearGroup(region, group)
	return History.Record("Clear " .. group.name, function()
		for _, field in ipairs(group.fields) do region:SetAttribute(field.attr, nil) end
	end)
end

-- The engine's default region, to a file: it lives in the repo
-- (src/ReplicatedStorage/GlacierContent/DefaultRegion), so what is set here is kept by
-- saving it over that.
function Regions.ExportDefault()
	local region = Regions.EngineDefault()
	if not region then return false, "ReplicatedStorage has no DefaultRegion" end
	local before = Selection:Get()
	Selection:Set({ region })
	local ok, saved = pcall(function() return plugin:PromptSaveSelection(region.Name) end)
	Selection:Set(before)
	if not ok then return false, tostring(saved) end
	if not saved then return false, "export cancelled" end
	return true
end

-- Puts the camera where it can see the whole box.
function Regions.Focus(region)
	local lo, hi = Regions.Bounds(region)
	if not lo then return false, "a default region has no box" end
	local centre = (lo + hi) / 2
	local reach = (hi - lo).Magnitude
	local cam = workspace.CurrentCamera
	cam.CFrame = CFrame.lookAt(centre + Vector3.new(reach * 0.6, reach * 0.5, reach * 0.6), centre)
	cam.Focus = CFrame.new(centre)
	return true
end

--=====================================================================
-- PICKING CORNERS IN THE VIEWPORT
--=====================================================================

local picking = nil

function Regions.StopPick()
	if not picking then return end
	local p = picking
	picking = nil
	if p.click then p.click:Disconnect() end
	if p.deactivated then p.deactivated:Disconnect() end
	pcall(function() plugin:Deactivate() end)
	if p.onCancel and not p.finished then p.onCancel() end
end

function Regions.Picking()
	return picking ~= nil
end

-- Click `count` points on the world; onPoint(i, position) after each, and
-- onDone(points) after the last. Choosing another tool cancels (onCancel).
function Regions.StartPick(count, onPoint, onDone, onCancel)
	Regions.StopPick()
	plugin:Activate(true)
	local mouse = plugin:GetMouse()
	local points = {}
	local state = { onCancel = onCancel, finished = false }
	picking = state
	state.click = mouse.Button1Down:Connect(function()
		local hit = mouse.Hit
		if not hit then return end
		table.insert(points, hit.Position)
		if onPoint then onPoint(#points, hit.Position) end
		if #points >= count then
			state.finished = true
			Regions.StopPick()
			onDone(points)
		end
	end)
	state.deactivated = plugin.Deactivation:Connect(function()
		if picking == state then Regions.StopPick() end
	end)
end

--=====================================================================
-- TEXT <-> VALUES
--=====================================================================

local function round(n, places)
	local m = 10 ^ (places or 3)
	return math.floor(n * m + 0.5) / m
end

function Regions.Format(value)
	if value == nil then return "" end
	local t = typeof(value)
	if t == "Color3" then
		return ("%d, %d, %d"):format(math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
	elseif t == "Vector3" then
		return ("%s, %s, %s"):format(tostring(round(value.X, 2)), tostring(round(value.Y, 2)), tostring(round(value.Z, 2)))
	elseif t == "number" then
		return tostring(round(value, 3))
	end
	return tostring(value)
end

local function numbers(text)
	local out = {}
	for piece in string.gmatch(text, "[^,%s]+") do
		local n = tonumber(piece)
		if not n then return nil end
		table.insert(out, n)
	end
	return out
end

-- (true, value) -- value nil for an empty box, which clears the field --
-- or (false, why).
function Regions.Parse(kind, text)
	text = (text or ""):match("^%s*(.-)%s*$")
	if text == "" then return true, nil end
	if kind == "number" then
		local n = tonumber(text)
		if not n then return false, "a number, please" end
		return true, n
	elseif kind == "Color3" then
		local hex = text:match("^#?(%x%x%x%x%x%x)$")
		if hex then
			return true, Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
		end
		local n = numbers(text)
		if not n or #n ~= 3 then return false, "a colour: r, g, b (0-255) or #rrggbb" end
		return true, Color3.fromRGB(math.clamp(n[1], 0, 255), math.clamp(n[2], 0, 255), math.clamp(n[3], 0, 255))
	elseif kind == "Vector3" then
		local n = numbers(text)
		if not n or #n ~= 3 then return false, "a position: x, y, z" end
		return true, Vector3.new(n[1], n[2], n[3])
	elseif kind == "boolean" then
		local lower = string.lower(text)
		if lower == "true" or lower == "yes" or lower == "1" or lower == "on" then return true, true end
		if lower == "false" or lower == "no" or lower == "0" or lower == "off" then return true, false end
		return false, "true or false"
	end
	return true, text
end

return Regions
