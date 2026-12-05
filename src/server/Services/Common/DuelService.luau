--!strict
-- Dueling Grounds (0.3 completion, WP7): friendly 1v1 outside expeditions.
-- Inert while the Duels flag is off. Practice only: no rewards, no XP, no
-- item or gold changes, nothing saved (zero practice rewards).
--   RequestDuel(userId): challenge a player within 30 studs (Tavern or
--     Neighborhood, neither in a run). The other side accepts by
--     challenging back. While a duel runs, the two may damage each other
--     (CombatService duel check) and nobody else is affected.
--   A hit that would drop a duelist to 0 knocks them out at 1 HP instead
--   (death preventer). Ends when one side is all out (everyone healed),
--   after 120 s, or when a duelist leaves the grounds / the game.
--   0.46 M11.3 team duels: RequestTeamDuel(userId) from a squad leader to
--   another squad's leader, both squads of 2 or 3 standing together; the
--   other leader accepts by challenging back. Rules: Util/TeamDuel. Practice
--   only: nothing is granted, saved or lost; loadouts are the owned ones or
--   the Practice Yard's free practice loadout (never persisted).
--   0.47 F housing (GDE.Site.<R>.HOME.10 quiet pavilion): no duel or team
--   duel starts while a side stands in a quiet zone (Util/HomeSites).
--   0.47 H02 cups (TournamentService): CanChallenge(player, target, answer)
--   is the one consent / grounds / privacy check of a 1v1 challenge, and
--   Begin(a, b, onEnd) reports each bout's authoritative result
--   (onEnd(winnerUserId?, reason): reason "defeated" = a server knockout).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local TeamDuel = require(script.Parent.Parent.Parent.Util.TeamDuel)
local HomeSites = require(script.Parent.Parent.Parent.Util.HomeSites)
local SquadPlay = require(Shared.Config.SquadPlay)

local DuelService = {}

DuelService.ChallengeRange = 30
DuelService.LeaveRange = 80
DuelService.MaxSeconds = 120

local CombatService: any
local RaidService: any
local SocialService: any
local SocialSafetyService: any -- 0.48 WP10 challenge limits (inert while Social048 is off)
local SquadService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)

local challenges: { [Player]: Player } = {} -- challenger -> target (1v1)
local teamChallenges: { [Player]: Player } = {} -- leader -> leader (team)

type Live = {
	match: TeamDuel.Match,
	players: { Player },
	center: Vector3,
	token: number,
	onEnd: ((number?, string) -> ())?,
}
local liveOf: { [Player]: Live } = {}
local tokens = 0

local function enabled(): boolean
	return FeatureFlags.isEnabled("Duels")
end

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function heal(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function names(live: Live, side: number): string
	local list = {}
	for _, player in live.players do
		if live.match.sideOf[player.UserId] == side then
			table.insert(list, player.DisplayName)
		end
	end
	return table.concat(list, " & ")
end

local function endMatch(live: Live, reason: string, winner: number?)
	if live.token == 0 then
		return
	end
	live.token = 0
	local onEnd = live.onEnd
	local text = if winner
		then Text.format(
			"Duel.WinTheDuel",
			{ names = names(live, winner), value = if #live.match.sides[winner] == 1 then "s" else "" }
		)
		else Text.format("Duel.DuelOver", { reason = reason })
	for _, player in live.players do
		if liveOf[player] == live then
			liveOf[player] = nil
			player:SetAttribute("DuelOut", nil)
			if FeatureFlags.isEnabled("Targeting048") then
				player:SetAttribute("DuelMatch", nil)
				player:SetAttribute("DuelSide", nil)
			end
			heal(player)
			if player.Parent == Players then
				Notify:FireClient(player, text, "info")
			end
		end
	end
	if onEnd then
		-- 1v1 result for the caller (cups): the winning side's only member
		local side = if winner then live.match.sides[winner] else nil
		task.spawn(onEnd, if side and #side == 1 then side[1] else nil, reason)
	end
end

-- Pure check used by CombatService: may `source` damage `victim`?
function DuelService:AreDueling(source: Player, victim: Player): boolean
	local live = liveOf[source]
	return live ~= nil and liveOf[victim] == live and TeamDuel.opponents(live.match, source.UserId, victim.UserId)
end

local function begin(sideA: { Player }, sideB: { Player }, onEnd: ((number?, string) -> ())?)
	local idsA, idsB = {}, {}
	for _, p in sideA do
		table.insert(idsA, p.UserId)
	end
	for _, p in sideB do
		table.insert(idsB, p.UserId)
	end
	tokens += 1
	local players = table.clone(sideA)
	for _, p in sideB do
		table.insert(players, p)
	end
	local center = Vector3.zero
	for _, p in players do
		local root = rootOf(p)
		center += if root then root.Position else Vector3.zero
	end
	local live: Live = {
		match = TeamDuel.new(idsA, idsB),
		players = players,
		center = center / #players,
		token = tokens,
		onEnd = onEnd,
	}
	for _, p in players do
		liveOf[p] = live
		heal(p)
		if FeatureFlags.isEnabled("Targeting048") then
			-- 0.48 targeting: who your duel opponents are (soft targeting
			-- offers them; CombatService still decides through AreDueling)
			p:SetAttribute("DuelMatch", live.token)
			p:SetAttribute("DuelSide", live.match.sideOf[p.UserId])
		end
	end
	local label = `{#sideA}v{#sideB}`
	for _, p in players do
		Notify:FireClient(
			p,
			Text.format("Duel.DuelVsBegin", { label = label, names = names(live, 1), names2 = names(live, 2) }),
			"good"
		)
	end
	local token = live.token
	task.delay(DuelService.MaxSeconds, function()
		if live.token == token then
			endMatch(live, "time is up")
		end
	end)
end

-- 0.46 FD46-06: the duel instructor's sparring list starts a duel between two
-- wizards it has already placed on the grounds. Same rules as a mutual
-- challenge (Tavern or Neighborhood, neither in a run, nobody already dueling).
function DuelService:Begin(a: Player, b: Player, onEnd: ((number?, string) -> ())?): boolean
	if not enabled() or a == b or liveOf[a] or liveOf[b] then
		return false
	end
	local kind = PlaceInfo.kind()
	if (kind ~= "Tavern" and kind ~= "Neighborhood") or RaidService:IsInRun(a) or RaidService:IsInRun(b) then
		return false
	end
	challenges[a], challenges[b] = nil, nil
	begin({ a }, { b }, onEnd)
	return true
end

function DuelService:IsEnabled(): boolean
	return enabled()
end

local function onGrounds(): boolean
	local kind = PlaceInfo.kind()
	return kind == "Tavern" or kind == "Neighborhood"
end

-- May `player` challenge `target` to a 1v1 now? (grounds, nobody dueling or
-- in a run, in range, no quiet zone, the target's duel privacy and blocks).
-- `answer` = this answers the target's own challenge (the privacy / block
-- check is then skipped, as before: the target asked). Returns (ok,
-- message?) where message is player text.
function DuelService:CanChallenge(player: Player, target: Player, answer: boolean): (boolean, string?)
	if not enabled() or not onGrounds() or target == player or liveOf[player] or liveOf[target] then
		return false, nil
	end
	if RaidService:IsInRun(player) or RaidService:IsInRun(target) then
		return false, nil
	end
	local a, b = rootOf(player), rootOf(target)
	if not a or not b or (a.Position - b.Position).Magnitude > DuelService.ChallengeRange then
		return false, Text.get("Duel.StandCloserToChallenge")
	end
	if HomeSites.inQuietZone(a.Position) or HomeSites.inQuietZone(b.Position) then
		return false, Text.get("Duel.QuietPavilion")
	end
	-- 0.46 FD42.55.d / QOL.59: duel privacy and blocks (an answer to a
	-- challenge you received is always allowed)
	if not answer and SocialService and not SocialService:Allows(player, target, "Duels") then
		return false, Text.format("Duel.IsntTakingDuelChallenges", { DisplayName = target.DisplayName })
	end
	return true, nil
end

local function onDuel(player: Player, userId: unknown)
	if typeof(userId) ~= "number" or userId ~= userId or not canRequest(player) or not enabled() then
		return
	end
	if not onGrounds() then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if not target then
		return
	end
	local ok, message = DuelService:CanChallenge(player, target, challenges[target] == player)
	if not ok then
		if message then
			Notify:FireClient(player, message, "bad")
		end
		return
	end
	if challenges[target] == player then
		challenges[target] = nil
		if SocialService then
			SocialService:RecordMet(player, target, "Duel")
		end
		begin({ player }, { target })
	else
		-- 0.48 WP10 PX07-35: repeated challenges to the same player wait (Social048)
		if SocialSafetyService and not SocialSafetyService:Ask(player, target, "Duel") then
			return
		end
		challenges[player] = target
		Notify:FireClient(target, Text.format("Duel.ChallengesYouToA", { DisplayName = player.DisplayName }), "info")
		Notify:FireClient(player, Text.get("Duel.ChallengeSent"), "info")
	end
end

-- The squad standing with its leader on the grounds, or why not.
local function squadOf(leader: Player): ({ Player }?, string?)
	if not SquadService or not SquadService:IsLeader(leader) then
		return nil, "only a squad leader can start a team duel"
	end
	local members = SquadService:GetMembers(leader)
	if not members or #members < 2 then
		return nil, "team duels need a squad of 2 or 3"
	end
	local root = rootOf(leader)
	for _, member in members do
		local memberRoot = rootOf(member)
		if
			member.Parent ~= Players
			or not root
			or not memberRoot
			or (root.Position - memberRoot.Position).Magnitude > DuelService.ChallengeRange * 2
			or liveOf[member]
			or RaidService:IsInRun(member)
		then
			return nil, "your whole squad must stand together on the grounds"
		end
	end
	return members, nil
end

local function onTeamDuel(player: Player, userId: unknown)
	if typeof(userId) ~= "number" or userId ~= userId or not canRequest(player) or not enabled() or not onGrounds() then
		return
	end
	local target = Players:GetPlayerByUserId(userId :: number)
	if not target or target == player then
		return
	end
	local mine, why = squadOf(player)
	if not mine then
		Notify:FireClient(player, Text.format("Duel.CantTeamDuel", { why = why }), "bad")
		return
	end
	local leaderRoot = rootOf(player)
	if leaderRoot and HomeSites.inQuietZone(leaderRoot.Position) then
		Notify:FireClient(player, Text.get("Duel.QuietPavilion"), "bad")
		return
	end
	local theirs, theirWhy = squadOf(target)
	if not theirs then
		Notify:FireClient(
			player,
			Text.format("Duel.CantTeamDuelS", { DisplayName = target.DisplayName, theirWhy = theirWhy }),
			"bad"
		)
		return
	end
	local idsA, idsB = {}, {}
	for _, p in mine do
		table.insert(idsA, p.UserId)
	end
	for _, p in theirs do
		table.insert(idsB, p.UserId)
	end
	local ok, invalid = TeamDuel.valid(idsA, idsB, SquadPlay.TeamDuelSizes)
	if not ok then
		Notify:FireClient(player, Text.format("Duel.CantTeamDuel2", { invalid = invalid }), "bad")
		return
	end
	local a, b = rootOf(player), rootOf(target)
	if not a or not b or (a.Position - b.Position).Magnitude > DuelService.ChallengeRange then
		Notify:FireClient(player, Text.get("Duel.StandCloserToChallenge"), "bad")
		return
	end
	-- privacy and blocks for every pair (an answer is always allowed)
	if teamChallenges[target] ~= player and SocialService then
		for _, opponent in theirs do
			if not SocialService:Allows(player, opponent, "Duels") then
				Notify:FireClient(
					player,
					Text.format("Duel.IsntTakingDuelChallenges", { DisplayName = opponent.DisplayName }),
					"bad"
				)
				return
			end
		end
	end
	if teamChallenges[target] == player then
		teamChallenges[target] = nil
		begin(theirs, mine)
	else
		teamChallenges[player] = target
		for _, p in theirs do
			Notify:FireClient(
				p,
				Text.format(
					"Duel.SSquadChallengesYours",
					{ DisplayName = player.DisplayName, mineCount = #mine, theirsCount = #theirs }
				),
				"info"
			)
		end
		Notify:FireClient(player, Text.get("Duel.TeamChallengeSent"), "info")
	end
end

function DuelService:Init(registry)
	CombatService = registry.CombatService
	RaidService = registry.RaidService
	SocialService = registry.SocialService
	SocialSafetyService = registry.SocialSafetyService
	SquadService = registry.SquadService
end

function DuelService:Start()
	Net.get("RequestDuel").OnServerEvent:Connect(onDuel)
	Net.get("RequestTeamDuel").OnServerEvent:Connect(onTeamDuel)
	CombatService:SetDuelCheck(function(source: Player, victim: Player): boolean
		return enabled() and DuelService:AreDueling(source, victim)
	end)
	CombatService:AddDeathPreventer(function(humanoid: Humanoid): number?
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		local live = player and liveOf[player]
		if player and live then
			local winner = TeamDuel.knockOut(live.match, player.UserId)
			if winner then
				task.defer(endMatch, live, "defeated", winner)
			else
				player:SetAttribute("DuelOut", true)
				for _, p in live.players do
					Notify:FireClient(p, Text.format("Duel.IsOutOfThe", { DisplayName = player.DisplayName }), "info")
				end
			end
			return 1
		end
		return nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local seen: { [Live]: boolean } = {}
			for _, live in table.clone(liveOf) do
				if not seen[live] then
					seen[live] = true
					for _, p in live.players do
						local root = rootOf(p)
						if
							liveOf[p] == live
							and not live.match.out[p.UserId]
							and (not root or (root.Position - live.center).Magnitude > DuelService.LeaveRange)
						then
							local winner = TeamDuel.leave(live.match, p.UserId)
							p:SetAttribute("DuelOut", true)
							if winner then
								endMatch(live, "a duelist left the grounds", winner)
								break
							end
						end
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		challenges[player] = nil
		teamChallenges[player] = nil
		local live = liveOf[player]
		if live then
			local winner = TeamDuel.leave(live.match, player.UserId)
			liveOf[player] = nil
			if winner or #live.players <= 2 then
				endMatch(live, "a duelist left", winner)
			end
		end
	end)
end

return DuelService
