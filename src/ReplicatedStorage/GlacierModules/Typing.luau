-- ModuleScript: ReplicatedStorage/GlacierModules/Typing
-- IS SOMEBODY TYPING? Then a key is a letter, not a command. In a text box of the game's
-- (GetFocusedTextBox), or in Roblox's own chat, whose box a game is not shown
-- (roblox_chat 1: only that it has the keyboard, ChatInputBarConfiguration.IsFocused).
-- Client. Typing.Now(): true or false.

local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Typing = {}

local bar = nil

function Typing.InRobloxChat()
	if not (bar and bar.Parent) then
		bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if not bar then return false end
	end
	local ok, on = pcall(function() return bar.Enabled and bar.IsFocused end)
	return ok and on == true
end

function Typing.Now()
	return UserInputService:GetFocusedTextBox() ~= nil or Typing.InRobloxChat()
end

return Typing
