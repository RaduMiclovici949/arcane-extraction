--!strict
-- Owner-reserved overflow loot on the ground (founder decision QA46-01, 0.46).
-- Owner of the live ReservedDrops ledger in this Map server.
--
--   ReservedDropService:Drop(player, templateId, condition?, at?, source) -> boolean
--
-- Used when a reward the player earned (event / encounter settlement, an
-- enemy kill, a quest item) does not fit their bag. The item is created here
-- (never in the stash), lies at `at` (default: the player's feet) and only
-- that player, in that same run, can pick it up (prompt; server checks owner,
-- run, distance and bag space, then moves it in one step). Others see whose it
-- is and are refused. It is gone when the owner's run ends (extract, death,
-- arrest, return) or 90 s after the owner leaves the server: like any loot
-- that was not extracted. There is no client remote; the prompt is the only
-- way in, and the ledger refuses a second take of the same drop.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Refusal = require(Shared.Util.Refusal) -- 0.48 WP07 next action (Recovery048)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local ReservedDrops = require(Util.ReservedDrops)
local Prompts = require(Util.Prompts)
local Build = require(Util.Build)

local ReservedDropService = {}

local LEAVE_GRACE_SECONDS = 90
local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")

local DataService: any
local InventoryService: any
local RaidService: any
local ledger = ReservedDrops.new()
local releasedCallbacks: { (Player, { string }) -> () } = {}
local parts: { [string]: BasePart } = {}
local folder: Folder? = nil
local rng = Random.new()

local function dropsFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = "ReservedDrops"
	made.Parent = workspace
	folder = made
	return made
end

local function runIdOf(player: Player): string?
	local data = DataService:GetData(player)
	return if data and data.Run and type(data.Run.Id) == "string" then data.Run.Id else nil
end

local function groundAt(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { dropsFolder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local offset = Vector3.new(rng:NextNumber(-2.5, 2.5), 0, rng:NextNumber(-2.5, 2.5))
	local hit = workspace:Raycast(at + offset + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position + Vector3.new(0, 0.6, 0) else at + offset
end

local function removePart(id: string)
	local part = parts[id]
	parts[id] = nil
	if part then
		part:Destroy()
	end
end

local function release(owner: number, keepRun: string?)
	local ids: { string } = {}
	for _, drop in ReservedDrops.release(ledger, owner, keepRun) do
		removePart(drop.id)
		table.insert(ids, drop.item.id)
	end
	-- 0.47 E OB-E-21: unclaimed drops are lost loot (SecretCustodyService)
	local player = Players:GetPlayerByUserId(owner)
	if player and #ids > 0 then
		for _, callback in releasedCallbacks do
			callback(player, ids)
		end
	end
end

local function onPickup(drop: ReservedDrops.Drop, player: Player)
	local name = Identification.name(drop.item)
	local result, item = ReservedDrops.take(ledger, drop.id, player.UserId, runIdOf(player), function(it)
		return InventoryService:AddToBag(player, it)
	end)
	if result == "taken" then
		removePart(drop.id)
		LootFound:FireClient(player, {
			Identification.card(item, {
				id = item.id,
				c = item.c,
				uid = item.uid,
				rarity = ItemRules.rarityOf({ id = item.id }),
				value = ItemRules.sellPrice(item :: any) or 0,
			}),
		})
	elseif result == "not_owner" then
		Notify:FireClient(player, Refusal.text("ReservedDrop.ThisIsReservedFor"), "bad")
	elseif result == "no_room" then
		Notify:FireClient(player, Refusal.text("ReservedDrop.BagFullMakeRoom", { name = name }), "info")
	elseif result == "other_run" then
		-- its run is over: it is not loot any more
		release(drop.owner, runIdOf(player))
	end
end

local function spawnPart(drop: ReservedDrops.Drop, owner: Player, at: Vector3)
	local rarity = ItemRules.rarityOf({ id = drop.item.id })
	local part = Build.part(
		dropsFolder(),
		"ReservedDrop",
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(groundAt(at)),
		Color3.fromRGB(255, 214, 102),
		Enum.Material.Neon
	)
	part.CanCollide = false
	part:SetAttribute("ReservedDropId", drop.id)
	part:SetAttribute("OwnerUserId", drop.owner)
	-- OB-E-22: an unidentified find shows only its rarity (attributes replicate)
	part:SetAttribute("TemplateId", if Identification.isUnidentified(drop.item) then "" else drop.item.id)
	part:SetAttribute("Rarity", rarity)
	local prompt = Prompts.create(part, {
		actionText = "Pick up",
		objectText = `{Identification.name(drop.item)} (reserved for {owner.DisplayName})`,
		maxDistance = 10,
		holdDuration = 0.3,
	})
	Prompts.onTriggered(prompt, function(player: Player)
		onPickup(drop, player)
	end)
	parts[drop.id] = part
end

-- True when a drop can be made for this player now (in a run, below the cap,
-- has a body to drop at or an explicit spot). Callers that must not lose a
-- reward check this before committing anything.
function ReservedDropService:CanDrop(player: Player, at: Vector3?): boolean
	if not runIdOf(player) or ReservedDrops.count(ledger, player.UserId) >= ledger.cap then
		return false
	end
	if at then
		return true
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart")
end

-- Creates the item and lays it on the ground reserved for the player and this
-- run. Returns false (and creates nothing) when CanDrop is false.
function ReservedDropService:Drop(
	player: Player,
	templateId: string,
	condition: string?,
	at: Vector3?,
	source: string
): boolean
	if not Items[templateId] or not self:CanDrop(player, at) then
		return false
	end
	local spot = at
	if not spot then
		local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
		spot = root.Position - Vector3.new(0, 2.5, 0)
	end
	local item = InventoryService:CreateLoot(templateId, condition)
	if not item then
		return false
	end
	local drop = ReservedDrops.add(ledger, player.UserId, runIdOf(player) :: string, item, source, os.time())
	if not drop then
		return false
	end
	spawnPart(drop, player, spot :: Vector3)
	Notify:FireClient(player, Text.format("ReservedDrop.BagFullIsOn", { name = Identification.name(item) }), "info")
	return true
end

-- 0.47 E OB-E-21: is an item of this template lying reserved for the player?
function ReservedDropService:Holds(player: Player, templateId: string): boolean
	for _, drop in ledger.drops do
		if drop.owner == player.UserId and drop.item.id == templateId then
			return true
		end
	end
	return false
end

-- 0.47 E closure OB-E-25: template ids of every drop still lying for this
-- player (any run). SecretCustodyService marks them before the leaving
-- owner's final save: the release 90 s later has no profile to mark.
function ReservedDropService:LyingFor(player: Player): { string }
	local ids: { string } = {}
	for _, drop in ledger.drops do
		if drop.owner == player.UserId then
			table.insert(ids, drop.item.id)
		end
	end
	return ids
end

-- 0.47 E OB-E-21: callback(player, templateIds) when drops of a player who is
-- still here are released unclaimed (their run ended). Must not yield.
function ReservedDropService:OnReleased(callback: (Player, { string }) -> ())
	table.insert(releasedCallbacks, callback)
end

-- Drops still lying on the ground for a player (tests, inspection).
function ReservedDropService:Count(player: Player): number
	return ReservedDrops.count(ledger, player.UserId)
end

function ReservedDropService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
end

function ReservedDropService:Start()
	RaidService:OnRunEnded(function(player: Player)
		release(player.UserId)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local owner = player.UserId
		task.delay(LEAVE_GRACE_SECONDS, function()
			local back = Players:GetPlayerByUserId(owner)
			if back then
				release(owner, runIdOf(back)) -- keep only drops of the run they resumed
			else
				release(owner)
			end
		end)
	end)
end

return ReservedDropService
