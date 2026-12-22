-- ModuleScript: ReplicatedStorage.GlacierModules.ProjectileMotor
-- A ROCKET'S MOTOR: a projectile that leaves the tube slowly, coasts a
-- moment, then lights and drives itself up to its full speed -- the RPG-7's
-- kick out of the launcher and then the burn. Shared so the server's real
-- round (WeaponServer) and the one your screen draws (Player/Projectiles)
-- fly the same curve.
--
-- In a weapon's projectile table:
--   speed        studs/s it reaches under power (as always)
--   launchSpeed  studs/s it leaves the tube at; leave it out (or at speed or
--                more) and there is no motor: it flies at `speed` from the
--                start, as before
--   ignite       seconds it coasts before the motor lights (0.15)
--   thrust       studs/s it gains each second once lit (enough to reach
--                `speed` in 0.35 s)
--
-- The push is along the way it is flying, so a round that has dropped a
-- little while it coasted climbs away on its new line -- gravity still pulls
-- the whole time (projectile.gravity: 0 for a rocket that flies dead
-- straight once lit).

local ProjectileMotor = {}

-- The motor of a projectile table, or nil for none.
function ProjectileMotor.Of(cfg)
	if type(cfg) ~= "table" then return nil end
	local speed = tonumber(cfg.speed) or 120
	local launch = tonumber(cfg.launchSpeed)
	if not launch or launch >= speed then return nil end
	launch = math.max(launch, 0)
	local ignite = math.max(tonumber(cfg.ignite) or 0.15, 0)
	local thrust = tonumber(cfg.thrust)
	if not thrust or thrust <= 0 then thrust = (speed - launch) / 0.35 end
	return { speed = speed, launch = launch, ignite = ignite, thrust = thrust }
end

-- How fast it leaves the tube: the motor's launch speed, else its speed.
function ProjectileMotor.LaunchSpeed(cfg)
	local motor = ProjectileMotor.Of(cfg)
	if motor then return motor.launch end
	return tonumber(type(cfg) == "table" and cfg.speed) or 120
end

-- The velocity after a step of `dt` seconds that began at `age` seconds,
-- with the motor's push added (gravity is the caller's).
function ProjectileMotor.Push(motor, vel, age, dt)
	if not motor or age + dt <= motor.ignite then return vel end
	local burning = age + dt - math.max(age, motor.ignite)
	local v = vel.Magnitude
	if v >= motor.speed then return vel end
	local dir = v > 1e-4 and vel / v or Vector3.new(0, 0, -1)
	return dir * math.min(v + motor.thrust * burning, motor.speed)
end

-- Whether it is lit at `age`.
function ProjectileMotor.Lit(motor, age)
	return motor ~= nil and age >= motor.ignite
end

return ProjectileMotor
