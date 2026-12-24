-- ModuleScript: ReplicatedStorage.GlacierModules.NPCPacket
--
-- WHAT EVERY CLIENT IS TOLD OF EACH NPC, 15 times a second (NPCServer sends
-- it, Player draws it), and how many go in one message.
--
-- The messages are UNRELIABLE ones, and Roblox drops one of those WHOLE when
-- it is over 1,000 bytes: every NPC in it then stands where it was, on every
-- screen, for as long as the next ones are too big as well. So a message is
-- filled by what it weighs, not by a count, and nothing in it can grow: no
-- field names, and not the weapon -- a gun with attachments and a camo has a
-- name as long as "M1897_Trench_Gun@RedDot+Foregrip#Woodland". A client reads
-- that off the body itself (its NPCWeapon attribute).
--
--   NPCPacket.Make(puppet, cf, feet, pitch, anim, speed) -> packet
--   NPCPacket.Read(packet) -> puppet, cf, feet, pitch, anim, speed
--   NPCPacket.Weight(packet)          about how many bytes it is
--   NPCPacket.Send(packets, fire)     fire(batch) for each message's worth
--
-- (No Roblox in here: tools/test_npcpacket.lua.)

local NPCPacket = {}

NPCPacket.LIMIT = 1000   -- Roblox's own, bytes a message
NPCPacket.MOST = 750     -- ours: what a message weighs is only known nearly

-- What each kind of value takes, its type's byte with it (measured by others:
-- Roblox does not say). Rounded up.
local CFRAME, NUMBER, INSTANCE, STRING, TABLE = 20, 9, 6, 3, 3

-- The body last: a client that does not have it yet gets the rest, and nothing
-- in its place.
function NPCPacket.Make(puppet, cf, feet, pitch, anim, speed)
	return { cf, feet or 0, pitch or 0, anim or "Idle", speed or 1, puppet }
end

function NPCPacket.Read(packet)
	if type(packet) ~= "table" then return nil end
	return packet[6], packet[1], packet[2], packet[3], packet[4], packet[5]
end

function NPCPacket.Weight(packet)
	return TABLE + CFRAME + NUMBER * 3 + STRING + #tostring(packet[4]) + INSTANCE
end

function NPCPacket.Send(packets, fire)
	local batch, weight = {}, TABLE + NUMBER   -- (the list itself, and the time sent beside it)
	for _, packet in ipairs(packets) do
		local w = NPCPacket.Weight(packet)
		if #batch > 0 and weight + w > NPCPacket.MOST then
			fire(batch)
			batch, weight = {}, TABLE + NUMBER
		end
		table.insert(batch, packet)
		weight = weight + w
	end
	if #batch > 0 then fire(batch) end
end

return NPCPacket
