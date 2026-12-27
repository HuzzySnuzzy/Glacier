-- ModuleScript: ReplicatedStorage/GlacierModules/Press
-- ONE PRESS DOES ONE THING.
--
-- Every menu listens for buttons by itself, and so does the game (Player/Input). They
-- all hear the same press, one after the other -- and what the first of them does with
-- it changes what the next one thinks is up. B closed the settings: the menu under them
-- was on top now, heard the same B, and went back as well; and the game, with no menu
-- left, crouched. So whoever acts on a press takes it, and nobody after gets it:
--
--   if not Press.Take(input) then return end    -- in InputBegan, right before acting on it
--   if Press.Used(input) then return end        -- only looking: leave it to the others
--
-- TakeKey / UsedKey: the same by key code, where there is no input to ask about (an
-- InputAction's Pressed). A press is over when its button comes up (InputEnded).
--
-- A ON ITS WAY UP. Roblox presses the selected button (GuiService.SelectedObject) as A is
-- let go. A menu that A opened on its way down must not select anything before then, or
-- its first line is pressed by the same A: WhenUp(fn) runs fn at once, or once A is up.
--
-- MENUS WITH THEIR OWN CURSOR (MenuScreen, the Zombies lobby) say so every frame they are
-- on top (Own): nothing of Roblox's is selected meanwhile (Player/Gamepad), or A would
-- press that as well as the line the cursor is on.
--
-- Client. Plain Lua: tools/test_press.lua runs it outside Roblox.

local UserInputService = game:GetService("UserInputService")

local Press = {}

-- An InputEnded that never came (the window lost the keyboard, a pad unplugged): after
-- this long a taken press is taken no more.
Press.STALE = 1
-- Let go this lately, a press still counts as the one that was taken (UsedKey): an
-- InputAction may fire after the button is up again, on a slow frame.
Press.GRACE = 0.05

local taken = {}   -- [key code, or input type] = { at, up }

local function keyOf(input)
	local code = input.KeyCode
	if code == nil or code == Enum.KeyCode.Unknown then return input.UserInputType end
	return code
end

-- The press of this key that was taken and is not over, or nil.
local function going(key)
	local t = taken[key]
	if not t then return nil end
	if t.up or os.clock() - t.at > Press.STALE then return nil end
	return t
end

function Press.TakeKey(key)
	if key == nil then return true end
	if going(key) then return false end
	taken[key] = { at = os.clock() }
	return true
end

-- Yours (true), or somebody has had it already (false).
function Press.Take(input) return Press.TakeKey(keyOf(input)) end

-- Has somebody had it?
function Press.Used(input) return going(keyOf(input)) ~= nil end

function Press.UsedKey(key)
	local t = taken[key]
	if not t then return false end
	if t.up then return os.clock() - t.up < Press.GRACE end
	return going(key) ~= nil
end

--=====================================================================
-- A, ON ITS WAY UP
--=====================================================================

function Press.PickHeld()
	local ok, down = pcall(function()
		return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
	end)
	return ok and down == true
end

function Press.WhenUp(fn)
	if not Press.PickHeld() then return fn() end
	task.spawn(function()
		local from = os.clock()
		while Press.PickHeld() and os.clock() - from < 3 do task.wait() end
		-- (Its press on what was selected comes with it.)
		task.wait()
		fn()
	end)
end

--=====================================================================
-- A MENU'S OWN CURSOR
--=====================================================================

local ownedAt = -math.huge

function Press.Own() ownedAt = os.clock() end
function Press.Owned() return os.clock() - ownedAt < 0.1 end

-- THE LEFT STICK as a d-pad: one step each time it is pushed past `EDGE`. One stick for
-- every menu: pushed left to leave a page, it is not a push left in the one under it.
-- `live`: whether the one asking would act on it. Gives "up"/"down" or nil, "left"/"right" or nil.
Press.EDGE = 0.6
local stick = { x = 0, y = 0 }

function Press.Stick(input, live)
	-- (Another menu is on top: the push is that one's to notice.)
	if not live and Press.Owned() then return nil, nil end
	local function edge(axis, value, low, high)
		local now = value > Press.EDGE and 1 or (value < -Press.EDGE and -1 or 0)
		local was = stick[axis]
		stick[axis] = now
		if not live or now == 0 or now == was then return nil end
		return now < 0 and low or high
	end
	return edge("y", input.Position.Y, "down", "up"), edge("x", input.Position.X, "left", "right")
end

UserInputService.InputEnded:Connect(function(input)
	local t = taken[keyOf(input)]
	if t and not t.up then t.up = os.clock() end
end)

return Press
