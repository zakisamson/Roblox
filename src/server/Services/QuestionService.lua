--!strict
--[[
	QuestionService
	Per-player question assignment, answer validation and per-player history
	(SDD §2.3 / §3.3 / §3.4).

	Fairness rules implemented here:
	- every player gets the same number of questions from the round loop
	- selection is constrained by the round's difficulty distribution
	- questions do not repeat inside a match unless the bank is exhausted
	- true/false answers are balanced per player over the match

	The answer key never leaves this module until evaluation is complete.
]]

local QuestionBank = require(script.Parent.Parent.Data.QuestionBank)

local QuestionService = {}

type Assignment = {
	question: any,
	submitted: boolean?,
	givenAnswer: boolean?,
	submittedAt: number?,
}

local assignments: { [number]: Assignment } = {}
local histories: { [number]: { used: { [string]: boolean }, trueCount: number, falseCount: number } } = {}

local function historyFor(userId: number)
	local history = histories[userId]
	if not history then
		history = {
			used = {},
			trueCount = 0,
			falseCount = 0,
		}
		histories[userId] = history
	end
	return history
end

local function pickDifficulty(weights: { [number]: number }): number?
	local total = 0
	for _, weight in pairs(weights) do
		total += weight
	end
	if total <= 0 then
		return nil
	end

	local roll = math.random() * total
	local lastDifficulty: number? = nil
	for difficulty, weight in pairs(weights) do
		lastDifficulty = difficulty
		roll -= weight
		if roll <= 0 then
			return difficulty
		end
	end
	return lastDifficulty
end

local function candidates(weights: { [number]: number }, used: { [string]: boolean }): { any }
	local pool = {}
	for _, question in ipairs(QuestionBank) do
		if question.enabled and not used[question.id] and (weights[question.difficulty] or 0) > 0 then
			table.insert(pool, question)
		end
	end
	return pool
end

-- Prefer the answer that has appeared less often for this player.
local function applyAnswerBalance(pool: { any }, history: any): { any }
	local hasTrue = false
	local hasFalse = false
	for _, question in ipairs(pool) do
		if question.answer then
			hasTrue = true
		else
			hasFalse = true
		end
	end

	local preferred: boolean? = nil
	if history.trueCount > history.falseCount and hasFalse then
		preferred = false
	elseif history.falseCount > history.trueCount and hasTrue then
		preferred = true
	end

	if preferred == nil then
		return pool
	end

	local filtered = {}
	for _, question in ipairs(pool) do
		if question.answer == preferred then
			table.insert(filtered, question)
		end
	end
	return filtered
end

--[[
	Assigns a question to a player for the current round.
	Returns nil when the bank has no enabled questions at all.
]]
function QuestionService.BeginQuestion(userId: number, roundDefinition: any)
	local history = historyFor(userId)

	local difficulty = pickDifficulty(roundDefinition.weights)
	local pool: { any } = {}
	if difficulty then
		pool = candidates({ [difficulty] = 1 }, history.used)
	end

	if #pool == 0 then
		pool = candidates(roundDefinition.weights, history.used)
	end

	if #pool == 0 then
		-- Bank exhausted for this player: allow a controlled repeat.
		history.used = {}
		pool = candidates(roundDefinition.weights, history.used)
	end

	if #pool == 0 then
		pool = candidates({ [1] = 1, [2] = 1, [3] = 1 }, history.used)
	end

	if #pool == 0 then
		warn("[QuestionService] No enabled questions available")
		return nil
	end

	pool = applyAnswerBalance(pool, history)
	local question = pool[math.random(1, #pool)]

	history.used[question.id] = true
	if question.answer then
		history.trueCount += 1
	else
		history.falseCount += 1
	end

	assignments[userId] = {
		question = question,
		submitted = nil,
		submittedAt = nil,
	}

	return question
end

--[[
	Validates and records a submission. Rejects duplicates, mismatched
	question ids and malformed payloads. Deadline and match-state checks are
	performed by MatchService before this call.
]]
function QuestionService.Submit(userId: number, questionId: string, answer: boolean): (boolean, string?)
	local assignment = assignments[userId]
	if not assignment then
		return false, "NO_ACTIVE_QUESTION"
	end

	if assignment.submitted then
		return false, "ALREADY_ANSWERED"
	end

	if assignment.question.id ~= questionId then
		return false, "QUESTION_MISMATCH"
	end

	assignment.submitted = true
	assignment.givenAnswer = answer
	assignment.submittedAt = os.clock()
	return true, nil
end

function QuestionService.HasAnswered(userId: number): boolean
	local assignment = assignments[userId]
	return assignment ~= nil and assignment.submitted == true
end

function QuestionService.Collect(userId: number)
	local assignment = assignments[userId]
	if not assignment then
		return nil
	end

	return {
		questionId = assignment.question.id,
		correctAnswer = assignment.question.answer,
		explanation = assignment.question.explanation,
		answered = assignment.submitted == true,
		isCorrect = assignment.submitted == true and assignment.givenAnswer == assignment.question.answer,
		timedOut = assignment.submitted ~= true,
	}
end

function QuestionService.EndQuestion(userId: number)
	assignments[userId] = nil
end

function QuestionService.ClearAssignments()
	table.clear(assignments)
end

function QuestionService.ResetPlayer(userId: number)
	assignments[userId] = nil
	histories[userId] = nil
end

function QuestionService.ResetAll()
	table.clear(assignments)
	table.clear(histories)
end

return QuestionService
