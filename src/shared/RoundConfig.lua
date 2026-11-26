--!strict
--[[
	RoundConfig
	Five-round question pacing (SDD §2.2 / §3.3).

	Total questions per player = 45. Each round is designed to take roughly
	60 seconds, so the maximum match length is 300 seconds.

	`weights` is a difficulty distribution used by QuestionService. Difficulty
	values map to QuestionBank.difficulty:
		1 = easy, 2 = medium, 3 = hard
]]

export type RoundDefinition = {
	round: number,
	questions: number,
	secondsPerQuestion: number,
	label: string,
	weights: { [number]: number },
}

local RoundConfig: { RoundDefinition } = {
	{
		round = 1,
		questions = 4,
		secondsPerQuestion = 15,
		label = "Easy",
		weights = { [1] = 100 },
	},
	{
		round = 2,
		questions = 5,
		secondsPerQuestion = 12,
		label = "Easy - Medium",
		weights = { [1] = 50, [2] = 50 },
	},
	{
		round = 3,
		questions = 6,
		secondsPerQuestion = 10,
		label = "Medium",
		weights = { [2] = 100 },
	},
	{
		round = 4,
		questions = 10,
		secondsPerQuestion = 6,
		label = "Medium - Hard",
		weights = { [2] = 50, [3] = 50 },
	},
	{
		round = 5,
		questions = 20,
		secondsPerQuestion = 3,
		label = "Hard",
		weights = { [3] = 100 },
	},
}

function RoundConfig.TotalQuestions(): number
	local total = 0
	for _, round in ipairs(RoundConfig) do
		total += round.questions
	end
	return total
end

return RoundConfig
