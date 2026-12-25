--!nonstrict
-- Short notices at the top centre ("You are now seated", "Room is full").
-- Up to three stack; each fades out after its duration. Kinds set the leading icon colour.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)

export type Kind = "info" | "success" | "error" | "mod" | "host" | "seated" | "unseated"

local KINDS: { [Kind]: { icon: string, color: Color3, badge: boolean? } } = {
	info = { icon = "info", color = Theme.Color.PurpleSoft },
	success = { icon = "circle-check", color = Theme.Color.Gold },
	error = { icon = "triangle-alert", color = Theme.Color.Danger },
	mod = { icon = "shield", color = Theme.Color.Blue, badge = true },
	host = { icon = "crown", color = Theme.Color.Gold, badge = true },
	seated = { icon = "armchair", color = Theme.Color.Success, badge = true },
	unseated = { icon = "armchair", color = Theme.Color.Danger, badge = true },
}

local MAX_VISIBLE = 3
local TOP = 124 -- clear of the room header
local TOP_RAISED = 82 -- the same when that sits in the top row

local Toast = {}

local stack: Frame? = nil
local moved: number? = nil -- set by a game that needs the space

local function top(): number
	return moved or (if ScreenState.HeaderRaised:get() then TOP_RAISED else TOP)
end

local function getStack(): Frame
	if stack and stack.Parent then
		return stack
	end
	stack = Create("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top()),
		Size = UDim2.new(0, 520, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = {
			Style.list(Enum.FillDirection.Vertical, Theme.Space.S, Enum.HorizontalAlignment.Center),
		},
		Parent = Layers.get().Overlay,
	})
	Layers.applyScale(stack :: Frame)
	return stack :: Frame
end

-- Moves the notices down when something else sits under the header (nil = normal place).
function Toast.setTop(offset: number?)
	moved = offset
	if stack then
		stack.Position = UDim2.new(0.5, 0, 0, top())
	end
end

ScreenState.HeaderRaised.Changed:Connect(function()
	Toast.setTop(moved)
end)

local order = 0

function Toast.show(text: string, kind: Kind?, duration: number?)
	local spec = KINDS[(kind or "info") :: Kind]
	local container = getStack()

	-- Drop the oldest when the stack is full.
	local existing = {}
	for _, child in container:GetChildren() do
		if child:IsA("CanvasGroup") then
			table.insert(existing, child)
		end
	end
	table.sort(existing, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	while #existing >= MAX_VISIBLE do
		local oldest = table.remove(existing, 1)
		if oldest then
			oldest:Destroy()
		end
	end

	order += 1
	local icon: GuiObject
	if spec.badge then
		-- News about you in the room: a filled disc, easy to read at a glance.
		-- The glyph is drawn twice: its thin lines look faint on a coloured disc.
		local function glyph(): ImageLabel
			return Style.icon(spec.icon, 26, Color3.new(1, 1, 1), {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			})
		end
		icon = Create("Frame", {
			Name = "Badge",
			BackgroundColor3 = spec.color,
			Size = UDim2.fromOffset(34, 34),
			LayoutOrder = 1,
			Children = {
				Style.corner(Theme.Radius.Pill),
				glyph(),
				glyph(),
			},
		})
	else
		icon = Style.icon(spec.icon, 18, spec.color, { LayoutOrder = 1 })
	end
	local toast: CanvasGroup = Create("CanvasGroup", {
		Name = "Toast",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		GroupTransparency = 1,
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			Chunky.rim(spec.color),
			Style.padding(0, Theme.Space.L),
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			icon,
			Style.text("BodyStrong", text, { LayoutOrder = 2, FontFace = Theme.Font.Label }),
		},
		Parent = container,
	})
	Motion.play(toast, "Toast", { GroupTransparency = 0 })

	task.delay(duration or 3, function()
		if not toast.Parent then
			return
		end
		local tween = Motion.play(toast, "Fade", { GroupTransparency = 1 })
		if tween then
			tween.Completed:Wait()
		end
		toast:Destroy()
	end)
end

return Toast
