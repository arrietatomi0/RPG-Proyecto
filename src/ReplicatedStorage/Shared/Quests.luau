-- Misiones y logros con seguimiento en servidor y recompensas reales (Oro, XP y Giros).
-- El progreso se persiste con ProfileService. Las misiones con Repeatable = true
-- pueden reclamarse una y otra vez al volver a completar el objetivo.
local Quests = {}

Quests.List = {
	{
		Id = "caza_esqueletos",
		Name = "Pradera de los Caídos",
		Description = "Derrota 5 Esqueletos en el Piso 1 de la Torre.",
		Kind = "kill_skeleton",
		Target = 5,
		Repeatable = true,
		Rewards = { Gold = 120, Xp = 60, Spins = 0 },
	},
	{
		Id = "purga_orcos",
		Name = "Purga de los Pisos Altos",
		Description = "Derrota 10 Orcos o Chamanes en los Pisos 2 y 3.",
		Kind = "kill_orc",
		Target = 10,
		Repeatable = true,
		Rewards = { Gold = 280, Xp = 140, Spins = 1 },
	},
	{
		Id = "caza_elites",
		Name = "Cazador de Élites",
		Description = "Derrota 3 enemigos Élite en la Torre.",
		Kind = "kill_elite",
		Target = 3,
		Repeatable = true,
		Rewards = { Gold = 320, Xp = 180, Spins = 1 },
	},
	{
		Id = "azote_jefes",
		Name = "Azote de Jefes",
		Description = "Derrota al Jefe de cualquier Piso de la Torre.",
		Kind = "kill_boss",
		Target = 1,
		Repeatable = true,
		Rewards = { Gold = 450, Xp = 260, Spins = 2 },
	},
	{
		Id = "salas_expedicion",
		Name = "Conquistador de la Torre",
		Description = "Completa 3 runs de Piso en la Torre.",
		Kind = "clear_room",
		Target = 3,
		Repeatable = true,
		Rewards = { Gold = 260, Xp = 120, Spins = 1 },
	},
	{
		Id = "maestro_forjador",
		Name = "Maestro Forjador",
		Description = "Mejora cualquier armadura o arma en la Forja del Inventario.",
		Kind = "upgrade_item",
		Target = 1,
		Repeatable = false,
		Rewards = { Gold = 220, Xp = 100, Spins = 1 },
	},
	{
		Id = "primera_habilidad",
		Name = "Despertar Marcial",
		Description = "Aprende tu primera habilidad en el Árbol de Habilidades.",
		Kind = "learn_skill",
		Target = 1,
		Repeatable = false,
		Rewards = { Gold = 180, Xp = 80, Spins = 1 },
	},
	{
		Id = "coleccion_razas",
		Name = "Coleccionista de Linajes",
		Description = "Descubre al menos 2 razas diferentes en el Gacha.",
		Kind = "discover_races",
		Target = 2,
		Repeatable = false,
		Rewards = { Gold = 400, Xp = 150, Spins = 2 },
	},
	{
		Id = "veterano_combate",
		Name = "Veterano de Guerra",
		Description = "Derrota 50 enemigos en total a lo largo de tus partidas.",
		Kind = "kill_any",
		Target = 50,
		Repeatable = false,
		Rewards = { Gold = 800, Xp = 400, Spins = 3 },
	},
}

local byId: { [string]: any } = {}
for _, quest in ipairs(Quests.List) do
	byId[quest.Id] = quest
end

function Quests.get(id: string?): any
	if type(id) ~= "string" then
		return nil
	end
	return byId[id]
end

return Quests
