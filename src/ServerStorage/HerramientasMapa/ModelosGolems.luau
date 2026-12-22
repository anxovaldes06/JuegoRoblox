--!strict
--[[
ModelosGolems (ModuleScript en ServerStorage.HerramientasMapa, 2026-12-22): Golem de Cuarzo y Golem de Carbon.

Los dos comparten esqueleto y siluetas (cuerpo de penascos, hombros anchos, antebrazos y punos enormes, cabeza hundida
entre los hombros) y se distinguen por la paleta y los detalles: cristales y nucleo tallado en uno; brasas en las
grietas, horno en el pecho y chimenea a la espalda en el otro. Mismo estilo que los Duendes de Esporas y el resto de
criaturas: pocas caras, colores planos y proporciones exageradas.

Rig por datos (IAEnemigos.planPorDatos): Torso (Cuerpo) > Head (Cabeza), BrazoD/I > AntebrazoD/I; PiernaD/I al HRP. El resto
de piezas van soldadas a una de esas (atributo SoldarA). Poses: AnimadorEnemigos.POSES.Golem / GolemCarbon.
D = derecha del golem = +X local. Coordenadas locales: y = 0 el suelo, -Z el frente.

Uso:  M.cuarzo(padre, cfSuelo, semilla?)  /  M.carbon(padre, cfSuelo, semilla?)
Lo usan MapaParte2 (al reconstruir el mapa), ZonaCarbon y MejorarZonasEnemigos (para cambiar los ya colocados).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))

local ModelosGolems = {}

ModelosGolems.VERSION = 3

local V3, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local rad = math.rad
local MAT = Enum.Material
local rgb = Color3.fromRGB

type Paleta = { claro: Color3, medio: Color3, oscuro: Color3, material: Enum.Material }

type Obra = {
	modelo: Model,
	base: CFrame,
	escala: number,
	rng: Random,
	raiz: BasePart,
}

local function pieza(o: Obra, clase: string, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, soldarA: string?): BasePart
	local p = Instance.new(clase :: any) :: BasePart
	local s = o.escala
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Size = tam * s
	p.CFrame = o.base * (CF(cf.Position * s) * cf.Rotation)
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if soldarA then
		p:SetAttribute("SoldarA", soldarA)
	end
	p.Parent = o.modelo
	return p
end

local function bloque(o: Obra, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, soldarA: string?): BasePart
	return pieza(o, "Part", nombre, tam, cf, mat, color, soldarA)
end

local function variar(o: Obra, c: Color3, d: number): Color3
	local k = o.rng:NextNumber(-d, d) / 255
	return Color3.new(math.clamp(c.R + k, 0, 1), math.clamp(c.G + k, 0, 1), math.clamp(c.B + k, 0, 1))
end

-- Articulacion: la pieza gira alrededor de `pivote` (coordenadas del suelo) colgada de `padre`
local function articular(o: Obra, p: BasePart, rol: string, pivote: Vector3, padre: string?, lado: number?)
	p:SetAttribute("RolIA", rol)
	p:SetAttribute("PadreIA", padre)
	p:SetAttribute("LadoIA", lado or 1)
	local at = Instance.new("Attachment")
	at.Name = "PivoteIA"
	at.Parent = p
	at.WorldPosition = o.base * (pivote * o.escala)
end

-- Penasco: un bloque principal y dos mas algo girados que le comen las aristas (silueta de roca tallada, no de caja)
local function penasco(o: Obra, nombre: string, tam: Vector3, cf: CFrame, pal: Paleta, soldarA: string?): BasePart
	local r = o.rng
	local principal = bloque(o, nombre, tam, cf, pal.material, variar(o, pal.medio, 5), soldarA)
	local a = r:NextNumber(9, 15) * (if r:NextNumber() < 0.5 then -1 else 1)
	bloque(o, nombre .. "Canto", V3(tam.X * 0.9, tam.Y * 0.9, tam.Z * 1.06), cf * ANG(0, 0, rad(a)), pal.material, variar(o, pal.claro, 5), soldarA or nombre)
	bloque(o, nombre .. "Canto", V3(tam.X * 1.05, tam.Y * 0.8, tam.Z * 0.88), cf * ANG(rad(-a), rad(a * 0.8), 0), pal.material, variar(o, pal.oscuro, 5), soldarA or nombre)
	return principal
end

-- Cristal: prisma (dos bloques a 45 grados = ocho caras) y punta piramidal. cf: base del cristal, +Y hacia la punta
local function cristal(o: Obra, cf: CFrame, ancho: number, alto: number, color: Color3, luz: Color3, soldarA: string)
	local cuerpo = alto * 0.68
	bloque(o, "Cristal", V3(ancho, cuerpo, ancho), cf * CF(0, cuerpo / 2, 0), MAT.SmoothPlastic, color, soldarA)
	bloque(o, "Cristal", V3(ancho * 0.98, cuerpo * 0.94, ancho * 0.98), cf * CF(0, cuerpo * 0.47, 0) * ANG(0, rad(45), 0), MAT.SmoothPlastic, color:Lerp(luz, 0.35), soldarA)
	local punta = alto - cuerpo
	for k = 0, 3 do
		pieza(o, "CornerWedgePart", "CristalPunta", V3(ancho / 2, punta, ancho / 2), cf * CF(0, cuerpo + punta / 2, 0) * ANG(0, rad(90 * k), 0) * CF(-ancho / 4, 0, ancho / 4),
			MAT.SmoothPlastic, color:Lerp(luz, if k % 2 == 0 then 0.6 else 0.25), soldarA)
	end
end

local function crearObra(padre: Instance, nombre: string, tipo: string, cfSuelo: CFrame, escala: number, semilla: number?): Obra
	local cfg = ConfigEnemigos.obtener(tipo)
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoEnemigo", tipo)
	m:SetAttribute("GiroFrontal", 0)
	m:SetAttribute("ModeloVersion", ModelosGolems.VERSION)
	local raiz = Instance.new("Part")
	raiz.Name = "HumanoidRootPart"
	raiz.Size = V3(4.2, 6.4, 3.0) * escala
	raiz.CFrame = cfSuelo * CF(0, 3.2 * escala, 0)
	raiz.Transparency = 1
	raiz.Anchored = true
	raiz.CastShadow = false
	raiz.Parent = m
	m.PrimaryPart = raiz
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = cfg.vidaMaxima
	hum.Health = cfg.vidaMaxima
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	m.Parent = padre
	return { modelo = m, base = cfSuelo, escala = escala, rng = Random.new(semilla or 7), raiz = raiz }
end

local LADOS = { { 1, "D" }, { -1, "I" } } :: { { any } }

-- Cuerpo comun a los dos golems
local function cuerpoComun(o: Obra, pal: Paleta)
	local torso = penasco(o, "Torso", V3(3.2, 2.0, 2.2), CF(0, 4.25, 0), pal, nil)
	articular(o, torso, "Cuerpo", V3(0, 3.9, 0), nil)
	-- cintura estrecha, trapecio ancho y chepa: la espalda sube por encima de la cabeza
	penasco(o, "Cintura", V3(2.1, 1.2, 1.6), CF(0, 2.85, 0.05), pal, "Torso")
	penasco(o, "Trapecio", V3(3.9, 1.1, 2.0), CF(0, 5.35, 0.25) * ANG(rad(-6), 0, 0), pal, "Torso")
	penasco(o, "Chepa", V3(2.2, 1.0, 1.5), CF(0, 6.0, 0.65) * ANG(rad(-12), 0, 0), pal, "Torso")

	-- cabeza hundida entre los hombros: craneo, ceja en visera y mandibula adelantada
	local cabeza = bloque(o, "Head", V3(1.5, 1.05, 1.3), CF(0, 5.75, -1.15), pal.material, pal.medio)
	articular(o, cabeza, "Cabeza", V3(0, 5.5, -0.6), "Torso")
	bloque(o, "Craneo", V3(1.25, 0.6, 1.1), CF(0, 6.25, -1.05) * ANG(rad(-8), rad(6), rad(3)), pal.material, pal.claro, "Head")
	for _, l in ipairs(LADOS) do
		local lado = l[1] :: number
		bloque(o, "Ceja", V3(0.92, 0.32, 0.5), CF(lado * 0.4, 6.0, -1.72) * ANG(rad(-10), 0, rad(lado * 16)), pal.material, pal.oscuro, "Head")
		bloque(o, "Pomulo", V3(0.42, 0.5, 0.5), CF(lado * 0.62, 5.45, -1.6) * ANG(0, rad(lado * -14), rad(lado * 8)), pal.material, pal.claro, "Head")
	end
	bloque(o, "Mandibula", V3(1.3, 0.5, 1.0), CF(0, 5.12, -1.38) * ANG(rad(6), 0, 0), pal.material, pal.oscuro, "Head")

	for _, l in ipairs(LADOS) do
		local lado, L = l[1] :: number, l[2] :: string
		-- brazo corto con hombrera de roca; antebrazo y puno desproporcionados
		local brazo = bloque(o, "Brazo" .. L, V3(1.05, 1.9, 1.1), CF(lado * 2.45, 4.55, 0) * ANG(0, 0, rad(lado * 8)), pal.material, pal.oscuro)
		articular(o, brazo, "Brazo", V3(lado * 2.2, 5.25, 0), "Torso", lado)
		penasco(o, "Hombro" .. L, V3(1.6, 1.4, 1.6), CF(lado * 2.35, 5.35, 0) * ANG(0, 0, rad(lado * -14)), pal, "Brazo" .. L)
		local ante = penasco(o, "Antebrazo" .. L, V3(1.45, 1.9, 1.5), CF(lado * 2.75, 2.85, -0.1) * ANG(0, 0, rad(lado * 4)), pal, nil)
		articular(o, ante, "Antebrazo", V3(lado * 2.6, 3.8, 0), "Brazo" .. L, lado)
		penasco(o, "Puno" .. L, V3(1.65, 1.15, 1.7), CF(lado * 2.8, 1.5, -0.2), pal, "Antebrazo" .. L)
		for k = -1, 1 do
			bloque(o, "Nudillo", V3(0.46, 0.5, 0.42), CF(lado * 2.8 + k * 0.5, 1.4, -1.12) * ANG(rad(10), 0, 0), pal.material, variar(o, pal.claro, 6), "Antebrazo" .. L)
		end
		-- piernas cortas y pies anchos
		local pierna = bloque(o, "Pierna" .. L, V3(1.25, 1.9, 1.3), CF(lado * 0.95, 1.65, 0), pal.material, pal.oscuro)
		articular(o, pierna, "Pierna", V3(lado * 0.95, 2.55, 0), nil, lado)
		bloque(o, "Rodilla", V3(0.95, 0.75, 0.4), CF(lado * 0.97, 1.7, -0.62) * ANG(rad(-8), 0, rad(lado * 5)), pal.material, pal.claro, "Pierna" .. L)
		penasco(o, "Pie" .. L, V3(1.55, 0.62, 1.95), CF(lado * 1.02, 0.34, -0.25), pal, "Pierna" .. L)
	end
end

local function luzPuntual(p: BasePart, color: Color3, brillo: number, rango: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = p
end

local function terminar(o: Obra): Model
	-- respaldo sin IA (vista en Edit y antes de montar el rig): todo soldado al HumanoidRootPart
	for _, p in ipairs(o.modelo:GetChildren()) do
		if p:IsA("BasePart") and p ~= o.raiz then
			local w = Instance.new("WeldConstraint")
			w.Part0 = o.raiz
			w.Part1 = p
			w.Parent = p
		end
	end
	ConfigEnemigos.asegurarBarraVida(o.modelo, o.modelo:FindFirstChildOfClass("Humanoid"))
	return o.modelo
end

--------------------------------------------------------------------------------
-- GOLEM DE CUARZO
--------------------------------------------------------------------------------

local CUARZO = rgb(176, 122, 214) -- cristal
local CUARZO_LUZ = rgb(236, 206, 255)
local CUARZO_NEON = rgb(190, 118, 240)

function ModelosGolems.cuarzo(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local o = crearObra(padre, "Golem", "Golem", cfSuelo, 1, semilla)
	local pal: Paleta = { claro = rgb(138, 134, 150), medio = rgb(112, 108, 126), oscuro = rgb(84, 80, 98), material = MAT.Slate }
	cuerpoComun(o, pal)

	-- nucleo tallado en el pecho: rombo luminoso con marco de roca y cuatro esquirlas
	bloque(o, "MarcoNucleo", V3(1.5, 1.5, 0.3), CF(0, 4.35, -1.12) * ANG(0, 0, rad(45)), MAT.Slate, pal.oscuro, "Torso")
	local nucleo = bloque(o, "NucleoCuarzo", V3(0.95, 0.95, 0.4), CF(0, 4.35, -1.2) * ANG(0, 0, rad(45)), MAT.Neon, CUARZO_NEON, "Torso")
	luzPuntual(nucleo, CUARZO_NEON, 0.55, 9)
	for k = 0, 3 do
		cristal(o, CF(0, 4.35, -1.1) * ANG(0, 0, rad(90 * k)) * CF(0, 0.85, 0) * ANG(rad(-28), 0, 0), 0.26, 0.7, CUARZO, CUARZO_LUZ, "Torso")
	end
	for _, lado in ipairs({ -1, 1 }) do
		bloque(o, "Ojo", V3(0.34, 0.2, 0.14), CF(lado * 0.36, 5.76, -1.78) * ANG(0, 0, rad(lado * 14)), MAT.Neon, CUARZO_LUZ, "Head")
	end
	-- cresta de cristales: nace de la chepa en abanico, el del centro el mas alto
	local cresta = { { 0, 0, 0.72, 2.9 }, { 0.85, 22, 0.58, 2.2 }, { -0.8, -20, 0.6, 2.4 }, { 1.5, 40, 0.42, 1.5 }, { -1.45, -38, 0.42, 1.4 } }
	for i, d in ipairs(cresta) do
		cristal(o, CF(d[1], 5.95, 0.85 + (i % 2) * 0.2) * ANG(rad(24), rad(i * 25), rad(-d[2])), d[3], d[4], CUARZO, CUARZO_LUZ, "Torso")
	end
	for _, l in ipairs(LADOS) do
		local lado, L = l[1] :: number, l[2] :: string
		cristal(o, CF(lado * 2.6, 5.85, 0.1) * ANG(rad(8), 0, rad(lado * -32)), 0.5, 1.5, CUARZO, CUARZO_LUZ, "Brazo" .. L)
		cristal(o, CF(lado * 2.95, 5.6, -0.45) * ANG(rad(-14), 0, rad(lado * -55)), 0.34, 0.95, CUARZO, CUARZO_LUZ, "Brazo" .. L)
		-- espolon del antebrazo
		cristal(o, CF(lado * 3.3, 3.3, 0) * ANG(0, 0, rad(lado * -62)), 0.4, 1.15, CUARZO, CUARZO_LUZ, "Antebrazo" .. L)
		cristal(o, CF(lado * 3.25, 2.6, 0.35) * ANG(rad(12), 0, rad(lado * -78)), 0.28, 0.75, CUARZO, CUARZO_LUZ, "Antebrazo" .. L)
	end
	return terminar(o)
end

--------------------------------------------------------------------------------
-- GOLEM DE CARBON
--------------------------------------------------------------------------------

local BRASA = rgb(238, 92, 24)
local BRASA_CLARA = rgb(250, 116, 30)

local function emisor(padre: Instance, nombre: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	for k, v in pairs(props) do
		(e :: any)[k] = v
	end
	e.Parent = padre
	return e
end

function ModelosGolems.carbon(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local o = crearObra(padre, "GolemCarbon", "GolemCarbon", cfSuelo, 1.12, semilla)
	local pal: Paleta = { claro = rgb(82, 76, 78), medio = rgb(60, 55, 58), oscuro = rgb(38, 35, 38), material = MAT.Slate }
	cuerpoComun(o, pal)
	local r = o.rng

	-- brasas entre las rocas: laminas de Neon que asoman en las juntas (cintura, cuello, codos y tobillos)
	bloque(o, "GrietaBrasa", V3(2.3, 0.2, 1.8), CF(0, 3.32, 0), MAT.Neon, BRASA, "Torso")
	bloque(o, "GrietaBrasa", V3(3.35, 0.16, 2.06), CF(0, 5.02, 0.05), MAT.Neon, BRASA, "Torso")
	for _, l in ipairs(LADOS) do
		local lado, L = l[1] :: number, l[2] :: string
		bloque(o, "GrietaBrasa", V3(1.2, 0.18, 1.2), CF(lado * 2.62, 3.86, 0), MAT.Neon, BRASA, "Antebrazo" .. L)
		bloque(o, "GrietaBrasa", V3(1.5, 0.16, 1.5), CF(lado * 2.78, 2.06, -0.15), MAT.Neon, BRASA, "Antebrazo" .. L)
		bloque(o, "GrietaBrasa", V3(1.34, 0.14, 1.38), CF(lado * 0.96, 0.76, 0), MAT.Neon, BRASA, "Pierna" .. L)
	end

	-- horno en el pecho: boca encendida con marco y barrotes
	bloque(o, "MarcoHorno", V3(1.9, 1.35, 0.4), CF(0, 4.2, -1.12), MAT.Slate, pal.oscuro, "Torso")
	local horno = bloque(o, "NucleoBrasa", V3(1.45, 0.95, 0.36), CF(0, 4.2, -1.2), MAT.Neon, BRASA_CLARA, "Torso")
	luzPuntual(horno, BRASA, 0.8, 11)
	for k = -1, 1 do
		bloque(o, "Barrote", V3(0.16, 1.1, 0.16), CF(k * 0.42, 4.2, -1.42), MAT.Metal, rgb(48, 46, 50), "Torso")
	end
	for _, y in ipairs({ 3.62, 4.78 }) do
		bloque(o, "Barrote", V3(1.75, 0.2, 0.24), CF(0, y, -1.38), MAT.Metal, rgb(48, 46, 50), "Torso")
	end
	for _, lado in ipairs({ -1, 1 }) do
		bloque(o, "Ojo", V3(0.36, 0.18, 0.14), CF(lado * 0.36, 5.76, -1.78) * ANG(0, 0, rad(lado * 16)), MAT.Neon, BRASA_CLARA, "Head")
	end
	bloque(o, "Boca", V3(0.8, 0.12, 0.1), CF(0, 5.36, -1.86), MAT.Neon, BRASA, "Head")

	-- espalda: monton de carbon con brasas y una chimenea torcida que humea
	for _ = 1, 9 do
		local t = r:NextNumber(0.6, 1.05)
		bloque(o, "CarbonEspalda", V3(t, t * 0.85, t), CF(r:NextNumber(-1.4, 1.4), 5.7 + r:NextNumber(0, 0.75), 1.15 + r:NextNumber(-0.2, 0.35))
			* ANG(r:NextNumber(0, 3), r:NextNumber(0, 3), 0), MAT.Slate, variar(o, pal.oscuro, 7), "Torso")
	end
	for _, x in ipairs({ -0.9, 0.95 }) do
		bloque(o, "BrasaEspalda", V3(0.5, 0.4, 0.5), CF(x, 6.45, 1.2) * ANG(0.4, 0.6, 0.2), MAT.Neon, BRASA, "Torso")
	end
	local cfCh = CF(0.1, 6.95, 0.95) * ANG(rad(12), 0, rad(-5))
	bloque(o, "Chimenea", V3(0.95, 1.5, 0.95), cfCh, MAT.Slate, pal.medio, "Torso")
	bloque(o, "Chimenea", V3(1.2, 0.32, 1.2), cfCh * CF(0, 0.75, 0), MAT.Slate, pal.oscuro, "Torso")
	local chimenea = bloque(o, "ChimeneaBrasa", V3(0.74, 0.2, 0.74), cfCh * CF(0, 0.86, 0), MAT.Neon, BRASA_CLARA, "Torso")
	for _, l in ipairs(LADOS) do
		local lado, L = l[1] :: number, l[2] :: string
		for k = 1, 3 do
			local t = 0.95 - k * 0.15
			bloque(o, "CarbonHombro", V3(t, t, t), CF(lado * (2.1 + k * 0.28), 6.0 + (k % 2) * 0.2, -0.45 + k * 0.32) * ANG(k, k * 1.7, lado * 0.4), MAT.Slate, variar(o, pal.oscuro, 7), "Brazo" .. L)
		end
	end

	local at = Instance.new("Attachment")
	at.Name = "FuegoEspalda"
	at.Parent = chimenea
	emisor(at, "Fuego", {
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Color = ColorSequence.new(rgb(255, 196, 90), rgb(230, 70, 20)),
		LightEmission = 0.9,
		Rate = 14,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(12, 12),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.1) }),
		Transparency = NumberSequence.new(0.2, 1),
	})
	emisor(at, "Humo", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(rgb(70, 66, 66), rgb(40, 38, 40)),
		Rate = 4,
		Lifetime = NumberRange.new(2, 3.2),
		Speed = NumberRange.new(2, 3.5),
		SpreadAngle = Vector2.new(10, 10),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 2.6) }),
		Transparency = NumberSequence.new(0.45, 1),
	})
	-- Estela de brasas: la enciende IAEnemigos al rodar
	emisor(at, "EstelaBrasas", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(BRASA_CLARA, BRASA),
		LightEmission = 1,
		Rate = 40,
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
		Enabled = false,
	})
	return terminar(o)
end

return ModelosGolems
