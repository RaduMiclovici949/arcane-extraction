--!strict
-- 0.47 C02: runestone socket rules (Config/Runestones). Pure, shared by
-- RunestoneService, GearService, Util/GearScore and the client window, so
-- they always agree. Refusal reasons are Config/Strings keys.
--
--   canSocket(item, rune)   -> nil (allowed) | reason key
--   canUnsocket(item)       -> nil | reason key
--   profileOf(item)         -> the socketed runestone's profile (nil = empty)
--   modifiers(slot, item)   -> Util/Modifiers entries ("rune:<slot>")
--   score(item)             -> gear score the socket adds (0 = none / bound)

local Config = script.Parent.Parent.Config
local Items = require(Config.Items)
local Runestones = require(Config.Runestones)

local SocketRules = {}

-- The runestone profile set into this gear instance (nil if none / unknown).
function SocketRules.profileOf(item: any): Runestones.Profile?
	if type(item) ~= "table" or type(item.rs) ~= "string" then
		return nil
	end
	return Runestones.ById[item.rs]
end

-- Can `rune` (a runestone instance) go into `item` (a gear instance)?
function SocketRules.canSocket(item: any, rune: any): string?
	local template = if type(item) == "table" then Items[item.id] else nil
	if not template or not Runestones.SocketKinds[template.kind] then
		return "Runestone.OnlyGear"
	end
	if item.bound then
		return "Runestone.NotFreeKit"
	end
	if item.rs ~= nil then
		return "Runestone.AlreadySocketed"
	end
	local profile = if type(rune) == "table" then Runestones.ById[rune.id] else nil
	local runeTemplate = if type(rune) == "table" then Items[rune.id] else nil
	if not profile or not runeTemplate or runeTemplate.kind ~= "Runestone" then
		return "Runestone.NotARunestone"
	end
	if not profile.slots[template.kind] then
		return "Runestone.WrongSlot"
	end
	-- same tier: a socket never lifts gear above its admission tier
	if profile.tier ~= template.tier then
		return "Runestone.WrongTier"
	end
	return nil
end

function SocketRules.canUnsocket(item: any): string?
	if type(item) ~= "table" or item.rs == nil then
		return "Runestone.NothingSocketed"
	end
	return nil
end

-- Stat modifiers of the runestone socketed into the item in `slot`.
function SocketRules.modifiers(slot: string, item: any): { { source: string, stat: string, value: number } }
	local profile = SocketRules.profileOf(item)
	if not profile or item.bound then
		return {}
	end
	return { { source = `rune:{slot}`, stat = profile.stat, value = profile.value } }
end

-- Gear score added by the item's socket (bound items count 0, like their tier).
function SocketRules.score(item: any): number
	if type(item) ~= "table" or item.bound or not SocketRules.profileOf(item) then
		return 0
	end
	return Runestones.ScorePerSocket
end

-- Display: "+2% damage" style description of a profile (Config/Strings).
function SocketRules.describe(profile: Runestones.Profile): (string, { [string]: any })
	local amount = if profile.stat == "manaCost" or profile.stat == "cooldown"
		then math.floor((1 - profile.value) * 100 + 0.5)
		else math.floor(profile.value * 100 + 0.5)
	return `Runestone.Effect.{profile.family}`, { amount = amount }
end

return table.freeze(SocketRules)
