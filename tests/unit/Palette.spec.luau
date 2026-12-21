local H = require("./Harness")
local Palette = require("../../src/shared/Theme/Palette")

-- WCAG 2.x relative luminance and contrast ratio.
local function channel(c: number): number
	c /= 255
	return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

local function luminance(hex: string): number
	local r = tonumber(string.sub(hex, 2, 3), 16) :: number
	local g = tonumber(string.sub(hex, 4, 5), 16) :: number
	local b = tonumber(string.sub(hex, 6, 7), 16) :: number
	return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
end

local function contrast(a: string, b: string): number
	local la, lb = luminance(a), luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

return function()
	H.suite("Palette contrast (WCAG AA, 4.5:1 for text)", function()
		local pairs_ = {
			{ "Text", "Panel" },
			{ "Text", "Card" },
			{ "Text", "CardHover" },
			{ "TextMuted", "Panel" },
			{ "TextMuted", "Card" },
			{ "TextOnGold", "Gold" },
			{ "GoldSoft", "Card" },
			{ "PurpleSoft", "PurpleDeep" },
			{ "PurpleSoft", "Panel" },
			{ "DangerSoft", "Panel" },
		}
		for _, pair in pairs_ do
			H.test(`{pair[1]} on {pair[2]}`, function()
				local ratio = contrast((Palette :: any)[pair[1]], (Palette :: any)[pair[2]])
				H.expect(ratio >= 4.5, `contrast {string.format("%.2f", ratio)} is below 4.5`)
			end)
		end

		H.test("every palette entry is a #RRGGBB hex", function()
			for name, hex in Palette :: any do
				H.expect(string.match(hex, "^#%x%x%x%x%x%x$") ~= nil, `{name} = {hex}`)
			end
		end)
	end)
end
