-- ModuleScript: Content
--
-- WHERE CONTENT LIVES in ReplicatedStorage, so its top stays short:
--
--   GlacierContent/   folders of content: the build's Camos, GlacierItems
--                     and DefaultRegion, and what packs install at boot --
--                     Weapons, Attachments, Items, Vehicles, PackSystems,
--                     PackSounds, PackAmmo, PackArmorSets,
--                     PackCommandModules -- and PowerGrids
--   GlacierAssets/    models found by name: each weapon's and item's world
--                     model (named after its class), R6Rig, Body, viewmodel,
--                     a pack's Assets, the dev nade
--
-- A folder or model of that name at the ReplicatedStorage root is still
-- found, after these: the place's own, put there in Studio, keeps working.
-- (Plain Lua 5.1 syntax.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = {
	FOLDER = "GlacierContent",
	ASSETS = "GlacierAssets",
}

local function top(name, create)
	local f = ReplicatedStorage:FindFirstChild(name)
	if not f and create and RunService:IsServer() then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = ReplicatedStorage
	end
	return f
end

-- GlacierContent itself (made on the server when asked to).
function Content.Root(create)
	return top(Content.FOLDER, create)
end

-- GlacierAssets itself.
function Content.AssetsFolder(create)
	return top(Content.ASSETS, create)
end

-- A content folder by name: GlacierContent's, else one at the root (the
-- place's own). nil when there is none yet.
function Content.Folder(name)
	local root = ReplicatedStorage:FindFirstChild(Content.FOLDER)
	local f = root and root:FindFirstChild(name)
	if f then return f end
	return ReplicatedStorage:FindFirstChild(name)
end

-- Every folder of that name there is (GlacierContent's, then the root's):
-- for what reads content from both.
function Content.Folders(name)
	local out = {}
	local root = ReplicatedStorage:FindFirstChild(Content.FOLDER)
	local f = root and root:FindFirstChild(name)
	if f then table.insert(out, f) end
	local own = ReplicatedStorage:FindFirstChild(name)
	if own and own ~= f then table.insert(out, own) end
	return out
end

-- The server's: GlacierContent's folder of that name, made if missing.
function Content.Make(name)
	local root = top(Content.FOLDER, true)
	local f = root:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
	end
	return f
end

-- A content folder, waited for (a client, before the server has made it).
function Content.WaitFolder(name, timeout)
	local f = Content.Folder(name)
	if f then return f end
	local root = ReplicatedStorage:WaitForChild(Content.FOLDER, timeout or 10)
	return root and root:WaitForChild(name, timeout or 10) or nil
end

-- A model (or anything) found by name: GlacierAssets', else the root's.
function Content.Find(name)
	if type(name) ~= "string" or name == "" then return nil end
	local assets = ReplicatedStorage:FindFirstChild(Content.ASSETS)
	return (assets and assets:FindFirstChild(name)) or ReplicatedStorage:FindFirstChild(name)
end

-- Where the server puts a model to be found by name.
function Content.PutAsset(inst)
	inst.Parent = top(Content.ASSETS, true)
	return inst
end

return Content
