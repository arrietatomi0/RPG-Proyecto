-- Config compartida: valores que usan el servidor y el cliente.
-- Cambia estos números para ajustar el balance sin tocar la lógica.

local Config = {}

Config.GameName = "Proyecto RPG" -- Nombre provisorio; se define más adelante.

Config.Player = {
	MaxHealth = 100,
	WalkSpeed = 16,
	JumpEnabled = false,
	TurnSpeed = 22, -- Radianes por segundo al girar hacia el cursor.
}

-- Cámara isométrica fija: siempre centrada en el jugador.
Config.Camera = {
	YawDegrees = 45, -- Giro horizontal de la vista.
	PitchDegrees = -42, -- Inclinación hacia abajo.
	Distance = 44, -- Distancia de referencia (el juego arranca con MaxDistance).
	MinDistance = 22, -- Máximo acercamiento con la ruedita.
	MaxDistance = 70, -- Máximo alejamiento con la ruedita.
	ZoomStep = 4, -- Studs por paso de la ruedita.
	FieldOfView = 36, -- Campo de visión bajo para un aspecto casi ortográfico.
	TargetHeight = 1.5, -- Altura del punto que sigue la cámara, sobre el root del personaje.
	FollowSmoothing = 14, -- Mayor = la cámara sigue más pegada.
}

-- Los valores de ataque básico y habilidad de cada clase viven en Shared/Classes.luau.

-- Dash: impulso corto con invulnerabilidad breve.
Config.Dash = {
	Speed = 72,
	Duration = 0.16,
	Cooldown = 1.6,
	Invulnerability = 0.22, -- Segundos que el jugador no recibe daño.
}

-- Sprite 2D del personaje (se dibuja sobre el avatar oculto de Roblox).
-- El tamaño está en studs (unidades del mundo), igual que los tiles del piso
-- (1 tile = 3,2 studs = 32 px de textura): así el personaje mantiene la misma
-- proporción respecto del escenario sin importar cuánto se acerque o aleje la cámara.
Config.Sprite = {
	Width = 3.2, -- Studs (32 px de textura: 1 tile de ancho).
	Height = 4.8, -- Studs (48 px de textura: 1,5 tiles de alto).
	FrameTime = 0.15, -- Segundos entre fotogramas al caminar.
}

Config.AimMaxDistance = 80 -- Distancia máxima del punto de mira que acepta el servidor.

-- Sprite 2D de los enemigos (misma celda 32x48 que el sprite del jugador).
Config.EnemySprite = {
	Width = 3.2, -- Studs.
	Height = 4.8, -- Studs.
}

-- Enemigos (los datos detallados de IA, élites y jefes viven en Shared/Enemies.luau).
-- Se mantiene esta tabla por compatibilidad con módulos previos.
Config.Enemies = {
	Skeleton = { DisplayName = "Esqueleto", Health = 120, RespawnDelay = 1.5, XpReward = 14 },
	SkeletonArcher = { DisplayName = "Esqueleto Arquero", Health = 95, RespawnDelay = 1.5, XpReward = 18 },
	Orc = { DisplayName = "Orco", Health = 165, RespawnDelay = 1.5, XpReward = 22 },
	OrcShaman = { DisplayName = "Chamán Orco", Health = 135, RespawnDelay = 1.5, XpReward = 28 },
	BoneLord = { DisplayName = "Señor de Huesos", Health = 680, RespawnDelay = 3.0, XpReward = 140 },
	OrcWarlord = { DisplayName = "Caudillo Orco", Health = 1050, RespawnDelay = 3.0, XpReward = 240 },
}

-- Combate general: críticos, defensa y regeneración fuera de combate.
Config.Combat = {
	BaseCritChance = 0.06, -- 6% base.
	BaseCritDamage = 1.65, -- 165% daño en crítico.
	MaxDefense = 0.70, -- Tope de reducción de daño por defensa (70%).
	MaxCooldownReduction = 0.55, -- Tope de reducción de enfriamiento (55%).
	LobbyRegenPerSec = 10, -- Regeneración pasiva de vida en el Lobby.
}

-- Economía, forja y compra de giros con oro.
Config.Economy = {
	StartingGold = 50,
	SpinGoldCost = 250, -- Precio de 1 giro de raza con oro.
	MaxUpgradeLevel = 5,
	UpgradeStatStep = 0.16, -- +16% estadísticas del objeto por cada nivel de forja (+1..+5).
	UpgradeBaseCost = 60, -- Costo = UpgradeBaseCost * (nivelActual + 1) * multiplicadorRareza.
}

-- Sonidos de retroalimentación (opcionales; si el ID está vacío no reproduce error).
Config.Audio = {
	MasterVolume = 0.45,
	Sounds = {
		Swing = "",
		Cast = "",
		Hit = "",
		Crit = "",
		LevelUp = "",
		Loot = "",
		Forge = "",
		BossWarn = "",
	},
}

-- Experiencia y progresión.
-- Curva: XP para pasar del nivel L al L+1 = round((BaseXp + Growth * L^Exponent) * XpMultiplier).
-- Empieza suave (los primeros niveles caen en pocos enemigos) y el término
-- cuadrático domina en los niveles altos, haciendo que cada vez cueste más.
-- Balance: con la curva actual se necesitan ~346.500 XP para llegar al nivel 100
-- (1,5x la curva anterior). Con ~7.700 XP por hora de farmeo (unos 550 enemigos
-- por hora a 14 XP promedio) son ~45 horas de juego. Ajustable con XpMultiplier.
Config.Experience = {
	MaxLevel = 100,
	BaseXp = 12, -- Parte plana: hace fluidos los primeros niveles.
	Growth = 0.7, -- Cuánto suma el término por nivel.
	Exponent = 2, -- Crecimiento cuadrático del costo por nivel.
	XpMultiplier = 1.5, -- 1,5x más exigente (subir/bajar para calibrar el ritmo).
	StartingSkillPoints = 0, -- Sin punto inicial: el primero llega al nivel 5.
	SkillPointInterval = 5, -- +1 punto de habilidad cada 5 niveles (5, 10, 15...).
}

-- Efectos de ataque (pixel art) dibujados en el cliente. Los datos de los
-- fotogramas están en Shared/Assets/CombatFx.luau; acá se ajusta su tamaño en
-- el mundo, velocidad y el impulso leve del personaje al atacar.
-- Config de los efectos de ataque (fotogramas en Shared/Assets/CombatFx.luau).
-- Width/Height son el tamaño en "píxeles de efecto"; con PixelsPerStud=20 se
-- convierten a studs en el mundo.
Config.CombatFx = {
	PixelsPerStud = 20, -- Unidades de Width/Height de Effects que equivalen a 1 stud (20 = 1 stud).
	-- Los efectos se dibujan con tamaño fijo en studs, así escalan con el zoom
	-- junto con el escenario.
	AttackSwing = {
		Duration = 0.18, -- Segundos que dura el impulso del personaje al atacar.
		Offset = 0.25, -- Studs que se adelanta el sprite hacia el ataque.
		TiltDegrees = 7, -- Grados que se inclina el sprite como máximo.
	},
	-- Tajo del Guerrero (clic izquierdo): varias líneas de tajo en abanico que
	-- cubren el arco del golpe y llegan hasta su alcance.
	SlashFan = {
		Offsets = { -0.35, 0, 0.35 }, -- Fracción de ArcDegrees para cada línea (0 = hacia la mira).
		StepDelay = 0.035, -- Segundos entre una línea y la siguiente.
	},
	-- Bola del Mago (clic izquierdo): usa la animación AstralConvergence.
	-- Los fotogramas 0..18 son la bola que se forma y se encoge; desde el 19 es la explosión.
	AstralProjectile = {
		Scale = 0.5, -- Tamaño de la bola mientras viaja (1 = tamaño completo del efecto).
		BallStartFrame = 0,
		BallEndFrame = 18,
		ExplosionStartFrame = 19,
		BallCenterY = 51.3, -- Centro de la bola en píxeles del efecto (0 = arriba).
	},
	Effects = {
		Slash = { Width = 128, Height = 128, Speed = 1 }, -- Guerrero: clic izquierdo.
		Shockwave = { Width = 520, Height = 325, Speed = 1.135 }, -- Guerrero: Q (1,85 s; 0,25 s menos que antes).
		AstralConvergence = { Width = 320, Height = 200, Speed = 1.3 }, -- Mago (otros elementos): clic izquierdo.
		-- Bola de Fuego (Mago de Fuego, clic izquierdo): exportada del codex 25d con
		-- size 0.50, gain 0.50, dither 0.90, tailLength 2.0, sparks 25, debris 11,
		-- ringSize 0.5, hitstop 0, flash 0.7 y snap 2.2 (ver assets compartidos/animaciones-mago/ajustes).
		FireballProjectile = { Width = 224, Height = 224, Speed = 1 }, -- Bola con cola en vuelo (30 frames, recorte 128x128).
		FireballImpact = { Width = 288, Height = 288, Speed = 1 }, -- Explosion de la bola (26 frames, recorte 128x128).
		-- Paladin (Guerrero): animaciones de assets compartidos/animaciones-espada.
		-- Basic: 8 hojas direccionales (se elige la de la dirección, no se rota el
		-- sprite), ancladas al piso del lanzador; escala para el alcance de 6 studs.
		SwordSlash0 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash1 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash2 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash3 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash4 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash5 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash6 = { Width = 536, Height = 335, Speed = 1 },
		SwordSlash7 = { Width = 536, Height = 335, Speed = 1 },
		FullCircleSlash = { Width = 496, Height = 496, Speed = 1.25 }, -- Q: Tajo Circular (radio visual ~7,5 studs).
		ChargeSlash = { Width = 620, Height = 620, Speed = 1.5 }, -- E: Embestida (recorrido visual ~10 studs).
		GiantSword = { Width = 588, Height = 368, Speed = 1 }, -- R: Espada Gigante (explosion visual ~11 studs).
		FireExplosion = { Width = 400, Height = 250, Speed = 1 }, -- Mago de Fuego: Q (Explosión Ígnea, 2,7 s).
		FireVortex = { Width = 430, Height = 269, Speed = 1.45 }, -- Vórtice (el Mago de Fuego lo usa a velocidad 1: 4,9 s).
		-- Espadachin:
		--   Basic: Tajo Rift (dos cortes diagonales fijos que alternan formando una
		--   cruz; el par se dibuja centrado en el punto de golpe, delante del jugador).
		--   Q: Tornado de Filos (viaja delante del jugador hacia el cursor).
		--   E: Tajos Dimensionales (varios cortes en el punto del cursor).
		--   R: Ultimo Suspiro (definitiva en el punto del cursor).
		RiftSlash = { Width = 352, Height = 220, Speed = 1 },
		RiftSlashAlt = { Width = 352, Height = 220, Speed = 1 },
		BladeTornado = { Width = 416, Height = 260, Speed = 1 },
		DimensionalRend = { Width = 384, Height = 240, Speed = 1 },
		LastBreath = { Width = 616, Height = 385, Speed = 1 },
		-- Tanque (Guerrero): animaciones de assets compartidos/animaciones-tanque.
		-- Basic y E usan 8 hojas direccionales exportadas del codex (se elige la
		-- hoja de la dirección, nunca se rota el sprite). Q y R son de 360°.
		CrushingBlow0 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow1 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow2 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow3 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow4 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow5 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow6 = { Width = 450, Height = 281, Speed = 1 },
		CrushingBlow7 = { Width = 450, Height = 281, Speed = 1 },
		WarCry = { Width = 666, Height = 416, Speed = 1 }, -- Q: Grito de Guerra (radio visual ~10 studs, +30%).
		TitanStomp0 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp1 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp2 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp3 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp4 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp5 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp6 = { Width = 686, Height = 429, Speed = 1 },
		TitanStomp7 = { Width = 686, Height = 429, Speed = 1 },
		TitanShield = { Width = 907.2, Height = 567, Speed = 1 }, -- R: Escudos Titánicos (+40%: radio visual ~17 studs).
		-- Mago de Hielo:
		IceShardProjectile = { Width = 220, Height = 220, Speed = 1 },
		IceShardImpact = { Width = 200, Height = 200, Speed = 1 },
		FrostLanceRain = { Width = 600, Height = 375, Speed = 1 },
		FrostWheel0 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel1 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel2 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel3 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel4 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel5 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel6 = { Width = 400, Height = 250, Speed = 1 },
		FrostWheel7 = { Width = 400, Height = 250, Speed = 1 },
		IceShatter = { Width = 600, Height = 375, Speed = 1 },
		StarbladeCataclysm = { Width = 600, Height = 375, Speed = 1 }, -- Mago de Fuego: R (Cataclismo Estelar, 6,5 s).
	},
}

-- Sistema de razas (por ahora solo texto: no cambia apariencia ni atributos de juego).
Config.Race = {
	StartingSpins = 10, -- Giros gratis al entrar.
	SpinRewardPerLevel = 1, -- Giros ganados por cada subida de nivel.
	SpinRewardPerDummy = 0, -- Por ahora derrotar enemigos no da giros.
	ConfirmHighRarity = true, -- Pide confirmación antes de reemplazar Legendaria o Secreta.
	RollAnimationTime = 5.0, -- Duración de la ruleta antes de mostrar la raza obtenida (giro + frenado).
}

return Config
