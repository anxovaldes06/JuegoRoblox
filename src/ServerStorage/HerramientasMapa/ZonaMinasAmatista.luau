--!strict
--[[
ZonaMinasAmatista (ModuleScript, 2026-12-05): construye las MINAS DE AMATISTA, expansion de las Minas de Hierro
(Workspace.MapaMedieval.ZonaMinasAmatista).

Acceso: el segundo tunel de la caverna de hierro (ZonaMinasHierro.TUNEL_RESTRINGIDO, x = -652, hacia el norte),
que estaba CERRADO con una reja y una barrera invisible (PasoRestringido), se ABRE y se ALARGA: la reja queda
abierta contra las paredes, sin barrera ni derrumbe, y el tunel sigue hacia el norte y BAJA en rampa
(y = 0 -> y = -16) hasta la caverna nueva.

Caverna (Terrain): bolas de aire encadenadas en cuatro salas (Norte, Centro, Sur y la Galeria del Suroeste),
suelo llano a y = -16 y techo a ~30 studs; planta de unos 110 x 175 studs (x -697..-587, z -126..-298): mas o
menos el DOBLE de la caverna de hierro (se mide y se informa al construir). El muro invisible del borde del mapa
(LimitesInvisibles.Limite4) esta en x = -700, asi que la caverna crece hacia el norte y baja el suelo para tener
roca encima; donde la montana es fina se recrece por fuera (lomas de roca) y se comprueba que no quede ningun
agujero en el techo. Paredes de pizarra y basalto, tres columnas de roca.

Piezas:
  ZonaMinasAmatista/
    Formaciones/  VetaAmatista_N (Model, TipoRecurso = "Amatista"): matriz de roca contra la pared con un racimo
                  de cristales de amatista (Mineral = true) y una luz violeta. Se pican con el Pico EXACTAMENTE
                  igual que las de hierro (Mineria): +1 Perfil.Amatista por golpe, 6 cargas, se regeneran a los 45 s.
    Decoracion/   portón abierto con cartel, entibado y faroles de la rampa, geodas y racimos gigantes de amatista
                  que iluminan las salas (luz violeta), cristales colgando del techo, espeleotemas, polvo de amatista.
    Enemigos/     3 GuardianAmatista (ModeloGuardianAmatista) y 3 EspirituAmatista (ModeloEspirituAmatista +
                  ServerStorage.PlantillasEnemigos.EspirituAmatista). IAEnemigos y SistemaCombate los registran y
                  reaparecen en su sitio. Su botin especial lo reparte BotinEnemigos.
  Ademas retira del Workspace los Guardianes/Espiritus PROVISIONALES sueltos junto al pueblo (ahora viven aqui) y el
  PasoRestringido de las Minas de Hierro (si aun estaba cerrado).

Uso:
  * Suelto (Command Bar, modo Edit): loadstring(game.ServerStorage.HerramientasMapa.CrearZonaMinasAmatista.Source)()
  * ZonaMinasHierro.construir lo vuelve a llamar al final (su relieve reescribe el terreno hasta z = -264 y taparia
    la caverna), asi que reconstruir las Minas de Hierro (o el mapa completo) tambien reconstruye esta zona.
Es idempotente: si ya existe MapaMedieval.ZonaMinasAmatista la sustituye. Todo queda anclado.
]]

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local ZonaMinasAmatista = {}

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local PI, rad, cos, sin = math.pi, math.rad, math.cos, math.sin
local MAT = Enum.Material

ZonaMinasAmatista.Y_SUELO = -16
-- Tunel de acceso: el segundo tunel de la Mina de Hierro (x = -652). La reja estaba en z = -84.
ZonaMinasAmatista.TUNEL = {
	x = -652,
	zReja = -84,
	zLlano = -100, -- hasta aqui sigue llano (y = 0)
	zAbajo = -142, -- aqui la rampa llega al suelo de la caverna (y = -16)
	ancho = 16,
	altoRecto = 10,
	radioBoveda = 8,
	yBoveda = 9,
}
-- Salas: centros (x, z) y radio de cada bola de aire (centro a Y_SUELO + ALTO_CENTRO). Medido en Studio: con el
-- centro a +10 y radios de ~22 el suelo util salia 1.25 veces el de hierro; con el centro a +5 y radios de ~25
-- cada bola deja ~24 studs de radio de suelo llano. Ninguna bola pasa de x = -698 (muro invisible en x = -700).
ZonaMinasAmatista.ALTO_CENTRO = 5
ZonaMinasAmatista.SALAS = {
	-- (las dos primeras flanquean la rampa sin tocarla: la rampa ocupa x -660..-644)
	Norte = { { -680, -126, 18 }, { -624, -126, 18 }, { -673, -147, 25 }, { -650, -152, 26 }, { -625, -150, 25 }, { -600, -152, 22 }, { -582, -160, 18 } },
	Centro = { { -673, -178, 25 }, { -651, -182, 26 }, { -627, -180, 25 }, { -602, -180, 22 }, { -584, -184, 17 } },
	Sur = { { -673, -207, 25 }, { -650, -210, 25 }, { -628, -208, 23 }, { -608, -206, 18 } },
	Galeria = { { -673, -236, 25 }, { -651, -242, 23 }, { -632, -236, 19 }, { -673, -264, 24 }, { -652, -272, 21 }, { -664, -290, 18 }, { -680, -300, 18 } },
}
-- Centro de cada sala (racimos gigantes que la iluminan, polvo de amatista, estalagmitas)
ZonaMinasAmatista.CENTROS = {
	V3(-642, -16, -150),
	V3(-643, -16, -179),
	V3(-654, -16, -207),
	V3(-662, -16, -255),
	V3(-596, -16, -168),
	V3(-662, -16, -284),
}
ZonaMinasAmatista.CAJA = { x0 = -698, x1 = -562, z0 = -102, z1 = -320 } -- planta aproximada (para medir)
-- Enemigos (suelo y = -16): Guardianes y Espiritus repartidos por las salas
ZonaMinasAmatista.GUARDIANES = { V3(-652, -16, -158), V3(-628, -16, -206), V3(-668, -16, -262) }
ZonaMinasAmatista.ESPIRITUS = { V3(-682, -16, -180), V3(-608, -16, -168), V3(-650, -16, -234) }
-- Columnas de roca (x, z, radio)
local COLUMNAS = { { -640, -165, 4.5 }, { -668, -195, 4.0 }, { -618, -190, 3.6 } }

export type Opciones = {
	terreno: boolean?, -- excavar el tunel y la caverna (Terrain)
	enemigos: boolean?, -- los 3 Guardianes y 3 Espiritus
}

local COL = {
	Profunda = Color3.fromRGB(74, 30, 120),
	Media = Color3.fromRGB(124, 58, 184),
	Clara = Color3.fromRGB(172, 116, 232),
	Lila = Color3.fromRGB(218, 188, 255),
	Luz = Color3.fromRGB(176, 104, 255),
	Roca = Color3.fromRGB(82, 76, 86),
	RocaOscura = Color3.fromRGB(56, 50, 62),
	Madera = Color3.fromRGB(96, 66, 42),
	MaderaOscura = Color3.fromRGB(66, 44, 28),
	Hierro = Color3.fromRGB(70, 70, 76),
	Fuego = Color3.fromRGB(255, 150, 60),
	FuegoClaro = Color3.fromRGB(255, 210, 120),
}

local rng = Random.new(9073)
local function rnd(a: number, b: number): number
	return rng:NextNumber(a, b)
end
local function varia(c: Color3, d: number): Color3
	local function k(v: number): number
		return math.clamp(math.floor(v * 255 + rnd(-d, d)), 0, 255)
	end
	return Color3.fromRGB(k(c.R), k(c.G), k(c.B))
end

type Extra = { forma: Enum.PartType?, colision: boolean?, transparencia: number?, reflejo: number?, mineral: boolean? }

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

local function cuna(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, color: Color3, extra: Extra?): WedgePart
	local e: Extra = extra or {}
	local w = Instance.new("WedgePart")
	w.Name = nombre
	w.Anchored = true
	w.Size = tam
	w.CFrame = cf
	w.Material = MAT.Glass
	w.Color = color
	w.Transparency = e.transparencia or 0.05
	local colision = e.colision ~= false
	w.CanCollide = colision
	w.CanQuery = colision
	w.CanTouch = false
	w.CastShadow = false
	if e.mineral then
		w:SetAttribute("Mineral", true)
	end
	w.Parent = padre
	return w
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

-- Cristal de amatista: prisma + punta piramidal (dos cunas). `base` = pie; crece por su +Y.
local function cristal(padre: Instance, base: CFrame, ancho: number, alto: number, color: Color3, extra: Extra?)
	local cuerpo = alto * 0.7
	local e: Extra = extra or {}
	local p = parte(padre, "CristalAmatista", V3(ancho, cuerpo, ancho), base * CF(0, cuerpo / 2, 0), MAT.Glass, color, {
		colision = e.colision,
		transparencia = e.transparencia or 0.08,
		mineral = e.mineral,
	})
	p.CastShadow = false
	local h = alto - cuerpo
	cuna(padre, "PuntaAmatista", V3(ancho, h, ancho / 2), base * CF(0, cuerpo + h / 2, -ancho / 4), COL.Lila, { colision = false, mineral = e.mineral })
	cuna(padre, "PuntaAmatista", V3(ancho, h, ancho / 2), base * CF(0, cuerpo + h / 2, ancho / 4) * ANG(0, PI, 0), COL.Lila, { colision = false, mineral = e.mineral })
end

-- Raycasts contra el Terrain
local soloTerreno = RaycastParams.new()
soloTerreno.FilterType = Enum.RaycastFilterType.Include
soloTerreno.FilterDescendantsInstances = { Workspace.Terrain }

local Y = ZonaMinasAmatista.Y_SUELO

local function sueloEn(x: number, z: number): number?
	local r = Workspace:Raycast(V3(x, Y + 4, z), V3(0, -8, 0), soloTerreno)
	return if r then r.Position.Y else nil
end
local function techoEn(x: number, z: number): number?
	local r = Workspace:Raycast(V3(x, Y + 1, z), V3(0, 120, 0), soloTerreno)
	return if r then r.Position.Y else nil
end
local function superficieEn(x: number, z: number): number?
	local r = Workspace:Raycast(V3(x, 500, z), V3(0, -600, 0), soloTerreno)
	return if r then r.Position.Y else nil
end
-- Distancia a la pared desde `centro` en la direccion horizontal `dir`, a la altura y
local function paredDesde(centro: Vector3, dir: Vector3, y: number): (number?, Vector3?, Vector3?)
	local origen = V3(centro.X, y, centro.Z)
	local r = Workspace:Raycast(origen, dir * 80, soloTerreno)
	if not r then
		return nil, nil, nil
	end
	return (r.Position - origen).Magnitude, r.Position, r.Normal
end

-- Ocupacion (no superponer vetas, decoracion y enemigos)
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

local function dentroDeLaCaverna(x: number, z: number): boolean
	local s = sueloEn(x, z)
	return s ~= nil and math.abs(s - Y) < 0.8 and techoEn(x, z) ~= nil
end

--------------------------------------------------------------------------------
-- Terreno
--------------------------------------------------------------------------------

local function excavarTunel()
	local T = Workspace.Terrain
	local Tu = ZonaMinasAmatista.TUNEL
	-- Tramo llano: de la reja al inicio de la rampa (el de hierro ya llega a z = -112: se repasa por si acaso)
	local zIni, zFin = Tu.zReja + 6, Tu.zLlano
	local largoLlano = zIni - zFin
	T:FillBlock(CF(Tu.x, (Tu.altoRecto - 4) / 2, (zIni + zFin) / 2), V3(Tu.ancho, Tu.altoRecto + 4, largoLlano), MAT.Air)
	T:FillCylinder(CF(Tu.x, Tu.yBoveda, (zIni + zFin) / 2) * ANG(PI / 2, 0, 0), largoLlano, Tu.radioBoveda, MAT.Air)
	T:FillBlock(CF(Tu.x, -6, (zIni + zFin) / 2), V3(Tu.ancho, 8, largoLlano + 2), MAT.Ground)
	-- Rampa en bajada (y = 0 -> Y_SUELO): bloque de aire inclinado + boveda + suelo inclinado
	local a = V3(Tu.x, 0, Tu.zLlano + 2)
	local b = V3(Tu.x, Y, Tu.zAbajo)
	local dir = (b - a).Unit
	local largo = (b - a).Magnitude
	local medio = (a + b) / 2
	local cf = CFrame.lookAt(medio, medio + dir)
	T:FillBlock(cf * CF(0, (Tu.altoRecto - 4) / 2, 0), V3(Tu.ancho, Tu.altoRecto + 4, largo + 4), MAT.Air)
	T:FillCylinder(cf * CF(0, Tu.yBoveda, 0) * ANG(-PI / 2, 0, 0), largo + 4, Tu.radioBoveda, MAT.Air)
	T:FillBlock(cf * CF(0, -6, 0), V3(Tu.ancho, 8, largo + 2), MAT.Ground)
	-- Empalme con la caverna
	T:FillBlock(CF(Tu.x, Y + (Tu.altoRecto - 4) / 2, Tu.zAbajo - 4), V3(Tu.ancho, Tu.altoRecto + 4, 10), MAT.Air)
end

local function excavarCaverna()
	local T = Workspace.Terrain
	for _, sala in pairs(ZonaMinasAmatista.SALAS) do
		for _, b in ipairs(sala) do
			-- (sin desplazar hacia el oeste: el borde no debe pasar del muro invisible)
			local r = b[3] + rnd(-1, 0.5)
			local x = math.max(b[1] + rnd(-1.5, 1.5), -698 + r)
			T:FillBall(V3(x, Y + ZonaMinasAmatista.ALTO_CENTRO + rnd(-0.5, 1), b[2] + rnd(-1.5, 1.5)), r, MAT.Air)
		end
		task.wait()
	end
	-- Suelo llano a Y_SUELO (regla del medio voxel: el relleno llega a Y_SUELO - 2)
	local C = ZonaMinasAmatista.CAJA
	local cx, cz = (C.x0 + C.x1) / 2, (C.z0 + C.z1) / 2
	T:FillBlock(CF(cx, Y - 2 - 12, cz), V3(C.x1 - C.x0 + 8, 24, C.z0 - C.z1 + 8), MAT.Ground)
	-- Base de roca maciza hasta y = -90 (el terreno del mapa acaba en ~-25): si un personaje se cuela en el suelo
	-- queda dentro de roca y no cae al vacio (RescateCaidas lo devuelve a un sitio seguro igualmente)
	T:FillBlock(CF(cx, -65, cz), V3(C.x1 - C.x0 + 16, 50, C.z0 - C.z1 + 16), MAT.Rock)
	-- (bajo el tunel, de -90 a -20: sin bolsa de aire entre esta base y el fondo del terreno original, en -24)
	local Tu = ZonaMinasAmatista.TUNEL
	T:FillBlock(CF(Tu.x, -55, (Tu.zReja + Tu.zAbajo) / 2), V3(Tu.ancho + 16, 70, Tu.zReja - Tu.zAbajo + 16), MAT.Rock)
	-- Paredes, techo y suelo con aspecto de mina de amatista (solo cambia el MATERIAL, dentro de cada sala)
	for _, sala in pairs(ZonaMinasAmatista.SALAS) do
		for _, b in ipairs(sala) do
			local r = b[3] + 4
			-- Paredes y techo de pizarra (por encima del suelo)
			local paredes = Region3.new(V3(b[1] - r, Y + 4, b[2] - r), V3(b[1] + r, Y + ZonaMinasAmatista.ALTO_CENTRO + r, b[2] + r)):ExpandToGrid(4)
			T:ReplaceMaterial(paredes, 4, MAT.Rock, MAT.Slate)
			T:ReplaceMaterial(paredes, 4, MAT.Ground, MAT.Slate)
			-- Suelo de basalto. (Medido en Studio: con pizarra el suelo salia azulado y parecia agua con poca luz,
			-- igual que en la Mina de Hierro.)
			local suelo = Region3.new(V3(b[1] - r, Y - 8, b[2] - r), V3(b[1] + r, Y + 4, b[2] + r)):ExpandToGrid(4)
			for _, m in ipairs({ MAT.Ground, MAT.Slate, MAT.Rock, MAT.Mud }) do
				T:ReplaceMaterial(suelo, 4, m, MAT.Basalt)
			end
		end
	end
	-- Manchas de tierra y barro en el suelo
	for _ = 1, 26 do
		local x, z = rnd(C.x0 + 10, C.x1 - 10), rnd(C.z1 + 10, C.z0 - 10)
		local tam = rnd(8, 14)
		local region = Region3.new(V3(x - tam / 2, Y - 8, z - tam / 2), V3(x + tam / 2, Y + 2, z + tam / 2)):ExpandToGrid(4)
		T:ReplaceMaterial(region, 4, MAT.Basalt, if rng:NextNumber() < 0.6 then MAT.Ground else MAT.Mud)
	end
	-- Columnas de roca de suelo a techo
	for _, c in ipairs(COLUMNAS) do
		T:FillCylinder(CF(c[1], Y + 22, c[2]), 50, c[3], MAT.Basalt)
		T:FillBall(V3(c[1], Y + 1, c[2]), c[3] + 2.2, MAT.Basalt)
	end
end

-- Espera a que el Terrain recien escrito responda a los raycasts (como en ZonaMinasHierro)
local function esperarTerreno()
	task.wait(0.6)
	local c = ZonaMinasAmatista.CENTROS[2]
	for _ = 1, 60 do
		local s = sueloEn(c.X, c.Z)
		if s and math.abs(s - Y) < 0.8 then
			break
		end
		task.wait(0.1)
	end
end

-- Ocupacion media (0 = aire, 1 = roca) del voxel de 4 studs que contiene `pos`
local function ocupacion(pos: Vector3): number
	local r = Region3.new(pos - V3(1, 1, 1), pos + V3(1, 1, 1)):ExpandToGrid(4)
	local _, occ = Workspace.Terrain:ReadVoxels(r, 4)
	local s, n = 0, 0
	for _, a in ipairs(occ) do
		for _, b in ipairs(a) do
			for _, c in ipairs(b) do
				s += c
				n += 1
			end
		end
	end
	return if n > 0 then s / n else 0
end

-- Recrece la montana por fuera donde la roca sobre la caverna es fina y tapa los agujeros. Se mide con
-- VOXELES columna a columna (los raycasts que nacen dentro de la roca no ven nada): aire de la caverna ->
-- capa de roca -> aire exterior. Si la capa mide menos de GROSOR_MINIMO, bola de roca encima.
-- (Medido en Studio: con solo raycasts desde el suelo llano, junto a las paredes curvas de la sala sureste
-- quedaba un voxel de roca bajo la pradera.) Devuelve (puntos recrecidos, agujeros que quedan).
local GROSOR_MINIMO = 12
local function reforzarTecho(): (number, number)
	local T = Workspace.Terrain
	local C = ZonaMinasAmatista.CAJA
	local recrecidos = 0
	local columnas = 0
	-- (centro de cada voxel de 4 studs: en el borde se promediaban dos columnas y una capa fina se escapaba)
	for x = math.floor(C.x0 / 4) * 4 + 2, C.x1, 4 do
		for z = math.floor(C.z1 / 4) * 4 + 2, C.z0, 4 do
			-- primer voxel de aire por encima del suelo de la caverna. Solo por debajo de y = -6: a esa altura el
			-- aire solo puede ser la mina (la pradera de fuera esta por encima de y = 0), asi nunca se recrece
			-- sobre el exterior ni se crean rocas flotando.
			local yAire: number? = nil
			for y = Y + 2, Y + 10, 4 do -- (Y + 2 = -14: centro de voxel)
				if ocupacion(V3(x, y, z)) < 0.3 then
					yAire = y
					break
				end
			end
			local ya = yAire
			if ya then
				-- subir por el aire de la caverna hasta la roca, medir la roca y ver si hay aire fuera
				local y = ya
				while y < Y + 60 and ocupacion(V3(x, y, z)) < 0.5 do
					y += 4
				end
				local inicioRoca = y
				while y < Y + 140 and ocupacion(V3(x, y, z)) >= 0.5 do
					y += 4
				end
				local grosor = y - inicioRoca
				-- (sin roca por encima del aire en 76 studs: no es la caverna, se ignora)
				if inicioRoca < Y + 60 and y < Y + 140 and grosor < GROSOR_MINIMO then
					-- capa fina (o agujero, grosor 0): bola de roca sobre la superficie exterior
					T:FillBall(V3(x, inicioRoca + grosor + 2, z), 8, MAT.Rock)
					recrecidos += 1
				end
			end
			columnas += 1
			if columnas % 60 == 0 then
				task.wait()
			end
		end
	end
	if recrecidos > 0 then
		task.wait(0.6)
	end
	local agujeros = 0
	for x = C.x0 + 2, C.x1 - 2, 6 do
		for z = C.z1 + 2, C.z0 - 2, 6 do
			local s = sueloEn(x, z)
			if s and math.abs(s - Y) < 0.8 and not techoEn(x, z) then
				agujeros += 1
			end
		end
	end
	return recrecidos, agujeros
end

-- Superficie util del suelo (rejilla de 4 studs con techo encima) entre dos cajas: para comparar con la de hierro
local function areaSuelo(x0: number, x1: number, z0: number, z1: number, ySuelo: number): number
	local n = 0
	for x = x0, x1, 4 do
		for z = z0, z1, 4 do
			local r = Workspace:Raycast(V3(x, ySuelo + 4, z), V3(0, -8, 0), soloTerreno)
			if r and math.abs(r.Position.Y - ySuelo) < 0.8 and Workspace:Raycast(V3(x, ySuelo + 1, z), V3(0, 120, 0), soloTerreno) then
				n += 1
			end
		end
	end
	return n * 16
end

--------------------------------------------------------------------------------
-- Vetas de amatista (picables)
--------------------------------------------------------------------------------

-- `base`: punto del suelo; su -Z mira al interior de la sala (la matriz queda contra la pared, +Z).
local function vetaAmatista(padre: Instance, nombre: string, base: CFrame, s: number): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Amatista")
	m.Parent = padre
	local roca = parte(m, "MatrizRoca", V3(5.4, 3.6, 3.4) * s, base * CF(0, 1.7 * s, 0.7 * s) * ANG(rad(-6), 0, rad(rnd(-5, 5))), MAT.Basalt, varia(COL.RocaOscura, 8))
	parte(m, "MatrizLado", V3(2.8, 2.2, 2.6) * s, base * CF(2.5 * s, 1.0 * s, 0.4 * s) * ANG(0, rad(22), rad(7)), MAT.Slate, varia(COL.Roca, 8))
	parte(m, "MatrizLado", V3(2.4, 1.9, 2.4) * s, base * CF(-2.4 * s, 0.85 * s, 0.3 * s) * ANG(rad(-5), rad(-18), 0), MAT.Basalt, varia(COL.RocaOscura, 8))
	m.PrimaryPart = roca
	-- Racimo de cristales que brota de la cara visible (-Z) y de la cima: las piezas que se apagan al agotarla
	local colores = { COL.Media, COL.Clara, COL.Profunda, COL.Media, COL.Clara, COL.Media, COL.Profunda }
	for k = 1, 7 do
		local px, py = rnd(-2.0, 2.0) * s, rnd(0.6, 2.8) * s
		local inclin = ANG(rad(-55 + rnd(-20, 20)), 0, rad(px / s * -12 + rnd(-10, 10)))
		cristal(m, base * CF(px, py, -0.6 * s) * inclin, rnd(0.45, 0.75) * s, rnd(1.4, 2.6) * s, colores[k], { colision = false, mineral = true })
	end
	for _ = 1, 3 do
		cristal(m, base * CF(rnd(-1.6, 1.6) * s, 3.4 * s, rnd(0, 1.0) * s) * ANG(rnd(-0.35, 0.35), 0, rnd(-0.35, 0.35)), rnd(0.45, 0.7) * s, rnd(1.2, 2.0) * s, COL.Clara,
			{ colision = false, mineral = true })
	end
	-- Esquirlas sueltas al pie
	for _ = 1, 4 do
		local p = base * CF(rnd(-2.3, 2.3) * s, 0.15 * s, rnd(-2.6, -1.5) * s)
		parte(m, "EsquirlaAmatista", V3(rnd(0.3, 0.5), rnd(0.2, 0.35), rnd(0.3, 0.5)) * s, p * ANG(rnd(-0.5, 0.5), rnd(0, PI), rnd(-0.5, 0.5)), MAT.Glass, COL.Clara,
			{ colision = false, mineral = true })
	end
	local brillo = parte(m, "BrilloAmatista", V3(0.5, 0.5, 0.5) * s, base * CF(0, 1.8 * s, -1.6 * s), MAT.Neon, COL.Lila, { colision = false, transparencia = 0.3, mineral = true, forma = Enum.PartType.Ball })
	luz(brillo, COL.Luz, 1.1, 13)
	return m
end

--------------------------------------------------------------------------------
-- Decoracion
--------------------------------------------------------------------------------

-- Racimo gigante de amatista en el suelo (decorativo, colisiona): ilumina la sala
local function racimoGigante(padre: Instance, x: number, z: number, escala: number, conLuz: boolean)
	local m = Instance.new("Model")
	m.Name = "RacimoAmatista"
	m.Parent = padre
	local base = CF(x, Y, z) * ANG(0, rnd(0, 2 * PI), 0)
	parte(m, "Matriz", V3(4, 1.4, 3.6) * escala, base * CF(0, 0.4 * escala, 0) * ANG(rnd(-0.1, 0.1), 0, rnd(-0.1, 0.1)), MAT.Basalt, varia(COL.RocaOscura, 8))
	local n = math.floor(rnd(4, 7))
	for k = 1, n do
		local a = k * (2 * PI / n) + rnd(-0.3, 0.3)
		local d = if k == 1 then 0 else rnd(0.6, 1.4) * escala
		local inc = if k == 1 then CFrame.identity else ANG(cos(a) * rnd(0.25, 0.55), 0, -sin(a) * rnd(0.25, 0.55))
		local alto = (if k == 1 then rnd(6, 8.5) else rnd(2.8, 5.2)) * escala
		cristal(m, base * CF(cos(a) * d, 0.8 * escala, sin(a) * d) * inc, (if k == 1 then 1.4 else rnd(0.7, 1.1)) * escala, alto, if k % 2 == 0 then COL.Clara else COL.Media)
	end
	if conLuz then
		local nucleo = parte(m, "NucleoLuz", V3(0.8, 0.8, 0.8), base * CF(0, 2.5 * escala, 0), MAT.Neon, COL.Lila, { colision = false, transparencia = 0.6, forma = Enum.PartType.Ball })
		luz(nucleo, COL.Luz, 1.6, 26)
	end
	ocupar(x, z, 3.2 * escala)
end

-- Cristales que cuelgan del techo (punta hacia abajo)
local function cristalesTecho(padre: Instance, x: number, techo: number, z: number)
	local n = math.floor(rnd(2, 4))
	for k = 1, n do
		local base = CF(x + rnd(-1.2, 1.2), techo + 0.5, z + rnd(-1.2, 1.2)) * ANG(PI + rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3))
		cristal(padre, base, rnd(0.5, 0.9), rnd(2, 4.5), if k % 2 == 0 then COL.Clara else COL.Media, { colision = false })
	end
end

local function estalagmita(padre: Instance, x: number, z: number, h: number)
	for k = 1, 3 do
		local anchoK = (1.8 - (k - 1) * 0.5) * (h / 4)
		parte(padre, "Estalagmita", V3(anchoK, h / 3 + 0.2, anchoK), CF(x, Y + (k - 0.5) * (h / 3), z) * ANG(0, rad(30 + k * 12), 0), MAT.Slate, varia(COL.Roca, 6))
	end
	ocupar(x, z, 1.8 * (h / 4) + 0.8)
end

local function farolColgante(padre: Instance, cf: CFrame)
	local m = Instance.new("Model")
	m.Name = "FarolMina"
	m.Parent = padre
	parte(m, "Cadena", V3(0.08, 1.0, 0.08), cf * CF(0, -0.5, 0), MAT.Metal, COL.Hierro, { colision = false })
	parte(m, "Tapa", V3(0.7, 0.18, 0.7), cf * CF(0, -1.05, 0), MAT.Metal, COL.Hierro, { colision = false })
	local vidrio = parte(m, "Cristal", V3(0.55, 0.75, 0.55), cf * CF(0, -1.55, 0), MAT.Neon, COL.FuegoClaro, { colision = false, transparencia = 0.2 })
	parte(m, "Base", V3(0.7, 0.14, 0.7), cf * CF(0, -1.98, 0), MAT.Metal, COL.Hierro, { colision = false })
	luz(vidrio, COL.Fuego, 1.2, 18)
end

-- Porton ABIERTO en la antigua reja: marco, dos hojas de reja abiertas contra las paredes, cadena rota y cartel.
local function portonAbierto(padre: Instance)
	local Tu = ZonaMinasAmatista.TUNEL
	local m = Instance.new("Model")
	m.Name = "PortonAmatista"
	m:SetAttribute("Restringido", false)
	m:SetAttribute("Destino", "ZonaMinasAmatista")
	m.Parent = padre
	local base = CFrame.lookAt(V3(Tu.x, 0, Tu.zReja), V3(Tu.x, 0, Tu.zReja - 1)) -- -Z = hacia la caverna nueva
	local function P(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		return parte(m, nombre, tam, base * cf, mat, color, extra)
	end
	for _, sx in ipairs({ -1, 1 }) do
		P("PosteMarco", V3(1.3, 11, 1.3), CF(sx * 5.4, 5.5, 0.9), MAT.Wood, COL.MaderaOscura)
	end
	P("DintelMarco", V3(12.4, 1.4, 1.5), CF(0, 11.2, 0.9), MAT.Wood, COL.MaderaOscura)
	-- Hojas de la reja abiertas (giradas ~95 grados sobre su bisagra, pegadas a la pared)
	for _, sx in ipairs({ -1, 1 }) do
		local bisagra = CF(sx * 4.9, 0, 0) * ANG(0, sx * rad(-95), 0)
		for k = 0, 3 do
			local x = -sx * (0.6 + k * 1.15)
			P("Barrote", V3(0.28, 10.4, 0.28), bisagra * CF(x, 5.3, 0), MAT.Metal, COL.Hierro, { colision = false })
		end
		for _, y in ipairs({ 1.6, 5.4, 9.2 }) do
			P("Travesano", V3(4.6, 0.35, 0.35), bisagra * CF(-sx * 2.3, y, 0), MAT.Metal, COL.Hierro, { colision = false })
		end
	end
	-- Cadena rota en el suelo y candado abierto
	for k = 0, 5 do
		P("CadenaRota", V3(0.18, 0.18, 0.7), CF(rnd(-1.5, 1.5), 0.1, -0.6 - k * 0.55) * ANG(0, rnd(-0.6, 0.6), 0), MAT.Metal, Color3.fromRGB(90, 90, 96), { colision = false })
	end
	P("CandadoAbierto", V3(0.9, 1.0, 0.45), CF(1.8, 0.5, -1.4) * ANG(0, 0.4, rad(80)), MAT.Metal, Color3.fromRGB(150, 120, 60), { colision = false, reflejo = 0.15 })
	-- Cartel
	local cartel = P("CartelAmatista", V3(7.2, 1.9, 0.25), CF(0, 9.0, 0.2), MAT.WoodPlanks, COL.Madera, { colision = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back -- cara que mira a la caverna de hierro
	sg.CanvasSize = Vector2.new(460, 120)
	sg.LightInfluence = 0.3
	sg.Parent = cartel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "MINAS DE AMATISTA  ↓\nGuardianes y espíritus"
	t.TextScaled = true
	t.TextWrapped = true
	t.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	t.TextStrokeTransparency = 0.5
	t.Font = Enum.Font.Antique
	t.TextColor3 = Color3.fromRGB(226, 200, 255)
	t.Parent = sg
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 10)
	margen.PaddingRight = UDim.new(0, 10)
	margen.PaddingTop = UDim.new(0, 8)
	margen.PaddingBottom = UDim.new(0, 8)
	margen.Parent = t
	-- Un cristal de amatista asomando junto al marco: anticipa lo que hay al fondo
	cristal(m, base * CF(-4.2, 0, -2.5) * ANG(0, 0, rad(18)), 0.7, 2.6, COL.Media, { colision = false })
	local brillo = P("BrilloPorton", V3(0.4, 0.4, 0.4), CF(-4.4, 1.4, -2.6), MAT.Neon, COL.Lila, { colision = false, transparencia = 0.4, forma = Enum.PartType.Ball })
	luz(brillo, COL.Luz, 1.2, 16)
end

-- Entibado de la rampa (marcos de madera sobre el suelo inclinado) con faroles y cristales a los lados
local function entibadoRampa(padre: Instance)
	local Tu = ZonaMinasAmatista.TUNEL
	local f = carpeta(padre, "EntibadoRampa")
	local arriba = V3(Tu.x, 0, Tu.zLlano + 2)
	local abajo = V3(Tu.x, Y, Tu.zAbajo)
	local largo = (abajo - arriba).Magnitude
	local dirH = V3(0, 0, -1)
	local k = 0
	local t = 2
	while t < largo - 2 do
		local p = arriba:Lerp(abajo, t / largo)
		local base = CFrame.lookAt(p, p + dirH)
		for _, sx in ipairs({ -1, 1 }) do
			parte(f, "Poste", V3(1.0, 10, 1.0), base * CF(sx * 5.6, 4.8, 0), MAT.Wood, varia(COL.Madera, 6))
			parte(f, "Zapata", V3(1.4, 0.6, 1.4), base * CF(sx * 5.6, 0.1, 0), MAT.Slate, COL.RocaOscura)
		end
		parte(f, "Cabezal", V3(12.4, 1.1, 1.2), base * CF(0, 10.3, 0), MAT.Wood, varia(COL.Madera, 6))
		if k % 2 == 0 then
			farolColgante(f, base * CF(0, 9.7, 0))
		else
			cristal(f, base * CF(rnd(-4.4, 4.4), 0, 0.8) * ANG(rnd(-0.3, 0.3), 0, rnd(-0.3, 0.3)), 0.5, rnd(1.4, 2.2), COL.Media, { colision = false })
		end
		k += 1
		t += 7
	end
end

--------------------------------------------------------------------------------
-- Enemigos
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

-- Retira los Guardianes/Espiritus PROVISIONALES sueltos en el Workspace (junto al pueblo): ahora viven en las minas
local function retirarProvisionales(avisos: { string })
	for _, hijo in ipairs(Workspace:GetChildren()) do
		local t = if hijo:IsA("Model") then hijo:GetAttribute("TipoEnemigo") else nil
		if t == "GuardianAmatista" or t == "EspirituAmatista" then
			hijo:Destroy()
			table.insert(avisos, string.format("retirado el %s provisional del pueblo (ahora vive en las Minas de Amatista)", tostring(t)))
		end
	end
end

local function colocarEnemigos(fEnemigos: Instance, avisos: { string }): (number, number)
	local entrada = V3(ZonaMinasAmatista.TUNEL.x, Y, ZonaMinasAmatista.TUNEL.zAbajo)
	local function mirandoEntrada(p: Vector3): CFrame
		local d = V3(entrada.X - p.X, 0, entrada.Z - p.Z)
		d = if d.Magnitude > 0.1 then d.Unit else V3(0, 0, 1)
		return CFrame.lookAt(p, p + d)
	end
	local guardianes, espiritus = 0, 0
	local ModeloG = cargarModulo("ModeloGuardianAmatista")
	if ModeloG then
		for _, p in ipairs(ZonaMinasAmatista.GUARDIANES) do
			local ok, err = pcall(function()
				ModeloG.crear(fEnemigos, mirandoEntrada(p))
			end)
			if ok then
				guardianes += 1
				ocupar(p.X, p.Z, 6)
			else
				table.insert(avisos, "error al crear un Guardian de Amatista: " .. tostring(err))
			end
		end
	else
		table.insert(avisos, "FALTA HerramientasMapa.ModeloGuardianAmatista: zona sin Guardianes")
	end
	local plantillas = ServerStorage:FindFirstChild("PlantillasEnemigos")
	local plantilla = plantillas and plantillas:FindFirstChild("EspirituAmatista")
	local ModeloE = cargarModulo("ModeloEspirituAmatista")
	if ModeloE and plantilla then
		for _, p in ipairs(ZonaMinasAmatista.ESPIRITUS) do
			local ok, err = pcall(function()
				ModeloE.crear(fEnemigos, plantilla, mirandoEntrada(p))
			end)
			if ok then
				espiritus += 1
				ocupar(p.X, p.Z, 6)
			else
				table.insert(avisos, "error al crear un Espiritu Amatista: " .. tostring(err))
			end
		end
	else
		table.insert(avisos, "FALTA ServerStorage.PlantillasEnemigos.EspirituAmatista o ModeloEspirituAmatista: zona sin Espiritus")
	end
	return guardianes, espiritus
end

--------------------------------------------------------------------------------
-- Construccion completa
--------------------------------------------------------------------------------

export type Informe = {
	zona: Folder,
	vetas: number,
	guardianes: number,
	espiritus: number,
	area: number,
	areaHierro: number,
	recrecidos: number,
	agujeros: number,
	avisos: { string },
}

function ZonaMinasAmatista.construir(mapa: Instance, opciones: Opciones?): Informe
	local op: Opciones = opciones or {}
	table.clear(ocupados)
	rng = Random.new(9073)
	local avisos: { string } = {}

	local anterior = mapa:FindFirstChild("ZonaMinasAmatista")
	if anterior then
		anterior:Destroy()
	end
	retirarProvisionales(avisos)
	-- El paso de la Mina de Hierro deja de estar cerrado: se quita la reja con su barrera invisible
	local zonaHierro = mapa:FindFirstChild("ZonaMinasHierro")
	local decoHierro = zonaHierro and zonaHierro:FindFirstChild("Decoracion")
	local paso = decoHierro and decoHierro:FindFirstChild("PasoRestringido")
	if paso then
		paso:Destroy()
		table.insert(avisos, "abierto el PasoRestringido de las Minas de Hierro (reja y barrera retiradas)")
	end

	local recrecidos, agujeros = 0, 0
	if op.terreno ~= false then
		excavarTunel()
		excavarCaverna()
		esperarTerreno()
		recrecidos, agujeros = reforzarTecho()
		-- (Medido en Studio: tras una pasada quedaba alguna columna con 8 studs de roca; la segunda la remata)
		if recrecidos > 0 then
			local mas
			mas, agujeros = reforzarTecho()
			recrecidos += mas
		end
	end

	local f = carpeta(mapa, "ZonaMinasAmatista")
	f:SetAttribute("Entrada", V3(ZonaMinasAmatista.TUNEL.x, 0, ZonaMinasAmatista.TUNEL.zReja))
	f:SetAttribute("Caverna", ZonaMinasAmatista.CENTROS[2])
	local fFormaciones = carpeta(f, "Formaciones")
	local fDeco = carpeta(f, "Decoracion")
	local fEnemigos = carpeta(f, "Enemigos")
	-- Las piezas del porton van con la zona de amatista (las de hierro no lo reconstruyen)
	portonAbierto(fDeco)
	entibadoRampa(fDeco)

	-- Reservas: llegada de la rampa, columnas y enemigos
	local Tu = ZonaMinasAmatista.TUNEL
	for z = Tu.zLlano, Tu.zAbajo - 10, -4 do
		ocupar(Tu.x, z, 7)
	end
	for _, c in ipairs(COLUMNAS) do
		ocupar(c[1], c[2], c[3] + 2.5)
	end
	for _, p in ipairs(ZonaMinasAmatista.GUARDIANES) do
		ocupar(p.X, p.Z, 6)
	end
	for _, p in ipairs(ZonaMinasAmatista.ESPIRITUS) do
		ocupar(p.X, p.Z, 6)
	end

	-- Racimos gigantes que iluminan cada sala (antes que las vetas: reservan su sitio)
	local fRacimos = carpeta(fDeco, "RacimosGigantes")
	for i, c in ipairs(ZonaMinasAmatista.CENTROS) do
		for intento = 1, 12 do
			local a = rnd(0, 2 * PI)
			local d = rnd(6, 14)
			local x, z = c.X + cos(a) * d, c.Z + sin(a) * d
			if libre(x, z, 4) and dentroDeLaCaverna(x, z) then
				racimoGigante(fRacimos, x, z, rnd(0.9, 1.25), true)
				break
			end
			if intento == 12 then
				table.insert(avisos, "sin sitio para el racimo gigante de la sala " .. i)
			end
		end
	end

	-- Vetas de amatista contra las paredes: rayos desde el centro de cada bola de cada sala. Junto a la pared el
	-- suelo ya se curva hacia arriba: se admite hasta 3 studs por encima del llano y la veta se apoya en su altura.
	local vetas = 0
	local MAX_VETAS = 24
	local origenes: { Vector3 } = {}
	for _, sala in pairs(ZonaMinasAmatista.SALAS) do
		for _, b in ipairs(sala) do
			table.insert(origenes, V3(b[1], Y, b[2]))
		end
	end
	table.sort(origenes, function(p: Vector3, q: Vector3): boolean
		return p.Z > q.Z or (p.Z == q.Z and p.X < q.X)
	end)
	for _, c in ipairs(origenes) do
		local s0 = sueloEn(c.X, c.Z)
		if not s0 or math.abs(s0 - Y) > 0.8 then
			continue -- (columna u otro obstaculo en el centro)
		end
		local n = 10
		for k = 1, n do
			if vetas >= MAX_VETAS then
				break
			end
			local a = (k - 1) * (2 * PI / n) + rnd(-0.2, 0.2)
			local dir = V3(cos(a), 0, sin(a))
			local d, punto, normal = paredDesde(c, dir, Y + 2.5)
			if d and punto and normal and d > 6 and math.abs(normal.Y) < 0.6 then
				local s = rnd(0.95, 1.2)
				local pos = V3(c.X, Y, c.Z) + dir * (d - 1.8 * s)
				local ySuelo = sueloEn(pos.X, pos.Z)
				if ySuelo and ySuelo >= Y - 0.8 and ySuelo <= Y + 3 and techoEn(pos.X, pos.Z) and libre(pos.X, pos.Z, 4.2 * s) then
					vetas += 1
					local base = V3(pos.X, ySuelo - 0.2, pos.Z)
					vetaAmatista(fFormaciones, "VetaAmatista_" .. vetas, CFrame.lookAt(base, V3(c.X, base.Y, c.Z)), s)
					ocupar(pos.X, pos.Z, 4.6 * s)
				end
			end
		end
	end
	-- Una veta al pie de cada columna
	local centro = ZonaMinasAmatista.CENTROS[2]
	for _, col in ipairs(COLUMNAS) do
		local hacia = V3(centro.X - col[1], 0, centro.Z - col[2])
		hacia = if hacia.Magnitude > 0.1 then hacia.Unit else V3(1, 0, 0)
		local pos = V3(col[1], Y, col[2]) + hacia * (col[3] + 2.6)
		if libre(pos.X, pos.Z, 3.2) and dentroDeLaCaverna(pos.X, pos.Z) then
			vetas += 1
			vetaAmatista(fFormaciones, "VetaAmatista_" .. vetas, CFrame.lookAt(pos, pos + hacia), 1.0)
			ocupar(pos.X, pos.Z, 3.6)
		end
	end

	-- Racimos medianos por el suelo (sin luz) y cristales colgando del techo
	local fCristales = carpeta(fDeco, "Cristales")
	local C = ZonaMinasAmatista.CAJA
	local colocados = 0
	for _ = 1, 160 do
		if colocados >= 18 then
			break
		end
		local x, z = rnd(C.x0 + 6, C.x1 - 6), rnd(C.z1 + 6, C.z0 - 6)
		if libre(x, z, 2.5) and dentroDeLaCaverna(x, z) then
			racimoGigante(fCristales, x, z, rnd(0.45, 0.7), colocados % 4 == 0)
			colocados += 1
		end
	end
	for _ = 1, 90 do
		local x, z = rnd(C.x0 + 4, C.x1 - 4), rnd(C.z1 + 4, C.z0 - 4)
		local s = sueloEn(x, z)
		local techo = if s and math.abs(s - Y) < 0.8 then techoEn(x, z) else nil
		if techo and techo > Y + 14 and techo < Y + 45 then
			cristalesTecho(fCristales, x, techo, z)
		end
	end
	-- Estalagmitas junto a las paredes
	local fRoca = carpeta(fDeco, "Espeleotemas")
	for _, c in ipairs(ZonaMinasAmatista.CENTROS) do
		for _ = 1, 5 do
			local a = rnd(0, 2 * PI)
			local dir = V3(cos(a), 0, sin(a))
			local d = paredDesde(c, dir, Y + 1.5)
			if d and d > 8 then
				local p = V3(c.X, Y, c.Z) + dir * (d - rnd(1.5, 3))
				if libre(p.X, p.Z, 2) and dentroDeLaCaverna(p.X, p.Z) then
					estalagmita(fRoca, p.X, p.Z, rnd(2.5, 5.5))
				end
			end
		end
	end
	-- Polvo de amatista flotando en cada sala
	local fPolvo = carpeta(fDeco, "PolvoAmatista")
	for _, c in ipairs(ZonaMinasAmatista.CENTROS) do
		local soporte = parte(fPolvo, "EmisorPolvo", V3(30, 1, 30), CF(c.X, Y + 6, c.Z), MAT.SmoothPlastic, Color3.new(1, 1, 1), { colision = false, transparencia = 1 })
		local e = Instance.new("ParticleEmitter")
		e.Rate = 6
		e.Lifetime = NumberRange.new(5, 8)
		e.Speed = NumberRange.new(0.2, 0.8)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = V3(0, 0.15, 0)
		e.LightEmission = 1
		e.Color = ColorSequence.new(COL.Lila, COL.Clara)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.12), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new(0.2)
		e.Parent = soporte
	end

	local guardianes, espiritus = 0, 0
	if op.enemigos ~= false then
		guardianes, espiritus = colocarEnemigos(fEnemigos, avisos)
	end

	-- Medida: superficie util de esta caverna frente a la de hierro (suelo con techo, rejilla de 4 studs)
	local area = areaSuelo(C.x0, C.x1, C.z1, C.z0, Y)
	local areaHierro = areaSuelo(-700, -584, -70, 70, 0)
	if agujeros > 0 then
		table.insert(avisos, string.format("ATENCION: %d puntos del suelo sin techo encima", agujeros))
	end
	f:SetAttribute("Area", area)
	return {
		zona = f,
		vetas = vetas,
		guardianes = guardianes,
		espiritus = espiritus,
		area = area,
		areaHierro = areaHierro,
		recrecidos = recrecidos,
		agujeros = agujeros,
		avisos = avisos,
	}
end

return ZonaMinasAmatista
