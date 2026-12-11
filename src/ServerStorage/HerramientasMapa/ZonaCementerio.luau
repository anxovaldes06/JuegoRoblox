--!strict
--[[
ZonaCementerio (HerramientasMapa) -- v2 (2026-12-08): GENERA el Cementerio entero (low poly trabajado) en
MapaMedieval.ZonaCementerio y lo prepara para la mision del Cura. Idempotente (cada pasada borra lo generado y lo
rehace con las mismas semillas) y con Ctrl+Z (ChangeHistoryService).

Uso (Command Bar, en Edit):
	loadstring(game.ServerStorage.HerramientasMapa.ZonaCementerio.Source)().aplicar()

El modelo importado (Cementerio_ZonaJefe) eran mallas fusionadas por material (todos los muros en una, todas las
tumbas en otra, los escalones de los panteones junto a los del altar...), imposibles de rediseñar por separado: se
guarda intacto en ServerStorage.RespaldoCementerio y aqui se construye todo con piezas:

  * Terreno: LeafyGrass (cesped bajo, sin las briznas altas del Grass) en el recinto, sus alrededores y los caminos,
    con parches de tierra y barro alrededor de tumbas, camino, plaza y altar.
  * Muros: mamposteria (Cobblestone) en tonos piedra gastada y musgosa sobre zocalo de pizarra, albardilla doble,
    pilares de ladrillo con basa, capitel y remate, desperfectos (albardilla rota, grietas, piedras caidas y musgo).
    En el frente (oeste) murete bajo con VERJA de hierro oxidado (barrotes con punta, travesanos) y PORTON de dos
    hojas (una entreabierta) bajo un arco de forja con cruz.
  * Panteones (4 casetas): zocalo, pilastras biseladas, sillares (Brick) con impostas, cornisa, fronton con
    timpano y oculo, tejado a dos aguas con aleros, hiladas de teja y cumbrera, escalones, portada con dintel y
    verja funeraria entreabierta, musgo y grietas.
  * Tumbas (~40, 7 disenos): arco gotico, remate escalonado, cruz celta, estela tallada, losa funeraria biselada
    (alguna con la esquina rota), lapida partida y cruz de madera; basamentos escalonados, inclinaciones por el paso
    del tiempo, grietas, tumulos de tierra, piedras sueltas y velas consumidas.
  * Altar: estrado octogonal escalonado con escalinata, anillo de runas (Luz_Runas_*, las enciende SistemaCura en el
    ritual) y braseros; encima la CRUZ de invocacion con aristas desgastadas (sillares de canto que faltan),
    grietas y hendiduras, flejes, disco celta, sobre un pedestal escalonado agrietado, y a sus pies el parterre de
    tierra oscura con la ROSA NEGRA. ProximityPrompt "InvocarAltar" (E) en Cruz_Base (la logica es de SistemaCura).
  * Faroles: solo 6 (inicio del ramal, entrada, curva del camino a las aranas, camino interior y plaza), de forja
    con basa de piedra, brazo curvo y fanal con cristales, luz tenue y fria.
  * Arboles muertos, niebla baja, polvo y hojas secas; puntos de los 5 esqueletos (3 guerreros delante y 2 arqueros
    detras, en la plaza ante el altar); bosque de aranas junto al muro sur; caminos (ramal y camino a las aranas).
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local V3, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local PI = math.pi
local MAT = Enum.Material

local ZonaCementerio = {}

ZonaCementerio.NOMBRE_MODELO = "Cementerio_ZonaJefe"
ZonaCementerio.CENTRO_TELA = V3(455, 0, -262) -- = MapaParte1 ZONAS.Tela
ZonaCementerio.CAMINO_ANTIGUO = { a = V3(250, 0, 0), b = V3(514, 0, 22) }
-- (2026-12-08) ESCALA: todo el cementerio se construye en "coordenadas base" (las de abajo, centro CENTRO_BASE) y al
-- final se escala x ESCALA y se lleva a CENTRO (Model:ScaleTo + PivotTo). El terreno se pinta ya transformado
-- (mundo()). Con x1.5 el recinto mide 222 x 160 studs: muros en x 334..556 (al este empieza la montana, x ~560) y
-- z -180..-20 (al oeste pasa el camino de los golems).
ZonaCementerio.ESCALA = 1.5
ZonaCementerio.CENTRO = V3(445, 0, -100)
local CENTRO_BASE = V3(447, 0, -127.5)
local function mundo(p: Vector3): Vector3
	local e = ZonaCementerio.ESCALA
	local c = ZonaCementerio.CENTRO
	return V3(c.X + (p.X - CENTRO_BASE.X) * e, p.Y * e, c.Z + (p.Z - CENTRO_BASE.Z) * e)
end
ZonaCementerio.CAMINOS = { -- = MapaParte1 CAMINOS (cementerio y aranas), en coordenadas del mundo
	{ a = V3(291, 0, -95), b = V3(331, 0, -100) }, -- ramal del camino de los golems al porton
	{ a = V3(338, 0, -205), b = V3(412, 0, -250) }, -- del camino de los golems al bosque de aranas
}
-- Caminos de la version anterior (se retiran y su tierra vuelve a cesped)
local CAMINOS_V1 = {
	{ a = V3(295, 0, -105), b = V3(371, 0, -127.5) },
	{ a = V3(360, 0, -127.5), b = V3(362, 0, -200) },
	{ a = V3(362, 0, -200), b = V3(410, 0, -255) },
}
ZonaCementerio.ANCHO_CAMINO = 8

-- Recinto (cara exterior de los muros) y piezas clave, en coordenadas BASE
local RECINTO = { x0 = 373, x1 = 521, z0 = -181, z1 = -74 }
local Z_CAMINO = -127.5
local PUERTA = { z0 = -134, z1 = -121 } -- hueco del porton en el muro oeste
local PLAZA = V3(466, 0, -127.5)
local RADIO_PLAZA = 16
local ALTAR = V3(498.6, 0, -127.5)

-- Formacion de los esqueletos (mirando a la reja, -X): 3 guerreros delante, 2 arqueros detras
local FORMACION = {
	{ tipo = "EsqueletoGuerrero", x = 457, z = -120 },
	{ tipo = "EsqueletoGuerrero", x = 455, z = -127.5 },
	{ tipo = "EsqueletoGuerrero", x = 457, z = -135 },
	{ tipo = "EsqueletoArquero", x = 471, z = -122.5 },
	{ tipo = "EsqueletoArquero", x = 471, z = -132.5 },
}

-- Colores
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local PIEDRA = rgb(124, 120, 110)
local PIEDRA_CLARA = rgb(150, 146, 134)
local PIEDRA_OSCURA = rgb(84, 82, 78)
local PIEDRA_VERDOSA = rgb(106, 112, 96)
local LADRILLO = rgb(118, 100, 88)
local GRIETA = rgb(34, 32, 30)
local MUSGO = rgb(72, 96, 56)
local MUSGO_OSCURO = rgb(54, 74, 44)
local HIERRO = rgb(50, 48, 50)
local OXIDO = rgb(112, 66, 42)
local OXIDO_OSCURO = rgb(78, 46, 32)
local MADERA = rgb(84, 64, 46)
local TIERRA = rgb(80, 64, 48)
local BARRO = rgb(58, 46, 36)
local TEJA = rgb(66, 62, 64)
local TEJA_CLARA = rgb(86, 82, 82)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local rng = Random.new(20261208)
local function rnd(a: number, b: number): number
	return a + (b - a) * rng:NextNumber()
end
local function azar(p: number): boolean
	return rng:NextNumber() < p
end
local function variar(c: Color3, k: number): Color3
	local f = 1 + rnd(-k, k)
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

type Props = { [string]: any }
local FINO: Props = { CanCollide = false, CanQuery = false, CastShadow = false }
local SIN_COLISION: Props = { CanCollide = false }

local function aplicar(p: BasePart, props: Props?)
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			(p :: any)[k] = v
		end
	end
end

local function P(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, props: Props?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Size = tam
	p.CFrame = cf
	p.Material = material
	p.Color = color
	aplicar(p, props)
	p.Parent = padre
	return p
end

-- Cuna: la pendiente baja hacia -Z local (cara trasera +Z y base -Y completas)
local function cuna(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, props: Props?): BasePart
	local p = Instance.new("WedgePart")
	p.Name = nombre
	p.Size = tam
	p.CFrame = cf
	p.Material = material
	p.Color = color
	aplicar(p, props)
	p.Parent = padre
	return p
end

local function cil(padre: Instance, nombre: string, largo: number, diam: number, cf: CFrame, material: Enum.Material, color: Color3, props: Props?): BasePart
	local p = P(padre, nombre, V3(largo, diam, diam), cf, material, color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function esfera(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, props: Props?): BasePart
	local p = P(padre, nombre, tam, cf, material, color, props)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Barra entre dos puntos (bloque de seccion g x g)
local function barra(padre: Instance, nombre: string, a: Vector3, b: Vector3, g: number, material: Enum.Material, color: Color3, props: Props?): BasePart
	return P(padre, nombre, V3(g, g, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), material, color, props)
end

local function segmento(padre: Instance, nombre: string, a: Vector3, b: Vector3, grosor: number, material: Enum.Material, color: Color3, props: Props?): BasePart
	local largo = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * ANG(0, PI / 2, 0)
	return cil(padre, nombre, largo + grosor * 0.3, grosor, cf, material, color, props)
end

-- Triangulo (fronton / gablete) de base `ancho`, alto `alto` y grueso `g`, en el plano XY de cf (cf en el centro de
-- la base, frente -Z)
local function gablete(padre: Instance, nombre: string, ancho: number, alto: number, g: number, cf: CFrame, material: Enum.Material, color: Color3, props: Props?)
	cuna(padre, nombre, V3(g, alto, ancho / 2), cf * CF(-ancho / 4, alto / 2, 0) * ANG(0, PI / 2, 0), material, color, props)
	cuna(padre, nombre, V3(g, alto, ancho / 2), cf * CF(ancho / 4, alto / 2, 0) * ANG(0, -PI / 2, 0), material, color, props)
end

-- Grieta en zigzag sobre una cara: puntos 2D (u, v) en el plano XY de cf (cf en la cara, -Z hacia fuera)
local function grieta(padre: Instance, cf: CFrame, puntos: { Vector2 }, ancho: number)
	for i = 1, #puntos - 1 do
		local a, b = puntos[i], puntos[i + 1]
		local d = b - a
		local cfa = cf * CF((a.X + b.X) / 2, (a.Y + b.Y) / 2, -0.015) * ANG(0, 0, math.atan2(d.Y, d.X))
		P(padre, "Grieta", V3(d.Magnitude + ancho * 0.6, ancho, 0.06), cfa, MAT.Slate, GRIETA, FINO)
	end
end

local function grietaAzar(padre: Instance, cf: CFrame, ancho: number, alto: number, grosor: number)
	local puntos: { Vector2 } = {}
	local u = rnd(-ancho * 0.3, ancho * 0.3)
	local v = alto * rnd(0.25, 0.45)
	for _ = 1, 4 do
		table.insert(puntos, Vector2.new(u, v))
		u += rnd(-ancho * 0.18, ancho * 0.18)
		v -= alto * rnd(0.12, 0.22)
	end
	grieta(padre, cf, puntos, grosor)
end

local function musgo(padre: Instance, cf: CFrame, x: number, z: number)
	P(padre, "Musgo", V3(x, 0.08, z), cf, MAT.Grass, variar(MUSGO, 0.12), FINO)
end

local function carpeta(padre: Instance, nombre: string): Instance
	local f = padre:FindFirstChild(nombre)
	if f then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = nombre
	nueva.Parent = padre
	return nueva
end

local function nuevaCarpeta(padre: Instance, nombre: string): Folder
	local vieja = padre:FindFirstChild(nombre)
	if vieja then
		vieja:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

local function respaldo(): Instance
	return carpeta(ServerStorage, "RespaldoCementerio")
end

local function distSeg(p: Vector3, a: Vector3, b: Vector3): number
	local ab = V3(b.X - a.X, 0, b.Z - a.Z)
	local ap = V3(p.X - a.X, 0, p.Z - a.Z)
	local l2 = ab:Dot(ab)
	local t = if l2 > 1e-6 then math.clamp(ap:Dot(ab) / l2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

local function posicionDe(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function trasladar(inst: Instance, desp: Vector3)
	if inst:IsA("Model") then
		inst:PivotTo(inst:GetPivot() + desp)
		return
	end
	if inst:IsA("BasePart") then
		inst.CFrame = inst.CFrame + desp
	end
	for _, h in ipairs(inst:GetChildren()) do
		if h:IsA("Model") or h:IsA("BasePart") or h:IsA("Folder") then
			trasladar(h, desp)
		end
	end
end

local function cajaPlanta(inst: Instance): (Vector3, Vector3)
	local mn, mx = V3(1e9, 1e9, 1e9), V3(-1e9, -1e9, -1e9)
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			mn = mn:Min(d.Position)
			mx = mx:Max(d.Position)
		end
	end
	return mn, mx
end

-- Hueco libre en planta: ninguna pieza solida de `dentro` dentro de la caja
local paramsHueco = OverlapParams.new()
paramsHueco.FilterType = Enum.RaycastFilterType.Include
local function hueco(dentro: { Instance }, centro: Vector3, tam: Vector3, giro: number): boolean
	paramsHueco.FilterDescendantsInstances = dentro
	local cf = CF(centro.X, tam.Y / 2 + 0.3, centro.Z) * ANG(0, giro, 0)
	return #Workspace:GetPartBoundsInBox(cf, tam, paramsHueco) == 0
end

--------------------------------------------------------------------------------
-- Terreno: cesped bajo y parches de tierra / barro
--------------------------------------------------------------------------------

-- Material de la superficie en un rectangulo (solo cambia el material: voxel [-4, 0) a media ocupacion). `cf`, `x`
-- y `z` en coordenadas BASE: se transforman al mundo (centro y escala del cementerio).
local function pintar(cf: CFrame, x: number, z: number, material: Enum.Material)
	local p = mundo(cf.Position)
	local e = ZonaCementerio.ESCALA
	Workspace.Terrain:FillBlock(CF(p.X, -4, p.Z) * cf.Rotation, V3(x * e, 4, z * e), material)
end

-- Igual que pintar() pero en coordenadas del mundo (caminos de fuera)
local function pintarMundo(cf: CFrame, x: number, z: number, material: Enum.Material)
	Workspace.Terrain:FillBlock(CF(cf.Position.X, -4, cf.Position.Z) * cf.Rotation, V3(x, 4, z), material)
end

local function pintarCirculo(c: Vector3, radio: number, material: Enum.Material)
	for k = 0, 3 do
		pintar(CF(c) * ANG(0, k * PI / 8, 0), radio * 2, radio * 2, material)
	end
end

local function cespedBajo(informe: { string })
	local T = Workspace.Terrain
	local function cambiar(x0: number, z0: number, x1: number, z1: number)
		local r = Region3.new(V3(x0, -12, z0), V3(x1, 8, z1)):ExpandToGrid(4)
		T:ReplaceMaterial(r, 4, MAT.Grass, MAT.LeafyGrass)
	end
	-- limpia la tierra y el barro de versiones anteriores: todo el recinto (viejo y nuevo) a cesped bajo uniforme
	-- (sin tocar el camino de los golems, que pasa al oeste de x = 333)
	pintarMundo(CF(447, 0, -100), 228, 170, MAT.LeafyGrass)
	-- recinto y alrededores (en el mundo)
	local a, b = mundo(V3(RECINTO.x0, 0, RECINTO.z0)), mundo(V3(RECINTO.x1, 0, RECINTO.z1))
	cambiar(math.min(a.X, b.X) - 26, math.min(a.Z, b.Z) - 26, math.max(a.X, b.X) + 8, math.max(a.Z, b.Z) + 26)
	-- franjas de los caminos (por tramos)
	for _, s in ipairs(ZonaCementerio.CAMINOS) do
		local largo = (s.b - s.a).Magnitude
		local n = math.ceil(largo / 12)
		for i = 0, n do
			local p = s.a:Lerp(s.b, i / n)
			cambiar(p.X - 12, p.Z - 12, p.X + 12, p.Z + 12)
		end
	end
	table.insert(informe, "terreno: cesped bajo (LeafyGrass) en el recinto, sus alrededores y los caminos")
end

--------------------------------------------------------------------------------
-- Muros, pilares, verja y porton
--------------------------------------------------------------------------------

local ALTO_MURO = 5.2
local GRUESO_MURO = 1.6

local function pilar(padre: Instance, base: CFrame, alto: number, ancho: number)
	local m = Instance.new("Model")
	m.Name = "Pilar"
	m.Parent = padre
	P(m, "Basa", V3(ancho + 0.7, 0.9, ancho + 0.7), base * CF(0, 0.45, 0), MAT.Slate, PIEDRA_OSCURA)
	P(m, "Fuste", V3(ancho, alto - 1.6, ancho), base * CF(0, 0.9 + (alto - 1.6) / 2, 0), MAT.Brick, variar(LADRILLO, 0.06))
	-- aristas biseladas (bloque girado 45 grados algo mas bajo)
	P(m, "Bisel", V3(ancho * 0.92, alto - 2.2, ancho * 0.92), base * CF(0, 0.9 + (alto - 1.6) / 2, 0) * ANG(0, PI / 4, 0), MAT.Brick, variar(LADRILLO, 0.08))
	P(m, "Capitel", V3(ancho + 0.5, 0.45, ancho + 0.5), base * CF(0, alto - 0.5, 0), MAT.Slate, PIEDRA_CLARA)
	P(m, "Remate", V3(ancho * 0.7, 0.4, ancho * 0.7), base * CF(0, alto - 0.1, 0), MAT.Slate, PIEDRA)
	esfera(m, "Bola", V3(ancho * 0.55, ancho * 0.55, ancho * 0.55), base * CF(0, alto + 0.32, 0), MAT.Slate, variar(PIEDRA_CLARA, 0.05))
	if azar(0.5) then
		musgo(m, base * CF(0, alto - 0.26, 0), ancho + 0.3, ancho * 0.6)
	end
end

-- Pano de muro de a a b (puntos del suelo)
local function pano(padre: Instance, a: Vector3, b: Vector3, interior: Vector3)
	local largo = (b - a).Magnitude
	if largo < 0.5 then
		return
	end
	local cf = CFrame.lookAt((a + b) / 2, b) -- -Z a lo largo del muro
	local color = PIEDRA:Lerp(PIEDRA_VERDOSA, rnd(0, 0.7))
	P(padre, "Zocalo", V3(GRUESO_MURO + 0.5, 1.0, largo), cf * CF(0, 0.5, 0), MAT.Slate, variar(PIEDRA_OSCURA, 0.05))
	P(padre, "Mamposteria", V3(GRUESO_MURO, ALTO_MURO - 1.6, largo), cf * CF(0, 1.0 + (ALTO_MURO - 1.6) / 2, 0), MAT.Cobblestone, color)
	-- albardilla doble, a veces rota
	local roto = azar(0.22)
	local t0, t1 = rnd(0.2, 0.5), rnd(0.55, 0.85)
	local function albardilla(desde: number, hasta: number)
		local l = (hasta - desde) * largo
		if l < 0.3 then
			return
		end
		local z = (-(desde + hasta) / 2 + 0.5) * largo
		P(padre, "Albardilla", V3(GRUESO_MURO + 0.5, 0.4, l), cf * CF(0, ALTO_MURO - 0.4, z), MAT.Slate, variar(PIEDRA_CLARA, 0.05))
		P(padre, "Albardilla", V3(GRUESO_MURO - 0.3, 0.35, l), cf * CF(0, ALTO_MURO - 0.02, z), MAT.Slate, variar(PIEDRA, 0.05))
		if azar(0.45) then
			musgo(padre, cf * CF(rnd(-0.3, 0.3), ALTO_MURO + 0.18, z), GRUESO_MURO * 0.7, l * rnd(0.3, 0.7))
		end
	end
	if roto then
		albardilla(0, t0)
		albardilla(t1, 1)
		-- piezas caidas al pie
		for _ = 1, 2 do
			local lado = if azar(0.5) then 1 else -1
			local zz = (rnd(t0, t1) - 0.5) * largo
			P(padre, "PiedraCaida", V3(rnd(0.6, 1.1), rnd(0.35, 0.55), rnd(0.8, 1.6)), cf * CF(lado * rnd(1.4, 2.4), 0.2, zz) * ANG(rnd(-0.2, 0.2), rnd(0, PI), rnd(-0.2, 0.2)), MAT.Slate, variar(PIEDRA_CLARA, 0.06))
		end
	else
		albardilla(0, 1)
	end
	-- manchas de humedad / musgo en la base y alguna grieta en las dos caras
	for _, lado in ipairs({ -1, 1 }) do
		if azar(0.5) then
			P(padre, "Mancha", V3(0.06, rnd(0.6, 1.4), largo * rnd(0.2, 0.5)), cf * CF(lado * (GRUESO_MURO / 2 + 0.02), 1.4, rnd(-0.2, 0.2) * largo), MAT.Grass, variar(MUSGO_OSCURO, 0.1), FINO)
		end
		if azar(0.35) then
			local caraCf = cf * CF(lado * (GRUESO_MURO / 2), 0, rnd(-0.3, 0.3) * largo) * ANG(0, lado * PI / 2, 0) * ANG(0, PI, 0)
			grieta(padre, caraCf * CF(0, 0, 0), {
				Vector2.new(0, ALTO_MURO - 0.6),
				Vector2.new(rnd(-0.5, 0.5), ALTO_MURO - 1.6),
				Vector2.new(rnd(-0.6, 0.6), ALTO_MURO - 2.5),
				Vector2.new(rnd(-0.5, 0.5), ALTO_MURO - 3.3),
			}, 0.1)
		end
	end
	local _ = interior
end

-- Murete con verja de hierro oxidado encima (frente del cementerio)
local function panoVerja(padre: Instance, a: Vector3, b: Vector3)
	local largo = (b - a).Magnitude
	if largo < 0.5 then
		return
	end
	local cf = CFrame.lookAt((a + b) / 2, b)
	P(padre, "Zocalo", V3(GRUESO_MURO + 0.5, 1.0, largo), cf * CF(0, 0.5, 0), MAT.Slate, variar(PIEDRA_OSCURA, 0.05))
	P(padre, "Murete", V3(GRUESO_MURO, 1.2, largo), cf * CF(0, 1.6, 0), MAT.Cobblestone, PIEDRA:Lerp(PIEDRA_VERDOSA, rnd(0, 0.6)))
	P(padre, "Albardilla", V3(GRUESO_MURO + 0.4, 0.35, largo), cf * CF(0, 2.37, 0), MAT.Slate, variar(PIEDRA_CLARA, 0.05))
	local y0, alto = 2.55, 3.3
	for _, y in ipairs({ y0 + 0.35, y0 + alto - 0.6 }) do
		P(padre, "Travesano", V3(0.14, 0.18, largo), cf * CF(0, y, 0), MAT.CorrodedMetal, variar(OXIDO_OSCURO, 0.08))
	end
	local n = math.max(2, math.floor(largo / 0.85))
	for i = 1, n - 1 do
		local z = -largo / 2 + largo * i / n
		local inclina = if azar(0.08) then rnd(-0.12, 0.12) else 0
		local h = alto - (if azar(0.06) then rnd(0.4, 1.0) else 0) -- algun barrote doblado o roto
		local bcf = cf * CF(0, y0, z) * ANG(inclina, 0, 0)
		P(padre, "Barrote", V3(0.13, h, 0.13), bcf * CF(0, h / 2, 0), MAT.CorrodedMetal, if azar(0.5) then OXIDO else HIERRO)
		if h >= alto - 0.01 then
			P(padre, "Punta", V3(0.2, 0.2, 0.2), bcf * CF(0, h + 0.05, 0) * ANG(PI / 4, 0, PI / 4), MAT.CorrodedMetal, HIERRO, FINO)
		end
		if i % 4 == 2 then
			-- volutas entre los travesanos
			P(padre, "Voluta", V3(0.08, 0.5, 0.5), bcf * CF(0, 1.4, 0.42) * ANG(PI / 4, 0, 0), MAT.CorrodedMetal, OXIDO_OSCURO, FINO)
		end
	end
end

-- Hoja del porton: marco, barrotes con punta y travesanos; `bisagra` en el suelo, `dir` hacia el otro lado
local function hojaPorton(padre: Instance, bisagra: CFrame, ancho: number, alto: number)
	local function aqui(x: number, y: number): CFrame
		return bisagra * CF(0, y, -x)
	end
	P(padre, "MarcoHoja", V3(0.18, alto, 0.18), aqui(0.09, alto / 2), MAT.CorrodedMetal, HIERRO, SIN_COLISION)
	P(padre, "MarcoHoja", V3(0.18, alto - 0.6, 0.18), aqui(ancho - 0.09, (alto - 0.6) / 2), MAT.CorrodedMetal, HIERRO, SIN_COLISION)
	for _, y in ipairs({ 0.35, alto * 0.45, alto - 0.8 }) do
		P(padre, "TravesanoHoja", V3(0.16, 0.18, ancho), aqui(ancho / 2, y), MAT.CorrodedMetal, OXIDO_OSCURO, SIN_COLISION)
	end
	local n = math.floor(ancho / 0.6)
	for i = 1, n - 1 do
		local x = ancho * i / n
		local h = alto - 0.6 + 0.6 * math.sin(PI * i / n) -- coronacion curva
		P(padre, "BarroteHoja", V3(0.12, h, 0.12), aqui(x, h / 2), MAT.CorrodedMetal, if i % 2 == 0 then OXIDO else HIERRO, SIN_COLISION)
		P(padre, "PuntaHoja", V3(0.18, 0.18, 0.18), aqui(x, h + 0.05) * ANG(PI / 4, 0, PI / 4), MAT.CorrodedMetal, HIERRO, FINO)
	end
	-- cerrojo y aro
	P(padre, "Cerrojo", V3(0.25, 0.3, 0.5), aqui(ancho - 0.35, alto * 0.45), MAT.CorrodedMetal, OXIDO, FINO)
end

local function construirMuros(zona: Instance, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Muros")
	rng = Random.new(1208)
	local x0, x1, z0, z1 = RECINTO.x0 + GRUESO_MURO / 2, RECINTO.x1 - GRUESO_MURO / 2, RECINTO.z0 + GRUESO_MURO / 2, RECINTO.z1 - GRUESO_MURO / 2
	local esquinas = { V3(x0, 0, z0), V3(x1, 0, z0), V3(x1, 0, z1), V3(x0, 0, z1) }
	local centro = V3((x0 + x1) / 2, 0, (z0 + z1) / 2)
	local PASO = 11
	local ANCHO_PILAR = 2.3
	local pilares = 0
	-- lados: sur (z0), este (x1), norte (z1) solidos; oeste (x0) con verja y porton
	for lado = 1, 4 do
		local a, b = esquinas[lado], esquinas[lado % 4 + 1]
		local esOeste = lado == 4
		local largo = (b - a).Magnitude
		local dir = (b - a).Unit
		local n = math.max(1, math.round(largo / PASO))
		local cortes: { number } = {}
		for i = 0, n do
			table.insert(cortes, largo * i / n)
		end
		if esOeste then
			-- el porton parte el lado oeste (va de z1 a z0): pilares grandes en los bordes del hueco
			cortes = {}
			local zIni, zFin = a.Z, b.Z
			local function t(z: number): number
				return (z - zIni) / (zFin - zIni) * largo
			end
			local tPuerta1, tPuerta0 = t(PUERTA.z1), t(PUERTA.z0)
			local nA = math.max(1, math.round(tPuerta1 / PASO))
			for i = 0, nA do
				table.insert(cortes, tPuerta1 * i / nA)
			end
			table.insert(cortes, -1) -- separador: el hueco del porton
			local resto = largo - tPuerta0
			local nB = math.max(1, math.round(resto / PASO))
			for i = 0, nB do
				table.insert(cortes, tPuerta0 + resto * i / nB)
			end
		end
		local prev: number? = nil
		for _, t in ipairs(cortes) do
			if t < 0 then
				prev = nil
				continue
			end
			local p = a + dir * t
			local esPuerta = esOeste and (math.abs(p.Z - PUERTA.z0) < 0.1 or math.abs(p.Z - PUERTA.z1) < 0.1)
			-- el pilar de la esquina final lo pone el lado siguiente (sin duplicados)
			if t < largo - 0.05 then
				pilar(f, CFrame.lookAt(p, p + dir), if esPuerta then 7.4 else 6.4, if esPuerta then 3.0 else ANCHO_PILAR)
				pilares += 1
			end
			if prev then
				local pa = a + dir * (prev + ANCHO_PILAR / 2)
				local pb = a + dir * (t - ANCHO_PILAR / 2)
				if esOeste then
					panoVerja(f, pa, pb)
				else
					pano(f, pa, pb, centro)
				end
			end
			prev = t
		end
	end
	-- Porton: arco de forja con cruz y dos hojas (una entreabierta)
	local xP = x0
	local zA, zB = PUERTA.z0 + 1.5, PUERTA.z1 - 1.5
	local anchoHoja = (zB - zA) / 2
	local altoArco = 7.6
	local puntos: { Vector3 } = {}
	for k = 0, 8 do
		local u = k / 8
		local z = zA + (zB - zA) * u
		table.insert(puntos, V3(xP, altoArco + 1.4 * math.sin(PI * u), z))
	end
	for k = 1, #puntos - 1 do
		barra(f, "ArcoForja", puntos[k], puntos[k + 1], 0.2, MAT.CorrodedMetal, HIERRO, SIN_COLISION)
		barra(f, "ArcoForja", puntos[k] - V3(0, 0.6, 0), puntos[k + 1] - V3(0, 0.6, 0), 0.14, MAT.CorrodedMetal, OXIDO_OSCURO, SIN_COLISION)
	end
	local cima = puntos[5]
	P(f, "CruzArco", V3(0.18, 1.5, 0.18), CF(cima + V3(0, 0.75, 0)), MAT.CorrodedMetal, HIERRO, SIN_COLISION)
	P(f, "CruzArco", V3(0.18, 0.18, 0.9), CF(cima + V3(0, 1.0, 0)), MAT.CorrodedMetal, HIERRO, SIN_COLISION)
	for _, z in ipairs({ zA, zB }) do
		barra(f, "PieArco", V3(xP, 0, z), V3(xP, altoArco, z), 0.22, MAT.CorrodedMetal, HIERRO, SIN_COLISION)
	end
	-- hoja sur casi cerrada (entreabierta 22 grados) y hoja norte abierta del todo hacia dentro
	hojaPorton(f, CFrame.lookAt(V3(xP, 0, zA), V3(xP, 0, zA + 1)) * ANG(0, math.rad(22), 0), anchoHoja, 5.4)
	hojaPorton(f, CFrame.lookAt(V3(xP, 0, zB), V3(xP, 0, zB - 1)) * ANG(0, math.rad(-82), 0), anchoHoja, 5.4)
	table.insert(informe, string.format("muros: mamposteria con %d pilares de ladrillo, verja de hierro en el frente y porton", pilares))
	return f
end

--------------------------------------------------------------------------------
-- Panteones (casetas interiores)
--------------------------------------------------------------------------------

local function panteon(padre: Instance, base: CFrame, semilla: number)
	rng = Random.new(semilla)
	local m = Instance.new("Model")
	m.Name = "Panteon"
	m.Parent = padre
	local W, D, H = 8, 10, 6.2
	local SUBIDA = 3
	local piedra = variar(PIEDRA, 0.05)
	-- zocalo y muros de sillares con impostas
	P(m, "Zocalo", V3(W + 0.9, 1.0, D + 0.9), base * CF(0, 0.5, 0), MAT.Slate, variar(PIEDRA_OSCURA, 0.05))
	P(m, "Sillares", V3(W, H - 1.0, D), base * CF(0, 1.0 + (H - 1.0) / 2, 0), MAT.Brick, piedra)
	for _, y in ipairs({ 2.6, 4.6 }) do
		P(m, "Imposta", V3(W + 0.16, 0.22, D + 0.16), base * CF(0, y, 0), MAT.Slate, PIEDRA_OSCURA)
	end
	-- pilastras biseladas en las esquinas con capitel
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local c = base * CF(sx * (W / 2), 0, sz * (D / 2))
			P(m, "Pilastra", V3(1.0, H - 1.0, 1.0), c * CF(0, 1.0 + (H - 1.0) / 2, 0), MAT.Slate, PIEDRA_CLARA)
			P(m, "PilastraBisel", V3(0.95, H - 1.4, 0.95), c * CF(0, 1.0 + (H - 1.0) / 2, 0) * ANG(0, PI / 4, 0), MAT.Slate, variar(PIEDRA_CLARA, 0.04))
			P(m, "Capitel", V3(1.35, 0.4, 1.35), c * CF(0, H - 0.1, 0), MAT.Slate, PIEDRA)
			P(m, "BasaPilastra", V3(1.3, 0.5, 1.3), c * CF(0, 1.2, 0), MAT.Slate, PIEDRA)
		end
	end
	-- cornisa
	P(m, "Cornisa", V3(W + 1.4, 0.45, D + 1.4), base * CF(0, H + 0.22, 0), MAT.Slate, PIEDRA_CLARA)
	P(m, "Cornisa", V3(W + 1.1, 0.25, D + 1.1), base * CF(0, H - 0.08, 0), MAT.Slate, PIEDRA_OSCURA)
	-- frontones (delante y detras) con timpano rehundido y oculo o cruz
	local yF = H + 0.45
	for _, sz in ipairs({ -1, 1 }) do
		local cfF = base * CF(0, yF, sz * (D / 2 - 0.2))
		gablete(m, "Fronton", W + 0.6, SUBIDA, 0.6, cfF, MAT.Brick, piedra)
		gablete(m, "Timpano", W - 1.6, SUBIDA - 1.0, 0.64, cfF * CF(0, 0.35, 0), MAT.Slate, PIEDRA_OSCURA)
		if sz < 0 then
			cil(m, "Oculo", 0.7, 1.0, cfF * CF(0, 1.1, -0.25) * ANG(0, PI / 2, 0), MAT.Slate, rgb(24, 22, 24), FINO)
			cil(m, "AroOculo", 0.6, 1.25, cfF * CF(0, 1.1, -0.2) * ANG(0, PI / 2, 0), MAT.Slate, PIEDRA_CLARA, FINO)
		end
		-- cornisa inclinada sobre el fronton
		local ang = math.atan2(SUBIDA, W / 2 + 0.3)
		local lInc = math.sqrt((W / 2 + 0.5) ^ 2 + SUBIDA ^ 2)
		for _, sx in ipairs({ -1, 1 }) do
			P(m, "CornisaInclinada", V3(lInc, 0.3, 0.9), cfF * CF(sx * (W / 4 + 0.1), SUBIDA / 2 + 0.12, 0) * ANG(0, 0, -sx * ang), MAT.Slate, PIEDRA_CLARA)
		end
	end
	-- tejado a dos aguas con aleros, hiladas de teja y cumbrera
	local VUELO = 0.9
	local ang = math.atan2(SUBIDA, W / 2)
	local lFaldon = math.sqrt((W / 2 + VUELO) ^ 2 + (SUBIDA * (1 + VUELO / (W / 2))) ^ 2)
	for _, sx in ipairs({ -1, 1 }) do
		local cfFaldon = base * CF(sx * (W / 4 + VUELO / 2 - 0.1), yF + SUBIDA / 2 - 0.25, 0) * ANG(0, 0, -sx * ang)
		P(m, "Faldon", V3(lFaldon, 0.35, D + 2 * VUELO), cfFaldon, MAT.Slate, TEJA)
		local hiladas = 5
		for k = 0, hiladas - 1 do
			local u = (k + 0.5) / hiladas - 0.5
			local roto = azar(0.08)
			if not roto then
				P(m, "Teja", V3(lFaldon / hiladas - 0.12, 0.16, D + 2 * VUELO - 0.2), cfFaldon * CF(u * lFaldon, 0.24, 0), MAT.Slate, variar(if k % 2 == 0 then TEJA else TEJA_CLARA, 0.06), SIN_COLISION)
			end
		end
		if azar(0.6) then
			musgo(m, cfFaldon * CF(rnd(-1, 1), 0.34, rnd(-3, 3)), rnd(1, 2), rnd(1.5, 3))
		end
	end
	P(m, "Cumbrera", V3(0.7, 0.7, D + 2 * VUELO + 0.2), base * CF(0, yF + SUBIDA + 0.05, 0) * ANG(0, 0, PI / 4), MAT.Slate, PIEDRA_OSCURA)
	-- cruz de remate sobre el fronton delantero
	local cimaF = base * CF(0, yF + SUBIDA + 0.4, -(D / 2 + 0.2))
	P(m, "CruzRemate", V3(0.3, 1.4, 0.3), cimaF * CF(0, 0.7, 0), MAT.Slate, PIEDRA_CLARA)
	P(m, "CruzRemate", V3(0.9, 0.3, 0.3), cimaF * CF(0, 0.95, 0), MAT.Slate, PIEDRA_CLARA)
	-- portada: escalones, jambas, dintel con lapida, hueco oscuro y verja funeraria entreabierta
	local frente = base * CF(0, 0, -D / 2)
	P(m, "Escalon", V3(4.2, 0.5, 1.6), frente * CF(0, 0.25, -0.75), MAT.Slate, variar(PIEDRA_CLARA, 0.04))
	P(m, "Escalon", V3(3.6, 0.5, 1.0), frente * CF(0, 0.75, -0.3), MAT.Slate, variar(PIEDRA, 0.04))
	P(m, "Hueco", V3(2.4, 3.4, 0.2), frente * CF(0, 2.7, -0.02), MAT.Slate, rgb(18, 16, 18), FINO)
	for _, sx in ipairs({ -1, 1 }) do
		P(m, "Jamba", V3(0.5, 3.6, 0.5), frente * CF(sx * 1.45, 2.8, -0.15), MAT.Slate, PIEDRA_CLARA)
	end
	P(m, "Dintel", V3(3.6, 0.6, 0.6), frente * CF(0, 4.85, -0.18), MAT.Slate, PIEDRA_CLARA)
	P(m, "Lapida", V3(1.8, 0.5, 0.1), frente * CF(0, 5.5, -0.06), MAT.Slate, PIEDRA_OSCURA, FINO)
	P(m, "CruzRelieve", V3(0.14, 0.38, 0.06), frente * CF(0, 5.5, -0.13), MAT.Slate, PIEDRA_CLARA, FINO)
	P(m, "CruzRelieve", V3(0.34, 0.12, 0.06), frente * CF(0, 5.56, -0.13), MAT.Slate, PIEDRA_CLARA, FINO)
	-- verja: hoja izquierda cerrada y derecha entreabierta hacia fuera
	for i, sx in ipairs({ -1, 1 }) do
		local bis = frente * CF(sx * 1.2, 1.0, -0.3) * ANG(0, if i == 2 then math.rad(-38) else 0, 0)
		for k = 0, 4 do
			local x = -sx * (0.1 + 0.24 * k)
			P(m, "VerjaFuneraria", V3(0.08, 3.1, 0.08), bis * CF(x, 1.55, 0), MAT.CorrodedMetal, if k % 2 == 0 then HIERRO else OXIDO, FINO)
		end
		for _, y in ipairs({ 0.4, 1.7, 2.95 }) do
			P(m, "VerjaFuneraria", V3(1.2, 0.1, 0.1), bis * CF(-sx * 0.58, y, 0), MAT.CorrodedMetal, OXIDO_OSCURO, FINO)
		end
	end
	-- desgaste: grietas, manchas y musgo en el zocalo
	for _ = 1, 2 do
		local lado = if azar(0.5) then 1 else -1
		local caraCf = base * CF(lado * (W / 2 + 0.01), 0, rnd(-3, 3)) * ANG(0, lado * PI / 2, 0) * ANG(0, PI, 0)
		grieta(m, caraCf, { Vector2.new(0, H - 0.5), Vector2.new(rnd(-0.5, 0.5), H - 1.4), Vector2.new(rnd(-0.6, 0.6), H - 2.3), Vector2.new(rnd(-0.4, 0.4), H - 3.0) }, 0.1)
	end
	for _, sz in ipairs({ -1, 1 }) do
		P(m, "Mancha", V3(W * rnd(0.4, 0.8), rnd(0.5, 1.0), 0.06), base * CF(rnd(-1, 1), 1.3, sz * (D / 2 + 0.02)), MAT.Grass, variar(MUSGO_OSCURO, 0.1), FINO)
	end
	musgo(m, base * CF(rnd(-2, 2), 1.02, D / 2 + 0.2), rnd(1.5, 3), 0.6)
end

local function construirPanteones(zona: Instance, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Panteones")
	local sitios = {
		{ V3(401, 0, -93), -1 },
		{ V3(434, 0, -92), -1 },
		{ V3(401, 0, -162), 1 },
		{ V3(434, 0, -163), 1 },
	}
	for i, s in ipairs(sitios) do
		local p, haciaZ = s[1] :: Vector3, s[2] :: number
		-- el frente (-Z local) mira al camino central
		local base = CFrame.lookAt(p, p + V3(0, 0, haciaZ))
		panteon(f, base, 300 + i)
	end
	table.insert(informe, "panteones: 4 casetas con fronton, tejado de teja, pilastras y verja funeraria")
	return f
end

--------------------------------------------------------------------------------
-- Tumbas
--------------------------------------------------------------------------------

local function basamento(m: Instance, cf: CFrame, ancho: number, fondo: number, escalones: number): number
	local y = 0
	for k = 1, escalones do
		local h = 0.32
		local enc = (k - 1) * 0.35
		P(m, "Basamento", V3(ancho - enc, h, fondo - enc), cf * CF(0, y + h / 2, 0), MAT.Slate, variar(PIEDRA_OSCURA, 0.06))
		y += h
	end
	return y
end

local function velas(m: Instance, cf: CFrame)
	for _ = 1, math.random(0, 3) do
		local h = rnd(0.25, 0.6)
		local v = cil(m, "Vela", h, rnd(0.18, 0.26), cf * CF(rnd(-0.7, 0.7), h / 2, rnd(-0.6, -0.2)) * ANG(0, 0, PI / 2), MAT.SmoothPlastic, rgb(214, 206, 182), FINO)
		P(m, "CeraDerretida", V3(0.34, 0.05, 0.34), CF(v.Position.X, cf.Position.Y + 0.025, v.Position.Z), MAT.SmoothPlastic, rgb(200, 192, 170), FINO)
		if azar(0.35) then
			local llama = esfera(m, "LlamaVela", V3(0.1, 0.16, 0.1), CF(v.Position + V3(0, h / 2 + 0.08, 0)), MAT.Neon, rgb(255, 190, 110), FINO)
			local luz = Instance.new("PointLight")
			luz.Color = rgb(255, 170, 90)
			luz.Brightness = 0.35
			luz.Range = 4
			luz.Shadows = false
			luz.Parent = llama
		end
	end
end

local function extrasTumba(m: Instance, cf: CFrame)
	if azar(0.75) then
		local t = esfera(m, "Tumulo", V3(2.4, rnd(0.5, 0.8), rnd(3.6, 4.4)), cf * CF(0, 0.05, -2.4), MAT.Ground, variar(TIERRA, 0.08), SIN_COLISION)
		t.CastShadow = false
	end
	for _ = 1, math.random(0, 2) do
		local s = rnd(0.25, 0.55)
		P(m, "PiedraSuelta", V3(s, s * 0.6, s * rnd(0.8, 1.3)), cf * CF(rnd(-1.6, 1.6), s * 0.25, rnd(-3.6, -0.8)) * ANG(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)), MAT.Slate, variar(PIEDRA, 0.1), FINO)
	end
	velas(m, cf)
end

-- 1) Lapida de arco gotico
local function tumbaArco(m: Instance, cf: CFrame)
	local y = basamento(m, cf, 2.6, 1.4, 2)
	local inc = cf * CF(0, y, 0) * ANG(rnd(-0.16, 0.08), 0, rnd(-0.1, 0.1))
	local c = variar(PIEDRA_CLARA, 0.06)
	P(m, "Losa", V3(1.8, 2.0, 0.4), inc * CF(0, 1.0, 0), MAT.Slate, c)
	gablete(m, "Arco", 1.8, 0.9, 0.4, inc * CF(0, 2.0, 0), MAT.Slate, c)
	-- arco ciego tallado y cruz en relieve
	P(m, "Tallado", V3(1.2, 1.3, 0.06), inc * CF(0, 1.1, -0.21), MAT.Slate, variar(PIEDRA, 0.05), FINO)
	gablete(m, "TalladoArco", 1.2, 0.55, 0.06, inc * CF(0, 1.75, -0.21), MAT.Slate, variar(PIEDRA, 0.05), FINO)
	P(m, "Relieve", V3(0.12, 0.7, 0.05), inc * CF(0, 1.4, -0.25), MAT.Slate, c, FINO)
	P(m, "Relieve", V3(0.42, 0.12, 0.05), inc * CF(0, 1.55, -0.25), MAT.Slate, c, FINO)
	if azar(0.5) then
		grietaAzar(m, inc * CF(0, 0.2, -0.2), 1.6, 2.4, 0.07)
	end
	if azar(0.5) then
		musgo(m, inc * CF(0, 0.06, 0), 1.6, 0.5)
	end
end

-- 2) Lapida de remate escalonado
local function tumbaEscalonada(m: Instance, cf: CFrame)
	local y = basamento(m, cf, 2.4, 1.4, 1)
	local inc = cf * CF(0, y, 0) * ANG(rnd(-0.18, 0.1), 0, rnd(-0.14, 0.14))
	local c = variar(PIEDRA, 0.07)
	P(m, "Losa", V3(1.7, 1.9, 0.42), inc * CF(0, 0.95, 0), MAT.Slate, c)
	P(m, "Escalon", V3(1.25, 0.35, 0.42), inc * CF(0, 2.07, 0), MAT.Slate, c)
	P(m, "Escalon", V3(0.75, 0.3, 0.42), inc * CF(0, 2.4, 0), MAT.Slate, c)
	P(m, "Marco", V3(1.35, 1.35, 0.05), inc * CF(0, 1.0, -0.22), MAT.Slate, variar(PIEDRA_OSCURA, 0.05), FINO)
	P(m, "Placa", V3(1.1, 1.1, 0.06), inc * CF(0, 1.0, -0.24), MAT.Slate, variar(PIEDRA_CLARA, 0.05), FINO)
	if azar(0.6) then
		grietaAzar(m, inc * CF(0, 0, -0.21), 1.5, 2.0, 0.07)
	end
end

-- 3) Cruz celta de piedra
local function tumbaCelta(m: Instance, cf: CFrame)
	local y = basamento(m, cf, 2.0, 1.4, 2)
	local inc = cf * CF(0, y, 0) * ANG(rnd(-0.12, 0.06), 0, rnd(-0.12, 0.12))
	local c = variar(PIEDRA_CLARA, 0.06)
	P(m, "Fuste", V3(0.55, 3.2, 0.4), inc * CF(0, 1.6, 0), MAT.Slate, c)
	P(m, "Brazo", V3(2.0, 0.5, 0.4), inc * CF(0, 2.3, 0), MAT.Slate, c)
	cil(m, "Aro", 0.3, 1.5, inc * CF(0, 2.3, 0) * ANG(0, PI / 2, 0), MAT.Slate, variar(PIEDRA, 0.05))
	cil(m, "AroHueco", 0.34, 1.05, inc * CF(0, 2.3, 0) * ANG(0, PI / 2, 0), MAT.Slate, c)
	P(m, "Nudo", V3(0.42, 0.42, 0.44), inc * CF(0, 2.3, 0) * ANG(0, 0, PI / 4), MAT.Slate, variar(PIEDRA, 0.05), FINO)
	if azar(0.5) then
		musgo(m, inc * CF(0, 2.56, 0), 0.5, 0.42)
	end
end

-- 4) Estela tallada
local function tumbaEstela(m: Instance, cf: CFrame)
	local y = basamento(m, cf, 1.8, 1.2, 1)
	local inc = cf * CF(0, y, 0) * ANG(rnd(-0.12, 0.12), 0, rnd(-0.15, 0.15))
	local c = variar(PIEDRA_VERDOSA, 0.06)
	P(m, "Estela", V3(1.0, 2.6, 0.36), inc * CF(0, 1.3, 0), MAT.Slate, c)
	cil(m, "Remate", 0.36, 1.0, inc * CF(0, 2.6, 0) * ANG(0, PI / 2, 0), MAT.Slate, c)
	P(m, "Surco", V3(0.08, 1.8, 0.05), inc * CF(0, 1.3, -0.19), MAT.Slate, GRIETA, FINO)
	for k = 0, 3 do
		P(m, "Runa", V3(0.2, 0.06, 0.05), inc * CF(-0.22, 0.8 + 0.35 * k, -0.19) * ANG(0, 0, rnd(-0.6, 0.6)), MAT.Slate, GRIETA, FINO)
		P(m, "Runa", V3(0.2, 0.06, 0.05), inc * CF(0.22, 0.9 + 0.35 * k, -0.19) * ANG(0, 0, rnd(-0.6, 0.6)), MAT.Slate, GRIETA, FINO)
	end
end

-- 5) Losa funeraria biselada (a veces con una esquina rota)
local function tumbaLosa(m: Instance, cf: CFrame)
	P(m, "Base", V3(2.9, 0.4, 5.0), cf * CF(0, 0.2, -1.8), MAT.Slate, variar(PIEDRA_OSCURA, 0.05))
	local c = variar(PIEDRA_CLARA, 0.06)
	local losa = cf * CF(0, 0.4, -1.8) * ANG(rnd(-0.03, 0.03), 0, rnd(-0.04, 0.04))
	local rota = azar(0.4)
	if rota then
		P(m, "Losa", V3(2.5, 0.35, 3.4), losa * CF(0, 0.17, 0.6), MAT.Slate, c)
		P(m, "Losa", V3(1.4, 0.35, 1.2), losa * CF(-0.55, 0.17, -1.7), MAT.Slate, c)
		-- trozo de la esquina caido al lado
		P(m, "Esquina", V3(1.0, 0.35, 1.1), cf * CF(2.0, 0.25, -3.8) * ANG(0.25, 0.6, 0.1), MAT.Slate, c)
		P(m, "Rotura", V3(1.05, 0.05, 1.15), losa * CF(0.72, 0.03, -1.72), MAT.Ground, BARRO, FINO)
	else
		P(m, "Losa", V3(2.5, 0.35, 4.6), losa * CF(0, 0.17, 0), MAT.Slate, c)
		P(m, "Bisel", V3(2.1, 0.1, 4.2), losa * CF(0, 0.38, 0), MAT.Slate, variar(PIEDRA, 0.05))
	end
	P(m, "CruzLosa", V3(0.18, 0.08, 2.4), losa * CF(0, 0.43, 0.3), MAT.Slate, variar(PIEDRA_CLARA, 0.08), FINO)
	P(m, "CruzLosa", V3(1.2, 0.08, 0.18), losa * CF(0, 0.43, 0.9), MAT.Slate, variar(PIEDRA_CLARA, 0.08), FINO)
	-- pequena lapida a la cabecera
	local cab = cf * CF(0, 0.4, 0.55) * ANG(rnd(-0.1, 0.05), 0, rnd(-0.08, 0.08))
	P(m, "Cabecera", V3(1.6, 1.2, 0.35), cab * CF(0, 0.6, 0), MAT.Slate, c)
	gablete(m, "Cabecera", 1.6, 0.45, 0.35, cab * CF(0, 1.2, 0), MAT.Slate, c)
	grietaAzar(m, losa * CF(0, 0.36, 0) * ANG(-PI / 2, 0, 0), 2.0, 4.0, 0.07)
end

-- 6) Lapida partida (la mitad de arriba caida delante)
local function tumbaPartida(m: Instance, cf: CFrame)
	local y = basamento(m, cf, 2.4, 1.4, 1)
	local c = variar(PIEDRA, 0.07)
	local inc = cf * CF(0, y, 0) * ANG(rnd(-0.1, 0.05), 0, rnd(-0.08, 0.08))
	P(m, "Losa", V3(1.8, 1.1, 0.4), inc * CF(0, 0.55, 0), MAT.Slate, c)
	-- borde de rotura dentado
	for k = 0, 3 do
		P(m, "Rotura", V3(0.45, rnd(0.15, 0.45), 0.4), inc * CF(-0.675 + 0.45 * k, 1.1 + 0.08, 0) * ANG(0, 0, rnd(-0.5, 0.5)), MAT.Slate, c)
	end
	local caida = cf * CF(rnd(-0.4, 0.4), 0.22, -1.3) * ANG(-PI / 2 + rnd(-0.15, 0.15), rnd(-0.5, 0.5), rnd(-0.1, 0.1))
	P(m, "Caida", V3(1.8, 1.0, 0.4), caida * CF(0, 0.5, 0), MAT.Slate, c)
	gablete(m, "Caida", 1.8, 0.8, 0.4, caida * CF(0, 1.0, 0), MAT.Slate, c)
	musgo(m, inc * CF(0, 0.06, 0), 1.6, 0.5)
end

-- 7) Cruz de madera sobre tumulo
local function tumbaMadera(m: Instance, cf: CFrame)
	local madera = MADERA:Lerp(rgb(110, 92, 70), rnd(0, 1))
	local c = cf * ANG(rnd(-0.3, 0.3), 0, rnd(-0.3, 0.3))
	P(m, "Palo", V3(0.32, 3.2, 0.26), c * CF(0, 1.2, 0), MAT.WoodPlanks, madera)
	P(m, "Travesano", V3(1.6, 0.26, 0.22), c * CF(0, 2.0, -0.05) * ANG(0, 0, rnd(-0.15, 0.15)), MAT.WoodPlanks, madera)
	P(m, "Atadura", V3(0.38, 0.3, 0.32), c * CF(0, 2.0, 0), MAT.Fabric, rgb(70, 60, 46), FINO)
	local t = esfera(m, "Tumulo", V3(2.4, 0.7, 4.2), cf * CF(0, 0.05, -2.0), MAT.Ground, variar(TIERRA, 0.08), SIN_COLISION)
	t.CastShadow = false
end

local DISENOS = { tumbaArco, tumbaEscalonada, tumbaCelta, tumbaEstela, tumbaLosa, tumbaPartida, tumbaMadera }
local NOMBRES_DISENO = { "TumbaArco", "TumbaEscalonada", "TumbaCelta", "TumbaEstela", "TumbaLosa", "TumbaPartida", "TumbaMadera" }

local function construirTumbas(zona: Instance, solidos: { Instance }, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Tumbas")
	rng = Random.new(77)
	math.randomseed(77)
	-- (v2b) Cuadricula sobre TODO el interior (no por cuarteles: asi no queda ningun rincon de cesped vacio); se salta
	-- lo ocupado (panteones, arboles, faroles, camino, plaza, altar). La mitad norte mira al sur y viceversa.
	local puestas = 0
	local porDiseno: { number } = { 0, 0, 0, 0, 0, 0, 0 }
	local dentro = table.clone(solidos)
	table.insert(dentro, f)
	local X0, X1 = RECINTO.x0 + GRUESO_MURO + 3, RECINTO.x1 - GRUESO_MURO - 2
	local Z0, Z1 = RECINTO.z0 + GRUESO_MURO + 3, RECINTO.z1 - GRUESO_MURO - 2.5
	local filas = 0
	local z = Z0
	while z <= Z1 and filas < 20 do
		filas += 1
		local hacia = if z > Z_CAMINO then -1 else 1
		local x = X0 + rnd(0, 2)
		do
			while x <= X1 do
				local px, pz = x + rnd(-0.8, 0.8), z + rnd(-0.6, 0.6)
				local giro = rnd(-0.12, 0.12)
				-- la tumba (cabecera + tumulo delante) ocupa unos 3 x 6
				local centro = V3(px, 0, pz + hacia * 2)
				if puestas < 150 and azar(0.88) and hueco(dentro, centro, V3(3.4, 3, 6.2), giro) then
					local k = math.random(1, #DISENOS)
					if k == 5 and azar(0.4) then
						k = math.random(1, 4)
					end
					local m = Instance.new("Model")
					m.Name = NOMBRES_DISENO[k]
					m.Parent = f
					local base = CFrame.lookAt(V3(px, 0, pz), V3(px, 0, pz + hacia)) * ANG(0, giro, 0)
					DISENOS[k](m, base)
					if k ~= 5 and k ~= 7 then
						extrasTumba(m, base)
					end
					-- tierra o barro alrededor
					pintar(CF(px, 0, pz + hacia * 1.5), 4, 6, if azar(0.6) then MAT.Ground else MAT.Mud)
					puestas += 1
					porDiseno[k] += 1
				end
				x += rnd(5.5, 7.5)
			end
			z += rnd(8, 9.5)
		end
	end
	table.insert(informe, string.format("tumbas: %d (arco %d, escalonada %d, celta %d, estela %d, losa %d, partida %d, madera %d)", puestas, porDiseno[1], porDiseno[2], porDiseno[3], porDiseno[4], porDiseno[5], porDiseno[6], porDiseno[7]))
	return f
end

--------------------------------------------------------------------------------
-- Altar: estrado, runas, braseros, cruz y rosa
--------------------------------------------------------------------------------

local function construirRosa(padre: Instance, base: CFrame)
	-- base: punto del suelo, la flor mira a -Z de `base`
	local tallo = rgb(28, 42, 26)
	local negro = rgb(16, 8, 12)
	local negroRojo = rgb(38, 8, 14)
	local p1 = (base * CF(0, 0, 0)).Position
	local p2 = (base * CF(0.08, 0.75, -0.05)).Position
	local p3 = (base * CF(-0.04, 1.5, -0.12)).Position
	segmento(padre, "Rosa_Tallo1", p1, p2, 0.09, MAT.SmoothPlastic, tallo, FINO)
	segmento(padre, "Rosa_Tallo2", p2, p3, 0.08, MAT.SmoothPlastic, tallo, FINO)
	for i, t in ipairs({ 0.3, 0.6, 0.95, 1.25 }) do
		local lado = if i % 2 == 0 then 1 else -1
		P(padre, "Rosa_Espina", V3(0.05, 0.12, 0.05), base * CF(0.05 * lado, t, -0.03) * ANG(0, 0, lado * 0.9), MAT.SmoothPlastic, rgb(60, 40, 30), FINO)
	end
	for i, h in ipairs({ { 0.55, 1 }, { 0.95, -1 } }) do
		local cfHoja = base * CF(0.22 * h[2], h[1], -0.02) * ANG(0, 0, h[2] * -0.7) * ANG(0.35, 0, 0)
		P(padre, "Rosa_Hoja" .. i, V3(0.26, 0.42, 0.03), cfHoja, MAT.SmoothPlastic, rgb(30, 52, 30), FINO)
		P(padre, "Rosa_Nervio" .. i, V3(0.02, 0.38, 0.035), cfHoja, MAT.SmoothPlastic, rgb(20, 34, 20), FINO)
	end
	local cfFlor = CFrame.lookAt(p3, p3 + (p3 - p2).Unit) * ANG(-PI / 2, 0, 0)
	for k = 0, 4 do
		P(padre, "Rosa_Sepalo", V3(0.06, 0.26, 0.03), cfFlor * ANG(0, k * 2 * PI / 5, 0) * CF(0, 0.02, -0.1) * ANG(-0.9, 0, 0), MAT.SmoothPlastic, tallo, FINO)
	end
	esfera(padre, "Rosa_Capullo", V3(0.22, 0.3, 0.22), cfFlor * CF(0, 0.2, 0), MAT.SmoothPlastic, negro, FINO)
	local vueltas = {
		{ n = 4, r = 0.09, alto = 0.32, abre = 0.25, tam = V3(0.22, 0.3, 0.04) },
		{ n = 5, r = 0.15, alto = 0.3, abre = 0.55, tam = V3(0.28, 0.34, 0.04) },
		{ n = 6, r = 0.22, alto = 0.24, abre = 0.95, tam = V3(0.32, 0.34, 0.04) },
	}
	for v, vuelta in ipairs(vueltas) do
		for k = 0, vuelta.n - 1 do
			local a = k * 2 * PI / vuelta.n + v * 0.6
			local cfP = cfFlor * ANG(0, a, 0) * CF(0, vuelta.alto, -vuelta.r) * ANG(-vuelta.abre, 0, 0)
			P(padre, "Rosa_Petalo", vuelta.tam, cfP, MAT.SmoothPlastic, if (k + v) % 2 == 0 then negro else negroRojo, FINO)
		end
	end
	for i = 1, 3 do
		P(padre, "Rosa_PetaloCaido", V3(0.24, 0.02, 0.2), base * CF(rnd(-0.5, 0.5), 0.02, rnd(-0.6, 0.1)) * ANG(0, rnd(0, PI), 0), MAT.SmoothPlastic, if i % 2 == 0 then negro else negroRojo, FINO)
	end
end

-- Octogono regular de apotema `a`: dos rectangulos en cruz y cuatro cunas en las esquinas (dos cuadrados girados 45
-- grados darian una estrella de 8 puntas)
local function octogono(padre: Instance, nombre: string, centro: Vector3, a: number, y0: number, alto: number, material: Enum.Material, color: Color3)
	local h = a * math.tan(PI / 8) -- medio lado
	local base = CF(centro.X, y0 + alto / 2, centro.Z)
	P(padre, nombre, V3(2 * a, alto, 2 * h), base, material, color)
	P(padre, nombre, V3(2 * h, alto, 2 * a), base, material, color)
	local L = a - h
	local c = (a + h) / 2
	for k = 0, 3 do
		-- triangulo rectangulo con el angulo recto en la esquina interior (h, h) del cuadrante
		local giro = ANG(0, k * PI / 2, 0)
		cuna(padre, nombre, V3(alto, L, L), base * giro * CF(c, 0, c) * ANG(0, PI, 0) * ANG(0, 0, PI / 2), material, color)
	end
end

-- Bloque de piedra con las aristas verticales desgastadas: nucleo + cantos por tramos (faltan algunos)
local function sillarDesgastado(padre: Instance, nombre: string, cf: CFrame, tam: Vector3, color: Color3, vertical: boolean)
	local canto = 0.22
	local nucleo = if vertical then V3(tam.X - canto * 2, tam.Y, tam.Z - canto * 2) else V3(tam.X, tam.Y - canto * 2, tam.Z - canto * 2)
	P(padre, nombre, nucleo, cf, MAT.Slate, color)
	-- relleno interior para que no se vea hueco donde falta un canto
	P(padre, nombre .. "Alma", if vertical then V3(tam.X - 0.02, tam.Y, tam.Z - canto * 2) else V3(tam.X, tam.Y - 0.02, tam.Z - canto * 2), cf, MAT.Slate, color)
	P(padre, nombre .. "Alma", if vertical then V3(tam.X - canto * 2, tam.Y, tam.Z - 0.02) else V3(tam.X, tam.Y - canto * 2, tam.Z - 0.02), cf, MAT.Slate, color)
	local largo = if vertical then tam.Y else tam.X
	local tramos = math.max(2, math.floor(largo / 1.1))
	for _, s1 in ipairs({ -1, 1 }) do
		for _, s2 in ipairs({ -1, 1 }) do
			for k = 0, tramos - 1 do
				local l = largo / tramos
				local t = -largo / 2 + l * (k + 0.5)
				if azar(0.2) then
					-- muesca: falta el canto y asoma la piedra oscura de dentro
					local cfM = if vertical then cf * CF(s1 * (tam.X / 2 - canto * 0.8), t, s2 * (tam.Z / 2 - canto * 0.8)) else cf * CF(t, s1 * (tam.Y / 2 - canto * 0.8), s2 * (tam.Z / 2 - canto * 0.8))
					P(padre, "Cruz_Muesca", V3(canto * 0.5, canto * 0.5, canto * 0.5) + (if vertical then V3(0, l * 0.8, 0) else V3(l * 0.8, 0, 0)), cfM, MAT.Slate, GRIETA, FINO)
				else
					local cfC = if vertical then cf * CF(s1 * (tam.X / 2 - canto / 2), t, s2 * (tam.Z / 2 - canto / 2)) else cf * CF(t, s1 * (tam.Y / 2 - canto / 2), s2 * (tam.Z / 2 - canto / 2))
					local tamC = if vertical then V3(canto, l - rnd(0, 0.12), canto) else V3(l - rnd(0, 0.12), canto, canto)
					P(padre, nombre .. "Canto", tamC, cfC, MAT.Slate, variar(color, 0.05))
				end
			end
		end
	end
end

local function construirAltar(zona: Instance, informe: { string }): (Model, Folder)
	local estrado = nuevaCarpeta(zona, "EstradoAltar")
	local viejo = zona:FindFirstChild("AltarCruzRosa")
	if viejo then
		viejo:Destroy()
	end
	rng = Random.new(4242)
	local A = ALTAR
	-- estrado octogonal de tres gradas
	local gradas = { { a = 13, h = 1.35 }, { a = 10.4, h = 1.35 }, { a = 8, h = 1.3 } }
	local y = 0
	for i, gr in ipairs(gradas) do
		octogono(estrado, "Grada" .. i, A, gr.a, y, gr.h, MAT.Slate, if i % 2 == 0 then PIEDRA else PIEDRA_OSCURA)
		octogono(estrado, "Remate" .. i, A, gr.a + 0.15, y + gr.h - 0.25, 0.25, MAT.Slate, PIEDRA_CLARA)
		y += gr.h
	end
	local alturaCima = y
	-- escalinata al oeste con zancas
	local n = 6
	local huella = 1.15
	local xFin = A.X - gradas[3].a + 0.5
	for k = 1, n do
		-- peldano k: de su borde delantero hasta el estrado (se solapan, sin huecos)
		local h = alturaCima * k / n
		local ancho = huella * (n - k + 1)
		P(estrado, "Peldano", V3(ancho, h, 6), CF(xFin - ancho / 2, h / 2, A.Z), MAT.Slate, variar(PIEDRA_CLARA, 0.04))
	end
	-- pretiles a los lados de la escalinata: escalonados como los peldanos (sin tablones inclinados)
	for _, s in ipairs({ -1, 1 }) do
		for k = 1, n do
			local h = alturaCima * k / n + 0.5
			local x = xFin - (n - k) * huella - huella / 2
			P(estrado, "Pretil", V3(huella + 0.02, h, 0.7), CF(x, h / 2, A.Z + s * 3.35), MAT.Slate, variar(PIEDRA_OSCURA, 0.04))
		end
	end
	-- grietas y barro en las gradas
	for _ = 1, 6 do
		local ang = rnd(0, 2 * PI)
		local r = rnd(8.5, 12.5)
		local p = A + V3(math.cos(ang) * r, 0, math.sin(ang) * r)
		P(estrado, "Grieta", V3(rnd(1.2, 2.4), 0.06, 0.09), CF(p.X, if r > 10.4 then 1.36 else 2.71, p.Z) * ANG(0, rnd(0, PI), 0), MAT.Slate, GRIETA, FINO)
	end
	-- anillo de runas (las enciende SistemaCura durante el ritual: nombres Luz_Runas_*)
	for k = 1, 16 do
		local ang = (k - 0.5) * 2 * PI / 16
		local p = A + V3(math.cos(ang) * 6.3, 0, math.sin(ang) * 6.3)
		P(estrado, "Luz_Runas_" .. k, V3(0.9, 0.06, 0.38), CF(p.X, alturaCima + 0.03, p.Z) * ANG(0, -ang + PI / 2, 0), MAT.Neon, rgb(84, 196, 210), { CanCollide = false, CanQuery = false, Transparency = 0.25 })
	end
	-- braseros en la primera grada (no en la escalinata)
	for _, grados in ipairs({ 45, 135, 225, 315 }) do
		local ang = math.rad(grados)
		local p = A + V3(math.cos(ang) * 11.7, 0, math.sin(ang) * 11.7)
		local b = CF(p.X, 1.35, p.Z)
		P(estrado, "PieBrasero", V3(1.3, 2.4, 1.3), b * CF(0, 1.2, 0), MAT.Slate, PIEDRA_OSCURA)
		P(estrado, "PieBrasero", V3(1.6, 0.35, 1.6), b * CF(0, 2.45, 0), MAT.Slate, PIEDRA_CLARA)
		local cuenco = cil(estrado, "Brasero", 0.6, 1.5, b * CF(0, 2.9, 0) * ANG(0, 0, PI / 2), MAT.CorrodedMetal, HIERRO)
		local brasas = esfera(estrado, "Brasas", V3(1.1, 0.3, 1.1), b * CF(0, 3.2, 0), MAT.Neon, rgb(255, 110, 40), FINO)
		local fuego = Instance.new("Fire")
		fuego.Size = 3
		fuego.Heat = 7
		fuego.Color = rgb(255, 120, 40)
		fuego.SecondaryColor = rgb(120, 30, 10)
		fuego.Parent = brasas
		local luz = Instance.new("PointLight")
		luz.Color = rgb(255, 140, 70)
		luz.Brightness = 0.6
		luz.Range = 10
		luz.Shadows = false
		luz.Parent = cuenco
	end

	-- CRUZ de invocacion sobre pedestal escalonado agrietado (los nombres Cruz_* los usa SistemaCura en el ritual)
	local altar = Instance.new("Model")
	altar.Name = "AltarCruzRosa"
	altar.Parent = zona
	local base = CFrame.lookAt(V3(A.X, alturaCima, A.Z), V3(A.X - 1, alturaCima, A.Z)) -- frente -Z local = oeste
	local escalones = { { 4.8, 0.7 }, { 3.8, 0.7 }, { 2.8, 0.9 } }
	local yp = 0
	local peanaSup: BasePart? = nil
	for i, e in ipairs(escalones) do
		local p = P(altar, if i == 3 then "Cruz_Base" else "Cruz_Peana" .. i, V3(e[1], e[2], e[1]), base * CF(0, yp + e[2] / 2, 0), MAT.Slate, if i == 2 then PIEDRA else PIEDRA_OSCURA)
		-- esquinas rotas y grietas en el pedestal
		local sx, sz = if azar(0.5) then 1 else -1, if azar(0.5) then 1 else -1
		P(altar, "Cruz_Muesca", V3(0.5, e[2] * 0.9, 0.5), base * CF(sx * (e[1] / 2 - 0.15), yp + e[2] / 2, sz * (e[1] / 2 - 0.15)) * ANG(0, PI / 4, 0), MAT.Slate, GRIETA, FINO)
		grieta(altar, base * CF(0, yp, -e[1] / 2 - 0.005), { Vector2.new(rnd(-1, 1), e[2]), Vector2.new(rnd(-1, 1), e[2] * 0.5), Vector2.new(rnd(-1, 1), 0.05) }, 0.08)
		yp += e[2]
		peanaSup = p
	end
	-- fuste y brazo con aristas desgastadas
	local ALTO = 10.5
	local yF = yp + ALTO / 2
	sillarDesgastado(altar, "Cruz_Fuste", base * CF(0, yF, 0), V3(1.5, ALTO, 1.2), PIEDRA, true)
	local yBrazo = yp + ALTO * 0.7
	sillarDesgastado(altar, "Cruz_Brazo", base * CF(0, yBrazo, 0), V3(6.2, 1.4, 1.2), PIEDRA, false)
	-- remates
	for _, s in ipairs({ -1, 1 }) do
		P(altar, "Cruz_Remate", V3(0.7, 1.75, 1.35), base * CF(s * 3.25, yBrazo, 0), MAT.Slate, PIEDRA_OSCURA)
	end
	P(altar, "Cruz_RemateSup", V3(1.85, 0.7, 1.35), base * CF(0, yp + ALTO + 0.3, 0), MAT.Slate, PIEDRA_OSCURA)
	-- disco celta con aro de hierro
	local aro = cil(altar, "Cruz_Aro", 0.9, 4.6, base * CF(0, yBrazo, 0) * ANG(0, PI / 2, 0), MAT.CorrodedMetal, HIERRO)
	local _ = aro
	cil(altar, "Cruz_AroHueco", 1.0, 3.9, base * CF(0, yBrazo, 0) * ANG(0, PI / 2, 0), MAT.Slate, PIEDRA)
	-- flejes de hierro oxidado con remaches
	for i, yy in ipairs({ yp + 1.7, yp + 4.2, yBrazo - 1.3 }) do
		P(altar, "Cruz_Fleje" .. i, V3(1.62, 0.28, 1.32), base * CF(0, yy, 0), MAT.CorrodedMetal, OXIDO)
		for _, s in ipairs({ -0.45, 0.45 }) do
			esfera(altar, "Cruz_Remache", V3(0.12, 0.12, 0.12), base * CF(s, yy, -0.67), MAT.CorrodedMetal, HIERRO, FINO)
		end
	end
	for _, s in ipairs({ -2.6, 2.6 }) do
		P(altar, "Cruz_FlejeBrazo", V3(0.28, 1.52, 1.32), base * CF(s, yBrazo, 0), MAT.CorrodedMetal, OXIDO)
	end
	-- grietas profundas en el fuste y los brazos (delante y detras) y hendiduras
	for _, cara in ipairs({ -1, 1 }) do
		local caraCf = base * CF(0, 0, cara * 0.61) * (if cara > 0 then ANG(0, PI, 0) else CFrame.identity)
		grieta(altar, caraCf, { Vector2.new(0.1, yp + 9.8), Vector2.new(-0.25, yp + 8.6), Vector2.new(0.2, yp + 7.6), Vector2.new(-0.15, yp + 6.4), Vector2.new(0.3, yp + 5.2) }, 0.12)
		grieta(altar, caraCf, { Vector2.new(-0.4, yp + 3.6), Vector2.new(0.15, yp + 2.6), Vector2.new(-0.2, yp + 1.4) }, 0.1)
		grieta(altar, caraCf, { Vector2.new(-2.9, yBrazo + 0.3), Vector2.new(-2.1, yBrazo - 0.1), Vector2.new(-1.4, yBrazo + 0.25), Vector2.new(-0.9, yBrazo - 0.2) }, 0.1)
		grieta(altar, caraCf, { Vector2.new(2.9, yBrazo - 0.3), Vector2.new(2.2, yBrazo + 0.2), Vector2.new(1.6, yBrazo - 0.15) }, 0.09)
	end
	for _, h in ipairs({ { 0.76, yp + 5.8 }, { -0.76, yp + 3.0 }, { 0.76, yBrazo + 1.6 } }) do
		cuna(altar, "Cruz_Hendidura", V3(0.3, 0.9, 0.5), base * CF(h[1], h[2], 0) * ANG(0, if h[1] > 0 then -PI / 2 else PI / 2, 0), MAT.Slate, GRIETA, FINO)
	end
	-- musgo en las superficies altas
	musgo(altar, base * CF(1.8, yBrazo + 0.72, 0), 1.2, 0.9)
	musgo(altar, base * CF(-2.2, yBrazo + 0.72, 0.1), 0.8, 0.7)
	musgo(altar, base * CF(0, yp + 0.02, 0.4), 1.8, 1.2)
	-- velas derretidas en las peanas
	for i, p in ipairs({ { -2.1, -2.05 }, { 2.0, -2.1 }, { -2.1, 2.0 }, { 1.6, 1.8 } }) do
		local h = rnd(0.35, 0.8)
		cil(altar, "Vela" .. i, h, 0.24, base * CF(p[1], 0.7 + h / 2, p[2]) * ANG(0, 0, PI / 2), MAT.SmoothPlastic, rgb(214, 206, 186), FINO)
	end
	-- parterre de tierra oscura delante de la cruz, con un cerco de piedras, y la ROSA NEGRA
	local parterre = base * CF(0, 0, -3.35)
	cil(altar, "Rosa_Parterre", 0.35, 2.4, parterre * CF(0, 0.15, 0) * ANG(0, 0, PI / 2), MAT.Ground, BARRO)
	for k = 0, 9 do
		local a = k * 2 * PI / 10
		local s = rnd(0.3, 0.45)
		P(altar, "Rosa_Cerco", V3(s, s * 0.7, s * 1.2), parterre * CF(math.cos(a) * 1.25, s * 0.3, math.sin(a) * 1.25) * ANG(0, -a, rnd(-0.2, 0.2)), MAT.Slate, variar(PIEDRA_OSCURA, 0.1), FINO)
	end
	for k = 1, 4 do
		P(altar, "Rosa_HojaSeca", V3(0.3, 0.02, 0.18), parterre * CF(rnd(-0.8, 0.8), 0.34, rnd(-0.8, 0.8)) * ANG(0, rnd(0, PI), 0), MAT.SmoothPlastic, rgb(70, 46, 30), FINO)
	end
	construirRosa(altar, parterre * CF(0, 0.32, 0) * ANG(0, 0.4, 0))

	-- prompt del ritual (logica en SistemaCura: solo de noche y con el Libro de los Muertos)
	local soporte = peanaSup :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "InvocarAltar"
	prompt.ActionText = "Invocar"
	prompt.ObjectText = "Altar de la Cruz y la Rosa Negra"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = soporte
	local luz = Instance.new("PointLight")
	luz.Color = rgb(120, 30, 50)
	luz.Brightness = 0.25
	luz.Range = 5
	luz.Shadows = false
	luz.Parent = soporte
	altar.PrimaryPart = soporte
	altar:SetAttribute("Indestructible", true)

	-- tierra y barro alrededor del estrado
	pintarCirculo(A, 15, MAT.Mud)
	table.insert(informe, string.format("altar: estrado de 3 gradas con escalinata, 16 runas y 4 braseros; cruz agrietada (y = %.2f) con parterre y rosa negra; prompt InvocarAltar", alturaCima))
	return altar, estrado
end

--------------------------------------------------------------------------------
-- Faroles de forja
--------------------------------------------------------------------------------

-- (2026-12-10) Luz de los faroles: antes una sola PointLight azulada (Brightness 0.55, Range 13) que apenas se notaba.
-- Ahora luz BLANCA fria en dos partes: halo alrededor del fanal (PointLight) y un foco hacia abajo (SpotLight) que
-- dibuja un circulo de luz en el suelo bajo el farol; la llama es mas blanca y algo mayor. Los alcances son
-- absolutos (atributo RangoFijo: el escalado de la zona no los multiplica) y la funcion es idempotente: la usan el
-- constructor y ZonaCementerio.mejorarFaroles() para los faroles ya construidos.
local LUZ_FAROL = rgb(232, 240, 255)
local function luzFarol(llama: BasePart)
	for _, hijo in ipairs(llama:GetChildren()) do
		if hijo:IsA("Light") then
			hijo:Destroy()
		end
	end
	llama.Material = MAT.Neon
	llama.Color = rgb(236, 244, 255)
	-- algo mayor (x1.3) respecto a su tamano original, que se recuerda para no crecer en cada llamada
	local tamBase = llama:GetAttribute("TamBase")
	if typeof(tamBase) ~= "Vector3" then
		tamBase = llama.Size
		llama:SetAttribute("TamBase", tamBase)
	end
	llama.Size = (tamBase :: Vector3) * 1.3
	local halo = Instance.new("PointLight")
	halo.Name = "LuzFarol"
	halo.Color = LUZ_FAROL
	halo.Brightness = 2.2
	halo.Range = 22
	halo.Shadows = false -- con sombras el propio fanal (tejadillo y marco) taparia la luz
	halo:SetAttribute("RangoFijo", true)
	halo.Parent = llama
	local foco = Instance.new("SpotLight")
	foco.Name = "FocoFarol"
	foco.Color = LUZ_FAROL
	foco.Face = Enum.NormalId.Bottom
	foco.Angle = 115
	foco.Brightness = 3.2
	foco.Range = 30
	foco.Shadows = false
	foco:SetAttribute("RangoFijo", true)
	foco.Parent = llama
end

local function farol(padre: Instance, base: CFrame)
	local m = Instance.new("Model")
	m.Name = "FarolForja"
	m.Parent = padre
	local negro = rgb(40, 38, 42)
	P(m, "Basa", V3(1.7, 0.5, 1.7), base * CF(0, 0.25, 0), MAT.Slate, PIEDRA_OSCURA)
	P(m, "Basa", V3(1.2, 0.6, 1.2), base * CF(0, 0.8, 0), MAT.Slate, PIEDRA)
	P(m, "Basa", V3(0.8, 0.3, 0.8), base * CF(0, 1.25, 0), MAT.Slate, PIEDRA_CLARA)
	local ALTO = 7.4
	P(m, "Poste", V3(0.32, ALTO - 1.4, 0.32), base * CF(0, 1.4 + (ALTO - 1.4) / 2, 0), MAT.CorrodedMetal, negro)
	for _, y in ipairs({ 1.6, 3.2, ALTO - 0.4 }) do
		cil(m, "Anillo", 0.18, 0.5, base * CF(0, y, 0) * ANG(0, 0, PI / 2), MAT.CorrodedMetal, OXIDO_OSCURO, FINO)
	end
	-- brazo curvo (cuarto de circulo) y voluta
	local puntos: { Vector3 } = {}
	for k = 0, 6 do
		local a = (PI / 2) * k / 6
		table.insert(puntos, (base * CF(0, ALTO - 0.9 + math.sin(a) * 0.9, -(1 - math.cos(a)) * 1.5)).Position)
	end
	for k = 1, #puntos - 1 do
		barra(m, "Brazo", puntos[k], puntos[k + 1], 0.16, MAT.CorrodedMetal, negro, FINO)
	end
	barra(m, "Brazo", puntos[#puntos], (base * CF(0, ALTO, -1.75)).Position, 0.16, MAT.CorrodedMetal, negro, FINO)
	for k = 0, 4 do
		local a = PI * k / 4
		local q = base * CF(0, ALTO - 1.6 + math.sin(a) * 0.35, -0.45 - math.cos(a) * 0.35)
		esfera(m, "Voluta", V3(0.12, 0.12, 0.12), q, MAT.CorrodedMetal, negro, FINO)
	end
	-- fanal: tejadillo, marco, cristales y llama
	local f = base * CF(0, ALTO - 1.0, -1.75)
	P(m, "Colgador", V3(0.06, 0.45, 0.06), f * CF(0, 0.85, 0), MAT.CorrodedMetal, negro, FINO)
	P(m, "Tejadillo", V3(0.95, 0.18, 0.95), f * CF(0, 0.6, 0), MAT.CorrodedMetal, negro, FINO)
	P(m, "Tejadillo", V3(0.6, 0.18, 0.6), f * CF(0, 0.74, 0) * ANG(0, PI / 4, 0), MAT.CorrodedMetal, negro, FINO)
	esfera(m, "Pinaculo", V3(0.16, 0.16, 0.16), f * CF(0, 0.88, 0), MAT.CorrodedMetal, OXIDO, FINO)
	P(m, "Fondo", V3(0.8, 0.14, 0.8), f * CF(0, -0.55, 0), MAT.CorrodedMetal, negro, FINO)
	for _, s in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
		P(m, "Marco", V3(0.07, 1.05, 0.07), f * CF(s[1] * 0.34, 0, s[2] * 0.34), MAT.CorrodedMetal, negro, FINO)
	end
	for k = 0, 3 do
		P(m, "Cristal", V3(0.62, 0.95, 0.04), f * ANG(0, k * PI / 2, 0) * CF(0, 0, -0.34), MAT.Glass, rgb(214, 224, 240), { CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.55 })
	end
	local llama = esfera(m, "Llama", V3(0.18, 0.28, 0.18), f * CF(0, -0.15, 0), MAT.Neon, rgb(200, 215, 255), FINO)
	luzFarol(llama)
end

-- (2026-12-10) Aplica la luz nueva a todos los FarolForja ya construidos (dentro del recinto y en los caminos).
-- Command Bar, idempotente, con Ctrl+Z:
--   require(game.ServerStorage.HerramientasMapa.ZonaCementerio).mejorarFaroles()
function ZonaCementerio.mejorarFaroles(): string
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local zona = mapa and mapa:FindFirstChild("ZonaCementerio")
	if not zona then
		return "[ZonaCementerio] No hay MapaMedieval.ZonaCementerio"
	end
	local grabacion = ChangeHistoryService:TryBeginRecording("MejorarFarolesCementerio")
	local n = 0
	for _, d in ipairs(zona:GetDescendants()) do
		if d:IsA("Model") and d.Name == "FarolForja" then
			local llama = d:FindFirstChild("Llama", true)
			if llama and llama:IsA("BasePart") then
				-- la llama crece desde su centro: se conserva la posicion
				local cf = llama.CFrame
				luzFarol(llama)
				llama.CFrame = cf
				n += 1
			end
		end
	end
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
	end
	return string.format("[ZonaCementerio] %d faroles con luz blanca nueva (halo + foco al suelo)", n)
end

local function construirFaroles(zona: Instance, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Faroles")
	-- solo en puntos clave; el fanal cuelga hacia el camino
	-- (los de los caminos de fuera los pone construirExterior, ya en coordenadas del mundo)
	local sitios = {
		{ V3(368.5, 0, -119.5), V3(368.5, 0, -127.5) }, -- entrada (norte)
		{ V3(368.5, 0, -135.5), V3(368.5, 0, -127.5) }, -- entrada (sur)
		{ V3(418, 0, -122.8), V3(418, 0, -127.5) }, -- camino interior
		{ V3(449, 0, -137.5), V3(455, 0, -131) }, -- entrada a la plaza
	}
	for _, s in ipairs(sitios) do
		local p, mira = s[1], s[2]
		farol(f, CFrame.lookAt(p, V3(mira.X, 0, mira.Z)))
	end
	return f
end

--------------------------------------------------------------------------------
-- Camino interior, plaza, arboles muertos y ambiente
--------------------------------------------------------------------------------

local function arbolMuerto(padre: Instance, cf: CFrame, escala: number)
	local m = Instance.new("Model")
	m.Name = "ArbolMuerto"
	m.Parent = padre
	local corteza = rgb(64, 58, 52)
	local corteza2 = rgb(46, 42, 40)
	local p = cf.Position
	local dir = V3(rnd(-0.2, 0.2), 1, rnd(-0.2, 0.2)).Unit
	local grosor = 1.5 * escala
	local puntos = { p }
	for i = 1, 5 do
		dir = (dir + V3(rnd(-0.45, 0.45), 0.3, rnd(-0.45, 0.45))).Unit
		local siguiente = p + dir * (2.4 * escala)
		segmento(m, "Tronco", p, siguiente, grosor, MAT.Wood, if i % 2 == 0 then corteza else corteza2)
		table.insert(puntos, siguiente)
		p = siguiente
		grosor *= 0.8
	end
	for k = 0, 3 do
		local a = k * PI / 2 + rnd(-0.4, 0.4)
		local base = cf.Position
		segmento(m, "Raiz", base + V3(0, 0.3, 0), base + V3(math.cos(a) * 2.2 * escala, -0.2, math.sin(a) * 2.2 * escala), 0.55 * escala, MAT.Wood, corteza2, SIN_COLISION)
	end
	for i = 3, #puntos do
		for _ = 1, 2 do
			local origen = puntos[i]
			local d = (V3(rnd(-1, 1), rnd(0.1, 0.7), rnd(-1, 1))).Unit
			local fin = origen + d * rnd(2.2, 3.6) * escala
			segmento(m, "Rama", origen, fin, 0.4 * escala, MAT.Wood, corteza, SIN_COLISION)
			local d2 = (d + V3(rnd(-0.8, 0.8), rnd(-0.2, 0.6), rnd(-0.8, 0.8))).Unit
			segmento(m, "Ramita", fin, fin + d2 * rnd(1.0, 1.8) * escala, 0.2 * escala, MAT.Wood, corteza2, FINO)
		end
	end
end

local function muroRoto(padre: Instance, cf: CFrame, largo: number)
	local m = Instance.new("Model")
	m.Name = "MuroRoto"
	m.Parent = padre
	local x = -largo / 2
	while x < largo / 2 do
		local l = rnd(1.4, 2.4)
		local alto = rnd(0.8, 2.6)
		if rng:NextNumber() > 0.18 then
			P(m, "Bloque", V3(l, alto, 1.3), cf * CF(x + l / 2, alto / 2 - 0.1, 0) * ANG(rnd(-0.05, 0.05), rnd(-0.08, 0.08), rnd(-0.05, 0.05)), MAT.Cobblestone, PIEDRA:Lerp(PIEDRA_OSCURA, rnd(0, 1)))
			if alto > 1.8 and azar(0.5) then
				musgo(m, cf * CF(x + l / 2, alto - 0.08, 0), l * 0.7, 1.0)
			end
		else
			P(m, "Caida", V3(l * 0.7, 0.6, 0.9), cf * CF(x + l / 2, 0.2, rnd(-1.6, 1.6)) * ANG(0.2, rnd(0, PI), 0.1), MAT.Cobblestone, PIEDRA_OSCURA)
		end
		x += l
	end
end

local function construirSuelos(zona: Instance, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Suelos")
	rng = Random.new(909)
	-- camino interior: tierra y losas irregulares
	pintar(CF(410, 0, Z_CAMINO), 76, 6, MAT.Ground)
	local x = RECINTO.x0 + 2.5
	local losas = 0
	while x < PLAZA.X - RADIO_PLAZA + 1 do
		for _, dz in ipairs({ -1.4, 1.4 }) do
			if azar(0.8) then
				P(f, "Losa", V3(rnd(1.5, 2.1), 0.3, rnd(1.4, 1.9)), CF(x + rnd(-0.3, 0.3), 0.03, Z_CAMINO + dz + rnd(-0.3, 0.3)) * ANG(0, rnd(-0.25, 0.25), 0), MAT.Slate, variar(PIEDRA, 0.1), { CanCollide = false })
				losas += 1
			end
		end
		x += rnd(2.0, 2.5)
	end
	-- plaza: tierra con un borde de barro y algunas losas sueltas
	pintarCirculo(PLAZA, RADIO_PLAZA + 1.5, MAT.Mud)
	pintarCirculo(PLAZA, RADIO_PLAZA - 1.5, MAT.Ground)
	for _ = 1, 14 do
		local a, r = rnd(0, 2 * PI), rnd(2, RADIO_PLAZA - 2)
		P(f, "LosaPlaza", V3(rnd(1.4, 2.4), 0.3, rnd(1.4, 2.4)), CF(PLAZA.X + math.cos(a) * r, 0.03, PLAZA.Z + math.sin(a) * r) * ANG(0, rnd(0, PI), 0), MAT.Slate, variar(PIEDRA, 0.1), { CanCollide = false })
	end
	table.insert(informe, string.format("suelos: camino interior de tierra con %d losas y plaza de tierra y barro", losas))
	return f
end

local function ambiente(padre: Instance)
	local f = nuevaCarpeta(padre, "Ambiente")
	local function emisor(nombre: string, centro: Vector3, tam: Vector3): BasePart
		return P(f, nombre, tam, CF(centro), MAT.SmoothPlastic, Color3.new(1, 1, 1), {
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
	local function particulas(p: BasePart, props: Props)
		local e = Instance.new("ParticleEmitter")
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		for k, v in pairs(props) do
			(e :: any)[k] = v
		end
		e.Parent = p
	end
	for i, c in ipairs({ V3(405, 0.2, -100), V3(405, 0.2, -155), V3(445, 0.2, -95), V3(445, 0.2, -165), V3(485, 0.2, -100), V3(485, 0.2, -158), V3(470, 0.2, -128), V3(375, 0.2, -127) }) do
		local p = emisor("Niebla" .. i, c, V3(34, 0.2, 32))
		particulas(p, {
			Name = "NieblaBaja",
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(rgb(120, 128, 142), rgb(96, 104, 120)),
			LightInfluence = 1,
			Rate = 0.6,
			Lifetime = NumberRange.new(10, 14),
			Speed = NumberRange.new(0.1, 0.4),
			SpreadAngle = Vector2.new(180, 3),
			Acceleration = V3(0.2, -0.02, 0.08),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3.5), NumberSequenceKeypoint.new(1, 6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.93), NumberSequenceKeypoint.new(0.75, 0.94), NumberSequenceKeypoint.new(1, 1) }),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-6, 6),
		})
	end
	for i, c in ipairs({ V3(420, 5, -110), V3(420, 5, -150), V3(470, 5, -110), V3(470, 5, -150) }) do
		local p = emisor("Polvo" .. i, c, V3(40, 6, 36))
		particulas(p, {
			Name = "Polvo",
			Color = ColorSequence.new(rgb(200, 196, 180)),
			LightInfluence = 1,
			Rate = 4,
			Lifetime = NumberRange.new(5, 8),
			Speed = NumberRange.new(0.1, 0.4),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.08),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		})
		local h = emisor("Hojas" .. i, c + V3(0, 9, 0), V3(40, 1, 36))
		particulas(h, {
			Name = "HojasSecas",
			Color = ColorSequence.new(rgb(130, 78, 34), rgb(96, 62, 34)),
			LightInfluence = 1,
			Rate = 1.4,
			Lifetime = NumberRange.new(6, 9),
			Speed = NumberRange.new(0.5, 1.5),
			EmissionDirection = Enum.NormalId.Bottom,
			SpreadAngle = Vector2.new(40, 40),
			Acceleration = V3(0.8, -1.2, 0.4),
			Drag = 0.6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-120, 120),
			Size = NumberSequence.new(0.22),
			Squash = NumberSequence.new(0.6),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.1), NumberSequenceKeypoint.new(0.9, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		})
	end
end

local function construirArboles(zona: Instance, solidos: { Instance }, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Arboles")
	rng = Random.new(5150)
	local dentro = table.clone(solidos)
	table.insert(dentro, f)
	local puestos = 0
	-- dentro del recinto (coordenadas base; los de fuera, construirExterior)
	local sitios = {
		V3(380.5, 0, -81), V3(514, 0, -81), V3(381, 0, -174), V3(513, 0, -174), V3(418, 0, -107), V3(452, 0, -168),
	}
	for _, p in ipairs(sitios) do
		if hueco(dentro, p, V3(3.2, 4, 3.2), 0) then
			arbolMuerto(f, CF(p) * ANG(0, rnd(0, 2 * PI), 0), rnd(0.9, 1.2))
			puestos += 1
		end
	end
	table.insert(informe, string.format("arboles muertos dentro: %d", puestos))
	return f
end

-- Fuera del recinto, YA EN COORDENADAS DEL MUNDO (despues de escalar): arboles muertos y muretes rotos junto a la
-- entrada y los caminos, y los faroles del inicio del ramal y del desvio a las aranas (escala x ESCALA).
local function construirExterior(zona: Instance, mapa: Instance, informe: { string }): Folder
	local f = nuevaCarpeta(zona, "Exterior")
	rng = Random.new(6161)
	local e = ZonaCementerio.ESCALA
	local dentro: { Instance } = { f }
	for _, nombre in ipairs({ "Muros", "Panteones", "Tumbas", "Arboles", "Faroles", "EstradoAltar" }) do
		local c = zona:FindFirstChild(nombre)
		if c then
			table.insert(dentro, c)
		end
	end
	local caminos = mapa:FindFirstChild("Caminos")
	if caminos then
		table.insert(dentro, caminos)
	end
	local arboles = 0
	for _, p in ipairs({ V3(312, 0, -48), V3(300, 0, -148), V3(318, 0, -232), V3(372, 0, -205), V3(520, 0, -200), V3(470, 0, -205), V3(402, 0, -6), V3(355, 0, -8) }) do
		if hueco(dentro, p, V3(3.5, 4, 3.5) * e, 0) then
			arbolMuerto(f, CF(p) * ANG(0, rnd(0, 2 * PI), 0), rnd(0.9, 1.2) * e)
			arboles += 1
		end
	end
	local muretes = 0
	for _, m in ipairs({ { V3(306, 0, -168), 0.05, 10 }, { V3(312, 0, -60), -0.1, 8 }, { V3(395, 0, -200), 0.55, 9 } }) do
		local p = m[1] :: Vector3
		local giro = (m[2] :: number) + PI / 2
		if hueco(dentro, p, V3(2.5, 3, (m[3] :: number) * e), giro) then
			local mf = Instance.new("Model")
			mf.Parent = f
			muroRoto(mf, CF(p) * ANG(0, giro, 0), m[3] :: number)
			mf.WorldPivot = CF(p) * ANG(0, giro, 0)
			mf:ScaleTo(e)
			mf:PivotTo(CF(p) * ANG(0, giro, 0))
			muretes += 1
		end
	end
	-- faroles de los caminos (inicio del ramal y desvio a las aranas)
	local faroles = 0
	for _, s in ipairs({ { V3(297, 0, -86), V3(297, 0, -95) }, { V3(345, 0, -199), V3(340, 0, -206) } }) do
		local mf = Instance.new("Model")
		mf.Parent = f
		local base = CFrame.lookAt(s[1], s[2])
		farol(mf, base)
		mf.WorldPivot = base
		mf:ScaleTo(e)
		mf:PivotTo(base)
		faroles += 1
	end
	table.insert(informe, string.format("exterior: %d arboles muertos, %d muretes rotos y %d faroles en los caminos", arboles, muretes, faroles))
	return f
end

--------------------------------------------------------------------------------
-- Puntos de los esqueletos
--------------------------------------------------------------------------------

local function construirPuntos(zona: Instance, informe: { string })
	local f = nuevaCarpeta(zona, "PuntosEsqueletos")
	for id, p in ipairs(FORMACION) do
		local marca = P(f, "Esqueleto" .. id, V3(2, 0.2, 2), CFrame.lookAt(V3(p.x, 0.1, p.z), V3(p.x - 1, 0.1, p.z)), MAT.SmoothPlastic, rgb(200, 60, 60), {
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		marca:SetAttribute("Tipo", p.tipo)
		marca:SetAttribute("Id", id)
	end
	table.insert(informe, "puntos de los esqueletos: 3 guerreros delante, 2 arqueros detras (mirando a la reja)")
end

--------------------------------------------------------------------------------
-- Bosque de aranas, vegetacion y caminos
--------------------------------------------------------------------------------

local function moverAlRespaldo(inst: Instance, sub: string)
	inst.Parent = carpeta(respaldo(), sub)
end

local function trasladarAranas(mapa: Instance, informe: { string })
	local tela = mapa:FindFirstChild("ZonaTela")
	if not tela then
		table.insert(informe, "AVISO: no hay MapaMedieval.ZonaTela")
		return
	end
	local centro = ZonaCementerio.CENTRO_TELA
	if tela:GetAttribute("CentroX") == centro.X and tela:GetAttribute("CentroZ") == centro.Z then
		return
	end
	local mn, mx = cajaPlanta(tela)
	local actual = V3((mn.X + mx.X) / 2, 0, (mn.Z + mx.Z) / 2)
	local desp = V3(centro.X - actual.X, 0, centro.Z - actual.Z)
	trasladar(tela, desp)
	tela:SetAttribute("CentroX", centro.X)
	tela:SetAttribute("CentroZ", centro.Z)
	local calaveras = mapa:FindFirstChild("Calaveras")
	if calaveras then
		for _, c in ipairs(calaveras:GetChildren()) do
			local p = posicionDe(c)
			if p and (V3(p.X, 0, p.Z) - actual).Magnitude < 80 then
				trasladar(c, desp)
			end
		end
	end
	table.insert(informe, string.format("bosque de aranas trasladado a (%.0f, %.0f)", centro.X, centro.Z))
end

local function limpiarVegetacion(mapa: Instance, informe: { string })
	local vegetacion = mapa:FindFirstChild("Vegetacion")
	if not vegetacion then
		return
	end
	local quitados = 0
	local function estorba(p: Vector3): boolean
		local plano = V3(p.X, 0, p.Z)
		if (plano - ZonaCementerio.CENTRO_TELA).Magnitude < 50 then
			return true
		end
		local a, b = mundo(V3(RECINTO.x0, 0, RECINTO.z0)), mundo(V3(RECINTO.x1, 0, RECINTO.z1))
		if p.X > math.min(a.X, b.X) - 30 and p.X < math.max(a.X, b.X) + 20 and p.Z > math.min(a.Z, b.Z) - 26 and p.Z < math.max(a.Z, b.Z) + 26 then
			return true
		end
		for _, s in ipairs(ZonaCementerio.CAMINOS) do
			if distSeg(plano, s.a, s.b) < ZonaCementerio.ANCHO_CAMINO * 0.5 + 2.5 then
				return true
			end
		end
		return false
	end
	local function revisar(contenedor: Instance)
		for _, h in ipairs(contenedor:GetChildren()) do
			if h:IsA("Folder") then
				revisar(h)
			else
				local p = posicionDe(h)
				if p and estorba(p) then
					moverAlRespaldo(h, "VegetacionRetirada")
					quitados += 1
				end
			end
		end
	end
	revisar(vegetacion)
	if quitados > 0 then
		table.insert(informe, string.format("vegetacion suelta retirada (al respaldo): %d", quitados))
	end
end

local function caminoRural(padre: Instance, a: Vector3, b: Vector3, ancho: number)
	local dir = b - a
	local largo = dir.Magnitude
	if largo < 0.1 then
		return
	end
	dir = dir.Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local mid = (a + b) / 2
	local base = V3(mid.X, -0.07, mid.Z)
	local cf = CFrame.lookAt(base, base + dir)
	P(padre, "BaseCaminoTierra", V3(ancho, 0.3, largo + 1), cf, MAT.Ground, rgb(132, 108, 78))
	for _, s in ipairs({ -1, 1 }) do
		P(padre, "Rodada", V3(0.9, 0.3, largo + 1), cf * CF(s * ancho * 0.22, 0.03, 0), MAT.Ground, rgb(104, 84, 60))
		P(padre, "BordeHierba", V3(0.8, 0.3, largo + 1), cf * CF(s * (ancho * 0.5 + 0.1), 0.02, 0), MAT.Grass, rgb(86, 120, 60), { CanCollide = false, CanQuery = false })
	end
	local t = rnd(1, 4)
	while t < largo do
		if rng:NextNumber() < 0.55 then
			local p = a + dir * t + lado * rnd(-ancho * 0.45, ancho * 0.45)
			local s = rnd(0.35, 0.9)
			P(padre, "PiedraCamino", V3(s, s * 0.45, s * rnd(0.8, 1.2)), CF(p.X, 0.12, p.Z) * ANG(0, rnd(0, PI), 0), MAT.Slate, rgb(120, 116, 110), { CanCollide = false })
		end
		t += rnd(3, 6)
	end
end

local function rehacerCaminos(mapa: Instance, informe: { string })
	local caminos = mapa:FindFirstChild("Caminos")
	if not caminos then
		table.insert(informe, "AVISO: no hay MapaMedieval.Caminos")
		return
	end
	local terreno = Workspace.Terrain
	local viejo = ZonaCementerio.CAMINO_ANTIGUO
	local otros = {
		{ a = V3(250, 0, 0), b = V3(340, 0, -210) },
		{ a = V3(250, 0, 0), b = V3(340, 0, 210) },
		{ a = V3(94, 0, 0), b = V3(250, 0, 0) },
	}
	local function delViejo(p: Vector3): boolean
		local plano = V3(p.X, 0, p.Z)
		if distSeg(plano, viejo.a, viejo.b) > 6 or (plano - viejo.a).Magnitude < 12 then
			return false
		end
		for _, s in ipairs(otros) do
			if distSeg(plano, s.a, s.b) < 7 then
				return false
			end
		end
		return true
	end
	local quitadas = 0
	local tierra = caminos:FindFirstChild("CaminosTierra")
	if tierra then
		for _, p in ipairs(tierra:GetChildren()) do
			local pos = posicionDe(p)
			if pos and p.Name ~= "CaminoCementerio" and delViejo(pos) then
				moverAlRespaldo(p, "CaminoAranasAntiguo")
				quitadas += 1
			end
		end
	end
	local farolas = caminos:FindFirstChild("Farolas")
	if farolas then
		for _, m in ipairs(farolas:GetChildren()) do
			local pos = posicionDe(m)
			if pos and delViejo(pos) then
				moverAlRespaldo(m, "CaminoAranasAntiguo")
				quitadas += 1
			end
		end
	end
	if quitadas > 0 then
		local a = viejo.a + (viejo.b - viejo.a).Unit * 14
		local mid = (a + viejo.b) / 2
		local cf = CFrame.lookAt(V3(mid.X, -4, mid.Z), V3(viejo.b.X, -4, viejo.b.Z))
		terreno:FillBlock(cf, V3(ZonaCementerio.ANCHO_CAMINO + 2, 4, (viejo.b - a).Magnitude + 2), MAT.Grass)
	end
	local carpetaTierra = carpeta(caminos, "CaminosTierra")
	local nuevo = carpetaTierra:FindFirstChild("CaminoCementerio")
	if nuevo then
		nuevo:Destroy()
	end
	-- la tierra de los caminos de la version anterior vuelve a ser cesped bajo
	for _, s in ipairs(CAMINOS_V1) do
		local mid = (s.a + s.b) / 2
		pintarMundo(CFrame.lookAt(mid, V3(s.b.X, 0, s.b.Z)), ZonaCementerio.ANCHO_CAMINO + 2, (s.b - s.a).Magnitude + 2, MAT.LeafyGrass)
	end
	local f = Instance.new("Folder")
	f.Name = "CaminoCementerio"
	f.Parent = carpetaTierra
	rng = Random.new(1207)
	for _, s in ipairs(ZonaCementerio.CAMINOS) do
		caminoRural(f, s.a, s.b, ZonaCementerio.ANCHO_CAMINO)
		local mid = (s.a + s.b) / 2
		local cf = CFrame.lookAt(V3(mid.X, -4, mid.Z), V3(s.b.X, -4, s.b.Z))
		terreno:FillBlock(cf, V3(ZonaCementerio.ANCHO_CAMINO + 2, 4, (s.b - s.a).Magnitude + 2), MAT.Ground)
	end
	table.insert(informe, "caminos: ramal al Cementerio y camino a las aranas")
end

--------------------------------------------------------------------------------
-- Entrada
--------------------------------------------------------------------------------

-- Retira lo de versiones anteriores: el modelo importado (al respaldo, intacto) y la decoracion v1
local function retirarAnterior(zona: Instance, informe: { string })
	local modelo = Workspace:FindFirstChild(ZonaCementerio.NOMBRE_MODELO, true)
	if modelo then
		moverAlRespaldo(modelo, "ModeloImportado")
		table.insert(informe, "modelo importado Cementerio_ZonaJefe guardado en ServerStorage.RespaldoCementerio.ModeloImportado")
	end
	for _, nombre in ipairs({ "Decoracion" }) do
		local v = zona:FindFirstChild(nombre)
		if v then
			v:Destroy()
		end
	end
end

function ZonaCementerio.aplicar(): string
	local informe: { string } = {}
	local grabacion = ChangeHistoryService:TryBeginRecording("ZonaCementerio")
	local t0 = os.clock()
	local ok, err = pcall(function()
		local mapa = Workspace:FindFirstChild("MapaMedieval")
		assert(mapa, "[ZonaCementerio] No hay Workspace.MapaMedieval")
		local zona = mapa:FindFirstChild("ZonaCementerio")
		if not zona then
			local f = Instance.new("Folder")
			f.Name = "ZonaCementerio"
			f.Parent = mapa
			zona = f
		end
		local z = zona :: Instance
		retirarAnterior(z, informe)
		trasladarAranas(mapa, informe)
		limpiarVegetacion(mapa, informe)
		cespedBajo(informe)
		rehacerCaminos(mapa, informe)
		local solidos: { Instance } = {}
		table.insert(solidos, construirMuros(z, informe))
		table.insert(solidos, construirSuelos(z, informe))
		local altar, estrado = construirAltar(z, informe)
		table.insert(solidos, altar)
		table.insert(solidos, estrado)
		table.insert(solidos, construirPanteones(z, informe))
		table.insert(solidos, construirFaroles(z, informe))
		-- reservas: plaza (encuentro con los esqueletos), camino interior y escalinata
		local reservas = nuevaCarpeta(z, "_Reservas")
		P(reservas, "Plaza", V3(RADIO_PLAZA * 2 + 4, 4, RADIO_PLAZA * 2 + 4), CF(PLAZA.X, 2, PLAZA.Z), MAT.SmoothPlastic, Color3.new(1, 0, 0), { Transparency = 1, CanCollide = false })
		P(reservas, "Camino", V3(RECINTO.x1 - RECINTO.x0, 4, 12), CF((RECINTO.x0 + RECINTO.x1) / 2, 2, Z_CAMINO), MAT.SmoothPlastic, Color3.new(1, 0, 0), { Transparency = 1, CanCollide = false })
		P(reservas, "Altar", V3(30, 4, 30), CF(ALTAR.X, 2, ALTAR.Z), MAT.SmoothPlastic, Color3.new(1, 0, 0), { Transparency = 1, CanCollide = false })
		table.insert(solidos, reservas)
		table.insert(solidos, construirArboles(z, solidos, informe))
		construirTumbas(z, solidos, informe)
		reservas:Destroy()
		ambiente(z)
		construirPuntos(z, informe)
		-- Escala: todo lo construido en coordenadas base se escala x ESCALA alrededor de CENTRO_BASE y se lleva a CENTRO
		local e = ZonaCementerio.ESCALA
		local grupo = Instance.new("Model")
		grupo.Name = "_Escalar"
		grupo.Parent = z
		local partes = { "Muros", "Suelos", "EstradoAltar", "AltarCruzRosa", "Panteones", "Faroles", "Arboles", "Tumbas", "Ambiente", "PuntosEsqueletos" }
		for _, nombre in ipairs(partes) do
			local c = z:FindFirstChild(nombre)
			if c then
				c.Parent = grupo
			end
		end
		grupo.WorldPivot = CF(CENTRO_BASE)
		grupo:ScaleTo(e)
		grupo:PivotTo(CF(ZonaCementerio.CENTRO))
		for _, c in ipairs(grupo:GetChildren()) do
			c.Parent = z
		end
		grupo:Destroy()
		-- ScaleTo no toca el alcance de las luces; el prompt del altar si (se deja en 13)
		for _, d in ipairs(z:GetDescendants()) do
			if d:IsA("Light") and d:GetAttribute("RangoFijo") ~= true then
				(d :: any).Range = math.min(60, (d :: any).Range * e)
			elseif d:IsA("ProximityPrompt") then
				d.MaxActivationDistance = 13
			end
		end
		table.insert(informe, string.format("escala x%.1f: recinto de %.0f x %.0f studs con centro en (%.0f, %.0f)", e, (RECINTO.x1 - RECINTO.x0) * e, (RECINTO.z1 - RECINTO.z0) * e, ZonaCementerio.CENTRO.X, ZonaCementerio.CENTRO.Z))
		construirExterior(z, mapa, informe)
		local piezas = 0
		for _, d in ipairs(z:GetDescendants()) do
			if d:IsA("BasePart") then
				piezas += 1
			end
		end
		table.insert(informe, string.format("total: %d piezas en MapaMedieval.ZonaCementerio (%.1f s)", piezas, os.clock() - t0))
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		table.insert(informe, "ERROR: " .. tostring(err))
	end
	local texto = "[ZonaCementerio]\n" .. table.concat(informe, "\n")
	print(texto)
	return texto
end

return ZonaCementerio
