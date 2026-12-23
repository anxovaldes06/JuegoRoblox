--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v13 - PARTE 1 de 2 (ASCII limpio)
  No se ejecuta sola: ConstruirMapaMedieval_Completo la concatena con
  MapaParte2_ZonasYVegetacion y ejecuta ambas como un unico bloque.
  Crea Workspace.MapaMedieval. Todas las piezas Anchored = true.

  v13 (mundo ampliado):
    * Suelo de Terrain (hierba con decoracion) de 1760 x 1760 studs, superficie en y = 0.
    * Cordillera perimetral procedural (crestas, nieve, roca en pendientes, colinas al
      pie y rocas sueltas). Ya no hay montanas en el interior.
    * Rio con meandros excavado en el terreno (agua de Terrain, orillas en talud,
      desfiladero al sur) que nace en una cascada en la montana norte. Juncos,
      nenufares, pasaderas, tronco caido, embarcadero y peces (los anima el cliente
      con AmbienteRio).
    * Ciudad: plaza ampliada con Herreria, Mercader y Cazador a su alrededor, calles
      peatonales y parcelas vacias niveladas (Workspace.MapaMedieval.Parcelas).
    * Zonas de enemigos en las esquinas, pegadas a la cordillera: Lobos (NO),
      Golems + Cuarzo fusionados (NE), Goblins (SO), Bandidos (SE). Aranas al este.
      Minas de Carbon y Golems de Carbon al sur (HerramientasMapa.ZonaCarbon).
  La limpieza de objetos antiguos es NO destructiva: se mueven a
  ServerStorage.MapaAnterior_Backup.
============================================================================]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

-- ============================================================================
-- 0. LIMPIEZA AUTOMATICA (Mapa, Baseplate, Suministros residuales)
-- ============================================================================
-- 0a. Mover (NO destruir) NPC/zonas antiguas a ServerStorage.MapaAnterior_Backup
do
	local okBackup, errBackup = pcall(function()
		local backup = ServerStorage:FindFirstChild("MapaAnterior_Backup")
		if not backup then
			backup = Instance.new("Folder")
			backup.Name = "MapaAnterior_Backup"
			backup.Parent = ServerStorage
		end
		local NOMBRES_ANTIGUOS = {
			NPC_Herrero = true, NPC_Mercader = true, NPC_Cazador = true, NPC_Alquimista = true,
			PuestoMercader = true, CampamentoCazador = true, ZonaDeCaza = true,
			EnemigosMision = true,
		}
		local contador = 0
		for _, hijo in ipairs(Workspace:GetChildren()) do
			if NOMBRES_ANTIGUOS[hijo.Name] then
				if backup:FindFirstChild(hijo.Name) then
					contador = contador + 1
					hijo.Name = hijo.Name .. "_" .. os.time() .. "_" .. contador
				end
				hijo.Parent = backup
			end
		end
	end)
	if not okBackup then
		warn("[Mapa] seccion 0 (backup): " .. tostring(errBackup))
	end
end

-- 0b. Limpieza del mapa generado anteriormente
if Workspace:FindFirstChild("MapaMedieval") then
	Workspace.MapaMedieval:Destroy()
end
if Workspace:FindFirstChild("SuministrosMision") then
	Workspace.SuministrosMision:Destroy()
end
for _, o in ipairs(Workspace:GetDescendants()) do
	if o.Parent and (
		o:IsA("SpawnLocation")
		or (o.Name == "Baseplate" and o:IsA("BasePart"))
		or string.find(string.lower(o.Name), "suministro", 1, true)
	) then
		o:Destroy()
	end
end
for _, c in ipairs(Lighting:GetChildren()) do
	if string.sub(c.Name, 1, 3) == "MM_" then
		c:Destroy()
	end
end

-- ============================================================================
-- 1. UTILIDADES
-- ============================================================================
local PI, rad, sin, cos, sqrt, floor = math.pi, math.rad, math.sin, math.cos, math.sqrt, math.floor
local V3, CF = Vector3.new, CFrame.new
local rng = Random.new(7712)
local function rnd(a, b) return rng:NextNumber(a, b) end
local function rndI(a, b) return rng:NextInteger(a, b) end
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local function varia(c, d)
	d = d or 10
	local function k(v) return math.clamp(floor(v * 255 + rnd(-d, d)), 0, 255) end
	return Color3.fromRGB(k(c.R), k(c.G), k(c.B))
end

local MAT = Enum.Material
local COL = {
	Hierba = rgb(98, 158, 74), Arena = rgb(207, 182, 130), Agua = rgb(55, 150, 220),
	Roca = rgb(120, 120, 124), RocaOscura = rgb(88, 88, 94), RocaClara = rgb(150, 148, 142),
	Adoquin = rgb(125, 123, 118), AdoquinClaro = rgb(150, 146, 138),
	Pizarra = rgb(92, 96, 104), PizarraOscura = rgb(70, 74, 82),
	Madera = rgb(150, 106, 66), MaderaClara = rgb(176, 132, 86), MaderaOscura = rgb(72, 46, 28),
	Crema = rgb(238, 228, 200), Hierro = rgb(44, 44, 50), Acero = rgb(168, 176, 188),
	Dorado = rgb(220, 170, 60),
	LuzCalida = rgb(255, 196, 120), VentanaLuz = rgb(255, 168, 84), Fuego = rgb(255, 120, 30),
	Tierra = rgb(92, 74, 56), MuroCastillo = rgb(132, 130, 124), MuroClaro = rgb(146, 144, 138),
	Torre = rgb(122, 120, 116), TejadoTorre = rgb(150, 48, 40),
	Rojo = rgb(170, 36, 40), Azul = rgb(40, 70, 150), Verde = rgb(40, 110, 60),
	Tela = rgb(236, 236, 242), TelaSeda = rgb(214, 218, 228),
	Cuarzo = rgb(238, 206, 248), CuarzoBrillo = rgb(250, 230, 255),
	Savia = rgb(238, 162, 34), SaviaBrillo = rgb(255, 194, 62),
}
local PIEDRAS = {
	rgb(128, 126, 122), rgb(110, 108, 104), rgb(140, 132, 120), rgb(120, 110, 98),
	rgb(100, 98, 96), rgb(146, 140, 134), rgb(116, 104, 92),
}
local function colPiedra() return PIEDRAS[rndI(1, #PIEDRAS)] end
local VERDES = { rgb(70, 140, 60), rgb(55, 120, 50), rgb(95, 155, 65), rgb(80, 130, 45), rgb(110, 150, 70) }
local HOJAS = { rgb(56, 118, 52), rgb(44, 98, 44), rgb(72, 132, 56), rgb(62, 112, 46), rgb(48, 88, 52) }

local TIPOS_FLOR = {
	{ nombre = "Margarita",   color = rgb(248, 246, 236), centro = rgb(246, 205, 62),  forma = "disco",   tam = 0.52, alto = 0.62 },
	{ nombre = "Amapola",     color = rgb(212, 48, 56),   centro = rgb(45, 36, 30),    forma = "disco",   tam = 0.56, alto = 0.70 },
	{ nombre = "Aciano",      color = rgb(92, 132, 226),  centro = rgb(232, 228, 242), forma = "disco",   tam = 0.48, alto = 0.66 },
	{ nombre = "Girasol",     color = rgb(246, 190, 48),  centro = rgb(92, 62, 36),    forma = "disco",   tam = 0.72, alto = 1.05 },
	{ nombre = "Lavanda",     color = rgb(152, 118, 216), centro = nil,                forma = "espiga",  tam = 0.30, alto = 0.95 },
	{ nombre = "Campanilla",  color = rgb(106, 166, 236), centro = nil,                forma = "campana", tam = 0.34, alto = 0.80 },
	{ nombre = "Tulipan",     color = rgb(226, 96, 120),  centro = nil,                forma = "copa",    tam = 0.42, alto = 0.72 },
	{ nombre = "Nomeolvides", color = rgb(124, 172, 242), centro = rgb(250, 242, 186), forma = "racimo",  tam = 0.24, alto = 0.55 },
	{ nombre = "Dienteledon", color = rgb(252, 220, 64),  centro = rgb(180, 140, 40),  forma = "disco",   tam = 0.50, alto = 0.58 },
	{ nombre = "Lirio",       color = rgb(244, 240, 252), centro = rgb(240, 194, 70),  forma = "disco",   tam = 0.76, alto = 0.92 },
	{ nombre = "Verbena",     color = rgb(226, 116, 196), centro = rgb(250, 226, 180), forma = "racimo",  tam = 0.22, alto = 0.68 },
	{ nombre = "Azafran",     color = rgb(178, 116, 218), centro = rgb(238, 208, 92),  forma = "copa",    tam = 0.38, alto = 0.74 },
	{ nombre = "Cardo",       color = rgb(112, 84, 184),  centro = nil,                forma = "espiga",  tam = 0.34, alto = 1.10 },
	{ nombre = "Amarilis",    color = rgb(242, 108, 92),  centro = nil,                forma = "campana", tam = 0.38, alto = 0.86 },
}

-- ============================================================================
-- 1a. DISENO DEL MUNDO v13
-- Ejes: +X este, -Z norte. El suelo es Terrain con la superficie en y = 0.
-- ============================================================================
local MUNDO = {
	EXTENSION = 880, -- el terreno se genera en [-880, 880] (la cordillera tapa el borde)
	JUGABLE = 640, -- pie de la cordillera (superelipse de exponente 6: cuadrado con esquinas redondeadas)
	LIMITE = 700, -- muros invisibles
	VOXEL = 4,
}

local PLAZA = { x = -160, z = 0, radio = 34 }

-- Puestos alrededor de la plaza: el frente (+Z local) mira al centro de la plaza.
local function puestoEnPlaza(grados, distancia)
	local a = rad(grados)
	return {
		x = PLAZA.x + cos(a) * distancia,
		z = PLAZA.z + sin(a) * distancia,
		yaw = math.atan2(-cos(a), -sin(a)),
	}
end
local PUESTOS = {
	Herreria = puestoEnPlaza(225, 52), -- noroeste
	Mercader = puestoEnPlaza(315, 48), -- noreste
	Cazador = puestoEnPlaza(135, 54), -- suroeste
	Tablon = puestoEnPlaza(45, 46), -- sureste: tablon de anuncios y pozo
}

-- Zonas de enemigos en las esquinas, pegadas al pie de la cordillera
local ZONAS = {
	Bosque = { x = -500, z = -500, radio = 60 }, -- lobos y savia (NO)
	Golems = { x = 520, z = -520, radio = 58 }, -- golems y vetas de cuarzo (NE)
	Goblins = { x = -525, z = 525, radio = 52 }, -- campamento goblin (SO)
	Bandidos = { x = 525, z = 525, radio = 52 }, -- campamento bandido (SE)
	-- (2026-12-07) Bosque de aranas junto al Cementerio, al sur de su muro (antes en x = 562, z = 30). En un mapa
	-- ya construido lo traslada HerramientasMapa.ZonaCementerio (mismo centro).
	Tela = { x = 455, z = -262, radio = 52 }, -- bosque de aranas (E, al sur del Cementerio)
	-- (2026-12-07) Cementerio (modelo importado Cementerio_ZonaJefe, lo integra HerramientasMapa.ZonaCementerio):
	-- llano y sin vegetacion suelta.
	-- (2026-12-08) x1.5: recinto de 222 x 160 studs (x 334..556, z -180..-20)
	Cementerio = { x = 445, z = -100, radio = 112 },
	-- Minas de carbon y Golems de Carbon (S). La construye HerramientasMapa.ZonaCarbon (mismo centro).
	Carbon = { x = -100, z = 520, radio = 52 },
	-- Minas de Hierro (O): pie de la rampa que sube a la boca, en la cordillera oeste al final de la Calle Oeste.
	-- La cordillera ensanchada (pie en x = -548), las lomas del camino, la rampa, el rellano, el tunel y la
	-- caverna (Trols de las Cavernas y vetas de hierro) los esculpe HerramientasMapa.ZonaMinasHierro (despues
	-- de la vegetacion, que retira lo que quede enterrado). Aqui solo aparta arboledas y flores.
	MinasHierro = { x = -540, z = 24, radio = 22 },
}

-- Rio: polilinea de norte (cascada) a sur (desfiladero). Tramo recto en z -40..40 para el puente.
local RIO = {
	nivel = -1.5, -- superficie del agua
	semiancho = 14,
	orilla = 9, -- talud de la orilla
	profundidad = 7.5,
	puntos = {
		V3(60, 0, -640), V3(40, 0, -560), V3(85, 0, -470), V3(110, 0, -380), V3(80, 0, -290),
		V3(45, 0, -200), V3(60, 0, -110), V3(70, 0, -40), V3(70, 0, 40), V3(95, 0, 130),
		V3(130, 0, 220), V3(110, 0, 320), V3(70, 0, 410), V3(90, 0, 500), V3(120, 0, 590),
		V3(110, 0, 680), V3(110, 0, 900),
	},
	puente = V3(70, 0, 0),
}
-- Cascada: poza en el primer punto del rio; el agua cae desde un canal excavado en la montana
local CASCADA = { x = 60, zPoza = -640, zLabio = -672, yLabio = 45.5, ancho = 26 }

-- Calles peatonales de la ciudad (losas) y caminos de tierra hacia las zonas
local CALLES = {
	{ ax = PLAZA.x + PLAZA.radio, az = 0, bx = 46, bz = 0, ancho = 10, nombre = "CalleMayor" },
	{ ax = PLAZA.x - PLAZA.radio, az = 0, bx = -380, bz = 0, ancho = 10, nombre = "CalleOeste" },
	{ ax = PLAZA.x, az = -PLAZA.radio, bx = PLAZA.x, bz = -220, ancho = 10, nombre = "CalleNorte" },
	{ ax = PLAZA.x, az = PLAZA.radio, bx = PLAZA.x, bz = 220, ancho = 10, nombre = "CalleSur" },
	{ ax = -330, az = -120, bx = 8, bz = -120, ancho = 8, nombre = "TravesiaNorte" },
	{ ax = -330, az = 120, bx = 8, bz = 120, ancho = 8, nombre = "TravesiaSur" },
}
local CAMINOS = {
	{ ax = -160, az = -220, bx = -300, bz = -340 }, { ax = -300, az = -340, bx = -456, bz = -456 }, -- lobos
	{ ax = -160, az = 220, bx = -300, bz = 340 }, { ax = -300, az = 340, bx = -484, bz = 484 }, -- goblins
	{ ax = 94, az = 0, bx = 250, bz = 0 }, -- desde el puente
	{ ax = 250, az = 0, bx = 340, bz = -210 }, { ax = 340, az = -210, bx = 478, bz = -478 }, -- golems
	{ ax = 250, az = 0, bx = 340, bz = 210 }, { ax = 340, az = 210, bx = 484, bz = 484 }, -- bandidos
	-- (2026-12-08) Cementerio (x1.5): ramal del camino de los golems hasta el porton, y desvio del mismo camino al
	-- bosque de aranas, al sur del recinto (= HerramientasMapa.ZonaCementerio.CAMINOS)
	{ ax = 291, az = -95, bx = 331, bz = -100 }, -- cementerio
	{ ax = 338, az = -205, bx = 412, bz = -250 }, -- aranas
	{ ax = -160, az = -220, bx = -60, bz = -420 }, { ax = -60, az = -420, bx = 2, bz = -598 }, -- mirador cascada
	{ ax = -160, az = 220, bx = -130, bz = 400 }, { ax = -130, az = 400, bx = -108, bz = 466 }, -- minas de carbon (= ZonaCarbon.CAMINO)
	-- (Minas de Hierro: su camino NO va aqui. Sube y baja por lomas y por una rampa en la ladera, asi que lo
	-- pinta HerramientasMapa.ZonaMinasHierro sobre su propio relieve; un camino plano de piezas quedaria
	-- enterrado o flotando.)
}
for _, c in ipairs(CAMINOS) do
	c.ancho = 8
	c.rural = true
end

local SEGMENTOS_CAMINO = {}
for _, s in ipairs(CALLES) do table.insert(SEGMENTOS_CAMINO, s) end
for _, s in ipairs(CAMINOS) do table.insert(SEGMENTOS_CAMINO, s) end

local function carpeta(padre, nombre)
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

local function suaveEntre(e0, e1, x)
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- "Radio" de superelipse: cuadrado con esquinas redondeadas (forma de la cordillera)
local function radioMundo(x, z)
	local ax, az = math.abs(x), math.abs(z)
	return (ax ^ 6 + az ^ 6) ^ (1 / 6)
end

-- Desplazamiento temporal: las zonas antiguas se construyen en sus coordenadas originales y luego
-- se trasladan; durante la construccion libre()/ocupar() trabajan ya en coordenadas finales.
local DESPLAZ = { x = 0, z = 0 }

local OCUP = {}
local function ocupar(x, z, r) OCUP[#OCUP + 1] = { x + DESPLAZ.x, z + DESPLAZ.z, r } end

local function distSeg(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local l2 = dx * dx + dz * dz
	local t = 0
	if l2 > 0 then
		t = ((px - ax) * dx + (pz - az) * dz) / l2
		t = math.clamp(t, 0, 1)
	end
	local cx, cz = ax + dx * t, az + dz * t
	local ex, ez = px - cx, pz - cz
	return sqrt(ex * ex + ez * ez), t
end

-- Distancia horizontal al eje del rio y coordenada Z del punto mas cercano
local function distRio(x, z)
	local mejor, zMejor = math.huge, z
	local P = RIO.puntos
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		local d, t = distSeg(x, z, a.X, a.Z, b.X, b.Z)
		if d < mejor then
			mejor = d
			zMejor = a.Z + (b.Z - a.Z) * t
		end
	end
	return mejor, zMejor
end

-- Semiancho del agua: mas estrecho junto al puente, mas ancho en la poza de la cascada
local function semiRio(x, z, zCerca)
	if math.abs(zCerca - RIO.puente.Z) < 42 then
		return 10.5
	end
	if zCerca < CASCADA.zPoza + 30 then
		return 20
	end
	return RIO.semiancho + 3 * math.noise(x / 90, z / 90, 3.3)
end

local MARGEN_RIO = RIO.semiancho + 3 + RIO.orilla

local function libre(x, z, m, ignorarSeg)
	m = m or 0
	x, z = x + DESPLAZ.x, z + DESPLAZ.z
	if radioMundo(x, z) > MUNDO.JUGABLE - 8 - m then return false end
	if distRio(x, z) < MARGEN_RIO + 2 + m then return false end
	local dxp, dzp = x - PLAZA.x, z - PLAZA.z
	if dxp * dxp + dzp * dzp < (PLAZA.radio + 3 + m) * (PLAZA.radio + 3 + m) then return false end
	for _, s in ipairs(SEGMENTOS_CAMINO) do
		if s ~= ignorarSeg and distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 2.0 + m then
			return false
		end
	end
	for _, o in ipairs(OCUP) do
		local dx, dz = x - o[1], z - o[2]
		local r = o[3] + m
		if dx * dx + dz * dz < r * r then return false end
	end
	return true
end

local function parte(padre, nombre, tam, pos, mat, color, extra)
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra and extra.Shape then p.Shape = extra.Shape end
	p.Size = tam
	if typeof(pos) == "CFrame" then p.CFrame = pos else p.Position = pos end
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then p[k] = v end
		end
	end
	p.Parent = padre
	return p
end

local function cilindroCF(padre, nombre, cf, radio, alto, mat, color, extra)
	local e = { Shape = Enum.PartType.Cylinder }
	if extra then for k, v in pairs(extra) do e[k] = v end end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end
local function cilindro(padre, nombre, centro, radio, alto, mat, color, extra)
	return cilindroCF(padre, nombre, CF(centro), radio, alto, mat, color, extra)
end
local function esfera(padre, nombre, centro, diam, mat, color, extra)
	local e = { Shape = Enum.PartType.Ball }
	if extra then for k, v in pairs(extra) do e[k] = v end end
	return parte(padre, nombre, V3(diam, diam, diam), CF(centro), mat, color, e)
end

local function segmento(padre, nombre, a, b, sx, sy, mat, color, extra, solape, base)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude + (solape or 0)
	local cf = CFrame.lookAt(mid, b)
	if base then cf = base * cf end
	return parte(padre, nombre, V3(sx, sy, len), cf, mat, color, extra)
end

local function anillo(padre, nombre, centro, radio, n, alto, grosor, mat, color, extra)
	local largo = 2 * radio * math.tan(PI / n) + 0.08
	for i = 1, n do
		local a = (i / n) * 2 * PI
		local pos = V3(centro.X + cos(a) * radio, centro.Y, centro.Z + sin(a) * radio)
		parte(padre, nombre .. i, V3(largo, alto, grosor),
			CFrame.lookAt(pos, V3(centro.X, pos.Y, centro.Z)), mat, color, extra)
	end
end

local function luz(padre, color, brillo, rango)
	local l = Instance.new("PointLight")
	l.Name = "Luz"
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = padre
	return l
end
local function fuego(padre, tam, calor)
	local f = Instance.new("Fire")
	f.Name = "Fuego"
	f.Size = tam
	f.Heat = calor
	f.Color = rgb(255, 150, 40)
	f.SecondaryColor = rgb(200, 40, 20)
	f.Parent = padre
	return f
end

local function soldar(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
	return w
end

-- ============================================================================
-- 1b. HELPERS NUEVOS v11 (cuna, atajos locales, cadenas, barriles, cajas,
--     hogueras, arco, carcaj, calaveras)
-- ============================================================================
local function mezcla(a, b)
	local r = {}
	if a then for k, v in pairs(a) do r[k] = v end end
	if b then for k, v in pairs(b) do r[k] = v end end
	return r
end

local function oscurecer(c, f)
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

-- WedgePart con las mismas propiedades que `parte`
local function cuna(padre, nombre, tam, pos, mat, color, extra)
	local p = Instance.new("WedgePart")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = tam
	if typeof(pos) == "CFrame" then p.CFrame = pos else p.Position = pos end
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then p[k] = v end
		end
	end
	p.Parent = padre
	return p
end

-- Cilindro entre dos puntos (a, b) con radio dado
local function barraRedonda(padre, nombre, a, b, radio, mat, color, extra, base)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt(mid, b) * CFrame.Angles(rad(90), 0, 0)
	if base then cf = base * cf end
	return cilindroCF(padre, nombre, cf, radio, len, mat, color, extra)
end

-- Fabrica de atajos: todo se construye en el marco local `base`.
--   A.p(nombre, tam, cfLocal, mat, col, extra)      caja
--   A.w(nombre, tam, cfLocal, mat, col, extra)      cuna (WedgePart)
--   A.c(nombre, cfLocal, radio, alto, mat, col, ex) cilindro (eje = Y del cf)
--   A.e(nombre, cfLocal, diam, mat, col, ex)        esfera
--   A.s(nombre, a, b, sx, sy, mat, col, ex)         barra rectangular entre puntos locales
--   A.r(nombre, a, b, radio, mat, col, ex)          barra redonda entre puntos locales
local function atajos(padre, base, def)
	local A = {}
	function A.p(nombre, tam, cf, mat, col, ex)
		return parte(padre, nombre, tam, base * cf, mat, col, mezcla(def, ex))
	end
	function A.w(nombre, tam, cf, mat, col, ex)
		return cuna(padre, nombre, tam, base * cf, mat, col, mezcla(def, ex))
	end
	function A.c(nombre, cf, radio, alto, mat, col, ex)
		return cilindroCF(padre, nombre, base * cf, radio, alto, mat, col, mezcla(def, ex))
	end
	function A.e(nombre, cf, diam, mat, col, ex)
		return parte(padre, nombre, V3(diam, diam, diam), base * cf, mat, col,
			mezcla(mezcla(def, ex), { Shape = Enum.PartType.Ball }))
	end
	function A.s(nombre, a, b, sx, sy, mat, col, ex)
		return segmento(padre, nombre, a, b, sx, sy, mat, col, mezcla(def, ex), 0.05, base)
	end
	function A.r(nombre, a, b, radio, mat, col, ex)
		return barraRedonda(padre, nombre, a, b, radio, mat, col, mezcla(def, ex), base)
	end
	return A
end

-- Cadena de eslabones (curva con caida) entre dos puntos locales
local function cadenaColgante(A, a, b, caida, n, grosor, mat, col)
	local prev = a
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t) - V3(0, caida * 4 * t * (1 - t), 0)
		if (p - prev).Magnitude > 0.02 then
			local sx, sy = grosor * 3, grosor
			if i % 2 == 0 then sx, sy = grosor, grosor * 3 end
			A.s("Eslabon", prev, p, sx, sy, mat, col)
		end
		prev = p
	end
end

-- Anillo plano en el plano XY local (escudos, ruedas)
local function anilloXY(A, nombre, cf, radio, n, grosor, prof, mat, col, extra)
	local largo = 2 * radio * math.tan(PI / n) + 0.06
	for i = 1, n do
		local a = (i / n) * 2 * PI
		A.p(nombre, V3(largo, grosor, prof),
			cf * CF(cos(a) * radio, sin(a) * radio, 0) * CFrame.Angles(0, 0, a + PI / 2), mat, col, extra)
	end
end

-- Farol colgante con cadena, estructura metalica y luz calida
local function farolColgante(A, x, z, yTop, largo, colLuz)
	cadenaColgante(A, V3(x, yTop, z), V3(x, yTop - largo, z), 0, math.max(2, floor(largo / 0.32)), 0.06, MAT.Metal, COL.Hierro)
	local y = yTop - largo
	A.c("FarolAnilla", CF(x, y + 0.05, z), 0.2, 0.08, MAT.Metal, COL.Hierro)
	A.p("FarolTapa", V3(0.85, 0.14, 0.85), CF(x, y - 0.1, z), MAT.Metal, COL.Hierro)
	A.p("FarolTecho", V3(0.55, 0.14, 0.55), CF(x, y + 0.02, z), MAT.Metal, COL.Hierro)
	local nuc = A.p("FarolCristal", V3(0.58, 0.76, 0.58), CF(x, y - 0.55, z), MAT.Neon, COL.LuzCalida,
		{ Transparency = 0.2, CanCollide = false })
	for _, sx in ipairs({ -0.36, 0.36 }) do
		for _, sz in ipairs({ -0.36, 0.36 }) do
			A.p("FarolBarra", V3(0.07, 0.86, 0.07), CF(x + sx, y - 0.55, z + sz), MAT.Metal, COL.Hierro)
		end
	end
	A.p("FarolBase", V3(0.85, 0.12, 0.85), CF(x, y - 1.0, z), MAT.Metal, COL.Hierro)
	A.e("FarolRemate", CF(x, y - 1.14, z), 0.2, MAT.Metal, COL.Hierro)
	luz(nuc, colLuz or rgb(255, 178, 96), 1.6, 20)
end

-- Barril con aros metalicos. o.agua / o.herramientas / o.col
local function barrilD(A, x, y, z, r, h, o)
	o = o or {}
	local cm = o.col or COL.Madera
	local cf = CF(x, y, z)
	A.c("BarrilBajo", cf * CF(0, h * 0.14, 0), r * 0.96, h * 0.28, MAT.WoodPlanks, cm)
	A.c("BarrilMedio", cf * CF(0, h * 0.5, 0), r * 1.08, h * 0.48, MAT.WoodPlanks, oscurecer(cm, 1.06))
	A.c("BarrilAlto", cf * CF(0, h * 0.86, 0), r * 0.96, h * 0.28, MAT.WoodPlanks, cm)
	for _, d in ipairs({ { 0.1, 0.99 }, { 0.3, 1.09 }, { 0.7, 1.09 }, { 0.9, 0.99 } }) do
		A.c("BarrilAro", cf * CF(0, h * d[1], 0), r * d[2] + 0.035, 0.09, MAT.Metal, COL.Hierro)
	end
	A.c("BarrilTapa", cf * CF(0, h, 0), r * 0.93, 0.06, MAT.Wood, oscurecer(cm, 0.7))
	if o.agua then
		A.c("AguaTemple", cf * CF(0, h + 0.05, 0), r * 0.82, 0.07, MAT.Glass, COL.Agua, { Transparency = 0.25, CanCollide = false })
		A.c("BarrilBorde", cf * CF(0, h + 0.02, 0), r * 0.95, 0.07, MAT.Metal, COL.Hierro, { CanCollide = false })
	end
	if o.herramientas then
		for i = 1, 5 do
			local a = (i / 5) * 2 * PI
			local p0 = V3(x + cos(a) * r * 0.4, y + h - 0.2, z + sin(a) * r * 0.4)
			local p1 = V3(x + cos(a) * r * 0.9, y + h + 1.1 + (i % 3) * 0.3, z + sin(a) * r * 0.9)
			if i % 2 == 0 then
				A.s("BarrilMangoHerr", p0, p1, 0.1, 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
				A.p("BarrilCabezaHerr", V3(0.5, 0.2, 0.2), CF(p1) * CFrame.Angles(0, -a, rad(10)), MAT.Metal, COL.Hierro, { CanCollide = false })
			else
				A.s("BarrilVarilla", p0, p1, 0.07, 0.07, MAT.Metal, COL.Acero, { CanCollide = false })
			end
		end
	end
end

-- Caja de suministros con marco y diagonal
local function cajaD(A, cf, ancho, alto, prof, col)
	A.p("Caja", V3(ancho, alto, prof), cf, MAT.WoodPlanks, col)
	local hx, hz = ancho / 2, prof / 2
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			A.p("CajaEsquina", V3(0.14, alto + 0.04, 0.14), cf * CF(sx * hx, 0, sz * hz), MAT.Wood, COL.MaderaOscura)
		end
	end
	for _, sz in ipairs({ -1, 1 }) do
		A.p("CajaTravesano", V3(ancho + 0.04, 0.12, 0.06), cf * CF(0, alto * 0.32, sz * (hz + 0.01)), MAT.Wood, COL.MaderaOscura)
		A.p("CajaTravesano", V3(ancho + 0.04, 0.12, 0.06), cf * CF(0, -alto * 0.32, sz * (hz + 0.01)), MAT.Wood, COL.MaderaOscura)
		A.p("CajaDiagonal", V3(0.1, math.sqrt(ancho * ancho + alto * alto) * 0.78, 0.05),
			cf * CF(0, 0, sz * (hz + 0.02)) * CFrame.Angles(0, 0, math.atan2(ancho, alto)), MAT.Wood, oscurecer(col, 0.8))
	end
end

-- Saco atado (esfera achatada + atadura)
local function sacoD(A, x, y, z, s, col, rot)
	local cf = CF(x, y, z) * CFrame.Angles(0, rot or 0, 0)
	A.p("SacoCuerpo", V3(1.0 * s, 1.05 * s, 0.85 * s), cf * CF(0, 0.5 * s, 0), MAT.Fabric, col, { Shape = Enum.PartType.Ball })
	A.p("SacoPanza", V3(0.9 * s, 0.6 * s, 0.8 * s), cf * CF(0.04 * s, 0.28 * s, 0.05 * s), MAT.Fabric, oscurecer(col, 0.94), { Shape = Enum.PartType.Ball })
	A.c("SacoCuello", cf * CF(0, 0.98 * s, 0), 0.2 * s, 0.22 * s, MAT.Fabric, oscurecer(col, 0.85))
	A.c("SacoAtadura", cf * CF(0, 0.92 * s, 0), 0.24 * s, 0.07 * s, MAT.Fabric, rgb(150, 118, 70))
	A.p("SacoPunta", V3(0.42 * s, 0.3 * s, 0.4 * s), cf * CF(0, 1.2 * s, 0) * CFrame.Angles(0.25, 0.4, 0.2), MAT.Fabric, col)
end

-- Roca irregular (caja rotada + esfera)
local function rocaD(A, x, z, s, y0)
	y0 = y0 or 0
	local g = rnd(96, 134)
	local col = rgb(g, g - 3, g - 8)
	A.p("RocaDeco", V3(1.6 * s, 1.1 * s, 1.4 * s),
		CF(x, y0 + 0.4 * s, z) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)), MAT.Rock, col)
	A.p("RocaDeco", V3(1.0 * s, 0.8 * s, 1.0 * s),
		CF(x + rnd(-0.6, 0.6) * s, y0 + 0.65 * s, z + rnd(-0.6, 0.6) * s) * CFrame.Angles(rnd(-0.5, 0.5), rnd(0, PI), rnd(-0.5, 0.5)),
		MAT.Slate, oscurecer(col, 0.9))
end

-- Hoguera con piedras, troncos radiales, brasas, Fire y PointLight
local function hogueraD(padre, base, x, z, rp, nTroncos, fuegoTam, conHumo)
	local A = atajos(padre, base)
	A.c("CenizaHoguera", CF(x, 0.08, z), rp * 0.85, 0.16, MAT.Slate, rgb(38, 34, 34), { CanCollide = false })
	local nP = math.max(8, floor(rp * 5.5))
	for i = 1, nP do
		local a = (i / nP) * 2 * PI + rnd(-0.08, 0.08)
		local s = rnd(0.5, 0.8)
		A.p("PiedraHoguera", V3(s, s * 0.7, s * 0.9),
			CF(x + cos(a) * rp, s * 0.3, z + sin(a) * rp) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
			MAT.Rock, varia(COL.Roca, 12))
	end
	for i = 1, nTroncos do
		local a = (i / nTroncos) * 2 * PI + rnd(-0.12, 0.12)
		local pOut = V3(x + cos(a) * rp * 0.9, 0.3, z + sin(a) * rp * 0.9)
		local pIn = V3(x + cos(a) * rp * 0.18, 0.78, z + sin(a) * rp * 0.18)
		A.r("TroncoHoguera", pOut, pIn, 0.17, MAT.Wood, varia(COL.MaderaOscura, 10), { CanCollide = false })
		A.c("TroncoCorte", CF(pOut.X, pOut.Y, pOut.Z) * CFrame.Angles(rad(90), -a, 0), 0.14, 0.04, MAT.Wood, COL.MaderaClara, { CanCollide = false })
	end
	local brasas = A.c("BrasasHoguera", CF(x, 0.3, z), rp * 0.5, 0.12, MAT.Neon, COL.Fuego, { CanCollide = false })
	for i = 1, 6 do
		local a = rnd(0, 2 * PI)
		local d = rnd(0.1, rp * 0.45)
		A.p("AscuaHoguera", V3(0.2, 0.14, 0.2), CF(x + cos(a) * d, 0.34, z + sin(a) * d) * CFrame.Angles(0, a, 0),
			MAT.Neon, (i % 2 == 0) and rgb(255, 170, 40) or rgb(255, 90, 30), { CanCollide = false })
	end
	fuego(brasas, fuegoTam or 5, 9)
	luz(brasas, rgb(255, 150, 60), 2.0, 26)
	if conHumo then
		local hm = Instance.new("Smoke")
		hm.Size = 3
		hm.Opacity = 0.25
		hm.RiseVelocity = 3
		hm.Color = rgb(150, 150, 150)
		hm.Parent = brasas
	end
	return brasas
end

-- Flecha detallada: punta (tip) y cola (nock) en coordenadas locales de A
local function flechaD(A, punta, cola, colPluma)
	local dir = (cola - punta).Unit
	A.r("FlechaAsta", punta, cola, 0.035, MAT.Wood, rgb(176, 140, 92), { CanCollide = false })
	A.s("FlechaPunta", punta - dir * 0.06, punta + dir * 0.26, 0.09, 0.09, MAT.Metal, COL.Acero, { CanCollide = false })
	local p0, p1 = cola - dir * 0.46, cola - dir * 0.04
	A.s("FlechaPluma", p0, p1, 0.22, 0.02, MAT.Fabric, colPluma, { CanCollide = false })
	A.s("FlechaPluma", p0, p1, 0.02, 0.22, MAT.Fabric, colPluma, { CanCollide = false })
end

-- Arco recurvo: cf con Y arriba, empunadura en el origen, cuerda hacia +Z
local function crearArcoD(padre, cf, esc)
	local A = atajos(padre, cf, { CanCollide = false })
	local s = esc or 1
	local mad = rgb(112, 70, 38)
	local madClara = rgb(148, 98, 54)
	A.c("ArcoEmpunadura", CF(0, 0, 0), 0.13 * s, 0.95 * s, MAT.Leather, rgb(66, 42, 26))
	for _, dy in ipairs({ -0.3, 0, 0.3 }) do
		A.c("ArcoEnvoltura", CF(0, dy * s, 0), 0.15 * s, 0.07 * s, MAT.Leather, rgb(36, 24, 16))
	end
	A.p("ArcoRepisa", V3(0.2 * s, 0.14 * s, 0.34 * s), CF(0, 0.5 * s, -0.12 * s), MAT.Wood, mad)
	local pts = {
		V3(0, 0.5, 0.00), V3(0, 1.05, 0.12), V3(0, 1.65, 0.28),
		V3(0, 2.2, 0.34), V3(0, 2.62, 0.2),
	}
	for _, lado in ipairs({ 1, -1 }) do
		for i = 1, #pts - 1 do
			local a = V3(0, pts[i].Y * lado, pts[i].Z) * s
			local b = V3(0, pts[i + 1].Y * lado, pts[i + 1].Z) * s
			local g = 0.15 - i * 0.012
			A.s("ArcoBrazo", a, b, 0.11 * s, g * s, MAT.Wood, (i % 2 == 0) and madClara or mad)
		end
		local punta = V3(0, pts[#pts].Y * lado, pts[#pts].Z) * s
		A.e("ArcoPuntera", CF(punta), 0.13 * s, MAT.Metal, COL.Dorado)
	end
	local tTop = V3(0, pts[#pts].Y, pts[#pts].Z) * s
	local tBot = V3(0, -pts[#pts].Y, pts[#pts].Z) * s
	A.s("ArcoCuerda", tTop, tBot, 0.025 * s, 0.025 * s, MAT.Fabric, rgb(226, 214, 184))
	A.c("ArcoCuerdaNudo", CF(0, 0.05 * s, 0.34 * s) * CFrame.Angles(0, 0, 0), 0.04 * s, 0.4 * s, MAT.Fabric, rgb(110, 84, 54))
	return A
end

-- Carcaj: cf con Y arriba. n flechas asomando por la boca
local function crearCarcajD(padre, cf, n)
	local A = atajos(padre, cf, { CanCollide = false })
	A.c("CarcajCuerpo", CF(0, 0, 0), 0.34, 1.5, MAT.Leather, rgb(96, 62, 34))
	A.c("CarcajBoca", CF(0, 0.72, 0), 0.39, 0.14, MAT.Leather, rgb(60, 38, 22))
	A.c("CarcajBanda", CF(0, 0.12, 0), 0.355, 0.09, MAT.Leather, rgb(60, 38, 22))
	A.c("CarcajBase", CF(0, -0.74, 0), 0.37, 0.1, MAT.Leather, rgb(60, 38, 22))
	A.e("CarcajRemache", CF(0, 0.5, -0.36), 0.1, MAT.Metal, COL.Dorado)
	local cols = { rgb(190, 40, 40), rgb(238, 232, 214), rgb(40, 90, 56) }
	for i = 1, n or 6 do
		local a = (i / (n or 6)) * 2 * PI
		local dx, dz = cos(a) * 0.16, sin(a) * 0.16
		flechaD(A, V3(dx, 0.2, dz), V3(dx * 1.7, 1.6 + (i % 3) * 0.14, dz * 1.7), cols[(i % 3) + 1])
	end
	return A
end

-- ============================================================================
-- 1c. CALAVERAS
-- ============================================================================
local function crearCalavera(padre, cf, escala, opts)
	opts = opts or {}
	local s = escala or 1
	local m = Instance.new("Model")
	m.Name = "Calavera"
	m.Parent = padre
	local A = atajos(m, cf, { CanCollide = false })
	local mt = opts.mat or MAT.SmoothPlastic
	local hueso = varia(rgb(226, 218, 196), 7)
	local hueso2 = varia(rgb(212, 202, 178), 7)
	local diente = rgb(238, 232, 214)
	local sombra = rgb(20, 16, 14)
	local function Z(x, y, z) return V3(x * s, y * s, z * s) end
	local BALL = { Shape = Enum.PartType.Ball }

	A.p("Craneo", Z(1.0, 0.92, 1.12), CF(), mt, hueso, BALL)
	A.p("CraneoTrasero", Z(0.8, 0.7, 0.7), CF(Z(0, -0.05, 0.3)), mt, hueso2, BALL)
	A.p("Frente", Z(0.62, 0.22, 0.3), CF(Z(0, 0.2, -0.4)), mt, hueso, BALL)
	for _, sx in ipairs({ -1, 1 }) do
		local n = sx < 0 and "I" or "D"
		A.p("ArcoCeja" .. n, Z(0.3, 0.1, 0.2), CF(Z(sx * 0.2, 0.1, -0.5)) * CFrame.Angles(0, 0, rad(-sx * 12)), mt, hueso2)
		A.p("CuencaOjo" .. n, Z(0.3, 0.32, 0.22), CF(Z(sx * 0.2, -0.02, -0.5)), MAT.SmoothPlastic, sombra, BALL)
		A.p("Pomulo" .. n, Z(0.26, 0.2, 0.22), CF(Z(sx * 0.3, -0.22, -0.4)), mt, hueso, BALL)
		A.p("Sien" .. n, Z(0.12, 0.3, 0.4), CF(Z(sx * 0.46, 0.0, -0.1)), mt, hueso2)
		-- cavidad nasal triangular (dos cunas simetricas)
		A.w("CavidadNasal" .. n, Z(0.1, 0.2, 0.07), CF(Z(-sx * 0.04, -0.2, -0.54)) * CFrame.Angles(0, rad(sx * 90), 0),
			MAT.SmoothPlastic, sombra)
	end
	A.p("Maxilar", Z(0.5, 0.16, 0.3), CF(Z(0, -0.34, -0.38)), mt, hueso2)
	for i = -2, 3 do
		A.p("DienteSup", Z(0.07, 0.1, 0.06), CF(Z((i - 0.5) * 0.085, -0.43, -0.52)), mt, diente)
	end
	local abre = opts.boca or 1
	local dy = -0.05 * abre
	A.p("Mandibula", Z(0.46, 0.12, 0.34), CF(Z(0, -0.62 + dy, -0.36)), mt, hueso2)
	for _, sx in ipairs({ -1, 1 }) do
		A.p("RamaMandibula", Z(0.08, 0.3, 0.1), CF(Z(sx * 0.24, -0.45 + dy * 0.6, -0.24)), mt, hueso2)
	end
	for i = -2, 3 do
		A.p("DienteInf", Z(0.07, 0.08, 0.06), CF(Z((i - 0.5) * 0.08, -0.52 + dy, -0.5)), mt, diente)
	end
	A.p("Grieta", Z(0.025, 0.3, 0.03), CF(Z(0.12, 0.3, -0.44)) * CFrame.Angles(0.3, 0, rad(24)), mt, oscurecer(hueso, 0.45))
	A.p("Grieta", Z(0.025, 0.2, 0.03), CF(Z(0.2, 0.22, -0.46)) * CFrame.Angles(0.3, 0, rad(-40)), mt, oscurecer(hueso, 0.45))
	A.p("Grieta", Z(0.025, 0.28, 0.03), CF(Z(-0.24, 0.32, -0.3)) * CFrame.Angles(0.8, 0, rad(-18)), mt, oscurecer(hueso, 0.45))
	if opts.cuernos then
		for _, sx in ipairs({ -1, 1 }) do
			A.r("Cuerno", Z(sx * 0.4, 0.3, -0.05), Z(sx * 0.72, 0.58, -0.1), 0.07 * s, mt, hueso2)
			A.r("Cuerno", Z(sx * 0.72, 0.58, -0.1), Z(sx * 0.86, 0.98, -0.02), 0.05 * s, mt, hueso2)
		end
	end
	if opts.astillas then
		for i = 1, 3 do
			A.w("Astilla", Z(0.06, 0.16, 0.1), CF(Z(-0.2 + i * 0.16, 0.46, -0.1)) * CFrame.Angles(0, 0, rad(rnd(-20, 20))), mt, hueso)
		end
	end
	return m
end

local function colocarCalaveras(padre, lista)
	for _, d in ipairs(lista) do
		local x, z = d.x, d.z
		local ok = true
		if d.verificar then
			ok = false
			for intento = 0, 6 do
				local px = x + (intento == 0 and 0 or rnd(-3, 3))
				local pz = z + (intento == 0 and 0 or rnd(-3, 3))
				if libre(px, pz, 1.0) then
					x, z, ok = px, pz, true
					break
				end
			end
		end
		if ok then
			local s = d.escala or 1
			local f = CF(x, d.y or 0, z) * CFrame.Angles(0, d.yaw or rnd(0, 2 * PI), 0)
			local tipo = d.tipo or "suelo"
			local A = atajos(padre, f, { CanCollide = false })
			if tipo == "estaca" then
				local alto = d.alto or 3.4
				A.c("EstacaCalavera", CF(0, alto / 2, 0), 0.13 * s, alto, MAT.Wood, COL.MaderaOscura, { CanCollide = true })
				A.p("TravesanoCalavera", V3(0.9 * s, 0.09, 0.09), CF(0, alto * 0.6, -0.04) * CFrame.Angles(0, 0, rad(8)), MAT.Wood, COL.MaderaOscura)
				A.c("CuerdaCalavera", CF(0, alto * 0.6, 0), 0.15 * s, 0.07, MAT.Fabric, rgb(150, 120, 74))
				crearCalavera(padre, f * CF(0, alto + 0.4 * s, 0) * CFrame.Angles(rad(rnd(-10, 10)), 0, rad(rnd(-8, 8))), s,
					{ cuernos = d.cuernos, astillas = d.astillas })
			else
				local yc = 0.62 * s
				if tipo == "huesos" then
					for _, ang in ipairs({ rad(35), rad(-35) }) do
						local a0 = V3(-0.95 * s * cos(ang), 0.1 * s, -0.95 * s * sin(ang))
						local a1 = V3(0.95 * s * cos(ang), 0.1 * s, 0.95 * s * sin(ang))
						A.r("Hueso", a0, a1, 0.07 * s, MAT.SmoothPlastic, rgb(222, 214, 192))
						A.e("HuesoNudo", CF(a0), 0.19 * s, MAT.SmoothPlastic, rgb(222, 214, 192))
						A.e("HuesoNudo", CF(a1), 0.19 * s, MAT.SmoothPlastic, rgb(222, 214, 192))
					end
					yc = 0.8 * s
				end
				crearCalavera(padre, f * CF(0, yc, 0) * CFrame.Angles(rad(rnd(-18, -6)), 0, rad(rnd(-10, 10))), s,
					{ cuernos = d.cuernos, astillas = d.astillas })
			end
			ocupar(x, z, 1.2 * s)
		end
	end
end

-- ============================================================================
-- 1d. NPC GENERICO (construirNPC)
--  Contrato: Model en Workspace, todo Anchored, HumanoidRootPart (PrimaryPart,
--  transparente) y Torso con ProximityPrompt. Sin Humanoid. La cara mira a -Z.
-- ============================================================================
local function etiquetaNPC(hrp, nombreGui, texto)
	local bb = Instance.new("BillboardGui")
	bb.Name = nombreGui
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(170, 42)
	bb.StudsOffset = V3(0, 3.6, 0)
	bb.MaxDistance = 60
	bb.Parent = hrp
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = texto
	lbl.TextColor3 = COL.Dorado
	lbl.TextScaled = true
	lbl.TextStrokeColor3 = rgb(18, 12, 8)
	lbl.TextStrokeTransparency = 0.45
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 6)
	margen.PaddingRight = UDim.new(0, 6)
	margen.PaddingTop = UDim.new(0, 2)
	margen.PaddingBottom = UDim.new(0, 2)
	margen.Parent = lbl
end

-- Rotulo grabado sobre una pieza (SurfaceGui en las dos caras). El texto se ajusta al tablero con
-- margen interno, un tamano minimo/maximo y un contorno oscuro: se lee de cerca y de lejos y no se
-- recorta contra el borde de la madera.
local function rotular(parte, nombreGui, texto, colorTexto, textoOtraCara, colorContorno)
	local contorno = colorContorno or rgb(20, 12, 6)
	for _, cara in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
		local sg = Instance.new("SurfaceGui")
		sg.Name = nombreGui
		sg.Face = cara
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 50
		sg.LightInfluence = 0.3
		sg.Parent = parte
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = if cara == Enum.NormalId.Back or not textoOtraCara then texto else textoOtraCara
		lbl.TextColor3 = colorTexto
		lbl.TextScaled = true
		lbl.TextWrapped = true
		lbl.TextStrokeColor3 = contorno
		lbl.TextStrokeTransparency = 0.55
		lbl.Parent = sg
		local margen = Instance.new("UIPadding")
		margen.PaddingLeft = UDim.new(0.06, 0)
		margen.PaddingRight = UDim.new(0.06, 0)
		margen.PaddingTop = UDim.new(0.08, 0)
		margen.PaddingBottom = UDim.new(0.08, 0)
		margen.Parent = lbl
		local tope = Instance.new("UITextSizeConstraint")
		tope.MinTextSize = 12
		tope.MaxTextSize = 120
		tope.Parent = lbl
	end
end

local function promptNPC(torso, nombre, accion, objeto)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = nombre
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = accion
	pr.ObjectText = objeto
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = torso
end

-- Cara comun (ojos con pupila, cejas, nariz, boca, orejas)
local function caraNPC(X)
	local P, cab, c = X.P, X.cab, X.c
	P("Cabeza", V3(1.2, 1.25, 1.2), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.55, 0.4, 0.55), X.tb * CF(0, 1.1, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "I" or "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.1, -0.6), MAT.SmoothPlastic, rgb(244, 242, 236))
		P("Iris" .. n, V3(0.16, 0.18, 0.06), cab * CF(s * 0.28, 0.1, -0.635), MAT.SmoothPlastic, c.ojo)
		P("Pupila" .. n, V3(0.08, 0.1, 0.06), cab * CF(s * 0.28, 0.1, -0.665), MAT.SmoothPlastic, rgb(10, 10, 12))
		P("Parpado" .. n, V3(0.34, 0.07, 0.08), cab * CF(s * 0.28, 0.23, -0.6), MAT.SmoothPlastic, oscurecer(c.piel, 0.84))
		P("Ceja" .. n, V3(0.4, 0.1, 0.09), cab * CF(s * 0.28, 0.37, -0.61) * CFrame.Angles(0, 0, rad(s * c.ceja)),
			MAT.SmoothPlastic, c.pelo)
		P("Oreja" .. n, V3(0.12, 0.32, 0.22), cab * CF(s * 0.66, -0.02, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.96))
		P("Mejilla" .. n, V3(0.22, 0.12, 0.04), cab * CF(s * 0.4, -0.17, -0.6), MAT.SmoothPlastic, rgb(214, 130, 116),
			{ Transparency = 0.55 })
	end
	P("Nariz", V3(0.22, 0.34, 0.26), cab * CF(0, -0.06, -0.68), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
	P("NarizPunta", V3(0.2, 0.14, 0.14), cab * CF(0, -0.2, -0.74), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	P("Boca", V3(0.38, 0.06, 0.04), cab * CF(0, -0.34, -0.665), MAT.SmoothPlastic, rgb(120, 56, 52))
	P("Labio", V3(0.32, 0.05, 0.04), cab * CF(0, -0.39, -0.665), MAT.SmoothPlastic, rgb(176, 98, 88))
end

-- Estilo HERRERO: delantal, pelo corto, barba, cinta, martillo
local function estiloHerrero(X)
	local P, tb, cab, c = X.P, X.tb, X.cab, X.c
	-- delantal de cuero
	P("DelantalPeto", V3(1.2, 1.5, 0.1), tb * CF(0, 0.1, -0.56), MAT.Leather, c.delantal)
	P("DelantalFalda", V3(1.7, 1.55, 0.12), tb * CF(0, -1.45, -0.6), MAT.Leather, c.delantal)
	P("DelantalBolsillo", V3(0.75, 0.5, 0.08), tb * CF(0, -1.2, -0.68), MAT.Leather, oscurecer(c.delantal, 0.82))
	P("DelantalCosturaBolsillo", V3(0.8, 0.05, 0.04), tb * CF(0, -0.95, -0.72), MAT.Fabric, rgb(180, 150, 100))
	P("QuemaduraDelantal", V3(0.3, 0.3, 0.03), tb * CF(0.3, 0.3, -0.62), MAT.SmoothPlastic, rgb(30, 22, 18), { Transparency = 0.3 })
	for _, s in ipairs({ -1, 1 }) do
		P("TiraDelantal", V3(0.2, 0.55, 0.08), tb * CF(s * 0.5, 0.95, -0.52), MAT.Leather, oscurecer(c.delantal, 0.8))
		P("TiraDelantalHombro", V3(0.22, 0.1, 1.1), tb * CF(s * 0.5, 1.03, 0), MAT.Leather, oscurecer(c.delantal, 0.8))
		P("TiraDelantalEspalda", V3(0.2, 0.9, 0.08), tb * CF(s * 0.5, 0.55, 0.54), MAT.Leather, oscurecer(c.delantal, 0.8))
	end
	P("Trapo", V3(0.34, 0.8, 0.05), tb * CF(0.78, -1.45, -0.74), MAT.Fabric, rgb(150, 144, 130))
	-- pelo, cinta y barba
	P("PeloSuperior", V3(1.28, 0.28, 1.28), cab * CF(0, 0.68, 0), MAT.SmoothPlastic, c.pelo)
	P("PeloAtras", V3(1.26, 0.9, 0.22), cab * CF(0, 0.15, 0.62), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PeloLado", V3(0.14, 0.55, 1.1), cab * CF(s * 0.64, 0.3, 0.05), MAT.SmoothPlastic, c.pelo)
		P("Patilla", V3(0.13, 0.5, 0.2), cab * CF(s * 0.62, -0.2, -0.38), MAT.SmoothPlastic, c.pelo)
	end
	P("CintaFrente", V3(1.3, 0.14, 1.3), cab * CF(0, 0.5, 0), MAT.Fabric, rgb(150, 44, 36))
	P("CintaNudo", V3(0.3, 0.3, 0.2), cab * CF(0.5, 0.5, 0.68), MAT.Fabric, rgb(150, 44, 36))
	P("BarbaMenton", V3(1.1, 0.5, 0.42), cab * CF(0, -0.42, -0.4), MAT.SmoothPlastic, c.pelo)
	P("BarbaPunta", V3(0.7, 0.4, 0.3), cab * CF(0, -0.78, -0.42) * CFrame.Angles(rad(-8), 0, 0), MAT.SmoothPlastic, oscurecer(c.pelo, 0.9))
	P("Bigote", V3(0.7, 0.15, 0.2), cab * CF(0, -0.2, -0.66), MAT.SmoothPlastic, oscurecer(c.pelo, 0.92))
	P("Hollin", V3(0.26, 0.16, 0.03), cab * CF(-0.32, -0.12, -0.61), MAT.SmoothPlastic, rgb(30, 26, 24), { Transparency = 0.4 })
	P("Hollin", V3(0.3, 0.12, 0.03), cab * CF(0.1, 0.5, -0.61), MAT.SmoothPlastic, rgb(30, 26, 24), { Transparency = 0.45 })
	-- brazo derecho (el que lleva el martillo): hacia delante; izquierdo relajado con tenazas
	local manoD = X.brazo(1, rad(18), rad(6), rad(78))
	local manoI = X.brazo(-1, rad(-6), rad(-7), rad(10))
	-- martillo de herrero en la mano derecha
	local hf = CF(manoD.Position) * (X.base - X.base.Position) * CFrame.Angles(rad(-18), 0, rad(6))
	cilindroCF(X.m, "MartilloMango", hf * CF(0, 0.3, 0), 0.1, 2.2, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
	cilindroCF(X.m, "MartilloEnvoltura", hf * CF(0, -0.05, 0), 0.125, 0.55, MAT.Leather, rgb(52, 34, 22), { CanCollide = false })
	P("MartilloPomo", V3(0.26, 0.2, 0.26), hf * CF(0, -0.82, 0), MAT.Metal, COL.Hierro)
	P("MartilloCabeza", V3(1.0, 0.42, 0.44), hf * CF(0, 1.3, 0), MAT.Metal, COL.Hierro)
	P("MartilloCaraPlana", V3(0.14, 0.5, 0.52), hf * CF(0.56, 1.3, 0), MAT.Metal, COL.Acero)
	cilindroCF(X.m, "MartilloCaraBola", hf * CF(-0.62, 1.3, 0) * CFrame.Angles(0, 0, rad(90)), 0.2, 0.3, MAT.Metal, COL.Acero, { CanCollide = false })
	P("MartilloAro", V3(0.08, 0.5, 0.5), hf * CF(0.22, 1.3, 0), MAT.Metal, COL.Acero)
	P("MartilloAro", V3(0.08, 0.5, 0.5), hf * CF(-0.22, 1.3, 0), MAT.Metal, COL.Acero)
	-- tenazas colgando de la mano izquierda
	local tf = CF(manoI.Position) * (X.base - X.base.Position)
	segmento(X.m, "TenazaBrazo", (tf * CF(-0.08, 0.2, 0)).Position, (tf * CF(0.1, -1.4, 0)).Position, 0.1, 0.12, MAT.Metal, COL.Hierro, { CanCollide = false })
	segmento(X.m, "TenazaBrazo", (tf * CF(0.08, 0.2, 0)).Position, (tf * CF(-0.1, -1.4, 0)).Position, 0.1, 0.12, MAT.Metal, COL.Hierro, { CanCollide = false })
	P("TenazaPivote", V3(0.16, 0.16, 0.16), tf * CF(0, -0.6, 0), MAT.Metal, COL.Acero, { Shape = Enum.PartType.Ball })
end

-- Estilo MERCADER: jubon, chaleco con botones, gorguera, sombrero con pluma, libro de cuentas
local function estiloMercader(X)
	local P, tb, cab, c = X.P, X.tb, X.cab, X.c
	for _, s in ipairs({ -1, 1 }) do
		P("Chaleco", V3(0.9, 1.7, 0.12), tb * CF(s * 0.55, 0.15, -0.56), MAT.Fabric, c.chaleco)
		P("ChalecoSolapa", V3(0.3, 0.6, 0.14), tb * CF(s * 0.28, 0.65, -0.57) * CFrame.Angles(0, 0, rad(s * 14)), MAT.Fabric, oscurecer(c.chaleco, 0.8))
	end
	P("ChalecoEspalda", V3(1.95, 1.7, 0.1), tb * CF(0, 0.15, 0.56), MAT.Fabric, c.chaleco)
	for i = 0, 4 do
		P("Boton", V3(0.1, 0.1, 0.1), tb * CF(0.12, 0.7 - i * 0.34, -0.64), MAT.Metal, COL.Dorado, { Shape = Enum.PartType.Ball })
	end
	P("CadenaReloj", V3(0.9, 0.05, 0.05), tb * CF(0.3, -0.35, -0.64) * CFrame.Angles(0, 0, rad(-12)), MAT.Metal, COL.Dorado)
	P("Reloj", V3(0.2, 0.2, 0.08), tb * CF(0.72, -0.5, -0.64), MAT.Metal, COL.Dorado, { Shape = Enum.PartType.Ball })
	-- gorguera (cuello de encaje)
	cilindroCF(X.m, "Gorguera", tb * CF(0, 1.02, 0), 0.8, 0.2, MAT.Fabric, rgb(240, 236, 226), { CanCollide = false })
	for i = 1, 10 do
		local a = (i / 10) * 2 * PI
		P("GorgueraRizo", V3(0.26, 0.24, 0.26), tb * CF(cos(a) * 0.76, 1.0, sin(a) * 0.76) * CFrame.Angles(0, -a, 0), MAT.Fabric, rgb(240, 236, 226))
	end
	-- bolsas de dinero en el cinturon
	P("BolsaDinero", V3(0.52, 0.52, 0.42), tb * CF(0.88, -1.2, -0.52), MAT.Fabric, rgb(126, 86, 44))
	P("BolsaDineroAtadura", V3(0.28, 0.12, 0.28), tb * CF(0.88, -0.9, -0.52), MAT.Leather, rgb(60, 40, 24))
	P("BolsaDineroMoneda", V3(0.2, 0.2, 0.05), tb * CF(0.88, -1.3, -0.78), MAT.Metal, COL.Dorado)
	P("BolsaPequena", V3(0.42, 0.44, 0.34), tb * CF(-0.9, -1.15, -0.5), MAT.Leather, rgb(80, 54, 34))
	P("LlaveCinturon", V3(0.08, 0.5, 0.05), tb * CF(0.3, -1.3, -0.64), MAT.Metal, COL.Dorado)
	-- pelo, bigote y perilla
	P("PeloAtras", V3(1.26, 0.8, 0.22), cab * CF(0, 0.1, 0.62), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PeloLado", V3(0.14, 0.6, 0.9), cab * CF(s * 0.64, 0.25, 0.12), MAT.SmoothPlastic, c.pelo)
		P("BigoteRizo", V3(0.3, 0.1, 0.14), cab * CF(s * 0.28, -0.22, -0.68) * CFrame.Angles(0, 0, rad(s * 18)), MAT.SmoothPlastic, c.pelo)
	end
	P("Bigote", V3(0.34, 0.12, 0.16), cab * CF(0, -0.22, -0.68), MAT.SmoothPlastic, c.pelo)
	P("Perilla", V3(0.26, 0.32, 0.18), cab * CF(0, -0.55, -0.6), MAT.SmoothPlastic, c.pelo)
	-- sombrero de ala con pluma
	local hb = cab * CFrame.Angles(rad(-3), 0, rad(-8))
	cilindroCF(X.m, "SombreroAla", hb * CF(0, 0.64, 0), 1.2, 0.1, MAT.Fabric, c.sombrero, { CanCollide = false })
	cilindroCF(X.m, "SombreroCopa", hb * CF(0, 1.0, 0), 0.7, 0.65, MAT.Fabric, c.sombrero, { CanCollide = false })
	cilindroCF(X.m, "SombreroCopaTecho", hb * CF(0, 1.34, 0), 0.62, 0.08, MAT.Fabric, oscurecer(c.sombrero, 1.1), { CanCollide = false })
	cilindroCF(X.m, "SombreroBanda", hb * CF(0, 0.76, 0), 0.73, 0.16, MAT.Leather, rgb(60, 40, 24), { CanCollide = false })
	P("SombreroHebilla", V3(0.2, 0.2, 0.06), hb * CF(0, 0.76, -0.74), MAT.Metal, COL.Dorado)
	local pts = { hb * CF(0.55, 0.85, -0.2), hb * CF(0.95, 1.25, 0.2), hb * CF(1.2, 1.7, 0.7), hb * CF(1.15, 2.1, 1.25) }
	for i = 1, #pts - 1 do
		segmento(X.m, "PlumaAsta", pts[i].Position, pts[i + 1].Position, 0.05, 0.05, MAT.SmoothPlastic, rgb(240, 236, 220), { CanCollide = false })
		segmento(X.m, "PlumaVena", pts[i].Position, pts[i + 1].Position, 0.34 - i * 0.05, 0.04, MAT.Fabric,
			(i % 2 == 0) and rgb(190, 40, 44) or rgb(236, 230, 214), { CanCollide = false })
	end
	-- brazos: derecho presenta libro de cuentas, izquierdo relajado con moneda
	local manoD = X.brazo(1, rad(30), rad(4), rad(62))
	local manoI = X.brazo(-1, rad(-5), rad(-6), rad(12))
	local bf = CF(manoD.Position) * (X.base - X.base.Position) * CFrame.Angles(rad(-8), 0, rad(6))
	P("LibroTapa", V3(0.95, 0.14, 1.25), bf * CF(0, 0.2, -0.2), MAT.Leather, rgb(110, 30, 34))
	P("LibroPaginas", V3(0.86, 0.14, 1.15), bf * CF(0, 0.3, -0.2), MAT.SmoothPlastic, rgb(238, 228, 200))
	P("LibroTapaSup", V3(0.95, 0.06, 1.25), bf * CF(0, 0.4, -0.2), MAT.Leather, rgb(110, 30, 34))
	P("LibroLomo", V3(0.08, 0.34, 1.25), bf * CF(-0.5, 0.3, -0.2), MAT.Leather, rgb(80, 22, 26))
	P("LibroMarca", V3(0.1, 0.02, 0.5), bf * CF(0.2, 0.46, 0.5), MAT.Fabric, rgb(210, 170, 60))
	P("LibroCierre", V3(0.1, 0.1, 0.12), bf * CF(0.48, 0.3, -0.2), MAT.Metal, COL.Dorado)
	local mi = CF(manoI.Position) * (X.base - X.base.Position)
	P("MonedaMano", V3(0.34, 0.34, 0.06), mi * CF(0, -0.3, -0.34), MAT.Metal, COL.Dorado)
end

-- Estilo CAZADOR: capucha, capa corta, carcaj a la espalda, arco recurvo
local function estiloCazador(X)
	local P, tb, cab, c = X.P, X.tb, X.cab, X.c
	for _, s in ipairs({ -1, 1 }) do
		P("Chaleco", V3(0.9, 1.7, 0.12), tb * CF(s * 0.55, 0.15, -0.56), MAT.Leather, c.chaleco)
		P("Polaina", V3(1.02, 0.95, 1.02), X.base * CF(s * 0.5, -2.1, 0), MAT.Leather, c.bota)
		P("PolainaCorrea", V3(1.06, 0.1, 1.06), X.base * CF(s * 0.5, -1.9, 0), MAT.Leather, oscurecer(c.bota, 0.7))
		P("PolainaCorrea", V3(1.06, 0.1, 1.06), X.base * CF(s * 0.5, -2.2, 0), MAT.Leather, oscurecer(c.bota, 0.7))
	end
	P("ChalecoEspalda", V3(1.95, 1.7, 0.1), tb * CF(0, 0.15, 0.56), MAT.Leather, c.chaleco)
	-- bandolera del carcaj (cruza el pecho)
	P("CorreaCarcaj", V3(0.24, 2.4, 0.07), tb * CF(0, 0.1, -0.6) * CFrame.Angles(0, 0, rad(32)), MAT.Leather, rgb(70, 46, 28))
	P("CorreaCarcajEspalda", V3(0.24, 2.4, 0.07), tb * CF(0, 0.1, 0.6) * CFrame.Angles(0, 0, rad(32)), MAT.Leather, rgb(70, 46, 28))
	P("CorreaHebilla", V3(0.2, 0.22, 0.08), tb * CF(0.1, 0.35, -0.64) * CFrame.Angles(0, 0, rad(32)), MAT.Metal, COL.Dorado)
	-- capa corta y hombros
	P("CapaHombros", V3(2.35, 0.4, 1.3), tb * CF(0, 1.0, 0.04), MAT.Fabric, c.capa)
	P("Capa", V3(2.1, 1.7, 0.16), tb * CF(0, 0.2, 0.74) * CFrame.Angles(rad(7), 0, 0), MAT.Fabric, c.capa)
	P("CapaBorde", V3(2.12, 0.12, 0.18), tb * CF(0, -0.64, 0.84) * CFrame.Angles(rad(7), 0, 0), MAT.Fabric, oscurecer(c.capa, 0.7))
	P("CapaBroche", V3(0.2, 0.2, 0.1), tb * CF(0, 0.95, -0.66), MAT.Metal, COL.Dorado, { Shape = Enum.PartType.Ball })
	-- capucha verde oscuro
	P("CapuchaTecho", V3(1.58, 0.42, 1.65), cab * CF(0, 0.68, 0.02), MAT.Fabric, c.capucha)
	P("CapuchaAtras", V3(1.58, 1.5, 0.32), cab * CF(0, 0.05, 0.78), MAT.Fabric, c.capucha)
	P("CapuchaPunta", V3(0.7, 0.55, 0.5), cab * CF(0, 0.55, 0.92) * CFrame.Angles(rad(-35), 0, 0), MAT.Fabric, oscurecer(c.capucha, 0.9))
	for _, s in ipairs({ -1, 1 }) do
		P("CapuchaLado", V3(0.3, 1.4, 1.5), cab * CF(s * 0.78, 0.1, 0.06), MAT.Fabric, c.capucha)
	end
	P("CapuchaFrente", V3(1.5, 0.22, 0.4), cab * CF(0, 0.52, -0.64), MAT.Fabric, oscurecer(c.capucha, 0.85))
	P("CapuchaSombra", V3(1.2, 0.16, 0.05), cab * CF(0, 0.4, -0.62), MAT.SmoothPlastic, rgb(18, 24, 18), { Transparency = 0.45 })
	-- barba corta y pinturas
	P("BarbaCorta", V3(1.0, 0.34, 0.3), cab * CF(0, -0.42, -0.42), MAT.SmoothPlastic, c.pelo)
	P("BarbaPunta", V3(0.5, 0.3, 0.2), cab * CF(0, -0.64, -0.5), MAT.SmoothPlastic, oscurecer(c.pelo, 0.9))
	P("Bigote", V3(0.55, 0.12, 0.16), cab * CF(0, -0.2, -0.66), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PinturaMejilla", V3(0.34, 0.05, 0.03), cab * CF(s * 0.38, -0.08, -0.615) * CFrame.Angles(0, 0, rad(s * 20)), MAT.SmoothPlastic, rgb(34, 66, 38))
		P("PinturaMejilla", V3(0.3, 0.05, 0.03), cab * CF(s * 0.38, -0.16, -0.615) * CFrame.Angles(0, 0, rad(s * 20)), MAT.SmoothPlastic, rgb(34, 66, 38))
	end
	-- cuchillo y bolsa en el cinto
	P("FundaCinto", V3(0.18, 0.95, 0.14), tb * CF(0.85, -1.45, -0.34), MAT.Leather, rgb(60, 40, 24))
	P("FundaMango", V3(0.16, 0.38, 0.16), tb * CF(0.85, -0.85, -0.34), MAT.Leather, rgb(40, 26, 18))
	P("BolsaCinto", V3(0.6, 0.56, 0.42), tb * CF(-0.88, -1.15, -0.5), MAT.Leather, rgb(84, 58, 36))
	P("BolsaCintoSolapa", V3(0.64, 0.24, 0.46), tb * CF(-0.88, -0.95, -0.5), MAT.Leather, rgb(66, 44, 28))
	-- carcaj con flechas a la espalda (inclinado)
	crearCarcajD(X.m, tb * CF(0.55, 0.55, 0.95) * CFrame.Angles(rad(12), 0, rad(-16)), 7)
	-- brazo izquierdo extendido sosteniendo el arco, derecho relajado
	local manoI = X.brazo(-1, rad(52), rad(-10), rad(14))
	X.brazo(1, rad(-6), rad(8), rad(26))
	local af = CF(manoI.Position) * (X.base - X.base.Position) * CFrame.Angles(rad(-4), 0, rad(-4))
	crearArcoD(X.m, af, 0.82)
end

local ESTILOS_NPC = { herrero = estiloHerrero, mercader = estiloMercader, cazador = estiloCazador }

local PALETAS_NPC = {
	herrero = {
		piel = rgb(214, 164, 126), pelo = rgb(52, 36, 28), ojo = rgb(86, 120, 150), ceja = 12,
		camisa = rgb(128, 70, 44), manga = rgb(120, 66, 42), chaleco = rgb(70, 50, 36),
		pantalon = rgb(46, 46, 54), bota = rgb(56, 38, 26), cinto = rgb(56, 38, 26),
		delantal = rgb(66, 46, 32),
	},
	mercader = {
		piel = rgb(226, 182, 148), pelo = rgb(120, 112, 104), ojo = rgb(70, 110, 80), ceja = 4,
		camisa = rgb(40, 54, 112), manga = rgb(44, 58, 118), chaleco = rgb(122, 38, 50),
		pantalon = rgb(58, 44, 54), bota = rgb(86, 56, 34), cinto = rgb(72, 48, 30),
		sombrero = rgb(80, 40, 96),
	},
	cazador = {
		piel = rgb(206, 156, 118), pelo = rgb(70, 48, 32), ojo = rgb(96, 82, 44), ceja = 10,
		camisa = rgb(84, 76, 52), manga = rgb(88, 80, 56), chaleco = rgb(96, 70, 42),
		pantalon = rgb(82, 66, 44), bota = rgb(64, 44, 28), cinto = rgb(60, 40, 24),
		capa = rgb(44, 70, 44), capucha = rgb(36, 62, 40),
	},
}

-- opts: nombre, cf (CFrame del HumanoidRootPart; suelo en y-3.0, cara a -Z), estilo,
--       prompt, accion, objeto, etiqueta (nombre del BillboardGui), texto
local function construirNPC(opts)
	local m = Instance.new("Model")
	m.Name = opts.nombre
	m.Parent = Workspace
	local base = opts.cf
	local c = PALETAS_NPC[opts.estilo]
	local NOCOL = { CanCollide = false }
	local function P(n, tam, cf, mat, col, ex)
		return parte(m, n, tam, cf, mat, col, mezcla(NOCOL, ex))
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- tronco con ligera inclinacion hacia delante y giro (pivote en la cadera)
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-4), rad(5), rad(1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.8, 0)

	-- piernas, botas con vuelta
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.9, 2.0, 0.9), base * CF(s * 0.5, -2.0, 0), MAT.Fabric, c.pantalon, { CanCollide = true })
		P("Bota" .. n, V3(1.0, 0.5, 1.25), base * CF(s * 0.5, -2.68, -0.12), MAT.Leather, c.bota)
		P("SuelaBota" .. n, V3(1.04, 0.14, 1.3), base * CF(s * 0.5, -2.93, -0.12), MAT.Slate, rgb(30, 24, 20))
		P("VueltaBota" .. n, V3(1.06, 0.26, 1.06), base * CF(s * 0.5, -2.4, 0), MAT.Leather, oscurecer(c.bota, 1.25))
		P("Rodillera" .. n, V3(0.5, 0.4, 0.06), base * CF(s * 0.5, -1.6, -0.47), MAT.Fabric, oscurecer(c.pantalon, 1.3))
	end

	-- torso en capas
	local torso = P("Torso", V3(2.0, 2.0, 1.0), tb, MAT.Fabric, c.camisa, { CanCollide = true })
	P("Hebilla", V3(0.42, 0.3, 0.1), tb * CF(0, -0.82, -0.56), MAT.Metal, COL.Dorado)
	P("HebillaHueco", V3(0.24, 0.16, 0.12), tb * CF(0, -0.82, -0.57), MAT.Leather, c.cinto)
	P("Cinturon", V3(2.08, 0.3, 1.08), tb * CF(0, -0.82, 0), MAT.Leather, c.cinto)
	P("CuelloCamisa", V3(0.95, 0.22, 0.75), tb * CF(0, 1.0, -0.02), MAT.Fabric, oscurecer(c.camisa, 1.15))
	for _, s in ipairs({ -1, 1 }) do
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro", V3(0.96, 0.8, 0.98), tb * CF(s * 1.42, 0.62, 0), MAT.Fabric, c.manga)
	end

	local X = { m = m, P = P, base = base, tb = tb, cab = cab, c = c }

	-- brazo articulado rigido: hombro -> codo -> mano. Devuelve CFrame de la mano
	function X.brazo(lado, p1, r1, p2)
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.42, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.88, 1.0, 0.88), sh * CF(0, -0.725, 0), MAT.Fabric, c.manga)
		P("CosturaManga" .. n, V3(0.92, 0.08, 0.92), sh * CF(0, -0.72, 0), MAT.Fabric, oscurecer(c.manga, 0.8))
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.82, 0.72, 0.82), codo * CFrame.Angles(p2 / 2, 0, 0), MAT.Fabric, c.manga)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.72, 1.15, 0.72), el * CF(0, -0.56, 0), MAT.SmoothPlastic, c.piel)
		P("Remango" .. n, V3(0.86, 0.3, 0.86), el * CF(0, -0.12, 0), MAT.Fabric, oscurecer(c.manga, 1.12))
		P("Muneca" .. n, V3(0.78, 0.14, 0.78), el * CF(0, -1.06, 0), MAT.Leather, c.cinto)
		P("Mano" .. n, V3(0.62, 0.6, 0.5), el * CF(0, -1.36, 0), MAT.SmoothPlastic, c.piel)
		P("Dedos" .. n, V3(0.58, 0.28, 0.46), el * CF(0, -1.7, -0.02), MAT.SmoothPlastic, oscurecer(c.piel, 0.95))
		P("Pulgar" .. n, V3(0.16, 0.34, 0.2), el * CF(-lado * 0.3, -1.4, -0.1), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
		return el * CF(0, -1.45, 0)
	end

	caraNPC(X)
	ESTILOS_NPC[opts.estilo](X)

	etiquetaNPC(hrp, opts.etiqueta, opts.texto)
	promptNPC(torso, opts.prompt, opts.accion, opts.objeto)
	return m
end

local function mataHierba(padre, x, z, escala)
	local s = escala or 1
	local colBase = varia(VERDES[rndI(1, #VERDES)], 10)
	local n = rndI(4, 6)
	for i = 1, n do
		local ang = (i / n) * 2 * PI + rnd(-0.3, 0.3)
		local alt = rnd(0.8, 1.45) * s
		local bx, bz = x + cos(ang) * 0.22 * s, z + sin(ang) * 0.22 * s
		if libre(bx, bz, 0.5) then
			local cf = CF(bx, alt * 0.45, bz) * CFrame.Angles(0, ang, rad(rnd(10, 24)))
			parte(padre, "Brizna", V3(0.14 * s, alt, 0.22 * s), cf, MAT.Grass, varia(colBase, 8),
				{ CanCollide = false, CastShadow = false })
		end
	end
end

local function flor(padre, x, z, tipoIdx, escala)
	local t = TIPOS_FLOR[tipoIdx] or TIPOS_FLOR[1]
	local s = escala or 1
	local alto = t.alto * s * rnd(0.85, 1.15)
	local inclinacion = CFrame.Angles(rnd(-0.12, 0.12), rnd(0, 2 * PI), rnd(-0.12, 0.12))
	local base = CF(x, 0, z) * inclinacion
	local col = varia(t.color, 10)

	parte(padre, "TalloFlor", V3(0.07 * s, alto, 0.07 * s), base * CF(0, alto / 2, 0),
		MAT.Grass, rgb(62, 124, 48), { CanCollide = false, CastShadow = false })

	local cabeza = base * CF(0, alto, 0)

	if t.forma == "disco" then
		local r = t.tam * s
		cilindroCF(padre, "Petalo", cabeza, r, 0.07, MAT.SmoothPlastic, col,
			{ CanCollide = false, CastShadow = false })
		if t.centro then
			esfera(padre, "CentroFlor", (cabeza * CF(0, 0.06, 0)).Position, r * 0.55, MAT.SmoothPlastic,
				t.centro, { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "espiga" then
		for i = 1, 4 do
			local d = t.tam * s * (1 - i * 0.1)
			esfera(padre, "Espiga", (base * CF(rnd(-0.05, 0.05) * s, alto + i * 0.14 * s, rnd(-0.05, 0.05) * s)).Position,
				d, MAT.SmoothPlastic, varia(col, 12), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "campana" then
		for i = 1, 3 do
			local a = i * 2 * PI / 3
			esfera(padre, "Campana", (cabeza * CF(cos(a) * 0.12 * s, -0.1 * s, sin(a) * 0.12 * s)).Position,
				t.tam * s * 0.8, MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "copa" then
		for i = 1, 3 do
			local a = i * 2 * PI / 3
			parte(padre, "PetaloCopa", V3(t.tam * s * 0.55, t.tam * s * 1.1, 0.08),
				cabeza * CFrame.Angles(0, a, rad(-16)) * CF(0, t.tam * s * 0.35, 0),
				MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "racimo" then
		for i = 1, 4 do
			esfera(padre, "Florecilla", (cabeza * CF(rnd(-0.14, 0.14) * s, rnd(-0.08, 0.08) * s, rnd(-0.14, 0.14) * s)).Position,
				t.tam * s * 0.85, MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
		if t.centro then
			esfera(padre, "CentroRacimo", cabeza.Position, t.tam * s * 0.45, MAT.SmoothPlastic, t.centro,
				{ CanCollide = false, CastShadow = false })
		end
	end
end

local function parcheFlores(padre, x, z, cantidad, tipoBase)
	local n = cantidad or rndI(4, 7)
	tipoBase = tipoBase or rndI(1, #TIPOS_FLOR)
	local radio = rnd(1.6, 2.6)
	for _ = 1, n do
		local a = rnd(0, 2 * PI)
		local d = sqrt(rng:NextNumber()) * radio
		local tipo = (rng:NextNumber() < 0.72) and tipoBase or rndI(1, #TIPOS_FLOR)
		local fx, fz = x + cos(a) * d, z + sin(a) * d
		if libre(fx, fz, 1.0) then
			flor(padre, fx, fz, tipo, rnd(0.85, 1.2))
		end
	end
end

-- Farola y jardinera: modelos compartidos con RenovarFarolasYSetos (ServerStorage.HerramientasMapa.ModelosPlaza)
local ModelosPlaza = require(game:GetService("ServerStorage").HerramientasMapa.ModelosPlaza)

local function farola(padre, x, z, y0)
	return ModelosPlaza.farola(padre, CF(x, y0 or 0, z))
end

local function banco(padre, B)
	for i = -1, 1 do
		parte(padre, "Asiento", V3(5.4, 0.22, 0.5), B * CF(0, 1.2, i * 0.55), MAT.WoodPlanks, COL.Madera)
	end
	for i = 0, 2 do
		parte(padre, "Respaldo", V3(5.4, 0.35, 0.15), B * CF(0, 1.65 + i * 0.42, 0.78), MAT.WoodPlanks, COL.Madera)
	end
	for _, sx in ipairs({ -2.4, 2.4 }) do
		parte(padre, "PataDel", V3(0.2, 1.1, 0.2), B * CF(sx, 0.6, -0.6), MAT.Metal, COL.Hierro)
		parte(padre, "PataTras", V3(0.2, 2.6, 0.2), B * CF(sx, 1.3, 0.95), MAT.Metal, COL.Hierro)
		parte(padre, "Larguero", V3(0.2, 0.2, 1.8), B * CF(sx, 1.0, 0.17), MAT.Metal, COL.Hierro)
		parte(padre, "Reposabrazos", V3(0.2, 0.2, 1.7), B * CF(sx, 1.75, 0.1), MAT.Metal, COL.Hierro)
		parte(padre, "SoporteBrazo", V3(0.2, 0.55, 0.2), B * CF(sx, 1.45, -0.7), MAT.Metal, COL.Hierro)
	end
end

local function camino(padre, a, b, ancho)
	local dir = b - a
	local largo = dir.Magnitude
	if largo < 0.1 then return end
	dir = dir.Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local mid = (a + b) / 2
	local base = V3(mid.X, -0.09, mid.Z)
	parte(padre, "BaseCamino", V3(ancho, 0.3, largo), CFrame.lookAt(base, base + dir), MAT.Ground, COL.Tierra)

	local paso = 3.6
	local nF = math.max(1, floor(largo / paso))
	local pasoR = largo / nF
	local nC = math.max(1, floor(ancho / 2.8))
	local anchoC = ancho / nC
	for i = 0, nF - 1 do
		if i % 3 == 0 then
			local nB = math.min(3, nF - i)
			local tC = (i + nB * 0.5) * pasoR
			for _, s in ipairs({ -1, 1 }) do
				local bPos = a + dir * tC + lado * (s * (ancho * 0.5 + 0.38))
				local bCF = CFrame.lookAt(V3(bPos.X, 0.09, bPos.Z), V3(bPos.X + dir.X, 0.09, bPos.Z + dir.Z))
				parte(padre, "BordilloCamino", V3(0.9, 0.42, pasoR * nB - 0.12), bCF, MAT.Cobblestone, colPiedra())
			end
		end
		for j = 0, nC - 1 do
			local t = (i + 0.5) * pasoR + rnd(-0.12, 0.12)
			local off = (j + 0.5 - nC / 2) * anchoC + rnd(-0.12, 0.12)
			local top = rnd(0.11, 0.21)
			local c = a + dir * t + lado * off
			local pos = V3(c.X, top - 0.25, c.Z)
			local cf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, rnd(-0.12, 0.12), 0)
			parte(padre, "Losa", V3(anchoC - 0.16 + rnd(-0.1, 0.05), 0.5, pasoR - 0.16 + rnd(-0.2, 0.1)), cf,
				rng:NextNumber() < 0.72 and MAT.Cobblestone or MAT.Slate, colPiedra())
		end
	end
end

-- ============================================================================
-- 2. TERRENO (Terrain), CORDILLERA PERIMETRAL Y RIO
-- ============================================================================
local MATT = Enum.Material
local NOCOL = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

-- Crestas: ruido "ridged" de varias octavas (0..1). Da aristas, picos y valles entre ellos.
local function ruidoCrestas(x, z)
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

-- 1 = el relieve es libre, 0 = debe quedar llano (zonas de enemigos y caminos)
local function factorRelieve(x, z)
	local f = 1
	for _, zona in pairs(ZONAS) do
		local dx, dz = x - zona.x, z - zona.z
		f = math.min(f, suaveEntre(zona.radio, zona.radio + 30, sqrt(dx * dx + dz * dz)))
		if f <= 0 then return 0 end
	end
	for _, s in ipairs(SEGMENTOS_CAMINO) do
		local d = distSeg(x, z, s.ax, s.az, s.bx, s.bz)
		f = math.min(f, suaveEntre(s.ancho * 0.5 + 3, s.ancho * 0.5 + 22, d))
		if f <= 0 then return 0 end
	end
	return f
end

-- Altura de la superficie y nivel del agua (nil si no hay) en (x, z)
local function alturaYAgua(x, z)
	local r = radioMundo(x, z)
	local h = 0

	-- Cordillera: nace en el pie (JUGABLE) y crece hacia fuera con crestas de ruido
	if r > MUNDO.JUGABLE - 100 then
		local m = suaveEntre(MUNDO.JUGABLE, MUNDO.JUGABLE + 120, r)
		local subida = math.clamp((r - MUNDO.JUGABLE) / 150, 0, 1.5)
		if m > 0 then
			h = m * (40 + 185 * ruidoCrestas(x, z)) * (0.5 + 0.5 * subida) + math.max(0, r - 780) * 0.4
		end
		-- colinas onduladas al pie
		h += suaveEntre(MUNDO.JUGABLE - 100, MUNDO.JUGABLE + 10, r) * (5 + 8 * (math.noise(x / 70, z / 70, 2.2) + 0.5))
		if h > 0 then
			h *= factorRelieve(x, z)
		end
	end

	-- Macizo rocoso de la cascada (pared vertical tras la poza)
	if z < CASCADA.zPoza then
		local mx = 1 - suaveEntre(55, 100, math.abs(x - CASCADA.x))
		local mz = suaveEntre(CASCADA.zPoza - 8, CASCADA.zPoza - 36, z)
		if mx > 0 and mz > 0 then
			local roca = math.max(52, 58 + 14 * math.noise(x / 45, z / 45, 5.5))
			h = math.max(h, roca * mx * mz)
		end
	end

	-- Cauce del rio: lecho parabolico, orilla en talud y, dentro de la cordillera, paredes de desfiladero
	local agua = nil
	local d, zc = distRio(x, z)
	if d < 130 then
		local enPoza = zc < CASCADA.zPoza + 30
		local semi = semiRio(x, z, zc)
		local orilla = enPoza and 5 or RIO.orilla
		local prof = enPoza and 9.5 or RIO.profundidad
		local perfil
		if d < semi then
			local k = d / semi
			perfil = RIO.nivel - 0.5 - prof * (1 - k * k)
		elseif d < semi + orilla then
			perfil = (RIO.nivel - 0.5) * (1 - suaveEntre(0, 1, (d - semi) / orilla))
		else
			perfil = (d - semi - orilla) * ((zc < CASCADA.zPoza + 20) and 6 or 2.4)
		end
		if perfil < h then
			h = perfil
		end
		if d < semi + orilla and h < RIO.nivel then
			agua = RIO.nivel
		end
	end

	-- Canal superior de la cascada, excavado en el macizo. Su agua es una lamina de piezas
	-- (construirCascada): el agua estatica del Terrain se veia como un bloque sobre el labio.
	local dxC = math.abs(x - CASCADA.x)
	if z < CASCADA.zLabio and dxC < 24 then
		if dxC < 9 then
			h = math.min(h, CASCADA.yLabio - 3 + (dxC / 9) ^ 2 * 2.5)
		else
			h = math.max(h, CASCADA.yLabio + 4)
		end
	end
	return h, agua
end

local function alturaEn(x, z)
	local h = alturaYAgua(x, z)
	return h
end

local function zonaEn(x, z)
	for nombre, zona in pairs(ZONAS) do
		local dx, dz = x - zona.x, z - zona.z
		if dx * dx + dz * dz < (zona.radio + 10) ^ 2 then
			return nombre
		end
	end
	return nil
end

local function materialSuperficie(x, z, h, pend)
	local n = math.noise(x / 23, z / 23, 8.8)
	local d, zc = distRio(x, z)
	if d < 40 then
		local semi = semiRio(x, z, zc)
		if d < semi and h < RIO.nivel - 0.4 then
			if d < semi * 0.55 then
				return (n > 0.25) and MATT.Ground or MATT.Sand
			end
			return (n > -0.05) and MATT.Sand or MATT.Mud
		elseif d < semi + RIO.orilla + 2 and h < 3 then
			if h < RIO.nivel + 0.8 then
				return MATT.Mud
			end
			return (n > 0.1) and MATT.Grass or MATT.Ground
		end
	end
	if h > 3 or pend > 0.9 then
		local nieve = 150 + 30 * math.noise(x / 120, z / 120, 4.4)
		if h > nieve and pend < 1.4 then return MATT.Snow end
		if pend > 1.25 then return (n > 0) and MATT.Slate or MATT.Rock end
		if h > 70 then return (n > 0.2) and MATT.Basalt or MATT.Rock end
		if h > 22 or pend > 0.75 then return (n > 0.05) and MATT.Rock or MATT.Ground end
		return (n > 0.25) and MATT.Ground or MATT.Grass
	end
	local zona = zonaEn(x, z)
	if zona == "Goblins" then
		return (n > 0) and MATT.Mud or MATT.Ground
	elseif zona == "Bandidos" then
		return (n > -0.1) and MATT.Ground or MATT.Grass
	elseif zona == "Golems" then
		return (n > 0.15) and MATT.Slate or ((n > -0.2) and MATT.Rock or MATT.Ground)
	elseif zona == "Bosque" then
		return (n > 0) and MATT.LeafyGrass or MATT.Grass
	elseif zona == "Tela" then
		return (n > 0.1) and MATT.Ground or MATT.LeafyGrass
	elseif zona == "Carbon" then
		return (n > 0.1) and MATT.Basalt or MATT.Slate
	end
	if math.noise(x / 80, z / 80, 1.1) > 0.3 then
		return MATT.LeafyGrass
	end
	return MATT.Grass
end

-- Medio voxel: la superficie del Terrain queda R/2 por encima de "y0 + ocupacion * R"
local MEDIO_VOXEL = MUNDO.VOXEL / 2

-- Escribe todo el terreno con WriteVoxelChannels (solido + agua en el mismo voxel = orillas suaves)
local function generarVoxeles()
	local T = Workspace.Terrain
	local R = MUNDO.VOXEL
	local E = MUNDO.EXTENSION
	local Y0 = -24
	local BLOQUE = 128
	local n = BLOQUE / R
	local bloques = 0
	for bx = -E, E - 1, BLOQUE do
		for bz = -E, E - 1, BLOQUE do
			local alt, liq = {}, {}
			local maximo = 4
			for i = 0, n + 1 do
				alt[i], liq[i] = {}, {}
				for k = 0, n + 1 do
					local h, w = alturaYAgua(bx + (i - 0.5) * R, bz + (k - 0.5) * R)
					alt[i][k] = h
					liq[i][k] = w
					if h > maximo then maximo = h end
					if w and w > maximo then maximo = w end
				end
			end
			local ny = math.ceil((maximo + 6 - Y0) / R)
			local region = Region3.new(V3(bx, Y0, bz), V3(bx + BLOQUE, Y0 + ny * R, bz + BLOQUE))
			local mats, solido, liquido = {}, {}, {}
			for i = 1, n do
				local mi, si, li = {}, {}, {}
				mats[i], solido[i], liquido[i] = mi, si, li
				for j = 1, ny do
					mi[j], si[j], li[j] = {}, {}, {}
				end
				for k = 1, n do
					local h = alt[i][k]
					local w = liq[i][k]
					local pend = math.max(math.abs(alt[i + 1][k] - alt[i - 1][k]), math.abs(alt[i][k + 1] - alt[i][k - 1])) / (2 * R)
					local x, z = bx + (i - 0.5) * R, bz + (k - 0.5) * R
					local matSup = materialSuperficie(x, z, h, pend)
					local matFondo = (h > 3) and MATT.Rock or MATT.Ground
					for j = 1, ny do
						local y0 = Y0 + (j - 1) * R
						-- Roblox dibuja la superficie en y0 + ocupacion * R + R/2 (medido en Studio),
						-- asi que se resta medio voxel para que la superficie quede exactamente en h.
						local occ = math.clamp((h - y0 - MEDIO_VOXEL) / R, 0, 1)
						si[j][k] = occ
						if occ > 0 then
							mi[j][k] = (h - y0 < 9) and matSup or matFondo
						else
							mi[j][k] = MATT.Air
						end
						li[j][k] = (w and y0 < w) and math.clamp((w - y0 - MEDIO_VOXEL) / R, 0, 1) or 0
					end
				end
			end
			T:WriteVoxelChannels(region, R, { SolidMaterial = mats, SolidOccupancy = solido, LiquidOccupancy = liquido })
			bloques += 1
			if bloques % 12 == 0 then
				task.wait()
			end
		end
	end
end

-- Punto de la superelipse en direccion `ang` a "radio" `objetivo`
local function puntoPerimetro(ang, objetivo)
	local cx, cz = cos(ang), sin(ang)
	local k = objetivo / radioMundo(cx, cz)
	return cx * k, cz * k
end

local construirArbol -- definida en la seccion 6 (arboles)

local function construirTerreno(raiz)
	local f = carpeta(raiz, "Terreno")
	local T = Workspace.Terrain
	pcall(function()
		T:Clear()
	end)
	pcall(function()
		T.Decoration = true
	end)
	pcall(function()
		T:SetMaterialColor(MATT.Grass, rgb(98, 158, 74))
		T:SetMaterialColor(MATT.LeafyGrass, rgb(92, 150, 68))
		T:SetMaterialColor(MATT.Ground, rgb(112, 92, 68))
		T:SetMaterialColor(MATT.Mud, rgb(84, 68, 52))
		T:SetMaterialColor(MATT.Sand, rgb(196, 176, 132))
		T:SetMaterialColor(MATT.Rock, rgb(118, 116, 112))
		T:SetMaterialColor(MATT.Slate, rgb(92, 94, 100))
		T:SetMaterialColor(MATT.Basalt, rgb(72, 72, 78))
		T:SetMaterialColor(MATT.Snow, rgb(242, 246, 252))
		T.WaterColor = rgb(38, 104, 118)
		T.WaterTransparency = 0.78
		T.WaterReflectance = 0.45
		T.WaterWaveSize = 0.12
		T.WaterWaveSpeed = 9
	end)

	generarVoxeles()

	-- Muros invisibles algo dentro de la cordillera (se puede trepar un poco las faldas)
	local lim = carpeta(f, "LimitesInvisibles")
	local L = MUNDO.LIMITE
	for i, d in ipairs({
		{ V3(2 * L, 600, 4), V3(0, 300, L) }, { V3(2 * L, 600, 4), V3(0, 300, -L) },
		{ V3(4, 600, 2 * L), V3(L, 300, 0) }, { V3(4, 600, 2 * L), V3(-L, 300, 0) },
	}) do
		parte(lim, "Limite" .. i, d[1], d[2], MAT.SmoothPlastic, Color3.new(1, 1, 1),
			{ Transparency = 1, CastShadow = false, CanQuery = false })
	end

	-- Rocas sueltas al pie de la cordillera
	local fRocas = carpeta(f, "RocasCordillera")
	local colocadas = 0
	for _ = 1, 4000 do
		if colocadas >= 340 then break end
		local objetivo = MUNDO.JUGABLE + rnd(-35, 95)
		local x, z = puntoPerimetro(rnd(0, 2 * PI), objetivo)
		if factorRelieve(x, z) > 0.5 and distRio(x, z) > MARGEN_RIO + 12 then
			local h = alturaEn(x, z)
			-- solo en pendientes suaves (en las fuertes la roca quedaba flotando)
			local pend = math.max(math.abs(alturaEn(x + 4, z) - alturaEn(x - 4, z)), math.abs(alturaEn(x, z + 4) - alturaEn(x, z - 4))) / 8
			if pend < 0.8 then
				local s = rnd(3, 10) * ((objetivo > MUNDO.JUGABLE + 35) and 1.4 or 1)
				local cf = CF(x, h + s * 0.05 - pend * s * 0.3, z) * CFrame.Angles(rnd(-0.35, 0.35), rnd(0, 2 * PI), rnd(-0.35, 0.35))
				local g = rnd(98, 124)
				parte(fRocas, "Roca", V3(s * rnd(0.8, 1.4), s * rnd(0.6, 1.0), s * rnd(0.8, 1.3)), cf,
					(rng:NextNumber() < 0.75) and MAT.Rock or MAT.Slate, rgb(g, g - 4, g - 10))
				colocadas += 1
			end
		end
	end

	-- Pinos en las faldas bajas
	local fPinos = carpeta(f, "PinosCordillera")
	local pinos = 0
	for _ = 1, 4000 do
		if pinos >= 150 then break end
		local x, z = puntoPerimetro(rnd(0, 2 * PI), MUNDO.JUGABLE + rnd(-45, 70))
		local h = alturaEn(x, z)
		if h > -0.5 and h < 30 and factorRelieve(x, z) > 0.7 and distRio(x, z) > MARGEN_RIO + 10 then
			local m = construirArbol(fPinos, x, z, "pino", rnd(0.9, 1.45), {})
			m:PivotTo(m:GetPivot() + V3(0, h - 0.4, 0))
			pinos += 1
		end
	end
end

-- Recorre el rio cada `paso` studs: fn(punto, direccion)
local function recorrerRio(paso, fn)
	local P = RIO.puntos
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		local v = b - a
		local L = v.Magnitude
		local dir = v / L
		local t = 0
		while t < L do
			fn(a + dir * t, dir)
			t += paso
		end
	end
end

local function sonidoAmbiente(padre, nombre, pos, id, volumen, alcance)
	local p = parte(padre, nombre, V3(1, 1, 1), pos, MAT.SmoothPlastic, Color3.new(1, 1, 1),
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	local s = Instance.new("Sound")
	s.Name = "Ambiente"
	s.SoundId = id
	s.Looped = true
	s.Volume = volumen
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 12
	s.RollOffMaxDistance = alcance
	s.Playing = true
	s.Parent = p
	return p
end

local function emisorParticulas(padre, props)
	local e = Instance.new("ParticleEmitter")
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = padre
	return e
end

local TEXTURA_HUMO = "rbxasset://textures/particles/smoke_main.dds"

local function construirCascada(f)
	local c = carpeta(f, "Cascada")
	local x0, zL, yL, W = CASCADA.x, CASCADA.zLabio, CASCADA.yLabio, CASCADA.ancho
	local yB = RIO.nivel
	local zB = zL + 14 -- pie adelantado: la pared del anfiteatro se inclina hacia la poza

	-- Lamina de agua del canal superior (llega desde el interior de la montana hasta el labio)
	local zFondoCanal = zL - 130
	segmento(c, "AguaCanal", V3(x0, yL - 1.4, zFondoCanal), V3(x0, yL - 0.6, zL + 0.4), 15, 0.5, MAT.Glass,
		rgb(120, 176, 206), mezcla(NOCOL, { Transparency = 0.25 }))
	segmento(c, "CorrienteCanal", V3(x0, yL - 1.05, zFondoCanal), V3(x0, yL - 0.25, zL + 0.4), 6, 0.1, MAT.Neon,
		rgb(214, 236, 250), mezcla(NOCOL, { Transparency = 0.7 }))

	-- Cortina de agua en abanico: franjas que salen juntas del labio (16 studs) y se abren al caer
	-- (W studs abajo). Tres capas: agua translucida, nucleo blanco y velo exterior.
	local nFranjas = 7
	local anchoArriba = 16
	for i, capa in ipairs({
		{ off = 0, transp = 0.22, col = rgb(196, 230, 248), grosor = 1.8, mat = MAT.Glass, k = 1.0 },
		{ off = 1.0, transp = 0.5, col = rgb(248, 252, 255), grosor = 0.35, mat = MAT.Neon, k = 0.8 },
		{ off = 2.0, transp = 0.8, col = rgb(236, 246, 255), grosor = 0.3, mat = MAT.Neon, k = 1.15 },
	}) do
		for j = 0, nFranjas - 1 do
			local u = (j + 0.5) / nFranjas - 0.5
			local arriba = V3(x0 + u * anchoArriba * capa.k, yL + 0.3, zL + 0.6 + capa.off * 0.3)
			local abajo = V3(x0 + u * W * capa.k, yB - 0.4, zB + capa.off + math.abs(u) * 2)
			local anchoFranja = (W * capa.k / nFranjas) * 1.25
			segmento(c, "CortinaAgua" .. i, arriba, abajo, anchoFranja, capa.grosor, capa.mat, capa.col,
				mezcla(NOCOL, { Transparency = capa.transp }))
		end
	end
	-- Labio de espuma redondeado (cilindro tumbado a lo ancho)
	cilindroCF(c, "EspumaLabio", CF(x0, yL + 0.1, zL + 0.5) * CFrame.Angles(0, 0, -PI / 2), 0.7, anchoArriba + 1,
		MAT.Neon, rgb(240, 248, 255), mezcla(NOCOL, { Transparency = 0.3 }))

	-- Chorros: AmbienteRio (cliente) los desliza de Inicio a Fin en bucle
	for _ = 1, 40 do
		local u = rnd(-0.47, 0.47)
		local xo = x0 + u * anchoArriba
		local largo = rnd(5, 11)
		local p = parte(c, "ChorroCascada", V3(rnd(0.3, 0.8), largo, 0.25), CF(xo, yL - largo / 2, zL + 1.2),
			MAT.Neon, rgb(232, 245, 255), mezcla(NOCOL, { Transparency = rnd(0.35, 0.6) }))
		p:SetAttribute("Inicio", V3(xo, yL + 1, zL + 1.9))
		p:SetAttribute("Fin", V3(x0 + u * W + rnd(-0.6, 0.6), yB, zB + 1.9 + math.abs(u) * 2))
		p:SetAttribute("Velocidad", rnd(26, 38))
		p:SetAttribute("Fase", rnd(0, 1))
	end

	-- Agua que cae (particulas), niebla y salpicaduras en la base
	local emisorCaida = parte(c, "EmisorCaida", V3(anchoArriba, 0.4, 1), CF(x0, yL - 0.4, zL + 1.4), MAT.SmoothPlastic,
		Color3.new(1, 1, 1), mezcla(NOCOL, { Transparency = 1 }))
	emisorParticulas(emisorCaida, {
		Texture = TEXTURA_HUMO,
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(14, 20),
		Acceleration = V3(0, -38, 0),
		Lifetime = NumberRange.new(1.1, 1.4),
		Rate = 110,
		Size = NumberSequence.new(3, 6.5),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.8, 0.8), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(rgb(236, 246, 255)),
		LightEmission = 0.25,
		SpreadAngle = Vector2.new(6, 6),
	})
	local base = parte(c, "EmisorNiebla", V3(W + 6, 0.5, 8), CF(x0, yB + 0.4, zB + 2), MAT.SmoothPlastic,
		Color3.new(1, 1, 1), mezcla(NOCOL, { Transparency = 1 }))
	emisorParticulas(base, {
		Texture = TEXTURA_HUMO,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(55, 55),
		Lifetime = NumberRange.new(2.5, 4),
		Rate = 22,
		Size = NumberSequence.new(6, 15),
		Transparency = NumberSequence.new(0.72, 1),
		Acceleration = V3(0, 1.2, 1.6),
		Color = ColorSequence.new(rgb(240, 248, 255)),
	})
	emisorParticulas(base, {
		Texture = TEXTURA_HUMO,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(9, 17),
		SpreadAngle = Vector2.new(65, 65),
		Lifetime = NumberRange.new(0.6, 1),
		Rate = 80,
		Size = NumberSequence.new(0.7, 0.1),
		Transparency = NumberSequence.new(0.2, 1),
		Acceleration = V3(0, -35, 0),
		Color = ColorSequence.new(rgb(255, 255, 255)),
	})

	-- Espuma flotando en la poza
	cilindro(c, "EspumaPoza", V3(x0, yB + 0.06, zB + 3), 8.5, 0.12, MAT.Neon, rgb(236, 246, 255),
		mezcla(NOCOL, { Transparency = 0.62 }))
	for _ = 1, 7 do
		local a, d = rnd(0, 2 * PI), rnd(7, 15)
		cilindro(c, "ManchaEspuma", V3(x0 + cos(a) * d, yB + 0.05, zB + 3 + sin(a) * d * 0.7), rnd(1, 2.4), 0.08,
			MAT.Neon, rgb(230, 242, 252), mezcla(NOCOL, { Transparency = 0.72 }))
	end

	-- Rocas mojadas: labio y orilla norte de la poza
	for _, s in ipairs({ -1, 1 }) do
		for k = 1, 2 do
			local tam = rnd(4, 7)
			parte(c, "RocaLabio", V3(tam, tam * 0.7, tam), CF(x0 + s * (W / 2 + k * 2.6), yL + tam * 0.2, zL - 0.5 + k)
				* CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)), MAT.Slate, rgb(70, 74, 80))
		end
	end
	for _ = 1, 16 do
		local a = rnd(PI * 1.05, PI * 1.95)
		local d = rnd(19, 25)
		local x, z = x0 + cos(a) * d, CASCADA.zPoza + sin(a) * d
		local tam = rnd(3, 8)
		local cf = CF(x, alturaEn(x, z) + tam * 0.15, z) * CFrame.Angles(rnd(-0.4, 0.4), rnd(0, PI), rnd(-0.4, 0.4))
		local roca = parte(c, "RocaPoza", V3(tam, tam * rnd(0.6, 0.9), tam * rnd(0.8, 1.2)), cf, MAT.Slate, varia(rgb(76, 80, 86), 8))
		if rng:NextNumber() < 0.5 then
			parte(c, "Musgo", V3(roca.Size.X * 0.7, 0.25, roca.Size.Z * 0.6), cf * CF(0, roca.Size.Y / 2, 0), MAT.Grass,
				varia(rgb(70, 120, 52), 10), { CanCollide = false })
		end
	end

	sonidoAmbiente(c, "SonidoCascada", V3(x0, yB + 3, zB), "rbxassetid://9116496581", 0.9, 260)
end

local function crearPez(padre, cf, especie)
	local m = Instance.new("Model")
	m.Name = "Pez_" .. especie.nombre
	local L = especie.largo * rnd(0.85, 1.15)
	local function elipse(nombre, tam, cfp, col)
		local p = parte(m, nombre, tam, cfp, MAT.SmoothPlastic, col, NOCOL)
		local malla = Instance.new("SpecialMesh")
		malla.MeshType = Enum.MeshType.Sphere
		malla.Parent = p
		return p
	end
	local cuerpo = elipse("Cuerpo", V3(L * 0.34, L * 0.36, L), cf, especie.cuerpo)
	elipse("Vientre", V3(L * 0.3, L * 0.2, L * 0.78), cf * CF(0, -L * 0.09, -L * 0.04), especie.vientre)
	local cola = parte(m, "Cola", V3(0.06, L * 0.32, L * 0.32), cf * CF(0, 0, L * 0.56) * CFrame.Angles(PI / 4, 0, 0),
		MAT.SmoothPlastic, oscurecer(especie.cuerpo, 0.85), NOCOL)
	cola:SetAttribute("Desfase", L * 0.56)
	parte(m, "AletaDorsal", V3(0.05, L * 0.18, L * 0.3), cf * CF(0, L * 0.18, L * 0.05) * CFrame.Angles(rad(-20), 0, 0),
		MAT.SmoothPlastic, oscurecer(especie.cuerpo, 0.8), NOCOL)
	for _, s in ipairs({ -1, 1 }) do
		parte(m, "Ojo", V3(0.1, 0.1, 0.1), cf * CF(s * L * 0.15, L * 0.06, -L * 0.36), MAT.SmoothPlastic, rgb(16, 16, 16),
			mezcla(NOCOL, { Shape = Enum.PartType.Ball }))
	end
	m.PrimaryPart = cuerpo
	m.Parent = padre
	return m
end

local ESPECIES_PEZ = {
	{ nombre = "Trucha", cuerpo = rgb(110, 122, 86), vientre = rgb(228, 176, 124), largo = 2.2 },
	{ nombre = "Carpa", cuerpo = rgb(206, 148, 56), vientre = rgb(240, 212, 140), largo = 2.6 },
	{ nombre = "Perca", cuerpo = rgb(92, 128, 92), vientre = rgb(222, 222, 170), largo = 1.7 },
	{ nombre = "Salmon", cuerpo = rgb(150, 110, 118), vientre = rgb(236, 170, 150), largo = 2.4 },
}

local function construirRio(raiz)
	local f = carpeta(raiz, "Rio")
	local limiteSur = MUNDO.JUGABLE - 30
	local function dentro(p)
		return p.Z > CASCADA.zPoza - 10 and p.Z < limiteSur
	end
	local function lejosDelPuente(p, margen)
		return math.abs(p.Z - RIO.puente.Z) > (margen or 40)
	end

	-- Juncos en las orillas (en el agua poco profunda)
	local fJuncos = carpeta(f, "Juncos")
	recorrerRio(11, function(p, dir)
		if not dentro(p) or not lejosDelPuente(p) then return end
		local lado = V3(-dir.Z, 0, dir.X)
		for _, s in ipairs({ -1, 1 }) do
			if rng:NextNumber() < 0.42 then
				local semi = semiRio(p.X, p.Z, p.Z)
				local c = p + lado * s * (semi - rnd(0.3, 2.2)) + dir * rnd(-3, 3)
				for _ = 1, rndI(5, 9) do
					local q = c + V3(rnd(-1.3, 1.3), 0, rnd(-1.3, 1.3))
					local alto = rnd(3.6, 6)
					local fondo = alturaEn(q.X, q.Z)
					local cf = CF(q.X, fondo + alto / 2, q.Z) * CFrame.Angles(rnd(-0.12, 0.12), rnd(0, PI), rnd(-0.12, 0.12))
					parte(fJuncos, "Junco", V3(0.16, alto, 0.16), cf, MAT.Grass, varia(rgb(96, 126, 60), 14), NOCOL)
					if rng:NextNumber() < 0.45 then
						-- cilindroCF ya pone el eje del cilindro en vertical
						cilindroCF(fJuncos, "Espadana", cf * CF(0, alto / 2 - 0.4, 0), 0.2, 0.9,
							MAT.Fabric, rgb(104, 70, 42), NOCOL)
					end
				end
			end
		end
	end)

	-- Nenufares en las zonas tranquilas
	local fNen = carpeta(f, "Nenufares")
	recorrerRio(17, function(p, dir)
		if not dentro(p) or not lejosDelPuente(p, 50) or rng:NextNumber() > 0.45 then return end
		local lado = V3(-dir.Z, 0, dir.X)
		local s = (rng:NextNumber() < 0.5) and -1 or 1
		local semi = semiRio(p.X, p.Z, p.Z)
		local c = p + lado * s * (semi - rnd(2.5, 5))
		for _ = 1, rndI(2, 4) do
			local q = c + V3(rnd(-2.2, 2.2), 0, rnd(-2.2, 2.2))
			local r = rnd(0.8, 1.4)
			cilindro(fNen, "Nenufar", V3(q.X, RIO.nivel + 0.04, q.Z), r, 0.06, MAT.Grass, varia(rgb(70, 132, 58), 12), NOCOL)
			if rng:NextNumber() < 0.3 then
				esfera(fNen, "FlorNenufar", V3(q.X + rnd(-0.3, 0.3), RIO.nivel + 0.25, q.Z + rnd(-0.3, 0.3)), 0.5,
					MAT.SmoothPlastic, (rng:NextNumber() < 0.5) and rgb(246, 196, 214) or rgb(250, 248, 240), NOCOL)
			end
		end
	end)

	-- Rocas en las orillas y algunas asomando en el agua
	local fRocas = carpeta(f, "Rocas")
	recorrerRio(9, function(p, dir)
		if p.Z < CASCADA.zPoza - 10 or p.Z > limiteSur + 60 or not lejosDelPuente(p, 30) then return end
		local lado = V3(-dir.Z, 0, dir.X)
		local semi = semiRio(p.X, p.Z, p.Z)
		if rng:NextNumber() < 0.38 then
			local s = (rng:NextNumber() < 0.5) and -1 or 1
			local q = p + lado * s * (semi + rnd(0.5, RIO.orilla)) + dir * rnd(-4, 4)
			local tam = rnd(1.4, 4)
			parte(fRocas, "RocaOrilla", V3(tam, tam * rnd(0.6, 0.9), tam * rnd(0.8, 1.2)),
				CF(q.X, alturaEn(q.X, q.Z) + tam * 0.2, q.Z) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
				MAT.Rock, varia(COL.Roca, 14))
		end
		if rng:NextNumber() < 0.14 then
			local q = p + lado * rnd(-semi * 0.75, semi * 0.75)
			local tam = rnd(2.5, 4.5)
			parte(fRocas, "RocaRio", V3(tam, tam * 0.8, tam * 1.1),
				CF(q.X, RIO.nivel - tam * 0.25, q.Z) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
				MAT.Slate, varia(rgb(96, 98, 102), 10))
		end
	end)

	-- Pasaderas de piedra para cruzar a pie (z = -300)
	do
		local zP = -300
		local xr = nil
		for x = -100, 300, 1 do
			local dd = distRio(x, zP)
			if dd < 1 then xr = x break end
		end
		if xr then
			local semi = semiRio(xr, zP, zP)
			local fP = carpeta(f, "Pasaderas")
			local k = -semi - 2
			while k <= semi + 2 do
				local x = xr + k + rnd(-0.3, 0.3)
				local fondo = alturaEn(x, zP)
				local tope = RIO.nivel + 0.9 + rnd(-0.15, 0.15)
				cilindro(fP, "Pasadera", V3(x, (tope + fondo) / 2 - 0.5, zP + rnd(-0.6, 0.6)), rnd(1.1, 1.4), tope - fondo + 1,
					MAT.Slate, varia(rgb(120, 118, 112), 10))
				k += 2.7
			end
		end
	end

	-- Tronco caido sobre el rio (z = -200)
	do
		local zT = -205
		local xr = nil
		for x = -100, 300, 1 do
			if distRio(x, zT) < 1 then xr = x break end
		end
		if xr then
			local semi = semiRio(xr, zT, zT)
			local largo = semi * 2 + RIO.orilla * 2 + 6
			local fT = carpeta(f, "TroncoCaido")
			local cf = CF(xr, 0.9, zT) * CFrame.Angles(0, rad(14), rad(2))
			-- cilindroCF pone el eje en vertical: se compensa para tumbar el tronco a lo largo de X
			local tumbado = CFrame.Angles(0, 0, -PI / 2)
			cilindroCF(fT, "Tronco", cf * tumbado, 1.25, largo, MAT.Wood, varia(COL.MaderaOscura, 8))
			for i = 1, 6 do
				local off = rnd(-largo / 2 + 2, largo / 2 - 2)
				parte(fT, "MusgoTronco", V3(rnd(1.5, 3), 0.3, 1.4), cf * CF(off, 1.15, rnd(-0.3, 0.3)), MAT.Grass,
					varia(rgb(76, 122, 54), 10), { CanCollide = false })
				if i <= 3 then
					segmento(fT, "Rama", (cf * CF(off, 0.6, 0)).Position, (cf * CF(off + rnd(-1, 1), 2.6, rnd(-2, 2))).Position,
						0.3, 0.3, MAT.Wood, COL.MaderaOscura)
				end
			end
			for _, s in ipairs({ -1, 1 }) do
				cilindroCF(fT, "Raices", cf * CF(s * largo / 2, 0, 0) * tumbado, 1.9, 0.6, MAT.Wood, oscurecer(COL.MaderaOscura, 0.85))
			end
		end
	end

	-- Embarcadero con barca en la orilla oeste (z = 160)
	do
		local zE = 160
		local xr = nil
		for x = -100, 300, 1 do
			if distRio(x, zE) < 1 then xr = x break end
		end
		if xr then
			local semi = semiRio(xr, zE, zE)
			local fE = carpeta(f, "Embarcadero")
			local dirOeste = V3(-1, 0, 0)
			local inicio = V3(xr, 0, zE) + dirOeste * (semi + RIO.orilla + 4)
			local fin = V3(xr, 0, zE) + dirOeste * (semi - 6)
			local largo = (inicio - fin).Magnitude
			local cfE = CFrame.lookAt((inicio + fin) / 2 + V3(0, 0.55, 0), fin + V3(0, 0.55, 0))
			for i = 0, floor(largo / 1.1) do
				parte(fE, "TablaEmbarcadero", V3(4.2, 0.25, 1.0), cfE * CF(0, 0, largo / 2 - i * 1.1 - 0.5), MAT.WoodPlanks,
					(i % 2 == 0) and COL.Madera or COL.MaderaClara)
			end
			for i = 0, 3 do
				for _, s in ipairs({ -1, 1 }) do
					local pos = (cfE * CF(s * 1.9, 0, largo / 2 - i * (largo / 3))).Position
					local fondo = math.min(alturaEn(pos.X, pos.Z), 0)
					cilindro(fE, "PosteEmbarcadero", V3(pos.X, (fondo + 1.6) / 2, pos.Z), 0.28, 1.6 - fondo + 0.6, MAT.Wood, COL.MaderaOscura)
				end
			end
			-- barca de remos amarrada
			local cfB = cfE * CF(4.6, 0, -largo / 2 + 3) * CFrame.Angles(0, rad(8), 0)
			local yB = RIO.nivel + 0.2
			local B = atajos(fE, CF(cfB.Position.X, yB, cfB.Position.Z) * cfB.Rotation)
			B.p("CascoFondo", V3(2.6, 0.3, 7), CF(0, 0, 0), MAT.WoodPlanks, COL.Madera)
			for _, s in ipairs({ -1, 1 }) do
				B.p("CascoLado", V3(0.25, 1.1, 7), CF(s * 1.35, 0.5, 0) * CFrame.Angles(0, 0, s * rad(-12)), MAT.WoodPlanks, COL.MaderaOscura)
			end
			B.w("Proa", V3(2.6, 1.1, 1.6), CF(0, 0.5, -4.3) * CFrame.Angles(0, PI, 0), MAT.WoodPlanks, COL.MaderaOscura)
			B.p("Popa", V3(2.9, 1.0, 0.25), CF(0, 0.5, 3.5), MAT.WoodPlanks, COL.MaderaOscura)
			B.p("Banco", V3(2.6, 0.2, 0.7), CF(0, 0.75, 0.4), MAT.WoodPlanks, COL.MaderaClara)
			for _, s in ipairs({ -1, 1 }) do
				B.r("Remo", V3(s * 0.6, 0.9, 0.6), V3(s * 2.8, 0.1, -1.4), 0.08, MAT.Wood, COL.MaderaClara)
			end
			segmento(fE, "Amarre", (cfB * CF(0, 1.0, -4)).Position + V3(0, yB, 0), (cfE * CF(1.9, 1.4, -largo / 2 + 1)).Position,
				0.08, 0.08, MAT.Fabric, rgb(190, 170, 130), NOCOL)
		end
	end

	-- Peces (AmbienteRio los anima en el cliente)
	local fPeces = carpeta(f, "Peces")
	local candidatos = {}
	recorrerRio(7, function(p, dir)
		if dentro(p) and lejosDelPuente(p, 25) then
			table.insert(candidatos, { p = p, dir = dir })
		end
	end)
	for i = 1, 18 do
		local c = candidatos[rndI(1, #candidatos)]
		local semi = semiRio(c.p.X, c.p.Z, c.p.Z)
		local lado = V3(-c.dir.Z, 0, c.dir.X)
		local centro = c.p + lado * rnd(-semi * 0.5, semi * 0.5) + V3(0, rnd(-4.4, -2.9), 0)
		local especie = ESPECIES_PEZ[(i % #ESPECIES_PEZ) + 1]
		local m = crearPez(fPeces, CFrame.lookAt(centro, centro + c.dir), especie)
		m:SetAttribute("Centro", centro)
		m:SetAttribute("Direccion", c.dir)
		m:SetAttribute("Rango", rnd(4, 11))
		m:SetAttribute("Velocidad", rnd(0.22, 0.55))
		m:SetAttribute("Fase", rnd(0, 2 * PI))
	end

	construirCascada(f)

	-- Rumor del agua a lo largo del rio
	for _, z in ipairs({ -470, -260, 250, 470 }) do
		local xr = nil
		for x = -100, 300, 2 do
			if distRio(x, z) < 2 then xr = x break end
		end
		if xr then
			sonidoAmbiente(f, "SonidoRio", V3(xr, RIO.nivel + 1, z), "rbxassetid://9120552418", 0.3, 75)
		end
	end
end

-- ============================================================================
-- 3. PLAZA CENTRAL, FUENTE, SPAWN Y BANCOS
-- ============================================================================
local function construirPlaza(raiz)
	local f = carpeta(raiz, "Plaza")
	local cx, cz = PLAZA.x, PLAZA.z
	local R = PLAZA.radio
	ocupar(cx, cz, R + 2)

	cilindro(f, "PlazaAdoquin", V3(cx, -0.12, cz), R, 0.4, MAT.Cobblestone, COL.Adoquin)
	cilindro(f, "PlazaPizarra", V3(cx, -0.04, cz), R * 0.76, 0.4, MAT.Slate, COL.Pizarra)
	cilindro(f, "PlazaCentro", V3(cx, 0.04, cz), R * 0.53, 0.4, MAT.Cobblestone, COL.AdoquinClaro)
	for i = 0, 7 do
		local a = i * PI / 4
		local pos = V3(cx + cos(a) * R * 0.88, 0.04, cz + sin(a) * R * 0.88)
		parte(f, "Radio" .. i, V3(2.2, 0.2, 7.5), CFrame.lookAt(pos, V3(cx, 0.04, cz)), MAT.Slate, COL.PizarraOscura)
	end
	local nBordillos = 48
	for i = 0, nBordillos - 1 do
		local a = (i / nBordillos) * 2 * PI
		local salta = false
		for _, ar in ipairs({ 0, PI / 2, PI, 3 * PI / 2, 2 * PI }) do
			if math.abs(a - ar) < 0.18 then salta = true end
		end
		if not salta then
			local pos = V3(cx + cos(a) * (R + 0.6), 0.1, cz + sin(a) * (R + 0.6))
			parte(f, "Bordillo" .. i, V3(4.4, 0.4, 1.0), CFrame.lookAt(pos, V3(cx, 0.1, cz)), MAT.Cobblestone, colPiedra())
		end
	end

	-- Farolas en el borde, entre las bocacalles y los puestos
	local farolasPlaza = carpeta(f, "Farolas")
	for _, g in ipairs({ 20, 70, 110, 160, 200, 250, 290, 340 }) do
		local a = rad(g)
		farola(farolasPlaza, cx + cos(a) * (R - 2.5), cz + sin(a) * (R - 2.5), 0)
	end

	-- Jardineras de piedra en las diagonales, delante de cada puesto
	local jard = carpeta(f, "Jardineras")
	for _, g in ipairs({ 45, 135, 225, 315 }) do
		local a = rad(g)
		local jx, jz = cx + cos(a) * (R - 7), cz + sin(a) * (R - 7)
		ModelosPlaza.jardinera(jard, CF(jx, 0, jz), g)
	end

	local fu = carpeta(f, "Fuente")
	cilindro(fu, "Base", V3(cx, 0.15, cz), 8.4, 0.5, MAT.Slate, COL.PizarraOscura)
	anillo(fu, "MuroBajo", V3(cx, 0.9, cz), 7.7, 18, 1.0, 1.0, MAT.Cobblestone, COL.RocaClara)
	anillo(fu, "Remate", V3(cx, 1.525, cz), 7.7, 18, 0.25, 1.35, MAT.Slate, COL.Pizarra)
	cilindro(fu, "Agua1", V3(cx, 0.825, cz), 7.15, 0.75, MAT.Glass, COL.Agua, { Transparency = 0.3, CanCollide = false })
	cilindro(fu, "Columna1", V3(cx, 1.825, cz), 1.6, 2.75, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Plato2", V3(cx, 3.4, cz), 4.2, 0.4, MAT.Slate, COL.Pizarra)
	anillo(fu, "Muro2_", V3(cx, 3.9, cz), 3.9, 12, 0.7, 0.7, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Agua2", V3(cx, 3.8, cz), 3.5, 0.35, MAT.Neon, rgb(110, 190, 255), { Transparency = 0.4, CanCollide = false })
	cilindro(fu, "Columna2", V3(cx, 5.1, cz), 0.75, 3.0, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Plato3", V3(cx, 6.55, cz), 2.0, 0.3, MAT.Slate, COL.Pizarra)
	anillo(fu, "Muro3_", V3(cx, 6.95, cz), 1.8, 8, 0.5, 0.4, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Agua3", V3(cx, 6.85, cz), 1.45, 0.25, MAT.Neon, rgb(110, 190, 255), { Transparency = 0.4, CanCollide = false })
	local chorro = cilindro(fu, "Chorro", V3(cx, 7.85, cz), 0.2, 1.8, MAT.Neon, rgb(150, 220, 255),
		{ Transparency = 0.35, CanCollide = false })
	esfera(fu, "GotaSuperior", V3(cx, 8.8, cz), 0.9, MAT.Neon, rgb(170, 230, 255), { Transparency = 0.3, CanCollide = false })
	luz(chorro, rgb(150, 215, 255), 1.6, 18)
	local boq = parte(fu, "Boquilla", V3(0.4, 0.2, 0.4), V3(cx, 8.9, cz), MAT.SmoothPlastic, Color3.new(1, 1, 1),
		{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 45
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(3, 5)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Acceleration = V3(0, -12, 0)
	pe.Size = NumberSequence.new(0.35, 0.1)
	pe.Transparency = NumberSequence.new(0.3, 1)
	pe.Color = ColorSequence.new(rgb(200, 235, 255))
	pe.LightEmission = 0.6
	pe.Parent = boq

	local sp = Instance.new("SpawnLocation")
	sp.Name = "SpawnPlaza"
	sp.Anchored = true
	sp.Size = V3(7, 0.3, 7)
	sp.Position = V3(cx + 13.5, 0.3, cz)
	sp.Material = MAT.Slate
	sp.Color = COL.PizarraOscura
	sp.TopSurface = Enum.SurfaceType.Smooth
	sp.Neutral = true
	sp.Duration = 0
	for _, c in ipairs(sp:GetChildren()) do
		if c:IsA("Decal") then c:Destroy() end
	end
	sp.Parent = f
	parte(f, "IncrustacionSpawn1", V3(4.6, 0.1, 0.5), V3(cx + 13.5, 0.47, cz), MAT.Metal, COL.Dorado)
	parte(f, "IncrustacionSpawn2", V3(0.5, 0.1, 4.6), V3(cx + 13.5, 0.47, cz), MAT.Metal, COL.Dorado, nil)

	local bancos = carpeta(f, "Bancos")
	for i = 0, 3 do
		local a = PI / 4 + i * PI / 2
		local pos = V3(cx + cos(a) * 19, 0.16, cz + sin(a) * 19)
		banco(bancos, CFrame.lookAt(pos, V3(cx, 0.16, cz)))
	end
end

-- ============================================================================
-- 3b. HERRERIA Y NPC HERRERO (junto a la Plaza y el camino principal)
-- ============================================================================
local function muroBloques(A, nombre, cx, cz, rotY, largo, y0, alto, esp, matA, matB, cols)
	local filas = math.max(1, floor(alto / 0.8))
	local hf = alto / filas
	local wf = CF(cx, 0, cz) * CFrame.Angles(0, rotY, 0)
	for fila = 0, filas - 1 do
		local x = -largo / 2
		local yy = y0 + (fila + 0.5) * hf
		local primero = (fila % 2 == 1)
		while x < largo / 2 - 0.05 do
			local w = rnd(1.1, 2.1)
			if primero then
				w = w * 0.5
				primero = false
			end
			if x + w > largo / 2 then w = largo / 2 - x end
			if w > 0.15 then
				A.p(nombre, V3(w - 0.06, hf - 0.05, esp + rnd(-0.08, 0.08)),
					wf * CF(x + w / 2, yy, rnd(-0.04, 0.04)),
					(rng:NextNumber() < 0.55) and matA or matB, varia(cols[rndI(1, #cols)], 8))
			end
			x = x + w
		end
	end
end

-- Espada colgada horizontal: pomo en el origen, hoja hacia +X, cara plana hacia +Z
local function espadaH(A, cf, largo, ancho, colGuarda)
	local Rz90 = CFrame.Angles(0, 0, rad(90))
	A.e("EspadaPomo", cf, 0.34, MAT.Metal, COL.Dorado)
	A.c("EspadaEmpunadura", cf * CF(0.62, 0, 0) * Rz90, 0.12, 0.95, MAT.Leather, rgb(60, 38, 24))
	for _, dx in ipairs({ 0.35, 0.62, 0.89 }) do
		A.c("EspadaAnillo", cf * CF(dx, 0, 0) * Rz90, 0.15, 0.05, MAT.Metal, COL.Hierro)
	end
	A.p("EspadaGuarda", V3(0.22, 0.9, 0.28), cf * CF(1.2, 0, 0), MAT.Metal, colGuarda)
	A.e("EspadaGuardaPunta", cf * CF(1.2, 0.47, 0), 0.2, MAT.Metal, colGuarda)
	A.e("EspadaGuardaPunta", cf * CF(1.2, -0.47, 0), 0.2, MAT.Metal, colGuarda)
	A.p("EspadaHoja", V3(largo, ancho, 0.1), cf * CF(1.3 + largo / 2, 0, 0), MAT.Metal, COL.Acero)
	A.p("EspadaFiloCentral", V3(largo - 0.2, 0.06, 0.13), cf * CF(1.3 + largo / 2 - 0.1, 0, 0), MAT.Metal, rgb(222, 228, 238))
	A.p("EspadaFilo", V3(largo, 0.04, 0.09), cf * CF(1.3 + largo / 2, ancho / 2 - 0.02, 0), MAT.Metal, rgb(236, 240, 248))
	A.p("EspadaFilo", V3(largo, 0.04, 0.09), cf * CF(1.3 + largo / 2, -ancho / 2 + 0.02, 0), MAT.Metal, rgb(236, 240, 248))
	A.w("EspadaPunta", V3(0.1, ancho, 0.5), cf * CF(1.3 + largo + 0.25, 0, 0) * CFrame.Angles(0, rad(-90), 0), MAT.Metal, COL.Acero)
end

-- Escudo heraldico en el plano XY (cara hacia +Z). tipo: 1 cruz, 2 cheurones, 3 banda
local function escudoH(A, cf, r, campo, tipo, emb)
	local Rx90 = CFrame.Angles(rad(90), 0, 0)
	A.c("EscudoTablas", cf * Rx90, r, 0.22, MAT.WoodPlanks, COL.Madera)
	A.c("EscudoCampo", cf * CF(0, 0, 0.12) * Rx90, r * 0.93, 0.05, MAT.SmoothPlastic, campo)
	for _, sx in ipairs({ -0.33, 0.33 }) do
		A.p("EscudoJunta", V3(0.035, r * 1.6, 0.03), cf * CF(sx * r, 0, 0.15), MAT.Wood, COL.MaderaOscura)
	end
	anilloXY(A, "EscudoBorde", cf * CF(0, 0, 0.06), r, 18, 0.14, 0.26, MAT.Metal, COL.Hierro)
	if tipo == 1 then
		A.p("EscudoEmblema", V3(r * 0.28, r * 1.5, 0.05), cf * CF(0, 0, 0.17), MAT.SmoothPlastic, emb)
		A.p("EscudoEmblema", V3(r * 1.5, r * 0.28, 0.05), cf * CF(0, r * 0.2, 0.17), MAT.SmoothPlastic, emb)
	elseif tipo == 2 then
		for k = 0, 1 do
			for _, sx in ipairs({ -1, 1 }) do
				A.p("EscudoEmblema", V3(r * 0.8, r * 0.2, 0.05),
					cf * CF(sx * r * 0.3, r * (0.25 - k * 0.45), 0.17) * CFrame.Angles(0, 0, rad(-sx * 35)), MAT.SmoothPlastic, emb)
			end
		end
	else
		A.p("EscudoEmblema", V3(r * 0.4, r * 1.7, 0.05), cf * CF(0, 0, 0.17) * CFrame.Angles(0, 0, rad(-40)), MAT.SmoothPlastic, emb)
		A.e("EscudoEstrella", cf * CF(r * 0.45, r * 0.5, 0.18), r * 0.22, MAT.SmoothPlastic, emb)
	end
	A.e("EscudoUmbo", cf * CF(0, 0, 0.22), r * 0.5, MAT.Metal, COL.Acero)
	A.c("EscudoUmboAro", cf * CF(0, 0, 0.14) * Rx90, r * 0.32, 0.1, MAT.Metal, COL.Hierro)
	for i = 1, 6 do
		local a = (i / 6) * 2 * PI
		A.e("EscudoRemache", cf * CF(cos(a) * r * 0.7, sin(a) * r * 0.7, 0.2), 0.12, MAT.Metal, COL.Dorado)
	end
end

local function construirHerreria(raiz)
	local f = carpeta(raiz, "Herreria")
	local hx, hz = PUESTOS.Herreria.x, PUESTOS.Herreria.z
	ocupar(hx, hz, 16)

	local baseCF = CF(hx, 0, hz) * CFrame.Angles(0, PUESTOS.Herreria.yaw, 0)
	local A = atajos(f, baseCF)
	local LADR = {
		rgb(138, 82, 62), rgb(122, 72, 56), rgb(150, 98, 74),
		rgb(112, 108, 102), rgb(128, 120, 110), rgb(98, 62, 52),
	}

	-- Plataforma de piedra con lajas
	A.p("BordilloHerreria", V3(18.6, 0.5, 14.6), CF(0, -0.02, 0), MAT.Slate, COL.PizarraOscura)
	A.p("SueloHerreria", V3(18, 0.4, 14), CF(0, 0.05, 0), MAT.Cobblestone, COL.Adoquin)
	for i = 0, 5 do
		for j = 0, 4 do
			A.p("LajaHerreria", V3(2.9, 0.1, 2.7), CF(-7.5 + i * 3.0, 0.27 + rnd(0, 0.02), -5.6 + j * 2.8),
				MAT.Cobblestone, colPiedra())
		end
	end

	-- Postes, vigas, soportes diagonales
	for _, px in ipairs({ -7.8, 7.8 }) do
		local sg = (px > 0) and 1 or -1
		A.p("PosteHerreria", V3(0.7, 6.9, 0.7), CF(px, 3.75, 5.8), MAT.Wood, COL.MaderaOscura)
		A.p("PosteHerreria", V3(0.7, 8.2, 0.7), CF(px, 4.4, -5.8), MAT.Wood, COL.MaderaOscura)
		A.p("ZocaloPoste", V3(1.1, 0.5, 1.1), CF(px, 0.55, 5.8), MAT.Cobblestone, COL.RocaOscura)
		A.p("ZocaloPoste", V3(1.1, 0.5, 1.1), CF(px, 0.55, -5.8), MAT.Cobblestone, COL.RocaOscura)
		A.s("SoporteDiagonal", V3(px, 5.4, 5.8), V3(px - sg * 1.8, 7.0, 5.8), 0.32, 0.32, MAT.Wood, COL.MaderaOscura)
		A.s("SoporteDiagonal", V3(px, 6.7, -5.8), V3(px - sg * 1.8, 8.3, -5.8), 0.32, 0.32, MAT.Wood, COL.MaderaOscura)
		A.s("VigaLateral", V3(px, 7.0, 5.8), V3(px, 8.3, -5.8), 0.6, 0.55, MAT.Wood, COL.MaderaOscura)
	end
	A.p("VigaFrontal", V3(17.2, 0.55, 0.65), CF(0, 7.0, 5.8), MAT.Wood, COL.MaderaOscura)
	A.p("VigaTrasera", V3(17.2, 0.55, 0.65), CF(0, 8.3, -5.8), MAT.Wood, COL.MaderaOscura)
	for _, cx in ipairs({ -6, -3, 0, 3, 6 }) do
		A.s("Cabio", V3(cx, 7.05, 5.8), V3(cx, 8.35, -5.8), 0.3, 0.3, MAT.Wood, COL.MaderaOscura)
	end

	-- Tejado de pizarra con hileras
	local roofF = baseCF * CF(0, 8.17, 0) * CFrame.Angles(rad(6.4), 0, 0)
	parte(f, "TejadoHerreria", V3(19.2, 0.45, 13.3), roofF, MAT.Slate, COL.PizarraOscura)
	for i = 0, 5 do
		parte(f, "TejaFila", V3(19.0, 0.14, 2.35), roofF * CF(0, 0.28 + 0.02 * (i % 2), -5.5 + i * 2.2),
			MAT.Slate, varia(COL.Pizarra, 8))
	end
	parte(f, "CumbreraTejado", V3(19.4, 0.35, 0.7), roofF * CF(0, 0.35, -6.5), MAT.Slate, COL.PizarraOscura)
	parte(f, "FaldonTejado", V3(19.2, 0.5, 0.25), roofF * CF(0, -0.05, 6.6), MAT.Wood, COL.MaderaOscura)

	-- Muro trasero de ladrillo y piedra con entramado superior y cruces de San Andres
	muroBloques(A, "LadrilloMuro", 0, -5.5, 0, 16.4, 0.3, 5.0, 0.9, MAT.Brick, MAT.Cobblestone, LADR)
	A.p("TabiqueSuperior", V3(15.8, 2.95, 0.45), CF(0, 6.78, -5.6), MAT.WoodPlanks, oscurecer(COL.Madera, 0.7))
	for _, x in ipairs({ -7.8, -3.9, 0, 3.9, 7.8 }) do
		A.p("MontanteEntramado", V3(0.45, 3.0, 0.3), CF(x, 6.8, -5.3), MAT.Wood, COL.MaderaOscura)
	end
	A.p("SoleraEntramado", V3(16.2, 0.4, 0.35), CF(0, 5.35, -5.3), MAT.Wood, COL.MaderaOscura)
	for _, xa in ipairs({ -7.8, -3.9, 0, 3.9 }) do
		A.s("CruzSanAndres", V3(xa + 0.2, 5.5, -5.3), V3(xa + 3.7, 8.2, -5.3), 0.2, 0.3, MAT.Wood, COL.MaderaOscura)
		A.s("CruzSanAndres", V3(xa + 3.7, 5.5, -5.3), V3(xa + 0.2, 8.2, -5.3), 0.2, 0.3, MAT.Wood, COL.MaderaOscura)
	end
	for _ = 1, 8 do
		A.p("GrietaMuro", V3(0.05, rnd(0.7, 1.8), 0.06), CF(rnd(-7.5, 7.5), rnd(0.8, 4.8), -4.97) * CFrame.Angles(0, 0, rnd(-0.5, 0.5)),
			MAT.Slate, rgb(30, 26, 26))
	end
	A.p("HollinMuro", V3(3.2, 2.2, 0.04), CF(-4.5, 3.9, -4.96), MAT.SmoothPlastic, rgb(20, 18, 18), { Transparency = 0.35, CanCollide = false })
	for _, p in ipairs({ { -7.9, -4.3 }, { -1.5, -4.4 }, { 2.0, -4.6 }, { 8.2, -4.5 }, { -2.3, -4.1 } }) do
		local h = rnd(0.35, 0.55)
		A.p("BloqueSuelto", V3(rnd(0.5, 0.9), h, rnd(0.5, 0.8)), CF(p[1], 0.32 + h / 2, p[2]) * CFrame.Angles(0, rnd(0, PI), 0),
			MAT.Cobblestone, colPiedra())
	end

	-- Fragua: nucleo + bloques + repisa con foso de brasas
	A.p("FraguaNucleo", V3(4.4, 2.6, 3.2), CF(-4.5, 1.6, -3.5), MAT.Cobblestone, COL.RocaOscura)
	muroBloques(A, "FraguaBloque", -4.5, -1.85, 0, 4.6, 0.3, 2.5, 0.5, MAT.Cobblestone, MAT.Brick, LADR)
	muroBloques(A, "FraguaBloque", -6.85, -3.5, rad(90), 3.4, 0.3, 2.5, 0.5, MAT.Cobblestone, MAT.Brick, LADR)
	muroBloques(A, "FraguaBloque", -2.15, -3.5, rad(90), 3.4, 0.3, 2.5, 0.5, MAT.Cobblestone, MAT.Brick, LADR)
	A.p("FraguaRepisa", V3(0.9, 0.3, 3.4), CF(-6.35, 2.95, -3.5), MAT.Slate, COL.PizarraOscura)
	A.p("FraguaRepisa", V3(0.9, 0.3, 3.4), CF(-2.65, 2.95, -3.5), MAT.Slate, COL.PizarraOscura)
	A.p("FraguaRepisa", V3(2.8, 0.3, 0.8), CF(-4.5, 2.95, -2.2), MAT.Slate, COL.PizarraOscura)
	A.p("FraguaRepisa", V3(2.8, 0.3, 0.8), CF(-4.5, 2.95, -4.8), MAT.Slate, COL.PizarraOscura)
	A.p("CarbonLecho", V3(2.7, 0.3, 1.7), CF(-4.5, 3.0, -3.5), MAT.Slate, rgb(22, 20, 20))
	for _ = 1, 10 do
		local s = rnd(0.28, 0.5)
		A.p("Carbon", V3(s, s * 0.8, s), CF(-4.5 + rnd(-1.2, 1.2), 3.25, -3.5 + rnd(-0.7, 0.7)) * CFrame.Angles(rnd(0, PI), rnd(0, PI), 0),
			MAT.Slate, rgb(24, 22, 22), { CanCollide = false })
	end
	local brasas = A.p("BrasasFragua", V3(2.4, 0.15, 1.4), CF(-4.5, 3.22, -3.5), MAT.Neon, COL.Fuego, { CanCollide = false })
	for i = 1, 7 do
		A.p("AscuaFragua", V3(0.24, 0.2, 0.24), CF(-4.5 + rnd(-1.0, 1.0), 3.38, -3.5 + rnd(-0.55, 0.55)) * CFrame.Angles(0, rnd(0, PI), 0),
			MAT.Neon, (i % 2 == 0) and rgb(255, 176, 40) or rgb(255, 92, 30), { CanCollide = false })
	end
	fuego(brasas, 4, 9)
	luz(brasas, rgb(255, 145, 50), 2.2, 24)
	A.p("CampanaBase", V3(4.6, 0.5, 3.4), CF(-4.5, 4.4, -3.5), MAT.Slate, COL.PizarraOscura)
	A.p("CampanaMedia", V3(3.4, 1.5, 2.6), CF(-4.5, 5.4, -3.7), MAT.Slate, COL.PizarraOscura)
	A.p("CampanaTope", V3(2.2, 1.3, 1.9), CF(-4.5, 6.8, -4.0), MAT.Cobblestone, COL.RocaOscura)
	A.p("PilarCampana", V3(0.5, 1.4, 0.5), CF(-6.5, 3.8, -2.0), MAT.Cobblestone, COL.RocaOscura)
	A.p("PilarCampana", V3(0.5, 1.4, 0.5), CF(-2.5, 3.8, -2.0), MAT.Cobblestone, COL.RocaOscura)
	local chim = A.p("ChimeneaFragua", V3(1.6, 4.4, 1.6), CF(-4.5, 9.2, -4.2), MAT.Cobblestone, COL.RocaOscura)
	A.p("ChimeneaRemate", V3(2.2, 0.3, 2.2), CF(-4.5, 11.5, -4.2), MAT.Slate, COL.PizarraOscura)
	local humo = Instance.new("Smoke")
	humo.Size = 6
	humo.Opacity = 0.35
	humo.RiseVelocity = 4
	humo.Color = rgb(120, 120, 120)
	humo.Parent = chim

	-- Fuelle de cuero y madera junto a la fragua
	A.p("FuelleCaballete", V3(1.8, 0.7, 0.9), CF(-7.9, 0.65, -3.0), MAT.Wood, COL.MaderaOscura)
	A.p("FuelleTablaInferior", V3(2.0, 0.12, 1.1), CF(-7.9, 1.05, -3.0), MAT.WoodPlanks, COL.Madera)
	for i = 0, 3 do
		A.p("FuellePliegue", V3(1.9 - i * 0.05, 0.1, 1.0), CF(-7.9, 1.15 + i * 0.13, -3.0), MAT.Leather,
			(i % 2 == 0) and rgb(96, 62, 38) or rgb(70, 44, 28))
	end
	A.p("FuelleTablaSuperior", V3(2.0, 0.12, 1.1), CF(-7.9, 1.72, -3.0) * CFrame.Angles(0, 0, rad(-7)), MAT.WoodPlanks, COL.Madera)
	A.s("FuelleMango", V3(-8.7, 1.8, -3.0), V3(-8.9, 2.8, -3.0), 0.15, 0.15, MAT.Wood, COL.MaderaOscura)
	A.c("FuelleTobera", CF(-6.7, 1.15, -3.0) * CFrame.Angles(0, 0, rad(90)), 0.13, 0.9, MAT.Metal, COL.Hierro)

	-- Yunque detallado sobre tocon
	A.c("ToconYunque", CF(-0.6, 1.1, -1.6), 1.05, 1.6, MAT.Wood, COL.MaderaOscura)
	A.c("AroTocon", CF(-0.6, 0.6, -1.6), 1.08, 0.1, MAT.Metal, COL.Hierro)
	A.c("AroTocon", CF(-0.6, 1.5, -1.6), 1.08, 0.1, MAT.Metal, COL.Hierro)
	A.p("YunqueBase", V3(1.7, 0.35, 1.0), CF(-0.6, 2.075, -1.6), MAT.Metal, COL.Hierro)
	A.p("YunqueCintura", V3(0.95, 0.55, 0.62), CF(-0.6, 2.52, -1.6), MAT.Metal, COL.Hierro)
	A.p("YunqueMesa", V3(3.0, 0.42, 1.0), CF(-0.6, 3.0, -1.6), MAT.Metal, COL.Acero)
	A.p("YunqueSuperficie", V3(2.98, 0.04, 0.96), CF(-0.6, 3.22, -1.6), MAT.Metal, rgb(200, 206, 216))
	for i = 0, 5 do
		A.c("YunqueCuerno", CF(1.1 + i * 0.38, 3.0, -1.6) * CFrame.Angles(0, 0, rad(90)), 0.44 - i * 0.055, 0.4, MAT.Metal, COL.Acero)
	end
	A.p("YunqueEspiga", V3(0.7, 0.36, 0.82), CF(-2.35, 3.0, -1.6), MAT.Metal, COL.Acero)
	A.p("YunqueEspiga", V3(0.5, 0.3, 0.6), CF(-2.8, 3.0, -1.6), MAT.Metal, COL.Acero)
	A.p("YunqueAgujero", V3(0.2, 0.05, 0.2), CF(-1.6, 3.23, -1.6), MAT.Metal, rgb(20, 20, 22))

	-- Barriles con aros: agua de temple y herramientas
	barrilD(A, 1.0, 0.3, -3.4, 0.9, 2.1, { agua = true })
	barrilD(A, 8.0, 0.3, -3.4, 0.8, 1.9, { herramientas = true, col = oscurecer(COL.Madera, 0.8) })

	-- Armero con 4 espadas
	for _, x in ipairs({ 3.6, 6.6 }) do
		A.p("ArmeroRiel", V3(0.3, 4.4, 0.22), CF(x, 3.1, -4.85), MAT.Wood, COL.MaderaOscura)
	end
	local largos = { 2.6, 2.9, 2.4, 3.0 }
	local anchos = { 0.46, 0.4, 0.55, 0.42 }
	local guardas = { COL.Dorado, COL.Acero, COL.Hierro, COL.Dorado }
	for i = 0, 3 do
		local y = 1.7 + i * 0.85
		espadaH(A, CF(2.8, y, -4.5), largos[i + 1], anchos[i + 1], guardas[i + 1])
		for _, x in ipairs({ 3.6, 6.6 }) do
			A.c("ArmeroClavija", CF(x, y - 0.3, -4.55) * CFrame.Angles(rad(90), 0, 0), 0.07, 0.45, MAT.Wood, COL.MaderaOscura)
		end
	end

	-- Escudos heraldicos
	escudoH(A, CF(2.4, 1.62, 2.55) * CFrame.Angles(rad(-14), 0, 0), 1.3, rgb(160, 34, 38), 1, COL.Dorado)
	escudoH(A, CF(5.9, 1.5, 2.5) * CFrame.Angles(rad(-10), 0, 0), 1.1, rgb(40, 66, 150), 2, rgb(236, 230, 214))
	escudoH(A, CF(7.8, 4.4, 6.3), 0.85, rgb(44, 108, 62), 3, rgb(236, 230, 214))

	-- Mostrador con lingotes
	A.p("MostradorHerreria", V3(5.6, 1.7, 1.5), CF(4.2, 1.15, 1.4), MAT.WoodPlanks, COL.Madera)
	A.p("MostradorTapa", V3(6.0, 0.16, 1.9), CF(4.2, 2.08, 1.4), MAT.Wood, COL.MaderaOscura)
	for _, x in ipairs({ 2.1, 4.2, 6.3 }) do
		A.p("MostradorPanel", V3(1.7, 1.1, 0.1), CF(x, 1.15, 2.17), MAT.Wood, COL.MaderaOscura)
	end
	for fila = 0, 2 do
		for k = 0, 2 - fila do
			A.p("Lingote", V3(0.9, 0.28, 0.45), CF(2.6 + k * 0.95 + fila * 0.47, 2.3 + fila * 0.28, 1.4), MAT.Metal, varia(COL.Acero, 10))
		end
	end

	-- Herramientas colgadas: tenazas, martillos y sierra
	A.p("RielHerramientas", V3(4.2, 0.2, 0.28), CF(0.1, 4.55, -4.82), MAT.Wood, COL.MaderaOscura)
	A.s("Tenaza", V3(-1.4, 4.3, -4.55), V3(-1.02, 2.0, -4.55), 0.1, 0.13, MAT.Metal, COL.Hierro)
	A.s("Tenaza", V3(-1.0, 4.3, -4.55), V3(-1.38, 2.0, -4.55), 0.1, 0.13, MAT.Metal, COL.Hierro)
	A.e("TenazaPivote", CF(-1.2, 3.15, -4.55), 0.16, MAT.Metal, COL.Acero)
	for _, x in ipairs({ 0.1, 0.9 }) do
		A.s("MartilloColgado", V3(x, 2.3, -4.6), V3(x, 4.1, -4.6), 0.14, 0.14, MAT.Wood, COL.MaderaOscura)
		A.p("MartilloColgadoCabeza", V3(0.6, 0.4, 0.45), CF(x, 4.3, -4.6), MAT.Metal, COL.Hierro)
		A.p("MartilloColgadoCara", V3(0.12, 0.46, 0.5), CF(x + 0.34, 4.3, -4.6), MAT.Metal, COL.Acero)
	end
	A.p("SierraHoja", V3(0.04, 1.7, 0.5), CF(1.9, 3.3, -4.7), MAT.Metal, COL.Acero)
	A.p("SierraDientes", V3(0.06, 1.7, 0.1), CF(1.9, 3.3, -4.42), MAT.Metal, rgb(120, 124, 132))
	A.p("SierraMango", V3(0.2, 0.8, 0.2), CF(1.9, 4.45, -4.7), MAT.Wood, COL.MaderaOscura)
	for _, x in ipairs({ -1.2, 0.5, 1.9 }) do
		A.c("ClavijaHerramienta", CF(x, 4.4, -4.65) * CFrame.Angles(rad(90), 0, 0), 0.07, 0.4, MAT.Metal, COL.Hierro)
	end

	-- Faroles colgantes
	farolColgante(A, -2.5, 3.5, 7.55, 1.5)
	farolColgante(A, 5.5, 3.5, 7.55, 1.5)

	-- Sacos de carbon y lingotes en el suelo
	sacoD(A, -7.8, 0.32, 0.4, 1.0, rgb(52, 46, 42), 0.3)
	sacoD(A, -6.7, 0.32, 0.9, 0.95, rgb(60, 52, 46), -0.4)
	sacoD(A, -7.3, 1.1, 0.6, 0.85, rgb(46, 42, 40), 0.8)
	for k = 0, 2 do
		A.p("CarbonDerramado", V3(0.3, 0.25, 0.3), CF(-5.9 + k * 0.4, 0.45, 1.5 + rnd(-0.2, 0.2)) * CFrame.Angles(rnd(0, PI), rnd(0, PI), 0),
			MAT.Slate, rgb(24, 22, 22))
	end
	for fila = 0, 2 do
		for k = 0, 2 - fila do
			A.p("Lingote", V3(0.9, 0.28, 0.45), CF(-5.2 + k * 0.95 + fila * 0.47, 0.45 + fila * 0.28, 3.6), MAT.Metal, varia(COL.Acero, 10))
		end
	end

	-- Cartel exterior con brazo y cadenas
	A.p("PosteCartel", V3(0.35, 4.6, 0.35), CF(7.8, 2.5, 6.8), MAT.Wood, COL.MaderaOscura)
	A.p("BrazoCartel", V3(3.4, 0.2, 0.2), CF(6.1, 4.7, 6.8), MAT.Wood, COL.MaderaOscura)
	A.s("SoporteCartel", V3(7.8, 3.7, 6.8), V3(6.2, 4.65, 6.8), 0.14, 0.18, MAT.Wood, COL.MaderaOscura)
	local tablaCartel = A.p("TablaCartel", V3(3.6, 1.2, 0.22), CF(6.2, 3.95, 6.8), MAT.WoodPlanks, COL.MaderaClara)
	for _, x in ipairs({ 4.7, 7.5 }) do
		A.p("CadenaCartel", V3(0.06, 0.3, 0.06), CF(x, 4.55, 6.8), MAT.Metal, COL.Hierro)
	end
	rotular(tablaCartel, "LetreroHerreria", "HERRERÍA", rgb(44, 26, 12))

	-- NPC Herrero (mira hacia el frente del edificio, +Z local)
	construirNPC({
		nombre = "NPC_Herrero",
		cf = baseCF * CF(-0.8, 3.33, 1.8) * CFrame.Angles(0, PI, 0),
		estilo = "herrero",
		prompt = "HablarHerrero",
		accion = "Forjar y Mejorar",
		objeto = "Herrero",
		etiqueta = "EtiquetaHerrero",
		texto = "HERRERO",
	})
end

-- ============================================================================
-- 3c. TIENDA DEL MERCADER (noreste de la plaza), frente +Z hacia el centro de la plaza
-- ============================================================================
local function construirTiendaMercader(raiz)
	local f = carpeta(raiz, "TiendaMercader")
	local cx, cz = PUESTOS.Mercader.x, PUESTOS.Mercader.z
	local baseCF = CF(cx, 0, cz) * CFrame.Angles(0, PUESTOS.Mercader.yaw, 0)
	ocupar(cx, cz, 10)
	local extra = baseCF:PointToWorldSpace(V3(8, 0, 4.5))
	ocupar(extra.X, extra.Z, 3)
	local A = atajos(f, baseCF)
	local Ad = atajos(f, baseCF, { CanCollide = false })

	-- Plataforma de madera y escalon
	for i = 0, 9 do
		A.p("TablonPlataforma", V3(1.3, 0.3, 10), CF(-5.85 + i * 1.3, 0.2, 0), MAT.WoodPlanks, (i % 2 == 0) and COL.Madera or COL.MaderaClara)
	end
	A.p("EscalonTienda", V3(6, 0.2, 1.2), CF(0, 0.1, 5.6), MAT.WoodPlanks, COL.Madera)

	-- 4 postes con vigas
	for _, px in ipairs({ -6, 6 }) do
		A.p("PosteTienda", V3(0.5, 5.8, 0.5), CF(px, 3.25, 4.5), MAT.Wood, COL.MaderaOscura)
		A.p("PosteTienda", V3(0.5, 7.65, 0.5), CF(px, 4.175, -4.5), MAT.Wood, COL.MaderaOscura)
		A.s("VigaLateralTienda", V3(px, 6.0, 4.5), V3(px, 8.0, -4.5), 0.4, 0.4, MAT.Wood, COL.MaderaOscura)
		A.s("RiostraTienda", V3(px, 4.6, 4.5), V3(px + ((px > 0) and -1.3 or 1.3), 6.0, 4.5), 0.25, 0.25, MAT.Wood, COL.MaderaOscura)
	end
	A.p("VigaFrontalTienda", V3(13, 0.4, 0.4), CF(0, 6.0, 4.5), MAT.Wood, COL.MaderaOscura)
	A.p("VigaTraseraTienda", V3(13, 0.4, 0.4), CF(0, 8.0, -4.5), MAT.Wood, COL.MaderaOscura)

	-- Toldo a rayas rojo y crema con volante festoneado
	local ROJO, CREMA = rgb(176, 44, 40), rgb(236, 224, 192)
	local ang = rad(12.5)
	for i = 0, 8 do
		local x = -5.76 + 1.44 * i
		local col = (i % 2 == 0) and ROJO or CREMA
		Ad.p("ToldoFranja", V3(1.44, 0.12, 10.76), CF(x, 7.14, 0.55) * CFrame.Angles(ang, 0, 0), MAT.Fabric, col)
		Ad.p("ToldoVolante", V3(1.42, 0.55, 0.1), CF(x, 5.68, 5.85), MAT.Fabric, col)
		Ad.c("ToldoFeston", CF(x, 5.4, 5.85) * CFrame.Angles(rad(90), 0, 0), 0.71, 0.1, MAT.Fabric, col)
	end

	-- Panel trasero y estanterias con pociones
	A.p("PanelTrasero", V3(12.4, 6.6, 0.4), CF(0, 3.65, -4.8), MAT.WoodPlanks, oscurecer(COL.Madera, 0.75))
	local COLORES = { rgb(206, 44, 48), rgb(60, 200, 86), rgb(60, 120, 236), rgb(160, 72, 224), rgb(240, 170, 40) }
	local function pocion(x, y, z, k, esfera)
		local col = COLORES[(k % #COLORES) + 1]
		local liq
		if esfera then
			Ad.e("FrascoVidrio", CF(x, y + 0.36, z), 0.72, MAT.Glass, rgb(210, 230, 240), { Transparency = 0.55 })
			liq = Ad.e("FrascoLiquido", CF(x, y + 0.3, z), 0.52, MAT.Neon, col)
			Ad.c("FrascoCuello", CF(x, y + 0.82, z), 0.1, 0.3, MAT.Glass, rgb(210, 230, 240), { Transparency = 0.5 })
		else
			Ad.c("FrascoVidrio", CF(x, y + 0.35, z), 0.27, 0.7, MAT.Glass, rgb(210, 230, 240), { Transparency = 0.55 })
			liq = Ad.c("FrascoLiquido", CF(x, y + 0.3, z), 0.22, 0.5, MAT.Neon, col)
			Ad.c("FrascoCuello", CF(x, y + 0.82, z), 0.1, 0.25, MAT.Glass, rgb(210, 230, 240), { Transparency = 0.5 })
		end
		Ad.c("FrascoCorcho", CF(x, y + 1.0, z), 0.12, 0.14, MAT.Wood, rgb(176, 130, 84))
		if k % 6 == 0 then luz(liq, col, 0.8, 8) end
	end
	local k = 0
	for _, y in ipairs({ 2.4, 3.7, 5.0 }) do
		A.p("Estante", V3(12, 0.16, 1.1), CF(0, y, -4.15), MAT.WoodPlanks, COL.Madera)
		for _, sx in ipairs({ -5.6, 0, 5.6 }) do
			A.p("EstanteSoporte", V3(0.18, 0.6, 0.9), CF(sx, y - 0.38, -4.15), MAT.Wood, COL.MaderaOscura)
		end
		for i = 0, 6 do
			k = k + 1
			pocion(-5.1 + i * 1.7, y + 0.08, -4.15, k, (i + math.floor(y)) % 3 == 0)
		end
	end

	-- Mostrador de madera con paneles
	A.p("Mostrador", V3(9, 1.7, 1.4), CF(0, 1.2, 2.6), MAT.WoodPlanks, COL.Madera)
	A.p("MostradorTablero", V3(9.6, 0.18, 1.9), CF(0, 2.14, 2.6), MAT.Wood, COL.MaderaOscura)
	for i = 0, 3 do
		A.p("MostradorPanel", V3(2.0, 1.2, 0.1), CF(-3.3 + i * 2.2, 1.2, 3.33), MAT.Wood, COL.MaderaOscura)
		A.p("MostradorMarco", V3(1.7, 0.9, 0.06), CF(-3.3 + i * 2.2, 1.2, 3.38), MAT.WoodPlanks, COL.MaderaClara)
	end
	-- balanza
	A.p("BalanzaBase", V3(0.9, 0.15, 0.55), CF(-2.5, 2.3, 2.6), MAT.Metal, COL.Hierro, { CanCollide = false })
	A.p("BalanzaColumna", V3(0.1, 1.5, 0.1), CF(-2.5, 3.1, 2.6), MAT.Metal, COL.Dorado, { CanCollide = false })
	A.p("BalanzaBrazo", V3(2.4, 0.08, 0.08), CF(-2.5, 3.85, 2.6) * CFrame.Angles(0, 0, rad(4)), MAT.Metal, COL.Dorado, { CanCollide = false })
	for _, s in ipairs({ -1, 1 }) do
		local px = -2.5 + s * 1.2
		local py = 3.85 + s * (-0.05)
		A.s("BalanzaCadena", V3(px, py, 2.6), V3(px, 2.95, 2.6), 0.03, 0.03, MAT.Metal, COL.Dorado, { CanCollide = false })
		A.c("BalanzaPlato", CF(px, 2.9, 2.6), 0.5, 0.06, MAT.Metal, COL.Dorado, { CanCollide = false })
	end
	A.c("BalanzaPeso", CF(-1.3, 2.97, 2.6), 0.16, 0.12, MAT.Metal, COL.Hierro, { CanCollide = false })
	-- libro de cuentas, monedas, tintero
	A.p("LibroCuentasTapa", V3(0.9, 0.12, 1.2), CF(0.8, 2.3, 2.6) * CFrame.Angles(0, rad(15), 0), MAT.Leather, rgb(110, 30, 34), { CanCollide = false })
	A.p("LibroCuentasPaginas", V3(0.82, 0.1, 1.1), CF(0.8, 2.4, 2.6) * CFrame.Angles(0, rad(15), 0), MAT.SmoothPlastic, rgb(238, 228, 200), { CanCollide = false })
	for i = 0, 5 do
		A.c("Moneda", CF(2.2, 2.26 + i * 0.05, 2.6), 0.2, 0.05, MAT.Metal, COL.Dorado, { CanCollide = false })
	end
	A.p("BolsaMostrador", V3(0.6, 0.6, 0.5), CF(3.2, 2.55, 2.5), MAT.Fabric, rgb(126, 86, 44), { Shape = Enum.PartType.Ball, CanCollide = false })
	A.c("Tintero", CF(1.6, 2.35, 2.9), 0.14, 0.2, MAT.Glass, rgb(20, 20, 40), { CanCollide = false })
	A.s("Pluma", V3(1.6, 2.45, 2.9), V3(1.9, 3.0, 2.8), 0.04, 0.04, MAT.SmoothPlastic, rgb(240, 236, 220), { CanCollide = false })

	-- cajas, sacos, barril y rollos de tela
	cajaD(A, CF(-5.0, 1.05, -1.2), 1.6, 1.4, 1.4, COL.Madera)
	cajaD(A, CF(-5.0, 1.05, 0.5), 1.5, 1.4, 1.4, COL.MaderaClara)
	cajaD(A, CF(-5.0, 2.45, -1.2) * CFrame.Angles(0, rad(15), 0), 1.3, 1.2, 1.3, COL.Madera)
	sacoD(A, 5.0, 0.35, -0.6, 1.0, rgb(196, 176, 130), 0.2)
	sacoD(A, 5.2, 0.35, 0.7, 0.95, rgb(188, 168, 124), -0.5)
	sacoD(A, 5.1, 1.2, 0.0, 0.85, rgb(200, 180, 134), 0.9)
	for i = 1, 5 do
		A.e("GranoDerramado", CF(4.4 + rnd(-0.3, 0.3), 0.4, 1.4 + rnd(-0.3, 0.3)), 0.12, MAT.SmoothPlastic, rgb(220, 190, 90), { CanCollide = false })
	end
	barrilD(A, 5.2, 0.35, -2.7, 0.75, 1.6, {})
	local TELAS = { rgb(170, 40, 50), rgb(40, 80, 150), rgb(46, 120, 70), rgb(210, 170, 60) }
	for i = 1, 4 do
		local rx, rz = -5.6 + ((i % 2 == 0) and 0.0 or 0.0), 3.0 + i * 0.5
		A.c("RolloTela", CF(rx, 1.25, rz), 0.38, 1.8, MAT.Fabric, TELAS[i])
		A.c("RolloTelaTapa", CF(rx, 2.16, rz), 0.2, 0.03, MAT.Fabric, oscurecer(TELAS[i], 1.3), { CanCollide = false })
	end

	-- faroles colgantes
	farolColgante(Ad, -4.6, 3.9, 6.25, 0.9)
	farolColgante(Ad, 4.6, 3.9, 6.25, 0.9)
	farolColgante(Ad, 3.5, -1.5, 7.45, 1.6)

	-- cartel colgante con SurfaceGui
	A.s("BrazoCartelTienda", V3(6, 5.4, 4.5), V3(9.4, 5.4, 4.5), 0.2, 0.2, MAT.Wood, COL.MaderaOscura)
	A.s("SoporteCartelTienda", V3(6, 4.4, 4.5), V3(7.4, 5.35, 4.5), 0.14, 0.14, MAT.Wood, COL.MaderaOscura)
	local tabla = A.p("CartelMercader", V3(3.4, 1.2, 0.2), CF(7.9, 4.55, 4.5), MAT.WoodPlanks, rgb(150, 100, 56), { CanCollide = false })
	for _, x in ipairs({ 6.8, 9.0 }) do
		cadenaColgante(Ad, V3(x, 5.3, 4.5), V3(x, 5.15, 4.5), 0, 2, 0.04, MAT.Metal, COL.Hierro)
	end
	rotular(tabla, "LetreroMercader", "MERCADER", rgb(44, 20, 10))

	construirNPC({
		nombre = "NPC_Mercader",
		cf = baseCF * CF(0, 3.35, 0.2) * CFrame.Angles(0, PI, 0),
		estilo = "mercader",
		prompt = "HablarMercader",
		accion = "Comerciar",
		objeto = "Mercader",
		etiqueta = "EtiquetaMercader",
		texto = "MERCADER",
	})
end

-- ============================================================================
-- 3d. PUESTO DEL CAZADOR (suroeste de la plaza). El FRENTE (+Z local) mira al centro de la plaza.
--     Sus arboles se trasladaron a los campamentos Goblin y Bandido (ARBOLES_CAZADOR).
-- ============================================================================
local function construirZonaCazador(raiz)
	local f = carpeta(raiz, "ZonaCazador")
	local cx, cz = PUESTOS.Cazador.x, PUESTOS.Cazador.z
	ocupar(cx, cz, 14)
	local baseCF = CF(cx, 0, cz) * CFrame.Angles(0, PUESTOS.Cazador.yaw, 0)
	local A = atajos(f, baseCF)

	-- Tienda de campana (tipi) de pieles
	do
		local tx, tz, R, H, n = -6.5, -3.5, 3.4, 6.2, 9
		local T = atajos(f, baseCF * CF(tx, 0, tz))
		local L = sqrt(R * R + H * H)
		local w = 2 * R * math.sin(PI / n) * 1.04
		local PIELES = { rgb(150, 110, 76), rgb(170, 130, 90), rgb(120, 88, 60), rgb(190, 160, 120) }
		for i = 0, n - 1 do
			local a = PI / 2 + i * (2 * PI / n)
			local d = V3(cos(a), 0, sin(a))
			local t = V3(-sin(a), 0, cos(a))
			local s = V3(-R * cos(a), H, -R * sin(a)).Unit
			local pcf = CFrame.fromMatrix(d * (R / 2) + V3(0, H / 2, 0), t, s)
			if i == 0 then
				T.p("TipiPuertaInterior", V3(w * 0.8, L * 0.92, 0.1), pcf * CF(0, -L * 0.04, 0.05), MAT.Fabric, rgb(24, 18, 14), { CanCollide = false })
				T.p("TipiPuertaFaldon", V3(w * 0.5, L * 0.75, 0.1), pcf * CF(w * 0.5, -L * 0.1, -0.2) * CFrame.Angles(0, rad(35), 0),
					MAT.Fabric, PIELES[2], { CanCollide = false })
			else
				T.p("TipiPiel", V3(w, L, 0.12), pcf, MAT.Fabric, PIELES[(i % #PIELES) + 1], { CanCollide = false })
				if i % 3 == 0 then
					T.p("TipiSimbolo", V3(0.5, 0.5, 0.03), pcf * CF(0, rnd(-1.2, 1.2), -0.08), MAT.SmoothPlastic, rgb(110, 40, 30), { CanCollide = false })
				end
			end
		end
		for j = 0, 5 do
			local a = j * (2 * PI / 6) + rnd(-0.2, 0.2)
			local pb = V3(cos(a) * R * 1.05, 0, sin(a) * R * 1.05)
			local pe = V3(-cos(a) * R * 0.3, H * 1.3, -sin(a) * R * 0.3)
			T.r("TipiPoste", pb, pe, 0.1, MAT.Wood, COL.MaderaClara, { CanCollide = false })
		end
		T.c("TipiBase", CF(0, 0.05, 0), R * 1.06, 0.1, MAT.Ground, COL.Tierra, { CanCollide = false })
	end

	-- Pieles estiradas en bastidores
	local function bastidor(x, z, rot, col)
		local B = atajos(f, baseCF * CF(x, 0, z) * CFrame.Angles(0, rot, 0))
		for _, sx in ipairs({ -1.0, 1.0 }) do
			B.p("BastidorPoste", V3(0.18, 3.2, 0.18), CF(sx, 1.6, 0), MAT.Wood, COL.MaderaOscura)
		end
		B.p("BastidorSup", V3(2.3, 0.15, 0.15), CF(0, 3.0, 0), MAT.Wood, COL.MaderaOscura)
		B.p("BastidorInf", V3(2.3, 0.15, 0.15), CF(0, 0.7, 0), MAT.Wood, COL.MaderaOscura)
		B.p("PielEstirada", V3(1.6, 2.0, 0.1), CF(0, 1.85, 0), MAT.Fabric, col, { CanCollide = false })
		B.p("PielMancha", V3(0.6, 0.5, 0.12), CF(0.3, 2.1, 0), MAT.Fabric, oscurecer(col, 0.7), { CanCollide = false })
		B.p("PielMancha", V3(0.5, 0.4, 0.12), CF(-0.4, 1.4, 0), MAT.Fabric, oscurecer(col, 1.25), { CanCollide = false })
		for i = 0, 5 do
			local x = -0.7 + i * 0.28
			B.r("PielCuerda", V3(x, 2.85, 0.05), V3(x + 0.05, 3.0, 0), 0.025, MAT.Fabric, rgb(180, 150, 100), { CanCollide = false })
			B.r("PielCuerda", V3(x, 0.85, 0.05), V3(x + 0.05, 0.7, 0), 0.025, MAT.Fabric, rgb(180, 150, 100), { CanCollide = false })
		end
	end
	bastidor(-10.2, 2.0, rad(90), rgb(140, 100, 66))
	bastidor(-8.0, 7.2, 0, rgb(120, 112, 100))

	-- Diana de tiro con anillos sobre caballete y flechas clavadas
	do
		local D = atajos(f, baseCF * CF(8.2, 0, -2.0) * CFrame.Angles(0, rad(-90), 0))
		D.r("DianaPata", V3(-1.1, 0, 0.9), V3(-0.25, 3.4, -0.1), 0.1, MAT.Wood, COL.MaderaOscura)
		D.r("DianaPata", V3(1.1, 0, 0.9), V3(0.25, 3.4, -0.1), 0.1, MAT.Wood, COL.MaderaOscura)
		D.r("DianaPata", V3(0, 0, -1.6), V3(0, 3.4, -0.15), 0.1, MAT.Wood, COL.MaderaOscura)
		D.p("DianaTravesano", V3(2.0, 0.14, 0.14), CF(0, 1.3, 0.35), MAT.Wood, COL.MaderaOscura)
		D.c("DianaFondo", CF(0, 3.0, 0) * CFrame.Angles(rad(90), 0, 0), 1.65, 0.3, MAT.Fabric, rgb(196, 170, 110))
		local anillos = {
			{ 1.55, rgb(232, 222, 190) }, { 1.25, rgb(30, 28, 28) }, { 0.98, rgb(60, 110, 200) },
			{ 0.7, rgb(190, 40, 40) }, { 0.4, rgb(235, 200, 60) },
		}
		for i, a in ipairs(anillos) do
			D.c("DianaAnillo", CF(0, 3.0, 0.16 + 0.02 * i) * CFrame.Angles(rad(90), 0, 0), a[1], 0.06, MAT.Fabric, a[2], { CanCollide = false })
		end
		local plumas = { rgb(190, 40, 40), rgb(238, 232, 214), rgb(40, 90, 56) }
		for i = 1, 5 do
			local px, py = rnd(-0.9, 0.9), 3.0 + rnd(-0.9, 0.9)
			flechaD(D, V3(px, py, 0.3), V3(px + rnd(-0.12, 0.12), py + rnd(-0.1, 0.2), 1.45), plumas[(i % 3) + 1])
		end
	end

	-- Armero con arcos y carcaj
	do
		local R = atajos(f, baseCF * CF(-1.5, 0, -6.0))
		for _, sx in ipairs({ -1.4, 1.4 }) do
			R.p("ArmeroPoste", V3(0.22, 3.4, 0.22), CF(sx, 1.7, 0), MAT.Wood, COL.MaderaOscura)
		end
		R.p("ArmeroRielSup", V3(3.2, 0.14, 0.14), CF(0, 2.8, 0), MAT.Wood, COL.MaderaOscura)
		R.p("ArmeroRielInf", V3(3.2, 0.14, 0.14), CF(0, 1.0, 0), MAT.Wood, COL.MaderaOscura)
		crearArcoD(f, baseCF * CF(-0.7, 1.9, 0.15) * CFrame.Angles(0, PI, 0), 0.55)
		crearArcoD(f, baseCF * CF(-1.5, 1.9, -5.85) * CFrame.Angles(0, PI, rad(4)), 0.5)
		crearCarcajD(f, baseCF * CF(-0.4, 1.4, -5.8) * CFrame.Angles(0, 0, rad(10)), 5)
	end

	-- Hoguera con troncos en circulo y olla colgante sobre tripode
	hogueraD(f, baseCF, 1.0, 2.5, 1.5, 7, 4, true)
	do
		local T = atajos(f, baseCF * CF(1.0, 0, 2.5))
		for k2 = 0, 2 do
			local a = k2 * 2 * PI / 3 + 0.4
			T.r("TripodePata", V3(cos(a) * 1.9, 0, sin(a) * 1.9), V3(0, 3.7, 0), 0.09, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		end
		T.c("TripodeAro", CF(0, 3.65, 0), 0.16, 0.12, MAT.Metal, COL.Hierro, { CanCollide = false })
		cadenaColgante(T, V3(0, 3.6, 0), V3(0, 2.45, 0), 0, 4, 0.05, MAT.Metal, COL.Hierro)
		T.p("OllaCuerpo", V3(1.5, 1.2, 1.5), CF(0, 1.9, 0), MAT.CorrodedMetal, rgb(40, 38, 40), { Shape = Enum.PartType.Ball, CanCollide = false })
		T.c("OllaBorde", CF(0, 2.38, 0), 0.62, 0.1, MAT.Metal, COL.Hierro, { CanCollide = false })
		T.c("OllaCaldo", CF(0, 2.36, 0), 0.54, 0.06, MAT.SmoothPlastic, rgb(120, 70, 30), { CanCollide = false })
	end

	-- Ahumadero con piezas de carne
	do
		local S = atajos(f, baseCF * CF(4.5, 0, -6.0))
		for _, sx in ipairs({ -1.5, 1.5 }) do
			for _, sz in ipairs({ -1.0, 1.0 }) do
				S.p("AhumaderoPoste", V3(0.2, 3.8, 0.2), CF(sx, 1.9, sz), MAT.Wood, COL.MaderaOscura)
			end
			S.p("AhumaderoViga", V3(0.16, 0.16, 2.2), CF(sx, 3.75, 0), MAT.Wood, COL.MaderaOscura)
		end
		for i = 0, 3 do
			S.p("AhumaderoVara", V3(3.4, 0.1, 0.1), CF(0, 3.65, -0.6 + i * 0.4), MAT.Wood, COL.MaderaClara)
		end
		for i = -2, 2 do
			S.s("CuerdaCarne", V3(i * 0.6, 3.6, 0), V3(i * 0.6, 3.1, 0), 0.04, 0.04, MAT.Fabric, rgb(180, 150, 100), { CanCollide = false })
			S.p("PiezaCarne", V3(0.5, 1.0, 0.45), CF(i * 0.6, 2.6, 0), MAT.SmoothPlastic, varia(rgb(150, 60, 50), 10), { Shape = Enum.PartType.Ball, CanCollide = false })
			S.p("GrasaCarne", V3(0.3, 0.5, 0.1), CF(i * 0.6, 2.7, -0.2), MAT.SmoothPlastic, rgb(230, 200, 170), { Shape = Enum.PartType.Ball, CanCollide = false })
		end
		hogueraD(f, baseCF, 4.5, -6.0, 0.8, 3, 2, true)
	end

	-- Trampa de lobo (mandibulas abiertas)
	do
		local tx, tz = 6.0, 5.8
		A.p("TrampaPlaca", V3(1.3, 0.08, 0.5), CF(tx, 0.06, tz), MAT.Metal, COL.Hierro, { CanCollide = false })
		for _, lado in ipairs({ 1, -1 }) do
			local J = atajos(f, baseCF * CF(tx, 0.15, tz) * CFrame.Angles(rad(-lado * 55), 0, 0), { CanCollide = false })
			local prev
			for i = 0, 6 do
				local th = PI * i / 6
				local p = V3(cos(th) * 0.6, 0, lado * sin(th) * 0.6)
				if prev then J.s("TrampaMandibula", prev, p, 0.1, 0.1, MAT.Metal, COL.Hierro) end
				J.p("TrampaDiente", V3(0.06, 0.2, 0.06), CF(p.X, 0.12, p.Z), MAT.Metal, COL.Acero)
				prev = p
			end
		end
		A.r("TrampaCadena", V3(tx - 0.6, 0.1, tz), V3(tx - 1.8, 0.25, tz + 0.4), 0.04, MAT.Metal, COL.Hierro, { CanCollide = false })
		A.c("TrampaEstaca", CF(tx - 1.9, 0.3, tz + 0.4), 0.08, 0.6, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
	end

	-- Jaula pequena
	do
		local J = atajos(f, baseCF * CF(-2.5, 0, 6.0))
		J.p("JaulaSuelo", V3(2.2, 0.15, 1.6), CF(0, 0.2, 0), MAT.WoodPlanks, COL.MaderaOscura)
		J.p("JaulaTecho", V3(2.2, 0.12, 1.6), CF(0, 1.7, 0), MAT.WoodPlanks, COL.MaderaOscura)
		for i = 0, 4 do
			for _, sz in ipairs({ -0.75, 0.75 }) do
				J.r("JaulaBarra", V3(-1.0 + i * 0.5, 0.25, sz), V3(-1.0 + i * 0.5, 1.7, sz), 0.04, MAT.Metal, COL.Hierro, { CanCollide = false })
			end
		end
		for _, sx in ipairs({ -1.05, 1.05 }) do
			for i = 0, 2 do
				J.r("JaulaBarra", V3(sx, 0.25, -0.6 + i * 0.6), V3(sx, 1.7, -0.6 + i * 0.6), 0.04, MAT.Metal, COL.Hierro, { CanCollide = false })
			end
		end
		J.p("JaulaCerrojo", V3(0.3, 0.3, 0.2), CF(0.5, 0.9, 0.85), MAT.Metal, COL.Dorado, { CanCollide = false })
		J.p("JaulaPaja", V3(1.2, 0.2, 0.8), CF(0, 0.35, 0), MAT.Fabric, rgb(200, 176, 100), { CanCollide = false })
	end

	-- Cornamenta de ciervo en un poste
	do
		local C = atajos(f, baseCF * CF(-10.0, 0, 6.5))
		C.c("CornamentaPoste", CF(0, 1.6, 0), 0.14, 3.2, MAT.Wood, COL.MaderaOscura)
		C.p("CornamentaCraneo", V3(0.55, 0.5, 0.95), CF(0, 3.3, -0.1), MAT.SmoothPlastic, rgb(214, 204, 180), { Shape = Enum.PartType.Ball, CanCollide = false })
		for _, s in ipairs({ -1, 1 }) do
			local p0, p1, p2, p3 = V3(s * 0.2, 3.5, 0.1), V3(s * 0.55, 4.2, 0.0), V3(s * 0.5, 4.9, -0.2), V3(s * 0.7, 5.5, -0.1)
			C.r("Asta", p0, p1, 0.08, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
			C.r("Asta", p1, p2, 0.07, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
			C.r("Asta", p2, p3, 0.06, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
			C.r("AstaPunta", p1, V3(s * 1.0, 4.65, -0.3), 0.05, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
			C.r("AstaPunta", p2, V3(s * 0.95, 5.2, -0.35), 0.05, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
			C.r("AstaPunta", p1, V3(s * 0.3, 4.9, 0.4), 0.05, MAT.SmoothPlastic, rgb(170, 150, 120), { CanCollide = false })
		end
	end

	-- Cartel CAZADOR (cara hacia el camino)
	do
		A.p("PosteCartelCazador", V3(0.3, 4.2, 0.3), CF(3.0, 2.1, 8.6), MAT.Wood, COL.MaderaOscura)
		A.p("PosteCartelCazador", V3(0.3, 4.2, 0.3), CF(6.6, 2.1, 8.6), MAT.Wood, COL.MaderaOscura)
		local tabla = A.p("CartelCazador", V3(3.9, 1.1, 0.2), CF(4.8, 3.6, 8.6), MAT.WoodPlanks, COL.MaderaClara)
		rotular(tabla, "LetreroCazador", "CAZADOR", rgb(30, 50, 26))
	end

	-- NPC Cazador junto a la hoguera, mirando hacia el camino
	construirNPC({
		nombre = "NPC_Cazador",
		cf = baseCF * CF(3.4, 3.0, 2.0) * CFrame.Angles(0, PI, 0),
		estilo = "cazador",
		prompt = "HablarCazador",
		accion = "Hablar",
		objeto = "Cazador",
		etiqueta = "EtiquetaCazador",
		texto = "CAZADOR",
	})

	-- Calaveras ambientales del campamento (poste / ahumadero)
	local function mundo(lx, lz)
		local p = baseCF:PointToWorldSpace(V3(lx, 0, lz))
		return p.X, p.Z
	end
	local x1, z1 = mundo(7.2, -7.2)
	local x2, z2 = mundo(1.8, -7.6)
	local x3, z3 = mundo(-3.5, -0.5)
	colocarCalaveras(f, {
		{ x = x1, z = z1, tipo = "estaca", escala = 1.1, cuernos = true },
		{ x = x2, z = z2, tipo = "estaca", escala = 1.0 },
		{ x = x3, z = z3, tipo = "huesos", escala = 0.9 },
	})
end

-- ============================================================================
-- 4. PUENTE DE PIEDRA Y MADERA (se construye en X -22..22, Z = 0 y se traslada a RIO.puente)
-- ============================================================================
local function hDeck(x)
	local t = x / 22
	return 0.1 + 2.6 * (1 - t * t)
end

local function construirPuente(raiz)
	local f = carpeta(raiz, "Puente")
	local N = 16
	local xs = {}
	for i = 0, N do xs[i] = -22 + 44 * i / N end

	local tablero = carpeta(f, "Tablero")
	local barandilla = carpeta(f, "Barandillas")
	for i = 0, N - 1 do
		local x1, x2 = xs[i], xs[i + 1]
		segmento(tablero, "Tabla" .. i, V3(x1, hDeck(x1) - 0.25, 0), V3(x2, hDeck(x2) - 0.25, 0), 10, 0.5,
			MAT.WoodPlanks, (i % 2 == 0) and COL.Madera or COL.MaderaClara)
		for _, s in ipairs({ 1, -1 }) do
			segmento(tablero, "BordilloPiedra", V3(x1, hDeck(x1) - 0.2, s * 5.7), V3(x2, hDeck(x2) - 0.2, s * 5.7),
				1.4, 0.7, MAT.Cobblestone, colPiedra())
			for _, al in ipairs({ 0.6, 1.25 }) do
				segmento(barandilla, "Pasamanos", V3(x1, hDeck(x1) + 0.15 + al, s * 5.7),
					V3(x2, hDeck(x2) + 0.15 + al, s * 5.7), 0.22, 0.22, MAT.Wood, COL.MaderaOscura)
			end
		end
	end
	for i = 0, N do
		for _, s in ipairs({ 1, -1 }) do
			local y0 = hDeck(xs[i]) + 0.15
			parte(barandilla, "Poste", V3(0.35, 1.7, 0.35), V3(xs[i], y0 + 0.85, s * 5.7), MAT.Wood, COL.MaderaOscura)
			parte(barandilla, "CapuchonPoste", V3(0.55, 0.18, 0.55), V3(xs[i], y0 + 1.77, s * 5.7), MAT.Cobblestone, COL.RocaClara)
		end
	end

	local arco = carpeta(f, "Arco")
	local a, b, cy, n = 10.5, 4.3, -2.5, 14
	local pts = {}
	for k = 0, n do
		local th = PI * k / n
		pts[k] = V3(a * cos(th), cy + b * sin(th), 0)
	end
	for k = 0, n - 1 do
		segmento(arco, "Dovela" .. k, pts[k], pts[k + 1], 12.2 + (k % 2) * 0.1, 0.9, MAT.Cobblestone, colPiedra(), nil, 0.12)
	end
	for _, xv in ipairs({ 2.6, 5.2, 7.8 }) do
		for _, s in ipairs({ 1, -1 }) do
			local x = s * xv
			local base = cy + b * sqrt(1 - (xv / a) ^ 2) + 0.3
			local top = hDeck(xv) - 0.3
			parte(arco, "Columnilla", V3(1.2, top - base, 12.5), V3(x, (top + base) / 2, 0), MAT.Cobblestone, colPiedra())
		end
	end
	local pilares = carpeta(f, "Pilares")
	local xb = { 10.3, 12.7, 15.1, 17.5, 19.9, 22.1 }
	for i = 1, #xb - 1 do
		local xm = (xb[i] + xb[i + 1]) / 2
		local top = hDeck(xm) - 0.3
		for _, s in ipairs({ 1, -1 }) do
			parte(pilares, "Estribo", V3(xb[i + 1] - xb[i], top + 3.2, 12.6 + (i % 2) * 0.1),
				V3(s * xm, (top - 3.2) / 2, 0), MAT.Cobblestone, colPiedra())
		end
	end
	for _, s in ipairs({ 1, -1 }) do
		parte(f, "Acceso", V3(4, 0.3, 12.6), V3(s * 24, -0.05, 0), MAT.Cobblestone, COL.Adoquin)
		for _, sz in ipairs({ 1, -1 }) do
			local px, pz = s * 23.5, sz * 7.1
			parte(f, "PilarAntorcha", V3(1.4, 3.6, 1.4), V3(px, 1.6, pz), MAT.Cobblestone, COL.RocaClara)
			parte(f, "BraseroPilar", V3(1.0, 0.3, 1.0), V3(px, 3.55, pz), MAT.Metal, COL.Hierro)
			local brasa = esfera(f, "LlamaPilar", V3(px, 4.0, pz), 0.7, MAT.Neon, COL.Fuego, { CanCollide = false, Transparency = 0.2 })
			fuego(brasa, 4, 7)
			luz(brasa, rgb(255, 160, 70), 2, 22)
		end
	end
end

-- ============================================================================
-- 5. CALLES PEATONALES (losas), CAMINOS DE TIERRA Y FAROLAS
-- ============================================================================
-- Camino rural: banda de tierra apisonada con rodadas y piedras sueltas (muchas menos piezas que las losas)
local function caminoRural(padre, a, b, ancho)
	local dir = b - a
	local largo = dir.Magnitude
	if largo < 0.1 then return end
	dir = dir.Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local mid = (a + b) / 2
	local base = V3(mid.X, -0.07, mid.Z)
	local cf = CFrame.lookAt(base, base + dir)
	parte(padre, "BaseCaminoTierra", V3(ancho, 0.3, largo + 1), cf, MAT.Ground, rgb(132, 108, 78))
	for _, s in ipairs({ -1, 1 }) do
		parte(padre, "Rodada", V3(0.9, 0.3, largo + 1), cf * CF(s * ancho * 0.22, 0.03, 0), MAT.Ground, rgb(104, 84, 60))
		parte(padre, "BordeHierba", V3(0.8, 0.3, largo + 1), cf * CF(s * (ancho * 0.5 + 0.1), 0.02, 0), MAT.Grass,
			varia(COL.Hierba, 8), { CanCollide = false })
	end
	local t = rnd(1, 4)
	while t < largo do
		if rng:NextNumber() < 0.55 then
			local p = a + dir * t + lado * rnd(-ancho * 0.45, ancho * 0.45)
			local s = rnd(0.35, 0.9)
			parte(padre, "PiedraCamino", V3(s, s * 0.45, s * rnd(0.8, 1.2)),
				CF(p.X, 0.12, p.Z) * CFrame.Angles(0, rnd(0, PI), 0), MAT.Slate, colPiedra())
		end
		t += rnd(3, 6)
	end
end

local function construirCaminos(raiz)
	local f = carpeta(raiz, "Caminos")
	local fCalles = carpeta(f, "Calles")
	local fRurales = carpeta(f, "CaminosTierra")
	for _, s in ipairs(CALLES) do
		local c = carpeta(fCalles, s.nombre)
		camino(c, V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho)
	end
	for _, s in ipairs(CAMINOS) do
		caminoRural(fRurales, V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho)
	end

	-- Farolas: cada 34 studs en las calles (alternando acera), cada 90 en los caminos de tierra
	local farolas = carpeta(f, "Farolas")
	local puestas = {}
	local function separada(x, z, minimo)
		for _, q in ipairs(puestas) do
			local dx, dz = x - q[1], z - q[2]
			if dx * dx + dz * dz < minimo * minimo then return false end
		end
		return true
	end
	local function plantar(segmentos, paso, minimo)
		for _, s in ipairs(segmentos) do
			local a, b = V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz)
			local largo = (b - a).Magnitude
			local dir = (b - a).Unit
			local lado = V3(-dir.Z, 0, dir.X)
			local t, k = paso * 0.5, 0
			while t < largo - 6 do
				local sgn = (k % 2 == 0) and 1 or -1
				local p = a + dir * t + lado * sgn * (s.ancho * 0.5 + 1.4)
				if separada(p.X, p.Z, minimo) and libre(p.X, p.Z, 0, s) then
					farola(farolas, p.X, p.Z, 0)
					table.insert(puestas, { p.X, p.Z })
					ocupar(p.X, p.Z, 1.2)
				end
				t += paso
				k += 1
			end
		end
	end
	plantar(CALLES, 34, 20)
	plantar(CAMINOS, 90, 40)
end

-- ============================================================================
-- 5b. PARCELAS VACIAS Y NIVELADAS A LO LARGO DE LAS CALLES
--     Cada parcela es un Model "Parcela_NN" con su "Suelo" (CFrame del solar; -Z local mira a la
--     calle) y atributos Numero, Uso, Ancho, Fondo y Libre = true, listas para construir encima.
-- ============================================================================
local TIPOS_PARCELA = {
	{ uso = "Casa", ancho = 20, fondo = 18 },
	{ uso = "Taberna", ancho = 30, fondo = 24 },
	{ uso = "Taller", ancho = 24, fondo = 20 },
	{ uso = "Casa", ancho = 18, fondo = 16 },
	{ uso = "Posada", ancho = 28, fondo = 22 },
}

local function crearParcela(padre, numero, centro, haciaCalle, tipo)
	local m = Instance.new("Model")
	m.Name = string.format("Parcela_%02d", numero)
	m:SetAttribute("Numero", numero)
	m:SetAttribute("Uso", tipo.uso)
	m:SetAttribute("Ancho", tipo.ancho)
	m:SetAttribute("Fondo", tipo.fondo)
	m:SetAttribute("Libre", true)
	m.Parent = padre
	local cf = CFrame.lookAt(V3(centro.X, 0, centro.Z), V3(centro.X, 0, centro.Z) + haciaCalle)
	local A = atajos(m, cf)
	local W, D = tipo.ancho, tipo.fondo
	local suelo = A.p("Suelo", V3(W, 0.3, D), CF(0, 0.0, 0), MAT.Ground, rgb(138, 118, 90))
	m.PrimaryPart = suelo
	-- bordillo bajo con entrada en el frente (lado de la calle, -Z local)
	local entrada = 5
	A.p("BordilloFondo", V3(W, 0.35, 0.5), CF(0, 0.3, D / 2 - 0.25), MAT.Cobblestone, colPiedra())
	for _, s in ipairs({ -1, 1 }) do
		A.p("BordilloLado", V3(0.5, 0.35, D), CF(s * (W / 2 - 0.25), 0.3, 0), MAT.Cobblestone, colPiedra())
		local tramo = (W - entrada) / 2
		A.p("BordilloFrente", V3(tramo, 0.35, 0.5), CF(s * (entrada / 2 + tramo / 2), 0.3, -D / 2 + 0.25), MAT.Cobblestone, colPiedra())
		for _, t in ipairs({ -1, 1 }) do
			A.p("Mojon", V3(0.8, 1.0, 0.8), CF(s * (W / 2 - 0.4), 0.5, t * (D / 2 - 0.4)), MAT.Slate, COL.RocaClara)
		end
	end
	-- Sin cartel de parcela: el numero y el uso viven en los atributos (Numero, Uso, Ancho, Fondo,
	-- Libre) y los avisos del reino se leen en el tablon de la plaza. Asi ninguna parcela nueva
	-- vuelve a llenar la calle de postes y tablones.
	return m
end

local function construirParcelas(raiz)
	local f = carpeta(raiz, "Parcelas")
	local numero = 0
	local idx = 0
	for _, s in ipairs(CALLES) do
		local a, b = V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz)
		local dir = (b - a).Unit
		local lado = V3(-dir.Z, 0, dir.X)
		local largo = (b - a).Magnitude
		local t = 22
		while t < largo - 12 do
			idx += 1
			local tipo = TIPOS_PARCELA[(idx % #TIPOS_PARCELA) + 1]
			for _, sgn in ipairs({ 1, -1 }) do
				local centro = a + dir * (t + tipo.ancho / 2) + lado * sgn * (s.ancho * 0.5 + 3 + tipo.fondo / 2)
				-- radio de comprobacion: el semilado menor (la media diagonal rechazaria vecinas validas)
				local radio = math.min(tipo.ancho, tipo.fondo) / 2
				local dPlaza = (V3(centro.X, 0, centro.Z) - V3(PLAZA.x, 0, PLAZA.z)).Magnitude
				if dPlaza <= 175 and libre(centro.X, centro.Z, radio + 1, s) then
					numero += 1
					crearParcela(f, numero, centro, -lado * sgn, tipo)
					ocupar(centro.X, centro.Z, radio + 1)
				end
			end
			t += tipo.ancho + 8
		end
	end
	return numero
end

-- ============================================================================
-- 5c. TABLON DE LOS HEROES Y POZO (sureste de la plaza)
--     La pizarra "PizarraClasificacion" mira al centro de la plaza (cara +Z = Back); en ella dibuja
--     TablonClasificacion (servidor) a los jugadores de mas nivel. Los avisos van en la cara trasera.
-- ============================================================================
local function construirTablon(raiz)
	local f = carpeta(raiz, "TablonPlaza")
	local P = PUESTOS.Tablon
	ocupar(P.x, P.z, 11)
	local baseCF = CF(P.x, 0, P.z) * CFrame.Angles(0, P.yaw, 0)
	local A = atajos(f, baseCF)
	local W, H, yC, zT = 8, 5, 3.7, 1.5 -- pizarra: ancho, alto, altura del centro y posicion (+Z hacia la plaza)
	local yTop = yC + H / 2

	-- Plataforma de piedra y escalon
	A.p("BaseTablon", V3(W + 2.6, 0.4, 3.4), CF(0, 0.2, zT), MAT.Cobblestone, COL.AdoquinClaro)
	A.p("EscalonTablon", V3(W, 0.2, 1.1), CF(0, 0.1, zT + 2.2), MAT.Slate, COL.Pizarra)

	-- Postes con zocalo y remate dorado
	for _, s in ipairs({ -1, 1 }) do
		local px = s * (W / 2 + 0.5)
		A.p("PosteTablon", V3(0.7, yTop + 1.6, 0.7), CF(px, (yTop + 1.6) / 2 + 0.4, zT), MAT.Wood, COL.MaderaOscura)
		A.p("ZocaloTablon", V3(1.1, 0.7, 1.1), CF(px, 0.75, zT), MAT.Cobblestone, COL.RocaOscura)
		A.e("RematePoste", CF(px, yTop + 2.35, zT), 0.75, MAT.Metal, COL.Dorado)
	end

	-- Pizarra y marco
	A.p("PizarraClasificacion", V3(W, H, 0.3), CF(0, yC, zT), MAT.Wood, rgb(52, 36, 24))
	A.p("MarcoTablon", V3(W + 0.5, 0.35, 0.55), CF(0, yTop + 0.12, zT), MAT.Wood, COL.Madera)
	A.p("MarcoTablon", V3(W + 0.5, 0.35, 0.55), CF(0, yC - H / 2 - 0.12, zT), MAT.Wood, COL.Madera)
	for _, s in ipairs({ -1, 1 }) do
		A.p("MarcoTablon", V3(0.3, H, 0.55), CF(s * (W / 2 + 0.12), yC, zT), MAT.Wood, COL.Madera)
	end

	-- Fronton con el titulo grabado
	local fronton = A.p("FrontonTablon", V3(W + 0.9, 1.0, 0.4), CF(0, yTop + 0.85, zT), MAT.WoodPlanks, COL.MaderaClara)
	rotular(fronton, "TituloTablon", "TABLÓN DE LOS HEROES", rgb(70, 40, 16), "AVISOS DEL REINO")

	-- Tejadillo a dos aguas con cumbrera
	A.p("TejadilloTablon", V3(W + 2.4, 0.25, 1.7), CF(0, yTop + 1.75, zT + 0.62) * CFrame.Angles(rad(28), 0, 0), MAT.Slate, COL.Pizarra)
	A.p("TejadilloTablon", V3(W + 2.4, 0.25, 1.7), CF(0, yTop + 1.75, zT - 0.62) * CFrame.Angles(rad(-28), 0, 0), MAT.Slate, COL.Pizarra)
	A.p("CumbreraTablon", V3(W + 2.6, 0.3, 0.3), CF(0, yTop + 2.15, zT), MAT.Wood, COL.MaderaOscura)

	-- Farolillos a ambos lados, para leerlo de noche
	for _, s in ipairs({ -1, 1 }) do
		A.p("BrazoFarol", V3(1.4, 0.18, 0.18), CF(s * (W / 2 + 1.1), yTop + 0.9, zT + 0.5), MAT.Metal, COL.Hierro)
		farolColgante(A, s * (W / 2 + 1.7), zT + 0.5, yTop + 0.85, 0.9)
	end

	-- Avisos de papel en la cara trasera
	local colores = { rgb(236, 226, 196), rgb(226, 214, 180), rgb(244, 236, 214) }
	for i = 1, 8 do
		local px = -W / 2 + 1.1 + ((i - 1) % 4) * ((W - 2.2) / 3)
		local py = yC + 0.9 - floor((i - 1) / 4) * 1.9
		A.p("Aviso", V3(1.4, 1.1, 0.05), CF(px + rnd(-0.2, 0.2), py + rnd(-0.15, 0.15), zT - 0.18) * CFrame.Angles(0, 0, rad(rnd(-8, 8))),
			MAT.Fabric, colores[(i % 3) + 1], { CanCollide = false })
		A.p("Chincheta", V3(0.12, 0.12, 0.06), CF(px, py + 0.45, zT - 0.22), MAT.Metal, COL.Hierro, { CanCollide = false })
	end

	-- Pozo de piedra con tejadillo y cubo, detras del tablon
	local pz = -4
	anillo(f, "MuroPozo", (baseCF * CF(0, 0.75, pz)).Position, 1.9, 12, 1.5, 0.6, MAT.Cobblestone, COL.RocaClara)
	A.c("AguaPozo", CF(0, 0.4, pz), 1.6, 0.1, MAT.Glass, COL.Agua, { Transparency = 0.2, CanCollide = false })
	for _, s in ipairs({ -1, 1 }) do
		A.p("PostePozo", V3(0.35, 3.6, 0.35), CF(s * 2.0, 2.3, pz), MAT.Wood, COL.MaderaOscura)
	end
	A.c("TornoPozo", CF(0, 3.3, pz) * CFrame.Angles(0, 0, PI / 2), 0.25, 4.2, MAT.Wood, COL.Madera)
	A.p("TejadoPozoA", V3(4.8, 0.2, 2.0), CF(0, 4.3, pz - 0.75) * CFrame.Angles(rad(30), 0, 0), MAT.WoodPlanks, oscurecer(COL.Madera, 0.75))
	A.p("TejadoPozoB", V3(4.8, 0.2, 2.0), CF(0, 4.3, pz + 0.75) * CFrame.Angles(rad(-30), 0, 0), MAT.WoodPlanks, oscurecer(COL.Madera, 0.75))
	A.r("CuerdaPozo", V3(0, 3.1, pz), V3(0, 1.8, pz), 0.04, MAT.Fabric, rgb(190, 170, 130), { CanCollide = false })
	barrilD(A, 0, 1.0, pz, 0.35, 0.6, { col = COL.MaderaClara })

	-- Cajas de mercado junto al pozo
	cajaD(A, CF(-3.6, 0.6, -6.5) * CFrame.Angles(0, rad(12), 0), 1.4, 1.2, 1.2, COL.Madera)
	cajaD(A, CF(-2.2, 0.55, -7.2) * CFrame.Angles(0, rad(-20), 0), 1.2, 1.1, 1.1, COL.MaderaClara)
	sacoD(A, 3.4, 0, -6.6, 0.9, rgb(170, 148, 110), 0.3)
end
