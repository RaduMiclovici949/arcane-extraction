--!strict
-- 0.47 D04 faction credit rules (pure; FactionService applies them). Turns
-- verified facts into faction / regional standing, each fact once: every
-- credit carries the receipt key it must be claimed under.
--
--   facts(data)          permanent facts already in the save (reconciled on
--                        load and after the events that create them):
--     Scholars  Research.Done, Spellbook.Learned, Study:<spell> receipts,
--               Rune_<id> unlocks, Grimoire chapter milestone receipts
--     Explorers Progress.Atlas secrets and districts, trail:<id> receipts
--   forReceipt(key, kind) run-scoped receipt facts (deep expedition stages)
--   forRun(summary)      a settled extraction (regional standing + routes)
--   rewardsDue(rep, unlocks)  cosmetic titles reached and not yet owned
--   forQuest(def) / applyQuest  0.47 D seams: the standing a finished
--                        Quests047 quest credits, applied INSIDE that quest's
--                        own receipt claim (no separate fac: receipt)
--
-- Region-bound facts also add regional standing to THAT region only.
-- Nothing here ever subtracts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Factions = require(Shared.Config.Factions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Regions = require(Shared.Config.Regions)
local Secrets = require(Shared.Config.Secrets)
local Runes = require(Shared.Config.Runes)
local Routes = require(Shared.Config.ExtractionRoutes)
local DeepExpeditions = require(Shared.Config.DeepExpeditions)
local Catalog = require(script.Parent.AuthoredCatalog)
local ReceiptLedger = require(script.Parent.ReceiptLedger)
local Trails = require(script.Parent.Parent.Config.TreasureTrails)

export type Credit = {
	key: string, -- receipt key (claimed once)
	kind: string, -- receipt family ("Faction" permanent, "FactionRun" run-scoped)
	source: string, -- Factions.Gain047 key
	identity: string?, -- Extras.Reputation key ("Scholar" / "Explorer")
	points: number,
	region: string?, -- Config/Regions id
	regionPoints: number,
}

local FactionCredit = {}

FactionCredit.Kind = "Faction"
FactionCredit.RunKind = "FactionRun"
FactionCredit.Scholar = "Scholar"
FactionCredit.Explorer = "Explorer"

local gain = Factions.Gain047
local regional = Factions.Regional.Gain

-- Catalog district id -> region id ("H.D01" -> "H").
local districtRegion: { [string]: string } = {}
for regionId, region in Catalog.Regions do
	for _, district in (region :: any).districts or {} do
		districtRegion[district.id] = regionId
	end
end

local function regionKey(regionId: string): string
	return Factions.Regional.KeyPrefix .. regionId
end
FactionCredit.regionKey = regionKey

local function credit(
	key: string,
	kind: string,
	source: string,
	identity: string?,
	region: string?,
	regionPoints: number?
): Credit?
	if not ReceiptLedger.validKey(key) then
		return nil
	end
	local validRegion = if region and Regions.ById[region] then region else nil
	local points = if identity then gain[source] or 0 else 0
	local regionGain = if validRegion then regionPoints or 0 else 0
	if points <= 0 and regionGain <= 0 then
		return nil
	end
	return {
		key = key,
		kind = kind,
		source = source,
		identity = identity,
		points = points,
		region = validRegion,
		regionPoints = regionGain,
	}
end

local function add(list: { Credit }, item: Credit?)
	if item then
		table.insert(list, item)
	end
end

export type QuestCredit = { key: string, points: number }

local function questKind(def: any, rule: any): boolean
	for _, step in def.steps or {} do
		if rule.kinds[step.kind] or rule.verbs[step.verb] then
			return true
		end
	end
	return false
end

-- 0.47 D seams: Extras.Reputation keys and points a finished quest credits.
function FactionCredit.forQuest(def: any): { QuestCredit }
	local out: { QuestCredit } = {}
	local rule = Factions.Quest047
	local regionPoints = rule.Regional[def.kind] or 0
	if regionPoints > 0 and Regions.ById[def.region] then
		table.insert(out, { key = regionKey(def.region), points = regionPoints })
	end
	if questKind(def, rule.Scholar) then
		table.insert(out, { key = FactionCredit.Scholar, points = rule.Scholar.points })
	end
	if questKind(def, rule.Explorer) then
		table.insert(out, { key = FactionCredit.Explorer, points = rule.Explorer.points })
	end
	return out
end

-- Applies forQuest(def) through the owner (ProgressExtrasService). Call it
-- inside the quest's receipt claim: a refusal errors, so the claim rolls back
-- whole (gold, XP, permits, standing). Nothing while Factions047 is off.
function FactionCredit.applyQuest(progressExtras: any, player: Player, def: any)
	if not (FeatureFlags.isEnabled("Factions047") and FeatureFlags.isEnabled("ProgressExtras")) then
		return
	end
	for _, item in FactionCredit.forQuest(def) do
		if not progressExtras:AddReputation(player, item.key, item.points) then
			error(`quest standing {item.key} refused`)
		end
	end
end

-- The Atlas entry kind: secret (legacy Config/Secrets or catalog secret) or district.
function FactionCredit.atlasKind(id: string): (string?, string?)
	local legacy = Secrets.ById[id]
	if legacy then
		return "Secret", legacy.region
	end
	local secret = Catalog.Secrets[id]
	if secret then
		return "Secret", (secret :: any).region
	end
	if districtRegion[id] then
		return "District", districtRegion[id]
	end
	return nil, nil
end

-- 0.47 E closure (OB-D-02): a site tool survey (Config/FieldKit047) finished
-- in `region`; once ever per tool (receipt fac:tool:<id>).
function FactionCredit.forSiteTool(toolId: string, region: string?): Credit?
	return credit(
		`fac:tool:{toolId}`,
		FactionCredit.Kind,
		"SiteTool",
		FactionCredit.Explorer,
		region,
		regional.SiteTool
	)
end

-- Every permanent fact in `data` worth faction credit, in a stable order.
function FactionCredit.facts(data: any): { Credit }
	local list: { Credit } = {}
	local research = data.Research and data.Research.Done
	if type(research) == "table" then
		for _, id in research do
			if type(id) == "string" then
				add(list, credit(`fac:research:{id}`, FactionCredit.Kind, "Research", FactionCredit.Scholar))
			end
		end
	end
	local learned = data.Spellbook and data.Spellbook.Learned
	if type(learned) == "table" then
		local ids = {}
		for id in learned do
			if type(id) == "string" then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		for _, id in ids do
			add(list, credit(`fac:tome:{id}`, FactionCredit.Kind, "Tome", FactionCredit.Scholar))
		end
	end
	for _, rune in Runes.List do
		if type(data.Unlocks) == "table" and data.Unlocks[Runes.UnlockPrefix .. rune.id] == true then
			add(list, credit(`fac:rune:{rune.id}`, FactionCredit.Kind, "Rune", FactionCredit.Scholar))
		end
	end
	local receiptKeys = {}
	if type(data.Receipts) == "table" then
		for key, receipt in data.Receipts do
			if type(key) == "string" and type(receipt) == "table" then
				table.insert(receiptKeys, key)
			end
		end
		table.sort(receiptKeys)
	end
	for _, key in receiptKeys do
		local receiptKind = data.Receipts[key].Kind
		if receiptKind == "Study" and string.sub(key, 1, 6) == "Study:" then
			add(list, credit(`fac:study:{string.sub(key, 7)}`, FactionCredit.Kind, "Study", FactionCredit.Scholar))
		elseif receiptKind == "Grimoire" then
			add(list, credit(`fac:{key}`, FactionCredit.Kind, "Grimoire", FactionCredit.Scholar))
		elseif receiptKind == Trails.ReceiptKind and string.sub(key, 1, 6) == "trail:" then
			local trail = Trails.ById[string.sub(key, 7)]
			add(
				list,
				credit(
					`fac:{key}`,
					FactionCredit.Kind,
					"Trail",
					FactionCredit.Explorer,
					trail and trail.region,
					regional.Trail
				)
			)
		end
	end
	local atlas = data.Progress and data.Progress.Atlas
	if type(atlas) == "table" then
		local ids = {}
		for id, at in atlas do
			if type(id) == "string" and at then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		for _, id in ids do
			local kind, region = FactionCredit.atlasKind(id)
			if kind then
				add(
					list,
					credit(
						`fac:atlas:{id}`,
						FactionCredit.Kind,
						kind,
						FactionCredit.Explorer,
						region,
						if kind == "Secret" then regional.Secret else regional.District
					)
				)
			end
		end
	end
	return list
end

-- A committed source receipt that is itself a run-scoped fact (a deep
-- expedition stage: deep:<runId>:GDE.DeepRoute.<R>.<n>.<s>).
function FactionCredit.forReceipt(key: string, receiptKind: string): Credit?
	local prefix = DeepExpeditions.ReceiptPrefix
	if receiptKind ~= DeepExpeditions.ReceiptKind or string.sub(key, 1, #prefix) ~= prefix then
		return nil
	end
	local region = string.match(key, "GDE%.DeepRoute%.(%u)%.")
	return credit(`fac:{key}`, FactionCredit.RunKind, "DeepStage", FactionCredit.Explorer, region, regional.DeepStage)
end

-- A settled run: an extraction earns standing in its own region; a
-- conditional / secret route also earns Explorer standing.
function FactionCredit.forRun(summary: any): Credit?
	if type(summary) ~= "table" or summary.outcome ~= "Extracted" or type(summary.runId) ~= "string" then
		return nil
	end
	local region = Regions.ByMapId[summary.mapId]
	local route = if type(summary.gateId) == "string" then Routes.ByGate[summary.gateId] else nil
	local source = if route and route.type == "conditional"
		then "ConditionalRoute"
		elseif route and route.type == "secret_route" then "SecretRoute"
		else "Extract"
	local identity = if source ~= "Extract" then FactionCredit.Explorer else nil
	local regionPoints = regional.Extract + (if identity then regional.Route else 0)
	return credit(
		`fac:run:{summary.runId}`,
		FactionCredit.RunKind,
		source,
		identity,
		region and region.id,
		regionPoints
	)
end

-- Adds a credit to a reputation map (pure mirror of what FactionService
-- does through ProgressExtrasService). Returns the keys that changed.
function FactionCredit.apply(rep: { [string]: number }, item: Credit): { string }
	local changed = {}
	if item.identity and item.points > 0 then
		rep[item.identity] = (rep[item.identity] or 0) + item.points
		table.insert(changed, item.identity)
	end
	if item.region and item.regionPoints > 0 then
		local key = regionKey(item.region)
		rep[key] = (rep[key] or 0) + item.regionPoints
		table.insert(changed, key)
	end
	return changed
end

-- Cosmetic unlocks reached and not yet owned (never anything else).
function FactionCredit.rewardsDue(rep: { [string]: number }, unlocks: { [string]: any }): { string }
	local due = {}
	local keys = {}
	for key in Factions.Rewards047 do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		for _, reward in Factions.Rewards047[key] do
			if (rep[key] or 0) >= reward.at and unlocks[reward.unlock] ~= true then
				table.insert(due, reward.unlock)
			end
		end
	end
	return due
end

return FactionCredit
