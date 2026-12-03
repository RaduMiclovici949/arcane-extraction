--!strict
-- Menu tabs added in 0.46 WP16 (MenuController draws them; display +
-- intent only, every list is a server snapshot):
--   Settings  : every saved setting by group (Config/Settings), key rebinding,
--               touch layout editor (FD42.42/43, IP.5, FDL R12.8/55, QOL.42-48)
--   Quests    : quests you can start now with their giver and where to find
--               them (QOL.36) + active quests with Pin / Unpin (FD42.21.b)
--   Grimoire  : discovered items by chapter with completion (M13.2, QOL.39)
--   Atlas     : discovered sites with dates
--   Chronicle : personal records, lifetime totals, spell mastery ranks,
--               achievements and the last 50 expeditions (M9.21)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared.Config.Settings)
local SettingsRules = require(Shared.Util.SettingsRules)
local Items = require(Shared.Config.Items)
local Quests = require(Shared.Config.Quests)
local Secrets = require(Shared.Config.Secrets)
local Progression03 = require(Shared.Config.Progression03)
local Ui = require(script.Parent.Ui)

local MenuTabs = {}

export type Ctx = {
	list: ScrollingFrame,
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	snapshots: { [string]: any },
	render: () -> (),
	settings: any,
	input: any,
	state: { [string]: any },
	close: () -> (),
}

-- A row with several buttons (right-aligned).
local function buttons(ctx: Ctx, text: string, actions: { { string | () -> () } })
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 26)
	frame.Parent = ctx.list
	local width = #actions * 54
	local label = Ui.label(frame, text, UDim2.new(1, -width - 4, 1, 0), UDim2.new(), 13)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	for i, action in actions do
		local button = Ui.button(frame, action[1] :: string, UDim2.fromOffset(50, 24), action[2] :: () -> ())
		button.Position = UDim2.new(1, -width + (i - 1) * 54, 0, 1)
	end
end

local function valueText(pref: Settings.Pref, value: any): string
	if pref.kind == "bool" then
		return if value then "on" else "off"
	elseif pref.kind == "number" then
		return tostring(value)
	end
	return tostring(value)
end

function MenuTabs.settings(ctx: Ctx)
	local s = ctx.settings
	local prefs = s:All()
	local group = ctx.state.settingsGroup or "Accessibility"
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 54)
	frame.Parent = ctx.list
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(92, 24)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.Parent = frame
	for _, name in Settings.Groups do
		Ui.button(frame, name, UDim2.fromOffset(92, 24), function()
			ctx.state.settingsGroup = name
			ctx.render()
		end, if name == group then Ui.Colors.Good else nil)
	end
	local names: { string } = {}
	for key, pref in Settings.Prefs do
		if pref.group == group then
			table.insert(names, key)
		end
	end
	table.sort(names, function(a, b)
		return Settings.Prefs[a].label < Settings.Prefs[b].label
	end)
	for _, key in names do
		local pref = Settings.Prefs[key]
		local value = prefs[key]
		local text = `{pref.label}: {valueText(pref, value)}`
		if pref.kind == "bool" then
			ctx.row(text, "Toggle", function()
				s:Set(key, not value)
				ctx.render()
			end)
		elseif pref.kind == "number" then
			local step = pref.step or 1
			buttons(ctx, text, {
				{
					"-",
					function()
						s:Set(key, math.max(pref.min :: number, value - step))
						ctx.render()
					end,
				},
				{
					"+",
					function()
						s:Set(key, math.min(pref.max :: number, value + step))
						ctx.render()
					end,
				},
			})
		elseif pref.kind == "enum" then
			ctx.row(text, "Change", function()
				local options = pref.options :: { string }
				local at = table.find(options, value) or 1
				s:Set(key, options[at % #options + 1])
				ctx.render()
			end)
		elseif pref.kind == "key" then
			local waiting = ctx.state.rebinding == key
			buttons(ctx, if waiting then `{pref.label}: press a key...` else text, {
				{
					"Rebind",
					function()
						ctx.state.rebinding = key
						ctx.render()
						local connection
						connection = UserInputService.InputBegan:Connect(function(input)
							if input.UserInputType ~= Enum.UserInputType.Keyboard then
								return
							end
							connection:Disconnect()
							ctx.state.rebinding = nil
							local name = input.KeyCode.Name
							local ok = SettingsRules.validate(key, name, prefs)
							if ok then
								s:Set(key, name)
								ctx.state.settingsNote = nil
							else
								ctx.state.settingsNote =
									`{name} can't be used for {pref.label} (reserved or already bound).`
							end
							ctx.render()
						end)
					end,
				},
				{
					"Clear",
					function()
						s:Set(key, "None")
						ctx.render()
					end,
				},
			})
		end
	end
	if ctx.state.settingsNote then
		ctx.row(ctx.state.settingsNote)
	end
	if group == "Touch" then
		ctx.row("Move and resize the Cast / Swap buttons", "Edit layout", function()
			ctx.close()
			ctx.input:EditTouchLayout()
		end)
	end
	if group == "Controls" then
		ctx.row(`Input: {if UserInputService.TouchEnabled then "touch" else "keyboard + mouse"}`)
		ctx.row("Gamepad: R2 cast · R1/L1 next/previous spell · D-pad slots 1-4 · Y menu · L3 map")
	end
	ctx.row("Reset this group to defaults", "Reset", function()
		for _, key in names do
			s:Set(key, Settings.Prefs[key].default)
		end
		ctx.render()
	end)
end

function MenuTabs.quests(ctx: Ctx)
	local s = ctx.settings
	local snapshot = ctx.snapshots.QuestSnapshot
	if not snapshot then
		ctx.row("Loading quests...")
		return
	end
	local pins = s:Pins()
	ctx.row(`Pinned: {#pins}/{Settings.MaxPins} (the tracker shows pinned quests)`)
	ctx.row("Active", nil, nil)
	for _, entry in snapshot.active or {} do
		local def = Quests.ById[entry.id]
		if def then
			local on = table.find(pins, def.id) ~= nil
			ctx.row(`  {def.displayName} ({entry.progress}/{entry.count})`, if on then "Unpin" else "Pin", function()
				s:SetPin(def.id, not on)
			end)
		end
	end
	for _, entry in snapshot.authored or {} do
		if entry.active then
			local on = table.find(pins, entry.id) ~= nil
			ctx.row(`  {entry.title} ({entry.progress}/{entry.required})`, if on then "Unpin" else "Pin", function()
				s:SetPin(entry.id, not on)
			end)
		end
	end
	ctx.row("Available to start")
	local count = 0
	for _, entry in snapshot.authored or {} do
		if not entry.active then
			count += 1
			ctx.row(`  {entry.title} · {entry.category or "quest"} · {entry.giver or "?"}, {entry.where or "?"}`)
		end
	end
	for _, questId in snapshot.available or {} do
		local def = Quests.ById[questId]
		if def then
			count += 1
			local giver = Quests.Givers[def.giver]
			ctx.row(`  {def.displayName} · {if giver then giver.displayName else def.giver}`)
		end
	end
	if count == 0 then
		ctx.row("  Nothing new right now. Finish a quest or reach a new level.")
	end
end

local CHAPTERS =
	{ "Valuable", "Wand", "Armor", "Trinket", "Consumable", "Spell", "Bag", "Tool", "Key", "Material", "Unlock" }

function MenuTabs.grimoire(ctx: Ctx)
	local s = ctx.snapshots.HistorySnapshot
	if not s then
		ctx.row("Loading...")
		return
	end
	local totals: { [string]: number } = {}
	local found: { [string]: { string } } = {}
	for _, item in Items do
		totals[item.kind] = (totals[item.kind] or 0) + 1
	end
	local other: { string } = {}
	for id, discovered in s.grimoire or {} do
		if discovered then
			local item = (Items :: any)[id]
			local name = (s.grimoireTitles and s.grimoireTitles[id]) or (item and item.displayName) or id
			if item then
				found[item.kind] = found[item.kind] or {}
				table.insert(found[item.kind], `{name} ({item.rarity or `tier {item.tier}`})`)
			else
				table.insert(other, name)
			end
		end
	end
	for _, chapter in CHAPTERS do
		local list: { string } = found[chapter] or {}
		local total = totals[chapter] or 0
		if total > 0 then
			table.sort(list)
			ctx.row(`{chapter}: {#list}/{total} ({math.floor(#list / total * 100)}%)`)
			for _, name in list do
				ctx.row(`  {name}`)
			end
		end
	end
	if #other > 0 then
		table.sort(other)
		ctx.row(`Regional finds: {#other}`)
		for _, name in other do
			ctx.row(`  {name}`)
		end
	end
end

local function date(at: any): string
	return if typeof(at) == "number" and at > 0 then os.date("%Y-%m-%d", at) :: string else ""
end

function MenuTabs.atlas(ctx: Ctx)
	local s = ctx.snapshots.HistorySnapshot
	if not s then
		ctx.row("Loading...")
		return
	end
	local entries: { { name: string, at: number } } = {}
	for id, at in s.atlas or {} do
		if at then
			table.insert(entries, { name = (s.atlasTitles and s.atlasTitles[id]) or id, at = tonumber(at) or 0 })
		end
	end
	table.sort(entries, function(a, b)
		return a.at > b.at
	end)
	ctx.row(`Atlas: {#entries} sites recorded · {#Secrets.List} hidden secrets exist`)
	for _, entry in entries do
		ctx.row(`  {entry.name} · {date(entry.at)}`)
	end
	ctx.row("Open the map in an expedition (Map button / M) to see recorded sites.")
end

function MenuTabs.chronicle(ctx: Ctx)
	local s = ctx.snapshots.HistorySnapshot
	if not s then
		ctx.row("Loading...")
		return
	end
	local records = s.records
	if typeof(records) == "table" then
		local totals = records.Totals or {}
		ctx.row(`Best haul: {records.BestValue or 0} gold · most items: {records.MostItems or 0}`)
		ctx.row(
			`Lifetime: {totals.Runs or 0} runs · {totals.Extracted or 0} extracted · {totals.Died or 0} died · {totals.Arrested or 0} arrested · {totals.Gold or 0} gold`
		)
	end
	ctx.row("Spell mastery")
	local masteries: { { id: string, xp: number } } = {}
	for spellId, xp in s.mastery or {} do
		table.insert(masteries, { id = spellId, xp = tonumber(xp) or 0 })
	end
	table.sort(masteries, function(a, b)
		return a.xp > b.xp
	end)
	for _, entry in masteries do
		local rank = 1
		for i, need in Progression03.MasteryRanks do
			if entry.xp >= need then
				rank = i
			end
		end
		local nextNeed = Progression03.MasteryRanks[rank + 1]
		ctx.row(
			`  {entry.id}: {Progression03.MasteryNames[rank]} · {entry.xp} XP{if nextNeed
				then ` (next at {nextNeed})`
				else ""}`
		)
	end
	ctx.row("Achievements")
	for id, at in s.achievements or {} do
		ctx.row(`  {id} · {date(at)}`)
	end
	ctx.row(`Expeditions (last {#(s.history or {})})`)
	for _, entry in s.history or {} do -- newest first
		ctx.row(
			`  {entry.Outcome} · {entry.MapId} · {entry.Items} items · {entry.Value or entry.Gold or 0} gold · {date(
				entry.At
			)}`
		)
	end
end

return MenuTabs
