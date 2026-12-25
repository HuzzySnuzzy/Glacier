-- ModuleScript: Gamemodes/Zombies/Specials
--
-- SPECIAL ROUNDS: now and then a round is not zombies but something else --
-- a horde of one kind, with its own numbers, health and look, and a reward
-- for the last of them. The round still counts (the round after is one
-- higher), and the usual round comes back after it.
--
-- THE DEFAULT, the ICE ROUND: ice zombies. They walk -- but fast, at a
-- runner's pace; they are brittle (a tenth of the round's usual health);
-- they break like glass when they die; and the last one leaves a Full
-- Reload. The round counter goes ice blue and the world goes cold while it
-- lasts.
--
-- Add your own below, as a table like the ice round's. Its zombies are an
-- NPC kind: one the mode defines (zombie_ice), or any kind a pack or Dev
-- Tools makes -- a body of any shape included (docs/NPC.md), a hound with
-- its own run and bite. Several are taken in turn, one per special round.
--
-- sv_zombies_specials 0 turns them off (the lobby's Special Rounds too);
-- zombies_special [id] makes the next round one (the mod menu: Round
-- Editor, Special Round Next).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Specials = {}

Specials.ROUNDS = {
	{
		id = "ice",
		name = "Ice Round",
		kind = "zombie_ice",       -- the NPC kind its zombies are
		first = { 5, 7 },          -- the first one falls on one of these rounds, at random
		every = { 4, 6 },          -- then one every so many rounds
		perPlayer = 6,             -- how many come per player the first time...
		perPlayerAdd = 2,          -- ...this many more per player each time after...
		maxPerPlayer = 16,         -- ...up to this many
		healthShare = 0.1,         -- of the round's usual health: brittle (55 on round 5, ~100 on 10)
		minHealth = 40,
		spawnGap = 0.6,            -- seconds between one coming in and the next
		lastDrop = "fullreload",   -- what the last one leaves: a power-up (Powerups), or nil
		colour = Color3.fromRGB(150, 215, 255),   -- the round counter's while it runs
		tint = Color3.fromRGB(205, 230, 255),     -- the world's (a cold light); nil: none
		-- A dense freezing fog rolls in as it starts and back out after
		-- (Glacier.SetWeather): close, pale blue, and banks of mist along
		-- the floor, and everyone and their guns frost over. nil: none.
		weather = {
			fog = { density = 0.82, offset = 0.08, haze = 2.8, glare = 0,
				color = Color3.fromRGB(196, 214, 228), decay = Color3.fromRGB(120, 142, 162) },
			ground = { color = Color3.fromRGB(214, 228, 240), amount = 1.3 },
			frost = { amount = 1 },
			clouds = { cover = 0.85, density = 0.5, color = Color3.fromRGB(206, 220, 234) },
			wind = { add = 3, gust = 0.6 },
			fadeIn = 12, fadeOut = 9,
		},
	},
}

local function roll(range, fallback)
	if type(range) == "number" then return math.floor(range) end
	if type(range) ~= "table" then return fallback end
	local a = math.floor(tonumber(range[1]) or fallback)
	local b = math.floor(tonumber(range[2] or range[1]) or a)
	if b < a then a, b = b, a end
	return math.random(a, b)
end

function Specials.Enabled()
	return Config.Get("sv_zombies_specials") ~= false
end

-- The special rounds there are, in order: each with an id and a kind.
function Specials.List()
	local out = {}
	for _, s in ipairs(Specials.ROUNDS) do
		if type(s) == "table" and type(s.id) == "string" and type(s.kind) == "string" then table.insert(out, s) end
	end
	return out
end

function Specials.Get(id)
	for _, s in ipairs(Specials.List()) do
		if string.lower(s.id) == string.lower(tostring(id)) then return s end
	end
	return nil
end

-- A NEW GAME starting on `startRound`: when the first comes. A game started
-- past it has its first a few rounds in.
function Specials.Plan(m, startRound)
	m.specialNext, m.specialDone, m.specialTurn, m.specialForce = nil, 0, 0, nil
	local first = Specials.List()[1]
	if not first then return end
	startRound = math.max(math.floor(tonumber(startRound) or 1), 1)
	local at = roll(first.first, 5)
	if at <= startRound then at = startRound + roll(first.every, 5) end
	m.specialNext = at
end

-- THE SPECIAL ROUND `round` is, or nil. When it is one, the next is planned.
function Specials.For(m, round)
	if m.specialDone == nil then Specials.Plan(m, round) end
	local forced = m.specialForce
	m.specialForce = nil
	if not forced and not (Specials.Enabled() and m.specialNext and round >= m.specialNext) then return nil end
	local list = Specials.List()
	if #list == 0 then return nil end
	local s = forced and Specials.Get(forced) or nil
	if not s then
		m.specialTurn = (m.specialTurn or 0) % #list + 1
		s = list[m.specialTurn]
	end
	m.specialDone = (m.specialDone or 0) + 1
	m.specialNext = round + math.max(roll(s.every, 5), 1)
	return s
end

-- How many come: per player, more each time one comes round.
function Specials.Count(s, m, players)
	local per = (tonumber(s.perPlayer) or 6) + (tonumber(s.perPlayerAdd) or 0) * math.max((m.specialDone or 1) - 1, 0)
	per = math.min(per, tonumber(s.maxPerPlayer) or per)
	return math.clamp(math.floor(per * math.max(players, 1)), 1, 300)
end

-- Their health, from the round's usual.
function Specials.Health(s, usual)
	local hp = math.floor((tonumber(usual) or 100) * (tonumber(s.healthShare) or 1) + 0.5)
	return math.max(hp, tonumber(s.minHealth) or 1)
end

-- THE ICE ZOMBIE'S LOOK (its kind's build): ice from head to foot -- its
-- clothes gone, its skin pale blue ice, its face frosted -- and cold air
-- coming off it.
local ICE = { Color3.fromRGB(176, 222, 255), Color3.fromRGB(150, 205, 245), Color3.fromRGB(205, 236, 255) }
function Specials.IceLook(puppet)
	local shade = ICE[math.random(1, #ICE)]
	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.Color = shade:Lerp(Color3.new(1, 1, 1), math.random() * 0.15)
			d.Material = Enum.Material.Ice
		elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
			d:Destroy()
		elseif d:IsA("Decal") then
			d.Color3 = Color3.fromRGB(120, 190, 255)
		end
	end
	local torso = puppet:FindFirstChild("Torso") or puppet.PrimaryPart
	if torso then
		local e = Instance.new("ParticleEmitter")
		e.Name = "Frost"
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(225, 242, 255))
		e.LightEmission = 0.2
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(0.4, 1.2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, -1.5, 0)   -- cold air sinks
		e.Rate = 5
		e.Parent = torso
	end
end

return Specials
