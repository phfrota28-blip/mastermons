-- Stat, damage and XP formulas (Pokemon-style).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Characters = require(ReplicatedStorage.Mastermons.Data.Characters)
local TypeChart = require(ReplicatedStorage.Mastermons.Data.TypeChart)

local BattleMath = {}

function BattleMath.stats(charId: string, level: number)
	local b = Characters.List[charId].base
	return {
		hp = math.floor(2 * b.hp * level / 100) + level + 16,
		atk = math.floor(2 * b.atk * level / 100) + 5,
		def = math.floor(2 * b.def * level / 100) + 5,
		spd = math.floor(2 * b.spd * level / 100) + 5,
	}
end

function BattleMath.xpForLevel(level: number): number
	return math.floor(0.8 * level ^ 3)
end

function BattleMath.stageMult(stage: number): number
	if stage >= 0 then
		return (2 + stage) / 2
	end
	return 2 / (2 - stage)
end

-- a / d are battle combatants: { level, stats, stages, types, form, formTurns, ability }
function BattleMath.effective(c: any, stat: string): number
	local v = c.stats[stat] * BattleMath.stageMult(c.stages[stat] or 0)
	if (c.formTurns or 0) > 0 and c.form and c.form.mult and c.form.mult[stat] then
		v *= c.form.mult[stat]
	end
	if c.debuff and c.debuff[stat] then
		v *= c.debuff[stat] -- lasting penalty (e.g. after Time Stop)
	end
	if stat == "atk" and c.ability == "Guts" and c.hp <= c.maxHp / 3 then
		v *= 1.5
	end
	if stat == "def" and c.ability == "ThickSkin" then
		v *= 1.15
	end
	return v
end

function BattleMath.damage(a: any, d: any, move: any, rng: Random)
	local eff = TypeChart.multiplier(move.type, d.types)
	if eff == 0 then
		return 0, 0, false
	end
	local atk = BattleMath.effective(a, "atk")
	local def = math.max(1, BattleMath.effective(d, "def"))
	local base = ((2 * a.level / 5 + 2) * move.power * atk / def) / 50 + 2
	local stab = table.find(a.types, move.type) and 1.5 or 1
	local critChance = 0.0625 + ((move.effect and move.effect.crit) or 0) + (a.ability == "Focused" and 0.1 or 0)
	local crit = rng:NextNumber() < critChance
	local dmg = base * stab * eff * (crit and 1.5 or 1) * rng:NextNumber(0.85, 1)
	return math.max(1, math.floor(dmg)), eff, crit
end

return BattleMath
