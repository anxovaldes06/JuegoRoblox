--!strict
--[[
MushroomForest (ModuleScript en ServerStorage.HerramientasMapa, 2026-12-10)

Transforma el mapa importado Workspace["Mushroom Forest"] (un obby de setas sobre una losa inclinada 7 grados) en una
zona del mundo. El modelo vive SOLO en el place (no esta en src/ ni en default.project.json), asi que todo se hace por
codigo desde la Command Bar:

	require(game.ServerStorage.HerramientasMapa.MushroomForest).aplicar()

Pasos (idempotente: la primera vez guarda el modelo y el terreno de la zona en ServerStorage.RespaldoMushroomForest y
cada ejecucion parte de ese respaldo; todo queda en una sola grabacion de ChangeHistory, Ctrl+Z lo deshace):
	1. Limpieza: borra KillBricks (piezas letales y sus "Kill Script"), TexturedEyes (las bolas con textura de ojo
	   pegadas a los sombreros), la losa Base y las losas blancas sueltas del camino del obby.
	2. Hierba: el terreno de la zona pasa a Grass (con la decoracion de briznas de Terrain) y el camino central es un
	   camino de tierra (Ground) continuo, algo mas ancho, que sigue la pendiente del terreno.
	3. Espacio: cada seta (sombrero + tallo + laminas) se agrupa en un Model "Seta"; las filas se separan del camino
	   (x ESCALA_X) y el recorrido se alarga (x ESCALA_Z); las setas crecen un poco (ESCALA_SETA) y todo se asienta en
	   el terreno conservando su altura relativa al suelo original.
	4. Huecos: a lo largo de los dos bordes del camino se colocan grupos de setas de varios tamanos (clonadas de las
	   originales) y plantas donde no hay ninguna seta cerca.
	5. Puntos blancos: discos blancos SmoothPlastic sobre cada sombrero, colocados con rayos sobre la malla real.
	6. Trono de Seta al fondo del recorrido (mirando a la entrada): plataforma de tres escalones, tallo gigante como
	   respaldo, sombrero gigante con puntos como dosel, asiento tallado con cojin (Seat) y reposabrazos de setitas.
	7. (2026-12-10) Sin cartel del obby; nada flota (asentar: setas y plantas bajan hasta el terreno, porque muchas
	   estaban apoyadas en la loma del obby que ya no existe); camino de acceso con el estilo de los caminos de tierra
	   del mundo (MapaMedieval.Caminos.CaminosTierra.CaminoMushroomForest) desde el camino mas cercano hasta la
	   entrada sur, llegando alineado con el eje del bosque. Su terreno tambien va al respaldo.

MushroomForest.restaurar() devuelve el modelo y el terreno originales.
]]

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local MushroomForest = {}

local NOMBRE_MODELO = "Mushroom Forest"
local NOMBRE_RESPALDO = "RespaldoMushroomForest"
local MESH_SOMBRERO = "rbxassetid://3330949422"
local MESH_TALLO = "rbxassetid://7088472261"

-- Centro del mapa original (x, z) y factores de expansion
local CENTRO = Vector3.new(191, 0, -586)
MushroomForest.ESCALA_X = 1.45 -- separa las filas de setas del camino
MushroomForest.ESCALA_Z = 1.35 -- alarga el recorrido
MushroomForest.ESCALA_SETA = 1.12
MushroomForest.ANCHO_CAMINO = 30 -- antes ~25

-- Zona de terreno afectada (respaldo y pintura), alineada a la rejilla de 4 studs
local TERRENO_MIN = Vector3.new(116, -24, -704)
local TERRENO_MAX = Vector3.new(268, 84, -508)
-- (2026-12-10) Terreno del camino de acceso (desde el camino del mundo hasta la entrada sur); respaldo aparte
local CAMINO_TERRENO_MIN = Vector3.new(160, -24, -548)
local CAMINO_TERRENO_MAX = Vector3.new(492, 40, -192)
MushroomForest.ANCHO_ACCESO = 8 -- como los caminos de tierra del mundo (BaseCaminoTierra)
local NOMBRE_CAMINO_ACCESO = "CaminoMushroomForest"

local V3 = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local rad = math.rad
local PI = math.pi

local BLANCO_PUNTO = Color3.fromRGB(250, 249, 244)
local ROJO_SOMBRERO = Color3.fromRGB(255, 89, 89)
local COLOR_TALLO = Color3.fromRGB(202, 191, 163)
local PIEDRA_MUSGO = Color3.fromRGB(118, 128, 108)
local PIEDRA_MUSGO_CLARA = Color3.fromRGB(146, 156, 130)
local MUSGO = Color3.fromRGB(86, 128, 70)

local rng = Random.new(20261210)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, forma: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.Size = tam
	p.CFrame = cf
	p.Material = material
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if forma then
		p.Shape = forma
	end
	p.Parent = padre
	return p
end

-- Cilindro vertical (el eje del cilindro de Roblox es X)
local function cilindroVertical(padre: Instance, nombre: string, alto: number, radio: number, cf: CFrame, material: Enum.Material, color: Color3): Part
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * ANG(0, 0, PI / 2), material, color, Enum.PartType.Cylinder)
end

local paramsTerreno = RaycastParams.new()
paramsTerreno.FilterType = Enum.RaycastFilterType.Include
paramsTerreno.FilterDescendantsInstances = { Workspace.Terrain }

-- Altura del terreno en (x, z)
local function suelo(x: number, z: number, defecto: number?): number
	local r = Workspace:Raycast(V3(x, 400, z), V3(0, -800, 0), paramsTerreno)
	return if r then r.Position.Y else (defecto or 0)
end

local function regionCeldas(minimo: Vector3?, maximo: Vector3?): (Region3int16, Vector3int16)
	local mn = minimo or TERRENO_MIN
	local mx = maximo or TERRENO_MAX
	local a = Vector3int16.new(mn.X / 4, mn.Y / 4, mn.Z / 4)
	local b = Vector3int16.new(mx.X / 4 - 1, mx.Y / 4 - 1, mx.Z / 4 - 1)
	return Region3int16.new(a, b), a
end

local function carpetaCaminos(): Instance?
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local caminos = mapa and mapa:FindFirstChild("Caminos")
	return caminos and caminos:FindFirstChild("CaminosTierra")
end

local function pivoteSuelo(inst: Instance): Vector3
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return (inst :: BasePart).Position
end

local function trasladar(inst: Instance, delta: Vector3)
	if inst:IsA("Model") then
		inst:PivotTo(inst:GetPivot() + delta)
	elseif inst:IsA("BasePart") then
		inst.CFrame += delta
	end
end

--------------------------------------------------------------------------------
-- Respaldo / restaurar
--------------------------------------------------------------------------------

local function respaldo(): Folder?
	local f = ServerStorage:FindFirstChild(NOMBRE_RESPALDO)
	return if f and f:IsA("Folder") then f else nil
end

-- Primera vez: guarda el modelo original y el terreno de la zona. Siguientes: devuelve el original al Workspace.
local function prepararOriginal(informe: { string }): Model
	local f = respaldo()
	local actual = Workspace:FindFirstChild(NOMBRE_MODELO)
	local terreno = Workspace.Terrain
	local region, esquina = regionCeldas()
	if not f then
		assert(actual and actual:IsA("Model"), "[MushroomForest] No hay Workspace['Mushroom Forest']")
		local nuevo = Instance.new("Folder")
		nuevo.Name = NOMBRE_RESPALDO
		local copia = actual:Clone()
		copia.Parent = nuevo
		local tr = terreno:CopyRegion(region)
		tr.Name = "Terreno"
		tr.Parent = nuevo
		local trCamino = terreno:CopyRegion((regionCeldas(CAMINO_TERRENO_MIN, CAMINO_TERRENO_MAX)))
		trCamino.Name = "TerrenoCamino"
		trCamino.Parent = nuevo
		nuevo.Parent = ServerStorage
		table.insert(informe, "respaldo creado en ServerStorage." .. NOMBRE_RESPALDO .. " (modelo original y terreno de la zona)")
		return actual :: Model
	end
	-- Volver a partir del original
	local original = f:FindFirstChild(NOMBRE_MODELO)
	assert(original and original:IsA("Model"), "[MushroomForest] El respaldo no tiene el modelo original")
	if actual then
		actual:Destroy()
	end
	-- camino de acceso (piezas y terreno de debajo)
	local ct = carpetaCaminos()
	local accesoPrevio = ct and ct:FindFirstChild(NOMBRE_CAMINO_ACCESO)
	if accesoPrevio then
		accesoPrevio:Destroy()
	end
	local trCamino = f:FindFirstChild("TerrenoCamino")
	if trCamino and trCamino:IsA("TerrainRegion") then
		local _, esquinaCamino = regionCeldas(CAMINO_TERRENO_MIN, CAMINO_TERRENO_MAX)
		terreno:PasteRegion(trCamino, esquinaCamino, true)
	end
	local tr = f:FindFirstChild("Terreno")
	if tr and tr:IsA("TerrainRegion") then
		terreno:PasteRegion(tr, esquina, true)
	end
	-- respaldos creados antes de existir el camino de acceso: se guarda ahora su terreno (ya con la zona original)
	if not trCamino then
		local regionCamino = regionCeldas(CAMINO_TERRENO_MIN, CAMINO_TERRENO_MAX)
		local nuevo = terreno:CopyRegion(regionCamino)
		nuevo.Name = "TerrenoCamino"
		nuevo.Parent = f
		table.insert(informe, "respaldo: anadido el terreno del camino de acceso")
	end
	local copia = original:Clone()
	copia.Parent = Workspace
	table.insert(informe, "se parte del original guardado en el respaldo")
	return copia
end

function MushroomForest.restaurar(): string
	local f = respaldo()
	if not f then
		return "[MushroomForest] No hay respaldo: el mapa no se ha transformado"
	end
	local grabacion = ChangeHistoryService:TryBeginRecording("RestaurarMushroomForest")
	local informe = {}
	prepararOriginal(informe)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
	end
	return "[MushroomForest] Restaurado el modelo y el terreno originales"
end

--------------------------------------------------------------------------------
-- Puntos blancos sobre los sombreros
--------------------------------------------------------------------------------

local function perpendicular(n: Vector3): Vector3
	local eje = if math.abs(n.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	return n:Cross(eje).Unit
end

local function puntosSombrero(sombrero: BasePart): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { sombrero }
	local ancho = math.max(sombrero.Size.X, sombrero.Size.Z)
	local objetivo = math.clamp(math.floor(ancho * 1.3), 5, 34)
	local arriba = sombrero.CFrame.UpVector
	local puestos: { { p: Vector3, r: number } } = {}
	local intentos = 0
	while #puestos < objetivo and intentos < objetivo * 10 do
		intentos += 1
		local r = math.sqrt(rng:NextNumber()) * 0.9
		local a = rng:NextNumber() * 2 * PI
		local lx = math.cos(a) * r * sombrero.Size.X / 2
		local lz = math.sin(a) * r * sombrero.Size.Z / 2
		local origen = (sombrero.CFrame * CF(lx, sombrero.Size.Y * 1.5, lz)).Position
		local hit = Workspace:Raycast(origen, -arriba * sombrero.Size.Y * 3, params)
		if hit and hit.Normal:Dot(arriba) > 0.3 then
			local d = ancho * rng:NextNumber(0.07, 0.12)
			local libre = true
			for _, q in ipairs(puestos) do
				if (q.p - hit.Position).Magnitude < (q.r + d / 2) * 1.35 then
					libre = false
					break
				end
			end
			if libre then
				local grueso = math.max(0.08, d * 0.1)
				local n = hit.Normal
				local punto = parte(
					sombrero.Parent :: Instance,
					"Punto",
					V3(grueso, d, d),
					CFrame.fromMatrix(hit.Position + n * grueso * 0.2, n, perpendicular(n)),
					Enum.Material.SmoothPlastic,
					BLANCO_PUNTO,
					Enum.PartType.Cylinder
				)
				punto.CanCollide = false
				punto.CanQuery = false
				punto.CanTouch = false
				punto.CastShadow = false
				table.insert(puestos, { p = hit.Position, r = d / 2 })
			end
		end
	end
	return #puestos
end

--------------------------------------------------------------------------------
-- Setas: agrupar, plantillas y grupos nuevos
--------------------------------------------------------------------------------

type Seta = { modelo: Model, sombrero: MeshPart }

-- Agrupa sombrero + tallo + laminas (las tres MeshParts mas cercanas) en un Model con el pivote en la base del tallo
local function agruparSetas(estructura: Instance, carpeta: Folder): { Seta }
	local sombreros: { MeshPart } = {}
	local tallos: { MeshPart } = {}
	local laminas: { MeshPart } = {}
	for _, p in ipairs(estructura:GetChildren()) do
		if p:IsA("MeshPart") then
			if p.MeshId == MESH_SOMBRERO then
				table.insert(sombreros, p)
			elseif p.MeshId == MESH_TALLO then
				-- el tallo es el mas oscuro (202,191,163); las laminas (215,197,154) van bajo el sombrero
				if math.floor(p.Color.R * 255 + 0.5) <= 205 then
					table.insert(tallos, p)
				else
					table.insert(laminas, p)
				end
			end
		end
	end
	local function masCercano(lista: { MeshPart }, a: Vector3): MeshPart?
		local mejor, dMejor = nil, math.huge
		for _, p in ipairs(lista) do
			local d = V3(p.Position.X - a.X, 0, p.Position.Z - a.Z).Magnitude
			if d < dMejor then
				mejor, dMejor = p, d
			end
		end
		return mejor
	end
	local setas: { Seta } = {}
	for i, s in ipairs(sombreros) do
		local m = Instance.new("Model")
		m.Name = "Seta"
		local tallo = masCercano(tallos, s.Position)
		local lamina = masCercano(laminas, s.Position)
		for _, p in ipairs({ s, tallo, lamina } :: { MeshPart? }) do
			if p then
				p.Parent = m
				local idx = table.find(tallos, p)
				if idx then
					table.remove(tallos, idx)
				end
				idx = table.find(laminas, p)
				if idx then
					table.remove(laminas, idx)
				end
			end
		end
		-- pivote en la base del tallo (o bajo el sombrero si no lo hay)
		local base = if tallo then (tallo.CFrame * CF(0, -tallo.Size.Y / 2, 0)).Position else s.Position - V3(0, 10, 0)
		m.WorldPivot = CF(base)
		m:SetAttribute("Seta", i)
		m.Parent = carpeta
		-- colision: se camina entre las setas, no a traves de ellas; las laminas no estorban
		s.CanCollide = true
		if tallo then
			tallo.CanCollide = true
		end
		if lamina then
			lamina.CanCollide = false
		end
		table.insert(setas, { modelo = m, sombrero = s })
	end
	return setas
end

-- Clona una seta plantilla con el ancho de sombrero pedido, en el suelo de (x, z) y con un giro al azar
local function nuevaSeta(plantilla: Seta, anchoSombrero: number, x: number, z: number, padre: Instance): Seta
	local m = plantilla.modelo:Clone()
	for _, d in ipairs(m:GetChildren()) do
		if d.Name == "Punto" then
			d:Destroy()
		end
	end
	local sombrero = m:FindFirstChild(plantilla.sombrero.Name) :: MeshPart
	for _, d in ipairs(m:GetChildren()) do
		if d:IsA("MeshPart") and d.MeshId == MESH_SOMBRERO then
			sombrero = d
		end
	end
	local escala = anchoSombrero / math.max(plantilla.sombrero.Size.X, plantilla.sombrero.Size.Z)
	m:ScaleTo(m:GetScale() * escala)
	local base = CF(x, suelo(x, z) - 0.3, z) * ANG(0, rng:NextNumber() * 2 * PI, 0) * ANG(rad(rng:NextNumber(-6, 6)), 0, rad(rng:NextNumber(-6, 6)))
	m:PivotTo(base)
	m.Parent = padre
	return { modelo = m, sombrero = sombrero }
end

--------------------------------------------------------------------------------
-- Terreno: hierba y camino
--------------------------------------------------------------------------------

local function pintarTerreno(zIni: number, zFin: number, informe: { string })
	local terreno = Workspace.Terrain
	-- 1) Toda la zona a hierba (sin tocar la roca de la montana del fondo)
	local zona = Region3.new(TERRENO_MIN, TERRENO_MAX):ExpandToGrid(4)
	for _, m in ipairs({ Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Mud, Enum.Material.Sand }) do
		terreno:ReplaceMaterial(zona, 4, m, Enum.Material.Grass)
	end
	-- 2) Camino de tierra por el centro, con bordes irregulares (tramos de 4 studs)
	local mitad = MushroomForest.ANCHO_CAMINO / 2
	local tramos = 0
	local z = zFin
	while z <= zIni do
		local y = suelo(CENTRO.X, z + 2)
		local w = mitad + rng:NextNumber(-2, 2)
		local desvio = math.sin(z * 0.06) * 1.5
		local r = Region3.new(V3(CENTRO.X + desvio - w, y - 10, z), V3(CENTRO.X + desvio + w, y + 8, z + 4)):ExpandToGrid(4)
		terreno:ReplaceMaterial(r, 4, Enum.Material.Grass, Enum.Material.Ground)
		z += 4
		tramos += 1
	end
	table.insert(informe, string.format("terreno: zona a Grass y camino de tierra de %d studs de ancho (%d tramos)", MushroomForest.ANCHO_CAMINO, tramos))
end

--------------------------------------------------------------------------------
-- Trono de Seta
--------------------------------------------------------------------------------

-- (2026-12-11) Trono de Seta v2. Coordenadas locales de B: -Z es el frente (mira a la entrada), +Z la espalda.
--   * Plataforma de tres escalones de piedra con moldura y manchas de musgo; alfombra roja con ribete dorado que sube
--     del camino al asiento peldano a peldano (con sus contrahuellas).
--   * Tallo gigante con raices que se abren sobre la plataforma, setas repisa en el tronco y el "anillo" (faldon de la
--     amanita) bajo el dosel; sombrero gigante con laminas radiales debajo.
--   * Trono tallado: pedestal con frente redondeado y zocalo dorado, cojin (Seat) con puntos, respaldo alto en arco con
--     moldura dorada y cojin capitone, remate con una setita y corona dorada, reposabrazos tallados con voluta y una
--     seta como apoyo.
--   * Ambiente: luz calida bajo el dosel, esporas doradas flotando y dos farolillos-seta al pie de la escalera.
--   * Corona de setitas y plantas alrededor, dejando libre la subida por delante.
local ORO = Color3.fromRGB(232, 186, 84)
local CREMA = Color3.fromRGB(238, 228, 204)
local CREMA_OSCURA = Color3.fromRGB(200, 184, 150)
local TALLO_OSCURO = Color3.fromRGB(176, 164, 136)
local ROJO_ALFOMBRA = Color3.fromRGB(170, 32, 44)
local LUZ_CALIDA = Color3.fromRGB(255, 214, 150)
type TramoAlfombra = { huella: boolean, y: number, z: number?, alto: number?, z0: number?, z1: number? }

local function construirTrono(padre: Instance, x: number, z: number, plantilla: Seta, plantas: { BasePart }): Model
	local trono = Instance.new("Model")
	trono.Name = "TronoDeSeta"
	trono.Parent = padre
	local g = suelo(x, z)
	-- B: mira hacia la entrada (+Z del mundo); en coordenadas locales -Z es el frente y +Z la espalda
	local B = CFrame.lookAt(V3(x, g, z), V3(x, g, z + 1))

	local function P(nombre: string, tam: Vector3, local_: CFrame, material: Enum.Material, color: Color3, forma: Enum.PartType?, colision: boolean?): Part
		local p = parte(trono, nombre, tam, B * local_, material, color, forma)
		if colision == false then
			p.CanCollide = false
			p.CanQuery = false
		end
		return p
	end
	local function cilV(nombre: string, alto: number, radio: number, local_: CFrame, material: Enum.Material, color: Color3, colision: boolean?): Part
		local p = cilindroVertical(trono, nombre, alto, radio, B * local_, material, color)
		if colision == false then
			p.CanCollide = false
			p.CanQuery = false
		end
		return p
	end
	-- Disco blanco plano (puntos de cojines): eje del cilindro a lo largo de `normal` ("Y" = horizontal, "Z" = de frente)
	local function punto(nombre: string, d: number, local_: CFrame, normal: string)
		local giro = if normal == "Y" then ANG(0, 0, PI / 2) else ANG(0, PI / 2, 0)
		P(nombre, V3(0.12, d, d), local_ * giro, Enum.Material.SmoothPlastic, BLANCO_PUNTO, Enum.PartType.Cylinder, false)
	end
	-- Sombrero de la misma malla que las setas, con el ancho pedido (recibe puntos blancos en el paso final)
	local function sombrero(nombre: string, ancho: number, cf: CFrame): MeshPart
		local s = plantilla.sombrero:Clone()
		s.Name = nombre
		local f = ancho / math.max(plantilla.sombrero.Size.X, plantilla.sombrero.Size.Z)
		s.Size = plantilla.sombrero.Size * f
		s.CFrame = cf
		s.CanCollide = true
		s.Parent = trono
		return s
	end

	------------------------------------------------------------------------
	-- Plataforma
	------------------------------------------------------------------------
	local alturas = { 1.4, 2.8, 4.2 }
	local radios = { 22, 17.5, 13 }
	local FRENTE = -PI / 2 -- angulo (cos a, sin a) que apunta al frente (-Z local)
	for i = 1, 3 do
		local top = alturas[i]
		local grueso = if i == 1 then top + 7 else 1.4
		cilV("Escalon" .. i, grueso, radios[i], CF(0, top - grueso / 2, 0), Enum.Material.Slate, if i % 2 == 1 then PIEDRA_MUSGO else PIEDRA_MUSGO_CLARA)
		-- moldura: canto algo mas oscuro y saliente bajo la huella
		cilV("Moldura" .. i, 0.4, radios[i] + 0.25, CF(0, top - 0.55, 0), Enum.Material.Slate, Color3.fromRGB(96, 104, 90))
		-- manchas de musgo por el borde (nunca sobre la alfombra)
		for _ = 1, 6 + i do
			local a = rng:NextNumber() * 2 * PI
			local delta = math.abs(math.atan2(math.sin(a - FRENTE), math.cos(a - FRENTE)))
			if delta > rad(28) then
				local r = radios[i] - rng:NextNumber(0.6, 2.2)
				P("Musgo", V3(rng:NextNumber(2, 4.5), 0.3, rng:NextNumber(1.5, 3)), CF(math.cos(a) * r, top + 0.02, math.sin(a) * r) * ANG(0, -a, 0), Enum.Material.Grass, MUSGO, Enum.PartType.Ball, false)
			end
		end
	end
	local yA = alturas[3]

	-- Alfombra roja con ribete dorado, de la hierba al asiento (huellas y contrahuellas)
	local ANCHO_ALF = 7
	-- (las contrahuellas van por delante de la moldura de cada escalon, que sobresale 0.25)
	local tramosAlfombra: { TramoAlfombra } = {
		{ huella = false, y = -0.05, z = -22.33, alto = 2.9 }, -- contrahuella desde el suelo
		{ huella = true, y = 1.46, z0 = -22.33, z1 = -17.5 },
		{ huella = false, y = 2.1, z = -17.83, alto = 1.4 },
		{ huella = true, y = 2.86, z0 = -17.83, z1 = -13 },
		{ huella = false, y = 3.5, z = -13.33, alto = 1.4 },
		{ huella = true, y = 4.26, z0 = -13.33, z1 = -6.4 },
	}
	for _, t in ipairs(tramosAlfombra) do
		if t.huella then
			local largo = (t.z1 :: number) - (t.z0 :: number)
			local zc = ((t.z0 :: number) + (t.z1 :: number)) / 2
			P("Alfombra", V3(ANCHO_ALF, 0.12, largo), CF(0, t.y, zc), Enum.Material.Fabric, ROJO_ALFOMBRA, nil, false)
			for _, s in ipairs({ -1, 1 }) do
				P("RibeteAlfombra", V3(0.35, 0.16, largo), CF(s * (ANCHO_ALF / 2 + 0.1), t.y + 0.02, zc), Enum.Material.Foil, ORO, nil, false)
			end
		else
			P("Alfombra", V3(ANCHO_ALF, t.alto :: number, 0.12), CF(0, t.y, t.z :: number), Enum.Material.Fabric, ROJO_ALFOMBRA, nil, false)
			for _, s in ipairs({ -1, 1 }) do
				P("RibeteAlfombra", V3(0.35, t.alto :: number, 0.16), CF(s * (ANCHO_ALF / 2 + 0.1), t.y, (t.z :: number) - 0.02), Enum.Material.Foil, ORO, nil, false)
			end
		end
	end

	------------------------------------------------------------------------
	-- Tallo, raices, setas repisa, anillo y dosel
	------------------------------------------------------------------------
	local plantillaTallo
	for _, d in ipairs(plantilla.modelo:GetChildren()) do
		if d:IsA("MeshPart") and d.MeshId == MESH_TALLO and math.floor(d.Color.R * 255 + 0.5) <= 205 then
			plantillaTallo = d
		end
	end
	local altoTallo = 36
	local zTallo = 8.5 -- el tallo es un prisma: su arista delantera queda detras del respaldo tallado
	local topeTallo = yA - 1 + altoTallo
	if plantillaTallo then
		local t = plantillaTallo:Clone()
		t.Name = "TalloTrono"
		t.Size = V3(12, altoTallo, 12)
		t.CFrame = B * CF(0, yA - 1 + altoTallo / 2, zTallo)
		t.CanCollide = true
		t.Parent = trono
	end
	-- Raices: se abren del pie del tallo hacia los lados y la espalda (nunca hacia el asiento)
	for _, grados in ipairs({ 82, 116, 150, 180, 210, 244, 278 }) do
		local largo = rng:NextNumber(6, 8.5)
		P(
			"Raiz",
			V3(rng:NextNumber(1.6, 2.4), 1.6, largo),
			CF(0, yA + 0.6, zTallo) * ANG(0, rad(grados), 0) * CF(0, 0, -(5.2 + largo / 2)) * ANG(rad(-9), 0, 0),
			Enum.Material.SmoothPlastic,
			TALLO_OSCURO
		)
	end
	-- Setas repisa (hongos de estante) en el tronco: medios discos crema con canto dorado
	for k, datos in ipairs({ { a = 120, y = 9, r = 2.6 }, { a = 155, y = 13.5, r = 2 }, { a = 230, y = 11, r = 2.8 }, { a = 205, y = 17, r = 1.8 }, { a = 300, y = 7.5, r = 2.2 } }) do
		local cf = CF(0, yA + datos.y, zTallo) * ANG(0, rad(datos.a), 0) * CF(0, 0, -5.6)
		P("SetaRepisa" .. k, V3(datos.r * 2.2, 0.7, datos.r * 1.6), cf, Enum.Material.SmoothPlastic, CREMA, Enum.PartType.Ball)
		P("SetaRepisaCanto" .. k, V3(datos.r * 2.25, 0.35, datos.r * 1.65), cf * CF(0, -0.15, 0), Enum.Material.SmoothPlastic, CREMA_OSCURA, Enum.PartType.Ball, false)
	end
	-- Anillo (faldon de la amanita) colgando del tallo bajo el dosel
	local yAnillo = topeTallo - 10
	cilV("Anillo", 0.8, 7.4, CF(0, yAnillo, zTallo), Enum.Material.SmoothPlastic, CREMA)
	for k = 0, 13 do
		local a = k * 2 * PI / 14
		P("Faldon", V3(3.2, 3.4, 0.25), CF(0, yAnillo - 1.5, zTallo) * ANG(0, a, 0) * CF(0, 0, -7.2) * ANG(rad(16), 0, 0), Enum.Material.SmoothPlastic, if k % 2 == 0 then CREMA else CREMA_OSCURA, nil, false)
	end
	-- Dosel: sombrero gigante algo inclinado hacia el frente, con laminas radiales debajo
	local marcoDosel = B * CF(0, topeTallo - 2.6, zTallo - 2) * ANG(rad(-6), 0, 0)
	local dosel = plantilla.sombrero:Clone()
	dosel.Name = "SombreroTrono"
	dosel.Size = V3(48, 16.5, 46)
	dosel.CFrame = marcoDosel
	dosel.CanCollide = true
	dosel.Parent = trono
	local bajoDosel = marcoDosel * CF(0, -dosel.Size.Y / 2 + 0.2, 0)
	local laminas = cilindroVertical(trono, "LaminasDosel", 0.5, 19.5, bajoDosel, Enum.Material.SmoothPlastic, CREMA)
	laminas.CanCollide = false
	for k = 0, 31 do
		local a = k * 2 * PI / 32
		local lamina = parte(trono, "Lamina", V3(0.2, 0.25, 12.5), bajoDosel * ANG(0, a, 0) * CF(0, -0.32, -(7 + 6.25)), Enum.Material.SmoothPlastic, CREMA_OSCURA)
		lamina.CanCollide = false
		lamina.CanQuery = false
	end

	------------------------------------------------------------------------
	-- Trono tallado
	------------------------------------------------------------------------
	P("ZocaloTrono", V3(14.6, 0.4, 9.6), CF(0, yA + 0.2, -1.5), Enum.Material.Foil, ORO)
	P("PedestalAsiento", V3(14, 3, 9), CF(0, yA + 1.5, -1.5), Enum.Material.SmoothPlastic, COLOR_TALLO)
	P("FrenteRedondo", V3(14, 3, 3), CF(0, yA + 1.5, -6), Enum.Material.SmoothPlastic, COLOR_TALLO, Enum.PartType.Cylinder)
	local asiento = Instance.new("Seat")
	asiento.Name = "AsientoTrono"
	asiento.Anchored = true
	asiento.Size = V3(12.6, 1, 8)
	asiento.CFrame = B * CF(0, yA + 3.5, -1.6)
	asiento.Material = Enum.Material.Fabric
	asiento.Color = ROJO_SOMBRERO
	asiento.TopSurface = Enum.SurfaceType.Smooth
	asiento.BottomSurface = Enum.SurfaceType.Smooth
	asiento.Parent = trono
	P("CordonAsiento", V3(12.8, 0.45, 0.45), CF(0, yA + 3.05, -5.62), Enum.Material.Foil, ORO, Enum.PartType.Cylinder, false)
	for _, p in ipairs({ V3(-3.6, 0, -3.2), V3(2.4, 0, -4.1), V3(-0.6, 0, 0.2), V3(4.1, 0, -0.4), V3(-4.4, 0, 1.4) }) do
		punto("PuntoCojin", rng:NextNumber(1.1, 1.6), CF(p.X, yA + 4.02, -1.6 + p.Z), "Y")
	end

	-- Respaldo alto en arco con moldura dorada y cojin capitone
	P("Respaldo", V3(14, 16, 2), CF(0, yA + 11, 3), Enum.Material.SmoothPlastic, COLOR_TALLO)
	P("ArcoRespaldo", V3(2, 14, 14), CF(0, yA + 19, 3) * ANG(0, PI / 2, 0), Enum.Material.SmoothPlastic, COLOR_TALLO, Enum.PartType.Cylinder)
	for _, s in ipairs({ -1, 1 }) do
		P("MolduraRespaldo", V3(0.6, 16, 0.5), CF(s * 6.75, yA + 11, 1.95), Enum.Material.Foil, ORO, nil, false)
	end
	for k = 0, 8 do
		local ang = k * PI / 8
		P("MolduraArco", V3(0.6, 2.75, 0.5), CF(math.cos(ang) * 6.75, yA + 19 + math.sin(ang) * 6.75, 1.95) * ANG(0, 0, ang), Enum.Material.Foil, ORO, nil, false)
	end
	P("CojinRespaldo", V3(11, 14, 0.8), CF(0, yA + 10.5, 1.6), Enum.Material.Fabric, ROJO_SOMBRERO)
	P("CojinArco", V3(0.8, 11, 11), CF(0, yA + 17.5, 1.6) * ANG(0, PI / 2, 0), Enum.Material.Fabric, ROJO_SOMBRERO, Enum.PartType.Cylinder)
	-- capitone: botones blancos (los puntos de la amanita) en rejilla al tresbolillo
	for fila = 0, 3 do
		for col = 0, 2 do
			local bx = (col - 1) * 3.3 + (if fila % 2 == 1 then 1.65 else 0)
			if math.abs(bx) < 5 then
				punto("BotonCojin", if (fila + col) % 2 == 0 then 1.3 else 0.9, CF(bx, yA + 6 + fila * 3.4, 1.18), "Z")
			end
		end
	end
	punto("BotonCojin", 1.5, CF(0, yA + 20, 1.18), "Z")
	-- Remate: corona dorada y una setita con puntos en lo alto del arco
	cilV("CoronaRemate", 0.6, 1.5, CF(0, yA + 26.2, 3), Enum.Material.Foil, ORO)
	for k = 0, 4 do
		local a = k * 2 * PI / 5
		P("PuntaCorona", V3(0.5, 1.1, 0.5), CF(math.cos(a) * 1.3, yA + 27, 3 + math.sin(a) * 1.3), Enum.Material.Foil, ORO)
	end
	cilV("TalloRemate", 2.6, 0.7, CF(0, yA + 27.6, 3), Enum.Material.SmoothPlastic, COLOR_TALLO)
	sombrero("SombreroRemate", 5.5, B * CF(0, yA + 29.6, 3))

	-- Reposabrazos tallados: panel, tablero, voluta delantera y una seta como apoyo de la mano
	for _, s in ipairs({ -1, 1 }) do
		local xb = s * 7.8
		P("PanelBrazo", V3(1.6, 3.6, 8.5), CF(xb, yA + 4.8, -1.3), Enum.Material.SmoothPlastic, COLOR_TALLO)
		P("TableroBrazo", V3(2.2, 0.8, 9.2), CF(xb, yA + 6.9, -1.3), Enum.Material.SmoothPlastic, TALLO_OSCURO)
		P("VolutaBrazo", V3(2.3, 2.3, 2.3), CF(xb, yA + 6.4, -5.9), Enum.Material.SmoothPlastic, COLOR_TALLO, Enum.PartType.Cylinder)
		P("RibeteBrazo", V3(2.4, 0.2, 0.3), CF(xb, yA + 7.32, 3.2), Enum.Material.Foil, ORO, nil, false)
		sombrero("ApoyoBrazo", 3.6, B * CF(xb, yA + 7.75, -5.9) * ANG(0, rng:NextNumber() * 2 * PI, 0))
	end

	------------------------------------------------------------------------
	-- Ambiente: luz bajo el dosel, esporas y farolillos al pie de la escalera
	------------------------------------------------------------------------
	local ancla = P("LuzDosel", V3(1, 1, 1), CF(0, yA + 15, -2), Enum.Material.SmoothPlastic, LUZ_CALIDA, nil, false)
	ancla.Transparency = 1
	local luz = Instance.new("PointLight")
	luz.Color = LUZ_CALIDA
	luz.Brightness = 1.3
	luz.Range = 24
	luz.Shadows = false
	luz.Parent = ancla
	local zonaEsporas = P("Esporas", V3(34, 8, 34), CF(0, yA + 15, 2), Enum.Material.SmoothPlastic, LUZ_CALIDA, nil, false)
	zonaEsporas.Transparency = 1
	local esporas = Instance.new("ParticleEmitter")
	esporas.Name = "EsporasDoradas"
	esporas.Shape = Enum.ParticleEmitterShape.Box
	esporas.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	esporas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	esporas.Rate = 8
	esporas.Lifetime = NumberRange.new(5, 8)
	esporas.Speed = NumberRange.new(0.2, 0.6)
	esporas.SpreadAngle = Vector2.new(180, 180)
	esporas.Acceleration = V3(0, 0.15, 0)
	esporas.RotSpeed = NumberRange.new(-30, 30)
	esporas.LightEmission = 1
	esporas.LightInfluence = 0
	esporas.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), ORO)
	esporas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.22), NumberSequenceKeypoint.new(1, 0) })
	esporas.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	esporas.Parent = zonaEsporas
	for _, s in ipairs({ -1, 1 }) do
		local pw = (B * CF(s * 6.8, 0, -24.6)).Position
		local base = CF(pw.X, suelo(pw.X, pw.Z) - 0.3, pw.Z) * B.Rotation
		local t = cilindroVertical(trono, "TalloFarolillo", 5.4, 0.45, base * CF(0, 2.7, 0), Enum.Material.SmoothPlastic, COLOR_TALLO)
		t.CanCollide = true
		sombrero("SombreroFarolillo", 4.2, base * CF(0, 5.9, 0) * ANG(0, rng:NextNumber() * 2 * PI, 0))
		local brillo = cilindroVertical(trono, "BrilloFarolillo", 0.2, 1.6, base * CF(0, 5.15, 0), Enum.Material.Neon, LUZ_CALIDA)
		brillo.CanCollide = false
		brillo.CanQuery = false
		local l = Instance.new("PointLight")
		l.Color = LUZ_CALIDA
		l.Brightness = 1.6
		l.Range = 14
		l.Shadows = false
		l.Parent = brillo
	end

	------------------------------------------------------------------------
	-- Corona de setitas y plantas (deja libre la subida: +-63 grados alrededor del frente)
	------------------------------------------------------------------------
	for k = 0, 10 do
		local a = FRENTE + rad(63) + k * (2 * PI - rad(126)) / 10
		local r = radios[1] + rng:NextNumber(1.5, 4)
		local p = B * CF(math.cos(a) * r, 0, math.sin(a) * r)
		nuevaSeta(plantilla, rng:NextNumber(3.5, 7.5), p.X, p.Z, trono)
		if #plantas > 0 and k % 2 == 0 then
			local planta = plantas[rng:NextInteger(1, #plantas)]:Clone()
			local q = B * CF(math.cos(a + 0.12) * (r + 2.5), 0, math.sin(a + 0.12) * (r + 2.5))
			planta.CFrame = CF(q.X, suelo(q.X, q.Z) + planta.Size.Y * 0.35, q.Z) * ANG(0, rng:NextNumber() * 2 * PI, 0)
			planta.Parent = trono
		end
	end
	return trono
end

--------------------------------------------------------------------------------
-- (2026-12-10) Asentar en el terreno: nada flota
--------------------------------------------------------------------------------
-- Muchas plantas y setas del obby estaban apoyadas en su malla de suelo (una loma de hasta 4.8 studs que ya no
-- existe), asi que quedaban en el aire. Se busca la esquina mas baja del objeto (sin contar los puntos blancos) y
-- se baja hasta el terreno mas bajo entre esa esquina y su pivote, hundido `hundir` studs (raices en la tierra).
-- Solo baja: lo que ya esta apoyado o enterrado no se toca.
local function asentar(inst: Instance, hundir: number): boolean
	local piezas: { Instance } = if inst:IsA("BasePart") then { inst } else inst:GetDescendants()
	local minY, bx, bz = math.huge, 0, 0
	for _, p in ipairs(piezas) do
		if p:IsA("BasePart") and p.Name ~= "Punto" then
			local c, s = p.CFrame, p.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local q = (c * CF(sx * s.X, sy * s.Y, sz * s.Z)).Position
						if q.Y < minY then
							minY, bx, bz = q.Y, q.X, q.Z
						end
					end
				end
			end
		end
	end
	if minY == math.huge then
		return false
	end
	local pivote = pivoteSuelo(inst)
	local g = math.min(suelo(bx, bz, minY), suelo(pivote.X, pivote.Z, minY))
	local objetivo = g - hundir
	if minY - objetivo > 0.05 then
		trasladar(inst, V3(0, objetivo - minY, 0))
		return true
	end
	return false
end

--------------------------------------------------------------------------------
-- (2026-12-10) Camino de acceso desde el camino de tierra del mundo hasta la entrada sur
--------------------------------------------------------------------------------

-- Punto mas cercano a `destino` de los caminos de tierra del mundo (BaseCaminoTierra / BaseCamino), en el plano
local function puntoCaminoMundo(destino: Vector3): Vector3?
	local ct = carpetaCaminos()
	local caminos = ct and ct.Parent
	if not caminos then
		return nil
	end
	-- ¿la recta p -> destino cruza agua? (el rio queda al oeste del bosque)
	local function cruzaAgua(p: Vector3): boolean
		local delta = V3(destino.X - p.X, 0, destino.Z - p.Z)
		local n = math.ceil(delta.Magnitude / 4)
		for i = 0, n do
			local q = p + delta * (i / n)
			local r = Workspace:Raycast(V3(q.X, 400, q.Z), V3(0, -800, 0), paramsTerreno)
			if r and r.Material == Enum.Material.Water then
				return true
			end
		end
		return false
	end
	local mejor: Vector3? = nil
	local dMejor = math.huge
	for _, d in ipairs(caminos:GetDescendants()) do
		if d:IsA("BasePart") and (d.Name == "BaseCaminoTierra" or d.Name == "BaseCamino") then
			if d.Parent and d.Parent.Name == NOMBRE_CAMINO_ACCESO then
				continue -- no conectar el acceso consigo mismo
			end
			local largo = math.max(d.Size.X, d.Size.Z)
			local eje = if d.Size.Z >= d.Size.X then d.CFrame.LookVector else d.CFrame.RightVector
			local a = d.Position - eje * largo / 2
			local b = d.Position + eje * largo / 2
			local ab = V3(b.X - a.X, 0, b.Z - a.Z)
			local t = math.clamp(V3(destino.X - a.X, 0, destino.Z - a.Z):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
			local p = a + (b - a) * t
			local dist = V3(p.X - destino.X, 0, p.Z - destino.Z).Magnitude
			if dist < dMejor and not cruzaAgua(V3(p.X, 0, p.Z)) then
				mejor, dMejor = V3(p.X, 0, p.Z), dist
			end
		end
	end
	return mejor
end

-- Tramo recto con el mismo aspecto que los caminos del mundo (base de tierra, rodadas, bordes de hierba y piedras),
-- apoyado en el terreno en sus dos extremos
local function tramoCamino(padre: Instance, a: Vector3, b: Vector3, ancho: number)
	local plano = V3(b.X - a.X, 0, b.Z - a.Z)
	local largo = plano.Magnitude
	if largo < 0.1 then
		return
	end
	local ya, yb = suelo(a.X, a.Z), suelo(b.X, b.Z)
	local pa, pb = V3(a.X, ya - 0.07, a.Z), V3(b.X, yb - 0.07, b.Z)
	local cf = CFrame.lookAt((pa + pb) / 2, pb)
	local largo3 = (pb - pa).Magnitude + 0.6 -- solape entre tramos
	local function trozo(nombre: string, tam: Vector3, local_: CFrame, material: Enum.Material, color: Color3, colision: boolean)
		local p = parte(padre, nombre, tam, cf * local_, material, color)
		p.CanCollide = colision
		if not colision then
			p.CanQuery = false
		end
		return p
	end
	trozo("BaseCaminoTierra", V3(ancho, 0.3, largo3), CFrame.identity, Enum.Material.Ground, Color3.fromRGB(132, 108, 78), true)
	for _, s in ipairs({ -1, 1 }) do
		trozo("Rodada", V3(0.9, 0.3, largo3), CF(s * ancho * 0.22, 0.03, 0), Enum.Material.Ground, Color3.fromRGB(104, 84, 60), true)
		trozo("BordeHierba", V3(0.8, 0.3, largo3), CF(s * (ancho * 0.5 + 0.1), 0.02, 0), Enum.Material.Grass, Color3.fromRGB(86, 120, 60), false)
	end
	local dir = plano.Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local t = rng:NextNumber(1, 4)
	while t < largo do
		if rng:NextNumber() < 0.55 then
			local q = a + dir * t + lado * rng:NextNumber(-ancho * 0.45, ancho * 0.45)
			local s = rng:NextNumber(0.35, 0.9)
			local piedra = parte(padre, "PiedraCamino", V3(s, s * 0.45, s * rng:NextNumber(0.8, 1.2)), CF(q.X, suelo(q.X, q.Z) + 0.12, q.Z) * ANG(0, rng:NextNumber(0, PI), 0), Enum.Material.Slate, Color3.fromRGB(120, 116, 110))
			piedra.CanCollide = false
		end
		t += rng:NextNumber(3, 6)
	end
	-- tierra bajo el camino: sin briznas de hierba atravesando las piezas
	local terreno = Workspace.Terrain
	local paso = 4
	local n = math.max(1, math.ceil(largo / paso))
	for i = 0, n do
		local q = a + dir * (largo * i / n)
		local y = suelo(q.X, q.Z)
		local r = Region3.new(V3(q.X - ancho / 2 - 1, y - 6, q.Z - ancho / 2 - 1), V3(q.X + ancho / 2 + 1, y + 4, q.Z + ancho / 2 + 1)):ExpandToGrid(4)
		terreno:ReplaceMaterial(r, 4, Enum.Material.Grass, Enum.Material.Ground)
		terreno:ReplaceMaterial(r, 4, Enum.Material.LeafyGrass, Enum.Material.Ground)
	end
end

-- Curva (Bezier cuadratica) desde el camino del mundo hasta un punto al sur de la entrada, que llega alineada con el
-- eje del bosque, y tramo recto final hasta la entrada.
local function caminoAcceso(entrada: Vector3, informe: { string })
	local ct = carpetaCaminos()
	local origen = puntoCaminoMundo(entrada)
	if not ct or not origen then
		table.insert(informe, "AVISO: no hay caminos de tierra en MapaMedieval.Caminos: sin camino de acceso")
		return
	end
	local f = Instance.new("Folder")
	f.Name = NOMBRE_CAMINO_ACCESO
	f.Parent = ct
	local recto = 40 -- tramo final recto, alineado con el camino del bosque
	local p1 = V3(entrada.X, 0, entrada.Z + recto)
	local control = V3(entrada.X, 0, entrada.Z + recto + (origen - p1).Magnitude * 0.55)
	local puntos: { Vector3 } = {}
	local tramos = math.max(4, math.ceil((origen - p1).Magnitude / 12))
	for i = 0, tramos do
		local t = i / tramos
		local u = 1 - t
		table.insert(puntos, origen * u * u + control * 2 * u * t + p1 * t * t)
	end
	table.insert(puntos, V3(entrada.X, 0, entrada.Z + recto / 2))
	table.insert(puntos, V3(entrada.X, 0, entrada.Z))
	local largo = 0
	for i = 1, #puntos - 1 do
		tramoCamino(f, puntos[i], puntos[i + 1], MushroomForest.ANCHO_ACCESO)
		largo += (puntos[i + 1] - puntos[i]).Magnitude
	end
	table.insert(informe, string.format("camino de acceso: %.0f studs desde el camino del mundo en (%.0f, %.0f) hasta la entrada (%.0f, %.0f)", largo, origen.X, origen.Z, entrada.X, entrada.Z))
end

--------------------------------------------------------------------------------
-- Aplicar
--------------------------------------------------------------------------------

function MushroomForest.aplicar(): string
	local informe: { string } = {}
	local grabacion = ChangeHistoryService:TryBeginRecording("MushroomForest")
	rng = Random.new(20261210)
	local t0 = os.clock()
	local ok, err = pcall(function()
		local mapa = prepararOriginal(informe)
		local estructura = mapa:FindFirstChild("ObbyStructure")
		assert(estructura, "[MushroomForest] Falta ObbyStructure")

		-- Suelo original (losa Base inclinada): altura relativa de cada elemento
		local base = mapa:FindFirstChild("Base")
		local paramsBase = RaycastParams.new()
		paramsBase.FilterType = Enum.RaycastFilterType.Include
		paramsBase.FilterDescendantsInstances = if base then { base } else {}
		local function sueloOriginal(p: Vector3): number
			if base then
				local r = Workspace:Raycast(V3(p.X, p.Y + 200, p.Z), V3(0, -400, 0), paramsBase)
				if r then
					return r.Position.Y
				end
			end
			return suelo(p.X, p.Z, p.Y)
		end

		-- 1) Limpieza
		local killbricks = 0
		local kb = mapa:FindFirstChild("KillBricks")
		if kb then
			for _, d in ipairs(kb:GetDescendants()) do
				if d:IsA("BasePart") then
					killbricks += 1
				end
			end
			kb:Destroy()
		end
		-- cualquier otro script de dano por contacto que quedara dentro del mapa
		for _, d in ipairs(mapa:GetDescendants()) do
			if d:IsA("BaseScript") then
				d:Destroy()
			end
		end
		local ojos = 0
		local te = mapa:FindFirstChild("TexturedEyes")
		if te then
			ojos = #te:GetChildren()
			te:Destroy()
		end
		-- texturas de ojos sueltas en los sombreros (por si las hubiera)
		for _, d in ipairs(mapa:GetDescendants()) do
			if (d:IsA("Texture") or d:IsA("Decal")) and d.Parent and d.Parent:IsA("MeshPart") and (d.Parent :: MeshPart).MeshId == MESH_SOMBRERO then
				d:Destroy()
				ojos += 1
			end
		end
		local losas = 0
		for _, p in ipairs(estructura:GetChildren()) do
			if p:IsA("Part") and p.Shape == Enum.PartType.Block and p.Size.Y < 0.2 and p.Color.R > 0.95 then
				p:Destroy() -- losas blancas del tablero del obby (el camino pasa a ser de tierra)
				losas += 1
			end
		end
		table.insert(informe, string.format("limpieza: %d killbricks, %d ojos y %d losas del tablero eliminados", killbricks, ojos, losas))

		-- 2) Agrupar: setas, cartel y plantas
		local carpetaSetas = Instance.new("Folder")
		carpetaSetas.Name = "Setas"
		carpetaSetas.Parent = mapa
		local setas = agruparSetas(estructura, carpetaSetas)
		local cartel = Instance.new("Model")
		cartel.Name = "Cartel"
		local plantas: { BasePart } = {}
		local colorHierba = Workspace.Terrain:GetMaterialColor(Enum.Material.Grass)
		local sueloObby = 0
		for _, p in ipairs(estructura:GetChildren()) do
			if p:IsA("Part") and p.Shape == Enum.PartType.Block then
				p.Parent = cartel -- los dos tablones de madera del cartel
			elseif p:IsA("BasePart") and (p.Size.X > 40 or p.Size.Z > 40) then
				-- malla de suelo del obby (loma verde palida de 80 x 80): la sustituye la hierba del terreno
				p:Destroy()
				sueloObby += 1
			elseif p:IsA("BasePart") then
				p.CanCollide = false
				-- matas de hierba planas: con el color de la hierba del terreno para que no se vean manchas palidas
				if p.Size.Y < 3 and (p.Material == Enum.Material.Grass or p.Material == Enum.Material.LeafyGrass) then
					p.Color = colorHierba
				end
				table.insert(plantas, p)
			end
		end
		if sueloObby > 0 then
			table.insert(informe, string.format("suelo del obby: %d malla(s) de 80 x 80 sustituidas por hierba de terreno", sueloObby))
		end
		-- (2026-12-10) el cartel del final del obby se quita
		if #cartel:GetChildren() > 0 then
			table.insert(informe, string.format("cartel del obby eliminado (%d piezas)", #cartel:GetChildren()))
		end
		cartel:Destroy()
		local carpetaPlantas = Instance.new("Folder")
		carpetaPlantas.Name = "Plantas"
		carpetaPlantas.Parent = mapa
		for _, p in ipairs(plantas) do
			p.Parent = carpetaPlantas
		end
		estructura:Destroy()

		-- 3) Expandir: separar del camino (X), alargar el recorrido (Z) y asentar en el terreno
		local zMin, zMax = math.huge, -math.huge
		local function expandir(inst: Instance)
			local p = pivoteSuelo(inst)
			local g0 = sueloOriginal(p)
			local nx = CENTRO.X + (p.X - CENTRO.X) * MushroomForest.ESCALA_X
			local nz = CENTRO.Z + (p.Z - CENTRO.Z) * MushroomForest.ESCALA_Z
			local g1 = suelo(nx, nz, g0)
			trasladar(inst, V3(nx - p.X, g1 - g0, nz - p.Z))
			zMin = math.min(zMin, nz)
			zMax = math.max(zMax, nz)
		end
		for _, s in ipairs(setas) do
			s.modelo:ScaleTo(s.modelo:GetScale() * MushroomForest.ESCALA_SETA)
			expandir(s.modelo)
		end
		for _, p in ipairs(plantas) do
			expandir(p)
		end
		if base then
			base:Destroy()
		end
		table.insert(informe, string.format("expansion: %d setas (x%.2f) separadas x%.2f del camino y recorrido x%.2f", #setas, MushroomForest.ESCALA_SETA, MushroomForest.ESCALA_X, MushroomForest.ESCALA_Z))

		-- Recorrido: entrada al sur (z mayor, parte baja) y Trono al norte (z menor, parte alta)
		local zEntrada = math.floor(zMax + 6)
		local zTrono = zMin - 18
		local radioPlataforma = 22
		local zFinCamino = zTrono + radioPlataforma - 4

		-- 4) Terreno: hierba y camino (antes de colocar setas nuevas: se asientan sobre el terreno final)
		pintarTerreno(zEntrada, zFinCamino, informe)
		-- camino de acceso desde el camino de tierra del mundo hasta la entrada sur
		caminoAcceso(V3(CENTRO.X, 0, zEntrada), informe)

		-- Plantilla para setas nuevas: la de sombrero mas pequeno (proporciones mas "setita")
		local plantilla = setas[1]
		for _, s in ipairs(setas) do
			if s.sombrero.Size.X < plantilla.sombrero.Size.X then
				plantilla = s
			end
		end

		-- 5) Rellenar los bordes del camino donde no hay setas cerca
		local tallosOcupados: { Vector3 } = {}
		for _, s in ipairs(setas) do
			table.insert(tallosOcupados, s.modelo:GetPivot().Position)
		end
		local function libre(x: number, z: number, radio: number): boolean
			for _, q in ipairs(tallosOcupados) do
				if V3(q.X - x, 0, q.Z - z).Magnitude < radio then
					return false
				end
			end
			return V3(x - CENTRO.X, 0, z - zTrono).Magnitude > radioPlataforma + 8
		end
		local carpetaRelleno = Instance.new("Folder")
		carpetaRelleno.Name = "SetasBordeCamino"
		carpetaRelleno.Parent = mapa
		local nuevas: { Seta } = {}
		local grupos = 0
		local borde = MushroomForest.ANCHO_CAMINO / 2
		for _, lado in ipairs({ -1, 1 }) do
			local z = zEntrada - 4
			while z > zFinCamino - 2 do
				local xBase = CENTRO.X + lado * (borde + 3 + rng:NextNumber(0, 4))
				if libre(xBase + lado * 3, z, 10) then
					grupos += 1
					local cuantas = rng:NextInteger(2, 4)
					for k = 1, cuantas do
						-- la mas grande al fondo, las pequenas hacia el camino (guian la vista)
						local ancho = if k == 1 then rng:NextNumber(7, 11) else rng:NextNumber(2.6, 6)
						local fuera = if k == 1 then ancho * 0.55 + 2 else rng:NextNumber(0, 2.5)
						local x = xBase + lado * (fuera + ancho * 0.35)
						local zz = z + rng:NextNumber(-3, 3)
						local s = nuevaSeta(plantilla, ancho, x, zz, carpetaRelleno)
						table.insert(nuevas, s)
						table.insert(tallosOcupados, V3(x, 0, zz))
					end
					if #plantas > 0 then
						for _ = 1, rng:NextInteger(1, 2) do
							local planta = plantas[rng:NextInteger(1, #plantas)]:Clone()
							local x = xBase + lado * rng:NextNumber(-1, 5)
							local zz = z + rng:NextNumber(-4, 4)
							planta.CFrame = CF(x, suelo(x, zz) + planta.Size.Y * 0.3, zz) * ANG(0, rng:NextNumber() * 2 * PI, 0)
							planta.Parent = carpetaRelleno
						end
					end
				end
				z -= rng:NextNumber(6, 9)
			end
		end
		table.insert(informe, string.format("relleno: %d grupos con %d setas nuevas en los bordes del camino", grupos, #nuevas))

		-- 6) Trono de Seta al fondo
		local trono = construirTrono(mapa, CENTRO.X, zTrono, plantilla, plantas)
		table.insert(informe, string.format("trono: TronoDeSeta en (%.0f, %.0f, %.0f) mirando a la entrada", CENTRO.X, suelo(CENTRO.X, zTrono), zTrono))

		-- (2026-12-10) Nada flota: setas y plantas (originales, del relleno y de la corona del trono) hasta el terreno
		local bajados = 0
		local function asentarEn(contenedor: Instance?)
			if not contenedor then
				return
			end
			for _, c in ipairs(contenedor:GetChildren()) do
				local esSeta = c:IsA("Model") and c.Name == "Seta"
				local esPlanta = c:IsA("MeshPart") and c.MeshId ~= MESH_SOMBRERO and c.MeshId ~= MESH_TALLO
				if esSeta and asentar(c, 0.4) then
					bajados += 1
				elseif esPlanta and asentar(c, (c :: BasePart).Size.Y * 0.12) then
					bajados += 1
				end
			end
		end
		asentarEn(carpetaSetas)
		asentarEn(carpetaPlantas)
		asentarEn(carpetaRelleno)
		asentarEn(trono)
		table.insert(informe, string.format("asentado: %d setas y plantas bajadas hasta el terreno", bajados))

		-- 7) Puntos blancos en TODOS los sombreros (originales, nuevos y el dosel del trono)
		local puntos, sombreros = 0, 0
		for _, d in ipairs(mapa:GetDescendants()) do
			if d:IsA("MeshPart") and d.MeshId == MESH_SOMBRERO then
				sombreros += 1
				puntos += puntosSombrero(d)
			end
		end
		local _ = trono
		table.insert(informe, string.format("puntos blancos: %d en %d sombreros", puntos, sombreros))

		-- (2026-12-11) Duendes de Esporas: el rey en el trono y 5 guardias en el camino (DuendesEsporas.luau). Solo si ya
		-- se prepararon sus plantillas a partir del .glb importado; si no, se avisa.
		local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
		local moduloDuendes = herramientas and herramientas:FindFirstChild("DuendesEsporas")
		if moduloDuendes and moduloDuendes:IsA("ModuleScript") then
			local okD, D = pcall(require, moduloDuendes)
			if okD and type(D) == "table" and type((D :: any).colocar) == "function" then
				local okC, msg = (D :: any).colocar()
				table.insert(informe, (if okC then "duendes de esporas: " else "duendes de esporas (sin colocar): ") .. tostring(msg))
			else
				table.insert(informe, "AVISO: no se pudo cargar DuendesEsporas: " .. tostring(D))
			end
		else
			table.insert(informe, "AVISO: no hay ServerStorage.HerramientasMapa.DuendesEsporas (duendes sin colocar)")
		end

		mapa:SetAttribute("VersionMushroomForest", 1)
		local piezas = 0
		for _, d in ipairs(mapa:GetDescendants()) do
			if d:IsA("BasePart") then
				piezas += 1
			end
		end
		table.insert(informe, string.format("total: %d piezas (%.1f s)", piezas, os.clock() - t0))
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		return "[MushroomForest] ERROR: " .. tostring(err)
	end
	return "[MushroomForest]\n- " .. table.concat(informe, "\n- ")
end

return MushroomForest
