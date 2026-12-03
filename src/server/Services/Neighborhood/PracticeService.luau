--!strict
-- Owns the Practice Yard (UPDATE_0.2 §5): training dummies in the
-- Neighborhood that show the damage per second they take, and a practice
-- loadout: with a Practice Yard you may load any spell you own (a tome in
-- your stash or equipped) and cast it here for free (SpellService asks
-- IsPracticing). The dummies are guards-like NPCs (tag Npc) that never die.
-- Placement: parts tagged "PracticeDummy" (NeighborhoodBuilderService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Spells = require(Shared.Config.Spells)
local PlayerConfig = require(Shared.Config.Player)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local RateLimit = require(Util.RateLimit)

local PracticeService = {}

local BuildingService: any
local InventoryService: any
local PlayerStateService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)
local practicing: { [Player]: boolean } = {}

local DUMMY_HEALTH = 100000
local DPS_WINDOW = 3 -- seconds of damage averaged for the readout

local function spawnDummy(stand: BasePart)
	local model = Instance.new("Model")
	model.Name = "Training Dummy"
	local root = Build.part(
		model,
		"HumanoidRootPart",
		Vector3.new(2, 2, 1),
		stand.CFrame * CFrame.new(0, 4, 0),
		Color3.fromRGB(170, 140, 90),
		Enum.Material.Fabric
	)
	root.Transparency = 1
	root.Anchored = true
	local body = Build.part(
		model,
		"Torso",
		Vector3.new(2.5, 4, 1.5),
		root.CFrame,
		Color3.fromRGB(170, 140, 90),
		Enum.Material.Fabric
	)
	body.Anchored = true
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = DUMMY_HEALTH
	humanoid.Health = DUMMY_HEALTH
	humanoid.DisplayName = "Training Dummy"
	humanoid.Parent = model
	model.PrimaryPart = root
	CollectionService:AddTag(model, MapTags.Npc)
	model.Parent = workspace
	Build.sign(body, "DPS: 0", Color3.new(1, 1, 1), { width = 120, height = 30, maxDistance = 70 })
	local label = (body:FindFirstChildOfClass("BillboardGui") :: BillboardGui):FindFirstChildOfClass(
			"TextLabel"
		) :: TextLabel

	local hits: { { at: number, amount: number } } = {}
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last then
			table.insert(hits, { at = os.clock(), amount = last - health })
		end
		last = health
		if health < DUMMY_HEALTH * 0.5 then
			humanoid.Health = DUMMY_HEALTH -- never dies
			last = DUMMY_HEALTH
		end
	end)
	task.spawn(function()
		while model.Parent do
			task.wait(0.5)
			local now, total = os.clock(), 0
			for i = #hits, 1, -1 do
				if now - hits[i].at > DPS_WINDOW then
					table.remove(hits, i)
				else
					total += hits[i].amount
				end
			end
			label.Text = `DPS: {math.floor(total / DPS_WINDOW + 0.5)}`
		end
	end)
end

-- Spell ids of the tomes this player owns (stash + equipped).
local function ownedSpells(player: Player): { [string]: boolean }
	local owned: { [string]: boolean } = {}
	local function add(item: any)
		local template = item and Items[item.id]
		if template and template.kind == "Spell" and template.spellId then
			owned[template.spellId] = true
		end
	end
	for _, item in InventoryService:GetStash(player) do
		add(item)
	end
	local equipped = InventoryService:GetEquipped(player)
	for _, item in (if equipped then equipped.Spells else {}) :: { any } do
		add(item)
	end
	return owned
end

-- Is this player casting with a free practice loadout right now?
function PracticeService:IsPracticing(player: Player): boolean
	return practicing[player] == true
end

-- RequestPracticeLoadout({ spellIds } | nil): load owned spells, or go back to your gear.
local function onRequestPracticeLoadout(player: Player, spellIds: unknown)
	if not canRequest(player) then
		return
	end
	if spellIds == nil then
		practicing[player] = nil
		PlayerStateService:SetLoadoutOverride(player, nil)
		return
	end
	if typeof(spellIds) ~= "table" then
		return
	end
	-- A plain list of at most MaxSpellSlots entries (0.25 WP5: `#` alone let a
	-- dictionary with any number of keys through)
	local entries = 0
	for key in spellIds :: { [any]: any } do
		entries += 1
		if typeof(key) ~= "number" or entries > PlayerConfig.MaxSpellSlots then
			return
		end
	end
	if entries ~= #(spellIds :: { any }) then
		return
	end
	if BuildingService:GetLevel(player, "PracticeYard") <= 0 then
		Notify:FireClient(player, Text.get("Practice.BuildAPracticeYard"), "bad")
		return
	end
	local owned = ownedSpells(player)
	local loadout: { string } = {}
	for _, id in spellIds :: { any } do
		if typeof(id) ~= "string" or not Spells[id] or not owned[id] then
			return
		end
		table.insert(loadout, id)
	end
	practicing[player] = true
	PlayerStateService:SetLoadoutOverride(player, loadout)
	Notify:FireClient(player, Text.get("Practice.PracticeLoadoutReadyCasting"), "good")
end

function PracticeService:Init(registry)
	BuildingService = registry.BuildingService
	InventoryService = registry.InventoryService
	PlayerStateService = registry.PlayerStateService
end

function PracticeService:Start()
	Net.get("RequestPracticeLoadout").OnServerEvent:Connect(onRequestPracticeLoadout)
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if stand:IsA("BasePart") then
			spawnDummy(stand)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		practicing[player] = nil
	end)
end

return PracticeService
