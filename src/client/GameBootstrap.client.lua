--[[
	GameBootstrap
	Single LocalScript entry point that wires the client controllers in a
	deterministic order. Controllers live in Controllers/ and Lobby/ as
	ModuleScripts so they can depend on each other safely.
]]

local Controllers = script.Parent:WaitForChild("Controllers")

local UIController = require(Controllers:WaitForChild("UIController"))
local AudioController = require(Controllers:WaitForChild("AudioController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local QuestionController = require(Controllers:WaitForChild("QuestionController"))
local MatchController = require(Controllers:WaitForChild("MatchController"))
local LobbyController = require(Controllers:WaitForChild("LobbyController"))
local RankedRaceController = require(Controllers:WaitForChild("RankedRaceController"))
local TriviaController = require(Controllers:WaitForChild("TriviaController"))

AudioController.Init()
EffectsController.Init(UIController)
QuestionController.Init(UIController, AudioController)
MatchController.Init(UIController, AudioController)
LobbyController.Init(UIController)
RankedRaceController.Init(UIController, AudioController)
TriviaController.Init()
