-- ModuleScript: AssetKind
-- WHAT AN ASSET ID REALLY IS, asked of Roblox, so that an animation pasted
-- among a weapon's sounds (or a sound among its animations) is caught there
-- and not by an error in play ("Asset type does not match requested type").
--
--   local kind, name = AssetKind.Of("rbxassetid://123")   yields; nil when
--                                                         Roblox will not say
--   AssetKind.Wrong(kind, "sound")    what it is instead ("an animation"), or
--                                     nil when it is one, or there is no telling
--   AssetKind.Refuse(kind, name, field, slot, slots)
--       nil when it may go in a weapon's `field` ("sounds", "viewmodelAnims");
--       else why not, in words, and the field and slot it belongs in, if any
--
-- Plain Lua 5.1 (tools/test_plugin_code.lua runs it outside Studio).

local AssetKind = {}

-- By AssetTypeId. Only what is certainly not the other: anything else is let by.
local WANTED = { sound = 3, animation = 24 }
local EMOTE = 61
local NAMES = {
	[1] = "an image", [3] = "a sound", [4] = "a mesh", [10] = "a model", [13] = "a decal", [24] = "an animation",
	[40] = "a mesh part", [EMOTE] = "an emote", [62] = "a video",
}

local known = {}      -- [number] = { kind, name }

function AssetKind.Of(id)
	local n = type(id) == "number" and id or tonumber(string.match(tostring(id or ""), "(%d%d%d%d+)"))
	if not n then return nil end
	if known[n] then return known[n][1], known[n][2] end
	local ok, info = pcall(function()
		return game:GetService("MarketplaceService"):GetProductInfo(n, Enum.InfoType.Asset)
	end)
	if not ok or type(info) ~= "table" or not tonumber(info.AssetTypeId) then return nil end
	known[n] = { tonumber(info.AssetTypeId), type(info.Name) == "string" and info.Name or nil }
	return known[n][1], known[n][2]
end

function AssetKind.Wrong(kind, want)
	if kind == nil or kind == WANTED[want] then return nil end
	return NAMES[kind]
end

-- Where one in the wrong half goes, when that is not the slot of the same name.
local FOR = {
	viewmodelAnims = { AimIn = "Aim", AimOut = "Aim", DryFire = "Fire", FireDistant = "Fire", FireUpgraded = "Fire",
		ChargeStart = "Charge", ChargeReady = "Charge", ChargeCancel = "Charge" },
	sounds = { Aim = "AimIn", Charge = "ChargeStart", FireAim = "Fire", ScopeFire = "Fire" },
}
local WANTS = { sounds = "sound", viewmodelAnims = "animation" }
local TITLE = { sounds = "Sounds", viewmodelAnims = "Animations" }

-- `slots`: { [field] = the slots it has }.
function AssetKind.Refuse(kind, name, field, slot, slots)
	local wrong = AssetKind.Wrong(kind, WANTS[field])
	if not wrong then return nil end
	local said = ("That id is %s%s, not %s."):format(wrong, name and (' ("' .. name .. '")') or "", field == "sounds" and "a sound" or "an animation")
	local other = field == "sounds" and "viewmodelAnims" or "sounds"
	if kind == EMOTE and field ~= "sounds" then said = said .. " It is made for R15: the Anims tab makes an R6 animation from it." end
	if kind ~= WANTED[WANTS[other]] then return said end
	local to = FOR[other][slot]
	if not to then
		for _, s in ipairs(slots[other]) do if s == slot then to = s end end
	end
	return said .. " It goes under " .. TITLE[other] .. (to and (", as " .. to) or "") .. ".", other, to
end

return AssetKind
