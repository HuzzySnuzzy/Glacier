-- ModuleScript: ReplicatedStorage.GlacierModules.WeaponScope
-- A weapon's `scope` settings, filled in (docs/BULLETS.md, Scopes). Shared:
-- the client zooms and draws by them (Player/Scope), the server rolls the
-- same spread by them (WeaponServer).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local WeaponScope = {}

-- AIMING DOWN THE SIGHTS: a gun with no scope of its own aims with alt fire
-- (sv_ads, on as shipped), and its module may say how --
--
--   ads = {
--       zoom = 56,            -- field of view aimed (default: 0.85 of yours)
--       sensitivity = 0.8,    -- look speed aimed, times this
--       spread = 0,           -- the gun's standing spread (and firing bloom)
--                             -- aimed, times this: 0, on the sights
--       moveSpread = 1,       -- the spread moving and jumping adds, aimed, times this
--       hipSpread = 1,        -- inaccuracy from the hip, times this
--       moveSpeed = 0.5,      -- your speed aimed, times this (default:
--                             -- sv_ads_movespeed)
--       time = 0.2,           -- seconds to aim in (out is a third quicker)
--       offset = Vector3/CFrame, -- the viewmodel's place aimed, on top of its
--                             -- own (camera space); in place of the sight below
--       sight = "AimAttachment", -- what on the gun to line up with the middle
--                             -- of the view (an attachment or a part)
--       distance = 1.1,       -- studs from the eye the sight comes to (as
--                             -- far off as at the hip, when left out; an
--                             -- optic's eyeRelief, 1.1 if it has none)
--   }
--
-- With sv_ads 0 only the guns that have `ads` do. ads = false: never, in any
-- mode. An Aim animation on the viewmodel (viewmodelAnims.Aim) plays
-- once going in and holds its last frame, and runs backwards coming out;
-- with none, the gun is brought to the middle of the view by its sight
-- (Player/Visuals). It is a scope without a picture: Player/Scope zooms,
-- slows the mouse and hides the crosshair the same way.
local function isGun(stats)
	if type(stats.throwable) == "table" or stats.shield ~= nil or stats.slot == "melee" then return false end
	if (tonumber(stats.range) or 500) < 20 then return false end   -- fists: they reach, not aim (CrosshairFor)
	return stats.kind == "weapon" or type(stats.fireRate) == "number"
end

local function moveSpeedOf(spec)
	return math.clamp(tonumber(spec.moveSpeed) or tonumber(Config.Values.sv_ads_movespeed) or 1, 0.05, 2)
end

local function adsOf(stats)
	local ads = stats.ads
	if ads == false or stats.scope == false then return nil end
	if type(ads) ~= "table" then
		if not (Config.Values.sv_ads == true and isGun(stats)) then return nil end
		ads = {}
	end
	local yours = tonumber(Config.Values.fov) or 70
	local offset = ads.offset
	if typeof(offset) == "Vector3" then offset = CFrame.new(offset) end
	return {
		ads = true,
		levels = { math.clamp(tonumber(ads.zoom) or yours * 0.85, 1, 120) },
		overlay = false,
		image = nil,
		sideBars = false,
		scale = 1,
		sensitivity = math.clamp(tonumber(ads.sensitivity) or 0.8, 0.05, 2),
		spread = math.max(tonumber(ads.spread) or 0, 0),
		moveSpread = math.max(tonumber(ads.moveSpread) or 1, 0),
		hipSpread = math.max(tonumber(ads.hipSpread) or 1, 0),
		moveSpeed = moveSpeedOf(ads),
		time = math.clamp(tonumber(ads.time) or 0.2, 0, 2),
		unscopeOnFire = false,
		hideViewmodel = false,
		offset = typeof(offset) == "CFrame" and offset or nil,
		sight = type(ads.sight) == "string" and ads.sight or nil,
		distance = tonumber(ads.distance) and math.clamp(tonumber(ads.distance), 0.2, 6) or nil,
		-- An optic on it (Gunsmith): aimed by its sight, never by an Aim
		-- animation, which knows nothing of the optic.
		useSight = ads.useSight == true,
	}
end

-- { levels = { fov, ... }, overlay, image, sideBars, sensitivity, spread,
-- hipSpread, time, unscopeOnFire, hideViewmodel }, or nil when the weapon
-- has none. sideBars: the overlay blacks out the screen beyond its square
-- (true, the default) or leaves the world showing there (false).
function WeaponScope.Of(stats)
	if type(stats) ~= "table" then return nil end
	local sc = stats.scope
	if type(sc) ~= "table" then return adsOf(stats) end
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
		moveSpeed = moveSpeedOf(sc),
		time = math.clamp(tonumber(sc.time) or 0.15, 0, 2),
		unscopeOnFire = sc.unscopeOnFire == true,
		hideViewmodel = (sc.hideViewmodel == nil and overlay) or sc.hideViewmodel == true,
	}
end

-- The spread multiplier for a shot: `scoped` (in, and settled) or not. An
-- aimed shot's spread is worked out by Recoil.inaccuracy itself (Aimed).
-- A scope's shot is also times weapon_spread_ads_scale (0.5), as an aimed
-- one is (Recoil.inaccuracy), both sides reading the same replicated value.
function WeaponScope.AdsSpreadScale()
	local v = tonumber(Config.Values.weapon_spread_ads_scale)
	return (v and v >= 0) and v or 0.5
end

function WeaponScope.SpreadScale(stats, scoped)
	local sc = WeaponScope.Of(stats)
	if not sc then return 1 end
	if sc.ads and scoped then return 1 end
	return scoped and (sc.spread * WeaponScope.AdsSpreadScale()) or sc.hipSpread
end

-- The aim-down-the-sights settings for a shot that is aimed (`scoped`), for
-- Recoil.inaccuracy; nil for a hip shot or a real scope.
function WeaponScope.Aimed(stats, scoped)
	if not scoped then return nil end
	local sc = WeaponScope.Of(stats)
	return (sc and sc.ads) and sc or nil
end

return WeaponScope
