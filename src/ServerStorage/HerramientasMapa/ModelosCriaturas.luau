--!strict
--[[
ModelosCriaturas (ModuleScript de ServerStorage.HerramientasMapa) - 2026-11-28

Modelos de piezas (sin mallas ni AnimationIds) de las criaturas de tres zonas y de su entorno:
  * lobo(padre, cfSuelo)      ZonaBosque   - silueta de lobo: pecho hondo, grupa, lomo con mechones,
                                             melena, cabeza con frente, orejas, ojos, hocico con nariz,
                                             mandibula y colmillos, cola en tres tramos y patas con codo,
                                             corvejon y zarpa (postura en guardia: cabeza baja y adelantada).
  * goblin(padre, cfSuelo)    ZonaGoblins  - goblin encorvado: cabezon con orejas largas, nariz ganchuda,
                                             colmillos, brazos largos, pies grandes, TAPARRABOS de piel con
                                             remiendos y flecos, haz de ESTACAS a la espalda y garrote con puas.
  * arana(padre, cfSuelo)     ZonaTela     - cefalotorax, pedicelo, abdomen bulboso con manchas e hileras,
                                             8 ojos, queliceros con colmillos y veneno, palpos y 8 patas de
                                             tres tramos articuladas (rodilla alta, tobillo y punta en el suelo).
  * nodoTela(padre, nombre, cfSuelo)       - nodo de Tela: telarana orbital (radios + espiral) tensada en un
                                             marco de ramas, capullo de seda colgante con vueltas, saco de
                                             huevos, seda en el suelo y restos de presas.
  * decorarCampamentoGoblin(zona, centro, anguloPuerta)
                                           - ESTACAS y TAPARRABOS del campamento: tendedero de taparrabos,
                                             estacas afiladas defensivas, estacas trofeo con craneo y
                                             taparrabos-bandera y una pila de estacas.

`cfSuelo` es el punto del suelo bajo el centro de la criatura con su orientacion: -Z = frente.

Contrato con IAEnemigos / AnimadorEnemigos / SistemaCombate / SistemaEconomia (no cambiar nombres):
  * Lobo:   Torso (cuerpo), Cuello, Head, Hocico, Cola, 4 x Pata (pivote arriba), "Oreja" y "Ojo".
            Detalles con atributo UnidoA ("Cabeza", "Hocico", "Cola", "Pata") siguen a su articulacion.
  * Arana:  Torax (cuerpo), 8 x Femur y 8 x Tibia (rig por nombre); Metatarso/Tobillo/Anillo con
            UnidoA = "Tibia" y Rodilla con UnidoA = "Femur". Ojos "Ojo" delante (-Z).
  * Goblin: rig del Bandido por palabras clave (Torso, Head, Brazo*/Antebrazo*/Mano*/Brazalete*,
            Pierna*/Espinilla*/Pie*, arma = Garrote*). Ninguna otra pieza contiene esas claves (ni
            "pie" dentro de "piel", ni "mano", "arm", "hoja"...). Detalles de la cabeza con UnidoA = "Cabeza".
  * Todos: HumanoidRootPart (PrimaryPart, invisible, colisiona), Humanoid y BillboardGui "BarraVida"
            (Fondo > Nombre, BarraFondo > Relleno, TextoVida) como el constructor original; la vida real
            la fija ConfigEnemigos al registrarlos. Atributos TipoEnemigo y ModeloVersion = 2.
  * NodoTela: las piezas que se ocultan al recolectar llevan "Tela" o "Capullo" en el nombre; la
            primera (NucleoTelarana, invisible) es la PrimaryPart y recibe el ProximityPrompt. No hay
            sub-Models con TipoRecurso (SistemaEconomia los registraria como nodos aparte).
Todo queda anclado y soldado al HumanoidRootPart (IAEnemigos lo desancla y monta los Motor6D en Play).
]]

local Workspace = game:GetService("Workspace")

local ModelosCriaturas = {}
ModelosCriaturas.VERSION = 2

local V3 = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local rad = math.rad
local PI = math.pi
local cos, sin = math.cos, math.sin

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local MAT = {
	Liso = Enum.Material.SmoothPlastic,
	Pelo = Enum.Material.Fabric,
	Cuero = Enum.Material.Leather,
	Madera = Enum.Material.Wood,
	Metal = Enum.Material.Metal,
	Neon = Enum.Material.Neon,
	Pizarra = Enum.Material.Slate,
	Roca = Enum.Material.Rock,
}

type Extra = { [string]: any }

-- ============================================================================
-- UTILIDADES DE PIEZAS
-- ============================================================================
local function aplicarExtra(p: BasePart, extra: Extra?)
	if not extra then
		return
	end
	for k, v in pairs(extra) do
		if k == "UnidoA" then
			p:SetAttribute("UnidoA", v)
		else
			(p :: any)[k] = v
		end
	end
end

local function prepararParte(p: BasePart, padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	aplicarExtra(p, extra)
	p.Parent = padre
	return p
end

local function bloque(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	return prepararParte(Instance.new("Part"), padre, nombre, tam, cf, mat, col, extra)
end

local function cuna(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	return prepararParte(Instance.new("WedgePart"), padre, nombre, tam, cf, mat, col, extra)
end

local function bola(padre: Instance, nombre: string, diametro: number, pos: Vector3, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	return prepararParte(p, padre, nombre, V3(diametro, diametro, diametro), CF(pos), mat, col, extra)
end

-- Cilindro cuyo eje (X de Roblox) va de `a` a `b`.
local function cilindroEntre(padre: Instance, nombre: string, a: Vector3, b: Vector3, radio: number, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	local largo = math.max(0.05, (b - a).Magnitude)
	local medio = (a + b) / 2
	local cf = if (b - a).Magnitude > 1e-4 then CFrame.lookAt(medio, b) * ANG(0, PI / 2, 0) else CF(medio)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	return prepararParte(p, padre, nombre, V3(largo, radio * 2, radio * 2), cf, mat, col, extra)
end

-- Bloque alargado de `a` a `b` (su eje largo es Z).
local function segmento(padre: Instance, nombre: string, a: Vector3, b: Vector3, ancho: number, alto: number, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
	local largo = math.max(0.05, (b - a).Magnitude)
	local medio = (a + b) / 2
	local cf = if (b - a).Magnitude > 1e-4 then CFrame.lookAt(medio, b) else CF(medio)
	return bloque(padre, nombre, V3(ancho, alto, largo), cf, mat, col, extra)
end

local function soldar(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

local function variar(rng: Random, c: Color3, d: number): Color3
	local k = rng:NextNumber(-d, d) / 255
	return Color3.new(math.clamp(c.R + k, 0, 1), math.clamp(c.G + k, 0, 1), math.clamp(c.B + k, 0, 1))
end

local function nuevoAzar(semilla: number?): Random
	return Random.new(semilla or math.floor(os.clock() * 100000) % 2147483647)
end

-- ============================================================================
-- BASE COMUN DE LAS CRIATURAS (HRP + Humanoid + barra de vida)
-- ============================================================================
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
	lblHp.Text = string.format("%d / %d", vida, vida)
	lblHp.TextColor3 = rgb(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

-- Atajos para construir una criatura en coordenadas locales del suelo (y = 0 suelo, -Z frente).
-- Todas las piezas quedan soldadas al HumanoidRootPart.
type Constructor = {
	modelo: Model,
	raiz: BasePart,
	base: CFrame,
	bloque: (nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	cuna: (nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	bola: (nombre: string, diametro: number, pos: Vector3, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	seg: (nombre: string, a: Vector3, b: Vector3, ancho: number, alto: number, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	cil: (nombre: string, a: Vector3, b: Vector3, radio: number, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
}

local function constructorCriatura(nombre: string, nombreMostrar: string, tipo: string, cfSuelo: CFrame, hrpTam: Vector3, hrpY: number, vida: number, offsetVida: number): Constructor
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoEnemigo", tipo)
	m:SetAttribute("ModeloVersion", ModelosCriaturas.VERSION)

	local raiz = bloque(m, "HumanoidRootPart", hrpTam, cfSuelo * CF(0, hrpY, 0), MAT.Liso, rgb(120, 120, 120), {
		Transparency = 1,
		CanCollide = true,
	})
	m.PrimaryPart = raiz

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = vida
	hum.Health = vida
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	barraVida(raiz, nombreMostrar, vida, offsetVida)

	local function unir(p: BasePart): BasePart
		soldar(raiz, p)
		return p
	end
	local c: Constructor = {
		modelo = m,
		raiz = raiz,
		base = cfSuelo,
		bloque = function(n, tam, cf, mat, col, extra)
			return unir(bloque(m, n, tam, cfSuelo * cf, mat, col, extra))
		end,
		cuna = function(n, tam, cf, mat, col, extra)
			return unir(cuna(m, n, tam, cfSuelo * cf, mat, col, extra))
		end,
		bola = function(n, d, pos, mat, col, extra)
			return unir(bola(m, n, d, cfSuelo * pos, mat, col, extra))
		end,
		seg = function(n, a, b, ancho, alto, mat, col, extra)
			return unir(segmento(m, n, cfSuelo * a, cfSuelo * b, ancho, alto, mat, col, extra))
		end,
		cil = function(n, a, b, radio, mat, col, extra)
			return unir(cilindroEntre(m, n, cfSuelo * a, cfSuelo * b, radio, mat, col, extra))
		end,
	}
	return c
end

-- Punto de la superficie de una esfera (centro, radio) en la direccion `dir`, hundido `hundir`.
local function enSuperficie(centro: Vector3, radio: number, dir: Vector3, hundir: number): Vector3
	return centro + dir.Unit * (radio - hundir)
end

-- ============================================================================
-- LOBO (ZonaBosque)
-- ============================================================================
function ModelosCriaturas.lobo(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local c = constructorCriatura("Lobo", "Lobo", "Lobo", cfSuelo, V3(2.0, 2.6, 4.2), 1.3, 540, 2.8)

	-- Pelaje gris: lomo oscuro, pecho y vientre claros
	local pelo = variar(rng, rgb(118, 112, 106), 12)
	local lomo = oscurecer(pelo, 0.6)
	local claro = variar(rng, rgb(196, 190, 180), 8)
	local hocicoCol = oscurecer(pelo, 0.82)
	local negro = rgb(24, 22, 22)
	local marfil = rgb(236, 228, 206)
	local ojoCol = rgb(255, 196, 60)
	local CAB = { UnidoA = "Cabeza" }
	local HOC = { UnidoA = "Hocico" }
	local COLA = { UnidoA = "Cola" }
	local PATA = { UnidoA = "Pata" }

	-- Tronco: barril con pecho hondo delante y grupa detras (la cruz queda algo mas alta que la grupa)
	c.bloque("Torso", V3(1.4, 1.15, 2.45), CF(0, 1.72, 0.15) * ANG(rad(4), 0, 0), MAT.Pelo, pelo)
	c.bola("Pecho", 1.45, V3(0, 1.74, -0.85), MAT.Pelo, pelo)
	c.bola("PechoClaro", 1.0, V3(0, 1.42, -1.25), MAT.Pelo, claro)
	c.bola("Grupa", 1.3, V3(0, 1.74, 1.25), MAT.Pelo, pelo)
	c.bloque("Vientre", V3(1.02, 0.3, 1.6), CF(0, 1.17, 0.2) * ANG(rad(-6), 0, 0), MAT.Pelo, claro)
	-- Lomo: franja oscura con mechones que caen hacia atras
	c.seg("PelajeLomo", V3(0, 2.36, -1.15), V3(0, 2.33, 1.4), 0.72, 0.2, MAT.Pelo, lomo)
	for i = 0, 4 do
		local z = -1.0 + i * 0.55
		c.cuna("MechonLomo", V3(0.46, 0.26, 0.5), CF(0, 2.5 - i * 0.015, z) * ANG(rad(-12), 0, 0), MAT.Pelo, oscurecer(lomo, 0.9 + (i % 2) * 0.12))
	end
	-- Melena: collar de pelo alrededor del cuello
	for _, s in ipairs({ -1, 1 }) do
		c.cuna("Melena", V3(0.5, 0.66, 0.7), CF(s * 0.47, 2.1, -1.35) * ANG(0, 0, s * rad(-24)), MAT.Pelo, oscurecer(pelo, 0.85))
	end
	c.cuna("Melena", V3(0.8, 0.5, 0.75), CF(0, 2.5, -1.25) * ANG(rad(-8), 0, 0), MAT.Pelo, lomo)
	c.cuna("Melena", V3(0.75, 0.55, 0.5), CF(0, 1.5, -1.55) * ANG(rad(180), 0, 0), MAT.Pelo, claro)

	-- Cuello y cabeza baja y adelantada (postura de acecho)
	c.bloque("Cuello", V3(0.95, 0.95, 1.05), CF(0, 2.1, -1.55) * ANG(rad(32), 0, 0), MAT.Pelo, pelo)
	c.bloque("Head", V3(0.98, 0.82, 0.95), CF(0, 2.36, -2.05), MAT.Pelo, pelo)
	c.bloque("Frente", V3(0.9, 0.22, 0.6), CF(0, 2.82, -2.02) * ANG(rad(-6), 0, 0), MAT.Pelo, lomo, CAB)
	for _, s in ipairs({ -1, 1 }) do
		c.bloque("MejillaPelo", V3(0.3, 0.5, 0.62), CF(s * 0.5, 2.24, -1.95) * ANG(0, 0, s * rad(14)), MAT.Pelo, claro, CAB)
		-- Orejas triangulares (WedgePart: arista alta detras), algo abiertas hacia fuera
		c.cuna("Oreja", V3(0.14, 0.56, 0.4), CF(s * 0.3, 3.05, -1.9) * ANG(0, 0, s * rad(-12)), MAT.Pelo, lomo)
		c.cuna("OrejaInterior", V3(0.06, 0.38, 0.26), CF(s * 0.3, 2.98, -1.97) * ANG(0, 0, s * rad(-12)), MAT.Liso, rgb(150, 110, 104), CAB)
		c.bloque("Ojo", V3(0.17, 0.11, 0.06), CF(s * 0.26, 2.5, -2.53) * ANG(0, s * rad(12), 0), MAT.Neon, ojoCol)
		c.bloque("Ceja", V3(0.26, 0.06, 0.07), CF(s * 0.26, 2.6, -2.55) * ANG(0, 0, s * rad(-18)), MAT.Liso, negro, CAB)
	end

	-- Hocico con nariz, puente oscuro, mandibula y colmillos
	c.bloque("Hocico", V3(0.56, 0.42, 0.9), CF(0, 2.26, -2.9) * ANG(rad(-6), 0, 0), MAT.Pelo, hocicoCol)
	c.bloque("PuenteHocico", V3(0.3, 0.08, 0.82), CF(0, 2.49, -2.86) * ANG(rad(-6), 0, 0), MAT.Pelo, lomo, HOC)
	c.bloque("Nariz", V3(0.3, 0.2, 0.16), CF(0, 2.4, -3.36), MAT.Liso, negro, HOC)
	c.bloque("Mandibula", V3(0.46, 0.16, 0.75), CF(0, 2.0, -2.8) * ANG(rad(4), 0, 0), MAT.Pelo, claro, HOC)
	c.bloque("Boca", V3(0.5, 0.06, 0.7), CF(0, 2.1, -2.85), MAT.Liso, rgb(70, 26, 30), HOC)
	for _, s in ipairs({ -1, 1 }) do
		c.bloque("Colmillo", V3(0.07, 0.18, 0.07), CF(s * 0.18, 2.06, -3.18), MAT.Liso, marfil, HOC)
	end

	-- Cola en tres tramos, colgando y algo levantada en la base
	local base, medio, punta = V3(0, 2.2, 1.75), V3(0, 1.85, 2.5), V3(0, 1.4, 2.98)
	c.seg("Cola", base, medio, 0.42, 0.42, MAT.Pelo, pelo)
	c.seg("ColaMedia", medio, punta, 0.5, 0.5, MAT.Pelo, lomo, COLA)
	c.bola("PuntaCola", 0.46, punta + V3(0, -0.1, 0.12), MAT.Pelo, claro, COLA)

	-- Patas: muslo/brazo ("Pata", articulada por la IA) + tramo bajo, zarpa y garras unidos a ella
	for _, s in ipairs({ -1, 1 }) do
		-- Delantera: hombro, codo, munyeca, zarpa
		local S, E, W = V3(s * 0.5, 1.75, -0.95), V3(s * 0.52, 0.95, -0.85), V3(s * 0.5, 0.3, -0.95)
		c.seg("Pata", S, E, 0.46, 0.5, MAT.Pelo, pelo)
		c.seg("PataBaja", E, W, 0.3, 0.32, MAT.Pelo, oscurecer(pelo, 0.9), PATA)
		c.bloque("Zarpa", V3(0.4, 0.22, 0.55), CF(s * 0.5, 0.11, -1.05), MAT.Pelo, lomo, PATA)
		for _, dx in ipairs({ -0.1, 0.1 }) do
			c.bloque("Garra", V3(0.07, 0.07, 0.14), CF(s * 0.5 + dx, 0.05, -1.36), MAT.Liso, negro, PATA)
		end
		-- Trasera: cadera, rodilla (adelante), corvejon (atras), zarpa
		local H, K, Hk, P = V3(s * 0.5, 1.85, 1.2), V3(s * 0.52, 1.05, 0.85), V3(s * 0.5, 0.6, 1.42), V3(s * 0.5, 0.2, 1.28)
		c.seg("Pata", H, K, 0.55, 0.65, MAT.Pelo, pelo)
		c.bola("Muslo", 0.85, V3(s * 0.5, 1.6, 1.15), MAT.Pelo, pelo, PATA)
		c.seg("PataBaja", K, Hk, 0.32, 0.34, MAT.Pelo, oscurecer(pelo, 0.9), PATA)
		c.seg("Canilla", Hk, P, 0.26, 0.28, MAT.Pelo, oscurecer(pelo, 0.85), PATA)
		c.bloque("Zarpa", V3(0.38, 0.2, 0.5), CF(s * 0.5, 0.1, 1.15), MAT.Pelo, lomo, PATA)
		for _, dx in ipairs({ -0.09, 0.09 }) do
			c.bloque("Garra", V3(0.07, 0.07, 0.13), CF(s * 0.5 + dx, 0.05, 0.87), MAT.Liso, negro, PATA)
		end
	end

	c.modelo.Parent = padre
	return c.modelo
end

-- ============================================================================
-- GOBLIN (ZonaGoblins) - con taparrabos y haz de estacas
-- ============================================================================
-- Taparrabos colgando de una cinta. `cf` = centro de la cinta; la piel cae hacia -Y.
local function piezaTaparrabos(crear: (nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	crearCuna: (nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, extra: Extra?) -> BasePart,
	cf: CFrame, ancho: number, largo: number, colPiel: Color3, colRemiendo: Color3, prefijo: string)
	-- (no usar "Piel" en los nombres: contiene "pie" y el rig del Goblin la tomaria por una pierna)
	crear(prefijo .. "Faldon", V3(ancho, largo, 0.06), cf * CF(0, -largo / 2, 0), MAT.Cuero, colPiel)
	crear(prefijo .. "Remiendo", V3(ancho * 0.38, largo * 0.3, 0.07), cf * CF(ancho * 0.16, -largo * 0.45, -0.005), MAT.Cuero, colRemiendo)
	crear(prefijo .. "Costura", V3(0.03, largo * 0.34, 0.075), cf * CF(ancho * 0.16 - ancho * 0.2, -largo * 0.45, -0.006), MAT.Liso, oscurecer(colPiel, 0.5))
	-- flecos dentados en el borde inferior
	local n = 3
	for i = 1, n do
		local x = -ancho / 2 + (i - 0.5) * (ancho / n)
		crearCuna(prefijo .. "Fleco", V3(ancho / n * 0.9, 0.18, 0.06), cf * CF(x, -largo - 0.08, 0) * ANG(PI, 0, 0), MAT.Cuero, oscurecer(colPiel, 0.85))
	end
end

function ModelosCriaturas.goblin(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local c = constructorCriatura("Goblin", "Goblin", "Goblin", cfSuelo, V3(1.6, 1.4, 0.9), 2.0, 165, 3.0) -- = ConfigEnemigos
	c.modelo:SetAttribute("GiroFrontal", 0)

	local piel = variar(rng, rgb(102, 148, 76), 10)
	local oscuro = oscurecer(piel, 0.72)
	local barriga = variar(rng, rgb(132, 172, 96), 6)
	local cuero = rgb(70, 46, 30)
	local PIELES = { rgb(142, 104, 70), rgb(120, 86, 56), rgb(164, 128, 88), rgb(96, 74, 52) }
	local pielTaparrabos = PIELES[rng:NextInteger(1, #PIELES)]
	local hueso = rgb(226, 218, 196)
	local madera = rgb(84, 62, 40)
	local CAB = { UnidoA = "Cabeza" }

	-- Piernas cortas y arqueadas con pies enormes
	for _, s in ipairs({ -1, 1 }) do
		local lado = if s < 0 then "I" else "D"
		local cadera, rodilla, tobillo = V3(s * 0.3, 1.38, 0.02), V3(s * 0.38, 0.82, -0.12), V3(s * 0.34, 0.24, 0.0)
		c.seg("Pierna" .. lado, cadera, rodilla, 0.34, 0.36, MAT.Liso, oscuro)
		c.seg("Espinilla" .. lado, rodilla, tobillo, 0.28, 0.3, MAT.Liso, piel)
		c.bloque("Pie" .. lado, V3(0.42, 0.2, 0.8), CF(s * 0.34, 0.1, -0.18), MAT.Liso, oscuro)
	end

	-- Torso encorvado, barriga y joroba
	c.bloque("Torso", V3(1.05, 0.95, 0.72), CF(0, 1.95, 0.05) * ANG(rad(-10), 0, 0), MAT.Liso, piel)
	c.bola("Barriga", 0.95, V3(0, 1.72, -0.12), MAT.Liso, barriga)
	c.bola("Joroba", 0.8, V3(0, 2.25, 0.3), MAT.Liso, oscuro)
	c.bloque("Cinto", V3(1.12, 0.16, 0.82), CF(0, 1.42, 0.03), MAT.Cuero, cuero)
	c.bola("NudoCinto", 0.2, V3(0.36, 1.42, -0.42), MAT.Cuero, oscurecer(cuero, 0.8))
	c.bloque("HuesoCinto", V3(0.08, 0.36, 0.08), CF(-0.4, 1.2, -0.42) * ANG(0, 0, rad(10)), MAT.Liso, hueso)

	-- TAPARRABOS: faldon delantero y trasero de piel con remiendo, costura y flecos, y tiras laterales
	piezaTaparrabos(c.bloque, c.cuna, CF(0, 1.36, -0.43) * ANG(rad(8), 0, 0), 0.56, 0.62, pielTaparrabos, PIELES[(rng:NextInteger(1, #PIELES) % #PIELES) + 1], "TaparrabosFrente")
	piezaTaparrabos(c.bloque, c.cuna, CF(0, 1.36, 0.46) * ANG(rad(-8), 0, 0), 0.62, 0.56, oscurecer(pielTaparrabos, 0.85), rgb(86, 96, 64), "TaparrabosAtras")
	for _, s in ipairs({ -1, 1 }) do
		c.bloque("TaparrabosTira", V3(0.06, 0.42, 0.32), CF(s * 0.57, 1.18, 0.0) * ANG(0, 0, s * rad(6)), MAT.Cuero, oscurecer(pielTaparrabos, 0.75))
	end

	-- Brazos largos con antebrazo, mano y brazalete
	for _, s in ipairs({ -1, 1 }) do
		local lado = if s < 0 then "I" else "D"
		local hombro, codo, munyeca = V3(s * 0.6, 2.3, 0.0), V3(s * 0.78, 1.75, -0.08), V3(s * 0.8, 1.25, -0.2)
		c.seg("Brazo" .. lado, hombro, codo, 0.28, 0.3, MAT.Liso, piel)
		c.seg("Antebrazo" .. lado, codo, munyeca, 0.26, 0.27, MAT.Liso, piel)
		c.bola("Mano" .. lado, 0.38, munyeca + V3(0, -0.12, -0.05), MAT.Liso, oscuro)
		c.cil("Brazalete" .. lado, codo:Lerp(munyeca, 0.45), codo:Lerp(munyeca, 0.62), 0.16, MAT.Cuero, cuero)
	end
	c.cuna("HombreraHueso", V3(0.52, 0.26, 0.56), CF(0.62, 2.52, 0.0) * ANG(0, rad(90), 0), MAT.Liso, hueso)
	c.bloque("CorreaHombrera", V3(0.12, 0.08, 0.9), CF(0.35, 2.4, 0.0) * ANG(0, 0, rad(-30)), MAT.Cuero, cuero)

	-- Garrote con puas en la mano derecha (las piezas "Garrote*" son el arma para la IA)
	local agarre, cabezaG = V3(0.8, 0.95, -0.15), V3(0.86, 1.5, -1.02)
	c.seg("GarroteMango", agarre, cabezaG, 0.14, 0.14, MAT.Madera, madera)
	c.cil("GarroteVendaje", agarre:Lerp(cabezaG, 0.18), agarre:Lerp(cabezaG, 0.34), 0.1, MAT.Cuero, cuero)
	c.bola("GarroteCabeza", 0.46, cabezaG, MAT.Madera, oscurecer(madera, 0.85))
	for i = 0, 3 do
		local a = i * PI / 2 + PI / 4
		local dir = V3(cos(a), sin(a) * 0.8, sin(a) * 0.3).Unit
		c.seg("GarrotePua", cabezaG + dir * 0.12, cabezaG + dir * 0.4, 0.05, 0.05, MAT.Metal, rgb(120, 118, 124))
	end

	-- HAZ DE ESTACAS a la espalda, atado con una correa cruzada al pecho
	for i, dx in ipairs({ -0.22, 0.02, 0.26 }) do
		local inf = V3(-0.45 + dx, 1.55 + i * 0.03, 0.6)
		local sup = V3(0.42 + dx, 3.05 + i * 0.05, 0.66)
		c.cil("EstacaEspalda", inf, sup, 0.08, MAT.Madera, oscurecer(madera, 0.9 + i * 0.05))
		local dir = (sup - inf).Unit
		c.cil("PuntaEstacaEspalda", sup, sup + dir * 0.22, 0.05, MAT.Madera, oscurecer(madera, 0.7))
		c.cil("PuntaEstacaEspalda", sup + dir * 0.2, sup + dir * 0.36, 0.025, MAT.Madera, oscurecer(madera, 0.6))
	end
	c.seg("CorreaEstacas", V3(-0.5, 1.6, -0.4), V3(0.5, 2.45, -0.36), 0.12, 0.06, MAT.Cuero, cuero)
	c.seg("CorreaEstacasEspalda", V3(-0.5, 1.75, 0.5), V3(0.5, 2.6, 0.5), 0.14, 0.06, MAT.Cuero, cuero)

	-- Collar de dientes
	c.seg("CordelCollar", V3(-0.35, 2.4, -0.33), V3(0.35, 2.4, -0.33), 0.04, 0.04, MAT.Cuero, cuero)
	for i = -2, 2 do
		c.cuna("DienteCollar", V3(0.07, 0.16, 0.05), CF(i * 0.14, 2.3, -0.36) * ANG(PI, 0, 0), MAT.Liso, hueso)
	end

	-- CABEZA: cabezon con nuca redonda, ceja, ojos amarillos, nariz ganchuda, colmillos y orejas largas
	c.bloque("Head", V3(0.95, 0.78, 0.85), CF(0, 2.85, -0.18), MAT.Liso, piel)
	c.bola("Nuca", 0.85, V3(0, 2.92, 0.02), MAT.Liso, piel, CAB)
	c.bloque("Ceja", V3(0.86, 0.14, 0.22), CF(0, 3.06, -0.58) * ANG(rad(-15), 0, 0), MAT.Liso, oscuro, CAB)
	for _, s in ipairs({ -1, 1 }) do
		local lado = if s < 0 then "I" else "D"
		c.bola("Ojo" .. lado, 0.24, V3(s * 0.22, 2.92, -0.6), MAT.Neon, rgb(240, 200, 40), CAB)
		c.bloque("Pupila" .. lado, V3(0.07, 0.13, 0.05), CF(s * 0.22, 2.92, -0.72), MAT.Liso, rgb(20, 12, 10), CAB)
		-- Oreja larga hacia fuera y atras, con punta fina
		local raizO, medioO, puntaO = V3(s * 0.42, 2.95, -0.1), V3(s * 1.2, 3.22, 0.12), V3(s * 1.48, 3.38, 0.24)
		c.seg("Oreja" .. lado, raizO, medioO, 0.1, 0.34, MAT.Liso, oscuro, CAB)
		c.seg("OrejaPunta" .. lado, medioO, puntaO, 0.07, 0.18, MAT.Liso, oscuro, CAB)
	end
	c.cil("Arete", V3(0.92, 3.02, 0.04), V3(0.92, 3.02, 0.1), 0.09, MAT.Metal, rgb(214, 178, 74), CAB)
	c.seg("Nariz", V3(0, 2.9, -0.62), V3(0, 2.7, -1.0), 0.18, 0.18, MAT.Liso, oscurecer(piel, 0.85), CAB)
	c.bola("PuntaNariz", 0.18, V3(0, 2.66, -1.0), MAT.Liso, oscurecer(piel, 0.8), CAB)
	c.bloque("Boca", V3(0.5, 0.07, 0.06), CF(0, 2.57, -0.61), MAT.Liso, rgb(40, 14, 14), CAB)
	for _, s in ipairs({ -1, 1 }) do
		c.cuna("Diente", V3(0.08, 0.17, 0.07), CF(s * 0.17, 2.66, -0.63), MAT.Liso, hueso, CAB)
	end
	c.bloque("Barbilla", V3(0.62, 0.18, 0.42), CF(0, 2.47, -0.42), MAT.Liso, piel, CAB)
	c.bola("Verruga", 0.1, V3(0.3, 2.78, -0.62), MAT.Liso, oscurecer(piel, 0.7), CAB)
	for i = -1, 1 do
		c.cuna("Mechon", V3(0.12, 0.3, 0.32), CF(i * 0.15, 3.35, -0.02) * ANG(rad(-20), 0, i * rad(-15)), MAT.Pelo, rgb(52, 40, 30), CAB)
	end

	c.modelo.Parent = padre
	return c.modelo
end

-- ============================================================================
-- ARANA (ZonaTela)
-- ============================================================================
function ModelosCriaturas.arana(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local c = constructorCriatura("Arana", "Arana", "Arana", cfSuelo, V3(3.4, 2.0, 4.4), 1.0, 360, 2.6)

	local cuerpo = variar(rng, rgb(34, 30, 42), 6)
	local abdomenCol = variar(rng, rgb(50, 34, 60), 6)
	local pata = rgb(26, 24, 32)
	local articulacion = rgb(62, 44, 58)
	local banda = rgb(118, 38, 34)
	local mancha = rgb(176, 30, 26)
	local TIB = { UnidoA = "Tibia" }
	local FEM = { UnidoA = "Femur" }

	-- Cefalotorax, caparazon, cabeza y pedicelo
	local centroTorax = V3(0, 1.25, -0.35)
	c.bola("Torax", 1.7, centroTorax, MAT.Liso, cuerpo)
	-- borde del caparazon: disco que asoma un poco alrededor del cefalotorax (lo aplana visualmente)
	c.cil("Caparazon", V3(0, 1.5, -0.35), V3(0, 1.62, -0.35), 0.84, MAT.Liso, oscurecer(cuerpo, 1.25), { Reflectance = 0.06 })
	c.bloque("SurcoCaparazon", V3(0.07, 0.06, 0.5), CF(0, 2.08, -0.35), MAT.Liso, oscurecer(cuerpo, 0.6))
	local centroCabeza, radioCabeza = V3(0, 1.25, -1.3), 0.55
	c.bola("Head", radioCabeza * 2, centroCabeza, MAT.Liso, cuerpo)
	c.bola("Pedicelo", 0.6, V3(0, 1.4, 0.55), MAT.Liso, oscurecer(cuerpo, 0.85))

	-- Abdomen bulboso y peludo con manchas rojas e hileras
	local centroAbd, radioAbd = V3(0, 1.75, 1.65), 1.25
	c.bola("Abdomen", radioAbd * 2, centroAbd, MAT.Pelo, abdomenCol)
	c.bola("AbdomenTrasero", 1.8, V3(0, 1.6, 2.45), MAT.Pelo, oscurecer(abdomenCol, 0.92))
	for i, dir in ipairs({ V3(0, 1, -0.25), V3(0, 0.9, 0.35), V3(0.55, 0.75, 0.05), V3(-0.55, 0.75, 0.05), V3(0, 0.55, 0.85) }) do
		c.bola("ManchaAbdomen", if i <= 2 then 0.55 else 0.4, enSuperficie(centroAbd, radioAbd, dir, 0.18), MAT.Liso, mancha)
	end
	for _, s in ipairs({ -1, 1 }) do
		c.cil("Hilera", V3(s * 0.12, 1.45, 3.2), V3(s * 0.15, 1.38, 3.45), 0.07, MAT.Liso, articulacion)
	end

	-- 8 ojos rojos: par grande frontal, par mediano lateral y 4 pequenos arriba
	for _, s in ipairs({ -1, 1 }) do
		c.bola("Ojo", 0.3, enSuperficie(centroCabeza, radioCabeza, V3(s * 0.3, 0.25, -1), 0.07), MAT.Neon, rgb(235, 40, 40))
		c.bola("Ojo", 0.2, enSuperficie(centroCabeza, radioCabeza, V3(s * 0.65, 0.45, -0.8), 0.05), MAT.Neon, rgb(220, 50, 50))
		c.bola("Ojo", 0.14, enSuperficie(centroCabeza, radioCabeza, V3(s * 0.2, 0.85, -0.55), 0.03), MAT.Neon, rgb(200, 40, 40))
		c.bola("Ojo", 0.14, enSuperficie(centroCabeza, radioCabeza, V3(s * 0.45, 0.8, -0.35), 0.03), MAT.Neon, rgb(200, 40, 40))
	end

	-- Queliceros con colmillos curvos y gota de veneno; palpos de dos tramos
	for _, s in ipairs({ -1, 1 }) do
		local q0, q1 = V3(s * 0.2, 1.1, -1.72), V3(s * 0.16, 0.72, -1.95)
		c.seg("Quelicero", q0, q1, 0.3, 0.3, MAT.Liso, rgb(60, 36, 40))
		local f1 = V3(s * 0.08, 0.44, -1.86)
		c.seg("Colmillo", q1, f1, 0.1, 0.1, MAT.Liso, rgb(230, 222, 200), { Reflectance = 0.1 })
		c.bola("GotaVeneno", 0.11, f1 + V3(0, -0.07, 0), MAT.Neon, rgb(120, 255, 90))
		local p0, p1, p2 = V3(s * 0.36, 1.05, -1.62), V3(s * 0.52, 0.85, -2.12), V3(s * 0.46, 0.5, -2.3)
		c.seg("Palpo", p0, p1, 0.14, 0.14, MAT.Liso, pata)
		c.seg("Palpo", p1, p2, 0.12, 0.12, MAT.Liso, articulacion)
	end

	-- 8 patas de tres tramos: Femur (sube a la rodilla), Tibia (baja al tobillo) y Metatarso (al suelo)
	local zRaiz = { -0.85, -0.5, -0.15, 0.2 }
	local angulos = { -58, -20, 18, 52 } -- grados respecto al lado (negativo = hacia delante)
	local alcance = { 1.1, 1.0, 0.95, 1.05 }
	for _, s in ipairs({ -1, 1 }) do
		for i = 1, 4 do
			local th = rad(angulos[i])
			local dir = V3(s * cos(th), 0, sin(th))
			local e = alcance[i]
			local R = V3(s * 0.62, 1.3, zRaiz[i])
			local K = R + dir * (1.0 * e) + V3(0, 0.95, 0)
			local A = R + dir * (2.0 * e) + V3(0, -0.15, 0)
			local T = R + dir * (2.45 * e)
			T = V3(T.X, 0.07, T.Z)
			c.seg("Femur", R, K, 0.26, 0.26, MAT.Liso, pata)
			c.bola("Rodilla", 0.32, K, MAT.Liso, articulacion, FEM)
			c.seg("Tibia", K, A, 0.21, 0.21, MAT.Liso, pata)
			c.cil("AnilloPata", K:Lerp(A, 0.55), K:Lerp(A, 0.68), 0.125, MAT.Liso, banda, TIB)
			c.bola("Tobillo", 0.24, A, MAT.Liso, articulacion, TIB)
			c.seg("Metatarso", A, T, 0.15, 0.15, MAT.Liso, oscurecer(pata, 0.9), TIB)
		end
	end

	c.modelo.Parent = padre
	return c.modelo
end

-- ============================================================================
-- NODO DE TELA (ZonaTela)
-- ============================================================================
-- Recolectable: todo lo que lleva "Tela" o "Capullo" en el nombre se oculta al recogerlo (marco de
-- ramas, piedras y huesos se quedan). `escala` encoge el nodo entero (1 = marco de 5.4 studs).
function ModelosCriaturas.nodoTela(padre: Instance, nombre: string, cfSuelo: CFrame, escala: number?, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local s = escala or 0.9
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Tela")
	m:SetAttribute("ModeloVersion", ModelosCriaturas.VERSION)

	local function P(v: Vector3): Vector3
		return (cfSuelo * CF(v * s)).Position
	end
	local SEDA = rgb(238, 238, 242)
	local SEDA_VIEJA = rgb(222, 214, 190)
	local MADERA = rgb(70, 52, 36)
	local SIN_SOMBRA = { CastShadow = false }

	-- 1) Nucleo invisible (PrimaryPart y ancla del ProximityPrompt) con un brillo palido
	local centroL = V3(0, 2.85, 0)
	local nucleo = bloque(m, "NucleoTelarana", V3(2.8, 2.8, 0.8) * s, cfSuelo * CF(centroL * s), MAT.Liso, SEDA, {
		Transparency = 1,
		CastShadow = false,
	})
	m.PrimaryPart = nucleo
	local luz = Instance.new("PointLight")
	luz.Name = "LuzSeda"
	luz.Color = rgb(200, 220, 255)
	luz.Brightness = 0.6
	luz.Range = 8 * s
	luz.Shadows = false
	luz.Parent = nucleo

	-- 2) Marco de ramas clavadas, travesano superior combado, ramitas y piedras en la base
	local xI, xD, yAbajo, yArriba = -2.4, 2.4, 0.35, 4.75
	cilindroEntre(m, "RamaIzq", P(V3(-2.7, -0.2, 0.15)), P(V3(-2.35, 5.4, 0)), 0.16 * s, MAT.Madera, MADERA)
	cilindroEntre(m, "RamaDer", P(V3(2.7, -0.2, -0.1)), P(V3(2.4, 5.2, 0)), 0.16 * s, MAT.Madera, oscurecer(MADERA, 0.9))
	cilindroEntre(m, "RamaSuperior", P(V3(-2.6, 5.0, 0)), P(V3(0, 4.82, 0)), 0.12 * s, MAT.Madera, MADERA)
	cilindroEntre(m, "RamaSuperior", P(V3(0, 4.82, 0)), P(V3(2.55, 4.9, 0)), 0.12 * s, MAT.Madera, MADERA)
	cilindroEntre(m, "Ramita", P(V3(-2.45, 3.8, 0)), P(V3(-3.2, 4.6, 0.3)), 0.06 * s, MAT.Madera, MADERA)
	cilindroEntre(m, "Ramita", P(V3(2.5, 2.4, 0)), P(V3(3.1, 2.9, -0.4)), 0.06 * s, MAT.Madera, MADERA)
	for _, v in ipairs({ V3(-2.7, 0.15, 0.2), V3(2.75, 0.15, -0.15), V3(-2.3, 0.1, -0.35), V3(2.3, 0.1, 0.3) }) do
		bola(m, "PiedraBase", rng:NextNumber(0.5, 0.75) * s, P(v), MAT.Pizarra, rgb(96, 92, 98))
	end

	-- 3) Telarana orbital: 12 radios hasta el marco y 4 vueltas de espiral irregulares
	local NR = 12
	local puntosRadio: { { Vector3 } } = {}
	local fracciones = { 0.24, 0.42, 0.6, 0.8 }
	for k = 1, NR do
		local a = (k - 1) / NR * 2 * PI + rng:NextNumber(-0.08, 0.08)
		local dx, dy = cos(a), sin(a)
		-- distancia hasta el borde del marco en esa direccion
		local tx = if dx > 1e-3 then (xD - 0.05 - centroL.X) / dx elseif dx < -1e-3 then (xI + 0.05 - centroL.X) / dx else math.huge
		local ty = if dy > 1e-3 then (yArriba - 0.05 - centroL.Y) / dy elseif dy < -1e-3 then (yAbajo - centroL.Y) / dy else math.huge
		local largo = math.min(tx, ty)
		local fin = centroL + V3(dx, dy, 0) * largo
		segmento(m, "TelaRadio", P(centroL), P(fin), 0.06 * s, 0.06 * s, MAT.Liso, SEDA, { Transparency = 0.12, CastShadow = false })
		local lista = {}
		for _, f in ipairs(fracciones) do
			table.insert(lista, centroL + V3(dx, dy, 0) * (largo * (f + rng:NextNumber(-0.03, 0.03))))
		end
		puntosRadio[k] = lista
	end
	for anillo = 1, #fracciones do
		for k = 1, NR do
			local a = puntosRadio[k][anillo]
			local b = puntosRadio[(k % NR) + 1][anillo]
			segmento(m, "TelaEspiral", P(a), P(b), 0.045 * s, 0.045 * s, MAT.Liso, SEDA, { Transparency = 0.22, CastShadow = false })
		end
	end
	local hub = Instance.new("Part")
	hub.Shape = Enum.PartType.Cylinder
	prepararParte(hub, m, "TelaCentro", V3(0.05, 0.55, 0.55) * s, cfSuelo * CF(centroL * s) * ANG(0, PI / 2, 0), MAT.Liso, SEDA, { Transparency = 0.25, CastShadow = false })
	-- hebras rotas colgando del borde inferior
	for _, x in ipairs({ -1.2, 0.9 }) do
		segmento(m, "TelaRota", P(V3(x, yAbajo + 0.15, 0)), P(V3(x + 0.15, yAbajo - 0.25, -0.1)), 0.04 * s, 0.04 * s, MAT.Liso, SEDA, { Transparency = 0.3, CastShadow = false })
	end

	-- 4) Capullo de seda colgando del travesano, con vueltas de hilo
	local xc = 1.25
	segmento(m, "HiloTelaCapullo", P(V3(xc, 4.86, -0.05)), P(V3(xc, 3.7, -0.35)), 0.05 * s, 0.05 * s, MAT.Liso, SEDA, SIN_SOMBRA)
	for i, d in ipairs({ { 0.68, 3.42 }, { 0.95, 2.98 }, { 0.9, 2.52 }, { 0.6, 2.14 } }) do
		bola(m, "CapulloTela_" .. i, d[1] * s, P(V3(xc, d[2], -0.4)), MAT.Pelo, if i % 2 == 0 then SEDA else SEDA_VIEJA)
	end
	-- vueltas de hilo: discos finos un poco mas anchos que el capullo a esa altura (asoman como bandas)
	for i, v in ipairs({ { 3.2, 0.86 }, { 2.75, 1.0 }, { 2.32, 0.86 } }) do
		local inclin = rng:NextNumber(-0.25, 0.25)
		local cfAnillo = cfSuelo * CF(V3(xc, v[1], -0.4) * s) * ANG(0, 0, PI / 2 + inclin)
		local anillo = Instance.new("Part")
		anillo.Shape = Enum.PartType.Cylinder
		prepararParte(anillo, m, "CapulloTelaVuelta_" .. i, V3(0.07, v[2], v[2]) * s, cfAnillo, MAT.Liso, SEDA_VIEJA, SIN_SOMBRA)
	end

	-- 5) Saco de huevos en la base y seda extendida por el suelo
	for i, v in ipairs({ V3(-1.6, 0.28, -0.35), V3(-1.25, 0.26, -0.55), V3(-1.45, 0.52, -0.5), V3(-1.85, 0.24, -0.6) }) do
		bola(m, "CapulloHuevos_" .. i, rng:NextNumber(0.42, 0.58) * s, P(v), MAT.Pelo, rgb(240, 234, 214))
	end
	segmento(m, "HiloTelaHuevos", P(V3(-1.5, 0.5, -0.45)), P(V3(-1.2, 1.4, 0)), 0.04 * s, 0.04 * s, MAT.Liso, SEDA, SIN_SOMBRA)
	local suelo = Instance.new("Part")
	suelo.Shape = Enum.PartType.Cylinder
	prepararParte(suelo, m, "TelaSuelo", V3(0.04, 3.2, 3.2) * s, cfSuelo * CF(V3(0, 0.04, -0.6) * s) * ANG(0, 0, PI / 2), MAT.Liso, SEDA, { Transparency = 0.55, CastShadow = false })

	-- 6) Restos de presas
	bloque(m, "HuesoPresa", V3(0.12, 0.12, 0.7) * s, cfSuelo * CF(V3(0.6, 0.06, -0.9) * s) * ANG(0, rad(35), 0), MAT.Liso, rgb(226, 218, 196))
	bloque(m, "HuesoPresa", V3(0.1, 0.1, 0.5) * s, cfSuelo * CF(V3(0.95, 0.05, -0.7) * s) * ANG(0, rad(-50), 0), MAT.Liso, rgb(214, 206, 184))

	m.Parent = padre
	return m
end

-- ============================================================================
-- CAMPAMENTO GOBLIN: ESTACAS Y TAPARRABOS
-- ============================================================================
-- Cota superior real de una pieza (tiene en cuenta su giro)
local function cimaPieza(p: BasePart): number
	local cf, s = p.CFrame, p.Size
	return cf.Position.Y + 0.5 * (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z)
end

-- ¿Hay sitio para una caja (cf, tam)? Ignora el Terrain, la propia decoracion, las piezas invisibles y
-- las que apenas levantan del suelo (charcos, monedas, losas finas).
local function haySitio(cf: CFrame, tam: Vector3, ignorar: { Instance }, sueloY: number): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignorar
	params.RespectCanCollide = false
	for _, p in ipairs(Workspace:GetPartBoundsInBox(cf, tam, params)) do
		if not p:IsA("Terrain") and p.Transparency < 1 and cimaPieza(p) > sueloY + 0.45 then
			return false
		end
	end
	return true
end

-- Altura del Terrain en (x, z); `respaldo` si no hay terreno debajo.
local function alturaTerreno(x: number, z: number, respaldo: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local r = Workspace:Raycast(V3(x, respaldo + 60, z), V3(0, -160, 0), params)
	return if r then r.Position.Y else respaldo
end

local PIELES = { rgb(142, 104, 70), rgb(120, 86, 56), rgb(164, 128, 88), rgb(96, 74, 52), rgb(70, 98, 40), rgb(150, 38, 34) }
local MADERA_CAMPO = { rgb(84, 62, 40), rgb(70, 52, 34), rgb(98, 72, 46) }

-- Estaca afilada de `base` a `punta` (ambos en mundo) dentro de `padre`.
local function estacaAfilada(padre: Instance, base: Vector3, punta: Vector3, radio: number, col: Color3, nombre: string?)
	local dir = (punta - base).Unit
	local largo = (punta - base).Magnitude
	local cuerpo = base + dir * (largo * 0.78)
	cilindroEntre(padre, nombre or "Estaca", base, cuerpo, radio, MAT.Madera, col)
	cilindroEntre(padre, "PuntaEstaca", cuerpo, base + dir * (largo * 0.92), radio * 0.62, MAT.Madera, oscurecer(col, 0.9))
	cilindroEntre(padre, "PuntaEstaca", base + dir * (largo * 0.9), punta, radio * 0.28, MAT.Madera, oscurecer(col, 0.8))
end

-- Craneo sencillo (para las estacas trofeo)
local function craneo(padre: Instance, cf: CFrame, s: number)
	local hueso = rgb(226, 218, 196)
	bola(padre, "CraneoTrofeo", 0.62 * s, (cf * CF(0, 0, 0)).Position, MAT.Liso, hueso)
	bloque(padre, "MandibulaTrofeo", V3(0.44, 0.16, 0.34) * s, cf * CF(0, -0.28 * s, -0.08 * s), MAT.Liso, oscurecer(hueso, 0.92))
	for _, sx in ipairs({ -1, 1 }) do
		bloque(padre, "CuencaTrofeo", V3(0.14, 0.13, 0.06) * s, cf * CF(sx * 0.12 * s, 0.02 * s, -0.29 * s), MAT.Liso, rgb(30, 24, 20))
	end
end

-- Elementos de la decoracion. Cada uno recibe su CFrame en el suelo (-Z hacia el centro del campamento).
local function tendederoTaparrabos(f: Instance, cf: CFrame, rng: Random)
	local g = Instance.new("Model")
	g.Name = "TendederoTaparrabos"
	local function pieza(n: string, tam: Vector3, c: CFrame, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
		return bloque(g, n, tam, cf * c, mat, col, extra)
	end
	local function piezaCuna(n: string, tam: Vector3, c: CFrame, mat: Enum.Material, col: Color3, extra: Extra?): BasePart
		return cuna(g, n, tam, cf * c, mat, col, extra)
	end
	-- dos estacas afiladas que sostienen la cuerda
	for _, x in ipairs({ -2.6, 2.6 }) do
		estacaAfilada(g, (cf * CF(x, -0.4, 0)).Position, (cf * CF(x * 1.04, 3.6, 0)).Position, 0.14, MADERA_CAMPO[rng:NextInteger(1, 3)], "EstacaTendedero")
	end
	-- cuerda combada
	local N = 6
	local function yCuerda(x: number): number
		return 2.95 - 0.38 * (1 - (x / 2.6) ^ 2)
	end
	for i = 0, N - 1 do
		local x0 = -2.6 + i * (5.2 / N)
		local x1 = x0 + 5.2 / N
		segmento(g, "CuerdaTendedero", (cf * CF(x0, yCuerda(x0), 0)).Position, (cf * CF(x1, yCuerda(x1), 0)).Position, 0.06, 0.06, MAT.Cuero, rgb(120, 100, 70))
	end
	-- taparrabos colgados (pieles, uno verde de tela y otro rojo) con su cinta y flecos
	for i, x in ipairs({ -1.75, -0.6, 0.6, 1.75 }) do
		local colPiel = PIELES[((i + rng:NextInteger(0, 5)) % #PIELES) + 1]
		local y = yCuerda(x)
		local giro = ANG(0, 0, rad(rng:NextNumber(-5, 5)))
		pieza("CintaTaparrabos", V3(0.78, 0.1, 0.08), CF(x, y - 0.02, 0) * giro, MAT.Cuero, oscurecer(colPiel, 0.7))
		piezaTaparrabos(function(n, tam, c, mat, col, extra)
			return pieza(n, tam, c, mat, col, extra)
		end, function(n, tam, c, mat, col, extra)
			return piezaCuna(n, tam, c, mat, col, extra)
		end, CF(x, y - 0.06, 0) * giro, 0.58, rng:NextNumber(0.7, 0.9), colPiel, PIELES[((i + 2) % #PIELES) + 1], "TaparrabosColgado")
	end
	-- collar de huesos colgando de una estaca
	for k = 0, 3 do
		pieza("HuesoColgado", V3(0.07, 0.28, 0.07), CF(2.45, 2.4 - k * 0.12, -0.18 - k * 0.05) * ANG(0, 0, rad(10 * k)), MAT.Liso, rgb(226, 218, 196))
	end
	g.Parent = f
end

local function estacasDefensivas(f: Instance, cf: CFrame, rng: Random)
	local g = Instance.new("Model")
	g.Name = "EstacasAfiladas"
	-- tronco base al que se atan las estacas; las puntas miran hacia fuera del campamento (+Z local:
	-- el CFrame del elemento tiene -Z hacia el centro)
	cilindroEntre(g, "TroncoBaseEstacas", (cf * CF(-2.8, 0.35, 0)).Position, (cf * CF(2.8, 0.35, 0)).Position, 0.32, MAT.Madera, MADERA_CAMPO[2])
	for i = 0, 6 do
		local x = -2.4 + i * 0.8
		local alto = rng:NextNumber(2.0, 2.7)
		local base = (cf * CF(x, -0.3, -0.6)).Position
		local punta = (cf * CF(x + rng:NextNumber(-0.15, 0.15), alto, 1.3)).Position
		estacaAfilada(g, base, punta, rng:NextNumber(0.1, 0.13), MADERA_CAMPO[rng:NextInteger(1, 3)])
		local nudo = base:Lerp(punta, 0.28)
		bola(g, "AtaduraEstaca", 0.26, nudo, MAT.Cuero, rgb(112, 92, 62))
	end
	g.Parent = f
end

local function estacaTrofeo(f: Instance, cf: CFrame, rng: Random)
	local g = Instance.new("Model")
	g.Name = "EstacaTrofeo"
	local alto = rng:NextNumber(3.4, 3.9)
	estacaAfilada(g, (cf * CF(0, -0.4, 0)).Position, (cf * CF(0.05, alto, 0)).Position, 0.15, MADERA_CAMPO[rng:NextInteger(1, 3)])
	craneo(g, cf * CF(0, alto * 0.72, -0.18) * ANG(rad(-10), 0, 0), 1)
	-- taparrabos atado como bandera, ondeando
	local colPiel = PIELES[rng:NextInteger(1, #PIELES)]
	local cfBandera = cf * CF(0.1, alto * 0.55, 0.05) * ANG(0, rad(70), rad(-6))
	piezaTaparrabos(function(n, tam, c, mat, col, extra)
		return bloque(g, n, tam, cfBandera * c, mat, col, extra)
	end, function(n, tam, c, mat, col, extra)
		return cuna(g, n, tam, cfBandera * c, mat, col, extra)
	end, CF(0.32, 0, 0), 0.55, 0.75, colPiel, PIELES[((rng:NextInteger(1, 6)) % #PIELES) + 1], "TaparrabosBandera")
	bloque(g, "AtaduraBandera", V3(0.36, 0.12, 0.36), cf * CF(0.03, alto * 0.55, 0), MAT.Cuero, rgb(112, 92, 62))
	g.Parent = f
end

local function pilaEstacas(f: Instance, cf: CFrame, rng: Random)
	local g = Instance.new("Model")
	g.Name = "PilaEstacas"
	for i = 0, 6 do
		local capa = if i < 4 then 0 else 1
		local x = -1.2 + (i % 4) * 0.42 + capa * 0.2
		local giro = rng:NextNumber(-0.25, 0.25)
		local y = 0.14 + capa * 0.24
		local a = (cf * CF(x, y, -1.4) * ANG(0, giro, 0)).Position
		local b = (cf * CF(x + sin(giro) * 2.8, y, 1.4)).Position
		estacaAfilada(g, a, b, 0.13, MADERA_CAMPO[rng:NextInteger(1, 3)])
	end
	-- tocon con hacha de piedra clavada y virutas
	cilindroEntre(g, "ToconTallar", (cf * CF(1.6, 0, -0.4)).Position, (cf * CF(1.6, 0.7, -0.4)).Position, 0.45, MAT.Madera, MADERA_CAMPO[3])
	segmento(g, "MangoHachaPiedra", (cf * CF(1.5, 0.7, -0.4)).Position, (cf * CF(1.15, 1.45, -0.55)).Position, 0.1, 0.1, MAT.Madera, MADERA_CAMPO[1])
	bloque(g, "FiloHachaPiedra", V3(0.12, 0.34, 0.5), cf * CF(1.55, 0.78, -0.4) * ANG(0, 0, rad(-25)), MAT.Pizarra, rgb(96, 92, 98))
	for _ = 1, 6 do
		bloque(g, "Viruta", V3(0.18, 0.04, 0.1), cf * CF(rng:NextNumber(0.9, 2.3), 0.03, rng:NextNumber(-1.1, 0.3)) * ANG(0, rng:NextNumber(0, PI), 0), MAT.Madera, rgb(176, 140, 96))
	end
	g.Parent = f
end

type Elemento = {
	nombre: string,
	crear: (f: Instance, cf: CFrame, rng: Random) -> (),
	radio: number,
	angulo: number, -- respecto a la puerta
	caja: Vector3, -- espacio que necesita (para comprobar que no choca)
}

-- Crea (o rehace) zona.EstacasYTaparrabos. `centro` = centro del campamento (y del suelo),
-- `anguloPuerta` = atan2(z, x) de la puerta en el circulo del campamento. Devuelve la carpeta y cuantos
-- elementos se colocaron (se salta los que no caben).
function ModelosCriaturas.decorarCampamentoGoblin(zona: Instance, centro: Vector3, anguloPuerta: number, semilla: number?): (Model, number)
	local anterior = zona:FindFirstChild("EstacasYTaparrabos")
	if anterior then
		anterior:Destroy()
	end
	local rng = nuevoAzar(semilla)
	local f = Instance.new("Model")
	f.Name = "EstacasYTaparrabos"
	f:SetAttribute("ModeloVersion", ModelosCriaturas.VERSION)
	f.Parent = zona

	local elementos: { Elemento } = {
		{ nombre = "Tendedero", crear = tendederoTaparrabos, radio = 10.5, angulo = PI, caja = V3(6.2, 3.6, 1.6) },
		{ nombre = "Estacas", crear = estacasDefensivas, radio = 14, angulo = PI / 2, caja = V3(6, 2.6, 2.6) },
		{ nombre = "Estacas", crear = estacasDefensivas, radio = 14, angulo = -PI / 2, caja = V3(6, 2.6, 2.6) },
		{ nombre = "Trofeo", crear = estacaTrofeo, radio = 16, angulo = 0.95, caja = V3(1.4, 3.8, 1.4) },
		{ nombre = "Trofeo", crear = estacaTrofeo, radio = 16, angulo = -0.95, caja = V3(1.4, 3.8, 1.4) },
		{ nombre = "Trofeo", crear = estacaTrofeo, radio = 15, angulo = PI + 0.7, caja = V3(1.4, 3.8, 1.4) },
		{ nombre = "Pila", crear = pilaEstacas, radio = 12.5, angulo = PI - 0.6, caja = V3(4.4, 1.6, 3.4) },
	}

	local colocados = 0
	for _, el in ipairs(elementos) do
		local hecho = false
		for _, dA in ipairs({ 0, 0.14, -0.14, 0.28, -0.28, 0.42, -0.42 }) do
			for _, dR in ipairs({ 0, 1.5, -1.5 }) do
				local a = anguloPuerta + el.angulo + dA
				local r = el.radio + dR
				local x, z = centro.X + cos(a) * r, centro.Z + sin(a) * r
				local y = alturaTerreno(x, z, centro.Y)
				local pos = V3(x, y, z)
				local cf = CFrame.lookAt(pos, V3(centro.X, y, centro.Z)) -- -Z local hacia el centro
				if haySitio(cf * CF(0, el.caja.Y / 2 + 0.15, 0), el.caja, { f }, y) then
					el.crear(f, cf, rng)
					colocados += 1
					hecho = true
					break
				end
			end
			if hecho then
				break
			end
		end
	end
	return f, colocados
end

return ModelosCriaturas
