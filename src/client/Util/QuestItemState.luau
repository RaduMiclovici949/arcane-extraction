--!strict
-- 0.46 FD42.28.b: which authored (catalog) quests use an item, from the
-- latest QuestSnapshot (`itemQuests`; QuestService builds it, the catalog
-- itself stays on the server). One listener for every reader. Display only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local QuestItemState = {}

local latest: { [string]: { { title: string, state: string, role: string? } } } = {}
local requested = false

Net.get("QuestSnapshot").OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) == "table" and type(snapshot.itemQuests) == "table" then
		latest = snapshot.itemQuests
	end
end)

-- "Quest: A (active), B" for an item, or nil when no authored quest uses it.
function QuestItemState.line(itemId: string): string?
	if not requested then
		requested = true
		Net.get("RequestQuestSnapshot"):FireServer()
	end
	local rows = latest[itemId]
	if not rows or #rows == 0 then
		return nil
	end
	local needs: { string } = {}
	local gives: { string } = {}
	for _, row in rows do
		local list = if row.role == "reward" then gives else needs
		if #list < 3 then
			table.insert(
				list,
				row.title
					.. (if row.state == "active" then " (active)" elseif row.state == "done" then " (done)" else "")
			)
		end
	end
	local parts: { string } = {}
	if #needs > 0 then
		table.insert(parts, "Needed by: " .. table.concat(needs, ", "))
	end
	if #gives > 0 then
		table.insert(parts, "Reward of: " .. table.concat(gives, ", ") .. (if #rows > 6 then ", ..." else ""))
	end
	return table.concat(parts, ". ")
end

return QuestItemState
