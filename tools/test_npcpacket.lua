-- What every client is told of each NPC: that no message of it is ever over
-- what Roblox carries (it drops the whole of one that is, and everybody in it
-- stands still), whatever is in their hands.
--   lua5.1 tools/test_npcpacket.lua [repo root]

local ROOT = arg and arg[1] or "."
local P = dofile(ROOT .. "/src/ReplicatedStorage/GlacierModules/NPCPacket.luau")

local failed, count = 0, 0
local function check(ok, what)
	count = count + 1
	if not ok then
		failed = failed + 1
		print("FAIL: " .. what)
	end
end

-- About what a value weighs on the way, the kinds of it NPCs are told of.
local BODY, FRAME = {}, {}
local function weigh(v)
	if v == BODY then return 6 end
	if v == FRAME then return 19 end
	if type(v) == "number" then return 9 end
	if type(v) == "string" then return 2 + #v end
	local n = 2
	for k, each in pairs(v) do
		n = n + weigh(each)
		if type(k) == "string" then n = n + 2 + #k end
	end
	return n
end

local POSES = { "Idle", "Walk", "Sprint", "Jump", "Fall", "Swim", "CrouchIdle", "CrouchWalk", "IdleConfused", "Prone", "ProneMove", "Downed" }

-- HOW IT WAS: seven to a message, field names, the gun's name in each. Seven
-- is every bot in a team match of one player.
local function before(weapon)
	local batch = {}
	for i = 1, 7 do
		batch[i] = { P = BODY, T = 1, CFRAME = FRAME, FEET = 3, LOOK_PITCH = 0, ANIM = "Walk", ANIM_SPEED = 1, WEAPON = weapon }
	end
	return weigh(batch)
end
check(before("") <= P.LIMIT, "empty hands went through: " .. before(""))
check(before("M4A1@RedDot+Foregrip#Tiger") > P.LIMIT, "a gun with things on it did not: " .. before("M4A1@RedDot+Foregrip#Tiger"))

-- AND NOW: any number of them, in any pose.
for n = 0, 60 do
	local packets, want = {}, {}
	for i = 1, n do packets[i] = P.Make(BODY, FRAME, 3, 0, POSES[(i * 5 + n) % #POSES + 1], 1.5) end
	local out, sent = 0, 0
	P.Send(packets, function(batch)
		sent = sent + 1
		check(#batch > 0 and weigh(batch) + 9 <= P.MOST and P.MOST < P.LIMIT, n .. " of them: a message of " .. weigh(batch) + 9)
		for _, packet in ipairs(batch) do
			out = out + 1
			want[out] = packet
		end
	end)
	check(out == n, n .. " of them: " .. out .. " told")
	for i = 1, n do check(want[i] == packets[i], n .. " of them: each once, in order") end
	check(sent <= math.ceil(n / 9), n .. " of them took " .. sent .. " messages")
end

-- What goes in comes out.
local a, b, c, d, e, f = P.Read(P.Make(BODY, FRAME, 2.9, -12, "Sprint", 0.7))
check(a == BODY and b == FRAME and c == 2.9 and d == -12 and e == "Sprint" and f == 0.7, "read as it was made")
a, b = P.Read(P.Make(nil, FRAME, 2.9, -12, "Sprint", 0.7))
check(a == nil and b == FRAME, "a body that is not here yet: nothing, and no error")
check(P.Read(nil) == nil and P.Read("x") == nil, "nonsense is nothing")
a, b, c, d, e, f = P.Read(P.Make(BODY, FRAME))
check(c == 0 and d == 0 and e == "Idle" and f == 1, "left out: standing")

-- Nobody puts the gun back in.
for line in io.lines(ROOT .. "/src/ServerScriptService/Glacier1/NPCServer.server.luau") do
	if string.find(line, "NPCSync:Fire", 1, true) then
		check(string.find(line, "API.Packet.Send", 1, true) ~= nil, "every message goes through NPCPacket.Send: " .. line)
	end
end

print(("%d checks, %d failed"):format(count, failed))
os.exit(failed == 0 and 0 or 1)
