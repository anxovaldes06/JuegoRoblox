--!strict
-- IntegrarAssetPackMedieval (ModuleScript de HerramientasMapa, 2026-12-06): integra en el mapa las 5 mallas del
-- "Asset Pack Medieval" importado (Cart_01, Lantern_01, RockPile_01, Boat_01 y Wheel_01). En Edit (idempotente,
-- deshacer con Ctrl+Z):
--     require(game.ServerStorage.HerramientasMapa.IntegrarAssetPackMedieval).ejecutar()
--
--   * Las mallas originales pasan a ServerStorage.PlantillasAssetPack (maestras); en el mapa solo hay copias.
--   * 3 carros cargados de paja (montones redondeados, paca atada, briznas sueltas y una horca): junto al
--     embarcadero, en la zona de carga del almacen (fachada sur) y a la puerta del establo. Cada uno se apoya en el
--     suelo con rayos y busca un hueco libre si el sitio previsto choca con algo.
--   * Faroles armonizados con las farolas del pueblo: misma altura (se escala la malla), misma luz (color, brillo,
--     alcance, sin sombras) y una llama de neon dentro del cristal. Dos en el embarcadero y uno junto al carro del
--     almacen.
--   * RockPile_01 es una VELETA (gallo sobre la rosa de los vientos): se coloca en la cumbrera del almacen y en la
--     del establo.
--   * Embarcadero nuevo (el antiguo se guarda en ServerStorage.PiezasRetiradasAssetPack): pasarela perpendicular a
--     la orilla con tablones, largueros, pilotes hasta el lecho, riostras, cabezal en L, norays con cabos, escalerilla
--     al agua, la barca Boat_01 amarrada (flotando en la linea de agua, sin tocar el lecho) y la rueda hidraulica
--     Wheel_01 aguas arriba, con el eje sobre un pilar de piedra en la orilla y un caballete en el rio.
-- Salida: Workspace.AssetPackIntegrado (se rehace en cada ejecucion) y Workspace.MapaMedieval.Rio.Embarcadero.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local IntegrarAssetPackMedieval = {}

local V3, CF = Vector3.new, CFrame.new
local rad = math.rad
local MAT = Enum.Material

local MALLAS = { "Cart_01", "Lantern_01", "RockPile_01", "Boat_01", "Wheel_01" }
local CARPETA_PACK = "Asset Pack Medieval"
local SALIDA = "AssetPackIntegrado"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local COLOR = {
	madera = rgb(104, 64, 38),
	maderaOsc = rgb(72, 44, 26),
	tablon = rgb(118, 84, 52),
	pilote = rgb(64, 46, 32),
	hierro = rgb(52, 50, 54),
	piedra = rgb(120, 116, 110),
	cuerda = rgb(168, 140, 96),
	paja = rgb(212, 182, 98),
	pajaOsc = rgb(184, 150, 72),
	llama = rgb(255, 195, 105),
}

-- Luz de las farolas del pueblo (MapaParte1: 74 farolas iguales)
local LUZ_FAROLA = { color = rgb(255, 196, 110), brillo = 1.5, alcance = 22 }

export type Informe = {
	plantillas: number,
	carros: { string },
	faroles: { string },
	veletas: { string },
	embarcadero: string,
	barca: string,
	rueda: string,
	solapes: { string },
	sinAnclar: number,
	caminos: { string },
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

local function solida(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local e: Extra = { CanCollide = true, CanQuery = true }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return pieza(padre, nombre, tam, cf, mat, color, e)
end

-- Cilindro de a a b (el eje X del cilindro de Roblox va de a a b)
local function cilindro(padre: Instance, nombre: string, a: Vector3, b: Vector3, radio: number, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, rad(90), 0)
	return pieza(padre, nombre, V3((b - a).Magnitude, radio * 2, radio * 2), cf, mat, color, e)
end

local function modelo(padre: Instance, nombre: string): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	m.Parent = padre
	return m
end

local function luzFarola(padre: Instance)
	local l = Instance.new("PointLight")
	l.Color = LUZ_FAROLA.color
	l.Brightness = LUZ_FAROLA.brillo
	l.Range = LUZ_FAROLA.alcance
	l.Shadows = false
	l.Parent = padre
end

local salida: Model
local plantillas: Folder
local retiradas: Folder

-- Rayo vertical al suelo solido (terreno o piezas con colision), ignorando lo que crea esta herramienta
local function suelo(x: number, z: number, desde: number?): RaycastResult?
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { salida }
	p.RespectCanCollide = true
	p.IgnoreWater = true
	return Workspace:Raycast(V3(x, desde or 80, z), V3(0, -200, 0), p)
end

local function superficieAgua(x: number, z: number): number?
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { Workspace.Terrain }
	local r = Workspace:Raycast(V3(x, 60, z), V3(0, -120, 0), p)
	if r and r.Material == MAT.Water then
		return r.Position.Y
	end
	return nil
end

local function lechoRio(x: number, z: number): number
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { Workspace.Terrain }
	p.IgnoreWater = true
	local r = Workspace:Raycast(V3(x, 60, z), V3(0, -160, 0), p)
	return if r then r.Position.Y else -12
end

-- Copia de una malla maestra
local function copia(nombre: string, padre: Instance): MeshPart
	local m = plantillas:FindFirstChild(nombre)
	assert(m and m:IsA("MeshPart"), "Falta la plantilla " .. nombre .. " en ServerStorage.PlantillasAssetPack")
	local c = m:Clone()
	c.Anchored = true
	c.Parent = padre
	return c
end

local function colisionPrecisa(m: MeshPart)
	m.CanCollide = true
	m.CanQuery = true
	pcall(function()
		m.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
	end)
end

-- Hay algo solido (que no sea terreno ni lo nuestro) en la caja. Con una sonda y GetPartsInPart (geometria real):
-- GetPartBoundsInBox usa la caja envolvente y las mallas fundidas del almacen (barriles, sacos) la tienen de todo
-- el edificio y medio de la calle.
local function ocupado(cf: CFrame, tam: Vector3): boolean
	local p = OverlapParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { salida, Workspace.Terrain }
	p.RespectCanCollide = true
	local sonda = Instance.new("Part")
	sonda.Anchored = true
	sonda.CanCollide = false
	sonda.CanTouch = false
	sonda.Transparency = 1
	sonda.Size = tam
	sonda.CFrame = cf
	sonda.Parent = salida
	local hay = #Workspace:GetPartsInPart(sonda, p) > 0
	sonda:Destroy()
	return hay
end

local function terrenoEn(x: number, z: number): number?
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { Workspace.Terrain }
	p.IgnoreWater = true
	local r = Workspace:Raycast(V3(x, 80, z), V3(0, -200, 0), p)
	return if r then r.Position.Y else nil
end

-- Busca un sitio libre cerca del previsto (espiral de hasta 14 studs) y devuelve el CFrame apoyado en el suelo.
-- El suelo valido es el terreno o una pieza A RAS de el (calzada, losas): medido en Studio, el primer rayo caia en el
-- tejado del pozo de la plaza y el carro quedaba a 7.6 studs de altura.
local function sitioLibre(x: number, z: number, giroY: number, tam: Vector3): CFrame?
	for radio = 0, 14, 2 do
		local pasos = if radio == 0 then 1 else 8
		for k = 0, pasos - 1 do
			local a = k * math.pi * 2 / pasos
			local px, pz = x + math.cos(a) * radio, z + math.sin(a) * radio
			local r = suelo(px, pz)
			local t = terrenoEn(px, pz)
			if r and t and r.Material ~= MAT.Water and r.Position.Y - t < 1.2 then
				local cf = CF(px, r.Position.Y, pz) * CFrame.Angles(0, giroY, 0)
				-- (la caja empieza 0.12 sobre el suelo: tambien detecta bordillos y escalones bajos)
				if not ocupado(cf * CF(0, tam.Y / 2 + 0.12, 0), tam - V3(0.1, 0.1, 0.1)) then
					return cf
				end
			end
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Plantillas
--------------------------------------------------------------------------------

local function prepararPlantillas(informe: Informe)
	local f = ServerStorage:FindFirstChild("PlantillasAssetPack")
	if not f then
		local nueva = Instance.new("Folder")
		nueva.Name = "PlantillasAssetPack"
		nueva.Parent = ServerStorage
		f = nueva
	end
	plantillas = f :: Folder
	local r = ServerStorage:FindFirstChild("PiezasRetiradasAssetPack")
	if not r then
		local nueva = Instance.new("Folder")
		nueva.Name = "PiezasRetiradasAssetPack"
		nueva.Parent = ServerStorage
		r = nueva
	end
	retiradas = r :: Folder
	local pack = Workspace:FindFirstChild(CARPETA_PACK)
	for _, n in ipairs(MALLAS) do
		local enMapa = pack and pack:FindFirstChild(n)
		if enMapa and not plantillas:FindFirstChild(n) then
			enMapa.Parent = plantillas
		elseif enMapa then
			enMapa.Parent = retiradas -- duplicado: la maestra ya existe
		end
	end
	if pack then
		pack.Parent = retiradas -- carpeta vacia (solo queda la ThumbnailCamera)
	end
	for _, n in ipairs(MALLAS) do
		assert(plantillas:FindFirstChild(n), "Falta la malla " .. n .. " (ni en Workspace['" .. CARPETA_PACK .. "'] ni en PlantillasAssetPack)")
		informe.plantillas += 1
	end
end

--------------------------------------------------------------------------------
-- Carros con paja
--------------------------------------------------------------------------------

-- Caja de carga del Cart_01 medida con rayos (2026-12-06), en coordenadas locales de la malla (centro = 0):
-- suelo de la caja a y = +0.8, interior x [-1.9, 1.9], z [-4.3, 4.8]; laterales hasta ~y 1.2; ruedas en x = +-2.8.
local CAJA_CARRO = { suelo = 0.8, ancho = 3.7, z0 = -4.2, z1 = 4.7 }

local function cargarPaja(m: Model, carro: MeshPart, semilla: number)
	local aleatorio = Random.new(semilla)
	local base = carro.CFrame * CF(0, CAJA_CARRO.suelo, (CAJA_CARRO.z0 + CAJA_CARRO.z1) / 2)
	local largo = CAJA_CARRO.z1 - CAJA_CARRO.z0
	-- Montones redondeados (cilindros tumbados a lo largo de la caja) que asoman por encima de los laterales
	for i, d in ipairs({ { -0.85, 1.5, 0.55 }, { 0.85, 1.5, 0.5 }, { 0, 1.9, 0.95 } }) do
		local dx, diam, alto = d[1], d[2], d[3]
		local cf = base * CF(dx, alto, 0)
		local a = (cf * CF(0, 0, -largo / 2 + 0.3)).Position
		local b = (cf * CF(0, 0, largo / 2 - 0.3)).Position
		cilindro(m, "Paja" .. i, a, b, diam / 2, MAT.Grass, if i == 3 then COLOR.paja else COLOR.pajaOsc)
	end
	-- Paca atada encima
	local paca = base * CF(0.2, 2.25, -1.4) * CFrame.Angles(0, rad(aleatorio:NextNumber(-14, 14)), 0)
	pieza(m, "Paca", V3(1.5, 0.95, 2.2), paca, MAT.Grass, COLOR.paja)
	for _, k in ipairs({ -0.55, 0.55 }) do
		pieza(m, "CuerdaPaca", V3(1.56, 1.0, 0.1), paca * CF(0, 0, k), MAT.Fabric, COLOR.cuerda)
	end
	-- Briznas sueltas por encima y colgando por los lados
	for _ = 1, 16 do
		local x = aleatorio:NextNumber(-1.6, 1.6)
		local z = aleatorio:NextNumber(-largo / 2 + 0.4, largo / 2 - 0.4)
		local y = if math.abs(x) > 1.3 then 1.0 else 1.85
		local cf = base * CF(x, y, z) * CFrame.Angles(rad(aleatorio:NextNumber(-30, 30)), rad(aleatorio:NextNumber(0, 180)), rad(aleatorio:NextNumber(-25, 25)))
		pieza(m, "Brizna", V3(0.05, 0.05, aleatorio:NextNumber(0.7, 1.3)), cf, MAT.Grass, COLOR.paja)
	end
	-- Horca clavada en la paja
	local horca = base * CF(-0.9, 2.3, 2.6) * CFrame.Angles(rad(-18), 0, rad(12))
	pieza(m, "MangoHorca", V3(0.12, 3.2, 0.12), horca, MAT.Wood, COLOR.madera)
	for _, k in ipairs({ -0.16, 0, 0.16 }) do
		pieza(m, "PuaHorca", V3(0.05, 0.55, 0.05), horca * CF(k, -1.85, 0), MAT.Metal, COLOR.hierro)
	end
	pieza(m, "CruzHorca", V3(0.42, 0.06, 0.06), horca * CF(0, -1.58, 0), MAT.Metal, COLOR.hierro)
end

local function colocarCarro(nombre: string, x: number, z: number, giroY: number, semilla: number, informe: Informe): Model?
	local plantilla = plantillas:FindFirstChild("Cart_01") :: MeshPart
	local tam = plantilla.Size
	local sitio = sitioLibre(x, z, giroY, V3(tam.X, tam.Y, tam.Z))
	if not sitio then
		table.insert(informe.carros, nombre .. ": SIN SITIO LIBRE cerca de " .. string.format("(%.0f, %.0f)", x, z))
		return nil
	end
	local m = modelo(salida, nombre)
	local carro = copia("Cart_01", m)
	carro.Name = "Carro"
	carro.Material = MAT.Wood
	carro.CFrame = sitio * CF(0, tam.Y / 2, 0)
	colisionPrecisa(carro)
	m.PrimaryPart = carro
	cargarPaja(m, carro, semilla)
	local p = carro.Position
	table.insert(informe.carros, string.format("%s en (%.1f, %.1f, %.1f)", nombre, p.X, p.Y - tam.Y / 2, p.Z))
	return m
end

--------------------------------------------------------------------------------
-- Faroles armonizados
--------------------------------------------------------------------------------

-- Lantern_01 medido con rayos: poste en z local ~+1.6, brazo arriba (y +4.6) y farol colgando en z local -1.1,
-- entre y +0.4 y +2.3 sobre el centro de la malla.
local FAROL_LOCAL = V3(0, 1.3, -1.1)

local alturaFarola: number? = nil

local function alturaFarolasPueblo(): number
	if alturaFarola then
		return alturaFarola
	end
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local alturas: { number } = {}
	if mapa then
		for _, d in ipairs(mapa:GetDescendants()) do
			if d:IsA("Model") and d.Name == "Farola" then
				local _, s = d:GetBoundingBox()
				table.insert(alturas, s.Y)
				if #alturas >= 15 then
					break
				end
			end
		end
	end
	table.sort(alturas)
	alturaFarola = if #alturas > 0 then alturas[math.ceil(#alturas / 2)] else 10.7
	return alturaFarola :: number
end

local function colocarFarol(nombre: string, padre: Instance, pie: Vector3, mira: Vector3, informe: Informe): Model
	local m = modelo(padre, nombre)
	local farol = copia("Lantern_01", m)
	farol.Name = "Farol"
	farol.Material = MAT.Wood
	-- Misma altura que las farolas del pueblo (sin pasarse de +-25 %)
	local objetivo = math.clamp(alturaFarolasPueblo(), 8.5, 13)
	local escala = objetivo / farol.Size.Y
	farol.Size = farol.Size * escala
	-- El brazo (z local -) apunta hacia `mira`
	local dir = V3(mira.X, 0, mira.Z).Unit
	farol.CFrame = CFrame.lookAt(pie + V3(0, farol.Size.Y / 2, 0), pie + V3(0, farol.Size.Y / 2, 0) + dir)
	colisionPrecisa(farol)
	m.PrimaryPart = farol
	local centroFarol = farol.CFrame:PointToWorldSpace(FAROL_LOCAL * escala)
	local llama = pieza(m, "Llama", V3(0.22, 0.4, 0.22), CF(centroFarol), MAT.Neon, COLOR.llama, { CastShadow = false })
	luzFarola(llama)
	table.insert(informe.faroles, string.format("%s en (%.1f, %.1f, %.1f) escala %.2f", nombre, pie.X, pie.Y, pie.Z, escala))
	return m
end

--------------------------------------------------------------------------------
-- Veletas en las cumbreras
--------------------------------------------------------------------------------

-- Punto mas alto del tejado de un modelo (rejilla de rayos sobre su caja; descarta chimeneas estrechas exigiendo
-- que al menos un vecino a 1.5 studs este a < 1 stud de altura)
local function cumbrera(m: Model): Vector3?
	local cf, s = m:GetBoundingBox()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { m }
	local mejor: Vector3? = nil
	local function alto(x: number, z: number): number?
		local r = Workspace:Raycast(V3(x, cf.Y + s.Y / 2 + 5, z), V3(0, -s.Y - 10, 0), p)
		return if r then r.Position.Y else nil
	end
	-- Solo el tercio central (lejos de aleros y torres de esquina)
	local nx, nz = 14, 14
	for i = 0, nx do
		for k = 0, nz do
			local lx = (i / nx - 0.5) * s.X * 0.6
			local lz = (k / nz - 0.5) * s.Z * 0.6
			local w = cf:PointToWorldSpace(V3(lx, 0, lz))
			local y = alto(w.X, w.Z)
			if y and (not mejor or y > (mejor :: Vector3).Y + 0.05) then
				local vecino = false
				for _, d in ipairs({ V3(1.5, 0, 0), V3(-1.5, 0, 0), V3(0, 0, 1.5), V3(0, 0, -1.5) }) do
					local yv = alto(w.X + d.X, w.Z + d.Z)
					if yv and math.abs(yv - y) < 1 then
						vecino = true
						break
					end
				end
				if vecino then
					mejor = V3(w.X, y, w.Z)
				end
			end
		end
	end
	return mejor
end

local function colocarVeleta(nombre: string, edificio: Instance?, giroY: number, informe: Informe)
	if not edificio or not edificio:IsA("Model") then
		table.insert(informe.veletas, nombre .. ": no existe el edificio")
		return
	end
	local punto: Vector3? = nil
	-- El almacen tiene su malla de cumbrera: se usa su centro
	local nodoCumbrera = edificio:FindFirstChild("Cumbrera_Node")
	local mc = nodoCumbrera and nodoCumbrera:FindFirstChildWhichIsA("BasePart")
	if mc then
		local p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Include
		p.FilterDescendantsInstances = { mc }
		local r = Workspace:Raycast(mc.Position + V3(0, 30, 0), V3(0, -60, 0), p)
		punto = if r then r.Position else nil
	end
	punto = punto or cumbrera(edificio)
	if not punto then
		table.insert(informe.veletas, nombre .. ": no se encontro la cumbrera")
		return
	end
	local m = modelo(salida, nombre)
	local v = copia("RockPile_01", m)
	v.Name = "Veleta"
	v.Material = MAT.Metal
	v.CanCollide = false
	v.CanQuery = false
	v.CanTouch = false
	local p = punto :: Vector3
	v.CFrame = CF(p.X, p.Y + v.Size.Y / 2 - 0.25, p.Z) * CFrame.Angles(0, giroY, 0)
	m.PrimaryPart = v
	-- Base de plomo que asienta el mastil en la cumbrera
	pieza(m, "BaseVeleta", V3(0.9, 0.3, 0.9), CF(p.X, p.Y + 0.05, p.Z), MAT.Metal, COLOR.hierro)
	table.insert(informe.veletas, string.format("%s sobre %s en (%.1f, %.1f, %.1f)", nombre, edificio.Name, p.X, p.Y, p.Z))
end

--------------------------------------------------------------------------------
-- Embarcadero, barca y rueda hidraulica
--------------------------------------------------------------------------------

-- Primer punto de agua avanzando en +X por la linea z (orilla oeste del rio)
local function orilla(z: number, xDesde: number, xHasta: number): Vector3?
	local x = xDesde
	while x <= xHasta do
		if superficieAgua(x, z) then
			return V3(x, 0, z)
		end
		x += 0.25
	end
	return nil
end

type Marco = { O: Vector3, U: Vector3, W: Vector3, agua: number }

-- Marco de la orilla en z: U hacia el centro del rio (perpendicular a la orilla), W a lo largo de la orilla
local function marcoOrilla(z: number): Marco?
	local a = orilla(z - 10, 60, 140)
	local b = orilla(z + 10, 60, 140)
	local o = orilla(z, 60, 140)
	if not (a and b and o) then
		return nil
	end
	local W = (b - a).Unit
	local U = V3(W.Z, 0, -W.X)
	if U.X < 0 then
		U = -U
	end
	W = V3(-U.Z, 0, U.X)
	local agua = superficieAgua(o.X + U.X * 6, o.Z + U.Z * 6) or -3.5
	return { O = o :: Vector3, U = U, W = W, agua = agua }
end

local function enMarco(m: Marco, u: number, y: number, w: number): Vector3
	return m.O + m.U * u + m.W * w + V3(0, y, 0)
end

local function cfMarco(m: Marco, u: number, y: number, w: number): CFrame
	-- -Z local = U (CFrame.lookAt), X local = W x ... (derecha)
	local p = enMarco(m, u, y, w)
	return CFrame.lookAt(p, p + m.U)
end

local function construirEmbarcadero(informe: Informe)
	local rio = Workspace:FindFirstChild("MapaMedieval") and (Workspace.MapaMedieval :: any):FindFirstChild("Rio")
	if not rio then
		informe.embarcadero = "no existe MapaMedieval.Rio"
		return
	end
	local marco = marcoOrilla(165)
	if not marco then
		informe.embarcadero = "no se encontro la orilla del rio en z = 165"
		return
	end
	-- El embarcadero antiguo se guarda (una vez); el nuevo ocupa la misma carpeta (PulirZonasClave la busca)
	local antiguo = rio:FindFirstChild("Embarcadero")
	if antiguo and not antiguo:GetAttribute("AssetPack") then
		if not retiradas:FindFirstChild("Embarcadero_Original") then
			antiguo.Name = "Embarcadero_Original"
			antiguo.Parent = retiradas
		else
			antiguo:Destroy()
		end
	elseif antiguo then
		antiguo:Destroy()
	end
	local E = Instance.new("Folder")
	E.Name = "Embarcadero"
	E:SetAttribute("AssetPack", true)
	E.Parent = rio

	local CUBIERTA = 0.6 -- cara superior de los tablones
	-- (14 studs sobre el agua: medido en Studio, con 18 la pasarela cruzaba dos tercios del rio y parecia un puente)
	local U0, U1 = -6, 14 -- de tierra (-) al rio (+)
	local ANCHO = 6
	-- Cabezal en L hacia -W (la barca queda amarrada en el lado +W)
	local CAB_U0, CAB_U1, CAB_W0 = 10, U1, -9

	-- Tablones transversales (transitables)
	local pas = modelo(E, "Pasarela")
	local u = U0
	local i = 0
	while u < U1 - 0.01 do
		i += 1
		local ancho = math.min(0.95, U1 - u)
		local tono = if i % 3 == 0 then COLOR.tablon:Lerp(Color3.new(0, 0, 0), 0.1) else COLOR.tablon
		solida(pas, "Tablon", V3(ANCHO, 0.28, ancho - 0.05), cfMarco(marco, u + ancho / 2, CUBIERTA - 0.14, 0), MAT.WoodPlanks, tono)
		u += ancho
	end
	local cab = modelo(E, "Cabezal")
	u = CAB_U0
	while u < CAB_U1 - 0.01 do
		local ancho = math.min(0.95, CAB_U1 - u)
		local largo = -ANCHO / 2 - CAB_W0
		solida(cab, "Tablon", V3(largo, 0.28, ancho - 0.05), cfMarco(marco, u + ancho / 2, CUBIERTA - 0.14, -ANCHO / 2 - largo / 2), MAT.WoodPlanks, COLOR.tablon)
		u += ancho
	end
	-- Largueros bajo los tablones y cantos
	for _, w in ipairs({ -ANCHO / 2 + 0.3, 0, ANCHO / 2 - 0.3 }) do
		pieza(pas, "Larguero", V3(0.4, 0.45, U1 - U0), cfMarco(marco, (U0 + U1) / 2, CUBIERTA - 0.5, w) * CFrame.Angles(0, 0, 0), MAT.Wood, COLOR.maderaOsc)
	end
	for _, w in ipairs({ CAB_W0 + 0.3, (CAB_W0 - ANCHO / 2) / 2 }) do
		pieza(cab, "Larguero", V3(0.4, 0.45, CAB_U1 - CAB_U0), cfMarco(marco, (CAB_U0 + CAB_U1) / 2, CUBIERTA - 0.5, w), MAT.Wood, COLOR.maderaOsc)
	end

	-- Pilotes hasta el lecho (o el suelo en tierra), riostras en X entre pares y norays en los extremos
	local pilotes = modelo(E, "Pilotes")
	local function pilote(uu: number, w: number, sobresale: number): Vector3
		local p = enMarco(marco, uu, 0, w)
		local fondo = lechoRio(p.X, p.Z) - 1.2
		local tope = CUBIERTA + sobresale
		cilindro(pilotes, "Pilote", V3(p.X, fondo, p.Z), V3(p.X, tope, p.Z), 0.3, MAT.Wood, COLOR.pilote, { CanCollide = true, CanQuery = true })
		if sobresale > 0 then
			pieza(pilotes, "Sombrerete", V3(0.7, 0.12, 0.7), CF(p.X, tope + 0.06, p.Z), MAT.Wood, COLOR.maderaOsc)
		end
		return V3(p.X, fondo, p.Z)
	end
	local filas = {}
	local uu = U0 + 0.4
	while uu <= U1 - 0.3 do
		table.insert(filas, uu)
		uu += 3.6
	end
	if filas[#filas] < U1 - 0.5 then
		table.insert(filas, U1 - 0.4)
	end
	for k, fu in ipairs(filas) do
		local extremo = k == 1 or k == #filas
		local a = pilote(fu, -ANCHO / 2 + 0.15, if extremo then 1.1 else -0.6)
		local b = pilote(fu, ANCHO / 2 - 0.15, if extremo then 1.1 else -0.6)
		-- Viga travesera bajo la cubierta
		pieza(pilotes, "Travesano", V3(ANCHO + 0.2, 0.4, 0.4), cfMarco(marco, fu, CUBIERTA - 0.9, 0), MAT.Wood, COLOR.maderaOsc)
		-- Riostras en X (solo bajo la pasarela sobre el agua)
		if superficieAgua(a.X, a.Z) and k > 1 then
			local yArriba = CUBIERTA - 1.1
			local yAbajo = math.max(a.Y, b.Y) + 1.4
			if yArriba - yAbajo > 1.2 then
				local pa1, pb1 = V3(a.X, yArriba, a.Z), V3(b.X, yAbajo, b.Z)
				local pa2, pb2 = V3(a.X, yAbajo, a.Z), V3(b.X, yArriba, b.Z)
				cilindro(pilotes, "Riostra", pa1, pb1, 0.13, MAT.Wood, COLOR.maderaOsc)
				cilindro(pilotes, "Riostra", pa2, pb2, 0.13, MAT.Wood, COLOR.maderaOsc)
			end
		end
	end
	for _, fu in ipairs({ CAB_U0 + 0.4, CAB_U1 - 0.4 }) do
		for _, w in ipairs({ CAB_W0 + 0.15, (CAB_W0 - ANCHO / 2) / 2 }) do
			pilote(fu, w, if w == CAB_W0 + 0.15 then 1.1 else -0.6)
		end
		pieza(pilotes, "Travesano", V3(-ANCHO / 2 - CAB_W0 + 0.2, 0.4, 0.4), cfMarco(marco, fu, CUBIERTA - 0.9, (CAB_W0 - ANCHO / 2) / 2), MAT.Wood, COLOR.maderaOsc)
	end

	-- Norays con cabo enrollado
	local function noray(uu: number, w: number): Vector3
		local p = enMarco(marco, uu, CUBIERTA, w)
		local m = modelo(E, "Noray")
		cilindro(m, "Fuste", p, p + V3(0, 0.7, 0), 0.2, MAT.Metal, COLOR.hierro, { CanCollide = true, CanQuery = true })
		cilindro(m, "Cabeza", p + V3(0, 0.62, 0), p + V3(0, 0.8, 0), 0.3, MAT.Metal, COLOR.hierro)
		cilindro(m, "CaboEnrollado", p + V3(0, 0.12, 0), p + V3(0, 0.38, 0), 0.32, MAT.Fabric, COLOR.cuerda)
		return p + V3(0, 0.5, 0)
	end
	local norayA = noray(4.5, ANCHO / 2 - 0.45)
	local norayB = noray(U1 - 1.0, ANCHO / 2 - 0.45)
	noray(CAB_U1 - 0.6, CAB_W0 + 0.6)

	-- Escalerilla al agua en la punta
	do
		local m = modelo(E, "Escalerilla")
		local w0 = 1.2
		local pTop = enMarco(marco, U1 + 0.12, CUBIERTA, w0)
		local fondoAgua = marco.agua - 2
		for _, s in ipairs({ -0.6, 0.6 }) do
			local base = pTop + marco.W * s
			cilindro(m, "Larguero", V3(base.X, fondoAgua, base.Z), V3(base.X, CUBIERTA + 0.9, base.Z), 0.09, MAT.Wood, COLOR.madera)
		end
		local y = CUBIERTA - 0.4
		while y > fondoAgua + 0.3 do
			local a = pTop + marco.W * -0.6
			local b = pTop + marco.W * 0.6
			cilindro(m, "Peldano", V3(a.X, y, a.Z), V3(b.X, y, b.Z), 0.07, MAT.Wood, COLOR.madera)
			y -= 0.9
		end
	end

	-- Barca amarrada en el lado +W, flotando (calado 0.9) y sin tocar el lecho
	do
		local plantilla = plantillas:FindFirstChild("Boat_01") :: MeshPart
		local tam = plantilla.Size
		local calado = 0.9
		local centroY = marco.agua - calado + tam.Y / 2
		local fondoBarca = marco.agua - calado
		local wBarca = ANCHO / 2 + 0.45 + tam.X / 2
		local elegido: number? = nil
		local uc = 9.5
		while uc <= 16 do
			local ok = true
			for _, du in ipairs({ -tam.Z / 2 + 0.6, 0, tam.Z / 2 - 0.6 }) do
				for _, dw in ipairs({ -tam.X / 2 + 0.6, 0, tam.X / 2 - 0.6 }) do
					local p = enMarco(marco, uc + du, 0, wBarca + dw)
					if lechoRio(p.X, p.Z) > fondoBarca - 0.3 or not superficieAgua(p.X, p.Z) then
						ok = false
					end
				end
			end
			if ok then
				elegido = uc
				break
			end
			uc += 0.5
		end
		local ub = elegido or 13
		local m = modelo(E, "Barca")
		local barca = copia("Boat_01", m)
		barca.Name = "Barca"
		barca.Material = MAT.Wood
		local p = enMarco(marco, ub, 0, wBarca)
		-- Eslora (Z local) paralela a la pasarela, con un leve balanceo
		barca.CFrame = CFrame.lookAt(V3(p.X, centroY, p.Z), V3(p.X, centroY, p.Z) + marco.U) * CFrame.Angles(0, 0, rad(2.5))
		colisionPrecisa(barca)
		m.PrimaryPart = barca
		-- Cabos de proa y popa a los norays
		local proa = barca.CFrame:PointToWorldSpace(V3(0, tam.Y / 2 - 0.6, -tam.Z / 2 + 1.2))
		local popa = barca.CFrame:PointToWorldSpace(V3(0, tam.Y / 2 - 0.6, tam.Z / 2 - 1.2))
		cilindro(m, "CaboProa", proa, norayB, 0.06, MAT.Fabric, COLOR.cuerda)
		cilindro(m, "CaboPopa", popa, norayA, 0.06, MAT.Fabric, COLOR.cuerda)
		informe.barca = string.format("u=%.1f%s (fondo de la barca %.2f, agua %.2f)", ub, if elegido then "" else " (sin hueco profundo: revisar)", fondoBarca, marco.agua)
	end

	-- Faroles del embarcadero: al pie de la pasarela (en tierra) y en la esquina del cabezal
	do
		local p = enMarco(marco, U0 + 1.2, 0, -ANCHO / 2 - 0.9)
		local r = suelo(p.X, p.Z)
		colocarFarol("FarolEmbarcaderoTierra", E, V3(p.X, if r then r.Position.Y else 0, p.Z), marco.U, informe)
	end
	colocarFarol("FarolEmbarcaderoPunta", E, enMarco(marco, CAB_U1 - 0.6, CUBIERTA, CAB_W0 + 2.2), marco.W, informe)

	-- Rueda hidraulica aguas arriba (-W), con el eje perpendicular a la orilla
	do
		local marcoR = marcoOrilla(186)
		if not marcoR then
			informe.rueda = "no se encontro la orilla en z = 186"
		else
			local mr = marcoR :: Marco
			local plantilla = plantillas:FindFirstChild("Wheel_01") :: MeshPart
			local tam = plantilla.Size -- X = eje (con el buje), Y/Z = diametro
			local radio = tam.Y / 2
			local sumergido = 2.4
			local centroY = mr.agua - sumergido + radio
			local uRueda = 10.5
			local m = modelo(salida, "RuedaHidraulica")
			local rueda = copia("Wheel_01", m)
			rueda.Name = "Rueda"
			rueda.Material = MAT.Wood
			local c = enMarco(mr, uRueda, centroY, 0)
			-- Eje X local de la malla = U
			rueda.CFrame = CFrame.fromMatrix(c, mr.U, Vector3.yAxis)
			colisionPrecisa(rueda)
			m.PrimaryPart = rueda
			-- Pilar de piedra en la orilla y caballete de madera en el rio, con cojinetes de hierro bajo el eje
			local ejeTierra = uRueda - tam.X / 2 - 0.2
			local ejeRio = uRueda + tam.X / 2 + 0.2
			local pT = enMarco(mr, ejeTierra, 0, 0)
			local sueloT = lechoRio(pT.X, pT.Z)
			local altoPilar = centroY - 0.9 - (sueloT - 1)
			solida(m, "PilarPiedra", V3(2.2, altoPilar, 2.6), CFrame.fromMatrix(V3(pT.X, sueloT - 1 + altoPilar / 2, pT.Z), mr.U, Vector3.yAxis), MAT.Cobblestone, COLOR.piedra)
			pieza(m, "Cojinete", V3(1.0, 0.8, 1.4), CFrame.fromMatrix(V3(pT.X, centroY - 0.5, pT.Z), mr.U, Vector3.yAxis), MAT.Metal, COLOR.hierro)
			local pR = enMarco(mr, ejeRio, 0, 0)
			local lechoR = lechoRio(pR.X, pR.Z) - 1
			for _, s in ipairs({ -1, 1 }) do
				local pie = pR + mr.W * (s * 2.2)
				cilindro(m, "PataCaballete", V3(pie.X, lechoR, pie.Z), V3(pR.X, centroY - 0.7, pR.Z), 0.3, MAT.Wood, COLOR.pilote, { CanCollide = true, CanQuery = true })
			end
			pieza(m, "CojineteRio", V3(1.0, 0.8, 1.4), CFrame.fromMatrix(V3(pR.X, centroY - 0.5, pR.Z), mr.U, Vector3.yAxis), MAT.Metal, COLOR.hierro)
			local yTravesano = (lechoR + centroY) / 2
			local a, b = pR + mr.W * -1.3, pR + mr.W * 1.3
			cilindro(m, "TravesanoCaballete", V3(a.X, yTravesano, a.Z), V3(b.X, yTravesano, b.Z), 0.16, MAT.Wood, COLOR.maderaOsc)
			informe.rueda = string.format("centro (%.1f, %.1f, %.1f), sumergida %.1f studs", c.X, c.Y, c.Z, sumergido)
		end
	end

	local o = marco.O
	informe.embarcadero = string.format("orilla (%.1f, %.1f) U=(%.2f, %.2f), %d tablones", o.X, o.Z, marco.U.X, marco.U.Z, #pas:GetChildren() + #cab:GetChildren())
end

--------------------------------------------------------------------------------
-- Carretas y hogueras por los caminos de tierra (2026-12-07)
--------------------------------------------------------------------------------

local N_CARRETAS, N_HOGUERAS = 5, 5
local PLAZA = V3(-160, 0, 0)

-- Hoguera de camino: anillo de piedras, ceniza, troncos cruzados, brasas, fuego, humo, luz calida, lena apilada y
-- dos troncos para sentarse. Lo que se pisa (piedras, asientos) es solido; el fuego no.
local function hoguera(nombre: string, base: CFrame, semilla: number): Model
	local aleatorio = Random.new(semilla)
	local m = modelo(salida, nombre)
	local piedra = rgb(112, 108, 104)
	-- Tierra pisada bajo la hoguera (la hierba decorativa del terreno asomaba entre las llamas)
	do
		local c = base.Position
		local region = Region3.new(V3(c.X - 6, c.Y - 6, c.Z - 6), V3(c.X + 6, c.Y + 2, c.Z + 6)):ExpandToGrid(4)
		Workspace.Terrain:ReplaceMaterial(region, 4, MAT.Grass, MAT.Ground)
		Workspace.Terrain:ReplaceMaterial(region, 4, MAT.LeafyGrass, MAT.Ground)
	end
	pieza(m, "Ceniza", V3(0.08, 3.4, 3.4), base * CF(0, 0.04, 0) * CFrame.Angles(0, 0, rad(90)), MAT.Slate, rgb(46, 42, 40), { Shape = Enum.PartType.Cylinder })
	for k = 0, 9 do
		local a = k * math.pi * 2 / 10 + aleatorio:NextNumber(-0.1, 0.1)
		local s = aleatorio:NextNumber(0.55, 0.8)
		solida(m, "PiedraHoguera", V3(s, s * 0.7, s * 0.9), base * CF(math.cos(a) * 1.75, s * 0.3, math.sin(a) * 1.75) * CFrame.Angles(aleatorio:NextNumber(-0.3, 0.3), a, aleatorio:NextNumber(-0.3, 0.3)), MAT.Slate, piedra:Lerp(Color3.new(0, 0, 0), aleatorio:NextNumber(0, 0.25)))
	end
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		local exterior = (base * CF(math.cos(a) * 1.25, 0.18, math.sin(a) * 1.25)).Position
		local centro = (base * CF(0, 0.85, 0)).Position
		cilindro(m, "TroncoHoguera", exterior, exterior:Lerp(centro, 0.85), 0.17, MAT.Wood, rgb(70, 46, 30))
	end
	local brasas = pieza(m, "Brasas", V3(0.12, 1.5, 1.5), base * CF(0, 0.12, 0) * CFrame.Angles(0, 0, rad(90)), MAT.Neon, rgb(255, 110, 40), { Shape = Enum.PartType.Cylinder })
	local nucleo = pieza(m, "FuegoHoguera", V3(1, 0.4, 1), base * CF(0, 0.6, 0), MAT.SmoothPlastic, rgb(0, 0, 0), { Transparency = 1, CastShadow = false })
	local fuego = Instance.new("Fire")
	fuego.Size = 4
	fuego.Heat = 7
	fuego.Color = rgb(255, 150, 60)
	fuego.SecondaryColor = rgb(255, 60, 20)
	fuego.Parent = nucleo
	local humo = Instance.new("Smoke")
	humo.Size = 2
	humo.RiseVelocity = 3
	humo.Opacity = 0.08
	humo.Color = rgb(90, 86, 82)
	humo.Parent = nucleo
	local luz = Instance.new("PointLight")
	luz.Color = rgb(255, 150, 60)
	luz.Brightness = 1.6
	luz.Range = 18
	luz.Shadows = false
	luz.Parent = brasas
	-- Lena apilada y troncos para sentarse
	local lado = aleatorio:NextNumber(0, math.pi * 2)
	for k = 0, 2 do
		local p = base * CFrame.Angles(0, lado, 0) * CF(3.3, 0.22 + (if k == 2 then 0.36 else 0), -0.4 + (if k == 2 then 0.2 else k * 0.42))
		cilindro(m, "Lena", (p * CF(-0.6, 0, 0)).Position, (p * CF(0.6, 0, 0)).Position, 0.2, MAT.Wood, rgb(96, 66, 40))
	end
	for _, d in ipairs({ math.pi * 0.85, math.pi * 1.35 }) do
		local p = base * CFrame.Angles(0, lado + d, 0) * CF(3.4, 0.38, 0)
		local a, b = (p * CF(0, 0, -1)).Position, (p * CF(0, 0, 1)).Position
		cilindro(m, "TroncoAsiento", a, b, 0.38, MAT.Wood, rgb(104, 72, 44), { CanCollide = true, CanQuery = true })
	end
	m.PrimaryPart = nucleo
	return m
end

local function repartirPorCaminos(informe: Informe)
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local caminos = mapa and mapa:FindFirstChild("Caminos")
	local tierra = caminos and caminos:FindFirstChild("CaminosTierra")
	if not tierra then
		table.insert(informe.caminos, "no existe MapaMedieval.Caminos.CaminosTierra")
		return
	end
	-- Candidatos: puntos a 1/4, 1/2 y 3/4 de cada tramo de >= 30 studs, lejos de la plaza
	type Cand = { p: Vector3, dir: Vector3, ancho: number }
	local cands: { Cand } = {}
	for _, d in ipairs(tierra:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "BaseCaminoTierra" and d.Size.Z >= 30 then
			local dir = d.CFrame.LookVector
			for _, t in ipairs({ -0.25, 0, 0.25 }) do
				local p = d.Position + dir * d.Size.Z * t
				if (V3(p.X, 0, p.Z) - PLAZA).Magnitude > 130 then
					table.insert(cands, { p = V3(p.X, 0, p.Z), dir = V3(dir.X, 0, dir.Z).Unit, ancho = d.Size.X })
				end
			end
		end
	end
	-- Ya hay carros junto al embarcadero, al almacen y al establo: se evitan sus alrededores
	local usados: { Vector3 } = {}
	for _, m in ipairs(salida:GetChildren()) do
		if m:IsA("Model") then
			table.insert(usados, m:GetPivot().Position)
		end
	end
	-- Seleccion "punto mas lejano": cada nuevo sitio es el candidato mas alejado de todo lo ya puesto
	local elegidos: { Cand } = {}
	local total = N_CARRETAS + N_HOGUERAS
	while #elegidos < total and #cands > 0 do
		local mejor, mejorD = 0, -1
		for i, c in ipairs(cands) do
			local dmin = (c.p - PLAZA).Magnitude * 0.5
			for _, u in ipairs(usados) do
				dmin = math.min(dmin, (V3(u.X, 0, u.Z) - c.p).Magnitude)
			end
			for _, e in ipairs(elegidos) do
				dmin = math.min(dmin, (e.p - c.p).Magnitude)
			end
			if dmin > mejorD then
				mejor, mejorD = i, dmin
			end
		end
		table.insert(elegidos, table.remove(cands, mejor) :: Cand)
	end
	local nc, nh = 0, 0
	for i, c in ipairs(elegidos) do
		local lado = V3(-c.dir.Z, 0, c.dir.X) * (if i % 2 == 0 then 1 else -1)
		if i % 2 == 1 and nc < N_CARRETAS or nh >= N_HOGUERAS then
			-- Carreta aparcada en la cuneta, paralela al camino
			nc += 1
			local p = c.p + lado * (c.ancho / 2 + 4.2)
			local giro = math.atan2(c.dir.X, c.dir.Z) + rad((nc * 7) % 17 - 8) -- (leve desvio, repetible)
			local m = colocarCarro("CarretaCamino" .. nc, p.X, p.Z, giro, 100 + nc, informe)
			if not m then
				nc -= 1
			end
		else
			nh += 1
			local p = c.p + lado * (c.ancho / 2 + 6.5)
			local sitio = sitioLibre(p.X, p.Z, 0, V3(8.5, 3, 8.5))
			if sitio then
				hoguera("HogueraCamino" .. nh, sitio, 200 + nh)
				table.insert(informe.caminos, string.format("HogueraCamino%d en (%.0f, %.1f, %.0f)", nh, sitio.X, sitio.Y, sitio.Z))
			else
				table.insert(informe.caminos, string.format("HogueraCamino%d: sin sitio libre cerca de (%.0f, %.0f)", nh, p.X, p.Z))
				nh -= 1
			end
		end
	end
	table.insert(informe.caminos, string.format("%d carretas y %d hogueras en %d tramos de camino", nc, nh, #elegidos))
end

--------------------------------------------------------------------------------
-- Comprobaciones
--------------------------------------------------------------------------------

-- Solapes de lo solido creado con piezas solidas ajenas (no terreno)
local function comprobarSolapes(informe: Informe)
	local rio = Workspace:FindFirstChild("MapaMedieval") and (Workspace.MapaMedieval :: any):FindFirstChild("Rio")
	local emb = rio and rio:FindFirstChild("Embarcadero")
	local propios: { Instance } = { salida }
	if emb then
		table.insert(propios, emb)
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { salida, Workspace.Terrain, emb :: any }
	params.RespectCanCollide = true
	for _, raiz in ipairs(propios) do
		for _, m in ipairs(raiz:GetChildren()) do
			local choques: { [string]: boolean } = {}
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					for _, otra in ipairs(Workspace:GetPartsInPart(d, params)) do
						choques[otra:GetFullName()] = true
					end
				end
			end
			for n in pairs(choques) do
				table.insert(informe.solapes, m.Name .. " x " .. n)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Ejecucion
--------------------------------------------------------------------------------

function IntegrarAssetPackMedieval.ejecutar(): Informe
	local informe: Informe = {
		plantillas = 0,
		carros = {},
		faroles = {},
		veletas = {},
		embarcadero = "",
		barca = "",
		rueda = "",
		solapes = {},
		sinAnclar = 0,
		caminos = {},
	}
	local grabacion = ChangeHistoryService:TryBeginRecording("IntegrarAssetPackMedieval")
	local ok, err = pcall(function()
		local previa = Workspace:FindFirstChild(SALIDA)
		if previa then
			previa:Destroy()
		end
		-- Model (no Folder) e Indestructible: ProteccionEstructuras solo vigila Models del Workspace
		local f = Instance.new("Model")
		f.Name = SALIDA
		f:SetAttribute("Indestructible", true)
		f.Parent = Workspace
		salida = f
		prepararPlantillas(informe)

		-- Embarcadero (con barca, faroles y rueda)
		construirEmbarcadero(informe)

		-- Carros con paja
		local marco = marcoOrilla(165)
		if marco then
			local p = enMarco(marco, -12, 0, 9)
			colocarCarro("CarroPajaEmbarcadero", p.X, p.Z, math.atan2(-marco.W.X, -marco.W.Z) + rad(8), 11, informe)
		end
		-- (la fachada sur del almacen la ocupan el pozo y el tablon de avisos: el carro va a la fachada de la calle,
		-- al norte del balcon, paralelo al muro)
		-- (x -143: entre la fachada, en x -138.3, y la farola de la calle, en x ~-152; vista cenital 2026-12-07)
		local carroAlmacen = colocarCarro("CarroPajaAlmacen", -143.2, 92.0, rad(2), 23, informe)
		colocarCarro("CarroPajaEstablo", -152.0, 158.0, rad(-12), 37, informe)

		-- Farol junto al carro del almacen (entre el carro y el balcon, mirando a la calle)
		if carroAlmacen and carroAlmacen.PrimaryPart then
			local c = carroAlmacen.PrimaryPart.Position
			-- (el farol mira a la calle, -X: su fondo de 6.3 studs va a lo largo de X -> caja girada 90 grados; centro
			-- a 4.8 del muro para que el poste no lo toque)
			local sitio = sitioLibre(c.X - 0.3, c.Z - 8.6, rad(90), V3(2.5, 12, 6.5))
			if sitio then
				colocarFarol("FarolAlmacen", salida, sitio.Position, V3(-1, 0, 0), informe)
			else
				table.insert(informe.faroles, "FarolAlmacen: sin sitio libre")
			end
		end

		-- Veletas
		colocarVeleta("VeletaAlmacen", Workspace:FindFirstChild("AlmacenMedieval_Roblox"), rad(35), informe)
		colocarVeleta("VeletaEstablo", Workspace:FindFirstChild("Establo"), rad(-20), informe)

		-- 5 carretas con paja y 5 hogueras repartidas por los caminos de tierra
		repartirPorCaminos(informe)

		comprobarSolapes(informe)
		local rio = Workspace:FindFirstChild("MapaMedieval") and (Workspace.MapaMedieval :: any):FindFirstChild("Rio")
		for _, raiz in ipairs({ salida, rio and rio:FindFirstChild("Embarcadero") }) do
			if raiz then
				for _, d in ipairs((raiz :: Instance):GetDescendants()) do
					if d:IsA("BasePart") and not d.Anchored then
						informe.sinAnclar += 1
					end
				end
			end
		end
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[IntegrarAssetPackMedieval] " .. tostring(err), 0)
	end
	return informe
end

return IntegrarAssetPackMedieval
