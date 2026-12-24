--!nonstrict
-- The Club panel (top bar Club pill): your rank, level and XP, Credits and Prestige,
-- and the Daily Vault (Shared/Economy/EconomyRules). Everything shown comes from the
-- server's Player attributes; opening the vault is a server request (Economy_ClaimVault).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)

local ShopPanel = require(script.Parent.ShopPanel)

local ClubPanel = {}

local WIDTH = 520
local TILE_GAP = 8

local panel: Panel.Panel? = nil
local refresh: () -> () = function() end

local function attr(name: string): number
	local value = Players.LocalPlayer:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function card(name: string, order: number, height: number): Frame
	return Create("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(),
			Style.padding(12, 14, 12, 14),
		},
	})
end

-- A bright band that sweeps along an XP bar fill, over and over.
local function addShine(fill: Frame)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	local overlay = Instance.new("Frame")
	overlay.Name = "Shine"
	overlay.BackgroundColor3 = Color3.new(1, 1, 1)
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = fill.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = overlay
	gradient.Parent = overlay
	overlay.Parent = fill
	gradient.Offset = Vector2.new(-1, 0)
	TweenService:Create(
		gradient,
		TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 0.6),
		{ Offset = Vector2.new(1, 0) }
	):Play()
end

local function clock(seconds: number): string
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	return if h > 0 then `{h}h {m}m` else `{math.max(m, 1)}m`
end

local function build(): Panel.Panel
	local p = Panel.new({
		title = "The Club",
		subtitle = "Your rank, Credits and Daily Vault",
		art = "crown",
		width = WIDTH,
	})

	---------------------------------------------------------------- rank and level
	local rankCard = card("Rank", 1, 96)
	local rankName = Style.text("Heading", "", { Position = UDim2.fromOffset(0, 0) })
	local levelLabel = Style.text("Meta", "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
	})
	local barBack: Frame = Create("Frame", {
		Name = "XpBar",
		BackgroundColor3 = Theme.Color.Base,
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 12),
		Children = { Style.corner(Theme.Radius.Pill), Chunky.outline(2) },
	})
	local barFill: Frame = Create("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Color.Purple,
		Size = UDim2.fromScale(0, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = barBack,
	})
	addShine(barFill)
	local xpLabel = Style.text("Meta", "", { Position = UDim2.fromOffset(0, 54) })
	rankName.Parent = rankCard
	levelLabel.Parent = rankCard
	barBack.Parent = rankCard
	xpLabel.Parent = rankCard
	rankCard.Parent = p.Body

	---------------------------------------------------------------- balances
	local balances: Frame = Create("Frame", {
		Name = "Balances",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		LayoutOrder = 2,
		Children = {
			Create("UIGridLayout", {
				CellSize = UDim2.new(0.5, -4, 0, 64),
				CellPadding = UDim2.fromOffset(8, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = p.Body,
	})
	local function balanceCell(label: string, order: number, color: Color3)
		local cell = card(label, order, 64)
		Style.text("Label", label, { TextColor3 = Theme.Color.TextMuted }).Parent = cell
		local value = Style.text("Heading", "0", { Position = UDim2.fromOffset(0, 18), TextColor3 = color })
		value.Parent = cell
		cell.Parent = balances
		return value
	end
	local creditsValue = balanceCell("CREDITS", 1, Theme.Color.GoldSoft)
	local prestigeValue = balanceCell("PRESTIGE", 2, Theme.Color.PurpleSoft)

	-- The shop is in the rooms; the menu has none.
	if ReplicatedStorage:FindFirstChild("HR_Room") then
		local shop = Button.new({
			text = "Spend Credits in the shop",
			variant = "secondary",
			art = "shop",
			layoutOrder = 3,
		})
		shop.Activated:Connect(function()
			ShopPanel.open("credits")
		end)
		shop.Instance.Parent = p.Body
	end

	---------------------------------------------------------------- Daily Vault
	local vaultCard = card("Vault", 4, 0)
	vaultCard.AutomaticSize = Enum.AutomaticSize.Y
	Style.list(Enum.FillDirection.Vertical, 10).Parent = vaultCard
	Style.text("BodyStrong", "Daily Vault", { LayoutOrder = 1 }).Parent = vaultCard
	local streakLabel = Style.text("Meta", "", { LayoutOrder = 2, TextWrapped = true })
	streakLabel.Parent = vaultCard
	local tilesRow: Frame = Create("Frame", {
		Name = "Days",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		LayoutOrder = 3,
		Children = {
			Style.list(Enum.FillDirection.Horizontal, TILE_GAP, Enum.HorizontalAlignment.Left),
		},
		Parent = vaultCard,
	})
	local tiles = {}
	for day, amount in EconomyRules.VAULT_REWARDS do
		local stroke = Chunky.rim()
		local check = Style.icon("check", 14, Theme.Color.Success, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Visible = false,
		})
		local tile: Frame = Create("Frame", {
			Name = `Day{day}`,
			BackgroundColor3 = Theme.Color.Base,
			Size = UDim2.new(1 / 7, -TILE_GAP * 6 / 7, 1, 0),
			LayoutOrder = day,
			Children = {
				Style.corner(Theme.Radius.Card),
				Chunky.outline(2),
				stroke,
				check,
				Style.text("Meta", `Day {day}`, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 8),
				}),
				Style.text("BodyStrong", EconomyRules.format(amount), {
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -8),
					TextColor3 = Theme.Color.GoldSoft,
				}),
			},
			Parent = tilesRow,
		})
		tiles[day] = { frame = tile, stroke = stroke, check = check }
	end
	local claim =
		Button.new({ text = "Open today's vault", variant = "primary", art = "vault", layoutOrder = 4 })
	claim.Instance.Parent = vaultCard
	Style.text("Meta", "", {
		Name = "Rules",
		LayoutOrder = 5,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Text = `Open it once a day for fixed Credits. Days in a row climb to {EconomyRules.VAULT_REWARDS[7]}; missing a day starts again at day 1. Below {EconomyRules.ALLOWANCE_BELOW} Credits, the House Allowance tops you up to {EconomyRules.ALLOWANCE_TO} once a day.`,
	}).Parent =
		vaultCard
	vaultCard.Parent = p.Body

	local busy = false
	claim.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		claim:setLoading(true)
		local ok, result = pcall(NetClient.invoke, "Economy_ClaimVault")
		claim:setLoading(false)
		busy = false
		if ok and type(result) == "table" and result.ok then
			Toast.show(
				`Day {result.day} vault: +{EconomyRules.format(result.credits)} Credits.`,
				"success",
				4
			)
		else
			local message = if ok
					and type(result) == "table"
					and result.message
				then result.message
				else "Couldn't open the vault. Try again."
			Toast.show(message, "error", 4)
		end
		refresh()
	end)

	refresh = function()
		local xp = attr("HR_XP")
		local level, into, need = EconomyRules.levelOf(xp)
		local rank = EconomyRules.rankOf(level)
		rankName.Text = rank.name
		rankName.TextColor3 = Color3.fromHex(rank.color)
		levelLabel.Text = `Level {level}`
		barFill.Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1)
		xpLabel.Text = `{EconomyRules.format(into)} / {EconomyRules.format(need)} XP to level {level + 1}`
		creditsValue.Text = EconomyRules.format(attr("HR_Credits"))
		prestigeValue.Text = EconomyRules.format(attr("HR_Prestige"))

		local now = workspace:GetServerTimeNow()
		local vault = { streak = attr("HR_VaultStreak"), lastDay = attr("HR_VaultDay") }
		local ready = EconomyRules.canClaimVault(vault, now)
		local current = EconomyRules.nextVaultDay(vault, now)
		for day, tile in tiles do
			local claimedToday = not ready and day <= current
			local done = (ready and day < current) or claimedToday
			tile.check.Visible = done
			tile.stroke.Color = if day == current then Theme.Color.Gold else Theme.Color.Rim
			tile.frame.BackgroundColor3 = if done then Theme.Color.PurpleDeep else Theme.Color.Base
		end
		local streak = if ready and current == 1 then 0 else vault.streak
		streakLabel.Text = if ready
			then `Streak: {streak} day{if streak == 1 then "" else "s"}. Today pays day {current}.`
			else `Opened today. Streak: {vault.streak} day{if vault.streak == 1 then "" else "s"}.`
		claim:setDisabled(not ready)
		claim:setText(
			if ready then "Open today's vault" else `Opens again in {clock(EconomyRules.secondsToReset(now))}`
		)
	end

	local me = Players.LocalPlayer
	for _, name in { "HR_XP", "HR_Credits", "HR_Prestige", "HR_VaultStreak", "HR_VaultDay" } do
		me:GetAttributeChangedSignal(name):Connect(refresh)
	end
	task.spawn(function()
		while true do
			task.wait(30)
			refresh()
		end
	end)
	refresh()
	return p
end

function ClubPanel.get(): Panel.Panel
	local existing = panel
	if existing then
		return existing
	end
	local built = build()
	panel = built
	return built
end

return ClubPanel
