--!strict
-- 0.47 E closure OB-E-22 "unidentified until appraised" (bible: a hidden
-- identity is committed at spawn; appraisal reveals that same definition to
-- its owner, never rerolls). Pure and shared.
--
-- Instance field `u = true` (save v29): set by InventoryService:CreateLoot
-- for the templates in Config/Unidentified047 while the Unidentified047 flag
-- (and RareProvenance, so an appraiser exists) is on. Cleared only by an
-- appraisal (AppraisalService, one Transact: ItemLedger setFields clear "u").
--
-- The server never sends an unidentified item's identity to the client:
--   redact(item)      the copy a client gets (InventorySnapshot, loot cards):
--                     uid, a placeholder id "Unidentified.<Category>", tier,
--                     rarity (`r`: founder FA-0.47-07, the rarity colour,
--                     glow and reveal effects always show), bag slots
--                     (`slots`), the player's marks and `u = true`. No name,
--                     value, condition, lore, set or certificate.
--   name(item)        the teaser "Unidentified Mythical relic" for a redacted
--                     or real unidentified item, else the template name.
-- FA-0.47-07: only the few mysterious finds in Config/Unidentified047 ever
-- spawn unidentified; ordinary loot never needs appraisal.
-- [DEFAULT] (0.47 autonomous design): an unidentified item sells to an
-- expedition merchant at its normal (hidden) price and is lost / kept like
-- any loot, but it can't be traded, listed or given between players until it
-- is appraised (ItemRules.tradeBlockReason), so nobody buys a mystery.

local Items = require(script.Parent.Parent.Config.Items)
local Unidentified = require(script.Parent.Parent.Config.Unidentified047)
local FeatureFlags = require(script.Parent.FeatureFlags)
local Text = require(script.Parent.Text)
local DisplayNames = require(script.Parent.DisplayNames)

local Identification = {}

Identification.Prefix = "Unidentified."

-- New finds spawn unidentified only while the flag is on and an appraiser
-- can reveal them.
function Identification.active(): boolean
	return FeatureFlags.isEnabled("Unidentified047") and FeatureFlags.isEnabled("RareProvenance")
end

-- Does a NEW instance of this template spawn unidentified (config only)?
function Identification.spawnsUnidentified(templateId: string): boolean
	return Unidentified.Set[templateId] == true
end

-- Same, honoring the flags (what CreateLoot does).
function Identification.spawnsNow(templateId: string): boolean
	return Identification.spawnsUnidentified(templateId) and Identification.active()
end

function Identification.isUnidentified(item: any): boolean
	return type(item) == "table" and item.u == true
end

-- "Collectible" / "Item" for a template kind.
function Identification.categoryOfKind(kind: string?): string
	return (if kind then Unidentified.Categories[kind] else nil) or Unidentified.DefaultCategory
end

local function rarityOf(item: any): string
	if type(item) == "table" and type(item.r) == "string" then
		return item.r
	end
	local template = if type(item) == "table" and type(item.id) == "string" then Items[item.id] else nil
	return (template and template.rarity) or "Common"
end

local function categoryOf(item: any): string
	local id = if type(item) == "table" and type(item.id) == "string" then item.id else ""
	if string.sub(id, 1, #Identification.Prefix) == Identification.Prefix then
		return string.sub(id, #Identification.Prefix + 1)
	end
	local template = Items[id]
	return Identification.categoryOfKind(template and template.kind)
end

-- The teaser name of an unidentified item (real or redacted): its rarity
-- and category, never its identity ("Unidentified Mythical relic").
function Identification.placeholderName(item: any): string
	local category = categoryOf(item)
	local key = `Ui.ItemUi.Category{category}`
	local word = if Text.get(key) ~= key then Text.get(key) else Text.get("Ui.ItemUi.CategoryItem")
	return Text.format("Ui.ItemUi.Unidentified", { rarity = rarityOf(item), category = word })
end

-- Display name: the placeholder for an unidentified item, else the template's.
function Identification.name(item: any): string
	if Identification.isUnidentified(item) then
		return Identification.placeholderName(item)
	end
	local template = Items[item.id]
	return if template then template.displayName else DisplayNames.item(tostring(item.id))
end

-- Display name of a template a server is about to grant (notifications
-- before the instance exists).
function Identification.grantName(templateId: string): string
	if Identification.spawnsNow(templateId) then
		local template = Items[templateId]
		return Identification.placeholderName({ id = templateId, r = template and template.rarity })
	end
	local template = Items[templateId]
	return if template then template.displayName else DisplayNames.item(templateId)
end

-- The client copy of one item (see header). Identified items pass through.
function Identification.redact(item: any): any
	if not Identification.isUnidentified(item) then
		return item
	end
	local template = Items[item.id]
	return {
		uid = item.uid,
		id = Identification.Prefix .. Identification.categoryOfKind(template and template.kind),
		tier = item.tier,
		u = true,
		r = item.r or (template and template.rarity) or nil,
		slots = (template and template.slots) or 1,
		lk = item.lk,
		fav = item.fav,
	}
end

-- A list for the client: the same table when nothing in it is unidentified
-- (no copy), else a copy with every unidentified item redacted.
function Identification.redactList(list: any): any
	if type(list) ~= "table" then
		return list
	end
	local any = false
	for _, item in list do
		if Identification.isUnidentified(item) then
			any = true
			break
		end
	end
	if not any then
		return list
	end
	local out = {}
	for key, item in list do
		out[key] = Identification.redact(item)
	end
	return out
end

-- A loot card ({ id, c, uid, rarity, value }) for the client: an
-- unidentified find keeps its RARITY (reveal colour, sound and effects stay,
-- FA-0.47-07) and shows the teaser name; no value or condition.
function Identification.card(item: any, card: any): any
	if not Identification.isUnidentified(item) then
		return card
	end
	local redacted = Identification.redact(item)
	return {
		id = redacted.id,
		uid = item.uid,
		u = true,
		r = card.rarity,
		rarity = card.rarity,
		value = 0,
		slots = redacted.slots,
	}
end

return table.freeze(Identification)
