-- ModuleScript: ReplicatedStorage/GlacierModules/BodyFun
--
-- THE DEAD, FOR FUN: what a mode can turn on for every NPC that dies, on
-- every screen (Zombies' Exotic cards do: docs/CARDS.md). None of it helps
-- anybody: bodies fall, break and light up otherwise, no more.
--
--   knockback  number  how many times as hard the killing blow throws the body
--   float      true    it floats up and away instead of falling
--   shatter    true    it breaks like glass where it stood (no body left)
--   disco      true    it lights up and goes through every colour
--   confetti   true    it goes off in confetti
--   voices     number  NPCs' voices, that many times as high (1.6)
--
-- Glacier.SetBodyFun(what, value) on the server; nil or false is off. Each is
-- a workspace attribute, Fun_<what>, so every client reads the same. Bodies
-- already down stay as they were when they died. A player's own body is left
-- alone.

local BodyFun = {}

BodyFun.ALL = { "knockback", "float", "shatter", "disco", "confetti", "voices" }
local MOST = { knockback = 25, voices = 3 }

-- A value as it may be set: a number within reason, true, or nil.
function BodyFun.Clean(what, value)
	if value == nil or value == false then return nil end
	if not MOST[what] then return true end
	local n = tonumber(value)
	if not n or n ~= n or n == 1 then return nil end
	return math.clamp(n, 0, MOST[what])
end

function BodyFun.Get(what) return workspace:GetAttribute("Fun_" .. what) end

-- What is on for this body as it dies, or nil: { knockback, float, ... }.
function BodyFun.For(puppet)
	local out = nil
	for _, what in ipairs(BodyFun.ALL) do
		local v = BodyFun.Get(what)
		if v then
			out = out or {}
			out[what] = v
		end
	end
	if not out then return nil end
	local home = puppet and puppet.Parent
	if home and string.match(home.Name, "^%d+RawBody$") then return nil end
	return out
end

return BodyFun
