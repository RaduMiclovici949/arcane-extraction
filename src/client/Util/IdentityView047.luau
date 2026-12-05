--!strict
-- 0.47 G01: the identity tab's lore, lineage evolution and Path journey rows
-- (MenuSections046 Identity section). Display + intent only: the evolution
-- preview and every journey step come from the server's IdentitySnapshot
-- (IdentityService, Identity047 flag); lore text from Config/IdentityLore047.
-- Plain menu rows with tap buttons, so it works the same on touch and PC.
-- A snapshot without `evolution` / `journeys` (flag off) adds only the lore.
-- 0.47 G-dual: the secondary lineage picker (snapshot `dual`, DualLineage047
-- flag): eligible archive entries, a combination preview (Util/DualLineage,
-- display only; the server re-checks everything), Set / Clear buttons.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Lineages = require(Shared.Config.Lineages)
local Cosmetics = require(Shared.Config.Cosmetics)
local IdentityLore047 = require(Shared.Config.IdentityLore047)
local Text = require(Shared.Util.Text)
local StatNames = require(Shared.Util.StatNames)
local Net = require(Shared.Net)
local DualLineage = require(Shared.Util.DualLineage)
local EffectivePower = require(Shared.Util.EffectivePower)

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
			stat = StatNames.label(d.stat),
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
		-- 0.47 H (OB-G-63): confirmed at the Tavern School Archive (the server checks)
		row(Text.get("Ui.Identity047.EvolveWhere"))
		row(Text.get("Ui.Identity047.EvolveConfirm"), Text.get("Ui.Identity047.EvolveButton"), function()
			Net.get("RequestLineageEvolve"):FireServer(e.target) -- the server answers with a fresh snapshot
		end)
	end
end

local DUAL_WHY: { [string]: string } = {
	same = "Ui.Identity047Dual.WhySame",
	family = "Ui.Identity047Dual.WhyFamily",
	pending = "Ui.Identity047Dual.WhyPending",
	rank = "Ui.Identity047Dual.WhyRank",
	unowned = "Ui.Identity047Dual.WhyUnowned",
	unknown = "Ui.Identity047Dual.WhyUnowned",
}

local function factorText(factor: number): string
	return tostring(math.floor(factor * 1000 + 0.5) / 1000)
end

local function previewRows(row: Row, rows: { any })
	for _, r in rows do
		row(Text.format(if r.cap then "Ui.Identity047Dual.PreviewRowCap" else "Ui.Identity047Dual.PreviewRow", {
			stat = StatNames.label(r.stat),
			primary = pct(r.primary),
			secondary = pct(r.secondary),
			combined = pct(r.combined),
			cap = if r.cap then pct(r.cap) else "",
		}))
	end
end

local previewing: number? = nil

local function dual(row: Row, s: any, rerender: () -> ())
	local d = s.dual
	if type(d) ~= "table" then
		return
	end
	local coefficient = math.floor((d.coefficient or 0.5) * 100 + 0.5)
	row(Text.format("Ui.Identity047Dual.Header", { pct = coefficient, rank = d.needRank }))
	if d.earlyAccess and (d.rank or 0) < d.needRank then
		row(Text.get("Ui.Identity047Dual.EarlyAccess"))
	elseif not d.eligible then
		row(Text.format("Ui.Identity047Dual.Locked", { rank = d.needRank, have = d.rank or 0 }))
	end
	if d.secondary then
		local lineage = Lineages.ById[d.secondary]
		row(
			Text.format("Ui.Identity047Dual.Current", {
				name = lineageName(d.secondary),
				family = if lineage then lineage.family else "?",
				factor = factorText(d.powerFactor or 1),
			}),
			if s.hub then Text.get("Ui.Identity047Dual.Clear") else nil,
			if s.hub
				then function()
					Net.get("RequestSetSecondary"):FireServer(0) -- the server answers with a fresh snapshot
				end
				else nil
		)
		previewRows(row, d.preview or {})
	else
		row(Text.get("Ui.Identity047Dual.NoneChosen"))
	end
	if #(d.candidates or {}) == 0 then
		row(Text.get("Ui.Identity047Dual.NoArchive"))
		return
	end
	for _, c in d.candidates do
		local lineage = Lineages.ById[c.lineage]
		local family = if lineage then lineage.family else "?"
		if c.problem then
			row(Text.format("Ui.Identity047Dual.CandidateBlocked", {
				name = lineageName(c.lineage),
				family = family,
				why = Text.format(DUAL_WHY[c.problem] or "Ui.Identity047Dual.WhyUnowned", { rank = d.needRank }),
			}))
		elseif c.lineage ~= d.secondary then
			local shown = previewing == c.index
			row(
				Text.format("Ui.Identity047Dual.Candidate", {
					name = lineageName(c.lineage),
					family = family,
					rarity = if lineage then lineage.rarity else "?",
				}),
				Text.get(if shown then "Ui.Identity047Dual.Hide" else "Ui.Identity047Dual.Preview"),
				function()
					previewing = if shown then nil else c.index
					rerender()
				end
			)
			if shown then
				local path = if s.path ~= "" then s.path else nil
				previewRows(row, DualLineage.preview(s.lineage, c.lineage, path, s.pathLevel))
				local factor = EffectivePower.dualFactor(s.lineage, c.lineage)
				local hint = Text.format("Ui.Identity047Dual.Hint", { pct = coefficient, factor = factorText(factor) })
				if s.hub then
					row(hint, Text.get("Ui.Identity047Dual.Choose"), function()
						previewing = nil
						Net.get("RequestSetSecondary"):FireServer(c.index)
					end)
				else
					row(hint)
				end
			end
		end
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

-- 0.48 redesign: the lineage page's evolution and secondary-lineage parts,
-- and the Path page's journeys, drawn separately.
function IdentityView047.lineageRows(row: Row, s: any, rerender: () -> ())
	evolution(row, s)
	dual(row, s, rerender)
end

function IdentityView047.pathRows(row: Row, s: any, rerender: () -> ())
	journeys(row, s, rerender)
end

-- Appends the 0.47 rows to the Identity section.
-- `loreShown` (0.48 WP08, Ui048): the identity tab already led with the
-- lore (UiRules.identityLines), so it is not repeated here.
function IdentityView047.rows(row: Row, s: any, rerender: () -> (), loreShown: boolean?)
	if not loreShown then
		lore(row, s)
	end
	evolution(row, s)
	dual(row, s, rerender)
	journeys(row, s, rerender)
end

return IdentityView047
