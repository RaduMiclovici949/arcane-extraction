--!strict
-- Owns the Practice Yard (UPDATE_0.2 §5): training dummies in the
-- Neighborhood that show the damage per second they take, and a practice
-- loadout: with a Practice Yard you may load any spell you own (a tome in
-- your stash or equipped) and cast it here for free (SpellService asks
-- IsPracticing). The dummies are guards-like NPCs (tag Npc) that never die.
-- Placement: parts tagged "PracticeDummy" (NeighborhoodBuilderService);
-- the dummy itself is Util/TrainingDummy (also used by the Tavern).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Spells = require(Shared.Config.Spells)
local PlayerConfig = require(Shared.Config.Player)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local TrainingDummy = require(Util.TrainingDummy)
local RateLimit = require(Util.RateLimit)

local PracticeService = {}

local BuildingService: any
local InventoryService: any
local PlayerStateService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)
local practicing: { [Player]: boolean } = {}

-- Spell ids of the tomes this player owns (stash + equipped).
local function ownedSpells(player: Player): { [string]: boolean }
	local owned: { [string]: boolean } = {}
	local function add(item: any)
		local template = item and Items[item.id]
		if template and template.kind == "Spell" and template.spellId then
			owned[template.spellId] = true
		end
	end
	for _, item in InventoryService:GetStash(player) do
		add(item)
	end
	local equipped = InventoryService:GetEquipped(player)
	for _, item in (if equipped then equipped.Spells else {}) :: { any } do
		add(item)
	end
	return owned
end

-- Is this player casting with a free practice loadout right now?
function PracticeService:IsPracticing(player: Player): boolean
	return practicing[player] == true
end

-- RequestPracticeLoadout({ spellIds } | nil): load owned spells, or go back to your gear.
local function onRequestPracticeLoadout(player: Player, spellIds: unknown)
	if not canRequest(player) then
		return
	end
	if spellIds == nil then
		practicing[player] = nil
		PlayerStateService:SetLoadoutOverride(player, nil)
		return
	end
	if typeof(spellIds) ~= "table" then
		return
	end
	-- A plain list of at most MaxSpellSlots entries (0.25 WP5: `#` alone let a
	-- dictionary with any number of keys through)
	local entries = 0
	for key in spellIds :: { [any]: any } do
		entries += 1
		if typeof(key) ~= "number" or entries > PlayerConfig.MaxSpellSlots then
			return
		end
	end
	if entries ~= #(spellIds :: { any }) then
		return
	end
	if BuildingService:GetLevel(player, "PracticeYard") <= 0 then
		Notify:FireClient(player, Text.get("Practice.BuildAPracticeYard"), "bad")
		return
	end
	local owned = ownedSpells(player)
	local loadout: { string } = {}
	for _, id in spellIds :: { any } do
		if typeof(id) ~= "string" or not Spells[id] or not owned[id] then
			return
		end
		table.insert(loadout, id)
	end
	practicing[player] = true
	PlayerStateService:SetLoadoutOverride(player, loadout)
	Notify:FireClient(player, Text.get("Practice.PracticeLoadoutReadyCasting"), "good")
end

function PracticeService:Init(registry)
	BuildingService = registry.BuildingService
	InventoryService = registry.InventoryService
	PlayerStateService = registry.PlayerStateService
end

function PracticeService:Start()
	Net.get("RequestPracticeLoadout").OnServerEvent:Connect(onRequestPracticeLoadout)
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if stand:IsA("BasePart") then
			TrainingDummy.spawn(stand)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		practicing[player] = nil
	end)
end

return PracticeService
