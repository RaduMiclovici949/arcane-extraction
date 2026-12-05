--!strict
-- 0.47 G03: the regional collections, completion achievements and legendary
-- journeys page inside the Grimoire menu tab (Util/MenuTabs.grimoire). Display
-- + intent only: every number comes from the server's CollectionSnapshot
-- (RegionalCollectionService, Collections047 flag); names come from config
-- through Shared/Util/CollectionRules. Rows are the menu's plain rows, so the
-- page works the same on touch (tap buttons) and keyboard / mouse.
-- No snapshot (flag off) = no entry row in the Grimoire.
-- 0.48 WP06 (Loot048; Shared/Util/CollectionLog): ACTIVE collections only
-- (no blocked or empty teaser rows, PX04-21), discovery vs what you hold now
-- (PX04-22), the next milestone (PX04-23 / 24), spoiler-safe unknown entries
-- with a regional clue (PX04-25 / 26), "Pin to Adventure Guide" through the
-- guide's own RequestGuide (PX04-27) and neutral, no-pressure copy (PX04-30).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collections = require(Shared.Config.Collections047)
local Cosmetics = require(Shared.Config.Cosmetics)
local Exploration047 = require(Shared.Config.Exploration047)
local JourneyFinales = require(Shared.Config.JourneyFinales047)
local CollectionRules = require(Shared.Util.CollectionRules)
local CollectionLog = require(Shared.Util.CollectionLog)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)

local CollectionView = {}

type Ctx = {
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	render: () -> (),
	state: { [string]: any },
}

local latest: any = nil
local rerender: (() -> ())? = nil

Net.get("CollectionSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" then
		return
	end
	latest = snapshot
	if rerender then
		rerender()
	end
end)
Net.get("RequestCollections"):FireServer()

-- snapshot entry state -> mark: 0 not findable yet, 1 missing, 2 recorded, 3 recorded + held now
local MARKS: { [number]: string } = {
	[0] = "Ui.Collections.MarkPending",
	[1] = "Ui.Collections.MarkMissing",
	[2] = "Ui.Collections.MarkRecorded",
	[3] = "Ui.Collections.MarkHeld",
}

local function titleName(id: string): string
	local def = Cosmetics[id]
	return if def then def.displayName else id
end

local function back(ctx: Ctx, key: string)
	ctx.row(Text.get("Ui.Collections.Open"), Text.get("Ui.Collections.Back"), function()
		ctx.state[key] = nil
		ctx.render()
	end)
end

local function lootOn(): boolean
	return FeatureFlags.isEnabled("Loot048")
end

-- 0.48 WP06: one collection, discovery vs ownership, spoiler-safe.
local function collectionPage048(ctx: Ctx, view: any, collection: Collections.Collection)
	ctx.row(
		Text.format("Loot.Collections.Header", {
			name = collection.name,
			recorded = view.recorded or 0,
			live = view.live or 0,
			pct = view.pct or 0,
			held = CollectionLog.heldCount(view),
		}),
		Text.get("Ui.Collections.Back"),
		function()
			ctx.state.collectionOpen = nil
			ctx.render()
		end
	)
	if FeatureFlags.isEnabled("Guide048") then
		local key = `Activity:{CollectionLog.guideKey(collection.id)}`
		ctx.row(Text.get("Loot.Collections.PinHint"), Text.get("Loot.Collections.Pin"), function()
			Net.get("RequestGuide"):FireServer("Pin", key) -- the guide decides (limit, validity)
		end)
	end
	local nextOne = CollectionLog.nextMilestone(collection, view)
	if nextOne then
		ctx.row(Text.format("Loot.Collections.Next", { pct = nextOne.pct, title = titleName(nextOne.title) }))
	else
		ctx.row(Text.get("Loot.Collections.AllMilestones"))
	end
	for _, milestone in collection.milestones do
		ctx.row(Text.format("Ui.Collections.Milestone", {
			pct = milestone.pct,
			title = titleName(milestone.title),
			plaque = if milestone.plaque then Text.get("Ui.Collections.Plaque") else "",
			state = Text.get(
				if table.find(view.paid or {}, milestone.pct) then "Ui.Collections.Earned" else "Ui.Collections.Locked"
			),
		}))
	end
	ctx.row(Text.get("Loot.Collections.Legend"))
	for i, entryId in collection.entries do
		local line = CollectionLog.entry(entryId, (view.states or {})[i] or 0, collection.region)
		if line then
			ctx.row(Text.format(line.key, line.args))
		end
	end
	ctx.row(Text.get("Loot.Collections.NoPressure"))
end

local function collectionPage(ctx: Ctx, view: any, collection: Collections.Collection)
	if lootOn() then
		collectionPage048(ctx, view, collection)
		return
	end
	ctx.row(
		Text.format("Ui.Collections.Header", {
			name = collection.name,
			recorded = view.recorded,
			live = view.live,
			pct = view.pct,
		}),
		Text.get("Ui.Collections.Back"),
		function()
			ctx.state.collectionOpen = nil
			ctx.render()
		end
	)
	if view.authored > view.live then
		ctx.row(Text.format("Ui.Collections.Pending", { n = view.authored - view.live }))
	end
	for _, milestone in collection.milestones do
		ctx.row(Text.format("Ui.Collections.Milestone", {
			pct = milestone.pct,
			title = titleName(milestone.title),
			plaque = if milestone.plaque then Text.get("Ui.Collections.Plaque") else "",
			state = Text.get(
				if table.find(view.paid or {}, milestone.pct) then "Ui.Collections.Earned" else "Ui.Collections.Locked"
			),
		}))
	end
	ctx.row(Text.get("Ui.Collections.Legend"))
	for i, entryId in collection.entries do
		local state = (view.states or {})[i] or 0
		ctx.row(Text.format("Ui.Collections.Entry", {
			mark = Text.get(MARKS[state] or MARKS[0]),
			name = CollectionRules.entryName(entryId),
		}))
	end
end

local STEP_TEXT = {
	regional_story = "Ui.Collections.StepStory",
	boss_challenge = "Ui.Collections.StepBoss",
	collection = "Ui.Collections.StepCollection",
	deep_expedition = "Ui.Collections.StepDeep",
	research = "Ui.Collections.StepResearch",
}

local function journeys(ctx: Ctx, s: any)
	ctx.row(Text.get("Ui.Collections.Journeys"))
	for i, journey in Collections.Journeys do
		local view = (s.journeys or {})[i] or { steps = {}, rewarded = false }
		local done = 0
		for _, ok in view.steps do
			if ok then
				done += 1
			end
		end
		ctx.row(Text.format("Ui.Collections.JourneyRow", {
			name = journey.name,
			done = done,
			total = #journey.steps,
			state = Text.get(if view.rewarded then "Ui.Collections.Complete" else "Ui.Collections.InProgress"),
		}))
		for index, step in journey.steps do
			ctx.row(Text.format("Ui.Collections.Step", {
				mark = Text.get(
					if view.steps[index] then "Ui.Collections.MarkRecorded" else "Ui.Collections.MarkMissing"
				),
				text = Text.format(STEP_TEXT[step.kind] or "Ui.Collections.StepStory", {
					name = CollectionRules.stepTargetName(step),
					pct = step.percent or 0,
				}),
			}))
		end
		ctx.row(Text.format("Ui.Collections.Finale", { text = journey.finale }))
		-- 0.47 H (OB-G-26): where the finale is performed, and whether it was
		local finale = JourneyFinales.ByJourney[journey.id]
		local site = finale and Exploration047.SiteById[finale.site]
		if site then
			ctx.row(Text.format("Ui.Collections.FinaleSite", {
				mark = Text.get(if view.finale then "Ui.Collections.MarkRecorded" else "Ui.Collections.MarkMissing"),
				site = site.name,
			}))
		end
	end
end

-- The entry row inside the Grimoire's chapter list (only with a snapshot).
function CollectionView.row(ctx: Ctx)
	if latest == nil then
		return
	end
	ctx.row(Text.get("Ui.Collections.Open"), Text.get("Ui.Collections.OpenButton"), function()
		ctx.state.collections = true
		ctx.state.collectionOpen = nil
		ctx.render()
	end)
end

-- Draws the collections page when it is open; false = the Grimoire draws.
function CollectionView.draw(ctx: Ctx): boolean
	if not ctx.state.collections or latest == nil then
		rerender = nil
		return false
	end
	rerender = ctx.render
	local s = latest
	local open = ctx.state.collectionOpen and Collections.ById[ctx.state.collectionOpen]
	if open then
		for i, collection in Collections.Collections do
			if collection == open then
				collectionPage(ctx, (s.collections or {})[i] or {}, open)
			end
		end
		return true
	end
	back(ctx, "collections")
	ctx.row(Text.get("Ui.Collections.Intro"), Text.get("Ui.Collections.Refresh"), function()
		Net.get("RequestCollections"):FireServer()
	end)
	local region = ""
	if lootOn() then
		-- PX04-21: only collections with something to find today
		for _, active in CollectionLog.active(s) do
			local collection, view = active.collection, active.view
			if collection.region ~= region then
				region = collection.region
				ctx.row(Text.format("Ui.Collections.Region", { region = Collections.RegionNames[region] or region }))
			end
			ctx.row(
				Text.format("Loot.Collections.Row", {
					name = collection.name,
					recorded = view.recorded or 0,
					live = view.live or 0,
					pct = view.pct or 0,
					held = CollectionLog.heldCount(view),
				}),
				Text.get("Ui.Collections.OpenButton"),
				function()
					ctx.state.collectionOpen = collection.id
					ctx.render()
				end
			)
		end
	end
	for i, collection in (if lootOn() then {} else Collections.Collections) :: { Collections.Collection } do
		if collection.region ~= region then
			region = collection.region
			ctx.row(Text.format("Ui.Collections.Region", { region = Collections.RegionNames[region] or region }))
		end
		local view = (s.collections or {})[i] or {}
		if collection.blocked then
			ctx.row(Text.format("Ui.Collections.Blocked", { name = collection.name }))
		else
			ctx.row(
				Text.format("Ui.Collections.Row", {
					name = collection.name,
					recorded = view.recorded or 0,
					live = view.live or 0,
					pct = view.pct or 0,
					paid = #(view.paid or {}),
					total = #collection.milestones,
				}),
				Text.get("Ui.Collections.OpenButton"),
				function()
					ctx.state.collectionOpen = collection.id
					ctx.render()
				end
			)
		end
	end
	local earned = s.achievements or {}
	local live = 0
	for _, achievement in Collections.Achievements do
		if not achievement.blocked then
			live += 1
		end
	end
	ctx.row(Text.format("Ui.Collections.Achievements", { earned = #earned, total = live }))
	for _, achievement in Collections.Achievements do
		if not achievement.blocked then
			ctx.row(Text.format("Ui.Collections.AchievementRow", {
				name = achievement.displayName,
				state = Text.get(
					if table.find(earned, achievement.id) then "Ui.Collections.Earned" else "Ui.Collections.Locked"
				),
			}))
		end
	end
	journeys(ctx, s)
	return true
end

return CollectionView
