-- ModuleScript: ReplicatedStorage.GlacierModules.Triggers
--
-- TRIGGERS: a Part tagged "Trigger" is a volume (its box) that runs code
-- while someone is in it -- a hazard that hurts, a door that opens as you
-- come near, a message, a sound, an ambush. Hidden when the map loads
-- (TriggerVisible keeps its look: glowing goo).
--
-- Its Behavior module's hooks (ReplicatedStorage.GlacierModules.PropBehavior):
--   server.OnEnter(ctx)  someone came in        ctx.instance   the trigger
--   server.OnStay(ctx)   each step they are in  ctx.who        a Player or an NPC's model
--                        (ctx.dt seconds)       ctx.player     the Player (nil for an NPC)
--   server.OnLeave(ctx)  they left, or died     ctx.npc        the NPC's model (nil for a player)
--                                               ctx.Glacier    the engine
--   client.OnEnter / OnStay / OnLeave           on YOUR screen, for you only: a
--                                               tint, a sound, a camera shake
--
-- Built in, by attribute (no code needed):
--   TriggerFor      "players" (default) | "npcs" | "all"
--   TriggerEnabled  false: nothing happens (a script can switch it)
--   TriggerOnce     true: the first one in sets it off, and it is spent
--   HurtPerSecond   health taken each second inside (a hazard)
--   HurtCause       what killed them, for the feed ("hazard")
--   TriggerMessage  told to a player as they come in
--   TriggerUpsideDown  who comes in is turned upside down (UpsideDown): "on" or true;
--                   "off" or false: back the right way up; "flip": the other way from
--                   how they are; "inside": upside down for as long as they are in it.
--                   Players only, that one alone, and until they die at most
--   TriggerVisible  true: keep its look in play; otherwise it is invisible
--   NeedsPower      true: does nothing while its power grid is off (Power):
--                   a laser fence, an electrified floor
--
-- Who is "in": the middle of their body (the server's view of it: the
-- puppet's root), against the trigger's own box, rotated as it is.

local Power = require(script.Parent:WaitForChild("Power"))

local Triggers = {}

Triggers.TAG = "Trigger"

-- Is `point` inside the part's box?
function Triggers.Contains(part, point)
	local p = part.CFrame:PointToObjectSpace(point)
	local h = part.Size * 0.5
	return math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z
end

function Triggers.Enabled(part)
	return part:GetAttribute("TriggerEnabled") ~= false and part:GetAttribute("TriggerSpent") ~= true
		and not Power.Blocked(part)
end

-- Does it care about this kind? ("player" | "npc")
function Triggers.For(part, kind)
	local f = part:GetAttribute("TriggerFor")
	if f == "all" then return true end
	if f == "npcs" then return kind == "npc" end
	return kind == "player"
end

return Triggers
