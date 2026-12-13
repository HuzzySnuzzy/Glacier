-- ModuleScript: Zombies/Powerups -- what a dead zombie sometimes drops
--
-- A kill (by a player or the companion) drops one now and then: Loot's
-- powerups.chance, at most perRound a round. It hovers where the zombie
-- fell for `life` seconds (blinking at the end) and anyone walking into it
-- takes it, for everyone:
--
--   Full Reload   every gun full, grenades topped up
--   One Hit       zombies die to one hit                   (duration)
--   Double Pay    points twice over                        (duration)
--   Blast         every zombie on the map gone, 400 points each
--   Boards Up     every window boarded, 200 points each
--   Bargain       the Mystery Crate for 10                 (duration)
--
-- The game mode gives it what it needs (env) and calls OnKill, Step and
-- NewRound; Active says whether a timed one is on.

local CollectionService = game:GetService("CollectionService")

local Powerups = {}
Powerups.__index = Powerups

Powerups.KINDS = {
	fullreload = { name = "Full Reload", colour = Color3.fromRGB(90, 210, 100) },
	onehit = { name = "One Hit", colour = Color3.fromRGB(230, 60, 60), timed = true },
	doublepay = { name = "Double Pay", colour = Color3.fromRGB(255, 205, 60), timed = true },
	blast = { name = "Blast", colour = Color3.fromRGB(255, 130, 40) },
	boardsup = { name = "Boards Up", colour = Color3.fromRGB(170, 120, 70) },
	bargain = { name = "Bargain", colour = Color3.fromRGB(80, 175, 255), timed = true },
}
Powerups.ORDER = { "fullreload", "onehit", "doublepay", "blast", "boardsup", "bargain" }

local TAG = "ZombiesPowerup"
local REACH = 4.5
local BLINK = 5

-- env: now(), sound(key, at), eventAll(...), players() -> standing players,
--      positionOf(plr), refillAll(), killAll(), boardAll(), earnAll(n),
--      hasCrate(), hasWindows()
function Powerups.new(env, cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local folder = workspace:FindFirstChild("ZombiesPowerups")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ZombiesPowerups"
		folder.Parent = workspace
	end
	return setmetatable({
		env = env,
		chance = math.clamp(tonumber(cfg.chance) or 0.03, 0, 1),
		perRound = math.max(math.floor(tonumber(cfg.perRound) or 4), 0),
		life = math.max(tonumber(cfg.life) or 25, 3),
		duration = math.max(tonumber(cfg.duration) or 30, 1),
		enabled = type(cfg.enabled) == "table" and cfg.enabled or {},
		folder = folder,
		drops = {},      -- [part] = { id, untilT }
		active = {},     -- [id] = until (game time)
		thisRound = 0,
		quietUntil = 0,
	}, Powerups)
end

function Powerups:Active(id)
	return (self.active[id] or 0) > self.env.now()
end

function Powerups:NewRound()
	self.thisRound = 0
end

function Powerups:choices()
	local out = {}
	for _, id in ipairs(Powerups.ORDER) do
		local on = self.enabled[id] ~= false
		if id == "bargain" and not self.env.hasCrate() then on = false end
		if id == "boardsup" and not self.env.hasWindows() then on = false end
		if on then table.insert(out, id) end
	end
	return out
end

function Powerups:Drop(id, pos)
	local kind = Powerups.KINDS[id]
	if not kind or typeof(pos) ~= "Vector3" then return nil end
	local part = Instance.new("Part")
	part.Name = "Powerup_" .. id
	part.Size = Vector3.new(1.6, 1.6, 1.6)
	part.Material = Enum.Material.Neon
	part.Color = kind.colour
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0))
	part:SetAttribute("Powerup", id)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = kind.colour, 10, 1.5
	light.Parent = part
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(160, 26)
	board.StudsOffset = Vector3.new(0, 2, 0)
	board.MaxDistance = 90
	board.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = kind.colour
	label.TextStrokeTransparency = 0.4
	label.Text = kind.name
	label.Parent = board
	board.Parent = part
	CollectionService:AddTag(part, TAG)
	part.Parent = self.folder
	self.drops[part] = { id = id, untilT = self.env.now() + self.life }
	return part
end

-- A zombie died at `pos`, killed by a player or the companion.
function Powerups:OnKill(pos)
	if self.env.now() < self.quietUntil or self.thisRound >= self.perRound then return end
	if math.random() >= self.chance then return end
	local list = self:choices()
	if #list == 0 then return end
	if self:Drop(list[math.random(1, #list)], pos) then self.thisRound += 1 end
end

function Powerups:apply(id, who)
	local env, kind = self.env, Powerups.KINDS[id]
	local now = env.now()
	if kind.timed then
		self.active[id] = now + self.duration
	end
	if id == "fullreload" then
		env.refillAll()
	elseif id == "blast" then
		-- Its own kills drop nothing.
		self.quietUntil = now + 2
		env.killAll()
		env.earnAll(400)
	elseif id == "boardsup" then
		env.boardAll()
		env.earnAll(200)
	end
	env.eventAll("powerup", id, kind.name, kind.timed and self.duration or nil, who)
end

function Powerups:take(part, who)
	local drop = self.drops[part]
	if not drop then return end
	self.drops[part] = nil
	self.env.sound("power_up", part.Position)
	part:Destroy()
	self:apply(drop.id, who)
end

-- Several times a second: taken, blinking, gone.
function Powerups:Step()
	if next(self.drops) == nil then return end
	local now = self.env.now()
	local here = {}
	for _, p in ipairs(self.env.players()) do
		local pos = self.env.positionOf(p)
		if pos then table.insert(here, { who = p, pos = pos }) end
	end
	for part, drop in pairs(self.drops) do
		if not part.Parent or now >= drop.untilT then
			self.drops[part] = nil
			if part.Parent then part:Destroy() end
		else
			if drop.untilT - now < BLINK and part:GetAttribute("Blink") ~= true then part:SetAttribute("Blink", true) end
			for _, h in ipairs(here) do
				if (h.pos - part.Position).Magnitude <= REACH then
					self:take(part, h.who.DisplayName)
					break
				end
			end
		end
	end
end

-- The console: one dropped in front of someone.
function Powerups:Give(id, pos)
	id = string.lower(tostring(id or ""))
	if not Powerups.KINDS[id] then
		return false, ("no power-up %s (%s)"):format(id, table.concat(Powerups.ORDER, ", "))
	end
	return self:Drop(id, pos) ~= nil
end

-- A new game, or the mode stopping: nothing lying about, nothing on.
function Powerups:Clear()
	for part in pairs(self.drops) do
		if part.Parent then part:Destroy() end
	end
	table.clear(self.drops)
	table.clear(self.active)
	self.thisRound = 0
	self.env.eventAll("powerup_clear")
end

return Powerups
