--!strict
-- Owns treasure stashes (UPDATE_0.2 §3.6). Finding a Treasure Map hides a
-- stash ("BuriedTreasure" container: 2 rolls starting at Rare) at a random
-- spot on this map for 10 minutes. Only the finder sees the marker (the
-- stash part's "OwnerUserId" attribute; client TreasureController), but
-- anyone who stumbles on it can dig it up. It's gone after one search or
-- when the time runs out.
-- 0.46 M10.17: multi-stage. The map first leads through TreasureHunt.Stages
-- clue sites (randomized valid ground spots); only the finder can read a
-- clue ("Read clue" prompt, tagged TreasureClue, OwnerUserId), which points to
-- the next site. The last clue reveals the one shared physical stash. The
-- finder's map is consumed when the finder claims the stash.
-- 0.47 B05 (TreasureTrails + AuthoredWorld flags): a found map starts an
-- authored trail of the current region instead (server Config/TreasureTrails,
-- rules Util/TreasureHunt): three clue marks at real catalog landmarks, each
-- a puzzle (riddle / search / ordered marks / night or day window); a solved
-- clue names the next landmark (never coordinates). The third clue reveals
-- the shared stash (BuriedTreasure, the home district's pool). Same frame as
-- above: finder-only clues, expiry, one shared stash, map consumed on the
-- finder's claim. A trail is completed once per character: the receipt
-- trail:<id> is claimed in the "TreasureTrails" settlement step, only when the
-- run that claimed the stash extracts. Progress shows in the quest journal
-- (QuestJournalService, JournalTrails).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local Net = require(Shared.Net)

local TreasureMapService = {}
local RaidService: any
local ReceiptService: any
local Players = game:GetService("Players")
local FeatureFlags = require(Shared.Util.FeatureFlags)
local WorldClock = require(Shared.Util.WorldClock)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Maps = require(Shared.Config.Maps)
local Regions = require(Shared.Config.Regions)
local Trails = require(script.Parent.Parent.Parent.Config.TreasureTrails)
local Journal = require(script.Parent.Parent.Parent.Util.AuthoredJournal)

local STASH_SECONDS = 10 * 60 -- [DEFAULT]
local SEARCH_HALF_SIZE = 380 -- studs from the map center to look for a spot

local Notify = Net.get("Notify")
local rng = Random.new()
local TreasureHunt = require(script.Parent.Parent.Parent.Util.TreasureHunt)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)
local Build = require(script.Parent.Parent.Parent.Util.Build)
local InventoryService: any
local LootService: any

-- Ground under a wanted spot (terrain, not water), or nil.
local function groundAt(spot: Vector3): Vector3?
	if math.abs(spot.X) > SEARCH_HALF_SIZE or math.abs(spot.Z) > SEARCH_HALF_SIZE then
		return nil
	end
	local hit = workspace:Raycast(Vector3.new(spot.X, 300, spot.Z), Vector3.new(0, -400, 0), RaycastParams.new())
	if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water then
		return hit.Position
	end
	return nil
end

-- A random open ground spot, or nil if none was found.
local function randomSpot(): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	for _ = 1, 30 do
		local x = rng:NextNumber(-SEARCH_HALF_SIZE, SEARCH_HALF_SIZE)
		local z = rng:NextNumber(-SEARCH_HALF_SIZE, SEARCH_HALF_SIZE)
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -400, 0), params)
		if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water then
			return hit.Position
		end
	end
	return nil
end

-- The shared stash at the end of a hunt (one instance; anyone can dig it).
-- `attributes` (authored trails): TrailId, AuthoredLootPool, RegionTier.
local function placeStash(player: Player, spot: Vector3, expiresAt: number, attributes: { [string]: any }?)
	local stash = Instance.new("Part")
	stash.Name = "BuriedTreasure"
	stash.Anchored = true
	stash.Size = Vector3.new(3, 1.2, 3)
	stash.CFrame = CFrame.new(spot + Vector3.new(0, 0.4, 0))
	stash.Color = Color3.fromRGB(110, 85, 55)
	stash.Material = Enum.Material.Ground
	stash:SetAttribute("ContainerType", "BuriedTreasure")
	stash:SetAttribute("OwnerUserId", player.UserId)
	stash:SetAttribute("ExpiresAt", expiresAt)
	if attributes then
		for name, value in attributes do
			stash:SetAttribute(name, value)
		end
	end
	stash.Parent = workspace
	CollectionService:AddTag(stash, MapTags.Container)
	-- Gone once someone empties it, or when time runs out
	stash:GetAttributeChangedSignal("Remaining"):Connect(function()
		if stash:GetAttribute("Remaining") == 0 then
			if RaidService and player.Parent then
				RaidService:CountStat(player, "TreasureMaps") -- M9.9 Treasure Hunter
			end
			task.delay(1, function()
				stash:Destroy()
			end)
		end
	end)
	task.delay(math.max(1, expiresAt - workspace:GetServerTimeNow()), function()
		if stash.Parent then
			stash:Destroy()
		end
	end)
end

-- One clue site; reading it (finder only) leads on.
local function placeClue(
	player: Player,
	site: Vector3,
	nextSite: Vector3,
	last: boolean,
	expiresAt: number,
	onRead: () -> ()
)
	local clue = Instance.new("Part")
	clue.Name = "TreasureClue"
	clue.Anchored = true
	clue.CanCollide = false
	clue.Size = Vector3.new(1.4, 2.4, 0.4)
	clue.CFrame = CFrame.new(site + Vector3.new(0, 1.2, 0))
	clue.Color = Color3.fromRGB(200, 170, 110)
	clue.Material = Enum.Material.Wood
	clue:SetAttribute("OwnerUserId", player.UserId)
	clue:SetAttribute("ExpiresAt", expiresAt)
	clue.Parent = workspace
	CollectionService:AddTag(clue, "TreasureClue")
	local prompt = Prompts.create(
		clue,
		{ actionText = "Read clue", objectText = "Treasure mark", holdDuration = 0.5, maxDistance = 10 }
	)
	local read = false
	Prompts.onTriggered(prompt, function(reader: Player)
		if reader ~= player then
			Notify:FireClient(reader, Text.get("TreasureMap.TheMarksMeanNothing"), "info")
			return
		end
		if read then
			return
		end
		read = true
		Notify:FireClient(player, TreasureHunt.clue(site, nextSite, last), "good")
		onRead()
		clue:Destroy()
	end)
	task.delay(math.max(1, expiresAt - workspace:GetServerTimeNow()), function()
		if clue.Parent then
			clue:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- 0.47 B05 authored trails
---------------------------------------------------------------------------

type Hunt = {
	trail: any,
	step: number, -- clue being worked on (1..3); > #clues once the stash is out
	read: { string }, -- clue texts solved so far (journal: evidence, not coordinates)
	expiresAt: number,
	parts: { Instance },
	claimed: boolean, -- the finder emptied the stash this run (paid at extraction)
}
local hunts: { [Player]: { [string]: Hunt } } = {}

local function trailsEnabled(): boolean
	return FeatureFlags.isEnabled("TreasureTrails") and FeatureFlags.isEnabled("AuthoredWorld")
end

local function anchorPart(id: string): BasePart?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:GetAttribute("Anchor") == id and part:IsDescendantOf(workspace) then
			return part
		end
	end
	return nil
end

-- Ground under an anchor (authored floors are parts, Hollowmere is terrain).
local function siteAt(anchor: BasePart, exclude: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local from = anchor.Position + Vector3.new(4, 40, 4)
	local hit = workspace:Raycast(from, Vector3.new(0, -120, 0), params)
	return if hit then hit.Position else anchor.Position + Vector3.new(4, 0, 4)
end

local function hint(clue: any): string
	local text = Text.format("TreasureTrail.Riddle", {
		text = clue.text,
		landmark = clue.landmark,
		district = Journal.Sites[clue.district] or DisplayNames.district(clue.district),
	})
	if clue.puzzle == "ordered" then
		local names = {}
		for _, symbol in clue.order do
			table.insert(names, Text.get(`TreasureTrail.Symbol{symbol}`))
		end
		text ..= " " .. Text.format("TreasureTrail.OrderHint", { order = table.concat(names, ", ") })
	elseif clue.puzzle == "night" then
		text ..= " " .. Text.get("TreasureTrail.NightHint")
	elseif clue.puzzle == "day" then
		text ..= " " .. Text.get("TreasureTrail.DayHint")
	end
	return text
end

local function endHunt(player: Player, trailId: string)
	local mine = hunts[player]
	local hunt = mine and mine[trailId]
	if hunt then
		for _, part in hunt.parts do
			part:Destroy()
		end
		table.clear(hunt.parts)
		if not hunt.claimed then
			mine[trailId] = nil
		end
	end
end

local function markPart(player: Player, hunt: Hunt, at: Vector3, name: string): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.Size = Vector3.new(1.4, 2.4, 0.4)
	part.CFrame = CFrame.new(at + Vector3.new(0, 1.2, 0))
	part.Color = Color3.fromRGB(200, 170, 110)
	part.Material = Enum.Material.Wood
	part:SetAttribute("OwnerUserId", player.UserId)
	part:SetAttribute("ExpiresAt", hunt.expiresAt)
	part:SetAttribute("TrailId", hunt.trail.id)
	part.Parent = workspace
	CollectionService:AddTag(part, "TreasureClue")
	table.insert(hunt.parts, part)
	return part
end

local placeTrailClue: (Player, Hunt) -> ()

local function solved(player: Player, hunt: Hunt)
	local clue = hunt.trail.clues[hunt.step]
	table.insert(hunt.read, clue.text)
	for _, part in hunt.parts do
		part:Destroy()
	end
	table.clear(hunt.parts)
	hunt.step += 1
	local nextClue = hunt.trail.clues[hunt.step]
	if nextClue then
		Notify:FireClient(player, hint(nextClue), "good")
		placeTrailClue(player, hunt)
		return
	end
	-- the last clue: the stash is right here
	local anchor = anchorPart(clue.anchor)
	if not anchor then
		return
	end
	local region = Regions.ById[hunt.trail.region]
	placeStash(player, siteAt(anchor, {}), hunt.expiresAt, {
		TrailId = hunt.trail.id,
		AuthoredLootPool = hunt.trail.regionalPool,
		RegionTier = if region then region.tier else 1,
		-- [DEFAULT] (0.47 autonomous design): a trail stash is buried in open
		-- public ground, so digging it is legal salvage (a Ghost stays Ghost);
		-- the 0.46 random hunt keeps its accepted rule
		AuthoredLootAccess = "public",
	})
	Notify:FireClient(player, Text.get("TreasureTrail.StashRevealed"), "good")
end

placeTrailClue = function(player: Player, hunt: Hunt)
	local clue = hunt.trail.clues[hunt.step]
	local anchor = clue and anchorPart(clue.anchor)
	if not anchor then
		endHunt(player, hunt.trail.id)
		return
	end
	local site = siteAt(anchor, {})
	local function mine(reader: Player): boolean
		if reader ~= player then
			Notify:FireClient(reader, Text.get("TreasureMap.TheMarksMeanNothing"), "info")
			return false
		end
		return hunts[player] ~= nil and hunts[player][hunt.trail.id] == hunt and hunt.trail.clues[hunt.step] == clue
	end
	if clue.puzzle == "ordered" then
		-- three marks; the hint gave the order. A wrong mark resets (no cost).
		local pressed: { string } = {}
		local count = #clue.order
		for index = 1, count do
			-- shown in a rotated order so the layout doesn't give it away
			local symbol = clue.order[(index % count) + 1]
			local angle = (index - 1) / count * math.pi * 2
			local part =
				markPart(player, hunt, site + Vector3.new(math.cos(angle) * 4, 0, math.sin(angle) * 4), "TrailMark")
			part:SetAttribute("TrailSymbol", symbol)
			Build.sign(part, Text.get(`TreasureTrail.Symbol{symbol}`), Color3.new(1, 1, 1))
			local prompt = Prompts.create(part, {
				actionText = Text.get("TreasureTrail.Touch"),
				objectText = Text.get(`TreasureTrail.Symbol{symbol}`),
				holdDuration = 0.3,
				maxDistance = 10,
			})
			Prompts.onTriggered(prompt, function(reader: Player)
				if not mine(reader) then
					return
				end
				local done, reset
				pressed, done, reset = TreasureHunt.press(pressed, clue.order, symbol)
				if reset then
					Notify:FireClient(player, Text.get("TreasureTrail.WrongOrder"), "bad")
				elseif done then
					solved(player, hunt)
				end
			end)
		end
		return
	end
	local part = markPart(player, hunt, site, "TreasureClue")
	local search = clue.puzzle == "search"
	local prompt = Prompts.create(part, {
		actionText = if search then Text.get("TreasureTrail.Dig") else Text.get("TreasureTrail.Read"),
		objectText = Text.get("TreasureTrail.Mark"),
		holdDuration = if search then Trails.SearchHold else 0.5,
		maxDistance = 10,
	})
	Prompts.onTriggered(prompt, function(reader: Player)
		if not mine(reader) then
			return
		end
		local clockOn = FeatureFlags.isEnabled("LivingWorld")
		if not TreasureHunt.windowOpen(clue.puzzle, WorldClock.isNight(os.time()), clockOn) then
			Notify:FireClient(
				player,
				Text.format(
					if clue.puzzle == "night" then "TreasureTrail.OnlyAtNight" else "TreasureTrail.OnlyByDay",
					{ time = WorldClock.hhmm(os.time()) }
				),
				"info"
			)
			return
		end
		solved(player, hunt)
	end)
end

-- Starts an authored trail for a found map. False = none fits (random hunt).
local function startTrail(player: Player): boolean
	local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
	local mine = hunts[player] or {}
	local trail = TreasureHunt.pickTrail(Trails.Trails, region and region.id, function(anchorId: string): boolean
		return anchorPart(anchorId) ~= nil
	end, function(trailId: string): boolean
		return ReceiptService:Has(player, TreasureHunt.trailReceipt(trailId))
	end, function(trailId: string): boolean
		return mine[trailId] ~= nil
	end, function(): number
		return rng:NextNumber()
	end)
	if not trail then
		return false
	end
	hunts[player] = mine
	local hunt: Hunt = {
		trail = trail,
		step = 1,
		read = {},
		expiresAt = workspace:GetServerTimeNow() + Trails.Seconds,
		parts = {},
		claimed = false,
	}
	mine[trail.id] = hunt
	Notify:FireClient(
		player,
		Text.format("TreasureTrail.Begin", { name = trail.name, minutes = math.floor(Trails.Seconds / 60) })
			.. " "
			.. hint(trail.clues[1]),
		"good"
	)
	placeTrailClue(player, hunt)
	task.delay(Trails.Seconds, function()
		if mine[trail.id] == hunt and not hunt.claimed then
			endHunt(player, trail.id)
			if player.Parent then
				Notify:FireClient(player, Text.format("TreasureTrail.Expired", { name = trail.name }), "info")
			end
		end
	end)
	return true
end

-- Journal rows (QuestJournalService): the trails running for this player,
-- with the clue evidence solved so far (never sites or coordinates).
function TreasureMapService:JournalTrails(player: Player): { any }
	local out = {}
	for id, hunt in hunts[player] or ({} :: { [string]: Hunt }) do
		table.insert(out, {
			id = id,
			name = hunt.trail.name,
			found = #hunt.read,
			total = #hunt.trail.clues,
			read = table.clone(hunt.read),
			status = if hunt.claimed then "Claimed" else "Active",
		})
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

function TreasureMapService:MapFound(player: Player)
	if trailsEnabled() and startTrail(player) then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local start = (root and root.Position) or randomSpot()
	if not start then
		return
	end
	local function random(): number
		return rng:NextNumber()
	end
	-- the chain: clue sites, then the stash; fall back to a direct stash
	local sites: { Vector3 } = {}
	local from = start
	for _ = 1, TreasureHunt.Stages + 1 do
		local site = TreasureHunt.nextSite(random, from, groundAt)
		if not site then
			break
		end
		table.insert(sites, site)
		from = site
	end
	local expiresAt = workspace:GetServerTimeNow() + TreasureHunt.Seconds
	if #sites < 2 then
		local spot = randomSpot()
		if spot then
			placeStash(player, spot, workspace:GetServerTimeNow() + STASH_SECONDS)
			Notify:FireClient(player, Text.get("TreasureMap.TheTreasureMapShows"), "good")
		end
		return
	end
	local function stage(index: number)
		if index >= #sites then
			placeStash(player, sites[#sites], expiresAt)
			Notify:FireClient(player, Text.get("TreasureMap.TheLastMarkPoints"), "good")
			return
		end
		placeClue(player, sites[index], sites[index + 1], index + 1 == #sites, expiresAt, function()
			stage(index + 1)
		end)
	end
	Notify:FireClient(
		player,
		Text.format(
			"TreasureMap.Marks15Minutes",
			{ clue = TreasureHunt.clue(start, sites[1], false), value = #sites - 1 }
		),
		"good"
	)
	stage(1)
end

function TreasureMapService:Init(registry)
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	LootService = registry.LootService
end

function TreasureMapService:Start()
	-- Studio only: ServerStorage.DebugTreasureMap:Fire(player) starts a hunt as
	-- if the player had found a map (mock saves only).
	if game:GetService("RunService"):IsStudio() then
		local debug = Instance.new("BindableEvent")
		debug.Name = "DebugTreasureMap"
		debug.Event:Connect(function(player: Player)
			TreasureMapService:MapFound(player)
		end)
		debug.Parent = game:GetService("ServerStorage")
	end
	-- M10.17: the finder's map is consumed when the finder claims the stash
	LootService:OnFound(function(player: Player, found: { any }, part: BasePart)
		if
			#found > 0
			and part:GetAttribute("ContainerType") == "BuriedTreasure"
			and TreasureHunt.consumesToken(part:GetAttribute("OwnerUserId") :: number, player.UserId)
		then
			local used = InventoryService:TakeFromBagWhere(player, function(template: any)
				return template.treasureMap == true
			end)
			if used then
				Notify:FireClient(player, Text.get("TreasureMap.YourTreasureMapIs"), "info")
			end
			-- B05: the finder emptied a trail stash; the trail completes at extraction
			local trailId = part:GetAttribute("TrailId")
			local mine = hunts[player]
			local hunt = if typeof(trailId) == "string" and mine then mine[trailId] else nil
			if hunt then
				hunt.claimed = true
				Notify:FireClient(player, Text.get("TreasureTrail.Claimed"), "good")
			end
		end
	end)
	-- B05: a claimed trail counts once per character, only if the run extracts
	RaidService:OnSettle("TreasureTrails", function(player: Player, _data: any, summary: any)
		local mine = hunts[player]
		if not mine then
			return
		end
		for id, hunt in mine do
			if hunt.claimed and summary.outcome == "Extracted" then
				ReceiptService:Claim(player, TreasureHunt.trailReceipt(id), Trails.ReceiptKind, function() end)
			end
		end
		for id in table.clone(mine) do
			endHunt(player, id)
			mine[id] = nil
		end
		hunts[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local mine = hunts[player]
		if mine then
			for id in table.clone(mine) do
				endHunt(player, id)
			end
		end
		hunts[player] = nil
	end)
end

return TreasureMapService
