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
--
-- 0.47 E special loot (FA-0.47-05, SpecialLoot047 flag): broom ITEMS
-- (Config/Items kind "Broom", found in district pools) are physical flight
-- gear, separate from the permanent unlocks above: a broom item in your bag
-- is the broom you fly in that run (the best one by speed if you carry
-- several), at the expedition's risk (lost on death like any carried item,
-- banked on extraction, tradeable). An item never becomes an unlock and an
-- unlock never becomes an item. Its trait (template `broom`, percent): speed
-- scales this tier's Brooms speed, turn / accel are sent to the client
-- ("BroomTurn", "BroomAccel"), landing scales a fall right after a dismount
-- (FallDamageService:LandingScale). Without a broom item nothing changes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Brooms = require(Shared.Config.Brooms)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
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
-- 0.47 E: the landing scale of the broom being flown, and of the last dismount
local landing: { [Player]: number } = {}
local landed: { [Player]: { at: number, scale: number } } = {}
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

export type Flight = {
	def: Brooms.BroomDef, -- base broom (visual, tier speed)
	speed: number, -- studs/second before gear
	turn: number?, -- multipliers (nil = an owned broom: unchanged handling)
	accel: number?,
	landing: number,
	item: string?, -- the broom item flown (template id)
}

-- The broom a player flies now: the best broom ITEM in the bag (0.47 E,
-- SpecialLoot047 flag) or else the fastest owned broom.
function BroomService:FlightOf(player: Player): Flight
	local best: Flight? = nil
	if FeatureFlags.isEnabled("SpecialLoot047") and InventoryService then
		for _, item in InventoryService:GetCarried(player) do
			local template = Items[item.id]
			local trait = if template and template.kind == "Broom" then template.broom else nil
			if template and trait then
				local def = Brooms.List[math.clamp(template.tier, 1, #Brooms.List)]
				local speed = def.speed * (1 + (trait.speed or 0) / 100)
				if not best or speed > best.speed then
					best = {
						def = def,
						speed = speed,
						turn = 1 + (trait.turn or 0) / 100,
						accel = 1 + (trait.accel or 0) / 100,
						landing = 1 + (trait.landing or 0) / 100,
						item = template.id,
					}
				end
			end
		end
	end
	if best then
		return best
	end
	local def = self:GetBestBroom(player)
	return { def = def, speed = def.speed, landing = 1 }
end

-- Fall damage scale for a fall that starts within Brooms.ItemHandling
-- .landingWindow seconds of a dismount (1 otherwise): an item broom's
-- landing trait (FallDamageService).
function BroomService:LandingScale(player: Player): number
	local last = landed[player]
	if last and os.clock() - last.at <= Brooms.ItemHandling.landingWindow then
		return last.scale
	end
	return 1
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
	landed[player] = { at = os.clock(), scale = landing[player] or 1 }
	landing[player] = nil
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
	local flight: Flight = BroomService:FlightOf(player)
	flying[player] = true
	landing[player] = flight.landing
	player:SetAttribute("BroomSpeed", flight.speed * GearService:Get(player, "broomSpeed")) -- Storm Bottle Charm
	-- 0.47 E: handling of a broom item (nil = unchanged instant flight)
	player:SetAttribute("BroomTurn", flight.turn)
	player:SetAttribute("BroomAccel", flight.accel)
	player:SetAttribute("Flying", true)
	-- 0.48 WP04 (Feedback048): which broom, for its cosmetic trail (no stats)
	player:SetAttribute("BroomId", if FeatureFlags.isEnabled("Feedback048") then flight.def.id else nil)
	addVisual(player, flight.def)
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
		landing[player] = nil
		landed[player] = nil
	end)
end

return BroomService
