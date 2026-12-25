-- ModuleScript: MyCards (client)
-- YOUR CARDS (docs/CARDS.md): the server's, sent once your save is in and
-- again whenever they change (the GlacierCards remote). It decides; this
-- knows, and asks. Player/CardMenu shows them.
--
--   MyCards.Get()             all of it (GlacierModules.Cards), nil until in
--   MyCards.Do(op, id, done)  "distil", "choose", "melt", "seen";
--                             done(ok, ...): what it came to, or why not
--   MyCards.Changed           a BindableEvent: any of it has
--   MyCards.New()             how many you have not looked at
--                             (which five go in with you: Player/ClassMenu)
--   MyCards.Burnt             a BindableEvent: (player, id) burnt one

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config  = require(Modules:WaitForChild("Config"))
local Cards   = require(Modules:WaitForChild("Cards"))

Cards.Use(require(Modules:WaitForChild("CardSettings")))

local MyCards = {}
MyCards.Changed = Instance.new("BindableEvent")
MyCards.Burnt = Instance.new("BindableEvent")      -- (player, id)

local remote, mine = nil, nil
local asking = nil         -- { op, done }: the one thing asked for
local ANSWER = 10

function MyCards.On() return Config.sv_cards ~= false end
function MyCards.Get() return MyCards.On() and mine or nil end

function MyCards.New()
	local n = 0
	for _ in pairs(MyCards.Get() and mine.new or {}) do n += 1 end
	return n
end

local function answered(op, ...)
	local a = asking
	if not a or a.op ~= op then return end
	asking = nil
	if a.done then a.done(...) end
end

function MyCards.Do(op, id, done)
	if asking or not remote then
		if done then done(false, remote and "one thing at a time" or "not connected yet") end
		return
	end
	local a = { op = op, done = done }
	asking = a
	remote:FireServer(op, id)
	task.delay(ANSWER, function()
		if asking == a then answered(op, false, "no answer: try again") end
	end)
end

function MyCards.Asking() return asking ~= nil end

local OPS = {}

function OPS.all(c)
	if type(c) == "table" then mine = Cards.Clean(c) end
end

function OPS.essence(n)
	if mine then mine.essence = tonumber(n) or mine.essence end
end

-- Somebody burnt one (Player/CardHand draws it).
function OPS.burn(who, id) MyCards.Burnt:Fire(who, id) end

function OPS.did(op, ...) answered(op, true, ...) end
function OPS.no(op, why) answered(op, false, type(why) == "string" and why or "not now") end

function MyCards.Init()
	Config.OnChange("sv_cards", function() MyCards.Changed:Fire() end)
	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierCards", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(op, ...)
			if not OPS[op] then return end
			OPS[op](...)
			if op == "all" or op == "essence" then MyCards.Changed:Fire() end
		end)
		remote:FireServer("get")
	end)
end

return MyCards
