--!strict
--[[
	RankedRace/EffectService
	Owns per-player effect queues, per-player power-up charges, and the single
	server-wide Global Debuff charge/cooldown counter.

	RaceService decides eligibility. This module only stores accepted effects,
	hands them out one event at a time, and enforces the shared counter.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)

local EffectService = {}

type EffectEvent = {
	id: string,
	kind: string,
	modifier: number,
	sourceUserId: number?,
	createdAt: number,
}

type PlayerEffects = {
	pendingSelf: { EffectEvent },
	pendingDebuff: { EffectEvent },
	charges: {
		SelfBuff: number,
		TargetedDebuff: number,
	},
}

local effects: { [number]: PlayerEffects } = {}
local globalCharges = Config.Effects.GlobalDebuffMaxActivations
local globalCooldownEndsAt = 0
local effectSequence = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function newEvent(kind: string, modifier: number, sourceUserId: number?): EffectEvent
	effectSequence += 1
	return {
		id = string.format("FX-%d-%d", os.time(), effectSequence),
		kind = kind,
		modifier = modifier,
		sourceUserId = sourceUserId,
		createdAt = now(),
	}
end

local function ensure(userId: number): PlayerEffects
	local record = effects[userId]
	if not record then
		record = {
			pendingSelf = {},
			pendingDebuff = {},
			charges = {
				SelfBuff = Config.Effects.StartingCharges.SelfBuff,
				TargetedDebuff = Config.Effects.StartingCharges.TargetedDebuff,
			},
		}
		effects[userId] = record
	end
	return record
end

function EffectService.Reset(userIds: { number })
	table.clear(effects)
	globalCharges = Config.Effects.GlobalDebuffMaxActivations
	globalCooldownEndsAt = 0
	effectSequence = 0
	for _, userId in ipairs(userIds) do
		ensure(userId)
	end
end

function EffectService.AddPlayer(userId: number)
	ensure(userId)
end

function EffectService.RemovePlayer(userId: number)
	effects[userId] = nil
end

function EffectService.GetCharges(userId: number)
	return ensure(userId).charges
end

function EffectService.GrantCharge(userId: number, kind: string, amount: number?)
	local charges = ensure(userId).charges
	if kind == "SelfBuff" then
		charges.SelfBuff += amount or 1
	elseif kind == "TargetedDebuff" then
		charges.TargetedDebuff += amount or 1
	end
	return charges
end

function EffectService.ConsumeCharge(userId: number, kind: string): boolean
	local charges = ensure(userId).charges
	if kind == "SelfBuff" then
		if charges.SelfBuff <= 0 then
			return false
		end
		charges.SelfBuff -= 1
		return true
	end
	if kind == "TargetedDebuff" then
		if charges.TargetedDebuff <= 0 then
			return false
		end
		charges.TargetedDebuff -= 1
		return true
	end
	return false
end

function EffectService.QueueSelf(userId: number, sourceUserId: number): EffectEvent
	local event = newEvent("SelfBuff", Config.Effects.SelfBuffModifier, sourceUserId)
	table.insert(ensure(userId).pendingSelf, event)
	return event
end

function EffectService.QueueDebuff(userId: number, kind: string, sourceUserId: number?): EffectEvent?
	local record = ensure(userId)
	if #record.pendingDebuff >= Config.Effects.MaxPendingDebuffsPerPlayer then
		return nil
	end
	local event = newEvent(kind, Config.Effects.DebuffModifier, sourceUserId)
	table.insert(record.pendingDebuff, event)
	return event
end

function EffectService.TakeSelf(userId: number): EffectEvent?
	local record = ensure(userId)
	if #record.pendingSelf == 0 then
		return nil
	end
	return table.remove(record.pendingSelf, 1)
end

function EffectService.TakeDebuff(userId: number): EffectEvent?
	local record = ensure(userId)
	if #record.pendingDebuff == 0 then
		return nil
	end
	return table.remove(record.pendingDebuff, 1)
end

-- When a power-up is activated while a question is already active, the event
-- may be attached to that question immediately. These helpers remove the
-- just-queued event without disturbing older pending activations.
function EffectService.TakeSpecificSelf(userId: number, eventId: string): EffectEvent?
	local record = ensure(userId)
	for index, event in ipairs(record.pendingSelf) do
		if event.id == eventId then
			return table.remove(record.pendingSelf, index)
		end
	end
	return nil
end

function EffectService.TakeSpecificDebuff(userId: number, eventId: string): EffectEvent?
	local record = ensure(userId)
	for index, event in ipairs(record.pendingDebuff) do
		if event.id == eventId then
			return table.remove(record.pendingDebuff, index)
		end
	end
	return nil
end

function EffectService.CanQueueDebuff(userId: number): boolean
	return #ensure(userId).pendingDebuff < Config.Effects.MaxPendingDebuffsPerPlayer
end

function EffectService.PendingCounts(userId: number): { self: number, debuff: number }
	local record = ensure(userId)
	return {
		self = #record.pendingSelf,
		debuff = #record.pendingDebuff,
	}
end

-- Queued (not yet attached) effects per kind, for the client's status chips.
function EffectService.PendingByKind(userId: number): { [string]: number }
	local record = ensure(userId)
	local counts = {
		SelfBuff = #record.pendingSelf,
		TargetedDebuff = 0,
		GlobalDebuff = 0,
	}
	for _, event in ipairs(record.pendingDebuff) do
		counts[event.kind] = (counts[event.kind] or 0) + 1
	end
	return counts
end

function EffectService.Purge(userId: number)
	local record = effects[userId]
	if not record then
		return
	end
	table.clear(record.pendingSelf)
	table.clear(record.pendingDebuff)
end

function EffectService.GlobalSnapshot()
	return {
		charges = globalCharges,
		maxCharges = Config.Effects.GlobalDebuffMaxActivations,
		cooldownEndsAt = globalCooldownEndsAt,
		inCooldown = globalCooldownEndsAt > 0 and now() < globalCooldownEndsAt,
	}
end

-- Called only after RaceService has confirmed at least one eligible opponent.
function EffectService.TryConsumeGlobal(): (boolean, string?)
	if globalCooldownEndsAt > 0 and now() < globalCooldownEndsAt then
		return false, "GLOBAL_COOLDOWN"
	end
	if globalCharges <= 0 then
		return false, "NO_GLOBAL_CHARGES"
	end

	globalCharges -= 1
	if globalCharges <= 0 then
		local cooldown = Config.Effects.GlobalDebuffCooldown
		if type(cooldown) ~= "number" or cooldown < 0 then
			cooldown = 30
		end
		globalCooldownEndsAt = now() + cooldown
	end
	return true, nil
end

-- Restores the shared counter after the configured cooldown. Returns true
-- when a reset happened so RaceService can republish the power-up snapshot.
function EffectService.TickGlobal(): boolean
	if globalCharges > 0 or globalCooldownEndsAt <= 0 then
		return false
	end
	if now() < globalCooldownEndsAt then
		return false
	end
	globalCharges = Config.Effects.GlobalDebuffMaxActivations
	globalCooldownEndsAt = 0
	return true
end

function EffectService.GlobalCooldownRemaining(): number
	return math.max(0, globalCooldownEndsAt - now())
end

return EffectService
