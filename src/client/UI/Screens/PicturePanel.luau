--!nonstrict
-- "Send a picture", opened from the chat's input bar: pick a Roblox picture and post it in
-- the room chat. The server checks everything again (ChatPictures).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Style = require(script.Parent.Parent.Core.Style)
local Button = require(script.Parent.Parent.Components.Button)
local Panel = require(script.Parent.Parent.Components.Panel)
local PicturePicker = require(script.Parent.Parent.Components.PicturePicker)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)
local ShopPanel = require(script.Parent.ShopPanel)

local PicturePanel = {}

local TITLE = "Send a picture"
local SUBTITLE = "Everyone in the room sees it in the chat."

local panel: Panel.Panel? = nil
local picker = nil
local send = nil
local sending = false
local nextAt = 0 -- os.clock() when the next picture may be sent
local ticking = false

-- The chat message the picture answers.
export type Reply = { key: string, name: string, sent: () -> () }
local reply: Reply? = nil

local function refresh()
	if not send then
		return
	end
	local left = math.max(0, math.ceil(nextAt - os.clock()))
	send:setText(if left > 0 then `You can send another in {left}s` else "Send picture")
	send:setDisabled(left > 0 or sending or not picker or picker:get() == nil)
end

local function countDown(seconds: number)
	nextAt = os.clock() + seconds
	if ticking then
		return
	end
	ticking = true
	task.spawn(function()
		while os.clock() < nextAt do
			refresh()
			task.wait(0.5)
		end
		ticking = false
		refresh()
	end)
end

local function submit()
	local id = picker and picker:get()
	if not id or sending then
		return
	end
	sending = true
	refresh()
	send:setLoading(true)
	local answering = reply
	local ok, result = pcall(NetClient.invoke, "Picture_Send", id, if answering then answering.key else nil)
	sending = false
	send:setLoading(false)
	local answer = if ok and type(result) == "table" then result else {}
	if type(answer.wait) == "number" then
		countDown(answer.wait)
	end
	if answer.ok then
		PicturePicker.remember(id)
		if answering then
			answering.sent()
		end
		if PanelHost.current() == panel then
			PanelHost.hide()
		end
	else
		Toast.show(answer.message or "That picture couldn't be sent. Try again in a moment.", "error", 4)
	end
	refresh()
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({
		title = TITLE,
		subtitle = SUBTITLE,
		width = 420,
		keepOpen = true,
	})
	send = Button.new({ text = "Send picture", variant = "primary", width = UDim.new(1, 0), layoutOrder = 3 })
	send.Activated:Connect(submit)
	send.Instance.Parent = p.Body
	Style.text("Meta", "One picture a minute. Roblox's rules count for pictures too.", {
		LayoutOrder = 2,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Parent = p.Body,
	})
	panel = p
	return p
end

-- Opens the picker, or the shop for players without the pass.
function PicturePanel.open(replyTo: Reply?)
	local access = PicturePicker.access()
	if access == "locked" then
		ShopPanel.open("robux")
		return
	elseif access == "none" then
		return
	end
	reply = replyTo
	local p = getPanel()
	p:setTitle(TITLE, if replyTo then `Replying to {replyTo.name}` else SUBTITLE)
	if picker then
		picker.Instance:Destroy()
	end
	picker = PicturePicker.new(nil, 1)
	picker.Changed:Connect(refresh)
	picker.Instance.Parent = p.Body
	refresh()
	PanelHost.show(p)
end

return PicturePanel
