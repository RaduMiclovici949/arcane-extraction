--!strict
-- A training dummy on a stand (UPDATE_0.2 §5 Practice Yard; 0.46 RB.3
-- tutorial Attack step in the Tavern). Guard-like NPC (tag Npc) that never
-- dies and shows the damage per second it takes. Placement: parts tagged
-- "PracticeDummy" (Neighborhood Practice Yard, Tavern training corner).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapTags = require(ReplicatedStorage.Shared.Util.MapTags)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Build = require(script.Parent.Build)

local TrainingDummy = {}

local DUMMY_HEALTH = 100000
local DPS_WINDOW = 3 -- seconds of damage averaged for the readout

function TrainingDummy.spawn(stand: BasePart): Model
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
	if FeatureFlags.isEnabled("Targeting048") then
		model:SetAttribute("TrainingDummy", true) -- 0.48 targeting: always a practice target
	end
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
	return model
end

-- Spawns a dummy on every tagged stand under `within` (or everywhere).
function TrainingDummy.spawnAll(within: Instance?): number
	local count = 0
	for _, stand in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if stand:IsA("BasePart") and (within == nil or stand:IsDescendantOf(within)) then
			TrainingDummy.spawn(stand)
			count += 1
		end
	end
	return count
end

return TrainingDummy
