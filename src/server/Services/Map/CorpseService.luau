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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Watch = require(Shared.Config.Watch)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ItemRules = require(Shared.Util.ItemRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Remains = require(Util.Remains)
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
	if StateService:IsPolice(player) then
		local count = Remains.confiscate(ledger, bagId)
		removePart(bagId)
		if count > 0 then
			Notify:FireClient(player, `Confiscated {count} item(s) for the Watch evidence locker.`, "info")
		end
		return
	end
	if not StateService:CanLoot(player) then
		Notify:FireClient(player, "Only Red wizards loot remains.", "info")
		return
	end
	local taken = Remains.take(ledger, bagId, os.time(), function(item)
		return InventoryService:AddToBag(player, item)
	end)
	if not ledger.bags[bagId] then
		removePart(bagId)
	end
	if #taken == 0 then
		Notify:FireClient(player, "Your bag is full.", "info")
		return
	end
	local found = {}
	for _, item in taken do
		table.insert(found, {
			id = item.id,
			c = item.c,
			uid = item.uid,
			rarity = ItemRules.rarityOf({ id = item.id }),
			value = ItemRules.sellPrice(item :: any) or 0,
		})
	end
	LootFound:FireClient(player, found)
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
	local part = Build.part(
		remainsFolder(),
		"Remains",
		Vector3.new(2.4, 1.2, 2.4),
		CFrame.new(root.Position - Vector3.new(0, 2, 0)),
		Color3.fromRGB(90, 70, 60),
		Enum.Material.Fabric
	)
	part.CanCollide = false
	part:SetAttribute("RemainsOf", player.UserId)
	part:SetAttribute("ExpiresAt", bag.expires)
	local bagId = bag.id
	local prompt = Prompts.create(part, {
		actionText = "Search remains",
		objectText = player.DisplayName,
		maxDistance = Watch.CorpseRange,
		holdDuration = 1,
	})
	Prompts.onTriggered(prompt, function(searcher: Player)
		onSearch(bagId, searcher)
	end)
	parts[bagId] = part
end

function CorpseService:Init(registry)
	InventoryService = registry.InventoryService
	StateService = registry.StateService
	RaidService = registry.RaidService
end

function CorpseService:Start()
	InventoryService:OnRunItemsLost(onLost)
	task.spawn(function()
		while true do
			task.wait(5)
			for _, id in Remains.expire(ledger, os.time()) do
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
