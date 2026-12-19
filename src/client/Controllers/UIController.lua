--[[
	UIController
	Builds and owns the gameplay interface in code (no hand-placed GUIs needed):
	gameplay HUD, answer buttons, feedback toast, elimination overlay and the
	post-match results screen (SDD §10). Lobby/mode-panel UI lives in the
	Lobby controllers (Lobby & Mode Selection SDD v1.0).

	The countdown is always derived from the server deadline using
	workspace:GetServerTimeNow(), never from a client-side tick stream.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinishStickers = require(ReplicatedStorage.Shared.FinishStickers)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local UIController = {}

local COLORS = {
	Background = Color3.fromRGB(14, 16, 22),
	Panel = Color3.fromRGB(26, 29, 38),
	PanelLight = Color3.fromRGB(38, 42, 54),
	Stroke = Color3.fromRGB(72, 80, 98),
	Text = Color3.fromRGB(244, 246, 250),
	Muted = Color3.fromRGB(160, 168, 184),
	True = Color3.fromRGB(38, 160, 92),
	False = Color3.fromRGB(198, 62, 62),
	Correct = Color3.fromRGB(86, 220, 140),
	Wrong = Color3.fromRGB(255, 108, 108),
	Gold = Color3.fromRGB(240, 196, 84),
	Timer = Color3.fromRGB(120, 200, 255),
	TimerLow = Color3.fromRGB(255, 96, 96),
}

local FONT = Enum.Font.Gotham
local FONT_BOLD = Enum.Font.GothamBold
local FONT_BLACK = Enum.Font.GothamBlack

-- ---------------------------------------------------------------------------
-- Build helpers
-- ---------------------------------------------------------------------------

local function corner(instance, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = instance
	return c
end

local function stroke(instance, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or COLORS.Stroke
	s.Thickness = thickness or 1.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = instance
	return s
end

local function padding(instance, amount)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, amount)
	p.PaddingBottom = UDim.new(0, amount)
	p.PaddingLeft = UDim.new(0, amount)
	p.PaddingRight = UDim.new(0, amount)
	p.Parent = instance
	return p
end

local function frame(parent, name, color, transparency)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color or COLORS.Panel
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function label(parent, name, text, font, textSize, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = font or FONT
	l.Text = text or ""
	l.TextColor3 = color or COLORS.Text
	l.TextSize = textSize or 16
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Parent = parent
	return l
end

local function addTextConstraint(instance, minSize, maxSize)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize or 12
	c.MaxTextSize = maxSize or 48
	c.Parent = instance
end

local function addSizeConstraint(instance, minSize, maxSize)
	local c = Instance.new("UISizeConstraint")
	c.MinSize = minSize
	c.MaxSize = maxSize
	c.Parent = instance
	return c
end

-- ---------------------------------------------------------------------------
-- Root
-- ---------------------------------------------------------------------------

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TrueOrFalseUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 20
screenGui.Parent = playerGui

-- ---------------------------------------------------------------------------
-- Gameplay HUD
-- ---------------------------------------------------------------------------

local hud = frame(screenGui, "Hud", COLORS.Background, 1)
hud.Size = UDim2.fromScale(1, 1)
hud.Visible = false

local topBar = frame(hud, "TopBar", COLORS.Panel, 0.15)
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.Position = UDim2.new(0.5, 0, 0, 14)
topBar.Size = UDim2.new(0.92, 0, 0, 62)
addSizeConstraint(topBar, Vector2.new(260, 52), Vector2.new(920, 62))
corner(topBar, 14)
stroke(topBar, COLORS.Stroke, 1)

local roundLabel = label(topBar, "Round", "ROUND 1", FONT_BOLD, 22, COLORS.Text)
roundLabel.Size = UDim2.new(0.6, -20, 1, 0)
roundLabel.Position = UDim2.new(0, 16, 0, 0)
roundLabel.TextXAlignment = Enum.TextXAlignment.Left

local timerLabel = label(topBar, "Timer", "--", FONT_BLACK, 26, COLORS.Timer)
timerLabel.Size = UDim2.new(0.4, -20, 1, 0)
timerLabel.Position = UDim2.new(0.6, 4, 0, 0)
timerLabel.TextXAlignment = Enum.TextXAlignment.Right

local timerTrack = frame(topBar, "TimerTrack", Color3.fromRGB(48, 52, 64), 0.2)
timerTrack.AnchorPoint = Vector2.new(0.5, 1)
timerTrack.Position = UDim2.new(0.5, 0, 1, -4)
timerTrack.Size = UDim2.new(1, -28, 0, 4)
corner(timerTrack, 2)

local timerFill = frame(timerTrack, "Fill", COLORS.Timer, 0)
timerFill.Size = UDim2.fromScale(1, 1)
corner(timerFill, 2)

local questionCard = frame(hud, "QuestionCard", COLORS.Panel, 0.06)
questionCard.AnchorPoint = Vector2.new(0.5, 0.5)
questionCard.Position = UDim2.new(0.5, 0, 0.36, 0)
questionCard.Size = UDim2.new(0.92, 0, 0.3, 0)
addSizeConstraint(questionCard, Vector2.new(280, 150), Vector2.new(900, 320))
corner(questionCard, 18)
stroke(questionCard, COLORS.Stroke, 1.5)
padding(questionCard, 18)

local counterLabel = label(questionCard, "Counter", "Question 1 / 4", FONT, 16, COLORS.Muted)
counterLabel.Size = UDim2.new(1, 0, 0, 22)
counterLabel.Position = UDim2.new(0, 0, 0, 0)

local categoryLabel = label(questionCard, "Category", "", FONT_BOLD, 13, COLORS.Timer)
categoryLabel.Size = UDim2.new(1, 0, 0, 20)
categoryLabel.Position = UDim2.new(0, 0, 0, 24)

local statementLabel = label(questionCard, "Statement", "", FONT_BOLD, 30, COLORS.Text)
statementLabel.Size = UDim2.new(1, 0, 1, -68)
statementLabel.Position = UDim2.new(0, 0, 0, 52)
statementLabel.TextWrapped = true
statementLabel.TextScaled = true
addTextConstraint(statementLabel, 16, 36)

local instructionLabel = label(questionCard, "Instruction", "Answer TRUE or FALSE", FONT, 14, COLORS.Muted)
instructionLabel.Size = UDim2.new(1, 0, 0, 18)
instructionLabel.AnchorPoint = Vector2.new(0.5, 1)
instructionLabel.Position = UDim2.new(0.5, 0, 1, 0)

local answerRow = frame(hud, "AnswerRow", COLORS.Background, 1)
answerRow.AnchorPoint = Vector2.new(0.5, 0.5)
answerRow.Position = UDim2.new(0.5, 0, 0.66, 0)
answerRow.Size = UDim2.new(0.92, 0, 0.14, 0)
addSizeConstraint(answerRow, Vector2.new(280, 60), Vector2.new(900, 110))

local answerLayout = Instance.new("UIListLayout")
answerLayout.FillDirection = Enum.FillDirection.Horizontal
answerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
answerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
answerLayout.Padding = UDim.new(0, 16)
answerLayout.Parent = answerRow

local function makeAnswerButton(name, text, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = UDim2.new(0.46, 0, 1, 0)
	button.BackgroundColor3 = color
	button.AutoButtonColor = false
	button.Font = FONT_BLACK
	button.Text = text
	button.TextColor3 = COLORS.Text
	button.TextScaled = true
	button.BorderSizePixel = 0
	button.Parent = answerRow
	corner(button, 16)
	addTextConstraint(button, 18, 44)
	local buttonStroke = stroke(button, Color3.fromRGB(255, 255, 255), 2)
	buttonStroke.Transparency = 0.75
	return button
end

local trueButton = makeAnswerButton("TrueButton", "TRUE", COLORS.True)
local falseButton = makeAnswerButton("FalseButton", "FALSE", COLORS.False)

local statsBar = frame(hud, "StatsBar", COLORS.Panel, 0.15)
statsBar.AnchorPoint = Vector2.new(0.5, 1)
statsBar.Position = UDim2.new(0.5, 0, 1, -14)
statsBar.Size = UDim2.new(0.92, 0, 0, 58)
addSizeConstraint(statsBar, Vector2.new(260, 52), Vector2.new(920, 58))
corner(statsBar, 14)
stroke(statsBar, COLORS.Stroke, 1)

local statsLayout = Instance.new("UIListLayout")
statsLayout.FillDirection = Enum.FillDirection.Horizontal
statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
statsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
statsLayout.Padding = UDim.new(0, 8)
statsLayout.Parent = statsBar

local function makeStat(name, caption, initial, color)
	local container = frame(statsBar, name, COLORS.PanelLight, 0.35)
	container.Size = UDim2.new(0.3, 0, 0.72, 0)
	addSizeConstraint(container, Vector2.new(80, 40), Vector2.new(260, 44))
	corner(container, 10)

	local captionLabel = label(container, "Caption", caption, FONT_BOLD, 11, COLORS.Muted)
	captionLabel.Size = UDim2.new(1, 0, 0.36, 0)
	captionLabel.Position = UDim2.new(0, 0, 0, 2)

	local valueLabel = label(container, "Value", initial, FONT_BOLD, 18, color or COLORS.Text)
	valueLabel.Size = UDim2.new(1, 0, 0.6, 0)
	valueLabel.Position = UDim2.new(0, 0, 0.38, 0)

	return valueLabel
end

local healthValue = makeStat("HealthStat", "HEALTH", "♥ ♥ ♥", COLORS.Wrong)
local scoreValue = makeStat("ScoreStat", "SCORE", "0", COLORS.Text)
local streakValue = makeStat("StreakStat", "STREAK", "0  (1.0x)", COLORS.Gold)

local feedback = frame(hud, "Feedback", COLORS.Panel, 0.08)
feedback.AnchorPoint = Vector2.new(0.5, 0.5)
feedback.Position = UDim2.new(0.5, 0, 0.49, 0)
feedback.Size = UDim2.new(0.7, 0, 0, 50)
addSizeConstraint(feedback, Vector2.new(200, 44), Vector2.new(600, 50))
feedback.Visible = false
corner(feedback, 12)
stroke(feedback, COLORS.Stroke, 1)
local feedbackLabel = label(feedback, "Text", "", FONT_BOLD, 18, COLORS.Text)
feedbackLabel.Size = UDim2.fromScale(1, 1)
feedbackLabel.TextScaled = true
addTextConstraint(feedbackLabel, 12, 20)
padding(feedback, 8)

-- ---------------------------------------------------------------------------
-- Damage flash
-- ---------------------------------------------------------------------------

local damageFlash = frame(screenGui, "DamageFlash", COLORS.Wrong, 1)
damageFlash.Size = UDim2.fromScale(1, 1)
damageFlash.ZIndex = 5
damageFlash.Visible = false

-- ---------------------------------------------------------------------------
-- Lobby & mode panel (Lobby & Mode Selection SDD v1.0 §5)
-- ---------------------------------------------------------------------------

local lobbyReadyHandler = nil
local lobbyPanelMode = nil
local lobbyReady = false
local lobbyActEnabled = false

-- The overlay is fully transparent and the panel is a compact READY card on
-- the right edge so players can keep walking around the lobby while it is
-- open. Queue counts, state and countdown already live on the floating mode
-- sign above each platform, so this panel only carries the action.
local lobbyOverlay = frame(screenGui, "Lobby", COLORS.Background, 1)
lobbyOverlay.Size = UDim2.fromScale(1, 1)

local lobbyAccent = frame(lobbyOverlay, "Accent", COLORS.Panel, 0.04)
lobbyAccent.AnchorPoint = Vector2.new(1, 0.5)
lobbyAccent.Position = UDim2.new(0.98, 0, 0.5, 0)
lobbyAccent.Size = UDim2.new(0, 232, 0, 136)
addSizeConstraint(lobbyAccent, Vector2.new(190, 120), Vector2.new(260, 160))
corner(lobbyAccent, 16)
stroke(lobbyAccent, COLORS.Stroke, 1.5)
padding(lobbyAccent, 12)

local lobbyContent = frame(lobbyAccent, "Content", COLORS.Panel, 1)
lobbyContent.Size = UDim2.fromScale(1, 1)

local lobbyLayout = Instance.new("UIListLayout")
lobbyLayout.FillDirection = Enum.FillDirection.Vertical
lobbyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
lobbyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
lobbyLayout.Padding = UDim.new(0, 8)
lobbyLayout.Parent = lobbyContent

local lobbyReadyButton = Instance.new("TextButton")
lobbyReadyButton.Name = "Ready"
lobbyReadyButton.Size = UDim2.new(1, -4, 0, 66)
lobbyReadyButton.BackgroundColor3 = COLORS.True
lobbyReadyButton.BackgroundTransparency = 0.55
lobbyReadyButton.AutoButtonColor = false
lobbyReadyButton.Font = FONT_BLACK
lobbyReadyButton.Text = "STEP ON A PLATFORM"
lobbyReadyButton.TextColor3 = COLORS.Text
lobbyReadyButton.TextScaled = true
lobbyReadyButton.BorderSizePixel = 0
lobbyReadyButton.Parent = lobbyContent
corner(lobbyReadyButton, 12)
addTextConstraint(lobbyReadyButton, 11, 24)

-- Only shown when the server rejects an action (e.g. already queued in
-- another mode). Stays hidden the rest of the time.
local lobbyReason = label(lobbyContent, "Reason", "", FONT, 11, COLORS.Wrong)
lobbyReason.Size = UDim2.new(1, -4, 0, 34)
lobbyReason.TextWrapped = true
lobbyReason.TextScaled = true
lobbyReason.Visible = false
addTextConstraint(lobbyReason, 8, 13)

lobbyReadyButton.Activated:Connect(function()
	if not lobbyActEnabled or not lobbyPanelMode then
		return
	end
	if lobbyReadyHandler then
		lobbyReadyHandler(lobbyPanelMode, not lobbyReady)
	end
end)

local lobbyToggle = Instance.new("TextButton")
lobbyToggle.Name = "LobbyToggle"
lobbyToggle.Size = UDim2.new(0, 104, 0, 34)
lobbyToggle.Position = UDim2.new(0, 16, 0, 16)
lobbyToggle.BackgroundColor3 = COLORS.Panel
lobbyToggle.BackgroundTransparency = 0.12
lobbyToggle.AutoButtonColor = false
lobbyToggle.Font = FONT_BOLD
lobbyToggle.Text = "HIDE MENU"
lobbyToggle.TextColor3 = COLORS.Text
lobbyToggle.TextSize = 12
lobbyToggle.BorderSizePixel = 0
lobbyToggle.ZIndex = 10
lobbyToggle.Parent = screenGui
corner(lobbyToggle, 10)
stroke(lobbyToggle, COLORS.Stroke, 1)

lobbyToggle.Activated:Connect(function()
	lobbyAccent.Visible = not lobbyAccent.Visible
	lobbyToggle.Text = if lobbyAccent.Visible then "HIDE MENU" else "SHOW MENU"
end)

-- ---------------------------------------------------------------------------
-- Eliminated overlay
-- ---------------------------------------------------------------------------

local eliminatedOverlay = frame(screenGui, "Eliminated", COLORS.Background, 0.25)
eliminatedOverlay.Size = UDim2.fromScale(1, 1)
eliminatedOverlay.Visible = false

local eliminatedPanel = frame(eliminatedOverlay, "Panel", COLORS.Panel, 0.05)
eliminatedPanel.AnchorPoint = Vector2.new(0.5, 0.5)
eliminatedPanel.Position = UDim2.fromScale(0.5, 0.5)
eliminatedPanel.Size = UDim2.new(0.8, 0, 0, 236)
addSizeConstraint(eliminatedPanel, Vector2.new(260, 210), Vector2.new(560, 236))
corner(eliminatedPanel, 18)
stroke(eliminatedPanel, COLORS.Wrong, 2)

local eliminatedTitle = label(eliminatedPanel, "Title", "ELIMINATED", FONT_BLACK, 40, COLORS.Wrong)
eliminatedTitle.Size = UDim2.new(1, -32, 0, 56)
eliminatedTitle.Position = UDim2.new(0, 16, 0, 22)
eliminatedTitle.TextScaled = true
addTextConstraint(eliminatedTitle, 24, 44)

local eliminatedText = label(eliminatedPanel, "Text", "You'll still appear in the final results.", FONT, 16, COLORS.Muted)
eliminatedText.Size = UDim2.new(1, -32, 0, 40)
eliminatedText.Position = UDim2.new(0, 16, 0, 82)
eliminatedText.TextWrapped = true
eliminatedText.TextScaled = true
addTextConstraint(eliminatedText, 11, 18)

local eliminatedDismiss = Instance.new("TextButton")
eliminatedDismiss.Name = "Dismiss"
eliminatedDismiss.Size = UDim2.new(0, 200, 0, 38)
eliminatedDismiss.AnchorPoint = Vector2.new(0.5, 0)
eliminatedDismiss.Position = UDim2.new(0.5, 0, 0, 148)
eliminatedDismiss.BackgroundColor3 = COLORS.PanelLight
eliminatedDismiss.AutoButtonColor = false
eliminatedDismiss.Font = FONT_BOLD
eliminatedDismiss.Text = "BACK TO LOBBY"
eliminatedDismiss.TextColor3 = COLORS.Text
eliminatedDismiss.TextSize = 14
eliminatedDismiss.BorderSizePixel = 0
eliminatedDismiss.Parent = eliminatedPanel
corner(eliminatedDismiss, 10)
stroke(eliminatedDismiss, COLORS.Stroke, 1)

eliminatedDismiss.Activated:Connect(function()
	eliminatedOverlay.Visible = false
end)

-- ---------------------------------------------------------------------------
-- Results overlay
-- ---------------------------------------------------------------------------

local resultsOverlay = frame(screenGui, "Results", COLORS.Background, 0.05)
resultsOverlay.Size = UDim2.fromScale(1, 1)
resultsOverlay.Visible = false

local resultsPanel = frame(resultsOverlay, "Panel", COLORS.Panel, 0.02)
resultsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
resultsPanel.Position = UDim2.fromScale(0.5, 0.5)
resultsPanel.Size = UDim2.new(0.94, 0, 0.92, 0)
addSizeConstraint(resultsPanel, Vector2.new(280, 360), Vector2.new(780, 660))
corner(resultsPanel, 20)
stroke(resultsPanel, COLORS.Stroke, 1.5)
padding(resultsPanel, 18)

-- Finish sticker (winner / survived / eliminated) on the left of the header.
local RESULTS_STICKER_WIDTH = 132
local RESULTS_HEADER_HEIGHT = 96

local resultsSticker = Instance.new("ImageLabel")
resultsSticker.Name = "FinishSticker"
resultsSticker.BackgroundTransparency = 1
resultsSticker.Position = UDim2.new(0, 0, 0, 0)
resultsSticker.Size = UDim2.new(0, RESULTS_STICKER_WIDTH, 0, RESULTS_HEADER_HEIGHT)
resultsSticker.ScaleType = Enum.ScaleType.Fit
resultsSticker.Image = FinishStickers.Get("Winner").image
resultsSticker.Parent = resultsPanel

local resultsStickerScale = Instance.new("UIScale")
resultsStickerScale.Parent = resultsSticker
FinishStickers.Preload()

local RESULTS_TEXT_X = RESULTS_STICKER_WIDTH + 14

local resultsTitle = label(resultsPanel, "Title", "MATCH RESULTS", FONT_BLACK, 34, COLORS.Text)
resultsTitle.Size = UDim2.new(1, -RESULTS_TEXT_X, 0, 40)
resultsTitle.Position = UDim2.new(0, RESULTS_TEXT_X, 0, 2)
resultsTitle.TextXAlignment = Enum.TextXAlignment.Left
resultsTitle.TextScaled = true
addTextConstraint(resultsTitle, 18, 36)

local resultsMessage = label(resultsPanel, "Message", "", FONT_BOLD, 16, COLORS.Text)
resultsMessage.Size = UDim2.new(1, -RESULTS_TEXT_X, 0, 22)
resultsMessage.Position = UDim2.new(0, RESULTS_TEXT_X, 0, 44)
resultsMessage.TextXAlignment = Enum.TextXAlignment.Left
resultsMessage.TextScaled = true
addTextConstraint(resultsMessage, 11, 17)

local resultsSubtitle = label(resultsPanel, "Subtitle", "", FONT_BOLD, 18, COLORS.Gold)
resultsSubtitle.Size = UDim2.new(1, -RESULTS_TEXT_X, 0, 22)
resultsSubtitle.Position = UDim2.new(0, RESULTS_TEXT_X, 0, 70)
resultsSubtitle.TextXAlignment = Enum.TextXAlignment.Left
resultsSubtitle.TextScaled = true
addTextConstraint(resultsSubtitle, 11, 18)

local resultsList = Instance.new("ScrollingFrame")
resultsList.Name = "Rankings"
resultsList.BackgroundTransparency = 1
resultsList.BorderSizePixel = 0
resultsList.Position = UDim2.new(0, 0, 0, RESULTS_HEADER_HEIGHT + 10)
resultsList.Size = UDim2.new(1, 0, 1, -(RESULTS_HEADER_HEIGHT + 10 + 114))
resultsList.CanvasSize = UDim2.new(0, 0, 0, 0)
resultsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
resultsList.ScrollBarThickness = 6
resultsList.ScrollBarImageColor3 = COLORS.Stroke
resultsList.Parent = resultsPanel

local resultsListLayout = Instance.new("UIListLayout")
resultsListLayout.Padding = UDim.new(0, 6)
resultsListLayout.SortOrder = Enum.SortOrder.LayoutOrder
resultsListLayout.Parent = resultsList

local rewardFrame = frame(resultsPanel, "Reward", COLORS.PanelLight, 0.1)
rewardFrame.AnchorPoint = Vector2.new(0.5, 1)
rewardFrame.Position = UDim2.new(0.5, 0, 1, -28)
rewardFrame.Size = UDim2.new(1, 0, 0, 96)
corner(rewardFrame, 12)
stroke(rewardFrame, COLORS.Gold, 1.5)

local rewardCaption = label(rewardFrame, "Caption", "BOOK ACQUIRED", FONT_BOLD, 12, COLORS.Gold)
rewardCaption.Size = UDim2.new(1, -40, 0, 18)
rewardCaption.Position = UDim2.new(0, 20, 0, 10)
rewardCaption.TextXAlignment = Enum.TextXAlignment.Left

local rewardName = label(rewardFrame, "Name", "-", FONT_BOLD, 20, COLORS.Text)
rewardName.Size = UDim2.new(0.7, 0, 0, 26)
rewardName.Position = UDim2.new(0, 20, 0, 30)
rewardName.TextXAlignment = Enum.TextXAlignment.Left
rewardName.TextScaled = true
addTextConstraint(rewardName, 12, 22)

local rewardRarity = label(rewardFrame, "Rarity", "", FONT_BOLD, 12, COLORS.Muted)
rewardRarity.Size = UDim2.new(0.7, 0, 0, 18)
rewardRarity.Position = UDim2.new(0, 20, 0, 58)
rewardRarity.TextXAlignment = Enum.TextXAlignment.Left

local resultsFooter = label(resultsPanel, "Footer", "Returning to the lobby...", FONT, 13, COLORS.Muted)
resultsFooter.AnchorPoint = Vector2.new(0.5, 1)
resultsFooter.Position = UDim2.new(0.5, 0, 1, 0)
resultsFooter.Size = UDim2.new(1, 0, 0, 20)

-- ---------------------------------------------------------------------------
-- Round intro overlay
-- ---------------------------------------------------------------------------

local roundIntroOverlay = frame(screenGui, "RoundIntro", COLORS.Background, 0.12)
roundIntroOverlay.Size = UDim2.fromScale(1, 1)
roundIntroOverlay.Visible = false

local roundIntroPanel = frame(roundIntroOverlay, "Panel", COLORS.Panel, 0.04)
roundIntroPanel.AnchorPoint = Vector2.new(0.5, 0.5)
roundIntroPanel.Position = UDim2.fromScale(0.5, 0.5)
roundIntroPanel.Size = UDim2.new(0.78, 0, 0, 190)
addSizeConstraint(roundIntroPanel, Vector2.new(260, 160), Vector2.new(620, 210))
corner(roundIntroPanel, 20)
stroke(roundIntroPanel, COLORS.Gold, 2)

local roundIntroTitle = label(roundIntroPanel, "Title", "ROUND 1", FONT_BLACK, 48, COLORS.Gold)
roundIntroTitle.Size = UDim2.new(1, -32, 0, 76)
roundIntroTitle.AnchorPoint = Vector2.new(0.5, 0.5)
roundIntroTitle.Position = UDim2.new(0.5, 0, 0.43, 0)
roundIntroTitle.TextScaled = true
addTextConstraint(roundIntroTitle, 30, 52)

local roundIntroSubtitle = label(roundIntroPanel, "Subtitle", "GET READY", FONT_BOLD, 15, COLORS.Muted)
roundIntroSubtitle.Size = UDim2.new(1, -32, 0, 30)
roundIntroSubtitle.AnchorPoint = Vector2.new(0.5, 0.5)
roundIntroSubtitle.Position = UDim2.new(0.5, 0, 0.78, 0)
roundIntroSubtitle.TextScaled = true
addTextConstraint(roundIntroSubtitle, 12, 16)

-- ---------------------------------------------------------------------------
-- Countdown state
-- ---------------------------------------------------------------------------

local questionDeadline = 0
local questionDuration = 1
local resultsDeadline = 0
local resultsExitDuration = 0.45
local resultsClosing = false
local resultsRunId = 0
local resultsTween = nil
local RESULTS_CENTER_POSITION = UDim2.fromScale(0.5, 0.5)
local RESULTS_OFFSCREEN_POSITION = UDim2.fromScale(0.5, 1.5)
local timeoutHandler = nil
local hasTimedOut = false
local answerEnabled = false
local answerHandler = nil

local function formatTime(seconds)
	local clamped = math.max(0, seconds)
	if clamped >= 10 then
		return string.format("%02d", math.ceil(clamped))
	end
	return string.format("%.1f", clamped)
end

local function slideResultsDown(runId)
	if runId ~= resultsRunId or resultsClosing or not resultsOverlay.Visible then
		return
	end

	resultsClosing = true
	resultsFooter.Text = "Returning to the lobby..."
	local tween = TweenService:Create(
		resultsPanel,
		TweenInfo.new(resultsExitDuration, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
		{ Position = RESULTS_OFFSCREEN_POSITION }
	)
	resultsTween = tween
	tween.Completed:Connect(function(playbackState)
		if playbackState == Enum.PlaybackState.Completed and runId == resultsRunId then
			resultsOverlay.Visible = false
			resultsPanel.Position = RESULTS_CENTER_POSITION
			resultsDeadline = 0
			resultsClosing = false
			resultsTween = nil
		end
	end)
	tween:Play()
end

local function updateCountdowns()
	local now = workspace:GetServerTimeNow()

	if hud.Visible and questionDeadline > 0 then
		local remaining = questionDeadline - now
		local text = formatTime(remaining)
		if timerLabel.Text ~= text then
			timerLabel.Text = text
			timerLabel.TextColor3 = if remaining <= 3 then COLORS.TimerLow else COLORS.Timer
		end

		local ratio = math.clamp(remaining / questionDuration, 0, 1)
		timerFill.Size = UDim2.fromScale(ratio, 1)
		timerFill.BackgroundColor3 = if remaining <= 3 then COLORS.TimerLow else COLORS.Timer

		if remaining <= 0 and not hasTimedOut then
			hasTimedOut = true
			timerLabel.Text = "0.0"
			questionDeadline = 0
			if answerEnabled and timeoutHandler then
				timeoutHandler()
			end
		end
	end

	if resultsOverlay.Visible and resultsDeadline > 0 then
		local remaining = resultsDeadline - now
		if remaining <= 0 then
			slideResultsDown(resultsRunId)
		else
			local text = string.format("Returning to the lobby in %d...", math.ceil(remaining))
			if resultsFooter.Text ~= text then
				resultsFooter.Text = text
			end
		end
	end
end

RunService.Heartbeat:Connect(updateCountdowns)

-- ---------------------------------------------------------------------------
-- Answer interaction
-- ---------------------------------------------------------------------------

local function paintButtons(enabled)
	trueButton.BackgroundTransparency = if enabled then 0 else 0.55
	falseButton.BackgroundTransparency = if enabled then 0 else 0.55
	trueButton.TextTransparency = if enabled then 0 else 0.35
	falseButton.TextTransparency = if enabled then 0 else 0.35
end

local function submitAnswer(value)
	if not answerEnabled or not answerHandler then
		return
	end
	answerEnabled = false
	paintButtons(false)

	local chosen = if value then trueButton else falseButton
	local other = if value then falseButton else trueButton
	TweenService:Create(chosen, TweenInfo.new(0.15), { Size = UDim2.new(0.49, 0, 1.05, 0) }):Play()
	other.BackgroundTransparency = 0.65

	answerHandler(value)
end

trueButton.Activated:Connect(function()
	submitAnswer(true)
end)

falseButton.Activated:Connect(function()
	submitAnswer(false)
end)

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function UIController.SetAnswerHandler(handler)
	answerHandler = handler
end

function UIController.SetTimeoutHandler(handler)
	timeoutHandler = handler
end

function UIController.SetAnswersEnabled(enabled)
	answerEnabled = enabled
	paintButtons(enabled)
end

function UIController.ResetAnswers()
	answerEnabled = false
	hasTimedOut = false
	trueButton.Size = UDim2.new(0.46, 0, 1, 0)
	falseButton.Size = UDim2.new(0.46, 0, 1, 0)
	trueButton.BackgroundTransparency = 0
	falseButton.BackgroundTransparency = 0
	trueButton.TextTransparency = 0
	falseButton.TextTransparency = 0
	paintButtons(false)
end

function UIController.ShowHud(visible)
	hud.Visible = visible
	if not visible then
		questionDeadline = 0
	end
end

function UIController.SetRound(round)
	roundLabel.Text = `ROUND {round}`
end

function UIController.ShowRoundIntro(round)
	roundIntroTitle.Text = `ROUND {round}`
	roundIntroOverlay.Visible = true
end

function UIController.HideRoundIntro()
	roundIntroOverlay.Visible = false
end

function UIController.SetQuestionCounter(current, total)
	counterLabel.Text = `Question {current} / {total}`
end

function UIController.SetQuestion(statement, category)
	statementLabel.Text = statement or ""
	categoryLabel.Text = category and string.upper(category) or ""
end

function UIController.SetQuestionDeadline(deadline, duration)
	questionDeadline = deadline or 0
	questionDuration = math.max(duration or 1, 0.1)
	hasTimedOut = false
	local remaining = math.max(0, questionDeadline - workspace:GetServerTimeNow())
	timerLabel.Text = formatTime(remaining)
	timerLabel.TextColor3 = COLORS.Timer
	timerFill.Size = UDim2.fromScale(math.clamp(remaining / questionDuration, 0, 1), 1)
	timerFill.BackgroundColor3 = COLORS.Timer
end

function UIController.ClearQuestionDeadline()
	questionDeadline = 0
	timerLabel.Text = "--"
	timerFill.Size = UDim2.fromScale(0, 1)
end

function UIController.SetHealth(health, maxHealth)
	local hearts = {}
	for index = 1, maxHealth do
		table.insert(hearts, if index <= health then "♥" else "♡")
	end
	healthValue.Text = table.concat(hearts, " ")
	healthValue.TextColor3 = if health <= 1 then COLORS.Wrong else COLORS.Text
end

function UIController.SetScore(score)
	scoreValue.Text = tostring(score)
end

function UIController.SetStreak(streak, multiplier)
	streakValue.Text = string.format("%d  (%.1fx)", streak, multiplier or 1)
	streakValue.TextColor3 = if (multiplier or 1) > 1 then COLORS.Gold else COLORS.Text
end

local feedbackToken = 0

function UIController.ShowFeedback(kind, text)
	feedbackToken += 1
	local token = feedbackToken

	feedback.Visible = true
	feedbackLabel.Text = text
	feedbackLabel.TextColor3 = if kind == "correct" then COLORS.Correct
		elseif kind == "wrong" then COLORS.Wrong
		else COLORS.Text
	feedback.BackgroundTransparency = 0.08
	feedbackLabel.TextTransparency = 0

	TweenService:Create(feedback, TweenInfo.new(0.15), { BackgroundTransparency = 0.08 }):Play()

	task.delay(2.2, function()
		if token ~= feedbackToken then
			return
		end
		local tween = TweenService:Create(feedback, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		tween:Play()
		TweenService:Create(feedbackLabel, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
		tween.Completed:Wait()
		if token == feedbackToken then
			feedback.Visible = false
		end
	end)
end

function UIController.FlashDamage()
	damageFlash.Visible = true
	damageFlash.BackgroundTransparency = 0.65
	local tween = TweenService:Create(damageFlash, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	tween:Play()
	tween.Completed:Connect(function()
		damageFlash.Visible = false
	end)
end

-- The mode panel for the platform the player is standing on (ModePanelUpdate).
-- Only the action button and explicit rejection reasons live here; queue
-- counts, state and countdown are shown on the floating sign above the pad.
function UIController.UpdateModePanel(payload)
	if type(payload) ~= "table" then
		return
	end

	lobbyPanelMode = payload.modeId
	lobbyReady = payload.ready == true
	lobbyActEnabled = payload.canAct == true

	local text = "READY"
	local color = COLORS.True
	local button = payload.button or "STEP_ON_PLATFORM"
	if button == "UNREADY" then
		text, color = "UNREADY", COLORS.PanelLight
	elseif button == "STARTING" then
		text, color = "STARTING", COLORS.PanelLight
	elseif button == "FULL" then
		text, color = "FULL", COLORS.False
	elseif button == "UNAVAILABLE" then
		text, color = "UNAVAILABLE", COLORS.PanelLight
	elseif button == "STEP_ON_PLATFORM" then
		text, color = "STEP ON A PLATFORM", COLORS.PanelLight
	elseif button == "SWITCH" then
		text, color = "SWITCH MODE", COLORS.PanelLight
	elseif button == "WAIT" then
		text, color = "WAITING", COLORS.PanelLight
	end

	lobbyReadyButton.Text = text
	lobbyReadyButton.BackgroundColor3 = color
	lobbyReadyButton.BackgroundTransparency = if lobbyActEnabled then 0 else 0.55
	lobbyReadyButton.TextTransparency = if lobbyActEnabled then 0 else 0.4

	if type(payload.reason) == "string" and #payload.reason > 0 then
		lobbyReason.Text = payload.reason
		lobbyReason.TextColor3 = COLORS.Wrong
		lobbyReason.Visible = true
	else
		lobbyReason.Text = ""
		lobbyReason.Visible = false
	end
end

function UIController.UpdateLobbyState(payload)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.reason) == "string" and #payload.reason > 0 then
		lobbyReason.Text = payload.reason
		lobbyReason.TextColor3 = COLORS.Wrong
		lobbyReason.Visible = true
	end
end

function UIController.SetLobbyHandlers(onReadyToggled)
	lobbyReadyHandler = onReadyToggled
end

function UIController.SetLobbyVisible(visible)
	lobbyOverlay.Visible = visible
	lobbyToggle.Visible = visible

	if visible then
		lobbyAccent.Visible = true
		lobbyToggle.Text = "HIDE MENU"
	end
end

function UIController.ShowEliminated()
	eliminatedOverlay.Visible = true
end

function UIController.HideEliminated()
	eliminatedOverlay.Visible = false
end

local function clearResultsRows()
	for _, child in ipairs(resultsList:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function makeRankRow(entry, isLocalPlayer)
	local row = frame(resultsList, `Row_{entry.rank}`, COLORS.PanelLight, 0.1)
	row.Size = UDim2.new(1, -8, 0, 54)
	row.LayoutOrder = entry.rank
	corner(row, 10)

	local medalColor = COLORS.Muted
	if entry.rank == 1 then
		medalColor = COLORS.Gold
	elseif entry.rank == 2 then
		medalColor = Color3.fromRGB(198, 204, 214)
	elseif entry.rank == 3 then
		medalColor = Color3.fromRGB(196, 132, 84)
	end

	local rankLabel = label(row, "Rank", `#{entry.rank}`, FONT_BLACK, 20, medalColor)
	rankLabel.Size = UDim2.new(0, 70, 1, 0)
	rankLabel.Position = UDim2.new(0, 8, 0, 0)

	local nameLabel = label(row, "Name", entry.name, FONT_BOLD, 17, if isLocalPlayer then COLORS.Gold else COLORS.Text)
	nameLabel.Size = UDim2.new(0.5, 0, 0.55, 0)
	nameLabel.Position = UDim2.new(0, 80, 0, 5)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextScaled = true
	addTextConstraint(nameLabel, 11, 18)

	local detailLabel = label(
		row,
		"Detail",
		string.format("%s  •  best streak %d  •  %d correct", entry.status, entry.highestStreak, entry.correctAnswers),
		FONT,
		11,
		COLORS.Muted
	)
	detailLabel.Size = UDim2.new(0.5, 0, 0.4, 0)
	detailLabel.Position = UDim2.new(0, 80, 0.55, 0)
	detailLabel.TextXAlignment = Enum.TextXAlignment.Left

	local scoreLabel = label(row, "Score", tostring(entry.score), FONT_BOLD, 20, COLORS.Text)
	scoreLabel.AnchorPoint = Vector2.new(1, 0.5)
	scoreLabel.Position = UDim2.new(1, -16, 0.5, 0)
	scoreLabel.Size = UDim2.new(0.2, 0, 0.6, 0)
	scoreLabel.TextXAlignment = Enum.TextXAlignment.Right

	if isLocalPlayer then
		stroke(row, COLORS.Gold, 1.5)
	end
end

function UIController.ShowResults(payload)
	clearResultsRows()

	local localStatus = nil
	for _, entry in ipairs(payload.rankings or {}) do
		makeRankRow(entry, entry.userId == localPlayer.UserId)
		if entry.userId == localPlayer.UserId then
			localStatus = entry.status
		end
	end

	local outcome = FinishStickers.Resolve(payload.yourRank == 1, localStatus == "ELIMINATED")
	local sticker = FinishStickers.Get(outcome)
	resultsSticker.Image = sticker.image
	resultsStickerScale.Scale = 0.4
	TweenService:Create(
		resultsStickerScale,
		TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	resultsTitle.Text = sticker.title
	resultsTitle.TextColor3 = if outcome == "Winner"
		then COLORS.Gold
		elseif outcome == "Eliminated" then COLORS.Wrong
		else COLORS.Correct
	resultsMessage.Text = sticker.message
	resultsSubtitle.Text = string.format(
		"%s  •  You placed #%d of %d",
		string.upper(payload.modeLabel or "MATCH"),
		payload.yourRank or 0,
		#(payload.rankings or {})
	)

	local reward = payload.reward
	if reward then
		rewardName.Text = reward.name
		rewardRarity.Text = string.upper(reward.rarity or "")
		rewardCaption.Text = "BOOK ACQUIRED"
		rewardFrame.Visible = true
	else
		rewardFrame.Visible = false
	end

	resultsRunId += 1
	if resultsTween then
		resultsTween:Cancel()
		resultsTween = nil
	end

	resultsDeadline = tonumber(payload.resultsDeadline) or (workspace:GetServerTimeNow() + 5)
	resultsExitDuration = math.clamp(tonumber(payload.resultsExitDuration) or 0.45, 0.1, 2)
	resultsClosing = false
	resultsPanel.Position = RESULTS_OFFSCREEN_POSITION
	local remaining = math.max(0, resultsDeadline - workspace:GetServerTimeNow())
	resultsFooter.Text = string.format("Returning to the lobby in %d...", math.max(1, math.ceil(remaining)))
	resultsOverlay.Visible = true
	hud.Visible = false
	eliminatedOverlay.Visible = false
	feedback.Visible = false

	resultsTween = TweenService:Create(
		resultsPanel,
		TweenInfo.new(resultsExitDuration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Position = RESULTS_CENTER_POSITION }
	)
	resultsTween:Play()
end

function UIController.HideResults()
	resultsRunId += 1
	if resultsTween then
		resultsTween:Cancel()
		resultsTween = nil
	end
	resultsDeadline = 0
	resultsClosing = false
	resultsOverlay.Visible = false
	resultsPanel.Position = RESULTS_CENTER_POSITION
end

function UIController.IsResultsVisible()
	return resultsOverlay.Visible
end

-- Keeps the answer row from overlapping the question card on short screens.
local function applyCompactLayout()
	local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local compact = viewport.Y < 520

	if compact then
		questionCard.Position = UDim2.new(0.5, 0, 0.3, 0)
		questionCard.Size = UDim2.new(0.94, 0, 0.26, 0)
		answerRow.Position = UDim2.new(0.5, 0, 0.58, 0)
		answerRow.Size = UDim2.new(0.94, 0, 0.13, 0)
		feedback.Position = UDim2.new(0.5, 0, 0.43, 0)
	else
		questionCard.Position = UDim2.new(0.5, 0, 0.36, 0)
		questionCard.Size = UDim2.new(0.92, 0, 0.3, 0)
		answerRow.Position = UDim2.new(0.5, 0, 0.66, 0)
		answerRow.Size = UDim2.new(0.92, 0, 0.14, 0)
		feedback.Position = UDim2.new(0.5, 0, 0.49, 0)
	end
end

applyCompactLayout()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyCompactLayout)
		applyCompactLayout()
	end
end)

-- Expose the root so effects can add overlays without duplicating the GUI.
function UIController.GetScreenGui()
	return screenGui
end

return UIController
