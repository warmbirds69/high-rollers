--!strict
-- Raised hands: people in the audience asking for a seat. Pure, unit-tested.
-- The server stores when each hand went up as the Player attribute HR_HandAt (server time,
-- nil = hand down); every client builds the same line from it.

local RaisedHands = {}

RaisedHands.ATTRIBUTE = "HR_HandAt"

export type Hand = { userId: number, at: number }

-- Longest wait first.
function RaisedHands.sort(hands: { Hand }): { Hand }
	table.sort(hands, function(a, b)
		if a.at ~= b.at then
			return a.at < b.at
		end
		return a.userId < b.userId
	end)
	return hands
end

-- How long someone has waited: "0:07", "12:30", "1:02:05".
function RaisedHands.clock(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	local hours, minutes, rest = total // 3600, total // 60 % 60, total % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, rest)
	end
	return string.format("%d:%02d", minutes, rest)
end

return table.freeze(RaisedHands)
