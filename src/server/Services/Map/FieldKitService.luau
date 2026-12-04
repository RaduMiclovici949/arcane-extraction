--!strict
-- 0.47 E closure (OB-E-15 / OB-D-02): the field kit consumables
-- (Config/FieldKit047, FieldKit047 flag). ConsumableService keeps the bag,
-- the cast bar and the remote; it hands these effects here:
--   NaturalWard    : Warmth Elixirs. A ColdWard / WeatherWard buff status
--                    (StatusService) that NaturalHazardService reads to cut
--                    the damage of natural hazards of that class.
--   NaturalCleanse : Clarity Teas. NaturalHazardService:Cleanse ends one
--                    natural debuff instance on the drinker; nothing to
--                    cleanse = blocked, the tea is not used up.
--   RouteMark      : Survey / Signal Chalk. A private route mark at the aim
--                    point. Intent arrives as RequestUseConsumable(uid, aim)
--                    (types + finite + rate limit there), then here: range
--                    (MarkRange of the server position) -> category cooldown
--                    -> state (alive, in a run) -> rules (anchorOnly near a
--                    built site anchor; MarkCap per owner). The chalk leaves
--                    the bag only when the mark is placed.
-- Privacy: marks are sent ONLY to their owner (RouteMarks remote, FireClient
-- per recipient) and drawn locally by RouteMarkController; nothing is
-- replicated. OB-E-19: a squad chalk (consumable `squad`, the bible's
-- "owner/squad" chalks) is also sent to the owner's squadmates in the same
-- run (SquadService:GetSquadmatesHere; never stored here). Squad membership
-- in a map changes when a squadmate's run starts or ends here, or they
-- leave: each viewer's list is recomputed then (and every second) and sent
-- only when it changed, so joiners get the marks and leavers lose them.
-- Owner-only chalks (Harbor Signal Chalk "private", Canalweft "owner") stay
-- owner-only. Marks live in memory and end with the run (OnRunEnded) or on
-- leaving. No save data, no crime, no combat effect, no secret reveal.
-- Shared category cooldown (bible server_gate): per player per effect, set
-- only on a committed use.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FieldKit = require(Shared.Config.FieldKit047)
local Items = require(Shared.Config.Items)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local FieldKitRules = require(Util.FieldKitRules)
local MovementGuard = require(Util.MovementGuard)

local FieldKitService = {}

local InventoryService: any
local RaidService: any
local StatusService: any
local NaturalHazardService: any
local SquadService: any

local Notify = Net.get("Notify")
local RouteMarks = Net.get("RouteMarks")

local ledger = FieldKitRules.newLedger()
local cooldowns: { [Player]: { [string]: number } } = {} -- effect -> ready at (os.clock)
local lastSent: { [Player]: string } = {} -- viewer -> signature of the list they have

local function enabled(): boolean
	return FeatureFlags.isEnabled(FieldKit.Flag)
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function ready(player: Player, effect: string): boolean
	local list = cooldowns[player]
	return not list or (list[effect] or 0) <= os.clock()
end

local function spend(player: Player, def: Items.ConsumableDef)
	local list = cooldowns[player] or {}
	cooldowns[player] = list
	list[def.effect] = os.clock() + (def.cooldown or 0)
end

-- The user ids of `player`'s squad in this run, in this server (SquadService
-- owns squads; nothing is copied here).
local function squadmates(player: Player): { number }
	local out: { number } = {}
	for _, mate in SquadService:GetSquadmatesHere(player) do
		table.insert(out, mate.UserId)
	end
	return out
end

local function visible(player: Player): { FieldKitRules.Mark }
	return FieldKitRules.visibleFor(ledger, player.UserId, squadmates(player), workspace:GetServerTimeNow())
end

local function snapshot(player: Player)
	local marks = visible(player)
	local out = {}
	for _, mark in marks do
		table.insert(out, { id = mark.id, at = mark.at, expiresAt = mark.expiresAt, owner = mark.owner })
	end
	lastSent[player] = FieldKitRules.signature(marks)
	RouteMarks:FireClient(player, { marks = out })
end

-- Resends a viewer's list only when it changed (expiry, squad join / leave).
local function refresh(player: Player)
	if player.Parent ~= Players then
		return
	end
	local sig = FieldKitRules.signature(visible(player))
	if sig ~= (lastSent[player] or "") then
		snapshot(player)
	end
end

local function refreshAll()
	for _, player in Players:GetPlayers() do
		refresh(player)
	end
end

local function anchorPositions(): { Vector3 }
	local out: { Vector3 } = {}
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			table.insert(out, part.Position)
		end
	end
	return out
end

-- Is this consumable effect one of the field kit's?
function FieldKitService:Handles(effect: string): boolean
	return FieldKit.Effects[effect] == true
end

-- Why using `def` now would do nothing (nil = it can be used).
function FieldKitService:Blocked(player: Player, def: Items.ConsumableDef): string?
	if not enabled() then
		return Text.get("FieldKit.Unavailable")
	end
	if not humanoidOf(player) then
		return Text.get("FieldKit.Dead")
	end
	if not ready(player, def.effect) then
		return Text.get("FieldKit.Cooldown")
	end
	if def.effect == "NaturalWard" and not FieldKit.Wards[def.hazardClass or ""] then
		return Text.get("FieldKit.Unavailable")
	elseif def.effect == "NaturalCleanse" and not NaturalHazardService:CanCleanse(player, def.hazardClass or "") then
		return Text.get("FieldKit.NothingToCleanse")
	end
	return nil
end

-- Applies a ward or a cleanse after ConsumableService took the item (it
-- checked :Blocked in the same frame). True when it took effect.
function FieldKitService:Apply(player: Player, def: Items.ConsumableDef): boolean
	local humanoid = humanoidOf(player)
	if not humanoid then
		return false
	end
	local ok = false
	if def.effect == "NaturalWard" then
		local status = FieldKit.Wards[def.hazardClass or ""]
		ok = status ~= nil
			and StatusService:Apply(humanoid, status, { duration = def.duration or 20, magnitude = def.amount / 100 })
	elseif def.effect == "NaturalCleanse" then
		ok = NaturalHazardService:Cleanse(player, def.hazardClass or "")
	end
	if ok then
		spend(player, def)
	end
	return ok
end

-- Places a route mark with the chalk `uid` at `aim` (see the header).
function FieldKitService:PlaceMark(player: Player, uid: string, aim: Vector3?)
	local item = InventoryService:FindInBag(player, uid)
	local template = item and Items[item.id]
	local def = template and template.consumable
	if not template or not def or def.effect ~= "RouteMark" then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local point = aim or root.Position
	-- range: from the server-accepted position (MovementGuard)
	if
		not FieldKitRules.inReach(root.Position, point)
		or not MovementGuard.withinRange(player, point, FieldKit.MarkRange + FieldKit.MarkHeightSlack)
	then
		Notify:FireClient(player, Text.get("FieldKit.MarkTooFar"), "info")
		return
	end
	local reason = self:Blocked(player, def)
	if reason then
		Notify:FireClient(player, reason, "info")
		return
	end
	if not RaidService:IsInRun(player) then
		return
	end
	if def.anchorOnly and not FieldKitRules.nearAnchor(point, anchorPositions()) then
		Notify:FireClient(player, Text.get("FieldKit.MarkNeedsAnchor"), "info")
		return
	end
	if not InventoryService:TakeFromBag(player, uid) then
		return
	end
	local squad = def.squad == true
	FieldKitRules.place(
		ledger,
		player.UserId,
		point,
		workspace:GetServerTimeNow(),
		def.duration or 0,
		template.id,
		squad,
		def.markCap
	)
	spend(player, def)
	-- the owner, plus the squad in this run for a squad chalk (OB-E-19)
	for _, userId in FieldKitRules.recipients(player.UserId, squad, squadmates(player)) do
		local recipient = Players:GetPlayerByUserId(userId)
		if recipient then
			snapshot(recipient)
		end
	end
	local key = if squad then "FieldKit.MarkPlacedSquad" else "FieldKit.MarkPlaced"
	Notify:FireClient(
		player,
		Text.format(key, { cap = math.min(def.markCap or FieldKit.MarkCap, FieldKit.MarkCap) }),
		"good"
	)
end

-- This player's live marks (tests, Studio checks).
function FieldKitService:MarksOf(player: Player): { FieldKitRules.Mark }
	return FieldKitRules.visibleTo(ledger, player.UserId, workspace:GetServerTimeNow())
end

-- Every mark this player sees: own + squad marks of squadmates here (OB-E-19).
function FieldKitService:VisibleTo(player: Player): { FieldKitRules.Mark }
	return visible(player)
end

function FieldKitService:Init(registry)
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	StatusService = registry.StatusService
	NaturalHazardService = registry.NaturalHazardService
	SquadService = registry.SquadService
end

function FieldKitService:Start()
	local function forget(player: Player)
		FieldKitRules.clear(ledger, player.UserId)
		cooldowns[player] = nil
	end
	RaidService:OnRunEnded(function(player)
		forget(player)
		if player.Parent then
			snapshot(player)
		end
		refreshAll() -- a squadmate left the run: their squad marks go (OB-E-19)
	end)
	-- a squadmate's run started here: they get the squad's marks (OB-E-19)
	RaidService:OnRunStarted(function()
		refreshAll()
	end)
	Players.PlayerRemoving:Connect(function(player)
		forget(player)
		lastSent[player] = nil
		task.defer(refreshAll)
	end)
	-- timed marks (Canalweft Survey Chalk: 30 s) disappear; squad lists follow
	-- membership (each viewer is resent only when their list changed)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = workspace:GetServerTimeNow()
			for _, player in Players:GetPlayers() do
				FieldKitRules.prune(ledger, player.UserId, now)
			end
			refreshAll()
		end
	end)
end

return FieldKitService
