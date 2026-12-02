--!strict
-- Pure rules for squad / Watch communication (Update 0.45). CommsService
-- feeds it a roster of the players in this server and applies the result to
-- TextChatService channels and native audio wires. Unit-tested in Lune.
--
--   channels(roster)        -> { [channelKey] = sorted userIds }
--       "squad:<id>": squad mates here; "watch": on-duty Watch officers here.
--       A player is in at most one channel (Watch officers queue solo, and
--       an officer is never in a squad channel: Watch Radio wins).
--   voiceLinks(channels, roster, mutes)
--       -> { ["speaker>listener"] = true } for voice-capable members of the
--       same channel, minus listener mutes and blocks (both directions).
--   diff(current, desired)  -> added keys, removed keys (sorted).
--   peersOf(channels, userId) -> channelKey?, userIds of that channel.

local Comms = require(game:GetService("ReplicatedStorage").Shared.Config.Comms)

export type Member = {
	userId: number,
	squad: string?, -- squad id (Map: Run.SquadId; Tavern: Tavern squad id)
	watch: boolean, -- on-duty Arcane Watch officer in this server
	voice: boolean, -- voice-eligible (Roblox) AND has an audio input AND voice channels on
}
export type Channels = { [string]: { number } }

local CommsRules = {}

function CommsRules.channelOf(member: Member): string?
	if member.watch then
		return "watch"
	elseif type(member.squad) == "string" and member.squad ~= "" then
		return `squad:{member.squad}`
	end
	return nil
end

function CommsRules.channels(roster: { Member }): Channels
	local groups: Channels = {}
	for _, member in roster do
		local key = CommsRules.channelOf(member)
		if key then
			groups[key] = groups[key] or {}
			table.insert(groups[key], member.userId)
		end
	end
	local result: Channels = {}
	for key, ids in groups do
		if #ids >= Comms.MinMembers then
			table.sort(ids)
			result[key] = ids
		end
	end
	return result
end

-- mutes[listener][speaker] = true: listener muted or blocked speaker. A block
-- is applied both ways by the caller (CommsService records both).
function CommsRules.voiceLinks(
	channels: Channels,
	roster: { Member },
	mutes: { [number]: { [number]: boolean } }
): { [string]: boolean }
	local voice: { [number]: boolean } = {}
	for _, member in roster do
		voice[member.userId] = member.voice == true
	end
	local links: { [string]: boolean } = {}
	for _, ids in channels do
		for _, speaker in ids do
			for _, listener in ids do
				if speaker ~= listener and voice[speaker] and voice[listener] then
					local muted = mutes[listener] and mutes[listener][speaker]
					local blocked = mutes[speaker] and mutes[speaker][listener]
					if not muted and not blocked then
						links[`{speaker}>{listener}`] = true
					end
				end
			end
		end
	end
	return links
end

function CommsRules.diff(current: { [string]: any }, desired: { [string]: any }): ({ string }, { string })
	local added, removed = {}, {}
	for key in desired do
		if current[key] == nil then
			table.insert(added, key)
		end
	end
	for key in current do
		if desired[key] == nil then
			table.insert(removed, key)
		end
	end
	table.sort(added)
	table.sort(removed)
	return added, removed
end

function CommsRules.parseLink(link: string): (number?, number?)
	local speaker, listener = string.match(link, "^(%d+)>(%d+)$")
	return tonumber(speaker), tonumber(listener)
end

function CommsRules.peersOf(channels: Channels, userId: number): (string?, { number })
	for key, ids in channels do
		if table.find(ids, userId) then
			return key, ids
		end
	end
	return nil, {}
end

local quickByKey: { [string]: any } = {}
for _, message in Comms.QuickMessages do
	quickByKey[message.key] = message
end

-- A preset message this sender may use on this channel (Watch-only presets
-- need the Watch channel).
function CommsRules.quickMessage(key: unknown, channelKey: string?): any?
	if type(key) ~= "string" or channelKey == nil then
		return nil
	end
	local message = quickByKey[key]
	if not message or (message.watch and channelKey ~= "watch") then
		return nil
	end
	return message
end

function CommsRules.pingKind(kind: unknown): string
	if type(kind) == "string" and table.find(Comms.PingKinds, kind) then
		return kind
	end
	return Comms.PingKinds[1]
end

return CommsRules
