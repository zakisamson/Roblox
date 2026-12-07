--!strict
--[[
	RankedRace/QuestionService
	Server-only question picker for one-player-at-a-time race cycles.

	The answer key never leaves this module. RaceService keeps the active
	question and deadline, while this module only chooses a non-repeating
	question for each player.
]]

local QuestionBank = require(script.Parent.Parent.Data.QuestionBank)

local QuestionService = {}

type History = {
	used: { [string]: boolean },
	lastQuestionId: string?,
}

local histories: { [number]: History } = {}
local sequence = 0

local function historyFor(userId: number): History
	local history = histories[userId]
	if not history then
		history = {
			used = {},
			lastQuestionId = nil,
		}
		histories[userId] = history
	end
	return history
end

local function enabledQuestions(): { any }
	local pool = {}
	for _, question in ipairs(QuestionBank) do
		if question.enabled then
			table.insert(pool, question)
		end
	end
	return pool
end

function QuestionService.Pick(userId: number): any?
	local history = historyFor(userId)
	local pool = {}

	for _, question in ipairs(QuestionBank) do
		if question.enabled and not history.used[question.id] and question.id ~= history.lastQuestionId then
			table.insert(pool, question)
		end
	end

	if #pool == 0 then
		history.used = {}
		for _, question in ipairs(QuestionBank) do
			if question.enabled and question.id ~= history.lastQuestionId then
				table.insert(pool, question)
			end
		end
	end

	if #pool == 0 then
		pool = enabledQuestions()
	end

	if #pool == 0 then
		warn("[RankedRace/QuestionService] Question bank has no enabled questions")
		return nil
	end

	local question = pool[math.random(1, #pool)]
	history.used[question.id] = true
	history.lastQuestionId = question.id
	sequence += 1
	return question
end

function QuestionService.ResetPlayer(userId: number)
	histories[userId] = nil
end

function QuestionService.ResetAll()
	table.clear(histories)
end

function QuestionService.NextSequence(): number
	sequence += 1
	return sequence
end

return QuestionService
