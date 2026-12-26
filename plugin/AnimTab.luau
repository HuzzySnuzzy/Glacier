-- ModuleScript: AnimTab
--
-- THE ANIMS TAB: R15 animations made into R6 ones. Everybody in Glacier is R6
-- (players, bots, zombies, the first-person arms), and an R15 animation does
-- nothing to an R6 body.
--
--   Take       ids or links pasted (animations, emotes, a bundle's), or what is
--              selected in the Explorer: an Animation, a KeyframeSequence, a
--              CurveAnimation, or anything with those inside it (an Animate
--              script; a rig, with what the Animation Editor saved for it).
--   Look       both bodies side by side, playing (AnimView).
--   Fit        how a bent arm or leg is laid on one that cannot bend, which
--              parts are moved, whether it loops, its priority.
--   Make       KeyframeSequences in ServerStorage.R6Animations.
--   Publish    on Roblox, for an id to paste where animations go. Made again
--              after that, it can be published over the same id.
--
-- R15ToR6 converts, AnimConvert fetches, saves and publishes.
-- Plain Lua 5.1 (the plugin's rule).

local Selection = game:GetService("Selection")

local UI = require(script.Parent.UI)
local R15ToR6 = require(script.Parent.R15ToR6)
local AnimConvert = require(script.Parent.AnimConvert)
local AnimView = require(script.Parent.AnimView)

local AnimTab = {}

-- What a bent limb does: { what it says, studs it may slide (R15ToR6) }.
local REACH = { { "Do not slide", 0 }, { "Slide a little", 0.5 }, { "Slide fully", 3 } }
local PRIORITIES = { "Core", "Idle", "Movement", "Action", "Action2", "Action3", "Action4" }

local state = {
	items = {},               -- { name, from, clip, kfs, count, id }
	picked = 1,
	text = "",
	busy = nil,               -- what it is doing, in words
	why = nil,                -- what went wrong last
	arms = R15ToR6.ARMS, legs = R15ToR6.LEGS,
	parts = {},               -- [group] = false: left alone
	loop = nil,               -- nil: as it was
	priority = nil,
	playing = true, slow = false, over = false,
}
local ctx, here = nil, false
local view = nil

function AnimTab.Init(plugin) AnimConvert.Init(plugin) end

function AnimTab.Leave()
	here = false
	view = nil
end

local function redraw()
	if here then ctx.rebuild() end
end

local function say(text, bad)
	state.why = bad and text or nil
	if here then ctx.setStatus(text, bad) end
end

-- Something that waits on Roblox: one at a time, said while it goes on.
local function during(what, fn)
	if state.busy then return end
	state.busy, state.why = what, nil
	redraw()
	task.spawn(function()
		local ok, err = pcall(fn)
		state.busy = nil
		if not ok then
			warn("[Glacier Dev Tools] " .. what .. " failed: " .. tostring(err))
			say("That did not work: " .. tostring(err), true)
		end
		redraw()
	end)
end

--=====================================================================
-- WHAT IT DOES
--=====================================================================

-- Those that can be converted go on the list (one there already is taken
-- afresh); returns how many, and why one could not.
local function take(list)
	local n, why = 0, nil
	for _, a in ipairs(list or {}) do
		local clip, err = R15ToR6.Read(a.source)
		if clip then
			local item, at = { name = a.name, from = a.from, clip = clip }, #state.items + 1
			for i, old in ipairs(state.items) do
				if old.from == a.from then at, item.id, item.kfs = i, old.id, old.kfs end
			end
			state.items[at] = item
			if n == 0 then state.picked = at end
			n = n + 1
		else
			why = a.name .. ": " .. err .. "."
		end
	end
	return n, why
end

local function took(n, why)
	if n == 0 then
		say(why or "There was nothing to convert.", true)
	elseif why then
		say(("%d loaded. Not all of them: %s"):format(n, why), true)
	else
		say(n == 1 and "Loaded." or (n .. " loaded."))
	end
end

local function loadIds()
	local ids = AnimConvert.IdsIn(state.text)
	if #ids == 0 then say("Paste an animation's id first.", true) redraw() return end
	during("Loading", function()
		local n, why = 0, nil
		for _, id in ipairs(ids) do
			local list, err = AnimConvert.FromId(id)
			local more, bad = take(list)
			n, why = n + more, bad or err or why
		end
		if n > 0 then state.text = "" end
		took(n, why)
	end)
end

local function loadSelected()
	local picked = Selection:Get()
	if #picked == 0 then say("Select something in the Explorer first.", true) redraw() return end
	during("Loading", function()
		local list, err = AnimConvert.FromInstances(picked)
		local n, why = take(list)
		took(n, why or err)
	end)
end

-- An item's clip as it is to be made: looped or not, its priority.
local function wanted(item)
	local c = {}
	for k, v in pairs(item.clip) do c[k] = v end
	if state.loop ~= nil then c.loop = state.loop end
	if state.priority then c.priority = Enum.AnimationPriority[state.priority] end
	return c
end

local function fit()
	return R15ToR6.Set(nil, AnimConvert.R6Body(), { arms = state.arms, legs = state.legs, parts = state.parts })
end

local function make(items)
	during("Making", function()
		local set, entries = fit(), {}
		for _, item in ipairs(items) do
			local clip = wanted(item)
			local frames = R15ToR6.Frames(set, clip)
			table.insert(entries, { item = item, name = item.name .. " R6", from = item.from, kfs = R15ToR6.Build(frames, clip), count = #frames })
			task.wait()
		end
		local ok, err = AnimConvert.Save(entries)
		if not ok then say(err, true) return end
		for _, e in ipairs(entries) do e.item.kfs, e.item.count = e.kfs, e.count end
		say(("Made, in ServerStorage > %s, and selected."):format(AnimConvert.FOLDER))
	end)
end

local function published(items, new)
	during("Publishing", function()
		local n = 0
		for _, item in ipairs(items) do
			local id, err, byHand = AnimConvert.Publish(item.kfs, new)
			if not id then
				say(byHand and err or (item.name .. ": " .. err), true)
				return
			end
			n = n + 1
			print(("[Glacier Dev Tools] %s: rbxassetid://%d"):format(item.kfs.Name, id))
		end
		say(n == 1 and "Published. Paste its id where the animation goes." or (n .. " published. Their ids are in the Output window too."))
	end)
end

--=====================================================================
-- HOW IT LOOKS
--=====================================================================

local function made(item) return item.kfs and item.kfs.Parent ~= nil end
local function idOf(item) return made(item) and item.kfs:GetAttribute(AnimConvert.ID) or nil end

local function buttons(parent, width, list)
	local grid = UI.Grid(parent, width, 24)
	for _, b in ipairs(list) do
		UI.Button(grid, b[1], function()
			b[3]()
			redraw()
		end, { active = b[2], kind = "plain" })
	end
end

function AnimTab.Render(body, context)
	local before = view
	ctx, here, view = context, true, nil
	local s = UI.Section(body, "R15 animation to R6", false)
	UI.Label(s, "Everybody here is R6, and an R15 animation does nothing to an R6 body. This makes one that does.", { small = true, dim = true })
	local row = UI.Row(s, 24)
	local box = UI.TextBox(row, "Animation or emote ids, or links", UDim.new(1, -76))
	box.Text = state.text
	box:GetPropertyChangedSignal("Text"):Connect(function() state.text = box.Text end)
	box.FocusLost:Connect(function(enter) if enter then loadIds() end end)
	UI.Button(row, "Load", loadIds, { width = 70 })
	UI.Button(s, "Take what is selected in the Explorer", loadSelected)
	if state.busy then UI.Label(s, state.busy .. "...", { dim = true }) end
	if state.why then UI.Label(s, state.why, { small = true, color = "ErrorText" }) end

	local count = #state.items
	if count == 0 then
		UI.Label(s, "Selected can be an Animation, a KeyframeSequence, a CurveAnimation, or something with those inside: an Animate script, a rig from the Animation Editor.", { small = true, dim = true })
		return
	end
	state.picked = math.max(1, math.min(count, state.picked))
	local item = state.items[state.picked]

	if count > 1 then
		local l = UI.Section(body, "Loaded", false)
		for i, it in ipairs(state.items) do
			local r = UI.Row(l, 24)
			local text = ("%s   %.1f s%s%s"):format(it.name, it.clip.length, it.clip.loop and ", loops" or "", idOf(it) and ", published" or made(it) and ", made" or "")
			local b = UI.Button(r, text, function()
				state.picked = i
				redraw()
			end, { active = i == state.picked, left = true, kind = "plain" })
			b.Size = UDim2.new(1, -34, 1, 0)
			UI.Button(r, "X", function()
				table.remove(state.items, i)
				if state.picked > i then state.picked = state.picked - 1 end
				redraw()
			end, { width = 28 })
		end
		UI.Button(l, "Clear the list", function()
			state.items = {}
			redraw()
		end)
	end

	local p = UI.Section(body, "How it will look", false)
	UI.Label(p, ("%s: %.1f seconds%s"):format(item.name, item.clip.length, item.clip.loop and ", loops" or ""), { bold = true })
	local set = fit()
	view = AnimView.new(p, 250)
	view:Set({ playing = state.playing, speed = state.slow and 0.25 or 1, over = state.over })
	-- (A button redraws the tab: seen from where it was, at the moment it was.)
	if before then view.yaw, view.pitch, view.dist, view.time = before.yaw, before.pitch, before.dist, before.item == item and before.time or 0 end
	view.item = item
	view:Aim()
	view:Show(set, wanted(item))
	local shown = view
	local controls = UI.Row(p, 24)
	local function toggle(key, on, off, width)
		local b
		b = UI.Button(controls, state[key] and on or off, function()
			state[key] = not state[key]
			b.Text = state[key] and on or off
			shown:Set({ playing = state.playing, speed = state.slow and 0.25 or 1, over = state.over })
		end, { width = width, kind = "plain" })
	end
	local others = {}
	for part in pairs(item.clip.others) do if item.clip.tracks[part] then table.insert(others, part) end end
	table.sort(others)
	toggle("playing", "Pause", "Play", 64)
	toggle("slow", "Full speed", "Slow", 80)
	toggle("over", "Side by side", "Over each other", 110)
	UI.Label(p, "Drag to turn them, the wheel to come closer. Left arms and legs are the lighter ones.", { small = true, dim = true })
	if #others > 0 then UI.Label(p, "It also moves " .. table.concat(others, ", ") .. ": not shown here, and kept as they are.", { small = true, dim = true }) end

	local f = UI.Section(body, "Fit", false)
	UI.Label(f, "An R6 arm or leg cannot bend: a bent one points at where its hand or foot was. Sliding, it goes back into the body so that it ends there too, and not beyond.", { small = true, dim = true })
	local list
	for _, limb in ipairs({ { "Bent arms", "arms" }, { "Bent legs", "legs" } }) do
		UI.Label(f, limb[1], { small = true, dim = true })
		list = {}
		for _, r in ipairs(REACH) do table.insert(list, { r[1], state[limb[2]] == r[2], function() state[limb[2]] = r[2] end }) end
		buttons(f, 100, list)
	end
	UI.Label(f, "Parts it moves (the others are left to whatever else is playing)", { small = true, dim = true })
	list = {}
	for _, g in ipairs(R15ToR6.GROUPS) do
		local on = state.parts[g] ~= false
		table.insert(list, { g, on, function() state.parts[g] = not on end })
	end
	buttons(f, 64, list)
	UI.Label(f, "Loop", { small = true, dim = true })
	buttons(f, 82, { { "As it was", state.loop == nil, function() state.loop = nil end }, { "Loops", state.loop == true, function() state.loop = true end },
		{ "Plays once", state.loop == false, function() state.loop = false end } })
	UI.Label(f, "Priority", { small = true, dim = true })
	list = { { "As it was", state.priority == nil, function() state.priority = nil end } }
	for _, name in ipairs(PRIORITIES) do table.insert(list, { name, state.priority == name, function() state.priority = name end }) end
	buttons(f, 82, list)

	local m = UI.Section(body, "Make and publish", false)
	if next(R15ToR6.Moves(set, item.clip)) == nil then
		UI.Label(m, "Nothing would move: turn on the parts it moves, above.", { small = true, color = "ErrorText" })
		return
	end
	UI.Button(m, made(item) and "Make it again" or "Make the R6 animation", function() make({ item }) end)
	if count > 1 then UI.Button(m, ("Make all %d"):format(count), function() make(state.items) end) end
	if made(item) then
		UI.Label(m, ("%s, %d keyframes, in ServerStorage > %s."):format(item.kfs.Name, item.count or #item.kfs:GetKeyframes(), AnimConvert.FOLDER), { small = true, dim = true })
		local id = idOf(item)
		if id then
			local r = UI.Row(m, 24)
			UI.Label(r, "Its id", { width = UDim.new(0, 44) })
			local out = UI.TextBox(r, "", UDim.new(1, -50))
			out.Text = id
			out.TextEditable = false
			UI.Label(m, "Paste it where the animation goes: a weapon's Animations (Weapons tab), an NPC's (NPCs tab).", { small = true, dim = true })
			UI.Button(m, "Publish over it (the same id)", function() published({ item }) end)
			UI.Button(m, "Publish as a new one", function() published({ item }, true) end)
		else
			UI.Button(m, "Publish to Roblox", function() published({ item }) end)
			UI.Label(m, "Only you will own it, and it plays only in your games (in a group's place: the group's).", { small = true, dim = true })
		end
	end
	local waiting = {}
	for _, it in ipairs(state.items) do if made(it) and not idOf(it) then table.insert(waiting, it) end end
	if #waiting > 1 then UI.Button(m, ("Publish all %d not published yet"):format(#waiting), function() published(waiting) end) end
end

return AnimTab
