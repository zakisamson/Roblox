--!strict
--[[
	AnalyticsService
	MVP analytics: builds a match summary and question-level counters, then
	logs them. SDD §14 asks for these records; for the MVP they are written to
	the Studio output and kept in memory so they can later be shipped to a
	DataStore or an external endpoint without changing call sites.
]]

local AnalyticsService = {}

local MAX_HISTORY = 20

local history = {}
local questionStats: { [string]: { attempts: number, correct: number, incorrect: number, timeouts: number } } = {}

function AnalyticsService.RecordAnswer(questionId: string, isCorrect: boolean, timedOut: boolean)
	local stats = questionStats[questionId]
	if not stats then
		stats = { attempts = 0, correct = 0, incorrect = 0, timeouts = 0 }
		questionStats[questionId] = stats
	end

	stats.attempts += 1
	if timedOut then
		stats.timeouts += 1
	elseif isCorrect then
		stats.correct += 1
	else
		stats.incorrect += 1
	end
end

function AnalyticsService.RecordMatch(summary: any)
	table.insert(history, summary)
	if #history > MAX_HISTORY then
		table.remove(history, 1)
	end

	print(string.format(
		"[Analytics] mode=%s match=%s players=%d duration=%.1fs rounds=%d accuracy=%.1f%% eliminations=%d",
		tostring(summary.mode or "CasualStage"),
		tostring(summary.matchId),
		summary.playerCount,
		summary.duration,
		summary.roundsReached,
		summary.averageAccuracy * 100,
		summary.eliminations
	))
end

--[[
	Lobby / queue funnel events (Lobby & Mode Selection SDD v1.0 §13).
	Kept generic so new modes and new event fields do not require new code.
		RecordLobbyEvent("QueueReady", modeId)
		RecordLobbyEvent("QueueCountdownStarted", { modeId = modeId, seconds = 15 })
]]
local lobbyEvents: { [string]: number } = {}

function AnalyticsService.RecordLobbyEvent(eventName: string, payload: any?)
	lobbyEvents[eventName] = (lobbyEvents[eventName] or 0) + 1

	local modeId = nil
	local details = {}
	if type(payload) == "table" then
		modeId = payload.modeId
		for key, value in pairs(payload) do
			table.insert(details, string.format("%s=%s", tostring(key), tostring(value)))
		end
		table.sort(details)
	elseif payload ~= nil then
		modeId = payload
		table.insert(details, tostring(payload))
	end

	if
		eventName == "QueueLocked"
		or eventName == "MatchDispatchFailed"
		or eventName == "QueueCountdownCancelled"
	then
		print(`[Analytics] lobby event={eventName} mode={tostring(modeId or "-")} {table.concat(details, " ")}`)
	end
end

function AnalyticsService.GetLobbyEvents()
	return table.clone(lobbyEvents)
end

function AnalyticsService.GetMatchHistory()
	return table.clone(history)
end

function AnalyticsService.GetQuestionStats()
	return table.clone(questionStats)
end

return AnalyticsService
