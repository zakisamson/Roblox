--[[
	LobbyController
	Client presentation for the lobby queue (Lobby & Mode Selection SDD v1.0).
	It renders QueueUpdate / ModePanelUpdate / LobbyStateUpdate payloads and
	sends Ready / Unready intents. All queue decisions stay on the server.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local localPlayer = Players.LocalPlayer

local LobbyController = {}

local ui = nil
local activeModeId = nil
local isReady = false
local spectating = false

local LIVE_STATES = {
	ROUND_INTRO = true,
	QUESTION_START = true,
	QUESTION_ACTIVE = true,
	QUESTION_EVALUATION = true,
	ELIMINATION = true,
	MATCH_END = true,
	RESULTS = true,
}

local function bindRequests()
	local requestReady = Net.get("RequestReady")
	local requestUnready = Net.get("RequestUnready")

	if requestReady and requestUnready then
		ui.SetLobbyHandlers(function(modeId, shouldReady)
			if type(modeId) ~= "string" then
				return
			end
			if shouldReady then
				requestReady:FireServer({ modeId = modeId })
			else
				requestUnready:FireServer({ modeId = modeId })
			end
		end)
	else
		warn("[LobbyController] Ready remotes are unavailable")
	end
end

local function handleModePanel(payload)
	activeModeId = payload.modeId
	isReady = payload.ready == true
	ui.UpdateModePanel(payload)
end

local function handleLobbyState(payload)
	ui.UpdateLobbyState(payload)
end

-- The lobby panel is visible exactly while the player is not in a live match.
-- Spectators (players who joined mid-match) and eliminated players keep it.
local function handleMatchUpdate(payload)
	local state = payload.state

	if payload.snapshot then
		spectating = payload.participating == false
	elseif state == "WAITING" or state == "RETURN_TO_LOBBY" then
		spectating = false
	end

	if state == "WAITING" or state == "RETURN_TO_LOBBY" then
		ui.SetLobbyVisible(true)
	elseif state == "STARTING" then
		ui.SetLobbyVisible(false)
	elseif LIVE_STATES[state] then
		ui.SetLobbyVisible(spectating)
	end
end

function LobbyController.Init(uiController)
	ui = uiController

	bindRequests()

	local modePanel = Net.get("ModePanelUpdate")
	if modePanel then
		modePanel.OnClientEvent:Connect(handleModePanel)
	end

	local lobbyState = Net.get("LobbyStateUpdate")
	if lobbyState then
		lobbyState.OnClientEvent:Connect(handleLobbyState)
	end

	local matchUpdate = Net.get("MatchUpdate")
	if matchUpdate then
		matchUpdate.OnClientEvent:Connect(handleMatchUpdate)
	end

	local eliminationEvent = Net.get("EliminationEvent")
	if eliminationEvent then
		eliminationEvent.OnClientEvent:Connect(function(payload)
			if payload.playerUserId == localPlayer.UserId then
				spectating = true
				ui.SetLobbyVisible(true)
			end
		end)
	end

	ui.SetLobbyVisible(true)
end

function LobbyController.GetActiveMode()
	return activeModeId
end

function LobbyController.IsReady()
	return isReady
end

return LobbyController
