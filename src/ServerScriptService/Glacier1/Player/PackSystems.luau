-- ModuleScript: PackSystems
-- Parent: Player
--
-- Starts the CLIENT half of every system a pack brought (PackServer installs
-- them into ReplicatedStorage.GlacierContent.PackSystems; docs/PACKS.md has the format).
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
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))

local PackSystems = {}

local started = {}   -- [ModuleScript] = true

-- A system that arrives mid-game (pack_load) replicates in pieces: the
-- module first, what is under it after. Requiring it the moment it appears
-- found "Client is not a valid member" and the whole client half never ran
-- -- no needs bars, no backpack, no keys. So wait for it to stop growing:
-- nothing added under it for a moment, or a few seconds at most.
local SETTLE, SETTLE_MAX = 0.5, 8

local function settled(module)
	local last = os.clock()
	local conn = module.DescendantAdded:Connect(function() last = os.clock() end)
	local deadline = os.clock() + SETTLE_MAX
	while os.clock() - last < SETTLE and os.clock() < deadline do task.wait(0.1) end
	conn:Disconnect()
end

local function start(module)
	if started[module] or not module:IsA("ModuleScript") then return end
	started[module] = true

	settled(module)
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
		local folder = Content.WaitFolder("PackSystems", 30)
		if not folder then return end
		-- Each in its own thread: start() waits for its module to settle.
		folder.ChildAdded:Connect(function(module) task.spawn(start, module) end)
		for _, module in ipairs(folder:GetChildren()) do task.spawn(start, module) end
	end)
end

return PackSystems
