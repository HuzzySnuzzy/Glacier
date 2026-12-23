-- ModuleScript: Goods (client)
-- WHAT A GUN OR A CAMO IS CALLED AND LOOKS LIKE, and the page that sells it:
-- shared by the menus that show them (Player/ClassMenu, Player/CareerMenu),
-- which are MenuScreens.
--
--   screen:Open("buy", { kind = "gun" or "camo", name =, on = the gun a camo
--       is shown on, done = function(label) end })
--
-- with `buy = Goods.BuyPage` among the screen's pages. The server does the
-- selling (MyCareer.Buy); `done` is called once it is theirs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Career       = require(Modules:WaitForChild("Career"))
local Gunsmith     = require(Modules:WaitForChild("Gunsmith"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local WeaponBars   = require(Modules:WaitForChild("WeaponBars"))
local MyCareer     = require(script.Parent:WaitForChild("MyCareer"))

local Goods = {}

Goods.GAP = 10                                      -- between boxes
Goods.BELOW = 190                                   -- what is said of a thing, under those to pick from
Goods.PRICE = Color3.fromRGB(255, 214, 120)         -- a price you can pay
Goods.DEAR = Color3.fromRGB(214, 112, 84)           -- and one you cannot, yet
local GAP, BELOW = Goods.GAP, Goods.BELOW
local STEADY = 0.35            -- seconds before the page sells: the press that opened it does not

local function upper(s) return string.upper(tostring(s or "")) end

function Goods.NameOf(class)
	if class == nil then return "None" end
	local stats = ItemRegistry.Stats(class)
	local called = type(stats) == "table" and type(stats.name) == "string" and stats.name ~= "" and stats.name or class
	return (string.gsub(called, "_", " "))
end

local function whole(v) return tostring(math.floor(v + 0.5)) end

-- A line about it: what it says of itself, else its magazine and trigger.
function Goods.WordsFor(class)
	local s = ItemRegistry.Stats(class)
	if type(s) ~= "table" then return "" end
	if type(s.description) == "string" and s.description ~= "" then return s.description end
	local out = {}
	if tonumber(s.magSize) and s.magSize < math.huge then
		local spare = tonumber(s.maxReserve)
		table.insert(out, whole(s.magSize) .. (spare and spare < math.huge and (" / " .. whole(spare)) or "") .. " rounds")
	end
	if tonumber(s.fireRate) and s.slot ~= "melee" then table.insert(out, s.isAuto and "automatic" or "one a click") end
	return table.concat(out, ", ")
end

function Goods.Dressed(gun, attached, camo)
	return function() return Gunsmith.Build(gun, attached or {}, camo, "Preview") end
end

-- A camo's picture, or its colour where it has none.
function Goods.CamoPicture(name)
	local c = name and Gunsmith.Camo(name)
	local def = c and c.def
	if not def then return nil end
	if type(def.texture) == "string" and def.texture ~= "" then return def.texture end
	return type(def.frames) == "table" and def.frames[1] or nil
end

function Goods.Moves(def)
	return Gunsmith.Moves(def) or type(def.drawn) == "table" and def.drawn.speed ~= nil
end

-- What it costs, for the corner of its box, and the colour that is in: nil
-- when it is theirs, or not for sale.
function Goods.Price(kind, name)
	local owned, cost = MyCareer.Owns(kind, name)
	if owned or not cost then return nil end
	return Career.Words(cost) .. " CR", MyCareer.Credits() >= cost and Goods.PRICE or Goods.DEAR, cost
end

function Goods.Credits() return Career.Words(MyCareer.Credits()) .. " CREDITS" end

-- Where each of a page's boxes goes: a function that gives the next its x,
-- y, w and h, `across` in a row from `x0`, and adds it.
function Goods.Grid(page, across, high, x0)
	x0 = x0 or 0
	local w = math.floor((page.w - x0 - GAP * (across - 1)) / across)
	if high > 60 then high = math.clamp(math.floor(w * 0.42), high, 180) end
	local n = 0
	return function(box)
		box.x, box.y, box.w, box.h = x0 + n % across * (w + GAP), math.floor(n / across) * (high + GAP), w, high
		n += 1
		if box.picked then page.start = box.id end
		return page:Box(box)
	end
end

--=====================================================================
-- BUY IT?
--=====================================================================

function Goods.BuyPage(page)
	local a, screen = page.arg, page.screen
	local owned, cost = MyCareer.Owns(a.kind, a.name)
	cost = cost or 0
	local camo = a.kind == "camo" and Gunsmith.Camo(a.name) or nil
	local label = camo and camo.label or Goods.NameOf(a.name)
	a.at = a.at or os.clock()
	page.title, page.subtitle = "STORE", a.kind == "camo" and "A CAMO, FOR EVERY WEAPON" or "A WEAPON, FOR EVERY MODE"
	page.heading, page.below = "BACK", BELOW

	local high = page.h - BELOW - 14
	local left = math.floor(page.w * 0.58)
	local x, w = left + GAP * 2, page.w - left - GAP * 2
	page:Box({ id = "it", still = true, x = 0, y = 0, w = left, h = high,
		model = a.kind == "gun" and Goods.Dressed(a.name) or a.on and Goods.Dressed(a.on, nil, a.name) or nil,
		image = camo and not a.on and Goods.CamoPicture(a.name) or nil, glyph = label })

	local have = MyCareer.Credits()
	local buying = MyCareer.Asking() == "buy"
	for n, line in ipairs({ { "PRICE", cost }, { "YOU HAVE", have }, { have >= cost and "LEFT" or "SHORT BY", math.abs(have - cost) } }) do
		page:Box({ id = "sum" .. n, still = true, plain = true, x = x, y = (n - 1) * 46, w = w, h = 40, size = 22, text = line[1], note = Career.Words(line[2]),
			noteSize = 22, noteColor = n == 3 and (have >= cost and Goods.PRICE or Goods.DEAR) or nil })
	end
	local facts = function()
		if camo then return { title = upper(label), words = Goods.Moves(camo.def) and "It moves." or "" } end
		local stats = ItemRegistry.Stats(a.name)
		return { title = upper(label), words = Goods.WordsFor(a.name), bars = WeaponBars.Compare(stats, stats) }
	end
	local short = cost - have
	page:Box({ id = "buy", plain = true, x = x, y = 3 * 46 + 14, w = w, h = 56, size = 26, picked = not owned and short <= 0, facts = facts,
		text = owned and "YOURS" or buying and "BUYING" or "BUY IT", note = not owned and Career.Words(cost) .. " CR" or nil,
		disabled = owned or buying or short > 0, why = owned and "It is yours already" or not buying and ("You need %s more credits"):format(Career.Words(short)) or nil,
		desc = owned and "It is yours." or short > 0 and "Credits come from playing: kills, matches, rounds survived and promotions."
			or a.kind == "camo" and "Yours for good, on every weapon you have or will have." or "Yours for good, in every mode that has classes.",
		press = function()
			if os.clock() - a.at < STEADY then return end
			MyCareer.Buy(a.kind, a.name, function(ok, said)
				-- (They may have gone elsewhere since.)
				local top, arg = screen:Current()
				local here = top == "buy" and arg == a
				if ok then
					if here then (a.done or function() screen:Back() end)(said) end
					screen:Say(upper(said or label) .. " is yours")
				else
					screen:Say("Not bought: " .. tostring(said), true)
					if here then screen:Refresh() end
				end
			end)
			screen:Refresh()
		end })
	page:Box({ id = "no", plain = true, x = x, y = 3 * 46 + 14 + 64, w = w, h = 46, size = 22, text = owned and "BACK" or "NOT NOW", desc = "Back to where you were.", facts = facts,
		press = function() screen:Back() end })
	page.start = (owned or short > 0) and "no" or "buy"
end

return Goods
