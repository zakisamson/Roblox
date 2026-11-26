--!strict
--[[
	RankingService
	Sorts finalized results using the SDD §6.1 priority:
		1. ALIVE above ELIMINATED
		2. higher total score
		3. higher maximum streak
		4. longer survival time
	A final name check keeps ordering deterministic for identical entries.
]]

local RankingService = {}

export type RankingEntry = {
	userId: number,
	displayName: string,
	score: number,
	highestStreak: number,
	status: string,
	survivalTime: number,
	correctAnswers: number,
	incorrectAnswers: number,
	unansweredQuestions: number,
	health: number,
	reward: any?,
	rank: number?,
}

function RankingService.Rank(entries: { RankingEntry }): { RankingEntry }
	local sorted = table.clone(entries)

	table.sort(sorted, function(a: RankingEntry, b: RankingEntry)
		local aAlive = a.status == "ALIVE"
		local bAlive = b.status == "ALIVE"
		if aAlive ~= bAlive then
			return aAlive
		end

		if a.score ~= b.score then
			return a.score > b.score
		end

		if a.highestStreak ~= b.highestStreak then
			return a.highestStreak > b.highestStreak
		end

		if a.survivalTime ~= b.survivalTime then
			return a.survivalTime > b.survivalTime
		end

		return a.displayName < b.displayName
	end)

	for index, entry in ipairs(sorted) do
		entry.rank = index
	end

	return sorted
end

return RankingService
