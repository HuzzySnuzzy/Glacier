-- ModuleScript: ReplicatedStorage.GlacierModules.MoveShapes
-- WHAT THE MOVEMENT WALKS ON: boxes and brushes. Meshes (MeshParts,
-- unions) and wedges lying in the map are left out of every movement query
-- -- players' (Player/Physics, HullCollision) and NPCs' -- so a player meets
-- the simple shapes the engine handles well: Parts, a prop's PlayerClip
-- brushes, a slope's flush brush (ClipBrush).
--
-- HOW: MoveShapesServer puts such parts in the collision group
-- GlacierNoMove, which the group the movement's queries ask as --
-- GlacierMovement -- does not collide with. Nothing else changes: Roblox's
-- own physics (ragdolls, shells, dropped guns, vehicles) still meets them,
-- rounds still hit them, +use still finds them.
--
-- Left as they are: anything not anchored (it moves: a vehicle, a drop), a
-- Mover's parts (a mesh door still shuts), anything with a Humanoid,
-- anything in workspace.Vehicles, a part in a collision group of its own,
-- and anything KEPT: tagged WalkMesh, on it or a model or folder above it
-- (Dev Tools, "Walk on mesh"), or with the attribute KeepCollision there.
-- A kept mesh is walked, surfed and stood in as the shape it has -- how
-- true that is, its CollisionFidelity says: PreciseConvexDecomposition for
-- anything with a doorway or a hollow in it (Box and Hull fill them in).
--
--   mv_ignoreMeshes   1   meshes and unions are left out
--   mv_ignoreWedges   1   wedges (and corner wedges) are left out -- give a
--                         ramp the "slope" tag (Dev Tools, Tag tab) to walk
--                         it on a flush brush, or brushes of its own

local PhysicsService = game:GetService("PhysicsService")

local MoveShapes = {}

MoveShapes.SKIP_GROUP = "GlacierNoMove"
MoveShapes.MOVE_GROUP = "GlacierMovement"
MoveShapes.MARK = "GlacierNoMove"   -- attribute on a part put in SKIP_GROUP here
MoveShapes.KEEP_TAG = "WalkMesh"    -- on a mesh, or what holds it: met as it is

-- CLIPS, as Source has them (MoveShapesServer, tags of the same name): a
-- part tagged PlayerOnlyClip stops players and nothing else -- NPCs walk through
-- it, rounds fly through it, the camera sees through it; one tagged NPCClip
-- stops NPCs and nothing else. Each is in a group of its own that only one
-- side's movement queries meet: players ask as MOVE_GROUP, NPCs as
-- NPC_MOVE_GROUP.
MoveShapes.NPC_MOVE_GROUP = "GlacierNPCMovement"
MoveShapes.PLAYER_CLIP_GROUP = "GlacierPlayerClip"
MoveShapes.NPC_CLIP_GROUP = "GlacierNPCClip"
-- (Not "PlayerClip": that is a prop's collision brush -- the tag Dev Tools
-- puts on them for its debug view, with the PlayerClip attribute -- which
-- stops players and NPCs alike and lets rounds through.)
MoveShapes.PLAYER_CLIP_TAG = "PlayerOnlyClip"
MoveShapes.NPC_CLIP_TAG = "NPCClip"

-- `params` (RaycastParams or OverlapParams) asking as the movement does --
-- once the server has made the groups (they replicate); before then, left
-- as they are.
local ready = false
function MoveShapes.Apply(params)
	if not ready then
		local ok, registered = pcall(function()
			return PhysicsService:IsCollisionGroupRegistered(MoveShapes.MOVE_GROUP)
		end)
		ready = ok and registered == true
	end
	if ready then
		pcall(function() params.CollisionGroup = MoveShapes.MOVE_GROUP end)
	end
	return params
end

-- The same, asking as an NPC's movement does: through player clips,
-- stopped by NPC clips (and, as a player's, not meeting meshes).
local npcReady = false
function MoveShapes.ApplyNPC(params)
	if not npcReady then
		local ok, registered = pcall(function()
			return PhysicsService:IsCollisionGroupRegistered(MoveShapes.NPC_MOVE_GROUP)
		end)
		npcReady = ok and registered == true
	end
	if npcReady then
		pcall(function() params.CollisionGroup = MoveShapes.NPC_MOVE_GROUP end)
	end
	return params
end

return MoveShapes
