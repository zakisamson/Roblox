--[[
	RankedRaceController
	Client glue for Ranked Race. It only renders server snapshots and sends
	intents. No movement, answer key, platform state or winner is calculated
	on the client.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local RaceUI = require(script.Parent.RankedRaceUIController)

local localPlayer = Players.LocalPlayer

local RankedRaceController = {}

local lobbyUi = nil
local audio = nil
local active = false
local currentQuestion = nil
local submitted = false
local requestSequence = 0
local eliminationShown = false

local function requestId(): string
	requestSequence += 1
	return string.format("%d-%d-%d", os.time(), math.random(1, 1000000), requestSequence)
end

local function hideLobby()
	if not lobbyUi then
		return
	end
	lobbyUi.SetLobbyVisible(false)
	lobbyUi.ShowHud(false)
	lobbyUi.SetAnswersEnabled(false)
	lobbyUi.HideResults()
	lobbyUi.HideEliminated()
	lobbyUi.HideRoundIntro()
end

local function showLobby()
	if not lobbyUi then
		return
	end
	lobbyUi.SetLobbyVisible(true)
	lobbyUi.SetAnswersEnabled(false)
end

function RankedRaceController.Init(uiController, audioController)
	lobbyUi = uiController
	audio = audioController

	RaceUI.Init()
	RaceUI.SetAnswerHandler(function(answer)
		if not active or not currentQuestion or submitted then
			return
		end
		submitted = true
		RaceUI.SetAnswersEnabled(false)

		local remote = Net.get("RankedRaceSubmitAnswer")
		if remote then
			remote:FireServer({
				questionId = currentQuestion.questionId,
				answer = answer,
			})
		end
	end)

	RaceUI.SetPowerupHandler(function(powerupId, targetUserId)
		if not active then
			return
		end
		if powerupId == "TargetedDebuff" and targetUserId == nil then
			RaceUI.ShowToast({
				kind = "PowerupRejected",
				reason = "NO_ELIGIBLE_TARGETS",
			})
			return
		end

		local remote = Net.get("RankedRaceUsePowerup")
		if remote then
			remote:FireServer({
				powerupId = powerupId,
				targetUserId = targetUserId,
				requestId = requestId(),
			})
		end
	end)

	RaceUI.SetTargetHandler(function(targetUserId)
		if not active then
			return
		end
		local remote = Net.get("RankedRaceUsePowerup")
		if remote then
			remote:FireServer({
				powerupId = "TargetedDebuff",
				targetUserId = targetUserId,
				requestId = requestId(),
			})
		end
	end)

	local lifecycle = Net.get("RankedRaceLifecycle")
	if lifecycle then
		lifecycle.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end

			if payload.state == "STARTING" then
				active = true
				currentQuestion = nil
				submitted = false
				eliminationShown = false
				hideLobby()
				RaceUI.ShowStarting(payload)
				audio.Play("Countdown")
			elseif payload.state == "RUNNING" then
				active = true
				RaceUI.ShowRace()
			elseif payload.state == "RESULTS" then
				RaceUI.ShowRace()
			elseif payload.state == "EXIT" then
				active = false
				currentQuestion = nil
				submitted = false
				eliminationShown = false
				RaceUI.Close()
				showLobby()
			end
		end)
	end

	local stateUpdate = Net.get("RankedRaceState")
	if stateUpdate then
		stateUpdate.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			active = payload.phase ~= "WAITING"
			RaceUI.SetRaceState(payload)

			if not eliminationShown then
				for _, player in ipairs(payload.players or {}) do
					if
						player.userId == localPlayer.UserId
						and (player.status == "Eliminated" or player.status == "Disconnected")
					then
						eliminationShown = true
						RaceUI.ShowEliminated({ reason = player.status })
						break
					end
				end
			end
		end)
	end

	local questionUpdate = Net.get("RankedRaceQuestion")
	if questionUpdate then
		questionUpdate.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			active = true
			currentQuestion = payload
			submitted = false
			eliminationShown = false
			RaceUI.ShowQuestion(payload)
			audio.Play("Countdown")
		end)
	end

	local feedback = Net.get("RankedRaceFeedback")
	if feedback then
		feedback.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			currentQuestion = nil
			submitted = true
			RaceUI.SetAnswersEnabled(false)
			RaceUI.ShowFeedback(payload)

			if payload.isCorrect then
				audio.Play("AnswerCorrect")
			else
				audio.Play("AnswerWrong")
			end
			if payload.eliminated then
				audio.Play("Eliminated")
				task.delay(0.85, function()
					if active then
						eliminationShown = true
						RaceUI.ShowEliminated({ reason = payload.reason })
					end
				end)
			end
		end)
	end

	local powerupState = Net.get("RankedRacePowerupState")
	if powerupState then
		powerupState.OnClientEvent:Connect(function(payload)
			if type(payload) == "table" then
				RaceUI.SetPowerupState(payload)
			end
		end)
	end

	local results = Net.get("RankedRaceResults")
	if results then
		results.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			active = true
			RaceUI.ShowResults(payload)
			audio.Play("Victory")
		end)
	end

	local event = Net.get("RankedRaceEvent")
	if event then
		event.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			if payload.kind == "Eliminated" and payload.userId == localPlayer.UserId then
				eliminationShown = true
				RaceUI.ShowEliminated(payload)
			end
			RaceUI.ShowToast(payload)
		end)
	end
end

return RankedRaceController
