--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v13 - PARTE 2 de 2
  Continua MapaParte1_BaseYCiudad (usa sus variables locales): no se ejecuta sola.
  La lanza ConstruirMapaMedieval_Completo.
============================================================================]]

-- Los enemigos siempre se colocan: si su punto esta ocupado (p. ej. por un arbusto aleatorio)
-- se busca el hueco libre mas cercano en espiral; si no hay ninguno se usa el punto original.
local function huecoCercano(x, z, margen)
	if libre(x, z, margen) then
		return x, z
	end
	for radio = 2, 12, 2 do
		for k = 0, 7 do
			local a = k * PI / 4
			local px, pz = x + cos(a) * radio, z + sin(a) * radio
			if libre(px, pz, margen) then
				return px, pz
			end
		end
	end
	return x, z
end

-- ============================================================================
-- 6. ENEMIGOS (SIN PROMPTS DE E - SOLO COMBATE POR CLICK IZQUIERDO)
-- ============================================================================
local function agregarBillboardVida(adornee, nombreMostrar, maxSalud, offsetY)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY or 3.5, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = rgb(20, 20, 26)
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
	lblNombre.TextColor3 = rgb(246, 242, 232)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = rgb(52, 34, 34)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = rgb(88, 212, 92)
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
	lblHp.Text = string.format("%d / %d", maxSalud, maxSalud)
	lblHp.TextColor3 = rgb(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

local function crearBaseEnemigo(padre, nombreModelo, nombreMostrar, x, z, yaw, hrpTam, hrpY, maxSalud, offsetVida)
	local m = Instance.new("Model")
	m.Name = nombreModelo
	m.Parent = padre

	local cfBase = CF(x, hrpY, z) * CFrame.Angles(0, yaw, 0)
	local hrp = parte(m, "HumanoidRootPart", hrpTam, cfBase, MAT.SmoothPlastic, rgb(120, 120, 120),
		{ Transparency = 1, CanCollide = true })
	m.PrimaryPart = hrp

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxSalud
	hum.Health = maxSalud
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m

	agregarBillboardVida(hrp, nombreMostrar, maxSalud, offsetVida)
	ocupar(x, z, 3.0)
	return m, hrp, cfBase
end

local function crearArana(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Arana", "Arana", x, z, yaw, V3(3.4, 2.0, 4.4), 1.0, 80, 2.6)
	local colCuerpo = rgb(34, 30, 42)
	local colAbdomen = rgb(48, 34, 58)
	local colPata = rgb(26, 24, 32)

	local torax = parte(m, "Torax", V3(1.8, 1.1, 1.8), base * CF(0, 0.15, -0.4), MAT.SmoothPlastic, colCuerpo)
	local abdomen = esfera(m, "Abdomen", (base * CF(0, 0.45, 1.25)).Position, 2.3, MAT.SmoothPlastic, colAbdomen)
	local cabeza = parte(m, "Head", V3(1.2, 0.9, 1.1), base * CF(0, 0.1, -1.55), MAT.SmoothPlastic, colCuerpo)
	soldar(hrp, torax)
	soldar(hrp, abdomen)
	soldar(hrp, cabeza)

	for _, sx in ipairs({ -0.32, -0.12, 0.12, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 0.25, -2.08)).Position, 0.2, MAT.Neon, rgb(235, 45, 45), { CanCollide = false })
		soldar(hrp, ojo)
	end

	local zPatas = { -0.95, -0.35, 0.25, 0.85 }
	for _, lado in ipairs({ -1, 1 }) do
		for i, zp in ipairs(zPatas) do
			local p0 = (base * CF(lado * 0.8, 0.15, zp)).Position
			local p1 = (base * CF(lado * 1.9, 0.75, zp + (i - 2.5) * 0.22)).Position
			local p2 = (base * CF(lado * 2.45, -0.95, zp + (i - 2.5) * 0.45)).Position
			local f1 = segmento(m, "Femur", p0, p1, 0.22, 0.22, MAT.SmoothPlastic, colPata)
			local f2 = segmento(m, "Tibia", p1, p2, 0.18, 0.18, MAT.SmoothPlastic, colPata)
			soldar(hrp, f1)
			soldar(hrp, f2)
		end
	end
	return m
end

local function crearGolem(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Golem", "Golem de Cuarzo", x, z, yaw, V3(4.2, 6.4, 3.0), 3.2, 220, 4.8)
	local colPiedraG = rgb(104, 102, 112)
	local colOscuraG = rgb(76, 74, 84)

	for _, sx in ipairs({ -1.05, 1.05 }) do
		local pierna = parte(m, "Pierna", V3(1.3, 2.7, 1.4), base * CF(sx, -1.85, 0), MAT.Rock, colOscuraG)
		local pie = parte(m, "Pie", V3(1.45, 0.55, 1.75), base * CF(sx, -2.92, -0.15), MAT.Slate, colPiedraG)
		soldar(hrp, pierna)
		soldar(hrp, pie)
	end

	local torso = parte(m, "Torso", V3(3.6, 2.8, 2.2), base * CF(0, 0.8, 0), MAT.Rock, colPiedraG)
	local nucleo = parte(m, "NucleoCuarzo", V3(1.1, 1.1, 0.4), base * CF(0, 0.85, -1.05) * CFrame.Angles(0, 0, rad(45)),
		MAT.Neon, COL.CuarzoBrillo)
	local cabeza = parte(m, "Head", V3(1.7, 1.4, 1.6), base * CF(0, 2.75, -0.15), MAT.Rock, colOscuraG)
	soldar(hrp, torso)
	soldar(hrp, nucleo)
	soldar(hrp, cabeza)

	local cr1 = parte(m, "CristalHombro1", V3(0.55, 1.5, 0.55), base * CF(1.6, 2.35, 0.1) * CFrame.Angles(rad(14), 0, rad(-22)),
		MAT.Neon, COL.Cuarzo)
	local cr2 = parte(m, "CristalHombro2", V3(0.4, 1.05, 0.4), base * CF(-1.55, 2.15, 0.2) * CFrame.Angles(rad(-10), 0, rad(24)),
		MAT.Neon, COL.Cuarzo)
	soldar(hrp, cr1)
	soldar(hrp, cr2)

	for _, sx in ipairs({ -0.38, 0.38 }) do
		local ojo = parte(m, "Ojo", V3(0.28, 0.18, 0.12), base * CF(sx, 2.85, -0.96), MAT.Neon, COL.CuarzoBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	for _, sx in ipairs({ -2.4, 2.4 }) do
		local hombro = parte(m, "Hombro", V3(1.3, 1.3, 1.4), base * CF(sx * 0.9, 1.65, 0), MAT.Slate, colOscuraG)
		local brazo = parte(m, "Brazo", V3(1.15, 3.1, 1.2), base * CF(sx, 0.0, -0.15) * CFrame.Angles(rad(8), 0, 0), MAT.Rock, colPiedraG)
		soldar(hrp, hombro)
		soldar(hrp, brazo)
	end
	return m
end

local function crearLobo(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Lobo", "Lobo", x, z, yaw, V3(2.0, 2.6, 4.2), 1.3, 100, 2.8)
	local colPelo = varia(rgb(112, 108, 104), 10)
	local colOscuro = rgb(68, 64, 62)

	local torso = parte(m, "Torso", V3(1.5, 1.25, 2.7), base * CF(0, 0.35, 0.1), MAT.SmoothPlastic, colPelo)
	local cuello = parte(m, "Cuello", V3(1.25, 1.1, 0.9), base * CF(0, 0.65, -1.25) * CFrame.Angles(rad(-18), 0, 0), MAT.SmoothPlastic, colOscuro)
	local cabeza = parte(m, "Head", V3(1.15, 0.95, 1.15), base * CF(0, 0.85, -1.9), MAT.SmoothPlastic, colPelo)
	local hocico = parte(m, "Hocico", V3(0.65, 0.55, 0.85), base * CF(0, 0.65, -2.65), MAT.SmoothPlastic, colOscuro)
	local cola = parte(m, "Cola", V3(0.38, 0.38, 1.35), base * CF(0, 0.5, 1.85) * CFrame.Angles(rad(22), 0, 0), MAT.SmoothPlastic, colOscuro)
	soldar(hrp, torso)
	soldar(hrp, cuello)
	soldar(hrp, cabeza)
	soldar(hrp, hocico)
	soldar(hrp, cola)

	for _, sx in ipairs({ -0.36, 0.36 }) do
		local oreja = parte(m, "Oreja", V3(0.28, 0.5, 0.25), base * CF(sx, 1.48, -1.75), MAT.SmoothPlastic, colOscuro)
		local ojo = parte(m, "Ojo", V3(0.18, 0.14, 0.1), base * CF(sx * 0.85, 0.95, -2.48), MAT.Neon, rgb(245, 210, 65), { CanCollide = false })
		soldar(hrp, oreja)
		soldar(hrp, ojo)
	end

	for _, sx in ipairs({ -0.52, 0.52 }) do
		for _, sz in ipairs({ -0.95, 1.05 }) do
			local pata = parte(m, "Pata", V3(0.38, 1.35, 0.42), base * CF(sx, -0.625, sz), MAT.SmoothPlastic, colOscuro)
			soldar(hrp, pata)
		end
	end
	return m
end

-- ============================================================================
-- 6b. BANDIDO (rig compatible con IAEnemigos: nombres y geometria segun contrato)
--     Marco HRP: origen en el HRP, suelo en y=-3.0, cara a -Z, brazo del arma = +X
-- ============================================================================
local function crearCuchillo(m, hrp, base, ox, oy, oz)
	local function K(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, mezcla({ CanCollide = false }, ex))
		soldar(hrp, p)
		return p
	end
	local function KC(n, cf, radio, alto, mat, col)
		local p = cilindroCF(m, n, base * cf, radio, alto, mat, col, { CanCollide = false })
		soldar(hrp, p)
		return p
	end
	local pos = CF(ox, oy, oz)
	KC("CuchilloMango", pos, 0.17, 0.7, MAT.Leather, rgb(74, 46, 28))
	for i, dy in ipairs({ -0.22, 0, 0.22 }) do
		KC("CuchilloAnillo" .. i, pos * CF(0, dy, 0), 0.2, 0.06, MAT.Leather, rgb(36, 24, 16))
	end
	K("CuchilloPomo", V3(0.36, 0.36, 0.36), pos * CF(0, 0.45, 0), MAT.Metal, COL.Dorado, { Shape = Enum.PartType.Ball })
	K("CuchilloGuarda", V3(0.24, 0.14, 0.75), pos * CF(0, -0.4, 0), MAT.Metal, rgb(150, 150, 162))
	K("CuchilloHoja", V3(0.2, 1.0, 0.45), pos * CF(0, -0.95, 0), MAT.Metal, COL.Acero)
	K("CuchilloFilo", V3(0.23, 0.98, 0.07), pos * CF(0, -0.95, -0.02), MAT.Metal, rgb(226, 232, 242))
	K("CuchilloAcanaladura", V3(0.215, 0.7, 0.07), pos * CF(0, -0.85, 0.1), MAT.Metal, rgb(58, 60, 68))
	local punta = cuna(m, "CuchilloPunta", V3(0.2, 0.4, 0.45), base * pos * CF(0, -1.65, 0) * CFrame.Angles(0, 0, PI),
		MAT.Metal, COL.Acero, { CanCollide = false })
	soldar(hrp, punta)
end

local function crearBandido(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Bandido", "Bandido", x, z, yaw, V3(2, 2, 1), 3.0, 35, 3.9)
	m:SetAttribute("GiroFrontal", 0)

	local function Q(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, ex)
		soldar(hrp, p)
		return p
	end
	local NC = { CanCollide = false }
	local BOLA = { Shape = Enum.PartType.Ball, CanCollide = false }

	local piel = rgb(204, 156, 118)
	local tunica = rgb(112, 54, 42)
	local cuero = rgb(70, 46, 30)
	local capaCol = rgb(46, 40, 46)
	local capuchaCol = rgb(34, 32, 40)
	local bandanaCol = rgb(150, 38, 34)
	local pantCol = rgb(80, 72, 60)

	-- torso y capas
	Q("Torso", V3(2.0, 2.0, 1.0), CF(), MAT.Fabric, tunica)
	Q("FaldaTunica", V3(2.1, 0.55, 1.1), CF(0, -1.2, 0), MAT.Fabric, oscurecer(tunica, 0.9), NC)
	Q("ChalecoIzq", V3(0.9, 1.7, 0.12), CF(-0.55, 0.15, -0.56), MAT.Leather, cuero, NC)
	Q("ChalecoDer", V3(0.9, 1.7, 0.12), CF(0.55, 0.15, -0.56), MAT.Leather, cuero, NC)
	Q("ChalecoEspalda", V3(1.95, 1.7, 0.1), CF(0, 0.15, 0.56), MAT.Leather, cuero, NC)
	Q("CosturaChaleco", V3(0.05, 1.5, 0.05), CF(0, 0.15, -0.6), MAT.Fabric, rgb(150, 120, 80), NC)
	Q("ParcheTunicaA", V3(0.55, 0.5, 0.05), CF(-0.5, -0.45, -0.64), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("ParcheTunicaB", V3(0.45, 0.4, 0.05), CF(0.6, 0.55, -0.64), MAT.Fabric, rgb(150, 120, 70), NC)
	Q("Cinturon", V3(2.1, 0.32, 1.1), CF(0, -0.85, 0), MAT.Leather, rgb(52, 34, 22), NC)
	Q("Hebilla", V3(0.45, 0.34, 0.1), CF(0, -0.85, -0.58), MAT.Metal, rgb(176, 160, 110), NC)
	Q("HebillaHueco", V3(0.26, 0.18, 0.12), CF(0, -0.85, -0.59), MAT.Leather, rgb(52, 34, 22), NC)
	Q("BolsaCinturon", V3(0.55, 0.6, 0.4), CF(-0.85, -1.2, -0.55), MAT.Leather, rgb(84, 56, 36), NC)
	Q("BolsaSolapa", V3(0.6, 0.25, 0.44), CF(-0.85, -0.98, -0.55), MAT.Leather, rgb(64, 42, 28), NC)
	Q("BandoleraFrente", V3(0.26, 2.35, 0.1), CF(0, 0.1, -0.64) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, cuero, NC)
	Q("BandoleraEspalda", V3(0.26, 2.35, 0.1), CF(0, 0.1, 0.62) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, cuero, NC)
	Q("BandoleraHebilla", V3(0.22, 0.24, 0.1), CF(0.35, 0.3, -0.7) * CFrame.Angles(0, 0, rad(-33)), MAT.Metal, rgb(176, 160, 110), NC)
	for i = 0, 2 do
		Q("BandoleraBolsillo", V3(0.2, 0.3, 0.12), CF(-0.2 + i * -0.18, -0.2 - i * 0.27, -0.72) * CFrame.Angles(0, 0, rad(-33)), MAT.Leather, rgb(60, 40, 26), NC)
	end
	Q("Capa", V3(2.1, 1.7, 0.2), CF(0, 0.15, 0.68), MAT.Fabric, capaCol, NC)
	Q("CapaBorde", V3(2.12, 0.14, 0.22), CF(0, -0.72, 0.7), MAT.Fabric, oscurecer(capaCol, 0.7), NC)
	Q("CapaHombros", V3(2.1, 0.35, 1.15), CF(0, 1.02, 0.04), MAT.Fabric, capaCol, NC)

	-- cabeza y cara (cara a -Z)
	Q("Cuello", V3(0.55, 0.35, 0.55), CF(0, 1.07, 0), MAT.SmoothPlastic, oscurecer(piel, 0.9), NC)
	Q("Cabeza", V3(1.3, 1.3, 1.3), CF(0, 1.8, 0), MAT.SmoothPlastic, piel)
	Q("OjoI", V3(0.28, 0.2, 0.06), CF(-0.3, 1.92, -0.665), MAT.SmoothPlastic, rgb(240, 236, 226), NC)
	Q("OjoD", V3(0.28, 0.2, 0.06), CF(0.3, 1.92, -0.665), MAT.SmoothPlastic, rgb(240, 236, 226), NC)
	Q("OjoPupilaI", V3(0.12, 0.14, 0.05), CF(-0.3, 1.92, -0.7), MAT.SmoothPlastic, rgb(16, 12, 12), NC)
	Q("OjoPupilaD", V3(0.12, 0.14, 0.05), CF(0.3, 1.92, -0.7), MAT.SmoothPlastic, rgb(16, 12, 12), NC)
	Q("CejasIzq", V3(0.42, 0.11, 0.09), CF(-0.3, 2.12, -0.68) * CFrame.Angles(0, 0, rad(-22)), MAT.SmoothPlastic, rgb(34, 24, 18), NC)
	Q("CejasDer", V3(0.42, 0.11, 0.09), CF(0.3, 2.12, -0.68) * CFrame.Angles(0, 0, rad(22)), MAT.SmoothPlastic, rgb(34, 24, 18), NC)
	Q("Nariz", V3(0.25, 0.35, 0.25), CF(0, 1.88, -0.76), MAT.SmoothPlastic, oscurecer(piel, 0.93), NC)
	Q("Cicatriz", V3(0.07, 0.5, 0.05), CF(0.38, 1.98, -0.67) * CFrame.Angles(0, 0, rad(-25)), MAT.SmoothPlastic, rgb(190, 118, 108), NC)
	Q("Bandana", V3(1.4, 0.62, 1.4), CF(0, 1.5, 0), MAT.Fabric, bandanaCol, NC)
	Q("BandanaBorde", V3(1.42, 0.1, 1.42), CF(0, 1.8, 0), MAT.Fabric, oscurecer(bandanaCol, 0.75), NC)
	Q("NudoBandana", V3(0.35, 0.35, 0.3), CF(0, 1.5, 0.82), MAT.Fabric, bandanaCol, NC)
	Q("ColaBandanaI", V3(0.15, 0.55, 0.08), CF(-0.14, 1.12, 0.9) * CFrame.Angles(0, 0, rad(10)), MAT.Fabric, bandanaCol, NC)
	Q("ColaBandanaD", V3(0.15, 0.5, 0.08), CF(0.14, 1.14, 0.9) * CFrame.Angles(0, 0, rad(-14)), MAT.Fabric, bandanaCol, NC)
	Q("CapuchaTecho", V3(1.6, 0.45, 1.65), CF(0, 2.52, 0), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaAtras", V3(1.6, 1.45, 0.3), CF(0, 1.9, 0.82), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaLadoIzq", V3(0.3, 1.35, 1.5), CF(-0.8, 1.95, 0.05), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaLadoDer", V3(0.3, 1.35, 1.5), CF(0.8, 1.95, 0.05), MAT.Fabric, capuchaCol, NC)
	Q("CapuchaFrente", V3(1.5, 0.22, 0.35), CF(0, 2.35, -0.78), MAT.Fabric, oscurecer(capuchaCol, 0.8), NC)
	Q("SombraCapucha", V3(1.2, 0.14, 0.05), CF(0, 2.22, -0.67), MAT.SmoothPlastic, rgb(14, 12, 16), { CanCollide = false, Transparency = 0.4 })

	-- brazos (una sola parte por brazo), mangas, brazales, manos
	Q("BrazoDer", V3(0.8, 2.0, 0.8), CF(1.4, 0, 0), MAT.SmoothPlastic, piel)
	Q("BrazoIzq", V3(0.8, 2.0, 0.8), CF(-1.4, 0, 0), MAT.SmoothPlastic, piel)
	Q("MangaDer", V3(0.92, 1.3, 0.92), CF(1.4, 0.35, 0), MAT.Fabric, oscurecer(tunica, 1.05), NC)
	Q("MangaIzq", V3(0.92, 1.3, 0.92), CF(-1.4, 0.35, 0), MAT.Fabric, oscurecer(tunica, 1.05), NC)
	Q("ParcheMangaIzq", V3(0.5, 0.4, 0.95), CF(-1.4, 0.4, 0), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("BrazalDer", V3(0.9, 0.45, 0.9), CF(1.4, -0.55, 0), MAT.Leather, cuero, NC)
	Q("BrazalIzq", V3(0.9, 0.45, 0.9), CF(-1.4, -0.55, 0), MAT.Fabric, rgb(150, 130, 96), NC)
	Q("ManoDer", V3(0.65, 0.65, 0.65), CF(1.4, -0.95, 0), MAT.SmoothPlastic, piel)
	Q("ManoIzq", V3(0.65, 0.65, 0.65), CF(-1.4, -0.95, 0), MAT.SmoothPlastic, piel)
	-- hombrera de cuero asimetrica (solo lado derecho)
	Q("HombreraDer", V3(1.2, 0.3, 1.25), CF(1.5, 1.1, 0) * CFrame.Angles(0, 0, rad(-12)), MAT.Leather, cuero, NC)
	Q("HombreraSup", V3(0.9, 0.2, 1.0), CF(1.5, 1.3, 0) * CFrame.Angles(0, 0, rad(-12)), MAT.Leather, oscurecer(cuero, 1.2), NC)
	for i = -1, 1 do
		Q("HombreraRemache", V3(0.12, 0.12, 0.12), CF(1.5 + i * 0.2, 1.4 + i * 0.04, -0.4), MAT.Metal, rgb(176, 160, 110), BOLA)
	end
	Q("ParcheHombroIzq", V3(0.6, 0.3, 0.9), CF(-1.4, 1.05, 0), MAT.Fabric, rgb(150, 120, 70), NC)

	-- piernas, botas con vuelta
	Q("PiernaDer", V3(0.95, 2.0, 0.95), CF(0.5, -2.0, 0), MAT.Fabric, pantCol)
	Q("PiernaIzq", V3(0.95, 2.0, 0.95), CF(-0.5, -2.0, 0), MAT.Fabric, pantCol)
	Q("ParcheRemiendoA", V3(0.55, 0.5, 0.04), CF(0.5, -1.6, -0.49), MAT.Fabric, rgb(110, 60, 50), NC)
	Q("ParcheRemiendoB", V3(0.5, 0.55, 0.04), CF(-0.5, -2.0, -0.49), MAT.Fabric, rgb(86, 96, 64), NC)
	Q("CorreaPantalonD", V3(1.0, 0.1, 1.0), CF(0.5, -1.9, 0), MAT.Leather, cuero, NC)
	Q("BotaDer", V3(1.0, 0.45, 1.25), CF(0.5, -2.775, -0.12), MAT.Leather, rgb(48, 34, 26))
	Q("BotaIzq", V3(1.0, 0.45, 1.25), CF(-0.5, -2.775, -0.12), MAT.Leather, rgb(48, 34, 26))
	Q("VueltaBotaDer", V3(1.08, 0.22, 1.08), CF(0.5, -2.47, 0), MAT.Leather, rgb(80, 58, 40), NC)
	Q("VueltaBotaIzq", V3(1.08, 0.22, 1.08), CF(-0.5, -2.47, 0), MAT.Leather, rgb(80, 58, 40), NC)

	-- cuchillo detallado en la mano derecha (hoja hacia abajo)
	crearCuchillo(m, hrp, base, 1.4, -0.95, 0)
	return m
end

-- ============================================================================
-- 6c. GOBLIN (rig compatible con IAEnemigos)
-- ============================================================================
local function crearGoblin(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Goblin", "Goblin", x, z, yaw, V3(1.6, 1.4, 0.9), 2.0, 25, 3.0)
	m:SetAttribute("TipoEnemigo", "Goblin")

	local piel   = rgb(102, 148, 76)
	local oscuro = rgb( 72, 108, 56)
	local NC = { CanCollide = false }

	local function Q(n, tam, cf, mat, col, ex)
		local p = parte(m, n, tam, base * cf, mat, col, ex)
		soldar(hrp, p)
		return p
	end

	Q("Torso",     V3(1.1, 1.0, 0.8),   CF(0,     0.15,  0),    MAT.SmoothPlastic, piel)
	Q("Head",      V3(0.95, 0.80, 0.90), CF(0,     1.05, -0.05), MAT.SmoothPlastic, piel)
	Q("OjoI",      V3(0.20, 0.15, 0.08), CF(-0.22, 1.15, -0.50), MAT.Neon, rgb(230, 190, 40), NC)
	Q("OjoD",      V3(0.20, 0.15, 0.08), CF( 0.22, 1.15, -0.50), MAT.Neon, rgb(230, 190, 40), NC)
	Q("OrejaI", V3(0.08, 0.50, 0.38),
		CF(-0.52, 1.42, -0.08) * CFrame.Angles(0, rad(-10), rad(-32)), MAT.SmoothPlastic, oscuro, NC)
	Q("OrejaD", V3(0.08, 0.50, 0.38),
		CF( 0.52, 1.42, -0.08) * CFrame.Angles(0,  rad(10),  rad(32)), MAT.SmoothPlastic, oscuro, NC)
	for _, sx in ipairs({ -0.38, 0.38 }) do
		Q("Pierna", V3(0.40, 0.85, 0.40), CF(sx, -0.68, 0), MAT.SmoothPlastic, oscuro)
	end
	Q("BrazoI",    V3(0.36, 0.80, 0.36), CF(-0.73, 0.22, 0), MAT.SmoothPlastic, piel)
	Q("BrazoD",    V3(0.36, 0.80, 0.36), CF( 0.73, 0.22, 0), MAT.SmoothPlastic, piel)
	Q("ClavaMango", V3(0.18, 1.0, 0.18),
		CF(0.76, -0.05, -0.46) * CFrame.Angles(rad(28), 0, rad(-8)), MAT.WoodPlanks, COL.MaderaOscura, NC)
	Q("ClavaNudo", V3(0.48, 0.38, 0.48),
		CF(0.76, 0.46, -0.76) * CFrame.Angles(rad(28), 0, 0), MAT.Wood, varia(COL.Madera, 15),
		mezcla(NC, { Shape = Enum.PartType.Ball }))
	return m
end

-- (declarada antes, en la seccion 2: la usan tambien los pinos de la cordillera)
function construirArbol(padre, x, z, estilo, escala, opciones)
	opciones = opciones or {}
	local s = escala or 1
	local m = Instance.new("Model")
	m.Name = opciones.nombre or "Arbol"
	m.Parent = padre

	local colTronco = opciones.colTronco or varia(COL.MaderaOscura, 8)
	local colHojas = opciones.colHojas or varia(HOJAS[rndI(1, #HOJAS)], 10)
	local altoTronco = (estilo == "pino" and 9.5 or 8.5) * s
	local radioTronco = (estilo == "pino" and 0.75 or 0.95) * s

	cilindro(m, "Tronco", V3(x, altoTronco * 0.5 - 0.5, z), radioTronco, altoTronco + 1.0, MAT.Wood, colTronco)
	for i = 1, 3 do
		local a = i * (2 * PI / 3) + rnd(-0.25, 0.25)
		parte(m, "Raiz" .. i, V3(0.55 * s, 0.9 * s, 1.6 * s),
			CF(x + cos(a) * radioTronco * 1.1, 0.25 * s, z + sin(a) * radioTronco * 1.1) * CFrame.Angles(rad(18), -a + PI / 2, 0),
			MAT.Wood, colTronco)
	end

	local yCopa = altoTronco - 0.4 * s
	local radioCopa = 4.6 * s
	if estilo == "pino" then
		for nivel = 1, 4 do
			local d = (7.4 - nivel * 1.35) * s
			local yn = (altoTronco * 0.55) + nivel * 2.1 * s
			cilindro(m, "CopaPino" .. nivel, V3(x, yn, z), d * 0.5, 2.3 * s, MAT.Grass, varia(colHojas, 8))
		end
		esfera(m, "PuntaPino", V3(x, altoTronco * 0.55 + 9.6 * s, z), 2.0 * s, MAT.Grass, varia(colHojas, 8))
	else
		esfera(m, "CopaCentro", V3(x, yCopa + 1.8 * s, z), 7.2 * s, MAT.Grass, colHojas)
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.2, 0.2)
			esfera(m, "CopaLado" .. i, V3(x + cos(a) * 2.4 * s, yCopa + rnd(0.5, 1.8) * s, z + sin(a) * 2.4 * s),
				rnd(4.6, 5.8) * s, MAT.Grass, varia(colHojas, 10))
		end
	end

	-- Solo se genera tela en ZonaTela cuando opciones.conTela == true
	if opciones.conTela then
		m:SetAttribute("TieneTela", true)
		m:SetAttribute("TipoRecurso", "Tela")
		for i = 1, 3 do
			local a = (i / 3) * 2 * PI + rnd(-0.3, 0.3)
			local pCopa = V3(x + cos(a) * (radioCopa * 0.62), yCopa - 0.3 * s, z + sin(a) * (radioCopa * 0.62))
			local pTronco = V3(x + cos(a) * (radioTronco * 0.9), yCopa * 0.48, z + sin(a) * (radioTronco * 0.9))
			segmento(m, "HiloTela" .. i, pCopa, pTronco, 0.16, 0.16, MAT.Fabric, COL.Tela, { Transparency = 0.2, CanCollide = false })
			parte(m, "TelaranaColgante" .. i, V3(1.6 * s, 2.2 * s, 0.12),
				CF(pCopa.X, pCopa.Y - 1.1 * s, pCopa.Z) * CFrame.Angles(0, -a, 0),
				MAT.Fabric, COL.TelaSeda, { Transparency = 0.3, CanCollide = false })
		end
	end

	-- Solo se genera savia en los arboles seleccionados del unico bosque de lobos
	if opciones.conSavia then
		m:SetAttribute("TieneSavia", true)
		m:SetAttribute("TipoRecurso", "Savia")
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.25, 0.25)
			local rx = x + cos(a) * (radioCopa * 0.52)
			local rz = z + sin(a) * (radioCopa * 0.52)
			local largoHilo = rnd(1.5, 2.6) * s
			local yInicio = yCopa - 0.1 * s
			cilindro(m, "SaviaColgante" .. i, V3(rx, yInicio - largoHilo * 0.5, rz), 0.12 * s, largoHilo,
				MAT.Neon, COL.Savia, { Transparency = 0.15, CanCollide = false })
			esfera(m, "GotaSavia" .. i, V3(rx, yInicio - largoHilo, rz), 0.42 * s,
				MAT.Neon, COL.SaviaBrillo, { Transparency = 0.1, CanCollide = false })
		end
		local angCubo = rnd(0, 2 * PI)
		local cx = x + cos(angCubo) * (radioTronco + 0.95)
		local cz = z + sin(angCubo) * (radioTronco + 0.95)
		local cubo = Instance.new("Model")
		cubo.Name = "NodoSavia"
		cubo:SetAttribute("TipoRecurso", "Savia")
		cubo.Parent = m
		cilindro(cubo, "CuboMadera", V3(cx, 0.65, cz), 0.72, 1.3, MAT.WoodPlanks, COL.Madera)
		cilindro(cubo, "SaviaCubo", V3(cx, 1.18, cz), 0.62, 0.22, MAT.Neon, COL.SaviaBrillo)
		segmento(cubo, "Espita", V3(x + cos(angCubo) * radioTronco, 2.0, z + sin(angCubo) * radioTronco),
			V3(cx, 1.75, cz), 0.2, 0.2, MAT.Wood, COL.MaderaOscura)
		cilindro(cubo, "ChorroSavia", V3(cx, 1.48, cz), 0.08, 0.6, MAT.Neon, COL.Savia, { CanCollide = false })
	end

	ocupar(x, z, 3.8 * s)
	return m
end

local function construirArbusto(padre, x, z, escala)
	local s = escala or 1
	local col = varia(HOJAS[rndI(1, #HOJAS)], 12)
	local m = Instance.new("Model")
	m.Name = "Arbusto"
	m.Parent = padre
	esfera(m, "Copa1", V3(x, 0.95 * s, z), 2.4 * s, MAT.Grass, col)
	esfera(m, "Copa2", V3(x + 0.8 * s, 0.75 * s, z + 0.45 * s), 1.8 * s, MAT.Grass, varia(col, 10))
	esfera(m, "Copa3", V3(x - 0.7 * s, 0.7 * s, z - 0.4 * s), 1.7 * s, MAT.Grass, varia(col, 10))
	ocupar(x, z, 1.9 * s)
	return m
end
-- ============================================================================
-- 7. ZONA DE TELA Y ARANAS - Unico lugar con telaranas detalladas.
--    Sus coordenadas son las originales (centro ~(-215, 55)); enZona() la traslada a ZONAS.Tela.
-- ============================================================================
local function crearTelaranaDetallada(padre, nombre, x, z, yaw)
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Tela")
	m.Parent = padre

	local baseCF = CF(x, 2.2, z) * CFrame.Angles(0, yaw, 0)
	local nucleo = parte(m, "NucleoTelarana", V3(2.8, 2.8, 0.8), baseCF, MAT.SmoothPlastic, COL.Tela, {
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
	})
	m.PrimaryPart = nucleo

	-- Postes de apoyo para que no flote
	cilindroCF(m, "EstacaIzq", CF(x, 0, z) * CFrame.Angles(0, yaw, 0) * CF(-1.95, 1.8, 0), 0.14, 3.6, MAT.Wood, COL.MaderaOscura)
	cilindroCF(m, "EstacaDer", CF(x, 0, z) * CFrame.Angles(0, yaw, 0) * CF(1.95, 1.8, 0), 0.14, 3.6, MAT.Wood, COL.MaderaOscura)

	-- 8 hilos radiales
	for r = 1, 8 do
		local a = (r / 8) * PI
		parte(m, "HiloTela_" .. r, V3(0.08, 3.9, 0.08), baseCF * CFrame.Angles(0, 0, a), MAT.Fabric, COL.Tela, {
			Transparency = 0.15,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- 3 anillos concentricos de seda
	for nivel, radAnillo in ipairs({ 0.65, 1.25, 1.85 }) do
		local segs = 8
		local largoSeg = 2 * radAnillo * math.tan(PI / segs) + 0.08
		for s = 1, segs do
			local a = (s / segs) * 2 * PI
			local pLocal = CF(cos(a) * radAnillo, sin(a) * radAnillo, 0) * CFrame.Angles(0, 0, a + PI / 2)
			parte(m, "TelaAnillo_" .. nivel .. "_" .. s, V3(largoSeg, 0.07, 0.07), baseCF * pLocal, MAT.Fabric, COL.TelaSeda, {
				Transparency = 0.22,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end

	ocupar(x, z, 2.4)
	return m
end

local function construirZonaTela(raiz)
	local f = carpeta(raiz, "ZonaTela")
	local fArboles = carpeta(f, "Arboles")
	local fNodos = carpeta(f, "NodosTela")
	local fEnemigos = carpeta(f, "Enemigos")

	local arbolesTela = {
		{ x = -240, z = 28,  escala = 1.05, conTela = true  },
		{ x = -222, z = 24,  escala = 0.95, conTela = false },
		{ x = -196, z = 30,  escala = 1.10, conTela = true  },
		{ x = -242, z = 56,  escala = 1.00, conTela = false },
		{ x = -216, z = 54,  escala = 1.15, conTela = true  },
		{ x = -190, z = 58,  escala = 0.95, conTela = false },
		{ x = -238, z = 84,  escala = 1.05, conTela = false },
		{ x = -212, z = 86,  escala = 1.00, conTela = true  },
		{ x = -188, z = 84,  escala = 0.92, conTela = false },
		{ x = -202, z = 44,  escala = 0.90, conTela = false },
	}
	for i, a in ipairs(arbolesTela) do
		if libre(a.x, a.z, 3.5) then
			construirArbol(fArboles, a.x, a.z, (i % 3 == 0) and "pino" or "roble", a.escala, {
				nombre = a.conTela and ("ArbolConTela_" .. i) or ("Arbol_" .. i),
				conTela = a.conTela,
			})
		end
	end

	-- Telaranas detalladas unicamente dentro de ZonaTela (bosque de aranas)
	local nodos = {
		{ x = -230, z = 40 }, { x = -206, z = 34 }, { x = -228, z = 68 },
		{ x = -202, z = 68 }, { x = -224, z = 80 }, { x = -194, z = 72 },
		{ x = -235, z = 48 }, { x = -214, z = 42 }, { x = -209, z = 60 },
		{ x = -232, z = 76 },
	}
	for i, n in ipairs(nodos) do
		if libre(n.x, n.z, 2.2) then
			crearTelaranaDetallada(fNodos, "NodoTela_" .. i, n.x, n.z, rnd(0, PI))
		end
	end

	local aranas = {
		{ x = -232, z = 50, yaw = rad(35) },
		{ x = -208, z = 48, yaw = rad(-60) },
		{ x = -220, z = 74, yaw = rad(140) },
		{ x = -196, z = 78, yaw = rad(-125) },
	}
	for _, e in ipairs(aranas) do
		local x, z = huecoCercano(e.x, e.z, 2.2)
		crearArana(fEnemigos, x, z, e.yaw)
	end
end

-- ============================================================================
-- 8. ZONA DE GOLEMS Y CUARZO (fusionadas, esquina NE pegada a la cordillera)
--    Las rocas donde aparecen los Golems llevan vetas y cristales de cuarzo integrados.
--    Cada formacion es un Model "VetaCuarzo_N" (TipoRecurso = "Cuarzo") que se pica con el Pico
--    (Mineria), igual que las vetas de Carbon; no tiene prompt de E. No quedan rocas sueltas de las zonas antiguas.
-- ============================================================================
local function cristalCuarzo(padre, base, off, alto, ancho, inclinacion, brillante)
	local cf = base * CF(off) * CFrame.Angles(inclinacion.X, inclinacion.Y, inclinacion.Z)
	local cuerpo = parte(padre, "CristalCuarzo", V3(ancho, alto, ancho), cf * CF(0, alto / 2, 0),
		brillante and MAT.Neon or MAT.Glass, brillante and COL.CuarzoBrillo or COL.Cuarzo,
		{ Transparency = brillante and 0.12 or 0.22 })
	-- punta piramidal (dos cunas)
	for _, giro in ipairs({ 0, PI }) do
		cuna(padre, "CristalCuarzoPunta", V3(ancho, ancho * 0.9, ancho / 2), cf * CF(0, alto + ancho * 0.45, 0) * CFrame.Angles(0, giro, 0) * CF(0, 0, ancho / 4),
			brillante and MAT.Neon or MAT.Glass, brillante and COL.CuarzoBrillo or COL.Cuarzo, { Transparency = brillante and 0.12 or 0.22 })
	end
	return cuerpo
end

local function formacionCuarzo(padre, nombre, x, z, s)
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Cuarzo")
	m.Parent = padre
	local yaw = rnd(0, 2 * PI)
	local base = CF(x, 0, z) * CFrame.Angles(0, yaw, 0)

	-- Roca madre: bloque principal y dos laterales, con vetas luminosas incrustadas
	local roca = parte(m, "RocaBase", V3(5.2 * s, 3.6 * s, 4.6 * s), base * CF(0, 1.4 * s, 0) * CFrame.Angles(rad(4), 0, rad(-5)),
		MAT.Rock, varia(COL.Roca, 12))
	parte(m, "RocaLado1", V3(3.2 * s, 2.4 * s, 3.0 * s), base * CF(2.4 * s, 0.9 * s, 1.0 * s) * CFrame.Angles(0, rad(28), rad(8)),
		MAT.Slate, varia(COL.RocaOscura, 10))
	parte(m, "RocaLado2", V3(2.8 * s, 2.0 * s, 2.7 * s), base * CF(-2.2 * s, 0.75 * s, -0.9 * s) * CFrame.Angles(rad(-6), rad(-22), 0),
		MAT.Rock, varia(COL.RocaClara, 10))
	for k = 1, 3 do
		local cfV = roca.CFrame * CF(rnd(-1.6, 1.6) * s, rnd(-0.6, 0.9) * s, (2.3 * s + 0.02) * ((k % 2 == 0) and 1 or -1))
			* CFrame.Angles(0, 0, rad(rnd(-60, 60)))
		parte(m, "VetaCuarzo", V3(rnd(2.2, 3.6) * s, 0.22 * s, 0.12), cfV, MAT.Neon, COL.CuarzoBrillo, { Transparency = 0.18, CanCollide = false })
	end

	-- Racimo de cristales que brota de la roca
	local nCristales = rndI(4, 6)
	local primero
	for k = 1, nCristales do
		local ang = (k / nCristales) * 2 * PI + rnd(-0.25, 0.25)
		local off = V3(cos(ang) * 1.2 * s, 2.6 * s, sin(ang) * 1.2 * s)
		local cr = cristalCuarzo(m, base, off, rnd(2.2, 4.2) * s, rnd(0.55, 0.95) * s,
			V3(rad(rnd(-24, 24)), ang, rad(rnd(-24, 24))), k % 2 == 0)
		primero = primero or cr
	end
	-- Cristales pequenos al pie
	for _ = 1, 3 do
		local ang = rnd(0, 2 * PI)
		local d = rnd(2.8, 3.6) * s
		cristalCuarzo(m, CF(x + cos(ang) * d, 0, z + sin(ang) * d), V3(0, -0.2, 0), rnd(0.8, 1.6) * s, rnd(0.3, 0.5) * s,
			V3(rad(rnd(-30, 30)), rnd(0, PI), rad(rnd(-30, 30))), rng:NextNumber() < 0.5)
	end
	if primero then
		luz(primero, COL.CuarzoBrillo, 1.1, 16)
	end
	ocupar(x, z, 4.6 * s)
	return m
end

local function construirZonaGolems(raiz)
	local f = carpeta(raiz, "ZonaGolems")
	local Z = ZONAS.Golems
	local fFormaciones = carpeta(f, "Formaciones")
	local fDeco = carpeta(f, "Decoracion")
	local fEnemigos = carpeta(f, "Enemigos")
	local cx, cz = Z.x, Z.z
	-- direccion hacia el centro del mapa (la entrada mira hacia alli)
	local haciaCentro = V3(-cx, 0, -cz).Unit
	local lateral = V3(-haciaCentro.Z, 0, haciaCentro.X)
	local function local2D(adelante, lado)
		local p = V3(cx, 0, cz) + haciaCentro * adelante + lateral * lado
		return p.X, p.Z
	end

	-- Geoda central: gran racimo de cuarzo sobre un monticulo de roca
	do
		local gx, gz = local2D(-14, 0)
		local base = CF(gx, 0, gz)
		parte(fDeco, "MonticuloGeoda", V3(13, 4, 11), base * CF(0, 1.2, 0) * CFrame.Angles(rad(5), rad(20), rad(-4)), MAT.Slate, COL.RocaOscura)
		parte(fDeco, "MonticuloGeoda", V3(9, 3, 8), base * CF(3, 2.6, -1) * CFrame.Angles(0, rad(-35), rad(9)), MAT.Rock, varia(COL.Roca, 10))
		for k = 1, 9 do
			local ang = (k / 9) * 2 * PI
			local cr = cristalCuarzo(fDeco, base, V3(cos(ang) * 2.2, 3.4, sin(ang) * 2.2), rnd(4, 8), rnd(1.0, 1.7),
				V3(rad(rnd(-28, 28)), ang, rad(rnd(-28, 28))), k % 3 ~= 0)
			if k == 1 then luz(cr, COL.CuarzoBrillo, 2.2, 34) end
		end
		cristalCuarzo(fDeco, base, V3(0, 3.6, 0), 10, 2.0, V3(0, rad(15), 0), true)
		ocupar(gx, gz, 9)
	end

	-- Arco de roca natural y pilares derrumbados alrededor
	do
		local ax, az = local2D(8, -22)
		local A = atajos(fDeco, CF(ax, 0, az) * CFrame.Angles(0, math.atan2(lateral.X, lateral.Z), 0))
		A.p("PilarArco", V3(3.2, 11, 3.2), CF(-5, 5.5, 0) * CFrame.Angles(0, 0, rad(4)), MAT.Rock, varia(COL.Roca, 10))
		A.p("PilarArco", V3(3.0, 10, 3.0), CF(5, 5.0, 0) * CFrame.Angles(0, 0, rad(-5)), MAT.Slate, varia(COL.RocaOscura, 10))
		A.p("DintelArco", V3(14, 2.6, 3.6), CF(0, 11.2, 0) * CFrame.Angles(0, 0, rad(3)), MAT.Rock, varia(COL.Roca, 10))
		A.p("VetaArco", V3(9, 0.3, 0.15), CF(0, 11.4, -1.85) * CFrame.Angles(0, 0, rad(-6)), MAT.Neon, COL.CuarzoBrillo, { Transparency = 0.2, CanCollide = false })
		ocupar(ax, az, 8)
	end
	for _ = 1, 6 do
		local ang = rnd(0, 2 * PI)
		local d = rnd(26, 40)
		local x, z = cx + cos(ang) * d, cz + sin(ang) * d
		if libre(x, z, 3) then
			local alto = rnd(4, 9)
			parte(fDeco, "PilarRoto", V3(2.4, alto, 2.4), CF(x, alto / 2 - 0.4, z) * CFrame.Angles(rad(rnd(-14, 14)), rnd(0, PI), rad(rnd(-14, 14))),
				MAT.Slate, varia(COL.RocaOscura, 12))
			parte(fDeco, "Cascote", V3(1.8, 1.2, 1.6), CF(x + rnd(-2, 2), 0.5, z + rnd(-2, 2)) * CFrame.Angles(rnd(0, PI), rnd(0, PI), 0),
				MAT.Rock, varia(COL.Roca, 12))
			ocupar(x, z, 2.5)
		end
	end

	-- Formaciones con cuarzo: las 3 primeras son los "nidos" donde aparecen los Golems
	local formaciones = {
		{ 10, -18, 1.35 }, { 4, 20, 1.3 }, { -26, 14, 1.25 },
		{ 22, 6, 1.1 }, { 18, 30, 1.0 }, { -6, -34, 1.15 }, { -30, -16, 1.05 },
		{ -40, 30, 1.2 }, { 30, -30, 0.95 }, { -18, 38, 1.0 }, { 34, 18, 1.05 }, { -44, -2, 1.1 },
	}
	local nidos = {}
	for i, d in ipairs(formaciones) do
		local x, z = local2D(d[1], d[2])
		if libre(x, z, 4.2 * d[3]) then
			formacionCuarzo(fFormaciones, "VetaCuarzo_" .. i, x, z, d[3])
			-- las 3 primeras formaciones que caben son los nidos de los Golems
			if #nidos < 3 then
				table.insert(nidos, { x = x, z = z, s = d[3] })
			end
		end
	end

	-- Escombros y cristales pequenos esparcidos por el suelo
	for _ = 1, 40 do
		local ang = rnd(0, 2 * PI)
		local d = rnd(6, Z.radio)
		local x, z = cx + cos(ang) * d, cz + sin(ang) * d
		if libre(x, z, 1.2) then
			if rng:NextNumber() < 0.35 then
				cristalCuarzo(fDeco, CF(x, 0, z), V3(0, -0.15, 0), rnd(0.6, 1.3), rnd(0.25, 0.45),
					V3(rad(rnd(-35, 35)), rnd(0, PI), rad(rnd(-35, 35))), rng:NextNumber() < 0.4)
			else
				local s = rnd(0.7, 1.6)
				parte(fDeco, "Escombro", V3(s, s * 0.6, s * rnd(0.8, 1.2)), CF(x, s * 0.2, z) * CFrame.Angles(rnd(-0.4, 0.4), rnd(0, PI), rnd(-0.4, 0.4)),
					(rng:NextNumber() < 0.5) and MAT.Slate or MAT.Rock, varia(COL.Roca, 14))
			end
		end
	end

	-- Golems junto a sus nidos de cuarzo
	for i, n in ipairs(nidos) do
		local ang = rnd(0, 2 * PI)
		local gx, gz = n.x + cos(ang) * (5.5 * n.s + 3), n.z + sin(ang) * (5.5 * n.s + 3)
		crearGolem(fEnemigos, gx, gz, math.atan2(gx - cx, gz - cz) + rad(i * 15))
	end
end

-- ============================================================================
-- 9. BOSQUE DE LOBOS - Savia en arboles seleccionados.
--    Coordenadas originales (centro ~(75, 56)); enZona() lo traslada a ZONAS.Bosque (esquina NO).
-- ============================================================================
local function construirZonaBosque(raiz)
	local f = carpeta(raiz, "ZonaBosque")
	local fArboles = carpeta(f, "Arboles")
	local fArbustos = carpeta(f, "Arbustos")
	local fEnemigos = carpeta(f, "Enemigos")

	local arbolesBosque = {
		{ x = 40,  z = 24, estilo = "pino",  escala = 1.15 },
		{ x = 54,  z = 22, estilo = "roble", escala = 1.12, conSavia = true },
		{ x = 70,  z = 24, estilo = "pino",  escala = 1.20 },
		{ x = 88,  z = 22, estilo = "roble", escala = 1.08, conSavia = true },
		{ x = 106, z = 26, estilo = "pino",  escala = 1.10 },
		{ x = 42,  z = 42, estilo = "roble", escala = 1.15 },
		{ x = 58,  z = 38, estilo = "pino",  escala = 1.00 },
		{ x = 76,  z = 40, estilo = "roble", escala = 1.20, conSavia = true },
		{ x = 94,  z = 38, estilo = "pino",  escala = 1.15 },
		{ x = 110, z = 44, estilo = "roble", escala = 1.05 },
		{ x = 40,  z = 60, estilo = "pino",  escala = 1.10 },
		{ x = 54,  z = 56, estilo = "roble", escala = 1.10, conSavia = true },
		{ x = 72,  z = 58, estilo = "pino",  escala = 1.25 },
		{ x = 90,  z = 56, estilo = "roble", escala = 1.10 },
		{ x = 108, z = 62, estilo = "pino",  escala = 1.05 },
		{ x = 42,  z = 78, estilo = "roble", escala = 1.05 },
		{ x = 58,  z = 76, estilo = "pino",  escala = 1.15 },
		{ x = 74,  z = 78, estilo = "roble", escala = 1.15, conSavia = true },
		{ x = 92,  z = 74, estilo = "pino",  escala = 1.05 },
		{ x = 108, z = 82, estilo = "roble", escala = 1.15 },
		{ x = 50,  z = 90, estilo = "pino",  escala = 1.00 },
		{ x = 84,  z = 90, estilo = "roble", escala = 1.08, conSavia = true },
	}
	for i, a in ipairs(arbolesBosque) do
		if libre(a.x, a.z, 3.5) then
			construirArbol(fArboles, a.x, a.z, a.estilo, a.escala, {
				nombre = a.conSavia and ("ArbolSavia_" .. i) or ("ArbolBosque_" .. i),
				conSavia = a.conSavia == true,
			})
		end
	end

	for _ = 1, 18 do
		for _ = 1, 10 do
			local bx, bz = rnd(38, 112), rnd(20, 92)
			if libre(bx, bz, 2.0) then
				construirArbusto(fArbustos, bx, bz, rnd(0.85, 1.3))
				break
			end
		end
	end

	local lobos = {
		{ x = 48, z = 32, yaw = rad(40) },
		{ x = 82, z = 30, yaw = rad(-70) },
		{ x = 64, z = 48, yaw = rad(110) },
		{ x = 98, z = 66, yaw = rad(-140) },
		{ x = 66, z = 84, yaw = rad(15) },
	}
	for _, l in ipairs(lobos) do
		local x, z = huecoCercano(l.x, l.z, 2.2)
		crearLobo(fEnemigos, x, z, l.yaw)
	end
end

-- ============================================================================
-- 9b. ZONA DE BANDIDOS (esquina SE) radio ~24 + Workspace.EnemigosMision
-- ============================================================================
local function construirZonaBandidos(raiz)
	local f = carpeta(raiz, "ZonaBandidos")
	local cx, cz = ZONAS.Bandidos.x, ZONAS.Bandidos.z
	ocupar(cx, cz, 26)
	local Ab = CF(cx, 0, cz)
	local A = atajos(f, Ab)
	local fCal = carpeta(f, "Calaveras")
	local gateAng = math.atan2(-cz, -cx) -- entrada orientada hacia el centro del mapa (y su camino)
	local RP = 23.5

	local function difAng(a, b)
		local d = (a - b + PI) % (2 * PI) - PI
		return math.abs(d)
	end

	-- Empalizada parcial de estacas con punta y travesanos
	do
		local pos = {}
		local n = floor(2 * PI * RP / 0.8)
		for i = 0, n - 1 do
			local a = (i / n) * 2 * PI
			local salta = difAng(a, gateAng) < 0.42
				or difAng(a, gateAng + 2.7) < 0.35
				or rng:NextNumber() < 0.1
			if not salta then
				local x, z = cos(a) * RP, sin(a) * RP
				local h = rnd(4.2, 5.6)
				local cfE = CF(x, 0, z) * CFrame.Angles(0, -a, rnd(-0.05, 0.05))
				A.p("Estaca", V3(0.55, h, 0.5), cfE * CF(0, h / 2, 0), MAT.WoodPlanks, varia(COL.MaderaOscura, 10))
				A.w("EstacaPunta", V3(0.55, 0.9, 0.5), cfE * CF(0, h + 0.45, 0), MAT.WoodPlanks, varia(COL.MaderaOscura, 8))
				pos[i] = V3(x, 0, z)
				if i % 11 == 5 then
					local o = V3(cos(a), 0, sin(a))
					crearCalavera(fCal, Ab * CF(x + o.X * 0.55, h * 0.62, z + o.Z * 0.55) * CFrame.Angles(0, math.atan2(-o.X, -o.Z), 0),
						1.0, { cuernos = (i % 22 == 5) })
				end
			end
		end
		for i = 3, n - 1 do
			if pos[i] and pos[i - 3] then
				for _, y in ipairs({ 1.5, 3.3 }) do
					A.s("TravesanoEmpalizada", V3(pos[i - 3].X, y, pos[i - 3].Z), V3(pos[i].X, y, pos[i].Z), 0.18, 0.2, MAT.Wood, COL.MaderaOscura)
				end
			end
		end
	end

	-- Puerta de entrada: dos postes altos con cadena y calaveras
	do
		local g1 = V3(cos(gateAng - 0.42) * RP, 0, sin(gateAng - 0.42) * RP)
		local g2 = V3(cos(gateAng + 0.42) * RP, 0, sin(gateAng + 0.42) * RP)
		for _, g in ipairs({ g1, g2 }) do
			A.c("PostePuerta", CF(g.X, 3.0, g.Z), 0.3, 6.0, MAT.Wood, COL.MaderaOscura)
			A.p("PostePuertaRemate", V3(0.7, 0.3, 0.7), CF(g.X, 6.1, g.Z), MAT.Wood, COL.MaderaOscura)
			crearCalavera(fCal, Ab * CF(g.X, 6.55, g.Z) * CFrame.Angles(0, math.atan2(-cos(gateAng), -sin(gateAng)), 0), 1.2, { cuernos = true })
		end
		cadenaColgante(A, V3(g1.X, 4.7, g1.Z), V3(g2.X, 4.7, g2.Z), 1.6, 18, 0.07, MAT.Metal, COL.Hierro)
		cadenaColgante(A, V3(g1.X, 3.4, g1.Z), V3(g2.X, 3.4, g2.Z), 1.2, 16, 0.06, MAT.Metal, COL.Hierro)
	end

	-- Torre de vigia de madera con plataforma, barandilla, escalera, techo y brasero
	do
		local T = atajos(f, Ab * CF(-3, 0, 16))
		local function legP(sx, sz, y)
			local k = 2.2 - 0.5 * y / 7
			return V3(sx * k, y, sz * k)
		end
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				T.r("TorrePata", legP(sx, sz, 0), legP(sx, sz, 7.2), 0.22, MAT.Wood, COL.MaderaOscura)
				T.p("TorreZapata", V3(0.8, 0.3, 0.8), CF(sx * 2.25, 0.15, sz * 2.25), MAT.Cobblestone, COL.RocaOscura)
			end
		end
		for _, par in ipairs({ { -1, -1, 1, -1 }, { -1, 1, 1, 1 }, { -1, -1, -1, 1 }, { 1, -1, 1, 1 } }) do
			T.r("TorreRiostra", legP(par[1], par[2], 1.0), legP(par[3], par[4], 5.8), 0.1, MAT.Wood, COL.Madera)
			T.r("TorreRiostra", legP(par[3], par[4], 1.0), legP(par[1], par[2], 5.8), 0.1, MAT.Wood, COL.Madera)
		end
		T.p("TorrePlataforma", V3(4.4, 0.3, 4.4), CF(0, 7.0, 0), MAT.WoodPlanks, COL.Madera)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				T.p("TorreBarandaPoste", V3(0.18, 1.2, 0.18), CF(sx * 2.1, 7.75, sz * 2.1), MAT.Wood, COL.MaderaOscura)
				T.p("TorreTechoPoste", V3(0.22, 3.4, 0.22), CF(sx * 2.1, 8.9, sz * 2.1), MAT.Wood, COL.MaderaOscura)
			end
		end
		for _, y in ipairs({ 7.6, 8.1 }) do
			T.p("TorreBaranda", V3(4.4, 0.1, 0.1), CF(0, y, 2.1), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(4.4, 0.1, 0.1), CF(0, y, -2.1), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(0.1, 0.1, 4.4), CF(2.1, y, 0), MAT.Wood, COL.MaderaOscura)
			T.p("TorreBaranda", V3(0.1, 0.1, 4.4), CF(-2.1, y, 0), MAT.Wood, COL.MaderaOscura)
		end
		T.p("TorreTecho", V3(5.6, 0.2, 3.4), CF(0, 10.8, 1.5) * CFrame.Angles(rad(25), 0, 0), MAT.Wood, oscurecer(COL.Madera, 0.7))
		T.p("TorreTecho", V3(5.6, 0.2, 3.4), CF(0, 10.8, -1.5) * CFrame.Angles(rad(-25), 0, 0), MAT.Wood, oscurecer(COL.Madera, 0.7))
		T.p("TorreCumbrera", V3(5.8, 0.2, 0.3), CF(0, 11.4, 0), MAT.Wood, COL.MaderaOscura)
		T.r("TorreEscalera", V3(-0.4, 0, 2.5), V3(-0.3, 7.1, 1.9), 0.07, MAT.Wood, COL.MaderaOscura)
		T.r("TorreEscalera", V3(0.4, 0, 2.5), V3(0.5, 7.1, 1.9), 0.07, MAT.Wood, COL.MaderaOscura)
		for i = 1, 10 do
			local t = i / 11
			T.p("TorrePeldano", V3(0.9, 0.08, 0.08), CF(0.05, 7.1 * t, 2.5 - 0.6 * t), MAT.Wood, COL.Madera)
		end
		local br = T.c("TorreBrasas", CF(1.2, 7.4, -1.2), 0.4, 0.12, MAT.Neon, COL.Fuego, { CanCollide = false })
		T.c("TorreBrasero", CF(1.2, 7.25, -1.2), 0.5, 0.2, MAT.Metal, COL.Hierro)
		fuego(br, 3, 7)
		luz(br, rgb(255, 150, 60), 1.8, 22)
		-- sacos y rocas en la base
		sacoD(T, 2.8, 0, 1.0, 0.9, rgb(150, 130, 96), 0.4)
		rocaD(T, -3.0, -1.0, 1.0)
		ocupar(cx - 3, cz + 16, 4)
	end

	-- Dos tiendas de tela remendadas
	local function tiendaRemendada(x, z, rot)
		local T = atajos(f, Ab * CF(x, 0, z) * CFrame.Angles(0, rot, 0))
		local COLP = { rgb(110, 60, 50), rgb(70, 84, 62), rgb(150, 128, 90), rgb(96, 70, 100) }
		local L = sqrt(2.2 * 2.2 + 3.0 * 3.0)
		T.p("TiendaSuelo", V3(5.2, 0.1, 4.4), CF(0, 0.05, 0), MAT.Fabric, rgb(70, 56, 44), { CanCollide = false })
		for _, s in ipairs({ -1, 1 }) do
			local lcf = CFrame.lookAt(V3(0, 1.5, s * 1.1), V3(0, 0, s * 2.2))
			T.p("TiendaLona", V3(5.0, 0.1, L), lcf, MAT.Fabric, rgb(120, 104, 80), { CanCollide = false })
			for k = 1, 4 do
				T.p("LonaParche", V3(rnd(0.6, 1.0), 0.04, rnd(0.6, 1.0)), lcf * CF(rnd(-2.0, 2.0), 0.07, rnd(-1.3, 1.3)),
					MAT.Fabric, COLP[((k + (s > 0 and 1 or 0)) % #COLP) + 1], { CanCollide = false })
			end
			for k = 1, 4 do
				T.p("LonaJiron", V3(0.45, 0.05, rnd(0.5, 0.9)), lcf * CF(-2.0 + k * 1.0, 0, L / 2 + 0.2) * CFrame.Angles(rnd(-0.3, 0.3), rnd(-0.2, 0.2), 0),
					MAT.Fabric, rgb(104, 90, 70), { CanCollide = false })
			end
		end
		T.w("TiendaFondo", V3(0.08, 3.0, 2.2), CF(-2.5, 1.5, -1.1), MAT.Fabric, rgb(112, 98, 76), { CanCollide = false })
		T.w("TiendaFondo", V3(0.08, 3.0, 2.2), CF(-2.5, 1.5, 1.1) * CFrame.Angles(0, PI, 0), MAT.Fabric, rgb(112, 98, 76), { CanCollide = false })
		T.r("TiendaCumbrera", V3(-2.8, 3.0, 0), V3(2.8, 3.0, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.r("TiendaMastil", V3(2.6, 0, 0), V3(2.6, 3.1, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.r("TiendaMastil", V3(-2.6, 0, 0), V3(-2.6, 3.1, 0), 0.1, MAT.Wood, COL.MaderaOscura, { CanCollide = false })
		T.p("TiendaCamastro", V3(1.2, 0.3, 2.2), CF(-0.6, 0.25, 0), MAT.Fabric, rgb(90, 64, 50), { CanCollide = false })
	end
	tiendaRemendada(-8, -9, rad(30))
	tiendaRemendada(9, 4, rad(-140))

	-- Hoguera central con troncos y fuego
	hogueraD(f, Ab, 0, 0, 1.7, 8, 5, true)

	-- Cajas y barriles robados, sacos
	cajaD(A, CF(13, 0.7, -3), 1.6, 1.4, 1.4, COL.Madera)
	cajaD(A, CF(14.8, 0.7, -2.0) * CFrame.Angles(0, rad(20), 0), 1.5, 1.4, 1.4, COL.MaderaClara)
	cajaD(A, CF(13.3, 2.1, -3.0) * CFrame.Angles(0, rad(-12), 0), 1.3, 1.2, 1.3, COL.Madera)
	barrilD(A, 11.5, 0, -4.3, 0.8, 1.8, {})
	barrilD(A, 12.6, 0, -5.8, 0.75, 1.7, { col = oscurecer(COL.Madera, 0.8) })
	sacoD(A, 15.2, 0, -4.4, 1.0, rgb(160, 140, 104), 0.5)
	sacoD(A, 10.2, 0, -2.6, 0.9, rgb(150, 130, 96), -0.3)

	-- Estandarte andrajoso
	do
		A.c("EstandartePoste", CF(-4, 3.5, -17), 0.15, 7.0, MAT.Wood, COL.MaderaOscura)
		A.p("EstandarteTravesano", V3(2.6, 0.15, 0.15), CF(-4, 6.6, -17), MAT.Wood, COL.MaderaOscura)
		for i = 0, 4 do
			local len = rnd(2.2, 3.6)
			A.p("EstandarteTira", V3(0.44, len, 0.06), CF(-5.0 + i * 0.5, 6.5 - len / 2, -17), MAT.Fabric,
				varia(rgb(120, 28, 30), 14), { CanCollide = false })
		end
		A.p("EstandarteMarca", V3(0.14, 1.5, 0.04), CF(-4, 5.4, -17.05) * CFrame.Angles(0, 0, rad(35)), MAT.Fabric, rgb(20, 16, 16), { CanCollide = false })
		A.p("EstandarteMarca", V3(0.14, 1.5, 0.04), CF(-4, 5.4, -17.05) * CFrame.Angles(0, 0, rad(-35)), MAT.Fabric, rgb(20, 16, 16), { CanCollide = false })
		crearCalavera(fCal, Ab * CF(-4, 7.35, -17), 1.1, { cuernos = true })
		A.e("EstandarteRemate", CF(-4, 7.05, -17), 0.3, MAT.Metal, COL.Hierro)
	end

	-- Totem tallado
	do
		for i = 0, 3 do
			local y = 0.65 + i * 1.3
			A.p("TotemBloque", V3(1.3, 1.3, 1.3), CF(-14, y, 2) * CFrame.Angles(0, rnd(-0.2, 0.2), 0), MAT.Wood, oscurecer(COL.MaderaOscura, 1.0 + i * 0.05))
			A.p("TotemOjo", V3(0.28, 0.2, 0.06), CF(-14.3, y + 0.2, 1.33), MAT.SmoothPlastic, rgb(16, 12, 12), { CanCollide = false })
			A.p("TotemOjo", V3(0.28, 0.2, 0.06), CF(-13.7, y + 0.2, 1.33), MAT.SmoothPlastic, rgb(16, 12, 12), { CanCollide = false })
			A.p("TotemBoca", V3(0.6, 0.2, 0.06), CF(-14, y - 0.25, 1.33), MAT.SmoothPlastic, rgb(120, 30, 30), { CanCollide = false })
			A.p("TotemPintura", V3(1.34, 0.16, 1.34), CF(-14, y - 0.5, 2), MAT.SmoothPlastic, rgb(150, 36, 32), { CanCollide = false })
		end
		for _, s in ipairs({ -1, 1 }) do
			A.r("TotemCuerno", V3(-14 + s * 0.5, 5.2, 2), V3(-14 + s * 1.0, 6.1, 2), 0.1, MAT.SmoothPlastic, rgb(214, 204, 180), { CanCollide = false })
		end
		crearCalavera(fCal, Ab * CF(-14, 5.85, 2), 1.0, {})
	end

	-- Rocas dispersas
	for _ = 1, 10 do
		local a = rnd(0, 2 * PI)
		local d = rnd(13, 21)
		rocaD(A, cos(a) * d, sin(a) * d, rnd(0.7, 1.3))
	end

	-- Calaveras en el suelo junto a la entrada y la hoguera
	do
		local ox, oz = cos(gateAng) * (RP + 2.5), sin(gateAng) * (RP + 2.5)
		colocarCalaveras(fCal, {
			{ x = cx + ox + 3, z = cz + oz + 1, tipo = "estaca", alto = 3.6, escala = 1.3, cuernos = true },
			{ x = cx + ox - 2, z = cz + oz - 3, tipo = "huesos", escala = 1.1 },
			{ x = cx + 3.5, z = cz + 2.5, tipo = "suelo", escala = 0.9 },
		})
	end

	-- Enemigos: carpeta Workspace.EnemigosMision con 4 Bandido
	local enem = Instance.new("Folder")
	enem.Name = "EnemigosMision"
	enem.Parent = Workspace
	for _, p in ipairs({ { -15, -15 }, { 10, 11 }, { -13, 11 }, { 14, -11 } }) do
		local ok, err = pcall(function()
			crearBandido(enem, cx + p[1], cz + p[2], math.atan2(p[1], p[2]))
		end)
		if not ok then warn("[Mapa] bandido: " .. tostring(err)) end
	end
end

-- ============================================================================
-- 9d. ARBOLES DEL ANTIGUO PUESTO DEL CAZADOR
--     Ya no hay bosque junto al Cazador: sus 10 arboles se reparten entre los campamentos
--     Goblin (los 5 primeros) y Bandido (los 5 ultimos) para darles ambientacion.
-- ============================================================================
local ARBOLES_CAZADOR = {
	{ estilo = "roble", escala = 1.1 }, { estilo = "pino", escala = 1.0 }, { estilo = "pino", escala = 1.2 },
	{ estilo = "roble", escala = 1.05 }, { estilo = "pino", escala = 0.95 }, { estilo = "roble", escala = 1.1 },
	{ estilo = "pino", escala = 1.0 }, { estilo = "roble", escala = 1.15 }, { estilo = "pino", escala = 1.05 },
	{ estilo = "roble", escala = 1.1 },
}

local function difAngulo(a, b)
	return math.abs((a - b + PI) % (2 * PI) - PI)
end

-- Planta arboles en un anillo alrededor de un campamento dejando despejada la entrada
local function arbolesAlrededor(padre, cx, cz, lista, radioMin, radioMax, angEntrada, prefijo)
	local plantados = 0
	for i, ar in ipairs(lista) do
		for _ = 1, 40 do
			local a = rnd(0, 2 * PI)
			if difAngulo(a, angEntrada) > 0.75 then
				local d = rnd(radioMin, radioMax)
				local x, z = cx + cos(a) * d, cz + sin(a) * d
				if libre(x, z, 3.5) then
					construirArbol(padre, x, z, ar.estilo, ar.escala, { nombre = (prefijo or "Arbol") .. "_" .. i })
					plantados += 1
					break
				end
			end
		end
	end
	return plantados
end

-- ============================================================================
-- 11. CAMPAMENTO GOBLIN (esquina SO) - empalizada con torres, chozas de paja,
--     caldero, totem, barricadas, botin, jaula, antorchas y setas
-- ============================================================================
local function construirZonaGoblins(raiz)
	local f = carpeta(raiz, "ZonaGoblins")
	local cx, cz = ZONAS.Goblins.x, ZONAS.Goblins.z
	ocupar(cx, cz, 33)
	local Ab = CF(cx, 0, cz)
	local A = atajos(f, Ab)
	local fArboles = carpeta(f, "Arboles")
	local fEnemigos = carpeta(f, "Enemigos")
	local fCal = carpeta(f, "Calaveras")
	local RP = 30
	local gateAng = math.atan2(-cz, -cx) -- la puerta mira al centro del mapa
	local MADERA = { rgb(84, 62, 40), rgb(70, 52, 34), rgb(98, 72, 46) }
	local PIELES = { rgb(142, 104, 70), rgb(120, 86, 56), rgb(164, 128, 88), rgb(96, 74, 52) }
	local PAJA = rgb(172, 142, 84)
	local VERDE_GOBLIN = rgb(96, 140, 60)
	local function mundo(lx, lz)
		return cx + lx, cz + lz
	end

	-- Charcos de barro
	for _ = 1, 6 do
		local a, d = rnd(0, 2 * PI), rnd(5, 22)
		A.c("Charco", CF(cos(a) * d, 0.04, sin(a) * d), rnd(1.2, 2.6), 0.06, MAT.Glass, rgb(74, 66, 48), { Transparency = 0.3, CanCollide = false })
	end

	-- Empalizada de troncos afilados, irregular, atada con travesanos y con calaveras
	do
		local n = floor(2 * PI * RP / 1.05)
		local postes = {}
		for i = 0, n - 1 do
			local a = (i / n) * 2 * PI
			if difAngulo(a, gateAng) > 0.24 then
				local r = RP + rnd(-0.6, 0.6)
				local x, z = cos(a) * r, sin(a) * r
				local h = rnd(4.6, 6.8)
				local radio = rnd(0.42, 0.56)
				local cfT = CF(x, 0, z) * CFrame.Angles(0, -a, 0) * CFrame.Angles(rnd(-0.08, 0.08), 0, rnd(-0.08, 0.08))
				A.c("TroncoEmpalizada", cfT * CF(0, h / 2, 0), radio, h, MAT.Wood, MADERA[rndI(1, 3)])
				A.c("PuntaTronco", cfT * CF(0, h + 0.3, 0), radio * 0.62, 0.6, MAT.Wood, oscurecer(MADERA[1], 0.9))
				A.c("PuntaTronco", cfT * CF(0, h + 0.8, 0), radio * 0.28, 0.5, MAT.Wood, oscurecer(MADERA[1], 0.85))
				postes[i] = V3(x, 0, z)
				if i % 9 == 4 then
					local o = V3(cos(a), 0, sin(a))
					crearCalavera(fCal, Ab * CF(x + o.X * 0.6, h * 0.66, z + o.Z * 0.6) * CFrame.Angles(0, math.atan2(-o.X, -o.Z), 0),
						0.9, { cuernos = (i % 18 == 4) })
				end
			end
		end
		for i = 3, n - 1 do
			if postes[i] and postes[i - 3] then
				for _, y in ipairs({ 1.4, 3.6 }) do
					A.s("TravesanoEmpalizada", V3(postes[i - 3].X, y, postes[i - 3].Z), V3(postes[i].X, y, postes[i].Z), 0.2, 0.22, MAT.Wood, MADERA[2])
				end
			end
		end
	end

	-- Puerta: dos torres de vigia con antorcha, dintel con craneo de bestia, estandartes y cadena
	local g1, g2
	for k, ga in ipairs({ gateAng - 0.26, gateAng + 0.26 }) do
		local gx, gz = cos(ga) * RP, sin(ga) * RP
		local T = atajos(f, Ab * CF(gx, 0, gz) * CFrame.Angles(0, -ga, 0))
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				T.r("PataTorre", V3(sx * 1.5, 0, sz * 1.5), V3(sx * 1.15, 8, sz * 1.15), 0.24, MAT.Wood, MADERA[2])
			end
			T.r("RiostraTorre", V3(sx * 1.45, 1, -1.45), V3(sx * 1.2, 6.5, 1.2), 0.1, MAT.Wood, MADERA[3])
		end
		T.p("PlataformaTorre", V3(3.6, 0.3, 3.6), CF(0, 8, 0), MAT.WoodPlanks, MADERA[3])
		for i = 0, 9 do
			local b = i / 10 * 2 * PI
			T.c("EstacaParapeto", CF(cos(b) * 1.7, 9.0, sin(b) * 1.7), 0.13, 2.0, MAT.Wood, MADERA[1])
		end
		T.c("PosteAntorcha", CF(0, 9.4, 0), 0.12, 2.4, MAT.Wood, MADERA[1])
		local llama = T.e("LlamaTorre", CF(0, 10.8, 0), 0.6, MAT.Neon, COL.Fuego, { CanCollide = false, Transparency = 0.2 })
		fuego(llama, 3, 6)
		luz(llama, rgb(255, 150, 60), 1.8, 26)
		T.r("LargueroEscalera", V3(-0.45, 0, -2.8), V3(-0.4, 8.1, -1.6), 0.07, MAT.Wood, MADERA[1])
		T.r("LargueroEscalera", V3(0.45, 0, -2.8), V3(0.5, 8.1, -1.6), 0.07, MAT.Wood, MADERA[1])
		for i = 1, 9 do
			local t = i / 10
			T.p("Peldano", V3(1.0, 0.08, 0.08), CF(0.03, 8.1 * t, -2.8 + 1.2 * t), MAT.Wood, MADERA[3])
		end
		if k == 1 then g1 = V3(gx, 7.4, gz) else g2 = V3(gx, 7.4, gz) end
		local wx, wz = mundo(gx, gz)
		ocupar(wx, wz, 2.6)
	end
	A.r("DintelPuerta", g1, g2, 0.36, MAT.Wood, MADERA[2])
	local pm = (g1 + g2) / 2
	crearCalavera(fCal, Ab * CF(pm.X, pm.Y - 0.3, pm.Z) * CFrame.Angles(0, math.atan2(-cos(gateAng), -sin(gateAng)), 0), 2.0, { cuernos = true })
	for _, s in ipairs({ -0.3, 0.3 }) do
		local pt = g1:Lerp(g2, 0.5 + s)
		A.p("EstandarteGoblin", V3(0.9, 3.0, 0.06), CF(pt.X, 5.7, pt.Z) * CFrame.Angles(0, -gateAng + PI / 2, 0),
			MAT.Fabric, rgb(70, 98, 40), { CanCollide = false })
		A.p("MarcaEstandarte", V3(0.5, 0.5, 0.08), CF(pt.X, 6.2, pt.Z) * CFrame.Angles(0, -gateAng + PI / 2, rad(45)),
			MAT.Fabric, rgb(150, 30, 26), { CanCollide = false })
	end
	cadenaColgante(A, g1 - V3(0, 1.2, 0), g2 - V3(0, 1.2, 0), 1.4, 16, 0.06, MAT.Metal, COL.Hierro)

	-- Barricadas de pinchos fuera de la puerta
	for _, s in ipairs({ -1, 1 }) do
		local a = gateAng + s * 0.34
		local bx, bz = cos(a) * (RP + 6), sin(a) * (RP + 6)
		local B = atajos(f, Ab * CF(bx, 0, bz) * CFrame.Angles(0, -a + PI / 2, 0))
		B.r("EjeBarricada", V3(-3.2, 1.1, 0), V3(3.2, 1.1, 0), 0.25, MAT.Wood, MADERA[2])
		for i = 0, 4 do
			local x = -2.4 + i * 1.2
			B.r("Pincho", V3(x, 0, -1.5), V3(x, 2.5, 1.5), 0.12, MAT.Wood, MADERA[3])
			B.r("Pincho", V3(x, 0, 1.5), V3(x, 2.5, -1.5), 0.12, MAT.Wood, MADERA[1])
		end
		local wx, wz = mundo(bx, bz)
		ocupar(wx, wz, 3.5)
	end

	-- Chozas: muro circular de barro con postes, puerta con piel y tejado conico de paja en capas
	local function choza(ox, oz, R, H, jefe)
		local cfC = Ab * CF(ox, 0, oz) * CFrame.Angles(0, math.atan2(ox, oz), 0) -- puerta (-Z) hacia el centro
		local T = atajos(f, cfC)
		local nSeg = 14
		for i = 0, nSeg - 1 do
			local b = (i + 0.5) / nSeg * 2 * PI
			if difAngulo(b, 3 * PI / 2) > 0.36 then
				local largo = 2 * R * math.tan(PI / nSeg) + 0.12
				local px, pz = cos(b) * R, sin(b) * R
				T.p("MuroChoza", V3(largo, H, 0.55), CFrame.lookAt(V3(px, H / 2, pz), V3(0, H / 2, 0)), MAT.Ground, varia(rgb(110, 88, 62), 8))
				T.c("PosteChoza", CF(px * 1.04, H / 2 + 0.1, pz * 1.04), 0.16, H + 0.4, MAT.Wood, MADERA[1])
			end
		end
		T.p("JambaPuerta", V3(0.3, H + 0.2, 0.3), CF(-1.05, H / 2, -R), MAT.Wood, MADERA[2])
		T.p("JambaPuerta", V3(0.3, H + 0.2, 0.3), CF(1.05, H / 2, -R), MAT.Wood, MADERA[2])
		T.p("DintelChoza", V3(2.5, 0.3, 0.4), CF(0, H, -R), MAT.Wood, MADERA[2])
		T.p("PielPuerta", V3(1.8, H * 0.75, 0.06), CF(0.25, H * 0.58, -R - 0.05) * CFrame.Angles(0, 0, rad(4)), MAT.Fabric,
			PIELES[rndI(1, #PIELES)], { CanCollide = false })
		local capas = 5
		local altoTejado = H * 0.85
		for c = 0, capas - 1 do
			local t = c / capas
			T.c("TejadoPaja", CF(0, H + c * (altoTejado / capas) + 0.2, 0), (R + 1.0) * (1 - t * 0.82), altoTejado / capas + 0.12,
				MAT.Fabric, oscurecer(PAJA, 1 - c * 0.04))
		end
		local cima = H + altoTejado + 0.2
		for i = 0, 2 do
			local b = i * 2 * PI / 3
			T.r("PaloCima", V3(0, cima - 0.6, 0), V3(cos(b) * 0.7, cima + 1.4, sin(b) * 0.7), 0.08, MAT.Wood, MADERA[1])
		end
		if jefe then
			for _, s in ipairs({ -1, 1 }) do
				T.r("CuernoChoza", V3(s * 0.6, cima - 0.2, -0.3), V3(s * 1.6, cima + 1.0, -0.6), 0.16, MAT.SmoothPlastic, rgb(214, 204, 180))
				T.r("CuernoChoza", V3(s * 1.6, cima + 1.0, -0.6), V3(s * 1.8, cima + 1.9, -0.2), 0.1, MAT.SmoothPlastic, rgb(214, 204, 180))
			end
			crearCalavera(fCal, cfC * CF(0, H + 0.6, -R - 0.4), 1.3, { cuernos = true })
			T.c("MastilJefe", CF(R * 0.7, H + 2.5, R * 0.3), 0.1, 5, MAT.Wood, MADERA[1])
			T.p("BanderaJefe", V3(0.06, 1.4, 2.2), CF(R * 0.7, H + 4.2, R * 0.3 + 1.1), MAT.Fabric, rgb(70, 98, 40), { CanCollide = false })
		end
		-- pieles secandose junto a la choza
		T.p("PielColgada", V3(1.4, 1.8, 0.06), CF(R + 0.5, H * 0.55, 0.8) * CFrame.Angles(0, rad(80), rad(6)), MAT.Fabric,
			PIELES[rndI(1, #PIELES)], { CanCollide = false })
		local wx, wz = mundo(ox, oz)
		ocupar(wx, wz, R + 1.6)
	end
	choza(cos(gateAng + PI) * 19, sin(gateAng + PI) * 19, 5, 4, true)
	for _, d in ipairs({ { 1.55, 20 }, { -1.55, 20 }, { 2.45, 19 }, { -2.45, 19 } }) do
		local a = gateAng + d[1]
		choza(cos(a) * d[2], sin(a) * d[2], 3.4, 3.2, false)
	end

	-- Hoguera central con caldero sobre tripode (guiso verde burbujeante)
	hogueraD(f, Ab, 0, 0, 1.6, 7, 5, true)
	for i = 0, 2 do
		local b = i * 2 * PI / 3
		A.r("PataTripode", V3(cos(b) * 2.6, 0, sin(b) * 2.6), V3(0, 4.8, 0), 0.12, MAT.Wood, MADERA[1])
	end
	A.r("CadenaCaldero", V3(0, 4.7, 0), V3(0, 3.2, 0), 0.05, MAT.Metal, COL.Hierro)
	A.c("Caldero", CF(0, 2.6, 0), 1.2, 1.2, MAT.Metal, rgb(36, 36, 40))
	A.c("BordeCaldero", CF(0, 3.2, 0), 1.32, 0.16, MAT.Metal, rgb(52, 52, 58))
	local guiso = A.c("Guiso", CF(0, 3.17, 0), 1.12, 0.1, MAT.Neon, rgb(120, 170, 50), { CanCollide = false })
	local burbujas = Instance.new("ParticleEmitter")
	burbujas.Name = "Burbujas"
	burbujas.Rate = 7
	burbujas.Lifetime = NumberRange.new(0.5, 0.9)
	burbujas.Speed = NumberRange.new(0.6, 1.4)
	burbujas.Size = NumberSequence.new(0.25, 0.45)
	burbujas.Transparency = NumberSequence.new(0.2, 1)
	burbujas.Color = ColorSequence.new(rgb(150, 200, 80))
	burbujas.LightEmission = 0.4
	burbujas.Parent = guiso
	for i = 1, 4 do
		local a = i * PI / 2 + 0.4
		local x, z = cos(a) * 3.8, sin(a) * 3.8
		A.c("TroncoAsiento", CF(x, 0.45, z) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, PI / 2), 0.45, 2.2, MAT.Wood, MADERA[rndI(1, 3)])
	end

	-- Totem goblin: mascara verde con ojos rojos brillantes, orejas puntiagudas y plumas
	do
		local a = gateAng + PI * 0.62
		local tx, tz = cos(a) * 11, sin(a) * 11
		A.c("PosteTotem", CF(tx, 3.6, tz), 0.5, 7.2, MAT.Wood, MADERA[2])
		local cfM = CFrame.lookAt(V3(tx, 6.3, tz), V3(0, 6.3, 0))
		A.p("Mascara", V3(1.9, 2.2, 0.5), cfM * CF(0, 0, -0.45), MAT.Wood, VERDE_GOBLIN)
		for _, s in ipairs({ -1, 1 }) do
			A.p("OrejaMascara", V3(1.3, 0.5, 0.18), cfM * CF(s * 1.45, 0.4, -0.45) * CFrame.Angles(0, 0, s * rad(24)), MAT.Wood, oscurecer(VERDE_GOBLIN, 0.9))
			local ojo = A.p("OjoMascara", V3(0.42, 0.3, 0.1), cfM * CF(s * 0.45, 0.35, -0.74), MAT.Neon, rgb(255, 60, 40), { CanCollide = false })
			if s > 0 then luz(ojo, rgb(255, 70, 40), 0.8, 8) end
		end
		A.p("BocaMascara", V3(1.2, 0.32, 0.1), cfM * CF(0, -0.5, -0.74), MAT.SmoothPlastic, rgb(30, 10, 10), { CanCollide = false })
		for i = -2, 2 do
			A.p("Colmillo", V3(0.14, 0.26, 0.08), cfM * CF(i * 0.22, -0.4 - (i % 2) * 0.05, -0.78), MAT.SmoothPlastic, rgb(236, 230, 210), { CanCollide = false })
		end
		for i, col in ipairs({ rgb(170, 36, 32), rgb(30, 26, 26), rgb(170, 36, 32), rgb(220, 190, 80) }) do
			A.p("Pluma", V3(0.2, 1.4, 0.06), cfM * CF(-0.6 + i * 0.3, 1.8, -0.3) * CFrame.Angles(0, 0, rad((i - 2.5) * 14)), MAT.Fabric, col, { CanCollide = false })
		end
		local wx, wz = mundo(tx, tz)
		ocupar(wx, wz, 1.5)
	end

	-- Secadero de pieles y carne
	do
		local a = gateAng - PI * 0.62
		local sx, sz = cos(a) * 12, sin(a) * 12
		local S = atajos(f, Ab * CF(sx, 0, sz) * CFrame.Angles(0, -a, 0))
		for _, s in ipairs({ -1, 1 }) do
			S.r("PosteSecadero", V3(s * 2.2, 0, 0), V3(s * 2.0, 3.4, 0), 0.12, MAT.Wood, MADERA[1])
		end
		S.r("VaraSecadero", V3(-2.3, 3.2, 0), V3(2.3, 3.2, 0), 0.08, MAT.Wood, MADERA[2])
		for i = -1, 1 do
			S.p("PielSecadero", V3(1.2, 1.6, 0.06), CF(i * 1.4, 2.3, 0) * CFrame.Angles(0, 0, rad(rnd(-6, 6))), MAT.Fabric, PIELES[rndI(1, #PIELES)], { CanCollide = false })
		end
		for i = 1, 3 do
			S.p("Carne", V3(0.5, 0.8, 0.4), CF(-1.4 + i * 0.7, 2.7, 0.3), MAT.SmoothPlastic, rgb(150, 54, 44), { CanCollide = false })
		end
		local wx, wz = mundo(sx, sz)
		ocupar(wx, wz, 2.6)
	end

	-- Monton de botin robado y una jaula con huesos
	do
		local a = gateAng + PI * 0.35
		local bx, bz = cos(a) * 21, sin(a) * 21
		local B = atajos(f, Ab * CF(bx, 0, bz) * CFrame.Angles(0, -a, 0))
		cajaD(B, CF(0, 0.7, 0), 1.6, 1.4, 1.4, COL.Madera)
		cajaD(B, CF(1.7, 0.7, 0.4) * CFrame.Angles(0, rad(20), 0), 1.5, 1.4, 1.4, COL.MaderaClara)
		cajaD(B, CF(0.6, 2.1, 0.1) * CFrame.Angles(0, rad(-12), 0), 1.3, 1.2, 1.3, COL.Madera)
		barrilD(B, -1.8, 0, 0.6, 0.75, 1.7, {})
		sacoD(B, -1.2, 0, -1.4, 0.9, rgb(160, 140, 104), 0.5)
		for i = 1, 9 do
			B.c("Moneda", CF(rnd(-0.8, 1.6), 0.05 + (i % 3) * 0.06, rnd(-1.8, -0.9)) * CFrame.Angles(rnd(-0.2, 0.2), 0, rnd(-0.2, 0.2)),
				0.22, 0.05, MAT.Metal, COL.Dorado, { CanCollide = false })
		end
		local wx, wz = mundo(bx, bz)
		ocupar(wx, wz, 3)
	end
	do
		local a = gateAng - PI * 0.35
		local jx, jz = cos(a) * 21, sin(a) * 21
		local J = atajos(f, Ab * CF(jx, 0, jz))
		J.c("BaseJaula", CF(0, 0.15, 0), 1.6, 0.3, MAT.Wood, MADERA[2])
		J.c("TechoJaula", CF(0, 3.3, 0), 1.6, 0.25, MAT.Wood, MADERA[2])
		for i = 0, 9 do
			local b = i / 10 * 2 * PI
			J.c("BarrotesJaula", CF(cos(b) * 1.45, 1.75, sin(b) * 1.45), 0.07, 3.1, MAT.Metal, COL.Hierro)
		end
		crearCalavera(fCal, Ab * CF(jx, 0.6, jz) * CFrame.Angles(rad(-15), rnd(0, PI), 0), 0.8, {})
		local wx, wz = mundo(jx, jz)
		ocupar(wx, wz, 2.2)
	end

	-- Antorchas en postes dentro del recinto
	for i = 0, 3 do
		local a = gateAng + PI / 4 + i * PI / 2
		local x, z = cos(a) * 25, sin(a) * 25
		A.c("PosteAntorchaCampo", CF(x, 1.8, z), 0.14, 3.6, MAT.Wood, MADERA[1])
		local ll = A.e("LlamaCampo", CF(x, 3.9, z), 0.5, MAT.Neon, COL.Fuego, { CanCollide = false, Transparency = 0.2 })
		fuego(ll, 2, 5)
		luz(ll, rgb(255, 150, 60), 1.4, 18)
	end

	-- Huesos y craneos por el suelo
	local huesos = {}
	for _ = 1, 6 do
		local a, d = rnd(0, 2 * PI), rnd(7, 24)
		local wx, wz = mundo(cos(a) * d, sin(a) * d)
		table.insert(huesos, { x = wx, z = wz, tipo = (rng:NextNumber() < 0.5) and "huesos" or "suelo", escala = rnd(0.8, 1.1), verificar = true })
	end
	local ex, ez = mundo(cos(gateAng) * (RP + 3), sin(gateAng) * (RP + 3))
	table.insert(huesos, { x = ex + 4, z = ez - 2, tipo = "estaca", alto = 3.6, escala = 1.2, cuernos = true, verificar = true })
	colocarCalaveras(fCal, huesos)

	-- Arboles: los propios del campamento + 5 del antiguo puesto del Cazador
	arbolesAlrededor(fArboles, cx, cz, {
		{ estilo = "pino", escala = 1.1 }, { estilo = "roble", escala = 1.05 }, { estilo = "pino", escala = 1.2 },
		{ estilo = "roble", escala = 0.95 }, { estilo = "pino", escala = 1.1 }, { estilo = "roble", escala = 1.0 },
		{ estilo = "pino", escala = 1.0 }, { estilo = "roble", escala = 1.1 },
	}, RP + 6, RP + 20, gateAng, "ArbolGoblin")
	arbolesAlrededor(fArboles, cx, cz, { table.unpack(ARBOLES_CAZADOR, 1, 5) }, RP + 5, RP + 22, gateAng, "ArbolCazador")

	-- Setas bajo los arboles (algunas luminiscentes)
	for _ = 1, 14 do
		local a, d = rnd(0, 2 * PI), rnd(RP + 2, RP + 18)
		if difAngulo(a, gateAng) > 0.6 then
			local x, z = cos(a) * d, sin(a) * d
			for _ = 1, rndI(2, 4) do
				local px, pz = x + rnd(-1, 1), z + rnd(-1, 1)
				local alto = rnd(0.4, 0.9)
				local brilla = rng:NextNumber() < 0.3
				A.c("PieSeta", CF(px, alto / 2, pz), 0.1, alto, MAT.SmoothPlastic, rgb(236, 230, 214), { CanCollide = false })
				A.c("SombreroSeta", CF(px, alto + 0.05, pz), rnd(0.25, 0.45), 0.16, brilla and MAT.Neon or MAT.SmoothPlastic,
					brilla and rgb(120, 220, 255) or rgb(190, 40, 34), { CanCollide = false })
			end
		end
	end

	-- 4 Goblins
	for _, g in ipairs({
		{ ox = -6, oz = 6, yaw = rad(45) },
		{ ox = 8, oz = 4, yaw = rad(-120) },
		{ ox = 0, oz = -10, yaw = rad(170) },
		{ ox = -10, oz = -4, yaw = rad(80) },
	}) do
		crearGoblin(fEnemigos, cx + g.ox, cz + g.oz, g.yaw)
	end
end

-- ============================================================================
-- 9c. CALAVERAS AMBIENTALES EN LAS ENTRADAS DE LAS ZONAS PELIGROSAS
-- ============================================================================
local function construirCalaveras(raiz)
	local f = carpeta(raiz, "Calaveras")
	local lista = {}
	for _, nombre in ipairs({ "Tela", "Golems", "Bosque" }) do
		local Z = ZONAS[nombre]
		local hacia = V3(-Z.x, 0, -Z.z).Unit
		local lado = V3(-hacia.Z, 0, hacia.X)
		local e = V3(Z.x, 0, Z.z) + hacia * (Z.radio + 4)
		table.insert(lista, { x = e.X + lado.X * 7, z = e.Z + lado.Z * 7, tipo = "estaca", escala = 1.2, cuernos = nombre == "Golems", verificar = true })
		table.insert(lista, { x = e.X - lado.X * 6, z = e.Z - lado.Z * 6, tipo = "huesos", escala = 1.0, verificar = true })
		table.insert(lista, { x = e.X + lado.X * 3 + hacia.X * 3, z = e.Z + lado.Z * 3 + hacia.Z * 3, tipo = "suelo", escala = 0.9, verificar = true })
	end
	colocarCalaveras(f, lista)
end

-- ============================================================================
-- 10. VEGETACION: flores y matas (la hierba la pone la decoracion del Terrain),
--     arboledas dispersas y rocas sueltas por las praderas
-- ============================================================================
local function construirVegetacion(raiz)
	local f = carpeta(raiz, "Vegetacion")
	local lim = MUNDO.JUGABLE - 24

	local function cercaDeCaminoORio(x, z)
		for _, s in ipairs(SEGMENTOS_CAMINO) do
			if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < 30 then return true end
		end
		return distRio(x, z) < MARGEN_RIO + 25
	end

	-- Flores y matas: mas densas junto a caminos y rio
	local puestas = 0
	for _ = 1, 12000 do
		if puestas >= 950 then break end
		local x, z = rnd(-lim, lim), rnd(-lim, lim)
		if (cercaDeCaminoORio(x, z) or rng:NextNumber() < 0.22) and zonaEn(x, z) == nil and libre(x, z, 1.6) then
			if rng:NextNumber() < 0.45 then
				parcheFlores(f, x, z, rndI(3, 6))
			else
				mataHierba(f, x, z, rnd(0.85, 1.35))
			end
			puestas += 1
		end
	end

	-- Arboledas dispersas (fuera de la ciudad y de las zonas)
	local fArb = carpeta(f, "Arboledas")
	local grupos = 0
	for _ = 1, 800 do
		if grupos >= 24 then break end
		local x, z = rnd(-lim + 30, lim - 30), rnd(-lim + 30, lim - 30)
		local dxp, dzp = x - PLAZA.x, z - PLAZA.z
		local lejosZonas = true
		for _, Z in pairs(ZONAS) do
			local dx, dz = x - Z.x, z - Z.z
			if dx * dx + dz * dz < (Z.radio + 45) ^ 2 then lejosZonas = false break end
		end
		if lejosZonas and dxp * dxp + dzp * dzp > 270 * 270 and libre(x, z, 14) then
			grupos += 1
			local estilo = (rng:NextNumber() < 0.5) and "pino" or "roble"
			for _ = 1, rndI(4, 8) do
				local tx, tz = x + rnd(-17, 17), z + rnd(-17, 17)
				if libre(tx, tz, 3.5) then
					local e = (rng:NextNumber() < 0.75) and estilo or ((estilo == "pino") and "roble" or "pino")
					construirArbol(fArb, tx, tz, e, rnd(0.9, 1.3), {})
				end
			end
			for _ = 1, rndI(2, 5) do
				local bx, bz = x + rnd(-21, 21), z + rnd(-21, 21)
				if libre(bx, bz, 2) then
					construirArbusto(fArb, bx, bz, rnd(0.8, 1.3))
				end
			end
		end
	end

	-- Rocas sueltas por las praderas
	local fRocas = carpeta(f, "Rocas")
	local rocas = 0
	for _ = 1, 3000 do
		if rocas >= 170 then break end
		local x, z = rnd(-lim, lim), rnd(-lim, lim)
		if zonaEn(x, z) == nil and libre(x, z, 2) then
			local s = rnd(0.8, 2.6)
			parte(fRocas, "RocaPradera", V3(1.6 * s, 1.0 * s, 1.4 * s),
				CF(x, 0.3 * s, z) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
				(rng:NextNumber() < 0.6) and MAT.Rock or MAT.Slate, varia(COL.Roca, 14))
			ocupar(x, z, 1.2 * s)
			rocas += 1
		end
	end

	-- Nada sobre las losas: limpieza final de piezas que pisen plaza o caminos
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then
			local x, z = d.Position.X, d.Position.Z
			local dxp, dzp = x - PLAZA.x, z - PLAZA.z
			local sobre = dxp * dxp + dzp * dzp < (PLAZA.radio + 1) ^ 2
			if not sobre then
				for _, s in ipairs(SEGMENTOS_CAMINO) do
					if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 0.8 then
						sobre = true
						break
					end
				end
			end
			if sobre then
				d:Destroy()
			end
		end
	end
end

-- ============================================================================
-- 10b. SUELO BAJO EL PAVIMENTO
--      La hierba decorativa del Terrain asoma por encima de las losas (y = 0). Bajo la plaza,
--      calles, caminos, parcelas y puestos el terreno pasa a tierra/adoquin (sin decoracion).
-- ============================================================================
local function pintarSueloBajoPavimento(raiz)
	local T = Workspace.Terrain
	-- Los bloques ocupan y -6..-2: el voxel [-4, 0) queda a media ocupacion (superficie en y = 0,
	-- igual que el resto del suelo) y solo cambia el material.
	local Y_RELLENO = -4
	-- FillCylinder llena el voxel superior entero (la superficie subia a y = 2); FillBlock respeta la
	-- ocupacion parcial, asi que un circulo se aproxima con 4 cuadrados girados 22.5 grados (16 lados).
	local function circulo(cx, cz, radio, material)
		for k = 0, 3 do
			T:FillBlock(CF(cx, Y_RELLENO, cz) * CFrame.Angles(0, k * PI / 8, 0), V3(radio * 2, 4, radio * 2), material)
		end
	end
	local function franja(a, b, ancho, material)
		local dir = b - a
		local largo = dir.Magnitude
		if largo < 0.1 then return end
		local mid = (a + b) / 2
		local cf = CFrame.lookAt(V3(mid.X, Y_RELLENO, mid.Z), V3(mid.X, Y_RELLENO, mid.Z) + dir)
		T:FillBlock(cf, V3(ancho, 4, largo + 2), material)
	end
	for _, s in ipairs(CALLES) do
		franja(V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho + 3, MATT.Cobblestone)
	end
	for _, s in ipairs(CAMINOS) do
		franja(V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho + 2, MATT.Ground)
	end
	circulo(PLAZA.x, PLAZA.z, PLAZA.radio + 2.5, MATT.Cobblestone)
	for _, P in pairs(PUESTOS) do
		circulo(P.x, P.z, 13, MATT.Ground)
	end
	local parcelas = raiz:FindFirstChild("Parcelas")
	if parcelas then
		for _, m in ipairs(parcelas:GetChildren()) do
			local suelo = m:FindFirstChild("Suelo")
			if suelo and suelo:IsA("BasePart") then
				T:FillBlock(CF(suelo.Position.X, Y_RELLENO, suelo.Position.Z) * suelo.CFrame.Rotation, V3(suelo.Size.X + 2, 4, suelo.Size.Z + 4), MATT.Ground)
			end
		end
	end
	for _, nombre in ipairs({ "ZonaBandidos", "ZonaGoblins" }) do
		local Z = ZONAS[string.sub(nombre, 5)]
		if Z then
			circulo(Z.x, Z.z, 31, (nombre == "ZonaGoblins") and MATT.Mud or MATT.Ground)
		end
	end
end

-- ============================================================================
-- 12. TRASLADO DE ZONAS Y SECUENCIA DE CONSTRUCCION
-- ============================================================================
local raiz = Instance.new("Folder")
raiz.Name = "MapaMedieval"
raiz.Parent = Workspace

-- Mueve todo el contenido de una instancia (Models con PivotTo, piezas sueltas con CFrame)
local function trasladar(inst, desp)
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

-- Las secciones van en pcall: un fallo en una no aborta el resto
local function seccion(nombre, fn)
	local ok, err = pcall(fn, raiz)
	if not ok then
		warn("[Mapa] seccion " .. nombre .. ": " .. tostring(err))
	end
end

-- Construye una zona antigua (coordenadas fijas en su codigo) y la traslada a su ancla nueva.
-- Mientras tanto libre()/ocupar() ya trabajan en las coordenadas finales (DESPLAZ).
local function enZona(nombreCarpeta, ancla, origen, fn)
	DESPLAZ.x, DESPLAZ.z = ancla.x - origen.x, ancla.z - origen.z
	local desp = V3(DESPLAZ.x, 0, DESPLAZ.z)
	seccion(nombreCarpeta, fn)
	DESPLAZ.x, DESPLAZ.z = 0, 0
	local carpetaZona = raiz:FindFirstChild(nombreCarpeta)
	if carpetaZona then
		trasladar(carpetaZona, desp)
	end
end

local t0 = os.clock()
seccion("Terreno", construirTerreno)
print(string.format("[Mapa] terreno y cordillera: %.1f s", os.clock() - t0))
seccion("Rio", construirRio)
seccion("Plaza", construirPlaza)
seccion("Herreria", construirHerreria)
seccion("TiendaMercader", construirTiendaMercader)
seccion("ZonaCazador", construirZonaCazador)
seccion("TablonPlaza", construirTablon)
seccion("Puente", function(r)
	construirPuente(r)
	trasladar(r.Puente, RIO.puente)
end)
seccion("Parcelas", construirParcelas)
seccion("Caminos", construirCaminos)
seccion("ZonaBandidos", function(r)
	construirZonaBandidos(r)
	local Z = ZONAS.Bandidos
	local fArb = carpeta(r.ZonaBandidos, "Arboles")
	arbolesAlrededor(fArb, Z.x, Z.z, { table.unpack(ARBOLES_CAZADOR, 6, 10) }, 30, 46, math.atan2(-Z.z, -Z.x), "ArbolCazador")
end)
seccion("ZonaGoblins", construirZonaGoblins)
seccion("ZonaGolems", construirZonaGolems)
-- Minas de Carbon (sur): modulo aparte, compartido con la herramienta CrearZonaCarbon. El camino ya lo
-- construye construirCaminos (CAMINOS) y la vegetacion la esquiva por ZONAS.Carbon.
seccion("ZonaCarbon", function(r)
	local modulo = ServerStorage:WaitForChild("HerramientasMapa"):WaitForChild("ZonaCarbon")
	local cargar = assert(loadstring(modulo.Source, "=ZonaCarbon"))
	local ZonaCarbon = cargar()
	ZonaCarbon.construir(r, { camino = false, limpiarVegetacion = false, pintarSuelo = true })
	local Zc = ZonaCarbon.CENTRO
	ocupar(Zc.X, Zc.Z, ZonaCarbon.RADIO)
end)
enZona("ZonaTela", ZONAS.Tela, { x = -215, z = 55 }, construirZonaTela)
enZona("ZonaBosque", ZONAS.Bosque, { x = 75, z = 56 }, construirZonaBosque)
seccion("Calaveras", construirCalaveras)
seccion("Vegetacion", construirVegetacion)
seccion("SueloPavimento", pintarSueloBajoPavimento)

local piezas = 0
for _, d in ipairs(raiz:GetDescendants()) do
	if d:IsA("BasePart") then piezas += 1 end
end
print(string.format("Mapa medieval v13 construido en Workspace.MapaMedieval (%d piezas, %.1f s)", piezas, os.clock() - t0))
return true
