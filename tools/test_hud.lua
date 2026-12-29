-- tools/test_hud.lua: the engine's own HUD (Player/Hud and AmmoHud, the real
-- ones) with no pack's device up and with one, against Glacier as it really is:
-- reading what it has not got is an error (Glacier.luau's own metatable), so
-- "no device" must be something it has. Run by tools/check_place.py.
--
--   lua5.1 tools/test_hud.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/src/" .. path)) local s = f:read("*a") f:close() return s end

function math.clamp(v, a, b) return math.max(a, math.min(b, v)) end
function table.clear(t) for k in pairs(t) do t[k] = nil end end
typeof = type
local clock = 100
os = setmetatable({ clock = function() return clock end }, { __index = os })
local function pair(x, y) return { X = x, Y = y } end
Vector2 = { new = pair, zero = pair(0, 0) }
Rect = { new = function(a, b, c, d) return { Min = pair(a, b), Max = pair(c, d) } end }
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
local function udim2(a, b, c, d) return { a, b, c, d, X = UDim.new(a, b), Y = UDim.new(c, d) } end
UDim2 = { new = udim2, fromOffset = function(x, y) return udim2(0, x, 0, y) end, fromScale = function(x, y) return udim2(x, 0, y, 0) end }
local function colour(r, g, b) return { r, g, b, Lerp = function(s) return s end } end
Color3 = { new = colour, fromRGB = colour }
ColorSequence = { new = function(t) return t end }
NumberSequence, ColorSequenceKeypoint, NumberSequenceKeypoint = ColorSequence, { new = pair }, { new = pair }
Enum = setmetatable({}, { __index = function(t, k) local e = setmetatable({}, { __index = function(_, name) return name end }) rawset(t, k, e) return e end })
task = { spawn = function() end }

-- Things: a new TextLabel says "Label", as Roblox's does.
local labels, things = {}, {}
local function thing(class)
	local o = { ClassName = class, Visible = true, Enabled = true, attributes = {} }
	things[#things + 1] = o
	if class == "TextLabel" then o.Text = "Label" labels[#labels + 1] = o end
	function o:Destroy() self.gone = true end
	function o:GetAttribute(k) return self.attributes[k] end
	function o:SetAttribute(k, v) self.attributes[k] = v end
	function o:WaitForChild(k) return k end
	function o:FindFirstChild() return nil end
	return o
end
Instance = { new = thing }

local guns = {
	mp40 = { name = "MP40", slot = "primary", fireRate = 550, magSize = 32, maxReserve = 160, ammoType = "smg" },
	usp = { name = "USP", slot = "secondary", fireRate = 352, magSize = 12, maxReserve = 72, ammoType = "pistol" },
	Bayonet = { name = "Bayonet", slot = "melee", fireRate = 90, magSize = math.huge },
}
local State = { activeSlot = 1, slots = {} }
local slots = 4
local Glacier = {}
do
	-- Glacier.AmmoFace, what it is before anybody calls it, and the metatable: the real ones.
	local src = read("ReplicatedStorage/Glacier.luau")
	local face = assert(src:match("\n(Glacier%.ammoFace = .-\nfunction Glacier%.AmmoFace.-\nend\n)"))
	local meta = assert(src:match("\n(setmetatable%(Glacier, {.-\n}%)\n)"))
	assert(loadstring("local Glacier, IS_CLIENT, MODULES = ...\nlocal function resolve(name) error('unknown module ' .. tostring(name), 3) end\n" .. face .. meta))(Glacier, true, {})
end
local mounts = 0
local core, coreShown = nil, nil      -- what Player/CoreDial has up
local loaded = {
	Config = { Values = {}, cl_hud = true, cl_hotbar = true },
	Inventory = { SLOT_COUNT = 10, ShownCount = function() return slots end, FreeSlots = function() return false end, SlotName = function(i) return "slot " .. i end,
		Get = function(s, i) return s.slots[i] end, AmmoType = function(item) return guns[item.class].ammoType end, Reserve = function(_, item) return item.reserve end },
	AmmoTypes = { Def = function(k) return { name = string.upper(k) .. " Ammo" } end },
	ItemRegistry = { Stats = function(c) return guns[c] end, BaseOf = function(c) return c end },
	Glacier = Glacier, State = State,
	Input = { KeyMark = function(c) return (c:gsub("slot", ""):gsub("%+reload", "R")) end, UsingPad = function() return false end },
	GunLevels = { On = function() return true end, Loaded = function() return true end, Get = function() return 100, 3, 40, 200 end, LastGain = function() return 0, math.huge end },
	MyCareer = { LastGain = function() return 0, math.huge end },
	CoreDial = { Face = function() return core end, Shown = function(on) coreShown = on end },
	HudMotion = { Mount = function() mounts = mounts + 1 local m = thing("Frame") m.mount = true return m end,
		Holds = function(o) while o do if o.mount then return true end o = o.Parent end return false end },
}
game = { GetService = function(_, name) return name == "Players" and { LocalPlayer = thing("Player") } or thing(name) end }
local gameModules = { WaitForChild = function(_, k) return k end }
game.GetService = function(_, name)
	if name == "Players" then return { LocalPlayer = thing("Player") } end
	return { WaitForChild = function(_, k) return k == "GlacierModules" and gameModules or k end, FindFirstChild = function() return nil end }
end
local here = setmetatable({ WaitForChild = function(_, k) return k end }, { __index = function(_, k) return k end })
script = { Parent = here }
require = function(name) return assert(loaded[name], name) end
loaded.HudImages = assert(loadstring(read("ReplicatedStorage/GlacierModules/HudImages.luau")))()
loaded.HudKit = assert(loadstring(read("ReplicatedStorage/GlacierModules/HudKit.luau")))()
-- (No model to look at here: it says the name.)
loaded.ItemPicture = { Make = function(parent) local p = thing("ImageLabel") p.Parent = parent return { inst = p, seen = false, Fade = function() end, Destroy = function() p:Destroy() end } end }
loaded.PackMenu = { Now = function() return nil end }
loaded.ButtonIcons = assert(loadstring(read("ReplicatedStorage/GlacierModules/ButtonIcons.luau")))()
loaded.ButtonIcons.SHEET = 0
local TouchHud, onPhone = assert(loadfile(root .. "/tools/phone_standin.lua"))()(root)
loaded.TouchHud = TouchHud
loaded.AmmoHud = assert(loadstring(read("ServerScriptService/Glacier1/Player/AmmoHud.luau")))()
loaded.Hotbar = assert(loadstring(read("ServerScriptService/Glacier1/Player/Hotbar.luau")))()
local Hud = assert(loadstring(read("ServerScriptService/Glacier1/Player/Hud.luau")))()

local function said(text)
	for _, l in ipairs(labels) do if not l.gone and tostring(l.Text):find(text, 1, true) then return l end end
	return nil
end
local function frame(what)
	clock = clock + 1 / 60
	local ok, err = pcall(Hud.Update)
	check(ok, what .. ": " .. tostring(err))
end

check(not pcall(function() return Glacier.notThere end), "Glacier says so when it has not got something")
check(pcall(function() return Glacier.ammoFace end), "but a device that is not up can be asked for")
Hud.Init()
check(said("Label") == nil, "nothing on it says Label before it is filled in")
frame("no body")

-- In a match: two slots shown, a gun in hand, no device.
slots = 2
State.playerBody, State.playerPuppet = {}, thing("Model")
State.playerPuppet.Parent, State.playerPuppet.attributes.Health = {}, 100
frame("nothing in hand")
State.slots = { { class = "mp40", usesAmmo = true, ammo = 32, reserve = 160 }, { class = "usp", usesAmmo = true, ammo = 12, reserve = 72 }, { class = "Bayonet" } }
State.currentWeaponStats, State.currentAmmo, State.reserveAmmo = guns.mp40, 32, 160
frame("a gun")
check(said("32<font") and said("160</font>") and said("32/160") and said("USP") and said("12/72"), "its rounds, and the slots")
check(said("MP40  ") and said("LV 3"), "its name and level")
-- IT IS TURNED as you look round: nothing on it may be a picture in nine pieces (their cuts
-- show), nor cut off by a frame (turned, that cuts nothing).
do
	local plates, cut, clip = 0, 0, 0
	for _, o in ipairs(things) do
		if not o.gone and o.attributes.Piece then
			plates = plates + 1
			if o.ScaleType == "Slice" then cut = cut + 1 end
		end
		if o.ClipsDescendants then clip = clip + 1 end
	end
	check(plates >= 8 and cut == 0, ("%d plates, %d of them in nine pieces"):format(plates, cut))
	check(clip == 0, "nothing cut off by a frame: " .. clip)
	local function bar() for _, o in ipairs(things) do if o.attributes.Piece == "fill" and not o.gone then return o end end end
	local full, wide = bar().Size.X.Offset, bar().ImageRectSize.X
	State.playerPuppet.attributes.Health = 25
	frame("hurt")
	check(math.abs(bar().Size.X.Offset - full / 4) < 0.01 and math.abs(bar().ImageRectSize.X - wide / 4) < 0.01 and bar().Visible, "a quarter of your health is a quarter of the bar, not squeezed")
	State.playerPuppet.attributes.Health = 0
	frame("none left")
	check(not bar().Visible, "none, nothing")
	State.playerPuppet.attributes.Health = 100
	frame("whole again")
	check(bar().Size.X.Offset == full and bar().ImageRectSize.X == wide and bar().Visible, "and all of it")
	-- Off the moving HUD it keeps its corners whatever its shape.
	local still = loaded.HudKit.Plate(thing("Frame"), "panel", { Size = UDim2.fromOffset(600, 60) })
	check(still.ScaleType == "Slice", "a panel that stays put is still in nine")
	still:Destroy()
end
State.currentAmmo = 5
frame("low")
check(said("to reload") and said("to reload").Visible, "Press R to reload")
State.activeSlot, State.currentWeaponStats, State.currentAmmo, State.reserveAmmo = 3, guns.Bayonet, math.huge, math.huge
frame("a blade")

-- A device, and then none again.
local drawn = 0
Glacier.AmmoFace({ names = true, draw = function(_, held) drawn = drawn + 1 check(held.class == "mp40", "told what is held") end })
State.activeSlot, State.currentWeaponStats, State.currentAmmo, State.reserveAmmo = 1, guns.mp40, 30, 160
frame("a device")
check(drawn == 1 and not said("30<font").Visible, "it draws the ammo, the engine does not")
Glacier.AmmoFace(nil)
State.currentAmmo = 29
frame("the device gone")
check(drawn == 1 and said("29<font") and said("29<font").Visible, "and the engine's is back")
check(not pcall(Glacier.AmmoFace, {}), "a face needs a draw")

-- The engine's own dial (Player/CoreDial): there when no mode has one, out of the way
-- when one has.
local mine, theirs = 0, 0
core = { names = true, draw = function(_, held) mine = mine + 1 check(held.kind == "pistol" or held.kind == "rifle", "told the kind of round") end }
frame("the engine's dial")
check(mine == 1 and coreShown == true and not said("29<font").Visible, "it draws the ammo")
Glacier.AmmoFace({ draw = function() theirs = theirs + 1 end })
frame("a mode's over it")
check(mine == 1 and theirs == 1, "a mode's own goes first")
Glacier.AmmoFace(nil)
State.menuOpen = true
frame("the menu")
check(coreShown == false, "away with the HUD")
State.menuOpen, core = false, nil
frame("neither")
check(said("29<font").Visible, "the plain ammo")


-- On a phone: up at the top, smaller, and the bar only what you have.
local function shownCells() local c = 0 for _, o in ipairs(things) do if o.Name and tostring(o.Name):find("^Slot%d") and not o.gone and not (o.Parent and o.Parent.gone) and o.Visible then c = c + 1 end end return c end
slots = 5
frame("five slots")
check(shownCells() == 5, "a desk shows every slot: " .. shownCells())
onPhone(true)
frame("a phone")
local plan = TouchHud.Now()
check(shownCells() == 3, "a phone the three it has: " .. shownCells())
local at = said("29<font").Parent
check(at.AnchorPoint.X == 1 and at.AnchorPoint.Y == 0 and at.Position[2] == plan.device.right - 6, "its ammo at the top")
onPhone(false)
frame("a desk again")
check(shownCells() == 5 and at.AnchorPoint.Y == 1, "and back")

print(("%d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
