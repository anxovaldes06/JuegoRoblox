--!strict
-- BancoCortarPiedra (ModuleScript de ServerStorage.HerramientasMapa):
-- Construye una estacion medieval para cortar piedra (caballete de roble con herrajes, bloque
-- de piedra en proceso de corte, sierra de bastidor con cuerda tensora, cubo de agua abrasiva,
-- sillares cortados, mazo, cincel y ProximityPrompt "CortarPiedra").
--
-- Todas las piezas ancladas. Colisionan solo las macizas (patas, travesanos, tablero, bloque de piedra,
-- cubo y sillares); polvo, herrajes, sierra, herramientas y esquirlas son decorativas (sin CanCollide,
-- CanQuery ni CanTouch), asi el jugador no tropieza con piezas finas ni el Pico las detecta como suelo.
--
-- Colocacion (punto): marcador invisible "PuntoCortePiedra" de la casa (LookVector = -Z del banco) o
-- OFFSET_BANCO en ejes LOCALES de la casa escalado con ella, con la altura del suelo firme
-- (ModeloPicapedrero.sueloEn: sin tejados, vegetacion ni piezas sin colision). ColocarZonaPicapedrero
-- nivela la huella, lo aparta de la casa si se solapan y limpia la vegetacion de alrededor.

local BancoCortarPiedra = {}

local ServerStorage = game:GetService("ServerStorage")

local V3, CF = Vector3.new, CFrame.new
local rad, PI = math.rad, math.pi
local MAT = Enum.Material

-- Utilidades de suelo y giro compartidas con el NPC de la misma zona
-- (ColocarZonaPicapedrero comprueba antes que exista, asi que esta espera no se queda colgada en Edit)
local ModeloPicapedrero = require(ServerStorage:WaitForChild("ModeloPicapedrero"))

-- Respaldo junto a la casa si no existe el marcador "PuntoCortePiedra" (ejes locales: -Z = fachada).
local OFFSET_BANCO = V3(8, 0, -14)
local ESCALA_REFERENCIA_CASA = 1
local GIRO_BANCO = rad(-18) -- el banco se abre un poco hacia el NPC
-- Huella del banco con la pila de sillares y el cubo (ancho, alto, fondo) para nivelar y comprobar solapes
BancoCortarPiedra.HUELLA = V3(10, 5.2, 5.4)
-- Caja real en ejes locales (la pila de sillares queda en -X/+Z y el cubo en +X): x de -5.2 a 4.2 y z de
-- -1.45 (lado del operario, -Z) a 2.4. ColocarZonaPicapedrero la usa para encajarlo junto al NPC.
BancoCortarPiedra.CAJA_CENTRO = V3(-0.5, 0, 0.475)
BancoCortarPiedra.CAJA_TAM = V3(9.4, 5.2, 3.85)
BancoCortarPiedra.FONDO_OPERARIO = 1.45 -- distancia del centro del banco a su borde del lado del operario

function BancoCortarPiedra.punto(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoCortePiedra", true)
	local giro: CFrame
	local base: Vector3
	if marcador and marcador:IsA("BasePart") then
		giro = ModeloPicapedrero.giroHorizontal(marcador.CFrame)
		base = marcador.Position
	else
		local pivote = casa:GetPivot()
		local factor = casa:GetScale() / ESCALA_REFERENCIA_CASA
		local giroCasa = ModeloPicapedrero.giroHorizontal(pivote)
		base = pivote.Position + giroCasa:VectorToWorldSpace(OFFSET_BANCO * factor)
		giro = giroCasa * CFrame.Angles(0, GIRO_BANCO, 0)
	end
	local _, tamCasa = casa:GetBoundingBox()
	local desde = casa:GetPivot().Position.Y + tamCasa.Y + 10
	local suelo = ModeloPicapedrero.sueloEn(base.X, base.Z, desde, ModeloPicapedrero.excluidosZona(casa)) or base.Y
	return CFrame.new(base.X, suelo, base.Z) * giro
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Extra = { [string]: any }

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = true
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
	-- Las piezas decorativas (sin colision) tampoco responden a rayos; ninguna dispara Touched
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

local C = {
	roble = rgb(108, 76, 46),
	robleOsc = rgb(78, 54, 34),
	maderaClara = rgb(146, 108, 66),
	hierro = rgb(52, 54, 60),
	acero = rgb(138, 142, 150),
	piedraBruta = rgb(154, 150, 142),
	piedraCorte = rgb(178, 174, 164),
	sillar = rgb(166, 162, 152),
	polvo = rgb(198, 194, 184),
	cuerda = rgb(186, 162, 118),
	agua = rgb(86, 134, 152),
}

-- cfSuelo: punto del suelo donde se apoya el banco (su -Z local mira hacia el operario)
function BancoCortarPiedra.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "BancoCortarPiedra"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end

	-- Base invisible de referencia en el suelo
	local baseRef = P("BaseReferencia", V3(8.5, 0.2, 5.2), cfSuelo * CF(0, 0.1, 0), MAT.SmoothPlastic, C.polvo, {
		Transparency = 1,
		CanCollide = false,
	})
	m.PrimaryPart = baseRef

	-- Lecho sutil de polvo y gravilla de cantera
	cilindroCF(m, "PolvoSueloA", cfSuelo * CF(0, 0.04, 0), 3.6, 0.08, MAT.Sand, C.polvo, { CanCollide = false })
	cilindroCF(m, "PolvoSueloB", cfSuelo * CF(-2.1, 0.04, 0.8), 1.9, 0.07, MAT.Slate, C.piedraBruta, { CanCollide = false })

	-- CABALLETE MEDIEVAL DE ROBLE (patas gruesas, vigas, travesanos, refuerzos y herrajes)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P("PataBanco", V3(0.55, 2.5, 0.55), cfSuelo * CF(sx * 2.35, 1.25, sz * 1.15) * CFrame.Angles(rad(sz * -4), 0, rad(sx * 4)), MAT.Wood, C.robleOsc)
			P("HerrajeEsquina", V3(0.62, 0.22, 0.62), cfSuelo * CF(sx * 2.3, 2.35, sz * 1.12), MAT.Metal, C.hierro, { CanCollide = false })
		end
		P("TravesanoLateral", V3(0.36, 0.36, 2.4), cfSuelo * CF(sx * 2.35, 0.85, 0), MAT.Wood, C.roble)
		P("RefuerzoDiag", V3(0.28, 1.65, 0.28), cfSuelo * CF(sx * 1.65, 1.65, 0) * CFrame.Angles(0, 0, rad(sx * -38)), MAT.Wood, C.robleOsc, { CanCollide = false })
	end
	P("VigaInferior", V3(4.9, 0.36, 0.4), cfSuelo * CF(0, 0.85, 0), MAT.Wood, C.roble)
	-- Tablon superior formado por tres vigas macizas
	for i = -1, 1 do
		P("TablonBanco", V3(6.0, 0.42, 0.88), cfSuelo * CF(0, 2.66, i * 0.94), MAT.WoodPlanks, if i == 0 then C.roble else C.robleOsc)
	end
	-- Cunas de madera que inmovilizan la piedra sobre el banco
	for _, sx in ipairs({ -1, 1 }) do
		P("CunaTope", V3(0.36, 0.34, 2.1), cfSuelo * CF(sx * 2.1, 3.02, 0), MAT.Wood, C.maderaClara)
	end

	-- BLOQUE DE PIEDRA EN PROCESO DE CORTE (dos mitades separadas por la ranura de la sierra)
	local zonaCorte = P("BloquePiedraIzq", V3(1.68, 1.62, 1.85), cfSuelo * CF(-0.92, 3.68, 0), MAT.Rock, C.piedraBruta)
	P("BloquePiedraDer", V3(1.68, 1.62, 1.85), cfSuelo * CF(0.92, 3.68, 0), MAT.Rock, C.piedraBruta)
	-- Cara interior recien aserrada (mas clara y lisa)
	P("CaraCorteIzq", V3(0.06, 1.56, 1.8), cfSuelo * CF(-0.09, 3.68, 0), MAT.Limestone, C.piedraCorte, { CanCollide = false })
	P("CaraCorteDer", V3(0.06, 1.56, 1.8), cfSuelo * CF(0.09, 3.68, 0), MAT.Limestone, C.piedraCorte, { CanCollide = false })
	-- Fondo de la ranura (aun sin terminar de partir por abajo)
	local nucleoCorte = P("NucleoCorte", V3(0.24, 0.72, 1.82), cfSuelo * CF(0, 3.22, 0), MAT.Rock, C.piedraBruta, { CanCollide = false })

	-- Emisor de polvo de piedra en la ranura (desactivado en reposo; se puede encender al cortar)
	local attPolvo = Instance.new("Attachment")
	attPolvo.Name = "PuntoPolvo"
	attPolvo.Position = V3(0, 0.55, 0)
	attPolvo.Parent = nucleoCorte

	local polvo = Instance.new("ParticleEmitter")
	polvo.Name = "PolvoPiedra"
	polvo.Enabled = false
	polvo.Rate = 24
	polvo.Lifetime = NumberRange.new(0.45, 0.9)
	polvo.Speed = NumberRange.new(1.2, 3.0)
	polvo.SpreadAngle = Vector2.new(35, 35)
	polvo.Acceleration = V3(0, -4, 0)
	polvo.Texture = "rbxasset://textures/particles/smoke_main.dds"
	polvo.Color = ColorSequence.new(C.polvo)
	polvo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.65) })
	polvo.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	polvo.Parent = attPolvo

	-- SIERRA DE BASTIDOR MEDIEVAL (asentada dentro de la ranura de corte)
	local sierra = Instance.new("Model")
	sierra.Name = "SierraBastidor"
	sierra.Parent = m

	local sf = cfSuelo * CF(0, 4.15, 0) * CFrame.Angles(rad(-8), 0, 0)
	local function PS(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(sierra, n, tam, cf, mat, col, ex)
	end

	-- Hoja metalica de la sierra dentro de la piedra + dientes
	local hoja = PS("HojaSierra", V3(0.05, 0.34, 3.15), sf * CF(0, -0.35, 0), MAT.Metal, C.acero, { CanCollide = false })
	sierra.PrimaryPart = hoja
	for i = -6, 6 do
		PS("DienteSierra", V3(0.05, 0.1, 0.12), sf * CF(0, -0.54, i * 0.22) * CFrame.Angles(rad(45), 0, 0), MAT.Metal, C.hierro, { CanCollide = false })
	end
	-- Brazos laterales del bastidor (con empuñaduras en ambos extremos)
	for _, sz in ipairs({ -1, 1 }) do
		PS("BrazoSierra", V3(0.18, 2.05, 0.2), sf * CF(0, 0.52, sz * 1.68), MAT.Wood, C.maderaClara, { CanCollide = false })
		cilindroCF(sierra, "AsaSierra", sf * CF(0, -0.35, sz * 1.98) * CFrame.Angles(rad(90), 0, 0), 0.08, 0.45, MAT.Wood, C.robleOsc, { CanCollide = false })
		PS("PasadorHoja", V3(0.24, 0.12, 0.12), sf * CF(0, -0.35, sz * 1.62), MAT.Metal, C.hierro, { CanCollide = false })
	end
	-- Travesano central, cuerda tensora superior y palanca de torsion
	PS("TravesanoSierra", V3(0.16, 0.22, 3.32), sf * CF(0, 0.62, 0), MAT.Wood, C.maderaClara, { CanCollide = false })
	cilindroCF(sierra, "CuerdaTensorA", sf * CF(0.04, 1.38, 0) * CFrame.Angles(rad(90), 0, 0), 0.04, 3.25, MAT.Fabric, C.cuerda, { CanCollide = false })
	cilindroCF(sierra, "CuerdaTensorB", sf * CF(-0.04, 1.38, 0) * CFrame.Angles(rad(90), 0, 0), 0.04, 3.25, MAT.Fabric, C.cuerda, { CanCollide = false })
	PS("PalancaTensor", V3(0.1, 0.95, 0.12), sf * CF(0, 1.05, 0.18) * CFrame.Angles(rad(14), 0, rad(8)), MAT.Wood, C.robleOsc, { CanCollide = false })

	-- HERRAMIENTAS DE APOYO SOBRE EL BANCO (mazo de madera y cincel)
	local cfMazo = cfSuelo * CF(-2.55, 2.98, -0.82) * CFrame.Angles(0, rad(32), 0)
	-- Mango tumbado sobre el tablero (antes flotaba 0.1 studs: su centro estaba en y = 3.03 con radio 0.06
	-- y la cara superior del tablero en y = 2.87)
	cilindroCF(m, "MazoMango", cfMazo * CF(0, -0.05, 0) * CFrame.Angles(0, 0, rad(90)), 0.06, 0.95, MAT.Wood, C.maderaClara, { CanCollide = false })
	cilindroCF(m, "MazoCabeza", cfMazo * CF(0.45, 0.1, 0), 0.22, 0.48, MAT.Wood, C.roble, { CanCollide = false })
	cilindroCF(m, "CincelBanco", cfSuelo * CF(-2.45, 2.92, -0.22) * CFrame.Angles(rad(90), rad(-24), 0), 0.05, 0.72, MAT.Metal, C.hierro, { CanCollide = false })

	-- CUBO DE AGUA Y ARENA ABRASIVA (junto al banco)
	local cfCubo = cfSuelo * CF(3.55, 0, -0.75)
	cilindroCF(m, "CuboMadera", cfCubo * CF(0, 0.65, 0), 0.56, 1.3, MAT.WoodPlanks, C.roble)
	cilindroCF(m, "CuboAroInf", cfCubo * CF(0, 0.28, 0), 0.585, 0.1, MAT.Metal, C.hierro, { CanCollide = false })
	cilindroCF(m, "CuboAroSup", cfCubo * CF(0, 1.02, 0), 0.585, 0.1, MAT.Metal, C.hierro, { CanCollide = false })
	cilindroCF(m, "CuboAgua", cfCubo * CF(0, 1.18, 0), 0.5, 0.06, MAT.Glass, C.agua, { Transparency = 0.25, CanCollide = false })

	-- PILA DE SILLARES YA CORTADOS (a la izquierda del banco)
	local cfPila = cfSuelo * CF(-4.2, 0, 0.35) * CFrame.Angles(0, rad(14), 0)
	P("SillarBaseA", V3(1.55, 0.85, 1.15), cfPila * CF(0, 0.425, 0), MAT.Cobblestone, C.sillar)
	P("SillarBaseB", V3(1.45, 0.85, 1.1), cfPila * CF(0.15, 0.425, 1.25) * CFrame.Angles(0, rad(-8), 0), MAT.Cobblestone, C.piedraCorte)
	P("SillarSuperior", V3(1.5, 0.8, 1.1), cfPila * CF(0.05, 1.25, 0.55) * CFrame.Angles(0, rad(6), 0), MAT.Limestone, C.piedraCorte)

	-- ESQUIRLAS DE PIEDRA EN EL SUELO
	local esquirlas = {
		{ x = -1.1, z = -1.65, s = V3(0.45, 0.22, 0.35), ry = 25 },
		{ x = 0.65, z = -1.8, s = V3(0.32, 0.18, 0.28), ry = -40 },
		{ x = 1.9, z = -1.45, s = V3(0.5, 0.24, 0.38), ry = 60 },
		{ x = -2.2, z = 1.6, s = V3(0.4, 0.2, 0.32), ry = 15 },
	}
	for i, e in ipairs(esquirlas) do
		P("Esquirla_" .. i, e.s, cfSuelo * CF(e.x, e.s.Y / 2, e.z) * CFrame.Angles(0, rad(e.ry), 0), MAT.Rock, C.piedraBruta, { CanCollide = false })
	end

	-- PROMPT DE INTERACCION
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "CortarPiedra"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Cortar piedra"
	pr.ObjectText = "Banco de cantero"
	pr.HoldDuration = 0.5
	pr.MaxActivationDistance = 10
	pr.RequiresLineOfSight = false
	-- Desactivado hasta que exista la mecanica de cortar piedra (2026-11-29, medido en Play): con la misma
	-- tecla E y Exclusivity = OnePerButton, Roblox solo muestra el prompt mas cercano, y delante del banco
	-- este tapaba el "Hablar" del Picapedrero, asi que no se podia abrir su tienda.
	pr.Enabled = false
	pr.Parent = zonaCorte

	return m
end

return BancoCortarPiedra