-- ModuleScript: ReplicatedStorage.GlacierModules.BodyBox
--
-- ONE BODY AGAINST ANOTHER, AS BOXES: the collision box a player or an NPC
-- moves as (the RawBody, or an NPC's hull), upright and square to the world
-- like the one the movement sweeps -- never the body drawn in it. Seen from
-- above: `dx, dz` is from the other's middle to this one's, `nx, nz` how far
-- apart the two middles have to be along each axis to be just touching.
--
-- Shared by the two that ask: a player's client (Player/BodyBoxes) and the
-- NPCs' server (NPCServer). Plain Lua 5.1 (tools/test_bodyboxes.lua).

local BodyBox = {}

-- How deep it is in (below 0: how far off), the way out -- the nearest face --
-- and how much of it is behind that face, sideways.
function BodyBox.In(dx, dz, nx, nz)
	local px, pz = nx - math.abs(dx), nz - math.abs(dz)
	if px <= pz then return px, dx < 0 and -1 or 1, 0, pz end
	return pz, 0, dz < 0 and -1 or 1, px
end

-- A step (mx, mz), stopped at the other's box; one already in it goes no
-- further in, and backs out by up to `back`. One only `slip` of it would catch
-- on is not held up: it goes by, squeezed out sideways.
function BodyBox.Keep(dx, dz, mx, mz, nx, nz, back, slip)
	local depth, ox, oz, behind = BodyBox.In(dx, dz, nx, nz)
	if depth > 0 then
		local x, z = math.abs(mx), math.abs(mz)
		if behind <= slip and (ox ~= 0 and x > z or ox == 0 and z > x) then
			depth, ox, oz = behind, ox == 0 and (dx < 0 and -1 or 1) or 0, oz == 0 and (dz < 0 and -1 or 1) or 0
		end
		local out = math.max(-(mx * ox + mz * oz), 0) + math.min(depth, back)
		return mx + ox * out, mz + oz * out
	end
	if BodyBox.In(dx + mx, dz + mz, nx, nz) <= 0 then return mx, mz end
	behind = ox ~= 0 and nz - math.abs(dz + mz) or nx - math.abs(dx + mx)
	if behind <= slip then return mx, mz end
	if ox ~= 0 then return nx * ox - dx, mz end
	return mx, nz * oz - dz
end

return BodyBox
