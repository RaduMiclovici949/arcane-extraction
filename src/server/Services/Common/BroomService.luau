--!strict
-- Owns brooms (DESIGN §6): which brooms a player owns (OwnedBrooms, never
-- lost), buying them in the Tavern, and summoning/dismissing in maps.
--
-- Flight itself is client physics (the character is client-owned, like
-- walking). The server decides WHETHER you fly and how fast you may go:
--   "Flying" (bool) and "BroomSpeed" (number) Player attributes.
-- Rules [DEFAULT]: maps only, during a run; you can't cast while flying
-- (SpellService checks IsFlying); taking damage knocks you off.
-- [Later: server-side speed sanity checks against BroomSpeed.]
--
-- Replicates "OwnedBrooms" (comma list, incl. the free one) for the shop UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Brooms = require(Shared.Config.Brooms)
local Text = require(Shared.Util.Text)
local Cosmetics = require(Shared.Config.Cosmetics)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Build = require(Util.Build)

local BroomService = {}

local DataService
local GearService: any
local InventoryService: any
local UnlockService: any
local RaidService
local CombatService
local flying: { [Player]: boolean } = {}
local canToggle = RateLimit.new(Brooms.SummonCooldown)
local canBuy = RateLimit.new(0.5)

local RequestBroom = Net.get("RequestBroom")
local RequestBuyBroom = Net.get("RequestBuyBroom")
local Notify = Net.get("Notify")

local VISUAL_NAME = "BroomVisual"

local function ownedIds(player: Player): { string }
	local result = { Brooms.Free }
	local data = DataService:GetData(player)
	if data then
		for _, id in data.OwnedBrooms do
			if Brooms.ById[id] and id ~= Brooms.Free then
				table.insert(result, id)
			end
		end
	end
	return result
end

local function replicateOwned(player: Player)
	player:SetAttribute("OwnedBrooms", table.concat(ownedIds(player), ","))
end

-- The fastest broom this player owns.
function BroomService:GetBestBroom(player: Player): Brooms.BroomDef
	local best = Brooms.ById[Brooms.Free]
	for _, id in ownedIds(player) do
		local def = Brooms.ById[id]
		if def.speed > best.speed then
			best = def
		end
	end
	return best
end

function BroomService:Owns(player: Player, broomId: string): boolean
	return table.find(ownedIds(player), broomId) ~= nil
end

function BroomService:IsFlying(player: Player): boolean
	return flying[player] == true
end

local function removeVisual(player: Player)
	local character = player.Character
	local visual = character and character:FindFirstChild(VISUAL_NAME)
	if visual then
		visual:Destroy()
	end
end

-- Simple placeholder broom welded under the character (cosmetic only).
local function addVisual(player: Player, def: Brooms.BroomDef)
	removeVisual(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	local model = Instance.new("Model")
	model.Name = VISUAL_NAME
	local handle = Build.attached(
		model,
		root,
		"Handle",
		Vector3.new(0.35, 0.35, 7),
		CFrame.new(0, -1.6, -0.5),
		def.color,
		Enum.Material.Wood
	)
	local bristles = Build.attached(
		model,
		root,
		"Bristles",
		Vector3.new(1.2, 1, 2.2),
		CFrame.new(0, -1.6, 3.6),
		Color3.fromRGB(200, 170, 90),
		Enum.Material.Fabric
	)
	for _, p in { handle, bristles } do
		p.CanQuery = false -- cosmetic: spells and prompts ignore the broom
		p.CanTouch = false
	end
	-- Broom Shed cosmetics (UnlockService): skin color and a trail
	local skin = Cosmetics[UnlockService:GetWorn(player, "BroomSkin") or ""]
	if skin and skin.color then
		handle.Color = skin.color
	end
	local trailDef = Cosmetics[UnlockService:GetWorn(player, "Trail") or ""]
	if trailDef and trailDef.color then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.5, 1)
		a0.Parent = bristles
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.5, 1)
		a1.Parent = bristles
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(trailDef.color)
		trail.Lifetime = 0.6
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Parent = bristles
	end
	model.Parent = character
end

function BroomService:Dismount(player: Player, reason: string?)
	if not flying[player] then
		return
	end
	flying[player] = nil
	player:SetAttribute("Flying", false)
	removeVisual(player)
	if reason then
		Notify:FireClient(player, reason, "bad")
	end
end

function BroomService:Summon(player: Player): boolean
	if flying[player] or PlaceInfo.kind() ~= "Map" or not RaidService:IsInRun(player) then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	if InventoryService:CarriesWhere(player, function(template)
		return template.hands == true
	end) then
		Notify:FireClient(player, Text.get("Broom.YouCantFlyWhile"), "bad")
		return false
	end
	local def = self:GetBestBroom(player)
	flying[player] = true
	player:SetAttribute("BroomSpeed", (def.speed :: number) * GearService:Get(player, "broomSpeed")) -- Storm Bottle Charm
	player:SetAttribute("Flying", true)
	addVisual(player, def)
	return true
end

local function onRequestBroom(player: Player, summon: unknown)
	-- types -> rate limit -> state
	if typeof(summon) ~= "boolean" or not canToggle(player) then
		return
	end
	if summon then
		BroomService:Summon(player)
	else
		BroomService:Dismount(player, nil)
	end
end

local function onRequestBuyBroom(player: Player, broomId: unknown)
	if typeof(broomId) ~= "string" or #(broomId :: string) > 32 then
		return
	end
	local def = Brooms.ById[broomId :: string]
	if not def or def.price <= 0 or not canBuy(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or PlaceInfo.kind() ~= "Tavern" or data.Run then
		return
	end
	if BroomService:Owns(player, def.id) then
		Notify:FireClient(player, Text.format("Broom.YouAlreadyOwnThe", { displayName = def.displayName }), "info")
		return
	end
	if not DataService:TrySpendGold(player, def.price) then
		Notify:FireClient(player, Text.format("Broom.NotEnoughGoldNeeded", { price = def.price }), "bad")
		return
	end
	table.insert(data.OwnedBrooms, def.id)
	replicateOwned(player)
	Notify:FireClient(player, Text.format("Broom.BoughtTheYoullAlways", { displayName = def.displayName }), "good")
end

function BroomService:Init(registry)
	DataService = registry.DataService
	GearService = registry.GearService
	InventoryService = registry.InventoryService
	UnlockService = registry.UnlockService
	RaidService = registry.RaidService
	CombatService = registry.CombatService
end

function BroomService:Start()
	RequestBroom.OnServerEvent:Connect(onRequestBroom)
	RequestBuyBroom.OnServerEvent:Connect(onRequestBuyBroom)

	DataService:OnLoaded(function(player)
		replicateOwned(player)
	end)

	-- Taking damage knocks you off your broom [DEFAULT]
	CombatService:OnDamaged(function(humanoid, info)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and flying[player] and not info.isTick then
			BroomService:Dismount(player, "You were knocked off your broom!")
		end
	end)
	RaidService:OnRunEnded(function(player)
		BroomService:Dismount(player, nil)
	end)

	local function onPlayer(player: Player)
		player:SetAttribute("Flying", false)
		player.CharacterRemoving:Connect(function()
			flying[player] = nil
			player:SetAttribute("Flying", false)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		flying[player] = nil
	end)
end

return BroomService
