-- ModuleScript: Player/SpawnGuard -- what a Roblox character coming in would take from the
-- engine, kept. There is never one here but for a moment, to play a player's own spawn effect
-- (Glacier1/SpawnEffects, roblox_spawneffects), and Roblox's own scripts wake up for it:
--
--   the camera      goes to Roblox's, following the character: put back at once, each time
--   the controls    its keys and its thumbstick come on: off again
--   the footsteps   it is given Roblox's sounds: silent (the effect's own is left alone)
--
-- Plain Lua 5.1, for tools/test_spawneffects.lua.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

local plr = Players.LocalPlayer

local SpawnGuard = {}

-- What Roblox's RbxCharacterSounds puts on a character's root.
local STEPS = {
	Climbing = true, Died = true, FreeFalling = true, GettingUp = true, Jumping = true,
	Landing = true, Running = true, Splash = true, Swimming = true,
}
local AFTER = 1          -- seconds it is still watched once the character has gone

local on = 0
local conns = {}

local function drop()
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
end

local function camera()
	local cam = workspace.CurrentCamera
	if cam and cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
end

local function controls()
	pcall(function() GuiService.TouchControlsEnabled = false end)
	local scripts = plr:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module then pcall(function() require(module):GetControls():Disable() end) end
end

local function quiet(d)
	if d:IsA("Sound") and STEPS[d.Name] and d.Parent and d.Parent.Name == "HumanoidRootPart" then
		d.Volume = 0
	end
end

function SpawnGuard.Start()
	plr.CharacterAdded:Connect(function(model)
		on = on + 1
		drop()
		local cam = workspace.CurrentCamera
		-- (Its type is put back only if it was the engine's: something else may have it.)
		if cam and cam.CameraType == Enum.CameraType.Scriptable then
			table.insert(conns, cam:GetPropertyChangedSignal("CameraType"):Connect(camera))
		end
		for _, d in ipairs(model:GetDescendants()) do quiet(d) end
		table.insert(conns, model.DescendantAdded:Connect(quiet))
		controls()
		task.defer(controls)     -- (Roblox's own answer to the same event may come after ours)
	end)
	plr.CharacterRemoving:Connect(function()
		local mine = on
		task.delay(AFTER, function()
			if on == mine then drop() end
		end)
	end)
end

return SpawnGuard
