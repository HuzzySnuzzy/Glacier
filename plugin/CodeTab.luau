-- ModuleScript: CodeTab
--
-- THE CODE TAB: help writing code for Glacier and its packs.
--
--   IN THE SCRIPT EDITOR  whether autocomplete and warnings are on (Editor)
--   CHECK CODE            every pack's and map's scripts against what the
--                         engine has (Lint): a facade function, signal,
--                         sound key, cvar or hook that does not exist, with
--                         the nearest real one. Click a finding to open the
--                         script at its line.
--   SOUNDS                a pack's sound keys: add one (checked first,
--                         written into the pack's Sounds module by
--                         SoundWriter), hear it, see what the install would
--                         refuse, open a key's line.
--   SNIPPETS              code to start from (Snippets): Insert puts it at
--                         the cursor of the script you are editing, in the
--                         names that script already uses for the engine;
--                         New Behavior makes a whole module the selection's.
--   REFERENCE             everything CodeIndex knows, searchable: the
--                         facade with each function's own comment, signals
--                         and what they pass, cvars, sound keys, tags,
--                         attributes, items, NPC kinds, power grids. Click
--                         one to insert it at the cursor.

local Selection = game:GetService("Selection")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local UI = require(script.Parent.UI)
local CodeIndex = require(script.Parent.CodeIndex)
local Lint = require(script.Parent.Lint)
local Editor = require(script.Parent.Editor)
local Snippets = require(script.Parent.Snippets)
local SoundWriter = require(script.Parent.SoundWriter)
local Registry = require(script.Parent.Registry)

local CodeTab = {}

local findings = nil       -- the last Check code run
local snippetSearch = ""
local refSearch = ""
local soundPack = nil      -- the pack the Sounds section is adding to (its folder's name)
local soundForm = { key = "", ids = "", volume = "0.6", range = "60", loop = false, replaces = false }

--=====================================================================
-- INSERTING
--=====================================================================

-- The name the script being edited calls the engine by: G, Glacier, or
-- whatever it made local; "G" when it has none yet.
local function aliasInActive()
	local s = Editor.ActiveScript()
	local text = s and CodeIndex.SourceOf(s)
	if not text then return "G", false end
	local glacier = Lint.AliasesOf(text)
	if glacier.G then return "G", true end
	for name in pairs(glacier) do return name, true end
	return "G", false
end

local function withAlias(code)
	local alias, has = aliasInActive()
	if alias ~= "G" then
		code = code:gsub("%f[%w_]G%.", alias .. ".")
	end
	return code, has
end

local function insert(code, ctx, what)
	local ok, why = Editor.Insert(code)
	if ok then
		ctx.setStatus(("Inserted %s into %s"):format(what or "it", tostring(why)))
	else
		ctx.setStatus(why, true)
	end
end

-- A whole module as the selection's Behavior (or a new System in the
-- selected pack's Systems folder), opened in the editor.
local function newModule(snippet, ctx)
	local target = Selection:Get()[1]
	if not target then
		ctx.setStatus("Select the part or model it is for first", true)
		return
	end
	local isSystem = snippet.code:match("^%-%- System")
	local name = isSystem and "NewSystem" or "Behavior"
	local parent = target
	if isSystem then
		parent = target:FindFirstChild("Systems") or target
	elseif target:FindFirstChild("Behavior") then
		ctx.setStatus(target.Name .. " already has a Behavior: open it and use Insert instead", true)
		return
	end
	local module = Instance.new("ModuleScript")
	module.Name = name
	local ok = pcall(function() module.Source = snippet.code .. "\n" end)
	if not ok then
		ctx.setStatus("Could not write the module's source", true)
		return
	end
	module.Parent = parent
	ChangeHistoryService:SetWaypoint("Glacier: " .. snippet.title)
	Editor.Open(module)
	ctx.setStatus(("Made %s in %s"):format(name, parent:GetFullName()))
end

--=====================================================================
-- THE REFERENCE
--=====================================================================

-- Every entry, as { kind, name, line (what is shown), doc, insert }.
local function referenceEntries(index)
	local out = {}
	local function push(kind, name, line, doc, insertText)
		table.insert(out, { kind = kind, name = name, line = line, doc = doc or "", insert = insertText })
	end
	for _, name in ipairs(CodeIndex.Names(index.members)) do
		local m = index.members[name]
		local sig = CodeIndex.Signature(m)
		local side = m.side and ("  [" .. m.side .. "]") or ""
		push(m.kind == "function" and "function" or m.kind, name, "G." .. sig .. side, m.doc,
			m.kind == "function" and ("G.%s(%s)"):format(name, m.params or "") or ("G." .. name))
	end
	for _, name in ipairs(CodeIndex.Names(index.signals)) do
		local s = index.signals[name]
		local args = (s.doc or ""):match("^%(([^)]*)%)") or "..."
		args = args:gsub("%s*|%s*nil", ""):gsub("%s+", " ")
		push("signal", name, ("On(\"%s\")  [%s]"):format(name, tostring(s.side or "both")), s.doc,
			("G.On(\"%s\", function(%s)\n\t\nend)"):format(name, args))
	end
	for _, name in ipairs(CodeIndex.Names(index.cvars)) do
		local c = index.cvars[name]
		push("cvar", name, ("%s = %s  [%s]"):format(name, tostring(c.default), tostring(c.flags)), c.doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.sounds)) do
		local e = index.sounds[name]
		push("sound", name, ("sound %s  [%s]"):format(name, tostring(e.from or "engine")), e.doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.tags)) do
		local t = index.tags[name]
		push("tag", name, ("tag %s  [%s]"):format(name, tostring(t.from)), t.doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.attributes)) do
		local a = index.attributes[name]
		push("attribute", name, ("attribute %s  (%s)"):format(name, tostring(a.from)), a.doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.items)) do
		push("item", name, "item " .. name, index.items[name].doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.npcs)) do
		push("npc", name, "NPC " .. name, index.npcs[name].doc, "\"" .. name .. "\"")
	end
	for _, name in ipairs(CodeIndex.Names(index.grids)) do
		push("grid", name, "power grid " .. name, index.grids[name].doc, "\"" .. name .. "\"")
	end
	return out
end

local function matches(entry, words)
	local hay = string.lower(entry.line .. " " .. entry.doc .. " " .. entry.kind)
	for _, w in ipairs(words) do
		if not string.find(hay, w, 1, true) then return false end
	end
	return true
end

local function drawReference(list, ctx)
	UI.Clear(list)
	local index = CodeIndex.Get()
	if not index.engine then
		UI.Label(list, "This place has no ReplicatedStorage.Glacier, so there is nothing to look up.", { small = true, color = "WarningText" })
		return
	end
	local words = {}
	for w in string.lower(refSearch):gmatch("%S+") do table.insert(words, w) end
	local shown, total = 0, 0
	for _, entry in ipairs(referenceEntries(index)) do
		-- With nothing typed, the facade and the signals: the rest is long.
		local visible
		if #words == 0 then
			visible = entry.kind == "function" or entry.kind == "signal" or entry.kind == "module"
		else
			visible = matches(entry, words)
		end
		if visible then
			total = total + 1
			if shown < 80 then
				shown = shown + 1
				local text = entry.line
				if entry.doc ~= "" then text = text .. "\n    " .. entry.doc end
				UI.Item(list, text, { small = true }, function()
					local code = entry.insert
					if code:match("^G%.") then code = withAlias(code) end
					insert(code, ctx, entry.name)
				end)
			end
		end
	end
	if total > shown then
		UI.Label(list, ("... and %d more: type more to narrow it."):format(total - shown), { dim = true, small = true })
	elseif total == 0 then
		UI.Label(list, "Nothing by that name. Try part of a word: \"power\", \"save\", \"door\".", { dim = true, small = true })
	end
end

--=====================================================================
-- THE TAB
--=====================================================================

--=====================================================================
-- SOUNDS
--=====================================================================

local function packRoots()
	local packs = Registry.PacksFolder()
	local out = {}
	if not packs then return out end
	for _, root in ipairs(packs:GetChildren()) do table.insert(out, root) end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function chosenRoot()
	if not soundPack then return nil end
	local packs = Registry.PacksFolder()
	return packs and packs:FindFirstChild(soundPack) or nil
end

local function renderSounds(section, ctx)
	UI.Label(section, "A pack's own sound keys go in its Sounds module, merged on the server and every client when it installs. Add one here: it is checked the way the install checks it, and nothing is written while anything is wrong. Taking over a key the engine or another pack already has needs Replace -- theirs stays as its fallback.",
		{ dim = true, small = true })

	local roots = packRoots()
	if #roots == 0 then
		UI.Label(section, "No packs in ServerStorage.Packs -- make one on the Packs tab.", { small = true, color = "WarningText" })
		return
	end
	if not chosenRoot() then soundPack = roots[1].Name end
	local grid = UI.Grid(section, 150, 24)
	for _, root in ipairs(roots) do
		UI.Button(grid, root.Name, function()
			soundPack = root.Name
			ctx.rebuild()
		end, { active = root.Name == soundPack })
	end
	local root = chosenRoot()
	local pack = CodeIndex.PackName(root)

	local function field(label, key, placeholder)
		local row = UI.Row(section)
		UI.Label(row, label, { width = UDim.new(0, 64) })
		local box = UI.TextBox(row, placeholder, UDim.new(1, -70))
		box.Text = tostring(soundForm[key] or "")
		return box
	end
	local keyBox = field("Key", "key", "vault_open")
	local idsBox = field("Ids", "ids", "1234567890, 9876543210 (one plays at random)")
	local volBox = field("Volume", "volume", "0.6 (0 to 4)")
	local rangeBox = field("Range", "range", "60 studs")

	local toggles = UI.Row(section)
	local loopButton, replaceButton
	loopButton = UI.Button(toggles, soundForm.loop and "Loop: on" or "Loop: off", function()
		soundForm.loop = not soundForm.loop
		loopButton.Text = soundForm.loop and "Loop: on" or "Loop: off"
	end, { width = 100 })
	local checks = UI.Block(section)
	replaceButton = UI.Button(toggles, soundForm.replaces and "Replace: on" or "Replace: off", function()
		soundForm.replaces = not soundForm.replaces
		replaceButton.Text = soundForm.replaces and "Replace: on" or "Replace: off"
	end, { width = 110 })

	local result = nil
	local function recheck()
		soundForm.key, soundForm.ids = keyBox.Text, idsBox.Text
		soundForm.volume, soundForm.range = volBox.Text, rangeBox.Text
		result = SoundWriter.Check(soundForm, pack, CodeIndex.Get())
		UI.Clear(checks)
		for _, e in ipairs(result.errors) do UI.Label(checks, e, { small = true, color = "ErrorText" }) end
		for _, w in ipairs(result.warnings) do UI.Label(checks, w, { small = true, color = "WarningText" }) end
		if result.ok then
			UI.Label(checks, "Will write:  " .. result.line, { small = true, dim = true })
		end
	end
	for _, box in ipairs({ keyBox, idsBox, volBox, rangeBox }) do
		box:GetPropertyChangedSignal("Text"):Connect(recheck)
	end
	replaceButton.Activated:Connect(recheck)
	loopButton.Activated:Connect(recheck)
	recheck()

	local actions = UI.Row(section)
	UI.Button(actions, "Preview", function()
		recheck()
		local first = result and result.ids[1]
		if not first then
			ctx.setStatus("Give it an id to hear", true)
			return
		end
		local ok, why = SoundWriter.Preview(first, function(played, message)
			ctx.setStatus(message, not played)
		end, tonumber(volBox.Text) or 0.6)
		if ok then ctx.setStatus("Loading " .. first .. "...") else ctx.setStatus(why, true) end
	end, { width = 80 })
	UI.Button(actions, "Add to " .. tostring(soundPack), function()
		recheck()
		if not (result and result.ok) then
			ctx.setStatus(result and result.errors[1] or "Fill in the key and its ids", true)
			return
		end
		local ok, where = SoundWriter.Write(root, result.key, result.line)
		if not ok then
			ctx.setStatus(where, true)
			return
		end
		local key = result.key
		soundForm.key, soundForm.ids, soundForm.replaces = "", "", false
		ctx.setStatus(("Added %s to %s. Play it with G.SoundKeyAt(\"%s\", position)."):format(key, tostring(where), key))
		ctx.rebuild()
	end, { width = 170 })

	-- What the pack has, and what the install would refuse.
	local index = CodeIndex.Get()
	local mine = {}
	for _, name in ipairs(CodeIndex.Names(index.sounds)) do
		if index.sounds[name].from == pack then table.insert(mine, index.sounds[name]) end
	end
	local problems = {}
	for _, p in ipairs(index.soundProblems or {}) do
		if p.root == root then table.insert(problems, p) end
	end
	UI.Label(section, (#mine == 0 and "%s has no sound keys yet." or "%s's keys -- click one to open its line:"):format(tostring(pack)),
		{ small = true, bold = #mine > 0 })
	for _, e in ipairs(mine) do
		UI.Item(section, ("%s%s"):format(e.name, e.replaces and "  (replaces)" or ""), { small = true }, function()
			if e.module and e.module.Parent then Editor.Open(e.module, e.line) end
		end)
	end
	for _, p in ipairs(problems) do
		UI.Item(section, ("line %d: %s"):format(p.line or 1, p.text), { small = true, color = "WarningText" }, function()
			if p.module and p.module.Parent then Editor.Open(p.module, p.line) end
		end)
	end
end

local function drawSnippets(list, ctx)
	UI.Clear(list)
	local words = {}
	for w in string.lower(snippetSearch):gmatch("%S+") do table.insert(words, w) end
	for _, group in ipairs(Snippets.Groups()) do
		local section = nil
		for _, s in ipairs(Snippets.LIST) do
			if s.group == group then
				local hay = string.lower(s.title .. " " .. s.desc .. " " .. s.code .. " " .. group)
				local ok = true
				for _, w in ipairs(words) do
					if not string.find(hay, w, 1, true) then ok = false break end
				end
				if ok then
					-- Searching, every group with a match is open (a title of
					-- its own, so a group folded earlier does not hide it).
					if not section then
						section = UI.Section(list, #words > 0 and (group .. "  -- matches") or group, #words == 0)
					end
					UI.Label(section, s.title, { bold = true })
					UI.Label(section, s.desc, { dim = true, small = true })
					local preview = s.code:match("^[^\n]*") .. (s.code:find("\n") and "  ..." or "")
					UI.Label(section, preview, { small = true, color = "DimmedText" })
					local row = UI.Row(section)
					UI.Button(row, "Insert at cursor", function()
						local code = s.code
						if s.kind == "code" then
							local has
							code, has = withAlias(code)
							insert(code, ctx, s.title)
							if not has then
								ctx.setStatus("Inserted. It calls the engine G: add  local G = ctx.Glacier  above it if the script has no G yet.")
							end
						else
							insert(code, ctx, s.title)
						end
					end, { width = 120 })
					if s.kind == "module" then
						UI.Button(row, "New on selection", function() newModule(s, ctx) end, { width = 120 })
					end
				end
			end
		end
	end
end

-- ctx: setStatus(text, isError), rebuild()
function CodeTab.Render(body, ctx)
	local status = Editor.Status()
	local editor = UI.Section(body, "In the script editor")
	local row = UI.Row(editor)
	UI.Label(row, status.autocomplete and "Autocomplete: on" or "Autocomplete: off", { width = UDim.new(1, -96) })
	UI.Button(row, status.autocomplete and "Turn off" or "Turn on", function()
		local on = Editor.SetAutocomplete(not Editor.Status().autocomplete)
		if not on and not Editor.Status().autocomplete then
			ctx.setStatus("Autocomplete is off (or this Studio cannot take a plugin's)")
		end
		ctx.rebuild()
	end, { width = 90 })
	UI.Label(editor, "Type G.  ctx.  Config.  or inside On(\"  SoundKeyAt(\"  GetAttribute(\"  HasTag(x, \"  GiveWeapon(p, \"  SpawnNPC(\"  SetPower(\"  and the engine's names come up, each with its comment. A new line in a Behavior's server or client table offers its hooks, ready to fill.",
		{ dim = true, small = true })
	UI.Label(editor, status.analysis
		and "Warnings: in Script Analysis as you type (unknown facade names, signals, sound keys, cvars, hooks)."
		or "Warnings: this Studio does not let a plugin add them to Script Analysis -- use Check code below.",
		{ dim = true, small = true })

	-- CHECK CODE
	local check = UI.Section(body, "Check code")
	local crow = UI.Row(check)
	UI.Button(crow, "Check packs and maps", function()
		CodeIndex.Invalidate()
		findings = Lint.All()
		ctx.rebuild()
	end, { width = 160 })
	UI.Label(crow, findings and (#findings == 0 and "Nothing found." or (#findings .. " found")) or "Not run yet.",
		{ width = UDim.new(1, -166) })
	if findings and #findings > 0 then
		UI.Label(check, "Click one to open the script at that line (or select the thing).", { dim = true, small = true })
		for i, f in ipairs(findings) do
			if i > 100 then
				UI.Label(check, ("... and %d more"):format(#findings - 100), { dim = true, small = true })
				break
			end
			if f.script then
				UI.Item(check, ("%s:%d  %s"):format(f.script:GetFullName(), f.line, f.message),
					{ small = true, color = "WarningText" }, function()
						if f.script.Parent then Editor.Open(f.script, f.line) end
					end)
			else
				UI.Item(check, f.message, { small = true, color = "WarningText" }, function()
					if f.inst and f.inst.Parent then Selection:Set({ f.inst }) end
				end)
			end
		end
	elseif not findings then
		UI.Label(check, "Reads every script in your packs and maps for names the engine does not have: Glacier.SpawnNpc, G.On(\"PowerChange\"), SoundKeyAt(\"door_opn\"), Config.Set(\"sensitivty\"), a Behavior's OnUsed -- each with the nearest real one.",
			{ dim = true, small = true })
	end

	-- SOUNDS
	renderSounds(UI.Section(body, "Sounds"), ctx)

	-- SNIPPETS
	local snip = UI.Section(body, "Snippets")
	local srow = UI.Row(snip)
	local sbox = UI.TextBox(srow, "Search snippets: power, door, save, npc...", UDim.new(1, 0))
	sbox.Text = snippetSearch
	UI.Label(snip, "Insert puts it at the cursor of the script you have open, in the name that script calls the engine by. New on selection makes a whole module the selected thing's Behavior (or, with a pack selected, a System).",
		{ dim = true, small = true })
	local slist = UI.Block(snip)
	drawSnippets(slist, ctx)
	sbox:GetPropertyChangedSignal("Text"):Connect(function()
		snippetSearch = sbox.Text
		drawSnippets(slist, ctx)
	end)

	-- REFERENCE
	local ref = UI.Section(body, "Reference")
	local rrow = UI.Row(ref)
	local rbox = UI.TextBox(rrow, "Search: a function, signal, cvar, sound, tag, attribute...", UDim.new(1, 0))
	rbox.Text = refSearch
	UI.Label(ref, "Read from this place's engine and packs. Click one to insert it at the cursor.", { dim = true, small = true })
	local rlist = UI.Block(ref)
	drawReference(rlist, ctx)
	rbox:GetPropertyChangedSignal("Text"):Connect(function()
		refSearch = rbox.Text
		drawReference(rlist, ctx)
	end)
end

return CodeTab
