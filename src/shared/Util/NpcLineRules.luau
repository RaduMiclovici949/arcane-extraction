--!strict
-- 0.48 WP05 NPC line selection (pure, unit-tested; World048). NpcLineService
-- applies it; the only state is a per-player Session that lives in memory for
-- this server session (nothing is saved, nothing is granted).
--
-- Talk (the NPC's Talk prompt, NpcService hook):
--   blocked (an active quest from this NPC, the NPC sheltering, the player
--   Red) -> nil: NpcService's own line stands (quest dialogue, danger and law
--   cues are never overwritten).
--   1. verified accomplishment (PX03-073): a real counter rose since the
--      session began (its own finished quests, bosses, discoveries,
--      extractions, catalogued Grimoire entries), once per fact: the first
--      NPC that remarks on it acknowledges it for everyone.
--   2. first talk this session: returning recognition when the save shows a
--      past encounter (a finished quest from this NPC or its district,
--      PX03-072), else the NPC's own greeting.
--   3. back after RevisitSeconds: a short welcome-back, never the full
--      greeting again (PX03-080 repeat-greeting suppression).
--   4. otherwise the NPC's service lines (NpcDialogue order) without the
--      greeting, stepping through them.
-- Ambient (a bubble while the player is near; PX03-075..079, PX05-34/39/40):
--   one line per player per PlayerGap, per NPC per NpcGap, nothing in combat
--   or right after a talk, at most SessionMax a session. Context lines first
--   (rivalry when both NPCs are present, an active event, the weather, the
--   night: each once), then a deterministic rotation over lineage, running
--   joke, mishap, regional small talk and occupational routine, never the
--   same line twice in a row.

local NpcLineRules = {}

NpcLineRules.Caps = table.freeze({ -- [DEFAULT] (0.48 autonomous design)
	RevisitSeconds = 300, -- away this long = welcome back
	PlayerGap = 40, -- seconds between ambient lines for one player
	NpcGap = 150, -- seconds before the same NPC speaks ambiently again
	TalkQuiet = 12, -- no ambient line this soon after a talk
	JokeGap = 600, -- a running joke advances at most every 10 minutes
	MishapGap = 600,
	RivalryGap = 900,
	SessionMax = 80, -- ambient lines per player per session
	Radius = 24, -- studs: an NPC this close may speak ambiently
	PartnerRadius = 30, -- studs: both rivals must be this close to the player
})

export type Facts = {
	quest: number, -- quests this NPC gave that the player finished (saved)
	district: number, -- quests of this NPC's district the player finished (saved)
	boss: number, -- Stats.Bosses
	discovery: number, -- Progress.Atlas entries
	extraction: number, -- Stats.Extractions
	grimoire: number, -- catalogued Grimoire entries
	lineage: string?, -- the player's lineage display name
	element: string?, -- the lineage family's word (World.Family.<family>)
	path: string?, -- the chosen Path id (nil = no Path chosen yet)
	pathMatch: boolean?, -- the Path's element is the lineage family
}

export type NpcMemory = {
	greetedAt: number?,
	seenAt: number?,
	talks: number,
	ambientAt: number?,
	lastKey: string?,
	jokeAt: number?,
	jokeStep: number,
	mishapAt: number?,
	lineageDone: boolean,
}

export type Session = {
	baseline: { [string]: number }?,
	questBase: { [string]: number },
	acked: { [string]: boolean },
	npcs: { [string]: NpcMemory },
	ambientAt: number?,
	talkAt: number?,
	ambientCount: number,
	rivalryAt: { [number]: number },
}

export type Pick = {
	kind: string, -- reaction | returning | greeting | welcome | service | rivalry | event | weather | night | lineage | joke | mishap | calm | routine
	npc: string, -- the NPC that speaks first
	key: string?, -- Strings key
	text: string?, -- literal text (NpcService's own lines)
	values: { [string]: any }?,
	partner: string?, -- rivalry: the NPC who answers
	partnerKey: string?,
	motif: string?, -- mishap motif (Config/Feedback.Motifs)
}

export type Context = {
	combat: boolean,
	region: string?,
	weather: string?, -- Workspace Weather
	weatherKey: string?, -- identifies the current weather period
	nightKey: string?, -- set while it is night (identifies this night)
	eventKey: string?, -- set while a world event runs here
	near: { [string]: boolean }, -- NPC ids within PartnerRadius of the player
}

local REACTION_LINE: { [string]: string } = {
	quest = "Quest",
	boss = "Boss",
	discovery = "Discovery",
	extraction = "Extraction",
	grimoire = "Grimoire",
}

function NpcLineRules.newSession(): Session
	return { questBase = {}, acked = {}, npcs = {}, ambientCount = 0, rivalryAt = {} }
end

-- Stable small hash so the rotation differs per NPC but is reproducible.
function NpcLineRules.hash(text: string): number
	local h = 0
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 2147483647
	end
	return h
end

local function memory(session: Session, id: string): NpcMemory
	local m = session.npcs[id]
	if not m then
		m = { talks = 0, jokeStep = 0, lineageDone = false }
		session.npcs[id] = m
	end
	return m
end

-- Records the session baselines the first time facts are seen (global
-- counters once per session, an NPC's own quest count once per NPC).
function NpcLineRules.observe(session: Session, id: string, facts: Facts)
	if session.baseline == nil then
		session.baseline = {
			boss = facts.boss,
			discovery = facts.discovery,
			extraction = facts.extraction,
			grimoire = facts.grimoire,
		}
	end
	if session.questBase[id] == nil then
		session.questBase[id] = facts.quest
	end
end

-- The verified accomplishment this NPC remarks on now, if any (acknowledged).
local function reaction(lines: any, id: string, set: any, facts: Facts, session: Session): Pick?
	NpcLineRules.observe(session, id, facts)
	local base = session.baseline :: { [string]: number }
	local voice = lines.Voices[set.voice] or {}
	for _, kind in set.reacts do
		local value = (facts :: any)[kind]
		if type(value) ~= "number" then
			continue
		end
		local before = if kind == "quest" then session.questBase[id] else base[kind]
		local ackKey = if kind == "quest" then `quest:{id}:{value}` else `{kind}:{value}`
		if value > (before or value) and not session.acked[ackKey] then
			local key = if kind == "quest" then set.success or voice.Quest else voice[REACTION_LINE[kind]]
			if key then
				session.acked[ackKey] = true
				return { kind = "reaction", npc = id, key = key }
			end
		end
	end
	return nil
end

-- What the NPC says to a Talk now. `existing` = NpcService's lines in
-- NpcDialogue order (the greeting last). nil = keep NpcService's line.
function NpcLineRules.talk(
	lines: any,
	id: string,
	facts: Facts,
	session: Session,
	now: number,
	existing: { string },
	blocked: boolean
): Pick?
	local set = lines.Sets[id]
	session.talkAt = now
	if blocked or not set then
		return nil
	end
	local react = reaction(lines, id, set, facts, session)
	local m = memory(session, id)
	if react then
		m.greetedAt = m.greetedAt or now
		m.seenAt = now
		return react
	end
	local voice = lines.Voices[set.voice] or {}
	local spin = NpcLineRules.hash(id)
	if m.greetedAt == nil then
		m.greetedAt, m.seenAt = now, now
		if facts.quest >= 1 or facts.district >= 1 then
			return { kind = "returning", npc = id, key = if spin % 2 == 0 then voice.Returning1 else voice.Returning2 }
		end
		return { kind = "greeting", npc = id, text = existing[#existing] }
	end
	local away = now - (m.seenAt or now)
	m.seenAt = now
	if away >= NpcLineRules.Caps.RevisitSeconds then
		return {
			kind = "welcome",
			npc = id,
			key = if (spin + m.talks) % 2 == 0 then voice.Welcome1 else voice.Welcome2,
		}
	end
	local pool: { string } = {}
	for i, line in existing do
		if i < #existing or #existing == 1 then
			table.insert(pool, line)
		end
	end
	if #pool == 0 then
		return { kind = "routine", npc = id, key = set.routine }
	end
	m.talks += 1
	return { kind = "service", npc = id, text = pool[(m.talks - 1) % #pool + 1] }
end

local function rivalryFor(lines: any, id: string, context: Context, session: Session, now: number): (number?, any)
	for index, rivalry in lines.Rivalries do
		if rivalry.a == id or rivalry.b == id then
			local other = if rivalry.a == id then rivalry.b else rivalry.a
			local last = session.rivalryAt[index]
			if
				context.near[other]
				and context.near[id]
				and (last == nil or now - last >= NpcLineRules.Caps.RivalryGap)
			then
				return index, rivalry
			end
		end
	end
	return nil, nil
end

-- The ambient line this NPC says to this player now, or nil (capped).
function NpcLineRules.ambient(
	lines: any,
	id: string,
	facts: Facts,
	context: Context,
	session: Session,
	now: number
): Pick?
	local set = lines.Sets[id]
	local caps = NpcLineRules.Caps
	if not set or context.combat or session.ambientCount >= caps.SessionMax then
		return nil
	end
	if session.ambientAt and now - session.ambientAt < caps.PlayerGap then
		return nil
	end
	if session.talkAt and now - session.talkAt < caps.TalkQuiet then
		return nil
	end
	local m = memory(session, id)
	if m.ambientAt and now - m.ambientAt < caps.NpcGap then
		return nil
	end
	local pick: Pick? = nil
	local region = context.region or set.region
	local talk = lines.Ambient[region] or {}
	-- context lines first, each once
	if not set.dignified then
		local index, rivalry = rivalryFor(lines, id, context, session, now)
		if index and rivalry then
			session.rivalryAt[index] = now
			pick = {
				kind = "rivalry",
				npc = rivalry.a,
				key = rivalry.lines[1],
				partner = rivalry.b,
				partnerKey = rivalry.lines[2],
			}
		end
	end
	local function once(kind: string, ackKey: string?, key: string?): Pick?
		if ackKey and key and not session.acked[ackKey] then
			session.acked[ackKey] = true
			return { kind = kind, npc = id, key = key }
		end
		return nil
	end
	pick = pick or once("event", if context.eventKey then `event:{context.eventKey}` else nil, talk.Event)
	if pick == nil and context.weather and context.weather ~= "Clear" then
		pick = once("weather", `weather:{context.weatherKey or context.weather}`, talk[context.weather])
	end
	pick = pick or once("night", if context.nightKey then `night:{context.nightKey}` else nil, talk.Night)
	if pick == nil then
		-- rotation over the ordinary lines
		local options: { Pick } = {}
		-- founder 2026-12-05: each reviewed NPC has its own lines; the context
		-- picks Family (no Path yet), Match (Path element = family) or Cross
		local entry = lines.Lineage[id]
		if set.lineage and facts.lineage and not m.lineageDone and entry then
			local key = if facts.path == nil then entry.Family elseif facts.pathMatch then entry.Match else entry.Cross
			table.insert(options, {
				kind = "lineage",
				npc = id,
				key = key,
				values = { lineage = facts.lineage, element = facts.element or "", path = facts.path or "" },
			})
		end
		local steps = lines.Jokes[id]
		if
			not set.dignified
			and steps
			and m.jokeStep < #steps
			and (m.jokeAt == nil or now - m.jokeAt >= caps.JokeGap)
		then
			table.insert(options, { kind = "joke", npc = id, key = steps[m.jokeStep + 1] })
		end
		local mishap = lines.Mishaps[id]
		if
			not set.dignified
			and mishap
			and set.mishap
			and (m.mishapAt == nil or now - m.mishapAt >= caps.MishapGap)
		then
			table.insert(options, { kind = "mishap", npc = id, key = mishap, motif = set.mishap })
		end
		for _, name in { "Calm1", "Calm2" } do
			if talk[name] then
				table.insert(options, { kind = "calm", npc = id, key = talk[name] })
			end
		end
		table.insert(options, { kind = "routine", npc = id, key = set.routine })
		local start = (session.ambientCount + NpcLineRules.hash(id)) % #options
		for offset = 0, #options - 1 do
			local option = options[(start + offset) % #options + 1]
			if option.key ~= m.lastKey or #options == 1 then
				pick = option
				break
			end
		end
	end
	if not pick then
		return nil
	end
	if pick.kind == "lineage" then
		m.lineageDone = true
	elseif pick.kind == "joke" then
		m.jokeStep += 1
		m.jokeAt = now
	elseif pick.kind == "mishap" then
		m.mishapAt = now
	end
	m.ambientAt = now
	m.lastKey = pick.key
	session.ambientAt = now
	session.ambientCount += 1
	return pick
end

return table.freeze(NpcLineRules)
