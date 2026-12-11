-- ModuleScript: ReplicatedStorage.WeaponScope
-- A weapon's `scope` settings, filled in (docs/BULLETS.md, Scopes). Shared:
-- the client zooms and draws by them (Player/Scope), the server rolls the
-- same spread by them (WeaponServer).

local WeaponScope = {}

-- { levels = { fov, ... }, overlay, image, sideBars, sensitivity, spread,
-- hipSpread, time, unscopeOnFire, hideViewmodel }, or nil when the weapon
-- has none. sideBars: the overlay blacks out the screen beyond its square
-- (true, the default) or leaves the world showing there (false).
function WeaponScope.Of(stats)
	local sc = type(stats) == "table" and stats.scope
	if type(sc) ~= "table" then return nil end
	local zoom = sc.zoom
	local levels = {}
	if type(zoom) == "table" then
		for _, z in ipairs(zoom) do
			if tonumber(z) then table.insert(levels, math.clamp(tonumber(z), 1, 120)) end
		end
	elseif tonumber(zoom) then
		levels = { math.clamp(tonumber(zoom), 1, 120) }
	end
	if #levels == 0 then levels = { 40 } end
	local overlay = sc.overlay == true
	return {
		levels = levels,
		overlay = overlay,
		image = type(sc.image) == "string" and sc.image ~= "" and sc.image or nil,
		sideBars = sc.sideBars ~= false,
		-- The picture's size: 1 is the screen's height (or width, if less).
		scale = math.clamp(tonumber(sc.scale) or 1, 0.2, 3),
		sensitivity = math.clamp(tonumber(sc.sensitivity) or (overlay and 0.45 or 0.7), 0.05, 2),
		spread = math.max(tonumber(sc.spread) or (overlay and 0.25 or 0.6), 0),
		hipSpread = math.max(tonumber(sc.hipSpread) or 1, 0),
		time = math.clamp(tonumber(sc.time) or 0.15, 0, 2),
		unscopeOnFire = sc.unscopeOnFire == true,
		hideViewmodel = (sc.hideViewmodel == nil and overlay) or sc.hideViewmodel == true,
	}
end

-- The spread multiplier for a shot: `scoped` (in, and settled) or not.
function WeaponScope.SpreadScale(stats, scoped)
	local sc = WeaponScope.Of(stats)
	if not sc then return 1 end
	return scoped and sc.spread or sc.hipSpread
end

return WeaponScope
