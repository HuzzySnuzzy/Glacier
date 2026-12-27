-- ModuleScript: Tycoon/Sales -- what each thing in the store does (the list, and its ids:
-- the pack's Shop module). Selling it is the engine's (Glacier.DefineShop).

local ServerStorage = game:GetService("ServerStorage")

local Sales = {}

local SHIFT, LEAST = 15 * 60, 500
local STORM = 90

-- What a dollar is to them.
function Sales.Share(G, plr) return G.HasPass(plr, "double") and 2 or 1 end

-- What their plot gives them, and what they bought on top.
function Sales.Perks(G, plr, perks)
	local p = table.clone(perks)
	if G.HasPass(plr, "cold") then p.melt *= 0.5 end
	if G.HasPass(plr, "arm") then p.power *= 2 end
	return p
end

-- For as long as `g`, the mode's game, goes on. Returns what ends it.
function Sales.Open(g)
	local G = g.G
	local packs = ServerStorage:FindFirstChild("Packs")
	local pack = packs and packs:FindFirstChild("Tycoon")
	local module = pack and pack:FindFirstChild("Shop")
	local read, list = pcall(function() return module and require(module) or {} end)
	if not read or type(list) ~= "table" then
		warn("[Tycoon] the pack's Shop: " .. tostring(list))
		list = {}
	end
	local off = {}
	local function sells(key, fn) table.insert(off, G.OnBought(key, fn)) end
	for _, key in ipairs({ "double", "cold", "arm" }) do
		sells(key, function(plr) g:equip(plr) g:show(plr) end)
	end
	-- (true: handed over. Anything else, and Roblox asks again later.)
	sells("shift", function(plr)
		local plot = g.plotOf[plr]
		return plot ~= nil and g:pay(plr, math.max(math.floor(plot.rate * g:share(plr) * SHIFT), LEAST))
	end)
	sells("storm", function() return g.pit ~= nil and g.pit:blow(STORM) end)
	G.DefineShop("Tycoon", list)
	return function()
		for _, stop in ipairs(off) do pcall(stop) end
		G.DefineShop("Tycoon", nil)
	end
end

return Sales
