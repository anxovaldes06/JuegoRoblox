--!strict
-- ModeloDemoledor (ModuleScript en ServerStorage)
-- Contrato identico a ModeloAlquimista: Model con HumanoidRootPart (PrimaryPart, transparente) a 3 studs
-- del suelo mirando hacia -Z, y Torso con ProximityPrompt "HablarDemoledor".

local ModeloDemoledor = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, PI = math.rad, math.pi
local MAT = Enum.Material

local OFFSET_NPC = V3(0, 0, -19)
local ESCALA_REFERENCIA_CASA = 0.06

-- Altura del suelo bajo un punto, ignorando la propia casa (y cualquier NPC que se le pase).
local function sueloBajo(x: number, z: number, excluir: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	local r = Workspace:Raycast(V3(x, 400, z), V3(0, -800, 0), params)
	return if r then r.Position.Y else 0
end

function ModeloDemoledor.punto(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoDemoledor", true)
	if marcador and marcador:IsA("BasePart") then
		local cf = marcador.CFrame
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { marcador }
		local r = Workspace:Raycast(cf.Position + V3(0, 3, 0), V3(0, -12, 0), params)
		local suelo = if r then r.Position.Y else cf.Position.Y - marcador.Size.Y / 2
		return cf.Rotation + V3(cf.Position.X, suelo, cf.Position.Z)
	end

	-- Choza del Minero: la puerta es la malla PuertaVerde, en la cara este. El NPC se planta
	-- 6 studs fuera de la puerta, sobre el suelo, mirando hacia el camino de la vagoneta.
	local puerta = casa:FindFirstChild("PuertaVerde", true)
	if puerta and puerta:IsA("BasePart") then
		local referencia = casa:FindFirstChild("Yeso", true)
		local centro = if referencia and referencia:IsA("BasePart") then referencia.Position else casa:GetPivot().Position
		local haciaFuera = (puerta.Position - centro) * V3(1, 0, 1)
		if haciaFuera.Magnitude < 0.1 then
			haciaFuera = casa:GetPivot().LookVector * V3(1, 0, 1)
		end
		if haciaFuera.Magnitude < 0.1 then
			haciaFuera = -Vector3.zAxis
		end
		haciaFuera = haciaFuera.Unit
		local xz = puerta.Position + haciaFuera * 6
		local pos = V3(xz.X, sueloBajo(xz.X, xz.Z, { casa }), xz.Z)
		return CFrame.lookAt(pos, pos + haciaFuera)
	end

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

local DORADO = rgb(220, 170, 60)
local HIERRO = rgb(46, 48, 54)
local LATON = rgb(206, 160, 74)

local C = {
	piel = rgb(226, 178, 146),
	barba = rgb(196, 68, 24), -- barba roja cobriza
	ojo = rgb(62, 110, 148),
	ceja = 10,
	camisa = rgb(156, 142, 122),
	chaleco = rgb(64, 52, 46),
	pantalon = rgb(48, 54, 66),
	bota = rgb(52, 34, 24),
	cinto = rgb(62, 40, 26),
	guante = rgb(58, 38, 26),
	casco = rgb(86, 92, 102),
	dinamita = rgb(198, 36, 32),
	luz = rgb(255, 214, 112),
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
	bb.Name = "EtiquetaDemoledor"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(180, 42)
	bb.StudsOffset = V3(0, 4.5, 0)
	bb.MaxDistance = 60
	bb.Parent = hrp
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "DEMOLEDOR"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

local function chispasMecha(padre: BasePart)
	local a = Instance.new("Attachment")
	a.Name = "ChispasMecha"
	a.Parent = padre
	local e = Instance.new("ParticleEmitter")
	e.Name = "Chispas"
	e.Rate = 18
	e.Lifetime = NumberRange.new(0.2, 0.45)
	e.Speed = NumberRange.new(1.5, 3.2)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = V3(0, -5, 0)
	e.LightEmission = 1
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(255, 245, 160)),
		ColorSequenceKeypoint.new(0.5, rgb(255, 145, 30)),
		ColorSequenceKeypoint.new(1, rgb(220, 45, 20)),
	})
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0.02) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = a
end

function ModeloDemoledor.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "NPC_Demoledor"
	local base = cfSuelo * CF(0, 3, 0)
	local c = C

	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- Postura robusta de minero
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-4), rad(4), rad(-1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.8, 0)

	-- PIERNAS ROBUSTAS Y BOTAS DE MINERO CON PUNTERA DE HIERRO
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.94, 2.0, 0.94), base * CF(s * 0.52, -2.0, 0), MAT.Fabric, c.pantalon, { CanCollide = true })
		P("Bota" .. n, V3(1.04, 0.52, 1.28), base * CF(s * 0.52, -2.67, -0.12), MAT.Leather, c.bota)
		P("SuelaBota" .. n, V3(1.08, 0.14, 1.32), base * CF(s * 0.52, -2.93, -0.12), MAT.Slate, rgb(26, 22, 20))
		P("PunteraHierro" .. n, V3(1.06, 0.26, 0.36), base * CF(s * 0.52, -2.76, -0.6), MAT.Metal, HIERRO)
		P("VueltaBota" .. n, V3(1.08, 0.22, 1.08), base * CF(s * 0.52, -2.38, 0), MAT.Leather, oscurecer(c.bota, 1.2))
		P("Rodillera" .. n, V3(0.56, 0.44, 0.08), base * CF(s * 0.52, -1.62, -0.49), MAT.Leather, c.cinto)
	end

	-- TORSO, ROPA DE MINERO (CAMISA + CHALECO + TIRANTES)
	local torso = P("Torso", V3(2.08, 2.0, 1.06), tb, MAT.Fabric, c.camisa, { CanCollide = true })
	for _, s in ipairs({ -1, 1 }) do
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro", V3(1.0, 0.8, 1.02), tb * CF(s * 1.48, 0.62, 0), MAT.Fabric, c.camisa)
		P("ChalecoFrente" .. (s < 0 and "I" or "D"), V3(0.82, 1.88, 0.12), tb * CF(s * 0.62, 0.04, -0.56), MAT.Leather, c.chaleco)
		P("Tirante" .. (s < 0 and "I" or "D"), V3(0.22, 1.92, 0.15), tb * CF(s * 0.52, 0.04, -0.58), MAT.Leather, c.cinto)
		P("HebillaTirante" .. (s < 0 and "I" or "D"), V3(0.26, 0.16, 0.18), tb * CF(s * 0.52, -0.48, -0.59), MAT.Metal, LATON)
	end
	P("ChalecoEspalda", V3(2.12, 1.88, 0.12), tb * CF(0, 0.04, 0.56), MAT.Leather, c.chaleco)
	P("CuelloCamisa", V3(0.95, 0.24, 0.78), tb * CF(0, 0.98, -0.1), MAT.Fabric, oscurecer(c.camisa, 0.9))

	-- CINTURON DE DEMOLEDOR CON CARTUCHOS DE DINAMITA Y BOLSA DE POLVORA
	P("Cinturon", V3(2.18, 0.34, 1.16), tb * CF(0, -0.82, 0), MAT.Leather, c.cinto)
	P("Hebilla", V3(0.46, 0.34, 0.12), tb * CF(0, -0.82, -0.6), MAT.Metal, LATON)
	P("HebillaCentro", V3(0.24, 0.18, 0.14), tb * CF(0, -0.82, -0.61), MAT.Leather, c.cinto)
	-- 3 cartuchos de dinamita en la cadera derecha
	for i, x in ipairs({ 0.48, 0.68, 0.88 }) do
		local df = tb * CF(x, -0.86, -0.64) * CFrame.Angles(0, 0, rad(-6))
		cilindroCF(m, "DinamitaCinto" .. i, df, 0.09, 0.62, MAT.SmoothPlastic, c.dinamita)
		cilindroCF(m, "DinamitaMecha" .. i, df * CF(0, 0.38, 0), 0.025, 0.16, MAT.Fabric, rgb(235, 228, 206))
	end
	-- Bolsa de polvora / bombas en la cadera izquierda
	P("BolsaPolvora", V3(0.62, 0.66, 0.44), tb * CF(-0.82, -1.02, -0.46), MAT.Leather, oscurecer(c.cinto, 0.85))
	P("BolsaTapa", V3(0.64, 0.22, 0.48), tb * CF(-0.82, -0.76, -0.46), MAT.Leather, c.cinto)
	P("BolsaBroche", V3(0.14, 0.14, 0.08), tb * CF(-0.82, -0.86, -0.7), MAT.Metal, LATON)

	-- MOCHILA DE EXPLOSIVOS EN LA ESPALDA (barrilito de polvora + correas)
	cilindroCF(m, "BarrilPolvora", tb * CF(0, 0.1, 1.02), 0.56, 1.35, MAT.Wood, rgb(108, 66, 38))
	cilindroCF(m, "BarrilAroSup", tb * CF(0, 0.52, 1.02), 0.58, 0.1, MAT.Metal, HIERRO)
	cilindroCF(m, "BarrilAroInf", tb * CF(0, -0.32, 1.02), 0.58, 0.1, MAT.Metal, HIERRO)
	P("BarrilEtiqueta", V3(0.45, 0.32, 0.05), tb * CF(0, 0.1, 1.59), MAT.SmoothPlastic, c.dinamita)
	for _, s in ipairs({ -1, 1 }) do
		P("CorreaBarril", V3(0.2, 0.08, 1.15), tb * CF(s * 0.54, 1.02, 0.04), MAT.Leather, c.cinto)
	end

	-- CARA Y GRAN BARBA ROJA DE DEMOLEDOR
	P("Cabeza", V3(1.22, 1.24, 1.22), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.58, 0.4, 0.58), tb * CF(0, 1.1, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "I" or "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.1, -0.61), MAT.SmoothPlastic, rgb(244, 242, 236))
		P("Iris" .. n, V3(0.16, 0.18, 0.06), cab * CF(s * 0.28, 0.1, -0.645), MAT.SmoothPlastic, c.ojo)
		P("Pupila" .. n, V3(0.08, 0.1, 0.06), cab * CF(s * 0.28, 0.1, -0.675), MAT.SmoothPlastic, rgb(10, 10, 12))
		P("Parpado" .. n, V3(0.34, 0.07, 0.08), cab * CF(s * 0.28, 0.22, -0.61), MAT.SmoothPlastic, oscurecer(c.piel, 0.84))
		P("Ceja" .. n, V3(0.46, 0.16, 0.12), cab * CF(s * 0.28, 0.35, -0.63) * CFrame.Angles(0, 0, rad(s * -c.ceja)), MAT.SmoothPlastic, c.barba)
		P("Oreja" .. n, V3(0.14, 0.32, 0.22), cab * CF(s * 0.67, -0.02, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.95))
		P("Mejilla" .. n, V3(0.24, 0.14, 0.04), cab * CF(s * 0.42, -0.1, -0.62), MAT.SmoothPlastic, rgb(218, 122, 108), { Transparency = 0.45 })
		P("Patilla" .. n, V3(0.22, 0.64, 0.36), cab * CF(s * 0.62, -0.18, -0.26), MAT.SmoothPlastic, c.barba)
	end
	P("Nariz", V3(0.28, 0.34, 0.3), cab * CF(0, -0.04, -0.7), MAT.SmoothPlastic, rgb(222, 154, 130))
	P("NarizPunta", V3(0.28, 0.22, 0.22), cab * CF(0, -0.14, -0.78), MAT.SmoothPlastic, rgb(218, 136, 118), { Shape = Enum.PartType.Ball })
	P("HollinMejilla", V3(0.26, 0.14, 0.03), cab * CF(-0.36, -0.08, -0.63), MAT.SmoothPlastic, rgb(30, 28, 28), { Transparency = 0.35 })

	-- BIGOTE Y BARBA ROJA ESPESA EN CAPAS CON ANILLAS DE LATON
	P("BigoteCentro", V3(0.84, 0.22, 0.24), cab * CF(0, -0.24, -0.72), MAT.SmoothPlastic, c.barba)
	for _, s in ipairs({ -1, 1 }) do
		P("BigoteAla", V3(0.42, 0.18, 0.2), cab * CF(s * 0.44, -0.32, -0.7) * CFrame.Angles(0, 0, rad(s * 24)), MAT.SmoothPlastic, oscurecer(c.barba, 0.94))
	end
	P("BarbaSup", V3(1.24, 0.66, 0.56), cab * CF(0, -0.46, -0.46), MAT.SmoothPlastic, c.barba)
	P("BarbaMedia", V3(1.06, 0.62, 0.44), cab * CF(0, -0.92, -0.58) * CFrame.Angles(rad(-6), 0, 0), MAT.SmoothPlastic, oscurecer(c.barba, 0.93))
	P("BarbaPunta", V3(0.68, 0.46, 0.34), cab * CF(0, -1.32, -0.62) * CFrame.Angles(rad(-8), 0, 0), MAT.SmoothPlastic, oscurecer(c.barba, 0.86))
	P("BarbaAnilla", V3(0.46, 0.14, 0.38), cab * CF(0, -1.24, -0.62), MAT.Metal, LATON)
	P("PeloAtras", V3(1.26, 0.72, 0.26), cab * CF(0, 0.04, 0.62), MAT.SmoothPlastic, oscurecer(c.barba, 0.9))

	-- CASCO DE MINERO CON FOCO LUMINOSO
	local hc = cab * CFrame.Angles(rad(-3), 0, rad(-2))
	P("CascoCopa", V3(1.34, 0.36, 1.36), hc * CF(0, 0.8, 0), MAT.Metal, c.casco)
	P("CascoCima", V3(1.0, 0.18, 1.02), hc * CF(0, 1.06, 0), MAT.Metal, c.casco)
	P("CascoAla", V3(1.6, 0.09, 1.7), hc * CF(0, 0.54, -0.06), MAT.Metal, oscurecer(c.casco, 0.84))
	P("CascoCresta", V3(0.2, 0.18, 1.14), hc * CF(0, 1.12, 0), MAT.Metal, LATON)
	P("CascoBanda", V3(1.38, 0.12, 1.4), hc * CF(0, 0.62, 0), MAT.Leather, c.cinto)
	local focoCasco = cilindroCF(m, "CascoFoco", hc * CF(0, 0.78, -0.7) * CFrame.Angles(rad(90), 0, 0), 0.22, 0.22, MAT.Metal, LATON)
	cilindroCF(m, "CascoFocoCristal", hc * CF(0, 0.78, -0.8) * CFrame.Angles(rad(90), 0, 0), 0.16, 0.04, MAT.Neon, c.luz)
	local luzCasco = Instance.new("PointLight")
	luzCasco.Color = c.luz
	luzCasco.Brightness = 1.15
	luzCasco.Range = 10
	luzCasco.Shadows = false
	luzCasco.Parent = focoCasco

	-- BRAZOS CON MANGAS ARREMANGADAS Y GUANTES DE CUERO
	local function brazo(lado: number, p1: number, r1: number, p2: number): CFrame
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.48, 0.82, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.92, 0.88, 0.92), sh * CF(0, -0.66, 0), MAT.Fabric, c.camisa)
		P("Remango" .. n, V3(0.96, 0.22, 0.96), sh * CF(0, -1.04, 0), MAT.Fabric, oscurecer(c.camisa, 0.84))
		local codo = sh * CF(0, -1.2, 0)
		P("Codo" .. n, V3(0.82, 0.72, 0.82), codo * CFrame.Angles(p2 / 2, 0, 0), MAT.SmoothPlastic, c.piel)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.76, 1.12, 0.76), el * CF(0, -0.54, 0), MAT.SmoothPlastic, c.piel)
		P("GuantePuno" .. n, V3(0.84, 0.26, 0.84), el * CF(0, -1.0, 0), MAT.Leather, oscurecer(c.guante, 0.85))
		P("Mano" .. n, V3(0.64, 0.6, 0.52), el * CF(0, -1.34, 0), MAT.Leather, c.guante)
		P("Dedos" .. n, V3(0.6, 0.28, 0.48), el * CF(0, -1.68, -0.02), MAT.Leather, oscurecer(c.guante, 0.9))
		P("Pulgar" .. n, V3(0.16, 0.34, 0.2), el * CF(-lado * 0.32, -1.38, -0.1), MAT.Leather, oscurecer(c.guante, 0.9))
		return el * CF(0, -1.44, 0)
	end

	-- Mano derecha: fajo de dinamita con mecha encendida; mano izquierda: linterna de minero
	local manoD = brazo(1, rad(28), rad(6), rad(58))
	local manoI = brazo(-1, rad(18), rad(-6), rad(48))

	-- FAJO DE DINAMITA EN MANO DERECHA
	local df = CF(manoD.Position) * (base - base.Position) * CFrame.Angles(rad(-18), 0, rad(-12))
	local offsetsDin = { V3(-0.11, 0, -0.06), V3(0.11, 0, -0.06), V3(0, 0, 0.1) }
	for i, off in ipairs(offsetsDin) do
		cilindroCF(m, "DinamitaMano" .. i, df * CF(off.X, 0.22 + off.Y, -0.18 + off.Z), 0.1, 0.95, MAT.SmoothPlastic, c.dinamita)
	end
	cilindroCF(m, "DinamitaCintaInf", df * CF(0, -0.02, -0.18), 0.22, 0.1, MAT.Leather, HIERRO)
	cilindroCF(m, "DinamitaCintaSup", df * CF(0, 0.46, -0.18), 0.22, 0.1, MAT.Leather, HIERRO)
	cilindroCF(m, "Mecha", df * CF(0, 0.82, -0.18) * CFrame.Angles(rad(-18), 0, 0), 0.035, 0.36, MAT.Fabric, rgb(235, 228, 206))
	local puntaMecha = P("ChispaPunta", V3(0.14, 0.14, 0.14), df * CF(0, 1.0, -0.24), MAT.Neon, rgb(255, 190, 60), { Shape = Enum.PartType.Ball })
	chispasMecha(puntaMecha)

	-- LINTERNA DE MINERO ENCENDIDA EN MANO IZQUIERDA
	local lf = CF(manoI.Position) * (base - base.Position)
	P("LinternaAsa", V3(0.32, 0.08, 0.08), lf * CF(0, -0.06, -0.18), MAT.Metal, HIERRO)
	for _, s in ipairs({ -1, 1 }) do
		P("LinternaAsaLado", V3(0.07, 0.24, 0.07), lf * CF(s * 0.16, -0.18, -0.18), MAT.Metal, HIERRO)
	end
	cilindroCF(m, "LinternaTecho", lf * CF(0, -0.34, -0.18), 0.34, 0.14, MAT.Metal, HIERRO)
	cilindroCF(m, "LinternaTapaLaton", lf * CF(0, -0.26, -0.18), 0.2, 0.1, MAT.Metal, LATON)
	local cristal = cilindroCF(m, "LinternaCristal", lf * CF(0, -0.68, -0.18), 0.25, 0.56, MAT.Neon, c.luz, { Transparency = 0.12 })
	-- Barras protectoras de la jaula
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P("LinternaBarra", V3(0.05, 0.6, 0.05), lf * CF(sx * 0.25, -0.68, -0.18 + sz * 0.25), MAT.Metal, HIERRO)
		end
	end
	cilindroCF(m, "LinternaBase", lf * CF(0, -1.0, -0.18), 0.34, 0.16, MAT.Metal, HIERRO)
	cilindroCF(m, "LinternaAroBase", lf * CF(0, -0.92, -0.18), 0.3, 0.06, MAT.Metal, LATON)

	local luzLinterna = Instance.new("PointLight")
	luzLinterna.Color = c.luz
	luzLinterna.Brightness = 1.4
	luzLinterna.Range = 12
	luzLinterna.Shadows = false
	luzLinterna.Parent = cristal

	etiqueta(hrp)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HablarDemoledor"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Comerciar"
	pr.ObjectText = "Demoledor"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = torso

	return m
end

return ModeloDemoledor