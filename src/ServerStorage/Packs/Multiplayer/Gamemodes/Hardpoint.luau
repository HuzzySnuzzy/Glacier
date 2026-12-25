-- ModuleScript: Hardpoint (Multiplayer/Gamemodes)
--
-- One zone at a time is the hardpoint: a point a second for the side that
-- has it to itself. Every mp_hardpoint_time seconds it moves on to the next
-- (the map's mp_hardpoint parts, by their Order).

local Core = require(script.Parent:WaitForChild("TeamDeathmatch"):WaitForChild("Core"))
local Rules = Core.Rules

local function open(m, i)
	local hp = m.hp
	if hp.at then m:mark(hp.zones[hp.at].entry, "Active", false) end
	hp.at = (i - 1) % #hp.zones + 1
	hp.owner, hp.part, hp.contested = nil, 0, false
	hp.moves = Core.now() + math.max(tonumber(m.moveEvery) or 60, 10)
	local zone = hp.zones[hp.at]
	m.hot = { zone.part }
	m:mark(zone.entry, "Owner", nil)
	m:mark(zone.entry, "Contested", false)
	m:mark(zone.entry, "Active", true)
	m:mark(zone.entry, "Moves", #hp.zones > 1 and hp.moves or nil)
end

return Core.Mode("Hardpoint", {
	Name = "Hardpoint",
	begin = function(m)
		m.moveEvery = require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier")).Get("mp_hardpoint_time")
		m.hp = { zones = {}, tick = 0 }
		for i, part in ipairs(Core.sorted(Core.tagged("mp_hardpoint"), "Order")) do
			table.insert(m.hp.zones, { part = part, entry = m:zone("Hardpoint" .. i, part, { Kind = "hardpoint", Active = false }) })
		end
		-- Seen from the countdown on; its time runs from the start.
		open(m, 1)
		m.hp.fresh = true
	end,
	step = function(m, dt)
		local hp = m.hp
		if hp.fresh then
			hp.fresh = nil
			open(m, 1)
		end
		if Core.now() >= hp.moves then
			open(m, hp.at + 1)
			if #hp.zones > 1 then m:tellEvent(nil, "say", "NEW HARDPOINT", "It has moved") end
		end
		local zone = hp.zones[hp.at]
		local counts, who = m:inZone(zone.part, m:living())
		local before = hp.owner
		local owner, made = Rules.StepHardpoint(hp, counts, dt)
		if made > 0 then
			m:add(owner, made)
			for _, plr in ipairs(who) do m:points(plr, Rules.POINTS.hold * made, "HARDPOINT", hp.tick % 5 ~= 0) end
			hp.tick += made
		end
		if owner ~= before and owner then
			m:tellEvent(nil, "held", owner)
			for _, plr in ipairs(who) do
				if m.side[plr] == owner then m:medal(plr, "captured", "Hardpoint") end
			end
		end
		m:mark(zone.entry, "Owner", owner)
		m:mark(zone.entry, "Contested", hp.contested)
		local on = {}
		for _, plr in ipairs(who) do on[plr] = zone.entry.Name end
		for _, plr in ipairs(m:everyone()) do
			if plr:GetAttribute("MpZone") ~= on[plr] then plr:SetAttribute("MpZone", on[plr]) end
		end
	end,
	clear = function(m) m.hp, m.hot = nil, nil end,
})
