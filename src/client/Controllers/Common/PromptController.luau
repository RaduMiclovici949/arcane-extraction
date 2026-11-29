--!strict
-- Shows each player their own hold time on break-in and search prompts.
-- The server marks those prompts with "HoldKind" ("BreakIn" / "Search") and
-- "BaseHold"; your gear sets the "BreakInTime" / "SearchTime" multipliers on
-- your Player (GearService). Changing HoldDuration here only affects this
-- client's prompt; the server checks the same scaled time (Util/Prompts).

local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer

local PromptController = {}

local ATTRIBUTE_FOR: { [string]: string } = { BreakIn = "BreakInTime", Search = "SearchTime" }

local function apply(prompt: ProximityPrompt)
	local kind = prompt:GetAttribute("HoldKind")
	local base = prompt:GetAttribute("BaseHold")
	local attribute = if typeof(kind) == "string" then ATTRIBUTE_FOR[kind] else nil
	if attribute and typeof(base) == "number" then
		local multiplier = LocalPlayer:GetAttribute(attribute)
		prompt.HoldDuration = base * (if typeof(multiplier) == "number" then multiplier else 1)
	end
end

local function applyAll()
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			apply(descendant)
		end
	end
end

function PromptController:Start()
	workspace.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ProximityPrompt") then
			task.defer(apply, descendant) -- attributes are set right after creation
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("BreakInTime"):Connect(applyAll)
	LocalPlayer:GetAttributeChangedSignal("SearchTime"):Connect(applyAll)
	applyAll()
end

return PromptController
