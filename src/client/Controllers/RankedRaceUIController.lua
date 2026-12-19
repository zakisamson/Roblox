--[[
	RankedRaceUIController
	Presentation for the Ranked Race prototype. All values shown here come
	from the server; this controller never decides movement, answers, platform
	state or winners.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local AnswerIcons = require(ReplicatedStorage.Shared.AnswerIcons)
local FinishStickers = require(ReplicatedStorage.Shared.FinishStickers)
local RankedRaceConfig = require(ReplicatedStorage.Shared.RankedRaceConfig)
local RankedRaceMath = require(ReplicatedStorage.Shared.RankedRaceMath)

-- Display only: the server applies the penalty; these just mirror shared config.
local LATE_PENALTY = RankedRaceConfig.Movement.WrongLate
local LATE_PENALTY_START = RankedRaceConfig.Movement.LatePenaltyStart

local RankedRaceUIController = {}

-- Layout reference: docs/TRIVIA_RACE_UI_REQUIREMENTS.md (1672 x 941 canvas).
local CANVAS_WIDTH = 1672
local CANVAS_HEIGHT = 941
local RACE_FLAG_IMAGE = "rbxassetid://112176941723121"
local TIMER_ICON_IMAGE = "rbxassetid://140572338399911"
local ANSWER_CHECK_IMAGE = AnswerIcons.Check
local ANSWER_CLOSE_IMAGE = AnswerIcons.Cross
local RANK_MEDAL_IMAGES = {
	[1] = "rbxassetid://107761260607007",
	[2] = "rbxassetid://137088645906959",
	[3] = "rbxassetid://114573478277344",
}
local TOPBAR_RIGHT_EDGE = 225
local TOP_WIDGET_WIDTH = 230
local TOPBAR_FALLBACK_Y = 0
local TOPBAR_FALLBACK_HEIGHT = 36
local TOPBAR_OFFSET_Y = 15
local SIDE_MARGIN = 18
local STAGE_STRIP_Y = 70
local STAGE_STRIP_HEIGHT = 50
local STAGE_CELL_SIZE = 38
local DEFAULT_FINISH = 25
local STAGE_SLOT_COUNT = 25
local QUESTION_TIMER_GROUP_WIDTH = 811
local QUESTION_TIMER_GROUP_HEIGHT = 280
local QUESTION_PANEL_X = 170
local QUESTION_PANEL_WIDTH = 641

local COLORS = {
	Panel = Color3.fromRGB(25, 31, 47),
	PanelLight = Color3.fromRGB(39, 48, 67),
	Dark = Color3.fromRGB(7, 10, 18),
	RankDark = Color3.fromRGB(45, 48, 56),
	Text = Color3.fromRGB(255, 255, 255),
	Muted = Color3.fromRGB(205, 211, 222),
	ShortcutHint = Color3.fromRGB(225, 227, 234),
	Gold = Color3.fromRGB(255, 211, 25),
	Bronze = Color3.fromRGB(176, 97, 52),
	Bone = Color3.fromRGB(245, 240, 224),
	Green = Color3.fromRGB(17, 200, 46),
	Red = Color3.fromRGB(226, 31, 40),
	Danger = Color3.fromRGB(255, 92, 92),
	Blue = Color3.fromRGB(20, 111, 245),
	Purple = Color3.fromRGB(126, 35, 223),
	Orange = Color3.fromRGB(222, 111, 17),
	Upcoming = Color3.fromRGB(84, 92, 110),
	Silver = Color3.fromRGB(190, 198, 212),
}

-- Power-up widget rows and status chips share these icons (art/icons/powerup_*.png).
local POWERUP_ROWS = {
	{ kind = "SelfBuff", image = "rbxassetid://112324809774978", modifier = RankedRaceConfig.Effects.SelfBuffModifier },
	{ kind = "TargetedDebuff", image = "rbxassetid://91211897313810", modifier = RankedRaceConfig.Effects.DebuffModifier },
	{ kind = "GlobalDebuff", image = "rbxassetid://97703992808325", modifier = RankedRaceConfig.Effects.DebuffModifier },
}

local RANK_COLORS = {
	[1] = COLORS.Gold,
	[2] = COLORS.Silver,
	[3] = COLORS.Bronze,
}

local screenGui
local root

local globalLabel
local thresholdLabel
local stageStrip
local stageSlots = {}
local noticeLabel
local latestPlatforms = {}
local localPosition = 0
local finishPosition = DEFAULT_FINISH

local racerPanel
local racerList
local racerRows = {}
local boardData = { kind = "race", items = {} }
local renderBoard

local selfButton
local targetButton
local globalButton
local powerupRows = {}

-- Effects on the current question and effects still queued for later ones.
local statusRow
local activeEffects = {}
local pendingEffects = {}

local targetPanel
local targetList
local targetHint

local timerPanel
local timerLabel
local timerFill

local questionTimerGroup
local questionPanel
local categoryLabel
local escapeLabel
local penaltyLabel
local statementLabel
local trueButton
local falseButton
local trueButtonStroke
local falseButtonStroke
local answerIcons = {}

local feedbackPanel
local feedbackTitle
local feedbackSub
local feedbackToken = 0
local feedbackTweens = {}

local startOverlay
local eliminatedOverlay
local eliminatedReason

local resultsPanel
local resultsBanner
local resultsTitle
local resultsWinner
local resultsCountdown
local resultsSticker
local resultsStickerScale
local resultsMedal

local answerHandler = nil
local powerupHandler = nil
local targetHandler = nil
local answerEnabled = false
local submitted = false
local answerInputContext
local trueKeyHint
local falseKeyHint
local currentExpiresAt = 0
local currentDuration = 0
local questionVisible = false
local latestTargets = {}
local latestGlobalCooldownEndsAt = 0
local latestPowerupPayload = nil
local renderPowerups

-- Robux prices of the power-up products, shown when none are left to use.
local productPrices = {}
local pricesRequested = false

local function requestProductPrices()
	if pricesRequested then
		return
	end
	pricesRequested = true
	task.spawn(function()
		for kind, productId in pairs(RankedRaceConfig.Effects.Products) do
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				productPrices[kind] = info.PriceInRobux
			end
		end
		if latestPowerupPayload then
			renderPowerups(latestPowerupPayload)
		end
	end)
end

-- Label for a power-up with nothing left: its Robux price (tapping buys one).
local function buyLabel(kind)
	local price = productPrices[kind]
	return if price then `R${price}` else "BUY"
end
local resultsDeadline = 0
local resultsVisible = false
local built = false

local function corner(instance, radius)
	local value = Instance.new("UICorner")
	value.CornerRadius = UDim.new(0, radius or 10)
	value.Parent = instance
end

local function stroke(instance, color, thickness)
	local value = Instance.new("UIStroke")
	value.Color = color
	value.Thickness = thickness or 1
	value.Transparency = 0.2
	value.Parent = instance
	return value
end

-- Contextual stroke on a text object outlines the glyphs, not the frame.
local function textStroke(instance, color, thickness)
	local value = Instance.new("UIStroke")
	value.Color = color
	value.Thickness = thickness or 3
	value.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	value.Parent = instance
	return value
end

local function frame(parent, name, color, transparency)
	local value = Instance.new("Frame")
	value.Name = name
	value.BackgroundColor3 = color or COLORS.Panel
	value.BackgroundTransparency = transparency or 0.05
	value.BorderSizePixel = 0
	value.Parent = parent
	return value
end

local function sizeLimit(instance, minSize, maxSize)
	local value = Instance.new("UITextSizeConstraint")
	value.MinTextSize = minSize
	value.MaxTextSize = maxSize
	value.Parent = instance
end

-- Roblox has no letter spacing property, so tracking is faked by inserting
-- spaces between characters. Render-only: don't use the result for data,
-- comparisons or TextService measurement of the raw string.
-- U+200A HAIR SPACE is roughly half the width of U+2009 THIN SPACE.
local TRACK_SPACE = "\u{200A}"

local function tracked(text: string, spaces: number?): string
	local gap = string.rep(TRACK_SPACE, spaces or 1)
	local chars = {}
	for i = 1, #text do
		chars[i] = text:sub(i, i)
	end
	return table.concat(chars, gap)
end

local function hierarchyFont(hierarchy): Enum.Font
	if hierarchy == "h1" then
		return Enum.Font.Bangers
	elseif hierarchy == "h2" then
		return Enum.Font.GothamBlack
	end
	return Enum.Font.GothamBold
end

local function label(parent, name, text, size, color, hierarchy)
	hierarchy = hierarchy or "default"

	local value = Instance.new("TextLabel")
	value.Font = hierarchyFont(hierarchy)

	value.Name = name
	value.BackgroundTransparency = 1
	value.Text = text or ""
	value.TextColor3 = color or COLORS.Text
	value.TextSize = size or 18
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.TextYAlignment = Enum.TextYAlignment.Center
	value.Parent = parent
	return value
end

local function textButton(parent, name, text, color, hierarchy)
	local value = Instance.new("TextButton")
	value.Name = name
	value.BackgroundColor3 = color
	value.BackgroundTransparency = 0.05
	value.BorderSizePixel = 0
	value.AutoButtonColor = true
	value.Font = if hierarchy then hierarchyFont(hierarchy) else Enum.Font.GothamBlack
	value.Text = text
	value.TextColor3 = COLORS.Text
	value.TextSize = 18
	value.TextScaled = true
	value.Parent = parent
	corner(value, 10)
	return value
end

local function formatSeconds(seconds)
	if seconds <= 0 then
		return "0.0s"
	end
	return string.format("%.1fs", seconds)
end

local function formatModifier(total)
	if total == 0 then
		return "0"
	end
	return string.format("%+d", total)
end

-- Places an element using the 1672 x 941 reference canvas from the spec.
local function canvasRect(instance, x, y, width, height)
	instance.Position = UDim2.fromScale(x / CANVAS_WIDTH, y / CANVAS_HEIGHT)
	instance.Size = UDim2.fromScale(width / CANVAS_WIDTH, height / CANVAS_HEIGHT)
end



-- Yellow header tab that straddles the top edge of its parent panel.
local function tab(parent, name, text, widthScale, color)
	local value = frame(parent, name, color or COLORS.Gold, 0)
	value.AnchorPoint = Vector2.new(0.5, 0.5)
	value.Position = UDim2.new(0.5, 0, 0, 0)
	value.Size = UDim2.new(widthScale, 0, 0, 44)
	corner(value, 10)
	stroke(value, COLORS.Dark, 3)

	local title = label(value, "Title", text, 26, COLORS.Dark, "h1")
	title.Size = UDim2.new(1, -12, 1, -6)
	title.Position = UDim2.new(0, 6, 0, 0)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextScaled = true
	sizeLimit(title, 12, 26)
	return value, title
end

-- Rounded or rotated shape placed by its center, used to draw icons without assets.
local function part(parent, color, position, size, rotation, round)
	local value = frame(parent, "Part", color, 0)
	value.AnchorPoint = Vector2.new(0.5, 0.5)
	value.Position = position
	value.Size = size
	value.Rotation = rotation or 0
	if round then
		local rounding = Instance.new("UICorner")
		rounding.CornerRadius = UDim.new(0.5, 0)
		rounding.Parent = value
	else
		corner(value, 3)
	end
	return value
end

local function renderStages()
	for index, slot in ipairs(stageSlots) do
		local item = if index <= finishPosition then index else nil
		if item == nil then
			slot.cell.Visible = false
		else
			local state = latestPlatforms[item + 1] or "Intact"
			local color = COLORS.Upcoming
			if state == "Crumbled" then
				color = COLORS.Dark
			elseif item == localPosition then
				color = COLORS.Blue
			elseif item < localPosition then
				color = COLORS.Green
			elseif state == "Unstable" then
				color = COLORS.Orange
			end

			slot.cell.Visible = true
			slot.cell.BackgroundTransparency = 0
			slot.cell.BackgroundColor3 = color
			slot.text.Text = tostring(item)
			slot.text.TextColor3 = if state == "Crumbled" then COLORS.Muted else COLORS.Text
			slot.pointer.Visible = item == localPosition

			-- Questions answered from these positions cost -2 when wrong (the finish itself asks none).
			local inPenaltyZone = item >= LATE_PENALTY_START and item < finishPosition
			slot.dangerStroke.Enabled = inPenaltyZone
			slot.dangerTag.Visible = inPenaltyZone
		end
	end
end

-- Reads the Roblox topbar's top-left widget so the row matches its Y and height.
local function topbarRect()
	local ok, control = pcall(function()
		return game:GetService("CoreGui").RobloxGui:FindFirstChild("TopLeftControl", true)
	end)
	if ok and control and control.AbsoluteSize.Y > 0 then
		return control.AbsolutePosition.Y, control.AbsoluteSize.Y
	end
	return TOPBAR_FALLBACK_Y, TOPBAR_FALLBACK_HEIGHT
end

local function makeTopBar()
	local baseY, rowHeight = topbarRect()
	local rowY = baseY + TOPBAR_OFFSET_Y

	-- Invisible parent aligned with the Roblox topbar row (right of its buttons).
	local topRow = frame(root, "TopRow", COLORS.Panel, 1)
	topRow.Position = UDim2.new(0, TOPBAR_RIGHT_EDGE, 0, rowY)
	topRow.Size = UDim2.new(1, -(TOPBAR_RIGHT_EDGE + SIDE_MARGIN), 0, rowHeight)

	-- Header, progress, and crumble share the same width (TOP_WIDGET_WIDTH).
	local header = frame(topRow, "RaceHeader", COLORS.Panel, 0.04)
	header.Position = UDim2.fromScale(0, 0)
	header.Size = UDim2.new(0, TOP_WIDGET_WIDTH, 1, 0)
	corner(header, 12)
	stroke(header, COLORS.Dark, 4)

	local flagIcon = Instance.new("ImageLabel")
	flagIcon.Name = "RaceFlag"
	flagIcon.BackgroundTransparency = 1
	flagIcon.BorderSizePixel = 0
	flagIcon.Image = RACE_FLAG_IMAGE
	flagIcon.ImageColor3 = Color3.new(1, 1, 1)
	flagIcon.ScaleType = Enum.ScaleType.Fit
	flagIcon.AnchorPoint = Vector2.new(0, 0.5)
	flagIcon.Position = UDim2.new(0, 12, 0.5, 0)
	flagIcon.Size = UDim2.fromOffset(28, 28)
	flagIcon.ZIndex = header.ZIndex + 1
	flagIcon.Parent = header

	local title = label(header, "Title", "RANKED RACE", 30, COLORS.Text, "h1")
	title.Size = UDim2.new(1, -58, 1, 0)
	title.Position = UDim2.new(0, 46, 0, 0)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextScaled = true
	sizeLimit(title, 14, 30)
	textStroke(title, COLORS.Dark, 3)

	-- Yellow tab in the style of the question header.
	-- Centered on screen, on the same row as the topbar widgets.
	local progress = frame(root, "ProgressPanel", COLORS.Gold, 0)
	progress.AnchorPoint = Vector2.new(0.5, 0)
	progress.Position = UDim2.new(0.5, 0, 0, rowY)
	progress.Size = UDim2.new(0, TOP_WIDGET_WIDTH, 0, rowHeight)
	corner(progress, 10)
	stroke(progress, COLORS.Dark, 3)

	globalLabel = label(progress, "GlobalPeak", "PROGRESS 0 / 25", 26, COLORS.Dark, "h1")
	globalLabel.Size = UDim2.new(1, -16, 1, 0)
	globalLabel.Position = UDim2.new(0, 8, 0, 0)
	globalLabel.TextXAlignment = Enum.TextXAlignment.Center
	globalLabel.TextScaled = true
	sizeLimit(globalLabel, 12, 26)

	-- Mirrors the header's inset from the left, so the gap to progress matches the gap from the header.
	local crumble = frame(root, "CrumblePanel", COLORS.Red, 0.04)
	crumble.AnchorPoint = Vector2.new(1, 0)
	crumble.Position = UDim2.new(1, -TOPBAR_RIGHT_EDGE, 0, rowY)
	crumble.Size = UDim2.new(0, TOP_WIDGET_WIDTH, 0, rowHeight)
	corner(crumble, 12)
	stroke(crumble, COLORS.Dark, 4)

	local crumbleHeading = label(crumble, "Heading", "CRUMBLE BELOW", 26, COLORS.Text, "h1")
	crumbleHeading.Size = UDim2.new(0.7, 0, 0.8, 0)
	crumbleHeading.Position = UDim2.new(0.04, 0, 0.1, 0)
	textStroke(crumbleHeading, COLORS.Dark, 2)

	thresholdLabel = label(crumble, "Threshold", "0", 46, COLORS.Text, "h2")
	thresholdLabel.Size = UDim2.new(0.2, 0, 0.9, 0)
	thresholdLabel.Position = UDim2.new(0.76, 0, 0.05, 0)
	thresholdLabel.TextXAlignment = Enum.TextXAlignment.Center
	thresholdLabel.TextScaled = true
	sizeLimit(thresholdLabel, 18, 46)
	textStroke(thresholdLabel, COLORS.Dark, 3)
end

local function makeStageStrip()
	stageStrip = frame(root, "StageStrip", COLORS.Panel, 0.04)
	-- Fits its cells: width follows the numbers plus padding, centered under the top row.
	stageStrip.AnchorPoint = Vector2.new(0.5, 0)
	stageStrip.AutomaticSize = Enum.AutomaticSize.X
	stageStrip.Position = UDim2.new(0.5, 0, 0, STAGE_STRIP_Y)
	stageStrip.Size = UDim2.new(0, 0, 0, STAGE_STRIP_HEIGHT)

	local stripPadding = Instance.new("UIPadding")
	stripPadding.PaddingLeft = UDim.new(0, 12)
	stripPadding.PaddingRight = UDim.new(0, 12)
	stripPadding.Parent = stageStrip
	corner(stageStrip, 14)
	stroke(stageStrip, COLORS.Dark, 3)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = stageStrip

	for index = 1, STAGE_SLOT_COUNT do
		local cell = frame(stageStrip, `Stage_{index}`, COLORS.Upcoming, 0)
		cell.Size = UDim2.fromOffset(STAGE_CELL_SIZE, STAGE_CELL_SIZE)
		cell.LayoutOrder = index
		cell.Visible = false
		corner(cell, 8)

		local text = label(cell, "Number", "", 24, COLORS.Text, "h2")
		text.Size = UDim2.fromScale(1, 1)
		text.TextXAlignment = Enum.TextXAlignment.Center
		text.TextScaled = true
		sizeLimit(text, 12, 24)

		-- Marks the local racer's current stage, as in the mockup.
		local pointer = part(cell, COLORS.Text, UDim2.new(0.5, 0, 1, 8), UDim2.fromOffset(12, 12), 45, false)
		pointer.Visible = false

		-- Late penalty zone (wrong answer = -2): red outline plus a "-2" tag.
		local dangerStroke = stroke(cell, COLORS.Red, 2.5)
		dangerStroke.Enabled = false

		local dangerTag = frame(cell, "PenaltyTag", COLORS.Red, 0)
		dangerTag.AnchorPoint = Vector2.new(0.5, 0.5)
		dangerTag.Position = UDim2.new(1, -3, 0, 1)
		dangerTag.Size = UDim2.fromOffset(22, 14)
		dangerTag.ZIndex = cell.ZIndex + 2
		dangerTag.Visible = false
		corner(dangerTag, 7)
		stroke(dangerTag, COLORS.Dark, 1.5)
		local dangerText = label(dangerTag, "Text", tostring(LATE_PENALTY), 11, COLORS.Text, "h2")
		dangerText.Size = UDim2.fromScale(1, 1)
		dangerText.TextXAlignment = Enum.TextXAlignment.Center
		dangerText.ZIndex = dangerTag.ZIndex + 1

		stageSlots[index] = {
			cell = cell,
			text = text,
			pointer = pointer,
			dangerStroke = dangerStroke,
			dangerTag = dangerTag,
		}
	end

	noticeLabel = label(root, "Notice", "", 14, COLORS.Muted)
	noticeLabel.Position = UDim2.new(0, SIDE_MARGIN, 0, STAGE_STRIP_Y + STAGE_STRIP_HEIGHT + 6)
	noticeLabel.Size = UDim2.new(1, -SIDE_MARGIN * 2, 0, 18)
	noticeLabel.TextXAlignment = Enum.TextXAlignment.Center
	noticeLabel.TextScaled = true
	sizeLimit(noticeLabel, 10, 14)
end

-- Left power-up widget: one tappable row per power-up with its available count.
local function makePowerupWidget()
	local panel = frame(root, "Powerups", COLORS.Panel, 0.04)
	canvasRect(panel, 44, 203, 124, 158)
	corner(panel, 14)
	stroke(panel, COLORS.Dark, 3)

	for index, row in ipairs(POWERUP_ROWS) do
		local button = textButton(panel, `Powerup_{row.kind}`, "", COLORS.PanelLight)
		button.Size = UDim2.new(0.86, 0, 0.26, 0)
		button.Position = UDim2.new(0.07, 0, 0.06 + (index - 1) * 0.31, 0)

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.Image = row.image
		icon.ScaleType = Enum.ScaleType.Fit
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 6, 0.5, 0)
		icon.Size = UDim2.fromOffset(30, 30)
		icon.Parent = button

		local value = label(button, "Value", "0", 22, COLORS.Text, "h2")
		value.Size = UDim2.new(0.6, -8, 1, 0)
		value.Position = UDim2.new(0.4, 0, 0, 0)
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.TextScaled = true
		sizeLimit(value, 12, 22)

		powerupRows[row.kind] = { button = button, icon = icon, value = value }
	end

	selfButton = powerupRows.SelfBuff.button
	targetButton = powerupRows.TargetedDebuff.button
	globalButton = powerupRows.GlobalDebuff.button
end

-- Dims a row that cannot be used right now; it stays tappable so the server can explain why.
local function setPowerupRow(kind, text, usable, color)
	local row = powerupRows[kind]
	if not row then
		return
	end
	row.value.Text = text
	row.value.TextColor3 = color or (if usable then COLORS.Text else COLORS.Muted)
	row.icon.ImageTransparency = if usable then 0 else 0.55
end

-- Status chips sit just above the question panel's top-left corner.
local function makeStatusRow()
	statusRow = frame(questionPanel, "EffectStatus", COLORS.Panel, 1)
	statusRow.AnchorPoint = Vector2.new(0, 1)
	statusRow.Position = UDim2.new(0, 12, 0, -8)
	statusRow.Size = UDim2.fromOffset(0, 34)
	statusRow.AutomaticSize = Enum.AutomaticSize.X
	statusRow.Visible = false

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = statusRow
end

local function makeStatusChip(row, value, queuedCount, order)
	local queued = queuedCount > 0
	local tint = if value > 0 then COLORS.Green else COLORS.Danger

	local chip = frame(statusRow, `{row.kind}_{if queued then "Next" else "Now"}`, COLORS.Panel, if queued then 0.2 else 0)
	chip.Size = UDim2.fromOffset(0, 34)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.LayoutOrder = order
	corner(chip, 10)
	stroke(chip, tint, 2)

	local chipPadding = Instance.new("UIPadding")
	chipPadding.PaddingLeft = UDim.new(0, 5)
	chipPadding.PaddingRight = UDim.new(0, 9)
	chipPadding.Parent = chip

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = chip

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = row.image
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Size = UDim2.fromOffset(26, 26)
	icon.ImageTransparency = if queued then 0.3 else 0
	icon.LayoutOrder = 1
	icon.Parent = chip

	local amount = label(chip, "Value", formatModifier(value), 18, tint, "h2")
	amount.Size = UDim2.new(0, 0, 1, 0)
	amount.AutomaticSize = Enum.AutomaticSize.X
	amount.LayoutOrder = 2

	if queued then
		local tag = label(chip, "Next", if queuedCount > 1 then `NEXT ×{queuedCount}` else "NEXT", 11, COLORS.Muted, "h2")
		tag.Size = UDim2.new(0, 0, 1, 0)
		tag.AutomaticSize = Enum.AutomaticSize.X
		tag.LayoutOrder = 3
	end
end

-- Now: effects attached to the current question. Next: queued, one question each.
local function renderStatus()
	if not statusRow then
		return
	end
	for _, child in ipairs(statusRow:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local totals = {}
	for _, effect in ipairs(activeEffects) do
		totals[effect.kind] = (totals[effect.kind] or 0) + (effect.modifier or 0)
	end

	local order = 0
	for _, row in ipairs(POWERUP_ROWS) do
		local total = totals[row.kind] or 0
		if total ~= 0 then
			order += 1
			makeStatusChip(row, total, 0, order)
		end
	end
	for _, row in ipairs(POWERUP_ROWS) do
		local count = pendingEffects[row.kind] or 0
		if count > 0 then
			order += 1
			makeStatusChip(row, row.modifier, count, order)
		end
	end
	statusRow.Visible = order > 0
end

local function closeTargetPanel()
	if targetPanel then
		targetPanel.Visible = false
	end
end

local function rebuildTargets(targets)
	for _, child in ipairs(targetList:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	if #targets == 0 then
		targetHint.Text = "No eligible opponents"
		return
	end
	targetHint.Text = "Pick one opponent"

	for index, target in ipairs(targets) do
		local row = textButton(targetList, `Target_{target.userId}`, "", COLORS.PanelLight)
		row.Size = UDim2.new(1, -8, 0, 44)
		row.LayoutOrder = index
		row.Text = ""

		local name = label(row, "Name", target.name, 15, COLORS.Text)
		name.Size = UDim2.new(0.7, -8, 1, 0)
		name.Position = UDim2.new(0, 10, 0, 0)
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local pos = label(row, "Pos", `{target.position}/25`, 14, COLORS.Muted)
		pos.Size = UDim2.new(0.28, 0, 1, 0)
		pos.Position = UDim2.new(0.7, 0, 0, 0)
		pos.TextXAlignment = Enum.TextXAlignment.Right

		row.Activated:Connect(function()
			closeTargetPanel()
			if targetHandler then
				targetHandler(target.userId)
			end
		end)
	end
end

local function makeTargetPanel()
	targetPanel = frame(root, "TargetPanel", COLORS.Panel, 0.03)
	-- Opens beside the power-up widget so it never covers the question.
	canvasRect(targetPanel, 182, 203, 300, 320)
	corner(targetPanel, 16)
	stroke(targetPanel, COLORS.Orange, 2)
	targetPanel.Visible = false

	tab(targetPanel, "Header", "CHOOSE TARGET", 0.7, COLORS.Orange)

	targetHint = label(targetPanel, "Hint", "Pick one opponent", 14, COLORS.Muted)
	targetHint.Size = UDim2.new(0.92, 0, 0, 20)
	targetHint.Position = UDim2.new(0.04, 0, 0, 52)
	targetHint.TextXAlignment = Enum.TextXAlignment.Center
	targetHint.TextScaled = true
	sizeLimit(targetHint, 10, 14)

	targetList = Instance.new("ScrollingFrame")
	targetList.Name = "List"
	targetList.BackgroundTransparency = 1
	targetList.BorderSizePixel = 0
	targetList.Size = UDim2.new(0.92, 0, 1, -88)
	targetList.Position = UDim2.new(0.04, 0, 0, 80)
	targetList.CanvasSize = UDim2.new(0, 0, 0, 0)
	targetList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	targetList.ScrollBarThickness = 4
	targetList.Parent = targetPanel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = targetList
end

local function makeQuestionTimerGroup()
	questionTimerGroup = frame(root, "QuestionTimerGroup", COLORS.Panel, 1)
	questionTimerGroup.BackgroundTransparency = 1
	-- Center the question card itself; the timer is an accessory to its left.
	questionTimerGroup.AnchorPoint = Vector2.new(
		(QUESTION_PANEL_X + QUESTION_PANEL_WIDTH / 2) / QUESTION_TIMER_GROUP_WIDTH,
		1
	)
	questionTimerGroup.Position = UDim2.new(0.5, 0, 1, -20)
	questionTimerGroup.Size = UDim2.new(
		QUESTION_TIMER_GROUP_WIDTH / CANVAS_WIDTH,
		0,
		QUESTION_TIMER_GROUP_HEIGHT / CANVAS_HEIGHT,
		0
	)
end

local function makeTimer()
	timerPanel = frame(questionTimerGroup, "Timer", COLORS.Panel, 0)
	timerPanel.Position = UDim2.new(0, 0, 34 / QUESTION_TIMER_GROUP_HEIGHT, 0)
	timerPanel.Size = UDim2.new(190 / QUESTION_TIMER_GROUP_WIDTH, 0, 222 / QUESTION_TIMER_GROUP_HEIGHT, 0)
	corner(timerPanel, 18)
	stroke(timerPanel, COLORS.Dark, 4)
	timerPanel.Visible = false
	timerPanel.ZIndex = 1

	local timerIcon = Instance.new("ImageLabel")
	timerIcon.Name = "TimerIcon"
	timerIcon.BackgroundTransparency = 1
	timerIcon.BorderSizePixel = 0
	timerIcon.Image = TIMER_ICON_IMAGE
	timerIcon.ScaleType = Enum.ScaleType.Fit
	timerIcon.AnchorPoint = Vector2.new(0.5, 0)
	timerIcon.Position = UDim2.new(0.5, 0, 0.05, 0)
	timerIcon.Size = UDim2.fromOffset(96, 96)
	timerIcon.ZIndex = timerPanel.ZIndex + 1
	timerIcon.Parent = timerPanel

	timerLabel = label(timerPanel, "Timer", "7.0s", 40, COLORS.Gold, "h2")
	timerLabel.Size = UDim2.new(0.9, 0, 0.24, 0)
	timerLabel.Position = UDim2.new(0.05, 0, 0.5, 0)
	timerLabel.TextXAlignment = Enum.TextXAlignment.Center
	timerLabel.TextScaled = true
	sizeLimit(timerLabel, 18, 40)

	local track = frame(timerPanel, "TimerBack", COLORS.PanelLight, 0)
	track.Size = UDim2.new(0.8, 0, 0, 10)
	track.Position = UDim2.new(0.1, 0, 0.82, 0)
	corner(track, 5)

	timerFill = frame(track, "Fill", COLORS.Gold, 0)
	timerFill.Size = UDim2.fromScale(1, 1)
	corner(timerFill, 5)
end

local function setQuestionVisible(visible)
	questionPanel.Visible = visible
	timerPanel.Visible = visible
	if answerInputContext then
		answerInputContext.Enabled = visible and answerEnabled
	end
end

local function paintAnswers(enabled)
	answerEnabled = enabled
	local fade = if enabled then 0 else 0.4
	local hintFade = if enabled then 0.1 else 0.45
	for _, button in ipairs({ trueButton, falseButton }) do
		button.BackgroundTransparency = if enabled then 0.05 else 0.55
		button.TextTransparency = fade
		button.AutoButtonColor = enabled
	end
	if trueKeyHint then
		trueKeyHint.TextTransparency = hintFade
	end
	if falseKeyHint then
		falseKeyHint.TextTransparency = hintFade
	end
	if answerInputContext then
		answerInputContext.Enabled = enabled and questionVisible
	end
	for _, icon in ipairs(answerIcons) do
		icon.ImageTransparency = if enabled then 0 else 0.55
	end
	-- UIStroke on text does not follow TextTransparency, so fade it in step.
	if trueButtonStroke then
		trueButtonStroke.Transparency = fade
	end
	if falseButtonStroke then
		falseButtonStroke.Transparency = fade
	end
end

local function getOrCreateQuestionInputContext()
	local inputsFolder = ReplicatedStorage:FindFirstChild("Inputs")
	if not inputsFolder or not inputsFolder:IsA("Folder") then
		inputsFolder = ReplicatedStorage:FindFirstChild("RankedRaceInputs")
		if not inputsFolder or not inputsFolder:IsA("Folder") then
			inputsFolder = Instance.new("Folder")
			inputsFolder.Name = "RankedRaceInputs"
			inputsFolder.Parent = ReplicatedStorage
		end
	end

	local context = inputsFolder:FindFirstChild("RankedRaceQuestionContext")
	if not context or not context:IsA("InputContext") then
		context = Instance.new("InputContext")
		context.Name = "RankedRaceQuestionContext"
		context.Priority = 2000
		context.Enabled = false
		context.Parent = inputsFolder
	end

	return context
end

local function getOrCreateAnswerAction(context, name, keyCode)
	local action = context:FindFirstChild(name)
	if not action or not action:IsA("InputAction") then
		action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		action.Parent = context
	end

	local binding = action:FindFirstChild("Keyboard")
	if not binding or not binding:IsA("InputBinding") then
		binding = Instance.new("InputBinding")
		binding.Name = "Keyboard"
		binding.Parent = action
	end
	binding.KeyCode = keyCode

	return action
end

local function drawAnswerIcon(parent, name, image)
	local icon = Instance.new("ImageLabel")
	icon.Name = name
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Image = image
	icon.ImageColor3 = Color3.new(1, 1, 1)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Size = UDim2.fromScale(1, 1)
	icon.ZIndex = parent.ZIndex + 1
	icon.Parent = parent
	table.insert(answerIcons, icon)
end

local function makeQuestionPanel()
	questionPanel = frame(questionTimerGroup, "Question", COLORS.Panel, 0)
	questionPanel.Position = UDim2.new(QUESTION_PANEL_X / QUESTION_TIMER_GROUP_WIDTH, 0, 0, 0)
	questionPanel.Size = UDim2.new(QUESTION_PANEL_WIDTH / QUESTION_TIMER_GROUP_WIDTH, 0, 1, 0)
	questionPanel.ZIndex = 2
	corner(questionPanel, 18)
	stroke(questionPanel, COLORS.Dark, 4)
	questionPanel.Visible = false

	categoryLabel = label(questionPanel, "Category", "CATEGORY", 14, COLORS.Muted)
	categoryLabel.Size = UDim2.new(0.9, 0, 0, 20)
	categoryLabel.Position = UDim2.new(0.05, 0, 0.08, 0)
	categoryLabel.TextXAlignment = Enum.TextXAlignment.Center
	categoryLabel.TextScaled = true
	sizeLimit(categoryLabel, 10, 14)

	statementLabel = label(questionPanel, "Statement", "", 32, COLORS.Text, "h2")
	statementLabel.Size = UDim2.new(0.9, 0, 0.3, 0)
	statementLabel.Position = UDim2.new(0.05, 0, 0.18, 0)
	statementLabel.TextXAlignment = Enum.TextXAlignment.Center
	statementLabel.TextYAlignment = Enum.TextYAlignment.Center
	statementLabel.TextWrapped = true
	statementLabel.TextScaled = true
	sizeLimit(statementLabel, 14, 32)

	escapeLabel = label(
		questionPanel,
		"Escape",
		"ESCAPE NOW: next landing must be a safe platform",
		13,
		COLORS.Orange
	)
	escapeLabel.Size = UDim2.new(0.9, 0, 0, 20)
	escapeLabel.Position = UDim2.new(0.05, 0, 0.58, 0)
	escapeLabel.TextXAlignment = Enum.TextXAlignment.Center
	escapeLabel.TextScaled = true
	sizeLimit(escapeLabel, 10, 13)
	escapeLabel.Visible = false

	-- Same slot as the escape hint; shown while the question sits in the late penalty zone.
	penaltyLabel = label(
		questionPanel,
		"PenaltyWarning",
		`DANGER ZONE: wrong or no answer = {LATE_PENALTY}`,
		16,
		COLORS.Danger,
		"h2"
	)
	penaltyLabel.Size = UDim2.new(0.9, 0, 0, 24)
	penaltyLabel.Position = UDim2.new(0.05, 0, 0.56, 0)
	penaltyLabel.TextXAlignment = Enum.TextXAlignment.Center
	penaltyLabel.TextScaled = true
	sizeLimit(penaltyLabel, 12, 17)
	textStroke(penaltyLabel, COLORS.Dark, 1.5)
	penaltyLabel.Visible = false

	local answerRow = frame(questionPanel, "Answers", COLORS.Panel, 1)
	answerRow.Size = UDim2.new(0.9, 0, 0.28, 0)
	answerRow.Position = UDim2.new(0.05, 0, 0.66, 0)

	trueButton = textButton(answerRow, "True", tracked("TRUE"), COLORS.Green, "h1")
	trueButton.Size = UDim2.new(0.48, 0, 1, 0)
	trueButton.Position = UDim2.new(0, 0, 0, 0)
	sizeLimit(trueButton, 18, 40)
	trueButtonStroke = textStroke(trueButton, COLORS.Dark, 3)
	local trueIcon = frame(trueButton, "Icon", COLORS.Text, 1)
	trueIcon.AnchorPoint = Vector2.new(0, 0.5)
	trueIcon.Position = UDim2.new(0, 18, 0.5, 0)
	trueIcon.Size = UDim2.fromOffset(40, 40)
	drawAnswerIcon(trueIcon, "Check", ANSWER_CHECK_IMAGE)

	local function makeShortcutHint(button, name, key)
		local hint = label(button, name, key, 14, COLORS.ShortcutHint, "h2")
		hint.AnchorPoint = Vector2.new(1, 1)
		hint.Position = UDim2.new(1, -8, 1, -6)
		hint.Size = UDim2.fromOffset(22, 18)
		hint.TextXAlignment = Enum.TextXAlignment.Center
		hint.TextYAlignment = Enum.TextYAlignment.Center
		hint.TextTransparency = 0.1
		hint.ZIndex = button.ZIndex + 1
		return hint
	end

	trueKeyHint = makeShortcutHint(trueButton, "ShortcutHint", "Q")

	falseButton = textButton(answerRow, "False", tracked("FALSE"), COLORS.Red, "h1")
	falseButton.Size = UDim2.new(0.48, 0, 1, 0)
	falseButton.Position = UDim2.new(0.52, 0, 0, 0)
	sizeLimit(falseButton, 18, 40)
	falseButtonStroke = textStroke(falseButton, COLORS.Dark, 3)
	local falseIcon = frame(falseButton, "Icon", COLORS.Text, 1)
	falseIcon.AnchorPoint = Vector2.new(0, 0.5)
	falseIcon.Position = UDim2.new(0, 18, 0.5, 0)
	falseIcon.Size = UDim2.fromOffset(40, 40)
	drawAnswerIcon(falseIcon, "Close", ANSWER_CLOSE_IMAGE)

	falseKeyHint = makeShortcutHint(falseButton, "ShortcutHint", "E")

	local function submitAnswer(answer: boolean)
		if not questionVisible or not answerEnabled or submitted or UserInputService:GetFocusedTextBox() then
			return
		end
		submitted = true
		paintAnswers(false)
		if answerHandler then
			answerHandler(answer)
		end
	end

	answerInputContext = getOrCreateQuestionInputContext()
	answerInputContext.Enabled = false
	local answerTrueAction = getOrCreateAnswerAction(answerInputContext, "AnswerTrue", Enum.KeyCode.Q)
	local answerFalseAction = getOrCreateAnswerAction(answerInputContext, "AnswerFalse", Enum.KeyCode.E)
	answerTrueAction.Pressed:Connect(function()
		submitAnswer(true)
	end)
	answerFalseAction.Pressed:Connect(function()
		submitAnswer(false)
	end)

	trueButton.Activated:Connect(function()
		submitAnswer(true)
	end)

	falseButton.Activated:Connect(function()
		submitAnswer(false)
	end)
end

local function makeBoard()
	racerPanel = frame(root, "Leaderboard", COLORS.Panel, 0.04)
	canvasRect(racerPanel, 1333, 321, 324, 320)
	racerPanel.Position = UDim2.new(racerPanel.Position.X.Scale, racerPanel.Position.X.Offset, 0.25, 0)
	corner(racerPanel, 16)
	stroke(racerPanel, COLORS.Dark, 4)

	racerList = Instance.new("ScrollingFrame")
	racerList.Name = "List"
	racerList.BackgroundTransparency = 1
	racerList.BorderSizePixel = 0
	racerList.Position = UDim2.new(0, 0, 0.01, 0)
	racerList.Size = UDim2.new(1, 0, 0.78, 0)
	racerList.CanvasSize = UDim2.new(0, 0, 0, 0)
	racerList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	racerList.ScrollBarThickness = 4
	racerList.Parent = racerPanel

	local listPadding = Instance.new("UIPadding")
	listPadding.PaddingTop = UDim.new(0, 4)
	listPadding.PaddingBottom = UDim.new(0, 4)
	listPadding.Parent = racerList

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = racerList
end

local function boardEntries()
	local entries = {}
	local items = table.clone(boardData.items)

	if boardData.kind ~= "results" then
		table.sort(items, function(a, b)
			return (a.position or 0) > (b.position or 0)
		end)
	end

	for index, entry in ipairs(items) do
		table.insert(entries, {
			rank = index,
			name = entry.name or "?",
			value = entry.position or 0,
			isLocal = entry.userId == localPlayer.UserId,
			dim = entry.status == "Eliminated" or entry.status == "Disconnected",
		})
	end

	return entries
end

local function makeResults()
	resultsPanel = frame(root, "Results", COLORS.Panel, 1)
	canvasRect(resultsPanel, 875, 230, 437, 460)
	resultsPanel.Visible = false

	-- Banner tilt; the sticker shares it so its flat bottom sits flush on the banner.
	local resultsTilt = -4

	-- Finish sticker (winner / survived / eliminated), picked in ShowResults.
	resultsSticker = Instance.new("ImageLabel")
	resultsSticker.Name = "FinishSticker"
	resultsSticker.AnchorPoint = Vector2.new(0.5, 1)
	resultsSticker.Position = UDim2.new(0.5, 0, 0, 214)
	resultsSticker.Size = UDim2.fromOffset(300, 210)
	resultsSticker.Rotation = resultsTilt
	resultsSticker.BackgroundTransparency = 1
	resultsSticker.ScaleType = Enum.ScaleType.Fit
	resultsSticker.Image = FinishStickers.Get("Winner").image
	resultsSticker.Parent = resultsPanel
	resultsStickerScale = Instance.new("UIScale")
	resultsStickerScale.Parent = resultsSticker
	FinishStickers.Preload()

	resultsBanner = frame(resultsPanel, "Banner", COLORS.Gold, 0)
	resultsBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	resultsBanner.Position = UDim2.new(0.5, 0, 0, 250)
	resultsBanner.Size = UDim2.new(0.96, 0, 0, 100)
	resultsBanner.Rotation = resultsTilt
	corner(resultsBanner, 14)
	stroke(resultsBanner, COLORS.Dark, 4)

	resultsTitle = label(resultsBanner, "Title", "RACE FINISHED!", 48, COLORS.Text, "h1")
	resultsTitle.Size = UDim2.new(0.94, 0, 0.7, 0)
	resultsTitle.Position = UDim2.new(0.03, 0, 0.12, 0)
	resultsTitle.TextXAlignment = Enum.TextXAlignment.Center
	resultsTitle.TextScaled = true
	sizeLimit(resultsTitle, 20, 48)
	textStroke(resultsTitle, COLORS.Dark, 4)

	local pill = frame(resultsPanel, "WinnerPill", COLORS.Panel, 0.03)
	pill.AnchorPoint = Vector2.new(0.5, 0.5)
	pill.Position = UDim2.new(0.5, 0, 0, 330)
	pill.Size = UDim2.new(0.84, 0, 0, 48)
	corner(pill, 12)
	stroke(pill, COLORS.Dark, 3)

	-- Medal for the local player's final place (1-3); hidden for every other place.
	resultsMedal = Instance.new("ImageLabel")
	resultsMedal.Name = "RankMedal"
	resultsMedal.AnchorPoint = Vector2.new(0, 0.5)
	resultsMedal.Position = UDim2.new(0, 12, 0.5, 0)
	resultsMedal.Size = UDim2.fromOffset(36, 40)
	resultsMedal.BackgroundTransparency = 1
	resultsMedal.ScaleType = Enum.ScaleType.Fit
	resultsMedal.Visible = false
	resultsMedal.Parent = pill

	resultsWinner = label(pill, "Winner", "", 18, COLORS.Text, "default")
	resultsWinner.Size = UDim2.new(1, -32, 1, 0)
	resultsWinner.Position = UDim2.new(0, 16, 0, 0)
	resultsWinner.TextScaled = true
	sizeLimit(resultsWinner, 10, 18)

	resultsCountdown = label(resultsPanel, "Countdown", "Returning in 6", 14, COLORS.Muted)
	resultsCountdown.Size = UDim2.new(1, 0, 0, 20)
	resultsCountdown.Position = UDim2.new(0, 0, 1, -24)
	resultsCountdown.TextXAlignment = Enum.TextXAlignment.Center
	resultsCountdown.TextScaled = true
	sizeLimit(resultsCountdown, 10, 14)
end

local function makeOverlays()
	startOverlay = frame(root, "StartOverlay", COLORS.Dark, 0.08)
	startOverlay.Size = UDim2.fromScale(1, 1)
	startOverlay.Position = UDim2.fromScale(0, 0)
	startOverlay.Visible = true

	local startTitle = label(startOverlay, "StartTitle", "RANKED RACE", 60, COLORS.Gold, "h1")
	startTitle.Size = UDim2.new(1, 0, 0.16, 0)
	startTitle.Position = UDim2.new(0, 0, 0.36, 0)
	startTitle.TextXAlignment = Enum.TextXAlignment.Center
	startTitle.TextScaled = true
	sizeLimit(startTitle, 24, 60)
	textStroke(startTitle, COLORS.Dark, 4)

	local startSub = label(
		startOverlay,
		"StartSub",
		"Answer correctly to race forward. Do not get left behind.",
		18,
		COLORS.Muted
	)
	startSub.Size = UDim2.new(1, 0, 0.08, 0)
	startSub.Position = UDim2.new(0, 0, 0.52, 0)
	startSub.TextXAlignment = Enum.TextXAlignment.Center
	startSub.TextScaled = true
	sizeLimit(startSub, 12, 18)

	feedbackPanel = frame(root, "Feedback", COLORS.Panel, 0.03)
	canvasRect(feedbackPanel, 535, 405, 600, 130)
	corner(feedbackPanel, 16)
	stroke(feedbackPanel, COLORS.Gold, 2)
	feedbackPanel.Visible = false

	feedbackTitle = label(feedbackPanel, "Title", "", 34, COLORS.Text, "h1")
	feedbackTitle.Size = UDim2.new(1, -20, 0.6, 0)
	feedbackTitle.Position = UDim2.new(0, 10, 0, 6)
	feedbackTitle.TextXAlignment = Enum.TextXAlignment.Center
	feedbackTitle.TextScaled = true
	sizeLimit(feedbackTitle, 20, 34)

	feedbackSub = label(feedbackPanel, "Sub", "", 16, COLORS.Muted)
	feedbackSub.Size = UDim2.new(1, -20, 0.3, 0)
	feedbackSub.Position = UDim2.new(0, 10, 0.66, 0)
	feedbackSub.TextXAlignment = Enum.TextXAlignment.Center
	feedbackSub.TextScaled = true
	sizeLimit(feedbackSub, 10, 16)

	eliminatedOverlay = frame(root, "Eliminated", COLORS.Dark, 0.06)
	eliminatedOverlay.Size = UDim2.fromScale(1, 1)
	eliminatedOverlay.Position = UDim2.fromScale(0, 0)
	eliminatedOverlay.Visible = false

	local eliminatedTitle = label(eliminatedOverlay, "Title", "ELIMINATED", 58, COLORS.Red, "h1")
	eliminatedTitle.Size = UDim2.new(1, 0, 0.16, 0)
	eliminatedTitle.Position = UDim2.new(0, 0, 0.38, 0)
	eliminatedTitle.TextXAlignment = Enum.TextXAlignment.Center
	eliminatedTitle.TextScaled = true
	sizeLimit(eliminatedTitle, 24, 58)
	textStroke(eliminatedTitle, COLORS.Dark, 4)

	eliminatedReason = label(eliminatedOverlay, "Reason", "Returning to lobby...", 18, COLORS.Muted)
	eliminatedReason.Size = UDim2.new(1, 0, 0.08, 0)
	eliminatedReason.Position = UDim2.new(0, 0, 0.54, 0)
	eliminatedReason.TextXAlignment = Enum.TextXAlignment.Center
	eliminatedReason.TextScaled = true
	sizeLimit(eliminatedReason, 12, 18)
end

local function cancelFeedbackTweens()
	local activeTweens = feedbackTweens
	feedbackTweens = {}
	for _, tween in ipairs(activeTweens) do
		tween:Cancel()
	end
end

local function prepareFeedback(): number
	feedbackToken += 1
	cancelFeedbackTweens()

	feedbackPanel.Visible = true
	feedbackPanel.BackgroundTransparency = 0.03
	feedbackTitle.TextTransparency = 0
	feedbackSub.TextTransparency = 0
	local outline = feedbackPanel:FindFirstChildWhichIsA("UIStroke")
	if outline then
		outline.Transparency = 0.2
	end

	return feedbackToken
end

local function dismissFeedback()
	feedbackToken += 1
	cancelFeedbackTweens()
	if feedbackPanel then
		feedbackPanel.Visible = false
	end
end

local function build()
	if built then
		return
	end
	built = true

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("RankedRaceUI")
	if old then
		old:Destroy()
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RankedRaceUI"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 50
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	root = frame(screenGui, "Root", COLORS.Panel, 1)
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false

	makeTopBar()
	makeStageStrip()
	makePowerupWidget()
	makeTargetPanel()
	makeQuestionTimerGroup()
	makeTimer()
	makeQuestionPanel()
	makeStatusRow()
	makeBoard()
	makeResults()
	makeOverlays()

	selfButton.Activated:Connect(function()
		if powerupHandler then
			powerupHandler("SelfBuff", nil)
		end
	end)

	targetButton.Activated:Connect(function()
		if #latestTargets == 0 then
			if powerupHandler then
				powerupHandler("TargetedDebuff", nil)
			end
			return
		end
		rebuildTargets(latestTargets)
		targetPanel.Visible = not targetPanel.Visible
	end)

	globalButton.Activated:Connect(function()
		if powerupHandler then
			powerupHandler("GlobalDebuff", nil)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not root or not root.Visible then
			return
		end

		if questionVisible and currentExpiresAt > 0 then
			local remaining = math.max(0, currentExpiresAt - workspace:GetServerTimeNow())
			timerLabel.Text = formatSeconds(remaining)
			local ratio = if currentDuration > 0 then math.clamp(remaining / currentDuration, 0, 1) else 0
			timerFill.Size = UDim2.fromScale(ratio, 1)
			if remaining <= 3 then
				timerLabel.TextColor3 = COLORS.Red
				timerFill.BackgroundColor3 = COLORS.Red
			elseif remaining <= 5 then
				timerLabel.TextColor3 = COLORS.Orange
				timerFill.BackgroundColor3 = COLORS.Orange
			else
				timerLabel.TextColor3 = COLORS.Gold
				timerFill.BackgroundColor3 = COLORS.Gold
			end
			if remaining <= 0 and answerEnabled then
				paintAnswers(false)
			end
		end

		-- Global pool cooldown counts down in the widget; the server republishes the pool when it resets.
		if latestGlobalCooldownEndsAt > 0 then
			local remaining = math.max(0, latestGlobalCooldownEndsAt - workspace:GetServerTimeNow())
			if remaining > 0 then
				setPowerupRow("GlobalDebuff", `{math.ceil(remaining)}s`, false, COLORS.Orange)
			else
				latestGlobalCooldownEndsAt = 0
			end
		end

		if resultsVisible and resultsDeadline > 0 then
			local remaining = math.max(0, resultsDeadline - workspace:GetServerTimeNow())
			resultsCountdown.Text = `Returning to lobby in {math.ceil(remaining)}`
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function RankedRaceUIController.Init()
	build()
end

renderBoard = function()
	for _, row in pairs(racerRows) do
		row:Destroy()
	end
	table.clear(racerRows)

	for index, entry in ipairs(boardEntries()) do
		local row = frame(racerList, `Row_{index}`, COLORS.PanelLight, 0)
		row.Size = UDim2.new(1, -8, 0, 36)
		row.LayoutOrder = index
		corner(row, 10)
		if entry.isLocal then
			stroke(row, COLORS.Bone, 2)
		end

		local badge = frame(row, "Rank", RANK_COLORS[entry.rank] or COLORS.RankDark, 0)
		badge.AnchorPoint = Vector2.new(0, 0.5)
		badge.Position = UDim2.new(0, 8, 0.5, 0)
		badge.Size = UDim2.fromOffset(28, 28)
		corner(badge, 6)

		local rankLabel = label(
			badge,
			"Number",
			tostring(entry.rank),
			16,
			if RANK_COLORS[entry.rank] then COLORS.Dark else COLORS.Text,
			"h2"
		)
		rankLabel.Size = UDim2.fromScale(1, 1)
		rankLabel.TextXAlignment = Enum.TextXAlignment.Center

		local name = label(
			row,
			"Name",
			entry.name,
			15,
			if entry.isLocal then COLORS.Gold elseif entry.dim then COLORS.Muted else COLORS.Text
		)
		name.Size = UDim2.new(1, -120, 1, 0)
		name.Position = UDim2.new(0, 46, 0, 0)
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local value = label(row, "Value", tostring(entry.value), 18, COLORS.Gold, "h2")
		value.Size = UDim2.new(0, 60, 1, 0)
		value.Position = UDim2.new(1, -68, 0, 0)
		value.TextXAlignment = Enum.TextXAlignment.Right

		table.insert(racerRows, row)
	end
end

function RankedRaceUIController.SetAnswerHandler(handler)
	answerHandler = handler
end

function RankedRaceUIController.SetPowerupHandler(handler)
	powerupHandler = handler
end

function RankedRaceUIController.SetTargetHandler(handler)
	targetHandler = handler
end

local function updateProgressCounters()
	local progressText = `{localPosition} / {finishPosition}`
	globalLabel.Text = `PROGRESS {progressText}`
end

function RankedRaceUIController.ShowStarting(payload)
	build()
	dismissFeedback()
	root.Visible = true
	startOverlay.Visible = true
	eliminatedOverlay.Visible = false
	resultsPanel.Visible = false
	setQuestionVisible(false)
	questionVisible = false
	targetPanel.Visible = false
	activeEffects = {}
	pendingEffects = {}
	renderStatus()
	localPosition = 0
	if payload and payload.finishPosition then
		finishPosition = payload.finishPosition
		noticeLabel.Text = `Answer TRUE or FALSE. First to {payload.finishPosition} wins.`
	end
	updateProgressCounters()
end

function RankedRaceUIController.ShowRace()
	build()
	root.Visible = true
	startOverlay.Visible = false
end

function RankedRaceUIController.SetRaceState(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	root.Visible = true
	finishPosition = payload.finishPosition or finishPosition
	thresholdLabel.Text = tostring(payload.destructionThreshold or 0)

	latestPlatforms = payload.platforms or {}
	localPosition = 0
	for _, player in ipairs(payload.players or {}) do
		if player.userId == localPlayer.UserId then
			localPosition = player.position or 0
		end
	end
	updateProgressCounters()
	renderStages()

	boardData = { kind = "race", items = payload.players or {} }
	renderBoard()
end

function RankedRaceUIController.ShowQuestion(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	root.Visible = true
	startOverlay.Visible = false
	eliminatedOverlay.Visible = false
	setQuestionVisible(true)
	questionVisible = true
	submitted = false

	currentExpiresAt = payload.expiresAt or 0
	currentDuration = math.max(payload.duration or 1, 0.1)

	categoryLabel.Text = string.upper(payload.category or "TRUE OR FALSE")
	localPosition = payload.position or localPosition
	updateProgressCounters()
	statementLabel.Text = payload.statement or ""
	timerLabel.Text = formatSeconds(currentDuration)
	timerFill.Size = UDim2.fromScale(1, 1)
	escapeLabel.Visible = payload.escapeRequired == true
	-- Escape is the more urgent hint, so it wins the shared slot.
	penaltyLabel.Visible = not escapeLabel.Visible
		and RankedRaceMath.IsLatePenaltyPosition(localPosition, RankedRaceConfig.Movement)

	-- Effect chips above the panel replace the old "MODIFIER" suffix on the category.
	activeEffects = payload.modifiers or {}
	renderStatus()

	paintAnswers(true)
end

function RankedRaceUIController.SetAnswersEnabled(enabled)
	if not built then
		return
	end
	paintAnswers(enabled)
end

function RankedRaceUIController.ShowFeedback(payload)
	if not built or type(payload) ~= "table" then
		return
	end

	paintAnswers(false)
	questionVisible = false
	timerLabel.Text = "—"
	-- The resolved question used up its attached effects; queued ones stay.
	activeEffects = {}
	renderStatus()

	local token = prepareFeedback()

	if payload.eliminated then
		feedbackTitle.Text = "ELIMINATED"
		feedbackTitle.TextColor3 = COLORS.Red
	elseif payload.reachedFinish then
		feedbackTitle.Text = "FINISH!"
		feedbackTitle.TextColor3 = COLORS.Gold
	elseif payload.isCorrect then
		feedbackTitle.Text = string.format("CORRECT  %+d", payload.finalMovement or 0)
		feedbackTitle.TextColor3 = COLORS.Green
	elseif payload.timedOut then
		feedbackTitle.Text = string.format("TIME'S UP  %+d", payload.finalMovement or 0)
		feedbackTitle.TextColor3 = COLORS.Red
	else
		feedbackTitle.Text = string.format("WRONG  %+d", payload.finalMovement or 0)
		feedbackTitle.TextColor3 = COLORS.Red
	end

	local parts = {}
	table.insert(parts, `{payload.fromPosition or 0} → {payload.targetPosition or 0}`)
	table.insert(parts, `Answer: {if payload.correctAnswer then "TRUE" else "FALSE"}`)
	if payload.landingState == "Unstable" then
		table.insert(parts, "UNSTABLE — escape next question")
	elseif payload.landingState == "Crumbled" then
		table.insert(parts, "CRUMBLED PLATFORM")
	elseif payload.escapeCleared then
		table.insert(parts, "Escape successful")
	end
	feedbackSub.Text = table.concat(parts, "  ·  ")

	task.delay(2.1, function()
		if token ~= feedbackToken then
			return
		end

		local tweens = {
			TweenService:Create(feedbackPanel, TweenInfo.new(0.25), { BackgroundTransparency = 1 }),
			TweenService:Create(feedbackTitle, TweenInfo.new(0.25), { TextTransparency = 1 }),
			TweenService:Create(feedbackSub, TweenInfo.new(0.25), { TextTransparency = 1 }),
		}
		local outline = feedbackPanel:FindFirstChildWhichIsA("UIStroke")
		if outline then
			table.insert(tweens, TweenService:Create(outline, TweenInfo.new(0.25), { Transparency = 1 }))
		end
		feedbackTweens = tweens
		for _, tween in ipairs(tweens) do
			tween:Play()
		end
		tweens[#tweens].Completed:Wait()
		if token == feedbackToken then
			feedbackTweens = {}
			feedbackPanel.Visible = false
		end
	end)
end

-- Counts are what the player can use now (free daily + bought). At zero the
-- row shows the Robux price instead, and tapping it offers the purchase.
function renderPowerups(payload)
	local hasTargets = #latestTargets > 0
	local function show(kind, count, needsTargets)
		if count > 0 then
			setPowerupRow(kind, tostring(count), not needsTargets or hasTargets)
		else
			setPowerupRow(kind, buyLabel(kind), not needsTargets or hasTargets, COLORS.Gold)
		end
	end

	show("SelfBuff", payload.selfBuff or 0, false)
	show("TargetedDebuff", payload.targetedDebuff or 0, true)

	-- Global also needs the shared pool, so its cooldown blocks using and buying.
	if (payload.globalCooldownRemaining or 0) > 0 then
		setPowerupRow("GlobalDebuff", `{math.ceil(payload.globalCooldownRemaining)}s`, false, COLORS.Orange)
	else
		latestGlobalCooldownEndsAt = 0
		show("GlobalDebuff", payload.globalDebuff or 0, true)
	end
end

function RankedRaceUIController.SetPowerupState(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	latestTargets = payload.targets or {}
	latestGlobalCooldownEndsAt = payload.globalCooldownEndsAt or 0
	latestPowerupPayload = payload
	requestProductPrices()
	renderPowerups(payload)

	if payload.activeEffects then
		activeEffects = payload.activeEffects
	end
	pendingEffects = payload.pendingEffects or {}
	renderStatus()

	if targetPanel.Visible then
		rebuildTargets(latestTargets)
	end
end

function RankedRaceUIController.ShowEliminated(payload)
	build()
	setQuestionVisible(false)
	questionVisible = false
	dismissFeedback()
	closeTargetPanel()
	eliminatedOverlay.Visible = true
	eliminatedReason.Text = if payload and payload.reason
		then `{payload.reason}  ·  Returning to lobby...`
		else "Returning to lobby..."
end

function RankedRaceUIController.ShowResults(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	startOverlay.Visible = false
	eliminatedOverlay.Visible = false
	setQuestionVisible(false)
	questionVisible = false
	dismissFeedback()
	closeTargetPanel()
	resultsPanel.Visible = true
	resultsVisible = true
	resultsDeadline = payload.resultsDeadline or 0

	boardData = { kind = "results", items = payload.rankings or {} }
	renderBoard()

	local winnerName = nil
	local localStatus = nil
	local localRank = nil
	for index, entry in ipairs(payload.rankings or {}) do
		if payload.winnerUserId and entry.userId == payload.winnerUserId then
			winnerName = entry.name
		end
		if entry.userId == localPlayer.UserId then
			localStatus = entry.status
			localRank = entry.rank or index
		end
	end

	local medalImage = if localRank then RANK_MEDAL_IMAGES[localRank] else nil
	resultsMedal.Image = medalImage or ""
	resultsMedal.Visible = medalImage ~= nil
	resultsWinner.Position = if medalImage then UDim2.new(0, 56, 0, 0) else UDim2.new(0, 16, 0, 0)
	resultsWinner.Size = if medalImage then UDim2.new(1, -64, 1, 0) else UDim2.new(1, -32, 1, 0)

	local outcome = FinishStickers.Resolve(
		payload.winnerUserId ~= nil and payload.winnerUserId == localPlayer.UserId,
		localStatus == "Eliminated" or localStatus == "Disconnected"
	)
	local sticker = FinishStickers.Get(outcome)
	resultsSticker.Image = sticker.image
	resultsStickerScale.Scale = 0.4
	TweenService:Create(
		resultsStickerScale,
		TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	resultsTitle.Text = sticker.title
	resultsTitle.TextColor3 = COLORS.Text
	if outcome == "Winner" then
		resultsBanner.BackgroundColor3 = COLORS.Gold
	elseif outcome == "Survived" then
		resultsBanner.BackgroundColor3 = COLORS.Blue
	else
		resultsBanner.BackgroundColor3 = COLORS.Red
	end

	if outcome == "Winner" then
		resultsWinner.Text = sticker.message
		resultsWinner.TextColor3 = COLORS.Gold
	elseif winnerName then
		resultsWinner.Text = `Winner: {winnerName}`
		resultsWinner.TextColor3 = COLORS.Gold
	else
		resultsWinner.Text = "No winner: every racer was eliminated."
		resultsWinner.TextColor3 = COLORS.Red
	end
end

-- The server sends a reason code; players see a plain sentence instead.
local POWERUP_REJECT_MESSAGES = {
	NO_ELIGIBLE_OPPONENTS = "No opponents left to hit right now.",
	GLOBAL_COOLDOWN = "Global Debuff is cooling down. Try again soon.",
	NO_GLOBAL_CHARGES = "No Global Debuffs left on this server.",
	GLOBAL_UNAVAILABLE = "Global Debuff can't be used right now.",
	TARGET_NOT_FOUND = "That racer is no longer in the race.",
	TARGET_NOT_ELIGIBLE = "That racer can't be targeted right now.",
	CANNOT_TARGET_SELF = "You can't target yourself.",
	TARGET_EFFECT_QUEUE_FULL = "That racer already has too many debuffs waiting.",
	INVALID_TARGET = "Pick a racer to target first.",
	DATA_NOT_READY = "Your data is still loading. Try again in a moment.",
	PURCHASE_UNAVAILABLE = "Purchases aren't available right now.",
	DUPLICATE_REQUEST = "Already sent. Hang on a second.",
	UNKNOWN_POWERUP = "That power-up isn't available.",
}

local function powerupRejectMessage(reason: any): string
	return POWERUP_REJECT_MESSAGES[reason] or "This power-up can't be used right now."
end

function RankedRaceUIController.ShowToast(payload)
	if not built or type(payload) ~= "table" then
		return
	end
	if payload.kind == "PowerupRejected" then
		local token = prepareFeedback()
		feedbackTitle.Text = "CAN'T USE POWER-UP"
		feedbackTitle.TextColor3 = COLORS.Red
		feedbackSub.Text = powerupRejectMessage(payload.reason)
		task.delay(2.2, function()
			if token == feedbackToken then
				dismissFeedback()
			end
		end)
	elseif payload.kind == "PowerupUsed" or payload.kind == "PowerupEarned" then
		local token = prepareFeedback()
		feedbackTitle.Text = if payload.kind == "PowerupEarned" then "POWER-UP EARNED" else "POWER-UP"
		feedbackTitle.TextColor3 = COLORS.Gold
		feedbackSub.Text = payload.message or ""
		task.delay(1.6, function()
			if token == feedbackToken then
				dismissFeedback()
			end
		end)
	elseif payload.kind == "PlatformWarning" then
		-- The track itself is the warning; the stage strip updates from the next race state.
		noticeLabel.Text = `Warning: platforms below {payload.threshold or 0} are unstable`
	elseif payload.kind == "PlatformCrumbled" then
		noticeLabel.Text = `Platform {payload.position or 0} crumbled`
	elseif payload.kind == "GlobalCooldownReset" then
		noticeLabel.Text = tostring(payload.message or "")
	end
end

function RankedRaceUIController.Close()
	if not built then
		return
	end
	root.Visible = false
	startOverlay.Visible = false
	eliminatedOverlay.Visible = false
	resultsPanel.Visible = false
	dismissFeedback()
	setQuestionVisible(false)
	targetPanel.Visible = false
	questionVisible = false
	resultsVisible = false
	submitted = false
	answerEnabled = false
	currentExpiresAt = 0
	currentDuration = 0
	resultsDeadline = 0
	latestTargets = {}
end

return RankedRaceUIController
