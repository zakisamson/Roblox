--[[
	TriviaController
	UI for the solo Trivia Mode. It opens when the player steps onto the
	TRIVIA pad and renders what TriviaService sends:
	Home -> 10 facts (skippable) -> 5 True/False questions with explanations
	-> Results. Scores, rewards and streaks are decided by the server only.

	Visual style follows the Ranked Race UI (navy panels, Bangers headings,
	Gotham text). Purple is Trivia's own accent; every other colour keeps one
	meaning: green = TRUE/correct, red = FALSE/wrong, gold = headings and
	rewards, blue/green = main actions, silver = secondary actions.

	Layout is built for a fixed 960 x 680 stage and scaled to the screen with
	a UIScale.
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

-- Palette shared with the Ranked Race UI.
local C = {
	Darkest = Color3.fromRGB(7, 10, 18),
	Panel = Color3.fromRGB(25, 31, 47),
	PanelLight = Color3.fromRGB(39, 48, 67),
	White = Color3.fromRGB(255, 255, 255),
	Muted = Color3.fromRGB(205, 211, 222),
	Gold = Color3.fromRGB(255, 211, 25),
	Green = Color3.fromRGB(17, 200, 46),
	Red = Color3.fromRGB(226, 31, 40),
	Blue = Color3.fromRGB(20, 111, 245),
	Purple = Color3.fromRGB(150, 110, 230),
	Orange = Color3.fromRGB(222, 111, 17),
	Silver = Color3.fromRGB(190, 198, 212),
}

-- Design tokens (px on the 960 x 680 stage).
local T = {
	PanelRadius = 14,
	ButtonRadius = 10,
	PanelStroke = 2,
	ButtonHeight = 52,
	PanelPadding = 24,
	SectionSpacing = 14,
}

local FONT_HEADING = Enum.Font.Bangers -- H1 / H2
local FONT_TITLE = Enum.Font.GothamBlack -- H3: questions, fact headlines
local FONT_BODY = Enum.Font.GothamBold -- body and captions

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

local function stack(parent, gap, horizontal, centered)
	return new("UIListLayout", {
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = if horizontal or centered then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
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
		Font = font or FONT_BODY,
		TextColor3 = color or C.White,
		TextWrapped = true,
		RichText = true,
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

-- "primary" = blue navigation, "go" = green main action, "secondary" = silver.
local function setButtonKind(instance, kind)
	local stroke = instance:FindFirstChildOfClass("UIStroke")
	if kind == "secondary" then
		instance.BackgroundColor3 = C.PanelLight
		instance.TextColor3 = C.White
		stroke.Enabled = true
	else
		instance.BackgroundColor3 = if kind == "go" then C.Green else C.Blue
		instance.TextColor3 = C.White
		stroke.Enabled = false
	end
end

local function button(parent, content, kind, size, position)
	local instance = new("TextButton", {
		Text = content,
		TextSize = 18,
		Font = FONT_TITLE,
		AutoButtonColor = true,
		Size = size,
		Position = position or UDim2.new(),
	}, parent)
	corner(instance, T.ButtonRadius)
	outline(instance, C.Silver, T.PanelStroke)
	setButtonKind(instance, kind)
	return instance
end

local function closeButton(parent, position)
	local instance = button(parent, "X", "secondary", UDim2.fromOffset(44, 44), position)
	instance.TextSize = 18
	return instance
end

-- Navy panel. Trivia panels carry the purple accent outline.
local function panel(parent, props, accent)
	local instance = box(parent, props)
	instance.BackgroundTransparency = 0
	instance.BackgroundColor3 = C.Panel
	corner(instance, T.PanelRadius)
	outline(instance, accent or C.PanelLight, T.PanelStroke)
	return instance
end

-- Purple "extra fact" call-out with a light bulb.
local function extraPanel(parent)
	local frame = box(parent, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.8,
		BackgroundColor3 = C.Purple,
	})
	corner(frame, 12)
	outline(frame, C.Purple, T.PanelStroke)
	padding(frame, 12, 14)
	local label = text(frame, "", 15, FONT_BODY, C.White)
	return frame, label
end

-- A check or a cross drawn from two rotated bars, so it never depends on a
-- font having the glyph (Gotham and Bangers render ✕ as a missing box).
-- Switch it with setMark(holder, bars, "check" | "cross" | nil).
local MARK_BARS = {
	-- { centre x, centre y, length, angle } in fractions of the holder
	check = { { 0.36, 0.6, 0.3, 45 }, { 0.6, 0.5, 0.56, -48 } },
	cross = { { 0.5, 0.5, 0.62, 45 }, { 0.5, 0.5, 0.62, -45 } },
}

local function markHolder(parent, size, color, props)
	local holder = box(parent, { Size = UDim2.fromOffset(size, size) })
	for key, value in props or {} do
		holder[key] = value
	end
	local thickness = math.max(3, math.floor(size * 0.13))
	local bars = {}
	for i = 1, 2 do
		local bar = box(holder, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
		})
		corner(bar, thickness)
		bars[i] = bar
	end
	holder:SetAttribute("Thickness", thickness)
	return holder, bars
end

local function setMark(holder, bars, kind)
	holder.Visible = kind ~= nil
	if not kind then
		return
	end
	local thickness = holder:GetAttribute("Thickness")
	for i, spec in MARK_BARS[kind] do
		local bar = bars[i]
		bar.Position = UDim2.fromScale(spec[1], spec[2])
		bar.Size = UDim2.new(spec[3], thickness, 0, thickness)
		bar.Rotation = spec[4]
	end
end

-- Round badge with a check or a cross.
local function badge(parent, size)
	local frame = box(parent, { Name = "Badge", Size = UDim2.fromOffset(size, size), BackgroundTransparency = 0 })
	corner(frame, size)
	local holder, bars = markHolder(frame, size, C.White)
	return frame, { holder = holder, bars = bars }
end

local function paintBadge(frame, mark, correct)
	frame.BackgroundColor3 = if correct then C.Green else C.Red
	setMark(mark.holder, mark.bars, if correct then "check" else "cross")
end

local function hex(color)
	return string.format("#%02X%02X%02X", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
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

-- Light enough that the lobby stays visible behind the panel.
box(screenGui, { Name = "Backdrop", BackgroundTransparency = 0.55, BackgroundColor3 = C.Darkest })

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

local function makePips(parent, count, diameter)
	local pips = {}
	for i = 1, count do
		local pip = box(parent, {
			Size = UDim2.fromOffset(diameter, diameter),
			BackgroundTransparency = 0,
			BackgroundColor3 = C.Darkest,
		})
		corner(pip, diameter)
		outline(pip, C.Gold, T.PanelStroke)
		pips[i] = pip
	end
	return pips
end

-- ---------------------------------------------------------------------------
-- Home
-- ---------------------------------------------------------------------------

local home = column("Home")
local homeCard = panel(home, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(620, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
}, C.Purple)
padding(homeCard, T.PanelPadding + 4, T.PanelPadding + 4)
stack(homeCard, T.SectionSpacing)

local homeHeader = box(homeCard, { Size = UDim2.new(1, 0, 0, 48) })
text(homeHeader, "TRIVIA", 46, FONT_HEADING, C.Gold, {
	Size = UDim2.new(0, 150, 1, 0),
	AutomaticSize = Enum.AutomaticSize.None,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local modeChip = text(homeHeader, "SOLO · NO TIMER", 12, FONT_TITLE, C.White, {
	Position = UDim2.new(0, 128, 0.5, -12),
	Size = UDim2.fromOffset(0, 24),
	AutomaticSize = Enum.AutomaticSize.X,
	TextWrapped = false,
	TextYAlignment = Enum.TextYAlignment.Center,
	BackgroundTransparency = 0,
	BackgroundColor3 = C.Purple,
})
corner(modeChip, 12)
padding(modeChip, 0, 10)
local coinsLabel = text(homeHeader, "0 coins", 17, FONT_TITLE, C.Gold, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -56, 0, 0),
	Size = UDim2.new(0, 160, 1, 0),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local homeClose = closeButton(homeHeader, UDim2.new(1, -44, 0, 2))
homeClose.Name = "Close"

local homeIntro = text(homeCard, "", 17, FONT_BODY, C.Muted)

local steps = box(homeCard, { Size = UDim2.new(1, 0, 0, 108) })
stack(steps, 12, true)
local function step(number, title, subtitle)
	local tile = box(steps, { Size = UDim2.new(1 / 3, -8, 1, 0), BackgroundTransparency = 0, BackgroundColor3 = C.PanelLight })
	corner(tile, 12)
	padding(tile, 12, 14)
	stack(tile, 2)
	text(tile, number, 32, FONT_HEADING, C.Purple)
	local titleLabel = text(tile, title, 15, FONT_TITLE, C.White)
	local subLabel = text(tile, subtitle, 13, FONT_BODY, C.Muted)
	return titleLabel, subLabel
end
local step1Title = step("1", "", "Random themes")
local step2Title = step("2", "", "With explanations")
local step3Title, step3Sub = step("3", "", "")

local rewardRow = box(homeCard, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 0,
	BackgroundColor3 = C.Darkest,
})
corner(rewardRow, 12)
padding(rewardRow, 14, 16)
stack(rewardRow, 6)
local rewardHeading = text(rewardRow, "DAILY REWARDS USED UP", 30, FONT_HEADING, C.Gold, { Visible = false })
local rewardLine = box(rewardRow, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
stack(rewardLine, 14, true)
local homePips = box(rewardLine, { Size = UDim2.fromOffset(84, 24) })
stack(homePips, 6, true)
local homeRewardLabel = text(rewardLine, "", 15, FONT_BODY, C.White, { Size = UDim2.new(1, -98, 0, 0) })

local homeError = text(homeCard, "", 15, FONT_BODY, C.Red, { Visible = false })
local startButton = button(homeCard, "Start", "go", UDim2.new(1, 0, 0, 56))
startButton.Name = "Start"
startButton.TextSize = 22

box(homeCard, { Size = UDim2.new(1, 0, 0, 2), BackgroundTransparency = 0, BackgroundColor3 = C.PanelLight })

local statsRow = box(homeCard, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
stack(statsRow, 12, true).VerticalAlignment = Enum.VerticalAlignment.Top
local function stat(caption)
	local tile = box(statsRow, { Size = UDim2.new(1 / 3, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	stack(tile, 2)
	text(tile, caption, 12, FONT_BODY, C.Muted)
	local value = text(tile, "0", 24, FONT_TITLE, C.White)
	return value, tile
end
local streakValue, streakTile = stat("DAILY STREAK")
local streakNote = text(streakTile, "", 12, FONT_BODY, C.Gold)
local learnedValue = stat("FACTS LEARNED")
local perfectValue = stat("PERFECT RUNS")

local homePipList = makePips(homePips, 3, 24)

-- ---------------------------------------------------------------------------
-- Facts
-- ---------------------------------------------------------------------------

local factScreen = column("Facts")
factScreen.Position = UDim2.new(0.5, 0, 0, 30)

local factCounter = text(factScreen, "FACT 1 / 10", 30, FONT_HEADING, C.White, {
	Position = UDim2.fromOffset(0, 40),
	Size = UDim2.fromOffset(140, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local factBars = box(factScreen, { Position = UDim2.fromOffset(152, 58), Size = UDim2.fromOffset(COLUMN_WIDTH - 152 - 64, 8) })
stack(factBars, 6, true)
local factQuit = closeButton(factScreen, UDim2.fromOffset(COLUMN_WIDTH - 44, 40))
factQuit.Name = "Close"

local factCard = panel(factScreen, { Position = UDim2.fromOffset(0, 100), Size = UDim2.fromOffset(COLUMN_WIDTH, 380) }, C.Purple)
local visual = box(factCard, {
	Position = UDim2.fromOffset(T.PanelPadding, T.PanelPadding),
	Size = UDim2.fromOffset(320, 380 - T.PanelPadding * 2),
	BackgroundTransparency = 0,
	BackgroundColor3 = C.PanelLight,
})
corner(visual, 12)
padding(visual, 18)
local visualLabel = text(visual, "", 14, FONT_BODY, C.Muted, {
	Size = UDim2.fromScale(1, 1),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local factTextX = T.PanelPadding + 320 + 28
local factText = box(factCard, {
	Position = UDim2.fromOffset(factTextX, T.PanelPadding),
	Size = UDim2.fromOffset(COLUMN_WIDTH - factTextX - T.PanelPadding, 380 - T.PanelPadding * 2),
})
stack(factText, T.SectionSpacing)
local themeChip = text(factText, "", 12, FONT_TITLE, C.White, {
	Size = UDim2.fromOffset(0, 26),
	AutomaticSize = Enum.AutomaticSize.X,
	TextWrapped = false,
	TextYAlignment = Enum.TextYAlignment.Center,
	BackgroundTransparency = 0,
	BackgroundColor3 = C.Purple,
})
corner(themeChip, 13)
padding(themeChip, 0, 12)
local factHeadline = text(factText, "", 28, FONT_TITLE, C.White)
local factBody = text(factText, "", 17, FONT_BODY, C.Muted)
local factExtraPanel, factExtra = extraPanel(factText)

local bottomY = 500
local factBack = button(factScreen, "Back", "secondary", UDim2.fromOffset(120, T.ButtonHeight), UDim2.fromOffset(0, bottomY))
text(factScreen, "Remember these: the quiz is about them.", 14, FONT_BODY, C.Muted, {
	Position = UDim2.fromOffset(132, bottomY),
	Size = UDim2.fromOffset(330, T.ButtonHeight),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local factSkip = button(factScreen, "Skip to quiz", "secondary", UDim2.fromOffset(170, T.ButtonHeight), UDim2.fromOffset(COLUMN_WIDTH - 190 - 12 - 170, bottomY))
local factNext = button(factScreen, "Next fact", "primary", UDim2.fromOffset(190, T.ButtonHeight), UDim2.fromOffset(COLUMN_WIDTH - 190, bottomY))
factBack.Name = "Back"
factSkip.Name = "Skip"
factNext.Name = "Next"

-- ---------------------------------------------------------------------------
-- Quiz
-- ---------------------------------------------------------------------------

local quizScreen = column("Quiz")

local quizCounter = text(quizScreen, "QUESTION 1 / 5", 30, FONT_HEADING, C.White, {
	Position = UDim2.fromOffset(0, 40),
	Size = UDim2.fromOffset(200, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local quizPips = box(quizScreen, { Position = UDim2.fromOffset(212, 56), Size = UDim2.fromOffset(COLUMN_WIDTH - 212 - 110, 12) })
stack(quizPips, 8, true)
text(quizScreen, "NO TIMER", 13, FONT_BODY, C.Muted, {
	Position = UDim2.fromOffset(COLUMN_WIDTH - 96, 40),
	Size = UDim2.fromOffset(96, 44),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local statementCard = panel(quizScreen, { Position = UDim2.fromOffset(0, 100), Size = UDim2.fromOffset(COLUMN_WIDTH, 150) }, C.Purple)
padding(statementCard, T.PanelPadding, 36)
local statementLabel = text(statementCard, "", 28, FONT_TITLE, C.White, {
	Size = UDim2.fromScale(1, 1),
	AutomaticSize = Enum.AutomaticSize.None,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})

-- TRUE / FALSE are the biggest elements on the screen: they are the game.
local ANSWER_SIZE = Vector2.new(330, 112)
local ANSWER_GAP = 24
local answerMarks = {}
local function answerButton(label, x)
	local instance = button(quizScreen, label, "primary", UDim2.fromOffset(ANSWER_SIZE.X, ANSWER_SIZE.Y), UDim2.fromOffset(x, 272))
	instance.Font = FONT_HEADING
	instance.TextSize = 54
	instance.Name = label
	local stroke = instance:FindFirstChildOfClass("UIStroke")
	stroke.Color = C.White
	stroke.Thickness = 4
	local holder, bars = markHolder(instance, 40, C.White, {
		Name = "Mark",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -26, 0.5, 0),
	})
	setMark(holder, bars, nil)
	answerMarks[instance] = { holder = holder, bars = bars }
	return instance
end
local answerLeft = (COLUMN_WIDTH - ANSWER_SIZE.X * 2 - ANSWER_GAP) / 2
local trueButton = answerButton("TRUE", answerLeft)
local falseButton = answerButton("FALSE", answerLeft + ANSWER_SIZE.X + ANSWER_GAP)

local quizHint = text(quizScreen, "Take your time. Your answer locks after one tap.", 15, FONT_BODY, C.Muted, {
	Position = UDim2.fromOffset(0, 408),
	TextXAlignment = Enum.TextXAlignment.Center,
})

local feedbackPanel = panel(quizScreen, {
	Name = "Feedback",
	Position = UDim2.fromOffset(0, 404),
	Size = UDim2.fromOffset(COLUMN_WIDTH, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Visible = false,
})
local feedbackStroke = feedbackPanel:FindFirstChildOfClass("UIStroke")
feedbackStroke.Thickness = 3
padding(feedbackPanel, 20)
stack(feedbackPanel, 16, true)
local feedbackBadge, feedbackMark = badge(feedbackPanel, 48)
local feedbackText = box(feedbackPanel, {
	Size = UDim2.fromOffset(COLUMN_WIDTH - 40 - 48 - 16 - 16 - 200, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
})
stack(feedbackText, 8)
local feedbackTitle = text(feedbackText, "", 34, FONT_HEADING, C.Green)
local feedbackAnswer = text(feedbackText, "", 18, FONT_TITLE, C.White)
local feedbackWhy = text(feedbackText, "", 16, FONT_BODY, C.White)
local feedbackExtraPanel, feedbackExtra = extraPanel(feedbackText)
local feedbackNext = button(feedbackPanel, "Next question", "primary", UDim2.fromOffset(200, T.ButtonHeight))
feedbackNext.Name = "Next"

-- ---------------------------------------------------------------------------
-- Results
-- ---------------------------------------------------------------------------

local resultScreen = column("Results")
-- Short enough to clear Roblox's top bar on a 16:9 screen.
local RESULT_HEIGHT = 572
local resultCard = panel(resultScreen, {
	Name = "Card",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(900, RESULT_HEIGHT),
}, C.Purple)

local LEFT_WIDTH = 330
local resultLeft = box(resultCard, { Position = UDim2.fromOffset(32, 28), Size = UDim2.fromOffset(LEFT_WIDTH, 420) })
stack(resultLeft, 6)
text(resultLeft, "RESULTS", 26, FONT_HEADING, C.Muted)
local scoreLabel = text(resultLeft, "0 / 5", 104, FONT_HEADING, C.White)
local verdictLabel = text(resultLeft, "", 32, FONT_HEADING, C.White)
local resultMeta = text(resultLeft, "", 14, FONT_BODY, C.Muted)
box(resultLeft, { Size = UDim2.new(1, 0, 0, 6) })
local rewardBox = box(resultLeft, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 0,
	BackgroundColor3 = C.Darkest,
})
corner(rewardBox, 12)
local rewardStroke = outline(rewardBox, C.Gold, T.PanelStroke)
padding(rewardBox, 14, 16)
stack(rewardBox, 6)
local rewardTitle = text(rewardBox, "", 44, FONT_HEADING, C.Gold)
local rewardBody = text(rewardBox, "", 14, FONT_BODY, C.White)
local rewardPipRow = box(rewardBox, { Size = UDim2.new(1, 0, 0, 20) })
stack(rewardPipRow, 6, true)
local resultPips = makePips(rewardPipRow, 3, 18)
local rewardCount = text(rewardPipRow, "", 13, FONT_BODY, C.Muted, {
	Size = UDim2.fromOffset(200, 20),
	AutomaticSize = Enum.AutomaticSize.None,
	TextYAlignment = Enum.TextYAlignment.Center,
})

local playAgain = button(resultCard, "Play again (new facts)", "go", UDim2.fromOffset(LEFT_WIDTH, T.ButtonHeight), UDim2.new(0, 32, 1, -28 - T.ButtonHeight * 2 - 10))
local backToLobby = button(resultCard, "Back to lobby", "secondary", UDim2.fromOffset(LEFT_WIDTH, T.ButtonHeight), UDim2.new(0, 32, 1, -28 - T.ButtonHeight))
playAgain.Name = "PlayAgain"
backToLobby.Name = "BackToLobby"

local RIGHT_X = 32 + LEFT_WIDTH + 36
local RIGHT_WIDTH = 900 - RIGHT_X - 32
local reviewTitle = text(resultCard, "", 28, FONT_HEADING, C.White, { Position = UDim2.fromOffset(RIGHT_X, 28), Size = UDim2.fromOffset(RIGHT_WIDTH, 0) })
local reviewList = new("ScrollingFrame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(RIGHT_X, 72),
	Size = UDim2.fromOffset(RIGHT_WIDTH, RESULT_HEIGHT - 72 - 28),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = C.Silver,
}, resultCard)
stack(reviewList, 10)
-- Room for the row outlines, which the scrolling frame would otherwise clip.
new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2) }, reviewList)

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
		pip.BackgroundColor3 = if i <= used then C.Gold else C.Darkest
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

	coinsLabel.Text = `{s.coins} COINS`
	homeIntro.Text = `Learn {s.factsPerRun} random facts, then answer {s.questionsPerRun} True or False questions about them.`
	step1Title.Text = `Read {s.factsPerRun} facts`
	step2Title.Text = `Answer {s.questionsPerRun} T/F`
	step3Title.Text = `{s.questionsPerRun}/{s.questionsPerRun} = +{s.rewardCoins} coins`
	step3Sub.Text = `Max {s.dailyLimit} a day + streak bonus`

	paintPips(homePipList, s.rewardsUsed)
	rewardHeading.Visible = capped
	if capped then
		local left = s.nextResetAt - Workspace:GetServerTimeNow()
		homeRewardLabel.Text = `You can still play for fun. Rewards reset at 00:00 UTC (in {formatDuration(left)}).`
		startButton.Text = "Play for fun"
	else
		local bonusText = if s.streakBonus > 0 then ` (incl. +{s.streakBonus} streak bonus)` else ""
		homeRewardLabel.Text = `{s.dailyLimit - s.rewardsUsed} of {s.dailyLimit} rewards left today. Each perfect run = <font color="{hex(C.Gold)}">+{perRun} coins</font>{bonusText}.`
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
	factCounter.Text = `FACT {factIndex} / {total}`
	for i, bar in factBarList do
		bar.BackgroundColor3 = if i <= factIndex then C.Purple else C.PanelLight
	end
	themeChip.Text = string.upper(entry.theme)
	factHeadline.Text = entry.headline
	factBody.Text = entry.body
	factExtra.Text = if entry.extra ~= "" then `💡 <b>Did you know?</b> {entry.extra}` else ""
	factExtraPanel.Visible = entry.extra ~= ""
	visualLabel.Text = `Illustration:\n{entry.visual}`
	factBack.Visible = factIndex > 1
	factSkip.Visible = factIndex < total
	local last = factIndex >= total
	factNext.Text = if last then "Start quiz" else "Next fact"
	setButtonKind(factNext, if last then "go" else "primary")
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
			BackgroundColor3 = C.PanelLight,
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
			BackgroundColor3 = C.PanelLight,
		})
		corner(pip, 6)
		outline(pip, C.White, T.PanelStroke)
		quizPipList[i] = pip
	end
end

-- Before answering TRUE is green and FALSE red. After answering, colour
-- means right or wrong: the correct answer turns green with a check, a wrong
-- pick stays red with a cross, and the other button fades out.
local function paintAnswer(buttonInstance, value, answered, pending)
	local stroke = buttonInstance:FindFirstChildOfClass("UIStroke")
	local mark = answerMarks[buttonInstance]
	if not answered then
		buttonInstance.BackgroundColor3 = if value then C.Green else C.Red
		buttonInstance.TextColor3 = C.White
		stroke.Enabled = pending == value
		setMark(mark.holder, mark.bars, nil)
	elseif value == answered.answer then
		buttonInstance.BackgroundColor3 = C.Green
		buttonInstance.TextColor3 = C.White
		stroke.Enabled = true
		setMark(mark.holder, mark.bars, "check")
	elseif value == answered.chosen then
		buttonInstance.BackgroundColor3 = C.Red
		buttonInstance.TextColor3 = C.White
		stroke.Enabled = false
		setMark(mark.holder, mark.bars, "cross")
	else
		buttonInstance.BackgroundColor3 = C.PanelLight
		buttonInstance.TextColor3 = C.Muted
		stroke.Enabled = false
		setMark(mark.holder, mark.bars, nil)
	end
end

local pendingAnswer = nil -- the value sent for the current question

local function renderQuiz()
	if not run then
		return
	end
	local total = #run.questions
	local fb = feedback[questionIndex]
	quizCounter.Text = `QUESTION {questionIndex} / {total}`
	statementLabel.Text = run.questions[questionIndex].statement

	for i, pip in quizPipList do
		local stroke = pip:FindFirstChildOfClass("UIStroke")
		local entry = feedback[i]
		if entry then
			pip.BackgroundColor3 = if entry.correct then C.Green else C.Red
			stroke.Enabled = false
		else
			pip.BackgroundColor3 = C.PanelLight
			stroke.Enabled = i == questionIndex
		end
	end

	local answered = fb and { answer = fb.answer, chosen = fb.chosen }
	paintAnswer(trueButton, true, answered, pendingAnswer)
	paintAnswer(falseButton, false, answered, pendingAnswer)
	trueButton.AutoButtonColor = not fb and pendingAnswer == nil
	falseButton.AutoButtonColor = trueButton.AutoButtonColor

	feedbackPanel.Visible = fb ~= nil
	quizHint.Visible = fb == nil
	if fb then
		local tone = if fb.correct then C.Green else C.Red
		feedbackStroke.Color = tone
		paintBadge(feedbackBadge, feedbackMark, fb.correct)
		feedbackTitle.Text = if fb.correct then "CORRECT!" else "NOT QUITE"
		feedbackTitle.TextColor3 = tone
		feedbackAnswer.Text = `The answer is {if fb.answer then "TRUE" else "FALSE"}.`
		feedbackAnswer.Visible = not fb.correct
		feedbackWhy.Text = `<b>Why:</b> {fb.why}`
		feedbackExtra.Text = if fb.extra ~= "" then `💡 <b>Extra fact:</b> {fb.extra}` else ""
		feedbackExtraPanel.Visible = fb.extra ~= ""
		local last = questionIndex >= total
		feedbackNext.Text = if last then "See results" else "Next question"
		setButtonKind(feedbackNext, if last then "go" else "primary")
	end
end

local function reviewRow(entry)
	local tone = if entry.correct then C.Green else C.Red
	local row = box(reviewList, {
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.PanelLight,
	})
	corner(row, 12)
	outline(row, tone, T.PanelStroke)
	padding(row, 10, 14)
	stack(row, 4)
	local mark = if entry.correct then "CORRECT" else "WRONG"
	text(row, `<font color="{hex(tone)}">{mark}</font> · {entry.statement}`, 14, FONT_TITLE, C.White)
	text(row, `Answer: <b>{if entry.answer then "TRUE" else "FALSE"}</b>. {entry.why}`, 13, FONT_BODY, C.Muted)
end

local function renderResults()
	local r = result
	if not r then
		return
	end
	local s = r.status
	status = s

	scoreLabel.Text = `{r.score} / {r.total}`
	scoreLabel.TextColor3 = if r.perfect then C.Gold else C.White
	verdictLabel.Text = if r.perfect then "PERFECT RUN!" elseif r.score >= 3 then "NICE TRY!" else "KEEP EXPLORING!"
	verdictLabel.TextColor3 = if r.perfect then C.Gold else C.White
	resultMeta.Text = `Facts seen this run: {r.factsSeen} / {r.factsTotal}\nDaily streak: {s.streak} {if s.streak == 1 then "day" else "days"}`

	local earned = r.coinsAwarded > 0
	rewardBox.BackgroundColor3 = if earned then C.Darkest else C.PanelLight
	rewardStroke.Enabled = earned
	rewardTitle.Font = if earned then FONT_HEADING else FONT_TITLE
	rewardTitle.TextSize = if earned then 44 else 20
	rewardTitle.TextColor3 = if earned then C.Gold else C.White
	rewardBody.TextColor3 = if earned then C.White else C.Muted
	if earned then
		rewardTitle.Text = `+{r.coinsAwarded} COINS`
		rewardBody.Text = if r.streakBonus > 0
			then `Perfect run! {r.baseCoins} coins + {r.streakBonus} streak bonus.`
			else "Perfect run! Reward added to your balance."
	elseif r.rewardCapped then
		rewardTitle.Text = "Perfect, no coins"
		rewardBody.Text = `You already used all {s.dailyLimit} rewards today. Rewards reset at 00:00 UTC.`
	elseif s.rewardsUsed >= s.dailyLimit then
		rewardTitle.Text = "No coins this time"
		rewardBody.Text = "Today's rewards are used up. Keep playing for fun; rewards reset at 00:00 UTC."
	else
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
	reviewTitle.Text = if r.perfect then "ALL CORRECT · QUICK RECAP" else "REVIEW YOUR MISTAKES"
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
