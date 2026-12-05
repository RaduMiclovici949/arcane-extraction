--!strict
-- 0.48 WP03: the Grimoire's Knowledge page (PX02-44 searchable knowledge,
-- PX02-04 / 05 hint settings, PX02-80 plain terms, ED-0.48-08 lesson replay).
-- Display + intent only: states and mode come from DiscoverySnapshot
-- (DiscoveryService), words from Config/Strings048/Discovery. Advanced
-- systems are listed only once met or when the player asks for more topics
-- (PX01-26 / PX02-43). Lessons call PrologueService's own remote
-- (RequestPrologue "Replay" / "Lessons"); the server decides if a replay can
-- start (Tavern, not in an expedition, not busy). Rows are the menu's plain
-- rows (tap buttons on touch). No snapshot (Discovery048 off) = no entry row.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Discovery = require(Shared.Config.Discovery)
local Prologue = require(Shared.Config.Prologue048)
local DiscoveryRules = require(Shared.Util.DiscoveryRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local DiscoveryState = require(script.Parent.DiscoveryState)

local KnowledgeView = {}

type Ctx = {
	list: ScrollingFrame,
	row: (text: string, buttonText: string?, onClick: (() -> ())?) -> (),
	render: () -> (),
	state: { [string]: any },
	close: () -> (),
}

local STATE_KEYS: { [number]: string } = {
	[0] = "Ui.Knowledge.State.Unseen",
	[1] = "Ui.Knowledge.State.Encountered",
	[2] = "Ui.Knowledge.State.Explained",
	[3] = "Ui.Knowledge.State.Dismissed",
	[4] = "Ui.Knowledge.State.Used",
}
local NEXT_MODE: { [string]: string } = { Full = "Brief", Brief = "Off", Off = "Full" }

local rerender: (() -> ())? = nil
DiscoveryState.listen(function()
	if rerender then
		rerender()
	end
end)

-- The entry row at the end of the Grimoire tab.
function KnowledgeView.row(ctx: Ctx)
	if not DiscoveryState.on() then
		return
	end
	ctx.row(Text.get("Ui.Knowledge.Row"), Text.get("Ui.Knowledge.Open"), function()
		ctx.state.knowledgeOpen = true
		ctx.render()
	end)
end

local function searchBox(ctx: Ctx)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, -8, 0, 30)
	frame.Parent = ctx.list
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -64, 1, -2)
	box.BackgroundColor3 = Ui.Colors.PanelLight
	box.TextColor3 = Ui.Colors.Text
	box.PlaceholderText = Text.get("Ui.Knowledge.SearchHint")
	box.Text = ctx.state.knowledgeQuery or ""
	box.TextSize = 14
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = frame
	local function apply()
		ctx.state.knowledgeQuery = string.sub(box.Text, 1, 40)
		ctx.render()
	end
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			apply()
		end
	end)
	local button = Ui.button(frame, Text.get("Ui.Knowledge.Search"), UDim2.fromOffset(60, 28), apply)
	button.Position = UDim2.new(1, -60, 0, 0)
end

local function topicTexts(id: string): { string }
	return {
		Text.get(`Discovery.Title.{id}`),
		Text.get(`Discovery.Hint.{id}`),
		Text.get(`Discovery.More.{id}`),
	}
end

local function lessons(ctx: Ctx)
	ctx.row(Text.get("Ui.Knowledge.Lessons"))
	if PlaceInfo.kind() ~= "Tavern" then
		ctx.row(Text.get("Ui.Knowledge.LessonsWhere"))
		return
	end
	for _, lesson in Prologue.Lessons do
		ctx.row(`  {Text.get(`Ui.Prologue.Lesson.{lesson.id}`)}`, Text.get("Ui.Knowledge.Replay"), function()
			Net.get("RequestPrologue"):FireServer("Replay", lesson.id)
			ctx.close()
		end)
	end
	ctx.row(Text.get("Ui.Knowledge.LessonsWhere"), Text.get("Ui.Knowledge.ListLessons"), function()
		Net.get("RequestPrologue"):FireServer("Lessons")
	end)
end

-- The page itself; returns true when it drew (the Grimoire tab stops there).
function KnowledgeView.draw(ctx: Ctx): boolean
	rerender = ctx.render
	local snapshot = DiscoveryState.get()
	if not ctx.state.knowledgeOpen or not snapshot then
		return false
	end
	local query: string = ctx.state.knowledgeQuery or ""
	local showAll = ctx.state.knowledgeAll == true
	local shown: { string } = {}
	local hiddenAdvanced = 0
	for _, feature in Discovery.List do
		if snapshot.live[feature.id] then
			local state = DiscoveryRules.state(snapshot.states, feature.id)
			if not DiscoveryRules.listed(feature.id, state, showAll) then
				hiddenAdvanced += 1
			elseif DiscoveryRules.matches(query, topicTexts(feature.id)) then
				table.insert(shown, feature.id)
			end
		end
	end
	ctx.row(Text.format("Ui.Knowledge.Title", { count = #shown }), Text.get("Ui.Knowledge.Back"), function()
		ctx.state.knowledgeOpen = nil
		ctx.render()
	end)
	ctx.row(
		Text.format("Ui.Knowledge.Hints", { mode = Text.get(`Discovery.Mode.{snapshot.mode}`) }),
		Text.get("Ui.Knowledge.Mode"),
		function()
			DiscoveryState.request("Mode", NEXT_MODE[snapshot.mode] or "Full")
		end
	)
	ctx.row(Text.get("Ui.Knowledge.Reset"), Text.get("Ui.Knowledge.Open"), function()
		DiscoveryState.request("Reset")
	end)
	searchBox(ctx)
	if query ~= "" then
		ctx.row(Text.format("Ui.Knowledge.Found", { count = #shown }))
	end
	for _, id in shown do
		local state = DiscoveryRules.state(snapshot.states, id)
		local open = ctx.state.knowledgeTopic == id
		ctx.row(
			`{Text.get(`Discovery.Title.{id}`)} ({Text.get(STATE_KEYS[state] or STATE_KEYS[0])})`,
			Text.get(if open then "Ui.Discovery.Less" else "Ui.Discovery.More"),
			function()
				ctx.state.knowledgeTopic = if open then nil else id
				if not open and state < 2 then
					-- reading a topic on purpose counts as explained
					DiscoveryState.request("Seen", id)
				end
				ctx.render()
			end
		)
		if open then
			ctx.row(`  {Text.get(`Discovery.Hint.{id}`)}`)
			ctx.row(`  {Text.get(`Discovery.More.{id}`)}`)
		end
	end
	if hiddenAdvanced > 0 or showAll then
		ctx.row("", Text.get(if showAll then "Ui.Knowledge.FewerTopics" else "Ui.Knowledge.MoreTopics"), function()
			ctx.state.knowledgeAll = not showAll
			ctx.render()
		end)
	end
	ctx.row(Text.get("Ui.Knowledge.Terms"))
	for _, term in Discovery.Terms do
		local texts = { Text.get(`Discovery.Term.{term}`), Text.get(`Discovery.TermText.{term}`) }
		if DiscoveryRules.matches(query, texts) then
			ctx.row(`  {texts[1]}: {texts[2]}`)
		end
	end
	lessons(ctx)
	return true
end

return KnowledgeView
