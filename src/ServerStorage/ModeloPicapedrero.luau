--!strict
-- ModeloPicapedrero (ModuleScript de ServerStorage): construye el NPC Picapedrero con el mismo
-- estilo de piezas ancladas que ModeloAlquimista y los NPC de la plaza (sin Humanoid, cara de
-- piezas, brazos articulados rigidos, etiqueta dorada y ProximityPrompt en el Torso).
--
-- Apariencia: boina de tela ladeada, traje medieval de tela beis (tunica/chaqueta y pantalon),
-- cinturon marron de cuero con hebilla de hierro, bolsa y cincel, y martillo de cantero en la mano.
--
-- Contrato: Model "NPC_Picapedrero" con HumanoidRootPart (PrimaryPart, transparente) y Torso con
-- ProximityPrompt "HablarPicapedrero". La cara mira a -Z del HumanoidRootPart; el suelo queda
-- 3 studs por debajo de su centro. Todas las piezas ancladas; solo Torso y piernas colisionan (el
-- jugador no lo atraviesa); el resto es decorativo (CanCollide/CanQuery/CanTouch = false).
--
-- Colocacion (punto): marcador invisible "PuntoPicapedrero" dentro de la casa (su LookVector = hacia
-- donde mira el NPC) o, si no existe, OFFSET_NPC en ejes LOCALES de la casa (su -Z es la fachada) escalado
-- con la casa. La altura es la del suelo firme (sueloEn): Terrain o una pieza con colision, opaca, horizontal
-- y que no sea vegetacion ni un tejado. ColocarZonaPicapedrero ademas lo aparta de la casa si se solapan.

local ModeloPicapedrero = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, PI = math.rad, math.pi
local MAT = Enum.Material

-- Respaldo si la casa aun no tiene el marcador "PuntoPicapedrero": offset en ejes locales de la casa
-- (-Z = delante de la fachada). Ajustar al medir la fachada real de CasaPicapedrero.
local OFFSET_NPC = V3(-6, 0, -16)
local ESCALA_REFERENCIA_CASA = 1
-- Huella del NPC (ancho, alto, fondo) para comprobar solapes al colocarlo
ModeloPicapedrero.HUELLA = V3(4.2, 6.4, 2.6)

-- Sin "hoja" ni "copa": tambien son piezas de herramientas y ropa (HojaSierra, EspadaHoja, BoinaCopa...).
-- Las copas y hojas de los arboles se reconocen por su Model o carpeta (Arbol_N, Pino, Vegetacion).
local PATRONES_VEGETACION = { "vegetacion", "arbol", "arbusto", "flor", "hierba", "helecho", "seto", "seta", "planta", "matorral", "junco", "pino" }

-- ¿Forma parte de la vegetacion del mapa (por su nombre o el de algun antepasado)?
function ModeloPicapedrero.esVegetacion(inst: Instance): boolean
	local actual: Instance? = inst
	while actual and actual ~= Workspace and actual ~= game do
		local n = string.lower(actual.Name)
		for _, p in ipairs(PATRONES_VEGETACION) do
			if string.find(n, p, 1, true) then
				return true
			end
		end
		actual = actual.Parent
	end
	return false
end

local function alturaTerreno(x: number, z: number, yDesde: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	params.IgnoreWater = true
	local r = Workspace:Raycast(V3(x, yDesde, z), V3(0, -600, 0), params)
	return if r then r.Position.Y else nil
end

-- Altura del suelo firme en (x, z). Ignora tejados y aleros (una pieza solo vale si su cara es casi
-- horizontal y esta a <= 3 studs sobre el terreno: losas de parcela, porches, escalones), vegetacion,
-- piezas transparentes o sin colision y todo lo que se pase en `excluir`.
function ModeloPicapedrero.sueloEn(x: number, z: number, yDesde: number, excluir: { Instance }?): number?
	local terreno = alturaTerreno(x, z, yDesde)
	local lista: { Instance } = if excluir then table.clone(excluir) else {}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	for _ = 1, 16 do
		params.FilterDescendantsInstances = lista
		local r = Workspace:Raycast(V3(x, yDesde, z), V3(0, -600, 0), params)
		if not r then
			return terreno
		end
		local inst = r.Instance
		if inst:IsA("Terrain") then
			return r.Position.Y
		end
		local valida = inst:IsA("BasePart")
			and inst.Transparency < 0.9
			and r.Normal.Y > 0.7
			and not ModeloPicapedrero.esVegetacion(inst)
			and (terreno == nil or r.Position.Y <= terreno + 3)
		if valida then
			return r.Position.Y
		end
		table.insert(lista, inst)
	end
	return terreno
end

-- Giro horizontal (solo yaw) de un CFrame: su LookVector proyectado en el plano XZ.
function ModeloPicapedrero.giroHorizontal(cf: CFrame): CFrame
	local mira = V3(cf.LookVector.X, 0, cf.LookVector.Z)
	if mira.Magnitude < 0.1 then
		mira = -Vector3.zAxis
	end
	return CFrame.lookAt(Vector3.zero, mira.Unit)
end

function ModeloPicapedrero.punto(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoPicapedrero", true)
	local giro: CFrame
	local base: Vector3
	if marcador and marcador:IsA("BasePart") then
		giro = ModeloPicapedrero.giroHorizontal(marcador.CFrame)
		base = marcador.Position
	else
		local pivote = casa:GetPivot()
		local factor = casa:GetScale() / ESCALA_REFERENCIA_CASA
		local giroCasa = ModeloPicapedrero.giroHorizontal(pivote)
		base = pivote.Position + giroCasa:VectorToWorldSpace(OFFSET_NPC * factor)
		giro = giroCasa -- mira hacia donde mira la fachada (fuera de la casa)
	end
	local _, tamCasa = casa:GetBoundingBox()
	local desde = casa:GetPivot().Position.Y + tamCasa.Y + 10
	local suelo = ModeloPicapedrero.sueloEn(base.X, base.Z, desde, ModeloPicapedrero.excluidosZona(casa)) or base.Y
	return CFrame.new(base.X, suelo, base.Z) * giro
end

-- Lo que nunca cuenta como suelo de la zona: los marcadores invisibles y las copias previas del NPC y del
-- banco (por si se recoloca sin borrarlas antes).
function ModeloPicapedrero.excluidosZona(casa: Model?): { Instance }
	local lista: { Instance } = {}
	if casa then
		for _, nombre in ipairs({ "PuntoPicapedrero", "PuntoCortePiedra" }) do
			local m = casa:FindFirstChild(nombre, true)
			if m then
				table.insert(lista, m)
			end
		end
	end
	for _, nombre in ipairs({ "NPC_Picapedrero", "BancoCortarPiedra" }) do
		local previo = Workspace:FindFirstChild(nombre)
		if previo then
			table.insert(lista, previo)
		end
	end
	return lista
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

local DORADO = rgb(220, 170, 60)
local HIERRO = rgb(62, 64, 70)
local ACERO = rgb(130, 134, 142)

-- Paleta del Picapedrero (traje de lino beis, pantalon de pana parda, delantal de cuero de cantero,
-- boina de lana y martillo). Materiales (2026-11-29): Fabric en tonos claros parecia lana peluda, asi que
-- la chaqueta es de lino (Plaster: grano fino y mate), el pantalon y la boina de pana/lana (Fabric en
-- tonos oscuros), el delantal, el cinturon y las botas de cuero (Leather) y el polvo de piedra es Sand.
local C = {
	piel = rgb(216, 174, 140),
	pelo = rgb(88, 66, 48),
	ojo = rgb(78, 96, 112),
	ceja = 4,
	trajeBeis = rgb(204, 188, 154),       -- lino beis de la chaqueta y las mangas
	trajeBeisOsc = rgb(178, 160, 128),    -- solapas, cuello y punos
	camisaInterior = rgb(232, 222, 200),  -- lino crema claro en el cuello
	pantalon = rgb(112, 98, 82),          -- pana parda sufrida
	boina = rgb(70, 58, 50),              -- boina de lana gris parduzca
	cinto = rgb(104, 62, 34),             -- cinturon marron de cuero
	delantal = rgb(122, 80, 46),          -- delantal de cuero curtido
	polvo = rgb(206, 202, 192),           -- polvo de piedra pegado a la ropa
	bota = rgb(72, 48, 30),               -- botas de faena marrones
	madera = rgb(138, 96, 56),            -- mango de fresno del martillo
	boton = rgb(146, 124, 92),            -- botones de hueso/madera
}
local LINO = MAT.Plaster
local PANA = MAT.Fabric

type Extra = { [string]: any }

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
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
	-- Solo las piezas con colision responden a rayos (suelo, Pico, camara); ninguna dispara Touched
	p.CanQuery = p.CanCollide
	p.CanTouch = false
	p.Parent = padre
	return p
end

local function cilindroCF(padre: Instance, nombre: string, cf: CFrame, radio: number, alto: number, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end

local function etiqueta(hrp: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaPicapedrero"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(180, 42)
	bb.StudsOffset = V3(0, 4.15, 0)
	bb.MaxDistance = 60
	bb.Parent = hrp

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "PICAPEDRERO"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb

	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

-- cfSuelo: punto del suelo donde se planta, con el LookVector hacia donde mira
function ModeloPicapedrero.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "NPC_Picapedrero"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- llega entero al cliente (StreamingEnabled)
	local base = cfSuelo * CF(0, 3, 0) -- HumanoidRootPart: suelo en y - 3.0, cara a -Z
	local c = C

	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- Tronco con ligera postura natural (pivote en la cadera)
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-2), rad(-3), rad(-1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.8, 0)

	-- PIERNAS (pantalon de pana parda con rodilleras de cuero empolvadas) Y BOTAS DE TRABAJO
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.9, 2.0, 0.9), base * CF(s * 0.5, -2.0, 0), PANA, c.pantalon, { CanCollide = true })
		P("Rodillera" .. n, V3(0.6, 0.46, 0.07), base * CF(s * 0.5, -1.62, -0.47), MAT.Leather, oscurecer(c.delantal, 0.85))
		P("PolvoRodilla" .. n, V3(0.5, 0.3, 0.02), base * CF(s * 0.5, -1.66, -0.515), MAT.Sand, c.polvo, { Transparency = 0.35 })
		P("Bota" .. n, V3(1.0, 0.52, 1.25), base * CF(s * 0.5, -2.67, -0.12), MAT.Leather, c.bota)
		P("PunteraBota" .. n, V3(0.9, 0.3, 0.2), base * CF(s * 0.5, -2.76, -0.72), MAT.Leather, oscurecer(c.bota, 0.85))
		P("SuelaBota" .. n, V3(1.04, 0.14, 1.3), base * CF(s * 0.5, -2.93, -0.12), MAT.Slate, rgb(34, 28, 24))
		P("VueltaBota" .. n, V3(1.06, 0.24, 1.06), base * CF(s * 0.5, -2.4, 0), MAT.Leather, oscurecer(c.bota, 1.18))
		P("CordonBota" .. n, V3(0.3, 0.05, 0.03), base * CF(s * 0.5, -2.52, -0.755), MAT.Fabric, rgb(150, 120, 80))
	end

	-- TORSO Y CHAQUETA DE LINO (cuello, solapas, faldones y costura)
	local torso = P("Torso", V3(2.0, 2.0, 1.0), tb, LINO, c.trajeBeis, { CanCollide = true })
	P("PecheraLino", V3(0.52, 0.58, 0.08), tb * CF(0, 0.68, -0.52), LINO, c.camisaInterior)
	P("CuelloTraje", V3(1.48, 0.24, 1.06), tb * CF(0, 0.98, 0.04), LINO, c.trajeBeisOsc)
	for _, s in ipairs({ -1, 1 }) do
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro", V3(0.96, 0.8, 0.98), tb * CF(s * 1.42, 0.62, 0), LINO, c.trajeBeis)
		P("SolapaTraje", V3(0.32, 0.68, 0.1), tb * CF(s * 0.34, 0.62, -0.54) * CFrame.Angles(0, 0, rad(s * 16)), LINO, c.trajeBeisOsc)
		P("FaldonDelantero", V3(0.86, 0.62, 0.1), tb * CF(s * 0.52, -1.24, -0.53) * CFrame.Angles(rad(-4), 0, 0), LINO, c.trajeBeis)
		P("FaldonTrasero", V3(0.96, 0.68, 0.1), tb * CF(s * 0.5, -1.26, 0.53) * CFrame.Angles(rad(4), 0, 0), LINO, c.trajeBeis)
		P("FaldonLado", V3(0.1, 0.64, 1.02), tb * CF(s * 1.03, -1.25, 0), LINO, c.trajeBeis)
	end
	P("CosturaEspalda", V3(0.16, 1.85, 0.06), tb * CF(0, 0, 0.52), LINO, c.trajeBeisOsc)

	-- CINTURON MARRON de cuero con hebilla de hierro (la hebilla queda bajo el delantal, se ven los lados)
	P("Cinturon", V3(2.12, 0.34, 1.12), tb * CF(0, -0.82, 0), MAT.Leather, c.cinto)
	P("Hebilla", V3(0.44, 0.34, 0.12), tb * CF(0, -0.82, -0.58), MAT.Metal, HIERRO)
	-- Bolsa de cuero en la cadera izquierda y cincel en la derecha: en el hueco entre el borde del delantal
	-- (|x| 0.78) y el brazo (|x| 0.98)
	P("BolsaCinto", V3(0.2, 0.46, 0.4), tb * CF(-0.88, -1.04, -0.3), MAT.Leather, oscurecer(c.cinto, 0.9))
	P("BolsaTapa", V3(0.22, 0.18, 0.42), tb * CF(-0.88, -0.88, -0.3), MAT.Leather, oscurecer(c.cinto, 0.78))
	P("PresillaCincel", V3(0.16, 0.18, 0.18), tb * CF(0.88, -0.84, -0.36), MAT.Leather, oscurecer(c.cinto, 0.8))
	cilindroCF(m, "CincelCuerpo", tb * CF(0.89, -1.12, -0.36) * CFrame.Angles(0, 0, rad(-6)), 0.055, 0.62, MAT.Metal, HIERRO)
	P("CincelFilo", V3(0.12, 0.14, 0.04), tb * CF(0.92, -1.44, -0.36) * CFrame.Angles(0, 0, rad(-6)), MAT.Metal, ACERO)

	-- DELANTAL DE CUERO DE CANTERO: peto, faldon hasta las rodillas algo abierto hacia delante, tirantes
	-- que suben a los hombros, bolsillo con tiza y regla, y polvo de piedra pegado
	local dl = tb * CF(0, 0, -0.6)
	P("DelantalPeto", V3(1.3, 1.1, 0.07), dl * CF(0, 0.1, 0), MAT.Leather, c.delantal)
	P("DelantalCostura", V3(1.34, 0.06, 0.09), dl * CF(0, -0.42, -0.01), MAT.Leather, oscurecer(c.delantal, 0.75))
	for _, s in ipairs({ -1, 1 }) do
		P("DelantalTirante", V3(0.14, 0.42, 0.06), dl * CF(s * 0.52, 0.82, 0.03) * CFrame.Angles(rad(-18), 0, rad(s * 12)), MAT.Leather, oscurecer(c.delantal, 0.8))
		P("DelantalRemache", V3(0.08, 0.08, 0.08), dl * CF(s * 0.55, 0.6, -0.04), MAT.Metal, ACERO, { Shape = Enum.PartType.Ball })
		P("DelantalCinta", V3(0.22, 0.12, 0.08), dl * CF(s * 0.78, -0.42, 0.02), MAT.Leather, oscurecer(c.delantal, 0.8))
	end
	local fd = dl * CF(0, -1.3, -0.02) * CFrame.Angles(rad(4), 0, 0) -- faldon (sus piezas siguen su inclinacion)
	P("DelantalFaldon", V3(1.55, 1.95, 0.07), fd, MAT.Leather, c.delantal)
	P("DelantalRibete", V3(1.57, 0.08, 0.09), fd * CF(0, -0.95, -0.01), MAT.Leather, oscurecer(c.delantal, 0.72))
	P("DelantalBolsillo", V3(0.62, 0.42, 0.05), fd * CF(0.18, 0.45, -0.055), MAT.Leather, oscurecer(c.delantal, 0.86))
	P("TizaBolsillo", V3(0.08, 0.22, 0.08), fd * CF(0.02, 0.7, -0.07), MAT.Limestone, rgb(240, 238, 230))
	P("ReglaBolsillo", V3(0.1, 0.4, 0.04), fd * CF(0.36, 0.74, -0.075) * CFrame.Angles(0, 0, rad(-10)), MAT.Wood, rgb(186, 150, 96))
	P("PolvoDelantalA", V3(0.46, 0.24, 0.02), fd * CF(-0.32, -0.3, -0.045) * CFrame.Angles(0, 0, rad(12)), MAT.Sand, c.polvo, { Transparency = 0.62 })
	P("PolvoDelantalB", V3(0.32, 0.18, 0.02), fd * CF(0.38, -0.65, -0.045) * CFrame.Angles(0, 0, rad(-20)), MAT.Sand, c.polvo, { Transparency = 0.66 })
	-- CARA comun (mismo formato que ModeloAlquimista / caraNPC)
	P("Cabeza", V3(1.2, 1.25, 1.2), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.55, 0.4, 0.55), tb * CF(0, 1.1, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "I" or "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.1, -0.6), MAT.SmoothPlastic, rgb(244, 242, 236))
		P("Iris" .. n, V3(0.16, 0.18, 0.06), cab * CF(s * 0.28, 0.1, -0.635), MAT.SmoothPlastic, c.ojo)
		P("Pupila" .. n, V3(0.08, 0.1, 0.06), cab * CF(s * 0.28, 0.1, -0.665), MAT.SmoothPlastic, rgb(10, 10, 12))
		P("Parpado" .. n, V3(0.34, 0.07, 0.08), cab * CF(s * 0.28, 0.23, -0.6), MAT.SmoothPlastic, oscurecer(c.piel, 0.84))
		P("Ceja" .. n, V3(0.4, 0.12, 0.09), cab * CF(s * 0.28, 0.37, -0.61) * CFrame.Angles(0, 0, rad(s * c.ceja)), MAT.SmoothPlastic, c.pelo)
		P("Oreja" .. n, V3(0.12, 0.32, 0.22), cab * CF(s * 0.66, -0.02, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.96))
		P("Mejilla" .. n, V3(0.22, 0.12, 0.04), cab * CF(s * 0.4, -0.17, -0.6), MAT.SmoothPlastic, rgb(206, 128, 114), { Transparency = 0.62 })
	end
	P("Nariz", V3(0.24, 0.34, 0.26), cab * CF(0, -0.06, -0.68), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
	P("NarizPunta", V3(0.22, 0.14, 0.14), cab * CF(0, -0.2, -0.74), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	-- Boca discreta (antes el labio rojo parecia pintado)
	P("Boca", V3(0.34, 0.06, 0.04), cab * CF(0, -0.35, -0.665), MAT.SmoothPlastic, rgb(112, 62, 54))
	P("Labio", V3(0.28, 0.04, 0.04), cab * CF(0, -0.395, -0.665), MAT.SmoothPlastic, oscurecer(c.piel, 0.78))

	-- PELO corto (pegado a la cabeza: los laterales ya no sobresalen como bloques) y barba recortada
	P("PeloAtras", V3(1.22, 0.7, 0.12), cab * CF(0, 0.02, 0.6), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PeloLado", V3(0.06, 0.34, 0.72), cab * CF(s * 0.615, 0.14, 0.18), MAT.SmoothPlastic, c.pelo)
		P("Patilla", V3(0.06, 0.4, 0.2), cab * CF(s * 0.615, -0.2, -0.3), MAT.SmoothPlastic, c.pelo)
	end
	P("Bigote", V3(0.48, 0.11, 0.12), cab * CF(0, -0.25, -0.67), MAT.SmoothPlastic, c.pelo)
	P("BarbaMenton", V3(0.76, 0.28, 0.38), cab * CF(0, -0.52, -0.48), MAT.SmoothPlastic, c.pelo)

	-- BOINA de lana: el giro se aplica en la CORONILLA (antes giraba sobre el centro de la cabeza y por un
	-- lado se hundia y por el otro quedaba despegada). Banda ajustada al craneo, copa plana y ancha caida
	-- hacia la derecha y rabillo arriba.
	local coronilla = cab * CF(0, 0.6, 0) * CFrame.Angles(rad(-5), 0, rad(-8))
	cilindroCF(m, "BoinaBanda", coronilla * CF(0, -0.05, 0), 0.645, 0.2, PANA, oscurecer(c.boina, 0.8))
	local copa = P("BoinaCopa", V3(1.6, 0.4, 1.56), coronilla * CF(0.12, 0.15, 0.03), PANA, c.boina)
	local mallaCopa = Instance.new("SpecialMesh")
	mallaCopa.MeshType = Enum.MeshType.Sphere
	mallaCopa.Parent = copa
	cilindroCF(m, "BoinaRabillo", coronilla * CF(0.05, 0.38, 0.02) * CFrame.Angles(rad(8), 0, rad(12)), 0.05, 0.16, PANA, oscurecer(c.boina, 0.7))
	P("PolvoBoina", V3(0.5, 0.04, 0.4), coronilla * CF(-0.25, 0.33, -0.2), MAT.Sand, c.polvo, { Transparency = 0.55 })

	-- BRAZOS articulados (mangas de lino remangadas con punos doblados, antebrazos empolvados y manos)
	local function brazo(lado: number, p1: number, r1: number, p2: number): CFrame
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.42, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.88, 1.0, 0.88), sh * CF(0, -0.725, 0), LINO, c.trajeBeis)
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.82, 0.72, 0.82), codo * CFrame.Angles(p2 / 2, 0, 0), LINO, c.trajeBeis)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.76, 1.15, 0.76), el * CF(0, -0.56, 0), LINO, c.trajeBeis)
		P("Puno" .. n, V3(0.84, 0.24, 0.84), el * CF(0, -1.04, 0), LINO, c.trajeBeisOsc)
		P("PolvoManga" .. n, V3(0.5, 0.36, 0.02), el * CF(0, -0.62, -0.39), MAT.Sand, c.polvo, { Transparency = 0.64 })
		P("Mano" .. n, V3(0.62, 0.6, 0.5), el * CF(0, -1.36, 0), MAT.SmoothPlastic, c.piel)
		P("Dedos" .. n, V3(0.58, 0.28, 0.46), el * CF(0, -1.7, -0.02), MAT.SmoothPlastic, oscurecer(c.piel, 0.94))
		P("Pulgar" .. n, V3(0.16, 0.34, 0.2), el * CF(-lado * 0.3, -1.4, -0.1), MAT.SmoothPlastic, oscurecer(c.piel, 0.94))
		return el * CF(0, -1.45, 0)
	end

	-- Derecho: sujeta el martillo de cantero al frente; izquierdo: relajado al costado
	local manoD = brazo(1, rad(24), rad(6), rad(58))
	brazo(-1, rad(-6), rad(-5), rad(16))

	-- MARTILLO DE CANTERO (mango de madera, empuñadura de cuero, boca plana y pico/cincel trasero)
	local hm = CF(manoD.Position) * (base - base.Position) * CFrame.Angles(rad(-22), rad(8), rad(-10))
	cilindroCF(m, "MartilloMango", hm * CF(0, 0.42, 0), 0.085, 1.78, MAT.Wood, c.madera)
	cilindroCF(m, "MartilloEmpunadura", hm * CF(0, -0.02, 0), 0.098, 0.54, MAT.Leather, c.cinto)
	cilindroCF(m, "MartilloPomo", hm * CF(0, -0.45, 0), 0.105, 0.08, MAT.Metal, HIERRO)
	cilindroCF(m, "MartilloCollar", hm * CF(0, 1.04, 0), 0.115, 0.18, MAT.Metal, HIERRO)
	-- Cabeza forjada: bloque central + boca plana delantera + filo de cantero trasero
	P("MartilloCabeza", V3(0.38, 0.42, 0.54), hm * CF(0, 1.25, 0), MAT.Metal, HIERRO)
	P("MartilloBocaPlana", V3(0.44, 0.48, 0.24), hm * CF(0, 1.25, -0.35), MAT.Metal, oscurecer(HIERRO, 1.28))
	P("MartilloPicoBase", V3(0.32, 0.34, 0.24), hm * CF(0, 1.25, 0.35), MAT.Metal, HIERRO)
	P("MartilloPicoMedio", V3(0.22, 0.24, 0.24), hm * CF(0, 1.25, 0.55), MAT.Metal, oscurecer(HIERRO, 1.18))
	P("MartilloPicoFilo", V3(0.1, 0.18, 0.18), hm * CF(0, 1.25, 0.72), MAT.Metal, ACERO)
	P("MartilloCuna", V3(0.14, 0.07, 0.16), hm * CF(0, 1.48, 0), MAT.Wood, oscurecer(c.madera, 0.78))

	etiqueta(hrp)

	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HablarPicapedrero"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Hablar"
	pr.ObjectText = "Picapedrero"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = torso

	return m
end

return ModeloPicapedrero
