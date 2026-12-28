-- ModuleScript: ReplicatedStorage/GlacierModules/PackMenu
-- WHAT A PACK MAKES OF THE MAIN MENU (Player/FrontMenu) while it runs, on the client:
--
--   Glacier.FrontMenu("MyPack", {
--       title = "ICEWORKS", subtitle = "...",     or functions, asked each time it is drawn
--       hide = { "class", "gunsmith", "store" },  lines of the engine's not to have
--       lines = { {                               lines of your own, over FRIENDS
--           text, desc, icon,                     (icon: a piece of the skin, icon_<name>)
--           value = "" or function() end,
--           press = function(theme) end,          theme: to open a page of the engine's with
--           shown = function() end,               false: not there now
--           last = true,                          under FRIENDS and the other packs' lines
--       } },
--       card = function() end,                    beside them: { title, lines, bar, image }
--       accent = Color3, backdrop = "world",      its colour; and what is behind it
--       skin = { sheet, pieces, slices },         its pictures (GlacierModules/UiSkin)
--       icons = { resume = "play" },              which icon a line of the engine's has
--   })
--   Glacier.FrontMenu("MyPack", nil)              as it was. (Glacier.RefreshMenu(): drawn
--                                                 again, when something on it has changed)
--
-- The engine's lines, by name: class, gunsmith, cards, store, barracks, games (every
-- game on the menu; or one of them by its Hub.Game: mp, zm), party, friends, packs. RESUME, OPTIONS and QUIT are always there: nobody is shut in.
--
-- The skin's pieces: row and row_on (behind a line; behind the one that is chosen), card
-- (behind the card), logo (in place of the title), icon_<name> (before a line).
-- FRIENDS, the shop and what else opens over the menu get the same colour and pictures.

local UiSkin = require(script.Parent:WaitForChild("UiSkin"))

local PackMenu = { Changed = Instance.new("BindableEvent") }

local owner, now = nil, nil

function PackMenu.Set(name, spec)
	if spec == nil then
		if owner ~= name then return end
		owner, now = nil, nil
	else
		local hide = {}
		for _, id in ipairs(spec.hide or {}) do hide[id] = true end
		owner, now = name, { spec = spec, hide = hide, skin = UiSkin.Of(spec.skin), lines = spec.lines or {}, icons = spec.icons or {}, accent = spec.accent }
	end
	PackMenu.Changed:Fire()
end

-- { spec, hide, skin, lines, icons, accent }, or nil: the engine's own.
function PackMenu.Now() return now end

-- A thing of the spec's: itself, or what it says when it is asked.
function PackMenu.Say(value, ...)
	if type(value) ~= "function" then return value end
	local ok, said = pcall(value, ...)
	if ok then return said end
	warn("[PackMenu] " .. tostring(owner) .. ": " .. tostring(said))
	return nil
end

return PackMenu
