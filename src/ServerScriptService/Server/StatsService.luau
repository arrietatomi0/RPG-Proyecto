-- Servidor: motor central de estadísticas del jugador.
-- Combina en un solo lugar: Base (Config) + Árbol de Habilidades + Raza +
-- Equipo equipado (con nivel de Forja +0..+5) + Escudos temporales +
-- Pasivas raciales activas (Furia Orco, Égida Deidad, Regen).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Races = require(ReplicatedStorage.Shared.Races)
local Items = require(ReplicatedStorage.Shared.Items)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ProfileService = require(script.Parent.ProfileService)
local ProgressionService = require(script.Parent.ProgressionService)

local StatsService = {}

-- computed[Player] = { maxHealth, defense, damagePct, critChance, critDamage,
--   cooldownReduction, dashCooldownReduction, moveSpeedPct, xpBonus, goldBonus,
--   dropChanceBonus, healOnKillPct, shieldOnClear, regenPerSec, onHitStatuses, ... }
local computed: { [Player]: any } = {}
local runtime: { [Player]: any } = {}

local function ensureRuntime(player: Player): any
	local rt = runtime[player]
	if not rt then
		rt = {
			shield = 0,
			maxShield = 0,
			shieldExpiresAt = 0,
			aegisReadyAt = 0,
			hitCounter = 0,
			furyActive = false,
		}
		runtime[player] = rt
	end
	return rt
end

local function addStatTable(dst: any, src: any?)
	if type(src) ~= "table" then
		return
	end
	dst.maxHealth += src.MaxHealth or 0
	dst.defense += src.Defense or 0
	dst.damagePct += src.DamagePct or 0
	dst.critChance += src.CritChance or 0
	dst.critDamage += src.CritDamage or 0
	dst.cooldownReduction += src.CooldownReduction or 0
	dst.dashCooldownReduction += src.DashCooldownReduction or 0
	dst.moveSpeedPct += src.MoveSpeedPct or 0
	dst.xpBonus += src.XpBonus or 0
	dst.goldBonus += src.GoldBonus or 0
	dst.dropChanceBonus += src.DropChanceBonus or 0
	dst.healOnKillPct += src.HealOnKillPct or 0
	dst.shieldOnClear += src.ShieldOnClear or 0
	dst.regenPerSec += src.RegenPerSec or 0
end

function StatsService.recompute(player: Player, refillHealth: boolean?): any
	local profile = ProfileService.get(player)
	local rt = ensureRuntime(player)
	local progMods = ProgressionService.getModifiers(player)

	local stats = {
		maxHealth = Config.Player.MaxHealth + (progMods.maxHealthBonus or 0) + math.max(0, (profile.level or 1) - 1) * 4,
		defense = 0,
		damagePct = (progMods.damageMult or 1) - 1 + math.max(0, (profile.level or 1) - 1) * 0.015,
		critChance = Config.Combat.BaseCritChance,
		critDamage = Config.Combat.BaseCritDamage,
		cooldownReduction = math.max(0, 1 - (progMods.cooldownMult or 1)),
		dashCooldownReduction = 0,
		moveSpeedPct = 0,
		xpBonus = 0,
		goldBonus = 0,
		dropChanceBonus = 0,
		healOnKillPct = 0,
		shieldOnClear = 0,
		regenPerSec = 0,
		onHitStatuses = {},
		raceId = profile.raceId or "Humano",
		racePassive = nil,
		furyActive = false,
	}

	-- 1) Raza
	local race = Races.get(stats.raceId)
	if race then
		addStatTable(stats, race.Stats)
		stats.racePassive = race.Passive
		if race.Passive and race.Passive.OnHitStatus then
			table.insert(stats.onHitStatuses, race.Passive.OnHitStatus)
		end
	end

	-- 2) Equipo equipado (con escalado por nivel de Forja +0..+5)
	for _, item in pairs(profile.equipment or {}) do
		local def = Items.get(item.itemId)
		if def then
			addStatTable(stats, Items.computeStats(def, item.level or 0))
		end
	end

	-- 3) Pasiva dinámica: Furia del Orco bajo 45% de vida
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if stats.racePassive and stats.racePassive.Id == "OrcFury" and humanoid and humanoid.MaxHealth > 0 then
		local hpRatio = humanoid.Health / humanoid.MaxHealth
		if hpRatio <= (stats.racePassive.LowHealthThreshold or 0.45) and humanoid.Health > 0 then
			stats.damagePct += stats.racePassive.FuryDamagePct or 0.18
			stats.moveSpeedPct += stats.racePassive.FurySpeedPct or 0.15
			stats.furyActive = true
		end
	end
	rt.furyActive = stats.furyActive

	-- Límites seguros
	stats.maxHealth = math.max(50, math.floor(stats.maxHealth + 0.5))
	stats.defense = math.clamp(stats.defense, 0, Config.Combat.MaxDefense)
	stats.critChance = math.clamp(stats.critChance, 0, 0.85)
	stats.cooldownReduction = math.clamp(stats.cooldownReduction, 0, Config.Combat.MaxCooldownReduction)
	stats.dashCooldownReduction = math.clamp(stats.dashCooldownReduction, 0, 0.50)
	stats.moveSpeed = math.floor(Config.Player.WalkSpeed * (1 + math.clamp(stats.moveSpeedPct, -0.35, 0.75)) + 0.5)

	computed[player] = stats

	-- Sincronizar Humanoid
	if humanoid then
		local prevMax = humanoid.MaxHealth
		humanoid.MaxHealth = stats.maxHealth
		if refillHealth then
			humanoid.Health = stats.maxHealth
		elseif stats.maxHealth > prevMax then
			humanoid.Health = math.min(stats.maxHealth, humanoid.Health + (stats.maxHealth - prevMax))
		else
			humanoid.Health = math.min(stats.maxHealth, humanoid.Health)
		end
		-- No pisar WalkSpeed si está en medio de un dash o embestida (velocidad > base*2).
		if humanoid.WalkSpeed <= Config.Player.WalkSpeed * 1.9 then
			humanoid.WalkSpeed = stats.moveSpeed
		end
	end

	StatsService.sendState(player)
	return stats
end

function StatsService.get(player: Player): any
	return computed[player] or StatsService.recompute(player, false)
end

function StatsService.sendState(player: Player)
	if not player.Parent then
		return
	end
	local stats = computed[player]
	if not stats then
		return
	end
	local rt = ensureRuntime(player)
	local now = os.clock()
	if rt.shield > 0 and rt.shieldExpiresAt > 0 and now >= rt.shieldExpiresAt then
		rt.shield = 0
		rt.maxShield = 0
	end
	Remotes.get("StatsState"):FireClient(player, {
		maxHealth = stats.maxHealth,
		defense = stats.defense,
		damagePct = stats.damagePct,
		critChance = stats.critChance,
		critDamage = stats.critDamage,
		cooldownReduction = stats.cooldownReduction,
		dashCooldownReduction = stats.dashCooldownReduction,
		moveSpeed = stats.moveSpeed,
		xpBonus = stats.xpBonus,
		goldBonus = stats.goldBonus,
		shield = math.floor(rt.shield + 0.5),
		maxShield = math.floor(rt.maxShield + 0.5),
		furyActive = stats.furyActive == true,
	})
end

function StatsService.grantShield(player: Player, amount: number, duration: number?)
	if amount <= 0 then
		return
	end
	local rt = ensureRuntime(player)
	local now = os.clock()
	if rt.shieldExpiresAt > 0 and now >= rt.shieldExpiresAt then
		rt.shield = 0
	end
	rt.shield = math.min(250, rt.shield + amount)
	rt.maxShield = math.max(rt.maxShield, rt.shield)
	rt.shieldExpiresAt = now + (duration or 8.0)
	StatsService.sendState(player)
end

function StatsService.heal(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	-- Actualizar furia de orco si superó el umbral
	StatsService.recompute(player, false)
end

-- Calcula daño saliente del jugador (incluye % daño + crítico).
function StatsService.rollOutgoingDamage(player: Player, baseDamage: number): (number, boolean)
	local stats = StatsService.get(player)
	local damage = baseDamage * (1 + (stats.damagePct or 0))
	local isCrit = math.random() < (stats.critChance or 0)
	if isCrit then
		damage *= (stats.critDamage or Config.Combat.BaseCritDamage)
	end
	return math.max(1, math.floor(damage + 0.5)), isCrit
end

-- Registra un impacto acertado y devuelve si se activa Aliento Dracónico (Dracónido).
function StatsService.registerPlayerHit(player: Player): any?
	local stats = StatsService.get(player)
	local rt = ensureRuntime(player)
	rt.hitCounter += 1
	if stats.racePassive and stats.racePassive.Id == "DragonBreath" then
		local every = stats.racePassive.EveryHits or 4
		if rt.hitCounter % every == 0 then
			return stats.racePassive
		end
	end
	return nil
end

-- Aplica daño entrante al jugador respetando Defensa, Escudo y Salvación Celestial (Deidad).
-- Devuelve (dañoFinalEnVida, absorbidoPorEscudo, salvadoPorDeidad).
function StatsService.applyIncomingDamage(player: Player, rawAmount: number): (number, number, boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return 0, 0, false
	end
	local stats = StatsService.get(player)
	local rt = ensureRuntime(player)
	local now = os.clock()
	if rt.shield > 0 and rt.shieldExpiresAt > 0 and now >= rt.shieldExpiresAt then
		rt.shield = 0
		rt.maxShield = 0
	end

	local mitigated = math.max(1, math.floor(rawAmount * (1 - (stats.defense or 0)) + 0.5))
	local absorbed = 0
	if rt.shield > 0 then
		absorbed = math.min(rt.shield, mitigated)
		rt.shield -= absorbed
		mitigated -= absorbed
		if rt.shield <= 0 then
			rt.shield = 0
			rt.maxShield = 0
		end
	end

	local saved = false
	if mitigated >= humanoid.Health and stats.racePassive and stats.racePassive.Id == "CelestialAegis" then
		if now >= rt.aegisReadyAt then
			rt.aegisReadyAt = now + (stats.racePassive.Cooldown or 45)
			humanoid.Health = math.max(1, math.floor(humanoid.MaxHealth * (stats.racePassive.SaveHealPct or 0.35)))
			StatsService.grantShield(player, stats.racePassive.SaveShield or 60, 6.0)
			mitigated = 0
			saved = true
			Remotes.get("CombatFeedback"):FireClient(player, {
				kind = "notice",
				message = "✦ ¡Gracia Celestial te salvó de la muerte!",
			})
		end
	end

	if mitigated > 0 then
		humanoid.Health = math.max(0, humanoid.Health - mitigated)
	end

	StatsService.recompute(player, false)
	return mitigated, absorbed, saved
end

function StatsService.removePlayer(player: Player)
	computed[player] = nil
	runtime[player] = nil
end

function StatsService.start()
	-- Regeneración pasiva (Deidad en cualquier lugar, y regeneración de descanso en el Lobby seguro)
	-- + expiración limpia de escudos.
	task.spawn(function()
		while true do
			task.wait(1.0)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local stats = computed[player]
				local rt = runtime[player]
				if stats and rt then
					if rt.shield > 0 and rt.shieldExpiresAt > 0 and now >= rt.shieldExpiresAt then
						rt.shield = 0
						rt.maxShield = 0
						StatsService.sendState(player)
					end
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					local root = character and character:FindFirstChild("HumanoidRootPart")
					if humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth and root and root:IsA("BasePart") then
						local regen = stats.regenPerSec or 0
						-- En el Lobby seguro (Z < -140) descansa y recupera vida rápido.
						if root.Position.Z < -140 then
							regen += Config.Combat.LobbyRegenPerSec
						end
						if regen > 0 then
							humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + regen)
							if rt.furyActive and humanoid.Health / humanoid.MaxHealth > 0.45 then
								StatsService.recompute(player, false)
							end
						end
					end
				end
			end
		end
	end)
end

return StatsService
