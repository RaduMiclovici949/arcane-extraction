--!strict
-- 0.47 E closure OB-E-26 (founder FA-0.47-06: proper PvP counterplay): how
-- every boss piece trait (Config/BossGear047) reads to BOTH sides. Data only.
--
-- The server (BossGearService) publishes facts, never effects to apply:
--   * the "BossTraitCue" remote to every client within `Range` studs of the
--     proc: { trait, phase = "fire" | "prime", source, at, from?, to?,
--     target?, radius?, duration?, count? } (positions and sizes the server
--     used; the client only draws them)
--   * public Player attributes "BossCharge" / "BossChargeMax" /
--     "BossChargeTrait" (Focus) and "BossWardCharge" / "BossWardChargeMax" /
--     "BossWardChargeTrait" (Wardcoat), refreshed as gauges decay
-- The client (BossTelegraphController) draws one distinct cue per trait,
-- the local player's gauge next to the hotbar and a nameplate glyph over
-- any player whose gauge is primed.
--
-- Per base trait id (Witnessed variants use their base's cue):
--   cue     distinct cue name (unique across the 32)
--   draw    what a "fire" fact draws, in the marker style of Util/ShapeFx
--           (Shared/Util/SpellPatterns shapes where geometry applies):
--             ring    flat Ring at `at` (radius)
--             disc    flat Circle at `at` for the duration (zones)
--             lane    flat Line from `from` to `at` on the ground
--             beam    a line at chest height from `at` to `to` (or `from`)
--             arc     a jagged lightning line from `at` to `to`
--             burst   a sphere flash at `at` (radius)
--             flash   a short white-core flash at `at`
--             pulse   a ring that expands to the radius
--             shimmer a Highlight on the `target` character for the duration
--             mark    a glyph + trait name over the `target` (or at `at`)
--             weights `count` small weights over the `target`
--   prime   what a "prime" fact draws (the trait is armed / pending), or nil
--   primeOn "gauge": the server sends a prime fact when the gauge becomes
--           primed; "action": the trait's own action sends it (Omen, Echo)
--   gauge   nil, or { primeAt = "full" | "last" }: the trait publishes a
--           gauge; primed at max ("full") or one short of it ("last": the
--           next hit / proc fires)
--   color, radius (studs), life (seconds), glyph (nameplate / mark symbol)
-- Sizes and times are display defaults; a fact's own radius / duration wins.
-- All values [DEFAULT] (0.47 autonomous design), provisional until 0.65.

export type Style = {
	cue: string,
	draw: { string },
	prime: { string }?,
	primeOn: ("gauge" | "action")?,
	gauge: { primeAt: "full" | "last" }?,
	color: Color3,
	radius: number,
	life: number,
	glyph: string,
}

local rgb = Color3.fromRGB

local Styles: { [string]: Style } = {
	-- Focus (offense)
	["Boss.WeirBell.Focus"] = {
		cue = "ThirdRingToll",
		draw = { "ring", "mark" },
		prime = { "mark" },
		primeOn = "action",
		gauge = { primeAt = "last" },
		color = rgb(255, 205, 90),
		radius = 5,
		life = 0.7,
		glyph = "◎",
	},
	["Boss.BlackstoneHound.Focus"] = {
		cue = "LongLeashLane",
		draw = { "lane" },
		color = rgb(205, 165, 110),
		radius = 1.2,
		life = 0.5,
		glyph = "»",
	},
	["Boss.BellDiver.Focus"] = {
		cue = "SnaggedWeights",
		draw = { "weights" },
		color = rgb(90, 170, 200),
		radius = 2.5,
		life = 2,
		glyph = "▼",
	},
	["Boss.Exchequer.Focus"] = {
		cue = "AuditWindow",
		draw = { "burst", "mark" },
		color = rgb(240, 190, 60),
		radius = 3,
		life = 0.6,
		glyph = "§",
	},
	["Boss.ErrataChoir.Focus"] = {
		cue = "WrongCitation",
		draw = { "burst", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(190, 130, 255),
		radius = 4,
		life = 0.6,
		glyph = "¶",
	},
	["Boss.RelayCustodian.Focus"] = {
		cue = "ReturnCurrent",
		draw = { "pulse" },
		color = rgb(110, 225, 255),
		radius = 3,
		life = 0.4,
		glyph = "↺",
	},
	["Boss.CrownProxy.Focus"] = {
		cue = "RestrictedLaneStrip",
		draw = { "burst", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(255, 240, 170),
		radius = 4.5,
		life = 0.5,
		glyph = "⊘",
	},
	["Boss.LastAnchorage.Focus"] = {
		cue = "AnchorTonePull",
		draw = { "beam", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(70, 90, 200),
		radius = 4,
		life = 0.6,
		glyph = "⚓",
	},
	["Boss.Reedwheel.Focus"] = {
		cue = "ChannelCurrentZone",
		draw = { "disc", "ring" },
		color = rgb(70, 160, 230),
		radius = 6,
		life = 3,
		glyph = "≈",
	},
	["Boss.Mournroot.Focus"] = {
		cue = "HeartRootDrain",
		draw = { "beam" },
		color = rgb(110, 220, 120),
		radius = 1,
		life = 0.5,
		glyph = "♥",
	},
	["Boss.Galeheart.Focus"] = {
		cue = "PressureVent",
		draw = { "burst", "pulse" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(220, 235, 245),
		radius = 5,
		life = 0.5,
		glyph = "♨",
	},
	["Boss.Tempest.Focus"] = {
		cue = "LightningLaneArc",
		draw = { "arc" },
		color = rgb(250, 240, 90),
		radius = 12,
		life = 0.35,
		glyph = "ϟ",
	},
	["Boss.Asterion.Focus"] = {
		cue = "AlignedStars",
		draw = { "flash", "mark" },
		color = rgb(200, 220, 255),
		radius = 3,
		life = 0.5,
		glyph = "✦",
	},
	["Boss.Gatekeeper.Focus"] = {
		cue = "ExposedKeystone",
		draw = { "ring", "mark" },
		color = rgb(210, 150, 90),
		radius = 3,
		life = 3,
		glyph = "◇",
	},
	["Boss.Vharax.Focus"] = {
		cue = "WyrmfireNova",
		draw = { "burst", "ring" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(255, 110, 40),
		radius = 10,
		life = 0.6,
		glyph = "✹",
	},
	["Boss.HorizonSentinel.Focus"] = {
		cue = "ReserveDrain",
		draw = { "beam", "pulse" },
		color = rgb(130, 80, 200),
		radius = 2.5,
		life = 0.5,
		glyph = "◐",
	},
	-- Wardcoat (defense)
	["Boss.WeirBell.Wardcoat"] = {
		cue = "HighWaterMark",
		draw = { "shimmer" },
		color = rgb(110, 170, 230),
		radius = 3,
		life = 0.4,
		glyph = "≋",
	},
	["Boss.BlackstoneHound.Wardcoat"] = {
		cue = "BrokenGateBlock",
		draw = { "flash", "shimmer" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(170, 170, 185),
		radius = 3.5,
		life = 0.35,
		glyph = "⊓",
	},
	["Boss.BellDiver.Wardcoat"] = {
		cue = "DivingLineHaste",
		draw = { "pulse", "shimmer" },
		color = rgb(80, 210, 190),
		radius = 3,
		life = 2,
		glyph = "↟",
	},
	["Boss.Exchequer.Wardcoat"] = {
		cue = "StampedSealVoid",
		draw = { "flash", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "last" },
		color = rgb(200, 50, 60),
		radius = 3.5,
		life = 0.6,
		glyph = "⊗",
	},
	["Boss.ErrataChoir.Wardcoat"] = {
		cue = "CreditedShelf",
		draw = { "shimmer" },
		color = rgb(230, 210, 160),
		radius = 3,
		life = 0.4,
		glyph = "▤",
	},
	["Boss.RelayCustodian.Wardcoat"] = {
		cue = "IsolationLeverShield",
		draw = { "ring", "shimmer" },
		color = rgb(150, 200, 255),
		radius = 3,
		life = 3,
		glyph = "⌁",
	},
	["Boss.CrownProxy.Wardcoat"] = {
		cue = "HearingLane",
		draw = { "shimmer" },
		color = rgb(250, 220, 120),
		radius = 3,
		life = 0.4,
		glyph = "∥",
	},
	["Boss.LastAnchorage.Wardcoat"] = {
		cue = "NeutralTension",
		draw = { "flash", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(120, 180, 170),
		radius = 3.5,
		life = 0.5,
		glyph = "½",
	},
	["Boss.Reedwheel.Wardcoat"] = {
		cue = "RaisedPlatform",
		draw = { "disc", "shimmer" },
		color = rgb(160, 130, 90),
		radius = 3.5,
		life = 4,
		glyph = "▭",
	},
	["Boss.Mournroot.Wardcoat"] = {
		cue = "MournersEcho",
		draw = { "burst" },
		prime = { "mark", "ring" },
		primeOn = "action",
		color = rgb(170, 150, 200),
		radius = 4,
		life = 0.5,
		glyph = "⟲",
	},
	["Boss.Galeheart.Wardcoat"] = {
		cue = "CoolingCore",
		draw = { "shimmer", "pulse" },
		color = rgb(150, 220, 255),
		radius = 2.5,
		life = 0.4,
		glyph = "❄",
	},
	["Boss.Tempest.Wardcoat"] = {
		cue = "StormEye",
		draw = { "ring", "shimmer" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(180, 200, 255),
		radius = 5,
		life = 4,
		glyph = "◉",
	},
	["Boss.Asterion.Wardcoat"] = {
		cue = "FalseStarReflect",
		draw = { "beam", "flash" },
		color = rgb(255, 250, 200),
		radius = 2.5,
		life = 0.35,
		glyph = "✧",
	},
	["Boss.Gatekeeper.Wardcoat"] = {
		cue = "FittedStones",
		draw = { "shimmer" },
		color = rgb(180, 170, 150),
		radius = 3,
		life = 0.4,
		glyph = "▦",
	},
	["Boss.Vharax.Wardcoat"] = {
		cue = "CoilPulse",
		draw = { "pulse" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(255, 140, 60),
		radius = 8,
		life = 0.5,
		glyph = "◌",
	},
	["Boss.HorizonSentinel.Wardcoat"] = {
		cue = "SpareRelay",
		draw = { "shimmer", "mark" },
		prime = { "ring" },
		primeOn = "gauge",
		gauge = { primeAt = "full" },
		color = rgb(230, 230, 255),
		radius = 3,
		life = 1,
		glyph = "Ω",
	},
}

for _, style in Styles do
	table.freeze(style.draw)
	if style.prime then
		table.freeze(style.prime)
	end
	if style.gauge then
		table.freeze(style.gauge)
	end
	table.freeze(style)
end

return table.freeze({
	Version = 1,
	Styles = table.freeze(Styles),
	-- every client within this many studs of a proc gets its fact
	Range = 150,
	-- steady reductions (High-Water Mark, Broken Gate, Credited Shelf,
	-- Hearing Lane, Fitted Stones, an open Storm Eye) send at most one fact
	-- per this many seconds per wearer and trait
	SteadyInterval = 0.5,
	-- gauges that decay or come off cooldown are re-published this often
	RefreshSeconds = 0.25,
	-- the draw kinds BossTelegraphController implements (one handler each)
	Draws = table.freeze({
		"ring",
		"disc",
		"lane",
		"beam",
		"arc",
		"burst",
		"flash",
		"pulse",
		"shimmer",
		"mark",
		"weights",
	}),
	-- display bounds for facts (the client clamps what it draws)
	MaxRadius = 30,
	MaxDuration = 10,
	MaxCount = 5,
})
