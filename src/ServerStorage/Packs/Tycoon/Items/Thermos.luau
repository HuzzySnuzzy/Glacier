-- ModuleScript: Tycoon/Items/Thermos -- the Cold Store's flask: the ice you carry does not
-- melt at all for a while.
-- Used, it asks the mode (Gamemodes/Tycoon/Mine: Mine:use), which says how long until the
-- next. The model is made by tools/build_picks.py: put yours in its place.
local ServerScriptService = game:GetService("ServerScriptService")

-- (The server's; looked up as it is used: this file is read on every client as well.)
local function use(plr)
	local glacier = ServerScriptService:FindFirstChild("Glacier1")
	local folder = glacier and glacier:FindFirstChild("Gamemode")
	local module = folder and folder:FindFirstChild("Tycoon")
	local ok, mode = pcall(function() return module and require(module) end)
	if not ok or type(mode) ~= "table" or type(mode.UseItem) ~= "function" then return false end
	return mode.UseItem(plr, "Thermos")
end

return {
	name = "Thermos",
	slot = "utility",
	holdLike = "Knife",
	holdAt = Vector3.new(0, 0, -0.1),
	viewmodelOffset = CFrame.new(0.8, 0, 0),
	bodyGrip = CFrame.fromMatrix(Vector3.new(0, -0.22, -0.1), Vector3.new(0, 0.966, -0.259), Vector3.new(1, 0, 0), Vector3.new(0, -0.259, -0.966)),
	useTime = 0.7,
	equipTime = 0.4,
	maxPlayerSpeed = 22.73,

	viewmodelAnims = {
		Idle  = { id = "rbxassetid://116630545706868", looped = true },
		Walk  = { id = "rbxassetid://116630545706868", looped = true },
		Equip = { id = "rbxassetid://79310579214716", looped = false, priority = Enum.AnimationPriority.Action3 },
		Use   = { id = "rbxassetid://79310579214716", looped = false, priority = Enum.AnimationPriority.Action3 },
	},
	sounds = {
		Equip = { id = "rbxassetid://120927697011937", volume = 0.4 },
	},
	puppetAnims = {},

	server = { OnUse = function(plr) return use(plr) end },
}
