--!strict
--[[
	DamageService
	Applies sniper damage and detects elimination (SDD §5.2 / §5.4).

	The server always resolves damage before any client animation is fired;
	animations never drive gameplay.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PlayerStateService = require(script.Parent.PlayerStateService)

local DamageService = {}

export type DamageResult = {
	damage: number,
	remainingHealth: number,
	eliminated: boolean,
	reason: string,
}

function DamageService.Apply(userId: number, reason: string): DamageResult
	local state = PlayerStateService.Get(userId)
	if not state then
		return { damage = 0, remainingHealth = 0, eliminated = false, reason = reason }
	end

	if state.status ~= "ALIVE" then
		return { damage = 0, remainingHealth = state.health, eliminated = false, reason = reason }
	end

	local damage = math.min(GameConfig.DamagePerMiss, state.health)
	state.health = math.max(0, state.health - damage)

	local eliminated = state.health <= 0
	if eliminated then
		state.status = "ELIMINATED"
	end

	return {
		damage = damage,
		remainingHealth = state.health,
		eliminated = eliminated,
		reason = reason,
	}
end

return DamageService
