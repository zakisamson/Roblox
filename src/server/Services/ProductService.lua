--!strict
--[[
	ProductService
	The game's single MarketplaceService.ProcessReceipt callback. Systems
	register a handler per developer product id; the handler grants the
	purchase and returns true only once the grant is safely recorded.
	Anything else answers NotProcessedYet, so Roblox retries the receipt
	later (for example when the player rejoins).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local ProductService = {}

export type ReceiptHandler = (receiptInfo: any, player: Player) -> boolean

local handlers: { [number]: ReceiptHandler } = {}

function ProductService.Register(productId: number, handler: ReceiptHandler)
	if handlers[productId] then
		warn(`[ProductService] Product {productId} already has a handler; replacing it`)
	end
	handlers[productId] = handler
end

local function processReceipt(receiptInfo: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	local handler = handlers[receiptInfo.ProductId]
	if not player or not handler then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local ok, granted = pcall(handler, receiptInfo, player)
	if ok and granted == true then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if not ok then
		warn(`[ProductService] Receipt {receiptInfo.PurchaseId} failed: {granted}`)
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Kept for tests that need to feed a receipt through the real path.
ProductService.ProcessReceipt = processReceipt

MarketplaceService.ProcessReceipt = processReceipt

return ProductService
