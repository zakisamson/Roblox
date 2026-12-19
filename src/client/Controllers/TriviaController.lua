--[[
	TriviaController
	Greybox UI for the solo Trivia Mode (low-fi wireframe pass). It opens when
	the player steps onto the TRIVIA pad and renders what TriviaService sends:
	Home -> 10 facts (skippable) -> 5 True/False questions with explanations
	-> Results. Scores, rewards and streaks are decided by the server only.

	Layout is built for a fixed 960 x 680 stage and scaled to the screen with
	a UIScale, which keeps the greybox simple while the design settles.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local TriviaController = {}

local STAGE = Vector2.new(960, 680)
local COLUMN_WIDTH = 860

local INK = Color3.fromRGB(31, 31, 31)
local WHITE = Color3.fromRGB(255, 255, 255)
local SOFT = Color3.fromRGB(244, 244, 242)
local LINE = Color3.fromRGB(181, 181, 176)
local MUTED = Color3.fromRGB(92, 92, 88)
local BAR_OFF = Color3.fromRGB(189, 189, 184)
local NOTE = Color3.fromRGB(31, 68, 168)
local OK_BG = Color3.fromRGB(227, 241, 231)
local OK_BD = Color3.fromRGB(31, 122, 61)
local NO_BG = Color3.fromRGB(251, 233, 231)
local NO_BD = Color3.fromRGB(179, 38, 30)

local FONT = Enum.Font.Gotham
local FONT_BOLD = Enum.Font.GothamBold
local FONT_BLACK = Enum.Font.GothamBlack

-- ---------------------------------------------------------------------------
-- Build helpers
-- ---------------------------------------------------------------------------

local layoutOrder = 0

local function new(className, props, parent)
	local instance = Instance.new(className)
	if instance:IsA("GuiObject") then
		layoutOrder += 1
		instance.LayoutOrder = layoutOrder
		instance.BorderSizePixel = 0
	end
	for key, value in props do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function corner(parent, radius)
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function outline(parent, color, thickness)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function padding(parent, vertical, horizontal)
	new("UIPadding", {
		PaddingTop = UDim.new(0, vertical),
		PaddingBottom = UDim.new(0, vertical),
		PaddingLeft = UDim.new(0, horizontal or vertical),
		PaddingRight = UDim.new(0, horizontal or vertical),
	}, parent)
end

local function stack(parent, gap, horizontal)
	return new("UIListLayout", {
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
	}, parent)
end

local function box(parent, props)
	local base = { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }
	for key, value in props or {} do
		base[key] = value
	end
	return new("Frame", base, parent)
end

-- Wrapped text that grows downwards to fit its width.
local function text(parent, content, size, font, color, props)
	local base = {
		BackgroundTransparency = 1,
		Text = content,
		TextSize = size,
		Font = font or FONT,
		TextColor3 = color or INK,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}
	for key, value in props or {} do
		base[key] = value
	end
	return new("TextLabel", base, parent)
end

local function button(parent, content, primary, size, position)
	local instance = new("TextButton", {
		Text = content,
		TextSize = 16,
		Font = FONT_BOLD,
		TextColor3 = if primary then WHITE else INK,
		BackgroundColor3 = if primary then INK else WHITE,
		AutoButtonColor = true,
		Size = size,
		Position = position or UDim2.new(),
	}, parent)
	corner(instance, 10)
	outline(instance, INK, 2)
	return instance
end

local function closeButton(parent, position)
	local instance = button(parent, "X", false, UDim2.fromOffset(44, 44), position)
	instance.TextSize = 18
	instance.Font = FONT_BLACK
	return instance
end

local function card(parent, props)
	local instance = box(parent, props)
	instance.BackgroundTransparency = 0
	instance.BackgroundColor3 = WHITE
	corner(instance, 18)
	outline(instance, INK, 2)
	return instance
end

-- ---------------------------------------------------------------------------
-- Root
-- ---------------------------------------------------------------------------

local screenGui = new("ScreenGui", {
	Name = "TriviaUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 30,
	Enabled = false,
}, playerGui)

box(screenGui, { Name = "Backdrop", BackgroundTransparency = 0.45, BackgroundColor3 = Color3.new(0, 0, 0) })

local stage = box(screenGui, {
	Name = "Stage",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(STAGE.X, STAGE.Y),
})
local stageScale = new("UIScale", {}, stage)

local function updateScale()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	stageScale.Scale = math.clamp(math.min(viewport.X / STAGE.X, viewport.Y / STAGE.Y), 0.4, 1.4)
end

local function column(name)
	return box(stage, {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, COLUMN_WIDTH, 1, 0),
		Visible = false,
	})
end

-- ---------------------------------------------------------------------------
-- Home
-- ---------------------------------------------------------------------------

local home = column("Home")
local homeCard = card(home, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(600, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
})
padding(homeCard, 28)
stack(homeCard, 16)

local homeHeader = box(homeCard, { Size = UDim2.new(1, 0, 0, 44) })
text(homeHeader, "TRIVIA", 38, FONT_BLACK, INK, { Size = UDim2.new(0, 220, 1, 0), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center })
local coinsLabel = text(homeHeader, "0 coins", 16, FONT_BOLD, INK, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -56, 0, 0),
	Size = UDim2.new(0, 200, 1, 0),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local homeClose = closeButton(homeHeader, UDim2.new(1, -44, 0, 0))

local homeIntro = text(homeCard, "", 17, FONT, MUTED)

local steps = box(homeCard, { Size = UDim2.new(1, 0, 0, 96) })
stack(steps, 12, true)
local function step(number, title, subtitle)
	local tile = box(steps, { Size = UDim2.new(1 / 3, -8, 1, 0) })
	corner(tile, 12)
	outline(tile, LINE, 1.5)
	padding(tile, 12)
	stack(tile, 2)
	text(tile, number, 26, FONT_BLACK)
	local titleLabel = text(tile, title, 14, FONT_BOLD)
	local subLabel = text(tile, subtitle, 13, FONT, MUTED)
	return titleLabel, subLabel
end
local step1Title = step("1", "", "Random themes")
step("2", "", "With explanations")
local step3Title, step3Sub = step("3", "", "")

local rewardRow = box(homeCard, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 0,
	BackgroundColor3 = SOFT,
})
corner(rewardRow, 12)
padding(rewardRow, 14, 16)
stack(rewardRow, 14, true)
local homePips = box(rewardRow, { Size = UDim2.fromOffset(78, 22) })
stack(homePips, 6, true)
local homeRewardLabel = text(rewardRow, "", 14, FONT, INK, { Size = UDim2.new(1, -92, 0, 0) })

local homeError = text(homeCard, "", 14, FONT_BOLD, NO_BD, { Visible = false })
local startButton = button(homeCard, "Start", true, UDim2.new(1, 0, 0, 56))
startButton.TextSize = 18

local statsRow = box(homeCard, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
stack(statsRow, 12, true)
local function stat(caption)
	local tile = box(statsRow, { Size = UDim2.new(1 / 3, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	stack(tile, 2)
	text(tile, caption, 12, FONT_BOLD, MUTED)
	local value = text(tile, "0", 20, FONT_BLACK)
	return value, tile
end
local streakValue, streakTile = stat("DAILY STREAK")
local streakNote = text(streakTile, "", 12, FONT_BOLD, NOTE)
local learnedValue = stat("FACTS LEARNED")
local perfectValue = stat("PERFECT RUNS")

local function makePips(parent, count, diameter)
	local pips = {}
	for i = 1, count do
		local pip = box(parent, {
			Size = UDim2.fromOffset(diameter, diameter),
			BackgroundTransparency = 0,
			BackgroundColor3 = WHITE,
		})
		corner(pip, diameter)
		outline(pip, INK, 2)
		pips[i] = pip
	end
	return pips
end

-- ---------------------------------------------------------------------------
-- Facts
-- ---------------------------------------------------------------------------

local factScreen = column("Facts")

local factCounter = text(factScreen, "Fact 1 / 10", 15, FONT_BOLD, INK, {
	Position = UDim2.fromOffset(0, 48),
	Size = UDim2.fromOffset(110, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextColor3 = WHITE,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local factBars = box(factScreen, { Position = UDim2.fromOffset(126, 66), Size = UDim2.fromOffset(COLUMN_WIDTH - 126 - 60, 8) })
stack(factBars, 6, true)
local factQuit = closeButton(factScreen, UDim2.fromOffset(COLUMN_WIDTH - 44, 48))

local factCard = card(factScreen, { Position = UDim2.fromOffset(0, 112), Size = UDim2.fromOffset(COLUMN_WIDTH, 356) })
local visual = box(factCard, {
	Position = UDim2.fromOffset(28, 28),
	Size = UDim2.fromOffset(320, 300),
	BackgroundTransparency = 0,
	BackgroundColor3 = Color3.fromRGB(230, 230, 226),
})
corner(visual, 10)
outline(visual, Color3.fromRGB(138, 138, 133), 2)
padding(visual, 16)
local visualLabel = text(visual, "", 14, FONT_BOLD, MUTED, {
	Size = UDim2.fromScale(1, 1),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local factText = box(factCard, { Position = UDim2.fromOffset(376, 28), Size = UDim2.fromOffset(COLUMN_WIDTH - 376 - 28, 300) })
stack(factText, 14)
local themeChip = text(factText, "", 12, FONT_BOLD, INK, {
	Size = UDim2.fromOffset(0, 24),
	AutomaticSize = Enum.AutomaticSize.X,
	TextWrapped = false,
	TextYAlignment = Enum.TextYAlignment.Center,
	BackgroundTransparency = 0,
	BackgroundColor3 = WHITE,
})
corner(themeChip, 12)
outline(themeChip, INK, 1.5)
padding(themeChip, 0, 10)
local factHeadline = text(factText, "", 28, FONT_BLACK)
local factBody = text(factText, "", 17, FONT, Color3.fromRGB(51, 51, 48))
local factExtra = text(factText, "", 15, FONT, INK, { RichText = true })

local factBack = button(factScreen, "Back", false, UDim2.fromOffset(120, 48), UDim2.fromOffset(0, 488))
text(factScreen, "Remember these: the quiz is about them.", 14, FONT, WHITE, {
	Position = UDim2.fromOffset(132, 488),
	Size = UDim2.fromOffset(364, 48),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local factSkip = button(factScreen, "Skip to quiz", false, UDim2.fromOffset(160, 48), UDim2.fromOffset(COLUMN_WIDTH - 180 - 12 - 160, 488))
local factNext = button(factScreen, "Next fact", true, UDim2.fromOffset(180, 48), UDim2.fromOffset(COLUMN_WIDTH - 180, 488))

-- ---------------------------------------------------------------------------
-- Quiz
-- ---------------------------------------------------------------------------

local quizScreen = column("Quiz")

local quizCounter = text(quizScreen, "Question 1 / 5", 15, FONT_BOLD, WHITE, {
	Position = UDim2.fromOffset(0, 48),
	Size = UDim2.fromOffset(150, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local quizPips = box(quizScreen, { Position = UDim2.fromOffset(166, 65), Size = UDim2.fromOffset(COLUMN_WIDTH - 166 - 100, 10) })
stack(quizPips, 8, true)
text(quizScreen, "No timer", 13, FONT_BOLD, WHITE, {
	Position = UDim2.fromOffset(COLUMN_WIDTH - 90, 48),
	Size = UDim2.fromOffset(90, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local statementCard = card(quizScreen, { Position = UDim2.fromOffset(0, 112), Size = UDim2.fromOffset(COLUMN_WIDTH, 150) })
padding(statementCard, 24, 32)
local statementLabel = text(statementCard, "", 28, FONT_BLACK, INK, {
	Size = UDim2.fromScale(1, 1),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local function answerButton(label, x)
	local instance = button(quizScreen, label, false, UDim2.fromOffset(260, 84), UDim2.fromOffset(x, 286))
	instance.TextSize = 28
	instance.Font = FONT_BLACK
	instance:FindFirstChildOfClass("UIStroke").Thickness = 3
	return instance
end
local trueButton = answerButton("TRUE", (COLUMN_WIDTH - 544) / 2)
local falseButton = answerButton("FALSE", (COLUMN_WIDTH - 544) / 2 + 284)

local quizHint = text(quizScreen, "Take your time. Your answer locks after one tap.", 14, FONT, WHITE, {
	Position = UDim2.fromOffset(0, 400),
	TextXAlignment = Enum.TextXAlignment.Center,
})

local feedbackPanel = box(quizScreen, {
	Position = UDim2.fromOffset(0, 394),
	Size = UDim2.fromOffset(COLUMN_WIDTH, 170),
	BackgroundTransparency = 0,
	Visible = false,
})
corner(feedbackPanel, 16)
local feedbackStroke = outline(feedbackPanel, OK_BD, 2)
local feedbackText = box(feedbackPanel, { Position = UDim2.fromOffset(24, 20), Size = UDim2.fromOffset(COLUMN_WIDTH - 48 - 190 - 24, 130) })
stack(feedbackText, 8)
local feedbackTitle = text(feedbackText, "", 20, FONT_BLACK)
local feedbackWhy = text(feedbackText, "", 16, FONT, INK, { RichText = true })
local feedbackExtra = text(feedbackText, "", 15, FONT, Color3.fromRGB(51, 51, 48), { RichText = true })
local feedbackNext = button(feedbackPanel, "Next question", true, UDim2.fromOffset(190, 48), UDim2.new(1, -214, 0.5, -24))

-- ---------------------------------------------------------------------------
-- Results
-- ---------------------------------------------------------------------------

local resultScreen = column("Results")
local resultCard = card(resultScreen, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(900, 580),
})

local resultLeft = box(resultCard, { Position = UDim2.fromOffset(32, 32), Size = UDim2.fromOffset(320, 400) })
stack(resultLeft, 10)
text(resultLeft, "RESULTS", 14, FONT_BOLD, MUTED)
local scoreLabel = text(resultLeft, "0 / 5", 60, FONT_BLACK)
local verdictLabel = text(resultLeft, "", 18, FONT_BOLD)
local resultMeta = text(resultLeft, "", 14, FONT, MUTED)
local rewardBox = box(resultLeft, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 0,
	BackgroundColor3 = SOFT,
})
corner(rewardBox, 14)
outline(rewardBox, INK, 2)
padding(rewardBox, 14, 16)
stack(rewardBox, 8)
local rewardTitle = text(rewardBox, "", 22, FONT_BLACK)
local rewardBody = text(rewardBox, "", 14, FONT)
local rewardPipRow = box(rewardBox, { Size = UDim2.new(1, 0, 0, 18) })
stack(rewardPipRow, 6, true)
local resultPips = makePips(rewardPipRow, 3, 18)
local rewardCount = text(rewardPipRow, "", 13, FONT, INK, { Size = UDim2.fromOffset(180, 18), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center })

local playAgain = button(resultCard, "Play again (new facts)", true, UDim2.fromOffset(320, 48), UDim2.new(0, 32, 1, -138))
local backToLobby = button(resultCard, "Back to lobby", false, UDim2.fromOffset(320, 48), UDim2.new(0, 32, 1, -80))

local reviewTitle = text(resultCard, "", 16, FONT_BOLD, INK, { Position = UDim2.fromOffset(384, 32), Size = UDim2.fromOffset(484, 0) })
local reviewList = new("ScrollingFrame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(384, 64),
	Size = UDim2.fromOffset(484, 484),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = LINE,
}, resultCard)
stack(reviewList, 10)
-- Room for the row outlines, which the scrolling frame would otherwise clip.
new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2) }, reviewList)

local homePipList = makePips(homePips, 3, 22)

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------

local requestRemote = nil
local status = nil
local run = nil -- { runId, facts, questions }
local factIndex = 1
local questionIndex = 1
local feedback = {} -- [questionIndex] = feedback payload
local result = nil
local waitingForResult = false
local factBarList = {}
local quizPipList = {}
local screens = { home = home, facts = factScreen, quiz = quizScreen, results = resultScreen }
local currentScreen = "home"

local function request(payload)
	if requestRemote then
		requestRemote:FireServer(payload)
	end
end

local function show(name)
	currentScreen = name
	for key, screen in screens do
		screen.Visible = key == name
	end
end

local function formatDuration(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 3600, (seconds % 3600) // 60)
end

local function paintPips(pips, used)
	for i, pip in pips do
		pip.BackgroundColor3 = if i <= used then INK else WHITE
	end
end

local function renderHome()
	local s = status
	if not s then
		homeIntro.Text = "Loading..."
		return
	end

	local capped = s.rewardsUsed >= s.dailyLimit
	local perRun = s.rewardCoins + s.streakBonus

	coinsLabel.Text = `{s.coins} coins`
	homeIntro.Text = `Learn {s.factsPerRun} random facts, then answer {s.questionsPerRun} True or False questions about them. No timer.`
	step1Title.Text = `Read {s.factsPerRun} facts`
	step3Title.Text = `{s.questionsPerRun}/{s.questionsPerRun} = +{s.rewardCoins} coins`
	step3Sub.Text = `Max {s.dailyLimit} a day + streak bonus`

	paintPips(homePipList, s.rewardsUsed)
	if capped then
		local left = s.nextResetAt - Workspace:GetServerTimeNow()
		homeRewardLabel.Text = `Daily rewards used up. You can still play for fun. Resets at 00:00 UTC (in {formatDuration(left)}).`
		startButton.Text = "Play for fun"
	else
		local bonusText = if s.streakBonus > 0 then ` (incl. +{s.streakBonus} streak bonus)` else ""
		homeRewardLabel.Text = `{s.dailyLimit - s.rewardsUsed} of {s.dailyLimit} rewards left today. Each perfect run = +{perRun} coins{bonusText}.`
		startButton.Text = "Start"
	end

	streakValue.Text = `{s.streak} {if s.streak == 1 then "day" else "days"}`
	streakNote.Text = if s.streakBonus >= 2
		then "+2 coins per reward"
		elseif s.streakBonus == 1 then "+1 coin per reward"
		else "3 days = +1 bonus coin"
	learnedValue.Text = tostring(s.factsLearned)
	perfectValue.Text = tostring(s.perfectRuns)
end

local function setHomeError(message)
	homeError.Text = message or ""
	homeError.Visible = message ~= nil and message ~= ""
end

local function renderFact()
	if not run then
		return
	end
	local total = #run.facts
	local entry = run.facts[factIndex]
	factCounter.Text = `Fact {factIndex} / {total}`
	for i, bar in factBarList do
		bar.BackgroundColor3 = if i <= factIndex then INK else BAR_OFF
	end
	themeChip.Text = string.upper(entry.theme)
	factHeadline.Text = entry.headline
	factBody.Text = entry.body
	factExtra.Text = if entry.extra ~= "" then `<b>Did you know?</b> {entry.extra}` else ""
	factExtra.Visible = entry.extra ~= ""
	visualLabel.Text = `Visual: {entry.visual}`
	factBack.Visible = factIndex > 1
	factSkip.Visible = factIndex < total
	factNext.Text = if factIndex < total then "Next fact" else "Start quiz"
end

local function buildFactBars(count)
	for _, bar in factBarList do
		bar:Destroy()
	end
	table.clear(factBarList)
	for i = 1, count do
		local bar = box(factBars, {
			Size = UDim2.new(1 / count, -6, 1, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = BAR_OFF,
		})
		corner(bar, 4)
		factBarList[i] = bar
	end
end

local function buildQuizPips(count)
	for _, pip in quizPipList do
		pip:Destroy()
	end
	table.clear(quizPipList)
	for i = 1, count do
		local pip = box(quizPips, {
			Size = UDim2.new(1 / count, -8, 1, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = WHITE,
		})
		corner(pip, 5)
		outline(pip, LINE, 2)
		quizPipList[i] = pip
	end
end

local function paintAnswer(buttonInstance, value, answered)
	local stroke = buttonInstance:FindFirstChildOfClass("UIStroke")
	if not answered then
		buttonInstance.BackgroundColor3 = WHITE
		stroke.Color = INK
	elseif value == answered.answer then
		buttonInstance.BackgroundColor3 = OK_BG
		stroke.Color = OK_BD
	elseif value == answered.chosen then
		buttonInstance.BackgroundColor3 = NO_BG
		stroke.Color = NO_BD
	else
		buttonInstance.BackgroundColor3 = SOFT
		stroke.Color = LINE
	end
end

local pendingAnswer = nil -- the value sent for the current question

local function renderQuiz()
	if not run then
		return
	end
	local total = #run.questions
	local fb = feedback[questionIndex]
	quizCounter.Text = `Question {questionIndex} / {total}`
	statementLabel.Text = run.questions[questionIndex].statement

	for i, pip in quizPipList do
		local stroke = pip:FindFirstChildOfClass("UIStroke")
		local entry = feedback[i]
		if entry then
			local color = if entry.correct then OK_BD else NO_BD
			pip.BackgroundColor3 = color
			stroke.Color = color
		else
			pip.BackgroundColor3 = WHITE
			stroke.Color = if i == questionIndex then INK else LINE
		end
	end

	local answered = fb and { answer = fb.answer, chosen = fb.chosen }
	paintAnswer(trueButton, true, answered)
	paintAnswer(falseButton, false, answered)
	trueButton.AutoButtonColor = not fb and not pendingAnswer
	falseButton.AutoButtonColor = trueButton.AutoButtonColor

	feedbackPanel.Visible = fb ~= nil
	quizHint.Visible = fb == nil
	if fb then
		feedbackPanel.BackgroundColor3 = if fb.correct then OK_BG else NO_BG
		feedbackStroke.Color = if fb.correct then OK_BD else NO_BD
		feedbackTitle.Text = if fb.correct then "Correct!" else `Not quite. The answer is {if fb.answer then "TRUE" else "FALSE"}.`
		feedbackWhy.Text = `<b>Why:</b> {fb.why}`
		feedbackExtra.Text = if fb.extra ~= "" then `<b>Extra fact:</b> {fb.extra}` else ""
		feedbackExtra.Visible = fb.extra ~= ""
		feedbackNext.Text = if questionIndex < total then "Next question" else "See results"
	end
end

local function reviewRow(entry)
	local row = box(reviewList, {
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = if entry.correct then OK_BG else NO_BG,
	})
	corner(row, 12)
	outline(row, if entry.correct then OK_BD else NO_BD, 1.5)
	padding(row, 10, 14)
	stack(row, 4)
	text(row, `{if entry.correct then "Correct" else "Wrong"} · {entry.statement}`, 14, FONT_BOLD)
	text(row, `Answer: <b>{if entry.answer then "TRUE" else "FALSE"}</b>. {entry.why}`, 13, FONT, Color3.fromRGB(51, 51, 48), { RichText = true })
end

local function renderResults()
	local r = result
	if not r then
		return
	end
	local s = r.status
	status = s

	scoreLabel.Text = `{r.score} / {r.total}`
	verdictLabel.Text = if r.perfect then "Perfect run!" elseif r.score >= 3 then "Nice try!" else "Keep exploring!"
	resultMeta.Text = `Facts seen this run: {r.factsSeen} / {r.factsTotal}\nDaily streak: {s.streak} {if s.streak == 1 then "day" else "days"}`

	if r.coinsAwarded > 0 then
		rewardBox.BackgroundColor3 = OK_BG
		rewardTitle.Text = `+{r.coinsAwarded} coins`
		rewardBody.Text = if r.streakBonus > 0
			then `Perfect run! {r.baseCoins} coins + {r.streakBonus} streak bonus.`
			else "Perfect run! Reward added to your balance."
	elseif r.rewardCapped then
		rewardBox.BackgroundColor3 = SOFT
		rewardTitle.Text = "Perfect, no coins"
		rewardBody.Text = `You already used all {s.dailyLimit} rewards today. Rewards reset at 00:00 UTC.`
	elseif s.rewardsUsed >= s.dailyLimit then
		rewardBox.BackgroundColor3 = SOFT
		rewardTitle.Text = "No coins this time"
		rewardBody.Text = "Today's rewards are used up. Keep playing for fun; rewards reset at 00:00 UTC."
	else
		rewardBox.BackgroundColor3 = SOFT
		rewardTitle.Text = "No coins this time"
		rewardBody.Text = `Get all {r.total} right to earn {s.rewardCoins + s.streakBonus} coins. Missed runs don't use a daily reward.`
	end
	paintPips(resultPips, s.rewardsUsed)
	rewardCount.Text = `{s.rewardsUsed} / {s.dailyLimit} rewards today`

	for _, child in reviewList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	reviewTitle.Text = if r.perfect then "All correct. Quick recap:" else "Review your mistakes"
	for _, entry in r.review do
		if r.perfect or not entry.correct then
			reviewRow(entry)
		end
	end
	show("results")
end

-- ---------------------------------------------------------------------------
-- Flow
-- ---------------------------------------------------------------------------

local function resetRun()
	run = nil
	factIndex = 1
	questionIndex = 1
	feedback = {}
	result = nil
	waitingForResult = false
	pendingAnswer = nil
end

local function openPanel()
	if screenGui.Enabled then
		return
	end
	updateScale()
	resetRun()
	setHomeError(nil)
	renderHome()
	show("home")
	screenGui.Enabled = true
	request({ action = "status" })
end

local function closePanel()
	if run then
		request({ action = "quit", runId = run.runId })
	end
	resetRun()
	screenGui.Enabled = false
end

local function goToFact(index)
	factIndex = math.clamp(index, 1, #run.facts)
	renderFact()
	request({ action = "view", runId = run.runId, index = factIndex })
end

local function startQuiz()
	questionIndex = 1
	show("quiz")
	renderQuiz()
end

local function answer(value)
	if not run or feedback[questionIndex] or pendingAnswer ~= nil then
		return
	end
	pendingAnswer = value
	renderQuiz()
	request({ action = "answer", runId = run.runId, index = questionIndex, value = value })
end

local function nextQuestion()
	if not run or not feedback[questionIndex] then
		return
	end
	if questionIndex < #run.questions then
		questionIndex += 1
		renderQuiz()
	elseif result then
		renderResults()
	else
		waitingForResult = true
		feedbackNext.Text = "Loading..."
	end
end

local function quitRun()
	if run then
		request({ action = "quit", runId = run.runId })
	end
	resetRun()
	show("home")
	renderHome()
end

local function handleUpdate(payload)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.kind

	if kind == "status" then
		status = payload
		if currentScreen == "home" then
			renderHome()
		end
	elseif kind == "error" then
		setHomeError(payload.message)
		show("home")
	elseif kind == "run" then
		resetRun()
		run = payload
		setHomeError(nil)
		buildFactBars(#run.facts)
		buildQuizPips(#run.questions)
		show("facts")
		goToFact(1)
	elseif kind == "feedback" then
		if run and payload.runId == run.runId then
			payload.chosen = pendingAnswer
			pendingAnswer = nil
			feedback[payload.index] = payload
			renderQuiz()
		end
	elseif kind == "closed" then
		-- The server ended the run because the player left the pad.
		resetRun()
		screenGui.Enabled = false
	elseif kind == "result" then
		if run and payload.runId == run.runId then
			result = payload
			status = payload.status
			if waitingForResult then
				renderResults()
			end
		end
	end
end

-- ---------------------------------------------------------------------------
-- Pad detection. Mirrors the server: horizontal footprint only, and the
-- lobby's exit grace before the panel closes. The server ends a run on its
-- own when the player leaves.
-- ---------------------------------------------------------------------------

local function isOnPad()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	for _, zone in CollectionService:GetTagged("TriviaZone") do
		if zone:IsA("BasePart") then
			local localPosition = zone.CFrame:PointToObjectSpace(root.Position)
			local half = zone.Size / 2
			if localPosition.Y >= -half.Y and math.abs(localPosition.X) <= half.X and math.abs(localPosition.Z) <= half.Z then
				return true
			end
		end
	end
	return false
end

local function watchPad()
	local wasOnPad = false
	local offPadFor = 0
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.2 then
			return
		end
		local step = elapsed
		elapsed = 0
		local onPad = isOnPad()
		-- Open on stepping on. Closing the panel while standing on the pad
		-- keeps it closed until the player steps off and back on.
		if onPad and not wasOnPad then
			openPanel()
		end
		-- Close after staying off the pad for the exit grace, like a queue.
		if onPad then
			offPadFor = 0
		else
			offPadFor += step
			if screenGui.Enabled and offPadFor >= GameConfig.LobbyPlatformExitGrace then
				closePanel()
			end
		end
		wasOnPad = onPad
	end)
end

-- ---------------------------------------------------------------------------
-- Init
-- ---------------------------------------------------------------------------

function TriviaController.Init()
	requestRemote = Net.get("TriviaRequest")
	local updateRemote = Net.get("TriviaUpdate")
	if not requestRemote or not updateRemote then
		warn("[TriviaController] Trivia remotes are unavailable")
		return
	end
	updateRemote.OnClientEvent:Connect(handleUpdate)

	homeClose.Activated:Connect(closePanel)
	startButton.Activated:Connect(function()
		setHomeError(nil)
		request({ action = "start" })
	end)
	factQuit.Activated:Connect(quitRun)
	factBack.Activated:Connect(function()
		goToFact(factIndex - 1)
	end)
	factNext.Activated:Connect(function()
		if factIndex < #run.facts then
			goToFact(factIndex + 1)
		else
			startQuiz()
		end
	end)
	factSkip.Activated:Connect(startQuiz)
	trueButton.Activated:Connect(function()
		answer(true)
	end)
	falseButton.Activated:Connect(function()
		answer(false)
	end)
	feedbackNext.Activated:Connect(nextQuestion)
	playAgain.Activated:Connect(function()
		request({ action = "start" })
	end)
	backToLobby.Activated:Connect(closePanel)

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
	updateScale()
	watchPad()
end

return TriviaController
