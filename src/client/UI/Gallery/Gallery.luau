--!nonstrict
-- UI Gallery: every component in every state, plus live checks for scaling and remote safety.
-- Studio only (opened with F8 or the rail button). Used for the Milestone 1 test pass.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Icons = require(script.Parent.Parent.Core.Icons)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Layers = require(script.Parent.Parent.Core.Layers)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Chip = require(script.Parent.Parent.Components.Chip)
local RoleBadge = require(script.Parent.Parent.Components.RoleBadge)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local SearchField = require(script.Parent.Parent.Components.SearchField)
local Dropdown = require(script.Parent.Parent.Components.Dropdown)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local Tabs = require(script.Parent.Parent.Components.Tabs)
local ListRow = require(script.Parent.Parent.Components.ListRow)
local Toast = require(script.Parent.Parent.Components.Toast)
local Skeleton = require(script.Parent.Parent.Components.Skeleton)
local SettingsController = require(script.Parent.Parent.Parent.Controllers.SettingsController)

local Gallery = {}

local function page(name: string, order: number): Frame
	return Create("Frame", {
		Name = `Page_{name}`,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Vertical, Theme.Space.M) },
	})
end

-- Horizontal row that wraps onto new lines.
local function flow(order: number, children: { Instance }): Frame
	local layout = Style.list(
		Enum.FillDirection.Horizontal,
		Theme.Space.S,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	layout.Wraps = true
	local frame: Frame = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Children = { layout },
	})
	for i, child in children do
		if child:IsA("GuiObject") and child.LayoutOrder == 0 then
			child.LayoutOrder = i
		end
		child.Parent = frame
	end
	return frame
end

local function caption(text: string, order: number): TextLabel
	return Style.text("Label", string.upper(text), { LayoutOrder = order })
end

local function controlsPage(): Frame
	local p = page("Controls", 2)

	caption("Buttons", 1).Parent = p
	local primary = Button.new({ text = "Create Room", variant = "primary", icon = "plus" })
	local secondary = Button.new({ text = "Browse", variant = "secondary", icon = "server" })
	local danger = Button.new({ text = "Leave", variant = "danger", icon = "door-open" })
	local ghost = Button.new({ text = "Cancel", variant = "ghost" })
	flow(2, { primary.Instance, secondary.Instance, danger.Instance, ghost.Instance }).Parent = p

	local disabled = Button.new({ text = "Disabled", variant = "primary" })
	disabled:setDisabled(true)
	local loading = Button.new({ text = "Press to load", variant = "secondary" })
	loading.Activated:Connect(function()
		loading:setLoading(true)
		task.delay(2, function()
			loading:setLoading(false)
		end)
	end)
	local large =
		Button.new({ text = "Create", variant = "primary", size = "large", width = UDim.new(0, 220) })
	large.Activated:Connect(function()
		Toast.show("Large primary pressed", "success")
	end)
	flow(3, { disabled.Instance, loading.Instance, large.Instance }).Parent = p

	caption("Icon buttons", 4).Parent = p
	local bell = IconButton.new({ icon = "bell", accessibleName = "Bell", badge = 3 })
	local many = IconButton.new({ icon = "users", accessibleName = "Users", badge = 120 })
	local ghostIcon = IconButton.new({ icon = "settings", accessibleName = "Ghost", variant = "ghost" })
	local active = IconButton.new({ icon = "layout-grid", accessibleName = "Active", variant = "active" })
	local counter = 0
	bell.Activated:Connect(function()
		counter += 1
		bell:setBadge(3 + counter)
	end)
	flow(5, { bell.Instance, many.Instance, ghostIcon.Instance, active.Instance }).Parent = p

	caption("Inputs", 6).Parent = p
	local search =
		SearchField.new({ placeholder = "Search topics, hosts...", width = UDim.new(1, 0), layoutOrder = 7 })
	search.Instance.Parent = p
	local echo = Style.text("Meta", "Debounced text: (empty)", { LayoutOrder = 8 })
	echo.Parent = p
	search.Changed:Connect(function(text)
		echo.Text = `Debounced text: {if text == "" then "(empty)" else text}`
	end)

	local dropdown = Dropdown.new({
		options = {
			{ value = "en", label = "English" },
			{ value = "es", label = "Español" },
			{ value = "pt", label = "Português" },
			{ value = "fr", label = "Français" },
			{ value = "de", label = "Deutsch" },
		},
		selected = "en",
		width = 180,
	})
	local toggle = Toggle.new(true)
	local toggleState = Style.text("Meta", "On")
	toggle.Changed:Connect(function(v)
		toggleState.Text = if v then "On" else "Off"
	end)
	flow(9, { dropdown.Instance, toggle.Instance, toggleState }).Parent = p

	caption("Tabs", 10).Parent = p
	local tabs =
		Tabs.new({ { id = "tools", label = "Tools" }, { id = "manage", label = "Manage" } }, "tools", 11)
	tabs.Instance.Parent = p
	return p
end

local function identityPage(): Frame
	local p = page("Identity", 3)
	local userId = Players.LocalPlayer.UserId

	caption("Avatars (your real headshot)", 1).Parent = p
	flow(2, {
		Avatar.new({ userId = userId, size = 32 }).Instance,
		Avatar.new({ userId = userId, size = 48, ring = "purple" }).Instance,
		Avatar.new({ userId = userId, size = 72, ring = "gold", role = "Host" }).Instance,
		Avatar.new({ userId = userId, size = 96, role = "CoHost", muted = true }).Instance,
		Avatar.new({ userId = userId, size = 96, ring = "voice" }).Instance,
	}).Parent =
		p

	caption("Role badges", 3).Parent = p
	flow(4, { RoleBadge.new("Host", 28), RoleBadge.new("CoHost", 28) }).Parent = p

	caption("Chips", 5).Parent = p
	flow(6, {
		Chip.new({ text = "Just Chatting" }).Instance,
		Chip.new({ text = "Featured", tone = "gold", icon = "star" }).Instance,
		Chip.new({ text = "Live", tone = "purple", icon = "sparkles" }).Instance,
		Chip.new({ text = "Full 25 / 25", tone = "danger", icon = "lock" }).Instance,
	}).Parent =
		p

	local removableRow = flow(7, {})
	removableRow.Parent = p
	local function fillRemovable()
		for _, child in removableRow:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for i, name in { "Debate", "Music", "Trivia" } do
			local chip = Chip.new({ text = name, tone = "purple", removable = true, layoutOrder = i })
			chip.Removed:Connect(function()
				chip.Instance:Destroy()
			end)
			chip.Instance.Parent = removableRow
		end
	end
	fillRemovable()
	local reset = Button.new({ text = "Reset chips", variant = "ghost", layoutOrder = 8 })
	reset.Activated:Connect(fillRemovable)
	reset.Instance.Parent = p
	return p
end

local function feedbackPage(): Frame
	local p = page("Feedback", 4)

	caption("Toasts", 1).Parent = p
	local info = Button.new({ text = "Info", icon = "info" })
	local success = Button.new({ text = "Success", icon = "circle-check" })
	local err = Button.new({ text = "Error", icon = "triangle-alert" })
	info.Activated:Connect(function()
		Toast.show("You are now seated", "info")
	end)
	success.Activated:Connect(function()
		Toast.show("Room created", "success")
	end)
	err.Activated:Connect(function()
		Toast.show("That room is full", "error")
	end)
	flow(2, { info.Instance, success.Instance, err.Instance }).Parent = p

	caption("Loading skeleton", 3).Parent = p
	local card: Frame = Create("Frame", {
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 96),
		LayoutOrder = 4,
		Children = {
			Style.corner(Theme.Radius.Card),
			Style.padding(Theme.Space.L),
			Skeleton.new(UDim2.fromOffset(64, 64), Theme.Radius.Pill),
		},
	})
	local lines: Frame = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(80, 4),
		Size = UDim2.new(1, -80, 1, -8),
		Children = {
			Style.list(Enum.FillDirection.Vertical, 10),
			Skeleton.new(UDim2.new(0.7, 0, 0, 16), 6, 1),
			Skeleton.new(UDim2.new(0.45, 0, 0, 12), 6, 2),
			Skeleton.new(UDim2.new(0.3, 0, 0, 12), 6, 3),
		},
		Parent = card,
	})
	local _ = lines
	card.Parent = p

	caption("List rows", 5).Parent = p
	for i, spec in
		{
			{ icon = "settings", title = "Edit Room", subtitle = "Topic, map, language and who can join." },
			{ icon = "armchair", title = "Open Seats", subtitle = "Let the audience claim seats." },
			{ icon = "shield", title = "Ban List", subtitle = "See who's banned and lift bans." },
		}
	do
		local row = ListRow.new({
			icon = spec.icon,
			title = spec.title,
			subtitle = spec.subtitle,
			layoutOrder = 5 + i,
		})
		row.Activated:Connect(function()
			Toast.show(`Row pressed: {spec.title}`, "info", 2)
		end)
		row.Instance.Parent = p
	end
	return p
end

local function networkPage(): Frame
	local p = page("Checks", 5)

	caption("Screen", 1).Parent = p
	local screenLabel = Style.text("Body", "", { LayoutOrder = 2 })
	screenLabel.Parent = p
	local function updateScreen()
		local size = Viewport.Size:get()
		screenLabel.Text =
			`{math.floor(size.X)} x {math.floor(size.Y)}  ·  {Viewport.Breakpoint:get()}  ·  UI scale {string.format(
				"%.2f",
				Layers.Scale:get()
			)}`
	end
	Viewport.Size.Changed:Connect(updateScreen)
	Layers.Scale.Changed:Connect(updateScreen)
	updateScreen()

	caption("Icon atlas", 3).Parent = p
	if Icons.isAtlasUploaded() then
		Chip.new({ text = "Uploaded", tone = "purple", icon = "check", layoutOrder = 4 }).Instance.Parent = p
	else
		Chip.new({
			text = "Not uploaded: set Config/Assets.IconAtlas",
			tone = "danger",
			icon = "triangle-alert",
			layoutOrder = 4,
		}).Instance.Parent =
			p
	end

	caption("Remote safety (Settings_Update: 5 burst, 1 per second)", 5).Parent = p
	local accepted, dropped = 0, 0
	local lastReason = "none"
	local stats = Style.text("BodyStrong", "", { LayoutOrder = 7 })
	local reasonLabel = Style.text("Meta", "", {
		LayoutOrder = 8,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
	})
	local function render()
		stats.Text = `Accepted {accepted}   ·   Dropped {dropped}`
		reasonLabel.Text = `Last drop reason: {lastReason}`
	end
	SettingsController.Accepted:Connect(function()
		accepted += 1
		render()
	end)
	NetClient.on("Debug_Violation", function(_name: string, reason: string)
		dropped += 1
		lastReason = reason
		render()
	end)

	local spam = Button.new({ text = "Send 20 valid updates at once", icon = "server" })
	spam.Activated:Connect(function()
		local now = SettingsController.current()
		for _ = 1, 20 do
			SettingsController.request(now)
		end
	end)
	local malformed = Button.new({ text = "Send 6 malformed requests", icon = "triangle-alert" })
	malformed.Activated:Connect(function()
		local bad: { any } = {
			"not a table",
			{ uiScale = 1 }, -- missing field
			{ uiScale = 1, reducedMotion = false, admin = true }, -- unknown field
			{ uiScale = 3, reducedMotion = false }, -- value not allowed
			{ uiScale = 0 / 0, reducedMotion = false }, -- NaN
			{ uiScale = 1, reducedMotion = "yes" }, -- wrong type
		}
		for _, payload in bad do
			NetClient.fire("Settings_Update", payload)
		end
	end)
	local resetCounts = Button.new({ text = "Reset counts", variant = "ghost" })
	resetCounts.Activated:Connect(function()
		accepted, dropped, lastReason = 0, 0, "none"
		render()
	end)
	flow(6, { spam.Instance, malformed.Instance, resetCounts.Instance }).Parent = p
	stats.Parent = p
	reasonLabel.Parent = p
	Style.text(
		"Meta",
		"Expected: 20 valid gives 5 accepted and 15 dropped. Wait 6 seconds, then 6 malformed gives 6 dropped.",
		{
			LayoutOrder = 9,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
		}
	).Parent =
		p
	render()
	return p
end

function Gallery.new(): Panel.Panel
	local panel = Panel.new({
		title = "UI Gallery",
		subtitle = "Every component and state. Studio only.",
		width = 760,
		maxHeight = 760,
	})

	local tabs = Tabs.new({
		{ id = "Controls", label = "Controls" },
		{ id = "Identity", label = "Identity" },
		{ id = "Feedback", label = "Feedback" },
		{ id = "Checks", label = "Checks" },
	}, "Controls", 1)
	tabs.Instance.Parent = panel.Body

	local pages: { [string]: Frame } = {
		Controls = controlsPage(),
		Identity = identityPage(),
		Feedback = feedbackPage(),
		Checks = networkPage(),
	}
	for _, frame in pages do
		frame.Parent = panel.Body
	end
	local function showPage(id: string)
		for name, frame in pages do
			frame.Visible = name == id
		end
	end
	tabs.Changed:Connect(showPage)
	showPage("Controls")

	return panel
end

return Gallery
