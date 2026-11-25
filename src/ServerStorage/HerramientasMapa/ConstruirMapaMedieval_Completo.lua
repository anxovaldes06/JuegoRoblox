--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v12 (ASCII limpio - ejecutar en Command Bar en modo Edit)
  Crea Workspace.MapaMedieval. Todas las piezas Anchored = true.
  v11: Herreria detallada, Tienda del Mercader, Zona del Cazador, Zona de
  Bandidos (con Workspace.EnemigosMision), calaveras ambientales y NPC con
  cuerpo detallado (construirNPC). La limpieza de objetos antiguos es NO
  destructiva: se mueven a ServerStorage.MapaAnterior_Backup.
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
			NPC_Herrero = true, NPC_Mercader = true, NPC_Cazador = true,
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

local PLAZA = { x = -90, z = 0 }

local SEGMENTOS_CAMINO = {
	{ ax = -580, az = 0, bx = -116.5, bz = 0, ancho = 11 },
	{ ax = -63.5, az = 0, bx = -26, bz = 0, ancho = 11 },
	{ ax = 26, az = 0, bx = 580, bz = 0, ancho = 11 },
	{ ax = -90, az = 26.5, bx = -90, bz = 580, ancho = 11 },
	{ ax = -90, az = -26.5, bx = -90, bz = -580, ancho = 11 },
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
	if math.abs(x) > 460 or math.abs(z) > 460 then return false end
	if math.abs(x) < 20 + m then return false end
	if math.abs(x) < 29 + m and math.abs(z) < 10 + m then return false end
	if math.abs(x) < 29 + m and math.abs(math.abs(z) - 110) < 10 + m then return false end
	local dxp, dzp = x - PLAZA.x, z - PLAZA.z
	if dxp * dxp + dzp * dzp < (32 + m) * (32 + m) then return false end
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
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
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
		P("GorgueraRizo", V3(0.3, 0.3, 0.3), tb * CF(cos(a) * 0.78, 1.0, sin(a) * 0.78), MAT.Fabric, rgb(240, 236, 226), { Shape = Enum.PartType.Ball })
	end
	-- bolsas de dinero en el cinturon
	P("BolsaDinero", V3(0.62, 0.66, 0.5), tb * CF(0.88, -1.2, -0.52), MAT.Fabric, rgb(126, 86, 44), { Shape = Enum.PartType.Ball })
	P("BolsaDineroAtadura", V3(0.28, 0.12, 0.28), tb * CF(0.88, -0.9, -0.52), MAT.Leather, rgb(60, 40, 24))
	P("BolsaDineroMoneda", V3(0.2, 0.2, 0.05), tb * CF(0.88, -1.3, -0.78), MAT.Metal, COL.Dorado)
	P("BolsaPequena", V3(0.48, 0.5, 0.4), tb * CF(-0.9, -1.15, -0.5), MAT.Leather, rgb(80, 54, 34), { Shape = Enum.PartType.Ball })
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
		P("Hombro", V3(1.0, 1.0, 1.0), tb * CF(s * 1.3, 0.85, 0), MAT.Fabric, c.manga, { Shape = Enum.PartType.Ball })
	end

	local X = { m = m, P = P, base = base, tb = tb, cab = cab, c = c }

	-- brazo articulado rigido: hombro -> codo -> mano. Devuelve CFrame de la mano
	function X.brazo(lado, p1, r1, p2)
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.42, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.88, 1.25, 0.88), sh * CF(0, -0.6, 0), MAT.Fabric, c.manga)
		P("CosturaManga" .. n, V3(0.9, 0.06, 0.9), sh * CF(0, -0.25, 0), MAT.Fabric, oscurecer(c.manga, 0.8))
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.8, 0.8, 0.8), codo, MAT.Fabric, c.manga, { Shape = Enum.PartType.Ball })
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
-- 2. TERRENO, MONTANAS Y RIO
-- ============================================================================
local function construirTerreno(raiz)
	local f = carpeta(raiz, "Terreno")

	parte(f, "PradoOeste", V3(566, 4, 1164), V3(-297, -2, 0), MAT.Grass, COL.Hierba)
	parte(f, "PradoEste", V3(566, 4, 1164), V3(297, -2, 0), MAT.Grass, COL.Hierba)

	pcall(function()
		Workspace.Terrain:Clear()
		Workspace.Terrain.Decoration = false
	end)

	local lim = carpeta(f, "LimitesInvisibles")
	for i, d in ipairs({
		{ V3(1164, 300, 4), V3(0, 150, 582) }, { V3(1164, 300, 4), V3(0, 150, -582) },
		{ V3(4, 300, 1164), V3(582, 150, 0) }, { V3(4, 300, 1164), V3(-582, 150, 0) },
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
		parte(f, "Garganta" .. s, V3(110, 36, 14), V3(0, 16, s * 575), MAT.Slate, COL.RocaOscura)
		parte(f, "GargantaCima" .. s, V3(100, 22, 12), V3(0, 45, s * 575), MAT.Rock, COL.Roca)
	end

	-- Anillo exterior de montanas (~530 studs del centro)
	for k = 0, 20 do
		local x = -520 + k * 52 + rnd(-8, 8)
		if math.abs(x) > 52 and math.abs(x + 90) > 82 then
			montana(x, 530 + rnd(-6, 6), rnd(90, 130), rnd(68, 110), rnd(0, PI))
			montana(x, -530 + rnd(-6, 6), rnd(90, 130), rnd(68, 110), rnd(0, PI))
		end
	end
	for k = 0, 16 do
		local z = -490 + k * 62 + rnd(-8, 8)
		montana(-530 + rnd(-6, 6), z, rnd(90, 130), rnd(68, 110), rnd(0, PI))
		montana(530 + rnd(-6, 6), z, rnd(90, 130), rnd(68, 110), rnd(0, PI))
	end
end

local function construirRio(raiz)
	local f = carpeta(raiz, "Rio")
	parte(f, "LechoArena", V3(27.9, 1, 1164), V3(0, -3.5, 0), MAT.Sand, COL.Arena)
	parte(f, "Agua", V3(27.8, 2.35, 1164), V3(0, -1.775, 0), MAT.Glass, COL.Agua,
		{ Transparency = 0.35, CanCollide = false, CastShadow = false })
	for i = 1, 45 do
		local d = rnd(1.2, 3.6)
		parte(f, "RocaLecho" .. i, V3(d, d * rnd(0.6, 1), d * rnd(0.8, 1.2)),
			CF(rnd(-12.5, 12.5), -3 + d * 0.25, rnd(-575, 575)) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
			MAT.Rock, varia(COL.Roca, 14))
	end
	for i = 1, 40 do
		local d = rnd(1, 2.6)
		local z = rnd(-575, 575)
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
-- 3. PLAZA CENTRAL, FUENTE, SPAWN Y BANCOS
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
	local hx, hz = -54, -24
	ocupar(hx, hz, 16)

	local baseCF = CF(hx, 0, hz) * CFrame.Angles(0, rad(-20), 0)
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
	for _, cara in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "LetreroHerreria"
		sg.Face = cara
		sg.Parent = tablaCartel
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = "HERRERIA"
		lbl.TextColor3 = rgb(44, 26, 12)
		lbl.TextScaled = true
		lbl.Parent = sg
	end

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
-- 3c. TIENDA DEL MERCADER (52, -17), frente +Z hacia el camino principal
-- ============================================================================
local function construirTiendaMercader(raiz)
	local f = carpeta(raiz, "TiendaMercader")
	local cx, cz = 52, -17
	ocupar(cx, cz, 10)
	ocupar(cx + 8, cz + 4.5, 3)
	local baseCF = CF(cx, 0, cz)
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
	for _, cara in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "LetreroMercader"
		sg.Face = cara
		sg.Parent = tabla
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = "MERCADER"
		lbl.TextColor3 = rgb(44, 20, 10)
		lbl.TextScaled = true
		lbl.Parent = sg
	end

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
-- 3d. ZONA DEL CAZADOR (-50, 21). El FRENTE (+Z local) mira al camino (z=0)
-- ============================================================================
local function construirZonaCazador(raiz)
	local f = carpeta(raiz, "ZonaCazador")
	local cx, cz = -50, 21
	ocupar(cx, cz, 14)
	local baseCF = CF(cx, 0, cz) * CFrame.Angles(0, PI, 0)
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
		for _, cara in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
			local sg = Instance.new("SurfaceGui")
			sg.Name = "LetreroCazador"
			sg.Face = cara
			sg.Parent = tabla
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.Text = "CAZADOR"
			lbl.TextColor3 = rgb(30, 50, 26)
			lbl.TextScaled = true
			lbl.Parent = sg
		end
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
-- 4. PUENTE DE PIEDRA Y MADERA (X -22..22, Z = 0)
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
-- 5. CAMINOS Y FAROLAS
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
-- 6. ENEMIGOS (SIN PROMPTS DE E - SOLO COMBATE POR CLICK IZQUIERDO)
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

local function crearArana(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Arana", "Arana", x, z, yaw, V3(3.4, 2.0, 4.4), 1.0, 80, 2.6)
	local colCuerpo = rgb(34, 30, 42)
	local colAbdomen = rgb(48, 34, 58)
	local colPata = rgb(26, 24, 32)

	local torax = parte(m, "Torax", V3(1.8, 1.1, 1.8), base * CF(0, 0.15, -0.4), MAT.SmoothPlastic, colCuerpo)
	local abdomen = esfera(m, "Abdomen", (base * CF(0, 0.45, 1.25)).Position, 2.3, MAT.SmoothPlastic, colAbdomen)
	local cabeza = parte(m, "Head", V3(1.2, 0.9, 1.1), base * CF(0, 0.1, -1.55), MAT.SmoothPlastic, colCuerpo)
	soldar(hrp, torax)
	soldar(hrp, abdomen)
	soldar(hrp, cabeza)

	for _, sx in ipairs({ -0.32, -0.12, 0.12, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 0.25, -2.08)).Position, 0.2, MAT.Neon, rgb(235, 45, 45), { CanCollide = false })
		soldar(hrp, ojo)
	end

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

local function crearGolem(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Golem", "Golem de Cuarzo", x, z, yaw, V3(4.2, 6.4, 3.0), 3.2, 220, 4.8)
	local colPiedraG = rgb(104, 102, 112)
	local colOscuraG = rgb(76, 74, 84)

	for _, sx in ipairs({ -1.05, 1.05 }) do
		local pierna = parte(m, "Pierna", V3(1.3, 2.7, 1.4), base * CF(sx, -1.85, 0), MAT.Rock, colOscuraG)
		local pie = parte(m, "Pie", V3(1.45, 0.55, 1.75), base * CF(sx, -2.92, -0.15), MAT.Slate, colPiedraG)
		soldar(hrp, pierna)
		soldar(hrp, pie)
	end

	local torso = parte(m, "Torso", V3(3.6, 2.8, 2.2), base * CF(0, 0.8, 0), MAT.Rock, colPiedraG)
	local nucleo = parte(m, "NucleoCuarzo", V3(1.1, 1.1, 0.4), base * CF(0, 0.85, -1.05) * CFrame.Angles(0, 0, rad(45)),
		MAT.Neon, COL.CuarzoBrillo)
	local cabeza = parte(m, "Head", V3(1.7, 1.4, 1.6), base * CF(0, 2.75, -0.15), MAT.Rock, colOscuraG)
	soldar(hrp, torso)
	soldar(hrp, nucleo)
	soldar(hrp, cabeza)

	local cr1 = parte(m, "CristalHombro1", V3(0.55, 1.5, 0.55), base * CF(1.6, 2.35, 0.1) * CFrame.Angles(rad(14), 0, rad(-22)),
		MAT.Neon, COL.Cuarzo)
	local cr2 = parte(m, "CristalHombro2", V3(0.4, 1.05, 0.4), base * CF(-1.55, 2.15, 0.2) * CFrame.Angles(rad(-10), 0, rad(24)),
		MAT.Neon, COL.Cuarzo)
	soldar(hrp, cr1)
	soldar(hrp, cr2)

	for _, sx in ipairs({ -0.38, 0.38 }) do
		local ojo = parte(m, "Ojo", V3(0.28, 0.18, 0.12), base * CF(sx, 2.85, -0.96), MAT.Neon, COL.CuarzoBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	for _, sx in ipairs({ -2.4, 2.4 }) do
		local hombro = parte(m, "Hombro", V3(1.3, 1.3, 1.4), base * CF(sx * 0.9, 1.65, 0), MAT.Slate, colOscuraG)
		local brazo = parte(m, "Brazo", V3(1.15, 3.1, 1.2), base * CF(sx, 0.0, -0.15) * CFrame.Angles(rad(8), 0, 0), MAT.Rock, colPiedraG)
		soldar(hrp, hombro)
		soldar(hrp, brazo)
	end
	return m
end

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

	for _, sx in ipairs({ -0.52, 0.52 }) do
		for _, sz in ipairs({ -0.95, 1.05 }) do
			local pata = parte(m, "Pata", V3(0.38, 1.35, 0.42), base * CF(sx, -0.625, sz), MAT.SmoothPlastic, colOscuro)
			soldar(hrp, pata)
		end
	end
	return m
end

-- ============================================================================
-- 6b. BANDIDO (rig compatible con IAEnemigos: nombres y geometria segun contrato)
--     Marco HRP: origen en el HRP, suelo en y=-3.0, cara a -Z, brazo del arma = +X
-- ============================================================================
local function crearCuchillo(m, hrp, base, ox, oy, oz)
	local function K(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, mezcla({ CanCollide = false }, ex))
		soldar(hrp, p)
		return p
	end
	local function KC(n, cf, radio, alto, mat, col)
		local p = cilindroCF(m, n, base * cf, radio, alto, mat, col, { CanCollide = false })
		soldar(hrp, p)
		return p
	end
	local pos = CF(ox, oy, oz)
	KC("CuchilloMango", pos, 0.17, 0.7, MAT.Leather, rgb(74, 46, 28))
	for i, dy in ipairs({ -0.22, 0, 0.22 }) do
		KC("CuchilloAnillo" .. i, pos * CF(0, dy, 0), 0.2, 0.06, MAT.Leather, rgb(36, 24, 16))
	end
	K("CuchilloPomo", V3(0.36, 0.36, 0.36), pos * CF(0, 0.45, 0), MAT.Metal, COL.Dorado, { Shape = Enum.PartType.Ball })
	K("CuchilloGuarda", V3(0.24, 0.14, 0.75), pos * CF(0, -0.4, 0), MAT.Metal, rgb(150, 150, 162))
	K("CuchilloHoja", V3(0.2, 1.0, 0.45), pos * CF(0, -0.95, 0), MAT.Metal, COL.Acero)
	K("CuchilloFilo", V3(0.23, 0.98, 0.07), pos * CF(0, -0.95, -0.02), MAT.Metal, rgb(226, 232, 242))
	K("CuchilloAcanaladura", V3(0.215, 0.7, 0.07), pos * CF(0, -0.85, 0.1), MAT.Metal, rgb(58, 60, 68))
	local punta = cuna(m, "CuchilloPunta", V3(0.2, 0.4, 0.45), base * pos * CF(0, -1.65, 0) * CFrame.Angles(0, 0, PI),
		MAT.Metal, COL.Acero, { CanCollide = false })
	soldar(hrp, punta)
end

local function crearBandido(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Bandido", "Bandido", x, z, yaw, V3(2, 2, 1), 3.0, 35, 3.9)
	m:SetAttribute("GiroFrontal", 0)

	local function Q(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, ex)
		soldar(hrp, p)
		return p
	end
	local NC = { CanCollide = false }
	local BOLA = { Shape = Enum.PartType.Ball, CanCollide = false }

	local piel = rgb(204, 156, 118)
	local tunica = rgb(112, 54, 42)
	local cuero = rgb(70, 46, 30)
	local capaCol = rgb(46, 40, 46)
	local capuchaCol = rgb(34, 32, 40)
	local bandanaCol = rgb(150, 38, 34)
	local pantCol = rgb(80, 72, 60)

	-- torso y capas
	Q("Torso", V3(2.0, 2.0, 1.0), CF(), MAT.Fabric, tunica)
	Q("FaldaTunica", V3(2.1, 0.55, 1.1), CF(0, -1.2, 0), MAT.Fabric, oscurecer(tunica, 0.9), NC)
	Q("ChalecoIzq", V3(0.9, 1.7, 0.12), CF(-0.55, 0.15, -0.56), MAT.Leather, cuero, NC)
	Q("ChalecoDer", V3(0.9, 1.7, 0.12), CF(0.55, 0.15, -0.56), MAT.Leather, cuero, NC)
	Q("ChalecoEspalda", V3(1.95, 1.7, 0.1), CF(0, 0.15, 0.56), MAT.Leather, cuero, NC)
	Q("CosturaChaleco", V3(0.05, 1.5, 0.05), CF(0, 0.15, -0.6), MAT.Fabric, rgb(150, 120, 80), NC)
	Q("ParcheTunicaA", V3(0.55, 0.5, 0.05), CF(-0.5, -0.45, -0.64), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("ParcheTunicaB", V3(0.45, 0.4, 0.05), CF(0.6, 0.55, -0.64), MAT.Fabric, rgb(150, 120, 70), NC)
	Q("Cinturon", V3(2.1, 0.32, 1.1), CF(0, -0.85, 0), MAT.Leather, rgb(52, 34, 22), NC)
	Q("Hebilla", V3(0.45, 0.34, 0.1), CF(0, -0.85, -0.58), MAT.Metal, rgb(176, 160, 110), NC)
	Q("HebillaHueco", V3(0.26, 0.18, 0.12), CF(0, -0.85, -0.59), MAT.Leather, rgb(52, 34, 22), NC)
	Q("BolsaCinturon", V3(0.55, 0.6, 0.4), CF(-0.85, -1.2, -0.55), MAT.Leather, rgb(84, 56, 36), NC)
	Q("BolsaSolapa", V3(0.6, 0.25, 0.44), CF(-0.85, -0.98, -0.55), MAT.Leather, rgb(64, 42, 28), NC)
	Q("BandoleraFrente", V3(0.26, 2.35, 0.1), CF(0, 0.1, -0.64) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, cuero, NC)
	Q("BandoleraEspalda", V3(0.26, 2.35, 0.1), CF(0, 0.1, 0.62) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, cuero, NC)
	Q("BandoleraHebilla", V3(0.22, 0.24, 0.1), CF(0.35, 0.3, -0.7) * CFrame.Angles(0, 0, rad(-33)), MAT.Metal, rgb(176, 160, 110), NC)
	for i = 0, 2 do
		Q("BandoleraBolsillo", V3(0.2, 0.3, 0.12), CF(-0.2 + i * -0.18, -0.2 - i * 0.27, -0.72) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, rgb(60, 40, 26), NC)
	end
	Q("Capa", V3(2.1, 1.7, 0.2), CF(0, 0.15, 0.68), MAT.Fabric, capaCol, NC)
	Q("CapaBorde", V3(2.12, 0.14, 0.22), CF(0, -0.72, 0.7), MAT.Fabric, oscurecer(capaCol, 0.7), NC)
	Q("CapaHombros", V3(2.1, 0.35, 1.15), CF(0, 1.02, 0.04), MAT.Fabric, capaCol, NC)

	-- cabeza y cara (cara a -Z)
	Q("Cuello", V3(0.55, 0.35, 0.55), CF(0, 1.07, 0), MAT.SmoothPlastic, oscurecer(piel, 0.9), NC)
	Q("Cabeza", V3(1.3, 1.3, 1.3), CF(0, 1.8, 0), MAT.SmoothPlastic, piel)
	Q("OjoI", V3(0.28, 0.2, 0.06), CF(-0.3, 1.92, -0.665), MAT.SmoothPlastic, rgb(240, 236, 226), NC)
	Q("OjoD", V3(0.28, 0.2, 0.06), CF(0.3, 1.92, -0.665), MAT.SmoothPlastic, rgb(240, 236, 226), NC)
	Q("OjoPupilaI", V3(0.12, 0.14, 0.05), CF(-0.3, 1.92, -0.7), MAT.SmoothPlastic, rgb(16, 12, 12), NC)
	Q("OjoPupilaD", V3(0.12, 0.14, 0.05), CF(0.3, 1.92, -0.7), MAT.SmoothPlastic, rgb(16, 12, 12), NC)
	Q("CejasIzq", V3(0.42, 0.11, 0.09), CF(-0.3, 2.12, -0.68) * CFrame.Angles(0, 0, rad(-22)), MAT.SmoothPlastic, rgb(34, 24, 18), NC)
	Q("CejasDer", V3(0.42, 0.11, 0.09), CF(0.3, 2.12, -0.68) * CFrame.Angles(0, 0, rad(22)), MAT.SmoothPlastic, rgb(34, 24, 18), NC)
	Q("Nariz", V3(0.25, 0.35, 0.25), CF(0, 1.88, -0.76), MAT.SmoothPlastic, oscurecer(piel, 0.93), NC)
	Q("Cicatriz", V3(0.07, 0.5, 0.05), CF(0.38, 1.98, -0.67) * CFrame.Angles(0, 0, rad(-25)), MAT.SmoothPlastic, rgb(190, 118, 108), NC)
	Q("Bandana", V3(1.4, 0.62, 1.4), CF(0, 1.5, 0), MAT.Fabric, bandanaCol, NC)
	Q("BandanaBorde", V3(1.42, 0.1, 1.42), CF(0, 1.8, 0), MAT.Fabric, oscurecer(bandanaCol, 0.75), NC)
	Q("NudoBandana", V3(0.35, 0.35, 0.3), CF(0, 1.5, 0.82), MAT.Fabric, bandanaCol, NC)
	Q("ColaBandanaI", V3(0.15, 0.55, 0.08), CF(-0.14, 1.12, 0.9) * CFrame.Angles(0, 0, rad(10)), MAT.Fabric, bandanaCol, NC)
	Q("ColaBandanaD", V3(0.15, 0.5, 0.08), CF(0.14, 1.14, 0.9) * CFrame.Angles(0, 0, rad(-14)), MAT.Fabric, bandanaCol, NC)
	Q("CapuchaTecho", V3(1.6, 0.45, 1.65), CF(0, 2.52, 0), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaAtras", V3(1.6, 1.45, 0.3), CF(0, 1.9, 0.82), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaLadoIzq", V3(0.3, 1.35, 1.5), CF(-0.8, 1.95, 0.05), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaLadoDer", V3(0.3, 1.35, 1.5), CF(0.8, 1.95, 0.05), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaFrente", V3(1.5, 0.22, 0.35), CF(0, 2.35, -0.78), MAT.Fabric, oscurecer(capuchaCol, 0.8), NC)
	Q("SombraCapucha", V3(1.2, 0.14, 0.05), CF(0, 2.22, -0.67), MAT.SmoothPlastic, rgb(14, 12, 16), { CanCollide = false, Transparency = 0.4 })

	-- brazos (una sola parte por brazo), mangas, brazales, manos
	Q("BrazoDer", V3(0.8, 2.0, 0.8), CF(1.4, 0, 0), MAT.SmoothPlastic, piel)
	Q("BrazoIzq", V3(0.8, 2.0, 0.8), CF(-1.4, 0, 0), MAT.SmoothPlastic, piel)
	Q("MangaDer", V3(0.92, 1.3, 0.92), CF(1.4, 0.35, 0), MAT.Fabric, oscurecer(tunica, 1.05), NC)
	Q("MangaIzq", V3(0.92, 1.3, 0.92), CF(-1.4, 0.35, 0), MAT.Fabric, oscurecer(tunica, 1.05), NC)
	Q("ParcheMangaIzq", V3(0.5, 0.4, 0.95), CF(-1.4, 0.4, 0), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("BrazalDer", V3(0.9, 0.45, 0.9), CF(1.4, -0.55, 0), MAT.Leather, cuero, NC)
	Q("BrazalIzq", V3(0.9, 0.45, 0.9), CF(-1.4, -0.55, 0), MAT.Fabric, rgb(150, 130, 96), NC)
	Q("ManoDer", V3(0.65, 0.65, 0.65), CF(1.4, -0.95, 0), MAT.SmoothPlastic, piel)
	Q("ManoIzq", V3(0.65, 0.65, 0.65), CF(-1.4, -0.95, 0), MAT.SmoothPlastic, piel)
	-- hombrera de cuero asimetrica (solo lado derecho)
	Q("HombreraDer", V3(1.2, 0.3, 1.25), CF(1.5, 1.1, 0) * CFrame.Angles(0, 0, rad(-12)), MAT.Leather, cuero, NC)
	Q("HombreraSup", V3(0.9, 0.2, 1.0), CF(1.5, 1.3, 0) * CFrame.Angles(0, 0, rad(-12)), MAT.Leather, oscurecer(cuero, 1.2), NC)
	for i = -1, 1 do
		Q("HombreraRemache", V3(0.12, 0.12, 0.12), CF(1.5 + i * 0.2, 1.4 + i * 0.04, -0.4), MAT.Metal, rgb(176, 160, 110), BOLA)
	end
	Q("ParcheHombroIzq", V3(0.6, 0.3, 0.9), CF(-1.4, 1.05, 0), MAT.Fabric, rgb(150, 120, 70), NC)

	-- piernas, botas con vuelta
	Q("PiernaDer", V3(0.95, 2.0, 0.95), CF(0.5, -2.0, 0), MAT.Fabric, pantCol)
	Q("PiernaIzq", V3(0.95, 2.0, 0.95), CF(-0.5, -2.0, 0), MAT.Fabric, pantCol)
	Q("ParcheRemiendoA", V3(0.55, 0.5, 0.04), CF(0.5, -1.6, -0.49), MAT.Fabric, rgb(110, 60, 50), NC)
	Q("ParcheRemiendoB", V3(0.5, 0.55, 0.04), CF(-0.5, -2.0, -0.49), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("CorreaPantalonD", V3(1.0, 0.1, 1.0), CF(0.5, -1.9, 0), MAT.Leather, cuero, NC)
	Q("BotaDer", V3(1.0, 0.45, 1.25), CF(0.5, -2.775, -0.12), MAT.Leather, rgb(48, 34, 26))
	Q("BotaIzq", V3(1.0, 0.45, 1.25), CF(-0.5, -2.775, -0.12), MAT.Leather, rgb(48, 34, 26))
	Q("VueltaBotaDer", V3(1.08, 0.22, 1.08), CF(0.5, -2.47, 0), MAT.Leather, rgb(80, 58, 40), NC)
	Q("VueltaBotaIzq", V3(1.08, 0.22, 1.08), CF(-0.5, -2.47, 0), MAT.Leather, rgb(80, 58, 40), NC)

	-- cuchillo detallado en la mano derecha (hoja hacia abajo)
	crearCuchillo(m, hrp, base, 1.4, -0.95, 0)
	return m
end

-- ============================================================================
-- 6c. GOBLIN (rig compatible con IAEnemigos)
-- ============================================================================
local function crearGoblin(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Goblin", "Goblin", x, z, yaw, V3(1.6, 1.4, 0.9), 2.0, 25, 3.0)
	m:SetAttribute("TipoEnemigo", "Goblin")

	local piel   = rgb(102, 148, 76)
	local oscuro = rgb( 72, 108, 56)
	local NC = { CanCollide = false }

	local function Q(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, ex)
		soldar(hrp, p)
		return p
	end

	Q("Torso",     V3(1.1, 1.0, 0.8),   CF(0,     0.15,  0),    MAT.SmoothPlastic, piel)
	Q("Head",      V3(0.95, 0.80, 0.90), CF(0,     1.05, -0.05), MAT.SmoothPlastic, piel)
	Q("OjoI",      V3(0.20, 0.15, 0.08), CF(-0.22, 1.15, -0.50), MAT.Neon, rgb(230, 190, 40), NC)
	Q("OjoD",      V3(0.20, 0.15, 0.08), CF( 0.22, 1.15, -0.50), MAT.Neon, rgb(230, 190, 40), NC)
	Q("OrejaI", V3(0.08, 0.50, 0.38),
		CF(-0.52, 1.42, -0.08) * CFrame.Angles(0, rad(-10), rad(-32)), MAT.SmoothPlastic, oscuro, NC)
	Q("OrejaD", V3(0.08, 0.50, 0.38),
		CF( 0.52, 1.42, -0.08) * CFrame.Angles(0,  rad(10),  rad(32)), MAT.SmoothPlastic, oscuro, NC)
	for _, sx in ipairs({ -0.38, 0.38 }) do
		Q("Pierna", V3(0.40, 0.85, 0.40), CF(sx, -0.68, 0), MAT.SmoothPlastic, oscuro)
	end
	Q("BrazoI",    V3(0.36, 0.80, 0.36), CF(-0.73, 0.22, 0), MAT.SmoothPlastic, piel)
	Q("BrazoD",    V3(0.36, 0.80, 0.36), CF( 0.73, 0.22, 0), MAT.SmoothPlastic, piel)
	Q("ClavaMango", V3(0.18, 1.0, 0.18),
		CF(0.76, -0.05, -0.46) * CFrame.Angles(rad(28), 0, rad(-8)), MAT.WoodPlanks, COL.MaderaOscura, NC)
	Q("ClavaNudo", V3(0.48, 0.38, 0.48),
		CF(0.76, 0.46, -0.76) * CFrame.Angles(rad(28), 0, 0), MAT.Wood, varia(COL.Madera, 15),
		mezcla(NC, { Shape = Enum.PartType.Ball }))
	return m
end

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

	cilindro(m, "Tronco", V3(x, altoTronco * 0.5 - 0.5, z), radioTronco, altoTronco + 1.0, MAT.Wood, colTronco)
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

	-- Solo se genera tela en ZonaTela cuando opciones.conTela == true
	if opciones.conTela then
		m:SetAttribute("TieneTela", true)
		m:SetAttribute("TipoRecurso", "Tela")
		for i = 1, 3 do
			local a = (i / 3) * 2 * PI + rnd(-0.3, 0.3)
			local pCopa = V3(x + cos(a) * (radioCopa * 0.62), yCopa - 0.3 * s, z + sin(a) * (radioCopa * 0.62))
			local pTronco = V3(x + cos(a) * (radioTronco * 0.9), yCopa * 0.48, z + sin(a) * (radioTronco * 0.9))
			segmento(m, "HiloTela" .. i, pCopa, pTronco, 0.16, 0.16, MAT.Fabric, COL.Tela, { Transparency = 0.2, CanCollide = false })
			parte(m, "TelaranaColgante" .. i, V3(1.6 * s, 2.2 * s, 0.12),
				CF(pCopa.X, pCopa.Y - 1.1 * s, pCopa.Z) * CFrame.Angles(0, -a, 0),
				MAT.Fabric, COL.TelaSeda, { Transparency = 0.3, CanCollide = false })
		end
	end

	-- Solo se genera savia en los arboles seleccionados del unico bosque de lobos
	if opciones.conSavia then
		m:SetAttribute("TieneSavia", true)
		m:SetAttribute("TipoRecurso", "Savia")
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.25, 0.25)
			local rx = x + cos(a) * (radioCopa * 0.52)
			local rz = z + sin(a) * (radioCopa * 0.52)
			local largoHilo = rnd(1.5, 2.6) * s
			local yInicio = yCopa - 0.1 * s
			cilindro(m, "SaviaColgante" .. i, V3(rx, yInicio - largoHilo * 0.5, rz), 0.12 * s, largoHilo,
				MAT.Neon, COL.Savia, { Transparency = 0.15, CanCollide = false })
			esfera(m, "GotaSavia" .. i, V3(rx, yInicio - largoHilo, rz), 0.42 * s,
				MAT.Neon, COL.SaviaBrillo, { Transparency = 0.1, CanCollide = false })
		end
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
-- 7. ZONA DE TELA Y ARANAS (PradoOeste) - Unico lugar con telaranas detalladas
-- ============================================================================
local function crearTelaranaDetallada(padre, nombre, x, z, yaw)
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Tela")
	m.Parent = padre

	local baseCF = CF(x, 2.2, z) * CFrame.Angles(0, yaw, 0)
	local nucleo = parte(m, "NucleoTelarana", V3(2.8, 2.8, 0.8), baseCF, MAT.SmoothPlastic, COL.Tela, {
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
	})
	m.PrimaryPart = nucleo

	-- Postes de apoyo para que no flote
	cilindroCF(m, "EstacaIzq", CF(x, 0, z) * CFrame.Angles(0, yaw, 0) * CF(-1.95, 1.8, 0), 0.14, 3.6, MAT.Wood, COL.MaderaOscura)
	cilindroCF(m, "EstacaDer", CF(x, 0, z) * CFrame.Angles(0, yaw, 0) * CF(1.95, 1.8, 0), 0.14, 3.6, MAT.Wood, COL.MaderaOscura)

	-- 8 hilos radiales
	for r = 1, 8 do
		local a = (r / 8) * PI
		parte(m, "HiloTela_" .. r, V3(0.08, 3.9, 0.08), baseCF * CFrame.Angles(0, 0, a), MAT.Fabric, COL.Tela, {
			Transparency = 0.15,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- 3 anillos concentricos de seda
	for nivel, radAnillo in ipairs({ 0.65, 1.25, 1.85 }) do
		local segs = 8
		local largoSeg = 2 * radAnillo * math.tan(PI / segs) + 0.08
		for s = 1, segs do
			local a = (s / segs) * 2 * PI
			local pLocal = CF(cos(a) * radAnillo, sin(a) * radAnillo, 0) * CFrame.Angles(0, 0, a + PI / 2)
			parte(m, "TelaAnillo_" .. nivel .. "_" .. s, V3(largoSeg, 0.07, 0.07), baseCF * pLocal, MAT.Fabric, COL.TelaSeda, {
				Transparency = 0.22,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end

	ocupar(x, z, 2.4)
	return m
end

local function construirZonaTela(raiz)
	local f = carpeta(raiz, "ZonaTela")
	local fArboles = carpeta(f, "Arboles")
	local fNodos = carpeta(f, "NodosTela")
	local fEnemigos = carpeta(f, "Enemigos")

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

	-- Telaranas detalladas unicamente dentro de ZonaTela (bosque de aranas)
	local nodos = {
		{ x = -230, z = 40 }, { x = -206, z = 34 }, { x = -228, z = 68 },
		{ x = -202, z = 68 }, { x = -224, z = 80 }, { x = -194, z = 72 },
		{ x = -235, z = 48 }, { x = -214, z = 42 }, { x = -209, z = 60 },
		{ x = -232, z = 76 },
	}
	for i, n in ipairs(nodos) do
		if libre(n.x, n.z, 2.2) then
			crearTelaranaDetallada(fNodos, "NodoTela_" .. i, n.x, n.z, rnd(0, PI))
		end
	end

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
-- 8A. ZONA DE PIEDRA Y GOLEMS (PradoEste Norte) - Sin Cuarzo ni Savia
-- ============================================================================
local function construirZonaGolems(raiz)
	local f = carpeta(raiz, "ZonaGolems")
	local fFormaciones = carpeta(f, "Formaciones")
	local fEnemigos = carpeta(f, "Enemigos")

	local formaciones = {
		{ x = 154, z = 26, escala = 1.15 },
		{ x = 178, z = 24, escala = 1.00 },
		{ x = 204, z = 28, escala = 1.20 },
		{ x = 218, z = 42, escala = 1.10 },
		{ x = 156, z = 54, escala = 1.05 },
		{ x = 184, z = 52, escala = 1.35 },
		{ x = 208, z = 58, escala = 0.95 },
		{ x = 152, z = 82, escala = 1.15 },
		{ x = 176, z = 84, escala = 1.00 },
		{ x = 202, z = 82, escala = 1.25 },
		{ x = 218, z = 74, escala = 0.90 },
		{ x = 168, z = 40, escala = 0.90 },
	}

	for i, r in ipairs(formaciones) do
		if libre(r.x, r.z, 4.0) then
			local m = Instance.new("Model")
			m.Name = "RocaGolem_" .. i
			m.Parent = fFormaciones

			local s = r.escala
			local yaw = rnd(0, 2 * PI)
			local base = CF(r.x, 0, r.z) * CFrame.Angles(0, yaw, 0)
			parte(m, "RocaBase", V3(4.6 * s, 3.2 * s, 4.2 * s), base * CF(0, 1.2 * s, 0) * CFrame.Angles(rad(4), 0, rad(-5)),
				MAT.Rock, varia(COL.Roca, 12))
			parte(m, "RocaLado1", V3(3.0 * s, 2.2 * s, 2.8 * s), base * CF(2.1 * s, 0.85 * s, 0.9 * s) * CFrame.Angles(0, rad(28), rad(8)),
				MAT.Slate, varia(COL.RocaOscura, 10))
			parte(m, "RocaLado2", V3(2.6 * s, 1.9 * s, 2.5 * s), base * CF(-1.9 * s, 0.7 * s, -0.8 * s) * CFrame.Angles(rad(-6), rad(-22), 0),
				MAT.Rock, varia(COL.RocaClara, 10))
			ocupar(r.x, r.z, 4.4 * s)
		end
	end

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
-- 8B. ZONA DEDICADA DE CUARZO (PradoEste Sur) - Separada de los Golems
-- ============================================================================
local function construirZonaCuarzo(raiz)
	local f = carpeta(raiz, "ZonaCuarzo")
	local fFormaciones = carpeta(f, "Formaciones")

	local vetas = {
		{ x = 166, z = -74,  escala = 1.10 },
		{ x = 194, z = -68,  escala = 1.20 },
		{ x = 224, z = -80,  escala = 1.05 },
		{ x = 176, z = -102, escala = 1.25 },
		{ x = 208, z = -98,  escala = 1.15 },
		{ x = 236, z = -112, escala = 1.00 },
		{ x = 168, z = -132, escala = 1.15 },
		{ x = 198, z = -128, escala = 1.30 },
		{ x = 228, z = -140, escala = 1.10 },
	}

	for i, r in ipairs(vetas) do
		if libre(r.x, r.z, 4.0) then
			local m = Instance.new("Model")
			m.Name = "VetaCuarzo_" .. i
			m:SetAttribute("TipoRecurso", "Cuarzo")
			m.Parent = fFormaciones

			local s = r.escala
			local yaw = rnd(0, 2 * PI)
			local base = CF(r.x, 0, r.z) * CFrame.Angles(0, yaw, 0)
			parte(m, "RocaBase", V3(4.2 * s, 2.4 * s, 3.8 * s), base * CF(0, 1.0 * s, 0),
				MAT.Slate, varia(COL.RocaOscura, 10))

			for k = 1, 5 do
				local ang = (k / 5) * 2 * PI + rnd(-0.2, 0.2)
				local altoC = rnd(2.2, 3.8) * s
				local anchoC = rnd(0.55, 0.95) * s
				local off = V3(cos(ang) * 1.1 * s, 1.8 * s + altoC * 0.25, sin(ang) * 1.1 * s)
				local cfC = base * CF(off) * CFrame.Angles(rad(rnd(-20, 20)), ang, rad(rnd(-20, 20)))
				local cr = parte(m, "CristalCuarzo" .. k, V3(anchoC, altoC, anchoC), cfC,
					(k % 2 == 0) and MAT.Neon or MAT.Glass, (k % 2 == 0) and COL.CuarzoBrillo or COL.Cuarzo,
					{ Transparency = (k % 2 == 0) and 0.1 or 0.2 })
				if k == 1 then
					luz(cr, COL.CuarzoBrillo, 0.9, 14)
				end
			end
			ocupar(r.x, r.z, 4.2 * s)
		end
	end
end

-- ============================================================================
-- 9. BOSQUE DE LOBOS (PradoEste Norte) - Savia en arboles seleccionados
-- ============================================================================
local function construirZonaBosque(raiz)
	local f = carpeta(raiz, "ZonaBosque")
	local fArboles = carpeta(f, "Arboles")
	local fArbustos = carpeta(f, "Arbustos")
	local fEnemigos = carpeta(f, "Enemigos")

	local arbolesBosque = {
		{ x = 40,  z = 24, estilo = "pino",  escala = 1.15 },
		{ x = 54,  z = 22, estilo = "roble", escala = 1.12, conSavia = true },
		{ x = 70,  z = 24, estilo = "pino",  escala = 1.20 },
		{ x = 88,  z = 22, estilo = "roble", escala = 1.08, conSavia = true },
		{ x = 106, z = 26, estilo = "pino",  escala = 1.10 },
		{ x = 42,  z = 42, estilo = "roble", escala = 1.15 },
		{ x = 58,  z = 38, estilo = "pino",  escala = 1.00 },
		{ x = 76,  z = 40, estilo = "roble", escala = 1.20, conSavia = true },
		{ x = 94,  z = 38, estilo = "pino",  escala = 1.15 },
		{ x = 110, z = 44, estilo = "roble", escala = 1.05 },
		{ x = 40,  z = 60, estilo = "pino",  escala = 1.10 },
		{ x = 54,  z = 56, estilo = "roble", escala = 1.10, conSavia = true },
		{ x = 72,  z = 58, estilo = "pino",  escala = 1.25 },
		{ x = 90,  z = 56, estilo = "roble", escala = 1.10 },
		{ x = 108, z = 62, estilo = "pino",  escala = 1.05 },
		{ x = 42,  z = 78, estilo = "roble", escala = 1.05 },
		{ x = 58,  z = 76, estilo = "pino",  escala = 1.15 },
		{ x = 74,  z = 78, estilo = "roble", escala = 1.15, conSavia = true },
		{ x = 92,  z = 74, estilo = "pino",  escala = 1.05 },
		{ x = 108, z = 82, estilo = "roble", escala = 1.15 },
		{ x = 50,  z = 90, estilo = "pino",  escala = 1.00 },
		{ x = 84,  z = 90, estilo = "roble", escala = 1.08, conSavia = true },
	}
	for i, a in ipairs(arbolesBosque) do
		if libre(a.x, a.z, 3.5) then
			construirArbol(fArboles, a.x, a.z, a.estilo, a.escala, {
				nombre = a.conSavia and ("ArbolSavia_" .. i) or ("ArbolBosque_" .. i),
				conSavia = a.conSavia == true,
			})
		end
	end

	for _ = 1, 18 do
		for _ = 1, 10 do
			local bx, bz = rnd(38, 112), rnd(20, 92)
			if libre(bx, bz, 2.0) then
				construirArbusto(fArbustos, bx, bz, rnd(0.85, 1.3))
				break
			end
		end
	end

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
-- 10. VEGETACION Y RELLENO DE PRADOS (HIERBA Y FLORES ANCLADAS)
-- ============================================================================
-- ============================================================================
-- 9b. ZONA DE BANDIDOS (-125, 55) radio ~24 + Workspace.EnemigosMision
-- ============================================================================
local function construirZonaBandidos(raiz)
	local f = carpeta(raiz, "ZonaBandidos")
	local cx, cz = -125, 55
	ocupar(cx, cz, 26)
	local Ab = CF(cx, 0, cz)
	local A = atajos(f, Ab)
	local fCal = carpeta(f, "Calaveras")
	local gateAng = math.atan2(-55, 35) -- entrada orientada hacia la plaza y el camino
	local RP = 23.5

	local function difAng(a, b)
		local d = (a - b + PI) % (2 * PI) - PI
		return math.abs(d)
	end

	-- Empalizada parcial de estacas con punta y travesanos
	do
		local pos = {}
		local n = floor(2 * PI * RP / 0.8)
		for i = 0, n - 1 do
			local a = (i / n) * 2 * PI
			local salta = difAng(a, gateAng) < 0.42
				or difAng(a, gateAng + 2.7) < 0.35
				or rng:NextNumber() < 0.1
			if not salta then
				local x, z = cos(a) * RP, sin(a) * RP
				local h = rnd(4.2, 5.6)
				local cfE = CF(x, 0, z) * CFrame.Angles(0, -a, rnd(-0.05, 0.05))
				A.p("Estaca", V3(0.55, h, 0.5), cfE * CF(0, h / 2, 0), MAT.WoodPlanks, varia(COL.MaderaOscura, 10))
				A.w("EstacaPunta", V3(0.55, 0.9, 0.5), cfE * CF(0, h + 0.45, 0), MAT.WoodPlanks, varia(COL.MaderaOscura, 8))
				pos[i] = V3(x, 0, z)
				if i % 11 == 5 then
					local o = V3(cos(a), 0, sin(a))
					crearCalavera(fCal, Ab * CF(x + o.X * 0.55, h * 0.62, z + o.Z * 0.55) * CFrame.Angles(0, math.atan2(-o.X, -o.Z), 0),
						1.0, { cuernos = (i % 22 == 5) })
				end
			end
		end
		for i = 3, n - 1 do
			if pos[i] and pos[i - 3] then
				for _, y in ipairs({ 1.5, 3.3 }) do
					A.s("TravesanoEmpalizada", V3(pos[i - 3].X, y, pos[i - 3].Z), V3(pos[i].X, y, pos[i].Z), 0.18, 0.2, MAT.Wood, COL.MaderaOscura)
				end
			end
		end
	end

	-- Puerta de entrada: dos postes altos con cadena y calaveras
	do
		local g1 = V3(cos(gateAng - 0.42) * RP, 0, sin(gateAng - 0.42) * RP)
		local g2 = V3(cos(gateAng + 0.42) * RP, 0, sin(gateAng + 0.42) * RP)
		for _, g in ipairs({ g1, g2 }) do
			A.c("PostePuerta", CF(g.X, 3.0, g.Z), 0.3, 6.0, MAT.Wood, COL.MaderaOscura)
			A.p("PostePuertaRemate", V3(0.7, 0.3, 0.7), CF(g.X, 6.1, g.Z), MAT.Wood, COL.MaderaOscura)
			crearCalavera(fCal, Ab * CF(g.X, 6.55, g.Z) * CFrame.Angles(0, math.atan2(-cos(gateAng), -sin(gateAng)), 0), 1.2, { cuernos = true })
		end
		cadenaColgante(A, V3(g1.X, 4.7, g1.Z), V3(g2.X, 4.7, g2.Z), 1.6, 18, 0.07, MAT.Metal, COL.Hierro)
		cadenaColgante(A, V3(g1.X, 3.4, g1.Z), V3(g2.X, 3.4, g2.Z), 1.2, 16, 0.06, MAT.Metal, COL.Hierro)
	end

	-- Torre de vigia de madera con plataforma, barandilla, escalera, techo y brasero
	do
		local T = atajos(f, Ab * CF(-3, 0, 16))
		local function legP(sx, sz, y)
			local k = 2.2 - 0.5 * y / 7
			return V3(sx * k, y, sz * k)
		end
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				T.r("TorrePata", legP(sx, sz, 0), legP(sx, sz, 7.2), 0.22, MAT.Wood, COL.MaderaOscura)
				T.p("TorreZapata", V3(0.8, 0.3, 0.8), CF(sx * 2.25, 0.15, sz * 2.25), MAT.Cobblestone, COL.RocaOscura)
			end
		end
		for _, par in ipairs({ { -1, -1, 1, -1 }, { -1, 1, 1, 1 }, { -1, -1, -1, 1 }, { 1, -1, 1, 1 } }) do
			T.r("TorreRiostra", legP(par[1], par[2], 1.0), legP(par[3], par[4], 5.8), 0.1, MAT.Wood, COL.Madera)
			T.r("TorreRiostra", legP(par[3], par[4], 1.0), legP(par[1], par[2], 5.8), 0.1, MAT.Wood, COL.Madera)
		end
		T.p("TorrePlataforma", V3(4.4, 0.3, 4.4), CF(0, 7.0, 0), MAT.WoodPlanks, COL.Madera)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				T.p("TorreBarandaPoste", V3(0.18, 1.2, 0.18), CF(sx * 2.1, 7.75, sz * 2.1), MAT.Wood, COL.MaderaOscura)
				T.p("TorreTechoPoste", V3(0.22, 3.4, 0.22), CF(sx * 2.1, 8.9, sz * 2.1), MAT.Wood, COL.MaderaOscura)
			end
		end
		for _, y in ipairs({ 7.6, 8.1 }) do
			T.p("TorreBaranda", V3(4.4, 0.1, 0.1), CF(0, y, 2.1), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(4.4, 0.1, 0.1), CF(0, y, -2.1), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(0.1, 0.1, 4.4), CF(2.1, y, 0), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(0.1, 0.1, 4.4), CF(-2.1, y, 0), MAT.Wood, COL.MaderaOscura)
		end
		T.p("TorreTecho", V3(5.6, 0.2, 3.4), CF(0, 10.8, 1.5) * CFrame.Angles(rad(25), 0, 0), MAT.Wood, oscurecer(COL.Madera, 0.7))
		T.p("TorreTecho", V3(5.6, 0.2, 3.4), CF(0, 10.8, -1.5) * CFrame.Angles(rad(-25), 0, 0), MAT.Wood, oscurecer(COL.Madera, 0.7))
		T.p("TorreCumbrera", V3(5.8, 0.2, 0.3), CF(0, 11.4, 0), MAT.Wood, COL.MaderaOscura)
		T.r("TorreEscalera", V3(-0.4, 0, 2.5), V3(-0.3, 7.1, 1.9), 0.07, MAT.Wood, COL.MaderaOscura)
		T.r("TorreEscalera", V3(0.4, 0, 2.5), V3(0.5, 7.1, 1.9), 0.07, MAT.Wood, COL.MaderaOscura)
		for i = 1, 10 do
			local t = i / 11
			T.p("TorrePeldano", V3(0.9, 0.08, 0.08), CF(0.05, 7.1 * t, 2.5 - 0.6 * t), MAT.Wood, COL.Madera)
		end
		local br = T.c("TorreBrasas", CF(1.2, 7.4, -1.2), 0.4, 0.12, MAT.Neon, COL.Fuego, { CanCollide = false })
		T.c("TorreBrasero", CF(1.2, 7.25, -1.2), 0.5, 0.2, MAT.Metal, COL.Hierro)
		fuego(br, 3, 7)
		luz(br, rgb(255, 150, 60), 1.8, 22)
		-- sacos y rocas en la base
		sacoD(T, 2.8, 0, 1.0, 0.9, rgb(150, 130, 96), 0.4)
		rocaD(T, -3.0, -1.0, 1.0)
		ocupar(cx - 3, cz + 16, 4)
	end

	-- Dos tiendas de tela remendadas
	local function tiendaRemendada(x, z, rot)
		local T = atajos(f, Ab * CF(x, 0, z) * CFrame.Angles(0, rot, 0))
		local COLP = { rgb(110, 60, 50), rgb(70, 84, 62), rgb(150, 128, 90), rgb(96, 70, 100) }
		local L = sqrt(2.2 * 2.2 + 3.0 * 3.0)
		T.p("TiendaSuelo", V3(5.2, 0.1, 4.4), CF(0, 0.05, 0), MAT.Fabric, rgb(70, 56, 44), { CanCollide = false })
		for _, s in ipairs({ -1, 1 }) do
			local lcf = CFrame.lookAt(V3(0, 1.5, s * 1.1), V3(0, 0, s * 2.2))
			T.p("TiendaLona", V3(5.0, 0.1, L), lcf, MAT.Fabric, rgb(120, 104, 80), { CanCollide = false })
			for k = 1, 4 do
				T.p("LonaParche", V3(rnd(0.6, 1.0), 0.04, rnd(0.6, 1.0)), lcf * CF(rnd(-2.0, 2.0), 0.07, rnd(-1.3, 1.3)),
					MAT.Fabric, COLP[((k + (s > 0 and 1 or 0)) % #COLP) + 1], { CanCollide = false })
			end
			for k = 1, 4 do
				T.p("LonaJiron", V3(0.45, 0.05, rnd(0.5, 0.9)), lcf * CF(-2.0 + k * 1.0, 0, L / 2 + 0.2) * CFrame.Angles(rnd(-0.3, 0.3), rnd(-0.2, 0.2), 0),
					MAT.Fabric, rgb(104, 90, 70), { CanCollide = false })
			end
		end
		T.w("TiendaFondo", V3(0.08, 3.0, 2.2), CF(-2.5, 1.5, -1.1), MAT.Fabric, rgb(112, 98, 76), { CanCollide = false })
		T.w("TiendaFondo", V3(0.08, 3.0, 2.2), CF(-2.5, 1.5, 1.1) * CFrame.Angles(0, PI, 0), MAT.Fabric, rgb(112, 98, 76), { CanCollide = false })
		T.r("TiendaCumbrera", V3(-2.8, 3.0, 0), V3(2.8, 3.0, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.r("TiendaMastil", V3(2.6, 0, 0), V3(2.6, 3.1, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.r("TiendaMastil", V3(-2.6, 0, 0), V3(-2.6, 3.1, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.p("TiendaCamastro", V3(1.2, 0.3, 2.2), CF(-0.6, 0.25, 0), MAT.Fabric, rgb(90, 64, 50), { CanCollide = false })
	end
	tiendaRemendada(-8, -9, rad(30))
	tiendaRemendada(9, 4, rad(-140))

	-- Hoguera central con troncos y fuego
	hogueraD(f, Ab, 0, 0, 1.7, 8, 5, true)

	-- Cajas y barriles robados, sacos
	cajaD(A, CF(13, 0.7, -3), 1.6, 1.4, 1.4, COL.Madera)
	cajaD(A, CF(14.8, 0.7, -2.0) * CFrame.Angles(0, rad(20), 0), 1.5, 1.4, 1.4, COL.MaderaClara)
	cajaD(A, CF(13.3, 2.1, -3.0) * CFrame.Angles(0, rad(-12), 0), 1.3, 1.2, 1.3, COL.Madera)
	barrilD(A, 11.5, 0, -4.3, 0.8, 1.8, {})
	barrilD(A, 12.6, 0, -5.8, 0.75, 1.7, { col = oscurecer(COL.Madera, 0.8) })
	sacoD(A, 15.2, 0, -4.4, 1.0, rgb(160, 140, 104), 0.5)
	sacoD(A, 10.2, 0, -2.6, 0.9, rgb(150, 130, 96), -0.3)

	-- Estandarte andrajoso
	do
		A.c("EstandartePoste", CF(-4, 3.5, -17), 0.15, 7.0, MAT.Wood, COL.MaderaOscura)
		A.p("EstandarteTravesano", V3(2.6, 0.15, 0.15), CF(-4, 6.6, -17), MAT.Wood, COL.MaderaOscura)
		for i = 0, 4 do
			local len = rnd(2.2, 3.6)
			A.p("EstandarteTira", V3(0.44, len, 0.06), CF(-5.0 + i * 0.5, 6.5 - len / 2, -17), MAT.Fabric,
				varia(rgb(120, 28, 30), 14), { CanCollide = false })
		end
		A.p("EstandarteMarca", V3(0.14, 1.5, 0.04), CF(-4, 5.4, -17.05) * CFrame.Angles(0, 0, rad(35)), MAT.Fabric, rgb(20, 16, 16), { CanCollide = false })
		A.p("EstandarteMarca", V3(0.14, 1.5, 0.04), CF(-4, 5.4, -17.05) * CFrame.Angles(0, 0, rad(-35)), MAT.Fabric, rgb(20, 16, 16), { CanCollide = false })
		crearCalavera(fCal, Ab * CF(-4, 7.35, -17), 1.1, { cuernos = true })
		A.e("EstandarteRemate", CF(-4, 7.05, -17), 0.3, MAT.Metal, COL.Hierro)
	end

	-- Totem tallado
	do
		for i = 0, 3 do
			local y = 0.65 + i * 1.3
			A.p("TotemBloque", V3(1.3, 1.3, 1.3), CF(-14, y, 2) * CFrame.Angles(0, rnd(-0.2, 0.2), 0), MAT.Wood, oscurecer(COL.MaderaOscura, 1.0 + i * 0.05))
			A.p("TotemOjo", V3(0.28, 0.2, 0.06), CF(-14.3, y + 0.2, 1.33), MAT.SmoothPlastic, rgb(16, 12, 12), { CanCollide = false })
			A.p("TotemOjo", V3(0.28, 0.2, 0.06), CF(-13.7, y + 0.2, 1.33), MAT.SmoothPlastic, rgb(16, 12, 12), { CanCollide = false })
			A.p("TotemBoca", V3(0.6, 0.2, 0.06), CF(-14, y - 0.25, 1.33), MAT.SmoothPlastic, rgb(120, 30, 30), { CanCollide = false })
			A.p("TotemPintura", V3(1.34, 0.16, 1.34), CF(-14, y - 0.5, 2), MAT.SmoothPlastic, rgb(150, 36, 32), { CanCollide = false })
		end
		for _, s in ipairs({ -1, 1 }) do
			A.r("TotemCuerno", V3(-14 + s * 0.5, 5.2, 2), V3(-14 + s * 1.0, 6.1, 2), 0.1, MAT.SmoothPlastic, rgb(214, 204, 180), { CanCollide = false })
		end
		crearCalavera(fCal, Ab * CF(-14, 5.85, 2), 1.0, {})
	end

	-- Rocas dispersas
	for _ = 1, 10 do
		local a = rnd(0, 2 * PI)
		local d = rnd(13, 21)
		rocaD(A, cos(a) * d, sin(a) * d, rnd(0.7, 1.3))
	end

	-- Calaveras en el suelo junto a la entrada y la hoguera
	do
		local ox, oz = cos(gateAng) * (RP + 2.5), sin(gateAng) * (RP + 2.5)
		colocarCalaveras(fCal, {
			{ x = cx + ox + 3, z = cz + oz + 1, tipo = "estaca", alto = 3.6, escala = 1.3, cuernos = true },
			{ x = cx + ox - 2, z = cz + oz - 3, tipo = "huesos", escala = 1.1 },
			{ x = cx + 3.5, z = cz + 2.5, tipo = "suelo", escala = 0.9 },
		})
	end

	-- Enemigos: carpeta Workspace.EnemigosMision con 4 Bandido
	local enem = Instance.new("Folder")
	enem.Name = "EnemigosMision"
	enem.Parent = Workspace
	for _, p in ipairs({ { -140, 40 }, { -115, 66 }, { -138, 66 }, { -111, 44 } }) do
		local ok, err = pcall(function()
			crearBandido(enem, p[1], p[2], math.atan2(p[1] - cx, p[2] - cz))
		end)
		if not ok then warn("[Mapa] bandido: " .. tostring(err)) end
	end
end

-- ============================================================================
-- 9d. BOSQUE ALREDEDOR DEL CAMPAMENTO DEL CAZADOR
-- ============================================================================
local function construirBosqueCazador(raiz)
	local zonaCaz = raiz:FindFirstChild("ZonaCazador")
	local fArboles = carpeta(zonaCaz or raiz, "ArbolesCircundantes")
	for _, ar in ipairs({
		{ x = -68, z = 36, estilo = "roble", escala = 1.1  },
		{ x = -74, z = 24, estilo = "pino",  escala = 1.0  },
		{ x = -70, z = 46, estilo = "pino",  escala = 1.2  },
		{ x = -58, z = 50, estilo = "roble", escala = 1.05 },
		{ x = -44, z = 46, estilo = "pino",  escala = 0.95 },
		{ x = -40, z = 36, estilo = "roble", escala = 1.1  },
		{ x = -38, z = 14, estilo = "pino",  escala = 1.0  },
		{ x = -50, z = 54, estilo = "roble", escala = 1.15 },
		{ x = -76, z = 14, estilo = "pino",  escala = 1.05 },
		{ x = -78, z = 36, estilo = "roble", escala = 1.1  },
	}) do
		if libre(ar.x, ar.z, 3.5) then
			construirArbol(fArboles, ar.x, ar.z, ar.estilo, ar.escala, {})
		end
	end
end

-- ============================================================================
-- 11. ZONA DE GOBLINS (-220, -160) - campamento esquina SO
-- ============================================================================
local function construirZonaGoblins(raiz)
	local f = carpeta(raiz, "ZonaGoblins")
	local cx, cz = -220, -160
	ocupar(cx, cz, 28)
	local Ab = CF(cx, 0, cz)
	local fArboles = carpeta(f, "Arboles")
	local fEnemigos = carpeta(f, "Enemigos")

	-- Suelo apisonado
	parte(f, "SueloCampamento", V3(50, 0.3, 50), V3(cx, -0.15, cz), MAT.Ground, varia(COL.Tierra, 8))

	-- Hoguera central con humo
	hogueraD(f, Ab, 0, 0, 1.2, 5, 5, true)

	-- Empalizada tosca: postes en arco, abertura mirando hacia el origen
	local RP = 20
	local n = floor(2 * PI * RP / 1.4)
	local gateAng = math.atan2(0 - cz, 0 - cx)
	for i = 0, n - 1 do
		local a = (i / n) * 2 * PI
		local d = math.abs((a - gateAng + PI) % (2 * PI) - PI)
		if d > 0.5 then
			local ex = cos(a) * RP
			local ez = sin(a) * RP
			local h = rnd(2.8, 4.2)
			parte(f, "Estaca", V3(0.4, h, 0.35),
				Ab * CF(ex, h / 2, ez) * CFrame.Angles(rnd(-0.06, 0.06), -a, rnd(-0.05, 0.05)),
				MAT.WoodPlanks, varia(COL.MaderaOscura, 10))
		end
	end

	-- 3 tiendas toscas de tela
	for i, td in ipairs({
		{ ox = 10, oz = -6,  yaw = rad(30) },
		{ ox = -8, oz = -8,  yaw = rad(-25) },
		{ ox =  4, oz = 10,  yaw = rad(165) },
	}) do
		local tCF = Ab * CF(td.ox, 0, td.oz) * CFrame.Angles(0, td.yaw, 0)
		local T = atajos(f, tCF)
		local L = 4.0
		local col1 = varia(rgb(78, 90, 60), 15)
		T.p("PosteA_" .. i, V3(0.3, 2.8, 0.3), CF(-L / 2, 1.4, 0), MAT.Wood, COL.MaderaOscura)
		T.p("PosteB_" .. i, V3(0.3, 2.8, 0.3), CF( L / 2, 1.4, 0), MAT.Wood, COL.MaderaOscura)
		T.p("Lona_" .. i, V3(L + 0.4, 0.08, 3.0), CF(0, 2.9, 0), MAT.Fabric, col1, { CanCollide = false })
		T.r("Cumbrera_" .. i, V3(-L / 2, 2.8, 0), V3(L / 2, 2.8, 0), 0.08, MAT.Wood, COL.MaderaOscura)
	end

	-- Arboles para ocultar el campamento
	for _, ar in ipairs({
		{ ox = -24, oz = -14, estilo = "pino",  escala = 1.1  },
		{ ox = -24, oz =  10, estilo = "roble", escala = 1.05 },
		{ ox = -16, oz =  24, estilo = "pino",  escala = 1.2  },
		{ ox =  10, oz =  24, estilo = "roble", escala = 0.95 },
		{ ox =  24, oz =  12, estilo = "pino",  escala = 1.1  },
		{ ox =  24, oz = -14, estilo = "roble", escala = 1.0  },
		{ ox = -18, oz = -26, estilo = "pino",  escala = 1.0  },
		{ ox =  12, oz = -26, estilo = "roble", escala = 1.1  },
	}) do
		local wx, wz = cx + ar.ox, cz + ar.oz
		if libre(wx, wz, 3.5) then
			construirArbol(fArboles, wx, wz, ar.estilo, ar.escala, {})
		end
	end

	-- 4 Goblins en posiciones variadas
	for _, g in ipairs({
		{ ox = -6, oz =  6,  yaw = rad(45) },
		{ ox =  8, oz =  4,  yaw = rad(-120) },
		{ ox =  0, oz = -10, yaw = rad(170) },
		{ ox = -10, oz = -4, yaw = rad(80) },
	}) do
		local wpos = (Ab * CF(g.ox, 0, g.oz)).Position
		crearGoblin(fEnemigos, wpos.X, wpos.Z, g.yaw)
	end
end

-- ============================================================================
-- 9c. CALAVERAS AMBIENTALES EN ZONAS PELIGROSAS
-- ============================================================================
local function construirCalaveras(raiz)
	local f = carpeta(raiz, "Calaveras")
	colocarCalaveras(f, {
		-- entrada de ZonaTela
		{ x = -216, z = 19, tipo = "estaca", escala = 1.2, verificar = true },
		{ x = -208, z = 17, tipo = "huesos", escala = 1.0, verificar = true },
		{ x = -224, z = 18, tipo = "suelo", escala = 0.9, verificar = true },
		-- borde de ZonaGolems
		{ x = 148, z = 19, tipo = "estaca", escala = 1.2, cuernos = true, verificar = true },
		{ x = 157, z = 17, tipo = "huesos", escala = 1.0, verificar = true },
		-- borde de ZonaBosque
		{ x = 38, z = 17, tipo = "estaca", escala = 1.2, verificar = true },
		{ x = 46, z = 16, tipo = "huesos", escala = 1.0, verificar = true },
		{ x = 52, z = 17, tipo = "suelo", escala = 0.9, verificar = true },
	})
end

local function construirVegetacion(raiz)
	local f = carpeta(raiz, "Vegetacion")

	local function hierbaBaja(padre, x, z)
		local s = rnd(0.65, 1.15)
		local col = varia(VERDES[rndI(1, #VERDES)], 12)
		local cf = CF(x, 0.28 * s, z) * CFrame.Angles(0, rnd(0, 2 * PI), rad(rnd(8, 22)))
		parte(padre, "HierbaBaja", V3(0.1 * s, 0.55 * s, 0.16 * s), cf, MAT.Grass, col,
			{ CanCollide = false, CastShadow = false })
	end

	-- Barrido uniforme sobre PradoOeste y PradoEste para rellenar huecos sin pisar zonas ocupadas
	local regionesPrado = {
		{ xMin = -460, xMax = -24, zMin = -460, zMax = 460 },
		{ xMin = 24,   xMax = 460, zMin = -460, zMax = 460 },
	}
	for _, reg in ipairs(regionesPrado) do
		for gx = reg.xMin, reg.xMax, 14 do
			for gz = reg.zMin, reg.zMax, 14 do
				local x = gx + rnd(-5.0, 5.0)
				local z = gz + rnd(-5.0, 5.0)
				if libre(x, z, 1.6) then
					mataHierba(f, x, z, rnd(0.85, 1.35))
					if rng:NextNumber() < 0.30 then
						parcheFlores(f, x + rnd(-1.5, 1.5), z + rnd(-1.5, 1.5), rndI(3, 6))
					end
				end
			end
		end
	end

	for _ = 1, 4200 do
		local x, z = rnd(-450, 450), rnd(-450, 450)
		if libre(x, z, 1.6) then
			hierbaBaja(f, x, z)
		end
	end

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

local raiz = Instance.new("Folder")
raiz.Name = "MapaMedieval"
raiz.Parent = Workspace

-- Las secciones nuevas van en pcall: un fallo en una no aborta el resto
local function seccion(nombre, fn)
	local ok, err = pcall(fn, raiz)
	if not ok then
		warn("[Mapa] seccion " .. nombre .. ": " .. tostring(err))
	end
end

construirTerreno(raiz)
construirRio(raiz)
construirPlaza(raiz)
seccion("Herreria", construirHerreria)
seccion("TiendaMercader", construirTiendaMercader)
seccion("ZonaCazador", construirZonaCazador)
seccion("ZonaBandidos", construirZonaBandidos)
construirPuente(raiz)
construirPuentesSecundarios(raiz)
construirCaminos(raiz)
construirZonaTela(raiz)
construirZonaGolems(raiz)
construirZonaCuarzo(raiz)
construirZonaBosque(raiz)
seccion("BosqueCazador", construirBosqueCazador)
seccion("ZonaGoblins", construirZonaGoblins)
seccion("Calaveras", construirCalaveras)
construirVegetacion(raiz)
print("Mapa medieval v12 construido en Workspace.MapaMedieval")
return true
