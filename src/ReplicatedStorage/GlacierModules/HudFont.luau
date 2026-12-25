-- ModuleScript: ReplicatedStorage/GlacierModules/HudFont
-- LETTERING OF THE GAME'S OWN for a HUD: narrow squared capitals cut out of clear
-- crystal, a light behind the large ones. Roblox takes no font of one's own, so it
-- is a picture, and what is written with it is made of pieces of that. For any HUD,
-- the engine's or a pack's.
--
--   local w = HudFont.New(parent, {
--       position = UDim2, anchor = Vector2,
--       high = 14,             -- its capitals' height, px
--       wide = 120,            -- the most room there is: longer, and it is made smaller
--       align = "left", "center" or "right",
--       large = true,          -- the thin ones, lit from behind: figures only, 0-9 - + / %
--                              -- and the endless sign; the icons "lethal", "tactical"
--       colour = Color3, glow = Color3, z = 1, name = "Mag",
--   })
--   w.Set("AK-47")             -- small letters are written as capitals
--   w.Set(HudFont.LETHAL)      -- an icon in place of a word (HudFont.TACTICAL)
--   w.Write("AK-47")           -- one letter after the other, each with a flash
--   w.Colour(colour, glow)     w.Show(on)
--   w.Fade(0 to 1, seconds)    as Transparency; at once without `seconds`
--   w.text                     what it says        w.frame   what it is in
--
-- The sheet is assets/hud/hudfont.png, drawn by tools/art/hudfont.py. Upload it
-- (Studio: View > Asset Manager > Bulk Import) and put its id in SHEET. AT 0, and for
-- a word with something in it that the sheet has not (a letter with an accent,
-- another alphabet), the HUD's own face stands in.

local HudFont = {}

HudFont.SHEET = 111496996703914   -- hudfont.png   1024 x 1024

-- Where each letter is on it, and how wide (x, y, wide); `line` high, its capitals
-- `cap` of that, `pad` clear round them.
-- (hudfont.py writes from here
HudFont.LARGE = { cap = 116, pad = 6, line = 128, at = {
	["%"] = { 0, 0, 89 }, ["+"] = { 89, 0, 62 }, ["-"] = { 151, 0, 47 }, ["/"] = { 198, 0, 56 }, ["0"] = { 254, 0, 67 },
	["1"] = { 321, 0, 47 }, ["2"] = { 368, 0, 65 }, ["3"] = { 433, 0, 65 }, ["4"] = { 498, 0, 68 }, ["5"] = { 566, 0, 65 },
	["6"] = { 631, 0, 67 }, ["7"] = { 698, 0, 64 }, ["8"] = { 762, 0, 67 }, ["9"] = { 829, 0, 67 },
	["\226\136\158"] = { 896, 0, 101 }, ["lethal"] = { 0, 128, 97 }, ["tactical"] = { 97, 128, 76 },
} }
HudFont.GLOW = { cap = 58, pad = 18, line = 94, at = {
	["%"] = { 0, 256, 74 }, ["+"] = { 74, 256, 61 }, ["-"] = { 135, 256, 53 }, ["/"] = { 188, 256, 58 }, ["0"] = { 246, 256, 63 },
	["1"] = { 309, 256, 53 }, ["2"] = { 362, 256, 62 }, ["3"] = { 424, 256, 62 }, ["4"] = { 486, 256, 64 },
	["5"] = { 550, 256, 62 }, ["6"] = { 612, 256, 63 }, ["7"] = { 675, 256, 62 }, ["8"] = { 737, 256, 63 },
	["9"] = { 800, 256, 63 }, ["\226\136\158"] = { 863, 256, 80 }, ["lethal"] = { 943, 256, 78 }, ["tactical"] = { 0, 350, 68 },
} }
HudFont.SMALL = { cap = 44, pad = 6, line = 56, at = {
	["!"] = { 0, 444, 18 }, ["%"] = { 18, 444, 41 }, ["&"] = { 59, 444, 35 }, ["'"] = { 94, 444, 18 }, ["("] = { 112, 444, 23 },
	[")"] = { 135, 444, 23 }, ["+"] = { 158, 444, 31 }, [","] = { 189, 444, 18 }, ["-"] = { 207, 444, 25 },
	["."] = { 232, 444, 18 }, ["/"] = { 250, 444, 29 }, ["0"] = { 279, 444, 33 }, ["1"] = { 312, 444, 25 },
	["2"] = { 337, 444, 32 }, ["3"] = { 369, 444, 32 }, ["4"] = { 401, 444, 33 }, ["5"] = { 434, 444, 32 },
	["6"] = { 466, 444, 33 }, ["7"] = { 499, 444, 31 }, ["8"] = { 530, 444, 33 }, ["9"] = { 563, 444, 33 },
	[":"] = { 596, 444, 18 }, ["?"] = { 614, 444, 31 }, ["A"] = { 645, 444, 33 }, ["B"] = { 678, 444, 33 },
	["C"] = { 711, 444, 32 }, ["D"] = { 743, 444, 33 }, ["E"] = { 776, 444, 30 }, ["F"] = { 806, 444, 30 },
	["G"] = { 836, 444, 33 }, ["H"] = { 869, 444, 33 }, ["I"] = { 902, 444, 18 }, ["J"] = { 920, 444, 30 },
	["K"] = { 950, 444, 33 }, ["L"] = { 983, 444, 29 }, ["M"] = { 0, 500, 40 }, ["N"] = { 40, 500, 34 }, ["O"] = { 74, 500, 33 },
	["P"] = { 107, 500, 32 }, ["Q"] = { 139, 500, 33 }, ["R"] = { 172, 500, 33 }, ["S"] = { 205, 500, 32 },
	["T"] = { 237, 500, 32 }, ["U"] = { 269, 500, 33 }, ["V"] = { 302, 500, 34 }, ["W"] = { 336, 500, 41 },
	["X"] = { 377, 500, 34 }, ["Y"] = { 411, 500, 34 }, ["Z"] = { 445, 500, 31 }, ["\226\136\158"] = { 476, 500, 46 },
	["lethal"] = { 522, 500, 44 }, ["tactical"] = { 566, 500, 36 },
} }
-- (to here)

HudFont.LETHAL, HudFont.TACTICAL = { "lethal" }, { "tactical" }
HudFont.ICE = { Color3.fromRGB(222, 245, 255), Color3.fromRGB(40, 160, 255) }      -- colour, glow
HudFont.HOT = { Color3.fromRGB(255, 214, 200), Color3.fromRGB(255, 60, 40) }

local GAP, SPACE = 0.09, 0.32       -- between letters, and words, of a capital's height
local EACH, FLASH = 0.028, 0.22     -- seconds a letter, as it is written; that each is white

function HudFont.Has()
	return type(HudFont.SHEET) == "number" and HudFont.SHEET > 0
end

-- What `text` is made of: its letters (nil: some are not on the sheet), where each
-- begins, and how long it all is, for capitals 1 high. Figures are all as wide as
-- each other when `large`, so that a count does not shake as it runs down.
function HudFont.Lay(text, large)
	local set = large and HudFont.LARGE or HudFont.SMALL
	local letters, starts, x = {}, {}, 0
	local list = text
	if type(text) == "string" then
		list = {}
		for c in string.gmatch(string.upper(text), "[\1-\127\194-\244][\128-\191]*") do list[#list + 1] = c end
	end
	local figure = (set.at["0"][3] - 2 * set.pad) / set.cap
	for _, c in ipairs(list) do
		if c == " " then
			x = x + SPACE
		else
			local at = set.at[c]
			if not at then return nil end
			local w = (at[3] - 2 * set.pad) / set.cap
			local room = large and string.find(c, "^%d$") and figure or w
			letters[#letters + 1], starts[#starts + 1] = c, x + (room - w) / 2
			x = x + room + GAP
		end
	end
	return letters, starts, math.max(x - GAP, 0)
end

local WHITE = Color3.new(1, 1, 1)

function HudFont.New(parent, o)
	local align = o.align or "left"
	local shift = align == "right" and 1 or (align == "center" and 0.5 or 0)
	local high, z = o.high, o.z or 1
	local frame = Instance.new("Frame")
	frame.Name, frame.BackgroundTransparency, frame.BorderSizePixel, frame.ZIndex = o.name or "Words", 1, 0, z
	frame.AnchorPoint, frame.Position = o.anchor or Vector2.zero, o.position or UDim2.new()
	frame.Size = UDim2.fromOffset(o.wide, high)
	frame.Parent = parent

	local w = { frame = frame, text = "" }
	local colour, glow, clear = o.colour or HudFont.ICE[1], o.glow or HudFont.ICE[2], 0
	local letters, lights, used = {}, {}, 0
	local plain = nil          -- a TextLabel, when the sheet will not do
	local token = 0

	local function piece(pool, i, set, c, x, k, order)
		local image = pool[i]
		if not image then
			image = Instance.new("ImageLabel")
			image.BackgroundTransparency, image.BorderSizePixel, image.ZIndex = 1, 0, order
			image.Parent = frame
			pool[i] = image
		end
		local at = set.at[c]
		image.Image = ("rbxassetid://%.0f"):format(HudFont.SHEET)
		image.ImageRectOffset, image.ImageRectSize = Vector2.new(at[1], at[2]), Vector2.new(at[3], set.line)
		-- (In shares of the frame: a share can be part of a px.)
		image.Position = UDim2.fromScale((x - set.pad * k) / o.wide, 0.5 - set.line * k / 2 / high)
		image.Size = UDim2.fromScale(at[3] * k / o.wide, set.line * k / high)
		image.Visible = true
	end

	local function paint()
		for i = 1, used do
			letters[i].ImageColor3, letters[i].ImageTransparency = colour, clear
			if o.large then lights[i].ImageColor3, lights[i].ImageTransparency = glow, clear end
		end
		if plain then
			plain.TextColor3, plain.TextTransparency = colour, clear
			plain.TextStrokeColor3, plain.TextStrokeTransparency = o.large and glow:Lerp(Color3.new(0, 0, 0), 0.4) or Color3.new(0, 0, 0), 0.45 + 0.55 * clear
		end
	end

	-- `what`: a word, or an icon ({ "lethal" }).
	function w.Set(what)
		local word = type(what) == "table" and what[1] or tostring(what or "")
		if word == w.text then return false end
		w.text = word
		token = token + 1
		local list, starts, long
		if HudFont.Has() then list, starts, long = HudFont.Lay(what or "", o.large) end
		for i = 1, used do
			letters[i].Visible = false
			if o.large then lights[i].Visible = false end
		end
		used = 0
		if plain then plain.Visible = false end
		if not list then
			if type(what) == "table" then return true end         -- (no picture of it, and nothing to say)
			if not plain then
				plain = Instance.new("TextLabel")
				plain.Name, plain.BackgroundTransparency, plain.BorderSizePixel, plain.ZIndex = "Plain", 1, 0, z
				plain.AnchorPoint, plain.Position, plain.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.new(1, 0, 0, high * 1.6)
				plain.Font, plain.TextSize, plain.TextScaled = Enum.Font.Oswald, high * 1.45, false
				plain.TextXAlignment = align == "right" and Enum.TextXAlignment.Right or (align == "center" and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left)
				plain.TextTruncate = Enum.TextTruncate.AtEnd
				plain.Parent = frame
			end
			plain.Text = o.large and word or string.upper(word)
			plain.Visible = true
			paint()
			return true
		end
		local tall = math.min(high, long > 0 and o.wide / long or high)
		local from = (o.wide - long * tall) * shift
		local set = o.large and HudFont.LARGE or HudFont.SMALL
		for i, c in ipairs(list) do
			if o.large then piece(lights, i, HudFont.GLOW, c, from + starts[i] * tall, tall / HudFont.GLOW.cap, z) end
			piece(letters, i, set, c, from + starts[i] * tall, tall / set.cap, z + (o.large and 1 or 0))
		end
		used = #list
		paint()
		return true
	end

	function w.Write(what)
		if not w.Set(what) or used == 0 then return end
		local mine, n = token, used
		for i = 1, n do letters[i].Visible = false end
		task.spawn(function()
			local began = os.clock()
			while token == mine do
				local t = os.clock() - began
				local done = true
				for i = 1, n do
					local a = (t - (i - 1) * EACH) / FLASH
					letters[i].Visible = a >= 0
					if a < 1 then done = false end
					letters[i].ImageColor3 = colour:Lerp(WHITE, 1 - math.clamp(a, 0, 1))
				end
				if done then return end
				task.wait()
			end
		end)
	end

	function w.Colour(c, g)
		if c == colour and (g == nil or g == glow) then return end
		colour, glow = c, g or glow
		paint()
	end

	-- (`seconds`: that long about it.)
	local going = 0
	function w.Fade(t, seconds)
		going = going + 1
		if t == clear then return end
		if not seconds then
			clear = t
			paint()
			return
		end
		local mine, from, began = going, clear, os.clock()
		task.spawn(function()
			while going == mine do
				local a = math.min((os.clock() - began) / seconds, 1)
				clear = from + (t - from) * a
				paint()
				if a == 1 then return end
				task.wait()
			end
		end)
	end

	function w.Show(on) frame.Visible = on end
	return w
end

return HudFont
