-- ModuleScript: Backdrop
-- A BLACK ROOM round a scene Dev Tools builds in the world -- the shot
-- test's range, a weapon's muzzle placing, a prop's collision editing --
-- so whatever is looked at stands out against black, from any side. Six
-- walls of black Neon (pure black, unlit), casting no shadows so the light
-- still reaches in, and locked so a stray click doesn't pick one up.

local Backdrop = {}

-- The room, as a Folder in `parent`: from `lo` to `hi` (Vector3 corners).
function Backdrop.Room(parent, lo, hi)
	local folder = Instance.new("Folder")
	folder.Name = "Backdrop"
	folder.Archivable = false
	local mid = (lo + hi) / 2
	local size = hi - lo
	local function wall(name, cf, s)
		local w = Instance.new("Part")
		w.Name = name
		w.Anchored = true
		w.Locked = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.CastShadow = false
		w.Material = Enum.Material.Neon
		w.Color = Color3.new(0, 0, 0)
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
		w.Size = s
		w.CFrame = cf
		w.Parent = folder
	end
	wall("Back", CFrame.new(mid.X, mid.Y, lo.Z), Vector3.new(size.X, size.Y, 1))
	wall("Front", CFrame.new(mid.X, mid.Y, hi.Z), Vector3.new(size.X, size.Y, 1))
	wall("Left", CFrame.new(lo.X, mid.Y, mid.Z), Vector3.new(1, size.Y, size.Z))
	wall("Right", CFrame.new(hi.X, mid.Y, mid.Z), Vector3.new(1, size.Y, size.Z))
	wall("Ceiling", CFrame.new(mid.X, hi.Y, mid.Z), Vector3.new(size.X, 1, size.Z))
	wall("Ground", CFrame.new(mid.X, lo.Y, mid.Z), Vector3.new(size.X, 1, size.Z))
	folder.Parent = parent
	return folder
end

-- A room round `center` with every wall `reach` studs off: big enough for a
-- camera framing something of that size.
function Backdrop.Around(parent, center, reach)
	local r = Vector3.one * math.max(reach, 20)
	return Backdrop.Room(parent, center - r, center + r)
end

return Backdrop
