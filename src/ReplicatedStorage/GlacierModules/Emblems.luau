-- ModuleScript: Emblems
-- A RANK'S EMBLEM, and a name with it: the emblem, the clan tag, the name --
-- [emblem] [ICE] Name -- wherever a player's name is drawn (docs/CAREER.md).
--
--   local mark = Emblems.MarkOf(plr)        { rank, prestige, tag }, from their
--                                           attributes (CareerServer sets them;
--                                           a match's bots have them too); nil
--                                           for somebody with no rank here
--   Emblems.Name("Kestrel", mark)           "[ICE] Kestrel"
--   Emblems.Make(parent, mark, 24, props)   the emblem, 24 pixels square: an
--                                           ImageLabel with what `props` say
--   Emblems.Set(label, mark)                another in the same one (nil: hidden)
--
-- THE PICTURES are two sheets of 8 by 8, 128 pixels each: prestige 0's eleven
-- ranks, then prestige 1's, and so on, and a credit after the last of them.
-- tools/make_emblems.py draws them (assets/emblems/). Without their ids
-- here the rank's number stands in for its emblem.

local Emblems = {}

-- (rbxassetid numbers of emblems_1.png and emblems_2.png; 0: not uploaded)
Emblems.SHEETS = { 129512493546983, 135297213153510 }
Emblems.RANKS = 11
local ACROSS, CELL = 8, 128
local CREDIT = 121             -- the cell after the last emblem

-- What stands in for them: a plate of the prestige's colour, warm to cold.
local PLATES = {
	[0] = { 120, 126, 134 }, { 168, 112, 66 }, { 176, 184, 194 }, { 214, 172, 74 }, { 92, 128, 170 }, { 150, 190, 220 },
	{ 74, 92, 128 }, { 110, 206, 170 }, { 58, 128, 236 }, { 170, 232, 252 }, { 214, 40, 44 },
}

local function number(v, least, most)
	v = tonumber(v)
	return v and v == v and math.max(least, math.min(math.floor(v), most)) or nil
end

function Emblems.MarkOf(who)
	if who == nil then return nil end
	local rank = number(who:GetAttribute("Rank"), 1, Emblems.RANKS)
	if not rank then return nil end
	local tag = who:GetAttribute("ClanTag")
	return { rank = rank, prestige = number(who:GetAttribute("Prestige"), 0, 10) or 0, tag = type(tag) == "string" and tag ~= "" and tag or nil }
end

function Emblems.Name(name, mark)
	return mark and mark.tag and ("[%s] %s"):format(mark.tag, name) or name
end

-- Something that is the same for the same mark, for telling them apart.
function Emblems.Key(mark)
	return mark and ("%d.%d.%s"):format(mark.prestige, mark.rank, mark.tag or "") or ""
end

local function cell(index)
	local sheet = Emblems.SHEETS[math.floor(index / (ACROSS * ACROSS)) + 1]
	if not sheet or sheet == 0 then return nil end
	local at = index % (ACROSS * ACROSS)
	return "rbxassetid://" .. string.format("%.0f", sheet), Vector2.new(at % ACROSS * CELL, math.floor(at / ACROSS) * CELL), Vector2.new(CELL, CELL)
end

-- An emblem's picture: image, rect offset, rect size; nil until uploaded.
function Emblems.Picture(prestige, rank)
	return cell((number(prestige, 0, 10) or 0) * Emblems.RANKS + (number(rank, 1, Emblems.RANKS) or 1) - 1)
end

-- The sign of a credit, for beside a number of them.
function Emblems.CreditPicture() return cell(CREDIT) end

function Emblems.Set(label, mark)
	label.Visible = mark ~= nil
	if not mark then return end
	local image, offset, size = Emblems.Picture(mark.prestige, mark.rank)
	label.Image = image or ""
	if image then label.ImageRectOffset, label.ImageRectSize = offset, size end
	local stand = label:FindFirstChild("Stand")
	if image then
		if stand then stand:Destroy() end
		return
	end
	if not stand then
		stand = Instance.new("TextLabel")
		stand.Name, stand.BorderSizePixel, stand.AnchorPoint = "Stand", 0, Vector2.new(0.5, 0.5)
		stand.Position, stand.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.86, 0.86)
		stand.Font, stand.TextScaled = Enum.Font.GothamBlack, true
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.22, 0)
		round.Parent = stand
		stand.Parent = label
	end
	local c = PLATES[mark.prestige] or PLATES[0]
	stand.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
	stand.TextColor3 = mark.prestige == 10 and Color3.new(1, 1, 1) or Color3.fromRGB(14, 18, 24)
	stand.Text = tostring(mark.rank)
	stand.ZIndex = label.ZIndex
end

function Emblems.Make(parent, mark, size, props)
	local label = Instance.new("ImageLabel")
	label.Name, label.BackgroundTransparency, label.BorderSizePixel = "Emblem", 1, 0
	label.Size, label.ScaleType = UDim2.fromOffset(size, size), Enum.ScaleType.Fit
	for key, value in pairs(props or {}) do label[key] = value end
	Emblems.Set(label, mark)
	label.Parent = parent
	return label
end

return Emblems
