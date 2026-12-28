-- ModuleScript: MyCareer (client)
-- YOUR CREDITS, RANK AND WHAT YOU OWN (docs/CAREER.md). The server sends it
-- all once your save is in, and what changes after (the GlacierCareer
-- remote); it decides, this only knows. The menus that show it are
-- Player/CareerMenu; Create a Class and the gunsmith ask it what is yours.
--
--   MyCareer.Owns("gun", class)     true, or false and what it costs
--   MyCareer.Buy(kind, name, done)  asks the server; done(ok, why)
--   MyCareer.Changed                a BindableEvent: any of it has
--
-- It puts up the PROMOTED banner too: the new rank's emblem and name.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Config       = require(Modules:WaitForChild("Config"))
local Career       = require(Modules:WaitForChild("Career"))
local Emblems      = require(Modules:WaitForChild("Emblems"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local UiSound      = require(Modules:WaitForChild("UiSound"))

local MyCareer = {}
MyCareer.Changed = Instance.new("BindableEvent")

local plr = Players.LocalPlayer
local remote = nil
local mine = nil                   -- the career, as it is saved; nil until it is here
local gained = { credits = 0, at = -math.huge }
local asking = nil                 -- { what, done, at }: the one thing asked for
local ANSWER = 12                  -- seconds an answer may take (the text filter's, for a tag)

function MyCareer.On() return Config.sv_career ~= false end

-- Nothing has to be bought here.
function MyCareer.Open() return not MyCareer.On() or Config.sv_career_unlocks == false end

-- All of it, or nil until it is in.
function MyCareer.Get() return MyCareer.On() and mine or nil end

function MyCareer.Credits() return mine and mine.credits or 0 end

-- { rank, prestige, tag, into, need, full, name }, or nil.
function MyCareer.Rank()
	local c = MyCareer.Get()
	if not c then return nil end
	local rank, into, need, full = Career.Rank(c.xp, c.prestige)
	return { rank = rank, prestige = c.prestige, tag = c.tag ~= "" and c.tag or nil, into = into, need = need, full = full,
		name = Career.RankName(c.prestige, rank) }
end

-- The credits just earned, summed while they keep coming: how many, and the
-- seconds since.
function MyCareer.LastGain() return gained.credits, os.clock() - gained.at end

--=====================================================================
-- WHAT IS YOURS
--=====================================================================

-- What it costs and what it is called; nil for what is not for sale.
function MyCareer.Price(kind, name)
	if kind == "camo" then
		local c = Gunsmith.Camo(name)
		return c and Career.CamoPrice(c.def), c and c.name
	end
	local class = ItemRegistry.BaseOf(name) or name
	return (Career.GunPrice(class, ItemRegistry.Stats(class))), class
end

-- As CareerServer has it. true, or false and the price.
function MyCareer.Owns(kind, name)
	if MyCareer.Open() then return true end
	local cost, called = MyCareer.Price(kind, name)
	if Career.Owns(mine, kind, called, cost) then return true, cost end
	return false, cost
end

--=====================================================================
-- ASKING
--=====================================================================

local function answered(what, ...)
	local a = asking
	if not a or what ~= nil and a.what ~= what then return end
	asking = nil
	if a.done then a.done(...) end
end

local function ask(what, done, ...)
	if asking and os.clock() - asking.at < ANSWER then
		if done then done(false, "one thing at a time") end
		return
	end
	if not remote then
		if done then done(false, "not connected yet") end
		return
	end
	local a = { what = what, done = done, at = os.clock() }
	asking = a
	remote:FireServer(what, ...)
	task.delay(ANSWER, function()
		if asking == a then answered(what, false, "no answer: try again") end
	end)
end

-- Whether something asked for has not been answered yet.
function MyCareer.Asking() return asking ~= nil and asking.what or nil end

function MyCareer.Buy(kind, name, done) ask("buy", done, kind, name) end
function MyCareer.Prestige(done) ask("prestige", done) end
function MyCareer.SetTag(tag, done) ask("tag", done, tag) end

-- Asked for once: done(code, seconds until it may be used). Then with it:
-- everything goes, and you with it.
function MyCareer.AskReset(done) ask("reset", done) end
function MyCareer.Reset(code, done) ask("reset", done, code) end

--=====================================================================
-- PROMOTED
--=====================================================================

local banner, emblem, head, name, under
local queue, showing = {}, false

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function build()
	local gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierPromotion", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 53,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,          -- (or a CanvasGroup does not fade)
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	-- (Under the gun's LEVEL UP, which may be up at the same time.)
	banner = make("CanvasGroup", gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 106), Size = UDim2.fromOffset(440, 116),
		BackgroundColor3 = Color3.fromRGB(10, 13, 19), BackgroundTransparency = 0.2, GroupTransparency = 1, Visible = false,
	})
	make("UIGradient", banner, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(0.8, 0.1), NumberSequenceKeypoint.new(1, 1),
		}),
	})
	emblem = Emblems.Make(banner, nil, 100, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 52, 0.5, 0) })
	local function line(y, size, colour, font)
		return make("TextLabel", banner, {
			BackgroundTransparency = 1, Position = UDim2.fromOffset(166, y), Size = UDim2.new(1, -176, 0, size + 4), Font = font, TextSize = size,
			TextColor3 = colour, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
		})
	end
	head = line(18, 16, Color3.fromRGB(150, 205, 255), Enum.Font.GothamBold)
	name = line(38, 30, Color3.fromRGB(240, 246, 255), Enum.Font.Oswald)
	under = line(76, 15, Color3.fromRGB(255, 214, 120), Enum.Font.GothamBold)
end

local function nextBanner()
	if showing or #queue == 0 then return end
	showing = true
	local b = table.remove(queue, 1)
	Emblems.Set(emblem, b)
	UiSound.Rank(b.sound)
	head.Text, name.Text, under.Text = b.head, string.upper(b.name), b.under
	banner.Visible, banner.GroupTransparency, banner.Position = true, 1, UDim2.new(0.5, 0, 0.16, 90)
	TweenService:Create(banner, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 0, Position = UDim2.new(0.5, 0, 0.16, 106) }):Play()
	-- (The emblem lands a moment after it.)
	emblem.Size = UDim2.fromOffset(170, 170)
	TweenService:Create(emblem, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(100, 100) }):Play()
	task.delay(3.4, function()
		local out = TweenService:Create(banner, TweenInfo.new(0.4), { GroupTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		banner.Visible, showing = false, false
		nextBanner()
	end)
end

-- What it is now, against what it was: the last of several ranks at once.
local function promoted(was, now)
	if not was or not now then return end
	local paid, up = 0, now.prestige - was.prestige
	if up > 0 then
		paid = up * (tonumber(Career.Settings().prestige) or 0)
	elseif up == 0 and now.rank > was.rank then
		paid = (now.rank - was.rank) * (tonumber(Career.Settings().promotion) or 0)
	else
		return
	end
	-- (One not shown yet is out of date.)
	queue = { {
		rank = now.rank, prestige = now.prestige, head = up > 0 and ("PRESTIGE %d"):format(now.prestige) or "PROMOTED", name = now.name,
		under = paid > 0 and ("+%s CREDITS"):format(Career.Words(paid)) or "",
		sound = Career.Fanfare(was, now),
	} }
	nextBanner()
end

--=====================================================================

local OPS = {}

function OPS.all(c)
	if type(c) ~= "table" then return end
	local was = MyCareer.Rank()
	mine = Career.Clean(c)
	-- (Not a console's gift of a rank to somebody new: that has no "was".)
	promoted(was, MyCareer.Rank())
end

function OPS.earn(what, _, credits, now)
	if not mine or type(now) ~= "table" then return end
	local was = MyCareer.Rank()
	mine.xp, mine.total, mine.credits = now.xp, now.total, now.credits
	if now.count then mine.count[what] = now.count end
	-- (What a mode pays for, it says itself.)
	if what ~= "objective" and what ~= "assist" then UiSound.Play("xp_gain") end
	if (tonumber(credits) or 0) > 0 then
		if os.clock() - gained.at > 1.6 then gained.credits = 0 end
		gained.credits += credits
		gained.at = os.clock()
	end
	promoted(was, MyCareer.Rank())
end

function OPS.vs(k, d)
	if mine then mine.vs.k, mine.vs.d = tonumber(k) or 0, tonumber(d) or 0 end
end

function OPS.bought(_, _, label) answered("buy", true, label) end
function OPS.prestige(n) answered("prestige", true, n) end
function OPS.tag() answered("tag", true) end
function OPS.sure(code, seconds) answered("reset", code, seconds) end
function OPS.no(why) answered(nil, false, type(why) == "string" and why or "not now") end

function MyCareer.Init()
	build()
	local function changed() MyCareer.Changed:Fire() end
	Config.OnChange("sv_career", changed)
	Config.OnChange("sv_career_unlocks", changed)
	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierCareer", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(op, ...)
			if not OPS[op] then return end
			OPS[op](...)
			if op == "all" or op == "earn" or op == "vs" then changed() end
		end)
		remote:FireServer("get")
	end)
end

return MyCareer
