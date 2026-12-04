--!strict
-- ModelosAmatista (ReplicatedStorage, 2026-12-05): modelos 3D de piezas para los objetos de las MINAS DE AMATISTA.
-- Los usan el inventario y la tienda (MedievalUI.modeloMaterial), el botin que cae al suelo (BotinEnemigos) y
-- las vetas del mapa (ZonaMinasAmatista reutiliza la misma paleta).
--
--   * construirAmatista(): racimo de cristales de amatista sobre su matriz de roca (material "Amatista").
--   * construirNucleo(): NUCLEO DE AMATISTA, objeto especial de mision. Diseno de GEODA partida por la mitad:
--     exterior rocoso (corteza gris parda irregular), anillo de calcedonia y el interior hueco tapizado de
--     cristales: CUARZO BLANCO junto a la corteza y AMATISTA purpura hacia el centro, que convergen en un corazon
--     que brilla. El hueco mira a +Z (camara de MedievalUI.encuadrarVista).
-- Todas las piezas van ancladas y sin colision; el pivote queda centrado y recto.

local ModelosAmatista = {}

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local PI = math.pi
local MAT = Enum.Material

ModelosAmatista.COLORES = {
	Profunda = Color3.fromRGB(74, 30, 120),
	Media = Color3.fromRGB(124, 58, 184),
	Clara = Color3.fromRGB(172, 116, 232),
	Lila = Color3.fromRGB(218, 188, 255),
	Brillo = Color3.fromRGB(200, 130, 255),
	Corteza = Color3.fromRGB(92, 84, 82),
	CortezaOscura = Color3.fromRGB(62, 56, 58),
	Calcedonia = Color3.fromRGB(196, 178, 214),
	Cuarzo = Color3.fromRGB(246, 244, 252), -- cuarzo blanco del interior de la geoda
	CuarzoLechoso = Color3.fromRGB(228, 222, 238),
}
local COL = ModelosAmatista.COLORES

local function pieza(m: Model, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, transparencia: number?, forma: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.Transparency = transparencia or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if forma then
		p.Shape = forma
	end
	p.Parent = m
	return p
end

-- Cristal de amatista: prisma con la punta en cuna (dos cunas forman la piramide de la punta).
-- `base` es el pie del cristal; crece hacia su +Y.
function ModelosAmatista.cristal(m: Model, base: CFrame, ancho: number, alto: number, color: Color3, punta: Color3?)
	local cuerpo = alto * 0.7
	pieza(m, "CristalAmatista", V3(ancho, cuerpo, ancho), base * CF(0, cuerpo / 2, 0), MAT.Glass, color, 0.08)
	local h = alto - cuerpo
	local c = punta or COL.Lila
	-- punta piramidal: dos cunas espalda con espalda
	local w1 = Instance.new("WedgePart")
	w1.Name = "PuntaAmatista"
	w1.Anchored, w1.CanCollide, w1.CanTouch, w1.CanQuery, w1.CastShadow = true, false, false, false, false
	w1.Size = V3(ancho, h, ancho / 2)
	w1.CFrame = base * CF(0, cuerpo + h / 2, -ancho / 4)
	w1.Material = MAT.Glass
	w1.Color = c
	w1.Transparency = 0.05
	w1.Parent = m
	local w2 = w1:Clone()
	w2.CFrame = base * CF(0, cuerpo + h / 2, ancho / 4) * ANG(0, PI, 0)
	w2.Parent = m
end

-- Racimo de amatista sobre roca (icono del material)
function ModelosAmatista.construirAmatista(): Model
	local m = Instance.new("Model")
	m.Name = "Amatista"
	pieza(m, "Matriz", V3(1.9, 0.55, 1.5), CF(0, -0.75, 0) * ANG(0, 0.3, 0.05), MAT.Slate, COL.Corteza)
	pieza(m, "MatrizLado", V3(1.0, 0.45, 0.9), CF(0.7, -0.8, 0.35) * ANG(0.2, 0.9, 0.1), MAT.Rock, COL.CortezaOscura)
	local racimo = {
		{ 0, 0, 0, 0.55, 2.0, COL.Media },
		{ 0.5, 0, 0.15, 0.42, 1.45, COL.Clara },
		{ -0.48, 0, -0.1, 0.4, 1.3, COL.Media },
		{ 0.15, 0, -0.45, 0.34, 1.05, COL.Profunda },
		{ -0.2, 0, 0.45, 0.3, 0.95, COL.Clara },
	}
	local inclinaciones = { { 0, 0 }, { 0.1, -0.42 }, { -0.1, 0.45 }, { -0.4, 0.1 }, { 0.38, -0.1 } }
	for i, c in ipairs(racimo) do
		local inc = inclinaciones[i]
		ModelosAmatista.cristal(m, CF(c[1], -0.55, c[3]) * ANG(inc[1], 0, inc[2]), c[4], c[5], c[6])
	end
	pieza(m, "Destello", V3(0.18, 0.18, 0.18), CF(0.05, 0.95, 0.3), MAT.Neon, COL.Lila, 0, Enum.PartType.Ball)
	m.WorldPivot = CFrame.identity
	return m
end

-- Nucleo de Amatista: geoda partida (exterior rocoso, interior cristalino purpura). El hueco mira a +Z.
function ModelosAmatista.construirNucleo(): Model
	local m = Instance.new("Model")
	m.Name = "NucleoAmatista"
	m:SetAttribute("ObjetoMision", true)
	local rng = Random.new(5151)
	local R = 1.15 -- radio de la geoda
	-- Corteza: casquete de bloques irregulares en la mitad trasera (z <= 0) + borde del corte
	local n = 0
	for fila = 0, 6 do
		local lat = -PI / 2 + (fila + 0.5) * (PI / 7) -- latitud
		local anillo = math.max(3, math.floor(10 * math.cos(lat) + 0.5))
		for k = 0, anillo - 1 do
			local lon = (k + 0.5 + (fila % 2) * 0.5) * (PI / anillo) -- media vuelta: z <= 0
			local dir = V3(math.cos(lat) * math.cos(lon), math.sin(lat), -math.cos(lat) * math.sin(lon))
			local tam = V3(rng:NextNumber(0.55, 0.8), rng:NextNumber(0.55, 0.8), rng:NextNumber(0.3, 0.45)) * (0.75 + 0.35 * math.cos(lat))
			local cf = CFrame.lookAt(dir * (R - 0.12), dir * 3) * ANG(0, 0, rng:NextNumber(0, PI))
			n += 1
			pieza(m, "Corteza", tam, cf, if n % 3 == 0 then MAT.Slate else MAT.Rock, if n % 2 == 0 then COL.Corteza else COL.CortezaOscura)
		end
	end
	-- Relleno de la corteza por detras de la cara del corte: discos escalonados (una bola entera tapaba el hueco
	-- en la vista del inventario y la geoda salia como una bola oscura)
	local plano = ANG(0, PI / 2, 0) -- el eje de un Cylinder es X: lo giramos para que mire a +Z
	for i, d in ipairs({ { -0.35, 2.05 }, { -0.7, 1.75 }, { -0.98, 1.2 } }) do
		pieza(m, "FondoGeoda" .. i, V3(0.36, R * d[2], R * d[2]), CF(0, 0, d[1]) * plano, MAT.Rock, COL.CortezaOscura, 0, Enum.PartType.Cylinder)
	end
	-- Cara del corte: anillo de calcedonia lila (disco) y la cavidad oscura
	pieza(m, "BordeCorteza", V3(0.16, R * 2.15, R * 2.15), CF(0, 0, 0.02) * plano, MAT.Rock, COL.Corteza, 0, Enum.PartType.Cylinder)
	pieza(m, "Calcedonia", V3(0.18, R * 1.78, R * 1.78), CF(0, 0, 0.06) * plano, MAT.SmoothPlastic, COL.Calcedonia, 0, Enum.PartType.Cylinder)
	pieza(m, "Cavidad", V3(0.2, R * 1.5, R * 1.5), CF(0, 0, 0.09) * plano, MAT.SmoothPlastic, COL.Profunda, 0, Enum.PartType.Cylinder)
	-- Cristales del interior, como una geoda real: junto a la corteza una capa de CUARZO BLANCO (lechoso y
	-- translucido) que pasa a AMATISTA purpura cada vez mas intensa hacia el centro.
	local cuarzo = { COL.Cuarzo, COL.CuarzoLechoso, COL.Cuarzo }
	for k = 0, 17 do
		local a = k * (2 * PI / 18) + rng:NextNumber(-0.1, 0.1)
		local r = R * rng:NextNumber(0.62, 0.7)
		local pie = V3(math.cos(a) * r, math.sin(a) * r, 0.1)
		local haciaCentro = (V3(0, 0, 0.5) - pie).Unit
		local base = CFrame.lookAt(pie, pie + haciaCentro) * ANG(-PI / 2, 0, 0) -- su +Y apunta al centro
		ModelosAmatista.cristal(m, base, rng:NextNumber(0.15, 0.2), rng:NextNumber(0.3, 0.42), cuarzo[k % #cuarzo + 1], COL.Cuarzo)
	end
	local amatista = { COL.Clara, COL.Media, COL.Clara, COL.Profunda }
	for k = 0, 13 do
		local a = k * (2 * PI / 14) + 0.2 + rng:NextNumber(-0.12, 0.12)
		local r = R * rng:NextNumber(0.4, 0.5)
		local pie = V3(math.cos(a) * r, math.sin(a) * r, 0.12)
		local haciaCentro = (V3(0, 0, 0.6) - pie).Unit
		local base = CFrame.lookAt(pie, pie + haciaCentro) * ANG(-PI / 2, 0, 0)
		ModelosAmatista.cristal(m, base, rng:NextNumber(0.2, 0.27), rng:NextNumber(0.45, 0.65), amatista[k % #amatista + 1])
	end
	for k = 0, 5 do
		local a = k * (2 * PI / 6) + 0.3
		local pie = V3(math.cos(a) * R * 0.2, math.sin(a) * R * 0.2, 0.12)
		local base = CFrame.lookAt(pie, pie + V3(math.cos(a) * 0.4, math.sin(a) * 0.4, 1)) * ANG(-PI / 2, 0, 0)
		ModelosAmatista.cristal(m, base, 0.2, 0.5, if k % 2 == 0 then COL.Media else COL.Profunda)
	end
	-- Corazon que brilla
	local corazon = pieza(m, "CorazonAmatista", V3(0.42, 0.42, 0.42), CF(0, 0, 0.32), MAT.Neon, COL.Brillo, 0.1, Enum.PartType.Ball)
	local luz = Instance.new("PointLight")
	luz.Color = COL.Brillo
	luz.Brightness = 1.2
	luz.Range = 7
	luz.Parent = corazon
	local cf, _ = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position)
	return m
end

return ModelosAmatista
