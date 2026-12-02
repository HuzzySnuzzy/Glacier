-- ModuleScript: Palette
--
-- The current material and colour: what the Block tool draws with and what
-- the Paint tool applies -- Hammer's "current texture". Remembered between
-- sessions.

local Palette = {}

Palette.MATERIALS = {
	"SmoothPlastic", "Plastic", "Concrete", "Brick", "Cobblestone", "Slate",
	"Granite", "Marble", "Pebble", "Wood", "WoodPlanks", "Metal",
	"DiamondPlate", "CorrodedMetal", "Fabric", "Sand", "Grass", "Ground",
	"Ice", "Glass", "Neon",
}

Palette.COLORS = {
	Color3.fromRGB(163, 162, 165), Color3.fromRGB(99, 95, 98), Color3.fromRGB(27, 42, 53),
	Color3.fromRGB(242, 243, 243), Color3.fromRGB(196, 40, 28), Color3.fromRGB(218, 133, 65),
	Color3.fromRGB(245, 205, 48), Color3.fromRGB(75, 151, 75), Color3.fromRGB(13, 105, 172),
	Color3.fromRGB(124, 92, 70), Color3.fromRGB(105, 64, 40), Color3.fromRGB(91, 93, 105),
}

Palette.material = "Concrete"
Palette.color = Color3.fromRGB(163, 162, 165)

Palette.Changed = Instance.new("BindableEvent")

local plugin

local function changed()
	if plugin then
		plugin:SetSetting("GlacierPalette", { material = Palette.material, color = Palette.color:ToHex() })
	end
	Palette.Changed:Fire()
end

function Palette.Init(p)
	plugin = p
	local saved = p:GetSetting("GlacierPalette")
	if type(saved) == "table" then
		local ok = pcall(function() return Enum.Material[saved.material] end)
		if ok and type(saved.material) == "string" then Palette.material = saved.material end
		local okColor, color = pcall(Color3.fromHex, saved.color)
		if okColor and color then Palette.color = color end
	end
end

function Palette.SetMaterial(name)
	Palette.material = name
	changed()
end

function Palette.SetColor(color)
	Palette.color = color
	changed()
end

-- "#d97326" or "d97326". Returns ok, reason.
function Palette.SetHex(text)
	local ok, color = pcall(Color3.fromHex, (string.gsub(text or "", "%s", "")))
	if not ok or not color then return false, "not a hex colour" end
	Palette.SetColor(color)
	return true
end

function Palette.ApplyTo(part)
	part.Material = Enum.Material[Palette.material]
	part.Color = Palette.color
end

-- Hammer's eyedropper: take the material and colour off a part.
function Palette.Sample(part)
	Palette.material = part.Material.Name
	Palette.color = part.Color
	changed()
end

return Palette
