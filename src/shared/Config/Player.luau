--!strict
-- Player-wide tuning values.

return table.freeze({
	MaxMana = 100,
	ManaRegenPerSecond = 8,
	BaseWalkSpeed = 16,
	DefaultLoadout = table.freeze({ "Fireball", "FrostBolt" }), -- slot 1, slot 2
	MaxCastsPerSecond = 6, -- hard rate limit, well above any legit cooldown
})
