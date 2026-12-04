--!strict
-- 0.48 WP04 gameplay feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Owns nothing and decides nothing. It turns two combat facts the client
-- cannot see into presentation facts, after CombatService has already
-- resolved the hit:
--   * "combo": an approved spell combo applied (Config/Spells `combo`,
--     Context.hit marks DamageInfo.combo) -> to the caster and the victim
--   * "evade": a hit the Dodge roll's i-frames ignored (CombatService:OnEvaded)
--     -> to the dodger and the attacker
-- Facts go only to the two players involved (like DamageFact), at most one
-- per player and kind every MIN_GAP seconds. Clients: CombatFeedbackController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)

local FeedbackService = {}

local CombatService: any
local StatusService: any
local FeedbackFact = Net.get("FeedbackFact")

local MIN_GAP = 0.2 -- [DEFAULT] (0.48 autonomous design) presentation dedupe
local last: { [Player]: { [string]: number } } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Feedback048")
end

local function rootPosition(humanoid: Humanoid): Vector3?
	local model = humanoid.Parent
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function send(player: Player?, kind: string, fact: { [string]: any })
	if not player or player.Parent ~= Players then
		return
	end
	local now = os.clock()
	local mine = last[player]
	if not mine then
		mine = {}
		last[player] = mine
	end
	if now - (mine[kind] or -math.huge) < MIN_GAP then
		return
	end
	mine[kind] = now
	FeedbackFact:FireClient(player, fact)
end

local function onDamaged(humanoid: Humanoid, info: any)
	if type(info.combo) ~= "string" or not enabled() then
		return
	end
	local at = rootPosition(humanoid)
	if not at then
		return
	end
	local fact = { kind = "combo", at = at, element = info.combo, spellId = info.spellId }
	local source = if typeof(info.source) == "Instance" and info.source:IsA("Player") then info.source else nil
	send(source, "combo", fact)
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if victim ~= source then
		send(victim, "combo", fact)
	end
end

local function onEvaded(humanoid: Humanoid, info: any)
	if not enabled() or not StatusService:Has(humanoid, "Dodge") then
		return -- only the dodge roll's i-frames read as a dodge
	end
	local at = rootPosition(humanoid)
	if not at then
		return
	end
	local fact = { kind = "evade", at = at }
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	send(victim, "evade", fact)
	local source = if typeof(info.source) == "Instance" and info.source:IsA("Player") then info.source else nil
	if source ~= victim then
		send(source, "evade", fact)
	end
end

function FeedbackService:Init(registry)
	CombatService = registry.CombatService
	StatusService = registry.StatusService
end

function FeedbackService:Start()
	CombatService:OnDamaged(onDamaged)
	CombatService:OnEvaded(onEvaded)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return FeedbackService
