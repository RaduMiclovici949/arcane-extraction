--!strict
-- Summon spells: temporary server-owned things.
--   Decoy     : a copy of your character runs forward (Illusion). It has a
--               Humanoid, so spells can hit (and pop) it.
--   Owl       : a scouting owl YOU fly for a while (client OwlController);
--               your character is rooted meanwhile. Leashed to `range`.
--   MimicTrap : a fake chest; whoever (enemy) opens it takes the payload.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)
local Prompts = require(script.Parent.Parent.Util.Prompts)

local Summon = {}

local DECOY_SPEED = 16

local function decoy(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local wasArchivable = cast.character.Archivable
	cast.character.Archivable = true
	local copy = cast.character:Clone()
	cast.character.Archivable = wasArchivable
	if not copy then
		return false, "NoCopy"
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("Highlight") or descendant.Name == "SpellShield" then
			descendant:Destroy()
		end
	end
	copy.Name = cast.player.DisplayName
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		copy:Destroy()
		return false, "NoCopy"
	end
	humanoid.WalkSpeed = DECOY_SPEED
	humanoid.MaxHealth = 30 -- [DEFAULT] pops after a hit or two
	humanoid.Health = 30
	CollectionService:AddTag(copy, MapTags.Npc)
	if FeatureFlags.isEnabled("Targeting048") then
		-- 0.48 targeting: an enemy's decoy is offered exactly like its caster
		-- (same eligibility and look), so assistance never tells them apart
		copy:SetAttribute("DecoyOf", cast.player.UserId)
	end
	copy.Parent = Objects.folder()
	root:SetNetworkOwner(nil)
	local look = Vector3.new(cast.aim.X - cast.root.Position.X, 0, cast.aim.Z - cast.root.Position.Z)
	local forward = if look.Magnitude > 0.01 then look.Unit else cast.root.CFrame.LookVector
	humanoid:MoveTo(root.Position + forward * DECOY_SPEED * (spell.duration :: number))
	local remove = Objects.add({
		kind = "Summon",
		spellId = spell.id,
		owner = cast.player,
		position = root.Position,
		radius = 3,
		destroy = function()
			copy:Destroy()
		end,
	})
	humanoid.Died:Once(function()
		ctx.fx(spell.id, "Burst", { position = root.Position, radius = 3 })
		remove()
	end)
	task.delay(spell.duration :: number, remove)
	return true
end

local function owl(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local start = cast.root.Position + Vector3.new(0, 4, 0)
	local bird = Instance.new("Part")
	bird.Name = `Owl_{cast.player.UserId}`
	bird.Shape = Enum.PartType.Ball
	bird.Size = Vector3.one * 2
	bird.Color = spell.color
	bird.Material = Enum.Material.Fabric
	bird.CanCollide = true
	bird.CanTouch = false
	bird.CFrame = CFrame.new(start)
	bird:SetAttribute("Owner", cast.player.UserId)
	bird:SetAttribute("EndsAt", workspace:GetServerTimeNow() + (spell.duration :: number))
	bird.Parent = Objects.folder()
	bird:SetNetworkOwner(cast.player) -- the caster's client flies it
	ctx.Status:Apply(cast.humanoid, "Root", { duration = spell.duration :: number, source = cast.player })

	local connection: RBXScriptConnection? = nil
	local remove = Objects.add({
		kind = "Summon",
		spellId = spell.id,
		owner = cast.player,
		position = start,
		radius = 2,
		destroy = function()
			if connection then
				connection:Disconnect()
			end
			bird:Destroy()
			ctx.Status:Remove(cast.humanoid, "Root")
		end,
	})
	local range = spell.range or 150
	connection = RunService.Heartbeat:Connect(function()
		if cast.humanoid.Health <= 0 or not bird.Parent then
			remove()
		elseif (bird.Position - start).Magnitude > range then
			bird.CFrame = CFrame.new(start + (bird.Position - start).Unit * (range - 2)) -- leash
			bird.AssemblyLinearVelocity = Vector3.zero
		end
	end)
	task.delay(spell.duration :: number, remove)
	return true
end

local function mimicTrap(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local point = Context.clampRange(cast.root.Position, cast.aim, spell.castRange or 12)
	local ground = Context.groundBelow(point, 20)
	if not ground then
		return false, "NoGround"
	end
	-- Looks like a normal house chest (placeholder: MapBuilder's HouseChest look)
	local chest = Instance.new("Part")
	chest.Name = "HouseChest"
	chest.Anchored = true
	chest.Size = Vector3.new(3, 2, 2)
	chest.Color = Color3.fromRGB(150, 100, 40)
	chest.Material = Enum.Material.Wood
	chest.CFrame = CFrame.new(ground + Vector3.new(0, 1.4, 0))
	chest.Parent = Objects.folder()
	local prompt = Prompts.create(chest, {
		actionText = "Search",
		objectText = "House Chest",
		holdDuration = 1,
		maxDistance = Maps.InteractRange,
	})
	local remove = Objects.add({
		kind = "Summon",
		spellId = spell.id,
		owner = cast.player,
		position = chest.Position,
		radius = 2,
		destroy = function()
			chest:Destroy()
		end,
	})
	Prompts.onTriggered(prompt, function(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or Context.isAlly(ctx, cast.player, humanoid) then
			ctx.notify(player, Text.get("Summon.ThatsAMimicTrap"), "info")
			return
		end
		if Context.canAffect(ctx, cast.player, humanoid) then
			Context.hit(ctx, cast.player, spell, humanoid, { origin = chest.Position })
			ctx.fx(spell.id, "Burst", { position = chest.Position, radius = 4 })
			remove()
		else
			ctx.notify(player, Text.get("Summon.Empty"), "info")
		end
	end)
	task.delay(spell.duration :: number, remove)
	return true
end

local MODES: { [string]: (Context.Ctx, Context.Cast) -> (boolean, string?) } = {
	Decoy = decoy,
	Owl = owl,
	MimicTrap = mimicTrap,
}

function Summon.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local mode = MODES[cast.spell.mode or ""]
	if not mode then
		return false, "UnknownMode"
	end
	return mode(ctx, cast)
end

return Summon
