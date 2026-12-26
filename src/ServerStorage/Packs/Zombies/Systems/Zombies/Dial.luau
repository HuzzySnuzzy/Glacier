-- ModuleScript: Zombies/Dial -- what Zombies has on the device in the corner
-- (GlacierModules/HudDevice), as Black Ops 3 has it, frozen over:
--
--   UP     the card in your hand, in its rarity's colour; the card itself stands in
--          the pouch on top. One that is burning colours the ball in the middle, the
--          lights round it going out, its seconds in the window on top
--   RIGHT  trip mines, how many in the window beside it
--   DOWN   your shield, how much of it is left in the window below
--   LEFT   what the easter egg has you carrying
--
-- Without the device's pictures Pad draws a plain cross instead, and the engine its
-- own ammo.
--
--   Dial.New(gui, G)     { Paint(s), Layout(), Burning(id, seconds), Over(id) }
--                        (Pad: s, what there is to use)
--   Dial.device          the device, for Client to put the points clear of it (Room)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))

local Dial = {}

local WHITE = Color3.new(1, 1, 1)

function Dial.New(gui, G)
	local device = assert(G.HudDevice({ gui = gui, name = "Dial", pouch = true }), "no pictures")
	local ICE, WARN, BAD = device.ICE, device.WARN, device.BAD
	Dial.device = device
	local self = { Layout = device.Layout, tapped = true }      -- (its keys are buttons, on a phone)
	local was = nil              -- what Pad last said
	local burnt = nil            -- the card that is on

	-- `s`: card (its id), mines, alt (the gun has another way of firing), shield (0 to
	-- 1), item, and key(id), what is on that arm.
	function self.Paint(s)
		device.Plate("up", { icon = "card", colour = s.card and CardImages.Colour(s.card):Lerp(WHITE, 0.12) or nil, count = s.card and "1", key = s.key("card") })
		local mines = s.mines or 0
		device.Plate("right", {
			icon = "mine", colour = (s.alt or mines > 0) and ICE or nil, count = s.alt and "ALT" or (s.mines and tostring(s.mines)), hot = not s.alt and s.mines == 0, key = s.key("gear"),
		})
		local left = s.shield
		device.Plate("down", {
			icon = "shield", colour = left and (left < 0.3 and BAD or (left < 0.6 and WARN or ICE)) or nil, count = left and tostring(math.max(math.ceil(left * 100), 0)),
			hot = left ~= nil and left < 0.3, flash = left and was and was.shield and left < was.shield, key = s.key("shield"),
		})
		device.Plate("left", { icon = "case", colour = s.item and ICE or nil, key = s.key("item") })
		if s.card ~= (was and was.card) then
			local def = s.card and Cards.Get(s.card)
			if def then
				local image, offset, size = CardImages.Rect(s.card)
				device.Card({ id = s.card, image = image, offset = offset, size = size, name = def.name, colour = CardImages.Colour(s.card) })
			else
				device.Card(nil)
			end
		end
		was = s
	end

	function self.Burning(id, seconds)
		local def = Cards.Get(id)
		if not (tonumber(seconds) and def) then return end
		burnt = id
		device.Burn(CardImages.Colour(id), tonumber(seconds), def.name)
	end

	-- One is over before its time, or all of them (nil).
	function self.Over(id)
		if burnt and (id == nil or burnt == id) then
			burnt = nil
			device.Burn(nil)
		end
	end

	-- Up while Zombies runs.
	local function up() device.On(ReplicatedStorage:GetAttribute("ZombiesActive") == true) end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesActive"):Connect(up)
	up()
	return self
end

return Dial
