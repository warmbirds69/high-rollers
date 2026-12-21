--!nonstrict
-- Centred panel shell used by every screen (browser, create room, settings, host actions).
-- Header: optional back arrow, title, one-line subtitle, close button.
-- Body: a scrolling column; add content to `Body`.
-- Height fits the content, up to maxHeight and 82% of the screen; beyond that the body scrolls.
-- open()/close() fade and rise using CanvasGroup transparency (instant with Reduce Motion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local IconButton = require(script.Parent.IconButton)

export type Props = {
	title: string,
	subtitle: string?,
	width: number?,
	maxHeight: number?,
	showBack: boolean?,
	showClose: boolean?,
}

export type Panel = {
	Instance: CanvasGroup,
	Body: ScrollingFrame,
	Back: Signal.Signal<>,
	CloseRequested: Signal.Signal<>,
	open: (self: Panel) -> (),
	close: (self: Panel, onClosed: (() -> ())?) -> (),
	isOpen: (self: Panel) -> boolean,
	setTitle: (self: Panel, title: string, subtitle: string?) -> (),
}

local HEADER_HEIGHT = 72

local Panel = {}

function Panel.new(props: Props): Panel
	local width = props.width or Theme.Size.PanelWidth
	local maxHeight = props.maxHeight or 640
	local back = Signal.new() :: Signal.Signal<>
	local closeRequested = Signal.new() :: Signal.Signal<>
	local opened = false

	local titleLabel = Style.text("Heading", props.title, { Name = "Title", LayoutOrder = 1 })
	local subtitleLabel = Style.text("Meta", props.subtitle or "", {
		Name = "Subtitle",
		LayoutOrder = 2,
		Visible = props.subtitle ~= nil,
	})

	local header: Frame = Create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		Children = {
			Style.padding(Theme.Space.L, Theme.Space.L, Theme.Space.S, Theme.Space.L),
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

	Create("Frame", {
		Name = "TitleBlock",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textLeft, 0),
		Size = UDim2.new(1, -textLeft - 48, 1, 0),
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

	if props.showClose ~= false then
		local closeButton = IconButton.new({ icon = "x", accessibleName = "Close", variant = "ghost" })
		closeButton.Instance.AnchorPoint = Vector2.new(1, 0)
		closeButton.Instance.Position = UDim2.new(1, 0, 0.5, -20)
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
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, Theme.PanelRise),
		Size = UDim2.new(0, width, 0, HEADER_HEIGHT),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		GroupTransparency = 1,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Line),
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
		local screenLimit = screenHeight * 0.82 / scale
		root.Size = UDim2.fromOffset(width, math.floor(math.min(desired, maxHeight, screenLimit)))
	end
	bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	root:GetPropertyChangedSignal("Parent"):Connect(fit)
	Viewport.Size.Changed:Connect(fit)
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
	} :: Panel

	function self:open()
		opened = true
		root.Visible = true
		Motion.play(root, "Panel", {
			GroupTransparency = 0,
			Position = UDim2.new(0.5, 0, 0.5, 0),
		})
	end

	function self:close(onClosed: (() -> ())?)
		opened = false
		local tween = Motion.play(root, "Panel", {
			GroupTransparency = 1,
			Position = UDim2.new(0.5, 0, 0.5, Theme.PanelRise),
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

	return self
end

-- Small bold section label inside a panel body ("Display", "Voice"...).
function Panel.section(text: string, layoutOrder: number): TextLabel
	return Style.text("BodyStrong", text, {
		Name = `Section_{text}`,
		LayoutOrder = layoutOrder,
		TextColor3 = Theme.Color.Text,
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
