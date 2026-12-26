-- ModuleScript: FriendMark (client)
-- WHO HERE IS ON YOUR ROBLOX FRIENDS LIST, and how that is shown wherever
-- players are named: their name in its own green, and FRIEND beside it. Over
-- heads (Player/NameTags, Zombies' own), on the scoreboard and in the lobby;
-- cl_names_friends 0: none of it.
--
--   FriendMark.Is(player)          true once Roblox has said so (asked for in the
--                                  background, the first time)
--   FriendMark.COLOUR
--   FriendMark.Make(parent, props) the word itself, hidden until it is wanted
--
-- AN ENEMY WHO IS A FRIEND keeps an enemy's colour, with the word beside it:
-- green over a head is somebody not to shoot.

local Players = game:GetService("Players")

local Config = require(script.Parent:WaitForChild("Config"))

local FriendMark = {}

FriendMark.COLOUR = Color3.fromRGB(122, 236, 150)
FriendMark.WORD = "FRIEND"

local AGAIN = 120        -- seconds until one who was not is asked about again: they
                         -- may have become one
local FAILED = 15        -- and until a question nobody answered is asked again

local plr = Players.LocalPlayer
local known = {}         -- [UserId] = { yes, due, asking }

function FriendMark.Is(p)
	if Config.Values.cl_names_friends == false or not plr or p == plr then return false end
	if typeof(p) ~= "Instance" or not p:IsA("Player") or p.UserId <= 0 or plr.UserId <= 0 then return false end
	local id = p.UserId
	local k = known[id]
	if not k then
		k = { yes = false, due = 0 }
		known[id] = k
	end
	if not k.yes and not k.asking and os.clock() >= k.due then
		k.asking = true
		task.spawn(function()
			local ok, yes = pcall(function() return plr:IsFriendsWithAsync(id) end)
			k.yes, k.due, k.asking = ok and yes == true, os.clock() + (ok and AGAIN or FAILED), nil
		end)
	end
	return k.yes
end

function FriendMark.Make(parent, props)
	local label = Instance.new("TextLabel")
	label.Name, label.BackgroundTransparency, label.Visible = "Friend", 1, false
	label.Size, label.AutomaticSize = UDim2.fromScale(0, 1), Enum.AutomaticSize.X
	label.Font, label.TextSize = Enum.Font.GothamBold, 10
	label.TextColor3, label.TextStrokeTransparency = FriendMark.COLOUR, 0.4
	label.Text = FriendMark.WORD
	for key, value in pairs(props or {}) do label[key] = value end
	label.Parent = parent
	return label
end

return FriendMark
