--!strict
-- Contract board rules (Update 0.3 WP7, F05). Pure, unit-tested.
-- Operates on the save's `Contracts` (owner: ContractService):
--   { Boards = { [category] = { Cycle, Offers = { templateId }, Rerolls } },
--     Active = { { Id, Template, Progress, Expires } }, Next = number }
-- Offers for a cycle are a deterministic function of (userId, category,
-- cycle, reroll count), so reconnecting never changes them. Accepting
-- issues an instance with its own id ("<cycle>-<n>") and expiry; the claim
-- receipt key is "contract:<instance id>" (ReceiptService: exactly once).

local Contracts = require(game:GetService("ReplicatedStorage").Shared.Config.Contracts)

local ContractBoard = {}

-- Accepted = templates accepted this cycle: never offered again until the
-- next cycle (a reroll can't bring an accepted contract back = no farming).
export type Board = { Cycle: number, Offers: { string }, Rerolls: number, Accepted: { string }? }
export type Active = { Id: string, Template: string, Progress: number, Expires: number?, Authored: boolean? }
export type State = { Boards: { [string]: Board }, Active: { Active }, Next: number }

function ContractBoard.newState(): State
	return { Boards = {}, Active = {}, Next = 0 }
end

function ContractBoard.cycleOf(category: string, now: number): number
	return math.floor(now / Contracts.CycleSeconds[category])
end

local function offersFor(
	userId: number,
	category: string,
	cycle: number,
	rerolls: number,
	exclude: { string }?
): { string }
	local pool: { string } = {}
	for _, template in Contracts.List do
		-- 0.47 G04: veteran variants live on the authored boards only (the
		-- legacy board stays exactly the 0.3 F05 board)
		if template.category == category and not template.veteran and not table.find(exclude or {}, template.id) then
			table.insert(pool, template.id)
		end
	end
	local rng = Random.new(userId * 1_000_003 + cycle * 101 + rerolls * 7 + #category)
	-- Fisher-Yates on a copy, take the first N (no duplicates)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local result = {}
	for i = 1, math.min(Contracts.Offers[category], #pool) do
		table.insert(result, pool[i])
	end
	return result
end

-- The board for this cycle (issued once per cycle; same on reconnect).
function ContractBoard.board(state: State, userId: number, category: string, now: number): Board
	local cycle = ContractBoard.cycleOf(category, now)
	local existing = state.Boards[category]
	if existing and existing.Cycle == cycle then
		return existing
	end
	local board: Board = { Cycle = cycle, Offers = offersFor(userId, category, cycle, 0), Rerolls = 0 }
	state.Boards[category] = board
	return board
end

-- Reroll the unaccepted offers. Returns ok, gold cost (0 for the free one).
function ContractBoard.reroll(state: State, userId: number, category: string, now: number): (boolean, number)
	local board = ContractBoard.board(state, userId, category, now)
	local cost = 0
	if board.Rerolls >= Contracts.FreeRerolls then
		cost = Contracts.RerollGoldPerTier * 1 -- tier-1 board in 0.3
	end
	board.Rerolls += 1
	board.Offers = offersFor(userId, category, board.Cycle, board.Rerolls, board.Accepted)
	return true, cost
end

-- Accept an offer from this cycle's board. Returns the instance or nil + reason.
function ContractBoard.accept(state: State, userId: number, templateId: string, now: number): (Active?, string?)
	local template = Contracts.ById[templateId]
	if not template then
		return nil, "unknown contract"
	end
	if #state.Active >= Contracts.MaxActive then
		return nil, `at most {Contracts.MaxActive} active contracts`
	end
	local board = ContractBoard.board(state, userId, template.category, now)
	local index = table.find(board.Offers, templateId)
	if not index then
		return nil, "not on today's board"
	end
	table.remove(board.Offers, index) -- an accepted offer leaves the board
	board.Accepted = board.Accepted or {}
	table.insert(board.Accepted :: { string }, templateId)
	state.Next += 1
	local cycleLength = Contracts.CycleSeconds[template.category]
	local instance: Active = {
		Id = `{template.category}-{board.Cycle}-{state.Next}`,
		Template = templateId,
		Progress = 0,
		Expires = (board.Cycle + 1) * cycleLength,
	}
	table.insert(state.Active, instance)
	return instance, nil
end

-- Adds progress from settled run facts. Returns instances that just completed.
function ContractBoard.progress(state: State, facts: { [string]: number }, now: number, mapId: string?): { Active }
	local completed = {}
	for _, instance in state.Active do
		local template = Contracts.ById[instance.Template]
		if
			template
			and (not template.mapId or template.mapId == mapId)
			and (not instance.Expires or now < instance.Expires)
			and instance.Progress < template.count
		then
			-- 0.47 G04: a conditioned (veteran) template counts only its qualified fact
			local key = if template.condition then `{template.kind}:{template.condition}` else template.kind
			instance.Progress = math.min(template.count, instance.Progress + (facts[key] or 0))
			if instance.Progress >= template.count then
				table.insert(completed, instance)
			end
		end
	end
	return completed
end

-- Removes expired and completed instances (no penalty). Returns removed count.
function ContractBoard.prune(state: State, now: number): number
	local removed = 0
	for i = #state.Active, 1, -1 do
		local instance = state.Active[i]
		local template = Contracts.ById[instance.Template]
		if
			not instance.Authored
			and ((instance.Expires and now >= instance.Expires) or not template or instance.Progress >= template.count)
		then
			table.remove(state.Active, i)
			removed += 1
		end
	end
	return removed
end

function ContractBoard.receiptKey(instance: Active): string
	return `contract:{instance.Id}`
end

return ContractBoard
