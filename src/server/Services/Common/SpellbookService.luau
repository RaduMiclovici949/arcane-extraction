--!strict
-- Owner of the save's `Spellbook` record (v21, 0.46; rules in Util/Spellbook,
-- approved 0.3 A10 / M5.23 / FB.22):
--   Learned[spellId] = when it was learned (0 = before v21)
-- Learning (FA-0.47-01): studying a secured tome (consumed), research
-- (Research.Done, read directly), public study (SchoolStudyService) or the
-- School Starter choice. Death and Ascension never remove knowledge.
-- FA-0.47-16: the 0.47 learning is behind the SpellLearning047 flag. Off =
-- the 0.46 learning (equipping a tome in a safe hub or extracting with it,
-- Util/Spellbook learnEquipped / learnExtracted); the study and starter
-- remotes refuse, the snapshot lists nothing to study and no school, and a
-- saved Spellbook.Starter is kept untouched.
-- Remotes (safe hubs only):
--   RequestSpellbook()                  -> SpellbookSnapshot
--   RequestReplacementTome(spellId)     buys a replacement tome of a learned
--                                       ordinary spell you hold no copy of,
--                                       at the fixed tier price (never free)
--   RequestStudyTome(uid)               0.47 FA-0.47-01: consumes an unbound
--                                       ordinary tome from the stash and
--                                       learns its spell (Util/Spellbook)
--   RequestSchoolStarter(school)        0.47A, Tavern: the one-time School
--                                       Starter choice (Config/SchoolStudy).
--                                       Learns the school's starter spell and
--                                       makes the free kit give it; kit tomes
--                                       already held are exchanged in place.
-- :OnSchoolChosen(callback(player, school)) fires after a committed School
-- Starter choice (0.47 H01: the tutorial's School step).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local SchoolStudy = require(Shared.Util.SchoolStudy)
local Spellbook = require(script.Parent.Parent.Parent.Util.Spellbook)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

local SpellbookService = {}

local DataService: any
local InventoryService: any
local RaidService: any
local ReceiptService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("SpellbookSnapshot")
local canRequest = RateLimit.new(0.5)
local schoolChosenCallbacks: { (Player, string) -> () } = {}

local function inHub(): boolean
	return PlaceInfo.kind() ~= "Map"
end

-- FA-0.47-16: School Starter, public study and tome study (Chapter A).
local function learningOn(): boolean
	return FeatureFlags.isEnabled("SpellLearning047")
end

local function send(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local on = learningOn()
	local starter = on and type(data.Spellbook) == "table" and data.Spellbook.Starter
	Snapshot:FireClient(player, {
		learned = Spellbook.list(data),
		offers = Spellbook.offers(data),
		starter = if type(starter) == "string" then starter else "",
		studyable = if on then Spellbook.studyable(data) else {},
	})
end

local function onRequestSpellbook(player: Player)
	if not canRequest(player) or not inHub() then
		return
	end
	send(player)
end

-- FA-0.47-01: study a secured tome (it is used up) to learn its spell.
local function onRequestStudyTome(player: Player, uid: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(uid) ~= "string" or #(uid :: string) > 64 then
		return
	end
	if not canRequest(player) or not inHub() or not learningOn() then
		return
	end
	local data = DataService:GetData(player)
	if not data or data.Run or RaidService:IsInRun(player) then
		return
	end
	local item: any = nil
	for _, candidate in (if type(data.Stash) == "table" then data.Stash else {}) :: { any } do
		if type(candidate) == "table" and candidate.uid == uid then
			item = candidate
		end
	end
	if not item then
		Notify:FireClient(player, Text.get("Spellbook.StudyNotInStash"), "bad")
		return
	end
	local reason = Spellbook.studyReason(data, item)
	if reason then
		Notify:FireClient(player, Text.get(`Spellbook.StudyRefused{reason}`), "bad")
		return
	end
	local spellId = Spellbook.itemSpell(item) :: string
	local ok = InventoryService:Transact(player, { reason = `StudyTome:{spellId}`, takeUid = uid :: string })
	if not ok then
		Notify:FireClient(player, Text.get("Spellbook.StudyFailed"), "bad")
		return
	end
	Spellbook.learn(data, spellId, Clock.now())
	local spell = (Spells :: any)[spellId]
	Notify:FireClient(player, Text.format("Spellbook.StudiedTome", { name = spell.displayName }), "good")
	send(player)
end

-- Arrival in a hub: point out secured tomes that can still be studied.
local function remindStudyable(player: Player)
	local data = DataService:GetData(player)
	if not data or data.Run or not inHub() or not learningOn() then
		return
	end
	local count = #Spellbook.studyable(data)
	if count > 0 then
		Notify:FireClient(player, Text.format("Spellbook.TomesToStudy", { count = count }), "info")
	end
end

local function onRequestReplacement(player: Player, spellId: unknown)
	if typeof(spellId) ~= "string" or #(spellId :: string) > 64 then
		return
	end
	if not canRequest(player) or not inHub() then
		return
	end
	local data = DataService:GetData(player)
	if not data or RaidService:IsInRun(player) then
		return
	end
	local offer: Spellbook.Offer? = nil
	for _, candidate in Spellbook.offers(data) do
		if candidate.spellId == spellId then
			offer = candidate
		end
	end
	if not offer or not Items[offer.templateId] then
		Notify:FireClient(player, Text.get("Spellbook.NoReplacementForThat"), "bad")
		return
	end
	local ok, failure = InventoryService:Transact(player, {
		reason = `ReplacementTome:{offer.spellId}`,
		spendGold = offer.price,
		grantToStash = { { templateId = offer.templateId } },
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "stash full"
				then Text.get("Spellbook.YourStashIsFull")
				elseif failure == "not enough gold" then Text.format(
					"Spellbook.NotEnoughGoldNeeded",
					{ price = offer.price }
				)
				else Text.get("Spellbook.PurchaseFailedNothingWas"),
			"bad"
		)
		return
	end
	Notify:FireClient(
		player,
		Text.format("Spellbook.ReplacementTomeForGold", { name = offer.name, price = offer.price }),
		"good"
	)
	send(player)
end

-- The school chosen once ("" = not yet, or SpellLearning047 off).
function SpellbookService:GetStarter(player: Player): string
	if not learningOn() then
		return ""
	end
	local data = DataService:GetData(player)
	local starter = data and type(data.Spellbook) == "table" and data.Spellbook.Starter
	return if type(starter) == "string" then starter else ""
end

-- 0.47 H01: callback(player, schoolId) after a committed School Starter choice.
function SpellbookService:OnSchoolChosen(callback: (Player, string) -> ())
	table.insert(schoolChosenCallbacks, callback)
end

local function onRequestSchoolStarter(player: Player, schoolId: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(schoolId) ~= "string" or #(schoolId :: string) > 16 then
		return
	end
	local school = SchoolStudy.school(schoolId :: string)
	if not school or not canRequest(player) or PlaceInfo.kind() ~= "Tavern" or not learningOn() then
		return
	end
	local data = DataService:GetData(player)
	if not data or RaidService:IsInRun(player) or data.Run then
		return
	end
	if SpellbookService:GetStarter(player) ~= "" then
		Notify:FireClient(player, Text.get("Spellbook.SchoolAlreadyChosen"), "bad")
		return
	end
	local outcome = ReceiptService:Claim(player, "SchoolStarter", "Spellbook", function(d: any)
		if type(d.Spellbook) ~= "table" then
			d.Spellbook = { Learned = {} }
		end
		d.Spellbook.Starter = school.id
		Spellbook.learn(d, school.starter, Clock.now())
	end)
	if outcome ~= "committed" then
		Notify:FireClient(player, Text.get("Spellbook.SchoolAlreadyChosen"), "bad")
		return
	end
	InventoryService:RebindStarterKit(player)
	for _, callback in schoolChosenCallbacks do
		task.spawn(callback, player, school.id)
	end
	local spell = (Spells :: any)[school.starter]
	Notify:FireClient(
		player,
		Text.format(
			"Spellbook.SchoolChosen",
			{ school = school.id, spell = spell and spell.displayName or school.starter }
		),
		"good"
	)
	send(player)
end

function SpellbookService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
end

function SpellbookService:Start()
	-- FA-0.47-01: no automatic learning on equip or extraction while
	-- SpellLearning047 is on; the tome is studied (consumed) by choice once
	-- it is secured. FA-0.47-16: off = the 0.46 learning below.
	InventoryService:OnEquippedChanged(function(player: Player)
		local data = DataService:GetData(player)
		if data and inHub() and not learningOn() then
			Spellbook.learnEquipped(data, Clock.now())
		end
	end)
	-- 0.46 required settlement step: a successful extraction teaches its tomes
	RaidService:OnSettle("Spellbook", function(_player: Player, data: any, summary: any)
		if not learningOn() then
			Spellbook.learnExtracted(data, summary.outcome, summary.items, Clock.now())
		end
	end)
	if inHub() then
		Net.get("RequestSpellbook").OnServerEvent:Connect(onRequestSpellbook)
		Net.get("RequestReplacementTome").OnServerEvent:Connect(onRequestReplacement)
		Net.get("RequestSchoolStarter").OnServerEvent:Connect(onRequestSchoolStarter)
		Net.get("RequestStudyTome").OnServerEvent:Connect(onRequestStudyTome)
		DataService:OnLoaded(function(player: Player)
			task.delay(4, remindStudyable, player)
		end)
	end
end

return SpellbookService
