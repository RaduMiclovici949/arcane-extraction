--!strict
-- 0.47 E OB-E-30a: the body of a permanent boss (Config/BossBodies047): the
-- same invisible AI root + Humanoid as Enemies/Body (so AIService, attacks,
-- telegraphs, hit checks and the encounter scripts work unchanged), dressed
-- with the boss's own greybox rig (Util/Build parts welded to the root: no
-- collision or mass of their own, spells still hit them) or with a drop-in
-- art Model.
--   * The root keeps the stand-in Guards type's size (`spec.size`), so the
--     AI's melee / aggro distances (root to root) are exactly as before;
--     only the welded visuals use the body's own scale.
--   * Drop-in (founder FA-0.47-08: real models are the 0.5 visual update):
--     a Model named by the boss key in ServerStorage.BossAssets (then
--     MapAssets) replaces the greybox automatically. Its PrimaryPart (else
--     its pivot) is put on the boss's ground point, front = -Z; it is used
--     at its own size. Name its focal part "Head" for the intent markers.
--   * The model carries BossBodyKey and BossBody ("greybox" | "asset").

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossBodies = require(ReplicatedStorage.Shared.Config.BossBodies047)
local Build = require(script.Parent.Parent.Util.Build)
local Body = require(script.Parent.Body)

export type Planned = {
	name: string, -- instance name ("Head" for the focal part)
	bossPart: string, -- the config part name
	shape: string, -- Enum.PartType name
	size: Vector3,
	offset: CFrame, -- from the AI root
	color: Color3,
	material: string, -- Enum.Material name
	prop: boolean,
}

local BossBody = {}

-- The greybox parts of `key` around a root of the stand-in's `rootScale`
-- (root center 3 x rootScale above the ground point). Pure; nil = no body.
function BossBody.plan(key: string, rootScale: number): { Planned }?
	local body = BossBodies.ById[key]
	if not body then
		return nil
	end
	local ground = CFrame.new(0, -3 * rootScale, 0)
	local out: { Planned } = {}
	for _, part in body.parts do
		local tilt = part.tilt or Vector3.zero
		table.insert(out, {
			name = if part.focal then "Head" else part.name,
			bossPart = part.name,
			shape = part.shape :: string,
			size = part.size * body.scale,
			offset = ground
				* CFrame.new(part.at * body.scale)
				* CFrame.Angles(math.rad(tilt.X), math.rad(tilt.Y), math.rad(tilt.Z)),
			color = body.palette[part.tone],
			material = if part.tone == "glow" then "Neon" else body.material,
			prop = part.prop == true,
		})
	end
	return out
end

-- The drop-in art Model of `key`, if one is in a BossAssets / MapAssets folder.
function BossBody.assetFor(key: string): Model?
	for _, folderName in BossBodies.AssetFolders do
		local folder = ServerStorage:FindFirstChild(folderName)
		local asset = folder and folder:FindFirstChild(key)
		if asset and asset:IsA("Model") then
			return asset
		end
	end
	return nil
end

local function weld(root: BasePart, part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = root
	joint.Part1 = part
	joint.Parent = part
end

local function dressAsset(model: Model, root: BasePart, asset: Model, ground: CFrame)
	local skin = asset:Clone()
	skin.Name = "Skin"
	local reference = skin.PrimaryPart
	if reference then
		local delta = ground * reference.CFrame:Inverse()
		for _, part in skin:GetDescendants() do
			if part:IsA("BasePart") then
				part.CFrame = delta * part.CFrame
			end
		end
	else
		skin:PivotTo(ground)
	end
	for _, part in skin:GetDescendants() do
		if part:IsA("BasePart") then
			weld(root, part)
		end
	end
	skin.Parent = model
end

local function dressGreybox(model: Model, root: BasePart, planned: { Planned })
	for _, p in planned do
		local part = Build.attached(model, root, p.name, p.size, p.offset, p.color, (Enum.Material :: any)[p.material])
		part.Shape = (Enum.PartType :: any)[p.shape]
		part:SetAttribute("BossPart", p.bossPart)
		if p.prop then
			part:SetAttribute("SignatureProp", true)
		end
	end
end

-- Builds the boss `key` at `position` (ground point). Returns nil (and
-- warns) when the key has no body: the caller refuses the spawn.
function BossBody.build(key: string, spec: Body.BodySpec, position: Vector3): (Model?, Humanoid?, BasePart?)
	local planned = BossBody.plan(key, spec.size or 1)
	if not planned then
		warn(`[BossBody] no Config/BossBodies047 body for {key}`)
		return nil, nil, nil
	end
	local rootScale = spec.size or 1
	local model = Instance.new("Model")
	model.Name = spec.name
	local root = Build.part(
		model,
		"HumanoidRootPart",
		Vector3.new(2, 2, 1) * rootScale,
		CFrame.new(position + Vector3.new(0, 3 * rootScale, 0)),
		spec.color,
		Enum.Material.Fabric
	)
	root.Anchored = false -- the Humanoid moves it
	root.Transparency = 1
	local asset = BossBody.assetFor(key)
	if asset then
		dressAsset(model, root, asset, CFrame.new(position))
		model:SetAttribute("BossBody", "asset")
	else
		dressGreybox(model, root, planned)
		model:SetAttribute("BossBody", "greybox")
	end
	model:SetAttribute("BossBodyKey", key)
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2 * rootScale
	humanoid.MaxHealth = spec.health
	humanoid.Health = spec.health
	humanoid.WalkSpeed = spec.walkSpeed
	humanoid.DisplayName = spec.name
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model
	model.PrimaryPart = root
	return model, humanoid, root
end

return table.freeze(BossBody)
