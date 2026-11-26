--[[
	MatchController
	Translates server match state and player state into UI state (SDD §9).
	It never decides gameplay outcomes. Lobby and mode-panel presentation is
	owned by the Lobby controllers (Lobby & Mode Selection SDD v1.0).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local localPlayer = Players.LocalPlayer

local MatchController = {}

local ui = nil
local audio = nil
local eliminated = false
local spectating = false
local currentState = "WAITING"

local function leaveMatchUi()
	ui.ShowHud(false)
	ui.HideRoundIntro()
	ui.SetAnswersEnabled(false)
	ui.ClearQuestionDeadline()
end

local function handleMatchUpdate(payload)
	ui.SetRound(payload.round or 1)
	ui.SetQuestionCounter(payload.questionNumber or 0, payload.roundQuestionTotal or 0)

	local matchState = payload.state
	currentState = matchState

	-- Snapshot updates tell a client whether it is actually in the running
	-- match. Players who join mid-match wait in the lobby until the next one.
	if payload.snapshot then
		spectating = payload.participating == false
		if spectating then
			ui.HideResults()
		end
	elseif matchState == "WAITING" then
		spectating = false
	end

	if matchState == "WAITING" then
		eliminated = false
		ui.HideResults()
		ui.HideEliminated()
		leaveMatchUi()
	elseif matchState == "STARTING" then
		eliminated = false
		ui.HideResults()
		ui.HideEliminated()
		leaveMatchUi()
	elseif matchState == "ROUND_INTRO" then
		ui.HideResults()
		ui.ShowHud(false)
		ui.SetAnswersEnabled(false)
		ui.ClearQuestionDeadline()
		if not eliminated and not spectating then
			ui.ShowRoundIntro(payload.round or 1)
		else
			ui.HideRoundIntro()
		end
	elseif matchState == "QUESTION_START" then
		ui.HideRoundIntro()
		ui.HideResults()
		if not eliminated and not spectating then
			ui.ShowHud(true)
		end
	elseif matchState == "QUESTION_ACTIVE" then
		ui.HideRoundIntro()
		ui.HideResults()
		if not eliminated and not spectating then
			ui.ShowHud(true)
			ui.SetQuestionDeadline(payload.deadline, payload.duration or 1)
		end
	elseif matchState == "QUESTION_EVALUATION" then
		ui.SetAnswersEnabled(false)
	elseif matchState == "ELIMINATION" then
		ui.SetAnswersEnabled(false)
	elseif matchState == "MATCH_END" then
		ui.HideRoundIntro()
		ui.SetAnswersEnabled(false)
		ui.ClearQuestionDeadline()
	elseif matchState == "RESULTS" then
		ui.HideRoundIntro()
		ui.ShowHud(false)
		ui.SetAnswersEnabled(false)
	elseif matchState == "RETURN_TO_LOBBY" then
		eliminated = false
		ui.HideResults()
		ui.HideEliminated()
		leaveMatchUi()
	end
end

local function handlePlayerState(payload)
	ui.SetHealth(payload.health or 0, payload.maxHealth or 3)
	ui.SetScore(payload.score or 0)
	ui.SetStreak(payload.streak or 0, payload.multiplier or 1)

	if payload.status == "ELIMINATED" then
		eliminated = true
		ui.SetAnswersEnabled(false)
		ui.ShowEliminated()
		ui.ShowHud(false)
	end
end

function MatchController.Init(uiController, audioController)
	ui = uiController
	audio = audioController

	ui.SetAnswersEnabled(false)

	local matchUpdate = Net.get("MatchUpdate")
	local playerStateUpdate = Net.get("PlayerStateUpdate")
	local eliminationEvent = Net.get("EliminationEvent")
	local resultsUpdate = Net.get("ResultsUpdate")

	if matchUpdate then
		matchUpdate.OnClientEvent:Connect(handleMatchUpdate)
	end

	if playerStateUpdate then
		playerStateUpdate.OnClientEvent:Connect(handlePlayerState)
	end

	if eliminationEvent then
		eliminationEvent.OnClientEvent:Connect(function(payload)
			if payload.playerUserId == localPlayer.UserId then
				eliminated = true
				ui.SetAnswersEnabled(false)
				ui.ShowEliminated()
				ui.ShowHud(false)
				audio.Play("Eliminated")
			end
		end)
	end

	if resultsUpdate then
		resultsUpdate.OnClientEvent:Connect(function(payload)
			eliminated = false
			ui.ShowResults(payload)
			audio.Play(if (payload.yourRank or 99) <= 3 then "Victory" else "AnswerCorrect")
		end)
	end
end

function MatchController.GetState()
	return currentState
end

function MatchController.IsSpectating()
	return spectating
end

return MatchController
