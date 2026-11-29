--!strict
-- Zone spells: an area that lasts `duration` (Blizzard, Static Field, Mist
-- Veil, Sanctuary, Gravity Well). A visible sphere marks it.
--   damage + statuses : applied to enemies inside once per second
--   interrupt         : breaks enemies' channels while they're inside
--   blocksVision      : the sphere blocks normal raycasts (guards, aiming)
--                       but not spells (CollisionGroups.SpellVision)
--   blocksProjectiles : no projectile crosses the edge (Objects.crossesBarrier)
--   castPenalty       : enemies who cast inside take that damage (SpellService)
--   pull              : drags enemies toward the center

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollisionGroups = require(ReplicatedStorage.Shared.Util.CollisionGroups)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)
local Area = require(script.Parent.Area)

local Zone = {}

local PULL_TICK = 0.1

function Zone.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local center, reason = Area.centerOf(cast)
	if not center then
		return false, reason
	end
	local radius = spell.radius :: number
	local duration = spell.duration :: number
	local sphere = Context.visualPart(
		spell.id,
		Vector3.one * radius * 2,
		CFrame.new(center),
		spell.color,
		if spell.blocksVision then 0.15 else 0.75
	)
	sphere.Shape = Enum.PartType.Ball
	sphere.Material = if spell.blocksVision then Enum.Material.SmoothPlastic else Enum.Material.ForceField
	if spell.blocksVision then
		sphere.CanQuery = true -- blocks guard line of sight and aiming...
		sphere.CollisionGroup = CollisionGroups.SpellVision -- ...but not spells
	end

	local connection: RBXScriptConnection? = nil
	local remove = Objects.add({
		kind = "Zone",
		spellId = spell.id,
		owner = cast.player,
		position = center,
		radius = radius,
		blocksProjectiles = spell.blocksProjectiles,
		castPenalty = spell.castPenalty,
		destroy = function()
			if connection then
				connection:Disconnect()
			end
			sphere:Destroy()
		end,
	})

	local ticks = spell.damage ~= nil or spell.statuses ~= nil or spell.interrupt == true
	local tickElapsed = 1 -- first tick right away
	local pullElapsed = 0
	local lived = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		lived += dt
		if lived >= duration then
			remove()
			return
		end
		if ticks then
			tickElapsed += dt
			if tickElapsed >= 1 then
				tickElapsed -= 1
				Context.hitRadius(ctx, cast.player, spell, center, radius, { origin = center })
			end
		end
		if spell.pull then
			pullElapsed += dt
			if pullElapsed >= PULL_TICK then
				pullElapsed = 0
				for _, humanoid in Context.inRadius(center, radius) do
					local root = Context.rootOf(humanoid)
					if root and Context.canAffect(ctx, cast.player, humanoid) then
						local toCenter = center - root.Position
						local flat = Vector3.new(toCenter.X, 0, toCenter.Z)
						if flat.Magnitude > 1.5 then
							ctx.impulse(humanoid, flat.Unit * spell.pull)
						end
					end
				end
			end
		end
	end)
	return true
end

return Zone
