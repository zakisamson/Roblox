--[[
	AudioController
	Small, asset-optional sound layer. Empty sound ids in GameConfig.Sounds
	are ignored, so the game is fully playable without uploading audio.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local AudioController = {}

local sounds = {}

function AudioController.Init()
	for key, id in pairs(GameConfig.Sounds) do
		if typeof(id) == "string" and #id > 0 then
			local sound = Instance.new("Sound")
			sound.Name = `Tof_{key}`
			sound.SoundId = id
			sound.Volume = 0.5
			sound.Parent = SoundService
			sounds[key] = sound
		end
	end
end

function AudioController.Play(key: string)
	local sound = sounds[key]
	if sound then
		sound:Play()
	end
end

return AudioController
