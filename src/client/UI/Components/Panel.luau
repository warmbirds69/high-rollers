--!nonstrict
-- Centred panel shell used by every screen (browser, create room, settings, host actions).
-- Header: a purple title bar with an optional art icon, back arrow, title, one-line subtitle, close button.
-- Body: a scrolling column; add content to `Body`.
-- Height fits the content, up to maxHeight and 82% of the screen (72% on a phone); beyond that the body scrolls.
-- On a phone it sits a little lower, clear of the top bar's buttons.
-- open()/close() fade and rise using CanvasGroup transparency (instant with Reduce Motion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local IconButton = require(script.Parent.IconButton)
local Button = require(script.Parent.Button)

export type Props = {
	title: string,
	subtitle: string?,
	art: string?, -- full-colour icon beside the title
	width: number?,
	maxHeight: number?,
	showBack: boolean?,
	showClose: boolean?,
	keepOpen: boolean?, -- a click or tap outside does not close it (forms you type in)
	action: { text: string, art: string }?, -- a button in the title bar, left of the close button
}

export type Panel = {
	Instance: CanvasGroup,
	Body: ScrollingFrame,
	Back: Signal.Signal<>,
	CloseRequested: Signal.Signal<>,
	keepOpen: boolean, -- see Props; can be switched while the panel is open
	ActionActivated: Signal.Signal<>,
	open: (self: Panel) -> (),
	close: (self: Panel, onClosed: (() -> ())?) -> (),
	isOpen: (self: Panel) -> boolean,
	setTitle: (self: Panel, title: string, subtitle: string?) -> (),
	-- An amount in the title bar, left of the close button: it stays put while the body
	-- scrolls. nil hides it. Not together with `action`, which sits in the same place.
	setAmount: (self: Panel, art: string?, text: string?) -> (),
}

local HEADER_HEIGHT = 76
local ACTION_W = 116
local AMOUNT_W = 138 -- room kept for it beside the title; seven digits fit
local PHONE_TOP = 62 -- the top bar's row
local PHONE_BOTTOM = 8
local PHONE_HEIGHT = 0.72 -- of the screen, so the game stays visible around it

local Panel = {}

function Panel.new(props: Props): Panel
	local width = props.width or Theme.Size.PanelWidth
	local maxHeight = props.maxHeight or 640
	local back = Signal.new() :: Signal.Signal<>
	local closeRequested = Signal.new() :: Signal.Signal<>
	local actionActivated = Signal.new() :: Signal.Signal<>
	local opened = false

	local titleLabel = Style.text("Title", props.title, { Name = "Title", LayoutOrder = 1, TextSize = 24 })
	Chunky.ink(titleLabel, 2.5)
	local subtitleLabel = Style.text("Meta", props.subtitle or "", {
		Name = "Subtitle",
		LayoutOrder = 2,
		-- Wraps before the close button.
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = Theme.Color.Text,
		Visible = props.subtitle ~= nil,
	})

	local header: Frame = Create("Frame", {
		Name = "Header",
		BackgroundColor3 = Theme.Color.Purple,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT - Theme.Space.S),
		Children = {
			Create("UIGradient", {
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.42, 0.36, 0.5)),
				Rotation = 90,
			}),
			Style.padding(0, Theme.Space.L, 0, Theme.Space.L),
			-- Gold trim along the bottom of the title bar.
			Create("Frame", {
				Name = "Trim",
				BackgroundColor3 = Theme.Color.Gold,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, -Theme.Space.L, 1, 0),
				Size = UDim2.new(1, Theme.Space.L * 2, 0, 3),
			}),
		},
	})

	local textLeft = 0
	if props.showBack then
		local backButton =
			IconButton.new({ icon = "arrow-left", accessibleName = "Back", variant = "surface" })
		backButton.Instance.Position = UDim2.new(0, 0, 0.5, -20)
		backButton.Instance.Parent = header
		backButton.Activated:Connect(function()
			back:Fire()
		end)
		textLeft = 52
	end
	if props.art then
		Style.art(props.art, 46, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, textLeft, 0.5, -1),
			Rotation = -6,
			Parent = header,
		})
		textLeft += 56
	end

	local titleBlock: Frame = Create("Frame", {
		Name = "TitleBlock",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textLeft, 0),
		Size = UDim2.new(1, -textLeft - 48 - (if props.action then ACTION_W + 12 else 0), 1, 0),
		Children = {
			Style.list(
				Enum.FillDirection.Vertical,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			titleLabel,
			subtitleLabel,
		},
		Parent = header,
	})

	local amountLabel = Style.text("Heading", "", { Name = "Text", LayoutOrder = 2, TextSize = 18 })
	Chunky.ink(amountLabel)
	local amount: Frame = Create("Frame", {
		Name = "Amount",
		BackgroundColor3 = Theme.Color.Base,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -48, 0.5, -1),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Style.padding(0, 14, 0, 6),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			amountLabel,
		},
		Parent = header,
	})
	local amountArt: string? = nil

	if props.action then
		local action = Button.new({
			text = props.action.text,
			art = props.action.art,
			variant = "primary",
			width = UDim.new(0, ACTION_W),
		})
		action.Instance.Name = "Action"
		action.Instance.AnchorPoint = Vector2.new(1, 0.5)
		action.Instance.Position = UDim2.new(1, -48, 0.5, -1)
		action.Instance.Parent = header
		action.Activated:Connect(function()
			actionActivated:Fire()
		end)
	end

	if props.showClose ~= false then
		local closeButton = IconButton.new({
			icon = "x",
			art = "close",
			accessibleName = "Close",
			variant = "danger",
			size = 36,
		})
		closeButton.Instance.AnchorPoint = Vector2.new(1, 0)
		closeButton.Instance.Position = UDim2.new(1, 0, 0.5, -19)
		closeButton.Instance.Parent = header
		closeButton.Activated:Connect(function()
			closeRequested:Fire()
		end)
	end

	local bodyLayout = Style.list(Enum.FillDirection.Vertical, Theme.Space.M)
	local BODY_PADDING_TOP, BODY_PADDING_BOTTOM = Theme.Space.S, Theme.Space.L

	local body: ScrollingFrame = Create("ScrollingFrame", {
		Name = "Body",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, HEADER_HEIGHT),
		Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT),
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Color.Line,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Children = {
			Style.padding(BODY_PADDING_TOP, Theme.Space.L, BODY_PADDING_BOTTOM, Theme.Space.L),
			bodyLayout,
		},
	})

	local root: CanvasGroup = Create("CanvasGroup", {
		Name = "Panel",
		Active = true, -- or a tap between the controls reaches the dim and closes the panel
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, Theme.PanelRise),
		Size = UDim2.new(0, width, 0, HEADER_HEIGHT),
		BackgroundColor3 = Theme.Color.Panel,
		GroupTransparency = 1,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Gold, 2),
			Create("UIStroke", {
				Name = "Outline",
				Color = Theme.Color.Outline,
				Thickness = Theme.Size.OutlineWidth,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				BorderOffset = UDim.new(0, 2),
			}),
			header,
			body,
		},
	})

	-- Fit the panel to its content. Sizes are in unscaled units: the panel's own
	-- UIScale (added by PanelHost) scales the result, so the screen limit divides it out.
	local function currentScale(): number
		local uiScale = root:FindFirstChild("LayerScale")
		return if uiScale and uiScale:IsA("UIScale") then math.max(0.01, uiScale.Scale) else 1
	end

	local function fit()
		local scale = currentScale()
		local content = bodyLayout.AbsoluteContentSize.Y / scale
		local desired = HEADER_HEIGHT + BODY_PADDING_TOP + content + BODY_PADDING_BOTTOM
		local parent = root.Parent
		local screenHeight = if parent and parent:IsA("LayerCollector") then parent.AbsoluteSize.Y else 1080
		local screenLimit = if Viewport.isPhone()
			then math.min(screenHeight * PHONE_HEIGHT, screenHeight - PHONE_TOP - PHONE_BOTTOM) / scale
			else screenHeight * 0.82 / scale
		root.Size = UDim2.fromOffset(width, math.floor(math.min(desired, maxHeight, screenLimit)))
	end
	local function restingY(): number
		return if Viewport.isPhone() then (PHONE_TOP - PHONE_BOTTOM) / 2 else 0
	end
	bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	root:GetPropertyChangedSignal("Parent"):Connect(function()
		-- The ScreenGui settles later than the camera when the screen changes (a turned phone).
		local gui = root.Parent
		if gui and gui:IsA("LayerCollector") then
			gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		end
		fit()
	end)
	Viewport.Size.Changed:Connect(fit)
	Viewport.Breakpoint.Changed:Connect(function()
		if opened then
			root.Position = UDim2.new(0.5, 0, 0.5, restingY())
		end
	end)
	root.ChildAdded:Connect(function(child)
		if child:IsA("UIScale") then
			child:GetPropertyChangedSignal("Scale"):Connect(fit)
			fit()
		end
	end)
	fit()

	local self = {
		Instance = root,
		Body = body,
		Back = back,
		CloseRequested = closeRequested,
		keepOpen = props.keepOpen == true,
		ActionActivated = actionActivated,
	} :: Panel

	function self:open()
		opened = true
		root.Visible = true
		Motion.play(root, "Panel", {
			GroupTransparency = 0,
			Position = UDim2.new(0.5, 0, 0.5, restingY()),
		})
	end

	function self:close(onClosed: (() -> ())?)
		opened = false
		local tween = Motion.play(root, "Panel", {
			GroupTransparency = 1,
			Position = UDim2.new(0.5, 0, 0.5, restingY() + Theme.PanelRise),
		})
		local function finish()
			if not opened then
				root.Visible = false
			end
			if onClosed then
				onClosed()
			end
		end
		if tween then
			tween.Completed:Once(finish)
		else
			finish()
		end
	end

	function self:isOpen(): boolean
		return opened
	end

	function self:setTitle(title: string, subtitle: string?)
		titleLabel.Text = title
		subtitleLabel.Text = subtitle or ""
		subtitleLabel.Visible = subtitle ~= nil
	end

	function self:setAmount(art: string?, text: string?)
		amount.Visible = art ~= nil
		titleBlock.Size = UDim2.new(1, -textLeft - 48 - (if art then AMOUNT_W + 12 else 0), 1, 0)
		amountLabel.Text = text or ""
		if art and art ~= amountArt then
			local old = amount:FindFirstChild("Art")
			if old then
				old:Destroy()
			end
			Style.art(art, 28, { Name = "Art", LayoutOrder = 1, Parent = amount })
			amountArt = art
		end
	end

	return self
end

-- Small bold section label inside a panel body ("Display", "Voice"...).
function Panel.section(text: string, layoutOrder: number): TextLabel
	return Style.text("Button", text, {
		Name = `Section_{text}`,
		LayoutOrder = layoutOrder,
		TextColor3 = Theme.Color.GoldSoft,
	})
end

-- A row with a label (and optional hint) on the left and a control on the right.
function Panel.field(label: string, hint: string?, control: GuiObject, layoutOrder: number): Frame
	local row: Frame = Create("Frame", {
		Name = `Field_{label}`,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, if hint then 64 else 52),
		LayoutOrder = layoutOrder,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.rim(),
			Style.padding(0, Theme.Space.L),
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -control.Size.X.Offset - 16, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						2,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("BodyStrong", label, { LayoutOrder = 1 }),
					if hint
						then Style.text("Meta", hint, {
							Name = "Hint",
							LayoutOrder = 2,
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							TextWrapped = true,
						})
						else nil :: any,
				},
			}),
		},
	})
	control.AnchorPoint = Vector2.new(1, 0.5)
	control.Position = UDim2.new(1, 0, 0.5, 0)
	control.Parent = row
	return row
end

return Panel
