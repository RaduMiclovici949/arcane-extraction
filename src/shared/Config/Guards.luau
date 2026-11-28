--!strict
-- AI guard types (DESIGN §4: "AI enemies guard some buildings").
-- Which buildings get guards: Config/MapBuildings `guards`.
-- New guard type = new entry here.

export type GuardDef = {
	displayName: string,
	health: number,
	walkSpeed: number,
	aggroRange: number, -- studs: sees Red players this close (needs line of sight)
	leashRange: number, -- studs from its post: gives up the chase beyond this
	attackRange: number, -- studs: melee reach
	damage: number, -- per hit (goes through CombatService, so armor plates absorb it)
	attackCooldown: number, -- seconds between hits
	color: Color3,
}

return table.freeze({
	-- [DEFAULT] all values
	Warden = table.freeze({
		displayName = "Library Warden",
		health = 120,
		walkSpeed = 13,
		aggroRange = 40,
		leashRange = 60,
		attackRange = 5.5,
		damage = 14,
		attackCooldown = 1.2,
		color = Color3.fromRGB(60, 80, 140),
	}),
	RestlessBones = table.freeze({ -- CONTENT_T1 §4: the Crypt, 70 HP, 10 dmg
		displayName = "Restless Bones",
		health = 70,
		walkSpeed = 12,
		aggroRange = 35,
		leashRange = 45,
		attackRange = 5,
		damage = 10,
		attackCooldown = 1,
		color = Color3.fromRGB(215, 205, 180),
	}),
	VaultKeeper = table.freeze({
		displayName = "Vault Keeper",
		health = 180,
		walkSpeed = 14,
		aggroRange = 45,
		leashRange = 70,
		attackRange = 6,
		damage = 20,
		attackCooldown = 1.1,
		color = Color3.fromRGB(120, 40, 40),
	}),
} :: { [string]: GuardDef })
