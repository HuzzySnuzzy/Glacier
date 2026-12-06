-- ModuleScript: History
--
-- Every change the plugin makes is one Ctrl+Z. Record wraps a change made in
-- one go; Begin/Finish bracket one spread over a drag. TryBeginRecording is
-- the current API, SetWaypoint what older Studios have. A change that errors
-- halfway is cancelled rather than left half-applied in the undo stack.

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local History = {}

function History.Begin(name)
	local began, id = pcall(function()
		return ChangeHistoryService:TryBeginRecording(name)
	end)
	if not began then id = nil end
	return { id = id, name = name }
end

function History.Finish(token, commit)
	if not token then return end
	if token.id then
		local operation = Enum.FinishRecordingOperation.Commit
		if commit == false then operation = Enum.FinishRecordingOperation.Cancel end
		ChangeHistoryService:FinishRecording(token.id, operation)
	elseif commit ~= false then
		ChangeHistoryService:SetWaypoint(token.name)
	end
end

function History.Record(name, fn)
	local token = History.Begin(name)
	local ok, err = pcall(fn)
	History.Finish(token, ok)
	if not ok then
		warn(("[Glacier Dev Tools] %s failed: %s"):format(name, tostring(err)))
		return false, tostring(err)
	end
	return true
end

return History
