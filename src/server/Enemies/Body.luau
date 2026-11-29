--!strict
-- Placeholder NPC body (enemies, constables, townsfolk, quest givers):
-- invisible root + welded block body (Build.attached: no collision or mass
-- of their own, but spells still hit them). HipHeight lets the Humanoid walk
-- without animated legs. `size` scales the whole model.

local Build = require(script.Parent.Parent.Util.Build)

export type BodySpec = {
	name: string,
	color: Color3,
	health: number,
	walkSpeed: number,
	size: number?,
	showHealth: boolean?,
}

local Body = {}

function Body.build(spec: BodySpec, position: Vector3): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	model.Name = spec.name
	local fabric = Enum.Material.Fabric
	local root = Build.part(
		model,
		"HumanoidRootPart",
		Vector3.new(2, 2, 1),
		CFrame.new(position + Vector3.new(0, 3, 0)),
		spec.color,
		fabric
	)
	root.Anchored = false -- the Humanoid moves it
	root.Transparency = 1
	Build.attached(model, root, "Torso", Vector3.new(2.4, 2.6, 1.4), CFrame.new(0, 0.2, 0), spec.color, fabric)
	Build.attached(
		model,
		root,
		"Head",
		Vector3.new(1.6, 1.6, 1.6),
		CFrame.new(0, 2.3, 0),
		Color3.fromRGB(225, 195, 165),
		fabric
	)
	Build.attached(model, root, "Hood", Vector3.new(1.9, 1.2, 1.9), CFrame.new(0, 3, 0), spec.color, fabric)
	for _, x in { -0.6, 0.6 } do
		Build.attached(
			model,
			root,
			"Leg",
			Vector3.new(0.9, 2, 1),
			CFrame.new(x, -2, 0),
			Color3.fromRGB(40, 35, 35),
			fabric
		)
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.MaxHealth = spec.health
	humanoid.Health = spec.health
	humanoid.WalkSpeed = spec.walkSpeed
	humanoid.DisplayName = spec.name
	humanoid.HealthDisplayType = if spec.showHealth == false
		then Enum.HumanoidHealthDisplayType.AlwaysOff
		else Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model
	model.PrimaryPart = root
	if spec.size and spec.size ~= 1 then
		model:ScaleTo(spec.size)
		humanoid.HipHeight = 2 * spec.size
	end
	return model, humanoid, root
end

return Body
