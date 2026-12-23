-- ModuleScript: Entropy_Station/Menu
--
-- THE MAIN MENU'S TITLE. While this pack is loaded the engine's menu
-- (PlayerGui.menu) is titled ENTROPY STATION, with one status line under it.
--
-- Behind it is the game itself, as the engine draws it for every game:
-- blurred, with the camera circling slowly round you (Player/MenuCam --
-- cl_menu_blur, cl_menu_cinematic). This pack used to lay a painted space
-- scene over the world instead; that is gone, so the station you are
-- standing in is the menu's background. A map can choose the shot for the
-- join screen, before anyone has spawned, with a part tagged MenuCamera.
--
-- Nothing of the engine's menu is replaced: the title's text and font are
-- set and the status line added; its buttons, dialogs and animation are
-- untouched.

local Players = game:GetService("Players")

local Menu = {}

local plr = Players.LocalPlayer

local TITLE_FONT_NAME = "Michroma"   -- wide and technical; GothamBlack if this client lacks it
local ACCENT = Color3.fromRGB(143, 216, 255)
local STATUS = "DECAYING ORBIT  \u{00B7}  CREW ONLINE %d"

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function fontNamed(name, fallback)
	local ok, font = pcall(function() return Enum.Font[name] end)
	return (ok and font) or fallback
end

-- The title and the status line, on the engine's own menu panel.
local function retitle(menu)
	local panel = menu:FindFirstChild("Frame")
	local title = panel and panel:FindFirstChild("Title")
	if not (title and title:IsA("TextLabel")) then
		warn("[Entropy Station] the menu has no Frame.Title -- its title is left as it is")
		return
	end
	local function byte(c) return math.floor(c * 255 + 0.5) end
	local hex = ("#%02x%02x%02x"):format(byte(ACCENT.R), byte(ACCENT.G), byte(ACCENT.B))
	title.Font = fontNamed(TITLE_FONT_NAME, Enum.Font.GothamBlack)
	title.RichText = true
	title.TextSize = 58
	title.Text = ('ENTROPY\n<font size="28" color="%s">S T A T I O N</font>'):format(hex)

	-- The menu in front of that panel (Player/FrontMenu) takes these.
	menu:SetAttribute("FrontTitle", "ENTROPY STATION")

	local status = make("TextLabel", {
		Name = "EntropyStatus", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, 86), Size = UDim2.new(1, -6, 0, 18),
		Font = fontNamed("RobotoMono", Enum.Font.Code), TextSize = 14,
		TextColor3 = ACCENT, TextTransparency = 0.25, TextStrokeTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local function crew()
		status.Text = STATUS:format(#Players:GetPlayers())
		menu:SetAttribute("FrontSubtitle", status.Text)
	end
	crew()
	Players.PlayerAdded:Connect(crew)
	Players.PlayerRemoving:Connect(function()
		task.defer(crew)   -- the leaver is still listed while this fires
	end)
end

function Menu.Start()
	local menu = plr:WaitForChild("PlayerGui"):WaitForChild("menu", 60)
	if not (menu and menu:IsA("ScreenGui")) then
		warn("[Entropy Station] no main menu found -- it keeps its own look")
		return
	end
	retitle(menu)
	-- A scene of an older build, left in a running client by a hot reload.
	local old = plr.PlayerGui:FindFirstChild("EntropyMenuScene")
	if old then old:Destroy() end
end

return Menu
