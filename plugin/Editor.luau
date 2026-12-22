-- ModuleScript: Editor
--
-- GLACIER IN STUDIO'S SCRIPT EDITOR (ScriptEditorService):
--
--   AUTOCOMPLETE  as you type, from CodeIndex (what this place's engine and
--                 packs have):
--                   G.  Glacier.  ctx.Glacier.   the facade, with each
--                                                function's own comment
--                   G.On("                       signals, and what they pass
--                   SoundKeyAt("                 sound keys
--                   Config.  Config.Set("  G.Get("   cvars
--                   :GetAttribute("  :SetAttribute("   attributes the
--                                                engine and packs read
--                   HasTag(x, "  GetTagged("     tags
--                   GiveWeapon(p, "  DropItem("  CountItem(p, "   items
--                   SpawnNPC("                   NPC kinds
--                   PowerOn("  SetPower("        the map's power grids
--                   ctx.                         what ctx carries, for the
--                                                kind of module this is
--                   a new line in a Behavior's server/client table, or a
--                   System's: the hooks, as ready-to-fill functions
--   WARNINGS      Lint's findings, in Script Analysis, as you type -- where
--                 this Studio lets a plugin add them.
--   INSERTING     text at the cursor of the script being edited (the Code
--                 tab's snippets and reference).
--
-- Everything is pcall'd: a Studio without these APIs just goes without.

local ScriptEditorService = game:GetService("ScriptEditorService")

local CodeIndex = require(script.Parent.CodeIndex)
local Lint = require(script.Parent.Lint)

local Editor = {}

local NAME = "GlacierDevTools"
local plugin = nil
local completeOn, analysisOn = false, false

local function kind(name)
	local ok, v = pcall(function() return Enum.CompletionItemKind[name] end)
	if ok then return v end
	return nil
end

--=====================================================================
-- AUTOCOMPLETE
--=====================================================================

local function contains(name, partial)
	if partial == "" then return true end
	return string.find(string.lower(name), string.lower(partial), 1, true) ~= nil
end

-- Which side of a Behavior table the cursor is in: the nearest
-- `server = {` or `client = {` above it.
local function sideAt(doc, line)
	for l = line - 1, math.max(line - 200, 1), -1 do
		local ok, text = pcall(function() return doc:GetLine(l) end)
		if not ok or type(text) ~= "string" then return nil end
		local side = text:match("^%s*(server)%s*=%s*{") or text:match("^%s*(client)%s*=%s*{")
		if side then return side end
		if text:match("^return%s*{") then return "top" end
	end
	return nil
end

local function completions(request, response)
	local document = request.textDocument and request.textDocument.document
	local script = request.textDocument and request.textDocument.script
	local pos = request.position
	if not (document and pos and response and response.items) then return response end
	local ok, line = pcall(function() return document:GetLine(pos.line) end)
	if not ok or type(line) ~= "string" then return response end
	local before = string.sub(line, 1, pos.character - 1)
	local index = CodeIndex.Get()
	if not index.engine then return response end

	local items = response.items
	local count = 0
	local function add(label, k, detail, doc, newText, partial)
		if count >= 120 then return end
		count = count + 1
		local start = pos.character - #(partial or "")
		table.insert(items, {
			label = label,
			kind = k,
			detail = detail,
			documentation = (doc and doc ~= "") and { value = doc } or nil,
			textEdit = {
				newText = newText or label,
				replace = {
					start = { line = pos.line, character = start },
					["end"] = { line = pos.line, character = pos.character },
				},
			},
		})
	end
	local function fromMap(map, partial, k, detailOf)
		for _, name in ipairs(CodeIndex.Names(map)) do
			if contains(name, partial) then
				local entry = map[name]
				add(name, k, detailOf and detailOf(entry) or nil, entry.doc, nil, partial)
			end
		end
	end

	-- INSIDE A STRING, by what it is the argument of.
	local partial
	partial = before:match("%.On%(%s*[\"']([%w_]*)$")
	if partial then
		fromMap(index.signals, partial, kind("Event"), function(e) return "signal" .. (e.side and (" (" .. e.side .. ")") or "") end)
		return response
	end
	partial = before:match("SoundKeyAt%(%s*[\"']([%w_]*)$")
	if partial then
		-- Whose each is: a key from another pack is only there while it is installed.
		local here = script and CodeIndex.PackName(CodeIndex.PackRootOf(script))
		for _, name in ipairs(CodeIndex.Names(index.sounds)) do
			if contains(name, partial) then
				local e = index.sounds[name]
				local detail, doc = "sound key", e.doc
				if e.from and e.from ~= "engine" then
					detail = "sound key (" .. tostring(e.from) .. ")"
					if e.from ~= here then
						doc = (doc or "") .. " Only there while " .. tostring(e.from) .. " is installed."
					end
				end
				add(name, kind("Constant"), detail, doc, nil, partial)
			end
		end
		return response
	end
	partial = before:match("Attribute%(%s*[\"']([%w_]*)$") or before:match("AttributeChangedSignal%(%s*[\"']([%w_]*)$")
	if partial then
		fromMap(index.attributes, partial, kind("Property"), function(e) return "attribute" .. (e.from and (", " .. e.from) or "") end)
		return response
	end
	partial = before:match("Tag%([^,]+,%s*[\"']([%w_]*)$") or before:match("GetTagged%(%s*[\"']([%w_]*)$")
		or before:match("GetInstance%a+Signal%(%s*[\"']([%w_]*)$")
	if partial then fromMap(index.tags, partial, kind("Class"), function(e) return "tag (" .. tostring(e.from) .. ")" end) return response end
	partial = before:match("%.Set%(%s*[\"']([%w_]*)$") or before:match("%.Get%(%s*[\"']([%w_]*)$")
		or before:match("%.GetDefault%(%s*[\"']([%w_]*)$") or before:match("%.OnChange%(%s*[\"']([%w_]*)$")
		or before:match("Config%.Values%[%s*[\"']([%w_]*)$")
	if partial then
		fromMap(index.cvars, partial, kind("Variable"), function(e) return ("cvar = %s  %s"):format(tostring(e.default), tostring(e.flags)) end)
		return response
	end
	partial = before:match("GiveWeapon%([^,]+,%s*[\"']([%w_]*)$") or before:match("CountItem%([^,]+,%s*[\"']([%w_]*)$")
		or before:match("TakeItem%([^,]+,%s*[\"']([%w_]*)$") or before:match("DropItem%(%s*[\"']([%w_]*)$")
		or before:match("Weapon%a*%(%s*[\"']([%w_]*)$")
	if partial then fromMap(index.items, partial, kind("Value"), function() return "item" end) return response end
	partial = before:match("SpawnNPC%(%s*[\"']([%w_]*)$") or before:match("DefineNPC%(%s*[\"']([%w_]*)$")
	if partial then fromMap(index.npcs, partial, kind("Value"), function() return "NPC kind" end) return response end
	partial = before:match("PowerOn%(%s*[\"']([%w_%-]*)$") or before:match("SetPower%(%s*[\"']([%w_%-]*)$")
	if partial then fromMap(index.grids, partial, kind("Value"), function() return "power grid" end) return response end
	partial = before:match("%.Await%(%s*[\"']([%w_]*)$") or before:match("%.Has%(%s*[\"']([%w_]*)$")
		or before:match("%.Try%(%s*[\"']([%w_]*)$")
	if partial then
		local modules = {}
		for name, m in pairs(index.members) do if m.kind == "module" then modules[name] = m end end
		fromMap(modules, partial, kind("Module"), function() return "module" end)
		return response
	end

	-- AFTER A DOT.
	local recv, member = before:match("([%a_][%w_%.]*)%.([%w_]*)$")
	if recv then
		local text = ""
		pcall(function() text = document:GetText() end)
		local glacier, config = Lint.AliasesOf(text)
		local root = recv:match("([%a_][%w_]*)$")
		if glacier[recv] or recv == "ctx.Glacier" or recv == "Glacier" then
			for _, name in ipairs(CodeIndex.Names(index.members)) do
				local m = index.members[name]
				if contains(name, member) then
					local k = m.kind == "function" and kind("Function") or (m.kind == "module" and kind("Module") or kind("Property"))
					local detail = CodeIndex.Signature(m) .. (m.side and ("  -- " .. m.side .. " only") or "")
					add(name, k, detail, m.doc, nil, member)
				end
			end
			return response
		end
		if config[recv] or recv == "Config" or recv == "Config.Values" then
			if recv ~= "Config.Values" then
				for name in pairs(index.configMembers) do
					if contains(name, member) then add(name, kind("Function"), "Config." .. name, nil, nil, member) end
				end
			end
			fromMap(index.cvars, member, kind("Variable"), function(e) return ("cvar = %s  %s"):format(tostring(e.default), tostring(e.flags)) end)
			return response
		end
		if root == "ctx" and recv == "ctx" then
			local k = CodeIndex.KindOf(script) or "behavior"
			for _, f in ipairs(CodeIndex.CTX[k] or CodeIndex.CTX.behavior) do
				if contains(f[1], member) then add(f[1], kind("Field"), "ctx." .. f[1], f[2], nil, member) end
			end
			return response
		end
		return response
	end

	-- A NEW LINE IN A BEHAVIOR'S OR A SYSTEM'S TABLE: its hooks.
	local indent, word = before:match("^(%s*)([%a_]*)$")
	if indent and script then
		local k = CodeIndex.KindOf(script)
		local hooks = k and CodeIndex.HOOKS[k]
		if hooks then
			local side = sideAt(document, pos.line)
			local list = (side and hooks[side]) or hooks.top
			if list then
				for _, h in ipairs(list) do
					if contains(h[1], word) then
						local inner = indent .. "\t"
						local text = ("%s = function(ctx)\n%s-- %s\n%s\nend,"):format(h[1], inner, h[2], inner)
						text = text:gsub("\nend,$", "\n" .. indent .. "end,")
						add(h[1], kind("Snippet"), (side or "top") .. " hook", h[2], text, word)
					end
				end
			end
		end
	end
	return response
end

--=====================================================================
-- WARNINGS
--=====================================================================

local function severity()
	local ok, v = pcall(function() return Enum.Severity.Warning end)
	if ok then return v end
	return nil
end

local function analyse(request)
	local result = { diagnostics = {} }
	local script = request and request.script
	if not (script and Lint.IsUserCode(script)) then return result end
	local text = nil
	pcall(function() text = ScriptEditorService:GetEditorSource(script) end)
	text = text or CodeIndex.SourceOf(script)
	if not text then return result end
	local sev = severity()
	for _, f in ipairs(Lint.Text(text, script)) do
		table.insert(result.diagnostics, {
			range = {
				start = { line = f.line, character = f.col },
				["end"] = { line = f.line, character = f.endCol },
			},
			code = "Glacier",
			message = f.message,
			severity = sev,
		})
	end
	return result
end

--=====================================================================
-- LIFE
--=====================================================================

function Editor.Init(p)
	plugin = p
	local wantComplete = true
	pcall(function()
		local v = plugin:GetSetting("GlacierDevTools_autocomplete")
		if v == false then wantComplete = false end
	end)
	if wantComplete then Editor.SetAutocomplete(true) end
	analysisOn = pcall(function()
		ScriptEditorService:RegisterScriptAnalysisCallback(NAME, 1, function(request)
			local ok, result = pcall(analyse, request)
			if ok then return result end
			return { diagnostics = {} }
		end)
	end)
	plugin.Unloading:Connect(function()
		pcall(function() ScriptEditorService:DeregisterAutocompleteCallback(NAME) end)
		pcall(function() ScriptEditorService:DeregisterScriptAnalysisCallback(NAME) end)
	end)
end

function Editor.SetAutocomplete(on)
	if on and not completeOn then
		completeOn = pcall(function()
			ScriptEditorService:RegisterAutocompleteCallback(NAME, 1, function(request, response)
				local ok, result = pcall(completions, request, response)
				if ok and result then return result end
				return response
			end)
		end)
	elseif not on and completeOn then
		pcall(function() ScriptEditorService:DeregisterAutocompleteCallback(NAME) end)
		completeOn = false
	end
	if plugin then pcall(function() plugin:SetSetting("GlacierDevTools_autocomplete", on) end) end
	return completeOn
end

function Editor.Status()
	return { autocomplete = completeOn, analysis = analysisOn }
end

-- The script being edited now, or nil.
function Editor.ActiveScript()
	local ok, s = pcall(function() return game:GetService("StudioService").ActiveScript end)
	if ok and s and s:IsA("LuaSourceContainer") then return s end
	return nil
end

-- `text` at the cursor of the script being edited, each line after the
-- first indented as the cursor's line is. Returns ok, why.
function Editor.Insert(text)
	local script = Editor.ActiveScript()
	if not script then return false, "open a script and put the cursor where it goes, then press Insert" end
	local doc = ScriptEditorService:FindScriptDocument(script)
	if not doc then return false, "that script is not open in the editor" end
	local ok, line, char = pcall(function() return doc:GetSelection() end)
	if not ok or not line then return false, "could not find the cursor" end
	local current = ""
	pcall(function() current = doc:GetLine(line) end)
	local indent = current:match("^(%s*)") or ""
	text = text:gsub("\n", "\n" .. indent)
	local done, why = false, nil
	local okEdit, err = pcall(function()
		done, why = doc:EditTextAsync(text, line, char, line, char)
	end)
	if not okEdit then return false, tostring(err) end
	if done == false then return false, tostring(why or "the editor refused the edit") end
	return true, script:GetFullName()
end

-- Open a script at a line.
function Editor.Open(script, line)
	if not plugin then return end
	pcall(function() plugin:OpenScript(script, line) end)
end

return Editor
