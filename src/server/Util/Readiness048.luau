--!strict
-- 0.48 WP07 readiness / risk preview before entry (PX05-12, PX05-21..30;
-- Bible §21 "before admission show legal risk, loss, gear compatibility,
-- known gate conditions"). Pure, unit-tested (tests/Recovery048).
--
--   verdictOf(member, target) -> Util/Admission.verdict (text, kind), as is
--   build(input)              -> the read model the map board shows
--
-- The admission verdict is the owner's own (QueueService:Admission, which is
-- Admission.verdict under the Admission flag): this module never re-decides
-- it. Every other row states a real rule of the current build. Nothing claims
-- a fight can be won or that a place is safe (PX05-28 / PX05-30).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Recovery048)
local Maps = require(Shared.Config.Maps)
local Admission = require(script.Parent.Admission)

local Readiness = {}

export type Row = { key: string, args: { [string]: any }?, tone: "Risk" | "Warn" | "Info" }
export type Input = {
	mapId: string,
	region: { displayName: string, tier: number, minLevel: number }?,
	verdictText: string?,
	verdictKind: string?,
	equippedTiers: { number },
	kitDue: boolean,
	police: boolean?,
	flags: { [string]: boolean },
}
export type Readiness = {
	mapId: string,
	name: string,
	admitted: boolean,
	kind: string?,
	text: string?,
	nextKey: string?,
	rows: { Row },
}

function Readiness.verdictOf(member: Admission.Member, target: Admission.Target): (string?, string?)
	return Admission.verdict(member, target)
end

function Readiness.build(input: Input): Readiness
	local map = Maps.ById[input.mapId]
	local region = input.region
	local rows: { Row } = {}
	local function add(key: string, tone: "Risk" | "Warn" | "Info", args: { [string]: any }?)
		table.insert(rows, { key = key, args = args, tone = tone })
	end
	-- equipment against the region (PX05-12 / PX05-28): below-tier gear is
	-- allowed, only warned; above-tier gear is the admission verdict itself
	local highest = 0
	for _, tier in input.equippedTiers do
		highest = math.max(highest, tier)
	end
	if #input.equippedTiers == 0 then
		add(if input.kitDue then "Recovery.Ready.NoGearKit" else "Recovery.Ready.NoGear", "Warn")
	elseif region and highest < region.tier then
		add("Recovery.Ready.GearBelow", "Warn", { mine = highest, tier = region.tier })
	elseif input.kitDue then
		add("Recovery.Ready.KitGap", "Warn")
	end
	-- honest danger (PX05-21 / PX05-30): never "safe"
	if region then
		add("Recovery.Ready.Danger", "Risk", { name = region.displayName, tier = region.tier })
	end
	-- loss and protection (PX05-21 / PX05-22): the current DeathService rules
	add("Recovery.Ready.Loss", "Risk")
	add("Recovery.Ready.Ghost", "Info")
	-- law (PX05-23 / PX05-25): CrimeConsentService confirms the first crime of
	-- each kind; arrest keeps gear (RaidService endArrested)
	add("Recovery.Ready.Crime", "Info")
	add("Recovery.Ready.Arrest", "Info")
	add("Recovery.Ready.Leave", "Risk")
	-- extraction (PX05-27): the 8 s channel, and route profiles when they exist
	add("Recovery.Ready.Extract", "Info", { seconds = Maps.ChannelSeconds })
	if input.flags.ExtractionRoutes then
		add("Recovery.Ready.Routes", "Info")
	end
	-- bosses (PX05-29): optional, telegraphed, rest after a defeat
	if input.flags.Encounters then
		add("Recovery.Ready.Boss", "Info")
	end
	return {
		mapId = input.mapId,
		name = if map then map.displayName else input.mapId,
		admitted = input.verdictText == nil,
		kind = input.verdictKind,
		text = input.verdictText,
		nextKey = if input.verdictKind then Config.VerdictNext[input.verdictKind] else nil,
		rows = rows,
	}
end

return table.freeze(Readiness)
