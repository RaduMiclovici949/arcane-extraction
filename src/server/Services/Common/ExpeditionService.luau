--!strict
-- Owner of the save's `Expedition` record (Update 0.3 WP3):
--   { Completed = meaningful runs (A13), LastMapId, LastSettledAt (A14) }
-- Updated by a required settlement step ("Expedition"), so it happens
-- exactly once per run with the rest of the settlement (0.25 H01).
-- QueueService asks :AdmissionMember for Util/Admission.
-- 0.47 G-dual (OB-G-65): the member's power is the EffectivePower snapshot
-- (gear score x identity, both lineages; IdentityService:GetPowerIdentity).
-- With identities off it is exactly the gear score, as before.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local EffectivePower = require(Shared.Util.EffectivePower)
local Admission = require(script.Parent.Parent.Parent.Util.Admission)

local ExpeditionService = {}

local DataService: any
local RaidService: any
local InventoryService: any
local IdentityService: any

-- Admission facts for one player (nil if not loaded).
function ExpeditionService:AdmissionMember(player: Player): Admission.Member?
	local data = DataService:GetData(player)
	if not data then
		return nil
	end
	local tiers: { number } = {}
	local equipped = data.Equipped
	for _, slot in { "Armor", "Bag", "Wand", "Trinket" } do
		local item = equipped[slot]
		if item then
			table.insert(tiers, item.tier or (Items[item.id] and Items[item.id].tier) or 1)
		end
	end
	for _, item in equipped.Spells do
		if item then
			table.insert(tiers, item.tier or (Items[item.id] and Items[item.id].tier) or 1)
		end
	end
	local record = data.Expedition or {}
	return {
		name = player.DisplayName,
		level = data.Level or 1,
		equippedTiers = tiers,
		lastMapId = if record.LastMapId ~= "" then record.LastMapId else nil,
		lastSettledAt = if (record.LastSettledAt or 0) > 0 then record.LastSettledAt else nil,
		power = EffectivePower.power(
			InventoryService:GetGearScore(player),
			IdentityService and IdentityService:GetPowerIdentity(player)
		),
	}
end

function ExpeditionService:IsBeginner(player: Player): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.Expedition ~= nil and Admission.isBeginner(data.Expedition.Completed)
end

function ExpeditionService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	InventoryService = registry.InventoryService
	IdentityService = registry.IdentityService
end

function ExpeditionService:Start()
	RaidService:OnSettle("Expedition", function(player: Player, data: any, summary: any)
		local record = data.Expedition
		if not record or summary.role == "Police" then
			return
		end
		local now = os.time() -- same clock as Run.StartedAt
		local duration = if summary.startedAt then now - summary.startedAt else 0
		if Admission.isMeaningful(summary.outcome, duration, #(summary.items or {})) then
			record.Completed += 1
		end
		record.LastMapId = summary.mapId
		record.LastSettledAt = now
		player:SetAttribute("Beginner", Admission.isBeginner(record.Completed))
		player:SetAttribute("LastMapId", summary.mapId) -- 0.46 QOL.22: the board preselects it
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if data.Expedition then
			player:SetAttribute("Beginner", Admission.isBeginner(data.Expedition.Completed))
			if data.Expedition.LastMapId ~= "" then
				player:SetAttribute("LastMapId", data.Expedition.LastMapId)
			end
		end
	end)
end

return ExpeditionService
