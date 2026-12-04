--!strict
-- 0.47 G commissions (OB-F-50; docs/audits/0.47/G/COMMISSIONS.md): grants the
-- item of every BOUND Commission-family acquisition source (Config/
-- AcquisitionSources, pure rules in Util/CommissionSources) when its trigger
-- quest is really completed. Flag Quests047 (the authored quests it follows).
--
-- The fact is the quest's own committed turn-in: QuestService moves the quest
-- to Quests.Done inside its receipt claim (quest047:<id>, Kind AuthoredQuest).
-- After that receipt commits (LedgerEvents ReceiptCommitted), and again when a
-- profile loads (a crash between the two claims can't lose the item), each
-- owed source is granted in ONE ReceiptService:Claim acq:<sourceId> (Kind
-- Acquisition): InventoryService:Deliver puts the item in the stash (or the
-- recovery inbox). The receipt makes it once per character; nothing else is
-- saved here and no remote exists (the server decides, the client is told).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Quests047 = require(Shared.Config.Quests047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local LedgerEvents = require(Util.LedgerEvents)
local CommissionSources = require(Util.CommissionSources)

local CommissionSourceService = {}

CommissionSourceService.Flag = "Quests047"
CommissionSourceService.QuestReceiptKind = "AuthoredQuest"

local DataService: any
local InventoryService: any
local ReceiptService: any

local Notify = Net.get("Notify")

local function enabled(): boolean
	return FeatureFlags.isEnabled(CommissionSourceService.Flag)
end

-- Grants every source `player` is owed now. Returns the source ids granted.
function CommissionSourceService:Settle(player: Player): { string }
	local granted: { string } = {}
	local data = DataService:GetData(player)
	if not data or not enabled() then
		return granted
	end
	for _, grant in CommissionSources.due(data) do
		local where = "Failed"
		local outcome = ReceiptService:Claim(player, grant.key, grant.kind, function()
			local item = InventoryService:CreateItem(grant.item, false)
			assert(item, `commission item {grant.item} has no template`)
			where = InventoryService:Deliver(player, item, grant.source)
			assert(where ~= "Failed", "commission item not delivered")
		end)
		if outcome == "committed" then
			table.insert(granted, grant.source)
			local template = (Items :: any)[grant.item]
			local quest = Quests047.ById[grant.quest]
			Notify:FireClient(
				player,
				Text.format(
					if where == "Recovery" then "CommissionSource.GrantedInbox" else "CommissionSource.Granted",
					{
						item = if template then template.displayName else grant.item,
						quest = if quest then quest.title else grant.quest,
					}
				),
				"good"
			)
		end
	end
	return granted
end

local function onReceipt(player: Player?, event: any)
	if
		player
		and event.kind == "ReceiptCommitted"
		and event.receiptKind == CommissionSourceService.QuestReceiptKind
	then
		CommissionSourceService:Settle(player)
	end
end
CommissionSourceService._onReceipt = onReceipt -- tests

function CommissionSourceService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	ReceiptService = registry.ReceiptService
end

function CommissionSourceService:Start()
	if not enabled() then
		return
	end
	LedgerEvents.subscribe(onReceipt)
	DataService:OnLoaded(function(player: Player)
		CommissionSourceService:Settle(player)
	end)
end

return CommissionSourceService
