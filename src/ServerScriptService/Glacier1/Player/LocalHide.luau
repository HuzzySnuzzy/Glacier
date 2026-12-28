-- ModuleScript: LocalHide
-- Parent: Player
--
-- HIDING WHAT A PART'S LocalTransparencyModifier DOES NOT. Your own body is
-- hidden from your own eyes in first person by setting its parts' (and
-- decals') LocalTransparencyModifier (Player/Character; a spectated body the
-- same, Player/Spectate). Effects that hang off those parts ignore it and
-- went on being drawn: a knife's trail, a gun model's particles, beams and
-- trails, a scope's SurfaceGui reticle, fire on the torso -- seen twice, once
-- on the viewmodel and once off the hidden body.
--
-- Set(effect, hidden) hides or shows one, on this screen only:
--   * Trail, Beam, ParticleEmitter: see-through (their Transparency, kept
--     and put back);
--   * Fire, Smoke, Sparkles, SurfaceGui, BillboardGui: off (Enabled; one
--     the server turns back on is turned off again on the next call).
-- Lights are left alone: they light the world, not the body, and are not
-- seen twice.

local LocalHide = {}

LocalHide.AWAY = "PutAway"      -- on a part put out of sight by its Transparency (Player/HandsFull)

local INVISIBLE = NumberSequence.new(1)
local saved = setmetatable({}, { __mode = "k" })   -- [effect] = what it had

local SEE_THROUGH = { "Trail", "Beam", "ParticleEmitter" }
local SWITCHED = { "Fire", "Smoke", "Sparkles", "LayerCollector" }

local function kindOf(inst)
	for _, c in ipairs(SEE_THROUGH) do
		if inst:IsA(c) then return "transparency" end
	end
	for _, c in ipairs(SWITCHED) do
		if inst:IsA(c) then return "enabled" end
	end
	return nil
end

-- Whether it is an effect this hides.
function LocalHide.IsEffect(inst)
	return kindOf(inst) ~= nil
end

function LocalHide.Set(inst, hidden)
	local kind = kindOf(inst)
	if kind == "transparency" then
		if hidden then
			if saved[inst] == nil then saved[inst] = inst.Transparency end
			if inst.Transparency ~= INVISIBLE then inst.Transparency = INVISIBLE end
		elseif saved[inst] ~= nil then
			inst.Transparency = saved[inst]
			saved[inst] = nil
		end
	elseif kind == "enabled" then
		if hidden then
			if inst.Enabled then
				saved[inst] = true
				inst.Enabled = false
			end
		elseif saved[inst] then
			inst.Enabled = true
			saved[inst] = nil
		end
	end
end

-- Hidden with the part it hangs from: its LocalTransparencyModifier, as set.
function LocalHide.WithPart(inst)
	local part = inst:FindFirstAncestorWhichIsA("BasePart")
	LocalHide.Set(inst, part ~= nil and (part.LocalTransparencyModifier > 0.99 or part:GetAttribute(LocalHide.AWAY) == true))
end

return LocalHide
