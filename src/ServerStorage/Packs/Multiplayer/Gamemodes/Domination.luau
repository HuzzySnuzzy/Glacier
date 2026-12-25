-- ModuleScript: Domination (Multiplayer/Gamemodes)
--
-- Flags to stand by until they are yours (the map's mp_flag parts, three as
-- a rule, by their Letter). Every five seconds each flag is a point for the
-- side that has it.

local Core = require(script.Parent:WaitForChild("TeamDeathmatch"):WaitForChild("Core"))
local Rules = Core.Rules
local G = require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier"))

local EVERY = 5

return Core.Mode("Domination", {
	Name = "Domination",
	begin = function(m)
		m.flags, m.paid = {}, 0
		for i, part in ipairs(Core.sorted(Core.tagged("mp_flag"), "Letter")) do
			local letter = part:GetAttribute("Letter")
			letter = type(letter) == "string" and letter ~= "" and letter:sub(1, 1):upper() or string.char(64 + math.min(i, 26))
			local entry = m:zone("Flag" .. i, part, { Kind = "flag", Letter = letter, Progress = 0, Active = true })
			table.insert(m.flags, { part = part, entry = entry, letter = letter, p = 0 })
		end
	end,
	step = function(m, dt)
		local living, on = m:living(), {}
		local seconds = math.max(tonumber(G.Get("mp_flagtime")) or 8, 0.5)
		for _, flag in ipairs(m.flags) do
			local counts, who = m:inZone(flag.part, living)
			local owner = flag.owner
			local what, by = Rules.StepFlag(flag, counts, dt, seconds)
			for _, plr in ipairs(who) do
				on[plr] = flag.entry.Name
				if what and m.side[plr] == by then
					m:points(plr, what == "captured" and Rules.POINTS.capture or Rules.POINTS.neutral,
						what == "captured" and "CAPTURED " .. flag.letter or "NEUTRALISED " .. flag.letter)
					if what == "captured" then m:medal(plr, "captured", "Flag " .. flag.letter) end
				end
			end
			if what == "captured" then
				m:tellEvent(nil, "flag", flag.letter, by)
			elseif what == "neutral" then
				m:tellEvent(nil, "lost", flag.letter, owner)
			end
			m:mark(flag.entry, "Owner", flag.owner)
			m:mark(flag.entry, "Taking", flag.p > 0 and flag.taking or nil)
			m:mark(flag.entry, "Contested", flag.contested == true)
			m:mark(flag.entry, "Progress", math.floor(flag.p * 40 + 0.5) / 40)
		end
		for _, plr in ipairs(m:everyone()) do
			if plr:GetAttribute("MpZone") ~= on[plr] then plr:SetAttribute("MpZone", on[plr]) end
		end
		m.paid += dt
		if m.paid >= EVERY then
			m.paid -= EVERY
			for side, n in pairs(Rules.Flags(m.flags)) do m:add(side, n) end
		end
	end,
	clear = function(m) m.flags = nil end,
})
