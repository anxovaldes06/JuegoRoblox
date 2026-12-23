--!strict
-- ModeloComercianteClandestino (ModuleScript de ServerStorage): construye el NPC Comerciante
-- Clandestino con el mismo esqueleto y estilo que ModeloAlquimista, ModeloPaco y los NPC de la plaza:
-- piezas ancladas (sin Humanoid), cara de piezas, brazos articulados rigidos, etiqueta dorada
-- "COMERCIANTE CLANDESTINO" y ProximityPrompt "HablarComercianteClandestino" (tecla E) en Torso.
--
-- Contrato: Model "NPC_ComercianteClandestino" (ModelStreamingMode Atomic) con HumanoidRootPart (PrimaryPart,
-- transparente) y Torso con el ProximityPrompt. La cara mira a -Z del HumanoidRootPart; el suelo queda 3 studs por
-- debajo de su centro. Solo Torso y piernas colisionan (CanQuery = CanCollide, CanTouch = false en todas).
--
-- API publica:
--   ModeloComercianteClandestino.NOMBRE / .PROMPT           nombres del Model y del ProximityPrompt
--   ModeloComercianteClandestino.construir(cfSuelo): Model  cfSuelo = punto del suelo, LookVector hacia donde mira
--   ModeloComercianteClandestino.punto(referencia): CFrame  marcador "PuntoComercianteClandestino" o pivote + rayo al suelo
--   ModeloComercianteClandestino.sueloEn(pos, excluir?): number
--   ModeloComercianteClandestino.verificar(modelo): (number, {string})  0 = sin choques ni piezas de pluma sueltas
--
-- Sombrero (2026-12-09): la cabeza es un bloque de 1.2 x 1.2, asi que un ala maciza a la altura de la frente la
-- atravesaba (las esquinas de la cabeza asomaban por el ala). Ahora el ala y la pared de la copa son ANILLOS de
-- segmentos con hueco interior de radio 0.885 (> 0.863, semidiagonal de la cabeza): la copa envuelve la coronilla
-- sin tocarla y su tapa maciza empieza por encima del pelo de la coronilla. La pluma es una cadena de segmentos que
-- solapan 0.05 con el anterior y nace dentro de la cinta, sujeta por un broche (verificar lo comprueba).

local ModeloComercianteClandestino = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, PI = math.rad, math.pi
local MAT = Enum.Material

ModeloComercianteClandestino.NOMBRE = "NPC_ComercianteClandestino"
ModeloComercianteClandestino.PROMPT = "HablarComercianteClandestino"

local DORADO = Color3.fromRGB(220, 170, 60)
local HIERRO = Color3.fromRGB(52, 54, 62)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

-- Paleta del Comerciante Clandestino
local C = {
	piel = rgb(216, 176, 144),
	pelo = rgb(44, 34, 28),
	ojo = rgb(62, 92, 118),
	ceja = -6, -- mirada astuta
	abrigo = rgb(32, 62, 122), -- traje azul largo
	abrigoOscuro = rgb(22, 44, 92),
	forro = rgb(118, 26, 40), -- forro de raso granate (se ve en los bordes del abrigo)
	ribete = rgb(198, 160, 74), -- galon dorado de los bordes
	camisa = rgb(108, 46, 134), -- camisa morada
	camisaOscura = rgb(82, 32, 104),
	boton = rgb(238, 198, 52), -- botones amarillos
	pantalon = rgb(156, 36, 44), -- pantalones rojos
	bota = rgb(46, 32, 24),
	cinto = rgb(82, 50, 28), -- cinturon y funda de cuero
	funda = rgb(68, 40, 22),
	costuraCuero = rgb(158, 118, 76),
	sombrero = rgb(28, 54, 110), -- sombrero azul
	pluma = rgb(244, 238, 224), -- pluma clara con punta roja
	plumaTallo = rgb(232, 222, 198),
	plumaPunta = rgb(172, 38, 46),
	maderaArma = rgb(98, 56, 32),
	laton = rgb(212, 168, 66),
	guante = rgb(44, 34, 30),
}

type Extra = { [string]: any }

local function parte(
	padre: Instance,
	nombre: string,
	tam: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	color: Color3,
	extra: Extra?
): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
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
	p.CanQuery = p.CanCollide
	p.Parent = padre
	return p
end

-- Cilindro con su eje a lo largo del Y del CFrame (igual que en ModeloAlquimista)
local function cilindroCF(
	padre: Instance,
	nombre: string,
	cf: CFrame,
	radio: number,
	alto: number,
	mat: Enum.Material,
	color: Color3,
	extra: Extra?
): BasePart
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end

-- Anillo de n segmentos (cajas) alrededor del eje Y de `eje`: cara interior a rIn (hueco circular libre de radio
-- rIn), cara exterior a rOut, centrado en la altura y. Cada segmento solapa con sus vecinos (ancho +6%).
local function anillo(
	padre: Instance,
	nombre: string,
	eje: CFrame,
	n: number,
	rIn: number,
	rOut: number,
	y: number,
	alto: number,
	mat: Enum.Material,
	color: Color3
)
	local rMed = (rIn + rOut) / 2
	local ancho = 2 * rOut * math.tan(PI / n) * 1.06
	for i = 0, n - 1 do
		local a = i * 2 * PI / n
		parte(padre, nombre .. "_" .. tostring(i + 1), V3(ancho, alto, rOut - rIn), eje * CFrame.Angles(0, a, 0) * CF(0, y, -rMed), mat, color)
	end
end

-- Busca la cota del suelo bajo un punto para plantarlo sin flotar
function ModeloComercianteClandestino.sueloEn(pos: Vector3, excluir: { Instance }?): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir or {}
	local r = Workspace:Raycast(V3(pos.X, pos.Y + 6, pos.Z), V3(0, -40, 0), params)
	return if r then r.Position.Y else pos.Y
end

-- Si se le pasa un Model con una Part "PuntoComercianteClandestino", usa su posicion y giro
function ModeloComercianteClandestino.punto(referencia: Model): CFrame
	local marcador = referencia:FindFirstChild("PuntoComercianteClandestino", true)
	if marcador and marcador:IsA("BasePart") then
		local cf = marcador.CFrame
		local suelo = ModeloComercianteClandestino.sueloEn(cf.Position, { marcador })
		return cf.Rotation + V3(cf.Position.X, suelo, cf.Position.Z)
	end
	local pivote = referencia:GetPivot()
	local pos = pivote.Position
	local suelo = ModeloComercianteClandestino.sueloEn(pos, { referencia })
	return pivote.Rotation + V3(pos.X, suelo, pos.Z)
end

local function etiqueta(hrp: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaComercianteClandestino"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(270, 42)
	bb.StudsOffset = V3(0, 4.75, 0) -- por encima del sombrero y la pluma
	bb.MaxDistance = 60
	bb.Parent = hrp

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "COMERCIANTE CLANDESTINO"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = lbl

	local lim = Instance.new("UITextSizeConstraint")
	lim.MinTextSize = 12
	lim.MaxTextSize = 22
	lim.Parent = lbl

	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

-- cfSuelo: punto del suelo donde se planta, con el LookVector (-Z local) hacia donde mira
function ModeloComercianteClandestino.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = ModeloComercianteClandestino.NOMBRE
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local base = cfSuelo * CF(0, 3, 0) -- HumanoidRootPart: suelo en y - 3.0, cara a -Z
	local c = C
	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end
	local function bola(n: string, d: number, cf: CFrame, mat: Enum.Material, col: Color3): BasePart
		return parte(m, n, V3(d, d, d), cf, mat, col, { Shape = Enum.PartType.Ball })
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- Tronco con postura relajada y algo ladeada (pivote en la cadera)
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-2), rad(4), rad(1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.8, 0)

	-- PANTALONES ROJOS Y BOTAS DE CUERO
	for _, s in ipairs({ -1, 1 }) do
		local n = if s < 0 then "Izq" else "Der"
		P("Pierna" .. n, V3(0.9, 2.0, 0.9), base * CF(s * 0.5, -2.0, 0), MAT.Fabric, c.pantalon, { CanCollide = true })
		P("Rodillera" .. n, V3(0.52, 0.36, 0.06), base * CF(s * 0.5, -1.58, -0.47), MAT.Fabric, oscurecer(c.pantalon, 0.85))
		P("CosturaPierna" .. n, V3(0.03, 1.5, 0.92), base * CF(s * 0.94, -2.0, 0), MAT.Fabric, oscurecer(c.pantalon, 0.72))
		P("Bota" .. n, V3(1.0, 0.5, 1.25), base * CF(s * 0.5, -2.68, -0.12), MAT.Leather, c.bota)
		P("SuelaBota" .. n, V3(1.04, 0.14, 1.3), base * CF(s * 0.5, -2.93, -0.12), MAT.Slate, rgb(28, 22, 18))
		P("VueltaBota" .. n, V3(1.06, 0.26, 1.06), base * CF(s * 0.5, -2.4, 0), MAT.Leather, oscurecer(c.bota, 1.25))
		P("HebillaBota" .. n, V3(0.22, 0.16, 0.08), base * CF(s * 0.5, -2.4, -0.55), MAT.Metal, c.laton)
	end

	-- TORSO CON CAMISA MORADA Y BOTONES AMARILLOS
	local torso = P("Torso", V3(2.0, 2.0, 1.0), tb, MAT.Fabric, c.camisa, { CanCollide = true })
	P("CamisaFrente", V3(0.86, 1.92, 0.08), tb * CF(0, 0.02, -0.52), MAT.Fabric, c.camisa)
	P("CamisaTapeta", V3(0.18, 1.88, 0.05), tb * CF(0, 0.02, -0.56), MAT.Fabric, c.camisaOscura)
	for _, s in ipairs({ -1, 1 }) do
		P(
			"CamisaCuello",
			V3(0.32, 0.22, 0.08),
			tb * CF(s * 0.2, 0.94, -0.57) * CFrame.Angles(0, 0, rad(s * -24)),
			MAT.Fabric,
			oscurecer(c.camisa, 1.12)
		)
	end
	for i = 0, 3 do
		bola("BotonAmarillo_" .. tostring(i + 1), 0.13, tb * CF(0, 0.58 - i * 0.34, -0.59), MAT.Metal, c.boton)
	end

	-- TRAJE AZUL LARGO (casaca de pano abierta por delante: forro granate en los bordes, galon dorado, solapas,
	-- doble fila de botones, broche de cadena sobre el pecho, cuello alzado, costuras, pliegues y abertura trasera)
	P("AbrigoCanesu", V3(1.7, 0.12, 1.14), tb * CF(0, 0.98, 0.02), MAT.Fabric, c.abrigo) -- tapa los hombros del torso
	P("AbrigoEspalda", V3(2.12, 2.0, 0.14), tb * CF(0, 0, 0.56), MAT.Fabric, c.abrigo)
	P("CosturaEspalda", V3(0.03, 1.96, 0.03), tb * CF(0, 0, 0.64), MAT.Fabric, oscurecer(c.abrigo, 0.68))
	-- Cuello alzado detras de la nuca (no toca la cabeza) con galon en el canto
	P("AbrigoCuelloAtras", V3(1.44, 0.38, 0.1), tb * CF(0, 1.12, 0.67) * CFrame.Angles(rad(8), 0, 0), MAT.Fabric, c.abrigoOscuro)
	P("AbrigoCuelloGalon", V3(1.46, 0.05, 0.12), tb * CF(0, 1.31, 0.7) * CFrame.Angles(rad(8), 0, 0), MAT.Fabric, c.ribete)
	for _, s in ipairs({ -1, 1 }) do
		local n = if s < 0 then "Izq" else "Der"
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro" .. n, V3(0.96, 0.8, 0.98), tb * CF(s * 1.42, 0.62, 0), MAT.Fabric, c.abrigo)
		P("AbrigoCuelloLado" .. n, V3(0.1, 0.34, 0.7), tb * CF(s * 0.7, 1.1, 0.26), MAT.Fabric, c.abrigoOscuro)
		-- Delantero: pano, forro asomando en el canto y galon dorado
		P("AbrigoPecho" .. n, V3(0.66, 2.0, 0.14), tb * CF(s * 0.72, 0, -0.55), MAT.Fabric, c.abrigo)
		P("AbrigoForroCanto" .. n, V3(0.07, 2.0, 0.15), tb * CF(s * 0.405, 0, -0.545), MAT.Fabric, c.forro)
		P("AbrigoGalon" .. n, V3(0.045, 2.0, 0.16), tb * CF(s * 0.45, 0, -0.55), MAT.Fabric, c.ribete)
		-- Solapa vuelta (pano oscuro con galon en el borde)
		local sol = tb * CF(s * 0.5, 0.52, -0.63) * CFrame.Angles(0, 0, rad(s * 14))
		P("AbrigoSolapa" .. n, V3(0.34, 0.9, 0.06), sol, MAT.Fabric, c.abrigoOscuro)
		P("AbrigoSolapaGalon" .. n, V3(0.04, 0.9, 0.07), sol * CF(-s * 0.16, 0, 0), MAT.Fabric, c.ribete)
		-- Doble fila de botones de laton
		for i = 0, 2 do
			bola("AbrigoBoton" .. n .. "_" .. tostring(i + 1), 0.12, tb * CF(s * 0.66, -0.04 - i * 0.24, -0.63), MAT.Metal, c.boton)
		end
		-- Roseta del broche
		bola("BrocheRoseta" .. n, 0.13, tb * CF(s * 0.47, 0.12, -0.645), MAT.Metal, c.laton)
		-- Cadenita del broche colgando en V sobre la camisa (entre los botones 2 y 3)
		P(
			"BrocheCadena" .. n,
			V3(0.48, 0.035, 0.035),
			tb * CF(s * 0.235, 0.075, -0.65) * CFrame.Angles(0, 0, rad(s * 10.3)),
			MAT.Metal,
			c.laton
		)
		-- Costados con costura
		P("AbrigoCostado" .. n, V3(0.14, 2.0, 1.12), tb * CF(s * 1.02, 0, 0), MAT.Fabric, c.abrigo)
		P("CosturaCostado" .. n, V3(0.03, 1.96, 0.03), tb * CF(s * 1.095, 0, 0.1), MAT.Fabric, oscurecer(c.abrigo, 0.68))
		-- Faldones largos abiertos por delante para lucir los pantalones rojos
		local fd = tb * CF(s * 0.78, -1.74, -0.56) * CFrame.Angles(rad(-4), rad(s * -8), 0)
		P("FaldonDelantero" .. n, V3(0.58, 1.66, 0.12), fd, MAT.Fabric, c.abrigo)
		P("FaldonForro" .. n, V3(0.07, 1.66, 0.13), fd * CF(-s * 0.255, 0, 0.004), MAT.Fabric, c.forro)
		P("FaldonGalon" .. n, V3(0.045, 1.66, 0.14), fd * CF(-s * 0.21, 0, 0), MAT.Fabric, c.ribete)
		P("FaldonDelanteroRibete" .. n, V3(0.6, 0.09, 0.14), fd * CF(0, -0.8, 0), MAT.Fabric, c.ribete)
		P("FaldonLado" .. n, V3(0.12, 1.7, 1.12), tb * CF(s * 1.06, -1.76, 0), MAT.Fabric, c.abrigo)
		-- Faldon trasero con dos pliegues, galon en el bajo y abertura en el centro
		local ft = tb * CF(s * 0.52, -1.78, 0.58) * CFrame.Angles(rad(5), 0, 0)
		P("FaldonTrasero" .. n, V3(1.02, 1.74, 0.12), ft, MAT.Fabric, c.abrigo)
		for k, dx in ipairs({ -0.2, 0.18 }) do
			P("FaldonPliegue" .. n .. "_" .. tostring(k), V3(0.05, 1.66, 0.04), ft * CF(s * dx, 0, 0.065), MAT.Fabric, c.abrigoOscuro)
		end
		P("FaldonRibete" .. n, V3(1.04, 0.09, 0.14), ft * CF(0, -0.84, 0), MAT.Fabric, c.ribete)
		P("AberturaTrasera" .. n, V3(0.04, 0.9, 0.13), ft * CF(-s * 0.49, -0.42, 0.005), MAT.Fabric, c.forro)
		bola("BotonTalle" .. n, 0.12, tb * CF(s * 0.26, -0.55, 0.64), MAT.Metal, c.boton)
	end
	-- Bolsillo con cartera en el faldon izquierdo (el derecho lo ocupa la funda)
	P("BolsilloIzq", V3(0.12, 0.58, 0.56), tb * CF(-1.14, -1.32, -0.14), MAT.Fabric, c.abrigoOscuro)
	P("SolapaBolsilloIzq", V3(0.14, 0.16, 0.6), tb * CF(-1.15, -1.04, -0.14), MAT.Fabric, oscurecer(c.abrigo, 0.85))
	P("GalonBolsilloIzq", V3(0.15, 0.04, 0.61), tb * CF(-1.15, -1.12, -0.14), MAT.Fabric, c.ribete)
	bola("BotonBolsilloIzq", 0.08, tb * CF(-1.22, -1.06, -0.14), MAT.Metal, c.boton)

	-- CINTURON DE CUERO (cenido a la cintura con hebilla dorada)
	P("Cinturon", V3(2.24, 0.32, 1.32), tb * CF(0, -0.82, 0), MAT.Leather, c.cinto)
	P("CinturonCostura", V3(2.26, 0.03, 1.34), tb * CF(0, -0.82, 0), MAT.Leather, c.costuraCuero)
	P("Hebilla", V3(0.44, 0.34, 0.1), tb * CF(0, -0.82, -0.68), MAT.Metal, c.laton)
	P("HebillaHueco", V3(0.24, 0.18, 0.12), tb * CF(0, -0.82, -0.7), MAT.Leather, c.cinto)
	P("HebillaPua", V3(0.04, 0.2, 0.13), tb * CF(0.02, -0.82, -0.71), MAT.Metal, c.laton)
	P("CinturonPasador", V3(0.12, 0.36, 0.12), tb * CF(0.45, -0.82, -0.66), MAT.Leather, oscurecer(c.cinto, 0.82))

	-- FUNDA DE CUERO EN LA CADERA DERECHA, COLGADA DEL CINTURON, CON LA PISTOLA DE CHISPA ENFUNDADA
	-- Colgadero: tira de cuero que abraza el cinturon, con hebilla de laton (hueco y pua)
	P("FundaColgadero", V3(0.08, 0.56, 0.22), tb * CF(1.17, -0.98, 0.06), MAT.Leather, oscurecer(c.cinto, 0.85))
	P("FundaHebilla", V3(0.05, 0.22, 0.26), tb * CF(1.215, -0.84, 0.06), MAT.Metal, c.laton)
	P("FundaHebillaHueco", V3(0.055, 0.12, 0.14), tb * CF(1.22, -0.84, 0.06), MAT.Leather, oscurecer(c.cinto, 0.6))
	P("FundaHebillaPua", V3(0.065, 0.025, 0.16), tb * CF(1.225, -0.84, 0.06), MAT.Metal, c.laton)

	-- Marco de la funda (Y = eje de la funda hacia la boca), inclinada hacia delante para desenfundar facil
	local ff = tb * CF(1.27, -1.42, 0.02) * CFrame.Angles(rad(18), rad(-6), rad(-3))
	P("FundaArma", V3(0.26, 0.52, 0.34), ff * CF(0, 0.1, 0), MAT.Leather, c.funda)
	P("FundaTramoBajo", V3(0.22, 0.36, 0.26), ff * CF(0, -0.3, 0.02), MAT.Leather, c.funda)
	-- Boquilla de laton con la boca oscura
	P("FundaBoquilla", V3(0.3, 0.1, 0.38), ff * CF(0, 0.36, 0), MAT.Metal, c.laton)
	P("FundaBoca", V3(0.2, 0.02, 0.27), ff * CF(0, 0.407, 0), MAT.Leather, oscurecer(c.funda, 0.45))
	-- Contera de laton con remate
	P("FundaContera", V3(0.25, 0.12, 0.29), ff * CF(0, -0.5, 0.02), MAT.Metal, c.laton)
	bola("FundaConteraRemate", 0.13, ff * CF(0, -0.57, 0.02), MAT.Metal, c.laton)
	-- Costuras pespunteadas en la cara exterior, cinta de refuerzo con remaches y repujado de laton
	P("FundaCostura", V3(0.02, 0.5, 0.03), ff * CF(0.135, 0.08, -0.13), MAT.Leather, c.costuraCuero)
	P("FundaCosturaBaja", V3(0.02, 0.34, 0.03), ff * CF(0.115, -0.3, -0.08), MAT.Leather, c.costuraCuero)
	P("FundaCinta", V3(0.28, 0.08, 0.36), ff * CF(0, -0.1, 0), MAT.Leather, oscurecer(c.cinto, 0.8))
	for k, dz in ipairs({ -0.11, 0.11 }) do
		bola("FundaRemache_" .. tostring(k), 0.06, ff * CF(0.14, -0.1, dz), MAT.Metal, c.laton)
	end
	cilindroCF(m, "FundaRepujado", ff * CF(0.13, 0.14, 0.04) * CFrame.Angles(0, 0, rad(90)), 0.075, 0.03, MAT.Metal, c.laton)
	-- Correa de cierre por encima de la llave, abrochada delante con un boton de laton
	P("FundaCorreaCierre", V3(0.09, 0.035, 0.38), ff * CF(0, 0.615, -0.02), MAT.Leather, c.cinto)
	P("FundaCorreaCierreFrente", V3(0.09, 0.26, 0.035), ff * CF(0, 0.49, -0.19), MAT.Leather, c.cinto)
	bola("FundaBotonCierre", 0.075, ff * CF(0, 0.39, -0.205), MAT.Metal, c.laton)

	-- Pistola: canon dentro de la funda; asoman la caja con la llave, el martillo, la guarda con el gatillo,
	-- la empunadura de nogal con cuadrillado, la virola y el pomo de laton
	cilindroCF(m, "ArmaCanon", ff * CF(0, 0.08, -0.04), 0.055, 0.7, MAT.Metal, HIERRO)
	P("ArmaCuerpo", V3(0.13, 0.2, 0.28), ff * CF(0, 0.5, 0), MAT.Wood, c.maderaArma)
	P("ArmaLlave", V3(0.03, 0.12, 0.2), ff * CF(0.075, 0.5, -0.02), MAT.Metal, c.laton)
	P("ArmaCazoleta", V3(0.04, 0.07, 0.06), ff * CF(0.08, 0.5, -0.12), MAT.Metal, HIERRO)
	P("ArmaMartillo", V3(0.04, 0.12, 0.05), ff * CF(0.075, 0.6, -0.08) * CFrame.Angles(rad(-20), 0, 0), MAT.Metal, HIERRO)
	-- Guarda (guardamonte) en lazo bajo la caja y gatillo dentro
	P("ArmaGuarda", V3(0.04, 0.18, 0.03), ff * CF(0, 0.52, 0.24), MAT.Metal, c.laton)
	P("ArmaGuardaArriba", V3(0.04, 0.03, 0.12), ff * CF(0, 0.6, 0.19), MAT.Metal, c.laton)
	P("ArmaGuardaAbajo", V3(0.04, 0.03, 0.12), ff * CF(0, 0.44, 0.19), MAT.Metal, c.laton)
	P("ArmaGatillo", V3(0.03, 0.09, 0.03), ff * CF(0, 0.53, 0.17), MAT.Metal, HIERRO)
	-- Empunadura curvada hacia atras desde lo alto de la caja
	local gp = ff * CF(0, 0.55, 0.04) * CFrame.Angles(rad(40), 0, 0)
	P("ArmaEmpunadura", V3(0.14, 0.52, 0.2), gp * CF(0, 0.26, 0), MAT.Wood, c.maderaArma)
	P("ArmaCuadrillado", V3(0.02, 0.26, 0.14), gp * CF(0.075, 0.24, 0), MAT.Wood, oscurecer(c.maderaArma, 0.7))
	P("ArmaVirola", V3(0.16, 0.05, 0.22), gp * CF(0, 0.45, 0), MAT.Metal, c.laton)
	bola("ArmaPomo", 0.2, gp * CF(0, 0.54, 0), MAT.Metal, c.laton)

	-- CARA (mismo estilo caraNPC que ModeloAlquimista)
	P("Cabeza", V3(1.2, 1.25, 1.2), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.55, 0.4, 0.55), tb * CF(0, 1.1, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
	for _, s in ipairs({ -1, 1 }) do
		local n = if s < 0 then "I" else "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.1, -0.6), MAT.SmoothPlastic, rgb(244, 242, 236))
		P("Iris" .. n, V3(0.16, 0.18, 0.06), cab * CF(s * 0.28, 0.1, -0.635), MAT.SmoothPlastic, c.ojo)
		P("Pupila" .. n, V3(0.08, 0.1, 0.06), cab * CF(s * 0.28, 0.1, -0.665), MAT.SmoothPlastic, rgb(10, 10, 12))
		P("Parpado" .. n, V3(0.34, 0.07, 0.08), cab * CF(s * 0.28, 0.23, -0.6), MAT.SmoothPlastic, oscurecer(c.piel, 0.84))
		P(
			"Ceja" .. n,
			V3(0.4, 0.11, 0.09),
			cab * CF(s * 0.28, 0.36, -0.61) * CFrame.Angles(0, 0, rad(s * c.ceja)),
			MAT.SmoothPlastic,
			c.pelo
		)
		P("Oreja" .. n, V3(0.12, 0.32, 0.22), cab * CF(s * 0.66, -0.02, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.96))
		P("Mejilla" .. n, V3(0.22, 0.12, 0.04), cab * CF(s * 0.4, -0.17, -0.6), MAT.SmoothPlastic, rgb(210, 130, 118), { Transparency = 0.6 })
	end
	P("Nariz", V3(0.22, 0.34, 0.26), cab * CF(0, -0.06, -0.68), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
	P("NarizPunta", V3(0.2, 0.14, 0.14), cab * CF(0, -0.2, -0.74), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	P("Boca", V3(0.36, 0.06, 0.04), cab * CF(0.02, -0.34, -0.665) * CFrame.Angles(0, 0, rad(5)), MAT.SmoothPlastic, rgb(118, 56, 52))
	P("Labio", V3(0.3, 0.05, 0.04), cab * CF(0.02, -0.39, -0.665), MAT.SmoothPlastic, rgb(172, 98, 88))

	-- Pelo oscuro, bigote fino y perilla recortada. Todo el pelo cabe en el hueco del sombrero (radio < 0.885) salvo
	-- la melena de atras, que queda por debajo del ala.
	P("PeloAtras", V3(1.24, 0.68, 0.2), cab * CF(0, 0.02, 0.61), MAT.SmoothPlastic, c.pelo)
	P("PeloNuca", V3(1.0, 0.26, 0.1), cab * CF(0, 0.47, 0.63), MAT.SmoothPlastic, c.pelo)
	P("PeloCoronilla", V3(1.16, 0.1, 1.16), cab * CF(0, 0.66, 0.02), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PeloLado", V3(0.12, 0.62, 0.86), cab * CF(s * 0.62, 0.23, 0.1), MAT.SmoothPlastic, c.pelo)
		P(
			"BigoteAla",
			V3(0.26, 0.08, 0.1),
			cab * CF(s * 0.24, -0.22, -0.68) * CFrame.Angles(0, 0, rad(s * -14)),
			MAT.SmoothPlastic,
			c.pelo
		)
	end
	P("BigoteCentro", V3(0.32, 0.1, 0.12), cab * CF(0, -0.24, -0.69), MAT.SmoothPlastic, c.pelo)
	P("Perilla", V3(0.28, 0.22, 0.14), cab * CF(0, -0.52, -0.64), MAT.SmoothPlastic, c.pelo)

	-- SOMBRERO AZUL DE ALA ANCHA CON PLUMA
	-- hb: centro de la coronilla (cara superior de la Cabeza), con el sombrero ladeado a la izquierda y algo calado
	-- hacia delante. Medidas en hb: la cabeza llega a y <= 0.09 y su semidiagonal es 0.863; el pelo de la coronilla
	-- llega a y <= 0.17. El ala y la pared de la copa dejan un hueco de radio 0.885 y la tapa empieza en y = 0.22.
	local hb = cab * CF(0, 0.625, 0) * CFrame.Angles(rad(-3), rad(4), rad(5))
	local R_HUECO = 0.885
	anillo(m, "SombreroAla", hb, 20, R_HUECO, 1.55, -0.08, 0.08, MAT.Fabric, c.sombrero)
	anillo(m, "SombreroAlaRibete", hb, 20, 1.5, 1.57, -0.08, 0.1, MAT.Fabric, c.abrigoOscuro)
	-- Pared de la copa (y -0.12..0.24) oculta tras la cinta (-0.03..0.25); solapa 0.02 con la tapa maciza
	anillo(m, "SombreroCopaPared", hb, 16, R_HUECO, 0.94, 0.06, 0.36, MAT.Fabric, c.sombrero)
	anillo(m, "SombreroBanda", hb, 16, 0.925, 0.98, 0.11, 0.28, MAT.Leather, c.cinto)
	cilindroCF(m, "SombreroCopa", hb * CF(0, 0.45, 0), 0.93, 0.46, MAT.Fabric, c.sombrero)
	cilindroCF(m, "SombreroCopaAlta", hb * CF(0, 0.7, 0), 0.86, 0.2, MAT.Fabric, c.sombrero)
	cilindroCF(m, "SombreroCopaTecho", hb * CF(0, 0.81, 0), 0.78, 0.06, MAT.Fabric, oscurecer(c.sombrero, 0.9))
	P("SombreroHebilla", V3(0.28, 0.22, 0.05), hb * CF(0, 0.09, -0.995), MAT.Metal, c.boton)
	P("SombreroHebillaCentro", V3(0.14, 0.1, 0.06), hb * CF(0, 0.09, -1.0), MAT.Leather, c.cinto)

	-- Pluma: nace en la cinta del costado izquierdo-trasero (sujeta por un broche) y se curva hacia arriba y atras
	-- rodeando la copa. Cadena de segmentos: cada tramo de canon y de barbas solapa 0.05 con el anterior.
	local giroPluma = hb * CFrame.Angles(0, rad(112), 0) -- -Z local = hacia fuera de la copa
	bola("PlumaBroche", 0.17, giroPluma * CF(0, 0.1, -0.985), MAT.Metal, c.laton)
	bola("PlumaBrocheGema", 0.09, giroPluma * CF(0, 0.1, -1.06), MAT.Glass, c.plumaPunta)

	local function cadenaPluma(prefijo: string, inicio: CFrame, tramos: { { number } }, colorBarba: (number, number) -> Color3)
		local SOLAPE = 0.05
		local cur = inicio
		cilindroCF(m, prefijo .. "Casquillo", cur * CF(0, 0.08, 0), 0.042, 0.18, MAT.Metal, c.laton)
		cur = cur * CF(0, 0.12, 0)
		for i, d in ipairs(tramos) do
			local largo, giro, ancho = d[1], d[2], d[3]
			cur = cur * CFrame.Angles(rad(-2), 0, rad(giro))
			local centro = cur * CF(0, largo / 2, 0)
			cilindroCF(m, prefijo .. "Tallo" .. tostring(i), centro, math.max(0.014, 0.028 - i * 0.002), largo + SOLAPE, MAT.SmoothPlastic, c.plumaTallo)
			if ancho > 0 then
				P(prefijo .. "Barba" .. tostring(i), V3(ancho, largo + SOLAPE * 1.6, 0.05), centro, MAT.Fabric, colorBarba(i, #tramos))
			end
			cur = cur * CF(0, largo, 0)
		end
		-- Remate de la punta, solapado con el ultimo tramo
		P(prefijo .. "Punta", V3(0.1, 0.16, 0.045), cur * CFrame.Angles(0, 0, rad(10)) * CF(0, 0.03, 0), MAT.Fabric, c.plumaPunta)
	end

	-- Pluma principal (blanca con la punta roja)
	cadenaPluma(
		"Pluma",
		giroPluma * CF(0, 0.02, -0.955) * CFrame.Angles(rad(-12), 0, rad(16)),
		{
			{ 0.24, 0, 0.12 },
			{ 0.3, 10, 0.2 },
			{ 0.3, 12, 0.26 },
			{ 0.3, 14, 0.28 },
			{ 0.28, 16, 0.26 },
			{ 0.26, 18, 0.2 },
			{ 0.22, 20, 0.13 },
		},
		function(i: number, n: number): Color3
			return if i >= n - 1 then c.plumaPunta else c.pluma
		end
	)
	-- Pluma corta de acompanamiento (roja), del mismo broche y mas abierta hacia atras
	cadenaPluma(
		"PlumaCorta",
		giroPluma * CF(0, 0.04, -0.955) * CFrame.Angles(rad(-20), 0, rad(38)),
		{
			{ 0.2, 0, 0.1 },
			{ 0.24, 14, 0.16 },
			{ 0.22, 18, 0.12 },
		},
		function(_i: number, _n: number): Color3
			return c.plumaPunta
		end
	)

	-- BRAZOS ARTICULADOS (mangas azules con vuelta oscura y galon, guantes de cuero)
	local function brazo(lado: number, p1: number, r1: number, p2: number): CFrame
		local n = if lado < 0 then "Izq" else "Der"
		local sh = tb * CF(lado * 1.42, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.88, 1.0, 0.88), sh * CF(0, -0.725, 0), MAT.Fabric, c.abrigo)
		P("CosturaManga" .. n, V3(0.03, 0.95, 0.9), sh * CF(lado * 0.44, -0.725, 0), MAT.Fabric, oscurecer(c.abrigo, 0.68))
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.82, 0.72, 0.82), codo * CFrame.Angles(p2 / 2, 0, 0), MAT.Fabric, c.abrigo)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.76, 1.15, 0.76), el * CF(0, -0.56, 0), MAT.Fabric, c.abrigo)
		P("Puno" .. n, V3(0.86, 0.24, 0.86), el * CF(0, -1.04, 0), MAT.Fabric, c.abrigoOscuro)
		P("PunoGalon" .. n, V3(0.88, 0.05, 0.88), el * CF(0, -0.93, 0), MAT.Fabric, c.ribete)
		bola("PunoBoton" .. n, 0.09, el * CF(lado * 0.44, -1.04, 0), MAT.Metal, c.boton)
		P("Mano" .. n, V3(0.62, 0.6, 0.5), el * CF(0, -1.36, 0), MAT.Leather, c.guante)
		P("Dedos" .. n, V3(0.58, 0.28, 0.46), el * CF(0, -1.7, -0.02), MAT.Leather, oscurecer(c.guante, 0.9))
		P("Pulgar" .. n, V3(0.16, 0.34, 0.2), el * CF(-lado * 0.3, -1.4, -0.1), MAT.Leather, oscurecer(c.guante, 0.9))
		return el * CF(0, -1.45, 0)
	end

	-- Derecho: cerca de la pistola enfundada; Izquierdo: gesto abierto invitando a negociar
	brazo(1, rad(-8), rad(19), rad(38)) -- algo abierto: el antebrazo pasa por fuera de la funda
	brazo(-1, rad(14), rad(-7), rad(32))

	etiqueta(hrp)

	local pr = Instance.new("ProximityPrompt")
	pr.Name = ModeloComercianteClandestino.PROMPT
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Hablar"
	pr.ObjectText = "Comerciante Clandestino"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	pr.Parent = torso

	return m
end

-- Grupos para verificar ----------------------------------------------------------------------------------------------

local CABEZA_PREFIJOS = {
	"Cabeza", "Cuello", "Pelo", "Oreja", "Ceja", "OjoBlanco", "Iris", "Pupila", "Parpado",
	"Nariz", "Mejilla", "Boca", "Labio", "Bigote", "Perilla",
}
local BRAZO_PREFIJOS = { "BrazoSup", "Codo", "Antebrazo", "Puno", "Mano", "Dedos", "Pulgar", "CosturaManga" }

local function empiezaPor(nombre: string, prefijos: { string }): boolean
	for _, p in ipairs(prefijos) do
		if string.sub(nombre, 1, #p) == p then
			return true
		end
	end
	return false
end

local function esSombrero(nombre: string): boolean
	return string.sub(nombre, 1, 8) == "Sombrero" or string.sub(nombre, 1, 5) == "Pluma"
end

-- Comprueba el modelo (tiene que estar en Workspace). Devuelve el numero de problemas y su lista; 0 = todo limpio:
--   * choques del sombrero o la pluma con la cabeza, la cara o el pelo
--   * choques de la funda o la pistola con los brazos y las manos
--   * piezas de la pluma (o del sombrero) que no estan unidas, solape a solape, a la cinta del sombrero
function ModeloComercianteClandestino.verificar(modelo: Model): (number, { string })
	local sombrero: { BasePart } = {}
	local cabeza: { BasePart } = {}
	local funda: { BasePart } = {}
	local brazos: { BasePart } = {}
	local todas: { BasePart } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(todas, d)
			if esSombrero(d.Name) then
				table.insert(sombrero, d)
			elseif empiezaPor(d.Name, CABEZA_PREFIJOS) then
				table.insert(cabeza, d)
			elseif string.sub(d.Name, 1, 5) == "Funda" or string.sub(d.Name, 1, 4) == "Arma" then
				table.insert(funda, d)
			elseif empiezaPor(d.Name, BRAZO_PREFIJOS) then
				table.insert(brazos, d)
			end
		end
	end

	-- Las consultas espaciales solo encuentran piezas con CanQuery: se activa un momento en todas
	local antes: { [BasePart]: boolean } = {}
	for _, p in ipairs(todas) do
		antes[p] = p.CanQuery
		p.CanQuery = true
	end

	local problemas: { string } = {}
	local function choques(grupoA: { BasePart }, grupoB: { BasePart })
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = grupoB
		params.RespectCanCollide = false
		for _, a in ipairs(grupoA) do
			for _, b in ipairs(Workspace:GetPartsInPart(a, params)) do
				table.insert(problemas, "choque: " .. a.Name .. " x " .. b.Name)
			end
		end
	end
	choques(sombrero, cabeza)
	choques(funda, brazos)

	-- Conexion de la pluma y el sombrero: recorrido por solapes partiendo de la cinta
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = sombrero
	params.RespectCanCollide = false
	local unida: { [BasePart]: boolean } = {}
	local pendientes: { BasePart } = {}
	for _, p in ipairs(sombrero) do
		if string.sub(p.Name, 1, 13) == "SombreroBanda" then
			unida[p] = true
			table.insert(pendientes, p)
		end
	end
	while #pendientes > 0 do
		local p = table.remove(pendientes) :: BasePart
		for _, q in ipairs(Workspace:GetPartsInPart(p, params)) do
			if not unida[q] then
				unida[q] = true
				table.insert(pendientes, q)
			end
		end
	end
	for _, p in ipairs(sombrero) do
		if not unida[p] then
			table.insert(problemas, "suelta: " .. p.Name)
		end
	end

	for p, v in pairs(antes) do
		p.CanQuery = v
	end
	return #problemas, problemas
end

return ModeloComercianteClandestino
