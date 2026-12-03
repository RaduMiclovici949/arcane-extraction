--!strict
-- Unstuck (0.46 WP16, FD42.41 / QOL.33-35) [DEFAULT] numbers. Rules:
-- server Util/Unstuck; service: UnstuckService (map runs).
return table.freeze({
	ChannelSeconds = 10, -- stand still, untouched
	CooldownSeconds = 120,
	CrimeLockSeconds = 15, -- not right after a crime (no escape tool)
	CombatLockSeconds = 10, -- not while being hit
	MoveTolerance = 3, -- studs you may drift during the channel
	MinMove = 6, -- a destination closer than this isn't a fix
})
