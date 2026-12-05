--!strict
-- 0.48 WP10 no-chat squad cues and cooperative recognition (Social048;
-- docs/audits/0.48/SOCIAL.md). Owns only session memory (nothing saved,
-- nothing granted). Every message is a fact the server already decided:
--   * PX07-06 / 07 / 32 preset cues: RequestSquadCue(key) with a key from
--     Config/Social048.Cues (no user text). Sender and each receiver must be
--     allowed to chat by Roblox (SocialSafetyService:CanUsePresetWords) and
--     not blocked either way. Squad mates only. -> SquadCue{ kind = "Cue" }.
--   * PX07-06 roster: on an expedition the client learns who its squad mates
--     are (SquadCue{ kind = "Roster" }); their Downed / ExtractEndsAt
--     attributes (already public) drive the ally markers on the client.
--   * PX07-10 regrouping: a mate's run end (extracted / defeated / arrested /
--     returned) or disconnect is told to the mates still here, with where to
--     meet again. -> SquadCue{ kind = "Status" }.
--   * PX07-08 / 23 assistance: an effective heal (CombatService:OnHealed), a
--     completed revive (DownedService:OnRevived), a shield that absorbed real
--     hostile damage (SpellService:OnMeaningfulUse "shield"), recognised by
--     SocialRules048.assist; the run's support total is told at run end.
--   * PX03-092 cooperative celebration: two or more squad mates beat an
--     encounter (EncounterService:OnSucceeded) or extract together; one
--     celebration per player per minute (PX07-19).
--   * PX03-091 shared discovery: squad mates nearby hear that a discovery was
--     made, never which one or where (AchievementService:OnDiscovered).
--   * PX07-17 puzzle roles: a squad mate's fixture use near you is shown at
--     the fixture (FixtureService:OnUsed); who can work a fixture is shown by
--     the client from the public Loadout attributes (SocialRules048.fixtureRoles).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local SquadCueService = {}
SquadCueService.OptionalDependencies = {
	"DownedService",
	"EncounterService",
	"FixtureService",
	"AchievementService",
	"SpellService",
	"CommsService",
}

SquadCueService.now = os.clock

local SquadService: any
local RaidService: any
local CombatService: any
local SocialSafetyService: any
local CommsService: any
local registryRef: any

local Notify = Net.get("Notify")
local Cue = Net.get("SquadCue")
local canCue = RateLimit.new(Config.CueCooldown)

local ledger: SocialRules.AssistLedger = {}
local support: { [Player]: SocialRules.Support } = {}
local celebrated: { [number]: number } = {}
local extracted: { [string]: { users: { number }, at: number } } = {}
local runSquad: { [Player]: string } = {} -- map: the run's SquadId, kept after the run ends
local ended: { [Player]: boolean } = {} -- the run already ended (its status was told)

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social048")
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Squad mates in this server (map: same saved run squad; hubs: the squad).
function SquadCueService.mates(player: Player): { Player }
	if PlaceInfo.kind() == "Map" then
		local squadId = runSquad[player]
		if not squadId then
			return SquadService:GetSquadmatesHere(player)
		end
		local out = {}
		for other, id in runSquad do
			if other ~= player and id == squadId and other.Parent ~= nil then
				table.insert(out, other)
			end
		end
		table.sort(out, function(a: Player, b: Player)
			return a.UserId < b.UserId
		end)
		return out
	end
	local out = {}
	for _, member in SquadService:GetMembers(player) or {} do
		if member ~= player then
			table.insert(out, member)
		end
	end
	return out
end

local function blocked(a: Player, b: Player): boolean
	return CommsService ~= nil and CommsService:Blocks(a.UserId, b.UserId)
end

local function nearby(player: Player, mates: { Player }, range: number): { Player }
	local origin = rootOf(player)
	local list = {}
	for _, mate in mates do
		local root = rootOf(mate)
		table.insert(list, {
			userId = mate.UserId,
			distance = if origin and root then (origin.Position - root.Position).Magnitude else nil,
		})
	end
	local out = {}
	for _, id in SocialRules.reactRecipients(list, range) do
		local mate = Players:GetPlayerByUserId(id)
		if mate and not blocked(player, mate) then
			table.insert(out, mate)
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Preset cues
---------------------------------------------------------------------------

local function onCue(player: Player, key: unknown)
	if typeof(key) ~= "string" or not Config.CueByKey[key :: string] then
		return
	end
	if not canCue(player) or not enabled() then
		return
	end
	if not SocialSafetyService:CanUsePresetWords(player) then
		Notify:FireClient(player, Text.get("Social.Cue.NoChat"), "info", { priority = "action", key = "social:cue" })
		return
	end
	local mates = SquadCueService.mates(player)
	if #mates == 0 then
		Notify:FireClient(player, Text.get("Social.Cue.NoSquad"), "info", { priority = "action", key = "social:cue" })
		return
	end
	local root = rootOf(player)
	local sent = 0
	for _, mate in mates do
		if not blocked(player, mate) and SocialSafetyService:CanUsePresetWords(mate) then
			Cue:FireClient(mate, {
				kind = "Cue",
				from = player.UserId,
				name = player.DisplayName,
				key = key,
				at = if root then root.Position else nil,
			})
			sent += 1
		end
	end
	Cue:FireClient(player, { kind = "Sent", key = key, count = sent })
end

---------------------------------------------------------------------------
-- Roster, status, regrouping (map)
---------------------------------------------------------------------------

local function sendRoster(player: Player)
	local ids = {}
	for _, mate in SquadCueService.mates(player) do
		table.insert(ids, mate.UserId)
	end
	Cue:FireClient(player, { kind = "Roster", mates = ids })
end

local function tellMates(player: Player, status: string)
	for _, mate in SquadCueService.mates(player) do
		if not blocked(player, mate) then
			Cue:FireClient(mate, { kind = "Status", from = player.UserId, name = player.DisplayName, status = status })
			Notify:FireClient(
				mate,
				Text.format(`Social.Status.{status}`, { DisplayName = player.DisplayName }),
				"info",
				{ priority = "info", key = `social:status:{player.UserId}` }
			)
		end
	end
end

---------------------------------------------------------------------------
-- Assistance and celebration
---------------------------------------------------------------------------

-- A real assistance fact (exposed for tests and owner hooks).
function SquadCueService:Assist(helper: Player, ally: Player, kind: string, amount: number)
	if not enabled() or helper == ally then
		return
	end
	local tally = support[helper]
	if not tally then
		tally = SocialRules.newSupport()
		support[helper] = tally
	end
	SocialRules.addSupport(tally, kind, amount)
	if
		not SocialRules.assist(ledger, helper.UserId, ally.UserId, kind, amount, SquadCueService.now(), Config.Assist)
	then
		return
	end
	local meta = { priority = "info", key = `social:assist:{ally.UserId}` }
	Notify:FireClient(helper, Text.format(`Social.Assist.{kind}`, { DisplayName = ally.DisplayName }), "good", meta)
	if not blocked(helper, ally) then
		Notify:FireClient(
			ally,
			Text.format(`Social.Assist.Thanks{kind}`, { DisplayName = helper.DisplayName }),
			"good",
			{ priority = "info", key = `social:thanks:{helper.UserId}` }
		)
	end
end

-- Celebrates a shared victory for `group` (players here), rate-limited.
function SquadCueService:Celebrate(group: { Player }, reason: string)
	if not enabled() then
		return
	end
	local ids = {}
	for _, player in group do
		table.insert(ids, player.UserId)
	end
	for _, id in SocialRules.celebrate(celebrated, ids, SquadCueService.now(), Config.CelebrateCooldown) do
		local player = Players:GetPlayerByUserId(id)
		if player then
			Notify:FireClient(
				player,
				Text.get(`Social.Celebrate.{reason}`),
				"good",
				{ priority = "info", key = "social:celebrate" }
			)
			Cue:FireClient(player, { kind = "Celebrate", reason = reason })
		end
	end
end

-- Groups `userIds` here by their run squad; groups of two or more celebrate.
local function celebrateSquads(userIds: { number }, reason: string)
	local groups: { [string]: { Player } } = {}
	for _, id in userIds do
		local player = Players:GetPlayerByUserId(id)
		local run = player and RaidService:GetRun(player)
		local squadId = run and run.SquadId
		if player and squadId then
			groups[squadId] = groups[squadId] or {}
			table.insert(groups[squadId], player)
		end
	end
	for _, group in groups do
		if #group >= 2 then
			SquadCueService:Celebrate(group, reason)
		end
	end
end

local function onRunEnded(player: Player, summary: any)
	if not enabled() then
		support[player] = nil
		return
	end
	ended[player] = true
	local outcome = type(summary) == "table" and summary.outcome or "Returned"
	tellMates(player, if outcome == "Died" then "Defeated" else tostring(outcome))
	local tally = support[player]
	support[player] = nil
	local line = tally and SocialRules.supportLine(tally)
	if line then
		Notify:FireClient(
			player,
			Text.format(line.key, line.args or {}),
			"good",
			{ priority = "info", key = "social:support" }
		)
	end
	local squadId = runSquad[player]
	if outcome == "Extracted" and type(squadId) == "string" then
		local now = SquadCueService.now()
		local entry = extracted[squadId]
		if not entry or now - entry.at > Config.CelebrateCooldown then
			local fresh = { users = {}, at = now }
			extracted[squadId] = fresh
			entry = fresh
		end
		table.insert(entry.users, player.UserId)
		if #entry.users >= 2 then
			local group = {}
			for _, id in entry.users do
				local member = Players:GetPlayerByUserId(id)
				if member then
					table.insert(group, member)
				end
			end
			SquadCueService:Celebrate(group, "Extract")
		end
	end
end

function SquadCueService:Init(registry)
	registryRef = registry
	SquadService = registry.SquadService
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	SocialSafetyService = registry.SocialSafetyService
	CommsService = registry.CommsService
end

function SquadCueService:Start()
	Net.get("RequestSquadCue").OnServerEvent:Connect(onCue)
	RaidService:OnRunStarted(function(player: Player)
		local run = RaidService:GetRun(player)
		if run and type(run.SquadId) == "string" then
			runSquad[player] = run.SquadId
		else
			runSquad[player] = nil
		end
		ended[player] = nil
		if enabled() then
			sendRoster(player)
			for _, mate in SquadCueService.mates(player) do
				sendRoster(mate)
			end
		end
	end)
	RaidService:OnRunEnded(onRunEnded)
	Players.PlayerRemoving:Connect(function(player)
		if enabled() and runSquad[player] and not ended[player] then
			tellMates(player, "Disconnected")
		end
		ended[player] = nil
		support[player] = nil
		celebrated[player.UserId] = nil
		runSquad[player] = nil
	end)
	CombatService:OnHealed(function(humanoid: Humanoid, healer: Player, amount: number)
		local ally = Players:GetPlayerFromCharacter(humanoid.Parent)
		if ally then
			SquadCueService:Assist(healer, ally, "Heal", amount)
		end
	end)
	local Downed = registryRef.DownedService
	if Downed then
		Downed:OnRevived(function(target: Player, reviver: Player)
			SquadCueService:Assist(reviver, target, "Revive", 1)
		end)
	end
	local Spell = registryRef.SpellService
	if Spell then
		Spell:OnMeaningfulUse(function(caster: Player, _spellId: string, kind: string, at: Vector3?)
			if kind ~= "shield" or not at or not enabled() then
				return
			end
			local best: Player?, bestDistance = nil, Config.Assist.ShieldReach
			for _, other in Players:GetPlayers() do
				local root = rootOf(other)
				local distance = root and (root.Position - at).Magnitude
				if distance and distance <= bestDistance then
					best, bestDistance = other, distance
				end
			end
			if best and best ~= caster then
				SquadCueService:Assist(caster, best, "Shield", 1)
			end
		end)
	end
	local Encounter = registryRef.EncounterService
	if Encounter then
		Encounter:OnSucceeded(function(userIds: { number }, _encounterId: string)
			celebrateSquads(userIds, "Victory")
		end)
	end
	local Achievement = registryRef.AchievementService
	if Achievement then
		Achievement:OnDiscovered(function(player: Player, _id: string)
			if not enabled() then
				return
			end
			for _, mate in nearby(player, SquadCueService.mates(player), Config.ReactRange) do
				Notify:FireClient(
					mate,
					Text.format("Social.React.Discovery", { DisplayName = player.DisplayName }),
					"info",
					{ priority = "ambient", key = `social:discovery:{player.UserId}` }
				)
			end
		end)
	end
	local Fixture = registryRef.FixtureService
	if Fixture then
		Fixture:OnUsed(function(player: Player, kind: string, part: BasePart)
			if not enabled() then
				return
			end
			for _, mate in nearby(player, SquadCueService.mates(player), Config.ReactRange) do
				Cue:FireClient(mate, {
					kind = "Fixture",
					from = player.UserId,
					name = player.DisplayName,
					fixture = kind,
					at = part.Position,
				})
			end
		end)
	end
end

return SquadCueService
