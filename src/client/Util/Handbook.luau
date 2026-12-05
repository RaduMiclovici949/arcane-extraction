--!strict
-- 0.48 founder amendment (Home lane): open the handbook (Journal › How it
-- works) on a topic from wherever the player meets the concept: the crime
-- warning, the bounty board, the run HUD state line, a gold display.
--   Handbook.show("States")       -- Ghost / Red / Watch
--   Handbook.show("Currencies")
-- Topics: Shared/Util/HandbookTopics (unknown = the first topic).
-- HandbookController draws the page and reads the requested topic with
-- Handbook.take(); Handbook.button(parent, topic) is a small "?" button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage.Shared.Util.Text)
local HandbookTopics = require(ReplicatedStorage.Shared.Util.HandbookTopics)
local Nav = require(script.Parent.Nav)
local Ui = require(script.Parent.Ui)

local Handbook = {}

local requested: string? = nil
local listener: ((topic: string) -> ())? = nil

function Handbook.show(topic: string?)
	local id = HandbookTopics.resolve(topic)
	requested = id
	if listener then
		listener(id)
	end
	Nav.open("Journal", "Handbook")
end

-- HandbookController: the topic asked for since the last call (nil = none).
function Handbook.take(): string?
	local id = requested
	requested = nil
	return id
end

-- HandbookController: told at once when a topic is requested.
function Handbook.onRequest(fn: (topic: string) -> ())
	listener = fn
end

-- A small round "?" button that opens `topic` (24 px; 32 px given `size`).
function Handbook.button(parent: Instance, topic: string, size: number?): TextButton
	local side = size or 24
	local button = Ui.button(parent, Text.get("Ui.Handbook.Help"), UDim2.fromOffset(side, side), function()
		Handbook.show(topic)
	end)
	button.Name = "HandbookHelp"
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0.5, 0)
	end
	return button
end

return Handbook
