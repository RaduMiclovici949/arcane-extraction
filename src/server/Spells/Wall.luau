--!strict
-- Wall spells: a server-spawned wall at the aimed spot, across your line of
-- sight, for `duration` seconds (Flame Wall, Ice Wall, Thorn Barrier).
--   blocksMovement : solid (CanCollide)
--   blocksSpells   : projectiles and beams stop at it; otherwise it's in
--                    CollisionGroups.SpellPass and spells fly through
--   touchDps       : damage per second to enemies touching / crossing it

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollisionGroups = require(ReplicatedStorage.Shared.Util.CollisionGroups)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)

local Wall = {}

local TOUCH_TICK = 0.25
local TOUCH_MARGIN = 2 -- studs around the wall that count as touching

function Wall.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local point = Context.clampRange(cast.root.Position, cast.aim, spell.castRange :: number)
	local ground = Context.groundBelow(point, 40)
	if not ground then
		return false, "NoGround"
	end
	local look = ground - cast.root.Position
	local flat = Vector3.new(look.X, 0, look.Z)
	local facing = if flat.Magnitude > 0.01 then flat.Unit else cast.root.CFrame.LookVector
	local height = spell.height :: number
	local size = Vector3.new(spell.length :: number, height, spell.thickness :: number)
	-- The wall's long side runs across the caster's view
	local cframe =
		CFrame.lookAt(ground + Vector3.new(0, height / 2, 0), ground + Vector3.new(0, height / 2, 0) + facing)

	-- 0.47A twin: two segments with a walkable gap between (Glacier Sentinel);
	-- structureHp: spells chip each segment until it breaks (Projectile)
	local segments: { BasePart } = {}
	local offsets: { number } = if spell.twin
		then { -((spell.length :: number) + spell.twin) / 2, ((spell.length :: number) + spell.twin) / 2 }
		else { 0 }
	for _, offset in offsets do
		local segment = Context.visualPart(
			spell.id,
			size,
			cframe * CFrame.new(offset, 0, 0),
			spell.color,
			if spell.blocksSpells then 0.2 else 0.45
		)
		segment.Material = if spell.id == "IceWall" or spell.id == "GlacierSentinel"
			then Enum.Material.Ice
			else Enum.Material.Neon
		segment.CanCollide = spell.blocksMovement == true
		segment.CanQuery = spell.blocksMovement == true or spell.blocksSpells == true
		segment.CollisionGroup = if spell.blocksSpells then "Default" else CollisionGroups.SpellPass
		if spell.structureHp then
			segment:SetAttribute("StructureHP", spell.structureHp)
			segment:GetAttributeChangedSignal("StructureHP"):Connect(function()
				local hp = segment:GetAttribute("StructureHP")
				if type(hp) == "number" and hp <= 0 then
					ctx.fx(spell.id, "Burst", { position = segment.Position, radius = 3 })
					segment:Destroy()
				end
			end)
		end
		table.insert(segments, segment)
	end

	local connection: RBXScriptConnection? = nil
	local remove = Objects.add({
		kind = "Wall",
		spellId = spell.id,
		owner = cast.player,
		position = cframe.Position,
		radius = (spell.length :: number) * #offsets / 2 + (spell.twin or 0),
		destroy = function()
			if connection then
				connection:Disconnect()
			end
			for _, segment in segments do
				segment:Destroy()
			end
		end,
	})

	local lived = 0
	local touchElapsed = 0
	local half = size / 2 + Vector3.one * TOUCH_MARGIN
	connection = RunService.Heartbeat:Connect(function(dt)
		lived += dt
		if lived >= (spell.duration :: number) then
			remove()
			return
		end
		if spell.touchDps then
			touchElapsed += dt
			if touchElapsed >= TOUCH_TICK then
				touchElapsed = 0
				for _, humanoid in Context.inRadius(cframe.Position, size.Magnitude / 2 + TOUCH_MARGIN) do
					local root = Context.rootOf(humanoid)
					if root and Context.canAffect(ctx, cast.player, humanoid) then
						local localPos = cframe:PointToObjectSpace(root.Position)
						if
							math.abs(localPos.X) <= half.X
							and math.abs(localPos.Y) <= half.Y
							and math.abs(localPos.Z) <= half.Z
						then
							Context.hit(
								ctx,
								cast.player,
								spell,
								humanoid,
								{ damage = spell.touchDps * TOUCH_TICK, origin = cframe.Position }
							)
						end
					end
				end
			end
		end
	end)
	ctx.fx(spell.id, "Burst", { position = ground, radius = (spell.length :: number) / 2 })
	return true
end

return Wall
