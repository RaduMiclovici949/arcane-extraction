--!strict
-- 0.46 WP16 A16 / GC.B.20: Watch corruption through a bribe. Inert while the
-- CrimePolicy flag is off.
--
--   RequestBribeOffer(officerUserId)  a Red wizard near an on-duty officer
--     offers Watch.BribeShare of their carried coins (server-computed). The officer sees BribeOffer and has
--     Config/Watch.BribeSeconds to answer.
--   RequestBribeRespond(fromUserId, accept)   the officer answers.
-- Accepting: the coins move (carried, all or nothing), the officer loses
-- Watch authority for the run (RaidService:RevokePolice -> Red, saved),
-- issued gear is reclaimed (PoliceService:Reclaim: back to their own
-- equipped gear, so no issued-gear copy and no Bind), -100 lifetime Watch
-- reputation and `Law.SuspendedUntilQuest` until the remediation quest.
-- The briber stays Red. Refused when the officer has no personal wand to
-- fall back on ("denied if none") or is already suspended.
-- Validation: types -> NaN/range -> rate limit -> state -> rules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Watch = require(Shared.Config.Watch)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local WatchRules = require(Util.WatchRules)
local RateLimit = require(Util.RateLimit)
local MovementGuard = require(Util.MovementGuard)

local CorruptionService = {}
CorruptionService.OptionalDependencies = { "ProgressExtrasService" }

local DataService: any
local RaidService: any
local StateService: any
local PoliceService: any
local InventoryService: any
local ProgressExtrasService: any

local Notify = Net.get("Notify")
local BribeOffer = Net.get("BribeOffer")
local canOffer = RateLimit.new(3)
local canRespond = RateLimit.new(0.5)

type Offer = { from: Player, amount: number, expires: number }
local offers: { [Player]: Offer } = {} -- officer -> pending offer (one at a time)

local function near(a: Player, b: Player): boolean
	local root = b.Character and b.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and MovementGuard.withinRange(a, root.Position, Watch.BribeRange)
end

local function onOffer(player: Player, officerUserId: unknown)
	if typeof(officerUserId) ~= "number" or officerUserId ~= officerUserId then
		return
	end
	if not canOffer(player) or not FeatureFlags.isEnabled("CrimePolicy") then
		return
	end
	local officer = Players:GetPlayerByUserId(officerUserId :: number)
	if not officer or officer == player or not StateService:IsRed(player) or not StateService:IsPolice(officer) then
		return
	end
	local run = RaidService:GetRun(player)
	local amount = run and WatchRules.bribeAmount(run.CarriedGold)
	if not amount then
		Notify:FireClient(player, Text.get("Corruption.YouCarryNoCoins"), "bad")
		return
	end
	if not near(player, officer) then
		return
	end
	offers[officer] = { from = player, amount = amount, expires = os.clock() + Watch.BribeSeconds }
	BribeOffer:FireClient(officer, player.UserId, player.DisplayName, amount, Watch.BribeSeconds)
	Notify:FireClient(
		player,
		Text.format("Corruption.YouOfferedGold", { DisplayName = officer.DisplayName, amount = amount }),
		"info"
	)
end

local function onRespond(officer: Player, fromUserId: unknown, accept: unknown)
	if typeof(fromUserId) ~= "number" or typeof(accept) ~= "boolean" or fromUserId ~= fromUserId then
		return
	end
	if not canRespond(officer) then
		return
	end
	local offer = offers[officer]
	if not offer or offer.from.UserId ~= fromUserId then
		return
	end
	offers[officer] = nil
	local briber = offer.from
	if not accept then
		Notify:FireClient(
			briber,
			Text.format("Corruption.RefusedYourBribe", { DisplayName = officer.DisplayName }),
			"info"
		)
		return
	end
	if os.clock() > offer.expires or not briber.Parent then
		Notify:FireClient(officer, Text.get("Corruption.ThatOfferHasLapsed"), "info")
		return
	end
	if not StateService:IsPolice(officer) or not StateService:IsRed(briber) or not near(officer, briber) then
		return
	end
	local data = DataService:GetData(officer)
	local equipped = InventoryService:GetEquipped(officer)
	local ok, why = WatchRules.canCorrupt(
		equipped ~= nil and type(equipped.Wand) == "table",
		data ~= nil and type(data.Law) == "table" and data.Law.SuspendedUntilQuest == true
	)
	if not data or not ok then
		Notify:FireClient(officer, Text.format("Corruption.YouCantTakeIt", { value = why or "no save" }), "bad")
		return
	end
	if not RaidService:MoveCarriedGold(briber, officer, offer.amount) then
		Notify:FireClient(officer, Text.get("Corruption.TheCoinsAreGone"), "info")
		return
	end
	-- Same frame: authority revoked, kit reclaimed, penalty recorded.
	RaidService:RevokePolice(officer)
	PoliceService:Reclaim(officer)
	StateService:Corrupt(officer)
	data.Law = data.Law or { BountyPairs = {} }
	data.Law.SuspendedUntilQuest = true
	if ProgressExtrasService then
		ProgressExtrasService:LoseReputation(officer, "Watch", -Watch.CorruptionReputation)
	end
	Notify:FireClient(
		briber,
		Text.format("Corruption.TookYourGold", { DisplayName = officer.DisplayName, amount = offer.amount }),
		"good"
	)
end

function CorruptionService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	StateService = registry.StateService
	PoliceService = registry.PoliceService
	InventoryService = registry.InventoryService
	ProgressExtrasService = registry.ProgressExtrasService
end

function CorruptionService:Start()
	Net.get("RequestBribeOffer").OnServerEvent:Connect(onOffer)
	Net.get("RequestBribeRespond").OnServerEvent:Connect(onRespond)
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
	end)
end

return CorruptionService
