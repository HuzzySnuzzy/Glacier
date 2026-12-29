-- tools/test_loadscreen.lua: the loading screen (ReplicatedFirst/LoadLook and
-- LoadScreen, Player/TravelScreen; the real ones), outside Roblox: it is there
-- with no pictures or with them, its bar never goes back, it goes along to the
-- next server and is carried on with there, a teleport that fails leaves it up
-- while it is tried again, and it goes away once and for all. And THE MAP
-- (ReplicatedFirst/MapArrival, Player/MapLoading): one screen while joining, not
-- another after it, and no waiting for pieces the mode has put away. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_loadscreen.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.move = table.move or function(t, a, b, c, to) for i = a, b do to[c + i - a] = t[i] end return to end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end

--=====================================================================
-- A LITTLE OF ROBLOX: every property has to be one the class has
--=====================================================================
local now, sleeping = 0, {}
local function signal()
	local s = { fns = {} }
	function s:Connect(f) local c = { f = f } function c:Disconnect() c.f = nil end table.insert(s.fns, c) return c end
	function s:Fire(...) for _, c in ipairs({ unpack(s.fns) }) do if c.f then c.f(...) end end end
	function s:Live() local k = 0 for _, c in ipairs(s.fns) do if c.f then k = k + 1 end end return k end
	function s:Wait() coroutine.yield(0) end
	return s
end
local function resume(co, ...)
	local ok, w = coroutine.resume(co, ...)
	if not ok then error(debug.traceback(co, tostring(w))) end
	if coroutine.status(co) ~= "dead" then table.insert(sleeping, { at = now + (w or 0), co = co }) end
end
task = {
	spawn = function(f, ...) resume(coroutine.create(f), ...) end,
	delay = function(t, f) table.insert(sleeping, { at = now + t, co = coroutine.create(f) }) end,
	wait = function(t) coroutine.yield(t or 0) end,
}
os.clock = function() return now end
-- (One that what it calls can wait in, as Roblox's is.)
pcall = function(f, ...)
	local co = coroutine.create(f)
	local got = { coroutine.resume(co, ...) }
	while got[1] and coroutine.status(co) ~= "dead" do got = { coroutine.resume(co, coroutine.yield(got[2])) } end
	return unpack(got)
end

local GUI = "Name Parent Position Size AnchorPoint Visible BackgroundTransparency BackgroundColor3 BorderSizePixel "
local WORDS = GUI .. "Text TextSize TextColor3 TextTransparency TextStrokeTransparency TextXAlignment TextTruncate Font FontFace "
local HAS = {
	ScreenGui = "Name Parent IgnoreGuiInset ResetOnSpawn DisplayOrder ZIndexBehavior AbsoluteSize Enabled", Frame = GUI, TextLabel = WORDS, TextButton = WORDS .. "Activated ",
	CanvasGroup = GUI .. "GroupTransparency ",
	ImageLabel = GUI .. "Image ImageTransparency ScaleType IsLoaded ", UIScale = "Name Parent Scale", UIGradient = "Name Parent Rotation Transparency", UICorner = "Name Parent CornerRadius",
	Folder = "Name Parent",
}
local allowed = {}
for class, list in pairs(HAS) do allowed[class] = {} for k in list:gmatch("%S+") do allowed[class][k] = true end end
local I = {}
local M = {}
I.__index = function(o, k)
	if M[k] then return M[k] end
	local d = rawget(o, "_d")
	if k == "ClassName" then return d.Class end
	if d[k] ~= nil then return d[k] end
	for _, c in ipairs(rawget(o, "_c")) do if c.Name == k then return c end end
	if k ~= "Parent" and not allowed[d.Class][k] then error(("%s is not a valid member of %s"):format(tostring(k), d.Class), 2) end
	return nil
end
I.__newindex = function(o, k, v)
	local d = rawget(o, "_d")
	if not allowed[d.Class][k] then error(("%s is not a valid member of %s"):format(tostring(k), d.Class), 2) end
	if d.dead and k == "Parent" and v then error("the Parent of a destroyed one is locked", 2) end
	if k == "Parent" then
		if d.Parent then for i, c in ipairs(d.Parent._c) do if c == o then table.remove(d.Parent._c, i) break end end end
		if v then table.insert(v._c, o) end
	end
	d[k] = v
	if rawget(o, "_s")[k] then o._s[k]:Fire() end
end
local function vec(x, y) return { X = x, Y = y } end
local screenSize = vec(1600, 900)
Instance = { new = function(class)
	assert(allowed[class], class)
	local d = { Class = class, Name = class }
	if class == "ScreenGui" then d.AbsoluteSize = screenSize end
	if class == "ImageLabel" then d.IsLoaded, d.ImageTransparency = false, 0 end
	if class:find("Text") then d.TextTransparency, d.Text = 0, "" end
	if class == "TextButton" then d.Activated = signal() end
	return setmetatable({ _d = d, _c = {}, _a = {}, _s = {} }, I)
end }
function M.FindFirstChild(o, name) for _, c in ipairs(o._c) do if c.Name == name then return c end end end
function M.WaitForChild(o, name) return assert(o:FindFirstChild(name), name) end
function M.GetChildren(o) return { unpack(o._c) } end
function M.GetDescendants(o) local out = {} local function go(x) for _, c in ipairs(x._c) do out[#out + 1] = c go(c) end end go(o) return out end
function M.IsA(o, c) return o._d.Class == c end
function M.SetAttribute(o, k, v) o._a[k] = v end
function M.GetAttribute(o, k) return o._a[k] end
function M.GetPropertyChangedSignal(o, k) o._s[k] = o._s[k] or signal() return o._s[k] end
function M.Destroy(o) o.Parent = nil o._d.dead = true end
typeof = function(v) return getmetatable(v) == I and "Instance" or type(v) end
Color3 = { new = function(r, g, b) return { r, g, b } end, fromRGB = function(r, g, b) return { r, g, b } end }
Vector2 = { new = vec }
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
UDim2 = { new = function(a, b, c, d) return { X = UDim.new(a, b), Y = UDim.new(c, d) } end }
UDim2.fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end
UDim2.fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end
NumberSequenceKeypoint = { new = function(t, v) return { t, v } end }
NumberSequence = { new = function(t) assert(t[1][1] == 0 and t[#t][1] == 1, "a sequence goes from 0 to 1") return t end }
TweenInfo = { new = function() return {} end }
Font = { new = function() return {} end }
Enum = setmetatable({}, { __index = function(e, k) local t = setmetatable({}, { __index = function(t, v) local s = k .. "." .. v rawset(t, v, s) return s end }) rawset(e, k, t) return t end })
workspace = { CurrentCamera = { ViewportSize = screenSize } }

local beat, onTeleport = signal(), signal()
local playerGui = Instance.new("Folder")
local studio, given, arriving, data, removed, preloaded = false, {}, nil, nil, 0, {}
local plr = { WaitForChild = function() return playerGui end, OnTeleport = onTeleport }
local uis = { last = "Enum.UserInputType.Keyboard", LastInputTypeChanged = signal(), InputBegan = signal(), GetLastInputType = function(s) return s.last end, GetStringForKeyCode = function() return "ButtonCross" end }
local packs = {}
local look = nil
local RF = { WaitForChild = function(_, name) return name end, RemoveDefaultLoadingScreen = function() removed = removed + 1 end }
local services = {
	Players = { LocalPlayer = plr }, ReplicatedFirst = RF, UserInputService = uis, RunService = { Heartbeat = beat, IsStudio = function() return studio end },
	TweenService = { Create = function(_, o, _, goal) return { Play = function() for k, v in pairs(goal) do o[k] = v end end } end },
	TeleportService = { SetTeleportGui = function(_, gui) table.insert(given, gui) end, GetArrivingTeleportGui = function() return arriving end, GetLocalPlayerTeleportData = function() return data end },
	ReplicatedStorage = { GetAttribute = function(_, k) return packs[k] end, FindFirstChild = function() end, WaitForChild = function() return nil end, GetDescendants = function() return { { ClassName = "Sound" }, { ClassName = "MeshPart" }, { ClassName = "Folder" } } end },
	Lighting = { GetDescendants = function() return {} end }, SoundService = { GetDescendants = function() return {} end },
	ContentProvider = { PreloadAsync = function(_, list) table.insert(preloaded, list) if not list[1]._d then coroutine.yield(0.4) end end },
}
workspace.GetDescendants = function() return {} end
local loaded = false
game = { GetService = function(_, s) return assert(services[s], s) end, IsLoaded = function() return loaded end }
script = { Parent = RF }
local travel
local arrival, config = nil, { cl_maploading = true }
local others = { Config = { Get = function(k) return config[k] end }, Glacier = { MapImage = function() return "rbxassetid://5" end } }
require = function(name) return name == "LoadLook" and look or name == "MapArrival" and arrival or others[name] or error(name) end
local function run(sec)
	for _ = 1, math.floor(sec * 60 + 0.5) do
		now = now + 1 / 60
		local due, later = {}, {}
		for _, s in ipairs(sleeping) do table.insert(s.at <= now and due or later, s) end
		sleeping = later
		for _, s in ipairs(due) do resume(s.co) end
		beat:Fire(1 / 60)
	end
end
local function server(picture, logo)     -- a fresh client of a server
	look = assert(loadstring(read("src/ReplicatedFirst/LoadLook.luau"), "@LoadLook"))()
	look.PICTURE, look.LOGO = picture or 0, logo or 0
	arrival = assert(loadstring(read("src/ReplicatedFirst/MapArrival.luau"), "@MapArrival"))()
	travel = assert(loadstring(read("src/ServerScriptService/Glacier1/Player/TravelScreen.luau"), "@TravelScreen"))()
	for _, c in ipairs(playerGui:GetChildren()) do c:Destroy() end
	sleeping, given, preloaded, loaded, packs = {}, {}, {}, false, {}
	beat.fns, onTeleport.fns, uis.InputBegan.fns, uis.LastInputTypeChanged.fns = {}, {}, {}, {}
end
local screenCode = read("src/ReplicatedFirst/LoadScreen.client.luau"):gsub("([%w_%.]+) ([%+%-%*/])= ([^\n]+)", "%1 = %1 %2 %3")
local function join() resume(coroutine.create(assert(loadstring(screenCode, "@LoadScreen")))) end
local function up() return playerGui:FindFirstChild("GlacierLoadScreen") end
local function part(name) return up().Back.Over:FindFirstChild(name) end

--=====================================================================
-- JOINING
--=====================================================================
for _, pictures in ipairs({ false, true }) do
	local what = pictures and "with its pictures: " or "without: "
	server(pictures and 11 or 0, pictures and 12 or 0)
	arriving, data = nil, nil
	join()
	check(up() and removed > 0, what .. "up from the first frame, and Roblox's own gone")
	check(part("Logo"):IsA(pictures and "ImageLabel" or "TextLabel"), what .. "the name")
	check(pictures or part("Logo").Text == "ENFROSTED", what .. "in letters")
	check(not part("Skip").Visible, what .. "no Skip at once")
	local flakes = part("Snow"):GetChildren()
	local y = flakes[1].Position.Y.Scale
	local most, back, tips, stray = 0, false, {}, false
	local function go(sec)
		for _ = 1, sec * 30 do
			run(1 / 30)
			if not up() then return end
			local fill = part("Track").Fill.Size.X.Scale
			if fill < most - 1e-6 then back = true end
			most = math.max(most, fill)
			if part("Tip").TextTransparency < 0.5 then tips[part("Tip").Text] = true end
			for _, f in ipairs(flakes) do local p = f.Position if p.X.Scale < -0.11 or p.X.Scale > 1.04 or p.Y.Scale < -0.04 or p.Y.Scale > 1.04 then stray = true end end
		end
	end
	if pictures then
		local pic = up().Back.Picture
		check(pic.ImageTransparency == 1 and preloaded[1] and preloaded[1][1] == pic, what .. "asked for first, and not shown half drawn")
		go(0.5) pic._d.IsLoaded = true pic:GetPropertyChangedSignal("IsLoaded"):Fire() go(1)
		check(pic.ImageTransparency == 0, what .. "and faded in once it is here: " .. pic.ImageTransparency)
	else
		go(1.5)
	end
	check(part("Skip").Visible, what .. "then Skip")
	check(flakes[1].Position.Y.Scale ~= y, what .. "snow falls")
	check(part("Status").Text == "LOADING THE GAME...", what .. "says so: " .. part("Status").Text)
	loaded = true
	packs.GlacierPacksTotal, packs.GlacierPacksDone, packs.GlacierPacksReady, packs.GlacierPacksStatus = 3, 1, false, "Loading pack Zombies"
	go(20)
	check(part("Status").Text == "LOADING PACK ZOMBIES  (1 OF 3)", what .. "the packs: " .. part("Status").Text)
	check(most > 0.1 and most < 0.35, what .. "some of the way: " .. most)
	packs.GlacierPacksDone, packs.GlacierPacksReady = 3, true
	go(0.2)
	check(part("Status").Text:find("LOADING ASSETS") ~= nil, what .. "then the assets: " .. part("Status").Text)
	go(3)
	check(up() == nil, what .. "and then it is gone")
	check(not back, what .. "the bar never went back")
	check(not stray, what .. "no flake strays")
	local seen = 0 for _ in pairs(tips) do seen = seen + 1 end
	check(seen >= 3, what .. "tips, one after another: " .. seen)
	check(beat:Live() == 0 and uis.InputBegan:Live() == 0, what .. "and nothing of it runs on")
end
server()
join() run(1.2)
uis.last = "Enum.UserInputType.Gamepad1" uis.LastInputTypeChanged:Fire()
check(part("Skip").Text == "SKIP   CROSS", "Skip says which button: " .. part("Skip").Text)
uis.InputBegan:Fire({ KeyCode = "KeyCode.ButtonB" }) run(1) check(up() ~= nil, "not that one")
uis.InputBegan:Fire({ KeyCode = "KeyCode.ButtonA" }) run(1)
check(up() == nil, "that one lets you in")
uis.last = "Enum.UserInputType.Keyboard"
for _, size in ipairs({ { 1600, 900, 1 }, { 844, 390, 0.4333 }, { 390, 844, 0.4 }, { 3840, 2160, 2.4 } }) do
	screenSize = vec(size[1], size[2]) server() join() run(0.1)
	check(math.abs(up().Back.Over.Fit.Scale - size[3]) < 0.01, ("%d x %d: %s"):format(size[1], size[2], up().Back.Over.Fit.Scale))
end
screenSize = vec(1600, 900)

--=====================================================================
-- FROM ONE SERVER TO ANOTHER
--=====================================================================
server(11, 12)
travel.Going("LOOKING FOR A GAME", nil, nil)
travel.Going("JOINING", "HARDPOINT  /  ICEBREAKER", "mp", { "Hold the point.", "Watch the door." })
local gui = given[#given]
check(gui and gui == given[1] and gui.Name == "GlacierLoadScreen", "Roblox is given ours to show")
check(gui.Back.Over.Status.Text == "JOINING" and gui.Back.Over.Where.Text == "HARDPOINT  /  ICEBREAKER", "with where to")
check(gui.Back.Picture.ImageTransparency == 0 and gui.Back.Over.Logo.ImageTransparency == 0, "its pictures shown (nothing fades them in on the way)")
check(up() == nil, "but the menu stays, with its CANCEL, until it begins")
onTeleport:Fire(Enum.TeleportState.RequestedFromServer) onTeleport:Fire(Enum.TeleportState.Started)
check(up() == gui and beat:Live() == 1, "then it is up, and moving")
local gave = #given
onTeleport:Fire(Enum.TeleportState.Failed)
check(up() == gui and beat:Live() == 1 and #given == gave + 1, "it failed: still up, and Roblox given it afresh for the next try")
check(gui.Back.Over.Status.Text == "TRYING AGAIN", "saying so")
onTeleport:Fire(Enum.TeleportState.InProgress)
run(6.8)
check(up() == gui and beat:Live() == 1, "the next try: the same one")
local tip, flake, where = gui.Back.Over.Tip.Text, gui.Back.Over.Snow["3"].Position, gui.Back.Over.Where.Text
do
	local seen, own = {}, { ["Hold the point."] = true, ["Watch the door."] = true }
	for _, t in ipairs(look.TIPS) do own[t] = true end
	for t in string.gmatch(gui:GetAttribute("Tips") or "", "[^\n]+") do seen[t] = true end
	check(own[tip], "a tip there is: " .. tostring(tip))
	check(seen["Hold the point."] and seen["Watch the door."], "the game's own tips go along with the screen")
end
-- There: a fresh client, with what came along.
gui.Parent = nil
server(11, 12)
arriving, data = gui, { glacierGame = "mp" }
join()
check(up() == gui, "the other server carries on with that one")
check(#playerGui:GetChildren() == 1, "and has no other")
check(gui.Back.Over.Tip.Text == tip and gui.Back.Over.Where.Text == where, "the same tip, the same place")
check(math.abs(gui.Back.Over.Snow["3"].Position.Y.Scale - flake.Y.Scale) < 0.02, "the snow where it was")
check(gui.Back.Picture.ImageTransparency == 0, "the picture there all along")
loaded, packs.GlacierPacksReady = true, true
run(4)
check(up() == nil, "and lets you in")
-- One of an older look, or somebody else's: ours instead.
for _, odd in ipairs({ "old", "other", "broken" }) do
	server()
	local g = look.new().gui
	if odd == "old" then g:SetAttribute("Look", 0) elseif odd == "other" then g.Name = "Mine" else g.Back.Over.Track:Destroy() end
	arriving = g
	join() run(0.1)
	check(up() and up() ~= g and part("Track") ~= nil, odd .. ": a new one")
end
arriving, data = nil, nil

server()
travel.Going("JOINING", "X", "zm")
onTeleport:Fire(Enum.TeleportState.InProgress) run(44) check(up() ~= nil, "still up") run(2)
check(up() == nil, "still here after 45 seconds: it is taken down")
server()
travel.Going("JOINING", "X", "zm") travel.Going(nil)
onTeleport:Fire(Enum.TeleportState.InProgress) check(up() == nil, "called off: nothing goes up")
travel.Going("JOINING", "X", "zm") onTeleport:Fire(Enum.TeleportState.InProgress) onTeleport:Fire(Enum.TeleportState.Failed) travel.Going(nil)
check(up() == nil and beat:Live() == 0, "given up on: down")
travel.Going("BACK TO THE MAIN MENU") onTeleport:Fire(Enum.TeleportState.InProgress)
check(up() ~= nil and part("Where").Text == "", "and home, later")
server() studio = true
travel.Going("STARTING HERE (STUDIO)", "X", "zm")
check(#given == 0, "in Studio nobody is sent anywhere")

--=====================================================================
-- THE MAP
--=====================================================================
-- What a server's map does, as a client sees it: `list` of when (seconds from now) how
-- many of its pieces are here.
studio = false
local live, pieces, told = nil, 0, {}
services.CollectionService = { GetTagged = function() return live and { live } or {} end }
workspace.GetServerTimeNow = function() return now + 5000 end
local render = signal()
services.RunService.RenderStepped = render
services.ReplicatedStorage.GetAttributeChangedSignal = function(_, k) told[k] = told[k] or signal() return told[k] end
services.ReplicatedStorage.WaitForChild = function(_, k) return { WaitForChild = function(_, j) return j end, _name = k } end
services.ReplicatedStorage.FindFirstChild = function() return nil end
do
	local old = require
	require = function(v) return type(v) == "table" and others[v._name] or old(v) end
end
RF.WaitForChild = RF.WaitForChild or function(_, k) return k end
task.defer = function(f) table.insert(sleeping, { at = now, co = coroutine.create(f) }) end
local function map(parts, least)
	live = { Name = "TY_IceWorks", IsDescendantOf = function() return pieces > 0 end, GetDescendants = function() local t = {} for i = 1, pieces do t[i] = i end return t end }
	packs.MapLoadName, packs.MapLoadParts, packs.MapLoadMin, packs.MapLoadAt = "TY_IceWorks", parts, least or 3, now + 5000
	packs.MapLoadId = (packs.MapLoadId or 0) + 1
	if told.MapLoadId then told.MapLoadId:Fire() end
end
local loading
local function client()          -- (the game's own scripts, once it is in)
	told = {}
	render.fns = {}
	loading = assert(loadstring(read("src/ServerScriptService/Glacier1/Player/MapLoading.luau"), "@MapLoading"))()
	loading.Init()
end
local function second() local g = playerGui:FindFirstChild("GlacierMapLoading") return g ~= nil and g.Enabled end
-- Runs until neither is up: how long that took, and whether the second was ever seen: on
-- with no join screen over it.
local function until_(most)
	local from, seen = now, false
	while now - from < most do
		run(1 / 30)
		render:Fire(1 / 30)
		if second() and not up() then seen = true end
		if not up() and not second() then break end
	end
	return now - from, seen
end
-- THE TYCOON: 8428 pieces, over half of them put away by the mode as it starts.
for _, recount in ipairs({ true, false }) do
	local what = recount and "counted again: " or "never counted again: "
	server() pieces = 0
	packs.GlacierPacksReady, packs.GlacierModeReady = false, false
	join() run(0.5)
	loaded = true
	client()
	run(1)
	packs.GlacierPacksReady = true
	map(8428) pieces = 4100
	run(0.3)
	packs.GlacierModeReady = true
	if recount then packs.MapLoadParts = 4100 end
	local took, seen = until_(60)
	check(not seen, what .. "no second screen after the first")
	check(took < 4, what .. ("in after %.1f s, not 28"):format(took))
end
-- The join screen waits for the mode, and for the map it loads.
server() pieces = 0
packs.GlacierPacksReady, packs.GlacierModeReady, loaded = true, false, true
join() client() run(3)
check(up() and part("Status").Text == "STARTING THE GAME...", "waits for the mode: " .. tostring(up() and part("Status").Text))
map(1000) packs.GlacierModeReady = true
local slow = 0
for i = 1, 40 do pieces = i * 25 run(0.1) render:Fire(0.1) if up() then slow = slow + 1 end end
check(slow >= 36, "and for its map as it comes in: " .. slow)
local _, seen = until_(20)
check(not seen and not up(), "and that was the only screen")
-- A mode that never says so, or nothing to wait for.
server() pieces, live = 0, nil
packs.GlacierPacksReady, packs.GlacierModeReady, loaded = true, false, true
join() client()
local took = until_(60)
check(took > 6 and took < 12, ("a mode that never starts: in all the same, after %.1f"):format(took))
server() pieces = 500 map(500)
packs.GlacierPacksReady, packs.GlacierModeReady, loaded = true, false, true
join() client()
took = until_(60)
check(took > 6 and took < 12, ("nor with a map up already: %.1f"):format(took))
server() pieces, live = 0, nil
packs.GlacierPacksReady, loaded = true, true
join() client()
took = until_(60)
check(took < 3, ("the menu, no mode and no map: %.1f"):format(took))
-- Skipped, with the map still coming: its own screen, until it is in and no longer.
server() pieces = 0
packs.GlacierPacksReady, loaded = true, true
join() client() run(1.2) map(1000) pieces = 100 run(0.2) render:Fire(0.1)
check(second(), "under the join screen while that is up")
uis.last = "Enum.UserInputType.Gamepad1" uis.LastInputTypeChanged:Fire()
uis.InputBegan:Fire({ KeyCode = "KeyCode.ButtonA" })
for i = 1, 20 do pieces = 100 + i * 10 run(0.1) render:Fire(0.1) end
check(not up() and second(), "skipped: the map's own is there until it is in")
pieces = 1000
took = until_(20)
check(took < 2.5, ("then it goes: %.1f"):format(took))
uis.last = "Enum.UserInputType.Keyboard"
-- ANOTHER MAP later on: shown, three seconds at least, and not half a minute.
for _, gone in ipairs({ 0, 0.5 }) do
	run(1)
	pieces = 0
	map(8428)
	check(second() and not up(), "the next map: its screen")
	run(0.2) pieces = math.floor(8428 * (1 - gone))
	took, seen = until_(60)
	check(seen and took > 2.5 and took < 5.5, ("%d%% of it put away: %.1f s"):format(gone * 100, took))
end
-- One that comes slowly is waited for, however long.
run(1) pieces = 0 map(8428)
local held = true
for i = 1, 200 do pieces = i * 40 run(0.1) render:Fire(0.1) if not second() then held = false end end
check(held, "one that takes twenty seconds: waited for")
pieces = 8428
took = until_(20)
check(took < 2.5, ("and not a moment more: %.1f"):format(took))
-- The one that was up already (Zombies, a game starting on it).
map(0, 3)
took, seen = until_(20)
check(seen and took > 2.5 and took < 5.5, ("up already: %.1f s of its picture"):format(took))
config.cl_maploading = false map(8428)
check(not second(), "cl_maploading 0: never")
config.cl_maploading = true

-- The tips fit on their line (about 100 letters of it).
for _, t in ipairs(look.TIPS) do check(type(t) == "string" and #t <= 92, "too long: " .. tostring(t)) end

print(("loading screen: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
