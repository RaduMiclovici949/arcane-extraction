--!strict
-- 0.46 WP16 M4.15 / M4.10: lootable remains. Owner of the live Remains ledger
-- in this Map server (Util/Remains). Inert while the CrimePolicy flag is off.
--
-- When a Red death takes run items (InventoryService:OnRunItemsLost, same
-- frame, before Sigil settlement), the eligible ones (not bound, not in the
-- Restoration Sigil snapshot) lie where the wizard fell for
-- Config/Watch.CorpseSeconds behind a "Search remains" prompt:
--   * a Red wizard takes what fits in their bag (one step per item);
--   * an on-duty Watch officer confiscates everything (never personal loot);
--   * Ghosts can't loot (looting is a Red action).
-- No remote: the server-checked prompt is the only way in.
--
-- 0.46 M7.3: RequestDropItem(uid) puts a bag item (not bound) on the ground
-- at your feet as a "drop" bag in the same ledger. Anyone in the run may pick
-- it up (no crime: it was given up); a Watch officer confiscates it instead
-- (officers never keep loot). 0.46 GC.C.2: ground bags last
-- Config/Watch.CorpseSeconds (300 s), never expire while someone is holding
-- the prompt, and every removal is logged with its reason (Remains log).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Watch = require(Shared.Config.Watch)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Identification = require(Shared.Util.Identification) -- 0.47 E OB-E-22 client copies
local Rarity = require(Shared.Config.Rarity)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Remains = require(Util.Remains)
local RateLimit = require(Util.RateLimit)
local Prompts = require(Util.Prompts)
local Build = require(Util.Build)

local CorpseService = {}

local InventoryService: any
local StateService: any
local RaidService: any
local Notify = Net.get("Notify")
local LootFound = Net.get("LootFound")

local ledger = Remains.new()
local parts: { [string]: BasePart } = {}
local busy: { [string]: number } = {} -- bag id -> players holding its prompt
local canDrop = RateLimit.new(0.5)
local folder: Folder? = nil

local function remainsFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local made = Instance.new("Folder")
	made.Name = "Remains"
	made.Parent = workspace
	folder = made
	return made
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function removePart(id: string)
	local part = parts[id]
	parts[id] = nil
	if part then
		part:Destroy()
	end
end

local function onSearch(bagId: string, player: Player)
	if not RaidService:IsInRun(player) then
		return
	end
	local bag = ledger.bags[bagId]
	if StateService:IsPolice(player) then
		local count = Remains.confiscate(ledger, bagId, os.time())
		removePart(bagId)
		if count > 0 then
			Notify:FireClient(player, Text.format("Corpse.ConfiscatedItemSFor", { count = count }), "info")
		end
		return
	end
	if bag and bag.kind ~= "drop" and not StateService:CanLoot(player) then
		Notify:FireClient(player, Text.get("Corpse.OnlyRedWizardsLoot"), "info")
		return
	end
	local taken = Remains.take(ledger, bagId, os.time(), function(item)
		return InventoryService:AddToBag(player, item)
	end)
	if not ledger.bags[bagId] then
		removePart(bagId)
	end
	if #taken == 0 then
		Notify:FireClient(player, Text.get("Corpse.YourBagIsFull"), "info")
		return
	end
	local found = {}
	for _, item in taken do
		table.insert(
			found,
			Identification.card(item, {
				id = item.id,
				c = item.c,
				uid = item.uid,
				rarity = ItemRules.rarityOf({ id = item.id }),
				value = ItemRules.sellPrice(item :: any) or 0,
			})
		)
	end
	LootFound:FireClient(player, found)
end

-- The ground part + prompt of a bag (remains or a dropped item).
local function place(bag: Remains.Bag, position: Vector3, label: string, objectText: string, color: Color3)
	local part = Build.part(
		remainsFolder(),
		if bag.kind == "drop" then "DroppedItem" else "Remains",
		if bag.kind == "drop" then Vector3.new(1.4, 1, 1.4) else Vector3.new(2.4, 1.2, 2.4),
		CFrame.new(position),
		color,
		Enum.Material.Fabric
	)
	part.CanCollide = false
	part:SetAttribute(if bag.kind == "drop" then "DroppedBy" else "RemainsOf", bag.owner)
	part:SetAttribute("ExpiresAt", bag.expires)
	local bagId = bag.id
	local prompt = Prompts.create(part, {
		actionText = label,
		objectText = objectText,
		maxDistance = Watch.CorpseRange,
		holdDuration = 1,
	})
	-- GC.C.2: a bag being searched is never swept away mid-interaction
	prompt.PromptButtonHoldBegan:Connect(function()
		busy[bagId] = (busy[bagId] or 0) + 1
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		local count = (busy[bagId] or 1) - 1
		if count > 0 then
			busy[bagId] = count
		else
			busy[bagId] = nil
		end
	end)
	Prompts.onTriggered(prompt, function(searcher: Player)
		onSearch(bagId, searcher)
	end)
	parts[bagId] = part
end

-- M7.3: drop one bag item on the ground. Returns why not (nil = dropped).
function CorpseService:Drop(player: Player, uid: string): string?
	if not RaidService:IsInRun(player) then
		return "you can only drop items during a run"
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return "you can't do that now"
	end
	local item: any = nil
	for _, carried in InventoryService:GetCarried(player) do
		if carried.uid == uid then
			item = carried
			break
		end
	end
	if not item then
		return "that isn't in your bag"
	elseif item.bound then
		return "bound items can't be dropped"
	end
	local taken = InventoryService:TakeFromBag(player, uid)
	if not taken then
		return "that isn't in your bag"
	end
	local bag = Remains.add(ledger, player.UserId, { taken }, os.time(), Watch.CorpseSeconds, "drop") :: Remains.Bag
	local name = Identification.name(taken)
	-- M6.12: a dropped item is a physical, recognizable object: rarity color,
	-- a glow and its name floating above it
	local rarity = ItemRules.rarityOf({ id = taken.id })
	local color = Rarity.Colors[rarity] or Color3.fromRGB(200, 170, 90)
	place(bag, root.Position + root.CFrame.LookVector * 3 - Vector3.new(0, 2.5, 0), "Pick up", name, color)
	local part = parts[bag.id]
	if part then
		part.Material = Enum.Material.Neon
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = part
		Build.sign(part, name, color, { width = 180, height = 30, maxDistance = 60 })
	end
	return nil
end

-- GC.C.2: the destruction log (newest last).
function CorpseService:Log(): { Remains.LogEntry }
	return ledger.log
end

local function onLost(player: Player, lost: { any }, data: any)
	if not FeatureFlags.isEnabled("CrimePolicy") or RaidService:IsPolice(player) then
		return
	end
	local insured: { [string]: boolean } = {}
	local sigils = data and data.Sigils
	if type(sigils) == "table" and sigils.RunId ~= "" and type(sigils.Items) == "table" then
		for _, item in sigils.Items do
			if type(item) == "table" and type(item.uid) == "string" then
				insured[item.uid] = true
			end
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return -- no body, no remains (the items are lost as before)
	end
	local bag =
		Remains.add(ledger, player.UserId, deepCopy(Remains.eligible(lost, insured)), os.time(), Watch.CorpseSeconds)
	if not bag then
		return
	end
	place(bag, root.Position - Vector3.new(0, 2, 0), "Search remains", player.DisplayName, Color3.fromRGB(90, 70, 60))
end

function CorpseService:Init(registry)
	InventoryService = registry.InventoryService
	StateService = registry.StateService
	RaidService = registry.RaidService
end

function CorpseService:Start()
	InventoryService:OnRunItemsLost(onLost)
	-- types -> ranges -> rate limit -> state -> rules
	Net.get("RequestDropItem").OnServerEvent:Connect(function(player: Player, uid: unknown)
		if typeof(uid) ~= "string" or #(uid :: string) > 64 or not canDrop(player) then
			return
		end
		local why = CorpseService:Drop(player, uid :: string)
		Notify:FireClient(
			player,
			if why then Text.format("Corpse.CantDrop", { why = why }) else Text.get("Corpse.DroppedAnyoneCanPick"),
			if why then "bad" else "info"
		)
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, id in Remains.expire(ledger, os.time(), busy) do
				busy[id] = nil
				removePart(id)
			end
		end
	end)
end

-- Live remains bags (tests, inspection).
function CorpseService:Count(): number
	local count = 0
	for _ in ledger.bags do
		count += 1
	end
	return count
end

return CorpseService
