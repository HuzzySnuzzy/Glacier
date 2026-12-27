-- ModuleScript: ReplicatedStorage/GlacierModules/BodyWatch
-- IS THE BODY YOU ARE IN THE ONE THE SERVER GAVE YOU? A respawn builds a new body
-- under the name the last one had (<UserId>RawBody), and the word to get into it comes
-- by itself (Lifecycle ADOPT). Word and body can come in either order, the word can come
-- twice, or the last body still be there as it does: the screen then sat in a body that
-- was gone, or in none. So each body has a number (its Life attribute), the word says
-- which, and twice a second the player's script (Player/init.client) asks here whether
-- what it has is what there is.
--
-- Plain Lua 5.1 (tools/test_bodywatch.lua runs it).

local BodyWatch = {}

BodyWatch.LIFE = "Life"       -- on the RawBody: which of the server's this is
BodyWatch.GONE = 0.25         -- seconds the body you have has been out of the world: into the new one, if there is one
BodyWatch.LET_GO = 1          -- ...and with none, let go of it (dead, or taken out)
BodyWatch.MISSED = 1.5        -- seconds one of yours has stood there without you: get into it

-- Fit to get into: it has a puppet that is all there, alive, and is the one meant.
function BodyWatch.Fit(body, life)
	if not body or not body.Parent then return false end
	if life ~= nil and body:GetAttribute(BodyWatch.LIFE) ~= life then return false end
	local puppet = body:FindFirstChild("Puppet")
	return puppet ~= nil and puppet.PrimaryPart ~= nil and puppet:GetAttribute("Dead") ~= true
end

-- (The last body may still be there under the same name: all of them are looked at.)
function BodyWatch.Find(world, name, life)
	for _, child in ipairs(world:GetChildren()) do
		if child.Name == name and BodyWatch.Fit(child, life) then return child end
	end
	return nil
end

-- The one meant, waited for (`wait`: a frame; `now`: seconds). nil: it never came, or
-- `stop` said not to bother.
function BodyWatch.Await(world, name, life, wait, now, seconds, stop)
	local till = now() + (seconds or 5)
	while true do
		if stop and stop() then return nil end
		local body = BodyWatch.Find(world, name, life)
		if body then return body end
		if now() >= till then return nil end
		wait()
	end
end

function BodyWatch.New() return { gone = nil, seen = nil, missed = nil } end

-- `have`: the body you are in (or nil); `there`: the one of that name in the world (or
-- nil). "leave": let go of yours; "enter": get into that one; nil: all is well.
function BodyWatch.Look(w, t, have, there)
	if have and not have.Parent then
		w.gone = w.gone or t
		local new = there ~= have and BodyWatch.Fit(there)
		if t - w.gone < (new and BodyWatch.GONE or BodyWatch.LET_GO) then return nil end
		w.gone, w.seen, w.missed = nil, nil, nil
		return new and "enter" or "leave"
	end
	w.gone = nil
	if there and there ~= have and BodyWatch.Fit(there) then
		if w.seen ~= there then w.seen, w.missed = there, t end
		if t - w.missed >= BodyWatch.MISSED then
			w.seen, w.missed = nil, nil
			return "enter"
		end
	else
		w.seen, w.missed = nil, nil
	end
	return nil
end

return BodyWatch
