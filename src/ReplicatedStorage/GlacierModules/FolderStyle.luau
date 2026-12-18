-- ModuleScript: FolderStyle
--
-- FOLDER ICONS AND TINTS in the Explorer. Every Folder gets the icon for
-- what it holds -- maps, packs, weapons, sounds, modules, remotes... -- and a
-- tint for that kind, so a long Explorer reads at a glance.
--
-- Who uses it:
--   * Dev Tools (the plugin) styles the place while you edit: everything on
--     load, a folder when it is added, a folder you renamed once you click
--     off it. Plugins > Glacier: restyle folders does it all again; Glacier:
--     folder icons turns it on and off.
--   * FolderStyleServer and the client controller style the folders made
--     while a test runs (BulletFX, Ragdolls, a loaded map...). Studio only:
--     in a live game nobody sees the Explorer.
--
-- WHICH KIND a folder is, first that answers:
--   1. its GlacierFolderKind attribute, e.g. "weapons" (the kinds below);
--   2. where it sits: a pack (a folder in Packs), a map (in Maps, or tagged
--      GlacierMap / being edited);
--   3. its name (NAME_RULES);
--   4. what is in it: mostly ModuleScripts is "module", mostly Sounds
--      "sound", and so on; anything else "instance".
--
-- LEFT ALONE: a folder with GlacierNoStyle = true, and one with an icon of
-- its own that isn't one of these. TINTS_ON = false keeps the icons and
-- drops the colours.
--
-- (Plain Lua 5.1 syntax: the plugin requires it too.)

local CollectionService = game:GetService("CollectionService")

local FolderStyle = {}

FolderStyle.TINTS_ON = true

-- kind -> icon (asset id) and tint.
local KINDS = {
	instance       = { icon = 133808723355942, tint = Color3.fromRGB(170, 180, 195) },
	map            = { icon = 119176029090396, tint = Color3.fromRGB(110, 200, 120) },
	material       = { icon = 134293617919259, tint = Color3.fromRGB(200, 150, 100) },
	localscript    = { icon = 136258725941680, tint = Color3.fromRGB(120, 200, 255) },
	script         = { icon = 115067837047807, tint = Color3.fromRGB(90, 160, 255) },
	module         = { icon = 133298180316517, tint = Color3.fromRGB(150, 130, 255) },
	sound          = { icon = 127002308239862, tint = Color3.fromRGB(255, 170, 60) },
	effects        = { icon = 80237940249709,  tint = Color3.fromRGB(255, 110, 200) },
	items          = { icon = 104829590222110, tint = Color3.fromRGB(255, 215, 80) },
	weapons        = { icon = 133077049306203, tint = Color3.fromRGB(255, 120, 80) },
	npc            = { icon = 117856976930376, tint = Color3.fromRGB(230, 70, 70) },
	ui             = { icon = 88854286476381,  tint = Color3.fromRGB(80, 220, 220) },
	music          = { icon = 71172707105170,  tint = Color3.fromRGB(255, 140, 220) },
	remotefunction = { icon = 78357055410783,  tint = Color3.fromRGB(120, 230, 160) },
	remoteevent    = { icon = 81933360942978,  tint = Color3.fromRGB(250, 230, 120) },
	package        = { icon = 70664089745238,  tint = Color3.fromRGB(255, 200, 60) },
	constraint     = { icon = 88214674065434,  tint = Color3.fromRGB(100, 210, 190) },
	junk           = { icon = 95445871972980,  tint = Color3.fromRGB(130, 130, 130) },
}
FolderStyle.KINDS = KINDS

-- Our icons, to tell them from one a folder was given by hand.
local OURS = {}
local OUR_TINTS = {}
for _, k in pairs(KINDS) do
	k.uri = "rbxassetid://" .. tostring(k.icon)
	OURS[k.uri] = true
	OUR_TINTS[#OUR_TINTS + 1] = k.tint
end

-- BY NAME (lower case, Lua patterns), first rule that matches. Order
-- matters: "ModMenuFX" is effects before it is ui, "GlacierGunGear" weapons
-- before it is items.
local NAME_RULES = {
	{ "junk", { "^junk", "^trash", "^old$", "^old[_ %-]", "^unused", "^backup", "^archive", "^temp", "^deprecated", "^scrap" } },
	{ "package", { "^packs?$", "^packages?$" } },
	{ "map", { "^maps?$", "^regions?$", "^zones?$" } },
	{ "music", { "music", "song", "soundtrack" } },
	{ "sound", { "sound", "sfx", "audio" } },
	{ "remoteevent", { "^remotes?$", "^events?$", "remoteevents?$", "remotes$", "^bindables?$" } },
	{ "remotefunction", { "^functions?$", "remotefunctions?$" } },
	{ "constraint", { "constraint", "weld", "joint" } },
	{ "material", { "material", "camo", "texture", "decal", "skins?$" } },
	{ "weapons", { "weapon", "attachment", "gun", "knife", "knives" } },
	{ "npc", { "npc", "ragdoll", "bodies", "character", "enemies", "^behaviou?rs?$" } },
	{ "effects", { "fx$", "^fx", "vfx", "effect", "particle", "gore", "outline", "ballistic", "bullet",
		"shells?$", "projectile", "explosion", "debris",
		-- the engine's own markers and previews
		"^glacier.*routes$", "^glacier.*arrows$", "^glacier.*points$", "^glacier.*preview$" } },
	{ "ui", { "^ui$", "^ui[_ %-]", "gui", "hud", "^menus?$", "names$", "billboard", "scorebots" } },
	{ "items", { "^glaciercontent$", "item", "pickup", "loot", "powerup", "ammo", "food", "medical", "resource", "building",
		"engineering", "^gear$", "grenade", "throwable", "drops$" } },
	{ "script", { "^scripts?$", "^server$", "^serverscripts?$" } },
	{ "localscript", { "^localscripts?$", "^client$", "^clientscripts?$" } },
	{ "module", { "module", "system", "gamemode", "command", "devtools", "^shared$", "^lib", "util", "^hooks?$" } },
	{ "instance", { "assets$", "props?$", "vehicles?$", "builds$", "instances?$", "^models?$", "spawns?$" } },
}
FolderStyle.NAME_RULES = NAME_RULES

-- BY CONTENTS: a child's class (IsA, so subclasses count) to a kind.
local CLASS_RULES = {
	{ "ModuleScript", "module" },
	{ "LocalScript", "localscript" },
	{ "Script", "script" },
	{ "Sound", "sound" }, { "SoundGroup", "sound" }, { "SoundEffect", "sound" },
	{ "RemoteEvent", "remoteevent" }, { "UnreliableRemoteEvent", "remoteevent" }, { "BindableEvent", "remoteevent" },
	{ "RemoteFunction", "remotefunction" }, { "BindableFunction", "remotefunction" },
	{ "Constraint", "constraint" }, { "JointInstance", "constraint" }, { "WeldConstraint", "constraint" },
	{ "NoCollisionConstraint", "constraint" },
	{ "ParticleEmitter", "effects" }, { "Beam", "effects" }, { "Trail", "effects" }, { "Light", "effects" },
	{ "Fire", "effects" }, { "Smoke", "effects" }, { "Sparkles", "effects" }, { "Explosion", "effects" },
	{ "Decal", "material" }, { "SurfaceAppearance", "material" }, { "MaterialVariant", "material" },
	{ "GuiBase", "ui" },
	{ "Tool", "items" },
	{ "Animation", "instance" }, { "KeyframeSequence", "instance" },
}

local function classKind(child)
	if child:IsA("Folder") then return nil end
	for _, rule in ipairs(CLASS_RULES) do
		local ok, is = pcall(child.IsA, child, rule[1])
		if ok and is then return rule[2] end
	end
	if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then return "npc" end
	return "instance"
end

local function byContents(folder)
	local counts, total = {}, 0
	local children = folder:GetChildren()
	for i = 1, math.min(#children, 80) do
		local kind = classKind(children[i])
		if kind then
			counts[kind] = (counts[kind] or 0) + 1
			total = total + 1
		end
	end
	if total == 0 then
		-- Only folders in it: a grouping of groupings.
		if #children > 0 then return "instance" end
		return nil
	end
	local best, bestN = nil, 0
	for kind, n in pairs(counts) do
		if n > bestN then best, bestN = kind, n end
	end
	if best and bestN / total >= 0.6 then return best end
	return "instance"
end

-- What kind `folder` is, or nil (an empty folder with a name that says
-- nothing: asked again once it has something in it).
function FolderStyle.KindOf(folder)
	local forced = folder:GetAttribute("GlacierFolderKind")
	if type(forced) == "string" and KINDS[string.lower(forced)] then return string.lower(forced) end
	local parent = folder.Parent
	if parent then
		local pn = string.lower(parent.Name)
		if pn == "packs" then return "package" end
		if pn == "maps" then return "map" end
	end
	if CollectionService:HasTag(folder, "GlacierMap") or folder:GetAttribute("GlacierEditing") ~= nil then
		return "map"
	end
	local name = string.lower(folder.Name)
	for _, rule in ipairs(NAME_RULES) do
		for _, pattern in ipairs(rule[2]) do
			if string.find(name, pattern) then return rule[1] end
		end
	end
	return byContents(folder)
end

-- Whether this Studio has folder icons at all: false once a read fails, so
-- nothing is tried again.
local supported = nil

local function uriOf(content)
	if content == nil then return "" end
	if type(content) == "string" then return content end
	local ok, uri = pcall(function() return content.Uri end)
	if ok and type(uri) == "string" then return uri end
	return ""
end

local function setIcon(folder, uri)
	local ok = pcall(function() folder.ExplorerIconContent = Content.fromUri(uri) end)
	if not ok then ok = pcall(function() folder.ExplorerIconContent = uri end) end
	return ok
end

local function clearIcon(folder)
	local ok = pcall(function() folder.ExplorerIconContent = Content.none end)
	if not ok then ok = pcall(function() folder.ExplorerIconContent = "" end) end
	return ok
end

local function ourTint(c)
	for _, t in ipairs(OUR_TINTS) do
		if t == c then return true end
	end
	return false
end

-- Style one folder (its kind worked out unless given). True when something
-- changed.
function FolderStyle.Apply(folder, kind)
	if supported == false or typeof(folder) ~= "Instance" or not folder:IsA("Folder") then return false end
	if folder:GetAttribute("GlacierNoStyle") == true then return false end
	local okRead, current = pcall(function() return folder.ExplorerIconContent end)
	if not okRead then
		supported = false
		return false
	end
	supported = true
	local uri = uriOf(current)
	if uri ~= "" and not OURS[uri] then return false end   -- one of its own
	kind = kind or FolderStyle.KindOf(folder)
	local k = kind and KINDS[kind]
	if not k then return false end
	local changed = false
	if uri ~= k.uri and setIcon(folder, k.uri) then changed = true end
	local okT, tint = pcall(function() return folder.IconTint end)
	if okT then
		if FolderStyle.TINTS_ON then
			if tint ~= k.tint and pcall(function() folder.IconTint = k.tint end) then changed = true end
		elseif ourTint(tint) and pcall(function() folder.IconTint = Color3.new(0, 0, 0) end) then
			changed = true
		end
	end
	return changed
end

-- Our icon and tint off one folder (one given by hand is kept).
function FolderStyle.Clear(folder)
	if supported == false or typeof(folder) ~= "Instance" or not folder:IsA("Folder") then return false end
	local okRead, current = pcall(function() return folder.ExplorerIconContent end)
	if not okRead then
		supported = false
		return false
	end
	local changed = false
	if OURS[uriOf(current)] and clearIcon(folder) then changed = true end
	local okT, tint = pcall(function() return folder.IconTint end)
	if okT and ourTint(tint) and pcall(function() folder.IconTint = Color3.new(0, 0, 0) end) then changed = true end
	return changed
end

-- Every folder in `root` (and root itself). How many changed.
function FolderStyle.ApplyAll(root, clear)
	local n = 0
	if supported == false or typeof(root) ~= "Instance" then return 0 end
	local fn = clear and FolderStyle.Clear or FolderStyle.Apply
	if root:IsA("Folder") and fn(root) then n = n + 1 end
	for _, d in ipairs(root:GetDescendants()) do
		if supported == false then break end
		if d:IsA("Folder") and fn(d) then n = n + 1 end
	end
	return n
end

-- Folders added to `root` from now on, styled a moment after (by then what
-- goes in them is in). Returns the connection.
function FolderStyle.Watch(root, delaySeconds)
	return root.DescendantAdded:Connect(function(d)
		if supported == false or not d:IsA("Folder") then return end
		task.delay(delaySeconds or 0.5, function()
			if d.Parent then FolderStyle.Apply(d) end
		end)
	end)
end

function FolderStyle.Supported()
	return supported
end

return FolderStyle
