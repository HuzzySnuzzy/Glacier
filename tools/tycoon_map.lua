-- tools/tycoon_map.lua: the Tycoon pack's rules and its map, outside Roblox: the map's file
-- as instances enough for the pack's own Read to read. For test_tycoon.lua,
-- test_airroute.lua and the like:
--
--   local M = dofile(root .. "/tools/tycoon_map.lua")(root)
--   M.Rules, M.Ice, M.Growth, M.Goals, M.Read    the modules
--   M.map, M.tags                                the map; { [tag] = { inst, ... } }
return function(root, name)
name = name or "TY_IceWorks"
local PACK = root .. "/src/ServerStorage/Packs/Tycoon/"
local Rules = dofile(PACK .. "Systems/Tycoon/Rules.luau")
local Ice = dofile(PACK .. "Systems/Tycoon/Ice.luau")
local Growth = dofile(PACK .. "Systems/Tycoon/Growth.luau")
local Goals = dofile(PACK .. "Systems/Tycoon/Goals.luau")

local function decode(s)
	local i = 1
	local value
	local function skip() i = string.find(s, "[^ \n\r\t]", i) or #s + 1 end
	local function str()
		local j = i + 1
		while true do
			local ch = string.sub(s, j, j)
			if ch == "\\" then j = j + 2 elseif ch == '"' then break else j = j + 1 end
		end
		local out = string.gsub(string.sub(s, i + 1, j - 1), "\\(.)", "%1")
		i = j + 1
		return out
	end
	function value()
		skip()
		local ch = string.sub(s, i, i)
		if ch == "{" then
			local out = {}
			i = i + 1
			skip()
			while string.sub(s, i, i) ~= "}" do
				skip()
				local k = str()
				skip()
				i = i + 1
				out[k] = value()
				skip()
				if string.sub(s, i, i) == "," then i = i + 1 end
				skip()
			end
			i = i + 1
			return out
		elseif ch == "[" then
			local out = {}
			i = i + 1
			skip()
			while string.sub(s, i, i) ~= "]" do
				out[#out + 1] = value()
				skip()
				if string.sub(s, i, i) == "," then i = i + 1 end
				skip()
			end
			i = i + 1
			return out
		elseif ch == '"' then return str()
		elseif string.sub(s, i, i + 3) == "true" then i = i + 4 return true
		elseif string.sub(s, i, i + 4) == "false" then i = i + 5 return false
		elseif string.sub(s, i, i + 3) == "null" then i = i + 4 return nil end
		local a_, b_ = string.find(s, "^-?[%d%.eE%+%-]+", i)
		i = b_ + 1
		return tonumber(string.sub(s, a_, b_))
	end
	return value()
end

local V = {}
V.__index = V
V.__mul = function(p, k) return setmetatable({ X = p.X * k, Y = p.Y * k, Z = p.Z * k }, V) end
local function v3(x_, y_, z_) return setmetatable({ X = x_, Y = y_, Z = z_ }, V) end
local tags = {}
local Inst = {}
Inst.__index = Inst
function Inst:IsA(class) return self.ClassName == class or class == "BasePart" and (self.ClassName == "Part" or self.ClassName == "WedgePart") end
function Inst:FindFirstChild(name_, deep)
	for _, ch in ipairs(deep and self:GetDescendants() or self.kids) do if ch.Name == name_ then return ch end end
end
function Inst:IsDescendantOf(o)
	local p = self.Parent
	while p do if p == o then return true end p = p.Parent end
	return false
end
function Inst:GetAttribute(k) local v = self.attrs[k] return v end
function Inst:GetDescendants()
	local out = {}
	local function go(p) for _, ch in ipairs(p.kids) do out[#out + 1] = ch go(ch) end end
	go(self)
	return out
end
function Inst:GetBoundingBox()
	local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
	for _, d in ipairs(self:GetDescendants()) do
		if d.CFrame then
			for i, axis in ipairs({ "X", "Y", "Z" }) do
				local r = d.CFrame.rows[i]
				local h = (math.abs(r[1]) * d.Size.X + math.abs(r[2]) * d.Size.Y + math.abs(r[3]) * d.Size.Z) / 2
				lo[i], hi[i] = math.min(lo[i], d.CFrame.Position[axis] - h), math.max(hi[i], d.CFrame.Position[axis] + h)
			end
		end
	end
	return { Position = v3((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2), RightVector = v3(1, 0, 0), UpVector = v3(0, 1, 0), LookVector = v3(0, 0, -1) },
		v3(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
end
local function build(node, parent, name)
	local p = node.properties or {}
	local inst = setmetatable({ ClassName = node.className, Name = node.name or name, Parent = parent, attrs = node.attributes or {}, kids = {} }, Inst)
	if p.Size and p.CFrame then
		local cf = p.CFrame.CFrame
		local o = cf.orientation
		inst.Size = v3(p.Size[1], p.Size[2], p.Size[3])
		inst.CFrame = { rows = o, Position = v3(cf.position[1], cf.position[2], cf.position[3]), RightVector = v3(o[1][1], o[2][1], o[3][1]),
			UpVector = v3(o[1][2], o[2][2], o[3][2]), LookVector = v3(-o[1][3], -o[2][3], -o[3][3]) }
	end
	for _, tag in ipairs(p.Tags and p.Tags.Tags or {}) do
		tags[tag] = tags[tag] or {}
		table.insert(tags[tag], inst)
	end
	for _, k in ipairs(node.children or {}) do table.insert(inst.kids, build(k, inst)) end
	return inst
end

local Read
do
	local src = assert(io.open(PACK .. "Systems/Tycoon/Read.luau")):read("*a")
	local env = setmetatable({
		game = { GetService = function() return { GetTagged = function(_, tag) return tags[tag] or {} end } end },
		script = { Parent = { WaitForChild = function(_, k) return k end } },
		require = function(k) return assert(({ Rules = Rules, Ice = Ice, Growth = Growth })[k], k) end,
	}, { __index = _G })
	Read = assert(loadstring(src, "Read"))
	setfenv(Read, env)
	Read = Read()
end

local f = assert(io.open(PACK .. "Maps/" .. name .. ".model.json"))
local map = build(decode(f:read("*a")), nil, name)
f:close()
return { Rules = Rules, Ice = Ice, Growth = Growth, Goals = Goals, Read = Read, map = map, tags = tags, v3 = v3 }
end
