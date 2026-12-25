--!nonstrict
-- Picks a Roblox picture to post: type or paste its asset id (or a link to it), see it, or
-- tap one you used before. The server says whether the id is a picture before it is shown.
-- Used by the chat (PicturePanel) and by comments (ProfilePanel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local TextField = require(script.Parent.TextField)
local Picture = require(script.Parent.Picture)

export type PicturePicker = {
	Instance: Frame,
	Changed: Signal.Signal<number?>, -- a checked picture, or nil while there is none
	get: (self: PicturePicker) -> number?,
	clear: (self: PicturePicker) -> (),
}

local PicturePicker = {}

local PREVIEW = 180
local RECENT = 56
local MAX_RECENT = 6
local TYPING_PAUSE = 0.5
local HELP = "Find one in Roblox's Creator Store under Decals and paste its link or ID."

local recent: { number } = {} -- newest first, for this visit

-- "open" = may post, "locked" = could with the pass, "none" = don't show the feature.
function PicturePicker.access(): "open" | "locked" | "none"
	local player = Players.LocalPlayer
	local pass = Passes.get(PictureRules.PASS)
	if not pass or player:GetAttribute(PictureRules.ALLOWED_ATTRIBUTE) ~= true then
		return "none"
	elseif Passes.owns(player, pass.id) then
		return "open"
	end
	return if pass.passId > 0 or RunService:IsStudio() then "locked" else "none"
end

-- Runs `changed` whenever access() may have a new answer. Returns a function that stops it.
function PicturePicker.watchAccess(changed: () -> ()): () -> ()
	local player = Players.LocalPlayer
	local pass = Passes.get(PictureRules.PASS)
	local connections = { player:GetAttributeChangedSignal(PictureRules.ALLOWED_ATTRIBUTE):Connect(changed) }
	if pass then
		table.insert(connections, player:GetAttributeChangedSignal(pass.attribute):Connect(changed))
	end
	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
	end
end

-- Call after posting: the picture is offered again next time.
function PicturePicker.remember(id: number)
	local at = table.find(recent, id)
	if at then
		table.remove(recent, at)
	end
	table.insert(recent, 1, id)
	recent[MAX_RECENT + 1] = nil
end

function PicturePicker.new(start: number?, layoutOrder: number?): PicturePicker
	local changed = Signal.new() :: Signal.Signal<number?>
	local chosen: number? = nil
	local token = 0

	local field = TextField.new({
		placeholder = "Picture ID or link",
		maxLength = 200,
		showCounter = false,
		layoutOrder = 1,
	})
	local status = Style.text("Meta", HELP, {
		Name = "Status",
		LayoutOrder = 2,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
	})
	local preview = Create("Frame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, PREVIEW),
		LayoutOrder = 3,
		Visible = false,
	})
	local root = Create("Frame", {
		Name = "PicturePicker",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = layoutOrder or 0,
		Children = {
			Style.list(Enum.FillDirection.Vertical, Theme.Space.S),
			field.Instance,
			status,
			preview,
		},
	})

	local function say(text: string, bad: boolean?)
		status.Text = text
		status.TextColor3 = if bad then Theme.Color.DangerSoft else Theme.Color.TextMuted
		status.Visible = text ~= ""
	end

	local function choose(id: number?)
		preview:ClearAllChildren()
		preview.Visible = id ~= nil
		if id then
			say("")
			Picture.new(id, PREVIEW, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Parent = preview,
			})
		end
		if chosen ~= id then
			chosen = id
			changed:Fire(id)
		end
	end

	field.Changed:Connect(function(text)
		token += 1
		local mine = token
		choose(nil)
		if text == "" then
			say(HELP)
			return
		end
		local id = PictureRules.parse(text)
		if not id then
			say("That has no picture ID in it. An ID is a long number.", true)
			return
		end
		say("Checking…")
		task.delay(TYPING_PAUSE, function()
			if mine ~= token or not root.Parent then
				return
			end
			local ok, result = pcall(NetClient.invoke, "Picture_Check", id)
			if mine ~= token or not root.Parent then
				return
			elseif ok and type(result) == "table" and result.ok then
				choose(id)
			else
				local message = if ok and type(result) == "table" then result.message else nil
				say(message or "That couldn't be checked. Wait a moment and try again.", true)
			end
		end)
	end)

	if #recent > 0 then
		local row = Create("Frame", {
			Name = "Recent",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, RECENT),
			LayoutOrder = 4,
			Children = { Style.list(Enum.FillDirection.Horizontal, Theme.Space.S) },
			Parent = root,
		})
		for i, id in recent do
			local tile = Picture.new(id, RECENT, { LayoutOrder = i, Parent = row })
			local button = Create("TextButton", {
				Name = "Pick",
				Text = "",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
				Parent = tile,
			})
			button.Activated:Connect(function()
				field:setText(string.format("%d", id))
			end)
		end
	end

	local self = { Instance = root, Changed = changed } :: PicturePicker

	function self:get(): number?
		return chosen
	end

	function self:clear()
		field:setText("")
	end

	if start then
		field:setText(string.format("%d", start))
	end
	return self
end

return PicturePicker
