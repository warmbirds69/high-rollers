--!strict
-- HIGH ROLLERS colour palette as hex strings.
-- Kept free of Roblox types so it can be unit-tested outside Studio.
-- Rule: gold means "act", purple means "state", everything else is charcoal.

local Palette = {
	-- Surfaces
	Base = "#0B0B0E", -- screen dim behind panels
	Panel = "#17151B", -- panels, chat column (spec colour)
	Card = "#1D1D24", -- cards, list rows, inputs
	CardHover = "#26262F", -- hover / pressed
	CardRaised = "#2C2C36", -- toggles, tab tracks
	Line = "#2E2E38", -- 1px borders

	-- Accents
	Gold = "#D4AF37", -- primary actions, featured edge, host crown, focus ring
	GoldSoft = "#F1D27A", -- gold text on dark, counts
	GoldPressed = "#B8952B",
	Purple = "#7B4FE0", -- selected, live, active tab, your own messages
	PurpleSoft = "#B49CF5", -- purple text on dark
	PurpleDeep = "#2A1B4D", -- purple chip fills

	-- Text
	Text = "#F2F2F5",
	TextMuted = "#9A9AA8",
	TextOnGold = "#141210",

	-- Status
	Danger = "#E5484D",
	DangerSoft = "#FF8589",
	Success = "#3DD68C", -- voice-active ring only
}

return table.freeze(Palette)
