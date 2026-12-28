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
	Distance = 44, -- Distancia inicial al jugador.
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

-- Enemigos. Por ahora son estáticos: no se mueven ni atacan.
Config.Enemies = {
	Skeleton = { DisplayName = "Esqueleto", Health = 120, RespawnDelay = 1.5 },
	Orc = { DisplayName = "Orco", Health = 120, RespawnDelay = 1.5 },
}

-- Efectos de ataque (pixel art) dibujados en el cliente. Los datos de los
-- fotogramas están en Shared/Assets/CombatFx.luau; acá se ajusta su tamaño en
-- el mundo, velocidad y el impulso leve del personaje al atacar.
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
		AstralConvergence = { Width = 320, Height = 200, Speed = 1.3 }, -- Mago: clic izquierdo (explosión).
		FireVortex = { Width = 430, Height = 269, Speed = 1.45 }, -- Mago: Q (3,3 s; 1,5 s menos que antes).
	},
}

-- Sistema de razas (por ahora solo texto: no cambia apariencia ni atributos de juego).
Config.Race = {
	StartingSpins = 10, -- Giros gratis al entrar.
	SpinRewardPerDummy = 1, -- Giros ganados al derrotar un muñeco de práctica.
	ConfirmHighRarity = true, -- Pide confirmación antes de reemplazar Legendaria o Secreta.
	RollAnimationTime = 1.8, -- Duración de la ruleta antes de mostrar la raza obtenida.
}

return Config
