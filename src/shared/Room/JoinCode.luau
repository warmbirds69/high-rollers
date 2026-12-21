--!strict
-- Room join codes: 6 characters from an alphabet without look-alikes (no 0/O, 1/I/L),
-- so a code read aloud over voice or typed on a phone is hard to get wrong.

local JoinCode = {}

JoinCode.Alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
JoinCode.Length = 6

function JoinCode.generate(random: Random): string
	local chars = table.create(JoinCode.Length)
	for i = 1, JoinCode.Length do
		local n = random:NextInteger(1, #JoinCode.Alphabet)
		chars[i] = string.sub(JoinCode.Alphabet, n, n)
	end
	return table.concat(chars)
end

-- Uppercases and drops spaces and dashes. Returns nil when the result can't be a code.
function JoinCode.normalize(text: string): string?
	local s = string.upper(text)
	s = string.gsub(s, "[%s%-]", "")
	if #s ~= JoinCode.Length then
		return nil
	end
	for i = 1, #s do
		if not string.find(JoinCode.Alphabet, string.sub(s, i, i), 1, true) then
			return nil
		end
	end
	return s
end

return table.freeze(JoinCode)
