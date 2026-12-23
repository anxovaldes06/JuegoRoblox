--!strict
-- MejorarAlmacen (ModuleScript de HerramientasMapa, 2026-12-06): renueva el AlmacenMedieval_Roblox importado y coloca
-- a PACO. Se ejecuta en Edit desde la barra de comandos (idempotente, deshacer con Ctrl+Z):
--     require(game.ServerStorage.HerramientasMapa.MejorarAlmacen).ejecutar()
--
-- El almacen llego de Blender como 41 MeshParts FUNDIDAS (todas las vigas son una malla, todas las ventanas otra...),
-- SIN ANCLAR (en Play se desmontaba), con paredes de una sola cara (desde dentro no se veian) y colision aproximada
-- (la de las paredes invadia ~3.6 studs del interior). Esta herramienta:
--   1. Ancla todo, lo marca Indestructible (ProteccionEstructuras) e integra su parcela (ParcelasUtil).
--   2. Materiales y caras: DoubleSided en todas las mallas, Plaster / Wood / WoodPlanks / Slate / Metal segun la
--      pieza, colision PRECISA en lo transitable y sin colision ni consultas en lo decorativo.
--   3. Ventanas: detecta cada ventana con barridos de rayos en las cuatro fachadas, retira las mallas fundidas de
--      ventanas y contraventanas y las reconstruye por piezas (alfeizar, jambas, dintel, cruceta, cristal ambar
--      translucido y contraventanas con herrajes). Las que invadian una viga se recentran en su pano de muro (la
--      ventana baja de la fachada oeste) o estrechan sus contraventanas.
--   4. Balcon: plataforma de tablones sobre viguetas voladizas, mensulas apoyadas en una carrera clavada al muro y
--      barandilla completa (postes con remate, pasamanos y balaustres). La puerta del balcon queda libre.
--   5. Cartel: el simbolo confuso se sustituye por un tablero con SurfaceGui en las dos caras: caja de mercancias
--      reforzada (tablas, aspa, cantoneras) y el rotulo "ALMACEN" (PixelsPerStud 50).
--   6. Interior: sin hierba (Terrain:ReplaceMaterial Grass/LeafyGrass -> Ground bajo todo el edificio y la carpa),
--      rodapies de madera en las paredes interiores y la carpeta InteriorAlmacen (estanterias cargadas, zona de
--      carga con palets, sacos, barriles, cajas, carretilla, polea con cuerda, apliques, lampara colgante, alfombra
--      y el mostrador de Paco con libro, tintero, monedas y farol).
--   7. Paco: retira el Paco importado (mallas sin prompt) y planta NPC_Paco (ServerStorage.ModeloPaco) en el
--      marcador PuntoPaco, detras del mostrador, mirando a la calle; verifica que cuaderno y pluma no atraviesan las
--      manos (ModeloPaco.verificar).
--   8. Puesto de Paco solido (2026-12-23): bloques invisibles en el toldo, el mostrador y su mercancia, que se
--      atravesaban al saltar. Solo ese paso: require(...).colisionPuesto()
-- Las mallas sustituidas NO se borran: se guardan en ServerStorage.PiezasRetiradasAlmacen (y se vuelven a leer de ahi
-- si se ejecuta otra vez).

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local MejorarAlmacen = {}

local V3, CF = Vector3.new, CFrame.new
local rad = math.rad
local MAT = Enum.Material

local NOMBRE = "AlmacenMedieval_Roblox"
local CARPETA_RETIRADAS = "PiezasRetiradasAlmacen"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local COLOR = {
	madera = rgb(104, 64, 38), -- carpinteria y vigas nuevas, a juego con el entramado
	maderaOsc = rgb(72, 44, 26),
	tablon = rgb(118, 84, 52), -- roble calido (suelo, balcon)
	hierro = rgb(52, 50, 54),
	laton = rgb(196, 158, 78),
	cristal = rgb(255, 204, 130), -- ambar tenue
	fondoVentana = rgb(46, 40, 38),
	contraventana = rgb(84, 118, 72), -- verde de las contraventanas originales
	tela = rgb(150, 60, 48),
	cuerda = rgb(168, 140, 96),
	saco = rgb(196, 172, 128),
	paja = rgb(212, 182, 98),
	luz = rgb(255, 196, 120),
	yeso = rgb(185, 177, 143), -- enlucido de las paredes (el de las casas del pueblo)
	poste = rgb(86, 66, 54), -- postes y vigas de las casas del pueblo
	marcoVentana = rgb(57, 43, 35), -- marcos de ventana de las casas del pueblo
}

export type Informe = {
	ancladas: number,
	mallas: number,
	ventanas: number,
	ventanasMovidas: { string },
	balcon: boolean,
	cartel: boolean,
	rodapies: number,
	interior: number,
	solapesInterior: { string },
	paco: string,
	pacoChoques: { string },
	parcela: string,
	sinAnclar: number,
	relieveVigas: string,
	entramado: string,
}

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

type Extra = { [string]: any }

local function pieza(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	if extra and extra.Shape then
		p.Shape = extra.Shape
	end
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then
				(p :: any)[k] = v
			end
		end
	end
	p.Parent = padre
	return p
end

-- Pieza solida (transitable o que no se debe atravesar)
local function solida(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local e: Extra = { CanCollide = true, CanQuery = true }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return pieza(padre, nombre, tam, cf, mat, color, e)
end

local function cilindro(padre: Instance, nombre: string, a: Vector3, b: Vector3, radio: number, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	local dir = b - a
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0) -- eje X del cilindro = a -> b
	return pieza(padre, nombre, V3(dir.Magnitude, radio * 2, radio * 2), cf, mat, color, e)
end

-- Bloque entre dos puntos (eje Y del bloque = a -> b)
local function viga(padre: Instance, nombre: string, a: Vector3, b: Vector3, ancho: number, fondo: number, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local dir = (b - a)
	local y = dir.Unit
	local ref = if math.abs(y.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local x = ref:Cross(y).Unit
	local cf = CFrame.fromMatrix((a + b) / 2, x, y)
	return pieza(padre, nombre, V3(ancho, dir.Magnitude, fondo), cf, mat, color, extra)
end

local function carpeta(padre: Instance, nombre: string, limpiar: boolean): Folder
	local f = padre:FindFirstChild(nombre)
	if f and limpiar then
		f:Destroy()
		f = nil
	end
	if not f then
		local nueva = Instance.new("Folder")
		nueva.Name = nombre
		nueva.Parent = padre
		f = nueva
	end
	return f :: Folder
end

-- Caja (min, max) en el mundo de una pieza girada
local function cajaMundo(p: BasePart): (Vector3, Vector3)
	local cf, s = p.CFrame, p.Size / 2
	local mn = V3(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, x in ipairs({ -1, 1 }) do
		for _, y in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				local w = cf:PointToWorldSpace(V3(x * s.X, y * s.Y, z * s.Z))
				mn = mn:Min(w)
				mx = mx:Max(w)
			end
		end
	end
	return mn, mx
end

--------------------------------------------------------------------------------
-- Mallas del almacen (en el edificio o ya retiradas a ServerStorage)
--------------------------------------------------------------------------------

local almacen: Model
local retiradas: Folder

local function nodo(nombre: string): (Model?, MeshPart?)
	local m = almacen:FindFirstChild(nombre .. "_Node") or retiradas:FindFirstChild(nombre .. "_Node")
	local p = m and m:FindFirstChildWhichIsA("MeshPart")
	return (m :: Model?), p
end

local function retirar(nombre: string)
	local m = almacen:FindFirstChild(nombre .. "_Node")
	if m then
		m.Parent = retiradas
	end
end

-- Devuelve un nodo retirado al edificio (para medirlo) y lo vuelve a retirar al acabar
local function conNodos(nombres: { string }, f: () -> ())
	local devueltos: { Instance } = {}
	for _, n in ipairs(nombres) do
		local m = retiradas:FindFirstChild(n .. "_Node")
		if m then
			m.Parent = almacen
			table.insert(devueltos, m)
		end
	end
	local ok, err = pcall(f)
	for _, m in ipairs(devueltos) do
		m.Parent = retiradas
	end
	if not ok then
		error(err, 0)
	end
end

--------------------------------------------------------------------------------
-- 1-2. Anclaje, materiales, caras y colisiones
--------------------------------------------------------------------------------

-- Material por malla y si es transitable/solida (colision precisa) o decorativa (sin colision ni consultas)
-- (2026-12-07) Entramado y enlucido con el MISMO acabado que las casas del pueblo (medido en MedievalHouse_1: postes
-- WoodPlanks 86,66,54 y enlucido Concrete 185,177,143): se quita la textura importada (se guarda en el atributo
-- TextureOriginal) y se pinta con material y color.
local AJUSTES: { [string]: { mat: Enum.Material?, solida: boolean, color: Color3?, sinTextura: boolean? } } = {
	Paredes = { mat = MAT.Concrete, solida = true, color = Color3.fromRGB(185, 177, 143), sinTextura = true },
	Entramado = { mat = MAT.WoodPlanks, solida = true, color = Color3.fromRGB(86, 66, 54), sinTextura = true },
	Tejado_Base = { mat = MAT.Slate, solida = true },
	Tejas_A = { mat = MAT.Slate, solida = false },
	Tejas_B = { mat = MAT.Slate, solida = false },
	Cumbrera = { mat = MAT.Slate, solida = true },
	Aleros = { mat = MAT.Wood, solida = false },
	Suelo_Madera_A = { mat = MAT.WoodPlanks, solida = true },
	-- (probado en Play: sin colision, en parte de la planta baja se pisaba el terreno 0.4 por debajo de las tablas)
	Suelo_Madera_B = { mat = MAT.WoodPlanks, solida = true },
	Suelo_Superior = { mat = MAT.WoodPlanks, solida = true },
	Escalera = { mat = MAT.WoodPlanks, solida = true },
	Umbral = { mat = MAT.WoodPlanks, solida = true },
	Carpa_Tarima = { mat = MAT.WoodPlanks, solida = true },
	Carpa_Estructura = { mat = MAT.Wood, solida = true },
	Carpa_Tela_Roja = { mat = MAT.Fabric, solida = false },
	Carpa_Tela_Crema = { mat = MAT.Fabric, solida = false },
	Mostrador = { mat = MAT.Wood, solida = true },
	Mostrador_Encimera = { mat = MAT.Wood, solida = true },
	Muebles = { mat = MAT.Wood, solida = true },
	Estantes = { mat = MAT.Wood, solida = true },
	Cajas = { mat = MAT.Wood, solida = true },
	Barriles = { mat = MAT.Wood, solida = true },
	Sacos = { mat = MAT.Fabric, solida = true },
	Puerta_Balcon = { mat = MAT.Wood, solida = true },
	Herrajes = { mat = MAT.Metal, solida = false },
	Cajas_Herrajes = { mat = MAT.Metal, solida = false },
	Balanza = { mat = MAT.Metal, solida = false },
	Jarron = { mat = nil, solida = false },
	Flores_Rojas = { mat = nil, solida = false },
	Flores_Tallos = { mat = nil, solida = false },
	Mercancia_Tarros = { mat = MAT.Glass, solida = false },
	Mercancia_Cajitas = { mat = MAT.Wood, solida = false },
	Cartel_Soporte = { mat = MAT.Metal, solida = false },
	Cartel_Tabla = { mat = MAT.Wood, solida = false },
}

local function ajustarMallas(informe: Informe)
	for _, d in ipairs(almacen:GetDescendants()) do
		if d:IsA("BasePart") then
			if not d.Anchored then
				d.Anchored = true
				informe.ancladas += 1
			end
		end
		if d:IsA("MeshPart") then
			informe.mallas += 1
			pcall(function()
				d.DoubleSided = true
			end)
			local base = string.gsub(d.Parent and d.Parent.Name or "", "_Node$", "")
			local a = AJUSTES[base]
			if a then
				if a.mat then
					d.Material = a.mat
				end
				if a.sinTextura then
					if d:GetAttribute("TextureOriginal") == nil then
						d:SetAttribute("TextureOriginal", d.TextureID)
					end
					d.TextureID = ""
				end
				if a.color then
					d.Color = a.color
				end
				if a.solida then
					d.CanCollide = true
					d.CanQuery = true
					pcall(function()
						d.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
					end)
				else
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
				end
			end
		end
	end
	almacen:SetAttribute("Indestructible", true)
end

--------------------------------------------------------------------------------
-- 2b. Vigas a ras del muro
--------------------------------------------------------------------------------

-- El entramado es UNA malla: no se pueden mover vigas sueltas. Medido en Studio (2026-12-07): sobresalia 0.40 del
-- enlucido en las fachadas oeste y este y 0.85 en la sur y la norte. Se encoge la malla por cada lado lo justo para
-- que la viga MENOS saliente de cada fachada quede a RELIEVE studs (las demas, como mucho a lo que sobresalian de
-- mas). El tamano y la posicion originales se guardan en atributos: cada ejecucion parte de ellos.
-- (0.1 como los postes de MedievalHouse_1, medidos a 0.05-0.10 del enlucido)
local RELIEVE = 0.1
-- (2026-12-07) La malla del entramado traia aspas y diagonales irregulares que se cruzaban con los postes nuevos:
-- se mete 0.08 POR DETRAS del enlucido (el muro de la malla sigue detras de cada viga, medido) y el entramado
-- visible es solo el de EntramadoUniforme. Dentro del edificio sus vigas siguen viendose.
local RELIEVE_MALLA = -0.08

local function relieveFachada(ent: BasePart, par: BasePart, nombre: string): (number?, number?)
	local mn, mx = cajaMundo(par)
	local pe = RaycastParams.new()
	pe.FilterType = Enum.RaycastFilterType.Include
	pe.FilterDescendantsInstances = { ent }
	local pp = RaycastParams.new()
	pp.FilterType = Enum.RaycastFilterType.Include
	pp.FilterDescendantsInstances = { par }
	local minimo: number? = nil
	local maximo: number? = nil
	local function muestra(o: Vector3, dir: Vector3)
		local re = Workspace:Raycast(o, dir * 60, pe)
		local rp = Workspace:Raycast(o, dir * 60, pp)
		if re and rp then
			local d = (rp.Position - re.Position):Dot(dir)
			if d > 0.005 and d < 2 then
				minimo = if minimo then math.min(minimo, d) else d
				maximo = if maximo then math.max(maximo, d) else d
			end
		end
	end
	for _, y in ipairs({ 1.5, 5, 9.5, 14, 19 }) do
		if nombre == "Oeste" or nombre == "Este" then
			local x0 = if nombre == "Oeste" then mn.X - 25 else mx.X + 25
			local dir = if nombre == "Oeste" then V3(1, 0, 0) else V3(-1, 0, 0)
			local z = mn.Z + 1
			while z < mx.Z - 1 do
				muestra(V3(x0, y, z), dir)
				z += 1.3
			end
		else
			local z0 = if nombre == "Sur" then mn.Z - 25 else mx.Z + 25
			local dir = if nombre == "Sur" then V3(0, 0, 1) else V3(0, 0, -1)
			local x = mn.X + 1
			while x < mx.X - 1 do
				muestra(V3(x, y, z0), dir)
				x += 1.3
			end
		end
	end
	return minimo, maximo
end

local function enrasarVigas(informe: Informe)
	local _, ent = nodo("Entramado")
	local _, par = nodo("Paredes")
	if not ent or not par then
		return
	end
	local cf0 = ent:GetAttribute("CFrameOriginal")
	local s0 = ent:GetAttribute("SizeOriginal")
	if typeof(cf0) ~= "CFrame" or typeof(s0) ~= "Vector3" then
		cf0, s0 = ent.CFrame, ent.Size
		ent:SetAttribute("CFrameOriginal", cf0)
		ent:SetAttribute("SizeOriginal", s0)
	end
	ent.CFrame, ent.Size = cf0 :: CFrame, s0 :: Vector3
	local d: { [string]: number } = {}
	local textos: { string } = {}
	for _, n in ipairs({ "Oeste", "Este", "Sur", "Norte" }) do
		-- (se esconde la viga MAS saliente de cada fachada: medido 0.40 y 0.80 en la este)
		local r, rMax = relieveFachada(ent, par, n)
		d[n] = if rMax then math.max(0, rMax - RELIEVE_MALLA) else 0
		table.insert(textos, string.format("%s %.2f", n, r or -1))
	end
	-- Tamano del mundo -> tamano local de la malla (giros de 90 grados)
	local cf = cf0 :: CFrame
	local s = s0 :: Vector3
	local function mundo(eje: Vector3): number
		return math.abs(cf.RightVector:Dot(eje)) * s.X + math.abs(cf.UpVector:Dot(eje)) * s.Y + math.abs(cf.LookVector:Dot(eje)) * s.Z
	end
	local wx, wy, wz = mundo(Vector3.xAxis) - d.Oeste - d.Este, mundo(Vector3.yAxis), mundo(Vector3.zAxis) - d.Sur - d.Norte
	local function aLocal(eje: Vector3): number
		return math.abs(eje.X) * wx + math.abs(eje.Y) * wy + math.abs(eje.Z) * wz
	end
	ent.Size = V3(aLocal(cf.RightVector), aLocal(cf.UpVector), aLocal(cf.LookVector))
	ent.CFrame = cf + V3((d.Oeste - d.Este) / 2, 0, (d.Sur - d.Norte) / 2)

	-- Postes de esquina como los de las casas: 0.95 de cara vista y RELIEVE sobre las dos fachadas, del zocalo a lo
	-- alto del muro en esa esquina (medido con un rayo solo contra las paredes)
	local destino = carpeta(almacen, "PostesEsquina", true)
	local pmn, pmx = cajaMundo(par)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { par }
	local CARA = 0.95
	for _, ex in ipairs({ { pmn.X, 1 }, { pmx.X, -1 } }) do
		for _, ez in ipairs({ { pmn.Z, 1 }, { pmx.Z, -1 } }) do
			-- (ex[2] / ez[2] = hacia dentro)
			local cx = ex[1] + ex[2] * (CARA / 2 - RELIEVE)
			local cz = ez[1] + ez[2] * (CARA / 2 - RELIEVE)
			local r = Workspace:Raycast(V3(ex[1] + ex[2] * 0.25, pmx.Y + 5, ez[1] + ez[2] * 0.25), V3(0, -(pmx.Y + 10), 0), params)
			local alto = if r then r.Position.Y else 10
			local y0 = 0.2
			if alto - y0 > 2 then
				pieza(destino, "PosteEsquina", V3(CARA, alto - y0, CARA), CF(cx, (y0 + alto) / 2, cz), MAT.WoodPlanks, COLOR.poste, { CanCollide = true, CanQuery = true })
			end
		end
	end
	-- Comprobacion tras encoger
	local despues: { string } = {}
	for _, n in ipairs({ "Oeste", "Este", "Sur", "Norte" }) do
		table.insert(despues, string.format("%s %.2f", n, (relieveFachada(ent, par, n)) or -1))
	end
	informe.relieveVigas = "antes: " .. table.concat(textos, ", ") .. " | despues: " .. table.concat(despues, ", ")
end

--------------------------------------------------------------------------------
-- 3. Ventanas
--------------------------------------------------------------------------------

type Fachada = { nombre: string, U: Vector3, N: Vector3, plano: number, umin: number, umax: number }
type Ventana = {
	fachada: string,
	u0: number,
	u1: number,
	v0: number,
	v1: number,
	cu: number,
	alas: number,
	plano: number,
	movida: boolean,
	pano0: number?, -- pano libre entre vigas a la altura de la ventana (coordenada u)
	pano1: number?,
}

-- Fachadas segun la caja de las paredes. U recorre la fachada y N apunta hacia fuera (U x Y = N).
local function fachadas(pmin: Vector3, pmax: Vector3): { Fachada }
	return {
		{ nombre = "Oeste", U = V3(0, 0, 1), N = V3(-1, 0, 0), plano = pmin.X, umin = pmin.Z, umax = pmax.Z },
		{ nombre = "Este", U = V3(0, 0, -1), N = V3(1, 0, 0), plano = pmax.X, umin = -pmax.Z, umax = -pmin.Z },
		{ nombre = "Sur", U = V3(-1, 0, 0), N = V3(0, 0, -1), plano = pmin.Z, umin = -pmax.X, umax = -pmin.X },
		{ nombre = "Norte", U = V3(1, 0, 0), N = V3(0, 0, 1), plano = pmax.Z, umin = pmin.X, umax = pmax.X },
	}
end

-- Punto del mundo de la coordenada (u, v) a `n` studs del plano de la fachada (n > 0 = hacia fuera)
local function puntoFachada(f: Fachada, u: number, v: number, n: number): Vector3
	-- La componente "plano" va sobre el eje de N (|N| = 1 en un eje)
	local base = f.U * u + Vector3.yAxis * v
	local ejeN = V3(math.abs(f.N.X), 0, math.abs(f.N.Z))
	local sinN = base - ejeN * base:Dot(ejeN)
	return sinN + ejeN * f.plano + f.N * n
end

local function marcoFachada(f: Fachada, u: number, v: number, n: number): CFrame
	return CFrame.fromMatrix(puntoFachada(f, u, v, n), f.U, Vector3.yAxis)
end

-- Rayo desde fuera de la fachada hacia el muro en (u, v)
local function rayoFachada(f: Fachada, u: number, v: number, params: RaycastParams): RaycastResult?
	local origen = puntoFachada(f, u, v, 25)
	return Workspace:Raycast(origen, -f.N * 40, params)
end

local function detectarVentanas(): { Ventana }
	local _, paredes = nodo("Paredes")
	local _, marco = nodo("Ventanas_Marco")
	local _, cristal = nodo("Ventanas_Cristal")
	local _, contra = nodo("Contraventanas")
	local _, entramado = nodo("Entramado")
	assert(paredes and marco and cristal and contra and entramado, "Faltan mallas del almacen para medir las ventanas")
	local pmin, pmax = cajaMundo(paredes)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { paredes, marco, cristal, contra, entramado }
	local soloVigas = RaycastParams.new()
	soloVigas.FilterType = Enum.RaycastFilterType.Include
	soloVigas.FilterDescendantsInstances = { entramado }

	local PASO = 0.2
	local ventanas: { Ventana } = {}
	for _, f in ipairs(fachadas(pmin, pmax)) do
		local nu = math.floor((f.umax - f.umin) / PASO)
		local nv = math.floor((pmax.Y - pmin.Y) / PASO)
		local esVentana: { [number]: { [number]: boolean } } = {}
		local esContra: { [number]: { [number]: boolean } } = {}
		for iu = 0, nu do
			esVentana[iu] = {}
			esContra[iu] = {}
			local u = f.umin + iu * PASO
			for iv = 0, nv do
				local v = pmin.Y + iv * PASO
				local r = rayoFachada(f, u, v, params)
				if r and math.abs((r.Position - puntoFachada(f, u, v, 0)):Dot(f.N)) < 2.5 then
					if r.Instance == marco or r.Instance == cristal then
						esVentana[iu][iv] = true
					elseif r.Instance == contra then
						esContra[iu][iv] = true
					end
				end
			end
		end
		-- Componentes conexas de "ventana" -> rectangulos
		local visto: { [number]: { [number]: boolean } } = {}
		for iu = 0, nu do
			visto[iu] = {}
		end
		for iu = 0, nu do
			for iv = 0, nv do
				if esVentana[iu][iv] and not visto[iu][iv] then
					local pila = { { iu, iv } }
					visto[iu][iv] = true
					local a0, a1, b0, b1, n = iu, iu, iv, iv, 0
					while #pila > 0 do
						local c = table.remove(pila) :: { number }
						n += 1
						a0, a1 = math.min(a0, c[1]), math.max(a1, c[1])
						b0, b1 = math.min(b0, c[2]), math.max(b1, c[2])
						for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
							local x, y = c[1] + d[1], c[2] + d[2]
							if x >= 0 and x <= nu and y >= 0 and y <= nv and esVentana[x][y] and not visto[x][y] then
								visto[x][y] = true
								table.insert(pila, { x, y })
							end
						end
					end
					local u0, u1 = f.umin + a0 * PASO - PASO / 2, f.umin + a1 * PASO + PASO / 2
					local v0, v1 = pmin.Y + b0 * PASO - PASO / 2, pmin.Y + b1 * PASO + PASO / 2
					if (u1 - u0) >= 1.2 and (v1 - v0) >= 1.2 and n * PASO * PASO >= 1.5 then
						-- Alas (contraventanas) visibles a cada lado
						local function ala(dir: number): number
							local ancho = 0
							local col = if dir < 0 then a0 - 1 else a1 + 1
							while col >= 0 and col <= nu do
								local hay = false
								for y = b0, b1 do
									if esContra[col][y] then
										hay = true
										break
									end
								end
								if not hay then
									break
								end
								ancho += PASO
								col += dir
							end
							return ancho
						end
						local alas = math.max(ala(-1), ala(1))
						-- Plano real del muro en el centro de la ventana
						local cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
						local pp = RaycastParams.new()
						pp.FilterType = Enum.RaycastFilterType.Include
						pp.FilterDescendantsInstances = { paredes }
						local rp = rayoFachada(f, cu, cv, pp)
						local plano = if rp then rp.Position:Dot(V3(math.abs(f.N.X), 0, math.abs(f.N.Z))) else f.plano
						-- Pano libre entre vigas a la altura de la ventana (abajo, medio y arriba)
						local libreIzq, libreDer = -math.huge, math.huge
						for _, vv in ipairs({ v0 + 0.15, cv, v1 - 0.15 }) do
							for _, dir in ipairs({ -1, 1 }) do
								local u = cu
								-- (18: el poste de la esquina de la tienda queda a ~15.5 del centro de la ventana baja oeste)
								while math.abs(u - cu) < 18 do
									u += dir * 0.1
									local r = rayoFachada(f, u, vv, soloVigas)
									if r and math.abs((r.Position - puntoFachada(f, u, vv, 0)):Dot(f.N)) < 1.2 then
										if dir < 0 then
											libreIzq = math.max(libreIzq, u)
										else
											libreDer = math.min(libreDer, u)
										end
										break
									end
								end
							end
						end
						local ancho = u1 - u0
						local margen = 0.15
						local necesario = ancho / 2 + 0.3 + alas + margen
						local nuevoCentro = cu
						local movida = false
						-- Si el MARCO cabe donde esta, solo se estrechan las contraventanas que pisan una viga (mover la
						-- ventana destapa el hueco original de la malla de paredes)
						local marcoCabe = cu - ancho / 2 - 0.3 - margen >= libreIzq and cu + ancho / 2 + 0.3 + margen <= libreDer
						if marcoCabe and (cu - necesario < libreIzq or cu + necesario > libreDer) then
							local sitio = math.min(cu - ancho / 2 - 0.3 - margen - libreIzq, libreDer - (cu + ancho / 2 + 0.3 + margen))
							alas = if sitio >= 0.8 then math.min(alas, sitio) else 0
						end
						if libreIzq > -math.huge and libreDer < math.huge and not marcoCabe then
							if cu - necesario < libreIzq or cu + necesario > libreDer then
								local hueco = libreDer - libreIzq
								if hueco >= necesario * 2 then
									nuevoCentro = (libreIzq + libreDer) / 2 -- se recentra en su pano
									movida = math.abs(nuevoCentro - cu) > 0.05
								else
									-- No cabe con las contraventanas enteras: se estrechan (o se quitan)
									nuevoCentro = (libreIzq + libreDer) / 2
									movida = math.abs(nuevoCentro - cu) > 0.05
									alas = math.max(0, hueco / 2 - ancho / 2 - 0.3 - margen)
									if alas < 0.8 then
										alas = 0
									end
									if hueco < ancho + 0.2 then
										nuevoCentro, movida = cu, false -- ni el marco cabe: se queda donde estaba
									end
								end
							end
						end
						table.insert(ventanas, {
							fachada = f.nombre,
							u0 = u0 + (nuevoCentro - cu),
							u1 = u1 + (nuevoCentro - cu),
							v0 = v0,
							v1 = v1,
							cu = cu,
							alas = alas,
							plano = plano,
							movida = movida,
							pano0 = if libreIzq > -math.huge then libreIzq else nil,
							pano1 = if libreDer < math.huge then libreDer else nil,
						})
					end
				end
			end
		end
	end
	return ventanas
end

-- Depura lo detectado (medido en Studio, 2026-12-07): el marco de la PUERTA del balcon salia como dos "ventanas"
-- solapadas (se descartan las que tocan una puerta y las contenidas en otra) y la ventana baja de la fachada oeste
-- no estaba centrada en su pano (las ventanas SOLAS en su pano se centran entre las dos vigas).
local function depurarVentanas(ventanas: { Ventana }, porNombre: { [string]: Fachada }): { Ventana }
	local puertas: { { Vector3 } } = {}
	for _, n in ipairs({ "Puerta_Balcon", "Puerta", "Puerta_Principal" }) do
		local _, p = nodo(n)
		if p then
			local mn, mx = cajaMundo(p)
			table.insert(puertas, { mn - V3(0.6, 0.6, 0.6), mx + V3(0.6, 0.6, 0.6) })
		end
	end
	local function cajaVentana(w: Ventana): (Vector3, Vector3)
		local f = porNombre[w.fachada]
		local fp: Fachada = { nombre = f.nombre, U = f.U, N = f.N, plano = w.plano, umin = f.umin, umax = f.umax }
		local a = puntoFachada(fp, w.u0, w.v0, -0.5)
		local b = puntoFachada(fp, w.u1, w.v1, 0.5)
		return a:Min(b), a:Max(b)
	end
	local function solapan(amin: Vector3, amax: Vector3, bmin: Vector3, bmax: Vector3): boolean
		return amin.X < bmax.X and amax.X > bmin.X and amin.Y < bmax.Y and amax.Y > bmin.Y and amin.Z < bmax.Z and amax.Z > bmin.Z
	end
	local quedan: { Ventana } = {}
	for i, w in ipairs(ventanas) do
		local mn, mx = cajaVentana(w)
		local descartar = false
		for _, p in ipairs(puertas) do
			if solapan(mn, mx, p[1], p[2]) then
				descartar = true
			end
		end
		for j, o in ipairs(ventanas) do
			if j ~= i and o.fachada == w.fachada then
				local dentro = w.u0 >= o.u0 - 0.3 and w.u1 <= o.u1 + 0.3 and w.v0 >= o.v0 - 0.3 and w.v1 <= o.v1 + 0.3
				local igual = math.abs(w.u0 - o.u0) < 0.3 and math.abs(w.u1 - o.u1) < 0.3 and math.abs(w.v0 - o.v0) < 0.3 and math.abs(w.v1 - o.v1) < 0.3
				if dentro and (not igual or j < i) then
					descartar = true
				end
			end
		end
		if not descartar then
			table.insert(quedan, w)
		end
	end
	-- Centrar las ventanas BAJAS solas en su pano (sin otra ventana de la misma fachada a su altura dentro del pano).
	-- (Las del piso alto se dejan: junto al balcon, centrar la oeste le echaba la contraventana encima de la puerta.)
	for _, w in ipairs(quedan) do
		local p0, p1 = w.pano0, w.pano1
		if p0 and p1 and not w.movida and w.v0 < 9 and w.fachada == "Oeste" then
			local sola = true
			for _, o in ipairs(quedan) do
				if o ~= w and o.fachada == w.fachada and o.v0 < w.v1 and o.v1 > w.v0 and o.u1 > p0 and o.u0 < p1 then
					sola = false
				end
			end
			local ancho = w.u1 - w.u0
			local centro = (p0 + p1) / 2
			local cabe = (p1 - p0) >= ancho + 2 * (0.3 + w.alas + 0.15)
			local actual = (w.u0 + w.u1) / 2
			if sola and cabe and math.abs(centro - actual) > 0.25 then
				w.u0, w.u1 = centro - ancho / 2, centro + ancho / 2
				w.movida = true
			end
		end
	end
	-- Ninguna ventana movida (con sus contraventanas) puede quedar encima de una puerta: si pasa, vuelve a su sitio
	for _, w in ipairs(quedan) do
		if w.movida then
			local extra = w.alas + 0.35
			local prueba: Ventana = table.clone(w)
			prueba.u0, prueba.u1 = w.u0 - extra, w.u1 + extra
			local mn, mx = cajaVentana(prueba)
			for _, p in ipairs(puertas) do
				if solapan(mn, mx, p[1], p[2]) then
					local ancho = w.u1 - w.u0
					w.u0, w.u1 = w.cu - ancho / 2, w.cu + ancho / 2
					w.movida = false
				end
			end
		end
	end
	return quedan
end

local function construirVentana(padre: Instance, f: Fachada, w: Ventana, indice: number)
	local m = Instance.new("Model")
	m.Name = string.format("Ventana%s_%d", w.fachada, indice)
	m.Parent = padre
	local fp: Fachada = { nombre = f.nombre, U = f.U, N = f.N, plano = w.plano, umin = f.umin, umax = f.umax }
	local ancho, alto = w.u1 - w.u0, w.v1 - w.v0
	local cu, cv = (w.u0 + w.u1) / 2, (w.v0 + w.v1) / 2
	local function caja(nombre: string, du: number, dv: number, dn: number, tam: Vector3, mat: Enum.Material, color: Color3, extra: Extra?): Part
		return pieza(m, nombre, tam, marcoFachada(fp, cu + du, cv + dv, dn), mat, color, extra)
	end
	-- Ventana movida: la malla de paredes tiene el HUECO de la ventana original. Se tapa con un parche de yeso del
	-- color del muro (por fuera queda a ras; por dentro cubre el grosor del muro). Lo que el parche y la ventana nueva
	-- comparten queda detras de la ventana nueva.
	if w.movida then
		local du = w.cu - cu
		-- (cara exterior 0.01 por DENTRO del enlucido: solo asoma donde la malla tiene el hueco)
		caja("TapaHueco", du, 0, -0.26, V3(ancho + 0.3, alto + 0.3, 0.5), MAT.Concrete, COLOR.yeso)
	end
	-- Fondo oscuro (da profundidad tras el cristal) y cristal ambar translucido
	caja("Fondo", 0, 0, 0.03, V3(ancho, alto, 0.04), MAT.SmoothPlastic, COLOR.fondoVentana)
	caja("Cristal", 0, 0, 0.09, V3(ancho - 0.1, alto - 0.1, 0.04), MAT.SmoothPlastic, COLOR.cristal, { Transparency = 0.45, CastShadow = false })
	-- Cruceta (madera) y barrotes finos de hierro
	-- (carpinteria en WoodPlanks con los colores de las ventanas de las casas del pueblo)
	caja("CrucetaVertical", 0, 0, 0.15, V3(0.18, alto, 0.12), MAT.WoodPlanks, COLOR.marcoVentana)
	caja("CrucetaHorizontal", 0, 0, 0.15, V3(ancho, 0.18, 0.12), MAT.WoodPlanks, COLOR.marcoVentana)
	for _, s in ipairs({ -1, 1 }) do
		caja("Barrote", s * ancho / 4, 0, 0.13, V3(0.07, alto, 0.06), MAT.Metal, COLOR.hierro)
	end
	-- Marco: jambas, dintel y alfeizar
	for _, s in ipairs({ -1, 1 }) do
		caja("Jamba", s * (ancho / 2 + 0.15), 0, 0.14, V3(0.3, alto + 0.3, 0.26), MAT.WoodPlanks, COLOR.marcoVentana)
	end
	caja("Dintel", 0, alto / 2 + 0.2, 0.16, V3(ancho + 0.9, 0.4, 0.32), MAT.WoodPlanks, COLOR.poste)
	caja("Alfeizar", 0, -alto / 2 - 0.12, 0.27, V3(ancho + 0.8, 0.22, 0.54), MAT.WoodPlanks, COLOR.poste)
	caja("AlfeizarGoteron", 0, -alto / 2 - 0.27, 0.12, V3(ancho + 0.5, 0.1, 0.26), MAT.WoodPlanks, COLOR.marcoVentana)
	-- Contraventanas abiertas contra el muro, con tablas y dos pernios de hierro
	if w.alas > 0 then
		for _, s in ipairs({ -1, 1 }) do
			local du = s * (ancho / 2 + 0.32 + w.alas / 2)
			caja("Contraventana", du, 0, 0.07, V3(w.alas, alto, 0.1), MAT.WoodPlanks, COLOR.contraventana)
			for k = 1, 2 do
				caja("JuntaTabla", du + (k - 1.5) * w.alas / 3, 0, 0.125, V3(0.04, alto - 0.1, 0.02), MAT.Wood, COLOR.contraventana:Lerp(Color3.new(0, 0, 0), 0.35))
			end
			for _, k in ipairs({ -1, 1 }) do
				caja("Pernio", du - s * 0.05, k * alto * 0.32, 0.135, V3(w.alas * 0.82, 0.12, 0.04), MAT.Metal, COLOR.hierro)
			end
		end
	end
end

local function rehacerVentanas(informe: Informe)
	local datos = almacen:FindFirstChild("DatosVentanas")
	local ventanas: { Ventana }
	local _, paredes = nodo("Paredes")
	assert(paredes, "Falta la malla de paredes")
	local pmin, pmax = cajaMundo(paredes)
	-- Se mide con las mallas de ventanas en su sitio (si ya se retiraron, se devuelven un momento)
	conNodos({ "Ventanas_Marco", "Ventanas_Cristal", "Contraventanas" }, function()
		for _, n in ipairs({ "Ventanas_Marco", "Ventanas_Cristal", "Contraventanas", "Entramado", "Paredes" }) do
			local _, p = nodo(n)
			if p then
				p.CanQuery = true
				pcall(function()
					p.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
				end)
			end
		end
		ventanas = detectarVentanas()
	end)
	local porNombre: { [string]: Fachada } = {}
	for _, f in ipairs(fachadas(pmin, pmax)) do
		porNombre[f.nombre] = f
	end
	ventanas = depurarVentanas(ventanas :: { Ventana }, porNombre)
	if not datos then
		local v = Instance.new("StringValue")
		v.Name = "DatosVentanas"
		v.Parent = almacen
		datos = v
	end
	(datos :: StringValue).Value = HttpService:JSONEncode(ventanas)

	local destino = carpeta(almacen, "VentanasAlmacen", true)
	for i, w in ipairs(ventanas) do
		construirVentana(destino, porNombre[w.fachada], w, i)
		if w.movida then
			table.insert(informe.ventanasMovidas, string.format("%s: centro %.2f -> %.2f", w.fachada, w.cu, (w.u0 + w.u1) / 2))
		end
	end
	informe.ventanas = #ventanas
	-- (Herrajes = pernios de las contraventanas originales: se quedaban flotando al mover las ventanas)
	for _, n in ipairs({ "Ventanas_Marco", "Ventanas_Cristal", "Contraventanas", "Herrajes" }) do
		retirar(n)
	end
end

--------------------------------------------------------------------------------
-- 3b. Entramado uniforme (como las casas del pueblo)
--------------------------------------------------------------------------------

-- (2026-12-07, v2) Entramado como el de las casas del pueblo: SIMETRICO y sin que las vigas se corten. La malla
-- importada (aspas y diagonales irregulares) queda escondida tras el enlucido (RELIEVE_MALLA) y cada fachada lleva:
--   * bandas horizontales CONTINUAS: durmiente (0.2-0.9), forjado del piso alto (10.05-11.35) y tirante del
--     hastial (21.0-22.3), donde hay muro o tapando los huecos que la malla de paredes tiene a esas alturas
--     (WoodPlanks 90,65,50 a 0.15-0.2 del enlucido);
--   * postes de 0.95 (86,66,54 a RELIEVE) que nunca atraviesan una banda ni otra viga ni quedan sueltos: en la
--     planta baja van del durmiente al forjado (solo donde existen los dos) y en la alta del forjado al alero o al
--     hastial. En cada planta el muro se parte en tramos libres (sin ventanas con sus contraventanas, puertas ni
--     huecos); cada tramo lleva un poste a cada lado del hueco que lo limita y los demas repartidos a partes iguales
--     (<= VANO_MAXIMO), descartando los que quedan a menos de SEPARACION_MINIMA de otro;
--   * sin diagonales.
-- Todo se mide con rayos contra la malla de paredes (solo donde hay muro de verdad).
local BANDAS = {
	{ v0 = 0.2, v1 = 0.9, relieve = 0.15, nombre = "Durmiente" },
	{ v0 = 10.05, v1 = 11.35, relieve = 0.2, nombre = "Forjado" },
	-- (la malla de paredes tambien tiene un hueco en 21.0-22.3: la viga del arranque del hastial)
	{ v0 = 21.0, v1 = 22.3, relieve = 0.2, nombre = "Tirante" },
}
local CARA_POSTE = 0.95
-- (v3, 2026-12-07: con 5.5 salian 62 postes, demasiados; y ningun poste queda suelto: cada uno apoya en una banda
-- abajo y llega a otra banda o al alero/hastial arriba)
local VANO_MAXIMO = 8
local SEPARACION_MINIMA = 3.2

local function entramadoUniforme(informe: Informe)
	local _, paredes = nodo("Paredes")
	if not paredes then
		return
	end
	local pmin, pmax = cajaMundo(paredes)
	local soloPared = RaycastParams.new()
	soloPared.FilterType = Enum.RaycastFilterType.Include
	soloPared.FilterDescendantsInstances = { paredes }
	local datos = almacen:FindFirstChild("DatosVentanas")
	local ventanas: { Ventana } = if datos and datos:IsA("StringValue") then HttpService:JSONDecode(datos.Value) else {}
	-- Huecos que un poste no puede pisar: ventanas (con jambas y contraventanas abiertas) y la puerta del balcon
	local huecos: { { fachada: string, u0: number, u1: number, v0: number, v1: number } } = {}
	for _, w in ipairs(ventanas) do
		local extra = 0.3 + (w.alas or 0) + 0.12
		table.insert(huecos, { fachada = w.fachada, u0 = w.u0 - extra, u1 = w.u1 + extra, v0 = w.v0 - 0.45, v1 = w.v1 + 0.45 })
	end
	local _, puerta = nodo("Puerta_Balcon")
	if puerta then
		local mn, mx = cajaMundo(puerta)
		table.insert(huecos, { fachada = "Oeste", u0 = mn.Z - 0.3, u1 = mx.Z + 0.3, v0 = mn.Y - 0.3, v1 = mx.Y + 0.4 })
	end

	local destino = carpeta(almacen, "EntramadoUniforme", true)
	local nPostes, nBandas = 0, 0
	for _, f0 in ipairs(fachadas(pmin, pmax)) do
		-- Plano real del muro (mediana de varios rayos)
		local ejeN = V3(math.abs(f0.N.X), 0, math.abs(f0.N.Z))
		local planos: { number } = {}
		for k = 1, 9 do
			local u = f0.umin + (f0.umax - f0.umin) * k / 10
			for _, v in ipairs({ 3, 8, 14 }) do
				local r = rayoFachada(f0, u, v, soloPared)
				if r then
					table.insert(planos, r.Position:Dot(ejeN))
				end
			end
		end
		table.sort(planos)
		local plano = if #planos > 0 then planos[math.ceil(#planos / 2)] else f0.plano
		local f: Fachada = { nombre = f0.nombre, U = f0.U, N = f0.N, plano = plano, umin = f0.umin, umax = f0.umax }
		local function hayMuro(u: number, v: number): boolean
			local r = rayoFachada(f, u, v, soloPared)
			return r ~= nil and math.abs((r.Position - puntoFachada(f, u, v, 0)):Dot(f.N)) < 0.8
		end
		local function caja(nombre: string, u0: number, u1: number, v0: number, v1: number, relieve: number, color: Color3)
			local FONDO = 0.6
			pieza(destino, nombre, V3(u1 - u0, v1 - v0, FONDO), marcoFachada(f, (u0 + u1) / 2, (v0 + v1) / 2, relieve - FONDO / 2), MAT.WoodPlanks, color)
		end
		-- Las esquinas ya llevan su poste (PostesEsquina, cara 0.95): bandas y tramos empiezan en su cara interior
		local E0, E1 = f.umin + CARA_POSTE - RELIEVE, f.umax - CARA_POSTE + RELIEVE

		-- Bandas horizontales continuas (se apuntan sus tramos: un poste solo va donde tiene banda)
		local tramosBanda: { [string]: { { number } } } = { Durmiente = {}, Forjado = {}, Tirante = {} }
		local function hayBanda(nombre: string, u: number): boolean
			for _, s in ipairs(tramosBanda[nombre]) do
				if u - CARA_POSTE / 2 >= s[1] - 0.05 and u + CARA_POSTE / 2 <= s[2] + 0.05 then
					return true
				end
			end
			return false
		end
		for _, b in ipairs(BANDAS) do
			local desde: number? = nil
			local u = E0
			local function cerrar(hasta: number)
				if desde and hasta - desde >= 1.2 then
					caja(b.nombre, desde, hasta, b.v0, b.v1, b.relieve, rgb(90, 65, 50))
					table.insert(tramosBanda[b.nombre], { desde :: number, hasta })
					nBandas += 1
				end
				desde = nil
			end
			while u <= E1 + 1e-6 do
				-- (la malla de paredes tiene un hueco a la altura del forjado en las fachadas norte y oeste, donde iba la
				-- viga de la malla: medido 10.2-11.6; la banda lo tapa si hay muro justo debajo y justo encima)
				-- (fachada principal, medido: el durmiente cae en un hueco de la malla a ras de suelo y el forjado pasa
				-- sobre la abertura de la tienda; ambos van si hay muro justo encima. El tirante necesita muro arriba y
				-- abajo para no quedar flotando delante del alero.)
				local hay = (hayMuro(u, b.v0 + 0.12) and hayMuro(u, b.v1 - 0.12))
					or (hayMuro(u, b.v0 - 0.35) and hayMuro(u, b.v1 + 0.35))
					or (b.nombre ~= "Tirante" and hayMuro(u, b.v1 + 0.35))
				local libre = true
				for _, h in ipairs(huecos) do
					if h.fachada == f.nombre and h.u0 < u + 0.15 and h.u1 > u - 0.15 and h.v0 < b.v1 and h.v1 > b.v0 then
						libre = false
					end
				end
				if hay and libre then
					desde = desde or math.max(E0, u - 0.125)
				else
					cerrar(u - 0.125)
				end
				u += 0.25
			end
			cerrar(E1)
		end

		-- Plantas entre bandas
		-- Planta baja: del durmiente al forjado. Planta alta: del forjado al alero o al hastial (bajo el tejado).
		local plantas: { { any } } = { { BANDAS[1].v1, BANDAS[2].v0, "Durmiente", "Forjado" }, { BANDAS[2].v1, pmax.Y, "Forjado", false } }
		for _, pl in ipairs(plantas) do
			local va, vb = pl[1] :: number, pl[2] :: number
			local bandaAbajo: string, bandaArriba: string? = pl[3], (if pl[4] then pl[4] else nil)
			-- Alto del muro en u dentro de esta planta (en los hastiales acaba en pendiente)
			local function techo(u: number): number
				local ultimo = va
				local v = va + 0.25
				while v <= vb do
					if hayMuro(u, v) then
						ultimo = v
					elseif v > ultimo + 1.0 then
						break
					end
					v += 0.25
				end
				return if ultimo >= vb - 0.3 then vb else ultimo
			end
			-- Tramos bloqueados: huecos de esta planta y zonas sin muro al pie de la planta (aberturas)
			local bloqueado: { { number } } = {}
			for _, h in ipairs(huecos) do
				if h.fachada == f.nombre and h.v0 < vb and h.v1 > va then
					table.insert(bloqueado, { h.u0, h.u1 })
				end
			end
			do
				local u = E0
				local desde: number? = nil
				while u <= E1 + 1e-6 do
					local sinMuro = not hayMuro(u, va + 0.5)
					if sinMuro and not desde then
						desde = u - 0.125
					elseif not sinMuro and desde then
						table.insert(bloqueado, { desde :: number, u - 0.125 })
						desde = nil
					end
					u += 0.25
				end
				if desde then
					table.insert(bloqueado, { desde :: number, E1 + 1 })
				end
			end
			table.sort(bloqueado, function(a: { number }, b: { number }): boolean
				return a[1] < b[1]
			end)
			-- Tramos libres = [E0, E1] menos lo bloqueado
			local libres: { { number } } = {}
			local cursor = E0
			for _, bl in ipairs(bloqueado) do
				if bl[1] > cursor then
					table.insert(libres, { cursor, math.min(bl[1], E1) })
				end
				cursor = math.max(cursor, bl[2])
			end
			if cursor < E1 then
				table.insert(libres, { cursor, E1 })
			end
			local candidatos: { number } = {}
			for _, tr in ipairs(libres) do
				local a, b = tr[1], tr[2]
				if b - a >= CARA_POSTE then
					-- Centros de los postes de los extremos: el de la esquina ya existe (no se repite)
					local L = if a <= E0 + 1e-3 then f.umin + CARA_POSTE / 2 - RELIEVE else a + CARA_POSTE / 2
					local R = if b >= E1 - 1e-3 then f.umax - CARA_POSTE / 2 + RELIEVE else b - CARA_POSTE / 2
					local posiciones: { number } = {}
					if a > E0 + 1e-3 then
						table.insert(posiciones, L)
					end
					if R - L > CARA_POSTE * 1.2 then
						if b < E1 - 1e-3 then
							table.insert(posiciones, R)
						end
						local n = math.ceil((R - L) / VANO_MAXIMO)
						for k = 1, n - 1 do
							table.insert(posiciones, L + (R - L) * k / n)
						end
					end
					for _, uc in ipairs(posiciones) do
						table.insert(candidatos, uc)
					end
				end
			end
			-- Menos postes: se descartan los que quedan a menos de SEPARACION_MINIMA de otro ya puesto (o de los de
			-- esquina). Primero entran los que flanquean ventanas (van primero en cada tramo).
			local puestos: { number } = { f.umin + CARA_POSTE / 2 - RELIEVE, f.umax - CARA_POSTE / 2 + RELIEVE }
			for _, uc in ipairs(candidatos) do
				local cerca = false
				for _, p in ipairs(puestos) do
					if math.abs(p - uc) < SEPARACION_MINIMA then
						cerca = true
						break
					end
				end
				-- Apoyos: banda debajo y, en la planta baja, forjado encima (si no, quedaria suelto)
				local apoyado = hayBanda(bandaAbajo, uc) and (bandaArriba == nil or hayBanda(bandaArriba :: string, uc))
				if not cerca and apoyado then
					-- Planta baja: hasta el forjado. Planta alta: hasta el alero o el hastial; el lado mas alto del
					-- poste toca el tejado (el otro queda bajo el alero), asi ninguno acaba a media pared.
					-- (en la planta alta, si hay tirante encima el poste acaba en el; el hastial de encima queda liso)
					local vt: number
					if bandaArriba then
						vt = vb
					elseif hayBanda("Tirante", uc) then
						vt = BANDAS[3].v0
					else
						-- (+0.4: se mete bajo el alero, asi toca el tejado)
						vt = math.max(techo(uc - 0.45), techo(uc), techo(uc + 0.45)) + 0.4
						if hayMuro(uc, BANDAS[3].v1 + 0.35) then
							vt = -math.huge -- el hastial sigue encima sin tirante: el poste quedaria suelto en el hueco
						end
					end
					if vt - va >= 1.5 then
						caja("Poste", uc - CARA_POSTE / 2, uc + CARA_POSTE / 2, va, vt, RELIEVE, COLOR.poste)
						table.insert(puestos, uc)
						nPostes += 1
					end
				end
			end
		end
	end
	informe.entramado = string.format("%d postes, %d bandas", nPostes, nBandas)
end

--------------------------------------------------------------------------------
-- 4. Balcon
--------------------------------------------------------------------------------

local function rehacerBalcon(informe: Informe)
	-- Caja del balcon original (se guarda la primera vez)
	local bmin = almacen:GetAttribute("BalconMin")
	local bmax = almacen:GetAttribute("BalconMax")
	if typeof(bmin) ~= "Vector3" or typeof(bmax) ~= "Vector3" then
		local _, suelo = nodo("Balcon_Suelo")
		local _, barandilla = nodo("Balcon_Barandilla")
		if not suelo or not barandilla then
			return
		end
		local smin, smax = cajaMundo(suelo)
		local _, rmax = cajaMundo(barandilla)
		bmin = smin
		bmax = V3(smax.X, rmax.Y, smax.Z)
		almacen:SetAttribute("BalconMin", bmin)
		almacen:SetAttribute("BalconMax", bmax)
	end
	local _, paredes = nodo("Paredes")
	assert(paredes, "Falta la malla de paredes")
	local pmin = cajaMundo(paredes)
	local muro = pmin.X -- fachada oeste
	local mn, mx = bmin :: Vector3, bmax :: Vector3
	local suelo = 11.4 -- cara superior del suelo (la del piso alto y el umbral de la puerta)
	local exterior = mn.X
	local z0, z1 = mn.Z, mx.Z
	local b = carpeta(almacen, "BalconAlmacen", true)

	-- Plataforma de tablones (transitable) y su canto
	local fondo = muro - exterior
	local nTablas = 9
	local largo = z1 - z0
	for i = 0, nTablas - 1 do
		local zc = z0 + (i + 0.5) * largo / nTablas
		solida(b, "Tablon", V3(fondo, 0.36, largo / nTablas - 0.04), CF((muro + exterior) / 2, suelo - 0.18, zc), MAT.WoodPlanks, if i % 2 == 0 then COLOR.tablon else COLOR.tablon:Lerp(Color3.new(0, 0, 0), 0.08))
	end
	pieza(b, "Canto", V3(0.22, 0.5, largo + 0.2), CF(exterior - 0.06, suelo - 0.3, (z0 + z1) / 2), MAT.Wood, COLOR.maderaOsc)
	-- Viguetas voladizas bajo la plataforma, metidas en el muro
	local viguetas = { z0 + 0.35, (z0 + z1) / 2, z1 - 0.35 }
	for _, zv in ipairs(viguetas) do
		pieza(b, "Vigueta", V3(fondo + 0.5, 0.5, 0.42), CF((muro + exterior) / 2 + 0.25, suelo - 0.61, zv), MAT.Wood, COLOR.madera)
	end
	-- Carrera clavada al muro (apoyo de las mensulas) con clavos de hierro
	local yCarrera = suelo - 3.6
	pieza(b, "Carrera", V3(0.34, 0.5, largo + 0.6), CF(muro - 0.17, yCarrera, (z0 + z1) / 2), MAT.Wood, COLOR.madera)
	for _, zv in ipairs(viguetas) do
		pieza(b, "Clavo", V3(0.08, 0.14, 0.14), CF(muro - 0.36, yCarrera, zv), MAT.Metal, COLOR.hierro)
		-- Mensula diagonal: de la carrera a la punta de la vigueta
		local a = V3(muro - 0.3, yCarrera + 0.2, zv)
		local c = V3(exterior + 0.45, suelo - 0.82, zv)
		viga(b, "Mensula", a, c, 0.34, 0.34, MAT.Wood, COLOR.madera)
		pieza(b, "Escuadra", V3(0.04, 0.6, 0.36), CF(muro - 0.33, yCarrera + 0.42, zv), MAT.Metal, COLOR.hierro)
	end
	-- Barandilla: postes con remate, pasamanos, zocalo y balaustres (borde exterior y los dos extremos)
	local altoBaranda = 3.0
	local function poste(p: Vector3)
		solida(b, "Poste", V3(0.32, altoBaranda, 0.32), CF(p.X, suelo + altoBaranda / 2, p.Z), MAT.Wood, COLOR.madera)
		pieza(b, "Remate", V3(0.42, 0.18, 0.42), CF(p.X, suelo + altoBaranda + 0.09, p.Z), MAT.Wood, COLOR.maderaOsc)
		pieza(b, "RemateBola", V3(0.26, 0.26, 0.26), CF(p.X, suelo + altoBaranda + 0.3, p.Z), MAT.Wood, COLOR.maderaOsc, { Shape = Enum.PartType.Ball })
	end
	local xE = exterior + 0.18
	local esquinas = { V3(xE, 0, z0 + 0.18), V3(xE, 0, z1 - 0.18), V3(muro - 0.2, 0, z0 + 0.18), V3(muro - 0.2, 0, z1 - 0.18) }
	for _, p in ipairs(esquinas) do
		poste(p)
	end
	local function tramo(a: Vector3, c: Vector3)
		local centro = (a + c) / 2
		local len = (c - a).Magnitude
		local dir = (c - a).Unit
		local cfBase = CFrame.lookAt(V3(centro.X, 0, centro.Z), V3(centro.X, 0, centro.Z) + dir)
		solida(b, "Pasamanos", V3(0.3, 0.2, len), cfBase + V3(0, suelo + altoBaranda - 0.1, 0), MAT.Wood, COLOR.madera)
		pieza(b, "Zocalo", V3(0.22, 0.18, len), cfBase + V3(0, suelo + 0.25, 0), MAT.Wood, COLOR.maderaOsc)
		-- Balaustres equidistantes (~0.42 entre ejes)
		local n = math.max(1, math.floor(len / 0.42))
		for i = 1, n - 1 do
			local p = a + dir * (len * i / n)
			solida(b, "Balaustre", V3(0.13, altoBaranda - 0.45, 0.13), CF(p.X, suelo + 0.34 + (altoBaranda - 0.45) / 2, p.Z), MAT.Wood, COLOR.madera)
		end
		-- Poste intermedio cada ~3 studs
		local nPostes = math.floor(len / 3)
		for i = 1, nPostes - 1 do
			poste(a + dir * (len * i / nPostes))
		end
	end
	tramo(esquinas[1], esquinas[2])
	tramo(esquinas[3], esquinas[1])
	tramo(esquinas[4], esquinas[2])
	for _, n in ipairs({ "Balcon_Suelo", "Balcon_Barandilla", "Balcon_Soportes" }) do
		retirar(n)
	end
	informe.balcon = true
end

--------------------------------------------------------------------------------
-- 5. Cartel con icono de caja de mercancias
--------------------------------------------------------------------------------

local function dibujarCartel(gui: SurfaceGui)
	local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI")) :: any
	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BorderSizePixel = 0
	fondo.Parent = gui
	MedievalUI.fondoMadera(fondo, rgb(92, 60, 36), rgb(40, 26, 16))
	MedievalUI.borde(fondo, rgb(224, 178, 72), 6)
	-- Caja de madera reforzada (vista de frente): tablas horizontales, marco, aspa diagonal y cantoneras
	local caja = Instance.new("Frame")
	caja.Name = "Caja"
	caja.AnchorPoint = Vector2.new(0.5, 0)
	caja.Position = UDim2.fromScale(0.5, 0.08)
	caja.Size = UDim2.fromScale(0.5, 0.58)
	caja.BackgroundColor3 = rgb(196, 140, 72)
	caja.BorderSizePixel = 0
	caja.ClipsDescendants = true
	caja.Parent = fondo
	local borde = Instance.new("UIStroke")
	borde.Color = rgb(58, 34, 18)
	borde.Thickness = 7
	borde.Parent = caja
	for i = 1, 3 do
		local junta = Instance.new("Frame")
		junta.Size = UDim2.new(1, 0, 0, 4)
		junta.Position = UDim2.fromScale(0, i / 4)
		junta.BackgroundColor3 = rgb(128, 84, 40)
		junta.BorderSizePixel = 0
		junta.Parent = caja
	end
	for _, giro in ipairs({ 40, -40 }) do
		local aspa = Instance.new("Frame")
		aspa.AnchorPoint = Vector2.new(0.5, 0.5)
		aspa.Position = UDim2.fromScale(0.5, 0.5)
		aspa.Size = UDim2.new(1.35, 0, 0, 16)
		aspa.Rotation = giro
		aspa.BackgroundColor3 = rgb(92, 56, 26)
		aspa.BorderSizePixel = 0
		aspa.Parent = caja
	end
	for _, esq in ipairs({ Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) }) do
		local cant = Instance.new("Frame")
		cant.AnchorPoint = esq
		cant.Position = UDim2.fromScale(esq.X, esq.Y)
		cant.Size = UDim2.fromOffset(26, 26)
		cant.BackgroundColor3 = rgb(70, 70, 76)
		cant.BorderSizePixel = 0
		cant.Parent = caja
		local remache = Instance.new("Frame")
		remache.AnchorPoint = Vector2.new(0.5, 0.5)
		remache.Position = UDim2.fromScale(0.5, 0.5)
		remache.Size = UDim2.fromOffset(9, 9)
		remache.BackgroundColor3 = rgb(224, 178, 72)
		remache.BorderSizePixel = 0
		remache.Parent = cant
		local r = Instance.new("UICorner")
		r.CornerRadius = UDim.new(1, 0)
		r.Parent = remache
	end
	local rotulo = Instance.new("TextLabel")
	rotulo.Name = "Rotulo"
	rotulo.BackgroundTransparency = 1
	rotulo.AnchorPoint = Vector2.new(0.5, 1)
	rotulo.Position = UDim2.fromScale(0.5, 0.95)
	rotulo.Size = UDim2.fromScale(0.9, 0.24)
	rotulo.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
	rotulo.Text = "ALMACÉN"
	rotulo.TextColor3 = rgb(255, 214, 110)
	rotulo.TextScaled = true
	rotulo.TextStrokeTransparency = 0.2
	rotulo.Parent = fondo
	MedievalUI.textoLegible(rotulo, 12, 120)
end

local function rehacerCartel(informe: Informe)
	local cfAttr = almacen:GetAttribute("CartelCFrame")
	local tamAttr = almacen:GetAttribute("CartelTam")
	if typeof(cfAttr) ~= "CFrame" or typeof(tamAttr) ~= "Vector3" then
		local _, tabla = nodo("Cartel_Tabla")
		if not tabla then
			return
		end
		cfAttr = tabla.CFrame
		tamAttr = tabla.Size
		almacen:SetAttribute("CartelCFrame", cfAttr)
		almacen:SetAttribute("CartelTam", tamAttr)
	end
	local cf, tam = cfAttr :: CFrame, tamAttr :: Vector3
	local c = carpeta(almacen, "CartelAlmacen", true)
	-- El grosor es el eje mas corto de la tabla original
	local ejeGrosor = if tam.X <= tam.Y and tam.X <= tam.Z then "X" elseif tam.Z <= tam.Y then "Z" else "Y"
	local tabla = pieza(c, "TablaCartel", tam + (if ejeGrosor == "X" then V3(0.06, 0, 0) elseif ejeGrosor == "Z" then V3(0, 0, 0.06) else V3(0, 0.06, 0)), cf, MAT.Wood, rgb(66, 42, 24))
	local caras = if ejeGrosor == "X" then { Enum.NormalId.Right, Enum.NormalId.Left } elseif ejeGrosor == "Z" then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Top, Enum.NormalId.Bottom }
	for _, cara in ipairs(caras) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Cartel" .. cara.Name
		gui.Face = cara
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0.6
		gui.Parent = tabla
		dibujarCartel(gui)
	end
	-- Soporte (2026-12-07): el importado (Cartel_Soporte) llevaba brazo, barra vertical contra la pared y tirantes
	-- diagonales; se sustituye por lo justo: placa en el muro, UN brazo de hierro horizontal y DOS varillas que bajan
	-- a la tabla desde arriba.
	local _, paredes = nodo("Paredes")
	local tmn, tmx = cajaMundo(tabla)
	local muro = if paredes then (cajaMundo(paredes)).X else tmx.X + 0.5 -- fachada oeste (x minimo de las paredes)
	local zc = (tmn.Z + tmx.Z) / 2
	local yBrazo = tmx.Y + 1.05
	local xFin = tmn.X - 0.35
	pieza(c, "PlacaMuro", V3(0.12, 1.3, 0.62), CF(muro - 0.06, yBrazo, zc), MAT.Metal, COLOR.hierro)
	for _, dy in ipairs({ -0.42, 0.42 }) do
		pieza(c, "ClavoPlaca", V3(0.1, 0.14, 0.14), CF(muro - 0.14, yBrazo + dy, zc), MAT.Metal, COLOR.laton)
	end
	pieza(c, "Brazo", V3(muro - xFin, 0.22, 0.22), CF((muro + xFin) / 2, yBrazo, zc), MAT.Metal, COLOR.hierro)
	pieza(c, "Remate", V3(0.3, 0.3, 0.3), CF(xFin - 0.1, yBrazo, zc), MAT.Metal, COLOR.hierro)
	for _, x in ipairs({ tmn.X + 0.45, tmx.X - 0.45 }) do
		cilindro(c, "Varilla", V3(x, tmx.Y, zc), V3(x, yBrazo - 0.11, zc), 0.05, MAT.Metal, COLOR.hierro)
		pieza(c, "Argolla", V3(0.18, 0.12, 0.18), CF(x, tmx.Y + 0.06, zc), MAT.Metal, COLOR.hierro)
		pieza(c, "Gancho", V3(0.16, 0.16, 0.26), CF(x, yBrazo - 0.14, zc), MAT.Metal, COLOR.hierro)
	end
	retirar("Cartel_Tabla")
	retirar("Cartel_Simbolo")
	retirar("Cartel_Soporte")
	informe.cartel = true
end

--------------------------------------------------------------------------------
-- 6. Terreno, rodapies e interior
--------------------------------------------------------------------------------

local function quitarHierba()
	local _, paredes = nodo("Paredes")
	local _, tarima = nodo("Carpa_Tarima")
	local terreno = Workspace.Terrain
	local function limpiar(mn: Vector3, mx: Vector3)
		-- Region alineada a la rejilla de 4 studs, solo en la franja del suelo (no cambia la altura del terreno)
		local a = V3(math.floor(mn.X / 4) * 4, -8, math.floor(mn.Z / 4) * 4)
		local b = V3(math.ceil(mx.X / 4) * 4, 4, math.ceil(mx.Z / 4) * 4)
		local region = Region3.new(a, b)
		terreno:ReplaceMaterial(region, 4, MAT.Grass, MAT.Ground)
		terreno:ReplaceMaterial(region, 4, MAT.LeafyGrass, MAT.Ground)
	end
	if paredes then
		local mn, mx = cajaMundo(paredes)
		-- Margen interior de 0.6: no se toca el cesped de la calle mas alla de la fachada
		limpiar(mn + V3(0.6, 0, 0.6), mx - V3(0.6, 0, 0.6))
	end
	if tarima then
		local mn, mx = cajaMundo(tarima)
		limpiar(mn, mx)
	end
end

-- Planos interiores de las cuatro paredes (desde el centro del edificio, con colision precisa)
local function planosInteriores(): { [string]: number }
	local _, paredes = nodo("Paredes")
	assert(paredes, "Falta la malla de paredes")
	local mn, mx = cajaMundo(paredes)
	local centro = V3((mn.X + mx.X) / 2, 0.8, (mn.Z + mx.Z) / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { paredes }
	local planos: { [string]: number } = {}
	for nombre, dir in pairs({ Oeste = V3(-1, 0, 0), Este = V3(1, 0, 0), Sur = V3(0, 0, -1), Norte = V3(0, 0, 1) }) do
		local mejor: number? = nil
		-- Varias muestras a lo largo de la pared (puede haber aberturas)
		for k = -3, 3 do
			local lat = if dir.X ~= 0 then V3(0, 0, k * 6) else V3(k * 4, 0, 0)
			local r = Workspace:Raycast(centro + lat, dir * 40, params)
			if r then
				local d = r.Position:Dot(dir)
				mejor = if mejor then math.max(mejor, d) else d
			end
		end
		planos[nombre] = if mejor then mejor else (if nombre == "Oeste" then -mn.X elseif nombre == "Este" then mx.X elseif nombre == "Sur" then -mn.Z else mx.Z)
	end
	return planos
end

local function rodapies(informe: Informe)
	local _, paredes = nodo("Paredes")
	assert(paredes, "Falta la malla de paredes")
	local mn, mx = cajaMundo(paredes)
	local planos = planosInteriores()
	local destino = carpeta(almacen, "RodapiesAlmacen", true)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { paredes }
	local Y = 0.4 + 0.24 -- sobre el suelo (cara superior 0.4)
	local defs = {
		{ nombre = "Oeste", dir = V3(-1, 0, 0), a = mn.Z + 0.5, b = mx.Z - 0.5 },
		{ nombre = "Este", dir = V3(1, 0, 0), a = mn.Z + 0.5, b = mx.Z - 0.5 },
		{ nombre = "Sur", dir = V3(0, 0, -1), a = mn.X + 0.5, b = mx.X - 0.5 },
		{ nombre = "Norte", dir = V3(0, 0, 1), a = mn.X + 0.5, b = mx.X - 0.5 },
	}
	for _, d in ipairs(defs) do
		local plano = planos[d.nombre] -- distancia firmada a lo largo de dir
		local tramoDesde: number? = nil
		local function cerrar(hasta: number)
			if tramoDesde and hasta - tramoDesde >= 0.8 then
				local medio = (tramoDesde + hasta) / 2
				local largo = hasta - tramoDesde
				local pos: Vector3
				local tam: Vector3
				if d.dir.X ~= 0 then
					pos = V3(d.dir.X * (plano - 0.07), Y, medio)
					tam = V3(0.14, 0.48, largo)
				else
					pos = V3(medio, Y, d.dir.Z * (plano - 0.07))
					tam = V3(largo, 0.48, 0.14)
				end
				pieza(destino, "Rodapie" .. d.nombre, tam, CF(pos), MAT.Wood, COLOR.maderaOsc)
				informe.rodapies += 1
			end
			tramoDesde = nil
		end
		local s = d.a
		while s <= d.b do
			-- Hay pared en este punto si un rayo corto desde dentro la encuentra a <= 0.8 del plano
			local dentro = if d.dir.X ~= 0 then V3(d.dir.X * (plano - 0.8), 0.7, s) else V3(s, 0.7, d.dir.Z * (plano - 0.8))
			local r = Workspace:Raycast(dentro, d.dir * 1.6, params)
			if r then
				tramoDesde = tramoDesde or s
			else
				cerrar(s)
			end
			s += 0.25
		end
		cerrar(d.b)
	end
end

-- Interior: muebles y adornos (InteriorAlmacen). Posiciones medidas sobre el plano del interior (2026-12-06):
-- planta baja x -138..-110, z 47..101; escalera en x -119..-111 / z 71..80; estantes de la pared este en x -114 y
-- muebles del sur en z 49..56. Se dejan pasillos de >= 5 studs hasta la entrada y el mostrador de Paco.
local function interior(informe: Informe)
	local I = carpeta(almacen, "InteriorAlmacen", true)
	local Y0 = 0.4 -- cara superior del suelo

	local function estanteria(nombre: string, centro: Vector3, largo: number, girada: boolean, carga: number)
		local m = Instance.new("Model")
		m.Name = nombre
		m.Parent = I
		local cf = CF(centro.X, Y0, centro.Z) * (if girada then CFrame.Angles(0, rad(90), 0) else CFrame.identity)
		local ALTO, FONDO = 7.6, 1.5
		for _, s in ipairs({ -1, 1 }) do
			solida(m, "Lateral", V3(0.24, ALTO, FONDO), cf * CF(s * (largo / 2 - 0.12), ALTO / 2, 0), MAT.Wood, COLOR.madera)
		end
		pieza(m, "Trasera", V3(largo, ALTO, 0.08), cf * CF(0, ALTO / 2, FONDO / 2 - 0.04), MAT.WoodPlanks, COLOR.maderaOsc)
		local baldas = { 0.3, 2.2, 4.1, 6.0, ALTO - 0.1 }
		for i, y in ipairs(baldas) do
			solida(m, "Balda", V3(largo - 0.1, 0.16, FONDO), cf * CF(0, y, 0), MAT.WoodPlanks, COLOR.tablon)
			if i < #baldas then
				-- Carga variada en cada balda
				local x = -largo / 2 + 0.5
				local k = 0
				while x < largo / 2 - 0.5 do
					k += 1
					local tipo = (k + i + carga) % 5
					local base = cf * CF(x, y + 0.08, -0.05)
					if tipo == 0 then
						pieza(m, "CajaPequena", V3(0.8, 0.6, 0.8), base * CF(0, 0.3, 0), MAT.WoodPlanks, rgb(150, 104, 58))
						x += 1.0
					elseif tipo == 1 then
						pieza(m, "Tarro", V3(0.42, 0.62, 0.42), base * CF(0, 0.31, 0), MAT.Glass, rgb(176, 206, 196), { Shape = Enum.PartType.Cylinder, Transparency = 0.25 })
						x += 0.6
					elseif tipo == 2 then
						-- Rollo de tela tumbado
						cilindro(m, "RolloTela", (base * CF(-0.35, 0.28, 0)).Position, (base * CF(0.35, 0.28, 0)).Position, 0.27, MAT.Fabric, if k % 2 == 0 then COLOR.tela else rgb(70, 92, 140))
						x += 0.9
					elseif tipo == 3 then
						-- Bobina de cuerda de pie
						cilindro(m, "Cuerda", (base * CF(0, 0.02, 0)).Position, (base * CF(0, 0.5, 0)).Position, 0.3, MAT.Fabric, COLOR.cuerda)
						x += 0.8
					else
						-- Lingotes apilados
						pieza(m, "Lingote", V3(0.7, 0.18, 0.3), base * CF(0, 0.09, -0.15), MAT.Metal, rgb(120, 122, 128))
						pieza(m, "Lingote", V3(0.7, 0.18, 0.3), base * CF(0, 0.09, 0.17), MAT.Metal, rgb(120, 122, 128))
						pieza(m, "Lingote", V3(0.7, 0.18, 0.3), base * CF(0, 0.27, 0), MAT.Metal, rgb(196, 158, 78))
						x += 0.9
					end
				end
			end
		end
		-- Los tarros cilindricos se ponen de pie (el eje del cilindro es X)
		for _, d in ipairs(m:GetChildren()) do
			if d:IsA("Part") and d.Name == "Tarro" then
				d.CFrame = d.CFrame * CFrame.Angles(0, 0, rad(90))
			end
		end
		return m
	end

	local function cajon(nombre: string, cf: CFrame, tam: Vector3)
		local m = Instance.new("Model")
		m.Name = nombre
		m.Parent = I
		solida(m, "Cuerpo", tam, cf * CF(0, tam.Y / 2, 0), MAT.WoodPlanks, rgb(160, 112, 62))
		-- Listones del marco y aspa diagonal en las dos caras grandes
		for _, s in ipairs({ -1, 1 }) do
			local cara = cf * CF(0, tam.Y / 2, s * (tam.Z / 2 + 0.04))
			pieza(m, "ListonSup", V3(tam.X, 0.22, 0.08), cara * CF(0, tam.Y / 2 - 0.11, 0), MAT.Wood, COLOR.madera)
			pieza(m, "ListonInf", V3(tam.X, 0.22, 0.08), cara * CF(0, -tam.Y / 2 + 0.11, 0), MAT.Wood, COLOR.madera)
			local diag = math.sqrt(tam.X ^ 2 + tam.Y ^ 2) - 0.4
			pieza(m, "Diagonal", V3(diag, 0.2, 0.08), cara * CFrame.Angles(0, 0, math.atan2(tam.Y, tam.X) * s), MAT.Wood, COLOR.madera)
		end
	end

	local function barril(nombre: string, pos: Vector3)
		local m = Instance.new("Model")
		m.Name = nombre
		m.Parent = I
		local abajo, arriba = V3(pos.X, Y0, pos.Z), V3(pos.X, Y0 + 2.6, pos.Z)
		cilindro(m, "Duelas", abajo, arriba, 0.95, MAT.WoodPlanks, rgb(140, 92, 50), { CanCollide = true, CanQuery = true })
		cilindro(m, "Panza", abajo + V3(0, 0.8, 0), abajo + V3(0, 1.8, 0), 1.02, MAT.WoodPlanks, rgb(132, 86, 46))
		for _, y in ipairs({ 0.25, 1.0, 1.6, 2.35 }) do
			cilindro(m, "Aro", abajo + V3(0, y - 0.06, 0), abajo + V3(0, y + 0.06, 0), if y > 0.5 and y < 2 then 1.04 else 0.98, MAT.Metal, COLOR.hierro)
		end
		cilindro(m, "Tapa", arriba - V3(0, 0.04, 0), arriba + V3(0, 0.02, 0), 0.86, MAT.Wood, rgb(112, 74, 40))
	end

	local function palet(nombre: string, cf: CFrame)
		local m = Instance.new("Model")
		m.Name = nombre
		m.Parent = I
		for k = -1, 1 do
			solida(m, "Taco", V3(2.8, 0.3, 0.35), cf * CF(0, 0.15, k * 1.2), MAT.Wood, COLOR.maderaOsc)
		end
		for k = -2, 2 do
			solida(m, "Tabla", V3(0.5, 0.12, 2.8), cf * CF(k * 0.6, 0.36, 0), MAT.WoodPlanks, COLOR.tablon)
		end
		-- Sacos de grano atados
		for i, p in ipairs({ V3(-0.6, 0, -0.6), V3(0.6, 0, -0.6), V3(-0.6, 0, 0.6), V3(0.6, 0, 0.6), V3(0, 0.9, 0) }) do
			local base = cf * CF(p.X, 0.42 + p.Y, p.Z) * CFrame.Angles(0, rad(i * 23), 0)
			solida(m, "Saco", V3(1.15, 0.95, 0.9), base * CF(0, 0.47, 0), MAT.Fabric, COLOR.saco)
			pieza(m, "Atadura", V3(0.5, 0.12, 0.5), base * CF(0, 1.0, 0), MAT.Fabric, COLOR.cuerda)
			pieza(m, "Boca", V3(0.32, 0.22, 0.32), base * CF(0, 1.16, 0), MAT.Fabric, COLOR.saco)
		end
	end

	-- Estanterias altas: una contra la pared oeste (sin tapar la ventana baja, z ~79..87), una isla central doble
	-- (espalda con espalda) y una en la zona sur
	-- (x -134.9: las vigas del entramado oeste entran hasta x ~-136 por dentro)
	estanteria("EstanteriaOeste", V3(-134.9, 0, 74.8), 6.0, true, 0)
	estanteria("EstanteriaIsla1", V3(-127.8, 0, 80.0), 9.0, true, 1)
	local isla2 = estanteria("EstanteriaIsla2", V3(-126.2, 0, 80.0), 9.0, true, 3)
	isla2:PivotTo(CFrame.new(isla2:GetPivot().Position) * CFrame.Angles(0, -math.pi / 2, 0))
	-- (sin estanteria en la tienda: el mapa de paso con sonda de 5 studs mostro que, con los muebles importados,
	-- partia la tienda en dos)

	-- Zona de carga: barriles y cajas junto a la tienda; los palets con sacos y la carretilla van a la trastienda
	-- (mapa de paso en Play, 2026-12-07: en la tienda dejaban pasillos de 4.9 studs y la carretilla estrechaba la
	-- puerta del tabique z 68-71, unica entrada a la trastienda)
	palet("PaletSacos1", CF(-129.6, Y0, 96.8))
	palet("PaletSacos2", CF(-126.3, Y0, 96.6) * CFrame.Angles(0, rad(8), 0))
	-- Barriles y cajones en el lado este de la trastienda, al norte de la escalera (pasillo de >= 8 studs al lado)
	barril("Barril1", V3(-116.3, 0, 86.6))
	barril("Barril2", V3(-116.3, 0, 88.8))
	cajon("Cajon1", CF(-116.4, Y0, 91.5) * CFrame.Angles(0, rad(4), 0), V3(2.2, 2.2, 2.2))
	cajon("Cajon2", CF(-116.4, Y0 + 2.2, 91.5) * CFrame.Angles(0, rad(-9), 0), V3(1.8, 1.6, 1.7))

	-- Carretilla de mano
	do
		local m = Instance.new("Model")
		m.Name = "Carretilla"
		m.Parent = I
		local cf = CF(-120.8, Y0, 93.2) * CFrame.Angles(0, rad(15), 0)
		solida(m, "Caja", V3(1.6, 0.8, 2.2), cf * CF(0, 1.25, 0) * CFrame.Angles(rad(-6), 0, 0), MAT.WoodPlanks, COLOR.tablon)
		for _, s in ipairs({ -1, 1 }) do
			pieza(m, "Vara", V3(0.16, 0.16, 3.4), cf * CF(s * 0.65, 1.0, 0.9) * CFrame.Angles(rad(-12), 0, 0), MAT.Wood, COLOR.madera)
			pieza(m, "Pata", V3(0.14, 0.85, 0.14), cf * CF(s * 0.65, 0.42, 0.9), MAT.Wood, COLOR.madera)
		end
		cilindro(m, "Rueda", (cf * CF(-0.2, 0.55, -1.2)).Position, (cf * CF(0.2, 0.55, -1.2)).Position, 0.55, MAT.Wood, COLOR.maderaOsc)
		cilindro(m, "Llanta", (cf * CF(-0.22, 0.55, -1.2)).Position, (cf * CF(0.22, 0.55, -1.2)).Position, 0.58, MAT.Metal, COLOR.hierro)
		pieza(m, "SacoCarretilla", V3(1.1, 0.8, 1.2), cf * CF(0, 1.9, 0.1), MAT.Fabric, COLOR.saco)
	end

	-- Polea colgada del techo sobre los palets del fondo, con un cajon izado por encima de los sacos
	do
		local m = Instance.new("Model")
		m.Name = "Polea"
		m.Parent = I
		local x, z = -129.6, 96.0
		local yCajon = 3.7 -- pie del cajon colgado (los sacos del palet llegan a ~2.7)
		pieza(m, "Gancho", V3(0.2, 0.6, 0.2), CF(x, 9.3, z), MAT.Metal, COLOR.hierro)
		cilindro(m, "Roldana", V3(x - 0.12, 8.6, z), V3(x + 0.12, 8.6, z), 0.42, MAT.Wood, COLOR.maderaOsc)
		pieza(m, "Armadura", V3(0.32, 0.9, 0.1), CF(x, 8.7, z), MAT.Metal, COLOR.hierro)
		cilindro(m, "CuerdaBajada", V3(x, 8.2, z + 0.4), V3(x, yCajon + 1.6, z + 0.4), 0.05, MAT.Fabric, COLOR.cuerda)
		cilindro(m, "CuerdaAmarre", V3(x, 8.2, z - 0.4), V3(x + 0.3, 1.0, z - 2.2), 0.05, MAT.Fabric, COLOR.cuerda)
		cajon("CajonColgado", CF(x, yCajon, z + 0.4), V3(1.6, 1.5, 1.6))
		pieza(m, "Eslinga", V3(1.7, 0.08, 0.08), CF(x, yCajon + 1.58, z + 0.4), MAT.Fabric, COLOR.cuerda)
	end

	-- Iluminacion calida: apliques y lampara colgante
	local function luz(padre: Instance, brillo: number, alcance: number)
		local l = Instance.new("PointLight")
		l.Color = COLOR.luz
		l.Brightness = brillo
		l.Range = alcance
		l.Shadows = true
		l.Parent = padre
	end
	local function aplique(nombre: string, pos: Vector3, haciaDentro: Vector3)
		local m = Instance.new("Model")
		m.Name = nombre
		m.Parent = I
		local cf = CFrame.lookAt(pos, pos + haciaDentro)
		pieza(m, "Placa", V3(0.5, 0.8, 0.08), cf, MAT.Metal, COLOR.hierro)
		pieza(m, "Brazo", V3(0.1, 0.1, 0.6), cf * CF(0, 0, -0.3), MAT.Metal, COLOR.hierro)
		pieza(m, "Farol", V3(0.5, 0.7, 0.5), cf * CF(0, -0.2, -0.65), MAT.Glass, rgb(255, 214, 150), { Transparency = 0.35 })
		local llama = pieza(m, "Llama", V3(0.16, 0.26, 0.16), cf * CF(0, -0.22, -0.65), MAT.Neon, rgb(255, 195, 105))
		luz(llama, 1.3, 18)
	end
	aplique("ApliqueOeste", V3(-138.0, 6.2, 82.5), V3(1, 0, 0))
	aplique("ApliqueNorte", V3(-128.0, 6.2, 100.2), V3(0, 0, -1))
	aplique("ApliqueSur", V3(-122.0, 6.2, 47.6), V3(0, 0, 1))
	do
		local m = Instance.new("Model")
		m.Name = "LamparaColgante"
		m.Parent = I
		local c = V3(-124.0, 7.6, 66.0)
		cilindro(m, "Cadena", c + V3(0, 0.4, 0), V3(c.X, 9.95, c.Z), 0.05, MAT.Metal, COLOR.hierro)
		cilindro(m, "Aro", c - V3(0, 0.06, 0), c + V3(0, 0.06, 0), 1.2, MAT.Metal, COLOR.hierro)
		for k = 0, 3 do
			local a = k * math.pi / 2
			local p = c + V3(math.cos(a) * 1.1, 0.25, math.sin(a) * 1.1)
			pieza(m, "Vela", V3(0.16, 0.4, 0.16), CF(p), MAT.SmoothPlastic, rgb(240, 232, 210))
			local llama = pieza(m, "Llama", V3(0.1, 0.18, 0.1), CF(p + V3(0, 0.3, 0)), MAT.Neon, rgb(255, 195, 105))
			if k == 0 then
				luz(llama, 1.3, 18)
			end
		end
	end

	-- Alfombra tejida frente al mostrador (lado de los clientes, bajo la carpa)
	do
		local m = Instance.new("Model")
		m.Name = "Alfombra"
		m.Parent = I
		local cf = CF(-150.6, Y0 + 0.03, 58.8)
		pieza(m, "Tejido", V3(3.6, 0.05, 7.2), cf, MAT.Fabric, rgb(138, 44, 40))
		pieza(m, "Cenefa", V3(3.2, 0.06, 6.8), cf, MAT.Fabric, rgb(196, 150, 72))
		pieza(m, "Centro", V3(2.8, 0.07, 6.4), cf, MAT.Fabric, rgb(120, 36, 34))
		pieza(m, "Rombo", V3(1.3, 0.08, 1.3), cf * CFrame.Angles(0, rad(45), 0), MAT.Fabric, rgb(214, 176, 92))
	end

	-- Mostrador de Paco: libro de cuentas, tintero, saquitos de monedas y farol encendido (sobre la encimera)
	do
		local _, encimera = nodo("Mostrador_Encimera")
		if encimera then
			local mn, mx = cajaMundo(encimera)
			local top = mx.Y
			local x = (mn.X + mx.X) / 2
			local m = Instance.new("Model")
			m.Name = "MostradorPaco"
			m.Parent = I
			-- Huecos libres de la encimera medidos con rayos (2026-12-07): z 52.6-53.0, 56.2-56.6, ~61.0 y 64.2-65.1
			-- (lo demas lo ocupan los sacos, la caja de mercancia y la balanza de las mallas importadas). Paco ya
			-- lleva su cuaderno: en la encimera van el tintero, las monedas y el farol.
			-- Tintero con pluma
			cilindro(m, "Tintero", V3(x, top, 56.4), V3(x, top + 0.34, 56.4), 0.17, MAT.Glass, rgb(40, 34, 50), { Transparency = 0.15 })
			cilindro(m, "PlumaTintero", V3(x, top + 0.2, 56.4), V3(x + 0.15, top + 1.0, 56.5), 0.03, MAT.SmoothPlastic, rgb(244, 240, 232))
			-- Saquito de monedas y monedas sueltas
			pieza(m, "SaquitoMonedas", V3(0.42, 0.42, 0.42), CF(x - 0.2, top + 0.21, 52.82) * CFrame.Angles(0, rad(30), 0), MAT.Fabric, rgb(150, 110, 62))
			for i, p in ipairs({ V3(x + 0.35, 0, 52.8), V3(x + 0.1, 0, 61.0), V3(x - 0.3, 0, 60.95) }) do
				pieza(m, "Moneda", V3(0.03, 0.18, 0.18), CF(p.X, top + 0.015, p.Z) * CFrame.Angles(0, 0, rad(90)) * CFrame.Angles(rad(i * 40), 0, 0), MAT.Metal, COLOR.laton, { Shape = Enum.PartType.Cylinder })
			end
			-- Farol encendido
			local f = V3(x, top, 64.7)
			pieza(m, "FarolBase", V3(0.6, 0.12, 0.6), CF(f + V3(0, 0.06, 0)), MAT.Metal, COLOR.hierro)
			pieza(m, "FarolCristal", V3(0.5, 0.7, 0.5), CF(f + V3(0, 0.47, 0)), MAT.Glass, rgb(255, 214, 150), { Transparency = 0.35 })
			pieza(m, "FarolTecho", V3(0.62, 0.14, 0.62), CF(f + V3(0, 0.88, 0)), MAT.Metal, COLOR.hierro)
			local llama = pieza(m, "FarolLlama", V3(0.14, 0.24, 0.14), CF(f + V3(0, 0.45, 0)), MAT.Neon, rgb(255, 195, 105))
			luz(llama, 1.0, 12)
		end
	end

	for _, d in ipairs(I:GetDescendants()) do
		if d:IsA("BasePart") then
			informe.interior += 1
		end
	end
	for _, m in ipairs(I:GetChildren()) do
		if m:IsA("Model") then
			(m :: Model).ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		end
	end
end

-- Solapes de los muebles nuevos con las mallas solidas del almacen (paredes, escalera, estantes, muebles...)
local function comprobarSolapes(informe: Informe)
	local I = almacen:FindFirstChild("InteriorAlmacen")
	if not I then
		return
	end
	local solidas: { BasePart } = {}
	for _, n in ipairs({ "Paredes", "Escalera", "Estantes", "Muebles", "Cajas", "Barriles", "Sacos", "Mostrador", "Mostrador_Encimera", "Entramado", "Suelo_Superior" }) do
		local _, p = nodo(n)
		if p and p:IsDescendantOf(almacen) then
			table.insert(solidas, p)
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = solidas
	params.RespectCanCollide = false
	for _, m in ipairs(I:GetChildren()) do
		local choques: { [string]: boolean } = {}
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				for _, otra in ipairs(Workspace:GetPartsInPart(d, params)) do
					choques[string.gsub(otra.Parent and otra.Parent.Name or otra.Name, "_Node$", "")] = true
				end
			end
		end
		for nombre in pairs(choques) do
			table.insert(informe.solapesInterior, m.Name .. " x " .. nombre)
		end
	end
end

--------------------------------------------------------------------------------
-- 7. Paco
--------------------------------------------------------------------------------

local function colocarPaco(informe: Informe)
	-- Marcador del sitio de Paco: detras del mostrador, mirando a la calle (-X)
	local marcador = almacen:FindFirstChild("PuntoPaco")
	if not marcador then
		local p = Instance.new("Part")
		p.Name = "PuntoPaco"
		p.Size = V3(1, 1, 1)
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = CFrame.lookAt(V3(-142.4, 0.9, 58.8), V3(-150, 0.9, 58.8))
		p.Parent = almacen
		marcador = p
	end
	local mk = marcador :: BasePart
	local modulo = ServerStorage:FindFirstChild("ModeloPaco")
	if not modulo or not modulo:IsA("ModuleScript") then
		informe.paco = "falta ServerStorage.ModeloPaco (acepta el diff de Argon)"
		return
	end
	-- require de una copia: en Edit require cachea el modulo y no veria cambios posteriores
	local copia = modulo:Clone()
	copia.Parent = ServerStorage
	local ok, ModeloPaco = pcall(require, copia)
	copia:Destroy()
	if not ok then
		informe.paco = "error al cargar ModeloPaco: " .. tostring(ModeloPaco)
		return
	end
	local importado = Workspace:FindFirstChild("NPC_PacoTendero")
	if importado then
		importado.Parent = retiradas
	end
	local previo = Workspace:FindFirstChild("NPC_Paco")
	if previo then
		previo:Destroy()
	end
	local mira = V3(mk.CFrame.LookVector.X, 0, mk.CFrame.LookVector.Z).Unit
	local suelo = mk.Position - V3(0, mk.Size.Y / 2, 0)
	-- Tarima detras del mostrador (medido en Studio: la encimera, a y 4.05, le llegaba a Paco al pecho y desde la
	-- calle no se le veian ni el cuaderno ni las manos). Sobre 1.6 studs de tarima el mostrador le queda a la cintura.
	local ALTO_TARIMA = 1.6
	local I = almacen:FindFirstChild("InteriorAlmacen") or almacen
	do
		local t = Instance.new("Model")
		t.Name = "TarimaPaco"
		t.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		t.Parent = I
		-- Marco horizontal de la tarima: X local = de la calle hacia dentro (-mira), Z local = a lo largo del mostrador
		local base = CFrame.lookAt(suelo, suelo + mira) -- -Z = mira (calle)
		local FONDO, LARGO = 5.6, 7.2 -- fondo hacia dentro / largo a lo largo del mostrador
		local centro = base * CF(0, ALTO_TARIMA / 2, 0.3) -- un poco hacia dentro: el borde de la calle a 2.5 de Paco
		local function local_(dx: number, dy: number, dz: number): CFrame
			-- dx a lo largo del mostrador, dz hacia dentro
			return base * CF(dx, dy, dz)
		end
		solida(t, "Tarima", V3(LARGO, ALTO_TARIMA, FONDO), centro, MAT.WoodPlanks, COLOR.tablon)
		-- Tablones de la cara superior y canto oscuro
		for k = 0, 6 do
			pieza(t, "TablaTarima", V3(LARGO / 7 - 0.05, 0.04, FONDO), local_(-LARGO / 2 + (k + 0.5) * LARGO / 7, ALTO_TARIMA + 0.02, 0.3), MAT.WoodPlanks, if k % 2 == 0 then COLOR.tablon else COLOR.tablon:Lerp(Color3.new(0, 0, 0), 0.08))
		end
		pieza(t, "CantoTarima", V3(LARGO + 0.1, 0.25, FONDO + 0.1), local_(0, 0.12, 0.3), MAT.Wood, COLOR.maderaOsc)
		-- Dos peldanos en el extremo (+X local) para subir
		for k, alto in ipairs({ ALTO_TARIMA * 2 / 3, ALTO_TARIMA / 3 }) do
			solida(t, "Peldano", V3(0.9, alto, 2.4), local_(LARGO / 2 + 0.45 + (k - 1) * 0.9, alto / 2, 1.4), MAT.WoodPlanks, COLOR.tablon)
		end
	end
	local pie = suelo + V3(0, ALTO_TARIMA + 0.04, 0)
	local npc = (ModeloPaco :: any).construir(CFrame.lookAt(pie, pie + mira)) :: Model
	npc.Parent = Workspace
	informe.pacoChoques = (ModeloPaco :: any).verificar(npc)
	informe.paco = string.format("NPC_Paco en (%.1f, %.1f, %.1f)", pie.X, pie.Y, pie.Z)
end

--------------------------------------------------------------------------------
-- 8. Colision del puesto de Paco
--------------------------------------------------------------------------------

-- (2026-12-23) La lona del toldo no tenia colision: al saltar debajo, la cabeza salia por encima, y desde arriba se caia
-- a traves. Una malla fina no frena bien a un personaje rapido, asi que se usan bloques invisibles con grosor, medidos
-- con rayos sobre las mallas: cara superior de la lona de (-154.5, 7.99) a (-139.5, 10.43), de z 48.55 a 69.05.
local CARPETA_COLISION = "ColisionPuesto"

local function crearColisionPuesto(edificio: Model): number
	local c = carpeta(edificio, CARPETA_COLISION, true)
	local function bloque(nombre: string, tam: Vector3, cf: CFrame)
		solida(c, nombre, tam, cf, MAT.SmoothPlastic, COLOR.tela, { Transparency = 1, CastShadow = false })
	end
	local Z, LARGO = 58.8, 20.5
	-- Lona: losa inclinada con la cara superior a ras de la tela y el grosor hacia abajo (entre las vigas)
	local PENDIENTE = (10.43 - 7.99) / 15
	local function alturaLona(x: number): number
		return 7.99 + (x + 154.5) * PENDIENTE
	end
	local GROSOR = 0.6
	local a = V3(-154.8, alturaLona(-154.8), Z)
	local b = V3(-138.6, alturaLona(-138.6), Z)
	local eje = (b - a).Unit
	local normal = V3(-eje.Y, eje.X, 0)
	bloque("Toldo", V3((b - a).Magnitude, GROSOR, LARGO), CF((a + b) / 2 - normal * GROSOR / 2) * CFrame.Angles(0, 0, math.atan(PENDIENTE)))
	-- Faldon delantero: hasta 7.0; por debajo se entra andando (la cabeza queda a unos 5.4)
	bloque("Faldon", V3(0.5, 0.95, LARGO), CF(-154.6, 7.475, Z))
	-- Mostrador macizo (la malla es una chapa de 0.35 hueca por detras) y lo que lleva encima
	bloque("Mostrador", V3(2.2, 3.6, 12), CF(-146.8, 2.2, Z))
	bloque("Cajitas", V3(1.1, 1, 3.9), CF(-146.75, 4.55, 58.95))
	bloque("Balanza", V3(0.9, 1.7, 2.9), CF(-146.75, 4.9, 62.7))
	bloque("Farol", V3(0.6, 0.95, 0.6), CF(-146.79, 4.52, 64.7))
	return #c:GetChildren()
end

-- Solo la colision del puesto, sin rehacer el resto del almacen (idempotente)
function MejorarAlmacen.colisionPuesto(): number
	local a = Workspace:FindFirstChild(NOMBRE)
	assert(a and a:IsA("Model"), "No existe Workspace." .. NOMBRE)
	local grabacion = ChangeHistoryService:TryBeginRecording("ColisionPuesto")
	local ok, res = pcall(crearColisionPuesto, a)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[MejorarAlmacen] " .. tostring(res), 0)
	end
	return res
end

--------------------------------------------------------------------------------
-- Ejecucion
--------------------------------------------------------------------------------

function MejorarAlmacen.ejecutar(): Informe
	local a = Workspace:FindFirstChild(NOMBRE)
	assert(a and a:IsA("Model"), "No existe Workspace." .. NOMBRE)
	almacen = a
	local f = ServerStorage:FindFirstChild(CARPETA_RETIRADAS)
	if not f then
		local nueva = Instance.new("Folder")
		nueva.Name = CARPETA_RETIRADAS
		nueva.Parent = ServerStorage
		f = nueva
	end
	retiradas = f :: Folder

	local informe: Informe = {
		ancladas = 0,
		mallas = 0,
		ventanas = 0,
		ventanasMovidas = {},
		balcon = false,
		cartel = false,
		rodapies = 0,
		interior = 0,
		solapesInterior = {},
		paco = "",
		pacoChoques = {},
		parcela = "",
		sinAnclar = 0,
		relieveVigas = "",
		entramado = "",
	}

	local grabacion = ChangeHistoryService:TryBeginRecording("MejorarAlmacen")
	local ok, err = pcall(function()
		ajustarMallas(informe)
		-- Parcela del almacen (losas/carteles sobrantes fuera)
		local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
		local modParcelas = herramientas and herramientas:FindFirstChild("ParcelasUtil")
		if modParcelas and modParcelas:IsA("ModuleScript") then
			local okP, res = pcall(function()
				local ParcelasUtil = require(modParcelas) :: any
				local parcela = ParcelasUtil.parcelaDe(almacen)
				if parcela then
					ParcelasUtil.integrar(parcela)
					return parcela.Name
				end
				return "sin parcela"
			end)
			informe.parcela = if okP then tostring(res) else ("error: " .. tostring(res))
		end
		enrasarVigas(informe)
		rehacerVentanas(informe)
		entramadoUniforme(informe)
		rehacerBalcon(informe)
		rehacerCartel(informe)
		quitarHierba()
		rodapies(informe)
		interior(informe)
		colocarPaco(informe) -- (antes de comprobar solapes: crea la tarima de Paco en InteriorAlmacen)
		comprobarSolapes(informe)
		crearColisionPuesto(almacen)
		-- Todo anclado (tambien lo nuevo)
		for _, d in ipairs(almacen:GetDescendants()) do
			if d:IsA("BasePart") and not d.Anchored then
				informe.sinAnclar += 1
			end
		end
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[MejorarAlmacen] " .. tostring(err), 0)
	end
	return informe
end

return MejorarAlmacen
