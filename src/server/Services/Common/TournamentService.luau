--!strict
-- 0.47 H02 unranked cups GDE.Duel.Training (Equal Focus Cup) and
-- GDE.Duel.Bracket (Bracket Masters). Social047 + Duels flags; data
-- Config/Social047.Cups, rules Util/TournamentRules. Owns no save data.
-- Everything runs through DuelService: its consent (challenge, the other
-- side accepts by challenging back with the same cup), its grounds and
-- privacy / block checks (DuelService:CanChallenge) and its bouts and
-- knockouts (DuelService:Begin, death preventer at 1 HP, everyone healed).
--   RequestTournament(cupId, userId)  challenge / accept a cup match
--   A match is up to `bestOf` bouts, first to ceil(bestOf / 2) knockouts;
--   a timeout or a duelist leaving voids it (nothing recorded).
--   Equal Focus: normalized practice gear for every bout (GearService
--   :SetNormalized, the cup's loadout override, 0 plates, 100 HP / 100 MP),
--   restored when the match ends. Bracket Masters: both gear scores inside
--   one Config/Maps bracket before every bout.
--   No wager, no item, gold or XP changes and no death: nothing is lost.
--   Recognition only: the cup's title once (receipt cup:<cupId>), after
--   `distinctWins` won matches against different accounts (receipts
--   cupwin:<cupId>:<opponent>), never on a private (VIP) server.
-- Player attributes for the HUD: CupId, CupScore ("1-0", own wins first).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Config.Social047)
local Cosmetics = require(Shared.Config.Cosmetics)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local TournamentRules = require(Util.TournamentRules)

local TournamentService = {}
TournamentService.BoutGapSeconds = Social.Tournament.BoutGapSeconds

local DuelService: any
local GearService: any
local PlayerStateService: any
local CombatService: any
local InventoryService: any
local DataService: any
local ReceiptService: any
local UnlockService: any
local SocialService: any
local RaidService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)

type State = {
	match: TournamentRules.Match,
	cup: Social.Cup,
	a: Player,
	b: Player,
	done: boolean,
}

local pending: { [Player]: { target: Player, cupId: string, at: number } } = {}
local matches: { [Player]: State } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social047") and DuelService ~= nil and DuelService:IsEnabled()
end

local function privateServer(): boolean
	local ok, owner = pcall(function()
		return (game :: any).PrivateServerOwnerId
	end)
	return ok and type(owner) == "number" and owner ~= 0
end

local function normalize(player: Player, cup: Social.Cup)
	GearService:SetNormalized(player, true)
	PlayerStateService:SetLoadoutOverride(player, table.clone(cup.loadout or {}))
	CombatService:SetPlateOverride(player, cup.plates or 0)
	local _, max = PlayerStateService:GetMana(player)
	PlayerStateService:GiveMana(player, max)
end

local function restore(player: Player)
	GearService:SetNormalized(player, false)
	PlayerStateService:SetLoadoutOverride(player, nil)
	CombatService:SetPlateOverride(player, nil)
end

local function score(state: State)
	local m = state.match
	for _, pair in { { state.a, state.b }, { state.b, state.a } } do
		local me, them = pair[1], pair[2]
		me:SetAttribute("CupId", state.cup.id)
		me:SetAttribute("CupScore", `{m.wins[me.UserId] or 0}-{m.wins[them.UserId] or 0}`)
	end
end

local function grantRecognition(state: State, winner: Player)
	local data = DataService:GetData(winner)
	if not data or type(data.Receipts) ~= "table" then
		return
	end
	local cup = state.cup
	local unlockId = `Cosmetic_{cup.title}`
	local credit =
		TournamentRules.credit(state.match, cup, data.Receipts, privateServer(), data.Unlocks[unlockId] == true)
	local loser = if winner == state.a then state.b else state.a
	if credit.countWin then
		ReceiptService:Claim(
			winner,
			TournamentRules.winKey(cup.id, loser.UserId),
			Social.Tournament.ReceiptKind,
			function() end -- the recorded win itself (a distinct opponent)
		)
	end
	if credit.title then
		local title = Cosmetics[cup.title]
		ReceiptService:Claim(winner, TournamentRules.titleKey(cup.id), Social.Tournament.ReceiptKind, function()
			assert(
				UnlockService:Grant(
					winner,
					unlockId,
					Text.format("Tournament.TitleEarned", { title = title and title.displayName or cup.title })
				),
				"cup title refused"
			)
		end)
	end
end

local function finish(state: State)
	if state.done then
		return
	end
	state.done = true
	for _, p in { state.a, state.b } do
		if matches[p] == state then
			matches[p] = nil
		end
		if state.cup.normalized then
			restore(p)
		end
		p:SetAttribute("CupId", nil)
		p:SetAttribute("CupScore", nil)
	end
	local m = state.match
	local winner = if m.state == "Won" and m.winner == state.a.UserId
		then state.a
		elseif m.state == "Won" and m.winner == state.b.UserId then state.b
		else nil
	for _, p in { state.a, state.b } do
		if p.Parent == Players then
			if winner then
				Notify:FireClient(
					p,
					Text.format("Tournament.MatchWon", { name = winner.DisplayName, cup = state.cup.name }),
					"good"
				)
			else
				Notify:FireClient(p, Text.format("Tournament.MatchVoid", { cup = state.cup.name }), "info")
			end
		end
	end
	if winner then
		grantRecognition(state, winner)
	end
end

local startBout: (State) -> ()

local function onBoutEnd(state: State, winner: number?, reason: string)
	if state.done then
		return
	end
	TournamentRules.recordBout(state.match, state.cup, winner, reason)
	if state.match.state ~= "Live" then
		finish(state)
		return
	end
	score(state)
	task.delay(TournamentService.BoutGapSeconds, function()
		if not state.done then
			startBout(state)
		end
	end)
end

-- Why this pair may not fight a bout of this cup now (player text), or nil.
local function boutProblem(state: State): string?
	local a, b = state.a, state.b
	if a.Parent ~= Players or b.Parent ~= Players then
		return Text.get("Tournament.Left")
	end
	local ok, message = DuelService:CanChallenge(a, b, true)
	if not ok then
		return message or Text.get("Tournament.Left")
	end
	local why = TournamentRules.entryProblem(
		state.cup,
		{ scoreA = InventoryService:GetGearScore(a), scoreB = InventoryService:GetGearScore(b) }
	)
	return if why then Text.get(why) else nil
end

startBout = function(state: State)
	local problem = boutProblem(state)
	if problem then
		for _, p in { state.a, state.b } do
			if p.Parent == Players then
				Notify:FireClient(p, problem, "bad")
			end
		end
		state.match.state = "Void"
		finish(state)
		return
	end
	if state.cup.normalized then
		normalize(state.a, state.cup)
		normalize(state.b, state.cup)
	end
	score(state)
	local began = DuelService:Begin(state.a, state.b, function(winner: number?, reason: string)
		onBoutEnd(state, winner, reason)
	end)
	if not began then
		state.match.state = "Void"
		finish(state)
		return
	end
	for _, p in { state.a, state.b } do
		Notify:FireClient(
			p,
			Text.format("Tournament.BoutBegins", { cup = state.cup.name, bout = state.match.bouts + 1 }),
			"info"
		)
	end
end

local function startMatch(a: Player, b: Player, cup: Social.Cup)
	local state: State =
		{ match = TournamentRules.new(cup.id, a.UserId, b.UserId), cup = cup, a = a, b = b, done = false }
	matches[a], matches[b] = state, state
	if SocialService then
		SocialService:RecordMet(a, b, "Duel")
	end
	startBout(state)
end

-- Challenge or accept (tests call it directly; the remote validates first).
function TournamentService:Challenge(player: Player, cupId: string, target: Player): boolean
	local cup = Social.CupById[cupId]
	if not enabled() or not cup or target == player then
		return false
	end
	if matches[player] or matches[target] then
		Notify:FireClient(player, Text.get("Tournament.Busy"), "bad")
		return false
	end
	local theirs = pending[target]
	local answer = theirs ~= nil
		and theirs.target == player
		and theirs.cupId == cupId
		and os.clock() - theirs.at <= Social.Tournament.ChallengeSeconds
	local ok, message = DuelService:CanChallenge(player, target, answer)
	if not ok then
		if message then
			Notify:FireClient(player, message, "bad")
		end
		return false
	end
	local why = TournamentRules.entryProblem(
		cup,
		{ scoreA = InventoryService:GetGearScore(player), scoreB = InventoryService:GetGearScore(target) }
	)
	if why then
		Notify:FireClient(player, Text.get(why), "bad")
		return false
	end
	if answer then
		pending[target] = nil
		pending[player] = nil
		startMatch(target, player, cup)
	else
		pending[player] = { target = target, cupId = cupId, at = os.clock() }
		Notify:FireClient(
			target,
			Text.format("Tournament.Challenged", { DisplayName = player.DisplayName, cup = cup.name }),
			"info"
		)
		Notify:FireClient(player, Text.format("Tournament.ChallengeSent", { cup = cup.name }), "info")
	end
	return true
end

function TournamentService:IsInMatch(player: Player): boolean
	return matches[player] ~= nil
end

local function onRequest(player: Player, cupId: unknown, userId: unknown)
	if typeof(cupId) ~= "string" or #(cupId :: string) > 40 or not Social.CupById[cupId :: string] then
		return
	end
	if typeof(userId) ~= "number" or userId ~= userId or math.abs(userId :: number) > 2 ^ 53 then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	if RaidService:IsInRun(player) then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if target then
		TournamentService:Challenge(player, cupId :: string, target)
	end
end

function TournamentService:Init(registry)
	DuelService = registry.DuelService
	GearService = registry.GearService
	PlayerStateService = registry.PlayerStateService
	CombatService = registry.CombatService
	InventoryService = registry.InventoryService
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	UnlockService = registry.UnlockService
	SocialService = registry.SocialService
	RaidService = registry.RaidService
end

function TournamentService:Start()
	Net.get("RequestTournament").OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		for challenger, entry in table.clone(pending) do
			if entry.target == player then
				pending[challenger] = nil
			end
		end
		local state = matches[player]
		if state and not state.done then
			state.match.state = "Void" -- DuelService also ends the bout; never a result
			finish(state)
		end
	end)
end

return TournamentService
