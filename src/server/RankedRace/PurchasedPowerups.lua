--!strict
--[[
	RankedRace/PurchasedPowerups
	Power-ups bought with Robux, kept in the player's saved data. Unlike the
	free daily ones they never expire. Receipts are granted at most once by
	remembering recent purchase ids.
]]

local RunService = game:GetService("RunService")

local DataService = require(script.Parent.Parent.Services.DataService)

local PurchasedPowerups = {}

local KINDS = { "SelfBuff", "TargetedDebuff", "GlobalDebuff" }
local MAX_REMEMBERED_RECEIPTS = 50

local function balances(player: Player): any
	local data = DataService.Get(player)
	if type(data.purchasedPowerups) ~= "table" then
		data.purchasedPowerups = {}
	end
	return data.purchasedPowerups
end

function PurchasedPowerups.Remaining(player: Player): { [string]: number }
	local owned = balances(player)
	local counts = {}
	for _, kind in KINDS do
		counts[kind] = owned[kind] or 0
	end
	return counts
end

function PurchasedPowerups.TryConsume(player: Player, kind: string): boolean
	if not DataService.IsReady(player) then
		return false
	end
	local owned = balances(player)
	local count = owned[kind] or 0
	if count <= 0 then
		return false
	end
	owned[kind] = count - 1
	return true
end

function PurchasedPowerups.Refund(player: Player, kind: string)
	local owned = balances(player)
	owned[kind] = (owned[kind] or 0) + 1
end

-- Adds one bought power-up for a receipt. Returns true when the grant is
-- recorded (or was already recorded for this purchase id). Refuses until the
-- player's data has loaded, and outside Studio also until it can be saved, so
-- Roblox retries the receipt instead of losing it.
function PurchasedPowerups.Grant(player: Player, kind: string, purchaseId: string): boolean
	if not DataService.IsReady(player) then
		return false
	end

	local data = DataService.Get(player)
	if type(data.processedReceipts) ~= "table" then
		data.processedReceipts = {}
	end
	if table.find(data.processedReceipts, purchaseId) then
		return true
	end

	local canSave = DataService.CanSave(player)
	if not canSave and not RunService:IsStudio() then
		return false
	end

	local owned = balances(player)
	owned[kind] = (owned[kind] or 0) + 1
	table.insert(data.processedReceipts, purchaseId)
	while #data.processedReceipts > MAX_REMEMBERED_RECEIPTS do
		table.remove(data.processedReceipts, 1)
	end

	-- Studio test purchases on temporary data are granted without saving.
	if canSave and not DataService.Save(player) then
		owned[kind] -= 1
		local index = table.find(data.processedReceipts, purchaseId)
		if index then
			table.remove(data.processedReceipts, index)
		end
		return false
	end
	return true
end

return PurchasedPowerups
