-- Curva de experiencia compartida entre servidor y cliente.
-- Los parámetros de balance viven en Config.Experience.

local Config = require(script.Parent.Config)

local Progression = {}

local function expConfig()
	return Config.Experience
end

function Progression.maxLevel(): number
	return expConfig().MaxLevel
end

-- Experiencia necesaria para pasar del nivel `level` al siguiente.
-- Devuelve 0 en el nivel máximo.
function Progression.xpToNext(level: number): number
	local cfg = expConfig()
	if level >= cfg.MaxLevel then
		return 0
	end
	local current = math.max(1, math.floor(level))
	local base = cfg.BaseXp + cfg.Growth * (current ^ cfg.Exponent)
	local multiplier = cfg.XpMultiplier or 1
	return math.floor(base * multiplier + 0.5)
end

-- Experiencia total acumulada necesaria para estar en `level` (empezando en 1).
function Progression.totalXpForLevel(level: number): number
	local target = math.clamp(math.floor(level), 1, expConfig().MaxLevel)
	local total = 0
	for current = 1, target - 1 do
		total += Progression.xpToNext(current)
	end
	return total
end

-- Formatea enteros con separador de miles (12345 -> "12.345").
function Progression.formatNumber(value: number): string
	local rounded = math.floor(value + 0.5)
	local negative = rounded < 0
	local digits = tostring(math.abs(rounded))
	local reversed = string.gsub(string.reverse(digits), "(%d%d%d)", "%1.")
	local formatted = string.reverse(reversed)
	if string.sub(formatted, 1, 1) == "." then
		formatted = string.sub(formatted, 2)
	end
	return (if negative then "-" else "") .. formatted
end

return Progression
