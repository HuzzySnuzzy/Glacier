-- ModuleScript: Behaviors
--
-- A prop's own code: the ModuleScript named Behavior inside a thing tagged
-- Destructible or GlacierUse, which the engine runs (ReplicatedStorage.
-- PropBehavior). Adding one puts it there from a template with the hooks
-- that fit what the thing is tagged, and opens it.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)
local Templates = require(script.Parent.Templates)

local Behaviors = {}

Behaviors.NAME = "Behavior"
Behaviors.USE_TAG = "GlacierUse"
Behaviors.BREAK_TAG = "Destructible"
Behaviors.TRIGGER_TAG = "Trigger"

local plugin

function Behaviors.Init(p)
	plugin = p
end

function Behaviors.Of(inst)
	local module = inst:FindFirstChild(Behaviors.NAME)
	if module and module:IsA("ModuleScript") then return module end
	return nil
end

local function open(module)
	if plugin then pcall(function() plugin:OpenScript(module) end) end
end

-- Opens the first one that has a module; adds one to every one that does
-- not. Returns ok, err, and what it did.
function Behaviors.AddOrOpen(insts)
	if #insts == 0 then return false, "select something first" end
	local missing, first = {}, nil
	for _, inst in ipairs(insts) do
		local module = Behaviors.Of(inst)
		if module then
			first = first or module
		else
			table.insert(missing, inst)
		end
	end
	if #missing == 0 then
		open(first)
		return true, nil, "Opened " .. first:GetFullName()
	end
	local made = {}
	local ok, err = History.Record("Add Behavior", function()
		for _, inst in ipairs(missing) do
			local module = Instance.new("ModuleScript")
			module.Name = Behaviors.NAME
			module.Source = Templates.Behavior(inst.Name,
				CollectionService:HasTag(inst, Behaviors.USE_TAG),
				CollectionService:HasTag(inst, Behaviors.BREAK_TAG),
				CollectionService:HasTag(inst, Behaviors.TRIGGER_TAG))
			module.Parent = inst
			table.insert(made, module)
		end
	end)
	if not ok then return false, err end
	open(made[1])
	if #made == 1 then Selection:Set({ made[1] }) end
	return true, nil, ("Added a Behavior to %d thing(s) -- it is open"):format(#made)
end

return Behaviors
