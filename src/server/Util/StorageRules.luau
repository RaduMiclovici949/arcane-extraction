--!strict
-- Extra item locations (0.3 completion; GAMEPLAY_CONTRACTS ownership rules).
-- Pure, unit-tested. Every item stays in exactly ONE location (ItemLedger
-- audits Storage.Pouch and Storage.Eternal like the stash and bag).
--
-- Soulbound Pouch: 1 free slot (+ paid PouchSlot entitlements, max 4). Only
--   small single-slot valuables (incl. quest items), keys, consumables
--   (scrolls) and unlock pages; never gear, bags, tools or tomes. Survives death. On arrest, pouch items found during
--   that run are confiscated; owned-before ones stay.
-- Eternal Vault: 10 slots outside a run, any gear / valuable except bound
--   free-kit items; survives Ascension. No currencies or materials.
-- Quick slots: 4 references (uids) to consumables in the bag; never a copy.
-- Presets: 3 saved wishes (template ids per slot); applying re-equips items
--   the player OWNS (stash) and lists what's missing, never buys or clones.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Items = require(ReplicatedStorage.Shared.Config.Items)
local Expedition = require(ReplicatedStorage.Shared.Config.Expedition)
local ItemRules = require(ReplicatedStorage.Shared.Util.ItemRules)

local StorageRules = {}

StorageRules.PouchKinds = table.freeze({ Valuable = true, Key = true, Consumable = true, Unlock = true })
StorageRules.EternalKinds = table.freeze({ Valuable = true, Armor = true, Wand = true, Trinket = true, Bag = true })

export type Item = { uid: string, id: string, bound: boolean?, c: string? }

function StorageRules.pouchCapacity(paidSlots: number): number
	return math.min(Expedition.SoulboundMax, Expedition.SoulboundSlots + math.max(0, paidSlots))
end

function StorageRules.canPouch(item: Item): (boolean, string?)
	local template = Items[item.id]
	if not template then
		return false, "unknown item"
	end
	if not StorageRules.PouchKinds[template.kind] then
		return false, "only small valuables, keys, scrolls and pages fit the pouch"
	end
	if ItemRules.slotsOf(item) > 1 then
		return false, "too large for the pouch"
	end
	return true, nil
end

function StorageRules.canEternal(item: Item): (boolean, string?)
	local template = Items[item.id]
	if not template then
		return false, "unknown item"
	end
	if item.bound then
		return false, "free-kit items can't be vaulted"
	end
	if not StorageRules.EternalKinds[template.kind] then
		return false, "that can't go in the Eternal Vault"
	end
	return true, nil
end

-- Pouch items to confiscate on arrest: everything not owned before the run.
function StorageRules.pouchConfiscated(
	pouch: { Item },
	brought: { [string]: boolean },
	ownedBefore: { [string]: boolean }
): { string }
	local taken = {}
	for _, item in pouch do
		if not brought[item.uid] and not ownedBefore[item.uid] then
			table.insert(taken, item.uid)
		end
	end
	return taken
end

export type Preset = { Spells: { string }, Armor: string, Bag: string, Wand: string, Trinket: string }

-- What applying a preset would equip from the stash: { kind, index, uid }
-- for each slot with an owned match (unbound or bound, any tier), plus the
-- template ids that are missing. Each stash item is used once. Slots that
-- already hold the wanted template (`equipped`) are left alone.
function StorageRules.planPreset(
	stash: { Item },
	preset: Preset,
	equipped: any?
): ({ { kind: string, index: number?, uid: string } }, { string })
	local used: { [string]: boolean } = {}
	local plan, missing = {}, {}
	local function find(templateId: string): string?
		for _, item in stash do
			if item.id == templateId and not used[item.uid] then
				used[item.uid] = true
				return item.uid
			end
		end
		return nil
	end
	for _, kind in { "Armor", "Bag", "Wand", "Trinket" } do
		local wanted = (preset :: any)[kind]
		local current = equipped and equipped[kind]
		if type(wanted) == "string" and wanted ~= "" and not (current and current.id == wanted) then
			local uid = find(wanted)
			if uid then
				table.insert(plan, { kind = kind, uid = uid })
			else
				table.insert(missing, wanted)
			end
		end
	end
	for index, wanted in (preset.Spells or {}) :: { string } do
		local current = equipped and equipped.Spells and equipped.Spells[index]
		if type(wanted) == "string" and wanted ~= "" and not (current and current.id == wanted) then
			local uid = find(wanted)
			if uid then
				table.insert(plan, { kind = "Spell", index = index, uid = uid })
			else
				table.insert(missing, wanted)
			end
		end
	end
	return plan, missing
end

-- 0.47 B05: a kit template (Config/KitTemplates) written into an existing
-- preset slot. The template sets only what it defines (armor / bag / trinket
-- and the consumable kit); the slot keeps its own spells and wand. It is a
-- wish list like any saved preset: nothing is granted, applying still equips
-- only owned items and admission still checks them. Name comes from the
-- fixed preset name list (no free text).
function StorageRules.presetFromTemplate(template: any, old: any?): any
	local preset: any = {
		Spells = if old and type(old.Spells) == "table" then table.clone(old.Spells) else {},
		Armor = template.Armor or (old and old.Armor) or "",
		Bag = template.Bag or (old and old.Bag) or "",
		Wand = (old and old.Wand) or "",
		Trinket = template.Trinket or (old and old.Trinket) or "",
		Name = if table.find(Expedition.PresetNames, template.presetName) then template.presetName else nil,
		LastUsed = old and old.LastUsed or nil,
		Consumables = table.clone(template.Consumables or {}),
	}
	return preset
end

-- Whether `index` is one of the player's existing preset slots (templates
-- never add slots: Expedition.Presets, +extra while the Club is active).
function StorageRules.presetSlotValid(index: number, extraSlots: number): boolean
	return index % 1 == 0 and index >= 1 and index <= Expedition.Presets + math.max(0, extraSlots)
end

-- 0.46 FD42.31: consumable refill for a preset's kit (`wanted` =
-- { [templateId] = count } recorded when the preset was saved). Returns the
-- stash uids to pack (owned first) and the template ids still to buy (one
-- entry per missing piece). Packed copies already count.
function StorageRules.planRefill(
	stash: { any },
	packed: { any },
	wanted: { [string]: number }
): ({ string }, { string })
	local have: { [string]: number } = {}
	for _, item in packed do
		have[item.id] = (have[item.id] or 0) + 1
	end
	local pack: { string } = {}
	local buy: { string } = {}
	local ids: { string } = {}
	for templateId in wanted do
		table.insert(ids, templateId)
	end
	table.sort(ids)
	for _, templateId in ids do
		local need = math.clamp(math.floor(tonumber(wanted[templateId]) or 0), 0, 20) - (have[templateId] or 0)
		for _, item in stash do
			if need <= 0 then
				break
			end
			if item.id == templateId and not item.lk then
				table.insert(pack, item.uid)
				need -= 1
			end
		end
		for _ = 1, math.max(0, need) do
			table.insert(buy, templateId)
		end
	end
	return pack, buy
end

return StorageRules
