--!strict
-- ModelosPlaza (ModuleScript de ServerStorage.HerramientasMapa): modelos de piezas de la Farola y de la
-- Jardinera con seto de la plaza. Lo usan:
--   * el constructor del mapa (MapaParte1_BaseYCiudad: farola() y las jardineras de construirPlaza);
--   * RenovarFarolasYSetos, que sustituye en su sitio los modelos antiguos ya colocados.
-- Ambos modelos se construyen a escala 1 con el pivote (WorldPivot) en el suelo, asi que ScaleTo
-- (EscalarEntorno) los agranda sin hundirlos.

local ModelosPlaza = {}

local V3, CF = Vector3.new, CFrame.new
local rad, cos, sin, PI, atan = math.rad, math.cos, math.sin, math.pi, math.atan
local MAT = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function variar(c: Color3, rng: Random, d: number): Color3
	local function k(v: number): number
		return math.clamp(v + rng:NextNumber(-d, d) / 255, 0, 1)
	end
	return Color3.new(k(c.R), k(c.G), k(c.B))
end

local HIERRO = rgb(44, 44, 50)
local BRONCE = rgb(122, 96, 58)
local ROCA_OSCURA = rgb(92, 90, 88)
local ROCA_CLARA = rgb(168, 162, 150)
local PIZARRA = rgb(120, 118, 116)
local LUZ_CALIDA = rgb(255, 196, 110)

type Extra = { [string]: any }

local function constructor(m: Model, base: CFrame)
	local A = {}
	local function aplicar(p: BasePart, mat: Enum.Material, col: Color3, ex: Extra?)
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = mat
		p.Color = col
		if ex then
			for k, v in pairs(ex) do
				(p :: any)[k] = v
			end
		end
		p.Parent = m
	end
	-- caja
	function A.p(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		local p = Instance.new("Part")
		p.Name = nombre
		p.Size = tam
		p.CFrame = base * cf
		aplicar(p, mat, col, ex)
		return p
	end
	-- cilindro con eje = Y del cf
	function A.c(nombre: string, cf: CFrame, radio: number, alto: number, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		local p = Instance.new("Part")
		p.Name = nombre
		p.Shape = Enum.PartType.Cylinder
		p.Size = V3(alto, radio * 2, radio * 2)
		p.CFrame = base * cf * CFrame.Angles(0, 0, PI / 2)
		aplicar(p, mat, col, ex)
		return p
	end
	-- esfera
	function A.e(nombre: string, cf: CFrame, diam: number, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		local p = Instance.new("Part")
		p.Name = nombre
		p.Shape = Enum.PartType.Ball
		p.Size = V3(diam, diam, diam)
		p.CFrame = base * cf
		aplicar(p, mat, col, ex)
		return p
	end
	-- barra entre dos puntos locales
	function A.s(nombre: string, a: Vector3, b: Vector3, grosor: number, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		local p = Instance.new("Part")
		p.Name = nombre
		p.Size = V3(grosor, grosor, (b - a).Magnitude + 0.04)
		p.CFrame = base * CFrame.lookAt((a + b) / 2, b)
		aplicar(p, mat, col, ex)
		return p
	end
	return A
end

--------------------------------------------------------------------------------
-- FAROLA (8.3 studs a escala 1)
--------------------------------------------------------------------------------
function ModelosPlaza.farola(padre: Instance, cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "Farola"
	local A = constructor(m, cfSuelo)
	local NC = { CanCollide = false }

	-- zocalo y base de piedra con moldura
	A.p("Zocalo", V3(1.3, 0.35, 1.3), CF(0, 0.175, 0), MAT.Cobblestone, ROCA_OSCURA)
	A.c("Base", CF(0, 0.62, 0), 0.5, 0.55, MAT.Cobblestone, ROCA_CLARA)
	A.c("BaseMoldura", CF(0, 0.95, 0), 0.42, 0.12, MAT.Slate, PIZARRA)
	-- poste de hierro con pie ensanchado y anillos de bronce
	A.c("PosteFalda", CF(0, 1.3, 0), 0.24, 0.6, MAT.Metal, HIERRO)
	A.c("Poste", CF(0, 3.6, 0), 0.13, 4.6, MAT.Metal, HIERRO)
	for _, y in ipairs({ 1.62, 3.4, 5.55 }) do
		A.c("Anillo", CF(0, y, 0), 0.19, 0.1, MAT.Metal, BRONCE, NC)
	end
	-- volutas bajo la linterna
	for i = 0, 3 do
		local a = i * PI / 2 + PI / 4
		local fuera = V3(cos(a) * 0.46, 5.98, sin(a) * 0.46)
		A.s("Voluta", V3(cos(a) * 0.1, 5.35, sin(a) * 0.1), fuera, 0.07, MAT.Metal, HIERRO, NC)
		A.e("VolutaRemate", CF(fuera), 0.13, MAT.Metal, BRONCE, NC)
	end
	A.c("Plato", CF(0, 6.02, 0), 0.62, 0.12, MAT.Metal, HIERRO)

	-- linterna: jaula que se abre hacia arriba con cristales ambar y vela encendida
	local y0, y1 = 6.08, 7.36
	local r0, r1 = 0.38, 0.5
	for _, dx in ipairs({ -1, 1 }) do
		for _, dz in ipairs({ -1, 1 }) do
			A.s("Barrote", V3(dx * r0, y0, dz * r0), V3(dx * r1, y1, dz * r1), 0.08, MAT.Metal, HIERRO, NC)
		end
	end
	local inclinacion = atan((r1 - r0) / (y1 - y0))
	local ym = (y0 + y1) / 2
	local rm = (r0 + r1) / 2
	for i = 0, 3 do
		local giro = i * PI / 2
		-- el cristal esta en -Z: rotacion negativa en X = la parte de arriba se abre hacia fuera
		local cf = CFrame.Angles(0, giro, 0) * CF(0, ym, -rm) * CFrame.Angles(-inclinacion, 0, 0)
		A.p("Cristal", V3(rm * 2 - 0.06, (y1 - y0) / cos(inclinacion), 0.04), cf, MAT.Glass, rgb(255, 214, 140), { CanCollide = false, Transparency = 0.35 })
		A.p("Travesano", V3(rm * 2, 0.06, 0.06), cf * CF(0, 0, -0.02), MAT.Metal, HIERRO, NC)
	end
	A.c("Vela", CF(0, 6.3, 0), 0.1, 0.36, MAT.SmoothPlastic, rgb(240, 230, 205), NC)
	local llama = A.e("Llama", CF(0, 6.62, 0), 0.3, MAT.Neon, LUZ_CALIDA, NC)
	local luz = Instance.new("PointLight")
	luz.Name = "Luz"
	luz.Color = LUZ_CALIDA
	luz.Brightness = 1.5
	luz.Range = 22
	luz.Shadows = false
	luz.Parent = llama

	-- tejadillo escalonado con remate
	A.c("Tapa", CF(0, 7.42, 0), 0.64, 0.1, MAT.Metal, HIERRO)
	A.c("Tejado1", CF(0, 7.54, 0), 0.54, 0.14, MAT.Metal, HIERRO)
	A.c("Tejado2", CF(0, 7.68, 0), 0.4, 0.14, MAT.Metal, HIERRO)
	A.c("Tejado3", CF(0, 7.8, 0), 0.26, 0.12, MAT.Metal, HIERRO)
	A.e("Remate", CF(0, 7.98, 0), 0.24, MAT.Metal, BRONCE)
	A.c("Punta", CF(0, 8.2, 0), 0.04, 0.3, MAT.Metal, BRONCE, NC)

	m.WorldPivot = cfSuelo
	m:SetAttribute("ModeloVersion", 2)
	m.Parent = padre
	return m
end

--------------------------------------------------------------------------------
-- JARDINERA con seto topiario (radio ~2.8, a escala 1)
--------------------------------------------------------------------------------
local VERDES = { rgb(58, 116, 52), rgb(72, 132, 58), rgb(48, 100, 46) }
local COLORES_FLOR = { rgb(236, 92, 120), rgb(250, 214, 80), rgb(240, 240, 236), rgb(150, 110, 230), rgb(255, 150, 70) }

function ModelosPlaza.jardinera(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = Random.new(semilla or 1)
	local m = Instance.new("Model")
	m.Name = "Jardinera"
	local A = constructor(m, cfSuelo)
	local NC = { CanCollide = false }

	-- muro octogonal de piedra con zocalo y albardilla
	local R = 2.55
	for i = 0, 7 do
		local a = i * PI / 4
		local giro = CFrame.Angles(0, -a, 0)
		local largo = 2 * R * math.tan(PI / 8) + 0.06
		A.p("ZocaloJardinera", V3(largo + 0.1, 0.22, 0.78), giro * CF(R, 0.11, 0) * CFrame.Angles(0, PI / 2, 0), MAT.Cobblestone, ROCA_OSCURA)
		A.p("MuroJardinera", V3(largo, 0.75, 0.6), giro * CF(R, 0.58, 0) * CFrame.Angles(0, PI / 2, 0), MAT.Cobblestone, variar(ROCA_CLARA, rng, 10))
		A.p("BordeJardinera", V3(largo + 0.12, 0.16, 0.8), giro * CF(R, 1.03, 0) * CFrame.Angles(0, PI / 2, 0), MAT.Slate, PIZARRA)
	end
	A.c("TierraJardinera", CF(0, 0.86, 0), 2.3, 0.22, MAT.Ground, rgb(84, 60, 40), NC)

	-- seto topiario: racimo de esferas de hojas en tres verdes, salpicado de florecillas
	local function hoja(nombre: string, pos: Vector3, d: number)
		A.e(nombre, CF(pos), d, MAT.LeafyGrass, variar(VERDES[rng:NextInteger(1, #VERDES)], rng, 8))
	end
	hoja("Seto", V3(0, 2.05, 0), 2.6)
	for i = 0, 5 do
		local a = i * PI / 3 + rng:NextNumber(-0.2, 0.2)
		hoja("SetoLateral", V3(cos(a) * 1.0, 1.6 + rng:NextNumber(-0.08, 0.12), sin(a) * 1.0), 1.55 + rng:NextNumber(-0.1, 0.15))
	end
	for i = 0, 2 do
		local a = i * 2 * PI / 3 + 0.5
		hoja("SetoAlto", V3(cos(a) * 0.55, 2.65, sin(a) * 0.55), 1.35)
	end
	hoja("SetoCima", V3(0, 3.1, 0), 1.1)
	for i = 1, 9 do
		local a = rng:NextNumber(0, 2 * PI)
		local alt = rng:NextNumber(-0.25, 0.85)
		local radio = math.sqrt(math.max(0, 1.42 ^ 2 - (alt) ^ 2)) + 0.02
		A.e("FlorSeto", CF(cos(a) * radio, 2.05 + alt, sin(a) * radio), 0.2, MAT.SmoothPlastic, COLORES_FLOR[rng:NextInteger(1, #COLORES_FLOR)], NC)
	end

	-- flores con tallo alrededor del seto
	for i = 0, 6 do
		local a = i * 2 * PI / 7 + rng:NextNumber(-0.15, 0.15)
		local r = 1.95
		local alto = rng:NextNumber(0.35, 0.55)
		local base = V3(cos(a) * r, 0.97, sin(a) * r)
		A.c("TalloFlor", CF(base + V3(0, alto / 2, 0)), 0.035, alto, MAT.SmoothPlastic, rgb(70, 130, 60), NC)
		local col = COLORES_FLOR[rng:NextInteger(1, #COLORES_FLOR)]
		A.e("FlorJardinera", CF(base + V3(0, alto + 0.08, 0)), 0.34, MAT.SmoothPlastic, col, NC)
		A.e("CentroFlor", CF(base + V3(0, alto + 0.12, 0)), 0.13, MAT.SmoothPlastic, rgb(250, 210, 70), NC)
		A.p("HojaFlor", V3(0.22, 0.04, 0.1), CF(base + V3(0.08, alto * 0.45, 0)) * CFrame.Angles(0, a, rad(25)), MAT.SmoothPlastic, rgb(80, 142, 62), NC)
	end

	-- hiedra colgando por encima del borde
	for i = 0, 7 do
		if rng:NextNumber() < 0.7 then
			local a = i * PI / 4 + rng:NextNumber(-0.25, 0.25)
			local giro = CFrame.Angles(0, -a, 0)
			local largo = rng:NextNumber(0.5, 0.9)
			A.p("Hiedra", V3(0.45, largo, 0.06), giro * CF(R + 0.34, 1.05 - largo / 2, 0) * CFrame.Angles(0, PI / 2, rad(rng:NextNumber(-12, 12))), MAT.LeafyGrass, variar(VERDES[3], rng, 10), NC)
		end
	end

	m.WorldPivot = cfSuelo
	m:SetAttribute("ModeloVersion", 2)
	m.Parent = padre
	return m
end

return ModelosPlaza
