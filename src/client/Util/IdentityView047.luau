--!strict
-- 0.47 G01: the identity tab's lore, lineage evolution and Path journey rows
-- (MenuSections046 Identity section). Display + intent only: the evolution
-- preview and every journey step come from the server's IdentitySnapshot
-- (IdentityService, Identity047 flag); lore text from Config/IdentityLore047.
-- Plain menu rows with tap buttons, so it works the same on touch and PC.
-- A snapshot without `evolution` / `journeys` (flag off) adds only the lore.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Cosmetics = require(Shared.Config.Cosmetics)
local IdentityLore047 = require(Shared.Config.IdentityLore047)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)

local IdentityView047 = {}

type Row = (text: string, buttonText: string?, onClick: (() -> ())?) -> ()

local open: { [string]: boolean? } = {}

local function pct(value: number): string
	return tostring(math.floor(value * 1000 + 0.5) / 10)
end

local function lineageName(id: string?): string
	local lineage = id and Lineages.ById[id]
	return if lineage then lineage.displayName else (id or "?")
end

local function lore(row: Row, s: any)
	local lineageLore = IdentityLore047.Lineages[s.lineage]
	if lineageLore then
		row(Text.format("Ui.Identity047.LineageLore", { family = lineageLore.family, text = lineageLore.lore }))
	end
	local pathLore = s.path ~= "" and IdentityLore047.Paths[s.path] or nil
	if pathLore then
		row(Text.format("Ui.Identity047.PathLore", { path = s.path, text = pathLore.lore }))
	end
end

local function evolution(row: Row, s: any)
	local e = s.evolution
	if type(e) ~= "table" then
		return
	end
	row(Text.get("Ui.Identity047.EvolutionHeader"))
	if not e.target then
		row(Text.format("Ui.Identity047.EvolveTop", { name = lineageName(e.from) }))
		return
	end
	row(Text.format("Ui.Identity047.EvolveNext", {
		name = lineageName(e.target),
		rarity = e.rarity,
		rank = e.needRank,
		have = e.rank,
	}))
	for _, d in e.delta do
		row(Text.format("Ui.Identity047.EvolveDelta", {
			stat = d.stat,
			before = pct(d.before),
			after = pct(d.after),
			cap = if d.cap then pct(d.cap) else "-",
		}))
	end
	if e.pending then
		row(Text.get("Ui.Identity047.EvolvePending"))
	elseif e.owned and e.freeUsed then
		row(Text.get("Ui.Identity047.EvolveUsed"))
	elseif e.owned then
		row(Text.get("Ui.Identity047.EvolveOwned"))
	end
	if e.eligible and s.hub and not e.pending and not (e.owned and e.freeUsed) then
		row(Text.get("Ui.Identity047.EvolveConfirm"), Text.get("Ui.Identity047.EvolveButton"), function()
			Net.get("RequestLineageEvolve"):FireServer(e.target) -- the server answers with a fresh snapshot
		end)
	end
end

local function stepLabel(journey: any, step: any): string
	if step.kind == "path_owned" then
		return Text.format("Ui.Identity047.StepOwned", { path = journey.path })
	elseif step.kind == "path_level" then
		return Text.format("Ui.Identity047.StepLevel", { path = journey.path, level = step.level })
	elseif step.kind == "research" then
		return Text.format("Ui.Identity047.StepResearch", { name = step.name or "?" })
	end
	return Text.format("Ui.Identity047.StepQuest", { name = step.name or "?" })
end

local function journeys(row: Row, s: any, rerender: () -> ())
	if type(s.journeys) ~= "table" then
		return
	end
	row(Text.get("Ui.Identity047.JourneysHeader"))
	for _, journey in s.journeys do
		local done = 0
		for _, step in journey.steps do
			if step.done then
				done += 1
			end
		end
		local def = Cosmetics[journey.title]
		local title = if def then def.displayName else journey.title
		row(
			Text.format(if journey.paid then "Ui.Identity047.JourneyPaid" else "Ui.Identity047.JourneyRow", {
				path = journey.path,
				done = done,
				total = #journey.steps,
				title = title,
			}),
			Text.get(if open[journey.path] then "Ui.Identity047.Hide" else "Ui.Identity047.Show"),
			function()
				open[journey.path] = if open[journey.path] then nil else true
				rerender()
			end
		)
		if open[journey.path] then
			local pathLore = IdentityLore047.Paths[journey.path]
			if pathLore then
				row(Text.format("Ui.Identity047.JourneyLore", { text = pathLore.lore }))
			end
			for _, step in journey.steps do
				row(Text.format(if step.done then "Ui.Identity047.StepDone" else "Ui.Identity047.StepOpen", {
					label = stepLabel(journey, step),
				}))
			end
		end
	end
end

-- Appends the 0.47 rows to the Identity section.
function IdentityView047.rows(row: Row, s: any, rerender: () -> ())
	lore(row, s)
	evolution(row, s)
	journeys(row, s, rerender)
end

return IdentityView047
