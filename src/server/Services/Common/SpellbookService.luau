--!strict
-- Owner of the save's `Spellbook` record (v21, 0.46; rules in Util/Spellbook,
-- approved 0.3 A10 / M5.23 / FB.22):
--   Learned[spellId] = when it was learned (0 = before v21)
-- Learning: equipping a tome in a safe hub, bringing it home from a
-- successful extraction (required settlement step "Spellbook"), or research
-- (Research.Done, read directly). Death and Ascension never remove knowledge.
-- Remotes (safe hubs only):
--   RequestSpellbook()                  -> SpellbookSnapshot
--   RequestReplacementTome(spellId)     buys a replacement tome of a learned
--                                       ordinary spell you hold no copy of,
--                                       at the fixed tier price (never free)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Spellbook = require(script.Parent.Parent.Parent.Util.Spellbook)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

local SpellbookService = {}

local DataService: any
local InventoryService: any
local RaidService: any

local Notify = Net.get("Notify")
local Snapshot = Net.get("SpellbookSnapshot")
local canRequest = RateLimit.new(0.5)

local function inHub(): boolean
	return PlaceInfo.kind() ~= "Map"
end

local function send(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	Snapshot:FireClient(player, { learned = Spellbook.list(data), offers = Spellbook.offers(data) })
end

-- Hub learning: every equipped tome outside a run is known from now on.
local function learnEquipped(player: Player)
	local data = DataService:GetData(player)
	if not data or data.Run or not inHub() then
		return
	end
	local equipped = type(data.Equipped) == "table" and data.Equipped.Spells
	if type(equipped) ~= "table" then
		return
	end
	for _, item in equipped do
		local id = Spellbook.itemSpell(item)
		if id then
			Spellbook.learn(data, id, Clock.now())
		end
	end
end

local function onRequestSpellbook(player: Player)
	if not canRequest(player) or not inHub() then
		return
	end
	send(player)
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

function SpellbookService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function SpellbookService:Start()
	InventoryService:OnEquippedChanged(learnEquipped)
	-- first successful extraction with a tome teaches it (synchronous step)
	RaidService:OnSettle("Spellbook", function(_player: Player, data: any, summary: any)
		if summary.outcome ~= "Extracted" then
			return
		end
		for _, item in summary.items do
			local id = Spellbook.spellOf(item.id)
			if id then
				Spellbook.learn(data, id, Clock.now())
			end
		end
	end)
	if inHub() then
		Net.get("RequestSpellbook").OnServerEvent:Connect(onRequestSpellbook)
		Net.get("RequestReplacementTome").OnServerEvent:Connect(onRequestReplacement)
	end
end

return SpellbookService
