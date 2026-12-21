--!strict
-- Shared numeric limits. Servers enforce these; clients only use them for UX hints.

local Limits = {}

Limits.Room = table.freeze({
	TableSeats = 9, -- including the host seat
	AudienceSpots = 16,
	MaxPlayers = 25,
	TopicMaxLength = 60,
	NameMinLength = 3,
	MaxCategories = 3,
})

Limits.Settings = table.freeze({
	UiScaleOptions = table.freeze({ 0.9, 1, 1.1, 1.25 }),
})

return table.freeze(Limits)
