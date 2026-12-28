-- tools/meshworld.lua: MESHES for the movement tests. A part made of convex
-- pieces, which is how Roblox collides with a MeshPart or a union whose
-- CollisionFidelity is PreciseConvexDecomposition. Loaded by
-- tools/test_meshes.lua; plain Lua 5.1.
--
--   local Mesh = dofile("tools/meshworld.lua")(Vector3, CFrame)
--   Mesh.Add({ pieces })              a mesh, in Mesh.list
--   Mesh.Box(x, y, z, sx, sy, sz)     a piece: a box
--   Mesh.Prism(a, b, c, by)           a piece: a triangle with depth
--   Mesh.Ground(h, x0, x1, z0, z1, step, deep)   pieces: triangles over h(x, z)
--   Mesh.Cast(mesh, p, e, d)          a box of half `e` swept by `d`: when (0..1), and the normal
--   Mesh.noise                        studs a cast is out by, either way
--
-- As in Roblox a cast that begins touching a mesh does not meet it: none of
-- it, however far off the rest of it is. In a room that is one mesh, that is
-- every wall at once.

return function(V3, CF)
	local V = V3.new
	local Mesh = { list = {}, noise = 0 }
	local W = { V(1, 0, 0), V(0, 1, 0), V(0, 0, 1) }

	-- `faces`: lists of point numbers, wound either way.
	function Mesh.Piece(pts, faces)
		local mid = V(0, 0, 0)
		for _, p in ipairs(pts) do mid = mid + p / #pts end
		local q = { planes = {}, tris = {}, ax = {} }
		local axes = {}
		local function axis(a)
			if a.Magnitude < 1e-5 then return end
			a = a.Unit
			for _, b in ipairs(axes) do
				if math.abs(a:Dot(b)) > 0.999999 then return end
			end
			table.insert(axes, a)
		end
		for _, w in ipairs(W) do axis(w) end
		local edges = {}
		for _, f in ipairs(faces) do
			local n = (pts[f[2]] - pts[f[1]]):Cross(pts[f[3]] - pts[f[1]]).Unit
			if n:Dot(pts[f[1]] - mid) < 0 then n = -n end
			table.insert(q.planes, { n = n, d = n:Dot(pts[f[1]]) })
			axis(n)
			for i = 1, #f do table.insert(edges, pts[f[i % #f + 1]] - pts[f[i]]) end
			for i = 3, #f do table.insert(q.tris, { pts[f[1]], pts[f[i - 1]], pts[f[i]] }) end
		end
		for _, e in ipairs(edges) do
			for _, w in ipairs(W) do axis(e.Unit:Cross(w)) end
		end
		for i, a in ipairs(axes) do
			local lo, hi = math.huge, -math.huge
			for _, p in ipairs(pts) do
				local d = p:Dot(a)
				lo, hi = math.min(lo, d), math.max(hi, d)
			end
			q.ax[i] = { a = a, lo = lo, hi = hi }
		end
		q.lo = V(q.ax[1].lo, q.ax[2].lo, q.ax[3].lo)
		q.hi = V(q.ax[1].hi, q.ax[2].hi, q.ax[3].hi)
		return q
	end

	function Mesh.Box(cx, cy, cz, sx, sy, sz)
		local p = {}
		for _, x in ipairs({ -1, 1 }) do for _, y in ipairs({ -1, 1 }) do for _, z in ipairs({ -1, 1 }) do
			table.insert(p, V(cx + x * sx / 2, cy + y * sy / 2, cz + z * sz / 2))
		end end end
		return Mesh.Piece(p, { { 1, 2, 4, 3 }, { 5, 6, 8, 7 }, { 1, 2, 6, 5 }, { 3, 4, 8, 7 }, { 1, 3, 7, 5 }, { 2, 4, 8, 6 } })
	end

	function Mesh.Prism(a, b, c, by)
		return Mesh.Piece({ a, b, c, a + by, b + by, c + by },
			{ { 1, 2, 3 }, { 4, 5, 6 }, { 1, 2, 5, 4 }, { 2, 3, 6, 5 }, { 3, 1, 4, 6 } })
	end

	function Mesh.Ground(h, x0, x1, z0, z1, step, deep)
		local out, down = {}, V(0, -deep, 0)
		for x = x0, x1 - step, step do
			for z = z0, z1 - step, step do
				local a, b = V(x, h(x, z), z), V(x + step, h(x + step, z), z)
				local c, d = V(x + step, h(x + step, z + step), z + step), V(x, h(x, z + step), z + step)
				table.insert(out, Mesh.Prism(a, b, c, down))
				table.insert(out, Mesh.Prism(a, c, d, down))
			end
		end
		return out
	end

	function Mesh.Add(pieces)
		local lo, hi = V(1e9, 1e9, 1e9), V(-1e9, -1e9, -1e9)
		for _, q in ipairs(pieces) do
			lo = V(math.min(lo.X, q.lo.X), math.min(lo.Y, q.lo.Y), math.min(lo.Z, q.lo.Z))
			hi = V(math.max(hi.X, q.hi.X), math.max(hi.Y, q.hi.Y), math.max(hi.Z, q.hi.Z))
		end
		local m = { Name = "Mesh", Parent = true, CanCollide = true, pieces = pieces, lo = lo, hi = hi,
			Size = hi - lo, Position = (lo + hi) / 2, CFrame = CF.new((lo + hi) / 2) }
		m.IsA = function(_, k) return k == "MeshPart" or k == "BasePart" end
		m.GetAttribute = function() end
		m.GetClosestPointOnSurface = Mesh.Closest
		table.insert(Mesh.list, m)
		return m
	end

	-- Its pieces that a box from `lo` to `hi` could touch.
	local function near(m, lo, hi)
		local i = 0
		return function()
			while true do
				i = i + 1
				local q = m.pieces[i]
				if not q then return nil end
				if q.lo.X <= hi.X and q.hi.X >= lo.X and q.lo.Y <= hi.Y and q.hi.Y >= lo.Y
					and q.lo.Z <= hi.Z and q.hi.Z >= lo.Z then return q end
			end
		end
	end

	-- When a box touches one piece, and where; "in": it begins inside it.
	local EPS = 1e-6
	local function sweep(p, e, d, q)
		local ray = e.X + e.Y + e.Z == 0
		local t0, t1, normal, inside = -math.huge, math.huge, nil, true
		local function along(a, lo, hi)
			local s, v = p:Dot(a), d:Dot(a)
			if s <= lo + EPS or s >= hi - EPS then inside = false end
			if math.abs(v) < 1e-9 then return s > lo + EPS and s < hi - EPS end
			local u, w, way = (lo - s) / v, (hi - s) / v, -1
			if u > w then u, w, way = w, u, 1 end
			if u > t0 then t0, normal = u, a * way end
			t1 = math.min(t1, w)
			return t0 <= t1
		end
		if ray then
			for _, f in ipairs(q.planes) do
				if not along(f.n, -math.huge, f.d) then return nil end
			end
		else
			for _, x in ipairs(q.ax) do
				local a = x.a
				local r = math.abs(a.X) * e.X + math.abs(a.Y) * e.Y + math.abs(a.Z) * e.Z
				if not along(a, x.lo - r, x.hi + r) then return nil end
			end
		end
		if inside then return "in" end
		if t0 < -EPS or t0 > 1 then return nil end
		return math.max(t0, 0), normal
	end

	function Mesh.Cast(m, p, e, d)
		local to = p + d
		local lo = V(math.min(p.X, to.X), math.min(p.Y, to.Y), math.min(p.Z, to.Z)) - e
		local hi = V(math.max(p.X, to.X), math.max(p.Y, to.Y), math.max(p.Z, to.Z)) + e
		local best, normal = math.huge, nil
		for q in near(m, lo, hi) do
			local t, n = sweep(p, e, d, q)
			if t == "in" then return nil end
			if t and t < best then best, normal = t, n end
		end
		if not normal then return nil end
		if Mesh.noise > 0 and e.X > 0 then
			best = math.max(0, math.min(1, best + (math.random() - 0.5) * 2 * Mesh.noise / d.Magnitude))
		end
		return best, normal
	end

	-- How far a box is in any piece of any mesh, at the least.
	function Mesh.Depth(p, size)
		local h, worst = size / 2, 0
		for _, m in ipairs(Mesh.list) do
			for q in near(m, p - h, p + h) do
				local least = math.huge
				for _, x in ipairs(q.ax) do
					local a = x.a
					local r, s = math.abs(a.X) * h.X + math.abs(a.Y) * h.Y + math.abs(a.Z) * h.Z, p:Dot(a)
					least = math.min(least, s - (x.lo - r), x.hi + r - s)
				end
				worst = math.max(worst, least)
			end
		end
		return worst
	end

	-- The nearest point of a triangle (Ericson, Real-Time Collision Detection).
	local function onTriangle(p, a, b, c)
		local ab, ac, ap = b - a, c - a, p - a
		local d1, d2 = ab:Dot(ap), ac:Dot(ap)
		if d1 <= 0 and d2 <= 0 then return a end
		local d3, d4 = ab:Dot(p - b), ac:Dot(p - b)
		if d3 >= 0 and d4 <= d3 then return b end
		local vc = d1 * d4 - d3 * d2
		if vc <= 0 and d1 >= 0 and d3 <= 0 then return a + ab * (d1 / (d1 - d3)) end
		local d5, d6 = ab:Dot(p - c), ac:Dot(p - c)
		if d6 >= 0 and d5 <= d6 then return c end
		local vb = d5 * d2 - d1 * d6
		if vb <= 0 and d2 >= 0 and d6 <= 0 then return a + ac * (d2 / (d2 - d6)) end
		local va = d3 * d6 - d5 * d4
		if va <= 0 and d4 - d3 >= 0 and d5 - d6 >= 0 then
			return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
		end
		local k = 1 / (va + vb + vc)
		return a + ab * (vb * k) + ac * (vc * k)
	end
	function Mesh.Closest(m, p)
		local best, at = math.huge, nil
		for _, q in ipairs(m.pieces) do
			local gx = math.max(q.lo.X - p.X, p.X - q.hi.X, 0)
			local gy = math.max(q.lo.Y - p.Y, p.Y - q.hi.Y, 0)
			local gz = math.max(q.lo.Z - p.Z, p.Z - q.hi.Z, 0)
			if gx * gx + gy * gy + gz * gz < best then
				local inside = true
				for _, f in ipairs(q.planes) do
					if f.n:Dot(p) > f.d then inside = false break end
				end
				if inside then return p end
				for _, t in ipairs(q.tris) do
					local c = onTriangle(p, t[1], t[2], t[3])
					local far = (c - p):Dot(c - p)
					if far < best then best, at = far, c end
				end
			end
		end
		return at
	end

	return Mesh
end
