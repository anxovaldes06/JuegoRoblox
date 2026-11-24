--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v8  (Luau - ejecutar en Command Bar o via execute_luau, modo Edit)
  Crea Workspace.MapaMedieval. Todas las piezas Anchored = true.

  Cambios v2-v7:
   - 14 tipos de flores silvestres mezcladas con la hierba fuera del pavimento.
   - Caminos principales alargados hasta los bordes y brazos secundarios de manzana.
   - Dos puentes secundarios en Z = +-110.
   - Farolas pegadas al borde de caminos con separacion minima de 50 studs.

  Cambios v8:
   - ZonaTela en PradoOeste (nodos de tela, arboles con telaranas solo en algunos y Aranas).
   - ZonaCuarzo (formaciones rocosas alternando con/sin cuarzo y Golems).
   - ZonaSavia (arboles con savia colgante solo en algunos, recoleccion y Guardianes de Savia).
   - ZonaBosque (agrupacion densa de arboles variados, arbustos y Lobos).
   - Todos los enemigos con Model, Humanoid, HumanoidRootPart apoyado en el suelo y BillboardGui de vida.
============================================================================]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

-- ============================================================================
-- 0. LIMPIEZA AUTOMATICA
-- ============================================================================
if Workspace:FindFirstChild("MapaMedieval") then
	Workspace.MapaMedieval:Destroy()
end
for _, o in ipairs(Workspace:GetDescendants()) do
	if o.Parent and (o:IsA("SpawnLocation") or (o.Name == "Baseplate" and o:IsA("BasePart"))) then
		o:Destroy()
	end
end
for _, c in ipairs(Lighting:GetChildren()) do
	if string.sub(c.Name, 1, 3) == "MM_" then c:Destroy() end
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
	Crema = rgb(238, 228, 200), Hierro = rgb(44, 44, 50), Dorado = rgb(220, 170, 60),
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

-- Catorce tipos de flor silvestre (formas y colores distintos)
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

local PLAZA = { x = -90, z = 0 }

-- Tramos de camino: se usan para dibujar y para que la vegetacion y zonas no los invadan
local SEGMENTOS_CAMINO = {
	-- Caminos principales (ancho 11), alargados hasta los bordes del mapa
	{ ax = -396, az = 0, bx = -116.5, bz = 0, ancho = 11 },
	{ ax = -63.5, az = 0, bx = -26, bz = 0, ancho = 11 },
	{ ax = 26, az = 0, bx = 396, bz = 0, ancho = 11 },
	{ ax = -90, az = 26.5, bx = -90, bz = 396, ancho = 11 },
	{ ax = -90, az = -26.5, bx = -90, bz = -396, ancho = 11 },
	-- Brazos secundarios (ancho 8): manzanas donde irian las casas medievales
	{ ax = -280, az = 110, bx = -20, bz = 110, ancho = 8 },
	{ ax = -280, az = -110, bx = -20, bz = -110, ancho = 8 },
	{ ax = -170, az = -240, bx = -170, bz = 240, ancho = 8 },
	{ ax = -260, az = -240, bx = -260, bz = 240, ancho = 8 },
	{ ax = 20, az = 110, bx = 280, bz = 110, ancho = 8 },
	{ ax = 20, az = -110, bx = 280, bz = -110, ancho = 8 },
	{ ax = 130, az = -240, bx = 130, bz = 240, ancho = 8 },
	{ ax = 240, az = -240, bx = 240, bz = 240, ancho = 8 },
}

local function carpeta(padre, nombre)
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

-- Zonas ocupadas (para repartir vegetacion y estructuras sin pisar nada)
local OCUP = {}
local function ocupar(x, z, r) OCUP[#OCUP + 1] = { x, z, r } end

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
	return sqrt(ex * ex + ez * ez)
end

local function libre(x, z, m)
	m = m or 0
	-- Fuera de la pradera central (montanas y borde del mapa)
	if math.abs(x) > 296 or math.abs(z) > 296 then return false end
	-- Rio
	if math.abs(x) < 20 + m then return false end
	-- Puentes y accesos (principal y los dos secundarios)
	if math.abs(x) < 29 + m and math.abs(z) < 10 + m then return false end
	if math.abs(x) < 29 + m and math.abs(math.abs(z) - 110) < 10 + m then return false end
	-- Plaza (sin flores ni estructuras dentro)
	local dxp, dzp = x - PLAZA.x, z - PLAZA.z
	if dxp * dxp + dzp * dzp < (32 + m) * (32 + m) then return false end
	-- Caminos y un margen ancho a ambos lados
	for _, s in ipairs(SEGMENTOS_CAMINO) do
		if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 2.0 + m then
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

-- Pieza base: SIEMPRE anclada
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

-- Cilindro con eje vertical (cf = centro)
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

-- Barra entre dos puntos (X = canto lateral, Y = grosor, Z = largo). base opcional (coords locales)
local function segmento(padre, nombre, a, b, sx, sy, mat, color, extra, solape, base)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude + (solape or 0)
	local cf = CFrame.lookAt(mid, b)
	if base then cf = base * cf end
	return parte(padre, nombre, V3(sx, sy, len), cf, mat, color, extra)
end

-- Anillo de bloques tangenciales alrededor de un centro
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

-- Barril (cf en el suelo, eje vertical)
local function barril(padre, cf)
	cilindroCF(padre, "Barril", cf * CF(0, 0.95, 0), 0.85, 2.1, MAT.WoodPlanks, COL.Madera)
	cilindroCF(padre, "Aro", cf * CF(0, 0.55, 0), 0.9, 0.18, MAT.Metal, COL.Hierro)
	cilindroCF(padre, "Aro", cf * CF(0, 1.5, 0), 0.9, 0.18, MAT.Metal, COL.Hierro)
	cilindroCF(padre, "Tapa", cf * CF(0, 2.02, 0), 0.78, 0.1, MAT.Wood, COL.MaderaOscura)
end
-- Caja de madera
local function caja(padre, cf, s)
	s = s or 1.8
	parte(padre, "Caja", V3(s, s, s), cf * CF(0, s / 2 - 0.05, 0), MAT.WoodPlanks, COL.MaderaClara)
	parte(padre, "Fleje", V3(s + 0.1, 0.2, s + 0.1), cf * CF(0, s * 0.2, 0), MAT.Wood, COL.MaderaOscura)
	parte(padre, "Fleje", V3(s + 0.1, 0.2, s + 0.1), cf * CF(0, s * 0.8, 0), MAT.Wood, COL.MaderaOscura)
end
-- Mata de hierba alta con briznas inclinadas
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
-- Flor individual con formas distintas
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
-- Parche de flores silvestres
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
-- Farola de hierro con luz calida
local function farola(padre, x, z, y0)
	y0 = y0 or 0
	local m = Instance.new("Model")
	m.Name = "Farola"
	m.Parent = padre
	cilindro(m, "Base", V3(x, y0 + 0.35, z), 0.55, 0.9, MAT.Cobblestone, COL.RocaOscura)
	cilindro(m, "Poste", V3(x, y0 + 3.1, z), 0.2, 5.6, MAT.Metal, COL.Hierro)
	parte(m, "Plato", V3(1.5, 0.15, 1.5), V3(x, y0 + 5.95, z), MAT.Metal, COL.Hierro)
	for _, dx in ipairs({ -0.45, 0.45 }) do
		for _, dz in ipairs({ -0.45, 0.45 }) do
			parte(m, "BarraLinterna", V3(0.12, 1.3, 0.12), V3(x + dx, y0 + 6.65, z + dz), MAT.Metal, COL.Hierro)
		end
	end
	local nucleo = parte(m, "Cristal", V3(0.8, 1.1, 0.8), V3(x, y0 + 6.65, z), MAT.Neon, COL.LuzCalida, { Transparency = 0.15 })
	parte(m, "Tapa", V3(1.4, 0.18, 1.4), V3(x, y0 + 7.35, z), MAT.Metal, COL.Hierro)
	esfera(m, "Remate", V3(x, y0 + 7.65, z), 0.4, MAT.Metal, COL.Hierro)
	luz(nucleo, COL.LuzCalida, 1.5, 22)
end
-- Banco de madera y hierro (B en el suelo, -Z = frente)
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

-- Camino de losas irregulares con bordillos de piedra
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
-- 2. TERRENO, MONTANAS Y RIO
-- ============================================================================
local function construirTerreno(raiz)
	local f = carpeta(raiz, "Terreno")

	-- Suelo 800x800 (tope Y = 0) partido por el cauce (X -14..14)
	parte(f, "PradoOeste", V3(386, 4, 800), V3(-207, -2, 0), MAT.Grass, COL.Hierba)
	parte(f, "PradoEste", V3(386, 4, 800), V3(207, -2, 0), MAT.Grass, COL.Hierba)

	pcall(function()
		Workspace.Terrain:Clear()
		Workspace.Terrain.Decoration = false
	end)

	local lim = carpeta(f, "LimitesInvisibles")
	for i, d in ipairs({
		{ V3(808, 300, 4), V3(0, 150, 402) }, { V3(808, 300, 4), V3(0, 150, -402) },
		{ V3(4, 300, 808), V3(402, 150, 0) }, { V3(4, 300, 808), V3(-402, 150, 0) },
	}) do
		parte(lim, "Limite" .. i, d[1], d[2], MAT.SmoothPlastic, Color3.new(1, 1, 1),
			{ Transparency = 1, CastShadow = false })
	end

	local montanas = carpeta(f, "Montanas")
	local function montana(cx, cz, base, alt, yaw)
		local m = Instance.new("Model")
		m.Name = "Montana"
		m.Parent = montanas

		local function construirPico(px, pz, pBase, pAlt, pYaw, conNieve)
			local tiers = rndI(5, 7)
			local y = -1.5
			for i = 1, tiers do
				local progreso = (i - 1) / (tiers - 1)
				local h = (pAlt / tiers) * rnd(0.85, 1.3)
				local k = (1 - progreso * 0.78) ^ 1.15
				local ancho = pBase * k * rnd(0.88, 1.08)
				local prof = pBase * k * rnd(0.84, 1.12)
				local desfaseX = rnd(-pBase * 0.04, pBase * 0.04)
				local desfaseZ = rnd(-pBase * 0.04, pBase * 0.04)
				local inclinacion = CFrame.Angles(rnd(-0.07, 0.07), pYaw + i * 0.35 + rnd(-0.2, 0.2), rnd(-0.07, 0.07))
				local cf = CF(px + desfaseX, y + h / 2, pz + desfaseZ) * inclinacion
				local g = rnd(88, 128)
				local matRoca = (i % 2 == 0) and MAT.Slate or MAT.Rock
				parte(m, "Roca" .. i, V3(ancho, h + 0.4, prof), cf, matRoca, rgb(g, g - 3, g - 7))

				if conNieve and i >= tiers - 1 and pAlt > 52 then
					parte(m, "Nieve" .. i, V3(ancho * 0.96, 0.9, prof * 0.96), cf * CF(0, h / 2 + 0.15, 0),
						MAT.Snow, rgb(242, 246, 252))
				elseif i <= 2 then
					parte(m, "FaldaHierba" .. i, V3(ancho * 1.03, 0.7, prof * 1.03), cf * CF(0, h / 2 + 0.05, 0),
						MAT.Grass, varia(COL.Hierba, 10))
				end
				y = y + h * 0.92
			end

			local puntaCF = CF(px, y + pAlt * 0.06, pz) * CFrame.Angles(0, pYaw, 0)
			local matPunta = (conNieve and pAlt > 52) and MAT.Snow or MAT.Rock
			local colPunta = (conNieve and pAlt > 52) and rgb(245, 248, 255) or COL.RocaClara
			parte(m, "Cresta", V3(pBase * 0.18, pAlt * 0.18, pBase * 0.18),
				puntaCF * CFrame.Angles(rad(18), rad(45), rad(15)), matPunta, colPunta)
		end

		construirPico(cx, cz, base, alt, yaw, true)

		for s = 1, 2 do
			local ang = yaw + (s == 1 and 1.1 or -1.2) + rnd(-0.25, 0.25)
			local dist = base * rnd(0.32, 0.44)
			construirPico(
				cx + cos(ang) * dist,
				cz + sin(ang) * dist,
				base * rnd(0.58, 0.72),
				alt * rnd(0.62, 0.82),
				ang,
				alt > 68
			)
		end

		for b = 1, 4 do
			local ang = yaw + b * (PI / 2) + rnd(-0.3, 0.3)
			local dist = base * 0.42
			local rTam = base * rnd(0.24, 0.34)
			parte(m, "Estribacion" .. b, V3(rTam, alt * 0.24, rTam * 0.8),
				CF(cx + cos(ang) * dist, alt * 0.08, cz + sin(ang) * dist) * CFrame.Angles(rad(12), ang, 0),
				MAT.Rock, varia(COL.RocaOscura, 12))
		end
	end

	for k = 0, 12 do
		local x = -350 + k * 58 + rnd(-8, 8)
		if math.abs(x) > 52 and math.abs(x + 90) > 82 then
			montana(x, 350 + rnd(-6, 6), rnd(78, 112), rnd(55, 92), rnd(0, PI))
			montana(x, -350 + rnd(-6, 6), rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
	end
	for k = 0, 10 do
		local z = -300 + k * 60 + rnd(-8, 8)
		if math.abs(z) > 72 then
			montana(-350 + rnd(-6, 6), z, rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
		if math.abs(z) > 130 then
			montana(350 + rnd(-6, 6), z, rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
	end

	for _, s in ipairs({ 1, -1 }) do
		parte(f, "Garganta" .. s, V3(110, 36, 14), V3(0, 16, s * 391), MAT.Slate, COL.RocaOscura)
		parte(f, "GargantaCima" .. s, V3(100, 22, 12), V3(0, 45, s * 391), MAT.Rock, COL.Roca)
	end
end

local function construirRio(raiz)
	local f = carpeta(raiz, "Rio")
	parte(f, "LechoArena", V3(27.9, 1, 800), V3(0, -3.5, 0), MAT.Sand, COL.Arena)
	parte(f, "Agua", V3(27.8, 2.35, 800), V3(0, -1.775, 0), MAT.Glass, COL.Agua,
		{ Transparency = 0.35, CanCollide = false, CastShadow = false })
	for i = 1, 45 do
		local d = rnd(1.2, 3.6)
		parte(f, "RocaLecho" .. i, V3(d, d * rnd(0.6, 1), d * rnd(0.8, 1.2)),
			CF(rnd(-12.5, 12.5), -3 + d * 0.25, rnd(-390, 390)) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
			MAT.Rock, varia(COL.Roca, 14))
	end
	for i = 1, 40 do
		local d = rnd(1, 2.6)
		local z = rnd(-390, 390)
		if math.abs(z) > 12 then
			local s = (i % 2 == 0) and 1 or -1
			parte(f, "RocaOrilla" .. i, V3(d, d * 0.8, d * 1.1),
				CF(s * (14 + rnd(0.2, 1.6)), d * 0.25, z) * CFrame.Angles(0, rnd(0, PI), 0),
				MAT.Rock, varia(COL.Roca, 14))
		end
	end
	for i, p in ipairs({ { -1, 35 }, { 1, -35 }, { -1, -60 }, { 1, 60 } }) do
		parte(f, "EscalonRio" .. i, V3(3.2, 1.5, 6), V3(p[1] * 12.4, -2.25, p[2]), MAT.Cobblestone, COL.Roca)
	end
end

-- ============================================================================
-- 3. PLAZA CENTRAL, FUENTE, SPAWN Y BANCOS (lado oeste)
-- ============================================================================
local function construirPlaza(raiz)
	local f = carpeta(raiz, "Plaza")
	local cx, cz = PLAZA.x, PLAZA.z
	ocupar(cx, cz, 36)

	cilindro(f, "PlazaAdoquin", V3(cx, -0.12, cz), 26, 0.4, MAT.Cobblestone, COL.Adoquin)
	cilindro(f, "PlazaPizarra", V3(cx, -0.04, cz), 19.5, 0.4, MAT.Slate, COL.Pizarra)
	cilindro(f, "PlazaCentro", V3(cx, 0.04, cz), 14, 0.4, MAT.Cobblestone, COL.AdoquinClaro)
	for i = 0, 7 do
		local a = i * PI / 4
		local pos = V3(cx + cos(a) * 22.75, 0.04, cz + sin(a) * 22.75)
		parte(f, "Radio" .. i, V3(1.8, 0.2, 5.8), CFrame.lookAt(pos, V3(cx, 0.04, cz)), MAT.Slate, COL.PizarraOscura)
	end
	for i = 0, 35 do
		local a = (i / 36) * 2 * PI
		local salta = false
		for _, ar in ipairs({ 0, PI / 2, PI, 3 * PI / 2, 2 * PI }) do
			if math.abs(a - ar) < 0.2 then salta = true end
		end
		if not salta then
			local pos = V3(cx + cos(a) * 26.6, 0.1, cz + sin(a) * 26.6)
			parte(f, "Bordillo" .. i, V3(4.1, 0.4, 1.0), CFrame.lookAt(pos, V3(cx, 0.1, cz)), MAT.Cobblestone, colPiedra())
		end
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
		local pos = V3(cx + cos(a) * 16, 0.16, cz + sin(a) * 16)
		banco(bancos, CFrame.lookAt(pos, V3(cx, 0.16, cz)))
	end
end

-- ============================================================================
-- 4. PUENTE DE PIEDRA Y MADERA, ARQUEADO (X -22..22, Z = 0)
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
-- 4b. PUENTES SECUNDARIOS SOBRE EL RIO (Z = +-110)
-- ============================================================================
local function construirPuentesSecundarios(raiz)
	local f = carpeta(raiz, "PuentesSecundarios")
	for _, z in ipairs({ 110, -110 }) do
		local m = Instance.new("Model")
		m.Name = "PuenteZ" .. z
		m.Parent = f
		local N = 16
		local xs = {}
		for i = 0, N do xs[i] = -22 + 44 * i / N end

		for i = 0, N - 1 do
			segmento(m, "Tabla" .. i, V3(xs[i], 0.15, z), V3(xs[i + 1], 0.15, z), 10, 0.4,
				MAT.WoodPlanks, (i % 2 == 0) and COL.Madera or COL.MaderaClara)
		end

		for _, s in ipairs({ -1, 1 }) do
			segmento(m, "BordilloPiedra", V3(-22, 0.45, z + s * 5.2), V3(22, 0.45, z + s * 5.2),
				1.3, 0.6, MAT.Cobblestone, COL.RocaClara)
			segmento(m, "Pasamanos", V3(-22, 2.05, z + s * 5.2), V3(22, 2.05, z + s * 5.2),
				0.25, 0.25, MAT.Wood, COL.MaderaOscura)
			for i = 0, N do
				parte(m, "Poste", V3(0.32, 1.7, 0.32), V3(xs[i], 1.2, z + s * 5.2), MAT.Wood, COL.MaderaOscura)
				parte(m, "Capuchon", V3(0.5, 0.16, 0.5), V3(xs[i], 2.1, z + s * 5.2), MAT.Cobblestone, COL.RocaClara)
			end
		end

		for _, x in ipairs({ -12, 0, 12 }) do
			parte(m, "Pilona", V3(2.6, 4.2, 11), V3(x, -1.55, z), MAT.Cobblestone, colPiedra())
		end
		for _, tramo in ipairs({ { -12, 0 }, { 0, 12 } }) do
			local k = 8
			for i = 0, k - 1 do
				local x1 = tramo[1] + (tramo[2] - tramo[1]) * i / k
				local x2 = tramo[1] + (tramo[2] - tramo[1]) * (i + 1) / k
				local y1 = -2.4 + 1.2 * sin(PI * i / k)
				local y2 = -2.4 + 1.2 * sin(PI * (i + 1) / k)
				segmento(m, "Dovela", V3(x1, y1, z), V3(x2, y2, z), 10.8, 0.7,
					MAT.Cobblestone, colPiedra(), nil, 0.1)
			end
		end

		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local px, pz = sx * 23.5, z + sz * 6.6
				parte(m, "PilarAntorcha", V3(1.4, 3.6, 1.4), V3(px, 1.6, pz), MAT.Cobblestone, COL.RocaClara)
				parte(m, "BraseroPilar", V3(1.0, 0.3, 1.0), V3(px, 3.55, pz), MAT.Metal, COL.Hierro)
				local brasa = esfera(m, "LlamaPilar", V3(px, 4.0, pz), 0.7, MAT.Neon, COL.Fuego,
					{ CanCollide = false, Transparency = 0.2 })
				fuego(brasa, 4, 7)
				luz(brasa, rgb(255, 160, 70), 2, 22)
			end
		end
	end
end

-- ============================================================================
-- 5. CAMINOS PRINCIPALES, BRAZOS DE MANZANA Y FAROLAS
-- ============================================================================
local function construirCaminos(raiz)
	local f = carpeta(raiz, "Caminos")

	for _, s in ipairs(SEGMENTOS_CAMINO) do
		camino(f, V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho)
	end

	local farolas = carpeta(f, "Farolas")
	local puestos = {
		{ x = -380, z = -7.6 }, { x = -320, z = 7.6 }, { x = -260, z = -7.6 },
		{ x = -200, z = 7.6 }, { x = -140, z = -7.6 },
		{ x = -45, z = 7.6 }, { x = 40, z = -7.6 }, { x = 100, z = 7.6 }, { x = 160, z = -7.6 },
		{ x = 220, z = 7.6 }, { x = 280, z = -7.6 }, { x = 340, z = 7.6 }, { x = 390, z = -7.6 },
		{ x = -82.4, z = 40 }, { x = -97.6, z = 100 }, { x = -82.4, z = 160 }, { x = -97.6, z = 220 },
		{ x = -82.4, z = 280 }, { x = -97.6, z = 340 }, { x = -82.4, z = 390 },
		{ x = -97.6, z = -40 }, { x = -82.4, z = -100 }, { x = -97.6, z = -160 }, { x = -82.4, z = -220 },
		{ x = -97.6, z = -280 }, { x = -82.4, z = -340 }, { x = -97.6, z = -390 },
		{ x = -250, z = 116.2 }, { x = -170, z = 103.8 }, { x = -90, z = 116.2 },
		{ x = 70, z = 103.8 }, { x = 150, z = 116.2 }, { x = 230, z = 103.8 },
		{ x = -250, z = -103.8 }, { x = -170, z = -116.2 }, { x = -90, z = -103.8 },
		{ x = 70, z = -116.2 }, { x = 150, z = -103.8 }, { x = 230, z = -116.2 },
		{ x = -176.2, z = -200 }, { x = -163.8, z = -120 }, { x = -176.2, z = 120 }, { x = -163.8, z = 200 },
		{ x = -266.2, z = -160 }, { x = -253.8, z = 160 },
		{ x = 136.2, z = -160 }, { x = 123.8, z = 160 },
		{ x = 246.2, z = -160 }, { x = 233.8, z = 160 },
	}
	local function fueraDeLosas(x, z)
		for _ = 1, 8 do
			for _, s in ipairs(SEGMENTOS_CAMINO) do
				local dxs, dzs = s.bx - s.ax, s.bz - s.az
				local len2 = dxs * dxs + dzs * dzs
				local t = len2 > 0 and math.clamp(((x - s.ax) * dxs + (z - s.az) * dzs) / len2, 0, 1) or 0
				local px, pz = s.ax + dxs * t, s.az + dzs * t
				local ex, ez = x - px, z - pz
				local d = sqrt(ex * ex + ez * ez)
				local margen = s.ancho * 0.5 + 0.8
				if d < margen then
					if d < 0.001 then
						local ux, uz
						if math.abs(dxs) < math.abs(dzs) then
							ux, uz = ((x >= s.ax) and 1 or -1), 0
						else
							ux, uz = 0, ((z >= s.az) and 1 or -1)
						end
						x, z = x + ux * margen, z + uz * margen
					else
						local emp = margen - d
						x, z = x + (ex / d) * emp, z + (ez / d) * emp
					end
				end
			end
		end
		return x, z
	end
	local aceptadas = {}
	for _, p in ipairs(puestos) do
		local x, z = fueraDeLosas(p.x, p.z)
		local separada = true
		for _, q in ipairs(aceptadas) do
			local dx, dz = x - q.x, z - q.z
			if dx * dx + dz * dz < 50 * 50 then
				separada = false
				break
			end
		end
		if separada then
			table.insert(aceptadas, { x = x, z = z })
			farola(farolas, x, z, 0)
		end
	end
end

-- ============================================================================
-- 6. UTILIDADES DE ARBOLES, ARBUSTOS Y ENEMIGOS (CON BILLBOARD DE VIDA)
-- ============================================================================
local function agregarBillboardVida(adornee, nombreMostrar, maxSalud, offsetY)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY or 3.5, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = rgb(20, 20, 26)
	fondo.BackgroundTransparency = 0.25
	fondo.BorderSizePixel = 0
	fondo.Parent = bb
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0, 6)
	c1.Parent = fondo

	local lblNombre = Instance.new("TextLabel")
	lblNombre.Name = "Nombre"
	lblNombre.BackgroundTransparency = 1
	lblNombre.Position = UDim2.fromOffset(6, 2)
	lblNombre.Size = UDim2.new(1, -12, 0, 18)
	lblNombre.Font = Enum.Font.GothamBold
	lblNombre.Text = nombreMostrar
	lblNombre.TextColor3 = rgb(246, 242, 232)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = rgb(52, 34, 34)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = rgb(88, 212, 92)
	relleno.BorderSizePixel = 0
	relleno.Parent = barraBg
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0, 4)
	c3.Parent = relleno

	local lblHp = Instance.new("TextLabel")
	lblHp.Name = "TextoVida"
	lblHp.BackgroundTransparency = 1
	lblHp.Size = UDim2.fromScale(1, 1)
	lblHp.Font = Enum.Font.GothamBold
	lblHp.Text = string.format("%d / %d", maxSalud, maxSalud)
	lblHp.TextColor3 = rgb(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

local function crearBaseEnemigo(padre, nombreModelo, nombreMostrar, x, z, yaw, hrpTam, hrpY, maxSalud, offsetVida)
	local m = Instance.new("Model")
	m.Name = nombreModelo
	m.Parent = padre

	local cfBase = CF(x, hrpY, z) * CFrame.Angles(0, yaw, 0)
	local hrp = parte(m, "HumanoidRootPart", hrpTam, cfBase, MAT.SmoothPlastic, rgb(120, 120, 120),
		{ Transparency = 1, CanCollide = true })
	m.PrimaryPart = hrp

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxSalud
	hum.Health = maxSalud
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m

	agregarBillboardVida(hrp, nombreMostrar, maxSalud, offsetVida)
	ocupar(x, z, 3.0)
	return m, hrp, cfBase
end

-- Enemigo: Arana (ZonaTela)
local function crearArana(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Arana", "Araña", x, z, yaw, V3(3.4, 2.0, 4.4), 1.0, 80, 2.6)
	local colCuerpo = rgb(34, 30, 42)
	local colAbdomen = rgb(48, 34, 58)
	local colPata = rgb(26, 24, 32)

	local torax = parte(m, "Torax", V3(1.8, 1.1, 1.8), base * CF(0, 0.15, -0.4), MAT.SmoothPlastic, colCuerpo)
	local abdomen = esfera(m, "Abdomen", (base * CF(0, 0.45, 1.25)).Position, 2.3, MAT.SmoothPlastic, colAbdomen)
	local cabeza = parte(m, "Head", V3(1.2, 0.9, 1.1), base * CF(0, 0.1, -1.55), MAT.SmoothPlastic, colCuerpo)
	soldar(hrp, torax)
	soldar(hrp, abdomen)
	soldar(hrp, cabeza)

	-- Ojos rojos brillantes
	for _, sx in ipairs({ -0.32, -0.12, 0.12, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 0.25, -2.08)).Position, 0.2, MAT.Neon, rgb(235, 45, 45), { CanCollide = false })
		soldar(hrp, ojo)
	end

	-- 8 patas articuladas apoyadas en Y = 0 (local Y = -1.0)
	local zPatas = { -0.95, -0.35, 0.25, 0.85 }
	for _, lado in ipairs({ -1, 1 }) do
		for i, zp in ipairs(zPatas) do
			local p0 = (base * CF(lado * 0.8, 0.15, zp)).Position
			local p1 = (base * CF(lado * 1.9, 0.75, zp + (i - 2.5) * 0.22)).Position
			local p2 = (base * CF(lado * 2.45, -0.95, zp + (i - 2.5) * 0.45)).Position
			local f1 = segmento(m, "Femur", p0, p1, 0.22, 0.22, MAT.SmoothPlastic, colPata)
			local f2 = segmento(m, "Tibia", p1, p2, 0.18, 0.18, MAT.SmoothPlastic, colPata)
			soldar(hrp, f1)
			soldar(hrp, f2)
		end
	end
	return m
end

-- Enemigo: Golem (ZonaCuarzo)
local function crearGolem(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Golem", "Gólem de Cuarzo", x, z, yaw, V3(4.2, 6.4, 3.0), 3.2, 220, 4.8)
	local colPiedraG = rgb(104, 102, 112)
	local colOscuraG = rgb(76, 74, 84)

	-- Piernas apoyadas en Y = 0 (local Y = -3.2)
	for _, sx in ipairs({ -1.05, 1.05 }) do
		local pierna = parte(m, "Pierna", V3(1.3, 2.7, 1.4), base * CF(sx, -1.85, 0), MAT.Rock, colOscuraG)
		local pie = parte(m, "Pie", V3(1.45, 0.55, 1.75), base * CF(sx, -2.92, -0.15), MAT.Slate, colPiedraG)
		soldar(hrp, pierna)
		soldar(hrp, pie)
	end

	-- Torso macizo y hombreras
	local torso = parte(m, "Torso", V3(3.6, 2.8, 2.2), base * CF(0, 0.8, 0), MAT.Rock, colPiedraG)
	local nucleo = parte(m, "NucleoCuarzo", V3(1.1, 1.1, 0.4), base * CF(0, 0.85, -1.05) * CFrame.Angles(0, 0, rad(45)),
		MAT.Neon, COL.CuarzoBrillo)
	local cabeza = parte(m, "Head", V3(1.7, 1.4, 1.6), base * CF(0, 2.75, -0.15), MAT.Rock, colOscuraG)
	soldar(hrp, torso)
	soldar(hrp, nucleo)
	soldar(hrp, cabeza)

	-- Cristales de cuarzo incrustados en el hombro
	local cr1 = parte(m, "CristalHombro1", V3(0.55, 1.5, 0.55), base * CF(1.6, 2.35, 0.1) * CFrame.Angles(rad(14), 0, rad(-22)),
		MAT.Neon, COL.Cuarzo)
	local cr2 = parte(m, "CristalHombro2", V3(0.4, 1.05, 0.4), base * CF(-1.55, 2.15, 0.2) * CFrame.Angles(rad(-10), 0, rad(24)),
		MAT.Neon, COL.Cuarzo)
	soldar(hrp, cr1)
	soldar(hrp, cr2)

	-- Ojos brillantes
	for _, sx in ipairs({ -0.38, 0.38 }) do
		local ojo = parte(m, "Ojo", V3(0.28, 0.18, 0.12), base * CF(sx, 2.85, -0.96), MAT.Neon, COL.CuarzoBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	-- Brazos largos de piedra
	for _, sx in ipairs({ -2.4, 2.4 }) do
		local hombro = parte(m, "Hombro", V3(1.3, 1.3, 1.4), base * CF(sx * 0.9, 1.65, 0), MAT.Slate, colOscuraG)
		local brazo = parte(m, "Brazo", V3(1.15, 3.1, 1.2), base * CF(sx, 0.0, -0.15) * CFrame.Angles(rad(8), 0, 0), MAT.Rock, colPiedraG)
		soldar(hrp, hombro)
		soldar(hrp, brazo)
	end
	return m
end

-- Enemigo: Guardian de Savia (ZonaSavia)
local function crearGuardianSavia(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "GuardianSavia", "Guardián de Savia", x, z, yaw, V3(3.0, 5.2, 2.4), 2.6, 130, 4.1)
	local colCorteza = rgb(86, 58, 36)
	local colMusgo = rgb(62, 108, 48)

	-- Piernas/raices apoyadas en Y = 0 (local Y = -2.6)
	for _, sx in ipairs({ -0.75, 0.75 }) do
		local pierna = parte(m, "Pierna", V3(0.85, 2.2, 0.95), base * CF(sx, -1.5, 0), MAT.Wood, colCorteza)
		local raizPie = parte(m, "RaizPie", V3(1.1, 0.45, 1.35), base * CF(sx, -2.38, -0.15), MAT.Wood, COL.MaderaOscura)
		soldar(hrp, pierna)
		soldar(hrp, raizPie)
	end

	local torso = parte(m, "Torso", V3(2.3, 2.3, 1.5), base * CF(0, 0.65, 0), MAT.Wood, colCorteza)
	local veta = parte(m, "VetaSavia", V3(0.75, 1.45, 0.22), base * CF(0, 0.65, -0.72), MAT.Neon, COL.SaviaBrillo)
	local corona = esfera(m, "CopaMusgo", (base * CF(0, 2.75, 0.1)).Position, 2.2, MAT.Grass, colMusgo)
	local cabeza = parte(m, "Head", V3(1.3, 1.25, 1.25), base * CF(0, 2.15, -0.1), MAT.Wood, colCorteza)
	soldar(hrp, torso)
	soldar(hrp, veta)
	soldar(hrp, corona)
	soldar(hrp, cabeza)

	for _, sx in ipairs({ -0.32, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 2.25, -0.72)).Position, 0.24, MAT.Neon, COL.SaviaBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	for _, sx in ipairs({ -1.55, 1.55 }) do
		local brazo = parte(m, "Brazo", V3(0.7, 2.45, 0.75), base * CF(sx, 0.45, -0.1) * CFrame.Angles(rad(10), 0, rad(sx > 0 and -8 or 8)),
			MAT.Wood, colCorteza)
		local gota = esfera(m, "GotaMano", (base * CF(sx * 1.05, -0.75, -0.25)).Position, 0.42, MAT.Neon, COL.Savia)
		soldar(hrp, brazo)
		soldar(hrp, gota)
	end
	return m
end

-- Enemigo: Lobo (ZonaBosque)
local function crearLobo(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Lobo", "Lobo", x, z, yaw, V3(2.0, 2.6, 4.2), 1.3, 100, 2.8)
	local colPelo = varia(rgb(112, 108, 104), 10)
	local colOscuro = rgb(68, 64, 62)

	local torso = parte(m, "Torso", V3(1.5, 1.25, 2.7), base * CF(0, 0.35, 0.1), MAT.SmoothPlastic, colPelo)
	local cuello = parte(m, "Cuello", V3(1.25, 1.1, 0.9), base * CF(0, 0.65, -1.25) * CFrame.Angles(rad(-18), 0, 0), MAT.SmoothPlastic, colOscuro)
	local cabeza = parte(m, "Head", V3(1.15, 0.95, 1.15), base * CF(0, 0.85, -1.9), MAT.SmoothPlastic, colPelo)
	local hocico = parte(m, "Hocico", V3(0.65, 0.55, 0.85), base * CF(0, 0.65, -2.65), MAT.SmoothPlastic, colOscuro)
	local cola = parte(m, "Cola", V3(0.38, 0.38, 1.35), base * CF(0, 0.5, 1.85) * CFrame.Angles(rad(22), 0, 0), MAT.SmoothPlastic, colOscuro)
	soldar(hrp, torso)
	soldar(hrp, cuello)
	soldar(hrp, cabeza)
	soldar(hrp, hocico)
	soldar(hrp, cola)

	for _, sx in ipairs({ -0.36, 0.36 }) do
		local oreja = parte(m, "Oreja", V3(0.28, 0.5, 0.25), base * CF(sx, 1.48, -1.75), MAT.SmoothPlastic, colOscuro)
		local ojo = parte(m, "Ojo", V3(0.18, 0.14, 0.1), base * CF(sx * 0.85, 0.95, -2.48), MAT.Neon, rgb(245, 210, 65), { CanCollide = false })
		soldar(hrp, oreja)
		soldar(hrp, ojo)
	end

	-- 4 patas apoyadas en Y = 0 (local Y = -1.3)
	for _, sx in ipairs({ -0.52, 0.52 }) do
		for _, sz in ipairs({ -0.95, 1.05 }) do
			local pata = parte(m, "Pata", V3(0.38, 1.35, 0.42), base * CF(sx, -0.625, sz), MAT.SmoothPlastic, colOscuro)
			soldar(hrp, pata)
		end
	end
	return m
end

-- Arbol variado (roble o pino) con opciones opcionales de telaranas o savia colgante
local function construirArbol(padre, x, z, estilo, escala, opciones)
	opciones = opciones or {}
	local s = escala or 1
	local m = Instance.new("Model")
	m.Name = opciones.nombre or "Arbol"
	m.Parent = padre

	local colTronco = opciones.colTronco or varia(COL.MaderaOscura, 8)
	local colHojas = opciones.colHojas or varia(HOJAS[rndI(1, #HOJAS)], 10)
	local altoTronco = (estilo == "pino" and 9.5 or 8.5) * s
	local radioTronco = (estilo == "pino" and 0.75 or 0.95) * s

	-- Tronco clavado en Y = -0.5 para no flotar nunca
	cilindro(m, "Tronco", V3(x, altoTronco * 0.5 - 0.5, z), radioTronco, altoTronco + 1.0, MAT.Wood, colTronco)
	-- Raices en la base
	for i = 1, 3 do
		local a = i * (2 * PI / 3) + rnd(-0.25, 0.25)
		parte(m, "Raiz" .. i, V3(0.55 * s, 0.9 * s, 1.6 * s),
			CF(x + cos(a) * radioTronco * 1.1, 0.25 * s, z + sin(a) * radioTronco * 1.1) * CFrame.Angles(rad(18), -a + PI / 2, 0),
			MAT.Wood, colTronco)
	end

	local yCopa = altoTronco - 0.4 * s
	local radioCopa = 4.6 * s
	if estilo == "pino" then
		for nivel = 1, 4 do
			local d = (7.4 - nivel * 1.35) * s
			local yn = (altoTronco * 0.55) + nivel * 2.1 * s
			cilindro(m, "CopaPino" .. nivel, V3(x, yn, z), d * 0.5, 2.3 * s, MAT.Grass, varia(colHojas, 8))
		end
		esfera(m, "PuntaPino", V3(x, altoTronco * 0.55 + 9.6 * s, z), 2.0 * s, MAT.Grass, varia(colHojas, 8))
	else
		esfera(m, "CopaCentro", V3(x, yCopa + 1.8 * s, z), 7.2 * s, MAT.Grass, colHojas)
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.2, 0.2)
			esfera(m, "CopaLado" .. i, V3(x + cos(a) * 2.4 * s, yCopa + rnd(0.5, 1.8) * s, z + sin(a) * 2.4 * s),
				rnd(4.6, 5.8) * s, MAT.Grass, varia(colHojas, 10))
		end
	end

	-- Telaranas colgantes o enredadas SOLO si el arbol esta marcado con opciones.conTela
	if opciones.conTela then
		m:SetAttribute("TieneTela", true)
		for i = 1, 3 do
			local a = (i / 3) * 2 * PI + rnd(-0.3, 0.3)
			local pCopa = V3(x + cos(a) * (radioCopa * 0.62), yCopa - 0.3 * s, z + sin(a) * (radioCopa * 0.62))
			local pTronco = V3(x + cos(a) * (radioTronco * 0.9), yCopa * 0.48, z + sin(a) * (radioTronco * 0.9))
			segmento(m, "HiloTela" .. i, pCopa, pTronco, 0.16, 0.16, MAT.Fabric, COL.Tela, { Transparency = 0.2, CanCollide = false })
			-- Velo de telarana colgando directamente bajo la copa
			parte(m, "TelaranaColgante" .. i, V3(1.6 * s, 2.2 * s, 0.12),
				CF(pCopa.X, pCopa.Y - 1.1 * s, pCopa.Z) * CFrame.Angles(0, -a, 0),
				MAT.Fabric, COL.TelaSeda, { Transparency = 0.3, CanCollide = false })
		end
	end

	-- Savia colgante SOLO si el arbol esta marcado con opciones.conSavia
	if opciones.conSavia then
		m:SetAttribute("TieneSavia", true)
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.25, 0.25)
			local rx = x + cos(a) * (radioCopa * 0.52)
			local rz = z + sin(a) * (radioCopa * 0.52)
			local largoHilo = rnd(1.5, 2.6) * s
			local yInicio = yCopa - 0.1 * s
			-- Hilo de savia unido a la copa y gota en la punta
			cilindro(m, "SaviaColgante" .. i, V3(rx, yInicio - largoHilo * 0.5, rz), 0.12 * s, largoHilo,
				MAT.Neon, COL.Savia, { Transparency = 0.15, CanCollide = false })
			esfera(m, "GotaSavia" .. i, V3(rx, yInicio - largoHilo, rz), 0.42 * s,
				MAT.Neon, COL.SaviaBrillo, { Transparency = 0.1, CanCollide = false })
		end
		-- Grifo de madera y cubo recolector apoyado en el suelo junto al tronco
		local angCubo = rnd(0, 2 * PI)
		local cx = x + cos(angCubo) * (radioTronco + 0.95)
		local cz = z + sin(angCubo) * (radioTronco + 0.95)
		local cubo = Instance.new("Model")
		cubo.Name = "NodoSavia"
		cubo:SetAttribute("TipoRecurso", "Savia")
		cubo.Parent = m
		cilindro(cubo, "CuboMadera", V3(cx, 0.65, cz), 0.72, 1.3, MAT.WoodPlanks, COL.Madera)
		cilindro(cubo, "SaviaCubo", V3(cx, 1.18, cz), 0.62, 0.22, MAT.Neon, COL.SaviaBrillo)
		segmento(cubo, "Espita", V3(x + cos(angCubo) * radioTronco, 2.0, z + sin(angCubo) * radioTronco),
			V3(cx, 1.75, cz), 0.2, 0.2, MAT.Wood, COL.MaderaOscura)
		cilindro(cubo, "ChorroSavia", V3(cx, 1.48, cz), 0.08, 0.6, MAT.Neon, COL.Savia, { CanCollide = false })
	end

	ocupar(x, z, 3.8 * s)
	return m
end

local function construirArbusto(padre, x, z, escala)
	local s = escala or 1
	local col = varia(HOJAS[rndI(1, #HOJAS)], 12)
	local m = Instance.new("Model")
	m.Name = "Arbusto"
	m.Parent = padre
	esfera(m, "Copa1", V3(x, 0.95 * s, z), 2.4 * s, MAT.Grass, col)
	esfera(m, "Copa2", V3(x + 0.8 * s, 0.75 * s, z + 0.45 * s), 1.8 * s, MAT.Grass, varia(col, 10))
	esfera(m, "Copa3", V3(x - 0.7 * s, 0.7 * s, z - 0.4 * s), 1.7 * s, MAT.Grass, varia(col, 10))
	ocupar(x, z, 1.9 * s)
	return m
end

-- ============================================================================
-- 7. ZONA DE TELA (PradoOeste: X = -246..-184, Z = 18..94)
-- ============================================================================
local function construirZonaTela(raiz)
	local f = carpeta(raiz, "ZonaTela")
	local fArboles = carpeta(f, "Arboles")
	local fNodos = carpeta(f, "NodosTela")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 10 arboles en el prado oeste despejado: SOLO 4 tienen telaranas colgantes/enredadas
	local arbolesTela = {
		{ x = -240, z = 28,  escala = 1.05, conTela = true  },
		{ x = -222, z = 24,  escala = 0.95, conTela = false },
		{ x = -196, z = 30,  escala = 1.10, conTela = true  },
		{ x = -242, z = 56,  escala = 1.00, conTela = false },
		{ x = -216, z = 54,  escala = 1.15, conTela = true  },
		{ x = -190, z = 58,  escala = 0.95, conTela = false },
		{ x = -238, z = 84,  escala = 1.05, conTela = false },
		{ x = -212, z = 86,  escala = 1.00, conTela = true  },
		{ x = -188, z = 84,  escala = 0.92, conTela = false },
		{ x = -202, z = 44,  escala = 0.90, conTela = false },
	}
	for i, a in ipairs(arbolesTela) do
		if libre(a.x, a.z, 3.5) then
			construirArbol(fArboles, a.x, a.z, (i % 3 == 0) and "pino" or "roble", a.escala, {
				nombre = a.conTela and ("ArbolConTela_" .. i) or ("Arbol_" .. i),
				conTela = a.conTela,
			})
		end
	end

	-- 6 puntos/nodos de tela anclados sobre el suelo
	local nodos = {
		{ x = -230, z = 40 }, { x = -206, z = 34 }, { x = -228, z = 68 },
		{ x = -202, z = 68 }, { x = -224, z = 80 }, { x = -194, z = 72 },
	}
	for i, n in ipairs(nodos) do
		if libre(n.x, n.z, 2.5) then
			local m = Instance.new("Model")
			m.Name = "NodoTela_" .. i
			m:SetAttribute("TipoRecurso", "Tela")
			m.Parent = fNodos
			local yaw = rnd(0, PI)
			local base = CF(n.x, 0, n.z) * CFrame.Angles(0, yaw, 0)
			-- Dos estacas clavadas y lienzo/telarana tensada entre ellas
			cilindroCF(m, "Estaca1", base * CF(-1.3, 1.35, 0), 0.16, 3.1, MAT.Wood, COL.MaderaOscura)
			cilindroCF(m, "Estaca2", base * CF(1.3, 1.35, 0), 0.16, 3.1, MAT.Wood, COL.MaderaOscura)
			parte(m, "Travesano", V3(2.9, 0.2, 0.2), base * CF(0, 2.55, 0), MAT.Wood, COL.Madera)
			parte(m, "MantoTela", V3(2.3, 1.9, 0.14), base * CF(0, 1.5, 0), MAT.Fabric, COL.Tela, { Transparency = 0.15 })
			esfera(m, "CapulloSeda", (base * CF(0, 0.45, 0.35)).Position, 1.05, MAT.Fabric, COL.TelaSeda)
			ocupar(n.x, n.z, 2.6)
		end
	end

	-- 4 enemigos Arana bien apoyados en el suelo
	local aranas = {
		{ x = -232, z = 50, yaw = rad(35) },
		{ x = -208, z = 48, yaw = rad(-60) },
		{ x = -220, z = 74, yaw = rad(140) },
		{ x = -196, z = 78, yaw = rad(-125) },
	}
	for _, e in ipairs(aranas) do
		if libre(e.x, e.z, 2.2) then
			crearArana(fEnemigos, e.x, e.z, e.yaw)
		end
	end
end

-- ============================================================================
-- 8. ZONA DE CUARZO (PradoEste: X = 146..224, Z = 18..94)
-- ============================================================================
local function construirZonaCuarzo(raiz)
	local f = carpeta(raiz, "ZonaCuarzo")
	local fFormaciones = carpeta(f, "Formaciones")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 12 formaciones rocosas: SOLO 5 tienen cristales de cuarzo (alternando rocas sin cuarzo)
	local formaciones = {
		{ x = 154, z = 26, escala = 1.15, conCuarzo = true  },
		{ x = 178, z = 24, escala = 1.00, conCuarzo = false },
		{ x = 204, z = 28, escala = 1.20, conCuarzo = false },
		{ x = 218, z = 42, escala = 1.10, conCuarzo = true  },
		{ x = 156, z = 54, escala = 1.05, conCuarzo = false },
		{ x = 184, z = 52, escala = 1.35, conCuarzo = true  },
		{ x = 208, z = 58, escala = 0.95, conCuarzo = false },
		{ x = 152, z = 82, escala = 1.15, conCuarzo = true  },
		{ x = 176, z = 84, escala = 1.00, conCuarzo = false },
		{ x = 202, z = 82, escala = 1.25, conCuarzo = true  },
		{ x = 218, z = 74, escala = 0.90, conCuarzo = false },
		{ x = 168, z = 40, escala = 0.90, conCuarzo = false },
	}

	for i, r in ipairs(formaciones) do
		if libre(r.x, r.z, 4.0) then
			local m = Instance.new("Model")
			m.Name = r.conCuarzo and ("VetaCuarzo_" .. i) or ("Roca_" .. i)
			if r.conCuarzo then m:SetAttribute("TipoRecurso", "Cuarzo") end
			m.Parent = fFormaciones

			local s = r.escala
			local yaw = rnd(0, 2 * PI)
			local base = CF(r.x, 0, r.z) * CFrame.Angles(0, yaw, 0)
			-- Roca principal y dos rocas laterales bien asentadas en el suelo
			parte(m, "RocaBase", V3(4.6 * s, 3.2 * s, 4.2 * s), base * CF(0, 1.2 * s, 0) * CFrame.Angles(rad(4), 0, rad(-5)),
				MAT.Rock, varia(COL.Roca, 12))
			parte(m, "RocaLado1", V3(3.0 * s, 2.2 * s, 2.8 * s), base * CF(2.1 * s, 0.85 * s, 0.9 * s) * CFrame.Angles(0, rad(28), rad(8)),
				MAT.Slate, varia(COL.RocaOscura, 10))
			parte(m, "RocaLado2", V3(2.6 * s, 1.9 * s, 2.5 * s), base * CF(-1.9 * s, 0.7 * s, -0.8 * s) * CFrame.Angles(rad(-6), rad(-22), 0),
				MAT.Rock, varia(COL.RocaClara, 10))

			-- Cristales de cuarzo SOLO en las vetas seleccionadas
			if r.conCuarzo then
				for k = 1, 5 do
					local ang = (k / 5) * 2 * PI + rnd(-0.2, 0.2)
					local altoC = rnd(2.2, 3.8) * s
					local anchoC = rnd(0.55, 0.95) * s
					local off = V3(cos(ang) * 1.1 * s, 2.1 * s + altoC * 0.25, sin(ang) * 1.1 * s)
					local cfC = base * CF(off) * CFrame.Angles(rad(rnd(-20, 20)), ang, rad(rnd(-20, 20)))
					local cr = parte(m, "CristalCuarzo" .. k, V3(anchoC, altoC, anchoC), cfC,
						(k % 2 == 0) and MAT.Neon or MAT.Glass, (k % 2 == 0) and COL.CuarzoBrillo or COL.Cuarzo,
						{ Transparency = (k % 2 == 0) and 0.1 or 0.2 })
					if k == 1 then
						luz(cr, COL.CuarzoBrillo, 0.9, 14)
					end
				end
			end
			ocupar(r.x, r.z, 4.4 * s)
		end
	end

	-- 3 enemigos Golem apoyados en el suelo
	local golems = {
		{ x = 168, z = 66, yaw = rad(-30) },
		{ x = 196, z = 40, yaw = rad(115) },
		{ x = 190, z = 70, yaw = rad(-145) },
	}
	for _, g in ipairs(golems) do
		if libre(g.x, g.z, 3.0) then
			crearGolem(fEnemigos, g.x, g.z, g.yaw)
		end
	end
end

-- ============================================================================
-- 9. ZONA DE SAVIA (PradoEste Sur: X = 36..114, Z = -94..-18)
-- ============================================================================
local function construirZonaSavia(raiz)
	local f = carpeta(raiz, "ZonaSavia")
	local fArboles = carpeta(f, "Arboles")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 11 arboles: SOLO 5 seleccionados tienen savia colgante y cubo recolector
	local arbolesSavia = {
		{ x = 44,  z = -28, escala = 1.10, conSavia = true  },
		{ x = 68,  z = -24, escala = 0.95, conSavia = false },
		{ x = 96,  z = -30, escala = 1.15, conSavia = true  },
		{ x = 108, z = -52, escala = 1.00, conSavia = false },
		{ x = 42,  z = -58, escala = 1.05, conSavia = false },
		{ x = 74,  z = -54, escala = 1.20, conSavia = true  },
		{ x = 94,  z = -66, escala = 0.95, conSavia = false },
		{ x = 46,  z = -84, escala = 1.10, conSavia = true  },
		{ x = 72,  z = -86, escala = 1.00, conSavia = false },
		{ x = 102, z = -84, escala = 1.15, conSavia = true  },
		{ x = 58,  z = -42, escala = 0.92, conSavia = false },
	}
	for i, a in ipairs(arbolesSavia) do
		if libre(a.x, a.z, 4.0) then
			construirArbol(fArboles, a.x, a.z, "roble", a.escala, {
				nombre = a.conSavia and ("ArbolSavia_" .. i) or ("Arbol_" .. i),
				conSavia = a.conSavia,
				colHojas = a.conSavia and rgb(86, 128, 44) or nil,
			})
		end
	end

	-- 4 enemigos Guardianes de Savia asignados a la zona
	local guardianes = {
		{ x = 58, z = -66, yaw = rad(20) },
		{ x = 84, z = -40, yaw = rad(-80) },
		{ x = 86, z = -76, yaw = rad(150) },
		{ x = 62, z = -76, yaw = rad(-45) },
	}
	for _, g in ipairs(guardianes) do
		if libre(g.x, g.z, 2.6) then
			crearGuardianSavia(fEnemigos, g.x, g.z, g.yaw)
		end
	end
end

-- ============================================================================
-- 10. ZONA DE BOSQUE (PradoEste Norte: X = 36..114, Z = 18..94)
-- ============================================================================
local function construirZonaBosque(raiz)
	local f = carpeta(raiz, "ZonaBosque")
	local fArboles = carpeta(f, "Arboles")
	local fArbustos = carpeta(f, "Arbustos")
	local fEnemigos = carpeta(f, "Enemigos")

	-- Agrupacion densa de arboles variados (roble y pino) sin pisar caminos ni el rio
	local arbolesBosque = {
		{ 40, 24, "pino", 1.15 }, { 54, 22, "roble", 1.05 }, { 70, 24, "pino", 1.20 },
		{ 88, 22, "roble", 1.00 }, { 106, 26, "pino", 1.10 }, { 42, 42, "roble", 1.15 },
		{ 58, 38, "pino", 1.00 }, { 76, 40, "roble", 1.20 }, { 94, 38, "pino", 1.15 },
		{ 110, 44, "roble", 1.05 }, { 40, 60, "pino", 1.10 }, { 54, 56, "roble", 0.95 },
		{ 72, 58, "pino", 1.25 }, { 90, 56, "roble", 1.10 }, { 108, 62, "pino", 1.05 },
		{ 42, 78, "roble", 1.05 }, { 58, 76, "pino", 1.15 }, { 74, 78, "roble", 1.10 },
		{ 92, 74, "pino", 1.05 }, { 108, 82, "roble", 1.15 }, { 50, 90, "pino", 1.00 },
		{ 84, 90, "roble", 1.05 },
	}
	for i, a in ipairs(arbolesBosque) do
		if libre(a[1], a[2], 3.5) then
			construirArbol(fArboles, a[1], a[2], a[3], a[4], { nombre = "ArbolBosque_" .. i })
		end
	end

	-- 18 arbustos repartidos por el sotobosque
	for _ = 1, 18 do
		for _ = 1, 10 do
			local bx, bz = rnd(38, 112), rnd(20, 92)
			if libre(bx, bz, 2.0) then
				construirArbusto(fArbustos, bx, bz, rnd(0.85, 1.3))
				break
			end
		end
	end

	-- 5 enemigos Lobo bien apoyados sobre el suelo
	local lobos = {
		{ x = 48, z = 32, yaw = rad(40) },
		{ x = 82, z = 30, yaw = rad(-70) },
		{ x = 64, z = 48, yaw = rad(110) },
		{ x = 98, z = 66, yaw = rad(-140) },
		{ x = 66, z = 84, yaw = rad(15) },
	}
	for _, l in ipairs(lobos) do
		if libre(l.x, l.z, 2.2) then
			crearLobo(fEnemigos, l.x, l.z, l.yaw)
		end
	end
end

-- ============================================================================
-- 11. FLORES SILVESTRES Y HIERBA ALTA
-- ============================================================================
local function construirVegetacion(raiz)
	local f = carpeta(raiz, "Vegetacion")

	local function hierbaBaja(padre, x, z)
		local s = rnd(0.6, 1.1)
		local col = varia(VERDES[rndI(1, #VERDES)], 12)
		local cf = CF(x, 0.28 * s, z) * CFrame.Angles(0, rnd(0, 2 * PI), rad(rnd(8, 22)))
		parte(padre, "HierbaBaja", V3(0.1 * s, 0.55 * s, 0.16 * s), cf, MAT.Grass, col,
			{ CanCollide = false, CastShadow = false })
	end

	for _ = 1, 360 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 3.0) then
			parcheFlores(f, x, z, rndI(4, 7))
		end
	end

	for _ = 1, 900 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 2.2) then
			mataHierba(f, x, z, rnd(0.85, 1.35))
		end
	end

	for _ = 1, 180 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 2.0) then
			flor(f, x, z, rndI(1, #TIPOS_FLOR), rnd(0.9, 1.15))
		end
	end

	for _ = 1, 5200 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 1.6) then
			hierbaBaja(f, x, z)
		end
	end

	-- Barrido final: cualquier pieza que rozara el pavimento se elimina
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then
			local x, z = d.Position.X, d.Position.Z
			local dxp, dzp = x - PLAZA.x, z - PLAZA.z
			local sobrePavimento = (dxp * dxp + dzp * dzp < 31 * 31)
				or (math.abs(x) < 29 and math.abs(z) < 10)
				or (math.abs(x) < 29 and math.abs(math.abs(z) - 110) < 10)
			if not sobrePavimento then
				for _, s in ipairs(SEGMENTOS_CAMINO) do
					if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 0.8 then
						sobrePavimento = true
						break
					end
				end
			end
			if sobrePavimento then d:Destroy() end
		end
	end
end

-- EJECUCION: construir todo el mapa
local raiz = Instance.new("Folder")
raiz.Name = "MapaMedieval"
raiz.Parent = Workspace
construirTerreno(raiz)
construirRio(raiz)
construirPlaza(raiz)
construirPuente(raiz)
construirPuentesSecundarios(raiz)
construirCaminos(raiz)
construirZonaTela(raiz)
construirZonaCuarzo(raiz)
construirZonaSavia(raiz)
construirZonaBosque(raiz)
construirVegetacion(raiz)
print("Mapa medieval v8 construido en Workspace.MapaMedieval (con ZonaTela, ZonaCuarzo, ZonaSavia y ZonaBosque)")