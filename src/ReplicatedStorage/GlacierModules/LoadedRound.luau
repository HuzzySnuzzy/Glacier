-- ModuleScript: ReplicatedStorage.GlacierModules.LoadedRound
-- THE ROUND YOU CAN SEE IN THE GUN -- a rocket in an RPG's tube, an arrow
-- nocked on a bow, a 40 mm round in an open breech: hidden once it has been
-- fired (the magazine empty), and back in as you reload -- at the reload
-- animation's event, or when the reload finishes.
--
-- On the weapon's module:
--
--   loadedRound = {
--       part = "Rocket",     -- the round in the weapon's model: a Model or a
--                            -- part, by name (looked for all through it)
--       marker = "RoundIn",  -- the reload animation's event where it is back
--                            -- in (Animation Editor: Add Animation Event);
--                            -- left out: when the reload finishes
--   }
--   loadedRound = "Rocket"   -- the part only: back when the reload finishes
--
-- Shared: the server keeps the RoundPart and RoundLoaded attributes on the
-- gun in a player's or an NPC's hands (tagged TAG) for everyone else to
-- see; each client hides its own (Player/RoundView) by its own magazine.

local LoadedRound = {}

LoadedRound.TAG = "GlacierLoadedRound"

-- { part, marker } for a weapon's stats, or nil when it shows no round.
function LoadedRound.Of(stats)
	if type(stats) ~= "table" then return nil end
	local c = stats.loadedRound
	if type(c) == "string" and c ~= "" then return { part = c } end
	if type(c) == "table" and type(c.part) == "string" and c.part ~= "" then
		return {
			part = c.part,
			marker = (type(c.marker) == "string" and c.marker ~= "") and c.marker or nil,
		}
	end
	return nil
end

return LoadedRound
