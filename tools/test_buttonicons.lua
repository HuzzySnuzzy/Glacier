-- tools/test_buttonicons.lua: a controller's buttons as pictures in a line of
-- words (GlacierModules/ButtonIcons, the real one). Run by tools/check_place.py.
--
--   lua5.1 tools/test_buttonicons.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/" .. path, "rb")) local s = f:read("*a") f:close() return s end

local function pair(x, y) return { X = x, Y = y } end
Vector2 = { new = pair }
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
UDim2 = { new = function(a, b, c, d) return { X = UDim.new(a, b), Y = UDim.new(c, d) } end }
UDim2.fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end
UDim2.fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end
Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(e, name) local v = { Name = name } rawset(e, name, v) return v end })
	rawset(t, k, e)
	return e
end })
-- Things that tell when a property of theirs changes, as Roblox's do.
local function thing(class)
	local p, kids, wires, attributes = { ClassName = class, Name = class, Visible = true, AbsoluteSize = pair(0, 0) }, {}, {}, {}
	local o = {}
	function p.GetPropertyChangedSignal(_, k) return { Connect = function(_, fn) wires[k] = wires[k] or {} table.insert(wires[k], fn) end } end
	function p.FindFirstChildOfClass(_, c) for _, k in ipairs(kids) do if k.ClassName == c then return k end end end
	function p.SetAttribute(_, k, v) attributes[k] = v end
	function p.GetAttribute(_, k) return attributes[k] end
	function p.Kids() return kids end
	return setmetatable(o, { __index = p, __newindex = function(_, k, v)
		if k == "Parent" then table.insert(v.Kids(), o) end
		if p[k] == v then return end
		p[k] = v
		for _, fn in ipairs(wires[k] or {}) do fn() end
	end })
end
Instance = { new = thing }
local function label(props)
	local l = thing("TextLabel")
	l.Text, l.TextSize, l.TextTransparency, l.TextColor3, l.ZIndex, l.RichText, l.FontFace = "", 20, 0, "white", 3, true, "Oswald"
	l.TextXAlignment, l.TextYAlignment, l.AutomaticSize, l.Size = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Enum.AutomaticSize.None, UDim2.fromOffset(300, 24)
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local Icons = assert(loadstring(read("src/ReplicatedStorage/GlacierModules/ButtonIcons.luau"), "@ButtonIcons"))()
local uploaded = Icons.SHEET
local family = "xbox"
check(Icons.Family() == "xbox", "nothing to ask yet: an Xbox pad's names")
Icons.Family = function() return family end
local mark = Icons.Mark

-- THE SHEET, and its drawing ----------------------------------------------------------
local png = read("assets/hud/buttons.png")
local function size(at) return png:byte(at) * 16777216 + png:byte(at + 1) * 65536 + png:byte(at + 2) * 256 + png:byte(at + 3) end
local wide, high = size(17), size(21)
check(wide == 1024 and high <= 1024, "a sheet Roblox takes as it is")
Icons.SHEET = 7
local seen = {}
for _, f in ipairs({ "playstation", "xbox" }) do
	family = f
	for _, button in ipairs(Icons.ORDER) do
		local image, x, y, cell = Icons.Picture(button)
		check(image == "rbxassetid://7" and x + cell <= wide and y + cell <= high, f .. " " .. button .. " is on the sheet")
		check(not seen[x .. "," .. y], f .. " " .. button .. " has a place of its own")
		seen[x .. "," .. y] = true
		check(Icons.NAMES[f][button], f .. " " .. button .. " has a name")
	end
end
local drawn = {}
for name in read("tools/art/buttons.py"):match("ORDER = %[(.-)%]"):gmatch('"([%w]+)"') do table.insert(drawn, name) end
check(table.concat(drawn, " ") == table.concat(Icons.ORDER, " "), "drawn in the order it is read in")
for _, key in ipairs({ "buttona", "buttonb", "buttonx", "buttony", "buttonl1", "buttonr1", "buttonl2", "buttonr2", "buttonl3", "buttonr3",
	"buttonstart", "buttonselect", "dpadup", "dpaddown", "dpadleft", "dpadright" }) do
	check(Icons.Has(mark(key)), key .. ", which can be bound, has a picture")
end

-- WORDS -------------------------------------------------------------------------------
family = "playstation"
check(Icons.Plain("Hold " .. mark("buttonx") .. " to open") == "Hold Square to open", "by its name, on a PlayStation pad")
family = "xbox"
check(Icons.Plain("Hold " .. mark("buttonx") .. " to open") == "Hold X to open", "and on an Xbox one")
check(mark("f13") == "f13" and not Icons.Has("Hold E to open \194\183 2x"), "a key that is not a pad's is its name")

local p = Icons.Pieces('Hold <font color="#fff">' .. mark("buttonx") .. "</font> to <b>open</b>")
check(#p == 3 and p[1].text == "Hold" and p[1].after == 1 and p[2].button == "buttonx" and p[3].text == "to <b>open</b>" and p[3].before == 1,
	"cut at the button, and the colour that was only round it gone")
p = Icons.Pieces('<font color="#fff">' .. mark("buttonl1") .. " " .. mark("buttonr1") .. "</font> PAGE")
check(#p == 4 and p[1].button == "buttonl1" and p[2].text == "" and p[3].button == "buttonr1" and p[4].text == "PAGE", "two of them, with the space between")
for _, piece in ipairs(p) do check(not (piece.text or ""):find("font"), "no half of a tag") end

-- IN A LABEL --------------------------------------------------------------------------
local function row(l) for _, k in ipairs(l.Kids()) do if k.Name == "Buttons" then return k end end end
local function shown(l)
	local out = {}
	for _, k in ipairs(row(l) and row(l).Visible and row(l).Kids() or {}) do if k.Visible and k.LayoutOrder then out[#out + 1] = k end end
	table.sort(out, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	local s = {}
	for _, k in ipairs(out) do s[#s + 1] = k.ClassName == "TextLabel" and k.Text or (k.ClassName == "ImageLabel" and "#" or "_") end
	return table.concat(s, "|"), out
end
local l = label()
Icons.Write(l, "Hold " .. mark("buttonx") .. " to open")
local line, parts = shown(l)
check(line == "Hold|_|#|_|to open" and l.Text == "", "the words, with the picture among them: " .. line)
check(parts[3].Image == "rbxassetid://7" and parts[3].Size.X.Offset == 28 and parts[1].TextSize == 20 and parts[1].FontFace == "Oswald", "as tall as the words want, in the label's own letters")
check(row(l).Kids()[1].HorizontalAlignment.Name == "Center", "in the middle, like the label")
l.TextTransparency, l.TextColor3 = 0.6, "amber"
check(parts[3].ImageTransparency == 0.6 and parts[1].TextTransparency == 0.6 and parts[1].TextColor3 == "amber", "faded and coloured with it")

local x = parts[3].ImageRectOffset.X
family = "playstation"
Icons.Write(l, "Hold " .. mark("buttonx") .. " to open")
line, parts = shown(l)
check(line == "Hold|_|#|_|to open" and parts[3].ImageRectOffset.X ~= x or parts[3].ImageRectOffset.Y == 0, "the other pad's, once that is in hand")

local many = #row(l).Kids()
Icons.Write(l, mark("buttona"))
check(shown(l) == "#", "only a button")
Icons.Write(l, "Hold " .. mark("buttonx") .. " to open")
check(shown(l) == "Hold|_|#|_|to open" and #row(l).Kids() == many, "and back, with the same pieces")
Icons.Write(l, "Hold E to open")
check(shown(l) == "" and l.Text == "Hold E to open", "a keyboard again: plain words")
Icons.Write(l, "Hold " .. mark("buttonx") .. " to open")
check(shown(l) == "Hold|_|#|_|to open" and l.Text == "", "the pad again")

Icons.Write(label({ TextSize = 12 }), "or push " .. mark("rightstick"))
local small = label({ TextSize = 12 })
Icons.Write(small, mark("rightstick"))
check(select(2, shown(small))[1].Size.X.Offset == Icons.LEAST, "never too small to make out")

-- A label as wide as its words, under a screen drawn at 1.5.
local fit = label({ AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 0, 24) })
Icons.Write(fit, mark("buttonb") .. " BACK")
local pic = select(2, shown(fit))[1]
pic.AbsoluteSize = pair(pic.Size.X.Offset * 1.5, pic.Size.X.Offset * 1.5)
row(fit).AbsoluteSize = pair(120, 36)
check(fit.Size.X.Offset == 80, "is as wide as these: " .. fit.Size.X.Offset)
Icons.Write(fit, "BACKSPACE BACK")
check(fit.Size.X.Offset == 0, "and as its words again after")

-- Not uploaded: the names, as it was.
Icons.SHEET = 0
Icons.Write(l, "Hold " .. mark("buttonx") .. " to open")
check(l.Text == "Hold Square to open" and shown(l) == "", "no sheet: by name")
Icons.SHEET = uploaded

-- EVERY PROMPT WITH A MARK IN IT IS WRITTEN WITH Write (a mark in a plain Text is a box).
local list = io.popen('grep -rlE "KeyMark|\\.Mark\\(|mark\\(" "' .. root .. '/src" --include=*.luau')
for path in list:lines() do
	local text = read(path:sub(#root + 2))
	if not path:find("ButtonIcons.luau") and not path:find("Input.luau") and (text:find("KeyMark") or text:find("ButtonIcons")) then
		check(text:find("ButtonIcons%.Write") or text:find("icons%.Write") or text:find("hint = function%(pad%)") or text:find("AmmoHud%.Update"), path .. " writes its marks with Write")
		check(not text:find("%.Text = [^\n]*KeyMark") and not text:find("%.Text = [^\n]*ButtonIcons%.Mark"), path .. " puts no mark in a plain Text")
	end
end
list:close()

print(("buttonicons: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
