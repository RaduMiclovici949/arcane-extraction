--!strict
-- Owns Unlocks and Cosmetics in the save (UPDATE_0.2 WP3, v3): permanent
-- unlocks that are never lost (lore pages, cosmetics, furniture blueprints,
-- titles) and which cosmetic you wear in each slot.
--
-- Loot "Unlock" items (Config/Items kind Unlock) are ordinary bag items
-- during a run, lost if you die. Once they're home (in the stash after
-- extraction, or on load) this service takes them out of the stash and
-- records their unlockId. Finding all lore pages unlocks the Lorekeeper
-- title. Other services grant unlocks with Grant (level rewards, fish index).
--
-- Replicates Player attributes: "LorePages" (comma list of page numbers),
-- "OwnedCosmetics" (comma list of cosmetic ids), "Cosmetic<Slot>" (worn id).
-- RequestEquipCosmetic(slot, cosmeticId | "") changes what you wear.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Lore = require(Shared.Config.Lore)
local Cosmetics = require(Shared.Config.Cosmetics)
local MonetizationRules = require(script.Parent.Parent.Parent.Util.MonetizationRules)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local UnlockService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
UnlockService.OptionalDependencies = { "BuildingService" }

local DataService: any
local InventoryService: any
local RaidService: any
local BuildingService: any -- Neighborhood only

local Notify = Net.get("Notify")
local canEquip = RateLimit.new(0.3)

local SLOTS = {
	"Hat",
	"Dye",
	"Trail",
	"BroomSkin",
	"Aura",
	"Title",
	"WandSkin",
	"CastEffect",
	"ImpactEffect",
	"ExtractEffect",
}

local function replicate(player: Player, data: any)
	local pages: { string } = {}
	for index in Lore do
		if data.Unlocks[`Lore_{index}`] then
			table.insert(pages, tostring(index))
		end
	end
	player:SetAttribute("LorePages", table.concat(pages, ","))
	local owned: { string } = {}
	local club = MonetizationRules.clubActive(data.Entitlements, os.time())
	for id, def in Cosmetics do
		if data.Unlocks[`Cosmetic_{id}`] or (def.club and club) then
			table.insert(owned, id)
		end
	end
	table.sort(owned)
	player:SetAttribute("OwnedCosmetics", table.concat(owned, ","))
	for _, slot in SLOTS do
		local worn = data.Cosmetics[slot]
		local def = Cosmetics[worn]
		if def and def.club and not club then
			data.Cosmetics[slot] = "" -- A23: club cosmetics only while the club is active
			worn = ""
		end
		player:SetAttribute(`Cosmetic{slot}`, if worn ~= "" then worn else nil)
	end
end

-- Placeholder look for worn cosmetics: a hat on the head, robe dye on the body.
local function applyLook(player: Player)
	local data = DataService:GetData(player)
	local character = player.Character
	if not data or not character then
		return
	end
	local head = character:FindFirstChild("Head") :: BasePart?
	local old = character:FindFirstChild("CosmeticHat")
	if old then
		old:Destroy()
	end
	local hat = Cosmetics[data.Cosmetics.Hat]
	if hat and head then
		local part = Instance.new("Part")
		part.Name = "CosmeticHat"
		part.Size = Vector3.new(1.6, 1.6, 1.6)
		part.Color = hat.color or Color3.new(0.3, 0.2, 0.5)
		part.Material = Enum.Material.Fabric
		part.CanCollide = false
		part.CanQuery = false
		part.Massless = true
		part.CFrame = head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.7, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = part
		weld.Parent = part
		part.Parent = character
	end
	-- M12.9: a wand in the right hand while a wand skin is worn (look only)
	local oldWand = character:FindFirstChild("CosmeticWand")
	if oldWand then
		oldWand:Destroy()
	end
	local wand = Cosmetics[data.Cosmetics.WandSkin or ""]
	local hand = (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")) :: BasePart?
	if wand and hand then
		local part = Instance.new("Part")
		part.Name = "CosmeticWand"
		part.Size = Vector3.new(0.18, 0.18, 1.6)
		part.Color = wand.color or Color3.new(0.5, 0.35, 0.2)
		part.Material = if wand.paid then Enum.Material.Neon else Enum.Material.Wood
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, -0.6)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = part
		weld.Parent = part
		part.Parent = character
	end
	local dye = Cosmetics[data.Cosmetics.Dye]
	local colors = character:FindFirstChildOfClass("BodyColors")
	if dye and dye.color and colors then
		colors.TorsoColor3 = dye.color
		colors.LeftArmColor3 = dye.color
		colors.RightArmColor3 = dye.color
	end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function UnlockService:Has(player: Player, unlockId: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and data.Unlocks[unlockId] == true
end

-- Grants an unlock (no-op if owned). `reason` is shown to the player.
function UnlockService:Grant(player: Player, unlockId: string, reason: string?): boolean
	local data = DataService:GetData(player)
	if not data or data.Unlocks[unlockId] then
		return false
	end
	data.Unlocks[unlockId] = true
	if reason then
		Notify:FireClient(player, reason, "good")
	end
	-- Every lore page found: the Lorekeeper title
	if string.sub(unlockId, 1, 5) == "Lore_" then
		local all = true
		for index in Lore do
			all = all and data.Unlocks[`Lore_{index}`] == true
		end
		if all then
			UnlockService:Grant(
				player,
				"Cosmetic_TitleLorekeeper",
				"Lore book complete! Title unlocked: Lorekeeper of Hollowmere"
			)
		end
	end
	replicate(player, data)
	return true
end

-- Ids of the unlocks with this prefix ("Furniture_" -> blueprints owned).
function UnlockService:List(player: Player, prefix: string): { string }
	local data = DataService:GetData(player)
	local result: { string } = {}
	for id in (if data then data.Unlocks else {}) :: { [string]: boolean } do
		if string.sub(id, 1, #prefix) == prefix then
			table.insert(result, string.sub(id, #prefix + 1))
		end
	end
	table.sort(result)
	return result
end

function UnlockService:GetWorn(player: Player, slot: string): string?
	local data = DataService:GetData(player)
	local worn = data and data.Cosmetics[slot]
	return if worn and worn ~= "" then worn else nil
end

-- Moves Unlock items that made it home out of the stash into Unlocks.
local function collectFromStash(player: Player)
	local stash: { any } = table.clone(InventoryService:GetStash(player))
	for _, item in stash do
		local template = Items[item.id]
		if template and template.kind == "Unlock" and template.unlockId then
			if InventoryService:TakeFromStash(player, item.uid) then
				local isNew = UnlockService:Grant(player, template.unlockId, `Unlocked: {template.displayName}`)
				if not isNew then
					Notify:FireClient(
						player,
						Text.format("Unlock.YouAlreadyHad", { displayName = template.displayName }),
						"info"
					)
				end
			end
		end
	end
end

-- 0.46 WP11: unlock items made at home (crafted furniture blueprints) are
-- recorded at once, not at the next load / run end.
function UnlockService:CollectFromStash(player: Player)
	collectFromStash(player)
end

local function onRequestEquipCosmetic(player: Player, slot: unknown, cosmeticId: unknown)
	if typeof(slot) ~= "string" or not table.find(SLOTS, slot) or typeof(cosmeticId) ~= "string" then
		return
	end
	if #(cosmeticId :: string) > 40 or not canEquip(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	if cosmeticId ~= "" then
		local def = Cosmetics[cosmeticId :: string]
		local club = def and def.club and MonetizationRules.clubActive(data.Entitlements, os.time())
		if not def or def.slot ~= slot or not (data.Unlocks[`Cosmetic_{cosmeticId}`] or club) then
			return
		end
	end
	if
		(slot == "Trail" or slot == "BroomSkin")
		and (not BuildingService or BuildingService:GetLevel(player, "BroomShed") <= 0)
	then
		Notify:FireClient(player, Text.get("Unlock.ChangeBroomSkinsAnd"), "bad")
		return
	end
	data.Cosmetics[slot :: string] = cosmeticId
	replicate(player, data)
	applyLook(player)
end

function UnlockService:Init(registry)
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	BuildingService = registry.BuildingService
end

function UnlockService:Start()
	Net.get("RequestEquipCosmetic").OnServerEvent:Connect(onRequestEquipCosmetic)
	InventoryService:OnInventoryLoaded(function(player, data)
		replicate(player, data)
		collectFromStash(player)
		applyLook(player)
	end)
	RaidService:OnRunEnded(function(player)
		task.defer(collectFromStash, player) -- after the bag moved into the stash
	end)
	local function onPlayer(player: Player)
		player.CharacterAppearanceLoaded:Connect(function()
			applyLook(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return UnlockService
