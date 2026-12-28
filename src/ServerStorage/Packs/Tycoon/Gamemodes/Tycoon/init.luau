-- ModuleScript: Gamemodes/Tycoon -- a Roblox tycoon, on the engine.
--
--   join     no menu: the first free plot is yours, with what you had bought on
--            it, and you are standing on it (the menu is M or F1, as ever)
--   drones   fly out for more by themselves, and break it off the same ice (Tycoon/Drones)
--   ice      on a map with some (tag tycoon_ice): a pick in your hands, ice to break,
--            and a race home with it before it melts (Tycoon/Mine)
--   plot     what you bring, and what your droppers and drones do, goes down the belts,
--            through your machines, to the collector: money. (With a pad on the plot,
--            what the droppers made waits there until you step on it.)
--   buttons  step on one with the money for it, and what it buys is there
--   death    three seconds, and you are back on your plot
--   leaving  the plot is empty again, for the next one; yours is saved, and what it goes
--            on making is there for you when you come back (some of it, for so many hours)
--   growing  levels in the workshop, rebirths and their buffs, places to find, relics,
--            outposts, goals and orders (Tycoon/Progress; the rules: Systems/Tycoon/Growth, Goals)
--
-- With every plot taken you come in in the middle, and the next to be free is
-- yours. The map says everything (Tycoon/MapTags; docs/TYCOON.md): the parts of a
-- plot are tagged, a button's attributes say what it buys and for how much.
--
-- Only the server decides: who stands on a button (by the body it believes in),
-- what they have, what has come down the line (worked out from the clock:
-- Rules.Way). The clients draw it (Systems/Tycoon).

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage     = game:GetService("ServerStorage")
local Teams             = game:GetService("Teams")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local G       = require(ReplicatedStorage:WaitForChild("Glacier"))
local Content = require(Modules:WaitForChild("Content"))

local PlotClass = require(script:WaitForChild("Plot"))
local MineClass = require(script:WaitForChild("Mine"))
local DronesClass = require(script:WaitForChild("Drones"))
local ProgressClass = require(script:WaitForChild("Progress"))
local Sales = require(script:WaitForChild("Sales"))

local Tycoon = {
	Name = "Tycoon",
	Description = "Mine ice, race it home before it melts, sell what your machines make of it, and build your plot up. No menu to join through, and everything is saved.",
	MapTag = "tycoon_plot",
}

local TEAM_NAME  = "FFA"        -- (nobody's side: Glacier.SideOf)
local BACK_IN    = 3            -- seconds dead
local STEP       = 0.1
local SAVE_WAIT  = 12           -- seconds a player's save is waited for
local READY_WAIT = 12           -- ...and their screen, before they are put in all the same
local FEET       = 3            -- studs from a body's middle to its feet
local SLOW       = 10           -- seconds one spawn may take before another is tried
-- What a player asks for, and the seconds between two of them.
local WAITS      = { home = 0.3, drop = 0.3, travel = 0.3, rebirth = 0.5, level = 0.07 }

-- The engine as a tycoon wants it while this runs; put back as it stops.
local SETTINGS = {
	mp_autorespawn = false, mp_respawn = false, mp_respawn_on_mapchange = false, mp_coop = false,
	sv_dropOnDeath = false,
	sv_names_near = 60,            -- neighbours' names from further off
	sv_falldamage_safe = 70,       -- off your own roof, and no harm done
	sv_falldamage_fatal = 200,
	sv_melee = false,              -- (the pick is for the ice)
	sv_blood = false,              -- no blood, whoever falls off what
	sv_career = false,             -- no ranks, no credits, no armoury: a tycoon has its own
	mp_slotrules = "free",
	mp_slots = 4, mp_slots_shown = 0,
	sv_hotbar = true, sv_hotbar_keep = true,      -- what you carry, along the bottom, always up
	mp_slots_toggle = true,        -- (its key again puts it away, as in any Roblox game)
	sv_camera_zoom = true,         -- the wheel: out of your eyes and up over the plot
	sv_camera_zoom_max = 60,
	roblox_allowrespawn = true,    -- Esc > Respawn, as in any tycoon: back on your plot
	roblox_r15 = true,             -- everybody as the R15 avatar they know
	roblox_avataranims = true,     -- ...moving as it does
}

local game_ = nil          -- the one that is running
local conns, saved, takeOff = {}, nil, nil
local NEW = nil            -- somebody nothing is known of (Growth.New)

local Game = {}
Game.__index = Game

local function now() return G.GameClock.Shared() end

local function point(v) return { x = v.X, y = v.Y, z = v.Z } end

--=====================================================================
-- THE MAP
--=====================================================================

local function tagged(root, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(root) then table.insert(out, inst) end
	end
	return out
end

-- A map there are plots on: the one that is up, or the first there is.
local function aMap()
	local up = G.CurrentMap()
	if up and #tagged(up, "tycoon_plot") > 0 then return up end
	local maps = ReplicatedStorage:FindFirstChild("Maps")
	local names = {}
	for _, map in ipairs(maps and maps:GetChildren() or {}) do
		for _, d in ipairs(map:GetDescendants()) do
			if CollectionService:HasTag(d, "tycoon_plot") then
				table.insert(names, map.Name)
				break
			end
		end
	end
	table.sort(names)
	return nil, names[1]
end

function Game:readMap(map)
	self.map = map
	self.mapName = select(2, G.CurrentMap()) or map.Name
	self.plots = {}
	local list = tagged(map, "tycoon_plot")
	table.sort(list, function(a, b)
		local x, y = tonumber(a:GetAttribute("Order")), tonumber(b:GetAttribute("Order"))
		if x and y and x ~= y then return x < y end
		if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
		return a.Name < b.Name
	end)
	local kit = { Rules = self.Rules, Read = self.Read, Ice = self.Ice, now = now, flies = true }
	for i, model in ipairs(list) do
		local ok, plot = pcall(PlotClass.New, model, kit, self.store)
		if ok then
			plot.n = i
			plot:free()
			self:sign(plot)
			table.insert(self.plots, plot)
		else
			warn(("[Tycoon] %s could not be read: %s"):format(model:GetFullName(), tostring(plot)))
		end
	end
	self.state:SetAttribute("Plots", #self.plots)
	self.pit = MineClass.New(self, map)
	self.progress = ProgressClass.New(self, map)
	self.drones = DronesClass.New(self, map, self.pit.nodes, require(Modules:WaitForChild("AirRoute")))
end

-- WHOSE IT IS, on the plot's sign (both faces of it).
function Game:sign(plot)
	for _, board in ipairs(self.Read.Tagged(plot.model, "tycoon_sign")) do
		local text = board:GetAttribute("Text")
		text = type(text) == "string" and text ~= "" and text or "%s'S TYCOON"
		local words = plot.owner and (string.gsub(text, "%%s", (string.gsub(plot.owner.DisplayName, "%%", "%%%%")))) or "FREE"
		for _, face in ipairs({ "Front", "Back" }) do
			local gui = board:FindFirstChild("Tycoon" .. face)
			if not gui then
				gui = Instance.new("SurfaceGui")
				gui.Name = "Tycoon" .. face
				gui.Face = Enum.NormalId[face]
				gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				gui.PixelsPerStud = 40
				gui.LightInfluence = 0.25
				local label = Instance.new("TextLabel")
				label.Name = "Words"
				label.BackgroundTransparency = 1
				label.AnchorPoint, label.Position, label.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.92, 0.7)
				label.Font = Enum.Font.Oswald
				label.TextScaled = true
				label.TextColor3 = Color3.fromRGB(225, 244, 255)
				label.Parent = gui
				gui.Parent = board
			end
			gui.Words.Text = string.upper(words)
			gui.Words.TextTransparency = plot.owner and 0 or 0.45
		end
	end
end

--=====================================================================
-- WHO IS IN IT
--=====================================================================

function Game:tell(plr, ...)
	if plr.Parent == Players then self.event:FireClient(plr, ...) end
end

function Game:all(...) self.event:FireAllClients(...) end

-- What a dollar of ice is to them: rebirths, relics and prices (Growth), what is on their plot
-- (a perk's Sells), and a pass (Tycoon/Sales).
function Game:share(plr)
	local plot = self.plotOf[plr]
	return Sales.Share(G, plr) * self.Growth.Value(self:grown(plr)) * (plot and plot.perks and plot.perks.sells or 1)
end
-- ...and one that a drone or a bore brought in.
function Game:lines(plr) return self:share(plr) * self.Growth.Lines(self:grown(plr)) end

function Game:grown(plr) return self.progress and self.progress:state(plr) or NEW end

-- What they mine and haul with, by what is up on their plot and what they bought.
function Game:equip(plr)
	local plot = self.plotOf[plr]
	if plot and self.pit then self.pit:perks(plr, self.progress:perks(plr, Sales.Perks(G, plr, plot.perks))) end
end

-- Their numbers, for their screen and the scoreboard.
function Game:show(plr)
	local plot = self.plotOf[plr]
	local function set(name, value)
		if plr:GetAttribute(name) ~= value then plr:SetAttribute(name, value) end
	end
	set("TycoonCash", plot and math.floor(plot.cash) or 0)
	set("TycoonRate", plot and plot.rate * self:lines(plr) or 0)
	set("TycoonTill", plot and not plot.byItself and math.floor(plot.till) or 0)
	set("TycoonAuto", plot ~= nil and plot.byItself or nil)
	-- (For the card in the menu.)
	set("TycoonSold", plot and plot.stats.sold or 0)
	set("TycoonEarned", plot and math.floor(plot.stats.earned or 0) or 0)
	set("TycoonBuilt", plot and self.Rules.Built(plot.buttons, plot.have, plot.times) or 0)
	-- (What a dollar of ice is worth by the end of their line.)
	set("TycoonTimes", plot and plot:makes() * self:share(plr) or 1)
end

-- What they have, into their save (written by the engine: on its autosave, as
-- they leave, as the server closes).
function Game:keep(plr)
	local plot, section = self.plotOf[plr], self.saves[plr]
	if plot and section then self.Rules.Write(section, self.mapName, plot.cash + plot.till + plot.owed, plot.have, plot.stats, self.progress:write(plr)) end
end

function Game:claim(plr)
	if self.plotOf[plr] then return self.plotOf[plr] end
	for _, plot in ipairs(self.plots) do
		if not plot.owner then
			local cash, have, stats, grow = self.Rules.Read(self.saves[plr], self.mapName)
			self.plotOf[plr] = plot
			local state = self.progress:join(plr, grow)
			plot:give(plr, cash, have, stats, state.times)
			self:equip(plr)
			-- What came in while they were away.
			if state.at and plot.rate > 0 then
				local came, seconds = self.Growth.Away(state, os.time() - state.at, plot.rate * self:lines(plr))
				if came > 0 then
					plot.cash += came
					self.away[plr] = { came, seconds }
				end
			end
			self.progress:begin(plr)
			plr:SetAttribute("TycoonPlot", plot.n)
			self:sign(plot)
			self:show(plr)
			return plot
		end
	end
	plr:SetAttribute("TycoonPlot", nil)
	return nil
end

-- Onto their plot; in the middle while they have none.
function Game:spawn(plr)
	-- (One at a time; but one that never came back is not waited for for ever.)
	local since = self.pending[plr]
	if since and os.clock() - since < SLOW or self.inside[plr] ~= true or G.IsAlive(plr) then return end
	local mine = os.clock()
	self.pending[plr] = mine
	if not plr.Team or plr.Team.Name == "Spectator" then plr.Team = self.team end
	local plot = self.plotOf[plr]
	local called, ok, why
	if plot then
		called, ok, why = pcall(G.Spawn, plr, plot:spawnAt(tonumber(G.Get("sv_spawnHeight")) or 3.5))
	else
		called, ok, why = pcall(G.Respawn, plr)
	end
	if self.pending[plr] ~= mine then return end
	self.pending[plr] = nil
	if not self.on or plr.Parent ~= Players then return end
	if called and ok then
		self.showJoin:FireClient(plr, false)
		if plot then self.pit:arm(plr) end
	else
		warn(("[Tycoon] %s could not spawn: %s"):format(plr.Name, tostring(called and why or ok)))
		G.Tell(plr, "[Tycoon] could not spawn: " .. tostring(called and why or ok), true)
		-- (Tried again: there is no menu up to press anything on.)
		task.delay(BACK_IN, function() if self.on then self:spawn(plr) end end)
	end
end

-- Their screen is there: in they come.
function Game:enter(plr)
	if self.inside[plr] or plr.Parent ~= Players or not self.map then return end
	self.inside[plr] = "coming"
	local called, section = pcall(G.AwaitPlayerSave, plr, "Tycoon", SAVE_WAIT)
	if not self.on or plr.Parent ~= Players then return end
	if called and type(section) == "table" then
		self.saves[plr] = section
	else
		self:tell(plr, "note", "YOUR TYCOON COULD NOT BE LOADED", "Nothing you do now is saved. Join again in a while.")
	end
	self.inside[plr] = true
	local plot = self:claim(plr)
	if G.IsAlive(plr) then pcall(G.Unload, plr) end
	self:spawn(plr)
	if plot then
		self:greet(plr, plot)
	else
		table.insert(self.queue, plr)
		self:tell(plr, "note", "EVERY PLOT IS TAKEN", "The next one to be free is yours.")
	end
end

-- Theirs: what it is, and what it made without them.
function Game:greet(plr, plot)
	self:tell(plr, "plot", next(plot.have) ~= nil or self:grown(plr).times > 0)
	local away = self.away[plr]
	self.away[plr] = nil
	if away then self:tell(plr, "away", away[1], away[2]) end
end

function Game:left(plr)
	self:keep(plr)
	local plot = self.plotOf[plr]
	self.plotOf[plr], self.inside[plr], self.saves[plr], self.stood[plr], self.pending[plr] = nil, nil, nil, nil, nil
	self.away[plr] = nil
	if self.pit then self.pit:left(plr) end
	if self.progress then self.progress:left(plr) end
	local i = table.find(self.queue, plr)
	if i then table.remove(self.queue, i) end
	if not plot then return end
	plot:free()
	self:sign(plot)
	-- The next in line has it, and is stood on it.
	while #self.queue > 0 do
		local next_ = table.remove(self.queue, 1)
		if next_.Parent == Players and self:claim(next_) then
			if G.IsAlive(next_) then
				pcall(G.Move, next_, self.plotOf[next_]:spawnAt(tonumber(G.Get("sv_spawnHeight")) or 3.5))
			else
				task.spawn(function() self:spawn(next_) end)
			end
			self:greet(next_, self.plotOf[next_])
			break
		end
	end
end

--=====================================================================
-- MONEY
--=====================================================================

function Game:pay(plr, amount)
	local plot = self.plotOf[plr]
	if not plot then return false end
	plot.cash = math.max(plot.cash + amount, 0)
	self:keep(plr)
	self:show(plr)
	return true
end

-- What a button costs them (BARGAIN).
function Game:price(plr, button) return self.Growth.Off(self:grown(plr), button.price) end

function Game:buy(plr, plot, button)
	local price = self:price(plr, button)
	if price > plot.cash then
		self:tell(plr, "short", button.label, price)
		return false
	end
	plot.cash -= price
	plot:buy(button)
	self:equip(plr)
	self:keep(plr)
	self:show(plr)
	-- (Everyone sees it go up.)
	self.event:FireAllClients("built", plot.model, button.buys, plr.UserId)
	self:tell(plr, "bought", button.label, price)
	local left = 0
	for _, b in ipairs(plot.buttons) do
		if self.Rules.Born(b, plot.times) and not self.Rules.Done(b, plot.have) then left += 1 end
	end
	if left == 0 then self:tell(plr, "done") end
	return true
end

function Game:collect(plr, plot)
	local n = math.floor(plot.till)
	if n < 1 then return end
	plot.till -= n
	plot.cash += n
	self:tell(plr, "collected", n)
	self:keep(plr)
end

-- Back to an empty plot and no money.
function Game:reset(plr)
	local plot = self.plotOf[plr]
	if not plot then return false end
	self.pit:clear(plr)
	self.progress:join(plr, nil)
	plot:give(plr, 0, {}, {}, 0)
	self:equip(plr)
	self.progress:begin(plr)
	self:sign(plot)
	self:keep(plr)
	self:show(plr)
	return true
end

-- WHERE EVERYBODY STANDS, ten times a second.
function Game:step(t)
	local clock = now()
	if self.pit then self.pit:step() end
	if self.drones then self.drones:step(clock) end
	if self.progress then self.progress:lodes(clock) end
	for plr, plot in pairs(self.plotOf) do
		local gain = plot:earn()
		if gain > 0 then
			gain *= self:lines(plr)
			plot.stats.earned = (plot.stats.earned or 0) + gain
			if plot.byItself then plot.cash += gain else plot.till += gain end
		end
		local at = G.IsAlive(plr) and G.PositionOf(plr, "player") or nil
		local s = self.stood[plr]
		if not s then
			s = {}
			self.stood[plr] = s
		end
		if at then
			local feet = point(at)
			feet.y -= FEET
			-- The pad: all there is as you step on it, then once a second.
			if plot:onPad(feet) then
				if not s.pad or t - s.pad >= 1 then
					s.pad = t
					self:collect(plr, plot)
				end
			else
				s.pad = nil
			end
			-- A button: one that comes up under your feet waits until you have
			-- been off it; one you were short for, until you are not.
			local button = plot:buttonAt(feet)
			if button ~= s.button then
				s.button, s.short = button, false
				s.wait = button ~= nil and s.bought ~= nil and button.born ~= nil and t - button.born < 0.35
			end
			if button and not s.wait then
				if plot.cash >= self:price(plr, button) then
					if self:buy(plr, plot, button) then
						s.button, s.bought = nil, t
					end
				elseif not s.short then
					s.short = true
					self:buy(plr, plot, button)
				end
			end
		else
			s.pad, s.button = nil, nil
		end
		if self.progress then
			local feet = at and point(at)
			if feet then feet.y -= FEET end
			self.progress:step(plr, plot, feet, clock)
		end
		self:show(plr)
	end
	-- NOBODY LEFT OUT: in, dead, and nothing about to bring them back.
	for plr, is in pairs(self.inside) do
		if is ~= true or G.IsAlive(plr) then
			self.deadAt[plr] = nil
		else
			self.deadAt[plr] = self.deadAt[plr] or t
			if t - self.deadAt[plr] > BACK_IN + 3 then
				self.deadAt[plr] = t
				task.spawn(function() self:spawn(plr) end)
			end
		end
	end
end

--=====================================================================
-- START AND STOP
--=====================================================================

local function theTeam()
	local team = Teams:FindFirstChild(TEAM_NAME)
	if not team then
		team = Instance.new("Team")
		team.Name = TEAM_NAME
		team.TeamColor = BrickColor.new("Pastel Blue")
		team.Parent = Teams
	end
	team.AutoAssignable = false
	return team
end

function Tycoon.Start()
	Tycoon.Stop()
	local old = ReplicatedStorage:FindFirstChild("TycoonGame")
	if old then old:Destroy() end

	local systems = Content.WaitFolder("PackSystems", 30)
	local system = systems and systems:WaitForChild("Tycoon", 30)
	assert(system, "the Tycoon pack's system is not installed")

	local state = Instance.new("Configuration")
	state.Name = "TycoonGame"
	local mine = setmetatable({
		on = true, state = state, Rules = require(system:WaitForChild("Rules")), Read = require(system:WaitForChild("Read")),
		event = G.EnsureRemote("TycoonEvent", "RemoteEvent"), showJoin = G.Remote("ShowJoinUI"), team = theTeam(),
		plots = {}, plotOf = {}, inside = {}, saves = {}, stood = {}, pending = {}, queue = {}, deadAt = {}, asked = {}, away = {},
		G = G, now = now, Ice = require(system:WaitForChild("Ice")), Growth = require(system:WaitForChild("Growth")), Goals = require(system:WaitForChild("Goals")),
	}, Game)
	game_, NEW = mine, mine.Growth.New()
	mine.store = Instance.new("Folder")
	mine.store.Name = "TycoonStore"
	mine.store.Parent = ServerStorage

	saved = {}
	for key, value in pairs(SETTINGS) do
		local was = G.Get(key)
		if was ~= nil then
			saved[key] = was
			G.Set(key, value, true)
		end
	end
	pcall(G.SetScoreColumns, { { attr = "TycoonCash", label = "CASH", short = true }, { attr = "TycoonRate", label = "A SECOND", short = true }, { attr = "TycoonRebirths", label = "REBORN", wide = true } })

	-- NOBODY HURTS ANYBODY. (What falls on you, or you off it, is another matter.)
	takeOff = G.AddDamageGuard(function(_, _, opts, victim)
		local by = opts and opts.attacker
		if not victim or not by or by == victim or game_ ~= mine then return nil end
		if typeof(by) ~= "Instance" or not by:IsA("Player") then return nil end
		return 0
	end)

	local function track(c) table.insert(conns, c) end
	local function hear(name, fn)
		track(G.On(name, function(...) if game_ == mine and mine.on then fn(...) end end))
	end

	local opened, shut = pcall(Sales.Open, mine)
	if opened then mine.shut = shut else warn("[Tycoon] the store: " .. tostring(shut)) end

	-- THE MAP, then everybody who is waiting for it.
	task.spawn(function()
		local map, other = aMap()
		if not map and other then
			mine.loading = true
			local called, ok, why = pcall(G.LoadMap, other)
			if not (called and ok) then warn(("[Tycoon] %s did not load: %s"):format(other, tostring(called and why or ok))) end
			if not mine.on then return end
			mine.loading = false
			map = aMap()
		end
		while mine.on and not map do
			if not mine.told then
				mine.told = true
				warn("[Tycoon] no map with plots on it (tag tycoon_plot): make one in Glacier Dev Tools > Hooks > Tycoon")
			end
			state:SetAttribute("Problem", "NO MAP WITH PLOTS ON IT")
			task.wait(1)
			map = aMap()
		end
		if not mine.on then return end
		state:SetAttribute("Problem", nil)
		mine:readMap(map)
		-- (From here on their screens say when they are ready: the client's Start.)
		state.Parent = ReplicatedStorage
		for _, plr in ipairs(Players:GetPlayers()) do
			if mine.early and mine.early[plr] then task.spawn(mine.enter, mine, plr) end
		end
	end)

	hear("PlayerJoined", function(plr)
		plr:SetAttribute("TycoonCash", 0)
		plr:SetAttribute("TycoonRate", 0)
		task.delay(READY_WAIT, function()
			while mine.on and not mine.map do task.wait(0.5) end
			if mine.on then mine:enter(plr) end
		end)
	end)
	track(mine.event.OnServerEvent:Connect(function(plr, op, a, b)
		if not mine.on then return end
		local wait = WAITS[op]
		if wait then
			-- (Asked for, not done: Mine and Progress say whether.)
			local asked = mine.asked[plr]
			if not mine.pit or mine.inside[plr] ~= true or not mine.plotOf[plr] or asked and os.clock() - asked < wait then return end
			mine.asked[plr] = os.clock()
			if op == "home" then
				mine.pit:home(plr)
			elseif op == "drop" then
				mine.pit:letGo(plr)
			elseif op == "level" then
				mine.progress:level(plr, a, b)
			elseif op == "rebirth" then
				mine.progress:rebirth(plr, a)
			elseif op == "travel" then
				mine.progress:travel(plr, a)
			end
			return
		end
		if op ~= "ready" then return end
		if mine.map then
			mine:enter(plr)
		else
			mine.early = mine.early or {}
			mine.early[plr] = true
		end
	end))
	-- (The menu's RESUME, dead: back in at once.)
	track(G.Remote("RequestSpawn").OnServerEvent:Connect(function(plr)
		if not mine.on then return end
		if mine.inside[plr] then mine:spawn(plr) elseif mine.map then mine:enter(plr) end
	end))
	hear("PlayerKilled", function(victim)
		local plr, kind = G.Identify(victim)
		if kind ~= "player" or not plr then return end
		-- (What they had is where they fell, theirs to come back for.)
		if mine.pit and mine.plotOf[plr] then mine.pit:drop(plr, nil, true) end
		G.GameClock.Delay(BACK_IN, function() if mine.on then mine:spawn(plr) end end)
	end)
	-- BACK BY ANY OTHER WAY (the mod menu, the console): on their plot all the same.
	hear("PlayerSpawned", function(plr)
		if typeof(plr) ~= "Instance" or not plr:IsA("Player") or mine.pending[plr] then return end
		task.delay(0.3, function()
			local plot = mine.on and mine.plotOf[plr]
			local at = plot and G.IsAlive(plr) and G.PositionOf(plr, "player")
			if at and not mine.Rules.Within(plot.box, point(at)) then
				pcall(G.Move, plr, plot:spawnAt(tonumber(G.Get("sv_spawnHeight")) or 3.5))
			end
		end)
	end)
	-- A SWING OF A PICK, as the engine has it: at whatever ice is in front of them.
	task.spawn(function()
		local WeaponServer = G.Await("WeaponServer", 20)
		if game_ ~= mine then return end
		if not (WeaponServer and WeaponServer.Shot) then return warn("[Tycoon] the engine does not say when somebody swings: there is no mining") end
		track(WeaponServer.Shot:Connect(function(plr, origin, hit, class)
			if game_ ~= mine or not mine.on or not mine.pit then return end
			if typeof(origin) ~= "Vector3" or typeof(hit) ~= "Vector3" then return end
			mine.pit:swing(plr, origin, hit, class)
		end))
	end)
	hear("Saving", function(plr)
		if plr and mine.plotOf[plr] then mine:keep(plr) end
	end)
	hear("MapChanged", function(map)
		if mine.loading or map == mine.map then return end
		task.defer(function()
			if game_ == mine then Tycoon.Start() end
		end)
	end)
	track(Players.PlayerRemoving:Connect(function(plr) if mine.on then mine:left(plr) end end))

	task.spawn(function()
		local saves = 0
		while mine.on do
			task.wait(STEP)
			if not mine.on then break end
			local ok, err = pcall(mine.step, mine, os.clock())
			if not ok and not mine.warned then
				mine.warned = true
				warn("[Tycoon] " .. tostring(err))
			end
			saves += 1
			if saves % 20 == 0 then
				for plr in pairs(mine.plotOf) do mine:keep(plr) end
			end
		end
	end)
end

function Tycoon.Stop()
	local g = game_
	if g then
		for plr in pairs(g.plotOf) do g:keep(plr) end
		g.on = false
		game_ = nil
		if g.shut then pcall(g.shut) end
		if g.drones then g.drones:stop() end
		if g.pit then g.pit:stop() end
		if g.progress then g.progress:stop() end
		for _, plot in ipairs(g.plots) do
			-- (The map as it was built, for whatever is played on it next.)
			if plot.model:IsDescendantOf(workspace) then
				for inst, home in pairs(plot.home) do pcall(function() inst.Parent = home end) end
			end
			plot.model:SetAttribute("Owner", nil)
			plot.model:SetAttribute("OwnerName", nil)
		end
		g.state:Destroy()
		g.store:Destroy()
		for _, plr in ipairs(Players:GetPlayers()) do
			for _, name in ipairs({ "TycoonCash", "TycoonRate", "TycoonTill", "TycoonAuto", "TycoonPlot", "TycoonSold", "TycoonEarned", "TycoonBuilt", "TycoonTimes" }) do plr:SetAttribute(name, nil) end
			pcall(G.Unload, plr)
		end
		pcall(G.SetScoreColumns, nil)
	end
	for _, c in ipairs(conns) do c:Disconnect() end
	table.clear(conns)
	if takeOff then pcall(takeOff) end
	takeOff = nil
	for key, value in pairs(saved or {}) do pcall(G.Set, key, value, true) end
	saved = nil
end

function Tycoon.Status()
	if not game_ then return "not running" end
	local taken = 0
	for _ in pairs(game_.plotOf) do taken += 1 end
	return ("%d of %d plots taken"):format(taken, #game_.plots)
end

-- For the pack's commands.
function Tycoon.Pay(plr, amount) return game_ ~= nil and game_:pay(plr, amount) end
function Tycoon.Reset(plr) return game_ ~= nil and game_:reset(plr) end
function Tycoon.Running() return game_ end
-- A blizzard now, for so many seconds (0: over).
function Tycoon.Blizzard(seconds) return game_ ~= nil and game_.pit ~= nil and game_.pit:blow(seconds) end

-- One of the pack's Items used (Items/Thermos, Dynamite): the seconds until the next, or false.
function Tycoon.UseItem(plr, item)
	return game_ ~= nil and game_.pit ~= nil and game_.pit:use(plr, item)
end

-- FOR TRYING THINGS OUT. How often they have been reborn (their plot starts over with it).
function Tycoon.Rebirths(plr, times)
	local g = game_
	local plot = g and g.plotOf[plr]
	if not plot then return false end
	local state = g:grown(plr)
	state.times, state.levels = math.clamp(math.floor(times), 0, 1000), {}
	g.pit:clear(plr)
	plot:give(plr, plot.cash, {}, plot.stats, state.times)
	g:equip(plr)
	g:sign(plot)
	g.progress:begin(plr)
	g:keep(plr)
	g:show(plr)
	return true
end
-- Every place found, every relic, every outpost.
function Tycoon.Explore(plr)
	local g = game_
	if not (g and g.plotOf[plr]) then return false end
	local s = g:grown(plr)
	for area in pairs(g.progress.world.areas) do s.found[area] = true end
	for area in pairs(g.progress.posts) do s.posts[area] = true end
	for number in pairs(g.progress.relics) do s.relics[number] = true end
	g.progress:say(plr)
	g:keep(plr)
	g:show(plr)
	return true
end
-- A motherlode, now.
function Tycoon.Lode() return game_ ~= nil and game_.progress ~= nil and not game_.progress.lodeOn and game_.progress:lode(now()) end

-- Everything that is up for sale to them, bought, for nothing.
function Tycoon.BuyAll(plr)
	local plot = game_ and game_.plotOf[plr]
	if not plot then return false end
	for _, b in ipairs(plot.buttons) do
		for _, name in ipairs(b.buys) do plot.have[name] = true end
	end
	plot:arrange()
	game_:equip(plr)
	game_:keep(plr)
	game_:show(plr)
	return true
end

return Tycoon
