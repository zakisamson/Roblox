--!strict
--[[
	Books (SERVER-ONLY)
	MVP Book reward catalogue (SDD §12). Visual assets are intentionally not
	required: a Book is data plus its rarity for now.
]]

export type Book = {
	id: string,
	name: string,
	rarity: string,
	description: string,
}

local Books = {
	COMMON = {
		{ id = "BOOK_C01", name = "Worn Notebook", rarity = "COMMON", description = "A survivor's scribbles." },
		{ id = "BOOK_C02", name = "Pocket Almanac", rarity = "COMMON", description = "Handy facts for a long match." },
		{ id = "BOOK_C03", name = "Chalk Tablet", rarity = "COMMON", description = "Proof you answered at least a few." },
	},
	RARE = {
		{ id = "BOOK_R01", name = "Scholar's Tome", rarity = "RARE", description = "Awarded for a strong placement." },
		{ id = "BOOK_R02", name = "Golden Almanac", rarity = "RARE", description = "Bound in gold-trimmed leather." },
	},
	EPIC = {
		{ id = "BOOK_E01", name = "Arena Codex", rarity = "EPIC", description = "Reserved for podium finishers." },
		{ id = "BOOK_E02", name = "Sniper's Ledger", rarity = "EPIC", description = "It records every near miss." },
	},
	LEGENDARY = {
		{ id = "BOOK_L01", name = "Tome of Truth", rarity = "LEGENDARY", description = "Only champions may carry it." },
	},
}

return Books
