-- ModuleScript: LazyTracks
-- Parent: Player
--
-- A BODY'S ANIMATIONS, LOADED AS IT PLAYS THEM. Another body has some forty
-- (its walk and stances, its gun's); loaded all at once for each that came in,
-- a match's bots spawning together cost a frame hundreds. Most play five or
-- six in a life. So a set is a table of tracks by name, as ever, but each is
-- loaded the first time it is asked for (set.Run), and pairs() over it gives
-- those there are. rawget(set, name) asks without loading.
--
-- So that the first of a kind is there when it is wanted, what a set may play is
-- fetched ahead (Warm), once for each animation however many bodies have it.

local ContentProvider = game:GetService("ContentProvider")

local LazyTracks = {}

-- defs: { [name] = def }. load(name, def): its track, or nil (not asked again).
-- loaded(name, track): told of each as it comes.
function LazyTracks.New(defs, load, loaded)
	local none = {}
	return setmetatable({}, { __index = function(set, name)
		local def = defs[name]
		if def == nil or none[name] then return nil end
		local track = load(name, def)
		if not track then
			none[name] = true
			return nil
		end
		rawset(set, name, track)
		if loaded then loaded(name, track) end
		return track
	end })
end

local warmed = {}          -- [content id] = asked for

-- ids: { content id }.
function LazyTracks.Warm(ids)
	local list = {}
	for _, id in ipairs(ids) do
		if not warmed[id] then
			warmed[id] = true
			local a = Instance.new("Animation")
			a.AnimationId = id
			table.insert(list, a)
		end
	end
	if #list == 0 then return end
	task.spawn(function() pcall(function() ContentProvider:PreloadAsync(list) end) end)
end

return LazyTracks
