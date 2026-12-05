--!strict
-- Downed, revive, finish, surrender and arrest (0.3 completion, WP5 rules).
-- Inert while the Downed flag is off (then a lethal hit kills, as in 0.25).
--
-- A lethal hit on a Red player or an officer in a run DOWNS them instead
-- (CombatService death preventer; Phoenix effects run first): 1 HP, the
-- "Downed" status (crawl, no cast, no loot), bleedout after
-- Expedition.BleedoutSeconds. Any further lethal damage finishes them (normal
-- death). While downed:
--   * Revive (hold ReviveHoldSeconds, interruptible by releasing): anyone in
--     the run but the target. CrimePolicy decides: a Ghost reviving a
--     criminal turns Red (knowingly assisting). Revived at 25% health.
--   * Arrest (hold ArrestHoldSeconds): officers with authority on Red
--     targets only -> RaidService:Arrest (brought items kept, loot and coins
--     confiscated), arrest credit + bounty (LawRules: repeat pairs pay 0).
-- RequestSurrender: a Red player who hasn't been hit for 5 s goes down
-- voluntarily without bleeding out; released after SurrenderSeconds.
-- 0.46 GC.B.22: surrendering is a visible Config/Watch.SurrenderHoldSeconds
-- channel ("SurrenderEndsAt"/"SurrenderDuration") that needs an on-duty
-- officer within SurrenderRange; moving, being hit or the officer leaving
-- cancels it. No instant self-exit.
-- 0.46 GC.B.25: "Finish" (hold Watch.FinishHoldSeconds): a Red wizard may
-- finish a hostile downed player (WatchRules.canFinish). Other player damage
-- can no longer finish a downed player; creatures and bleedout still can.
-- One terminal outcome only: bleedout, finish, arrest and extraction all end
-- the same run once (RaidService refuses a second ending).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Expedition = require(Shared.Config.Expedition)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local ItemRules = require(Shared.Util.ItemRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local StableIds = require(Shared.Util.StableIds)
local Util = script.Parent.Parent.Parent.Util
local CrimePolicy = require(Util.CrimePolicy)
local LawRules = require(Util.LawRules)
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)
local WatchRules = require(Util.WatchRules)
local Watch = require(Shared.Config.Watch)
local MovementGuard = require(Util.MovementGuard)

local DownedService = {}
DownedService.OptionalDependencies = { "WantedService", "SquadService" }

local CombatService: any
local StatusService: any
local StateService: any
local RaidService: any
local WantedService: any
local DataService: any
local SquadService: any
type Surrendering = { token: number, from: Vector3, startedAt: number, hit: boolean }
local surrendering: { [Player]: Surrendering } = {}

local Notify = Net.get("Notify")
local canSurrender = RateLimit.new(2)

type Entry = { token: number, surrendered: boolean, prompts: { ProximityPrompt } }
local downed: { [Player]: Entry } = {}
local counter = 0
local revivedCallbacks: { (Player, Player) -> () } = {}

-- 0.48 WP10 (read-only hook, no behaviour change): callback(target, reviver)
-- after a completed revive (the real fact Social048 recognises).
function DownedService:OnRevived(callback: (Player, Player) -> ())
	table.insert(revivedCallbacks, callback)
end

local function enabled(): boolean
	return FeatureFlags.isEnabled("Downed")
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function stateOf(player: Player): string
	if StateService:IsPolice(player) then
		return "Police"
	elseif StateService:IsRed(player) then
		return "Red"
	end
	return "Ghost"
end

local function clear(player: Player)
	local entry = downed[player]
	if not entry then
		return
	end
	downed[player] = nil
	for _, prompt in entry.prompts do
		prompt:Destroy()
	end
	player:SetAttribute("Downed", nil)
	player:SetAttribute("BleedoutAt", nil)
	player:SetAttribute("Surrendered", nil)
	local humanoid = humanoidOf(player)
	if humanoid then
		StatusService:Remove(humanoid, "Downed")
	end
end

function DownedService:IsDowned(player: Player): boolean
	return downed[player] ~= nil
end

local function revive(target: Player, reviver: Player)
	if not downed[target] or reviver == target or downed[reviver] or not RaidService:IsInRun(reviver) then
		return
	end
	local verdict = CrimePolicy.classify("RevivePlayer", {
		actorState = stateOf(reviver),
		targetState = stateOf(target),
		targetDowned = true,
	})
	if not verdict.allowed then
		Notify:FireClient(reviver, Text.format("Downed.CantRevive", { reason = verdict.reason }), "bad")
		return
	end
	if verdict.crime then
		StateService:MakeRed(reviver, "helped a criminal")
	end
	local humanoid = humanoidOf(target)
	clear(target)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.max(humanoid.Health, humanoid.MaxHealth * Expedition.ReviveHealthFraction)
	end
	Notify:FireClient(target, Text.format("Downed.RevivedYou", { DisplayName = reviver.DisplayName }), "good")
	for _, callback in revivedCallbacks do
		task.spawn(callback, target, reviver)
	end
end

-- Repeat-pair history lives in the officer's save (0.45 AE-SEC-004), so the
-- suppression survives server restarts and moves with the officer between
-- servers. It's written in the same frame as the carried bounty gold, so one
-- save carries both. No loaded save = no bounty (never pay unrecorded).
local function payableBounty(officer: Player, target: Player, wantedLevel: number): number
	local data: any = DataService:GetData(officer)
	if not data then
		return 0
	end
	data.Law = data.Law or { BountyPairs = {} }
	local history = data.Law.BountyPairs
	local now = os.time()
	LawRules.trimBountyHistory(history, now)
	return LawRules.bounty(officer.UserId, target.UserId, wantedLevel, now, history)
end

local function arrest(target: Player, officer: Player)
	if not downed[target] or officer == target then
		return
	end
	local verdict = CrimePolicy.classify("Arrest", {
		actorState = stateOf(officer),
		targetState = stateOf(target),
		targetDowned = true,
	})
	if not verdict.allowed then
		Notify:FireClient(officer, Text.format("Downed.CantArrest", { reason = verdict.reason }), "bad")
		return
	end
	local wantedLevel = if WantedService then WantedService:GetLevel(target) else 1
	clear(target)
	local summary = RaidService:Arrest(target, `arrested by {officer.DisplayName}`)
	if summary then
		RaidService:AddArrest(officer)
		-- FB.17: 30% of the seized value (coins + items' merchant value), tier cap
		local seized = summary.gold or 0
		for _, item in summary.items do
			seized += ItemRules.sellPrice(item :: any) or 0
		end
		local region = Regions.ById[StableIds.region(PlaceInfo.mapId() or "Map1") or "H"]
		local bounty = if payableBounty(officer, target, math.max(1, wantedLevel)) > 0
			then LawRules.arrestBounty(seized, if region then region.tier else 1)
			else 0
		if bounty > 0 then
			RaidService:AddCarriedGold(officer, bounty)
		end
		Notify:FireClient(
			officer,
			Text.format("Downed.ArrestMade", { value = if bounty > 0 then ` Bounty +{bounty} gold.` else "" }),
			"good"
		)
	end
end

local function down(player: Player, surrendered: boolean)
	local humanoid = humanoidOf(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or downed[player] then
		return
	end
	counter += 1
	local token = counter
	local seconds = if surrendered then Expedition.SurrenderSeconds else Expedition.BleedoutSeconds
	local entry: Entry = { token = token, surrendered = surrendered, prompts = {} }
	downed[player] = entry
	StatusService:Apply(humanoid, "Downed", { duration = seconds + 1 })
	player:SetAttribute("Downed", true)
	player:SetAttribute("Surrendered", surrendered or nil)
	player:SetAttribute("BleedoutAt", if surrendered then nil else os.time() + seconds)

	local reviveP = Prompts.create(root, {
		actionText = "Revive",
		objectText = player.DisplayName,
		holdDuration = Expedition.ReviveHoldSeconds,
		maxDistance = 10,
	})
	Prompts.onTriggered(reviveP, function(reviver: Player)
		revive(player, reviver)
	end)
	local arrestP = Prompts.create(root, {
		actionText = "Arrest",
		objectText = player.DisplayName,
		holdDuration = Expedition.ArrestHoldSeconds,
		maxDistance = 10,
	})
	Prompts.onTriggered(arrestP, function(officer: Player)
		arrest(player, officer)
	end)
	-- 0.46 GC.B.25: a Red wizard may finish a hostile downed player
	local finishP = Prompts.create(root, {
		actionText = "Finish",
		objectText = player.DisplayName,
		holdDuration = Watch.FinishHoldSeconds,
		maxDistance = 8,
	})
	Prompts.onTriggered(finishP, function(finisher: Player)
		local target = humanoidOf(player)
		if not downed[player] or finisher == player or not target or not RaidService:IsInRun(finisher) then
			return
		end
		local squad = SquadService ~= nil
			and SquadService:GetSquadId(finisher) ~= nil
			and SquadService:GetSquadId(finisher) == SquadService:GetSquadId(player)
		if not WatchRules.canFinish(stateOf(finisher), stateOf(player), squad) then
			Notify:FireClient(finisher, Text.get("Downed.OnlyARedWizard"), "bad")
			return
		end
		CombatService:ApplyDamage(target, { amount = target.MaxHealth * 10, source = finisher, finish = true })
	end)
	entry.prompts = { reviveP, arrestP, finishP }
	if surrendered then
		reviveP.Enabled = false -- a surrender is a choice, not an injury
	end

	task.delay(seconds, function()
		local current = downed[player]
		if not current or current.token ~= token then
			return
		end
		if current.surrendered then
			clear(player) -- nobody came: free to go (still Red)
			Notify:FireClient(player, Text.get("Downed.NoOfficerCameYoure"), "info")
		else
			local h = humanoidOf(player)
			clear(player)
			if h and h.Health > 0 then
				h.Health = 0 -- bled out: normal death (DeathService)
			end
		end
	end)
	Notify:FireClient(
		player,
		if surrendered then Text.get("Downed.YouSurrenderedTheWatch") else Text.get("Downed.YoureDownWaitFor"),
		"bad"
	)
end

local function rootPosition(player: Player): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

-- 0.46 GC.B.22: an on-duty officer (with authority) close enough to accept.
local function officerNear(player: Player): boolean
	local here = rootPosition(player)
	if not here then
		return false
	end
	for _, other in Players:GetPlayers() do
		local there = other ~= player and StateService:IsPolice(other) and rootPosition(other)
		if there and (there - here).Magnitude <= Watch.SurrenderRange then
			return true
		end
	end
	return false
end

local function stopSurrendering(player: Player)
	surrendering[player] = nil
	player:SetAttribute("SurrenderEndsAt", nil)
	player:SetAttribute("SurrenderDuration", nil)
end

local function onSurrender(player: Player)
	if not enabled() or not canSurrender(player) or downed[player] or surrendering[player] then
		return
	end
	local quiet = os.clock() - CombatService:GetLastDamagedAt(player)
	local verdict = CrimePolicy.classify("Surrender", { actorState = stateOf(player), secondsSinceDamage = quiet })
	if not verdict.allowed then
		Notify:FireClient(player, Text.format("Downed.CantSurrender", { reason = verdict.reason }), "bad")
		return
	end
	local from = MovementGuard.verifiedPosition(player) or rootPosition(player)
	if not from or not officerNear(player) then
		Notify:FireClient(player, Text.get("Downed.CantSurrenderNoWatch"), "bad")
		return
	end
	counter += 1
	local entry: Surrendering = { token = counter, from = from, startedAt = os.clock(), hit = false }
	surrendering[player] = entry
	player:SetAttribute("SurrenderEndsAt", workspace:GetServerTimeNow() + Watch.SurrenderHoldSeconds)
	player:SetAttribute("SurrenderDuration", Watch.SurrenderHoldSeconds)
	Notify:FireClient(player, Text.get("Downed.SurrenderingStayStillWith"), "info")
	task.delay(Watch.SurrenderHoldSeconds, function()
		if surrendering[player] ~= entry then
			return
		end
		stopSurrendering(player)
		local now = rootPosition(player)
		local moved = if now
			then (Vector3.new(now.X, 0, now.Z) - Vector3.new(from.X, 0, from.Z)).Magnitude
			else math.huge
		if
			not RaidService:IsInRun(player)
			or not StateService:IsRed(player)
			or downed[player]
			or not WatchRules.surrenderHolds(os.clock() - entry.startedAt, moved, officerNear(player), entry.hit)
		then
			Notify:FireClient(player, Text.get("Downed.SurrenderCancelled"), "bad")
			return
		end
		down(player, true)
	end)
end

function DownedService:Init(registry)
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	StateService = registry.StateService
	RaidService = registry.RaidService
	WantedService = registry.WantedService
	DataService = registry.DataService
	SquadService = registry.SquadService
end

function DownedService:Start()
	Net.get("RequestSurrender").OnServerEvent:Connect(onSurrender)
	CombatService:OnDamaged(function(humanoid: Humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local entry = player and surrendering[player]
		if player and entry then
			entry.hit = true -- GC.B.22: being hit cancels a surrender
			stopSurrendering(player)
			Notify:FireClient(player, Text.get("Downed.SurrenderInterruptedYouWere"), "bad")
		end
	end)
	CombatService:AddDeathPreventer(function(humanoid: Humanoid, info: any): number?
		if not enabled() then
			return nil
		end
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and downed[player] and info and info.source and not info.finish then
			return 1 -- GC.B.25: other players finish a downed wizard only through "Finish"
		end
		if not player or downed[player] or not RaidService:IsInRun(player) then
			return nil -- already down: this hit finishes them
		end
		if not (StateService:IsRed(player) or StateService:IsPolice(player)) then
			return nil
		end
		task.defer(down, player, false)
		return 1
	end)
	RaidService:OnRunEnded(function(player: Player)
		clear(player)
		stopSurrendering(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		surrendering[player] = nil
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			clear(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			clear(player)
		end)
	end
end

return DownedService
