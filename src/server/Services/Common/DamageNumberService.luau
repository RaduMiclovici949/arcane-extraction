--!strict
-- Damage numbers (0.46 WP16, M5.17). A fact, not a decision: after
-- CombatService applied a hit, the attacker (a player) is told what they
-- dealt and the victim (a player) what they took, at the victim's position.
-- Nobody else is told, so numbers never reveal other fights. Display only:
-- DamageNumberController (Settings: "Damage numbers" HUD toggle).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local DamageNumberService = {}

local CombatService: any
local DamageFact = Net.get("DamageFact")

function DamageNumberService:Init(registry)
	CombatService = registry.CombatService
end

function DamageNumberService:Start()
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local amount = info.effective
		if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
			return
		end
		local model = humanoid.Parent
		local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local position = if root then root.Position else nil
		if not position then
			return
		end
		local shown = math.max(1, math.floor(amount + 0.5))
		local source = info.source
		if typeof(source) == "Instance" and source:IsA("Player") and source.Parent == Players then
			DamageFact:FireClient(source, position, shown, "dealt")
		end
		local victim = Players:GetPlayerFromCharacter(model)
		if victim and victim ~= source then
			DamageFact:FireClient(victim, position, shown, "taken")
		end
	end)
end

return DamageNumberService
