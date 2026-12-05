--!strict
-- Owner of the save's `Study` record (v28, 0.47A public school study; rules
-- in Shared/Util/SchoolStudy, numbers in Config/SchoolStudy):
--   Active = false | { Id = spellId, EndsAt = Clock time }  (one at a time)
--   Proven = highest region tier the wizard has extracted from
-- Study needs no property: the Tavern's School Archive teaches Research
-- spells to wizards who know the school, have the lesson level and have
-- proven themselves in a region of that tier. Paying takes the recipe's
-- materials and gold (InventoryService:Transact, all or nothing); when the
-- time is up, collecting learns the spell and delivers its first tome once
-- (receipt `Study:<spellId>`; stash, or the recovery inbox when full).
-- Later copies come from the Spellbook's fixed replacement prices.
-- Remotes (Tavern only):
--   RequestStudy(action: "view" | "start" | "collect", spellId?) -> StudySnapshot
-- Every place: required settlement step "SchoolStudy" records extraction proof.
-- Studio hook: ServerStorage.DebugStudyProof (mock saves only).
-- FA-0.47-16: all of it only while SpellLearning047 is on. Off = the remote
-- refuses, the proof step records nothing and the saved Study record is kept
-- untouched (0.46 had no public study).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local StableIds = require(Shared.Util.StableIds)
local Regions = require(Shared.Config.Regions)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Util = script.Parent.Parent.Parent.Util
local Spellbook = require(Util.Spellbook)
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)

local SchoolStudyService = {}

local DataService: any
local InventoryService: any
local RaidService: any
local ReceiptService: any
local ProgressionService: any
local SpellbookService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("StudySnapshot")
local canRequest = RateLimit.new(0.5)

local MAX_ID = 64

local function learningOn(): boolean
	return FeatureFlags.isEnabled("SpellLearning047")
end

-- The record, repaired in place if a field is missing or damaged.
local function record(data: any): any
	if type(data.Study) ~= "table" then
		data.Study = { Active = false, Proven = 0 }
	end
	local study = data.Study
	if type(study.Proven) ~= "number" or study.Proven ~= study.Proven then
		study.Proven = 0
	end
	local active = study.Active
	if
		type(active) ~= "table"
		or type(active.Id) ~= "string"
		or type(active.EndsAt) ~= "number"
		or SchoolStudy.quote(active.Id) == nil
	then
		study.Active = false
	end
	return study
end

local function viewOf(player: Player, data: any): SchoolStudy.View
	local study = record(data)
	local learned: { [string]: boolean } = {}
	for _, spellId in Spellbook.list(data) do
		learned[spellId] = true
	end
	return {
		learned = learned,
		level = ProgressionService:GetLevel(player),
		proven = study.Proven,
		active = if study.Active then { id = study.Active.Id, endsAt = study.Active.EndsAt } else nil,
		now = Clock.now(),
	}
end

local function send(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local view = viewOf(player, data)
	local active = nil
	if view.active then
		local quote = SchoolStudy.quote(view.active.id)
		active = {
			spellId = view.active.id,
			name = if quote then quote.name else view.active.id,
			remaining = SchoolStudy.remaining(view),
		}
	end
	Snapshot:FireClient(player, {
		starter = SpellbookService:GetStarter(player),
		level = view.level,
		proven = view.proven,
		active = active,
		entries = SchoolStudy.catalogue(view),
	})
end

local function startStudy(player: Player, data: any, spellId: string)
	local view = viewOf(player, data)
	local reason = SchoolStudy.check(view, spellId)
	if reason then
		Notify:FireClient(player, Text.get(`SchoolStudy.Why{reason}`), "bad")
		return
	end
	local quote = SchoolStudy.quote(spellId) :: SchoolStudy.Quote
	local ok, failure = InventoryService:Transact(player, {
		reason = `Study:{spellId}`,
		spendGold = if quote.gold > 0 then quote.gold else nil,
		takeFromStash = if #quote.valuables > 0 then quote.valuables else nil,
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "not enough gold"
				then Text.format("SchoolStudy.NotEnoughGold", { gold = quote.gold })
				else Text.get("SchoolStudy.MissingMaterials"),
			"bad"
		)
		return
	end
	record(data).Active = { Id = spellId, EndsAt = Clock.now() + quote.seconds }
	Notify:FireClient(player, Text.format("SchoolStudy.Started", { name = quote.name }), "good")
end

local function collect(player: Player, data: any)
	local study = record(data)
	local active = study.Active
	if not active then
		return
	end
	if active.EndsAt > Clock.now() then
		Notify:FireClient(player, Text.get("SchoolStudy.NotFinished"), "bad")
		return
	end
	local spellId = active.Id :: string
	local quote = SchoolStudy.quote(spellId) :: SchoolStudy.Quote
	local delivered: string? = nil
	local outcome = ReceiptService:Claim(player, `Study:{spellId}`, "Study", function(d: any)
		record(d).Active = false
		Spellbook.learn(d, spellId, Clock.now())
		local tome = InventoryService:CreateItem(`Spell_{spellId}`)
		local where = if tome then InventoryService:Deliver(player, tome, "School Archive") else "Failed"
		if where == "Failed" then
			error("tome could not be delivered")
		end
		delivered = where
	end)
	if outcome == "duplicate" then
		-- the first tome was already given (an older study): knowledge only
		study.Active = false
		Spellbook.learn(data, spellId, Clock.now())
		Notify:FireClient(player, Text.format("SchoolStudy.LearnedOnly", { name = quote.name }), "good")
	elseif outcome == "committed" then
		Notify:FireClient(
			player,
			Text.format(
				if delivered == "Recovery" then "SchoolStudy.LearnedToRecovery" else "SchoolStudy.Learned",
				{ name = quote.name }
			),
			"good"
		)
	else
		Notify:FireClient(player, Text.get("SchoolStudy.CollectFailed"), "bad")
	end
end

local function onRequestStudy(player: Player, action: unknown, spellId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(action) ~= "string" or (spellId ~= nil and typeof(spellId) ~= "string") then
		return
	end
	if action ~= "view" and action ~= "start" and action ~= "collect" then
		return
	end
	if spellId ~= nil and #(spellId :: string) > MAX_ID then
		return
	end
	if not canRequest(player) or PlaceInfo.kind() ~= "Tavern" or not learningOn() then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if action ~= "view" and (data.Run or RaidService:IsInRun(player)) then
		return
	end
	if action == "start" then
		if typeof(spellId) ~= "string" then
			return
		end
		startStudy(player, data, spellId :: string)
	elseif action == "collect" then
		collect(player, data)
	end
	send(player)
end

-- Extraction proof (synchronous, never yields).
local function onSettle(_player: Player, data: any, summary: any)
	if summary.outcome ~= "Extracted" or type(summary.mapId) ~= "string" or not learningOn() then
		return
	end
	local region = Regions.ById[StableIds.region(summary.mapId) or ""]
	local tier = if region then region.tier else 1
	local study = record(data)
	study.Proven = math.max(study.Proven, tier)
end

function SchoolStudyService:GetProven(player: Player): number
	local data = DataService:GetData(player)
	if not data or not learningOn() then
		-- read only: a saved record is never repaired while the flag is off
		local study = data and data.Study
		return if type(study) == "table" and type(study.Proven) == "number" then study.Proven else 0
	end
	return record(data).Proven
end

-- 0.48 WP02 (Adventure Guide, read only): what the study rules see for this
-- wizard (Shared/Util/SchoolStudy.View); nil while the flag is off or unloaded.
function SchoolStudyService:View(player: Player): SchoolStudy.View?
	local data = DataService:GetData(player)
	if not data or not learningOn() then
		return nil
	end
	return viewOf(player, data)
end

function SchoolStudyService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	ProgressionService = registry.ProgressionService
	SpellbookService = registry.SpellbookService
end

function SchoolStudyService:Start()
	RaidService:OnSettle("SchoolStudy", onSettle)
	-- Studio only (mock saves): ServerStorage.DebugStudyProof:Fire(player, tier)
	-- records extraction proof up to `tier`, as if extracted there.
	if game:GetService("RunService"):IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "DebugStudyProof"
		hook.Event:Connect(function(player: Player, tier: number)
			local data = DataService:GetData(player)
			if data and DataService:IsUsingMock() and type(tier) == "number" and learningOn() then
				local study = record(data)
				study.Proven = math.clamp(math.floor(tier), 0, 4)
			end
		end)
		hook.Parent = game:GetService("ServerStorage")
	end
	if PlaceInfo.kind() ~= "Tavern" then
		return
	end
	Net.get("RequestStudy").OnServerEvent:Connect(onRequestStudy)
	-- a study that finished while away is announced once on arrival
	DataService:OnLoaded(function(player: Player)
		local data = DataService:GetData(player)
		local active = data and learningOn() and record(data).Active
		if active and active.EndsAt <= Clock.now() then
			local quote = SchoolStudy.quote(active.Id)
			if quote and player.Parent == Players then
				Notify:FireClient(player, Text.format("SchoolStudy.Ready", { name = quote.name }), "info")
			end
		end
	end)
end

return SchoolStudyService
