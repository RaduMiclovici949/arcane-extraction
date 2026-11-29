--!strict
-- Owns containers and loot rolls (DESIGN §4, Config/LootTables).
--
-- A container holds a list of template ids, rolled on spawn and again when
-- its building resets. Item INSTANCES are created only at pickup, straight
-- into the bag (InventoryService:CreateIntoBag), so nothing here can be duped.
--
-- Searching: Red only, building must be broken open, bag must have space.
-- Whatever doesn't fit stays in the container.
-- Replicates the container attribute "Remaining" (number of items left).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local LootTables = require(Shared.Config.LootTables)
local Items = require(Shared.Config.Items)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type ContainerState = {
	part: BasePart,
	tableId: string,
	contents: { string }, -- template ids still inside
	prompt: ProximityPrompt,
}

local LootService = {}

local StateService
local StatusService
local BreakInService
local InventoryService
local containers: { [BasePart]: ContainerState } = {}
local rng = Random.new()

local Notify = Net.get("Notify")

local function roll(tableId: string): { string }
	local lootTable = LootTables[tableId]
	local result: { string } = {}
	if not lootTable then
		return result
	end
	local total = 0
	for _, entry in lootTable.entries do
		total += entry.weight
	end
	for _ = 1, lootTable.rolls do
		local pick = rng:NextNumber() * total
		for _, entry in lootTable.entries do
			pick -= entry.weight
			if pick <= 0 then
				if entry.templateId then
					table.insert(result, entry.templateId)
				end
				break
			end
		end
	end
	return result
end

local function updateDisplay(state: ContainerState)
	local count = #state.contents
	state.part:SetAttribute("Remaining", count)
	local name = LootTables[state.tableId].displayName
	state.prompt.ObjectText = if count > 0 then `{name} · {count} item(s)` else `{name} · empty`
end

local function refill(state: ContainerState)
	state.contents = roll(state.tableId)
	updateDisplay(state)
end

local function onSearch(state: ContainerState, player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and not StatusService:CanLoot(humanoid) then
		Notify:FireClient(player, "You can't loot in this form.", "bad")
		return
	end
	if not StateService:CanLoot(player) then
		Notify:FireClient(
			player,
			if StateService:IsPolice(player)
				then "Police don't loot."
				else "Ghosts can't loot. Break into the building first.",
			"bad"
		)
		return
	end
	local building = BreakInService:GetBuildingOf(state.part)
	if building and not BreakInService:IsOpen(building) then
		return -- door is closed; you can't reach it legitimately
	end
	if #state.contents == 0 then
		Notify:FireClient(player, "Empty.", "info")
		return
	end

	-- Take everything that fits. A 2-slot item that doesn't fit stays, but
	-- smaller items after it can still be taken.
	local picked: { string } = {}
	local leftover: { string } = {}
	for _, templateId in state.contents do
		if InventoryService:CreateIntoBag(player, templateId) then
			local template = Items[templateId]
			table.insert(picked, if template then template.displayName else templateId)
		else
			table.insert(leftover, templateId)
		end
	end
	state.contents = leftover
	updateDisplay(state)

	if #picked > 0 then
		Notify:FireClient(player, `Looted: {table.concat(picked, ", ")}`, "good")
	end
	if #state.contents > 0 then
		Notify:FireClient(player, "Your bag is full.", "bad")
	end
end

local function register(instance: Instance)
	if not instance:IsA("BasePart") or containers[instance] then
		return
	end
	local tableId = instance:GetAttribute("ContainerType")
	if typeof(tableId) ~= "string" or not LootTables[tableId] then
		warn(`[LootService] {instance:GetFullName()} needs a ContainerType attribute from Config/LootTables`)
		return
	end
	local lootTable = LootTables[tableId]
	local prompt = Prompts.create(instance, {
		actionText = "Search",
		objectText = lootTable.displayName,
		holdDuration = lootTable.searchSeconds,
		maxDistance = Maps.InteractRange,
	})
	local state: ContainerState = { part = instance, tableId = tableId, contents = {}, prompt = prompt }
	containers[instance] = state
	refill(state)
	Prompts.onTriggered(prompt, function(player)
		onSearch(state, player)
	end)
end

-- Searches a container from a distance (Telekinesis). The caller checked
-- the range; every other rule (Red, door open, bag space) still applies.
-- Returns false if `part` isn't a container.
function LootService:SearchFrom(player: Player, part: BasePart): boolean
	local state = containers[part]
	if not state then
		return false
	end
	onSearch(state, player)
	return true
end

function LootService:Init(registry)
	StatusService = registry.StatusService
	StateService = registry.StateService
	BreakInService = registry.BreakInService
	InventoryService = registry.InventoryService

	-- Catch typos in the loot config early
	for tableId, lootTable in LootTables do
		for _, entry in lootTable.entries do
			if entry.templateId and not Items[entry.templateId] then
				warn(`[LootService] LootTables.{tableId} references unknown item {entry.templateId}`)
			end
		end
	end
end

function LootService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Container):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Container) do
		register(instance)
	end

	BreakInService:OnReset(function(building)
		for part, state in containers do
			if part:IsDescendantOf(building) then
				refill(state)
			end
		end
	end)
end

return LootService
