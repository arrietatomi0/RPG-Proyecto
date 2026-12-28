-- Clases del juego. Por ahora solo Guerrero y Mago.
-- El servidor usa estos datos para validar y calcular todo; el cliente solo los muestra.

local Classes = {}

Classes.List = {
	{
		Id = "Guerrero",
		Name = "GUERRERO",
		Tagline = "Cuerpo a cuerpo · Golpe giratorio",
		Description = "Pelea de cerca con golpes de arco y un ataque giratorio que alcanza a todos los enemigos alrededor.",
		Color = Color3.fromRGB(235, 150, 75),
		Basic = {
			Kind = "Melee",
			Name = "Golpe de arco",
			Damage = 12,
			Cooldown = 0.45,
			Range = 6,
			ArcDegrees = 120,
		},
		Ability = {
			Kind = "Spin",
			Name = "Golpe Giratorio",
			Damage = 24,
			Cooldown = 6,
			Radius = 7.5,
		},
	},
	{
		Id = "Mago",
		Name = "MAGO",
		Tagline = "Proyectil a distancia · Meteorito",
		Description = "Ataca desde lejos con un proyectil arcano y invoca un meteorito sobre el punto señalado.",
		Color = Color3.fromRGB(110, 165, 255),
		Basic = {
			Kind = "Projectile",
			Name = "Proyectil Arcano",
			Damage = 10,
			Cooldown = 0.55,
			Range = 28,
			ProjectileSpeed = 70,
			HitRadius = 2.4,
		},
		Ability = {
			Kind = "Meteor",
			Name = "Meteorito",
			Damage = 32,
			Cooldown = 8,
			Range = 32,
			Radius = 6,
			Delay = 0, -- Sin caída: el vórtice y el daño ocurren al pulsar Q.
		},
	},
}

local byId: { [string]: any } = {}
for _, classData in Classes.List do
	byId[classData.Id] = classData
end

function Classes.get(classId: string?): any
	if type(classId) ~= "string" then
		return nil
	end
	return byId[classId]
end

return Classes
