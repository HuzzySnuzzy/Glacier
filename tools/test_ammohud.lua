-- tools/test_ammohud.lua: the rounds, count, grenades and warnings bottom
-- right (Player/AmmoHud), and that its picture's pieces are laid out right
-- (GlacierModules/HudImages).
--   lua5.1 tools/test_ammohud.lua .

local root = arg[1] or "."
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1 print("FAIL: " .. what) end end

function math.clamp(v, a, b) return math.max(a, math.min(b, v)) end
Vector2 = { new = function(x, y) return { X = x, Y = y } end }
Rect = { new = function(a, b, c, d) return { Min = Vector2.new(a, b), Max = Vector2.new(c, d) } end }
UDim = { new = function(s, o) return { s, o } end }
UDim2 = { new = function(a, b, c, d) return { X = b, Y = d } end, fromOffset = function(x, y) return { X = x, Y = y } end, fromScale = function() return { X = 0, Y = 0 } end }
local function colour(r, g, b) return { r, g, b, Lerp = function(s) return s end } end
Color3 = { new = colour, fromRGB = colour }
ColorSequence = { new = function(t) return t end }
NumberSequence = ColorSequence
ColorSequenceKeypoint = { new = function(...) return { ... } end }
NumberSequenceKeypoint = ColorSequenceKeypoint
Enum = setmetatable({}, { __index = function(t, k) local e = setmetatable({}, { __index = function(_, n) return n end }) rawset(t, k, e) return e end })
local made = {}
Instance = { new = function(class) local o = { ClassName = class, Visible = true, SetAttribute = function() end } made[#made + 1] = o return o end }
local Images = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HudImages.luau"))()
local Icons = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/ButtonIcons.luau"))()
Icons.SHEET = 0
game = { GetService = function() return { WaitForChild = function() return { WaitForChild = function(_, k) return k end } end } end }
local Touch = { Now = function() return nil end }
script = { Parent = { WaitForChild = function(_, k) return k end } }
require = function() return { Holds = function() return true end } end
local Kit = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HudKit.luau"))()
require = function(k) return k == "ButtonIcons" and Icons or k == "HudKit" and Kit or k == "TouchHud" and Touch or Images end
local function fresh()
	made = {}
	return assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/AmmoHud.luau"))()
end
local Ammo = fresh()

-- THE SHEET ------------------------------------------------------------------------
local list = {}
for name, p in pairs(Images.PIECES) do
	check(p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= 1024 and p[2] + p[4] <= 1024, name .. " is on the sheet")
	list[#list + 1] = { name, p }
end
for i = 1, #list do
	for j = i + 1, #list do
		local a, b = list[i][2], list[j][2]
		check(a[1] + a[3] <= b[1] or b[1] + b[3] <= a[1] or a[2] + a[4] <= b[2] or b[2] + b[4] <= a[2], list[i][1] .. " and " .. list[j][1] .. " are apart")
	end
end

-- WHICH ROUND ------------------------------------------------------------------------
check(Ammo.Kind({ ammoType = "shotgun" }) == "shell" and Ammo.Kind({ ammoType = "ar" }) == "rifle" and Ammo.Kind({ ammoType = "sniper" }) == "big", "by its ammo")
check(Ammo.Kind({ ammoType = "pg7", projectile = { explode = {} } }) == "rocket" and Ammo.Kind({ projectile = { speed = 90 } }) == "knife", "a launcher's, a thrown knife")
check(Ammo.Kind({ fireMode = "charge", ammoType = "tungstenrod" }) == "rod" and Ammo.Kind({ slot = "secondary" }) == "pistol" and Ammo.Kind(nil) == "rifle", "a charge gun's, a sidearm's, anything's")
check(Ammo.Kind({ hudRound = "shell", ammoType = "ar" }) == "shell" and Ammo.Kind({ hudRound = "nothing", ammoType = "ar" }) == "rifle", "its own, if it names one there is")

-- HOW THEY FIT ------------------------------------------------------------------------
for _, kind in ipairs({ "pistol", "rifle", "shell", "big", "rocket", "rod", "knife" }) do
	for _, n in ipairs({ 1, 3, 7, 8, 20, 30, 31, 45, 75, 100, 150, 151, 250, 1000 }) do
		local p = Ammo.Layout(n, 300, 28, Images.Shape(kind))
		check(p.per * (p.w + 1) - 1 <= 300 and p.rows * (p.h + 2) - 2 <= 28 and p.shown * p.each >= n and p.per * p.rows >= p.shown and p.w >= 2, ("%d %s fit"):format(n, kind))
	end
end
check(Ammo.Layout(30, 300, 28, Images.Shape("rifle")).rows == 1 and Ammo.Layout(150, 300, 28, Images.Shape("rifle")).each == 1, "thirty in a row, a belt round for round")

-- LOW ------------------------------------------------------------------------------------
local function low(...) local a, b = Ammo.Low(...) return tostring(a) .. " " .. tostring(b) end
check(low(30, 90, 30) == "false nil" and low(8, 90, 30) == "false nil" and low(7, 90, 30) == "true reload", "a quarter left")
check(low(7, 0, 30) == "true low" and low(0, 0, 30) == "true empty" and low(1, 5, 1) == "false nil" and low(0, 5, 1) == "true reload", "nothing to reload with; a gun of one round")
check(low(nil, 0, 30) == "false nil" and low(3, 0, math.huge) == "false nil", "no magazine")

-- DRAWN -----------------------------------------------------------------------------------
for _, sheet in ipairs({ 0, 5 }) do
	Images.SHEET = sheet
	local by = sheet > 0 and "pictures" or "plain"
	Ammo = fresh()
	local gui, right = { }, { }
	Ammo.Init(right, gui)
	local function named(n) for _, o in ipairs(made) do if o.Name == n then return o end end end
	local rounds, count, warn, name = named("Rounds"), named("Count"), named("LowAmmo"), named("Weapon")
	local function live()
		local n = 0
		for _, o in ipairs(made) do
			if o.Parent == rounds and o.Visible and ((o.Image or "") ~= "" and o.ImageTransparency == 0 or o.BackgroundTransparency == 0) then n = n + 1 end
		end
		return n
	end
	local gun = { class = "gun", slot = 1, stats = { name = "Trench Gun", magSize = 7, ammoType = "shotgun" }, mag = 7, reserve = 28, key = "R", note = " - LV 4" }
	check(Ammo.Update(10, gun, 2) == 1 and live() == 7 and name.Text == "Trench Gun - LV 4", by .. ": a full magazine, its name")
	check(count.Text:find("^7<") and count.Text:find("28"), by .. ": the count")
	gun.mag = 6
	Ammo.Update(10.05, gun, 2)
	Ammo.Update(10.1, gun, 2)
	Ammo.Update(10.5, gun, 2)
	check(live() == 6 and not warn.Visible, by .. ": one fired")
	local before = #made
	gun.mag = 1
	Ammo.Update(14, gun, 2)
	Ammo.Update(14.5, gun, 2)
	check(live() == 1 and warn.Visible and warn.Text:find("reload") and warn.Text:find("R<"), by .. ": low, and says to reload")
	check(name.TextTransparency == 1, by .. ": its name gone again")
	gun.reloading = true
	gun.mag = 3
	Ammo.Update(15, gun, 2)
	check(live() == 3 and not warn.Visible, by .. ": filling as it reloads, and no more said")
	gun.mag, gun.reserve, gun.reloading = 0, 0, false
	Ammo.Update(16, gun, 6)
	Ammo.Update(16.5, gun, 6)
	check(live() == 0 and warn.Text == "No ammo", by .. ": empty")
	check(#made == before, by .. ": nothing made as it is fired")
	local shown = 0
	for _, o in ipairs(made) do if o.Parent == named("Grenades") and o.ClassName == "ImageLabel" and o.Visible then shown = shown + 1 end end
	check(shown == 1, by .. ": six grenades, one and a number")
	Ammo.Update(17, { class = "belt", slot = 2, stats = { name = "LMG", magSize = 150, ammoType = "lmg" }, mag = 151, reserve = math.huge }, 0)
	check(live() == 151, by .. ": a belt, and one in the chamber")
	Ammo.Update(18, { class = "knife", slot = 3, stats = { name = "Knife", magSize = math.huge }, mag = math.huge }, 0)
	check(not rounds.Visible and count.Text == "" and not warn.Visible, by .. ": nothing for a knife")
	Ammo.Update(19, { class = "bandage", slot = 4, stats = { name = "Bandage" }, stack = 10 }, 0)
	check(count.Text == "x10", by .. ": a stack")
	-- Rounds picked up.
	local gained = named("Gained")
	right.AnchorPoint = { X = 1, Y = 1 }
	check(not gained.Visible, by .. ": nothing picked up")
	Ammo.Gained(30, 17, "AK-47")
	Ammo.Update(30.1, nil, 0)
	check(gained.Visible and gained.Text == "+17  AK-47" and gained.Position.Y < 0 and gained.TextTransparency == 0, by .. ": rounds picked up, said over the box")
	Ammo.Gained(30.5, 30, "AK-47")
	check(gained.Text == "+47  AK-47", by .. ": two guns, one after the other, together")
	Ammo.Gained(31, 5, "USP")
	check(gained.Text == "+5  USP", by .. ": another gun's, on its own")
	Ammo.Gained(31.1, 0, "USP")
	Ammo.Update(32.4, nil, 0)
	check(gained.Text == "+5  USP" and gained.TextTransparency > 0.3 and gained.Visible, by .. ": going")
	Ammo.Update(33, nil, 0)
	check(not gained.Visible, by .. ": gone")
	right.AnchorPoint = { X = 1, Y = 0 }
	Ammo.Gained(40, 5, "USP")
	check(gained.Text == "+5  USP" and gained.Position.Y > 60, by .. ": on a touch screen, under it")
	check(Ammo.Update(50, nil, 0) == 0 and count.Text == "", by .. ": empty hands")
end

-- A PACK'S OWN (Glacier.AmmoFace) --------------------------------------------------------
do
	local A = fresh()
	local box = { AnchorPoint = { X = 1, Y = 1 }, Position = { X = -20, Y = -20 } }
	A.Init(box, {})
	local function find(name) for _, o in ipairs(made) do if o.Name == name then return o end end end
	local gun = { class = "ak47", slot = 1, stats = { name = "AK-47", magSize = 30, ammoType = "ar" }, mag = 3, reserve = 90, key = "R" }
	A.Update(1, gun, 2)
	check(find("Count").Visible and find("Rounds").Visible and find("Grenades").Visible ~= false, "the engine's own")
	local told
	local face = { draw = function(...) told = { ... } end, anchor = "there", at = "over there" }
	A.Update(2, gun, 2, face)
	check(told and told[1] == 2 and told[2] == gun and told[3] == 2 and told[4] == true, "told what is held, the grenades, that it is low")
	check(not find("Count").Visible and not find("Rounds").Visible and not find("Grenades").Visible and not find("Back").Visible, "and the engine's own is away")
	check(box.AnchorPoint == "there" and box.Position == "over there", "the box where it wants it")
	check(find("LowAmmo").Visible and find("Weapon").TextTransparency < 1, "the warning and the gun's name still the engine's")
	check(told[5] == 0, "no tactical ones")
	A.Update(2.1, gun, 2, face, 3)
	check(told[3] == 2 and told[5] == 3, "tactical grenades, apart")
	-- One that has the gun's name on it: what goes with that, alone.
	face.names = true
	A.Update(2.2, { class = "usp", slot = 2, stats = { name = "USP", magSize = 12, ammoType = "pistol" }, mag = 12, reserve = 24, note = "  \194\183  Pistol  \194\183  LV 4" }, 0, face)
	check(find("Weapon").Text == "Pistol  \194\183  LV 4", "not its name twice: " .. tostring(find("Weapon").Text))
	A.Update(2.3, gun, 0, face)
	check(find("Weapon").Text == "", "and nothing if there is nothing to say")
	face.names = nil
	A.Home("home", "sweet home")
	A.Update(3, gun, 2, face)
	check(box.Position == "over there", "a new layout under it changes nothing yet")
	A.Update(4, gun, 2)
	check(find("Count").Visible and find("Rounds").Visible and find("Grenades").Visible and find("Back").Visible and box.Position == "sweet home", "given back: all of it, where it lives")
end

-- THE DEVICE ZOMBIES HAS FOR ONE (DialImages) ----------------------------------------------
do
	local D = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/DialImages.luau"))()
	local names = {}
	-- (The ball's two lots of frames, as pieces of the second sheet.)
	local core, b = {}, D.BALL
	for name, p in pairs(D.CORE_PIECES) do core[name] = p end
	core.ball = { 0, 0, b.across * b.size, math.ceil(b.frames / b.across) * b.size }
	core.fire = { 0, b.fire, core.ball[3], core.ball[4] }
	for _, set in ipairs({ D.PIECES, core }) do
		for name, p in pairs(set) do
			check(p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= 1024 and p[2] + p[4] <= 1024, "dial: " .. name .. " is on the sheet")
			for other, q in pairs(set) do
				check(name == other or p[1] + p[3] <= q[1] or q[1] + q[3] <= p[1] or p[2] + p[4] <= q[2] or q[2] + q[4] <= p[2], "dial: " .. name .. " and " .. other .. " are apart")
			end
		end
	end
	for what, piece in pairs(D.ICONS) do check(D.PIECES[piece], "dial: an icon of a " .. what) end
	for _, name in ipairs({ "up", "down", "left", "right", "icon_up", "icon_down", "icon_left", "icon_right", "channel", "lens", "slab", "window_up", "window_right", "window_down", "window_name" }) do
		local a = D.AT[name]
		check(a and a[1] >= 0 and a[2] >= 0 and a[1] + a[3] <= D.PIECES.body[3] and a[2] + a[4] <= D.PIECES.body[4], "dial: " .. name .. " is on the body")
	end
	for _, way in ipairs({ "up", "down", "left", "right" }) do
		check(D.AT[way][3] == D.PIECES[way][3] and D.AT[way][4] == D.PIECES[way][4], "dial: the plate " .. way .. " goes on as large as it is")
	end
	for _, file in ipairs({ "dial", "core" }) do
		local sheet = assert(io.open(root .. "/assets/hud/" .. file .. ".png", "rb")):read(24)
		check(sheet:byte(19) * 256 + sheet:byte(20) == 1024 and sheet:byte(23) * 256 + sheet:byte(24) == 1024, "dial: " .. file .. ".png is 1024 x 1024")
	end
	local image = {}
	Vector2 = { new = function(x, y) return { X = x, Y = y } end }
	D.SHEET = 0
	check(not D.Has() and D.Put(image, "body") == false and image.Image == nil, "dial: nothing without the sheet")
	D.SHEET, D.CORE = 12345678901234, 0
	check(not D.Has() and D.Put(image, "body") == false, "dial: nor without the second")
	D.CORE = 22345678901234
	check(D.Put(image, "body") and image.Image == "rbxassetid://12345678901234" and D.Put(image, "nothing") == false, "dial: and with them")
	check(D.Put(image, "pouch") and image.Image == "rbxassetid://22345678901234", "dial: the pouch, off its own")
	D.Frame(image, D.BALL.frames + 10)
	check(image.ImageRectOffset.X == 112 and image.ImageRectOffset.Y == 112, "dial: the ball's frames, and round again")
	D.Frame(image, 10, true)
	check(image.ImageRectOffset.Y == 112 + D.BALL.fire, "dial: and its fire's")
end

print(fails == 0 and "ammo hud: ok" or ("ammo hud: %d failed"):format(fails))
os.exit(fails == 0 and 0 or 1)
