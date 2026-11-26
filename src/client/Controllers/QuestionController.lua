--[[
	QuestionController
	Shows the player's own question and sends exactly one answer per question
	(SDD §2.3 / §10.3). The server remains the only source of truth.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local QuestionController = {}

local ui = nil
local audio = nil
local currentQuestion = nil
local submitted = false

function QuestionController.Init(uiController, audioController)
	ui = uiController
	audio = audioController

	local questionUpdate = Net.get("QuestionUpdate")
	local answerFeedback = Net.get("AnswerFeedback")
	local submitAnswer = Net.get("SubmitAnswer")

	if questionUpdate then
		questionUpdate.OnClientEvent:Connect(function(payload)
			currentQuestion = payload
			submitted = false

			ui.SetLobbyVisible(false)
			ui.ShowHud(true)
			ui.SetRound(payload.round or 1)
			ui.SetQuestionCounter(payload.questionNumber or 1, payload.roundQuestionTotal or 1)
			ui.SetQuestion(payload.statement, payload.category)
			ui.ResetAnswers()
			ui.SetAnswersEnabled(true)
			ui.SetQuestionDeadline(payload.deadline, payload.duration)
		end)
	end

	if submitAnswer then
		ui.SetAnswerHandler(function(answer)
			if not currentQuestion or submitted then
				return
			end
			submitted = true
			submitAnswer:FireServer({
				questionId = currentQuestion.questionId,
				answer = answer,
			})
		end)
	end

	ui.SetTimeoutHandler(function()
		submitted = true
		ui.SetAnswersEnabled(false)
		ui.ShowFeedback("wrong", "TIME'S UP")
	end)

	if answerFeedback then
		answerFeedback.OnClientEvent:Connect(function(payload)
			ui.SetAnswersEnabled(false)

			if payload.isCorrect then
				audio.Play("AnswerCorrect")
				ui.ShowFeedback("correct", string.format("CORRECT  +%d", payload.earnedPoints or 0))

				if payload.healed then
					task.delay(0.9, function()
						ui.ShowFeedback("correct", "HP RESTORED  ♥")
					end)
				end
			elseif payload.timedOut then
				audio.Play("AnswerWrong")
				ui.ShowFeedback("wrong", "TIME'S UP  -1 HP")
			else
				audio.Play("AnswerWrong")
				ui.ShowFeedback("wrong", "WRONG  -1 HP")
			end
		end)
	end
end

return QuestionController
