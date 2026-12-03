--!strict
-- What a named NPC says when talked to (0.4.2 W&S: "Activity-driven dialogue
-- precedence is blocking quest, danger, routine, unlocked rumor, greeting.
-- Avoid spoiler text until discovery."). Pure, unit-tested; NpcService talks.
--
-- `lines` returns every line the NPC has for this player right now, in that
-- precedence. The first talk says the first line; talking again within a
-- short while steps to the next one, so the rumor and greeting are heard
-- too (Claude 0.46: the catalog gives every NPC several lines).
--   blocking quest: the player's active quest from this NPC (its hint)
--   danger:         the NPC is sheltering / cowering
--   routine:        work line at work, off-duty line otherwise
--   unlocked rumor: the catalog rumor; plus the NPC's unlocked topic once the
--                   player has finished the quest of that title (every
--                   unlockedTopic is the title of one of the NPC's quests, so
--                   nothing is spoiled before it is discovered)
--   greeting

local NpcDialogue = {}

export type Context = {
	activity: string?,
	quest: { title: string, hint: string? }?, -- active quest given by this NPC
	topicUnlocked: boolean?,
}

local function push(out: { string }, line: any)
	if type(line) == "string" and line ~= "" and not table.find(out, line) then
		table.insert(out, line)
	end
end

function NpcDialogue.lines(dialogue: { [string]: any }, context: Context): { string }
	local out: { string } = {}
	local quest = context.quest
	if quest then
		push(out, `About "{quest.title}": {quest.hint or "you know what I need."}`)
	end
	local activity = context.activity
	if activity == "shelter" or activity == "cower" then
		push(out, dialogue.danger)
	end
	if activity == "work" then
		push(out, dialogue.work or dialogue.help)
	elseif activity ~= "shelter" and activity ~= "cower" then
		push(out, dialogue.offDuty)
	end
	push(out, dialogue.rumor)
	if context.topicUnlocked and dialogue.unlockedTopic and dialogue.unlockedLine then
		push(out, `{dialogue.unlockedTopic}: {dialogue.unlockedLine}`)
	end
	push(out, dialogue.greeting)
	if #out == 0 then
		table.insert(out, "...")
	end
	return out
end

-- The line for the `n`-th talk in a row (1-based), wrapping around.
function NpcDialogue.pick(lines: { string }, n: number): string
	return lines[(math.max(1, math.floor(n)) - 1) % #lines + 1]
end

return table.freeze(NpcDialogue)
