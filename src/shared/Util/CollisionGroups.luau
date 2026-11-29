--!strict
-- Collision groups used by the server. Call ensure() before using a group
-- name (it is idempotent, so every service that needs it can call it).
--
--   Character  : every player character
--   Ghost      : characters of ghosts. Pass through characters and other ghosts,
--                still blocked by the world. Spell projectiles ignore them.
--   Projectile : used only by spell raycasts (RaycastParams.CollisionGroup)
--   SpellPass  : spell walls that spells fly through (Flame Wall, Thorn Barrier)
--   SpellVision: smoke / blizzard clouds. Block normal raycasts (guard line of
--                sight, aiming) but not spells, and nobody bumps into them.

local PhysicsService = game:GetService("PhysicsService")

local CollisionGroups = {
	Character = "Character",
	Ghost = "Ghost",
	Projectile = "Projectile",
	SpellPass = "SpellPass",
	SpellVision = "SpellVision",
}

local done = false

function CollisionGroups.ensure()
	if done then
		return
	end
	done = true
	local all = {
		CollisionGroups.Character,
		CollisionGroups.Ghost,
		CollisionGroups.Projectile,
		CollisionGroups.SpellPass,
		CollisionGroups.SpellVision,
	}
	for _, name in all do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Ghost, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Character, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Projectile, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SpellPass, CollisionGroups.Projectile, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.SpellVision, CollisionGroups.Projectile, false)
end

-- Puts every part of a character into a group (call again after accessories load).
function CollisionGroups.setCharacter(character: Model, group: string)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = group
		end
	end
end

return CollisionGroups
