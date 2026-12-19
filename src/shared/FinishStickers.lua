--!strict
--[[
	FinishStickers
	Finish-screen sticker art and message per match outcome, shared by the
	Casual Stage and Ranked Race results screens.

		Winner     - finished 1st place
		Survived   - still standing at the end, but not 1st
		Eliminated - knocked out (or disconnected) before the end

	Source art: art/stickers/finish_*.png (uploaded as decals).
]]

export type Outcome = "Winner" | "Survived" | "Eliminated"

export type Sticker = {
	image: string,
	aspectRatio: number, -- width / height of the uploaded PNG
	title: string,
	message: string,
}

local FinishStickers = {}

FinishStickers.Stickers = {
	Winner = {
		image = "rbxassetid://74479700931972",
		aspectRatio = 745 / 533,
		title = "YOU WON!",
		message = "1st place! You're the champion!",
	},
	Survived = {
		image = "rbxassetid://115448542589259",
		aspectRatio = 648 / 528,
		title = "YOU SURVIVED!",
		message = "Still standing. Go for 1st next time!",
	},
	Eliminated = {
		image = "rbxassetid://117938308165784",
		aspectRatio = 720 / 515,
		title = "ELIMINATED",
		message = "Knocked out. Better luck next round!",
	},
} :: { [Outcome]: Sticker }

function FinishStickers.Resolve(isWinner: boolean, isEliminated: boolean): Outcome
	if isWinner then
		return "Winner"
	elseif isEliminated then
		return "Eliminated"
	end
	return "Survived"
end

function FinishStickers.Get(outcome: Outcome): Sticker
	return FinishStickers.Stickers[outcome]
end

-- Preload so the sticker is ready the moment the results screen opens.
function FinishStickers.Preload()
	task.spawn(function()
		local ContentProvider = game:GetService("ContentProvider")
		local ids = {}
		for _, sticker in pairs(FinishStickers.Stickers) do
			table.insert(ids, sticker.image)
		end
		pcall(function()
			ContentProvider:PreloadAsync(ids)
		end)
	end)
end

return FinishStickers
