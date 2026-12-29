-- ModuleScript: GroundUnder
-- Parent: ReplicatedStorage.GlacierModules
--
-- THE GROUND SEEN UNDER A PLACE, for the feet of an R15 body (avi_footik, docs/R15.md): on
-- every screen (Player/FootGround), and on the server, whose hit boxes go where the bodies
-- are drawn (FootDrop). Both ask here, so both find the same.
--
--   GroundUnder.Look(x, y, z, down)   straight down from there: how high it is, which way it
--                                     faces (three numbers), what it is a part of and how
--                                     high up that is (a lift is known by it); nil: none
--
-- Bodies, drops and what else moves about by itself are no ground, nor is water, nor what
-- nobody can stand on. An unseen part is looked through: the stairs, not the ramp over them.

local Players = game:GetService("Players")

local GroundUnder = {}

local MOVES = { "NPCs", "Ragdolls", "WeaponDrops", "Grenades", "BulletFX" }
local UNSEEN = 0.95

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
params.RespectCanCollide = true
local at = -math.huge

local function refresh()
	local now = os.clock()
	if now - at < 1 and now >= at then return end
	at = now
	local skip = {}
	local camera = workspace.CurrentCamera
	if camera then table.insert(skip, camera) end
	for _, name in ipairs(MOVES) do
		local folder = workspace:FindFirstChild(name)
		if folder then table.insert(skip, folder) end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		if string.find(child.Name, "RawBody", 1, true) then table.insert(skip, child) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then table.insert(skip, plr.Character) end
	end
	params.FilterDescendantsInstances = skip
end

function GroundUnder.Look(x, y, z, down)
	refresh()
	local from, left = Vector3.new(x, y, z), down
	for _ = 1, 4 do
		local hit = workspace:Raycast(from, Vector3.new(0, -left, 0), params)
		if not hit then return nil end
		local part, normal = hit.Instance, hit.Normal
		if part.Transparency < UNSEEN then
			return hit.Position.Y, normal.X, normal.Y, normal.Z, part, part.Position.Y
		end
		left = left - (from.Y - hit.Position.Y) - 0.02
		if left <= 0 then return nil end
		from = hit.Position - Vector3.new(0, 0.02, 0)
	end
	return nil
end

return GroundUnder
