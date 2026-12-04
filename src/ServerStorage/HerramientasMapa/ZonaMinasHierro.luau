--!strict
--[[
ZonaMinasHierro (ModuleScript, 2026-12-01): construye las MINAS DE HIERRO dentro de la cordillera OESTE, al
final de la Calle Oeste (Workspace.MapaMedieval.ZonaMinasHierro).

Terreno (Terrain, solo si opciones.terreno ~= false). Todo se reescribe con WriteVoxels en una franja
(x -856..-392, z -264..264) con la MISMA funcion de relieve que el constructor del mapa, asi que se funde sin
escalones con lo que la rodea:
  * Cordillera ensanchada: el pie pasa de x = -640 a x = -548 frente a la mina (talud rocoso y ladera con
    crestas hasta ~120) y vuelve al pie original en |z| = 250; al oeste se une a las cumbres originales.
  * Lomas y una vaguada suaves en la pradera entre la Calle Oeste y la montana: el camino SUBE Y BAJA.
  * Camino de tierra pintado sobre el propio relieve (sin explanada): sale del final de la Calle Oeste
    (-380, 0), cruza las lomas, llega al pie de la montana y sube en RAMPA por la ladera (corte y terraplen)
    hasta un rellano pequeno a y = 16 con la boca de la mina, excavado en la ladera.
  * Tunel que BAJA de la boca (y = 16) a la caverna (y = 0) con entibado, y CAVERNA interior excavada con bolas
    de aire (unos 90 x 120 studs de planta y hasta ~34 de alto), suelo llano a y = 0 y dos columnas de roca;
    por encima quedan 30-80 studs de montana.

Piezas (siempre):
  ZonaMinasHierro/
    Formaciones/  VetaHierro_N (Model, TipoRecurso = "Hierro"): roca madre contra la pared con nodulos de
                  hematites y destellos metalicos (Mineral = true) y una luz tenue. Se pican con el Pico
                  (Mineria): +1 Perfil.Hierro por golpe, 6 cargas, se agotan y se regeneran a los 45 s.
    Decoracion/   Bocamina (arco de sillares, cartel, antorchas), entibado y faroles del tunel, via con
                  vagonetas, mena, cajas y barriles en el rellano, barandilla y faroles de la rampa, poste
                  indicador, penascos, antorchas en las paredes, espeleotemas, guarida del Trol con huesos.
    Enemigos/     TrolCaverna x3 (ModeloTrolCaverna + plantilla ServerStorage.PlantillasEnemigos.TrolCaverna).
                  IAEnemigos y SistemaCombate los registran (MapaMedieval) y reaparecen en su sitio.
  Ademas retira del Workspace el TrolCaverna provisional del pueblo (para que no quede duplicado) y quita la
  vegetacion, rocas y pinos que queden enterrados o en el aire por el relieve nuevo, o sobre el camino.

Uso:
  * Suelto (Command Bar, modo Edit):  loadstring(game.ServerStorage.HerramientasMapa.CrearZonaMinasHierro.Source)()
  * Dentro del constructor completo: MapaParte2 lo llama en la seccion "ZonaMinasHierro".
Es idempotente: si ya existe MapaMedieval.ZonaMinasHierro la sustituye. Todo queda anclado.
]]

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local ZonaMinasHierro = {}

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local PI, rad, cos, sin = math.pi, math.rad, math.cos, math.sin
local MAT = Enum.Material

ZonaMinasHierro.PIE = -548 -- pie de la cordillera ensanchada frente a la mina (el original esta en x = -640)
ZonaMinasHierro.Y_BOCA = 16 -- altura del rellano y del suelo de la boca
ZonaMinasHierro.BOCA = V3(-574, 16, 0) -- cara nominal de la boca (la real se mide: ~2.3 studs mas al este)
ZonaMinasHierro.CAVERNA = V3(-642, 0, 0) -- centro de la caverna (suelo a y = 0)
-- Rellano excavado en la ladera delante de la boca (pequeno: sin explanada). Medido en Studio: con 20 de ancho
-- el hueco util quedaba en ~16 y las jambas del arco (+-9.7) se metian en sus paredes; con 28 queda ~24.
ZonaMinasHierro.RELLANO = { x0 = -574, x1 = -551, z0 = -14, z1 = 14 }
-- Segundo tunel (cerrado hasta una mision futura): sale de la pared norte de la caverna hacia el interior de
-- la montana. La reja y la barrera invisible estan en PASO_REJA; mas alla el tunel acaba en un derrumbe.
ZonaMinasHierro.TUNEL_RESTRINGIDO = { x = -652, zIni = -48, zFin = -112, zReja = -84 }
-- (2026-12-05) Abierto: el tunel sigue hasta las MINAS DE AMATISTA (ZonaMinasAmatista). Con false vuelve la reja.
ZonaMinasHierro.PASO_ABIERTO = true
-- Tunel en bajada: de la boca (y = 16) al suelo de la caverna (y = 0)
ZonaMinasHierro.TUNEL_ARRIBA = V3(-570, 16, 0)
ZonaMinasHierro.TUNEL_ABAJO = V3(-612, 0, 0)
-- Camino: tramo por la pradera (sigue el relieve) y rampa por la ladera hasta el rellano (corte y terraplen)
ZonaMinasHierro.CAMINO = {
	V3(-380, 0, 0),
	V3(-412, 0, 3),
	V3(-440, 0, 10),
	V3(-470, 0, 3),
	V3(-500, 0, -4),
	V3(-521, 0, 22),
	V3(-531, 0, 44),
}
-- Rampa: puntos con su altura (el primero enlaza con el final del camino)
ZonaMinasHierro.RAMPA = {
	V3(-531, -1, 44), -- y < 0: se toma la del terreno
	V3(-545, 8, 28),
	V3(-553, 13.5, 14),
	V3(-555, 16, 7),
}
-- Franja de Terrain que se reescribe (multiplos de 4: rejilla de voxeles)
ZonaMinasHierro.FRANJA = { x0 = -856, x1 = -392, z0 = -264, z1 = 264 }
-- El ensanche es pleno en |z| <= zPleno y vuelve al pie original (x = -640) en |z| = zFin; al oeste se
-- desvanece entre xFondo y xFinFondo (detras manda la cordillera original)
local ENSANCHE = { zPleno = 140, zFin = 250, xFondo = -760, xFinFondo = -830 }

-- Medidas del HUECO que se excava. Medido en Studio: el Terrain suaviza los bordes que no caen en la rejilla de
-- 4 studs y el hueco util queda ~2 studs mas estrecho por cada lado (con 14 de ancho y boveda de radio 7 quedaba
-- un paso de 9 x 11). Con estas medidas queda ~14 de ancho y ~12.5 de alto (el Trol mide 8.8).
local TUNEL = { ancho = 18, altoRecto = 10, radioBoveda = 9, yBoveda = 9 }

export type Opciones = {
	camino: boolean?, -- pintar el camino y su decoracion (poste, piedras, faroles)
	limpiarVegetacion: boolean?,
	terreno: boolean?, -- cordillera, lomas, rampa, rellano, tunel y caverna de Terrain
	enemigos: boolean?, -- los 3 Trols (necesita la plantilla del Trol articulado)
	amatista: boolean?, -- reconstruir despues las Minas de Amatista (por defecto si)
}

local COL = {
	Roca = Color3.fromRGB(98, 92, 88),
	RocaOscura = Color3.fromRGB(70, 66, 64),
	Oxido = Color3.fromRGB(136, 74, 50),
	OxidoOscuro = Color3.fromRGB(104, 58, 42),
	Metal = Color3.fromRGB(184, 186, 194),
	Hierro = Color3.fromRGB(70, 70, 76),
	Madera = Color3.fromRGB(96, 66, 42),
	MaderaOscura = Color3.fromRGB(66, 44, 28),
	Sillar = Color3.fromRGB(132, 124, 114),
	SillarOscuro = Color3.fromRGB(110, 102, 94),
	Fuego = Color3.fromRGB(255, 150, 60),
	FuegoClaro = Color3.fromRGB(255, 210, 120),
	Hueso = Color3.fromRGB(226, 214, 186),
}

local rng = Random.new(7311)
local function rnd(a: number, b: number): number
	return rng:NextNumber(a, b)
end
local function varia(c: Color3, d: number): Color3
	local function k(v: number): number
		return math.clamp(math.floor(v * 255 + rnd(-d, d)), 0, 255)
	end
	return Color3.fromRGB(k(c.R), k(c.G), k(c.B))
end

type Extra = {
	forma: Enum.PartType?,
	colision: boolean?,
	transparencia: number?,
	reflejo: number?,
	mineral: boolean?,
}

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local e: Extra = extra or {}
	local p = Instance.new("Part")
	if e.forma then
		p.Shape = e.forma
	end
	p.Name = nombre
	p.Anchored = true
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local colision = e.colision ~= false
	p.CanCollide = colision
	p.CanTouch = false
	p.CanQuery = colision
	p.CastShadow = colision
	p.Transparency = e.transparencia or 0
	p.Reflectance = e.reflejo or 0
	if e.mineral then
		p:SetAttribute("Mineral", true)
	end
	p.Parent = padre
	return p
end

local function carpeta(padre: Instance, nombre: string): Folder
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

local function luz(padre: BasePart, color: Color3, brillo: number, rango: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = padre
	return l
end

local function emisorFuego(padre: Instance, tam: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Llamas"
	e.Rate = 18
	e.Lifetime = NumberRange.new(0.35, 0.7)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Acceleration = V3(0, 4, 0)
	e.LightEmission = 1
	e.Texture = "rbxasset://textures/particles/fire_main.dds"
	e.Color = ColorSequence.new(COL.FuegoClaro, COL.Fuego)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam), NumberSequenceKeypoint.new(1, tam * 0.15) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = padre
	return e
end

-- Raycasts contra el Terrain
local soloTerreno = RaycastParams.new()
soloTerreno.FilterType = Enum.RaycastFilterType.Include
soloTerreno.FilterDescendantsInstances = { Workspace.Terrain }

-- Altura del techo de la caverna sobre (x, z) (nil si no hay techo en 120 studs: seria un agujero)
local function techoEn(x: number, z: number): number?
	local r = Workspace:Raycast(V3(x, 1, z), V3(0, 120, 0), soloTerreno)
	return if r then r.Position.Y else nil
end

-- Distancia a la pared de la caverna desde su centro en la direccion `dir` (horizontal) a la altura `y`
local function paredEn(dir: Vector3, y: number): (number?, Vector3?, Vector3?)
	local C = ZonaMinasHierro.CAVERNA
	local origen = V3(C.X, y, C.Z)
	local r = Workspace:Raycast(origen, dir * 90, soloTerreno)
	if not r then
		return nil, nil, nil
	end
	return (r.Position - origen).Magnitude, r.Position, r.Normal
end

-- Ocupacion local (no superponer vetas, decoracion y enemigos)
local ocupados: { { number } } = {}
local function libre(x: number, z: number, r: number): boolean
	for _, o in ipairs(ocupados) do
		local dx, dz = x - o[1], z - o[2]
		local m = o[3] + r
		if dx * dx + dz * dz < m * m then
			return false
		end
	end
	return true
end
local function ocupar(x: number, z: number, r: number)
	table.insert(ocupados, { x, z, r })
end

--------------------------------------------------------------------------------
-- Relieve
--------------------------------------------------------------------------------

-- Copia EXACTA del relieve de la cordillera de MapaParte1 (alturaYAgua, rama de la cordillera; en esta franja
-- no hay rio, cascada, zonas ni caminos que lo aplanen, asi que factorRelieve = 1). Sirve para reescribir la
-- franja sin escalones contra el terreno que la rodea y para saber que quedo enterrado o en el aire.
local JUGABLE = 640

local function suaveEntre(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function radioMundo(x: number, z: number): number
	local ax, az = math.abs(x), math.abs(z)
	return (ax ^ 6 + az ^ 6) ^ (1 / 6)
end

local function ruidoCrestas(x: number, z: number): number
	local suma, amp, frec, norm = 0, 1, 1 / 240, 0
	for o = 1, 5 do
		local n = math.noise(x * frec, z * frec, 11.3 + o * 7.1)
		local r = math.max(0, 1 - math.abs(n) * 1.8)
		suma += r * r * amp
		norm += amp
		amp *= 0.5
		frec *= 2.03
	end
	return suma / norm
end

local function alturaOriginal(x: number, z: number): number
	local r = radioMundo(x, z)
	local h = 0
	if r > JUGABLE - 100 then
		local m = suaveEntre(JUGABLE, JUGABLE + 120, r)
		local subida = math.clamp((r - JUGABLE) / 150, 0, 1.5)
		if m > 0 then
			h = m * (40 + 185 * ruidoCrestas(x, z)) * (0.5 + 0.5 * subida) + math.max(0, r - 780) * 0.4
		end
		h += suaveEntre(JUGABLE - 100, JUGABLE + 10, r) * (5 + 8 * (math.noise(x / 70, z / 70, 2.2) + 0.5))
	end
	return h
end

-- Pie de la ladera nueva segun z: -548 frente a la mina, vuelve al pie original (-640) en |z| = zFin, con
-- un poco de ruido para que el borde no sea recto (sin ruido junto a la boca).
local function piePorZ(z: number): number
	local f = suaveEntre(ENSANCHE.zPleno, ENSANCHE.zFin, math.abs(z))
	local ruido = 7 * math.noise(z / 45, 3.7, 1.9) * suaveEntre(25, 70, math.abs(z))
	return ZonaMinasHierro.PIE - (JUGABLE + ZonaMinasHierro.PIE) * f + ruido
end

-- Ladera nueva: talud rocoso al pie y ladera con crestas marcadas. El talud cambia de alto (14-40) y de
-- anchura (12-28) a lo largo del pie para que no parezca un muro continuo; junto a la boca (|z| < 30) mide 34
-- en 20 studs. Con el minimo de las crestas sobre la caverna quedan >= 28 studs de roca sobre el techo.
local function alturaNueva(x: number, z: number): number
	local d = piePorZ(z) - x -- distancia al pie hacia dentro de la montana
	if d <= 0 then
		return 0
	end
	local cerca = 1 - suaveEntre(30, 60, math.abs(z)) -- 1 junto a la boca
	local nz = math.noise(z / 55, 1.3, 7.7) + 0.5 -- 0..1 a lo largo del pie
	local altoTalud = 34 * cerca + math.clamp(14 + 26 * nz, 14, 40) * (1 - cerca)
	local anchoTalud = 20 * cerca + (12 + 16 * (math.noise(z / 40, 4.4, 2.2) + 0.5)) * (1 - cerca)
	local cresta = ruidoCrestas(x * 1.3 + 400, z * 1.3)
	local talud = altoTalud * suaveEntre(0, anchoTalud, d) * (0.9 + 0.2 * (math.noise(x / 18, z / 18, 6.1) + 0.5))
	local ladera = 95 * suaveEntre(8, 150, d) * (0.45 + 0.9 * cresta)
	return (talud + ladera) * (1 - suaveEntre(ENSANCHE.xFondo, ENSANCHE.xFinFondo, x))
end

-- Lomas y una vaguada en la pradera: el camino sube y baja. Se desvanecen junto a la Calle Oeste.
local function colinas(x: number, z: number): number
	local function bulto(cx: number, cz: number, alto: number, r: number): number
		local d2 = (x - cx) ^ 2 + (z - cz) ^ 2
		return alto * math.exp(-d2 / (2 * r * r))
	end
	local h = bulto(-440, 14, 6, 19) -- primera loma
		+ bulto(-500, -8, 8.5, 21) -- segunda loma, mas alta
		- bulto(-470, 3, 2.2, 11) -- vaguada entre ambas
		+ bulto(-542, 42, 7, 13) -- loma al pie de la rampa
		+ bulto(-512, 56, 5, 17)
		+ bulto(-512, -50, 6, 19)
		+ bulto(-468, -40, 4, 16)
		+ bulto(-470, 46, 3.5, 15)
	return h * suaveEntre(-392, -414, x)
end

local function alturaFinal(x: number, z: number): number
	return math.max(alturaOriginal(x, z) + colinas(x, z), alturaNueva(x, z))
end
ZonaMinasHierro.alturaOriginal = alturaOriginal
ZonaMinasHierro.alturaFinal = alturaFinal

-- Material de la superficie: misma regla que la cordillera del constructor (materialSuperficie)
local function materialMontana(x: number, z: number, h: number, pend: number): Enum.Material
	local n = math.noise(x / 23, z / 23, 8.8)
	if h > 3 or pend > 0.9 then
		local nieve = 150 + 30 * math.noise(x / 120, z / 120, 4.4)
		if h > nieve and pend < 1.4 then
			return MAT.Snow
		end
		if pend > 1.25 then
			return if n > 0 then MAT.Slate else MAT.Rock
		end
		if h > 70 then
			return if n > 0.2 then MAT.Basalt else MAT.Rock
		end
		if h > 22 or pend > 0.75 then
			return if n > 0.05 then MAT.Rock else MAT.Ground
		end
		-- (lomas de la pradera: hierba aunque pasen de 3 studs)
		if pend < 0.5 and alturaNueva(x, z) < 1 then
			return if math.noise(x / 80, z / 80, 1.1) > 0.3 then MAT.LeafyGrass else MAT.Grass
		end
		return if n > 0.25 then MAT.Ground else MAT.Grass
	end
	if math.noise(x / 80, z / 80, 1.1) > 0.3 then
		return MAT.LeafyGrass
	end
	return MAT.Grass
end

--------------------------------------------------------------------------------
-- Terreno
--------------------------------------------------------------------------------

-- Reescribe la franja con WriteVoxels (mismo metodo que el constructor: superficie en y0 + ocupacion*4 + 2,
-- por eso la ocupacion se calcula con medio voxel menos). Borra lo que hubiera (tambien versiones anteriores).
local function construirRelieve()
	local T = Workspace.Terrain
	local F = ZonaMinasHierro.FRANJA
	local R = 4
	local Y0 = -24
	local BLOQUE = 64
	local bloques = 0
	for bx = F.x0, F.x1 - 1, BLOQUE do
		for bz = F.z0, F.z1 - 1, BLOQUE do
			local nx = math.min(BLOQUE, F.x1 - bx) // R
			local nz = math.min(BLOQUE, F.z1 - bz) // R
			local alt: { { number } } = {}
			-- (las versiones anteriores llegaban a ~120 en x > -730: se cubre esa altura para borrarlas)
			local maximo = if bx + BLOQUE > -730 then 124 else 4
			for i = 0, nx + 1 do
				alt[i] = {}
				for k = 0, nz + 1 do
					local h = alturaFinal(bx + (i - 0.5) * R, bz + (k - 0.5) * R)
					alt[i][k] = h
					maximo = math.max(maximo, h)
				end
			end
			local ny = math.ceil((maximo + 6 - Y0) / R)
			local region = Region3.new(V3(bx, Y0, bz), V3(bx + nx * R, Y0 + ny * R, bz + nz * R))
			local mats: { { { Enum.Material } } } = {}
			local occ: { { { number } } } = {}
			for i = 1, nx do
				mats[i], occ[i] = {}, {}
				for j = 1, ny do
					mats[i][j], occ[i][j] = {}, {}
				end
				for k = 1, nz do
					local h = alt[i][k]
					local pend = math.max(math.abs(alt[i + 1][k] - alt[i - 1][k]), math.abs(alt[i][k + 1] - alt[i][k - 1])) / (2 * R)
					local x, z = bx + (i - 0.5) * R, bz + (k - 0.5) * R
					local sup = materialMontana(x, z, h, pend)
					local fondo = if h > 3 and alturaNueva(x, z) > 1 then MAT.Rock else MAT.Ground
					for j = 1, ny do
						local y0 = Y0 + (j - 1) * R
						local o = math.clamp((h - y0 - R / 2) / R, 0, 1)
						occ[i][j][k] = o
						mats[i][j][k] = if o > 0 then (if h - y0 < 9 then sup else fondo) else MAT.Air
					end
				end
			end
			T:WriteVoxels(region, R, mats, occ)
			bloques += 1
			if bloques % 8 == 0 then
				task.wait()
			end
		end
	end
end

local function excavarCaverna()
	local T = Workspace.Terrain
	local C = ZonaMinasHierro.CAVERNA
	for _, dx in ipairs({ -20, 0, 20 }) do
		for _, dz in ipairs({ -36, -18, 0, 18, 36 }) do
			local esquina = math.abs(dx) == 20 and math.abs(dz) == 36
			local r = (if esquina then 23 else 26) + rnd(-1.5, 2)
			T:FillBall(V3(C.X + dx + rnd(-2, 2), 8 + rnd(-1, 2), C.Z + dz + rnd(-2, 2)), r, MAT.Air)
		end
	end
	-- Suelo llano a y = 0. Medido en Studio: Roblox dibuja la superficie medio voxel (2 studs) por encima del
	-- borde de la ocupacion, asi que el relleno llega solo hasta y = -2 (con el borde en 0 quedaba en 1.9).
	-- (tierra de mina: con pizarra el suelo salia azulado y parecia agua bajo la luz ambiente)
	T:FillBlock(CF(C.X, -12, C.Z), V3(108, 20, 140), MAT.Ground)
	-- Manchas de roca y barro: solo cambian el MATERIAL (ReplaceMaterial), no la altura
	for _ = 1, 14 do
		local a, d = rnd(0, 2 * PI), rnd(0, 40)
		local px, pz = C.X + cos(a) * d * 0.8, C.Z + sin(a) * d * 1.1
		local tam = rnd(8, 16)
		local region = Region3.new(V3(px - tam / 2, -8, pz - tam / 2), V3(px + tam / 2, 4, pz + tam / 2)):ExpandToGrid(4)
		T:ReplaceMaterial(region, 4, MAT.Ground, if rng:NextNumber() < 0.6 then MAT.Rock else MAT.Mud)
	end
	-- Dos columnas de roca de suelo a techo (obstaculos naturales para el combate)
	for _, c in ipairs({ { -660, -14, 4.5 }, { -626, 24, 4.0 } }) do
		T:FillCylinder(CF(c[1], 22, c[2]), 50, c[3], MAT.Rock)
		T:FillBall(V3(c[1], 1, c[2]), c[3] + 2.2, MAT.Rock) -- pie ensanchado
	end
end

-- Rellano en la ladera delante de la boca: hueco abierto al cielo con las esquinas redondeadas y suelo a
-- y = 16 (relleno hasta y = 14: regla del medio voxel). El frente del rellano asoma sobre el talud.
local function excavarRellano()
	local T = Workspace.Terrain
	local Rl = ZonaMinasHierro.RELLANO
	local y = ZonaMinasHierro.Y_BOCA
	local cx, cz = (Rl.x0 + Rl.x1) / 2, (Rl.z0 + Rl.z1) / 2
	local ax, az = Rl.x1 - Rl.x0, Rl.z1 - Rl.z0
	T:FillBlock(CF(cx, y - 2 + 24, cz), V3(ax, 48, az), MAT.Air)
	for _, sz in ipairs({ -1, 1 }) do
		T:FillBall(V3(Rl.x1 - 3, y + 9, cz + sz * az / 2), 7, MAT.Air)
		T:FillBall(V3(Rl.x1 - 10, y + 13, cz + sz * az / 2), 6, MAT.Air)
	end
	-- Suelo y base del rellano (por delante baja en escalones de roca hasta el talud)
	T:FillBlock(CF(cx + 1, (y - 2 - 4) / 2, cz), V3(ax + 2, y - 2 + 4, az + 2), MAT.Ground)
	T:FillBlock(CF(cx + 4, (y - 6 - 4) / 2, cz), V3(ax + 4, y - 6 + 4, az + 8), MAT.Rock)
	for _, sz in ipairs({ -1, 1 }) do
		T:FillBall(V3(Rl.x1 - 1, y - 9, cz + sz * (az / 2 + 1)), 8, MAT.Rock)
	end
end

-- Tunel en bajada de la boca a la caverna: bloque de aire inclinado + boveda + suelo inclinado.
local function excavarTunel()
	local T = Workspace.Terrain
	local a, b = ZonaMinasHierro.TUNEL_ARRIBA, ZonaMinasHierro.TUNEL_ABAJO
	local dir = (b - a).Unit
	local largo = (b - a).Magnitude
	local medio = (a + b) / 2
	local cf = CFrame.lookAt(medio, medio + dir) -- Y = perpendicular al suelo inclinado
	T:FillBlock(cf * CF(0, (TUNEL.altoRecto - 4) / 2, 0), V3(TUNEL.ancho, TUNEL.altoRecto + 4, largo + 2), MAT.Air)
	local centroBoveda = cf * CF(0, TUNEL.yBoveda, 0)
	T:FillCylinder(centroBoveda * ANG(-PI / 2, 0, 0), largo + 2, TUNEL.radioBoveda, MAT.Air)
	T:FillBlock(cf * CF(0, -6, 0), V3(TUNEL.ancho, 8, largo), MAT.Ground)
	-- Empalme horizontal al pie de la bajada (suelo de la caverna a y = 0)
	T:FillBlock(CF(b.X - 4, (TUNEL.altoRecto - 4) / 2, b.Z), V3(10, TUNEL.altoRecto + 4, TUNEL.ancho), MAT.Air)
	T:FillBlock(CF(b.X - 4, -6, b.Z), V3(10, 8, TUNEL.ancho), MAT.Ground)
end

-- Segundo tunel, horizontal, hacia el norte desde la caverna (mismo perfil que el principal)
local function excavarTunelRestringido()
	local T = Workspace.Terrain
	local Tr = ZonaMinasHierro.TUNEL_RESTRINGIDO
	local zMedio = (Tr.zIni + Tr.zFin) / 2
	local largo = Tr.zIni - Tr.zFin
	T:FillBlock(CF(Tr.x, (TUNEL.altoRecto - 4) / 2, zMedio), V3(TUNEL.ancho - 2, TUNEL.altoRecto + 4, largo), MAT.Air)
	T:FillCylinder(CF(Tr.x, TUNEL.yBoveda, zMedio) * ANG(PI / 2, 0, 0), largo, TUNEL.radioBoveda - 1, MAT.Air)
	T:FillBlock(CF(Tr.x, -6, zMedio), V3(TUNEL.ancho - 2, 8, largo + 4), MAT.Ground)
	-- Fondo redondeado (derrumbe) para que no acabe en una pared plana
	T:FillBall(V3(Tr.x, 4, Tr.zFin + 2), 7, MAT.Air)
	T:FillBlock(CF(Tr.x, -6, Tr.zFin), V3(16, 8, 12), MAT.Ground)
end

-- Puntos cada `paso` studs a lo largo de una polilinea (con sus direcciones horizontales).
local function recorrer(puntos: { Vector3 }, paso: number, fn: (Vector3, Vector3) -> ())
	for i = 1, #puntos - 1 do
		local a, b = puntos[i], puntos[i + 1]
		local largo = (b - a).Magnitude
		local n = math.max(1, math.ceil(largo / paso))
		local dirH = V3(b.X - a.X, 0, b.Z - a.Z)
		dirH = if dirH.Magnitude > 0.01 then dirH.Unit else V3(1, 0, 0)
		for k = 0, n - (if i < #puntos - 1 then 1 else 0) do
			fn(a:Lerp(b, k / n), dirH)
		end
	end
end

-- Puntos de la rampa con su altura real (el primero sobre el terreno)
local function puntosRampa(): { Vector3 }
	local lista: { Vector3 } = {}
	for _, p in ipairs(ZonaMinasHierro.RAMPA) do
		table.insert(lista, if p.Y < 0 then V3(p.X, alturaFinal(p.X, p.Z), p.Z) else p)
	end
	return lista
end

-- Rampa por la ladera: corta por arriba (talud del camino) y rellena por abajo (terraplen con bordes en
-- escalon), con el suelo a la altura de cada punto (regla del medio voxel).
local function excavarRampa()
	local T = Workspace.Terrain
	recorrer(puntosRampa(), 2, function(p: Vector3, dirH: Vector3)
		local cf = CFrame.lookAt(V3(p.X, 0, p.Z), V3(p.X, 0, p.Z) + dirH)
		T:FillBlock(cf * CF(0, p.Y - 2 + 13, 0), V3(9, 26, 2.8), MAT.Air)
		local alto = p.Y - 2 + 4
		if alto > 0 then
			T:FillBlock(cf * CF(0, -4 + alto / 2, 0), V3(10, alto, 2.8), MAT.Ground)
		end
		for _, escalon in ipairs({ { 16, 4 }, { 22, 8 } }) do
			local a2 = p.Y - escalon[2] + 4
			if a2 > 0 then
				T:FillBlock(cf * CF(0, -4 + a2 / 2, 0), V3(escalon[1], a2, 2.8), MAT.Rock)
			end
		end
	end)
end

-- Camino de tierra pintado sobre el relieve (solo material: no cambia la altura) y sobre la rampa.
local function pintarCamino()
	local T = Workspace.Terrain
	local function pintar(p: Vector3)
		local region = Region3.new(V3(p.X - 4, p.Y - 8, p.Z - 4), V3(p.X + 4, p.Y + 4, p.Z + 4)):ExpandToGrid(4)
		for _, m in ipairs({ MAT.Grass, MAT.LeafyGrass, MAT.Rock, MAT.Slate }) do
			T:ReplaceMaterial(region, 4, m, MAT.Ground)
		end
	end
	recorrer(ZonaMinasHierro.CAMINO, 3, function(p: Vector3)
		pintar(V3(p.X, alturaFinal(p.X, p.Z), p.Z))
	end)
	recorrer(puntosRampa(), 3, function(p: Vector3)
		pintar(p)
	end)
end

--------------------------------------------------------------------------------
-- Limpieza
--------------------------------------------------------------------------------

local function cercaDePolilinea(p: Vector3, puntos: { Vector3 }, dist: number): boolean
	for i = 1, #puntos - 1 do
		local a, b = puntos[i], puntos[i + 1]
		local ab = V3(b.X - a.X, 0, b.Z - a.Z)
		local ap = V3(p.X - a.X, 0, p.Z - a.Z)
		local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
		if (ap - ab * t).Magnitude < dist then
			return true
		end
	end
	return false
end

local function dentroDeLaZona(p: Vector3): boolean
	local F = ZonaMinasHierro.FRANJA
	if p.X >= F.x0 and p.X <= F.x1 and p.Z >= F.z0 and p.Z <= F.z1 then
		-- enterrado (o en el aire) por el relieve nuevo
		if math.abs(alturaFinal(p.X, p.Z) - alturaOriginal(p.X, p.Z)) > 0.3 then
			return true
		end
	end
	return cercaDePolilinea(p, ZonaMinasHierro.CAMINO, 6) or cercaDePolilinea(p, ZonaMinasHierro.RAMPA, 8)
end

-- Quita flores, matas, rocas y arboles de Vegetacion y los pinos/rocas de la cordillera afectados.
-- Nunca toca LimitesInvisibles ni otras carpetas del Terreno.
local function limpiar(mapa: Instance): number
	local quitadas = 0
	local function barrer(raiz: Instance?)
		if not raiz then
			return
		end
		local function suelta(p: Instance): boolean
			local m = p:FindFirstAncestorWhichIsA("Model")
			return m == nil or not m:IsDescendantOf(raiz)
		end
		for _, d in ipairs(raiz:GetDescendants()) do
			if d.Parent and (d:IsA("Model") or (d:IsA("BasePart") and suelta(d))) then
				local pos = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
				if dentroDeLaZona(pos) then
					d:Destroy()
					quitadas += 1
				end
			end
		end
	end
	barrer(mapa:FindFirstChild("Vegetacion"))
	local terreno = mapa:FindFirstChild("Terreno")
	if terreno then
		barrer(terreno:FindFirstChild("PinosCordillera"))
		barrer(terreno:FindFirstChild("RocasCordillera"))
	end
	return quitadas
end

--------------------------------------------------------------------------------
-- Vetas de hierro (picables)
--------------------------------------------------------------------------------

-- `base`: punto del suelo; su -Z mira al interior de la caverna (la roca queda contra la pared, +Z).
local function vetaHierro(padre: Instance, nombre: string, base: CFrame, s: number): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Hierro")
	m.Parent = padre

	local roca = parte(m, "RocaMadre", V3(5.6, 4.4, 3.6) * s, base * CF(0, 2.0 * s, 0.6 * s) * ANG(rad(-6), 0, rad(rnd(-5, 5))), MAT.Slate, varia(COL.RocaOscura, 8))
	parte(m, "RocaLado", V3(3.0, 2.6, 2.8) * s, base * CF(2.6 * s, 1.1 * s, 0.4 * s) * ANG(0, rad(24), rad(7)), MAT.Rock, varia(COL.Roca, 8))
	parte(m, "RocaLado", V3(2.6, 2.2, 2.6) * s, base * CF(-2.5 * s, 0.95 * s, 0.2 * s) * ANG(rad(-5), rad(-20), 0), MAT.Slate, varia(COL.RocaOscura, 8))
	m.PrimaryPart = roca

	-- Nodulos de hematites en la cara visible (-Z) y encima: las piezas que se "vacian" al agotarla
	local primera: BasePart? = nil
	for k = 1, 6 do
		local px = rnd(-2.1, 2.1) * s
		local py = rnd(0.4, 3.6) * s
		local tam = V3(rnd(0.9, 1.5), rnd(0.7, 1.2), rnd(0.6, 1.0)) * s
		local cf = base * CF(px, py, -1.25 * s) * ANG(rnd(-0.5, 0.5), rnd(-0.5, 0.5), rnd(0, PI))
		local p = parte(m, "MenaHierro", tam, cf, MAT.Rock, if k % 2 == 0 then varia(COL.Oxido, 8) else varia(COL.OxidoOscuro, 8), { mineral = true })
		primera = primera or p
	end
	for _ = 1, 3 do
		parte(m, "MenaHierro", V3(rnd(0.8, 1.3), rnd(0.5, 0.8), rnd(0.8, 1.2)) * s, base * CF(rnd(-1.6, 1.6) * s, 4.15 * s, rnd(-0.6, 1.0) * s) * ANG(rnd(-0.4, 0.4), rnd(0, PI), 0),
			MAT.Rock, varia(COL.Oxido, 8), { mineral = true })
	end
	-- Destellos metalicos (vetas de hierro puro)
	for _ = 1, 7 do
		local cf = base * CF(rnd(-2.3, 2.3) * s, rnd(0.5, 3.8) * s, -1.55 * s) * ANG(rnd(0, PI), rnd(0, PI), rnd(0, PI))
		parte(m, "MenaBrillo", V3(0.32, 0.32, 0.32) * s * rnd(0.7, 1.2), cf, MAT.Metal, COL.Metal, { reflejo = 0.35, colision = false, mineral = true })
	end
	-- Mena suelta al pie (sin colision)
	for _ = 1, 4 do
		local p = base * CF(rnd(-2.4, 2.4) * s, 0.2 * s, rnd(-2.6, -1.6) * s)
		parte(m, "MenaSuelta", V3(rnd(0.5, 0.8), rnd(0.35, 0.55), rnd(0.5, 0.8)) * s, p * ANG(rnd(-0.5, 0.5), rnd(0, PI), rnd(-0.5, 0.5)),
			MAT.Rock, varia(COL.Oxido, 8), { colision = false, mineral = true })
	end
	if primera then
		-- Luz tenue y calida: la veta se distingue en la penumbra (se apaga al agotarse)
		luz(primera, Color3.fromRGB(255, 196, 150), 0.7, 11)
	end
	return m
end

--------------------------------------------------------------------------------
-- Decoracion
--------------------------------------------------------------------------------

local function antorcha(padre: Instance, pos: Vector3, normal: Vector3)
	local fuera = V3(normal.X, 0, normal.Z)
	fuera = if fuera.Magnitude > 0.01 then fuera.Unit else V3(1, 0, 0)
	local base = CFrame.lookAt(pos, pos + fuera)
	local m = Instance.new("Model")
	m.Name = "Antorcha"
	m.Parent = padre
	parte(m, "Soporte", V3(0.3, 0.3, 1.0), base * CF(0, 0, -0.4), MAT.Metal, COL.Hierro, { colision = false })
	local palo = parte(m, "Palo", V3(0.3, 1.8, 0.3), base * CF(0, 0.5, -0.95) * ANG(rad(-20), 0, 0), MAT.Wood, COL.MaderaOscura, { colision = false })
	local cabeza = parte(m, "Brea", V3(0.45, 0.45, 0.45), palo.CFrame * CF(0, 1.0, 0), MAT.Fabric, Color3.fromRGB(40, 30, 24), { colision = false })
	local at = Instance.new("Attachment")
	at.Position = V3(0, 0.3, 0)
	at.Parent = cabeza
	emisorFuego(at, 0.9)
	luz(cabeza, COL.Fuego, 1.5, 24)
end

local function farolColgante(padre: Instance, cf: CFrame)
	local m = Instance.new("Model")
	m.Name = "FarolMina"
	m.Parent = padre
	parte(m, "Cadena", V3(0.08, 1.0, 0.08), cf * CF(0, -0.5, 0), MAT.Metal, COL.Hierro, { colision = false })
	parte(m, "Tapa", V3(0.7, 0.18, 0.7), cf * CF(0, -1.05, 0), MAT.Metal, COL.Hierro, { colision = false })
	local cristal = parte(m, "Cristal", V3(0.55, 0.75, 0.55), cf * CF(0, -1.55, 0), MAT.Neon, COL.FuegoClaro, { colision = false, transparencia = 0.2 })
	parte(m, "Base", V3(0.7, 0.14, 0.7), cf * CF(0, -1.98, 0), MAT.Metal, COL.Hierro, { colision = false })
	luz(cristal, COL.Fuego, 1.3, 20)
end

-- Poste de madera con farol colgado de un brazo (camino y rellano)
local function posteFarol(padre: Instance, pos: Vector3, haciaCamino: Vector3)
	local h = haciaCamino.Unit
	parte(padre, "PosteFarol", V3(0.6, 7, 0.6), CF(pos + V3(0, 3.3, 0)), MAT.Wood, COL.MaderaOscura)
	parte(padre, "BrazoFarol", V3(0.3, 0.3, 2.0), CFrame.lookAt(pos + V3(0, 6.6, 0) + h * 0.9, pos + V3(0, 6.6, 0) + h * 2), MAT.Wood, COL.MaderaOscura, { colision = false })
	farolColgante(padre, CF(pos + V3(0, 6.5, 0) + h * 1.7))
end

-- Arco de sillares, cartel y antorchas de la boca. `base`: origen en la boca (suelo), -Z = fuera.
local function bocamina(padre: Instance, base: CFrame)
	local m = Instance.new("Model")
	m.Name = "BocaminaHierro"
	m.Parent = padre
	local function P(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		return parte(m, nombre, tam, base * cf, mat, color, extra)
	end
	local radio = 8.7
	-- Medido en Studio: la cara de la ladera no es plana; junto al suelo queda ~2 studs mas adelante que
	-- encima del arco (donde se mide xCara), asi que el marco sobresale 1 stud mas y es mas grueso.
	local zMarco = -1.0
	for _, sx in ipairs({ -1, 1 }) do
		local y = 0
		local k = 0
		while y < TUNEL.yBoveda - 0.2 do
			local alto = if k % 2 == 0 then 1.7 else 1.3
			P("SillarJamba", V3(1.9, alto, 2.4), CF(sx * radio, y + alto / 2, zMarco), MAT.Cobblestone, if k % 2 == 0 then COL.Sillar else COL.SillarOscuro)
			y += alto + 0.05
			k += 1
		end
	end
	-- Dovelas del arco (semicirculo) con clave. X = tangente al arco (2.75 cubre los 18 grados), Y = radial
	for i = 0, 10 do
		local a = rad(i * 18)
		local pos = V3(cos(a) * radio, TUNEL.yBoveda + sin(a) * radio, zMarco)
		local esClave = i == 5
		P(if esClave then "Clave" else "Dovela", if esClave then V3(2.9, 2.5, 2.6) else V3(2.75, 1.8, 2.4), CF(pos) * ANG(0, 0, a - PI / 2), MAT.Cobblestone,
			if esClave then COL.Sillar else (if i % 2 == 0 then COL.SillarOscuro else COL.Sillar))
	end
	local cartel = P("CartelMinas", V3(12, 2.3, 0.35), CF(0, TUNEL.yBoveda + radio + 2.9, zMarco - 1.0), MAT.WoodPlanks, COL.Madera)
	for _, sx in ipairs({ -5, 5 }) do
		P("CadenaCartel", V3(0.1, 1.4, 0.1), CF(sx, TUNEL.yBoveda + radio + 4.6, zMarco - 1.0), MAT.Metal, COL.Hierro, { colision = false })
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(600, 115)
	sg.LightInfluence = 0.3
	sg.Parent = cartel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "MINAS DE HIERRO"
	t.TextScaled = true
	t.TextWrapped = true
	t.Font = Enum.Font.Antique
	t.TextColor3 = Color3.fromRGB(236, 214, 170)
	t.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	t.TextStrokeTransparency = 0.5
	t.Parent = sg
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 10)
	margen.PaddingRight = UDim.new(0, 10)
	margen.PaddingTop = UDim.new(0, 8)
	margen.PaddingBottom = UDim.new(0, 8)
	margen.Parent = t
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 100
	tope.Parent = t
	for _, sx in ipairs({ -1, 1 }) do
		local pos = (base * CF(sx * (radio + 2.0), 6.2, zMarco - 0.8)).Position
		antorcha(m, pos, base.LookVector)
	end
end

-- Marcos de entibado a lo largo del tunel en bajada (postes verticales sobre el suelo inclinado), con tablas
-- en la boveda y faroles.
local function entibado(padre: Instance, arriba: Vector3, abajo: Vector3)
	local f = carpeta(padre, "Entibado")
	local largo = (abajo - arriba).Magnitude
	local dirH = V3(abajo.X - arriba.X, 0, abajo.Z - arriba.Z).Unit
	local k = 0
	local t = 1.2
	while t < largo - 1 do
		local p = arriba:Lerp(abajo, t / largo)
		local base = CFrame.lookAt(p, p + dirH)
		local function P(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
			return parte(f, nombre, tam, base * cf, mat, color, extra)
		end
		for _, sx in ipairs({ -1, 1 }) do
			P("Poste", V3(1.1, 10.4, 1.1), CF(sx * 6.1, 5.0, 0), MAT.Wood, varia(COL.Madera, 6))
			P("Zapata", V3(1.5, 0.6, 1.5), CF(sx * 6.1, 0.1, 0), MAT.Slate, COL.RocaOscura)
			P("Tornapunta", V3(0.6, 3.2, 0.6), CF(sx * 4.9, 9.0, 0) * ANG(0, 0, rad(sx * 45)), MAT.Wood, COL.MaderaOscura, { colision = false })
		end
		P("Cabezal", V3(13.6, 1.2, 1.3), CF(0, 10.7, 0), MAT.Wood, varia(COL.Madera, 6))
		P("TablasBoveda", V3(9.4, 0.25, 2.2), CF(0, 11.4, 0.6), MAT.WoodPlanks, COL.MaderaOscura, { colision = false })
		if k % 2 == 1 then
			farolColgante(f, base * CF(0, 10.1, 0))
		end
		k += 1
		t += 6
	end
end

-- Via de vagonetas entre dos puntos del suelo (con traviesas)
local function via(padre: Instance, a: Vector3, b: Vector3)
	local largo = (b - a).Magnitude
	if largo < 0.5 then
		return
	end
	local cf = CFrame.lookAt(a, b)
	local tramos = math.ceil(largo / 16)
	for k = 0, tramos - 1 do
		local t0, t1 = k / tramos * largo, (k + 1) / tramos * largo
		for _, sx in ipairs({ -1.25, 1.25 }) do
			parte(padre, "Rail", V3(0.22, 0.24, t1 - t0), cf * CF(sx, 0.32, -(t0 + t1) / 2), MAT.Metal, COL.Hierro, { colision = false, reflejo = 0.1 })
		end
	end
	local t = 1
	while t < largo do
		parte(padre, "Traviesa", V3(3.4, 0.2, 0.6), cf * CF(0, 0.1, -t), MAT.Wood, COL.MaderaOscura, { colision = false })
		t += 2.2
	end
end

local function vagoneta(padre: Instance, cf: CFrame, cargada: boolean, volcada: boolean?)
	local m = Instance.new("Model")
	m.Name = "Vagoneta"
	m.Parent = padre
	local base = if volcada then cf * CF(0, 0.6, 0) * ANG(0, 0, rad(78)) else cf
	parte(m, "Caja", V3(3.0, 1.6, 4.0), base * CF(0, 1.35, 0), MAT.Wood, COL.Madera)
	parte(m, "Aro", V3(3.1, 0.2, 4.1), base * CF(0, 2.15, 0), MAT.Metal, COL.Hierro, { colision = false })
	for _, sz in ipairs({ -1.3, 1.3 }) do
		parte(m, "Fleje", V3(3.1, 1.6, 0.15), base * CF(0, 1.35, sz), MAT.Metal, COL.Hierro, { colision = false })
	end
	for _, sx in ipairs({ -1.25, 1.25 }) do
		for _, sz in ipairs({ -1.3, 1.3 }) do
			parte(m, "Rueda", V3(0.25, 0.9, 0.9), base * CF(sx, 0.45, sz), MAT.Metal, COL.Hierro, { forma = Enum.PartType.Cylinder, colision = false })
		end
	end
	if cargada then
		for _ = 1, 8 do
			parte(m, "MenaCarga", V3(rnd(0.6, 1.0), rnd(0.5, 0.8), rnd(0.6, 1.0)), base * CF(rnd(-1.0, 1.0), 2.3, rnd(-1.5, 1.5)) * ANG(rnd(0, PI), rnd(0, PI), 0),
				MAT.Rock, varia(COL.Oxido, 10), { colision = false })
		end
	end
end

-- Monton conico de mena: tres capas de piedras giradas, cada vez mas pequenas y mas altas
local function montonMena(padre: Instance, x: number, y: number, z: number, s: number)
	local capas = { { n = 7, r = 1.7, y = 0.35, t = 1.2 }, { n = 5, r = 1.0, y = 0.95, t = 1.0 }, { n = 3, r = 0.45, y = 1.5, t = 0.85 } }
	for i, c in ipairs(capas) do
		for k = 1, c.n do
			local a = k / c.n * 2 * PI + rnd(-0.3, 0.3)
			local tam = V3(rnd(0.8, 1.2), rnd(0.6, 0.9), rnd(0.8, 1.2)) * c.t * s
			parte(padre, if i == 1 then "MontonMena" else "MenaMonton", tam, CF(x + cos(a) * c.r * s, y + c.y * s, z + sin(a) * c.r * s) * ANG(rnd(-0.5, 0.5), rnd(0, PI), rnd(-0.5, 0.5)),
				MAT.Rock, if k % 2 == 0 then varia(COL.Oxido, 10) else varia(COL.OxidoOscuro, 10), { colision = i == 1 })
		end
	end
	parte(padre, "MenaMonton", V3(0.9, 0.7, 0.9) * s, CF(x, y + 2.0 * s, z) * ANG(rnd(0, PI), rnd(0, PI), 0), MAT.Rock, varia(COL.Oxido, 10), { colision = false })
	ocupar(x, z, 2.6 * s)
end

local function caja(padre: Instance, cf: CFrame, s: number)
	parte(padre, "Caja", V3(2.2, 2.2, 2.2) * s, cf * CF(0, 1.1 * s, 0), MAT.WoodPlanks, varia(COL.Madera, 8))
	for _, y in ipairs({ 0.25, 1.95 }) do
		parte(padre, "FlejeCaja", V3(2.25, 0.15, 2.25) * s, cf * CF(0, y * s, 0), MAT.Metal, COL.Hierro, { colision = false })
	end
end

local function barril(padre: Instance, cf: CFrame)
	parte(padre, "Barril", V3(2.6, 1.9, 1.9), cf * CF(0, 1.3, 0) * ANG(0, 0, PI / 2), MAT.Wood, varia(COL.Madera, 8), { forma = Enum.PartType.Cylinder })
	for _, y in ipairs({ 0.45, 2.15 }) do
		parte(padre, "AroBarril", V3(0.18, 2.0, 2.0), cf * CF(0, y, 0) * ANG(0, 0, PI / 2), MAT.Metal, COL.Hierro, { forma = Enum.PartType.Cylinder, colision = false })
	end
end

-- Estalactita colgando del techo en `techo` (punta hacia abajo), de largo `l`
local function estalactita(padre: Instance, x: number, techo: number, z: number, l: number)
	for k = 1, 3 do
		local anchoK = (1.5 - (k - 1) * 0.45) * (l / 4)
		local altoK = l / 3 + 0.3
		local y = techo - (k - 0.5) * (l / 3) + 0.1
		parte(padre, "Estalactita", V3(anchoK, altoK, anchoK), CF(x, y, z) * ANG(0, rad(45 + k * 10), 0), MAT.Rock, varia(COL.RocaOscura, 6), { colision = false })
	end
end

local function estalagmita(padre: Instance, x: number, z: number, h: number)
	for k = 1, 3 do
		local anchoK = (1.8 - (k - 1) * 0.5) * (h / 4)
		local altoK = h / 3 + 0.2
		parte(padre, "Estalagmita", V3(anchoK, altoK, anchoK), CF(x, (k - 0.5) * (h / 3), z) * ANG(0, rad(30 + k * 12), 0), MAT.Rock, varia(COL.Roca, 6))
	end
	ocupar(x, z, 1.8 * (h / 4) + 0.8)
end

local function guaridaTrol(padre: Instance, x: number, z: number)
	local m = Instance.new("Model")
	m.Name = "GuaridaTrol"
	m.Parent = padre
	parte(m, "LechoPiedra", V3(8, 1.2, 5), CF(x, 0.5, z) * ANG(0, rad(20), 0), MAT.Slate, COL.RocaOscura)
	parte(m, "Pieles", V3(6, 0.25, 3.6), CF(x, 1.22, z) * ANG(0, rad(24), 0), MAT.Fabric, Color3.fromRGB(96, 74, 52), { colision = false })
	for _ = 1, 14 do
		local a, d = rnd(0, 2 * PI), rnd(3.5, 7)
		parte(m, "Hueso", V3(rnd(1.2, 2.4), 0.3, 0.3), CF(x + cos(a) * d, 0.2, z + sin(a) * d) * ANG(0, rnd(0, PI), rnd(-0.2, 0.2)), MAT.SmoothPlastic, COL.Hueso, { colision = false })
	end
	for k = 1, 2 do
		local a = rnd(0, 2 * PI)
		local hx, hz = x + cos(a) * 5.5, z + sin(a) * 5.5
		parte(m, "Craneo", V3(0.9, 0.8, 1.0), CF(hx, 0.4, hz) * ANG(0, rnd(0, PI), 0), MAT.SmoothPlastic, COL.Hueso, { colision = false })
		parte(m, "Cuenca", V3(0.2, 0.2, 0.1), CF(hx, 0.5, hz) * CF(0.18 * (if k == 1 then 1 else -1), 0, -0.5), MAT.SmoothPlastic, Color3.fromRGB(20, 18, 16), { colision = false })
	end
	ocupar(x, z, 6)
end

local function penasco(padre: Instance, x: number, y: number, z: number, t: number)
	local cf = CF(x, y + t * 0.22, z) * ANG(rnd(-0.4, 0.4), rnd(0, 2 * PI), rnd(-0.4, 0.4))
	parte(padre, "Penasco", V3(t * rnd(0.9, 1.3), t * rnd(0.6, 0.9), t * rnd(0.8, 1.2)), cf, if rng:NextNumber() < 0.7 then MAT.Rock else MAT.Slate, varia(COL.Roca, 10))
	if rng:NextNumber() < 0.5 then
		parte(padre, "Penasco", V3(t * 0.5, t * 0.4, t * 0.55), cf * CF(t * 0.6, -t * 0.1, t * 0.3) * ANG(rnd(0, PI), rnd(0, PI), 0), MAT.Rock, varia(COL.RocaOscura, 10))
	end
	ocupar(x, z, t * 0.6)
end

-- Paso restringido del segundo tunel: marco de entibado, reja de hierro, cadenas y candado, cartel y una
-- BARRERA invisible que bloquea a jugadores y enemigos. El Model lleva los atributos que usara la mision que
-- lo abra (aun por crear): Restringido = true, MisionRequerida = "" (id de la mision), Destino. Para abrirlo
-- bastara con quitar la barrera y la reja (o poner Restringido = false y ocultarlas). Al fondo, un derrumbe.
local function pasoRestringido(padre: Instance)
	local Tr = ZonaMinasHierro.TUNEL_RESTRINGIDO
	local m = Instance.new("Model")
	m.Name = "PasoRestringido"
	m:SetAttribute("Restringido", true)
	m:SetAttribute("MisionRequerida", "")
	m:SetAttribute("Destino", "ZonaProfunda")
	m.Parent = padre
	local base = CFrame.lookAt(V3(Tr.x, 0, Tr.zReja), V3(Tr.x, 0, Tr.zReja - 1)) -- -Z = hacia el fondo
	local function P(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		return parte(m, nombre, tam, base * cf, mat, color, extra)
	end
	-- Marco de entibado reforzado
	for _, sx in ipairs({ -1, 1 }) do
		P("PosteMarco", V3(1.3, 11, 1.3), CF(sx * 5.4, 5.5, 0.9), MAT.Wood, COL.MaderaOscura)
	end
	P("DintelMarco", V3(12.4, 1.4, 1.5), CF(0, 11.2, 0.9), MAT.Wood, COL.MaderaOscura)
	-- Reja: barrotes verticales con punta y travesanos
	for k = -4, 4 do
		P("Barrote", V3(0.28, 10.4, 0.28), CF(k * 1.15, 5.3, 0), MAT.Metal, COL.Hierro, { reflejo = 0.05 })
		P("PuntaBarrote", V3(0.2, 0.5, 0.2), CF(k * 1.15, 0.15, 0) * ANG(0, PI / 4, 0), MAT.Metal, COL.Hierro, { colision = false })
	end
	for _, y in ipairs({ 1.6, 5.4, 9.2 }) do
		P("Travesano", V3(10.8, 0.35, 0.35), CF(0, y, 0), MAT.Metal, COL.Hierro)
	end
	-- Cadena cruzada y candado
	for _, s in ipairs({ -1, 1 }) do
		P("Cadena", V3(0.18, 7.5, 0.18), CF(0, 5.4, -0.35) * ANG(0, 0, rad(s * 52)), MAT.Metal, Color3.fromRGB(90, 90, 96), { colision = false })
	end
	P("Candado", V3(0.9, 1.0, 0.45), CF(0, 5.2, -0.6), MAT.Metal, Color3.fromRGB(150, 120, 60), { colision = false, reflejo = 0.15 })
	-- Cartel
	local cartel = P("CartelCerrado", V3(6.4, 1.8, 0.25), CF(0, 8.0, -0.6), MAT.WoodPlanks, COL.Madera, { colision = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back -- (cara que mira a la caverna)
	sg.CanvasSize = Vector2.new(420, 118)
	sg.LightInfluence = 0.3
	sg.Parent = cartel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "PASO CERRADO\nSe abrira mas adelante"
	t.TextScaled = true
	t.TextWrapped = true
	t.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	t.TextStrokeTransparency = 0.5
	t.Font = Enum.Font.Antique
	t.TextColor3 = Color3.fromRGB(236, 214, 170)
	t.Parent = sg
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 10)
	margen.PaddingRight = UDim.new(0, 10)
	margen.PaddingTop = UDim.new(0, 8)
	margen.PaddingBottom = UDim.new(0, 8)
	margen.Parent = t
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 100
	tope.Parent = t
	-- Barrera invisible (colisiona con todo; la quitara la mision)
	local barrera = P("BarreraPaso", V3(14, 16, 1.4), CF(0, 7, 0), MAT.SmoothPlastic, Color3.new(1, 1, 1), { transparencia = 1 })
	barrera.CastShadow = false
	-- Antorcha a un lado y derrumbe al fondo (lo que se ve entre los barrotes)
	local pos = (base * CF(-6.6, 6.5, 2.2)).Position
	antorcha(m, pos, V3(0, 0, 1))
	for _ = 1, 9 do
		parte(m, "Derrumbe", V3(rnd(1.5, 3.5), rnd(1.2, 2.6), rnd(1.5, 3)), CF(Tr.x + rnd(-4.5, 4.5), rnd(0.4, 2.2), Tr.zFin + rnd(1, 7)) * ANG(rnd(0, PI), rnd(0, PI), rnd(0, PI)),
			MAT.Rock, varia(COL.Roca, 10))
	end
	for z = Tr.zIni, Tr.zFin, -4 do
		ocupar(Tr.x, z, 5)
	end
end

-- Poste indicador al final de la Calle Oeste
local function postePaso(padre: Instance)
	local P = ZonaMinasHierro.CAMINO
	local dir = (P[2] - P[1]).Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local pos = P[1] + dir * 8 + lado * 7
	local y = alturaFinal(pos.X, pos.Z)
	parte(padre, "PosteCartel", V3(0.5, 6, 0.5), CF(pos.X, y + 3, pos.Z), MAT.Wood, COL.MaderaOscura)
	local frente = V3(pos.X, y + 4.6, pos.Z)
	local cartel = parte(padre, "CartelMinasHierro", V3(4.4, 1.5, 0.25), CFrame.lookAt(frente, frente - dir), MAT.WoodPlanks, COL.Madera)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(440, 150)
	sg.LightInfluence = 0.4
	sg.Parent = cartel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "MINAS DE HIERRO  →\n¡Cuidado con los trols!"
	t.TextScaled = true
	t.TextWrapped = true
	t.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	t.TextStrokeTransparency = 0.5
	t.Font = Enum.Font.Antique
	t.TextColor3 = Color3.fromRGB(236, 214, 170)
	t.Parent = sg
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 10)
	margen.PaddingRight = UDim.new(0, 10)
	margen.PaddingTop = UDim.new(0, 8)
	margen.PaddingBottom = UDim.new(0, 8)
	margen.Parent = t
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 100
	tope.Parent = t
	local farol = parte(padre, "FarolPoste", V3(0.7, 0.9, 0.7), CF(pos.X, y + 6.3, pos.Z), MAT.Neon, COL.FuegoClaro, { colision = false, transparencia = 0.15 })
	luz(farol, COL.Fuego, 1.3, 16)
end

-- Piedras sueltas, faroles y barandilla del camino y de la rampa
local function decorarCamino(padre: Instance)
	local f = carpeta(padre, "Camino")
	postePaso(f)
	-- Piedras y mena caida a los lados (sin colision), siguiendo el relieve
	local P = ZonaMinasHierro.CAMINO
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		local dir = V3(b.X - a.X, 0, b.Z - a.Z)
		local largo = dir.Magnitude
		dir = dir.Unit
		local lado = V3(-dir.Z, 0, dir.X)
		local t = rnd(2, 5)
		while t < largo do
			local p = a + dir * t + lado * rnd(-3.6, 3.6)
			local s = rnd(0.35, 0.8)
			local oxido = i >= #P - 2 and rng:NextNumber() < 0.5
			parte(f, if oxido then "MenaCamino" else "PiedraCamino", V3(s, s * 0.45, s * rnd(0.8, 1.2)), CF(p.X, alturaFinal(p.X, p.Z) + 0.1, p.Z) * ANG(0, rnd(0, PI), 0),
				MAT.Slate, if oxido then varia(COL.Oxido, 8) else varia(COL.Roca, 12), { colision = false })
			t += rnd(3, 6)
		end
	end
	-- Faroles en las lomas y al pie de la rampa
	for _, q in ipairs({ { -440, 16.5, -1 }, { -500, -11, 1 }, { -534, 50, -1 } }) do
		local x, z = q[1], q[2]
		posteFarol(f, V3(x, alturaFinal(x, z), z), V3(0, 0, q[3]))
	end
	-- Barandilla de troncos en el lado del barranco de la rampa (postes cada ~4 studs y largueros)
	local rampa = puntosRampa()
	local anterior: Vector3? = nil
	recorrer(rampa, 4, function(p: Vector3, dirH: Vector3)
		local fuera = V3(dirH.Z, 0, -dirH.X) -- derecha del sentido de subida = hacia el exterior de la ladera
		if fuera.X < 0 then
			fuera = -fuera
		end
		local base = p + fuera * 4.6
		parte(f, "PosteBarandilla", V3(0.45, 3.2, 0.45), CF(base + V3(0, 1.2, 0)), MAT.Wood, COL.MaderaOscura)
		local ant = anterior
		if ant then
			local medio = (ant + base) / 2 + V3(0, 2.3, 0)
			local l = (base - ant).Magnitude
			parte(f, "Larguero", V3(0.3, 0.3, l), CFrame.lookAt(medio, base + V3(0, 2.3, 0)), MAT.Wood, COL.Madera, { colision = false })
		end
		anterior = base
	end)
end

--------------------------------------------------------------------------------
-- Enemigos: Trols de las Cavernas
--------------------------------------------------------------------------------

local function cargarModulo(nombre: string): any
	local h = ServerStorage:FindFirstChild("HerramientasMapa")
	local modulo = h and h:FindFirstChild(nombre)
	if not modulo or not modulo:IsA("ModuleScript") then
		return nil
	end
	local fn = loadstring(modulo.Source, "=" .. nombre)
	return if fn then (fn :: any)() else nil
end

-- Sitios de los Trols (suelo de la caverna); miran hacia la entrada del tunel
ZonaMinasHierro.TROLS = {
	V3(-652, 0, -30),
	V3(-632, 0, 34),
	V3(-668, 0, 12),
}

local function colocarTrols(fEnemigos: Instance, avisos: { string }): number
	local plantillas = ServerStorage:FindFirstChild("PlantillasEnemigos")
	local plantilla = plantillas and plantillas:FindFirstChild("TrolCaverna")
	local Modelo = cargarModulo("ModeloTrolCaverna")
	if not plantilla or not plantilla:IsA("Model") or not Modelo or not Modelo.esPlantilla(plantilla) then
		table.insert(avisos, "FALTA ServerStorage.PlantillasEnemigos.TrolCaverna (Trol articulado) o ModeloTrolCaverna: zona sin Trols")
		return 0
	end
	local creados = 0
	local entrada = ZonaMinasHierro.TUNEL_ABAJO
	for _, p in ipairs(ZonaMinasHierro.TROLS) do
		local mira = V3(entrada.X - p.X, 0, entrada.Z - p.Z).Unit
		local ok, err = pcall(function()
			Modelo.crear(fEnemigos, plantilla, CFrame.lookAt(p, p + mira))
		end)
		if ok then
			creados += 1
			ocupar(p.X, p.Z, 6)
		else
			table.insert(avisos, "error al crear un Trol: " .. tostring(err))
		end
	end
	return creados
end

--------------------------------------------------------------------------------
-- Construccion completa
--------------------------------------------------------------------------------

export type Informe = { zona: Folder, vetas: number, trols: number, quitadas: number, avisos: { string } }

function ZonaMinasHierro.construir(mapa: Instance, opciones: Opciones?): Informe
	local op: Opciones = opciones or {}
	table.clear(ocupados)
	rng = Random.new(7311) -- mismo resultado en cada ejecucion
	local avisos: { string } = {}

	local anterior = mapa:FindFirstChild("ZonaMinasHierro")
	if anterior then
		anterior:Destroy()
	end
	-- El Trol provisional del pueblo (suelto en Workspace) se traslada aqui: no debe quedar duplicado
	for _, hijo in ipairs(Workspace:GetChildren()) do
		if hijo:IsA("Model") and hijo:GetAttribute("TipoEnemigo") == "TrolCaverna" then
			hijo:Destroy()
			table.insert(avisos, "retirado el TrolCaverna provisional del pueblo (ahora vive en las Minas de Hierro)")
		end
	end

	if op.terreno ~= false then
		construirRelieve()
		excavarCaverna()
		excavarRellano()
		excavarTunel()
		excavarTunelRestringido()
		excavarRampa()
		if op.camino ~= false then
			pintarCamino()
		end
		-- Medido en Edit: el Terrain recien escrito no responde a los raycasts hasta unos frames despues (en
		-- una reconstruccion los raycasts seguian viendo la geometria anterior). Las vetas, antorchas y
		-- estalactitas se colocan buscando paredes y techo: se espera siempre 0.6 s y despues a que la pared
		-- norte y el suelo de la caverna sean consultables (maximo 6 s mas).
		local C0 = ZonaMinasHierro.CAVERNA
		task.wait(0.6)
		for _ = 1, 60 do
			local pared = Workspace:Raycast(V3(C0.X, 2.5, C0.Z), V3(0, 0, -90), soloTerreno)
			local suelo = Workspace:Raycast(V3(C0.X, 3, C0.Z), V3(0, -6, 0), soloTerreno)
			if pared and suelo and math.abs(suelo.Position.Y) < 0.6 then
				break
			end
			task.wait(0.1)
		end
	end
	local quitadas = if op.limpiarVegetacion ~= false then limpiar(mapa) else 0

	local f = carpeta(mapa, "ZonaMinasHierro")
	f:SetAttribute("Boca", ZonaMinasHierro.BOCA)
	f:SetAttribute("Caverna", ZonaMinasHierro.CAVERNA)
	local fFormaciones = carpeta(f, "Formaciones")
	local fDeco = carpeta(f, "Decoracion")
	local fEnemigos = carpeta(f, "Enemigos")
	if op.camino ~= false then
		decorarCamino(fDeco)
	end

	local B = ZonaMinasHierro.BOCA
	local C = ZonaMinasHierro.CAVERNA
	local yB = ZonaMinasHierro.Y_BOCA
	-- Cara REAL de la boca: el Terrain dibuja la pared ~2.3 studs por delante del borde del hueco; se mide por
	-- encima del arco y a sus lados (dentro del rellano). Si no se encuentra, B.X + 2.3.
	local xCara = B.X + 2.3
	do
		local medidas: { number } = {}
		-- (solo por encima del arco: mas abajo se mete por la boca del tunel inclinado, que es mas alta)
		for _, p in ipairs({ { 22, 0 }, { 19, -5 }, { 19, 5 } }) do
			local r = Workspace:Raycast(V3(B.X + 30, yB + p[1], B.Z + p[2]), V3(-50, 0, 0), soloTerreno)
			if r and r.Position.X < B.X + 6 then
				table.insert(medidas, r.Position.X)
			end
		end
		if #medidas > 0 then
			local suma = 0
			for _, x in ipairs(medidas) do
				suma += x
			end
			xCara = suma / #medidas
		end
	end
	-- Ejes de la boca: -Z = fuera (este, +X del mundo), +Z = hacia dentro de la montana
	local origenBoca = V3(xCara, yB, B.Z)
	local baseBoca = CFrame.lookAt(origenBoca, origenBoca + V3(1, 0, 0))

	-- Boca, tunel en bajada y via (rellano -> bajada -> caverna)
	local Rl = ZonaMinasHierro.RELLANO
	bocamina(fDeco, baseBoca)
	local arriba = V3(xCara, yB, 0)
	local abajo = ZonaMinasHierro.TUNEL_ABAJO
	entibado(fDeco, arriba, abajo)
	local fVia = carpeta(fDeco, "Via")
	via(fVia, V3(Rl.x1 - 2, yB, 0), arriba)
	via(fVia, arriba, abajo)
	via(fVia, abajo, V3(C.X + 16, 0, 0))
	-- Rellano: vagoneta cargada, mena, cajas, barril y faroles (pequeno: sin explanada)
	vagoneta(fDeco, CFrame.lookAt(V3(Rl.x1 - 7, yB, 0), V3(Rl.x1 - 20, yB, 0)), true)
	montonMena(fDeco, Rl.x1 - 6, yB, Rl.z0 + 3.5, 0.8)
	caja(fDeco, CF(Rl.x1 - 12, yB, Rl.z1 - 3) * ANG(0, rad(12), 0), 0.9)
	caja(fDeco, CF(Rl.x1 - 9.8, yB, Rl.z1 - 3.4) * ANG(0, rad(-8), 0), 0.7)
	barril(fDeco, CF(Rl.x1 - 15, yB, Rl.z1 - 2.6))
	parte(fDeco, "PicoApoyado", V3(0.2, 3.4, 0.2), CF(Rl.x1 - 13.6, yB + 1.6, Rl.z1 - 1.6) * ANG(rad(-12), 0, rad(14)), MAT.Wood, COL.Madera, { colision = false })
	parte(fDeco, "PicoCabeza", V3(0.25, 0.25, 2.0), CF(Rl.x1 - 14.0, yB + 3.2, Rl.z1 - 1.9) * ANG(rad(-12), 0, rad(14)), MAT.Metal, COL.Hierro, { colision = false })
	posteFarol(fDeco, V3(Rl.x1 - 1.5, yB, Rl.z0 + 1.2), V3(0, 0, 1))

	-- Penascos al pie de la ladera y a los lados del camino (lejos de la rampa)
	do
		local fPen = carpeta(fDeco, "Penascos")
		for _, z in ipairs({ -70, -58, -46, -34, -22, -12, 60, 72, 84 }) do
			local x = piePorZ(z) + rnd(-1, 3)
			if not cercaDePolilinea(V3(x, 0, z), ZonaMinasHierro.RAMPA, 7) then
				penasco(fPen, x, alturaFinal(x, z) - 0.6, z, rnd(3, 6.5))
			end
		end
		for _, q in ipairs({ { -452, -12 }, { -486, 18 }, { -515, 8 }, { -508, 34 }, { -462, 26 } }) do
			local x, z = q[1] + rnd(-2, 2), q[2] + rnd(-2, 2)
			if not cercaDePolilinea(V3(x, 0, z), ZonaMinasHierro.CAMINO, 6) then
				penasco(fPen, x, alturaFinal(x, z) - 0.5, z, rnd(2, 4))
			end
		end
	end

	-- Dentro de la caverna: la via termina en una zona de carga con mena y una vagoneta volcada
	montonMena(fDeco, C.X + 13, 0, C.Z + 6, 1.3)
	vagoneta(fDeco, CF(C.X + 12, 0, C.Z - 6) * ANG(0, rad(70), 0), true, true)
	ocupar(C.X + 12, C.Z - 6, 3.5)
	for x = abajo.X + 6, C.X + 16, -4 do
		ocupar(x, 0, 4)
	end
	guaridaTrol(fDeco, C.X - 30, C.Z - 30)
	-- (2026-12-05) El segundo tunel ya no esta cerrado: lleva a las Minas de Amatista (ZonaMinasAmatista pone el
	-- porton abierto y alarga el tunel). Solo se reserva su entrada para que no la tapen vetas ni rocas.
	if ZonaMinasHierro.PASO_ABIERTO then
		local Tr = ZonaMinasHierro.TUNEL_RESTRINGIDO
		for z = Tr.zIni, Tr.zFin, -4 do
			ocupar(Tr.x, z, 5)
		end
	else
		pasoRestringido(fDeco)
	end

	-- Vetas de hierro contra las paredes (raycast desde el centro), sin tapar la entrada (direccion +X) ni la
	-- del segundo tunel (direccion -Z, 270 grados)
	local vetas = 0
	local nVetas = 11
	for i = 1, nVetas do
		local a = rad(32) + (i - 1) * (rad(296) / (nVetas - 1)) + rnd(-0.08, 0.08)
		local dir = V3(cos(a), 0, sin(a))
		local d, punto, normal = paredEn(dir, 2.5)
		if math.abs(math.deg(a) - 270) < 16 then
			d = nil -- entrada del segundo tunel
		end
		if d and punto and normal and d > 12 then
			local s = rnd(0.95, 1.2)
			local pos = V3(C.X, 0, C.Z) + dir * (d - 2.2 * s)
			if libre(pos.X, pos.Z, 3.6 * s) then
				vetaHierro(fFormaciones, "VetaHierro_" .. (vetas + 1), CFrame.lookAt(pos, V3(C.X, 0, C.Z)), s)
				vetas += 1
				ocupar(pos.X, pos.Z, 3.8 * s)
			end
		end
	end
	-- Una veta al pie de cada columna, mirando al centro
	for _, c in ipairs({ { -660, -14, 4.5 }, { -626, 24, 4.0 } }) do
		local haciaC = V3(C.X - c[1], 0, C.Z - c[2])
		haciaC = if haciaC.Magnitude > 0.1 then haciaC.Unit else V3(1, 0, 0)
		local pos = V3(c[1], 0, c[2]) + haciaC * (c[3] + 2.6)
		if libre(pos.X, pos.Z, 3.4) then
			vetas += 1
			vetaHierro(fFormaciones, "VetaHierro_" .. vetas, CFrame.lookAt(pos, pos + haciaC), 1.0)
			ocupar(pos.X, pos.Z, 3.6)
		end
		ocupar(c[1], c[2], c[3] + 2)
	end

	-- Antorchas en las paredes
	for i = 1, 9 do
		local a = rad(20) + (i - 1) * rad(40)
		local d, punto, normal = paredEn(V3(cos(a), 0, sin(a)), 6.5)
		if d and punto and normal then
			antorcha(fDeco, punto + normal * 0.3, normal)
		end
	end

	-- Estalactitas (solo donde el techo esta alto) y estalagmitas junto a las paredes
	local fRoca = carpeta(fDeco, "Espeleotemas")
	for _ = 1, 60 do
		local a, r = rnd(0, 2 * PI), math.sqrt(rng:NextNumber())
		local x, z = C.X + cos(a) * r * 40, C.Z + sin(a) * r * 54
		local suelo = Workspace:Raycast(V3(x, 3, z), V3(0, -6, 0), soloTerreno)
		local techo = if suelo and math.abs(suelo.Position.Y) < 0.6 then techoEn(x, z) else nil
		if techo and techo > 18 and techo < 48 then
			estalactita(fRoca, x, techo + 0.4, z, rnd(2.5, math.min(7, techo - 12)))
		end
	end
	for _ = 1, 16 do
		local a = rnd(0, 2 * PI)
		local dir = V3(cos(a), 0, sin(a))
		local d = paredEn(dir, 1.5)
		if d and d > 10 then
			local p = V3(C.X, 0, C.Z) + dir * (d - rnd(1.5, 3))
			if libre(p.X, p.Z, 2) then
				estalagmita(fRoca, p.X, p.Z, rnd(2.5, 5.5))
			end
		end
	end

	-- Comprobacion: ningun agujero en el techo de la caverna (rejilla de 8 studs)
	local agujeros = 0
	for x = C.X - 40, C.X + 40, 8 do
		for z = C.Z - 56, C.Z + 56, 8 do
			local suelo = Workspace:Raycast(V3(x, 3, z), V3(0, -6, 0), soloTerreno)
			if suelo and math.abs(suelo.Position.Y) < 0.6 and not techoEn(x, z) then
				agujeros += 1
			end
		end
	end
	if agujeros > 0 then
		table.insert(avisos, string.format("ATENCION: %d puntos del suelo de la caverna sin techo encima", agujeros))
	end

	local trols = if op.enemigos ~= false then colocarTrols(fEnemigos, avisos) else 0

	-- (2026-12-05) Minas de Amatista: el relieve de arriba reescribe el terreno hasta z = -264 y taparia su caverna,
	-- asi que se reconstruyen siempre despues (con o sin terreno, igual que esta zona).
	if ZonaMinasHierro.PASO_ABIERTO and op.amatista ~= false then
		local Amatista = cargarModulo("ZonaMinasAmatista")
		if Amatista then
			local ok, informe = pcall(Amatista.construir, mapa, { terreno = op.terreno, enemigos = op.enemigos })
			if not ok then
				table.insert(avisos, "error al construir las Minas de Amatista: " .. tostring(informe))
			else
				for _, a in ipairs(informe.avisos) do
					table.insert(avisos, "[Amatista] " .. a)
				end
			end
		else
			table.insert(avisos, "FALTA HerramientasMapa.ZonaMinasAmatista: el tunel abierto no lleva a ninguna parte")
		end
	end
	return { zona = f, vetas = vetas, trols = trols, quitadas = quitadas, avisos = avisos }
end

return ZonaMinasHierro
