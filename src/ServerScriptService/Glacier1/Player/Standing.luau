-- ModuleScript: Standing (client)
-- HOW FAR YOUR FRIENDS ARE: the rank, the prestige and the kills for each death
-- of friends and of those in your party, here or not, for the lists that show
-- them (Player/FriendsMenu, Player/PartyPanel). The server looks them up a few at
-- a time (CareerServer: HOW FAR A FRIEND IS).
--
--   Standing.Of(id)      { rank, prestige, k, d }; nil until known, and for one who
--                        has never played
--   Standing.Want(ids)   those are on the screen: asked about, the first ones first
--   Standing.Words(id)   "GENERAL  /  PRESTIGE 3  /  K/D 1.42", or nil
--   Standing.Changed     a BindableEvent

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Career  = require(Modules:WaitForChild("Career"))
local Config  = require(Modules:WaitForChild("Config"))

local Standing = {}
Standing.Changed = Instance.new("BindableEvent")

local EVERY, AT_ONCE = 2.5, 20      -- seconds between asking, and how many at once
local FOR, AGAIN = 300, 45          -- seconds an answer is good; and none at all

local known = {}        -- [id] = { at, card } (card: false for nothing to show)
local wanted = {}       -- ids still to be asked about, in order
local remote, asking = nil, false

local function due(id)
	local have = known[id]
	return not have or os.clock() - have.at > (have.card and FOR or AGAIN)
end

function Standing.Of(id)
	if Config.sv_career == false then return nil end
	local have = known[id]
	local card = have and have.card or nil
	local here = Players:GetPlayerByUserId(id)
	-- (One who is here says how far they are themselves.)
	local rank = here and here:GetAttribute("Rank")
	if rank then
		return { rank = rank, prestige = here:GetAttribute("Prestige") or 0, k = card and card.k, d = card and card.d }
	end
	return card and { rank = card.r, prestige = card.p, k = card.k, d = card.d } or nil
end

function Standing.Words(id)
	local s = Standing.Of(id)
	if not s then return nil end
	return Career.RankName(s.prestige, s.rank) .. (s.prestige > 0 and ("  /  PRESTIGE %d"):format(s.prestige) or "") .. (s.k and "  /  K/D " .. Career.Ratio(s.k, s.d) or "")
end

local function pump()
	if asking or not remote then return end
	asking = true
	task.spawn(function()
		while #wanted > 0 do
			local ids = {}
			while #wanted > 0 and #ids < AT_ONCE do
				local id = table.remove(wanted, 1)
				if due(id) then
					table.insert(ids, id)
					known[id] = { at = os.clock(), card = known[id] and known[id].card or false }
				end
			end
			if #ids > 0 then
				remote:FireServer("cards", ids)
				task.wait(EVERY)
			end
		end
		asking = false
	end)
end

function Standing.Want(ids)
	if Config.sv_career == false then return end
	local list, have = {}, {}
	for _, from in ipairs({ ids, wanted }) do
		for _, id in ipairs(from) do
			if type(id) == "number" and id > 0 and not have[id] and due(id) then
				have[id] = true
				table.insert(list, id)
			end
		end
	end
	wanted = list
	pump()
end

function Standing.Init()
	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierCareer")
		remote.OnClientEvent:Connect(function(op, list)
			if op ~= "cards" or type(list) ~= "table" then return end
			for _, card in ipairs(list) do
				if type(card) == "table" and type(card.id) == "number" then
					known[card.id] = { at = os.clock(), card = type(card.r) == "number" and type(card.p) == "number" and card or false }
				end
			end
			Standing.Changed:Fire()
		end)
		pump()
	end)
end

return Standing
