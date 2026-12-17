-- Character types, colors and the weakness/resistance chart.
-- Chart[attackType][defenderType] = multiplier (2 = super effective, 0.5 = resisted, 0 = no effect). Missing = 1.
local TypeChart = {}

TypeChart.Info = {
	-- icon: symbol shown on every type badge (swap for any emoji, or set image = "rbxassetid://..." for a custom icon)
	Fire = { color = Color3.fromRGB(255, 112, 52), icon = "🔥" },
	Water = { color = Color3.fromRGB(64, 156, 255), icon = "💧" },
	Nature = { color = Color3.fromRGB(88, 200, 90), icon = "🍃" },
	Lightning = { color = Color3.fromRGB(255, 214, 50), icon = "⚡" },
	Earth = { color = Color3.fromRGB(181, 132, 82), icon = "⛰️" },
	Wind = { color = Color3.fromRGB(130, 230, 210), icon = "🌀" },
	Martial = { color = Color3.fromRGB(232, 84, 84), icon = "👊" },
	Spirit = { color = Color3.fromRGB(170, 140, 255), icon = "👻" },
	Curse = { color = Color3.fromRGB(128, 52, 170), icon = "💀" },
	Normal = { color = Color3.fromRGB(190, 190, 180), icon = "⭐" },
}

TypeChart.Chart = {
	Fire = { Nature = 2, Curse = 2, Water = 0.5, Earth = 0.5, Fire = 0.5 },
	Water = { Fire = 2, Earth = 2, Nature = 0.5, Water = 0.5 },
	Nature = { Water = 2, Earth = 2, Fire = 0.5, Wind = 0.5, Nature = 0.5 },
	Lightning = { Water = 2, Wind = 2, Earth = 0, Nature = 0.5, Lightning = 0.5 },
	Earth = { Lightning = 2, Fire = 2, Nature = 0.5, Wind = 0.5 },
	Wind = { Nature = 2, Martial = 2, Lightning = 0.5, Earth = 0.5, Spirit = 0.5 },
	-- Starter triangle: Wind > Martial > Spirit > Wind
	Martial = { Earth = 2, Curse = 2, Normal = 2, Spirit = 2, Wind = 0.5 },
	Spirit = { Wind = 2, Spirit = 2, Martial = 0.5, Curse = 0.5, Normal = 0 },
	Curse = { Spirit = 2, Nature = 2, Martial = 0.5, Curse = 0.5, Fire = 0.5 },
	Normal = { Earth = 0.5, Spirit = 0 },
}

function TypeChart.multiplier(attackType: string, defenderTypes: { string }): number
	local row = TypeChart.Chart[attackType]
	local m = 1
	for _, t in defenderTypes do
		local v = row and row[t]
		if v ~= nil then
			m *= v
		end
	end
	return m
end

function TypeChart.icon(t: string): string
	local info = TypeChart.Info[t]
	return info and info.icon or ""
end

function TypeChart.color(t: string): Color3
	local info = TypeChart.Info[t]
	return info and info.color or Color3.new(1, 1, 1)
end

return TypeChart
