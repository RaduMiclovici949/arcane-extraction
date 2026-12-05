--!strict
-- 0.48 WP07 transaction acknowledgement (PX05-53, contract C-PROJ). Pure,
-- unit-tested (tests/Recovery048). The client tracks one request at a time:
--
--   Pending   sent, no answer yet ("Confirming...")
--   Success   the server answered with a verified success
--   Rejected  the server answered with a verified refusal (and its reason)
--   Unknown   no answer within the timeout: NOT a rejection. The player is
--             told it isn't confirmed yet and to check before trying again
--             (retry-safe: the server re-checks everything).
--   Stale     an answer for a request that is no longer the current one
--
-- Only a server answer can make Success or Rejected; time alone can only
-- make Unknown. A late server answer still resolves an Unknown request.

local TxAck = {}

export type State = "Idle" | "Pending" | "Success" | "Rejected" | "Unknown"
export type Tx = { id: number, state: State, sentAt: number, reason: string? }

function TxAck.new(): Tx
	return { id = 0, state = "Idle", sentAt = 0, reason = nil }
end

-- A new request replaces the previous one (its late answer becomes stale).
function TxAck.send(tx: Tx, now: number): number
	tx.id += 1
	tx.state = "Pending"
	tx.sentAt = now
	tx.reason = nil
	return tx.id
end

-- The server's answer for request `id`. Returns the resulting state, or
-- "Stale" (nothing changed) when `id` is not the current request.
function TxAck.answer(tx: Tx, id: number, ok: boolean, reason: string?): State | "Stale"
	if id ~= tx.id or tx.state == "Idle" or tx.state == "Success" or tx.state == "Rejected" then
		return "Stale"
	end
	tx.state = if ok then "Success" else "Rejected"
	tx.reason = if ok then nil else reason
	return tx.state
end

-- Called on a timer: a pending request without an answer becomes Unknown
-- (never Rejected).
function TxAck.tick(tx: Tx, now: number, timeout: number): State
	if tx.state == "Pending" and now - tx.sentAt >= timeout then
		tx.state = "Unknown"
	end
	return tx.state
end

-- Strings048/Recovery key for each state.
function TxAck.textKey(state: State): string?
	if state == "Pending" then
		return "Recovery.Ack.Pending"
	elseif state == "Success" then
		return "Recovery.Ack.Success"
	elseif state == "Rejected" then
		return "Recovery.Ack.Rejected"
	elseif state == "Unknown" then
		return "Recovery.Ack.Unknown"
	end
	return nil
end

return table.freeze(TxAck)
