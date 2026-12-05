--!strict
-- 0.48 clear cast states on the hotbar (PX06-06, FA-0.48-02 lane). Pure:
-- SpellController gathers the facts it already checks before a request
-- (the same local pre-checks; the server still decides), HudController
-- shows the result on each slot while Targeting048 is on.
--
-- Order (the first that applies): Empty, Casting (this spell is winding up
-- or channelled), Interrupted (shown briefly after the server stopped it),
-- Unavailable (a status, a broom, a Ghost rule or another channel blocks
-- casting now), Cooldown, NoMana, Ready.

local CastState = {}

export type State = "Empty" | "Casting" | "Interrupted" | "Unavailable" | "Cooldown" | "NoMana" | "Ready"

export type Facts = {
	hasSpell: boolean,
	blocked: boolean, -- a status / broom / Ghost rule / other channel blocks it now
	cooldown: number, -- seconds left
	mana: number,
	cost: number, -- mana needed to start (a held beam: a quarter second)
	free: boolean, -- Overcharge free casts
	casting: boolean,
	interruptedAt: number?, -- clock time the server stopped this spell
	now: number,
}

CastState.InterruptShow = 1.2 -- [DEFAULT] (0.48 autonomous design) seconds

function CastState.of(f: Facts): State
	if not f.hasSpell then
		return "Empty"
	end
	if f.casting then
		return "Casting"
	end
	if f.interruptedAt and f.now - f.interruptedAt <= CastState.InterruptShow then
		return "Interrupted"
	end
	if f.blocked then
		return "Unavailable"
	end
	if f.cooldown > 0 then
		return "Cooldown"
	end
	if f.mana < f.cost and not f.free then
		return "NoMana"
	end
	return "Ready"
end

-- The short slot label (a Config/Strings key) or nil (Ready / Empty show
-- nothing new; Cooldown keeps its countdown number).
local LABELS: { [string]: string } = {
	NoMana = "Ui.Targeting.State.NoMana",
	Casting = "Ui.Targeting.State.Casting",
	Interrupted = "Ui.Targeting.State.Interrupted",
	Unavailable = "Ui.Targeting.State.Unavailable",
}

function CastState.labelKey(state: string): string?
	return LABELS[state]
end

return table.freeze(CastState)
