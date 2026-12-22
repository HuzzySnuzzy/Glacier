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
-- Sounds: this pack's sound keys (ReplicatedStorage.GlacierModules.SoundKeys, PACKS' SOUNDS).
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

-- Hear it in Studio, without pressing Play. Through the newer audio
-- objects -- an AudioPlayer wired to an AudioDeviceOutput, as the engine
-- plays everything in game -- because a Sound, while editing, loads and
-- says it is playing and is not heard. At the volume given (the sound's
-- own, 0.5 when it has none), so it is as loud as it will be in game.
-- They sit in SoundService as GlacierSoundPreview (never saved:
-- Archivable off) while it plays, and are gone a second after it ends.
-- It waits for the sound to be ready, up to 8 s. `onResult(ok, message)`
-- says how it went. A new preview stops the one before.
local previewing = nil   -- the folder

local function drop(folder, after)
	task.delay(after or 0, function()
		if previewing == folder then previewing = nil end
		pcall(function() folder:Destroy() end)
	end)
end

function SoundWriter.Preview(id, onResult, volume)
	id = CodeIndex.CleanSoundId(id)
	if not id then return false, "not a sound id" end
	local SoundService = game:GetService("SoundService")
	if previewing then
		local old = previewing
		previewing = nil
		pcall(function()
			local p = old:FindFirstChildWhichIsA("AudioPlayer")
			if p then p:Stop() end
		end)
		drop(old, 0.05)
	end
	local function tell(ok, message)
		if onResult then pcall(onResult, ok, message) end
	end

	local folder, player
	local okMade, err = pcall(function()
		folder = Instance.new("Folder")
		folder.Name = "GlacierSoundPreview"
		folder.Archivable = false
		player = Instance.new("AudioPlayer")
		player.Archivable = false
		player.Asset = id
		player.Volume = math.clamp(tonumber(volume) or 0.5, 0, 10)
		player.Parent = folder
		local out = Instance.new("AudioDeviceOutput")
		out.Archivable = false
		out.Parent = folder
		local wire = Instance.new("Wire")
		wire.Archivable = false
		wire.SourceInstance = player
		wire.TargetInstance = out
		wire.Parent = folder
		folder.Parent = SoundService
	end)
	if not okMade then
		if folder then pcall(function() folder:Destroy() end) end
		return false, "Studio would not make the preview: " .. tostring(err)
	end
	previewing = folder

	task.spawn(function()
		local t0 = os.clock()
		while previewing == folder and not player.IsReady and os.clock() - t0 < 8 do
			task.wait(0.05)
		end
		if previewing ~= folder then return end   -- another took its place
		if not player.IsReady then
			tell(false, id .. " has not loaded after 8 s -- it may be private, still in moderation, or not allowed in this experience (its permissions, on the Creator Dashboard)")
			drop(folder, 0)
			return
		end
		local okPlay, playErr = pcall(function() player:Play() end)
		if not okPlay then
			tell(false, "Studio would not play " .. id .. ": " .. tostring(playErr))
			drop(folder, 0)
			return
		end
		local length = player.TimeLength
		tell(true, ("Playing %s%s"):format(id, length > 0 and (" (%.1f s)"):format(length) or ""))
		drop(folder, math.clamp((length > 0 and length or 10) + 1, 2, 60))
	end)
	return true
end

return SoundWriter
