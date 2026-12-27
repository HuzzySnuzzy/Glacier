-- ModuleScript: PartyPanel (client)
-- YOUR PARTY, up in the corner of the main menu (docs/HUB.md, Parties): who is in
-- it, how far they are, who leads it and who is not there with you.
--
--   PartyPanel.new(screen)    on a GlacierModules.MenuScreen
--   panel:Draw()              as it is now
--   panel:Show(on)            not on a page that needs the room

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local Emblems    = require(Modules:WaitForChild("Emblems"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local MyParty    = require(script.Parent:WaitForChild("MyParty"))
local Standing   = require(script.Parent:WaitForChild("Standing"))

local PartyPanel = {}
PartyPanel.__index = PartyPanel

local W, ROW, TOP = 260, 25, 30
local okFont, FACE = pcall(Font.new, MenuScreen.FONT, Enum.FontWeight.Medium)
local TEXT, DIM, FAINT = Color3.fromRGB(240, 240, 240), Color3.fromRGB(170, 170, 170), Color3.fromRGB(110, 114, 120)

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, x, w, words, size, colour, right)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, Text = words, TextSize = size, TextColor3 = colour,
		Position = UDim2.fromOffset(x, 0), Size = UDim2.new(0, w, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = right and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
	})
	if okFont then l.FontFace = FACE end
	return l
end

-- Where one of them is, when that is not here with you.
local function whereabouts(one)
	if one.away then return "AWAY" end
	if Players:GetPlayerByUserId(one.id) then return nil end
	return one.w and "IN A MATCH" or "AT THE MENU"
end

function PartyPanel.new(screen)
	local self = setmetatable({ screen = screen, rows = {}, shown = true }, PartyPanel)
	self.frame = make("Frame", screen.root, {
		Name = "Party", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 36), Size = UDim2.fromOffset(W, TOP),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false,
	})
	self.edge = make("Frame", self.frame, { Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0 })
	local head = make("Frame", self.frame, { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, TOP - 2) })
	self.title = label(head, 10, 150, "PARTY", 17, DIM)
	self.count = label(head, W - 90, 80, "", 17, DIM, true)
	return self
end

function PartyPanel:Draw()
	local party = MyParty.Now()
	self.frame.Visible = party ~= nil and self.shown
	for _, row in ipairs(self.rows) do row:Destroy() end
	self.rows = {}
	if not party then return end
	local ids = {}
	for _, one in ipairs(party.m) do table.insert(ids, one.id) end
	Standing.Want(ids)
	self.edge.BackgroundColor3 = self.screen.accent or MenuScreen.ORANGE
	self.count.Text = ("%d / %d"):format(#party.m, party.x)
	for i, one in ipairs(party.m) do
		local row = make("Frame", self.frame, {
			Name = "One" .. i, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, TOP + (i - 1) * ROW), Size = UDim2.fromOffset(W, ROW),
		})
		local where = whereabouts(one)
		make("ImageLabel", row, {
			Name = "Face", BackgroundColor3 = Color3.fromRGB(30, 36, 44), BorderSizePixel = 0, Position = UDim2.fromOffset(10, 2), Size = UDim2.fromOffset(21, 21),
			Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(one.id), ImageTransparency = one.away and 0.6 or 0,
		})
		local far = Standing.Of(one.id)
		local x = 38
		if far then
			Emblems.Make(row, { rank = far.rank, prestige = far.prestige }, 21, { Position = UDim2.fromOffset(x, 2) })
			x += 26
		end
		local leads = one.id == party.lead
		-- (The leader says so, unless there is a match to say they are in.)
		local tag = leads and not one.away and not (where and one.w) and "LEADER" or where
		local room = tag and 88 or 0
		label(row, x, W - x - 10 - room, one.name, 18, one.away and FAINT or TEXT)
		if tag then label(row, W - 10 - room, room, tag, 14, leads and not one.away and (self.screen.accent or MenuScreen.ORANGE) or FAINT, true) end
		self.rows[i] = row
	end
	self.frame.Size = UDim2.fromOffset(W, TOP + #party.m * ROW + 4)
end

function PartyPanel:Show(on)
	if on == self.shown then return end
	self.shown = on
	self.frame.Visible = on and MyParty.Now() ~= nil
end

return PartyPanel
