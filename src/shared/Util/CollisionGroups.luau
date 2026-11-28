--!strict
-- Collision groups used by the server. Call ensure() before using a group
-- name (it is idempotent, so every service that needs it can call it).
--
--   Character  : every player character
--   Ghost      : characters of ghosts. Pass through characters and other ghosts,
--                still blocked by the world. Spell projectiles ignore them.
--   Projectile : used only by spell raycasts (RaycastParams.CollisionGroup)

local PhysicsService = game:GetService("PhysicsService")

local CollisionGroups = {
	Character = "Character",
	Ghost = "Ghost",
	Projectile = "Projectile",
}

local done = false

function CollisionGroups.ensure()
	if done then
		return
	end
	done = true
	for _, name in { CollisionGroups.Character, CollisionGroups.Ghost, CollisionGroups.Projectile } do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Ghost, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Character, false)
	PhysicsService:CollisionGroupSetCollidable(CollisionGroups.Ghost, CollisionGroups.Projectile, false)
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
