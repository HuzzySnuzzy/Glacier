-- ModuleScript: History
--
-- Every change the plugin makes goes through Record, so each one is a single
-- Ctrl+Z. TryBeginRecording is the current API; SetWaypoint is what older
-- Studios have. A change that errors halfway is cancelled rather than left
-- half-applied in the undo stack.

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local History = {}

function History.Record(name, fn)
	local began, id = pcall(function()
		return ChangeHistoryService:TryBeginRecording(name)
	end)
	if not began then id = nil end

	local ok, err = pcall(fn)

	if id then
		ChangeHistoryService:FinishRecording(id, if ok
			then Enum.FinishRecordingOperation.Commit
			else Enum.FinishRecordingOperation.Cancel)
	elseif ok then
		ChangeHistoryService:SetWaypoint(name)
	end

	if not ok then
		warn(("[Glacier Map Tools] %s failed: %s"):format(name, tostring(err)))
		return false, tostring(err)
	end
	return true
end

return History
