-- ModuleScript: GunsmithPlace
-- WHERE AN ATTACHMENT GOES, ON ONE GUN OR ON ALL OF THEM (the Gunsmith tab's
-- Place on; ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
--
--   ON EVERY GUN  its Mount, in its own model: that goes on a gun's point for
--                 its slot (Optic, Grip...). Move it and it moves on every gun.
--   ON ONE GUN    a point of its own on that gun's model, named after both:
--                 Optic_RedDot. Its Mount goes there instead, on that gun only.
--
-- Save writes what the placing room (GunsmithTab) was left with: for the gun
-- it was placed on, or for every gun -- and then a gun with a place of its own
-- for it is written again too, so that it stays where it was put there.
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

-- Its own point on a gun's model, or nil.
function Place.Own(gunModel, pointName, attachment)
	return Points.PointOf(gunModel, Place.Name(pointName, attachment))
end

-- The guns, of these models, with a place of their own for it.
function Place.Guns(models, pointName, attachment)
	local out = {}
	for _, m in ipairs(models) do
		if Place.Own(m, pointName, attachment) then table.insert(out, m) end
	end
	return out
end

-- What a gun's model has a place of its own for, on one point: { name, ... }.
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

-- That gun's own place for it taken away: it sits as on any other gun again.
function Place.Clear(gunModel, pointName, attachment)
	local own = Place.Own(gunModel, pointName, attachment)
	if not own then return false, "it has no place of its own there" end
	return History.Record("Glacier: " .. attachment .. " on " .. gunModel.Name .. " as on any gun",
		function() own.Parent = nil end)
end

-- Where its Mount is in its own model, in the world; nil with none.
function Place.MountAt(source)
	local m = pointIn(source, "Mount")
	return m and worldOf(m) or nil
end

-- Its Mount went from `was` to `now` (both MountAt): the guns with a place of
-- their own for it, theirs moved along so that it stays where it was on them.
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
-- every: for every gun, not only this one. models: every gun's model.
-- Returns { wrote, own = whether this gun has its own place now, kept = guns
-- left with theirs }, or nil and why.
function Place.Save(p, every, models)
	local at = p.point.WorldCFrame
	local mount = pointIn(p.source, "Mount")
	-- With no Mount there is no place on every gun yet: this makes it.
	every = every or mount == nil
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
	local moved = {}
	for _, name in ipairs({ "AimPoint", "Emitter" }) do
		local a, was = pointIn(p.piece, name), pointIn(p.source, name)
		local part = a and Points.Counterpart(p.piece, p.source, a.Parent)
		if part and not (was and was.Parent == part and same(was.CFrame, a.CFrame)) then
			table.insert(moved, { name = name, part = part, cf = a.CFrame, inst = was })
		end
	end

	local out = { wrote = {}, own = false, kept = {} }
	local ownName = Place.Name(p.pointName, p.name)
	local gunMoved = not same(p.from, at)
	local function onGun(world) return p.gunModel:GetPivot() * p.gun:GetPivot():ToObjectSpace(world) end
	local ok, err = History.Record("Glacier: place " .. p.name .. " on " .. p.gunModel.Name, function()
		-- The gun's own point for the slot, when it was a guess or was moved.
		if p.guessed or gunMoved then
			local onPart = p.pointName == "Mag" and Points.MagPart(p.gunModel) or nil
			Points.Put(p.gunModel, p.pointName, onGun(at), onPart)
			table.insert(out.wrote, p.gunModel.Name .. "'s " .. p.pointName .. " point")
		end
		local own = Points.PointOf(p.gunModel, ownName)
		if every then
			local was = Place.MountAt(p.source)
			local m = mount or Instance.new("Attachment")
			m.Name = "Mount"
			m.Parent = srcHost
			m.CFrame = host.CFrame:ToObjectSpace(at)
			if own then own.Parent = nil end
			out.kept = Place.KeepOwn(models, p.pointName, p.name, was, Place.MountAt(p.source))
			table.insert(out.wrote, "its place on every gun")
		else
			local sits = host.CFrame * mount.CFrame
			if same(sits, at) then
				-- Where it goes on any gun: no place of its own needed.
				if own then own.Parent = nil end
				table.insert(out.wrote, "its place on " .. p.gunModel.Name .. " (as on any gun)")
			else
				local onPart = p.onMag and Points.MagPart(p.gunModel) or Points.Counterpart(p.gun, p.gunModel, p.point.Parent)
				Points.Put(p.gunModel, ownName, onGun(sits), onPart)
				out.own = true
				table.insert(out.wrote, "its place on " .. p.gunModel.Name .. " alone")
			end
		end
		for _, m in ipairs(moved) do
			local a = m.inst or Instance.new("Attachment")
			a.Name = m.name
			a.Parent = m.part
			a.CFrame = m.cf
			table.insert(out.wrote, "its " .. m.name .. " (every gun)")
		end
	end)
	if not ok then return nil, err end
	return out
end

return Place
