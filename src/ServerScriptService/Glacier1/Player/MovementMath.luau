-- ModuleScript: MovementMath
local MovementMath = {}

-- accelScale: the speed the push is scaled by. Quake and GoldSrc use the
-- target speed itself (the default); CS:GO uses max(250 units, target) so a
-- crouch or a walk reaches its lower top speed as fast as a run does.
function MovementMath.QuakeGroundAccelerate(currentVelocity, wishDir, targetSpeed, accel, deltaTime, accelScale)
	local currentSpeed = currentVelocity:Dot(wishDir)
	local addSpeed = targetSpeed - currentSpeed
	if addSpeed <= 0 then return currentVelocity end
	local accelSpeed = math.min(accel * deltaTime * (accelScale or targetSpeed), addSpeed)
	return currentVelocity + (wishDir * accelSpeed)
end

function MovementMath.QuakeAirAccelerate(currentVelocity, wishDir, wishSpeed, accel, deltaTime, airCap)
	local capped = math.min(wishSpeed, airCap)
	local currentSpeed = currentVelocity:Dot(wishDir)
	local addSpeed = capped - currentSpeed
	if addSpeed <= 0 then return currentVelocity end
	local accelSpeed = math.min(accel * wishSpeed * deltaTime, addSpeed)  -- full wishSpeed
	return currentVelocity + (wishDir * accelSpeed)
end

function MovementMath.ClipVelocity(inVel, normal, overbounce)
	local backoff = inVel:Dot(normal)
	if backoff >= 0 then return inVel end
	return inVel - (normal * backoff * overbounce)
end

return MovementMath