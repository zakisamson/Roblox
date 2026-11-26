--!strict
--[[
	RewardService
	Server-side MVP Book reward calculation (SDD §12.3).

	Every player who finishes a completed match receives a Book. Rarity is
	weighted by placement and score. Exact drop tables are still listed as an
	open design decision in the SDD; the values below are the MVP defaults.
]]

local Books = require(script.Parent.Parent.Data.Books)

local RewardService = {}

local function pick(rarity: string)
	local pool = Books[rarity] or Books.COMMON
	return pool[math.random(1, #pool)]
end

local function clone(book)
	return {
		id = book.id,
		name = book.name,
		rarity = book.rarity,
		description = book.description,
		acquiredAt = os.time(),
	}
end

--[[
	entry:      ranking entry with `rank` already assigned
	totalPlayers: number of participants
]]
function RewardService.AwardFor(entry: any, totalPlayers: number)
	local roll = math.random()

	if entry.rank == 1 then
		if roll <= 0.25 then
			return clone(pick("LEGENDARY"))
		end
		return clone(pick("EPIC"))
	end

	if entry.rank <= math.min(3, totalPlayers) then
		if roll <= 0.25 then
			return clone(pick("EPIC"))
		end
		return clone(pick("RARE"))
	end

	if entry.score >= 100 and roll <= 0.35 then
		return clone(pick("RARE"))
	end

	return clone(pick("COMMON"))
end

return RewardService
