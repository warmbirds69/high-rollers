--!nonstrict
-- Picks a Roblox picture to post. Type words to search Roblox's decals and tap one, or paste
-- a picture's link or id. With nothing typed it offers the pictures you used before.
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
local Viewport = require(script.Parent.Parent.Core.Viewport)
local TextField = require(script.Parent.TextField)
local Picture = require(script.Parent.Picture)

export type PicturePicker = {
	Instance: Frame,
	Changed: Signal.Signal<number?>, -- a checked picture, or nil while there is none
	get: (self: PicturePicker) -> number?,
}

local PicturePicker = {}

local PREVIEW = 180
local COLUMNS = 4
local GRID_H = 200
local PHONE_GRID_H = 150 -- keeps the button under it on the screen
local GAP = 6
local MAX_RECENT = 12
local TYPING_PAUSE = 0.6
local HELP = 'Type what you\'re looking for, like "cat" or "money".'
local FAILED = "That didn't work. Wait a moment and try again."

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
	local token = 0 -- changes with every new text, so late answers are dropped

	local field = TextField.new({
		placeholder = "Search pictures, or paste a link",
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
	local grid = Create("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, if Viewport.isPhone() then PHONE_GRID_H else GRID_H),
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Color.Line,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		LayoutOrder = 4,
		Visible = false,
		Children = {
			Style.padding(3), -- room for the gold rim, which the frame would cut off
			Create("UIGridLayout", {
				-- The height only has to be larger than the width: the ratio below makes it square.
				CellSize = UDim2.new(1 / COLUMNS, -math.ceil(GAP * (COLUMNS - 1) / COLUMNS), 0, 400),
				CellPadding = UDim2.fromOffset(GAP, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Children = { Create("UIAspectRatioConstraint", { AspectRatio = 1 }) },
			}),
		},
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
			grid,
		},
	})

	local rims: { [number]: UIStroke } = {}
	local tiles: { GuiObject } = {}

	local function say(text: string, bad: boolean?)
		status.Text = text
		status.TextColor3 = if bad then Theme.Color.DangerSoft else Theme.Color.TextMuted
		status.Visible = text ~= ""
	end

	local function choose(id: number?)
		for tileId, rim in rims do
			rim.Enabled = tileId == id
		end
		if chosen ~= id then
			chosen = id
			changed:Fire(id)
		end
	end

	local function clear()
		preview:ClearAllChildren()
		preview.Visible = false
		for _, tile in tiles do
			tile:Destroy()
		end
		table.clear(tiles)
		table.clear(rims)
		grid.Visible = false
		grid.CanvasPosition = Vector2.zero
		choose(nil)
	end

	local function addTile(tile: GuiObject, press: () -> ())
		tile.LayoutOrder = #tiles + 1
		tile.Parent = grid
		table.insert(tiles, tile)
		grid.Visible = true
		local button = Create("TextButton", {
			Name = "Pick",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Parent = tile,
		})
		button.Activated:Connect(press)
	end

	local function addPictures(ids: { number })
		for _, id in ids do
			if rims[id] then
				continue -- the next page can repeat one
			end
			local tile = Picture.new(id, 90)
			local rim = Style.stroke(Theme.Color.GoldBright, 3)
			rim.Enabled = false
			rim.ZIndex = 3
			rim.Parent = tile
			rims[id] = rim
			addTile(tile, function()
				choose(if chosen == id then nil else id)
			end)
		end
	end

	-- Calls the server for the text as it is now. nil when it changed meanwhile.
	local function ask(name: string, request: any): any
		local mine = token
		local ok, result = pcall(NetClient.invoke, name, request)
		if mine ~= token or not root.Parent then
			return nil
		end
		return if ok and type(result) == "table" then result else { ok = false }
	end

	local function search(words: string, page: number)
		local result = ask("Picture_Search", { words = words, page = page })
		if not result then
			return
		elseif not result.ok then
			say(result.message or FAILED, true)
			return
		end
		addPictures(result.ids)
		if #tiles == 0 then
			say("Nothing found. Try another word.")
			return
		end
		say("Tap a picture to pick it.")
		if result.more then
			local more = Create("Frame", {
				Name = "More",
				BackgroundColor3 = Theme.Color.CardRaised,
				Children = {
					Style.corner(Theme.Radius.Control),
					Style.text("BodyStrong", "More", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
			})
			addTile(more, function()
				if tiles[#tiles] == more then
					table.remove(tiles)
					more:Destroy()
					say("Searching…")
					search(words, page + 1)
				end
			end)
		end
	end

	local function look(query: PictureRules.Query)
		if query.kind == "words" then
			search(query.words, 1)
		elseif query.kind == "id" then
			local result = ask("Picture_Check", query.id)
			if not result then
				return
			elseif not result.ok then
				say(result.message or FAILED, true)
				return
			end
			say("")
			preview.Visible = true
			Picture.new(query.id, PREVIEW, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Parent = preview,
			})
			choose(query.id)
		end
	end

	local function onText(text: string, pause: number)
		token += 1
		local mine = token
		clear()
		local query = PictureRules.read(text)
		if not query then
			say(if #recent > 0 then "Type to search, or use one of your last pictures." else HELP)
			addPictures(recent)
		elseif query.kind == "badLink" then
			say("There's no picture in that link. Use a link to a decal on Roblox.", true)
		else
			say(if query.kind == "words" then "Searching…" else "Checking…")
			task.delay(pause, function()
				if mine == token and root.Parent then
					look(query)
				end
			end)
		end
	end
	field.Changed:Connect(function(text)
		onText(text, TYPING_PAUSE)
	end)

	local self = { Instance = root, Changed = changed } :: PicturePicker

	function self:get(): number?
		return chosen
	end

	if start then
		field:setText(string.format("%d", start))
	else
		onText("", 0)
	end
	return self
end

return PicturePicker
