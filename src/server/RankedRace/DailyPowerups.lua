--!strict
--[[
	RankedRace/DailyPowerups
	Free daily power-ups kept in the player's saved data. Every new day (see
	Config.Effects.DailyResetUtcOffsetHours) refills each kind back to its
	daily amount. Unused ones expire instead of stacking.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)
local DataService = require(script.Parent.Parent.Services.DataService)

local DailyPowerups = {}

local SECONDS_PER_DAY = 86400
local KINDS = { "SelfBuff", "TargetedDebuff", "GlobalDebuff" }

local function offsetSeconds(): number
	return (Config.Effects.DailyResetUtcOffsetHours or 0) * 3600
end

local function dayIndex(unixTime: number): number
	return math.floor((unixTime + offsetSeconds()) / SECONDS_PER_DAY)
end

local function dailyAmount(kind: string): number
	return Config.Effects.DailyFree[kind] or 0
end

-- Returns the player's daily block, refilled if a new day has started.
local function refreshed(player: Player): any
	local data = DataService.Get(player)
	local daily = data.dailyPowerups
	if type(daily) ~= "table" then
		daily = {}
		data.dailyPowerups = daily
	end

	local today = dayIndex(os.time())
	if daily.day ~= today then
		daily.day = today
		for _, kind in KINDS do
			daily[kind] = dailyAmount(kind)
		end
	end
	return daily
end

-- Unix time of the next refill.
function DailyPowerups.NextResetAt(): number
	return (dayIndex(os.time()) + 1) * SECONDS_PER_DAY - offsetSeconds()
end

function DailyPowerups.Remaining(player: Player): { [string]: number }
	local daily = refreshed(player)
	local counts = {}
	for _, kind in KINDS do
		counts[kind] = daily[kind] or 0
	end
	return counts
end

function DailyPowerups.Has(player: Player, kind: string): boolean
	return (refreshed(player)[kind] or 0) > 0
end

-- Spends one for today. Refused until the saved data has loaded, so a use
-- before loading cannot be overwritten by the stored copy.
function DailyPowerups.TryConsume(player: Player, kind: string): boolean
	if not DataService.IsReady(player) then
		return false
	end
	local daily = refreshed(player)
	local count = daily[kind] or 0
	if count <= 0 then
		return false
	end
	daily[kind] = count - 1
	return true
end

-- Gives back one that was spent but could not be used. Never above the daily amount.
function DailyPowerups.Refund(player: Player, kind: string)
	local daily = refreshed(player)
	daily[kind] = math.min((daily[kind] or 0) + 1, dailyAmount(kind))
end

return DailyPowerups
