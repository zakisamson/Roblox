--!strict
--[[
	ThemeConfig
	Asset/theme indirection (SDD §13). Gameplay code never looks up
	theme-specific instance names directly; it uses CollectionService tags
	("ArenaSpawn", "LobbySpawn", "SniperBarrel", "SniperTower").

	The MVP map is generated procedurally by ServerScriptService/MapBuilder,
	so these entries only describe palette and naming for the current theme.
]]

local ThemeConfig = {
	ActiveTheme = "GLADIATOR",

	Themes = {
		GLADIATOR = {
			map = "GladiatorArena",
			tower = "GladiatorTower",
			sniper = "GladiatorGuard",
			floorColor = Color3.fromRGB(120, 112, 96),
			accentColor = Color3.fromRGB(196, 92, 72),
			skyTint = Color3.fromRGB(120, 150, 190),
		},

		SAFARI = {
			map = "SafariIsland",
			tower = "SafariWatchtower",
			sniper = "SafariRanger",
			floorColor = Color3.fromRGB(126, 142, 88),
			accentColor = Color3.fromRGB(190, 150, 84),
			skyTint = Color3.fromRGB(140, 165, 200),
		},
	},
}

function ThemeConfig.Current()
	return ThemeConfig.Themes[ThemeConfig.ActiveTheme] or ThemeConfig.Themes.GLADIATOR
end

return ThemeConfig
