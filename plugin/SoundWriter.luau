-- ModuleScript: SoundWriter
--
-- ADDING A SOUND KEY TO A PACK, SAFELY (the Code tab's Sounds section). A
-- pack's keys live in its `Sounds` module (SoundKeys, PACKS' SOUNDS); this
-- writes one line into it, the way the install will read it:
--
--   checked first  the key's name; each id; volume and range in bounds; and
--                  whether the engine or another pack already has the key --
--                  which needs Replace ticked (replaces = true), so nothing
--                  is ever taken over by accident. Nothing is written while
--                  any of that is wrong.
--   written        as one line, `key = { ids = {...}, volume = ..., ... },`,
--                  into the table the module returns: a new key before its
--                  closing brace, a key already there in place of its line.
--                  The rest of the module -- comments, other keys -- is left
--                  exactly as it was. A module not in that shape (no closing
--                  `}` line, the key written over several lines) is not
--                  touched: it says so, and what to do.
--   undoable       one Studio undo step.
--
-- Text in, text out (Upsert) so it is tested outside Studio
-- (tools/test_plugin_code.lua).

local CodeIndex = require(script.Parent.CodeIndex)

local SoundWriter = {}

SoundWriter.TEMPLATE = [[
-- Sounds: this pack's sound keys (ReplicatedStorage.SoundKeys, PACKS' SOUNDS).
-- Merged on the server and every client when the pack installs; play one with
-- G.SoundKeyAt("key", position), or name it in a door's MoverSoundOpen.
--
-- One key per line. Dev Tools' Code tab (Sounds) adds and changes them, and
-- checks them first. replaces = true takes over a key the engine or another
-- pack has -- theirs stays as the fallback, so an id that will not load plays
-- the old sound. sound_list in the console shows what was merged.
return {
}
]]

local function trim(s)
	s = s:gsub("^%s+", "")
	s = s:gsub("%s+$", "")
	return s
end

local function fmt(n)
	if n == math.floor(n) then return string.format("%d", n) end
	local t = string.format("%.3f", n)
	t = t:gsub("0+$", "")
	t = t:gsub("%.$", "")
	return t
end

-- What the form says, checked. fields: key, ids (text: "123, 456"), volume,
-- range (text or number), loop, replaces. pack: the pack's name. index:
-- CodeIndex.Get(). Returns { ok, errors = {}, warnings = {}, line, ids }.
function SoundWriter.Check(fields, pack, index)
	local r = { errors = {}, warnings = {}, ids = {} }
	local key = trim(tostring(fields.key or ""))
	r.key = key
	if key == "" then
		table.insert(r.errors, "Give it a key: what code will call it, like vault_open.")
	elseif not CodeIndex.ValidSoundKey(key) then
		table.insert(r.errors, "A key is letters, digits and _, starting with a letter, up to 64.")
	end

	for piece in (tostring(fields.ids or "") .. ","):gmatch("([^,%s]*)[,%s]") do
		if piece ~= "" then
			local id = CodeIndex.CleanSoundId(piece)
			if id then
				table.insert(r.ids, id)
			else
				table.insert(r.errors, ("%s is not a sound id: a number, or rbxassetid://number."):format(piece))
			end
		end
	end
	if #r.ids == 0 and #r.errors == 0 then table.insert(r.errors, "Give it at least one sound id.") end
	if #r.ids > 16 then table.insert(r.errors, "Sixteen ids at most.") end

	local volume = tonumber(fields.volume)
	if fields.volume == nil or tostring(fields.volume) == "" then volume = 0.6 end
	if not volume or volume < 0 or volume > 4 then
		table.insert(r.errors, "Volume is a number from 0 to 4.")
	end
	local range = tonumber(fields.range)
	if fields.range == nil or tostring(fields.range) == "" then range = 60 end
	if not range or range < 1 or range > 2000 then
		table.insert(r.errors, "Range is studs, from 1 to 2000.")
	end
	r.volume, r.range = volume, range

	-- Whose it is now.
	local had = index and key ~= "" and index.sounds[key]
	r.replacing = nil
	if had and had.from ~= pack then
		r.replacing = had.from
		if not fields.replaces then
			table.insert(r.errors, ("%s already has %s. Tick Replace to take it over in %s -- theirs stays as its fallback.")
				:format(had.from == "engine" and "The engine" or tostring(had.from), key, tostring(pack)))
		else
			table.insert(r.warnings, ("Replaces %s's %s while %s is installed; theirs plays if this will not load.")
				:format(had.from == "engine" and "the engine" or tostring(had.from), key, tostring(pack)))
		end
	elseif had and had.from == pack then
		table.insert(r.warnings, ("%s is already in %s: Add changes its line."):format(key, tostring(pack)))
	end

	if #r.errors == 0 then
		local idText = {}
		for _, id in ipairs(r.ids) do table.insert(idText, ("\"%s\""):format(id)) end
		local parts = { ("ids = { %s }"):format(table.concat(idText, ", ")),
			"volume = " .. fmt(volume), "range = " .. fmt(range) }
		if fields.loop then table.insert(parts, "loop = true") end
		if r.replacing then table.insert(parts, "replaces = true") end
		r.line = ("%s = { %s },"):format(key, table.concat(parts, ", "))
	end
	r.ok = #r.errors == 0
	return r
end

-- The module's text with `key`'s line put in: in place of its own line, or
-- before the table's closing brace. Returns the new text, or nil and why.
function SoundWriter.Upsert(text, key, line)
	text = text or ""
	if not text:match("%S") then text = SoundWriter.TEMPLATE end
	local lines = CodeIndex.Lines(text)
	-- Its own line, when it is already there and on one line.
	for _, e in ipairs(CodeIndex.ReadPackSounds(text)) do
		if e.key == key then
			if not e.single then
				return nil, ("%s is written over several lines in this module -- change it by hand"):format(key)
			end
			local indent = lines[e.line]:match("^(%s*)") or "\t"
			lines[e.line] = indent .. line
			return table.concat(lines, "\n")
		end
	end
	-- Else before the closing brace of the table it returns: the last line
	-- that is only `}`.
	local last = nil
	for n = #lines, 1, -1 do
		local l = lines[n]
		if l:match("^%s*}%s*$") then
			last = n
			break
		elseif l:match("%S") and not l:match("^%s*%-%-") then
			break
		end
	end
	if not last then
		return nil, "this Sounds module does not end with the `}` of the table it returns -- add the line by hand"
	end
	-- The line before it gets a comma, if it is an entry without one.
	local prev = last - 1
	while prev >= 1 and (lines[prev]:match("^%s*$") or lines[prev]:match("^%s*%-%-")) do prev = prev - 1 end
	if prev >= 1 and lines[prev]:match("}%s*$") and not lines[prev]:match("{%s*$") and not lines[prev]:match("^%s*return") then
		lines[prev] = lines[prev]:gsub("}%s*$", "},")
	end
	table.insert(lines, last, "\t" .. line)
	return table.concat(lines, "\n")
end

-- Write it into the pack's Sounds module, making the module when there is
-- none. Returns ok, why.
function SoundWriter.Write(packRoot, key, line)
	local ChangeHistoryService = game:GetService("ChangeHistoryService")
	local ScriptEditorService = game:GetService("ScriptEditorService")
	if not packRoot then return false, "choose a pack" end
	local module = packRoot:FindFirstChild("Sounds")
	if module and not module:IsA("ModuleScript") then
		return false, ("%s.Sounds is a %s, not a ModuleScript"):format(packRoot.Name, module.ClassName)
	end
	local made = false
	if not module then
		module = Instance.new("ModuleScript")
		module.Name = "Sounds"
		made = true
	end
	local old = made and SoundWriter.TEMPLATE or (CodeIndex.SourceOf(module) or "")
	local new, why = SoundWriter.Upsert(old, key, line)
	if not new then
		if made then module:Destroy() end
		return false, why
	end
	local recording = nil
	pcall(function() recording = ChangeHistoryService:TryBeginRecording("Glacier: sound " .. key) end)
	local ok = false
	if made then
		ok = pcall(function() module.Source = new end)
		if ok then module.Parent = packRoot end
	else
		-- Through the editor when it is open, so its buffer is not stale.
		ok = pcall(function()
			ScriptEditorService:UpdateSourceAsync(module, function() return new end)
		end)
		if not ok then ok = pcall(function() module.Source = new end) end
	end
	if recording then
		pcall(function()
			ChangeHistoryService:FinishRecording(recording,
				ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
		end)
	end
	CodeIndex.Invalidate()
	if not ok then return false, "Studio would not let the module be written" end
	return true, module:GetFullName()
end

-- Hear it in Studio, without pressing Play. The sound sits in SoundService
-- as GlacierSoundPreview (never saved: Archivable off) while it loads and
-- plays -- look at it there -- and is gone a second after it ends. It waits
-- for the sound itself to load (IsLoaded), up to 8 s: Studio's preload
-- check says "failed" for sounds that play fine, so it is not asked. It is
-- played as a sound in the place (:Play()), or, where Studio will not do
-- that while editing, with PlayLocalSound. `onResult(ok, message)` says
-- how it went. A new preview stops the one before.
local previewing = nil

local function drop(sound, after)
	task.delay(after or 0, function()
		if previewing == sound then previewing = nil end
		pcall(function() sound:Destroy() end)
	end)
end

function SoundWriter.Preview(id, onResult, volume)
	id = CodeIndex.CleanSoundId(id)
	if not id then return false, "not a sound id" end
	local SoundService = game:GetService("SoundService")
	if previewing then
		local old = previewing
		previewing = nil
		pcall(function() old:Stop() end)
		drop(old, 0.05)
	end
	local sound = Instance.new("Sound")
	sound.Name = "GlacierSoundPreview"
	sound.Archivable = false
	sound.SoundId = id
	sound.Volume = math.clamp(tonumber(volume) or 0.8, 0, 10)
	pcall(function() sound.Parent = SoundService end)
	previewing = sound
	local function tell(ok, message)
		if onResult then pcall(onResult, ok, message) end
	end
	task.spawn(function()
		local t0 = os.clock()
		while previewing == sound and not sound.IsLoaded and os.clock() - t0 < 8 do
			task.wait(0.05)
		end
		if previewing ~= sound then return end   -- another took its place
		if not sound.IsLoaded then
			tell(false, id .. " has not loaded after 8 s -- it may be private, still in moderation, or not allowed in this experience (its permissions, on the Creator Dashboard). It stays in SoundService for 10 s to look at.")
			drop(sound, 10)
			return
		end
		local how = "playing"
		local okPlay = pcall(function() sound:Play() end)
		task.wait(0.2)
		if previewing ~= sound then return end
		if not okPlay or (not sound.IsPlaying and sound.TimePosition <= 0) then
			-- Not played as a sound in the place while editing: as a local one.
			local okLocal, err = pcall(function() SoundService:PlayLocalSound(sound) end)
			if not okLocal then
				tell(false, "Studio would not play " .. id .. ": " .. tostring(err))
				drop(sound, 10)
				return
			end
			how = "playing (local)"
		end
		local length = sound.TimeLength
		tell(true, ("%s %s%s"):format(how:gsub("^%l", string.upper), id,
			length > 0 and (" (%.1f s)"):format(length) or ""))
		drop(sound, math.clamp((length > 0 and length or 10) + 1, 2, 60))
	end)
	return true
end

return SoundWriter
