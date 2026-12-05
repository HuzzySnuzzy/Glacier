-- ModuleScript: PackSystems
-- Parent: Player
--
-- Starts the CLIENT half of every system a pack brought (PackServer installs
-- them into ReplicatedStorage.PackSystems; docs/PACKS.md has the format).
-- Each module returns a table; if it has a Client function, that is called
-- once, in its own thread, with
--
--   { Glacier = <the facade>, module = <the ModuleScript> }
--
-- Systems that arrive later -- a pack on Roblox still loading when you
-- joined, a pack_load mid-session -- are started as they land. A system's
-- client half can run before its server half has: it should reach the server
-- through remotes it waits for (Glacier.Remote), never assume them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))

local PackSystems = {}

local started = {}   -- [ModuleScript] = true

local function start(module)
	if started[module] or not module:IsA("ModuleScript") then return end
	started[module] = true

	local ok, def = pcall(require, module)
	if not ok or type(def) ~= "table" then
		warn(("[PackSystems] %s failed to load: %s"):format(module.Name, tostring(def)))
		return
	end
	if type(def.Client) ~= "function" then return end

	task.spawn(function()
		local ran, err = pcall(def.Client, { Glacier = Glacier, module = module })
		if not ran then
			warn(("[PackSystems] %s errored starting: %s"):format(module.Name, tostring(err)))
		end
	end)
end

function PackSystems.Init()
	task.spawn(function()
		-- PackServer makes this at boot, so it is there by the time anyone
		-- can join; the wait is only for it to replicate.
		local folder = ReplicatedStorage:WaitForChild("PackSystems", 30)
		if not folder then return end
		folder.ChildAdded:Connect(start)
		for _, module in ipairs(folder:GetChildren()) do start(module) end
	end)
end

return PackSystems
