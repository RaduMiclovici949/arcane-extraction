--!strict
-- Shows each player their own hold time on break-in and search prompts.
-- The server marks those prompts with "HoldKind" ("BreakIn" / "Search") and
-- "BaseHold"; your gear sets the "BreakInTime" / "SearchTime" multipliers on
-- your Player (GearService). Changing HoldDuration here only affects this
-- client's prompt; the server checks the same scaled time (Util/Prompts).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer

local PromptController = {}

-- 0.47 F professions: gather nodes ("Gather", gear stat gatherTime, OB-F-23)
local ATTRIBUTE_FOR: { [string]: string } = { BreakIn = "BreakInTime", Search = "SearchTime", Gather = "GatherTime" }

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
	local function updatePuzzle(instance: Instance)
		if not instance:IsA("ProximityPrompt") then
			return
		end
		local key, stage = instance:GetAttribute("PuzzleKey"), instance:GetAttribute("PuzzleStage")
		if typeof(key) ~= "string" then
			return
		end
		local current = LocalPlayer:GetAttribute(key) or 1
		instance.Enabled = current == stage or current == 4 and stage == 1
	end
	CollectionService:GetInstanceAddedSignal("SecretPuzzleControl"):Connect(updatePuzzle)
	LocalPlayer.AttributeChanged:Connect(function(key)
		if string.sub(key, 1, 7) == "Puzzle_" then
			for _, instance in CollectionService:GetTagged("SecretPuzzleControl") do
				if instance:GetAttribute("PuzzleKey") == key then
					updatePuzzle(instance)
				end
			end
		end
	end)
	for _, instance in CollectionService:GetTagged("SecretPuzzleControl") do
		updatePuzzle(instance)
	end
	workspace.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ProximityPrompt") then
			task.defer(apply, descendant) -- attributes are set right after creation
		end
	end)
	LocalPlayer:GetAttributeChangedSignal("BreakInTime"):Connect(applyAll)
	LocalPlayer:GetAttributeChangedSignal("SearchTime"):Connect(applyAll)
	LocalPlayer:GetAttributeChangedSignal("GatherTime"):Connect(applyAll)
	applyAll()
end

return PromptController
