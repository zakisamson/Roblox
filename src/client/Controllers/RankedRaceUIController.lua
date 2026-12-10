--[[
	RankedRaceUIController
	Presentation for the Ranked Race prototype. All values shown here come
	from the server; this controller never decides movement, answers, platform
	state or winners.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local localPlayer = Players.LocalPlayer

local RankedRaceUIController = {}

local COLORS = {
	Panel = Color3.fromRGB(20, 24, 34),
	PanelLight = Color3.fromRGB(34, 40, 54),
	Text = Color3.fromRGB(242, 245, 250),
	Muted = Color3.fromRGB(156, 166, 184),
	Green = Color3.fromRGB(86, 210, 132),
	Red = Color3.fromRGB(240, 92, 92),
	Gold = Color3.fromRGB(254, 235, 34),
	Orange = Color3.fromRGB(236, 164, 72),
	Blue = Color3.fromRGB(88, 158, 245),
	Dark = Color3.fromRGB(29, 20, 22),
}

local screenGui
local root

local topBar
local globalLabel
local thresholdLabel
local phaseLabel

local trackFrame
local markerLayer
local segments = {}
local peakLabel

local racerPanel
local racerList
local racerRows = {}

local powerPanel
local selfButton
local selfCount
local targetButton
local targetCount
local globalButton
local globalCount
local globalCooldownLabel

local targetPanel
local targetList
local targetHint

local questionPanel
local positionPanel
local categoryLabel
local positionLabel
local timerLabel
local timerFill
local escapeLabel
local statementLabel
local trueButton
local falseButton
local answerRow

local feedbackPanel
local feedbackTitle
local feedbackSub
local feedbackToken = 0

local startOverlay
local eliminatedOverlay
local eliminatedReason

local resultsPanel
local resultsTitle
local resultsWinner
local resultsList
local resultsCountdown

local answerHandler = nil
local powerupHandler = nil
local targetHandler = nil
local answerEnabled = false
local submitted = false
local currentExpiresAt = 0
local currentDuration = 0
local questionVisible = false
local latestTargets = {}
local latestGlobalCooldownEndsAt = 0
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
end

local function padding(instance, amount)
	local value = Instance.new("UIPadding")
	value.PaddingLeft = UDim.new(0, amount)
	value.PaddingRight = UDim.new(0, amount)
	value.PaddingTop = UDim.new(0, amount)
	value.PaddingBottom = UDim.new(0, amount)
	value.Parent = instance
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

local function label(parent, name, text, size, color, hierarchy)
	hierarchy = hierarchy or "default"

	local value = Instance.new("TextLabel")

	if hierarchy == "h1" then
		value.Font = Enum.Font.Bangers
	elseif hierarchy == "h2" then
		value.Font = Enum.Font.GothamBlack
	else
		value.Font = Enum.Font.GothamBold
	end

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

local function textButton(parent, name, text, color)
	local value = Instance.new("TextButton")
	value.Name = name
	value.BackgroundColor3 = color
	value.BackgroundTransparency = 0.05
	value.BorderSizePixel = 0
	value.AutoButtonColor = true
	value.Font = Enum.Font.GothamBlack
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
		return "0.0"
	end
	return string.format("%.1f", seconds)
end

local function makeTopBar()
	topBar = frame(root, "TopBar", COLORS.Panel, 0.06)
	topBar.Size = UDim2.new(0.96, 0, 0.072, 0)
	topBar.Position = UDim2.new(0.02, 0, 0.012, 0)
	corner(topBar, 12)
	stroke(topBar, COLORS.Gold, 1)

	local title = label(topBar, "Title", "RANKED RACE", 26, COLORS.Gold)
	title.Size = UDim2.new(0.22, -10, 1, 0)
	title.Position = UDim2.new(0.012, 0, 0, 0)
	title.TextScaled = true

	phaseLabel = label(topBar, "Phase", "STARTING", 16, COLORS.Muted)
	phaseLabel.Size = UDim2.new(0.17, 0, 1, 0)
	phaseLabel.Position = UDim2.new(0.24, 0, 0, 0)
	phaseLabel.TextXAlignment = Enum.TextXAlignment.Center
	phaseLabel.TextScaled = true

	globalLabel = label(topBar, "GlobalPeak", "PEAK 0 / 25", 17, COLORS.Text)
	globalLabel.Size = UDim2.new(0.25, 0, 1, 0)
	globalLabel.Position = UDim2.new(0.43, 0, 0, 0)
	globalLabel.TextXAlignment = Enum.TextXAlignment.Center
	globalLabel.TextScaled = true

	thresholdLabel = label(topBar, "Threshold", "CRUMBLE BELOW 0", 15, COLORS.Orange)
	thresholdLabel.Size = UDim2.new(0.3, 0, 1, 0)
	thresholdLabel.Position = UDim2.new(0.675, 0, 0, 0)
	thresholdLabel.TextXAlignment = Enum.TextXAlignment.Right
	thresholdLabel.TextScaled = true
end

local function makeTrack()
	trackFrame = frame(root, "Track", COLORS.Panel, 0.06)
	trackFrame.Size = UDim2.new(0.96, 0, 0.082, 0)
	trackFrame.Position = UDim2.new(0.02, 0, 0.093, 0)
	corner(trackFrame, 10)
	stroke(trackFrame, COLORS.PanelLight, 1)

	for index = 1, 26 do
		local segment = frame(trackFrame, `Segment_{index - 1}`, COLORS.Green, 0.16)
		segment.Size = UDim2.new(1 / 26, -3, 1, -10)
		segment.Position = UDim2.new((index - 1) / 26, 1, 0, 5)
		segment.BackgroundTransparency = 0.2
		corner(segment, 4)
		segments[index] = segment
	end

	markerLayer = frame(trackFrame, "Markers", COLORS.Panel, 1)
	markerLayer.Size = UDim2.fromScale(1, 1)
	markerLayer.BackgroundTransparency = 1

	peakLabel = label(trackFrame, "PeakLabel", "26 logical landing nodes", 12, COLORS.Muted)
	peakLabel.Size = UDim2.new(1, -12, 0, 16)
	peakLabel.Position = UDim2.new(0, 6, 1, -17)
	peakLabel.TextXAlignment = Enum.TextXAlignment.Right
	peakLabel.TextScaled = true
end

local function rebuildRacers(players)
	for _, row in pairs(racerRows) do
		row:Destroy()
	end
	table.clear(racerRows)

	for index, player in ipairs(players) do
		local row = frame(racerList, `Racer_{player.userId}`, COLORS.PanelLight, 0.2)
		row.Size = UDim2.new(1, -8, 0, 42)
		row.LayoutOrder = index
		corner(row, 8)

		local isLocal = player.userId == localPlayer.UserId
		local name = label(
			row,
			"Name",
			if isLocal then `{player.name} (YOU)` else player.name,
			14,
			if isLocal then COLORS.Gold else COLORS.Text
		)
		name.Size = UDim2.new(0.62, -8, 1, 0)
		name.Position = UDim2.new(0, 8, 0, 0)
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local status = player.status
		local statusColor = COLORS.Muted
		if status == "Finished" then
			statusColor = COLORS.Gold
		elseif status == "Racing" then
			statusColor = COLORS.Green
		elseif status == "Eliminated" or status == "Disconnected" then
			statusColor = COLORS.Red
		end

		local position = label(row, "Position", `{player.position}/25`, 15, statusColor)
		position.Size = UDim2.new(0.38, -8, 1, 0)
		position.Position = UDim2.new(0.62, 0, 0, 0)
		position.TextXAlignment = Enum.TextXAlignment.Right
		position.TextScaled = true

		local rowStroke = Instance.new("UIStroke")
		rowStroke.Color = if isLocal then COLORS.Gold else COLORS.Panel
		rowStroke.Thickness = if isLocal then 1.5 else 0
		rowStroke.Transparency = 0.2
		rowStroke.Parent = row

		table.insert(racerRows, row)
	end
end

local function makeRacePanel()
	racerPanel = frame(root, "Racers", COLORS.Panel, 0.06)
	racerPanel.Size = UDim2.new(0.19, 0, 0.43, 0)
	racerPanel.Position = UDim2.new(0.79, 0, 0.19, 0)
	corner(racerPanel, 12)
	stroke(racerPanel, COLORS.PanelLight, 1)

	local header = label(racerPanel, "Header", "RACERS", 16, COLORS.Gold, "h1")
	header.Size = UDim2.new(1, -16, 0, 30)
	header.Position = UDim2.new(0, 8, 0, 4)
	header.TextScaled = true

	racerList = Instance.new("ScrollingFrame")
	racerList.Name = "List"
	racerList.BackgroundTransparency = 1
	racerList.BorderSizePixel = 0
	racerList.Size = UDim2.new(1, -8, 1, -38)
	racerList.Position = UDim2.new(0, 4, 0, 34)
	racerList.CanvasSize = UDim2.new(0, 0, 0, 0)
	racerList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	racerList.ScrollBarThickness = 4
	racerList.Parent = racerPanel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = racerList
end

local function makePowerButton(parent, name, text, color)
	local button = textButton(parent, name, text, color)
	button.Size = UDim2.new(1, -12, 0, 49)
	button.Text = ""
	button.TextSize = 14

	local title = label(button, "Title", text, 15, COLORS.Text)
	title.Size = UDim2.new(0.68, 0, 1, 0)
	title.Position = UDim2.new(0, 10, 0, 0)
	title.TextScaled = true

	local count = label(button, "Count", "0", 16, COLORS.Gold)
	count.Size = UDim2.new(0.28, 0, 1, 0)
	count.Position = UDim2.new(0.7, 0, 0, 0)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextScaled = true

	return button, title, count
end

local function makePowerups()
	powerPanel = frame(root, "Powerups", COLORS.Panel, 0.06)
	powerPanel.Size = UDim2.new(0.19, 0, 0.32, 0)
	powerPanel.Position = UDim2.new(0.02, 0, 0.19, 0)
	corner(powerPanel, 12)
	stroke(powerPanel, COLORS.PanelLight, 1)

	local header = label(powerPanel, "Header", "POWER-UPS", 16, COLORS.Gold, "h1")
	header.Size = UDim2.new(1, -16, 0, 28)
	header.Position = UDim2.new(0, 8, 0, 3)
	header.TextScaled = true

	selfButton, _, selfCount = makePowerButton(powerPanel, "SelfBuff", "SELF BUFF  +1", COLORS.Green)
	selfButton.Position = UDim2.new(0, 6, 0, 32)

	targetButton, _, targetCount = makePowerButton(powerPanel, "TargetedDebuff", "TARGET  -1", COLORS.Orange)
	targetButton.Position = UDim2.new(0, 6, 0, 84)

	globalButton, _, globalCount = makePowerButton(powerPanel, "GlobalDebuff", "GLOBAL  -1", COLORS.Red)
	globalButton.Position = UDim2.new(0, 6, 0, 136)

	globalCooldownLabel = label(powerPanel, "Cooldown", "Global shared: 3 / 3", 12, COLORS.Muted)
	globalCooldownLabel.Size = UDim2.new(1, -16, 0, 20)
	globalCooldownLabel.Position = UDim2.new(0, 8, 1, -22)
	globalCooldownLabel.TextXAlignment = Enum.TextXAlignment.Center
	globalCooldownLabel.TextScaled = true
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

		local name = label(row, "Name", target.name, 14, COLORS.Text)
		name.Size = UDim2.new(0.7, -8, 1, 0)
		name.Position = UDim2.new(0, 8, 0, 0)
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
	targetPanel.Size = UDim2.new(0.22, 0, 0.42, 0)
	targetPanel.Position = UDim2.new(0.61, 0, 0.24, 0)
	targetPanel.Visible = false
	corner(targetPanel, 12)
	stroke(targetPanel, COLORS.Orange, 1.5)

	local header = label(targetPanel, "Header", "CHOOSE TARGET", 15, COLORS.Orange, "h1")
	header.Size = UDim2.new(1, -16, 0, 28)
	header.Position = UDim2.new(0, 8, 0, 4)
	header.TextScaled = true

	targetHint = label(targetPanel, "Hint", "Pick one opponent", 12, COLORS.Muted)
	targetHint.Size = UDim2.new(1, -16, 0, 20)
	targetHint.Position = UDim2.new(0, 8, 0, 30)
	targetHint.TextXAlignment = Enum.TextXAlignment.Center
	targetHint.TextScaled = true

	targetList = Instance.new("ScrollingFrame")
	targetList.Name = "List"
	targetList.BackgroundTransparency = 1
	targetList.BorderSizePixel = 0
	targetList.Size = UDim2.new(1, -8, 1, -58)
	targetList.Position = UDim2.new(0, 4, 0, 54)
	targetList.CanvasSize = UDim2.new(0, 0, 0, 0)
	targetList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	targetList.ScrollBarThickness = 4
	targetList.Parent = targetPanel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = targetList
end

local function paintAnswers(enabled)
	answerEnabled = enabled
	for _, button in ipairs({ trueButton, falseButton }) do
		button.BackgroundTransparency = if enabled then 0.05 else 0.55
		button.TextTransparency = if enabled then 0 else 0.4
		button.AutoButtonColor = enabled
	end
end

local function makeQuestionPanel()
	questionPanel = frame(root, "Question", COLORS.Panel, 0.03)
	questionPanel.Size = UDim2.new(0.68, 0, 0.33, 0)
	questionPanel.Position = UDim2.new(0.16, 0, 0.65, 0)
	questionPanel.Visible = false
	corner(questionPanel, 14)
	stroke(questionPanel, COLORS.Gold, 1.2)
	
	positionPanel = frame(questionPanel, "PositionPanel", COLORS.Gold, 0.03)
	positionPanel.Size = UDim2.new(0.25, 0, 0.1, 0)
	positionPanel.Position = UDim2.new(0.375, 0, 0, -10)
	corner(positionPanel, 14)
	padding(positionPanel, 2)

	categoryLabel = label(questionPanel, "Category", "CATEGORY", 14, COLORS.Gold)
	categoryLabel.Size = UDim2.new(0.36, -12, 0, 20)
	categoryLabel.Position = UDim2.new(0, 12, 0, 8)
	categoryLabel.TextScaled = true

	positionLabel = label(positionPanel, "Position", "PLATFORM 0 / 25", 13, COLORS.Dark, "h1")
	positionLabel.Size = UDim2.new(1, 0, 0, 20)
	positionLabel.Position = UDim2.new(0, 0, 0, 0)
	positionLabel.TextXAlignment = Enum.TextXAlignment.Center
	positionLabel.TextScaled = true

	timerLabel = label(questionPanel, "Timer", "7.0", 22, COLORS.Gold, "h1")
	timerLabel.Size = UDim2.new(0.2, -12, 0, 24)
	timerLabel.Position = UDim2.new(0.8, 0, 0, 4)
	timerLabel.TextXAlignment = Enum.TextXAlignment.Right
	timerLabel.TextScaled = true

	local timerBack = frame(questionPanel, "TimerBack", COLORS.PanelLight, 0.05)
	timerBack.Size = UDim2.new(1, -24, 0, 5)
	timerBack.Position = UDim2.new(0, 12, 0, 31)
	corner(timerBack, 4)

	timerFill = frame(timerBack, "Fill", COLORS.Gold, 0)
	timerFill.Size = UDim2.fromScale(1, 1)
	corner(timerFill, 4)

	escapeLabel = label(
		questionPanel,
		"Escape",
		"ESCAPE NOW: next landing must be a safe platform",
		13,
		COLORS.Orange
	)
	escapeLabel.Size = UDim2.new(1, -24, 0, 18)
	escapeLabel.Position = UDim2.new(0, 12, 0, 40)
	escapeLabel.TextXAlignment = Enum.TextXAlignment.Center
	escapeLabel.TextScaled = true
	escapeLabel.Visible = false

	statementLabel = label(questionPanel, "Statement", "", 24, COLORS.Text)
	statementLabel.Size = UDim2.new(1, -32, 0.48, 0)
	statementLabel.Position = UDim2.new(0, 16, 0.24, 0)
	statementLabel.TextXAlignment = Enum.TextXAlignment.Center
	statementLabel.TextYAlignment = Enum.TextYAlignment.Center
	statementLabel.TextWrapped = true
	statementLabel.TextScaled = true

	answerRow = frame(questionPanel, "Answers", COLORS.Panel, 1)
	answerRow.BackgroundTransparency = 1
	answerRow.Size = UDim2.new(1, -24, 0.24, 0)
	answerRow.Position = UDim2.new(0, 12, 0.73, 0)

	trueButton = textButton(answerRow, "True", "TRUE", COLORS.Green)
	trueButton.Size = UDim2.new(0.49, 0, 1, 0)
	trueButton.Position = UDim2.new(0, 0, 0, 0)

	falseButton = textButton(answerRow, "False", "FALSE", COLORS.Red)
	falseButton.Size = UDim2.new(0.49, 0, 1, 0)
	falseButton.Position = UDim2.new(0.51, 0, 0, 0)

	trueButton.Activated:Connect(function()
		if answerEnabled and not submitted then
			submitted = true
			paintAnswers(false)
			if answerHandler then
				answerHandler(true)
			end
		end
	end)

	falseButton.Activated:Connect(function()
		if answerEnabled and not submitted then
			submitted = true
			paintAnswers(false)
			if answerHandler then
				answerHandler(false)
			end
		end
	end)
end

local function makeOverlays()
	startOverlay = frame(root, "StartOverlay", COLORS.Dark, 0.08)
	startOverlay.Size = UDim2.fromScale(1, 1)
	startOverlay.Position = UDim2.fromScale(0, 0)
	startOverlay.Visible = true

	local startTitle = label(startOverlay, "StartTitle", "RANKED RACE", 52, COLORS.Gold)
	startTitle.Size = UDim2.new(1, 0, 0.16, 0)
	startTitle.Position = UDim2.new(0, 0, 0.36, 0)
	startTitle.TextXAlignment = Enum.TextXAlignment.Center
	startTitle.TextScaled = true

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

	feedbackPanel = frame(root, "Feedback", COLORS.Panel, 0.03)
	feedbackPanel.Size = UDim2.new(0.36, 0, 0.15, 0)
	feedbackPanel.Position = UDim2.new(0.32, 0, 0.43, 0)
	feedbackPanel.Visible = false
	corner(feedbackPanel, 12)
	stroke(feedbackPanel, COLORS.Gold, 1)

	feedbackTitle = label(feedbackPanel, "Title", "", 26, COLORS.Text)
	feedbackTitle.Size = UDim2.new(1, -20, 0.58, 0)
	feedbackTitle.Position = UDim2.new(0, 10, 0, 4)
	feedbackTitle.TextXAlignment = Enum.TextXAlignment.Center
	feedbackTitle.TextScaled = true

	feedbackSub = label(feedbackPanel, "Sub", "", 13, COLORS.Muted)
	feedbackSub.Size = UDim2.new(1, -20, 0.36, 0)
	feedbackSub.Position = UDim2.new(0, 10, 0.6, 0)
	feedbackSub.TextXAlignment = Enum.TextXAlignment.Center
	feedbackSub.TextScaled = true

	eliminatedOverlay = frame(root, "Eliminated", COLORS.Dark, 0.06)
	eliminatedOverlay.Size = UDim2.fromScale(1, 1)
	eliminatedOverlay.Position = UDim2.fromScale(0, 0)
	eliminatedOverlay.Visible = false

	local eliminatedTitle = label(eliminatedOverlay, "Title", "ELIMINATED", 58, COLORS.Red)
	eliminatedTitle.Size = UDim2.new(1, 0, 0.16, 0)
	eliminatedTitle.Position = UDim2.new(0, 0, 0.38, 0)
	eliminatedTitle.TextXAlignment = Enum.TextXAlignment.Center
	eliminatedTitle.TextScaled = true

	eliminatedReason = label(eliminatedOverlay, "Reason", "Returning to lobby...", 18, COLORS.Muted)
	eliminatedReason.Size = UDim2.new(1, 0, 0.08, 0)
	eliminatedReason.Position = UDim2.new(0, 0, 0.54, 0)
	eliminatedReason.TextXAlignment = Enum.TextXAlignment.Center
	eliminatedReason.TextScaled = true
end

local function makeResults()
	resultsPanel = frame(root, "Results", COLORS.Panel, 0.03)
	resultsPanel.Size = UDim2.new(0.52, 0, 0.68, 0)
	resultsPanel.Position = UDim2.new(0.24, 0, 0.16, 0)
	resultsPanel.Visible = false
	corner(resultsPanel, 16)
	stroke(resultsPanel, COLORS.Gold, 1.5)

	resultsTitle = label(resultsPanel, "Title", "RACE RESULTS", 30, COLORS.Gold)
	resultsTitle.Size = UDim2.new(1, -24, 0, 38)
	resultsTitle.Position = UDim2.new(0, 12, 0, 8)
	resultsTitle.TextXAlignment = Enum.TextXAlignment.Center
	resultsTitle.TextScaled = true

	resultsWinner = label(resultsPanel, "Winner", "", 18, COLORS.Text)
	resultsWinner.Size = UDim2.new(1, -24, 0, 32)
	resultsWinner.Position = UDim2.new(0, 12, 0, 44)
	resultsWinner.TextXAlignment = Enum.TextXAlignment.Center
	resultsWinner.TextScaled = true

	resultsList = Instance.new("ScrollingFrame")
	resultsList.Name = "List"
	resultsList.BackgroundTransparency = 1
	resultsList.BorderSizePixel = 0
	resultsList.Position = UDim2.new(0, 12, 0, 82)
	resultsList.Size = UDim2.new(1, -24, 1, -126)
	resultsList.CanvasSize = UDim2.new(0, 0, 0, 0)
	resultsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	resultsList.ScrollBarThickness = 5
	resultsList.Parent = resultsPanel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = resultsList

	resultsCountdown = label(resultsPanel, "Countdown", "Returning in 6", 13, COLORS.Muted)
	resultsCountdown.Size = UDim2.new(1, -24, 0, 22)
	resultsCountdown.Position = UDim2.new(0, 12, 1, -28)
	resultsCountdown.TextXAlignment = Enum.TextXAlignment.Center
	resultsCountdown.TextScaled = true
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
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 50
	screenGui.Parent = playerGui

	root = frame(screenGui, "Root", COLORS.Panel, 1)
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false

	makeTopBar()
	makeTrack()
	makeRacePanel()
	makePowerups()
	makeTargetPanel()
	makeQuestionPanel()
	makeOverlays()
	makeResults()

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

		if latestGlobalCooldownEndsAt > 0 then
			local remaining = math.max(0, latestGlobalCooldownEndsAt - workspace:GetServerTimeNow())
			if remaining > 0 then
				globalCooldownLabel.Text = `Global cooldown: {math.ceil(remaining)}s`
				globalCooldownLabel.TextColor3 = COLORS.Orange
			else
				latestGlobalCooldownEndsAt = 0
				globalCooldownLabel.TextColor3 = COLORS.Muted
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

function RankedRaceUIController.SetAnswerHandler(handler)
	answerHandler = handler
end

function RankedRaceUIController.SetPowerupHandler(handler)
	powerupHandler = handler
end

function RankedRaceUIController.SetTargetHandler(handler)
	targetHandler = handler
end

function RankedRaceUIController.ShowStarting(payload)
	build()
	root.Visible = true
	startOverlay.Visible = true
	eliminatedOverlay.Visible = false
	resultsPanel.Visible = false
	questionPanel.Visible = false
	questionVisible = false
	targetPanel.Visible = false
	phaseLabel.Text = "GET READY"
	phaseLabel.TextColor3 = COLORS.Gold
	if payload and payload.finishPosition then
		peakLabel.Text = `Answer TRUE or FALSE. First to {payload.finishPosition} wins.`
	end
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
	globalLabel.Text = `PEAK {payload.globalPeak or 0} / {payload.finishPosition or 25}`
	thresholdLabel.Text = `CRUMBLE BELOW {payload.destructionThreshold or 0}`

	if payload.phase == "STARTING" then
		phaseLabel.Text = "GET READY"
		phaseLabel.TextColor3 = COLORS.Gold
	elseif payload.phase == "RUNNING" then
		phaseLabel.Text = "LIVE"
		phaseLabel.TextColor3 = COLORS.Green
	elseif payload.phase == "RESULTS" then
		phaseLabel.Text = "FINISHED"
		phaseLabel.TextColor3 = COLORS.Gold
	end

	local platforms = payload.platforms or {}
	for index, state in ipairs(platforms) do
		local segment = segments[index]
		if segment then
			if state == "Intact" then
				segment.BackgroundColor3 = COLORS.Green
			elseif state == "Unstable" then
				segment.BackgroundColor3 = COLORS.Orange
			elseif state == "Crumbled" then
				segment.BackgroundColor3 = COLORS.Dark
			end
		end
	end

	if markerLayer then
		for _, child in ipairs(markerLayer:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local trackLength = payload.finishPosition or 25
		for index, player in ipairs(payload.players or {}) do
			local marker = frame(markerLayer, `Player_{player.userId}`, COLORS.Blue, 0)
			marker.Size = UDim2.fromOffset(20, 20)
			marker.AnchorPoint = Vector2.new(0.5, 0.5)
			local ratio = math.clamp((player.position or 0) / trackLength, 0, 1)
			local row = (index - 1) % 3
			marker.Position = UDim2.new(ratio, 0, 0.2 + row * 0.28, 0)
			corner(marker, 10)

			local isLocal = player.userId == localPlayer.UserId
			if player.isWinner then
				marker.BackgroundColor3 = COLORS.Gold
			elseif isLocal then
				marker.BackgroundColor3 = COLORS.Blue
			elseif player.status == "Eliminated" or player.status == "Disconnected" then
				marker.BackgroundColor3 = COLORS.Red
			else
				marker.BackgroundColor3 = COLORS.PanelLight
			end

			local initials = label(marker, "Initial", string.sub(player.name or "?", 1, 1), 10, COLORS.Text)
			initials.Size = UDim2.fromScale(1, 1)
			initials.TextXAlignment = Enum.TextXAlignment.Center
			initials.TextScaled = true

			if isLocal then
				local outline = Instance.new("UIStroke")
				outline.Color = COLORS.Text
				outline.Thickness = 2
				outline.Parent = marker
			end
		end
	end

	rebuildRacers(payload.players or {})
end

function RankedRaceUIController.ShowQuestion(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	root.Visible = true
	startOverlay.Visible = false
	eliminatedOverlay.Visible = false
	questionPanel.Visible = true
	questionVisible = true
	submitted = false

	currentExpiresAt = payload.expiresAt or 0
	currentDuration = math.max(payload.duration or 1, 0.1)

	categoryLabel.Text = string.upper(payload.category or "TRUE OR FALSE")
	positionLabel.Text = `POSITION {payload.position or 0} / 25`
	statementLabel.Text = payload.statement or ""
	timerLabel.Text = formatSeconds(currentDuration)
	timerFill.Size = UDim2.fromScale(1, 1)
	escapeLabel.Visible = payload.escapeRequired == true

	local modifiers = payload.modifiers or {}
	if #modifiers > 0 then
		local total = 0
		for _, modifier in ipairs(modifiers) do
			total += modifier.modifier or 0
		end
		categoryLabel.Text = string.format("%s  ·  MODIFIER %+d", categoryLabel.Text, total)
	end

	paintAnswers(true)
	closeTargetPanel()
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

	feedbackToken += 1
	local token = feedbackToken

	feedbackPanel.Visible = true
	feedbackPanel.BackgroundTransparency = 0.03
	feedbackTitle.TextTransparency = 0
	feedbackSub.TextTransparency = 0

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
		TweenService:Create(feedbackPanel, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(feedbackTitle, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		local tween = TweenService:Create(feedbackSub, TweenInfo.new(0.25), { TextTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		if token == feedbackToken then
			feedbackPanel.Visible = false
		end
	end)
end

function RankedRaceUIController.SetPowerupState(payload)
	build()
	if type(payload) ~= "table" then
		return
	end

	selfCount.Text = tostring(payload.selfBuff or 0)
	targetCount.Text = tostring(payload.targetedDebuff or 0)
	globalCount.Text = string.format("%d/%d", payload.globalCharges or 0, payload.globalMaxCharges or 3)
	latestTargets = payload.targets or {}
	latestGlobalCooldownEndsAt = payload.globalCooldownEndsAt or 0

	local globalRemaining = payload.globalCooldownRemaining or 0
	if globalRemaining > 0 then
		globalCooldownLabel.Text = `Global cooldown: {math.ceil(globalRemaining)}s`
		globalCooldownLabel.TextColor3 = COLORS.Orange
	else
		globalCooldownLabel.Text = string.format(
			"Global shared: %d / %d",
			payload.globalCharges or 0,
			payload.globalMaxCharges or 3
		)
		globalCooldownLabel.TextColor3 = COLORS.Muted
	end

	if targetPanel.Visible then
		rebuildTargets(latestTargets)
	end
end

function RankedRaceUIController.ShowEliminated(payload)
	build()
	questionPanel.Visible = false
	questionVisible = false
	feedbackPanel.Visible = false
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
	questionPanel.Visible = false
	questionVisible = false
	feedbackPanel.Visible = false
	closeTargetPanel()
	resultsPanel.Visible = true
	resultsVisible = true
	resultsDeadline = payload.resultsDeadline or 0

	if payload.winnerUserId then
		local winnerName = "Unknown"
		for _, entry in ipairs(payload.rankings or {}) do
			if entry.userId == payload.winnerUserId then
				winnerName = entry.name
				break
			end
		end
		local reason = if payload.endReason == "LAST_PLAYER_STANDING"
			then "Last player standing"
			else "First to finish"
		resultsTitle.Text = "RACE COMPLETE"
		resultsWinner.Text = `WINNER: {winnerName}  ·  {reason}`
		resultsWinner.TextColor3 = COLORS.Gold
	else
		resultsTitle.Text = "NO WINNER"
		resultsWinner.Text = "Every racer was eliminated or disconnected."
		resultsWinner.TextColor3 = COLORS.Red
	end

	for _, child in ipairs(resultsList:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	for _, entry in ipairs(payload.rankings or {}) do
		local row = frame(resultsList, `Result_{entry.rank}`, COLORS.PanelLight, 0.12)
		row.Size = UDim2.new(1, -8, 0, 46)
		row.LayoutOrder = entry.rank
		corner(row, 8)

		local color = COLORS.Text
		if entry.isWinner then
			color = COLORS.Gold
		elseif entry.status == "Eliminated" then
			color = COLORS.Red
		end

		local rank = label(row, "Rank", `#{entry.rank}`, 16, color)
		rank.Size = UDim2.new(0.12, 0, 1, 0)
		rank.Position = UDim2.new(0, 8, 0, 0)
		rank.TextXAlignment = Enum.TextXAlignment.Center

		local name = label(row, "Name", entry.name, 15, color)
		name.Size = UDim2.new(0.55, -8, 1, 0)
		name.Position = UDim2.new(0.14, 0, 0, 0)
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local info = label(
			row,
			"Info",
			string.format("%d/25 · %d correct", entry.position or 0, entry.correctAnswers or 0),
			13,
			COLORS.Muted
		)
		info.Size = UDim2.new(0.3, -8, 1, 0)
		info.Position = UDim2.new(0.7, 0, 0, 0)
		info.TextXAlignment = Enum.TextXAlignment.Right
		info.TextScaled = true
	end
end

function RankedRaceUIController.ShowToast(payload)
	if not built or type(payload) ~= "table" then
		return
	end
	if payload.kind == "PowerupRejected" then
		feedbackToken += 1
		local token = feedbackToken
		feedbackPanel.Visible = true
		feedbackTitle.Text = "POWER-UP REJECTED"
		feedbackTitle.TextColor3 = COLORS.Red
		feedbackSub.Text = tostring(payload.reason or "Unavailable")
		task.delay(1.6, function()
			if token == feedbackToken then
				feedbackPanel.Visible = false
			end
		end)
	elseif payload.kind == "PowerupUsed" or payload.kind == "PowerupEarned" then
		feedbackToken += 1
		local token = feedbackToken
		feedbackPanel.Visible = true
		feedbackTitle.Text = if payload.kind == "PowerupEarned" then "POWER-UP EARNED" else "POWER-UP"
		feedbackTitle.TextColor3 = COLORS.Gold
		feedbackSub.Text = payload.message or ""
		task.delay(1.6, function()
			if token == feedbackToken then
				feedbackPanel.Visible = false
			end
		end)
	elseif payload.kind == "PlatformWarning" then
		-- The track itself is the warning; the progress bar updates immediately.
		peakLabel.Text = `Warning: platforms below {payload.threshold or 0} are unstable`
	elseif payload.kind == "PlatformCrumbled" then
		peakLabel.Text = `Platform {payload.position or 0} crumbled`
	elseif payload.kind == "GlobalCooldownReset" then
		peakLabel.Text = tostring(payload.message or "")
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
	feedbackPanel.Visible = false
	questionPanel.Visible = false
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
