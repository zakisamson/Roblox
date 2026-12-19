--!strict
--[[
	Main
	Server bootstrap: networking, map, lobby queue, match dispatch and the
	authoritative answer handler.

	Startup order matters:
	1. create RemoteEvents
	2. find the saved map (including mode platforms) before queue detection starts
	3. require services
	4. start the lobby queue engine
	5. start match snapshots and the dispatch loop
	6. connect the authoritative answer handler

	Lobby & mode selection is authoritative in LobbyService; MatchService only
	runs a roster that the queue has already locked.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

Net.setup()

local MapBuilder = require(script.Parent.MapBuilder)
MapBuilder.Bind()

local LobbyService = require(script.Parent.Services.LobbyService)
local MatchService = require(script.Parent.Services.MatchService)
local DataService = require(script.Parent.Services.DataService)
local RankedRaceService = require(script.Parent.RankedRace.RankedRaceService)

RankedRaceService.Init()

local TriviaService = require(script.Parent.Services.TriviaService)
TriviaService.Init()

-- ---------------------------------------------------------------------------
-- Client intents
-- ---------------------------------------------------------------------------

local readyRemote = Net.get("RequestReady")
if readyRemote then
	readyRemote.OnServerEvent:Connect(function(player, payload)
		LobbyService.HandleReady(player, payload)
	end)
else
	warn("[Main] RequestReady remote is unavailable; players cannot ready up")
end

local unreadyRemote = Net.get("RequestUnready")
if unreadyRemote then
	unreadyRemote.OnServerEvent:Connect(function(player, payload)
		LobbyService.HandleUnready(player, payload)
	end)
else
	warn("[Main] RequestUnready remote is unavailable")
end

local submitRemote = Net.get("SubmitAnswer")
if submitRemote then
	submitRemote.OnServerEvent:Connect(function(player, payload)
		MatchService.HandleSubmit(player, payload)
	end)
else
	warn("[Main] SubmitAnswer remote is unavailable; players cannot answer")
end

local raceSubmitRemote = Net.get("RankedRaceSubmitAnswer")
if raceSubmitRemote then
	raceSubmitRemote.OnServerEvent:Connect(function(player, payload)
		RankedRaceService.HandleSubmit(player, payload)
	end)
else
	warn("[Main] RankedRaceSubmitAnswer remote is unavailable")
end

local racePowerupRemote = Net.get("RankedRaceUsePowerup")
if racePowerupRemote then
	racePowerupRemote.OnServerEvent:Connect(function(player, payload)
		RankedRaceService.HandleUsePowerup(player, payload)
	end)
else
	warn("[Main] RankedRaceUsePowerup remote is unavailable")
end

-- ---------------------------------------------------------------------------
-- Character placement
-- ---------------------------------------------------------------------------

local function bindCharacter(player: Player)
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if RankedRaceService.IsParticipant(player) then
			RankedRaceService.PlaceCharacter(player)
		else
			MatchService.PlaceCharacter(player)
		end
	end)

	if player.Character then
		if RankedRaceService.IsParticipant(player) then
			task.spawn(RankedRaceService.PlaceCharacter, player)
		else
			task.spawn(MatchService.PlaceCharacter, player)
		end
	end
end

Players.PlayerAdded:Connect(bindCharacter)
for _, player in ipairs(Players:GetPlayers()) do
	bindCharacter(player)
end

-- ---------------------------------------------------------------------------
-- Shutdown
-- ---------------------------------------------------------------------------

game:BindToClose(function()
	DataService.SaveAll()
	task.wait(2)
end)

-- ---------------------------------------------------------------------------
-- Start
-- ---------------------------------------------------------------------------

-- The lobby queue needs the mode platforms found first, so it starts after
-- MapBuilder.Bind() above.
LobbyService.Start()

MatchService.Start()

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
print(string.format(
	"[TrueOrFalse] Server ready (v%s). Mode: %s",
	GameConfig.Version,
	if GameConfig.DevMode then "dev (minimum 1 player per mode)" else "live"
))
