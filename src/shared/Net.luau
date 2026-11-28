--!strict
-- Every RemoteEvent in the game is declared here and nowhere else.
-- Server creates them, client waits for them. If a remote isn't in this
-- list, it doesn't exist. That keeps the attack surface auditable.
--
-- Naming rule:  Client -> Server remotes are REQUESTS (intent only).
--               Server -> Client remotes are FACTS (results to display).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAMES = {
	-- client -> server
	"RequestCast", -- (slot: number, aimPoint: Vector3, seq: number)
	"RequestEquip", -- (uid: string, kind: "Spell"|"Armor"|"Bag", index: number)  index only matters for Spell
	"RequestUnequip", -- (kind: "Spell"|"Armor"|"Bag", index: number)

	-- server -> client
	"SpellCast", -- (caster: Player, spellId: string, origin: Vector3, direction: Vector3, seq: number)
	"SpellEnded", -- (caster: Player, seq: number, endPoint: Vector3, hit: boolean)
	"CastRejected", -- (seq: number, reason: string)
	"InventorySnapshot", -- (snapshot: { stash, stashSlots, equipped }) full state, sent on load and after every change
}

local FOLDER_NAME = "Remotes"
local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in REMOTE_NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local Net = {}

function Net.get(name: string): RemoteEvent
	local remote = folder:WaitForChild(name, 10)
	assert(remote and remote:IsA("RemoteEvent"), `Unknown remote: {name}`)
	return remote
end

return Net
