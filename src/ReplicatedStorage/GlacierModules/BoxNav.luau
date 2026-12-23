-- ModuleScript: BoxNav
--
-- From one box on a screen to the next with a D-pad, a stick or the arrows:
-- the nearest one that way, those level with it before any further along.
--
--   BoxNav.Next(boxes, from, "left" | "right" | "up" | "down") -> index | nil
--
-- A box is { x, y, w, h }, and may have
--   skip      never landed on
--   group     a column or a row that belongs together (a list of classes).
--             Coming into one from outside lands on its `current` box, not
--             the nearest: back at the class you left, wherever you were.
--
-- Pure (tools/test_classmenu.lua).

local BoxNav = {}

local SLACK = 4       -- boxes that touch, or lap over a little, are still apart

function BoxNav.Next(boxes, from, dir)
	local at = boxes[from]
	if not at then return nil end
	local flat = dir == "left" or dir == "right"
	local back = dir == "left" or dir == "up"
	-- Along the way it goes, and across it.
	local function along(b) return flat and b.x or b.y, flat and b.w or b.h end
	local function across(b) return flat and b.y or b.x, flat and b.h or b.w end
	local a0, aw = along(at)
	local c0, cw = across(at)
	local best, bestCost = nil, math.huge
	for i, b in ipairs(boxes) do
		if i ~= from and not b.skip then
			local p, pw = along(b)
			local q, qw = across(b)
			local gap = back and (a0 - (p + pw)) or (p - (a0 + aw))
			if gap >= -SLACK then
				local beside = math.max(0, q - (c0 + cw), c0 - (q + qw))
				-- (One off to the side only when none is level with it.)
				local cost = math.max(gap, 0) + (beside > 0 and 10000 + beside * 3 or 0) + math.abs((q + qw / 2) - (c0 + cw / 2)) * 0.05
				if cost < bestCost then best, bestCost = i, cost end
			end
		end
	end
	local group = best and boxes[best].group
	if group and group ~= at.group then
		for i, b in ipairs(boxes) do
			if b.group == group and b.current and not b.skip then return i end
		end
	end
	return best
end

return BoxNav
