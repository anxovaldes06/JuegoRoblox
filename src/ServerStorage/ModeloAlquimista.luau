--!strict
-- ModeloAlquimista (ModuleScript de ServerStorage): construye el NPC Alquimista con el MISMO estilo que
-- el Mercader, el Cazador y el Herrero (construirNPC de HerramientasMapa/MapaParte1_BaseYCiudad):
-- figura de piezas ancladas (sin Humanoid), materiales Fabric/Leather/Metal/SmoothPlastic, cara de
-- piezas (ojos con iris y pupila, parpados, cejas, nariz, mejillas, boca, orejas), brazos articulados
-- rigidos y etiqueta dorada. El estilo propio es steampunk: abrigo largo de cuero, chaleco burdeos,
-- chistera con gafas de laton, monoculo, bigote de manillar, engranajes, viales, guantelete y una
-- mochila de tanques con chimenea que echa vapor.
--
-- Contrato (igual que los otros NPC): Model con HumanoidRootPart (PrimaryPart, transparente) y Torso con
-- el ProximityPrompt "HablarAlquimista". La cara mira a -Z del HumanoidRootPart; el suelo queda 3 studs
-- por debajo de su centro.

local ModeloAlquimista = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, cos, sin, PI = math.rad, math.cos, math.sin, math.pi
local MAT = Enum.Material

-- Punto del suelo delante de la puerta, compartido por SistemaAlquimista (crea el NPC en Play si no
-- existe) y por HerramientasMapa.ColocarNPCAlquimista (lo deja ya colocado en Edit, al lado de los
-- otros NPC). El marcador invisible CasaAlquimista.PuntoAlquimista manda; su LookVector da la cara.
local OFFSET_NPC = V3(-8.3, 0, -19)
local ESCALA_REFERENCIA_CASA = 0.06 -- GetScale() de la casa cuando se midio OFFSET_NPC

function ModeloAlquimista.punto(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoAlquimista", true)
	if marcador and marcador:IsA("BasePart") then
		-- La altura se busca con un rayo: si la casa se recoloca o se apoya en el terreno, el NPC sigue
		-- de pie sobre lo que haya debajo (terreno o escalon).
		local cf = marcador.CFrame
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { marcador }
		local r = Workspace:Raycast(cf.Position + V3(0, 3, 0), V3(0, -12, 0), params)
		local suelo = if r then r.Position.Y else cf.Position.Y - marcador.Size.Y / 2
		return cf.Rotation + V3(cf.Position.X, suelo, cf.Position.Z)
	end
	-- Sin marcador: offset en ejes del mundo desde el pivote (la PrimaryPart de la casa es una lamina
	-- girada, asi que su orientacion no sirve). La puerta da a -Z (la calle).
	local pivote = casa:GetPivot().Position
	local factor = casa:GetScale() / ESCALA_REFERENCIA_CASA
	local base = pivote + OFFSET_NPC * factor
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { casa }
	local r = Workspace:Raycast(V3(base.X, pivote.Y + 40, base.Z), V3(0, -120, 0), params)
	local pos = V3(base.X, if r then r.Position.Y else pivote.Y, base.Z)
	return CFrame.lookAt(pos, pos - Vector3.zAxis)
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

local DORADO = rgb(220, 170, 60) -- COL.Dorado del constructor del mapa
local HIERRO = rgb(44, 44, 50)

-- Paleta (mismo formato que PALETAS_NPC)
local C = {
	piel = rgb(222, 182, 150),
	pelo = rgb(198, 194, 188), -- canoso
	ojo = rgb(70, 130, 120),
	ceja = 6,
	camisa = rgb(96, 62, 40), -- el torso base queda bajo el abrigo
	manga = rgb(96, 62, 40),
	abrigo = rgb(96, 62, 40),
	chaleco = rgb(116, 34, 40),
	pantalon = rgb(54, 48, 52),
	bota = rgb(48, 34, 24),
	cinto = rgb(58, 38, 24),
	chistera = rgb(40, 32, 30),
	laton = rgb(206, 160, 74),
	cobre = rgb(176, 100, 58),
	crema = rgb(238, 228, 200),
	guante = rgb(52, 36, 26),
}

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
	p.Parent = padre
	return p
end

-- Cilindro con su eje a lo largo del Y del CFrame (como cilindroCF del constructor del mapa)
local function cilindroCF(padre: Instance, nombre: string, cf: CFrame, radio: number, alto: number, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end

local function segmento(padre: Instance, nombre: string, a: Vector3, b: Vector3, sx: number, sy: number, mat: Enum.Material, color: Color3)
	local cf = CFrame.lookAt((a + b) / 2, b)
	return parte(padre, nombre, V3(sx, sy, (b - a).Magnitude + 0.05), cf, mat, color)
end

-- Engranaje plano mirando a -Z del CFrame dado (aro + dientes + eje)
local function engranaje(m: Model, nombre: string, cf: CFrame, radio: number, color: Color3)
	cilindroCF(m, nombre, cf * CFrame.Angles(rad(90), 0, 0), radio, 0.06, MAT.Metal, color)
	cilindroCF(m, nombre .. "Eje", cf * CF(0, 0, -0.02) * CFrame.Angles(rad(90), 0, 0), radio * 0.35, 0.08, MAT.Metal, HIERRO)
	for i = 0, 7 do
		local a = i * PI / 4
		parte(m, nombre .. "Diente", V3(radio * 0.42, 0.09, 0.06), cf * CF(cos(a) * (radio + 0.03), sin(a) * (radio + 0.03), 0) * CFrame.Angles(0, 0, a), MAT.Metal, color)
	end
end

local function etiqueta(hrp: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaAlquimista"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(170, 42)
	bb.StudsOffset = V3(0, 4.7, 0) -- algo mas alto que los otros: la chistera es alta
	bb.MaxDistance = 60
	bb.Parent = hrp
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "ALQUIMISTA"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

local function vapor(padre: BasePart, posLocal: Vector3, orientacion: Vector3)
	local a = Instance.new("Attachment")
	a.Name = "SalidaVapor"
	a.Position = posLocal
	a.Orientation = orientacion
	a.Parent = padre
	local e = Instance.new("ParticleEmitter")
	e.Name = "Vapor"
	e.Rate = 5
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Speed = NumberRange.new(1.5, 2.5)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = V3(0.4, 1, 0)
	e.Drag = 1
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(rgb(240, 240, 245))
	e.LightInfluence = 0.5
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = a
end

-- cfSuelo: punto del suelo donde se planta, con el LookVector hacia donde mira
function ModeloAlquimista.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "NPC_Alquimista"
	local base = cfSuelo * CF(0, 3, 0) -- HumanoidRootPart: suelo en y - 3.0, cara a -Z
	local c = C
	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- tronco con ligera inclinacion y giro (pivote en la cadera), como los otros NPC
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-3), rad(-4), rad(-1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.8, 0)

	-- PIERNAS Y BOTAS (con hebilla de laton)
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.9, 2.0, 0.9), base * CF(s * 0.5, -2.0, 0), MAT.Fabric, c.pantalon, { CanCollide = true })
		P("Bota" .. n, V3(1.0, 0.5, 1.25), base * CF(s * 0.5, -2.68, -0.12), MAT.Leather, c.bota)
		P("SuelaBota" .. n, V3(1.04, 0.14, 1.3), base * CF(s * 0.5, -2.93, -0.12), MAT.Slate, rgb(30, 24, 20))
		P("VueltaBota" .. n, V3(1.06, 0.26, 1.06), base * CF(s * 0.5, -2.4, 0), MAT.Leather, oscurecer(c.bota, 1.25))
		P("HebillaBota" .. n, V3(0.22, 0.16, 0.08), base * CF(s * 0.5, -2.4, -0.55), MAT.Metal, c.laton)
		P("Rodillera" .. n, V3(0.5, 0.4, 0.06), base * CF(s * 0.5, -1.6, -0.47), MAT.Fabric, oscurecer(c.pantalon, 1.3))
	end

	-- TORSO base
	local torso = P("Torso", V3(2.0, 2.0, 1.0), tb, MAT.Fabric, c.camisa, { CanCollide = true })
	P("Cinturon", V3(2.08, 0.3, 1.08), tb * CF(0, -0.82, 0), MAT.Leather, c.cinto)
	P("Hebilla", V3(0.42, 0.3, 0.1), tb * CF(0, -0.82, -0.56), MAT.Metal, c.laton)
	P("HebillaHueco", V3(0.24, 0.16, 0.12), tb * CF(0, -0.82, -0.57), MAT.Leather, c.cinto)
	for _, s in ipairs({ -1, 1 }) do
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro", V3(0.96, 0.8, 0.98), tb * CF(s * 1.42, 0.62, 0), MAT.Leather, c.manga)
	end

	-- ABRIGO LARGO de cuero abierto por delante, con solapas y faldones hasta las rodillas
	for _, s in ipairs({ -1, 1 }) do
		P("Abrigo", V3(0.62, 2.0, 0.12), tb * CF(s * 0.7, 0, -0.56), MAT.Leather, c.abrigo)
		P("AbrigoSolapa", V3(0.3, 0.8, 0.14), tb * CF(s * 0.38, 0.52, -0.58) * CFrame.Angles(0, 0, rad(s * 14)), MAT.Leather, oscurecer(c.abrigo, 0.78))
		P("Faldon", V3(0.98, 1.6, 0.12), tb * CF(s * 0.5, -1.75, 0.6) * CFrame.Angles(rad(5), 0, 0), MAT.Leather, c.abrigo)
		P("FaldonDelantero", V3(0.56, 1.5, 0.12), tb * CF(s * 0.74, -1.7, -0.6) * CFrame.Angles(rad(-4), 0, 0), MAT.Leather, c.abrigo)
		P("FaldonLado", V3(0.12, 1.55, 1.08), tb * CF(s * 1.05, -1.72, 0), MAT.Leather, c.abrigo)
		P("FaldonRibete", V3(1.0, 0.1, 0.14), tb * CF(s * 0.5, -2.52, 0.67) * CFrame.Angles(rad(5), 0, 0), MAT.Leather, oscurecer(c.abrigo, 0.7))
	end
	P("AbrigoEspalda", V3(2.05, 2.0, 0.12), tb * CF(0, 0, 0.56), MAT.Leather, c.abrigo)
	P("AbrigoCuello", V3(1.5, 0.3, 1.1), tb * CF(0, 1.0, 0.05), MAT.Leather, oscurecer(c.abrigo, 0.85))

	-- CHALECO burdeos, pechera, pajarita, botones, reloj de bolsillo y engranaje
	P("Chaleco", V3(0.82, 1.45, 0.1), tb * CF(0, 0.02, -0.55), MAT.Fabric, c.chaleco)
	P("Pechera", V3(0.38, 0.42, 0.08), tb * CF(0, 0.74, -0.57), MAT.Fabric, c.crema)
	P("Pajarita", V3(0.46, 0.18, 0.1), tb * CF(0, 0.92, -0.6), MAT.Fabric, rgb(36, 28, 28))
	P("PajaritaNudo", V3(0.14, 0.14, 0.12), tb * CF(0, 0.92, -0.62), MAT.Fabric, rgb(24, 18, 18))
	for i = 0, 3 do
		P("Boton", V3(0.1, 0.1, 0.1), tb * CF(0.16, 0.4 - i * 0.32, -0.62), MAT.Metal, c.laton, { Shape = Enum.PartType.Ball })
	end
	P("CadenaReloj", V3(0.7, 0.05, 0.05), tb * CF(-0.2, -0.3, -0.62) * CFrame.Angles(0, 0, rad(12)), MAT.Metal, DORADO)
	P("Reloj", V3(0.22, 0.22, 0.08), tb * CF(-0.52, -0.42, -0.64), MAT.Metal, DORADO, { Shape = Enum.PartType.Ball })
	engranaje(m, "EngranajePecho", tb * CF(-0.66, 0.42, -0.64), 0.2, c.laton)

	-- HOMBRERA de cobre con remaches (hombro derecho)
	P("Hombrera", V3(1.08, 0.26, 1.1), tb * CF(1.44, 0.98, 0), MAT.Metal, c.cobre)
	P("HombreraAlta", V3(0.8, 0.14, 0.84), tb * CF(1.42, 1.17, 0), MAT.Metal, oscurecer(c.cobre, 1.15))
	for i = -1, 1 do
		P("Remache", V3(0.1, 0.1, 0.06), tb * CF(1.44 + i * 0.34, 0.98, -0.57), MAT.Metal, c.laton)
	end

	-- VIALES brillantes en el cinturon
	local coloresVial = { rgb(90, 255, 140), rgb(80, 190, 255), rgb(210, 110, 255) }
	for i, x in ipairs({ -0.62, -0.36, 0.62 }) do
		local vf = tb * CF(x, -1.18, -0.62)
		cilindroCF(m, "Vial", vf, 0.1, 0.42, MAT.Neon, coloresVial[i], { Transparency = 0.15 })
		cilindroCF(m, "VialTapon", vf * CF(0, 0.26, 0), 0.11, 0.1, MAT.Metal, c.laton)
	end

	-- MOCHILA: tanques de cobre y laton, manometro, tuberia, correas y chimenea con vapor
	cilindroCF(m, "TanquePrincipal", tb * CF(-0.42, 0.15, 1.02), 0.42, 1.7, MAT.Metal, c.cobre)
	cilindroCF(m, "TanqueAro", tb * CF(-0.42, 0.75, 1.02), 0.45, 0.1, MAT.Metal, c.laton)
	cilindroCF(m, "TanqueAro", tb * CF(-0.42, -0.45, 1.02), 0.45, 0.1, MAT.Metal, c.laton)
	cilindroCF(m, "TanqueSecundario", tb * CF(0.5, -0.05, 0.92), 0.3, 1.25, MAT.Metal, c.laton)
	cilindroCF(m, "Manometro", tb * CF(0.5, 0.62, 0.92), 0.22, 0.1, MAT.Metal, c.laton)
	cilindroCF(m, "ManometroCristal", tb * CF(0.5, 0.68, 0.92), 0.17, 0.03, MAT.Glass, rgb(245, 240, 220), { Transparency = 0.2 })
	segmento(m, "Tuberia", (tb * CF(-0.2, 0.9, 1.0)).Position, (tb * CF(0.45, 0.45, 0.92)).Position, 0.12, 0.12, MAT.Metal, c.cobre)
	local chimenea = cilindroCF(m, "Chimenea", tb * CF(-0.42, 1.38, 1.02), 0.14, 0.75, MAT.Metal, HIERRO)
	cilindroCF(m, "ChimeneaBoca", tb * CF(-0.42, 1.78, 1.02), 0.19, 0.08, MAT.Metal, c.laton)
	-- el eje del cilindro es su X local (+X = arriba); la orientacion hace que el +Y del Attachment
	-- (direccion de emision) apunte tambien hacia arriba
	vapor(chimenea, V3(0.42, 0, 0), V3(0, 0, -90))
	for _, s in ipairs({ -1, 1 }) do
		P("CorreaMochila", V3(0.2, 0.08, 1.15), tb * CF(s * 0.5, 1.03, 0.02), MAT.Leather, rgb(56, 36, 24))
	end

	-- CARA comun (igual que caraNPC)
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
		P("Mejilla" .. n, V3(0.22, 0.12, 0.04), cab * CF(s * 0.4, -0.17, -0.6), MAT.SmoothPlastic, rgb(214, 130, 116), { Transparency = 0.55 })
	end
	P("Nariz", V3(0.22, 0.34, 0.26), cab * CF(0, -0.06, -0.68), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
	P("NarizPunta", V3(0.2, 0.14, 0.14), cab * CF(0, -0.2, -0.74), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	P("Boca", V3(0.38, 0.06, 0.04), cab * CF(0, -0.34, -0.665), MAT.SmoothPlastic, rgb(120, 56, 52))
	P("Labio", V3(0.32, 0.05, 0.04), cab * CF(0, -0.39, -0.665), MAT.SmoothPlastic, rgb(176, 98, 88))

	-- PELO canoso, patillas largas y bigote de manillar
	P("PeloAtras", V3(1.26, 0.75, 0.22), cab * CF(0, 0.05, 0.62), MAT.SmoothPlastic, c.pelo)
	for _, s in ipairs({ -1, 1 }) do
		P("PeloLado", V3(0.14, 0.5, 0.9), cab * CF(s * 0.64, 0.18, 0.12), MAT.SmoothPlastic, c.pelo)
		P("Patilla", V3(0.16, 0.62, 0.34), cab * CF(s * 0.62, -0.26, -0.3), MAT.SmoothPlastic, c.pelo)
		P("BigoteRizo", V3(0.32, 0.1, 0.13), cab * CF(s * 0.36, -0.16, -0.69) * CFrame.Angles(0, 0, rad(s * -28)), MAT.SmoothPlastic, c.pelo)
		P("BigotePunta", V3(0.11, 0.11, 0.11), cab * CF(s * 0.5, -0.06, -0.69), MAT.SmoothPlastic, c.pelo, { Shape = Enum.PartType.Ball })
	end
	P("Bigote", V3(0.5, 0.14, 0.16), cab * CF(0, -0.23, -0.69), MAT.SmoothPlastic, c.pelo)

	-- MONOCULO de laton en el ojo derecho con cadenita
	local ojoD = cab * CF(0.28, 0.1, -0.69)
	cilindroCF(m, "MonoculoAro", ojoD * CFrame.Angles(rad(90), 0, 0), 0.17, 0.05, MAT.Metal, c.laton)
	cilindroCF(m, "MonoculoLente", ojoD * CF(0, 0, -0.01) * CFrame.Angles(rad(90), 0, 0), 0.13, 0.02, MAT.Glass, rgb(200, 230, 255), { Transparency = 0.5 })
	P("MonoculoCadena", V3(0.04, 0.75, 0.04), cab * CF(0.44, -0.35, -0.62) * CFrame.Angles(0, 0, rad(8)), MAT.Metal, DORADO)

	-- CHISTERA con banda de cuero, gafas de laton (lentes ambar) y engranaje lateral
	local hb = cab * CFrame.Angles(rad(-2), 0, rad(5))
	cilindroCF(m, "ChisteraAla", hb * CF(0, 0.66, 0), 1.0, 0.1, MAT.Fabric, c.chistera)
	cilindroCF(m, "ChisteraCopa", hb * CF(0, 1.28, 0), 0.62, 1.15, MAT.Fabric, c.chistera)
	cilindroCF(m, "ChisteraTecho", hb * CF(0, 1.87, 0), 0.64, 0.06, MAT.Fabric, oscurecer(c.chistera, 1.2))
	cilindroCF(m, "ChisteraBanda", hb * CF(0, 0.86, 0), 0.645, 0.24, MAT.Leather, c.cobre)
	for _, s in ipairs({ -1, 1 }) do
		local g = hb * CF(s * 0.26, 0.92, -0.6)
		cilindroCF(m, "GafaAro", g * CFrame.Angles(rad(90), 0, 0), 0.19, 0.16, MAT.Metal, c.laton)
		cilindroCF(m, "GafaLente", g * CF(0, 0, -0.09) * CFrame.Angles(rad(90), 0, 0), 0.14, 0.04, MAT.Neon, rgb(255, 170, 60), { Transparency = 0.3 })
	end
	P("GafaPuente", V3(0.16, 0.06, 0.06), hb * CF(0, 0.92, -0.64), MAT.Metal, c.laton)
	engranaje(m, "EngranajeChistera", hb * CF(0.63, 1.25, 0) * CFrame.Angles(0, rad(-90), 0), 0.17, c.laton)

	-- BRAZOS articulados (hombro -> codo -> mano), manga larga de cuero y guantes
	local function brazo(lado: number, p1: number, r1: number, p2: number): CFrame
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.42, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.88, 1.0, 0.88), sh * CF(0, -0.725, 0), MAT.Leather, c.manga)
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.82, 0.72, 0.82), codo * CFrame.Angles(p2 / 2, 0, 0), MAT.Leather, c.manga)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.76, 1.15, 0.76), el * CF(0, -0.56, 0), MAT.Leather, c.manga)
		P("Puno" .. n, V3(0.84, 0.22, 0.84), el * CF(0, -1.04, 0), MAT.Leather, oscurecer(c.manga, 0.75))
		P("Mano" .. n, V3(0.62, 0.6, 0.5), el * CF(0, -1.36, 0), MAT.Leather, c.guante)
		P("Dedos" .. n, V3(0.58, 0.28, 0.46), el * CF(0, -1.7, -0.02), MAT.Leather, oscurecer(c.guante, 0.9))
		P("Pulgar" .. n, V3(0.16, 0.34, 0.2), el * CF(-lado * 0.3, -1.4, -0.1), MAT.Leather, oscurecer(c.guante, 0.9))
		return el * CF(0, -1.45, 0)
	end

	-- derecho: presenta un matraz brillante; izquierdo: relajado con guantelete mecanico
	local manoD = brazo(1, rad(30), rad(4), rad(62))
	local manoI = brazo(-1, rad(-5), rad(-6), rad(12))

	local mf = CF(manoD.Position) * (base - base.Position)
	local matraz = P("Matraz", V3(0.75, 0.75, 0.75), mf * CF(0, 0.5, -0.25), MAT.Glass, rgb(200, 240, 255), { Shape = Enum.PartType.Ball, Transparency = 0.45 })
	P("MatrazLiquido", V3(0.58, 0.58, 0.58), mf * CF(0, 0.44, -0.25), MAT.Neon, rgb(90, 255, 140), { Shape = Enum.PartType.Ball, Transparency = 0.2 })
	cilindroCF(m, "MatrazCuello", mf * CF(0, 0.98, -0.25), 0.1, 0.42, MAT.Glass, rgb(200, 240, 255), { Transparency = 0.45 })
	cilindroCF(m, "MatrazCorcho", mf * CF(0, 1.22, -0.25), 0.11, 0.12, MAT.Wood, rgb(150, 106, 66))
	local luz = Instance.new("PointLight")
	luz.Color = rgb(90, 255, 140)
	luz.Brightness = 0.9
	luz.Range = 6
	luz.Shadows = false
	luz.Parent = matraz

	local antebrazoI = manoI * CF(0, 0.89, 0)
	P("Guantelete", V3(0.86, 0.75, 0.86), antebrazoI * CF(0, -0.05, 0), MAT.Metal, c.laton)
	P("GuanteleteAro", V3(0.9, 0.1, 0.9), antebrazoI * CF(0, 0.3, 0), MAT.Metal, c.cobre)
	P("GuanteleteAro", V3(0.9, 0.1, 0.9), antebrazoI * CF(0, -0.38, 0), MAT.Metal, c.cobre)
	P("GuanteleteTubo", V3(0.12, 0.6, 0.12), antebrazoI * CF(-0.47, -0.05, 0), MAT.Neon, rgb(80, 230, 255), { Transparency = 0.1 })
	engranaje(m, "EngranajeGuantelete", antebrazoI * CF(0, -0.05, -0.45), 0.16, c.cobre)

	etiqueta(hrp)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HablarAlquimista"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Comerciar"
	pr.ObjectText = "Alquimista"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = torso
	return m
end

return ModeloAlquimista
