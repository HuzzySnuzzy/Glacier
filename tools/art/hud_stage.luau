-- tools/art/hud_stage.luau: enough of Roblox to run the HUD's own code in the
-- plain Luau command line, and print what it put on screen (hud_examples.py
-- draws that). It is laid in front of the modules, which follow as MODS.

local clock = 100
local realType = type
local V = {}
V.__index = V
local function is(name) return function(t) t.__type = name return t end end
function typeof(v)
	local mt = realType(v) == "table" and getmetatable(v)
	return mt and mt.__type or realType(v)
end

local Vector2 = {} Vector2.__index = Vector2 Vector2.__type = "Vector2"
function Vector2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, Vector2) end
Vector2.zero = Vector2.new(0, 0)
local Vector3 = {} Vector3.__index = Vector3 Vector3.__type = "Vector3"
function Vector3.new(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3) end
Vector3.zero = Vector3.new()
local Color3 = {} Color3.__index = Color3 Color3.__type = "Color3"
function Color3.new(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function Color3:Lerp(o, a) return Color3.new(self.R + (o.R - self.R) * a, self.G + (o.G - self.G) * a, self.B + (o.B - self.B) * a) end
local UDim = {} UDim.__type = "UDim" UDim.__index = UDim
function UDim.new(s, o) return setmetatable({ Scale = s or 0, Offset = o or 0 }, UDim) end
local UDim2 = {} UDim2.__type = "UDim2" UDim2.__index = UDim2
function UDim2.new(a, b, c, d) return setmetatable({ X = UDim.new(a, b), Y = UDim.new(c, d) }, UDim2) end
function UDim2.fromOffset(x, y) return UDim2.new(0, x, 0, y) end
function UDim2.fromScale(x, y) return UDim2.new(x, 0, y, 0) end
UDim2.__add = function(a, b) return UDim2.new(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset) end
local function points() return { new = function(...) return { ... } end } end
local ColorSequenceKeypoint, NumberSequenceKeypoint = points(), points()
local ColorSequence = { new = function(a, b) return typeof(a) == "Color3" and { { 0, a }, { 1, b or a } } or a end }
local NumberSequence = { new = function(a, b) return realType(a) == "number" and { { 0, a }, { 1, b or a } } or a end }
local TweenInfo = { new = function(t, s, d) return { time = t or 1 } end }
local CFrame = { new = function() return {} end, Angles = function() return {} end }
local Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(u, n) local v = setmetatable({ Name = n }, { __type = "EnumItem", __tostring = function() return n end }) rawset(u, n, v) return v end })
	rawset(t, k, e)
	return e
end })

-- TIME: threads wait on the made-up clock.
local waiting = {}
local task = {}
local function resume(co, ...)
	local ok, why = coroutine.resume(co, ...)
	if not ok then error("in a thread: " .. tostring(why) .. "\n" .. debug.traceback(co)) end
end
function task.spawn(f, ...) local co = coroutine.create(f) resume(co, ...) return co end
function task.delay(s, f, ...) local a = { ... } table.insert(waiting, { clock + s, coroutine.create(function() f(table.unpack(a)) end) }) end
function task.defer(f, ...) task.delay(0, f, ...) end
function task.wait(s) table.insert(waiting, { clock + (s or 0), coroutine.running() }) coroutine.yield() return s end
local os = { clock = function() return clock end, time = function() return 0 end }
local tweens = {}

local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(self.list, f) return { Disconnect = function() end } end
	function s:Fire(...) for _, f in ipairs(self.list) do f(...) end end
	return s
end

-- INSTANCES
local DEFAULT = {
	Visible = true, Enabled = true, ZIndex = 1, Rotation = 0, AnchorPoint = Vector2.zero, Position = UDim2.new(), Size = UDim2.new(),
	BackgroundTransparency = 0, TextTransparency = 0, TextStrokeTransparency = 1, ImageTransparency = 0, TextSize = 14, Text = "",
	BackgroundColor3 = Color3.new(0.64, 0.64, 0.65), TextColor3 = Color3.new(), ImageColor3 = Color3.new(1, 1, 1), Image = "",
	TextStrokeColor3 = Color3.new(), LayoutOrder = 0, DisplayOrder = 0, Scale = 1, TextBounds = Vector2.new(70, 20),
	AbsolutePosition = Vector2.zero, AbsoluteSize = Vector2.zero, Transparency = 0, Thickness = 1,
}
local I = {}
local Instance = {}
function Instance.new(class)
	return setmetatable({ p = { ClassName = class, Name = class }, kids = {}, attrs = {}, signals = {}, on = {} }, I)
end
I.__type = "Instance"
I.__index = function(o, k)
	if o.p[k] ~= nil then return o.p[k] end
	if I[k] ~= nil then return I[k] end
	if DEFAULT[k] ~= nil then return DEFAULT[k] end
	if k == "RenderStepped" or k == "Heartbeat" or k == "OnClientEvent" or k == "PlayerAdded" or k == "Completed" then
		o.on[k] = o.on[k] or signal()
		return o.on[k]
	end
	for _, c in ipairs(o.kids) do if c.p.Name == k then return c end end
	return nil
end
I.__newindex = function(o, k, v)
	if k == "Parent" then
		local was = o.p.Parent
		if was then local at = table.find(was.kids, o) if at then table.remove(was.kids, at) end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function I:IsA(c) local n = self.ClassName return n == c or (c == "GuiObject" and (n == "Frame" or n == "TextLabel" or n == "ImageLabel")) end
function I:GetChildren() return table.clone(self.kids) end
function I:FindFirstChild(n) for _, c in ipairs(self.kids) do if c.p.Name == n then return c end end return nil end
function I:WaitForChild(n) return self:FindFirstChild(n) or error("no child " .. n .. " of " .. self.Name) end
function I:FindFirstChildOfClass(n) for _, c in ipairs(self.kids) do if c.p.ClassName == n then return c end end return nil end
function I:IsDescendantOf(a) local o = self while o do if o == a then return true end o = o.p.Parent end return false end
function I:Destroy() self.Parent = nil end
function I:GetAttribute(k) return self.attrs[k] end
function I:SetAttribute(k, v) if self.attrs[k] ~= v then self.attrs[k] = v if self.signals[k] then self.signals[k]:Fire() end end end
function I:GetAttributeChangedSignal(k) self.signals[k] = self.signals[k] or signal() return self.signals[k] end

local function named(class, name, parent) local o = Instance.new(class) o.Name = name o.Parent = parent return o end
local services = {}
local game = {}
function game:GetService(n) return services[n] end
for _, n in ipairs({ "Players", "ReplicatedStorage", "RunService", "Workspace", "Lighting" }) do services[n] = named(n, n) end
services.CollectionService = { GetTagged = function() return {} end }
services.SoundService = { PlayLocalSound = function() end }
services.HttpService = { JSONDecode = function(_, s) return s end }
services.TweenService = { Create = function(_, inst, info, goal)
	local done = signal()
	return { Completed = done, Play = function()
		for k, v in pairs(goal) do
			for i = #tweens, 1, -1 do if tweens[i].inst == inst and tweens[i].k == k then table.remove(tweens, i) end end
			table.insert(tweens, { inst = inst, k = k, from = inst[k], to = v, t0 = clock, time = info.time })
		end
	end }
end }
local workspace = services.Workspace
local Players = services.Players
local me = named("Player", "Me", Players)
me.UserId, me.DisplayName = 1, "Me"
Players.p.LocalPlayer = me
function Players.GetPlayers() local t = {} for _, c in ipairs(Players.kids) do t[#t + 1] = c end return t end
named("PlayerGui", "PlayerGui", me)
local math = setmetatable({}, { __index = math })
do local seed = 7 math.random = function(a, b) seed = (seed * 16807) % 2147483647 local r = seed / 2147483647 if not a then return r end if not b then a, b = 1, a end return a + (r * (b - a + 1)) // 1 end end

local function mix(a, b, t)
	local ty = typeof(a)
	if ty == "number" then return a + (b - a) * t end
	if ty == "Color3" then return a:Lerp(b, t) end
	if ty == "UDim2" then return UDim2.new(mix(a.X.Scale, b.X.Scale, t), mix(a.X.Offset, b.X.Offset, t), mix(a.Y.Scale, b.Y.Scale, t), mix(a.Y.Offset, b.Y.Offset, t)) end
	return b
end
local frame = nil   -- called each step, by what is run
local function run(seconds)
	local stop = clock + seconds
	while clock < stop - 1e-6 do
		clock += 1 / 60
		for i = #waiting, 1, -1 do
			if waiting[i] and waiting[i][1] <= clock then local w = table.remove(waiting, i) resume(w[2]) end
		end
		for i = #tweens, 1, -1 do
			local w = tweens[i]
			local t = math.clamp((clock - w.t0) / w.time, 0, 1)
			w.inst[w.k] = mix(w.from, w.to, t)
			if t >= 1 then table.remove(tweens, i) end
		end
		services.RunService.RenderStepped:Fire(1 / 60)
		services.RunService.Heartbeat:Fire(1 / 60)
		if frame then frame(1 / 60) end
	end
end

-- WHAT IS ON SCREEN, as JSON.
local KEEP = { "Name", "ClassName", "ZIndex", "Rotation", "AnchorPoint", "Position", "Size", "BackgroundTransparency", "BackgroundColor3",
	"TextTransparency", "TextStrokeTransparency", "TextStrokeColor3", "TextColor3", "TextSize", "Text", "RichText", "Font", "TextXAlignment", "TextYAlignment",
	"Image", "ImageTransparency", "ImageColor3", "ImageRectOffset", "ImageRectSize", "LayoutOrder", "Scale", "Padding", "FillDirection",
	"HorizontalAlignment", "VerticalAlignment", "SortOrder", "CornerRadius", "Color", "Transparency", "Thickness", "Enabled", "AutomaticSize", "TextTruncate" }
local function json(v)
	local ty = typeof(v)
	if ty == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
	if ty == "number" then return v == v and math.abs(v) ~= math.huge and ("%.5g"):format(v) or "0" end
	if ty == "boolean" then return tostring(v) end
	if ty == "Vector2" then return ("[%g,%g]"):format(v.X, v.Y) end
	if ty == "Color3" then return ("[%.4f,%.4f,%.4f]"):format(v.R, v.G, v.B) end
	if ty == "UDim" then return ("[%g,%g]"):format(v.Scale, v.Offset) end
	if ty == "UDim2" then return ("[%g,%g,%g,%g]"):format(v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset) end
	if ty == "EnumItem" then return '"' .. v.Name .. '"' end
	if ty == "table" then local t = {} for i, x in ipairs(v) do t[i] = json(x) end return "[" .. table.concat(t, ",") .. "]" end
	return "null"
end
local function dump(o)
	local t = {}
	for _, k in ipairs(KEEP) do
		local v = o[k]
		if v ~= nil and realType(v) ~= "function" then table.insert(t, ('"%s":%s'):format(k, json(v))) end
	end
	local kids = {}
	for _, c in ipairs(o.kids) do if c.Visible ~= false then table.insert(kids, dump(c)) end end
	table.insert(t, '"kids":[' .. table.concat(kids, ",") .. "]")
	return "{" .. table.concat(t, ",") .. "}"
end
local function shot(name)
	local t = {}
	for _, g in ipairs(me.PlayerGui.kids) do if g.ClassName == "ScreenGui" and g.Enabled then table.insert(t, dump(g)) end end
	print("SHOT " .. name .. " [" .. table.concat(t, ",") .. "]")
end
