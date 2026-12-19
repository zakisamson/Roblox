--!strict
--[[
	Net
	RemoteEvent access plus server-side creation (SDD §9).

	Client code must use Net.get(), which waits for the server-created folder.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

Net.RemoteNames = {
	"MatchUpdate",
	"QuestionUpdate",
	"SubmitAnswer",
	"AnswerFeedback",
	"PlayerStateUpdate",
	"EliminationEvent",
	"ResultsUpdate",
	-- Lobby queue (Lobby & Mode Selection SDD v1.0).
	"RequestReady",
	"RequestUnready",
	"QueueUpdate",
	"LobbyStateUpdate",
	"ModePanelUpdate",
	-- Additional visual-feedback channel for the sniper sequence. Damage is
	-- already decided by the server before this event is fired.
	"SniperEvent",
	-- Ranked Race (PRD v1.0). The race uses its own lifecycle and payloads so
	-- the existing round-based modes remain untouched.
	"RankedRaceLifecycle",
	"RankedRaceState",
	"RankedRaceQuestion",
	"RankedRaceSubmitAnswer",
	"RankedRaceFeedback",
	"RankedRacePowerupState",
	"RankedRaceUsePowerup",
	"RankedRaceResults",
	"RankedRaceEvent",
	-- Trivia Mode (solo). Client sends { action = ... } intents; the server
	-- answers with { kind = ... } payloads.
	"TriviaRequest",
	"TriviaUpdate",
}

Net.WAIT_TIMEOUT = 15

function Net.folder(): Folder?
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing and existing:IsA("Folder") then
		return existing
	end

	if RunService:IsServer() then
		local folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
		return folder
	end

	local waited = ReplicatedStorage:WaitForChild("Remotes", Net.WAIT_TIMEOUT)
	return if waited and waited:IsA("Folder") then waited else nil
end

function Net.setup()
	assert(RunService:IsServer(), "Net.setup can only run on the server")

	local folder = Net.folder()
	assert(folder, "Failed to create Remotes folder")

	for _, name in ipairs(Net.RemoteNames) do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

function Net.get(name: string): RemoteEvent?
	local folder = Net.folder()
	if not folder then
		warn(`[Net] Remotes folder unavailable while getting {name}`)
		return nil
	end

	local remote = folder:FindFirstChild(name)
	if not remote then
		if RunService:IsServer() then
			remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		else
			remote = folder:WaitForChild(name, Net.WAIT_TIMEOUT)
		end
	end

	if remote and remote:IsA("RemoteEvent") then
		return remote
	end

	warn(`[Net] RemoteEvent {name} not found`)
	return nil
end

return Net
