--!strict
--[[
ModeloGuardianAmatista (ModuleScript): construye el GUARDIAN DE AMATISTA, enemigo Nv 7 (ConfigEnemigos.GuardianAmatista).

Aspecto: un guardian de cristal que flota sobre un aura violeta. Torso y cabeza son corteza de geoda
(roca gris-parda con motas violeta) abierta por delante, con un corazon de amatista incandescente; de
hombros, espalda y cabeza brotan cristales de amatista (violeta profundo en la base, lila palido en la
punta). Brazos de cristal con garras, cola de cristal colgante envuelta en un velo espectral y tres
cristales que orbitan a su alrededor. Ojos lila brillantes, luz violeta y destellos de polvo de amatista.

Paleta (amatista real: violeta profundo -> purpura -> lavanda -> lila casi blanco en las puntas):
  AmatistaProfunda (74, 30, 120)   AmatistaMedia (124, 58, 184)   AmatistaClara (172, 116, 232)
  Lila (218, 188, 255)             Corteza geoda (70, 60, 78)      Neon nucleo (196, 120, 255)

Texturas: MaterialVariant "CristalAmatista" (base Ice) y "GeodaAmatista" (base Rock) de MaterialService.
Si no existen, las piezas usan el material base (Ice / Rock) y los mismos colores.

Rig compatible con IAEnemigos.planFlotante:
  HumanoidRootPart (invisible) + Humanoid; Torso (Cuerpo), Head (Cabeza), Brazo x2, Cola,
  Orbe_1..3 (orbitan, van al HRP), AuraSuelo (disco a ras de suelo, va al HRP y fija la altura de cadera).
  Piezas de detalle con UnidoA = "Cabeza" / "Brazo" / "Cola"; el resto se suelda al Torso.

Uso:  local M = require(ServerStorage.HerramientasMapa.ModeloGuardianAmatista)
      M.crear(padre, cfSuelo)  -- cfSuelo: posicion en el suelo y giro (su -Z es la cara)
]]

local ModeloGuardianAmatista = {}

ModeloGuardianAmatista.VARIANTE_CRISTAL = "CristalAmatista"
ModeloGuardianAmatista.VARIANTE_GEODA = "GeodaAmatista"

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local PI, rad = math.pi, math.rad
local MAT = Enum.Material

local COL = {
	Profunda = Color3.fromRGB(74, 30, 120),
	Media = Color3.fromRGB(124, 58, 184),
	Clara = Color3.fromRGB(172, 116, 232),
	Lila = Color3.fromRGB(218, 188, 255),
	Corteza = Color3.fromRGB(70, 60, 78),
	CortezaOscura = Color3.fromRGB(48, 40, 56),
	Nucleo = Color3.fromRGB(196, 120, 255),
	Ojo = Color3.fromRGB(240, 220, 255),
	Velo = Color3.fromRGB(176, 120, 240),
	Luz = Color3.fromRGB(170, 96, 255),
}

local ALTURA_FLOTE = 2.4 -- studs entre el suelo y la base del HumanoidRootPart (altura de cadera)
local TAM_RAIZ = V3(3.4, 5.2, 2.8)

type Extra = {
	forma: Enum.PartType?,
	colision: boolean?,
	transparencia: number?,
	reflejo: number?,
	unidoA: string?,
	variante: string?,
	sombra: boolean?,
}

local function aclarar(c: Color3, t: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), t)
end

local function crearParte(clase: string, padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local p = Instance.new(clase) :: BasePart
	p.Name = nombre
	p.Anchored = true
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local e: Extra = extra or {}
	if e.forma and p:IsA("Part") then
		p.Shape = e.forma
	end
	if e.variante then
		p.MaterialVariant = e.variante
	end
	local colision = e.colision == true
	p.CanCollide = colision
	p.CanTouch = colision
	p.CastShadow = e.sombra ~= false
	p.Transparency = e.transparencia or 0
	p.Reflectance = e.reflejo or 0
	if e.unidoA then
		p:SetAttribute("UnidoA", e.unidoA)
	end
	p.Parent = padre
	return p
end

local function barraVida(adornee: BasePart, nombreMostrar: string, vida: number, offsetY: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = Color3.fromRGB(26, 18, 34)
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
	lblNombre.TextColor3 = Color3.fromRGB(232, 214, 255)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = Color3.fromRGB(52, 34, 52)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = Color3.fromRGB(88, 212, 92)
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
	lblHp.Text = string.format("%d / %d", vida, vida)
	lblHp.TextColor3 = Color3.fromRGB(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

local function destellos(padre: Instance, nombre: string, ritmo: number, velocidad: NumberRange, extension: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(COL.Lila, COL.Clara)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(1.2, 2.2)
	e.Speed = velocidad
	e.SpreadAngle = Vector2.new(extension, extension)
	e.Acceleration = V3(0, 1.5, 0)
	e.Drag = 1.5
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-90, 90)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = padre
	return e
end

-- Crea el Guardian de Amatista apoyado en cfSuelo (posicion del suelo; su -Z es hacia donde mira).
function ModeloGuardianAmatista.crear(padre: Instance, cfSuelo: CFrame): Model
	local rng = Random.new(7193)
	local function rnd(a: number, b: number): number
		return rng:NextNumber(a, b)
	end

	local m = Instance.new("Model")
	m.Name = "GuardianAmatista"
	m:SetAttribute("TipoEnemigo", "GuardianAmatista")
	m:SetAttribute("GiroFrontal", 0)

	local yRaiz = ALTURA_FLOTE + TAM_RAIZ.Y / 2
	local base = cfSuelo * CF(0, yRaiz, 0)
	local hrp = crearParte("Part", m, "HumanoidRootPart", TAM_RAIZ, base, MAT.SmoothPlastic, COL.Corteza, { transparencia = 1, colision = true, sombra = false })
	m.PrimaryPart = hrp
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 2400
	hum.Health = 2400
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	barraVida(hrp, "Guardián de Amatista", 2400, 4.4)

	-- Pieza relativa al HumanoidRootPart
	local function Q(clase: string, nombre: string, tam: Vector3, off: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		return crearParte(clase, m, nombre, tam, base * off, mat, color, extra)
	end
	local GEODA = ModeloGuardianAmatista.VARIANTE_GEODA
	local CRISTAL = ModeloGuardianAmatista.VARIANTE_CRISTAL

	-- Cristal facetado: prisma de seccion romboidal + punta de dos cunas (cumbrera).
	-- 'raizCF' esta en la base del cristal y su +Y apunta hacia la punta.
	local function cristal(nombre: string, raizCF: CFrame, ancho: number, largo: number, color: Color3, unidoA: string?)
		local cuerpo = largo * 0.72
		local punta = largo - cuerpo
		local giro = raizCF * ANG(0, PI / 4, 0)
		local ex: Extra = { variante = CRISTAL, transparencia = 0.12, reflejo = 0.08, unidoA = unidoA }
		Q("Part", nombre, V3(ancho, cuerpo, ancho), giro * CF(0, cuerpo / 2, 0), MAT.Ice, color, ex)
		local cPunta = aclarar(color, 0.35)
		local exP: Extra = { variante = CRISTAL, transparencia = 0.08, reflejo = 0.1, unidoA = unidoA }
		Q("WedgePart", nombre .. "Punta", V3(ancho, punta, ancho / 2), giro * CF(0, cuerpo + punta / 2, -ancho / 4), MAT.Ice, cPunta, exP)
		Q("WedgePart", nombre .. "Punta", V3(ancho, punta, ancho / 2), giro * CF(0, cuerpo + punta / 2, ancho / 4) * ANG(0, PI, 0), MAT.Ice, cPunta, exP)
	end

	------------------------------------------------------------------
	-- Torso: corteza de geoda abierta por delante con el corazon de amatista
	------------------------------------------------------------------
	local torso = Q("Part", "Torso", V3(2.6, 2.3, 1.9), CF(0, 0.9, 0), MAT.Rock, COL.Corteza, { variante = GEODA })
	Q("Part", "Hombrera", V3(3.0, 0.7, 2.0), CF(0, 1.95, 0.05), MAT.Rock, COL.CortezaOscura, { variante = GEODA })
	Q("Part", "Abdomen", V3(1.8, 1.0, 1.4), CF(0, -0.65, 0.05), MAT.Rock, COL.CortezaOscura, { variante = GEODA })
	-- Interior de la geoda (lecho de cristal) y corazon incandescente
	Q("Part", "LechoGeoda", V3(1.9, 1.7, 0.3), CF(0, 0.95, -0.86), MAT.Ice, COL.Media, { variante = CRISTAL, reflejo = 0.1 })
	local corazon = Q("Part", "CorazonAmatista", V3(0.95, 0.95, 0.5), CF(0, 0.95, -1.02) * ANG(0, 0, rad(45)), MAT.Neon, COL.Nucleo, { sombra = false })
	local luz = Instance.new("PointLight")
	luz.Name = "LuzAmatista"
	luz.Color = COL.Luz
	luz.Brightness = 2.6
	luz.Range = 16
	luz.Shadows = false
	luz.Parent = corazon
	-- Drusa: cristalitos alrededor del corazon, apuntando al frente y abiertos hacia fuera
	for k = 1, 8 do
		local a = k / 8 * 2 * PI
		local r = 0.7
		local pos = V3(math.cos(a) * r, 0.95 + math.sin(a) * r * 0.85, -0.98)
		local dir = V3(math.cos(a) * rnd(0.5, 0.8), math.sin(a) * rnd(0.5, 0.8), -1).Unit
		-- lookAt deja -Z = dir; el giro de -90 grados en X pone el +Y del cristal en esa direccion
		cristal("Drusa", CFrame.lookAt(pos, pos + dir) * ANG(-PI / 2, 0, 0), 0.22, rnd(0.35, 0.55), if k % 2 == 0 then COL.Clara else COL.Media)
	end
	-- Cristales de los hombros (abiertos hacia fuera y arriba)
	for _, lado in ipairs({ -1, 1 }) do
		cristal("CristalHombro", CF(lado * 1.25, 2.05, 0.1) * ANG(rad(-8), 0, rad(-lado * 38)), 0.55, 1.9, COL.Media)
		cristal("CristalHombro", CF(lado * 0.95, 2.15, 0.45) * ANG(rad(18), 0, rad(-lado * 22)), 0.42, 1.4, COL.Profunda)
		cristal("CristalHombro", CF(lado * 1.4, 1.8, -0.35) * ANG(rad(-25), 0, rad(-lado * 60)), 0.34, 1.0, COL.Clara)
	end
	-- Cresta de cristales en la espalda
	local espalda = {
		{ x = 0, y = 1.4, ancho = 0.7, largo = 2.6, rx = 28, rz = 0, col = COL.Profunda },
		{ x = -0.7, y = 1.0, ancho = 0.5, largo = 1.9, rx = 38, rz = 18, col = COL.Media },
		{ x = 0.7, y = 1.0, ancho = 0.5, largo = 1.9, rx = 38, rz = -18, col = COL.Media },
		{ x = -0.35, y = 0.3, ancho = 0.38, largo = 1.3, rx = 55, rz = 10, col = COL.Clara },
		{ x = 0.4, y = 0.25, ancho = 0.38, largo = 1.2, rx = 58, rz = -12, col = COL.Clara },
	}
	for _, c in ipairs(espalda) do
		cristal("CristalEspalda", CF(c.x, c.y, 0.85) * ANG(rad(c.rx), 0, rad(c.rz)), c.ancho, c.largo, c.col)
	end

	------------------------------------------------------------------
	-- Cabeza: corteza de geoda con mascara de cristal, ojos lila y corona de cristales
	------------------------------------------------------------------
	Q("Part", "Head", V3(1.35, 1.25, 1.3), CF(0, 2.95, -0.1), MAT.Rock, COL.Corteza, { variante = GEODA })
	Q("Part", "Mascara", V3(1.15, 0.85, 0.14), CF(0, 2.85, -0.8), MAT.Ice, COL.Profunda, { variante = CRISTAL, reflejo = 0.15, unidoA = "Cabeza" })
	for _, sx in ipairs({ -0.3, 0.3 }) do
		Q("Part", "Ojo", V3(0.3, 0.13, 0.08), CF(sx, 2.95, -0.89) * ANG(0, 0, rad(sx * 30)), MAT.Neon, COL.Ojo, { sombra = false, unidoA = "Cabeza" })
	end
	cristal("Corona", CF(0, 3.5, -0.05) * ANG(rad(-6), 0, 0), 0.5, 1.6, COL.Media, "Cabeza")
	cristal("Corona", CF(-0.45, 3.45, 0.05) * ANG(rad(4), 0, rad(28)), 0.36, 1.15, COL.Clara, "Cabeza")
	cristal("Corona", CF(0.45, 3.45, 0.05) * ANG(rad(4), 0, rad(-28)), 0.36, 1.15, COL.Clara, "Cabeza")
	cristal("Corona", CF(0, 3.4, 0.45) * ANG(rad(35), 0, 0), 0.3, 0.9, COL.Profunda, "Cabeza")

	------------------------------------------------------------------
	-- Brazos de cristal con garras (flotan separados del torso, unidos por energia)
	------------------------------------------------------------------
	for _, lado in ipairs({ -1, 1 }) do
		Q("Part", "Brazo", V3(0.75, 2.4, 0.75), CF(lado * 2.0, 0.55, -0.1) * ANG(0, PI / 4, rad(lado * 6)), MAT.Ice, COL.Media, { variante = CRISTAL, transparencia = 0.1, reflejo = 0.08 })
		Q("Part", "Munequera", V3(0.95, 0.35, 0.95), CF(lado * 2.06, -0.35, -0.1) * ANG(0, PI / 4, rad(lado * 6)), MAT.Rock, COL.CortezaOscura, { variante = GEODA, unidoA = "Brazo" })
		Q("Part", "EnergiaHombro", V3(0.55, 0.55, 0.55), CF(lado * 1.85, 1.85, -0.1), MAT.Neon, COL.Nucleo, { forma = Enum.PartType.Ball, transparencia = 0.25, sombra = false, unidoA = "Brazo" })
		-- Garras: tres cristales que apuntan hacia abajo y un poco al frente
		for k = -1, 1 do
			local raizGarra = CF(lado * 2.1 + k * 0.22, -0.5, -0.15 + math.abs(k) * 0.08) * ANG(rad(-160), 0, rad(k * 12 + lado * 4))
			cristal("Garra", raizGarra, 0.24, 1.05 - math.abs(k) * 0.2, if k == 0 then COL.Clara else COL.Media, "Brazo")
		end
	end

	------------------------------------------------------------------
	-- Cola: cristal colgante bajo el abdomen, envuelto en un velo espectral
	------------------------------------------------------------------
	Q("Part", "Cola", V3(0.95, 1.9, 0.95), CF(0, -2.05, 0.05) * ANG(0, PI / 4, 0), MAT.Ice, COL.Profunda, { variante = CRISTAL, transparencia = 0.1, reflejo = 0.08 })
	-- (tras ANG(PI, 0, 0) el +Y apunta abajo; rz positivo abre la punta hacia -X y negativo hacia +X)
	cristal("ColaPunta", CF(0, -3.0, 0.05) * ANG(PI, 0, 0), 0.95, 1.0, COL.Media, "Cola")
	cristal("ColaLateral", CF(-0.45, -1.55, 0.1) * ANG(PI, 0, rad(22)), 0.45, 1.5, COL.Clara, "Cola")
	cristal("ColaLateral", CF(0.45, -1.6, 0.0) * ANG(PI, 0, rad(-24)), 0.42, 1.35, COL.Clara, "Cola")
	cristal("ColaLateral", CF(0.05, -1.5, 0.55) * ANG(PI + rad(-20), 0, 0), 0.38, 1.2, COL.Media, "Cola")
	Q("Part", "Velo", V3(3.0, 3.6, 3.0), CF(0, -1.2, 0.05), MAT.ForceField, COL.Velo, { forma = Enum.PartType.Ball, sombra = false })
	local atCola = Instance.new("Attachment")
	atCola.Name = "EstelaCola"
	atCola.Position = V3(0, -1.0, 0)
	atCola.Parent = Q("Part", "NucleoCola", V3(0.4, 0.4, 0.4), CF(0, -2.4, 0.05), MAT.Neon, COL.Nucleo, { forma = Enum.PartType.Ball, transparencia = 0.3, sombra = false, unidoA = "Cola" })
	local estela = destellos(atCola, "PolvoAmatista", 10, NumberRange.new(0.3, 1.2), 180)
	estela.Acceleration = V3(0, -0.6, 0)

	------------------------------------------------------------------
	-- Cristales en orbita (Orbe_N): giran alrededor del cuerpo (IAEnemigos.planFlotante)
	------------------------------------------------------------------
	for k = 1, 3 do
		local a = (k - 1) / 3 * 2 * PI
		local radio = 2.9
		local y = 0.6 + (k - 2) * 0.45
		local cf = CF(math.cos(a) * radio, y, math.sin(a) * radio) * ANG(rad(rnd(-20, 20)), a, rad(rnd(-20, 20)))
		-- una sola pieza por orbe (prisma romboidal): cada Orbe_N es un motor propio que gira alrededor del eje
		local orbe = Q("Part", "Orbe_" .. k, V3(0.5, 0.9, 0.5), cf * ANG(0, PI / 4, 0), MAT.Ice, if k == 2 then COL.Clara else COL.Media, { variante = CRISTAL, transparencia = 0.08, reflejo = 0.12 })
		local brillo = Instance.new("PointLight")
		brillo.Color = COL.Luz
		brillo.Brightness = 0.8
		brillo.Range = 6
		brillo.Shadows = false
		brillo.Parent = orbe
		destellos(orbe, "Destello", 3, NumberRange.new(0.1, 0.4), 180)
	end

	------------------------------------------------------------------
	-- Aura en el suelo (la pieza mas baja: fija la altura de flote)
	------------------------------------------------------------------
	local aura = Q("Part", "AuraSuelo", V3(0.1, 5.2, 5.2), CF(0, -yRaiz + 0.06, 0) * ANG(0, 0, PI / 2), MAT.Neon, COL.Media, { forma = Enum.PartType.Cylinder, transparencia = 0.72, sombra = false })
	-- anillo interior: mismo nombre para que tambien vaya al HRP y no se meza con el cuerpo
	Q("Part", "AuraSuelo", V3(0.12, 3.2, 3.2), CF(0, -yRaiz + 0.09, 0) * ANG(0, 0, PI / 2), MAT.Neon, COL.Lila, { forma = Enum.PartType.Cylinder, transparencia = 0.82, sombra = false })
	local atAura = Instance.new("Attachment")
	atAura.Name = "PolvoAura"
	atAura.Parent = aura
	local polvo = destellos(atAura, "PolvoAura", 7, NumberRange.new(0.6, 1.6), 25)
	-- el eje X del cilindro es vertical: las particulas salen hacia arriba (eje +Y del attachment girado)
	atAura.CFrame = ANG(0, 0, -PI / 2)
	polvo.Lifetime = NumberRange.new(1.4, 2.6)

	m.Parent = padre
	return m
end

return ModeloGuardianAmatista
