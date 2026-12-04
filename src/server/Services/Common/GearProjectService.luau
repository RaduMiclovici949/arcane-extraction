--!strict
-- 0.47 C02: masterwork projects (Config/GearProjects, rules in
-- Shared/Util/GearProjectRules). GearProgression flag; Tavern or
-- Neighborhood, never during a run. Progress is read from facts the game
-- already saves (finished quests, stash, materials, gold, Workshop level),
-- so this service stores nothing.
--   RequestGearProject("Status")                      -> GearProjectSnapshot
--   RequestGearProject("Craft", projectId, baseUid?)  -> the final step: one
--     InventoryService transaction takes the trophies, materials and gold and
--     upgrades the base item IN PLACE (same UID, new tier-4 template), then
--     a fresh snapshot. The craft needs a home Wand Workshop of the
--     project's level (a Workshop recipe, like the other tier-3 gear).
--   RequestGearProject("Attune", pieceUid)            -> 0.47 E closure
--     (FA-0.47-06, OB-E-17; Bosses047 flag): Witness attunement. One
--     Witness Seal of the piece's boss (a boss challenge reward) + gold turn
--     a boss Focus / Wardcoat in the stash into its Witnessed variant (same
--     UID, `trait` = the Witnessed trait; once per piece). Tavern or home,
--     never during a run. Rules: Shared/Util/BossGearRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Crafting = require(Shared.Config.Crafting)
local GearProjects = require(Shared.Config.GearProjects)
local GearProjectRules = require(Shared.Util.GearProjectRules)
local BossGearRules = require(Shared.Util.BossGearRules)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local GearProjectService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
GearProjectService.OptionalDependencies = { "BuildingService" }

local DataService: any
local InventoryService: any
local BuildingService: any -- Neighborhood only
local Notify = Net.get("Notify")
local Snapshot = Net.get("GearProjectSnapshot")
local canRequest = RateLimit.new(0.5)

local function factsOf(player: Player, data: any): GearProjectRules.Facts
	local workshop = 0
	if PlaceInfo.kind() == "Neighborhood" and BuildingService then
		workshop = BuildingService:GetLevel(player, Crafting.Stations.Workshop)
	end
	return {
		questsDone = (data.Quests and data.Quests.Done) or {},
		stash = InventoryService:GetStash(player),
		materials = InventoryService:GetMaterials(player),
		gold = DataService:GetGold(player),
		workshopLevel = workshop,
	}
end

-- Every project's status for this player (nil if not available here).
function GearProjectService:Statuses(player: Player): { GearProjectRules.Status }?
	local data = DataService:GetData(player)
	if not FeatureFlags.isEnabled("GearProgression") or not data or data.Run then
		return nil
	end
	local facts = factsOf(player, data)
	local list = {}
	for _, project in GearProjects.List do
		table.insert(list, GearProjectRules.status(project, facts))
	end
	return list
end

-- The craft step. nil on success, else a Config/Strings key.
function GearProjectService:Craft(player: Player, projectId: string, baseUid: string?): string?
	local project = GearProjects.ById[projectId]
	if not project then
		return "GearProject.Unknown"
	end
	local data = DataService:GetData(player)
	if not FeatureFlags.isEnabled("GearProgression") or not data then
		return "GearProject.NotAvailable"
	end
	if data.Run then
		return "GearProject.NotDuringRun"
	end
	local kind = PlaceInfo.kind()
	if kind ~= "Tavern" and kind ~= "Neighborhood" then
		return "GearProject.NotAvailable"
	end
	local status = GearProjectRules.status(project, factsOf(player, data), baseUid)
	if not status.ready or not status.base then
		return status.blocked or "GearProject.NeedsBase"
	end
	local ok = InventoryService:Transact(player, GearProjectRules.transaction(project, status.base))
	return if ok then nil else "GearProject.NeedsMaterials"
end

-- Witness attunement. nil on success, else a Config/Strings key.
function GearProjectService:Attune(player: Player, uid: string): string?
	local data = DataService:GetData(player)
	if not FeatureFlags.isEnabled("Bosses047") or not data then
		return "GearProject.NotAvailable"
	end
	if data.Run then
		return "GearProject.NotDuringRun"
	end
	local kind = PlaceInfo.kind()
	if kind ~= "Tavern" and kind ~= "Neighborhood" then
		return "GearProject.NotAvailable"
	end
	local stash = InventoryService:GetStash(player)
	local item: any = nil
	for _, candidate in stash do
		if candidate.uid == uid then
			item = candidate
			break
		end
	end
	if not item then
		return "BossGear.AttuneNotBossPiece"
	end
	local blocked = BossGearRules.attuneBlocked(item, stash, DataService:GetGold(player))
	if blocked then
		return blocked
	end
	local ok = InventoryService:Transact(player, BossGearRules.attuneTransaction(item))
	return if ok then nil else "BossGear.AttuneNeedsSeal"
end

local function push(player: Player)
	local list = GearProjectService:Statuses(player)
	if list then
		Snapshot:FireClient(player, { projects = list })
	end
end

local function onRequest(player: Player, action: unknown, projectId: unknown, baseUid: unknown)
	-- types -> ranges -> rate limit -> state -> rules (CLAUDE.md rule 5)
	if action ~= "Status" and action ~= "Craft" and action ~= "Attune" then
		return
	end
	if action == "Attune" then
		if typeof(projectId) ~= "string" or #(projectId :: string) > 64 then
			return
		end
	end
	if action == "Craft" then
		if typeof(projectId) ~= "string" or #(projectId :: string) > 64 then
			return
		end
		if baseUid ~= nil and (typeof(baseUid) ~= "string" or #(baseUid :: string) > 64) then
			return
		end
	end
	if not canRequest(player) then
		return
	end
	if action == "Attune" then
		-- the second argument is the piece's uid
		local why = GearProjectService:Attune(player, projectId :: string)
		Notify:FireClient(player, Text.get(why or "BossGear.Attuned"), if why then "bad" else "good")
	elseif action == "Craft" then
		local why = GearProjectService:Craft(player, projectId :: string, baseUid :: string?)
		if why then
			Notify:FireClient(player, Text.get(why), "bad")
		else
			local project = GearProjects.ById[projectId :: string]
			Notify:FireClient(
				player,
				Text.format("GearProject.Done", { item = Items[project.output].displayName }),
				"good"
			)
		end
	end
	push(player)
end

function GearProjectService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	BuildingService = registry.BuildingService
end

function GearProjectService:Start()
	local kind = PlaceInfo.kind()
	if kind == "Tavern" or kind == "Neighborhood" then
		Net.get("RequestGearProject").OnServerEvent:Connect(onRequest)
	end
end

return GearProjectService
