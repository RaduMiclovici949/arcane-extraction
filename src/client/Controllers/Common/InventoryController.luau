--!strict
-- Caches the latest InventorySnapshot from the server (display only) and
-- sends equip / pack requests. Other controllers read Get() or listen with
-- OnChanged(). The server re-checks every request.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

export type ItemInstance = { uid: string, id: string, tier: number, bound: boolean? }
export type Snapshot = {
	stash: { ItemInstance },
	stashSlots: number,
	equipped: { Spells: { ItemInstance | false }, Armor: ItemInstance | false, Bag: ItemInstance | false },
	carried: { ItemInstance },
	packed: { ItemInstance },
	bagSlots: number,
	gearScore: number,
	inRun: boolean,
	spellSlots: number, -- unlocked spell slots (2-4)
}

local InventoryController = {}

local current: Snapshot? = nil
local callbacks: { (Snapshot) -> () } = {}

local RequestEquip = Net.get("RequestEquip")
local RequestUnequip = Net.get("RequestUnequip")
local RequestPack = Net.get("RequestPack")
local RequestUnpack = Net.get("RequestUnpack")

function InventoryController:Get(): Snapshot?
	return current
end

-- Runs now if a snapshot already arrived, then on every change.
function InventoryController:OnChanged(callback: (Snapshot) -> ())
	table.insert(callbacks, callback)
	if current then
		task.spawn(callback, current)
	end
end

function InventoryController:Equip(uid: string, kind: string, index: number?)
	RequestEquip:FireServer(uid, kind, index or 1)
end

function InventoryController:Unequip(kind: string, index: number?)
	RequestUnequip:FireServer(kind, index or 1)
end

function InventoryController:Pack(uid: string)
	RequestPack:FireServer(uid)
end

function InventoryController:Unpack(uid: string)
	RequestUnpack:FireServer(uid)
end

function InventoryController:Start()
	Net.get("InventorySnapshot").OnClientEvent:Connect(function(snapshot: Snapshot)
		current = snapshot
		for _, callback in callbacks do
			task.spawn(callback, snapshot)
		end
	end)
end

return InventoryController
