-- ModuleScript: ReplicatedStorage/GlacierModules/CardImages
-- WHAT A CARD LOOKS LIKE (docs/CARDS.md): its picture out of the sheets, its
-- name on the plate, and the one back they all share. The menu, the card in
-- your hand and the end of a game all draw them with this.
--
-- The sheets are assets/cards/cards_1.png to cards_3.png, drawn by
-- tools/art/cards.py: fifteen cards on each, in CardSettings' order, and the
-- back after the last. SHEETS has their ids as uploaded; drawn again, upload
-- them (Studio: View > Asset Manager > Bulk Import) and put the new ones in.
-- At 0 a plain card in its rarity's colour stands in.
--
--   CardImages.Make(parent, id, props)   a card (id nil: its back) in an
--                                        ImageLabel; make it W by H, or any
--                                        size of that shape
--   CardImages.Set(label, id)            another on the same one
--   CardImages.Rect(id)                  image, rect offset, rect size; nil
--                                        with no picture
--   CardImages.Colour(id)                its rarity's
--   CardImages.Draw(id, faint)           what a MenuScreen box takes for its
--                                        `draw`: the card, as large as fits

local Cards = require(script.Parent:WaitForChild("Cards"))
Cards.Use(require(script.Parent:WaitForChild("CardSettings")))

local CardImages = {}

CardImages.SHEETS = { 113196643829113, 129988034085000, 89427535308728 }   -- cards_1.png, cards_2.png   1024 x 1024; cards_3.png   1024 x 341

local W, H, ACROSS, DOWN = 204, 341, 5, 3
CardImages.W, CardImages.H = W, H
-- The plate its name goes on: x, y, wide, high, as shares of the card.
CardImages.PLATE = { 20 / W, 285 / H, 164 / W, 42 / H }
-- A square out of its picture, in the sheet's px from the card's corner: x, y, how
-- large (the core of the Zombies HUD's dial).
CardImages.PICTURE = { 10, 52, 184 }

local function asset(id)
	return type(id) == "number" and ("rbxassetid://%.0f"):format(id) or tostring(id)
end

local FONT = "rbxasset://fonts/families/Oswald.json"
local INK = Color3.fromRGB(240, 246, 252)

function CardImages.Colour(id)
	local r = Cards.Rarity(id)
	local c = r and r.colour or { 120, 210, 255 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

function CardImages.Rect(id)
	local card = Cards.Get(id)
	if card and card.image then return asset(card.image), Vector2.zero, Vector2.zero end
	local at = (card and card.index or #Cards.All() + 1) - 1
	local sheet = tonumber(CardImages.SHEETS[math.floor(at / (ACROSS * DOWN)) + 1]) or 0
	if sheet <= 0 then return nil end
	at = at % (ACROSS * DOWN)
	return ("rbxassetid://%.0f"):format(sheet), Vector2.new(at % ACROSS * W, math.floor(at / ACROSS) * H), Vector2.new(W, H)
end

-- Its name, as it goes on the plate.
function CardImages.Name(id)
	local card = Cards.Get(id)
	return card and string.upper(card.name) or ""
end

local function words(parent, name, scale)
	local t = Instance.new("TextLabel")
	t.Name, t.BackgroundTransparency, t.BorderSizePixel = name, 1, 0
	t.Position, t.Size = UDim2.fromScale(scale[1], scale[2]), UDim2.fromScale(scale[3], scale[4])
	t.TextScaled, t.TextColor3 = true, INK
	t.FontFace = Font.new(FONT, Enum.FontWeight.Medium)
	t.Parent = parent
	return t
end

function CardImages.Set(label, id)
	local image, offset, size = CardImages.Rect(id)
	local colour = CardImages.Colour(id)
	local plain = image == nil
	label.Image = image or ""
	label.ImageRectOffset, label.ImageRectSize = offset or Vector2.zero, size or Vector2.zero
	-- With no picture: a dark card, a line round it in its colour, and the
	-- first letters of its name.
	label.BackgroundColor3, label.BackgroundTransparency = colour:Lerp(Color3.fromRGB(8, 12, 18), 0.78), plain and 0 or 1
	local line, letters = label:FindFirstChild("Edge"), label:FindFirstChild("Letters")
	line.Enabled, line.Color = plain, colour
	letters.Visible, letters.TextColor3 = plain, colour
	local short = ""
	for word in string.gmatch(CardImages.Name(id), "%a+") do short ..= string.sub(word, 1, 1) end
	letters.Text = short ~= "" and short or "*"
	label.Plate.Text = CardImages.Name(id)
	label:SetAttribute("Card", id)
end

function CardImages.Make(parent, id, props)
	local label = Instance.new("ImageLabel")
	label.Name, label.BorderSizePixel, label.ScaleType = "Card", 0, Enum.ScaleType.Stretch
	local line = Instance.new("UIStroke")
	line.Name, line.Thickness, line.ApplyStrokeMode = "Edge", 2, Enum.ApplyStrokeMode.Border
	line.Parent = label
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.04, 0)
	round.Parent = label
	words(label, "Plate", CardImages.PLATE)
	words(label, "Letters", { 0.15, 0.24, 0.7, 0.36 })
	for key, value in pairs(props or {}) do label[key] = value end
	for _, t in ipairs({ label.Plate, label.Letters }) do t.ZIndex = label.ZIndex end
	CardImages.Set(label, id)
	label.Parent = parent
	return label
end

function CardImages.Draw(id, faint)
	return function(button, place)
		local w, h = place.Size.X.Offset, place.Size.Y.Offset
		local high = math.min(h, w * H / W)
		local label = CardImages.Make(button, id, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(place.Position.X.Offset + w / 2, place.Position.Y.Offset + h / 2),
			Size = UDim2.fromOffset(high * W / H, high),
		})
		if faint then CardImages.Dim(label, faint) end
	end
end

-- Dimmed, 0 to 1: one you have none of.
function CardImages.Dim(label, much)
	label.ImageTransparency = much
	label.Plate.TextTransparency, label.Letters.TextTransparency, label.Edge.Transparency = much, much, much
	if label.Image == "" then label.BackgroundTransparency = much end
end

return CardImages
