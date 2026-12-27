-- ModuleScript: GunsmithPlace
-- WHICH GUNS AN ATTACHMENT GOES ON, AND WHERE (the Gunsmith tab;
-- ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
--
-- It goes on a gun whose model has a point named after the slot and it,
-- Optic_RedDot, with its Mount on that point; on a gun without one it can't
-- be put. So giving it a place on a gun is what lets that gun have it.
--
--   PutOn     its point made where the gun's own for the slot is
--   Save      its point made or moved to where the placing room (GunsmithTab)
--             was left; or its Mount moved, which moves it the same way on
--             every gun it goes on
--   TakeOff   its point taken away
--
-- Plain Lua 5.1 (the plugin's rule).

local Points = require(script.Parent.GunsmithPoints)
local History = require(script.Parent.History)

local Place = {}

-- An Attachment by name in an attachment's own model (Mount, AimPoint, Emitter).
local function pointIn(model, name)
	local a = model and model:FindFirstChild(name, true)
	if a and a:IsA("Attachment") and a.Parent and a.Parent:IsA("BasePart") then return a end
	return nil
end
Place.PointIn = pointIn

local function worldOf(att) return att.Parent.CFrame * att.CFrame end

local function same(a, b)
	return (a.Position - b.Position).Magnitude < 2e-3
		and a.LookVector:Dot(b.LookVector) > 0.999999 and a.UpVector:Dot(b.UpVector) > 0.999999
end

function Place.Name(pointName, attachment)
	return pointName .. "_" .. attachment
end

-- Its point on a gun's model, or nil: it doesn't go on it.
function Place.Own(gunModel, pointName, attachment)
	return Points.PointOf(gunModel, Place.Name(pointName, attachment))
end

-- The guns, of these models, it goes on.
function Place.Guns(models, pointName, attachment)
	local out = {}
	for _, m in ipairs(models) do
		if Place.Own(m, pointName, attachment) then table.insert(out, m) end
	end
	return out
end

-- What goes on a gun's model at one point (Optic): { name, ... }.
function Place.On(gunModel, pointName)
	local out, seen = {}, {}
	local head = pointName .. "_"
	for _, d in ipairs(gunModel:GetDescendants()) do
		if d:IsA("Attachment") and string.sub(d.Name, 1, #head) == head and not seen[d.Name]
			and Points.PointOf(gunModel, d.Name) == d then
			seen[d.Name] = true
			table.insert(out, string.sub(d.Name, #head + 1))
		end
	end
	table.sort(out)
	return out
end

-- PUT ON a gun as it is: its point made where the gun's own for the slot is
-- (or on its magazine, or a guess, which is kept as the gun's). Returns ok,
-- and whether it was a guess; or false and why.
function Place.PutOn(gunModel, pointName, attachment)
	if Place.Own(gunModel, pointName, attachment) then return false, "it goes on it already" end
	local point = Points.PointOf(gunModel, pointName)
	local mag = pointName == "Mag" and Points.MagPart(gunModel) or nil
	local world, onPart, guessed = nil, nil, false
	if point then
		world, onPart = point.WorldCFrame, point.Parent
	elseif mag then
		world, onPart = mag.CFrame, mag
	else
		local places = Points.Guess(gunModel)
		world, guessed = places and places[pointName], true
	end
	if not world then return false, gunModel.Name .. " has no " .. pointName .. " point, and none can be guessed from its shape" end
	local ok, err = History.Record("Glacier: " .. attachment .. " on " .. gunModel.Name, function()
		if guessed then Points.Put(gunModel, pointName, world) end
		Points.Put(gunModel, Place.Name(pointName, attachment), world, onPart)
	end)
	if not ok then return false, err end
	return true, guessed
end

-- TAKEN OFF it: its point goes, and it can't be put on that gun any more.
function Place.TakeOff(gunModel, pointName, attachment)
	local own = Place.Own(gunModel, pointName, attachment)
	if not own then return false, "it doesn't go on it" end
	return History.Record("Glacier: " .. attachment .. " off " .. gunModel.Name, function() own.Parent = nil end)
end

-- Where its Mount is in its own model, in the world; nil with none.
function Place.MountAt(source)
	local m = pointIn(source, "Mount")
	return m and worldOf(m) or nil
end

-- Its Mount went from `was` to `now` (both MountAt): its point on each gun
-- moved along, so that it stays where it was on them.
-- (Inside a History.Record.)
function Place.KeepOwn(models, pointName, attachment, was, now)
	local kept = {}
	if not (was and now) then return kept end
	for _, m in ipairs(models) do
		local own = Place.Own(m, pointName, attachment)
		if own then
			own.CFrame = own.CFrame * was:ToObjectSpace(now)
			table.insert(kept, m)
		end
	end
	return kept
end

-- p, what the room holds:
--   name       the attachment's (its module's)
--   source     its model; `piece` the copy of it that was moved
--   gunModel   the gun's; `gun` the copy of it
--   pointName  the gun's point for the slot (Optic...); `point` it on the
--              copy, and `from` where that was to begin with
--   guessed    the gun had none: it was put by its shape
--   onMag      it had none, but a magazine, whose place that is
--   biggest    the copy's biggest part: where a Mount goes that is not there yet
-- every: moved the same on every other gun it goes on, too. models: every
-- gun's model.
-- Returns { wrote, moved = the other guns it moved on }, or nil and why.
function Place.Save(p, every, models)
	local at = p.point.WorldCFrame
	local ownName = Place.Name(p.pointName, p.name)
	local mount = pointIn(p.source, "Mount")
	local srcHost, host
	if mount then
		srcHost, host = mount.Parent, Points.Counterpart(p.source, p.piece, mount.Parent)
	else
		host = p.biggest
		srcHost = host and Points.Counterpart(p.piece, p.source, host)
	end
	if not (host and srcHost) then return nil, "its model was changed while placing: place it again" end

	-- The sight line and the beam are the attachment's, the same on any gun:
	-- written if they were moved, or made.
	local lines = {}
	for _, name in ipairs({ "AimPoint", "Emitter" }) do
		local a, was = pointIn(p.piece, name), pointIn(p.source, name)
		local part = a and Points.Counterpart(p.piece, p.source, a.Parent)
		if part and not (was and was.Parent == part and same(was.CFrame, a.CFrame)) then
			table.insert(lines, { name = name, part = part, cf = a.CFrame, inst = was })
		end
	end

	local out = { wrote = {}, moved = {} }
	local gunMoved = not same(p.from, at)
	local function onGun(world) return p.gunModel:GetPivot() * p.gun:GetPivot():ToObjectSpace(world) end
	local ok, err = History.Record("Glacier: place " .. p.name .. " on " .. p.gunModel.Name, function()
		-- The gun's own point for the slot, when it was a guess or was moved.
		if p.guessed or gunMoved then
			local onPart = p.pointName == "Mag" and Points.MagPart(p.gunModel) or nil
			Points.Put(p.gunModel, p.pointName, onGun(at), onPart)
			table.insert(out.wrote, p.gunModel.Name .. "'s " .. p.pointName .. " point")
		end
		-- Its Mount goes on its point on this gun. Which of the two is
		-- written: the point, for this gun alone; the Mount, for all of them
		-- (or when it has none yet).
		local sits
		if mount and not every then
			sits = host.CFrame * mount.CFrame
		else
			local was = Points.PointOf(p.gun, ownName)
			sits = was and was.WorldCFrame or at
			local m = mount or Instance.new("Attachment")
			m.Name = "Mount"
			m.Parent = srcHost
			m.CFrame = host.CFrame:ToObjectSpace(sits)
			if every then
				for _, g in ipairs(Place.Guns(models, p.pointName, p.name)) do
					if g ~= p.gunModel then table.insert(out.moved, g) end
				end
			end
		end
		local onPart = p.onMag and Points.MagPart(p.gunModel) or Points.Counterpart(p.gun, p.gunModel, p.point.Parent)
		Points.Put(p.gunModel, ownName, onGun(sits), onPart)
		table.insert(out.wrote, "its place on " .. p.gunModel.Name)
		for _, l in ipairs(lines) do
			local a = l.inst or Instance.new("Attachment")
			a.Name = l.name
			a.Parent = l.part
			a.CFrame = l.cf
			table.insert(out.wrote, "its " .. l.name .. " (every gun)")
		end
	end)
	if not ok then return nil, err end
	return out
end

return Place
