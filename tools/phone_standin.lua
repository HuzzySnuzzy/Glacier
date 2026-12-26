-- tools/phone_standin.lua: a phone's screen, for the tests of what goes by its plan: the
-- real GlacierModules/TouchHud, on a screen of our own.
--
--   local TouchHud, onPhone = assert(loadfile(root .. "/tools/phone_standin.lua"))()(root)
--   onPhone(true)    an iPhone 17 Pro Max, and whatever goes by it laid out again
--   onPhone(false)   none: a mouse and a keyboard
return function(root)
	local TouchHud = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/TouchHud.luau"))()
	local screen, laid = nil, {}
	function TouchHud.On() return screen ~= nil end
	function TouchHud.Using() return screen ~= nil end
	function TouchHud.View() return screen end
	function TouchHud.Connect(fn)
		laid[fn] = true
		return function() laid[fn] = nil end
	end
	return TouchHud, function(on, map)
		screen = on and { w = 832, h = 440, top = 58, bar = 120, cx = 416, cy = 220, size = 1, device = 1, map = map ~= false } or nil
		for fn in pairs(laid) do fn() end
	end
end
