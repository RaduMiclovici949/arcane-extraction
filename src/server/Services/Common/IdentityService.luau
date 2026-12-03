--!strict
-- Owner of the save's `Identity`: lineage and Arcane Path (Update 0.3 WP2).
-- Everything here is inert while the Identities feature flag is off.
--
-- Starting lineage (J01-J12 + founder exception): one uniformly random
-- Common, rolled ONCE per profile on the server, SAVED before it is shown
-- (the player attribute is set only after the save is confirmed). No roll on
-- reconnect, death or Ascension; an unconfirmed roll is never revealed, so a
-- save failure can't be used to reroll something the player has seen.
-- Path: the tutorial recommends one from the lineage family; the first
-- choice (confirm or override) is free and happens once (RequestChoosePath).
-- Later switches are WP9 (paid, mock only).
--
-- Replicated: player attributes "Lineage", "Path", "PathRecommended",
-- "PathLevel". GearService reads :GetModifiers for the stat engine.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Lineages = require(Shared.Config.Lineages)
local Paths = require(Shared.Config.Paths)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local IdentityStats = require(Shared.Util.IdentityStats)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local ActionXp = require(Util.ActionXp)

local IdentityService = {}

local DataService: any
local RaidService: any
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)
local changedCallbacks: { (Player) -> () } = {}
local revealed: { [Player]: boolean } = {}
local masteryLogs: { [Player]: ActionXp.Log } = {}

-- Tests can replace the RNG and the save timeout.
IdentityService.Random = Random.new()
IdentityService.SaveTimeout = 15

local function enabled(): boolean
	return FeatureFlags.isEnabled("Identities")
end

-- Path level from mastery XP (M5.B4: next level = 100 + 20 x level, max 50).
function IdentityService.levelOf(pathXP: number): number
	return ActionXp.pathLevel(pathXP)
end

local function fireChanged(player: Player)
	for _, callback in changedCallbacks do
		task.spawn(callback, player)
	end
end

local function replicate(player: Player, identity: any)
	player:SetAttribute("Lineage", if identity.Lineage ~= "" then identity.Lineage else nil)
	player:SetAttribute("Path", if identity.Path ~= "" then identity.Path else nil)
	player:SetAttribute("PathChosen", identity.PathChosen)
	player:SetAttribute("PathLevel", IdentityService.levelOf(identity.PathXP))
	player:SetAttribute("PathRecommended", IdentityStats.recommendedPath(identity.Lineage))
end

-- Rolls the starting lineage if this profile has none. Returns the id.
function IdentityService:EnsureLineage(player: Player): string?
	local data = DataService:GetData(player)
	if not data or not data.Identity then
		return nil
	end
	local identity = data.Identity
	if identity.Lineage == "" then
		local pool = Lineages.Commons
		identity.Lineage = pool[IdentityService.Random:NextInteger(1, #pool)]
	end
	return identity.Lineage
end

-- Load: roll if needed, save, and only then reveal.
local function onLoaded(player: Player, data: any)
	if not enabled() or not data.Identity then
		return
	end
	local identity = data.Identity
	local needsSave = identity.Lineage == ""
	IdentityService:EnsureLineage(player)
	if needsSave then
		local rolled = identity.Lineage
		local saved = DataService:SaveAndWait(player, IdentityService.SaveTimeout, function(savedData)
			return savedData.Identity ~= nil and savedData.Identity.Lineage == rolled
		end)
		-- Studio uses ProfileStore's mock store, which has no real writes to confirm
		if not saved and not RunService:IsStudio() then
			warn(`[IdentityService] lineage roll for {player.UserId} not confirmed saved; not revealed`)
			return
		end
	end
	if player.Parent ~= Players then
		return
	end
	revealed[player] = true
	replicate(player, identity)
	fireChanged(player)
end

-- Validation order: types -> rate limit -> loaded/flag -> game rules
local function onChoosePath(player: Player, pathId: unknown)
	if typeof(pathId) ~= "string" or not canRequest(player) then
		return
	end
	if not enabled() or not revealed[player] then
		return
	end
	local data = DataService:GetData(player)
	local path = Paths.ById[pathId]
	if not data or not path then
		return
	end
	local identity = data.Identity
	if identity.PathChosen then
		Notify:FireClient(player, "Your Path is already chosen.", "bad")
		return
	end
	identity.Path = path.id
	identity.PathChosen = true
	replicate(player, identity)
	fireChanged(player)
	Notify:FireClient(player, `You walk the Path of the {path.id}.`, "good")
end

-- Persistent stat modifiers of this player's identity ({} when off / none).
function IdentityService:GetModifiers(player: Player): { IdentityStats.Modifier }
	if not enabled() or not revealed[player] then
		return {}
	end
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not identity then
		return {}
	end
	return IdentityStats.modifiers(
		if identity.Lineage ~= "" then identity.Lineage else nil,
		if identity.Path ~= "" then identity.Path else nil,
		IdentityService.levelOf(identity.PathXP)
	)
end

function IdentityService:Get(player: Player): any?
	local data = DataService:GetData(player)
	return if data and revealed[player] then table.clone(data.Identity) else nil
end

function IdentityService:OnChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

function IdentityService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
end

-- M5.B4: Path mastery from matching-school action XP (Util/ActionXp.pathMatches),
-- capped at 2000 per rolling hour. Police runs and unchosen Paths gain nothing.
function IdentityService:AddPathXP(player: Player, amount: number, event: string, cast: any, now: number): number
	local data = DataService:GetData(player)
	local identity = data and data.Identity
	if not enabled() or not identity or not identity.PathChosen or RaidService:IsPolice(player) then
		return 0
	end
	local path = Paths.ById[identity.Path]
	if not path or not ActionXp.pathMatches(path, event, cast, now) then
		return 0
	end
	local log = masteryLogs[player] or {}
	masteryLogs[player] = log
	local granted = ActionXp.take(log, now, amount, ActionXp.PathHourCap, 3600)
	if granted <= 0 then
		return 0
	end
	local before = IdentityService.levelOf(identity.PathXP)
	identity.PathXP += granted
	local after = IdentityService.levelOf(identity.PathXP)
	if after ~= before and revealed[player] then
		replicate(player, identity)
		fireChanged(player)
		if ActionXp.PathMilestones[after] then
			Notify:FireClient(player, `{identity.Path} mastery {after}: milestone reached.`, "good")
		end
	end
	return granted
end

function IdentityService:Start()
	Net.get("RequestChoosePath").OnServerEvent:Connect(onChoosePath)
	DataService:OnLoaded(onLoaded)
	Players.PlayerRemoving:Connect(function(player)
		revealed[player] = nil
		masteryLogs[player] = nil
	end)
end

return IdentityService
