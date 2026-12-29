-- Armas visuales que el personaje sostiene en la mano (por ahora espada y baston).
-- Version compacta (espada 5x11 y baston 5x12) pensada para calzar en la mano de
-- los sprites de 16x24, conservando la paleta y el diseno de los iconos originales:
--   assets compartidos/intersect/resources/items/Sword_04.png  (espada)
--   assets compartidos/intersect/resources/items/Staff_07.png  (baston)
-- Cada fila es una fila de pixeles logicos; "." = transparente.
-- PivotX / PivotY: punto de agarre (coordenadas continuas dentro del sprite;
-- el pixel (x, y) ocupa de x a x+1 y de y a y+1).
-- BaseAngle: hacia donde apunta el arma en el dibujo (grados desde arriba, horario).
local Weapons = {}

Weapons.List = {
	Sword = {
		Id = "Sword",
		Name = "Espada",
		Kind = "Sword",
		TwoHanded = true,
		GridWidth = 5,
		GridHeight = 11,
		PivotX = 2.5,
		PivotY = 9.0,
		BaseAngle = 0,
		Rows = {
			"..a..",
			".ada.",
			".adb.",
			".adb.",
			".adb.",
			".adb.",
			".adb.",
			"afgfa",
			"..h..",
			"..h..",
			".afa.",
		},
		Palette = {
			a = Color3.fromRGB(0, 0, 0),
			b = Color3.fromRGB(183, 181, 204),
			c = Color3.fromRGB(156, 154, 186),
			d = Color3.fromRGB(220, 219, 230),
			e = Color3.fromRGB(128, 128, 128),
			f = Color3.fromRGB(202, 162, 23),
			g = Color3.fromRGB(136, 108, 15),
			h = Color3.fromRGB(96, 96, 96),
		},
	},
	Staff = {
		Id = "Staff",
		Name = "Bastón",
		Kind = "Staff",
		TwoHanded = false,
		GridWidth = 5,
		GridHeight = 12,
		PivotX = 2.5,
		PivotY = 8.5,
		BaseAngle = 0,
		Rows = {
			".aaa.",
			"abeba",
			"accca",
			"abeba",
			".aaa.",
			".aea.",
			".aba.",
			".aea.",
			".aba.",
			".aea.",
			".aba.",
			"..a..",
		},
		Palette = {
			a = Color3.fromRGB(21, 21, 21),
			b = Color3.fromRGB(168, 168, 168),
			c = Color3.fromRGB(65, 93, 102),
			d = Color3.fromRGB(52, 52, 52),
			e = Color3.fromRGB(215, 215, 215),
		},
	},
}

-- Arma equipada visualmente segun la clase elegida.
Weapons.ByClass = {
	Guerrero = "Sword",
	Mago = "Staff",
}

function Weapons.get(id: string?): any
	if type(id) ~= "string" then
		return nil
	end
	return Weapons.List[id]
end

function Weapons.forClass(classId: string?): string?
	if type(classId) ~= "string" then
		return nil
	end
	return Weapons.ByClass[classId]
end

return Weapons
