--!strict
--[[
ModelosCriaturas (ModuleScript de ServerStorage.HerramientasMapa) - 2026-11-28

Modelos de las criaturas y de su entorno, construidos por codigo (sin AnimationIds). (2026-12-23) Todos van
tallados en bloques (ver TALLA DE BLOQUES), en la linea de golems, esqueletos, NPC y La Parca con su cortejo.
  * lobo(padre, cfSuelo)      ZonaBosque   - (v5) lobo gris: hombros anchos, cintura recogida, quijada articulada, orejas
                                             y cola con vuelo y patas de tres tramos.
  * goblin(padre, cfSuelo)    ZonaGoblins  - (v5) goblin cabezon y encorvado: correa, hombrera, taparrabos y garrote.
  * bandido(padre, cfSuelo)   EnemigosMision (v5) salteador encapuchado: panuelo, jubon de cuero, media capa y sable.
  * trol / guardian / espiritu / duendeEspora  - minas de hierro y amatista y Mushroom Forest (rig por datos).
  * arana(padre, cfSuelo)     ZonaTela     - (v4) cefalotorax y abdomen de bloque con reloj de arena rojo, 8 ojos,
                                             queliceros con veneno, palpos y 8 patas de tres tramos articuladas.
  * nodoTela(padre, nombre, cfSuelo)       - nodo de Tela: telarana orbital (radios + espiral) tensada en un
                                             marco de ramas, capullo de seda colgante con vueltas, saco de
                                             huevos, seda en el suelo y restos de presas.
  * decorarCampamentoGoblin(zona, centro, anguloPuerta)
                                           - ESTACAS y TAPARRABOS del campamento: tendedero de taparrabos,
                                             estacas afiladas defensivas, estacas trofeo con craneo y
                                             taparrabos-bandera y una pila de estacas.

`cfSuelo` es el punto del suelo bajo el centro de la criatura con su orientacion: -Z = frente.

Contrato con IAEnemigos / AnimadorEnemigos / SistemaCombate / SistemaEconomia (no cambiar nombres):
  * Todos menos la Arana: rig por datos (RolIA, PadreIA, SoldarA, PivoteIA) y RigArticulado = true.
  * Arana:  Torax (cuerpo), 8 x Femur y 8 x Tibia (rig por nombre); Metatarso/Tobillo/Anillo con
            UnidoA = "Tibia" y Rodilla con UnidoA = "Femur". Ojos "Ojo" delante (-Z).
  * Todos: HumanoidRootPart (PrimaryPart, invisible, colisiona), Humanoid y BillboardGui "BarraVida"
            (Fondo > Nombre, BarraFondo > Relleno, TextoVida) como el constructor original; la vida real
            la fija ConfigEnemigos al registrarlos. Atributos TipoEnemigo y ModeloVersion (los nodos de tela siguen en la 2).
  * NodoTela: las piezas que se ocultan al recolectar llevan "Tela" o "Capullo" en el nombre; la
            primera (NucleoTelarana, invisible) es la PrimaryPart y recibe el ProximityPrompt. No hay
            sub-Models con TipoRecurso (SistemaEconomia los registraria como nodos aparte).
Todo queda anclado y soldado al HumanoidRootPart (IAEnemigos lo desancla y monta los Motor6D en Play).
]]

local Workspace = game:GetService("Workspace")

local ModelosCriaturas = {}
ModelosCriaturas.VERSION = 2
ModelosCriaturas.VERSIONES = {
	Lobo = 5, Goblin = 5, Bandido = 5, TrolCaverna = 4, GuardianAmatista = 4, EspirituAmatista = 4, DuendeEspora = 5, DuendeRey = 1, Arana = 4,
} :: { [string]: number }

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
	Glass = Enum.Material.Glass,
	Rock = Enum.Material.Rock,
	Ice = Enum.Material.Ice,
	Slate = Enum.Material.Slate,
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
	m:SetAttribute("ModeloVersion", ModelosCriaturas.VERSIONES[tipo] or ModelosCriaturas.VERSION)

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

-- ============================================================================
-- (2026-12-23, v3) RIG POR DATOS: articulaciones invisibles (IAEnemigos.planPorDatos) con las piezas visibles soldadas
-- ============================================================================
-- Mismo sistema que ModeloEsqueleto: elipsoides y cilindros ovalados en vez de cajas, rodillas, codos y munecas, y telas
-- y orejas con vuelo. Todo en coordenadas locales del suelo (y = 0 suelo, -Z frente, +X su derecha). AnimadorEnemigos usa
-- las poses "<Tipo>Art" cuando el modelo lleva RigArticulado = true.
type Rig = {
	c: Constructor,
	vestir: (p: BasePart, junta: string) -> BasePart,
	junta: (nombre: string, rol: string, padre: string?, pivote: Vector3, lado: number?, indice: number?, arma: boolean?) -> (),
	oval: (junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3) -> BasePart,
	tubo: (junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3) -> BasePart,
	caja: (junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3) -> BasePart,
	cuna: (junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3) -> BasePart,
	bola: (junta: string, d: number, pos: Vector3, mat: Enum.Material, col: Color3) -> BasePart,
	vara: (junta: string, a: Vector3, b: Vector3, grosor: number, mat: Enum.Material, col: Color3) -> BasePart,
	miembro: (junta: string, a: Vector3, b: Vector3, ga: number, gb: number, mat: Enum.Material, col: Color3) -> (),
	pano: (junta: string, cf: CFrame, ancho: number, alto: number, dientes: number, mat: Enum.Material, col: Color3) -> (),
}

local function crearRig(nombre: string, visible: string, cfSuelo: CFrame, hrpTam: Vector3, vida: number, offsetVida: number): Rig
	local c = constructorCriatura(nombre, visible, nombre, cfSuelo, hrpTam, hrpTam.Y / 2, vida, offsetVida)
	c.modelo:SetAttribute("GiroFrontal", 0)
	c.modelo:SetAttribute("RigArticulado", true)

	local function vestir(p: BasePart, junta: string): BasePart
		p.Name = "Visual" -- nunca el nombre de una articulacion
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = p.Size.X * p.Size.Y * p.Size.Z > 0.05
		p:SetAttribute("SoldarA", junta)
		return p
	end
	local function malla(p: BasePart, tipo: Enum.MeshType)
		local m = Instance.new("SpecialMesh")
		m.MeshType = tipo
		m.Parent = p
	end
	local r = { c = c, vestir = vestir } :: any
	function r.junta(n: string, rol: string, padre: string?, pivote: Vector3, lado: number?, indice: number?, arma: boolean?)
		local p = c.bloque(n, Vector3.one * 0.2, CF(pivote), MAT.Liso, rgb(120, 120, 120), { Transparency = 1, CanTouch = false, CanQuery = false, CastShadow = false, Massless = true })
		p:SetAttribute("RolIA", rol)
		p:SetAttribute("PadreIA", padre)
		p:SetAttribute("LadoIA", lado or (if pivote.X < 0 then -1 else 1))
		p:SetAttribute("IndiceIA", indice)
		p:SetAttribute("ConArma", arma == true)
		local at = Instance.new("Attachment")
		at.Name = "PivoteIA"
		at.Parent = p
	end
	function r.oval(junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3): BasePart
		local p = c.bloque("Visual", tam, cf, mat, col)
		malla(p, Enum.MeshType.Sphere)
		return vestir(p, junta)
	end
	-- cilindro ovalado con el eje vertical
	function r.tubo(junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3): BasePart
		local p = c.bloque("Visual", V3(tam.Y, tam.X, tam.Z), cf * ANG(0, 0, PI / 2), mat, col)
		malla(p, Enum.MeshType.Cylinder)
		return vestir(p, junta)
	end
	function r.caja(junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3): BasePart
		return vestir(c.bloque("Visual", tam, cf, mat, col), junta)
	end
	function r.cuna(junta: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3): BasePart
		return vestir(c.cuna("Visual", tam, cf, mat, col), junta)
	end
	function r.bola(junta: string, d: number, pos: Vector3, mat: Enum.Material, col: Color3): BasePart
		return vestir(c.bola("Visual", d, pos, mat, col), junta)
	end
	function r.vara(junta: string, a: Vector3, b: Vector3, grosor: number, mat: Enum.Material, col: Color3): BasePart
		return vestir(c.cil("Visual", a, b, grosor / 2, mat, col), junta)
	end
	-- Miembro musculado: huso mas gordo cerca de `a` + cilindro que llega hasta `b`
	function r.miembro(junta: string, a: Vector3, b: Vector3, ga: number, gb: number, mat: Enum.Material, col: Color3)
		r.vara(junta, a, b, gb, mat, col)
		local largo = (b - a).Magnitude
		local arriba = if math.abs((b - a).Unit.Y) > 0.95 then Vector3.zAxis else Vector3.yAxis
		local cf = CFrame.lookAt(a:Lerp(b, 0.4), b, arriba)
		r.oval(junta, V3(ga, ga, largo * 1.02), cf, mat, col)
	end
	-- Pano rematado en jirones; `cf` = centro del borde de arriba
	function r.pano(junta: string, cf: CFrame, ancho: number, alto: number, dientes: number, mat: Enum.Material, col: Color3)
		r.caja(junta, V3(ancho, alto, 0.07), cf * CF(0, -alto / 2, 0), mat, col)
		local a = ancho / dientes
		for i = 1, dientes do
			local h = 0.16 + 0.12 * ((i * 7) % 3)
			r.cuna(junta, V3(0.07, h, a), cf * CF(-ancho / 2 + a * (i - 0.5), -alto + 0.01 - h / 2, 0) * ANG(0, if i % 2 == 0 then -PI / 2 else PI / 2, 0) * ANG(PI, 0, 0), mat, col)
		end
	end
	return r :: Rig
end

-- Estela del arma (la enciende AnimadorEnemigos durante el golpe)
local function estela(r: Rig, junta: string, a: Vector3, b: Vector3, clara: Color3, oscura: Color3)
	local parte = r.c.modelo:FindFirstChild(junta) :: BasePart
	local at0, at1 = Instance.new("Attachment"), Instance.new("Attachment")
	at0.Name, at1.Name = "EstelaA", "EstelaB"
	at0.Parent, at1.Parent = parte, parte
	at0.WorldPosition, at1.WorldPosition = r.c.base * a, r.c.base * b
	local tr = Instance.new("Trail")
	tr.Name = "EstelaIA"
	tr.Attachment0, tr.Attachment1 = at0, at1
	tr.Color = ColorSequence.new(clara, oscura)
	tr.LightEmission = 0.35
	tr.LightInfluence = 0.4
	tr.Lifetime = 0.16
	tr.MinLength = 0.05
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	tr.Enabled = false
	tr.Parent = parte
end

-- Al terminar: la vista previa de Edit queda soldada al HRP (IAEnemigos cambia las uniones por Motor6D en Play)
local function acabar(r: Rig, padre: Instance): Model
	r.c.modelo.Parent = padre
	return r.c.modelo
end

-- Lado (-1 izquierda, 1 derecha) y sufijo de sus articulaciones
local LADOS = { { -1, "Izq" }, { 1, "Der" } } :: { { any } }

-- ============================================================================
-- (2026-12-23, v5) TALLA DE BLOQUES: la misma linea que golems, esqueletos, NPC y La Parca con su cortejo
-- ============================================================================
-- Volumenes de caja con cantos en chaflan, ropa y correas como laminas superpuestas y ojos planos. Pocas piezas por zona:
-- una masa grande, una segunda en otro tono y un remate. Nada de esferas ni mallas.

-- CFrame de un tramo de brazo, pierna, cuello...: +Y hacia `a`, frente hacia -Z
local function cfTramo(a: Vector3, b: Vector3): CFrame
	local arriba = (a - b).Unit
	local derecha = V3(0, 0, -1):Cross(arriba)
	if derecha.Magnitude < 0.1 then
		derecha = Vector3.xAxis
	end
	derecha = derecha.Unit
	return CFrame.fromMatrix((a + b) / 2, derecha, arriba, derecha:Cross(arriba))
end
-- Caja de `a` a `b`
local function viga(r: Rig, junta: string, a: Vector3, b: Vector3, ancho: number, fondo: number, mat: Enum.Material, col: Color3): BasePart
	return r.caja(junta, V3(ancho, (a - b).Magnitude, fondo), cfTramo(a, b), mat, col)
end
-- Brazal, vendaje, remango...: banda que abraza el tramo a..b entre las fracciones t0 y t1
local function banda(r: Rig, junta: string, a: Vector3, b: Vector3, t0: number, t1: number, ancho: number, fondo: number, mat: Enum.Material, col: Color3): BasePart
	return viga(r, junta, a:Lerp(b, t0), a:Lerp(b, t1), ancho, fondo, mat, col)
end
-- CFrame en `pos` con su +Y hacia `dir`
local function haciaArriba(pos: Vector3, dir: Vector3): CFrame
	local d = dir.Unit
	return CFrame.lookAt(pos, pos + d, if math.abs(d.Y) > 0.98 then Vector3.zAxis else Vector3.yAxis) * ANG(-PI / 2, 0, 0)
end
-- Triangulo isosceles de cara a -Z con la punta hacia +Y; `cf` = su centro
local function triangulo(r: Rig, junta: string, cf: CFrame, ancho: number, alto: number, grosor: number, mat: Enum.Material, col: Color3): { BasePart }
	local salida = {}
	for _, s in ipairs({ -1, 1 }) do
		table.insert(salida, r.cuna(junta, V3(grosor, alto, ancho / 2), cf * CF(s * ancho / 4, 0, 0) * ANG(0, -s * PI / 2, 0), mat, col))
	end
	return salida
end
-- Tejadillo: caja de `base` (X, Z) que se cierra en chaflan hasta `cima` (X, Z). `cf` = centro de la base, +Y hacia la cima
local function tejado(r: Rig, junta: string, cf: CFrame, base: Vector2, cima: Vector2, alto: number, mat: Enum.Material, col: Color3)
	local dx, dz = (base.X - cima.X) / 2, (base.Y - cima.Y) / 2
	local c = cf * CF(0, alto / 2, 0)
	r.caja(junta, V3(cima.X, alto, cima.Y), c, mat, col)
	for _, s in ipairs({ -1, 1 }) do
		r.cuna(junta, V3(cima.X, alto, dz), c * CF(0, 0, s * (cima.Y + dz) / 2) * ANG(0, if s < 0 then 0 else PI, 0), mat, col)
		r.cuna(junta, V3(cima.Y, alto, dx), c * CF(s * (cima.X + dx) / 2, 0, 0) * ANG(0, -s * PI / 2, 0), mat, col)
		for _, q in ipairs({ -1, 1 }) do
			-- la punta de CornerWedgePart mira a (+X, -Z): se gira hacia el centro
			local giro = if s < 0 then (if q > 0 then 0 else -PI / 2) else (if q > 0 then PI / 2 else PI)
			local cruzada = math.abs(math.abs(giro) - PI / 2) < 0.1
			local tam = if cruzada then V3(dz, alto, dx) else V3(dx, alto, dz)
			local p = prepararParte(Instance.new("CornerWedgePart"), r.c.modelo, "Visual", tam, r.c.base * c * CF(s * (cima.X + dx) / 2, 0, q * (cima.Y + dz) / 2) * ANG(0, giro, 0), mat, col)
			soldar(r.c.raiz, p)
			r.vestir(p, junta)
		end
	end
end
-- Mano de bloques: palma, dedos cerrados hacia delante y pulgar. `m` = muneca, `t` = escala
local function mano(r: Rig, junta: string, m: Vector3, s: number, t: number, col: Color3, colDedos: Color3)
	r.caja(junta, V3(0.6, 0.5, 0.58) * t, CF(m + V3(0, -0.2, 0) * t), MAT.Liso, col)
	r.caja(junta, V3(0.58, 0.32, 0.5) * t, CF(m + V3(0, -0.52, -0.1) * t), MAT.Liso, colDedos)
	r.caja(junta, V3(0.18, 0.38, 0.22) * t, CF(m + V3(-s * 0.34, -0.3, -0.22) * t) * ANG(rad(-14), 0, 0), MAT.Liso, colDedos)
end
-- Pie de bloque a ras de suelo con tres dedos. `t` = tobillo
local function pie(r: Rig, junta: string, t: Vector3, tam: Vector3, mat: Enum.Material, col: Color3, colDedos: Color3)
	r.caja(junta, tam, CF(t.X, tam.Y / 2, t.Z - tam.Z * 0.2), mat, col)
	for i = -1, 1 do
		r.caja(junta, V3(tam.X * 0.28, tam.Y * 0.62, tam.Z * 0.24), CF(t.X + i * tam.X * 0.34, tam.Y * 0.31, t.Z - tam.Z * 0.76), MAT.Liso, colDedos)
	end
end

-- Cabeza de goblinoide: bloque ancho con chaflan arriba, ceja en visera, ojos planos, narizota y mandibula con colmillos.
-- `c` = centro del craneo y `t` = su tamano; la mandibula va en `juntaBoca`.
type Rasgos = { piel: Color3, oscura: Color3, clara: Color3, ojos: Color3, colmillo: number, oreja: number, ceja: number?, juntaBoca: string?, sinCima: boolean? }
local function cabezaDuende(r: Rig, c: Vector3, t: Vector3, f: Rasgos)
	local L = MAT.Liso
	local W, H, D = t.X, t.Y, t.Z
	local boca = f.juntaBoca or "Cabeza"
	local function en(x: number, y: number, z: number): CFrame
		return CF(c + V3(x * W, y * H, z * D))
	end
	r.caja("Cabeza", V3(W, H * 0.62, D), en(0, 0.02, 0), L, f.piel)
	if not f.sinCima then
		tejado(r, "Cabeza", en(0, 0.33, 0), Vector2.new(W, D), Vector2.new(W * 0.66, D * 0.62), H * 0.2, L, f.piel)
	end
	r.caja("Cabeza", V3(W * 0.6, H * 0.1, D * 0.08), en(0, -0.26, -0.47), L, rgb(46, 22, 24)) -- boca
	r.caja(boca, V3(W * 0.82, H * 0.24, D * 0.92), en(0, -0.4, -0.07), L, f.piel)
	r.caja(boca, V3(W * 0.46, H * 0.14, D * 0.1), en(0, -0.43, -0.55), L, f.oscura) -- menton
	r.caja("Cabeza", V3(W * 0.2, H * 0.3, D * 0.22), en(0, -0.03, -0.58), L, f.oscura) -- nariz
	r.caja("Cabeza", V3(W * 0.28, H * 0.15, D * 0.3), en(0, -0.14, -0.62), L, f.oscura)
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		r.caja("Cabeza", V3(W * 0.46, H * 0.13, D * 0.18), en(s * 0.23, 0.2, -0.5) * ANG(0, 0, s * rad(f.ceja or 14)), L, f.oscura)
		r.caja("Cabeza", V3(W * 0.24, H * 0.15, D * 0.06), en(s * 0.26, 0.07, -0.5), MAT.Neon, f.ojos)
		r.caja("Cabeza", V3(W * 0.07, H * 0.15, D * 0.06), en(s * 0.23, 0.07, -0.515), L, rgb(24, 14, 12))
		local k = f.colmillo
		r.cuna(boca, V3(W * 0.1 * k, H * 0.2 * k, D * 0.09 * k), en(s * 0.24, -0.3 + 0.08 * k, -0.54), L, rgb(232, 224, 202))
		-- oreja en punta: dos cunas finas, la de dentro mas clara
		local o = c + V3(s * W * 0.48, H * 0.06, D * 0.05)
		r.junta("Oreja" .. N, "Oreja", "Cabeza", o, s)
		local largo = W * f.oreja
		local cf = CF(o + V3(s * largo * 0.46, H * 0.12, D * 0.08)) * ANG(0, s * rad(-14), s * rad(14)) * ANG(0, s * PI / 2, 0)
		r.cuna("Oreja" .. N, V3(W * 0.1, H * 0.42, largo), cf * ANG(0, PI, 0), L, f.piel)
		r.cuna("Oreja" .. N, V3(W * 0.05, H * 0.26, largo * 0.7), cf * CF(s * W * 0.04, -H * 0.04, largo * -0.06) * ANG(0, PI, 0), L, f.clara)
	end
end

-- ============================================================================
-- LOBO (ZonaBosque) - lobo gris de bloques: hombros anchos, lomo oscuro y crin en cunas
-- ============================================================================
-- Juntas: Pecho (Cuerpo) -> Grupa (flexion del lomo), Cabeza -> Quijada (Hocico) y Oreja x2; Grupa -> Cola 1..3; Pata x4 ->
-- Cana -> Zarpa.
function ModelosCriaturas.lobo(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local r = crearRig("Lobo", "Lobo", cfSuelo, V3(1.9, 3.1, 4.6), 580, 3.1)
	local pelo = variar(rng, rgb(120, 116, 116), 9)
	local lomo, medio = oscurecer(pelo, 0.56), oscurecer(pelo, 0.8)
	local claro = variar(rng, rgb(190, 184, 174), 6)
	local negro, marfil = rgb(26, 24, 26), rgb(238, 230, 208)
	local P = MAT.Pelo

	r.junta("Pecho", "Cuerpo", nil, V3(0, 2.3, -0.2))
	r.junta("Grupa", "Grupa", "Pecho", V3(0, 2.4, 0.4))
	r.junta("Cabeza", "Cabeza", "Pecho", V3(0, 2.75, -1.25))
	r.junta("Quijada", "Hocico", "Cabeza", V3(0, 2.98, -2.4))

	-- Tronco: pecho ancho, cintura recogida y grupa; lomo oscuro encima y vientre claro debajo
	r.caja("Pecho", V3(1.5, 1.5, 1.7), CF(0, 2.32, -0.75) * ANG(rad(6), 0, 0), P, pelo)
	r.caja("Pecho", V3(1.08, 1.1, 1.0), CF(0, 2.42, 0.4), P, pelo)
	r.caja("Grupa", V3(1.24, 1.24, 1.25), CF(0, 2.42, 1.2) * ANG(rad(-6), 0, 0), P, pelo)
	r.caja("Pecho", V3(1.02, 0.3, 1.5), CF(0, 1.56, -0.7) * ANG(rad(8), 0, 0), P, claro)
	r.caja("Pecho", V3(1.06, 0.8, 0.3), CF(0, 2.2, -1.6) * ANG(rad(-14), 0, 0), P, claro) -- pechera
	r.caja("Grupa", V3(0.9, 0.24, 1.3), CF(0, 3.02, 1.05) * ANG(rad(-6), 0, 0), P, lomo)
	r.caja("Pecho", V3(1.1, 0.26, 1.7), CF(0, 3.06, -0.4) * ANG(rad(3), 0, 0), P, lomo)
	for i = 0, 2 do -- crin en tres capas sobre los hombros
		r.caja("Pecho", V3(0.86 - i * 0.14, 0.3, 0.8), CF(0, 3.3 - i * 0.08, -1.12 + i * 0.52) * ANG(rad(16), 0, 0), P, if i % 2 == 0 then lomo else medio)
	end

	-- Cuello, craneo y hocico
	viga(r, "Cabeza", V3(0, 3.3, -1.95), V3(0, 2.45, -1.0), 1.04, 1.1, P, medio)
	r.caja("Cabeza", V3(1.1, 0.86, 0.9), CF(0, 3.34, -2.12), P, pelo)
	r.caja("Cabeza", V3(0.8, 0.18, 0.86), CF(0, 3.82, -2.06), P, lomo)
	r.caja("Cabeza", V3(0.56, 0.44, 0.92), CF(0, 3.2, -2.92) * ANG(rad(-3), 0, 0), P, medio)
	r.caja("Cabeza", V3(0.34, 0.1, 0.9), CF(0, 3.46, -2.86) * ANG(rad(-3), 0, 0), P, lomo)
	r.caja("Cabeza", V3(0.32, 0.22, 0.14), CF(0, 3.34, -3.4), MAT.Liso, negro)
	r.caja("Quijada", V3(0.46, 0.2, 0.84), CF(0, 2.88, -2.8) * ANG(rad(4), 0, 0), P, claro)
	for _, lado in ipairs(LADOS) do
		local s, L = lado[1] :: number, lado[2] :: string
		r.caja("Cabeza", V3(0.28, 0.14, 0.06), CF(s * 0.32, 3.42, -2.58) * ANG(0, 0, s * rad(14)), MAT.Neon, rgb(255, 190, 52))
		r.caja("Cabeza", V3(0.46, 0.13, 0.2), CF(s * 0.3, 3.56, -2.56) * ANG(0, 0, s * rad(18)), P, lomo)
		r.cuna("Cabeza", V3(0.1, 0.26, 0.12), CF(s * 0.2, 2.9, -3.24) * ANG(PI, 0, 0), MAT.Liso, marfil)
		r.cuna("Quijada", V3(0.09, 0.2, 0.1), CF(s * 0.16, 3.06, -3.1), MAT.Liso, marfil)
		r.cuna("Cabeza", V3(0.24, 0.78, 0.5), CF(s * 0.56, 3.06, -1.84) * ANG(rad(-70), 0, s * rad(-10)), P, claro) -- carrillera
		local oreja = "Oreja" .. L
		r.junta(oreja, "Oreja", "Cabeza", V3(s * 0.36, 3.72, -1.94), s)
		triangulo(r, oreja, CF(s * 0.38, 4.06, -1.92) * ANG(rad(-6), s * rad(-14), s * rad(-8)), 0.42, 0.66, 0.18, P, lomo)
		triangulo(r, oreja, CF(s * 0.375, 4.0, -2.02) * ANG(rad(-6), s * rad(-14), s * rad(-8)), 0.24, 0.42, 0.06, MAT.Liso, rgb(150, 104, 100))
	end

	-- Cola en tres tramos
	local cola = { V3(0, 2.62, 1.75), V3(0, 2.36, 2.42), V3(0, 1.9, 3.0), V3(0, 1.3, 3.42) }
	for i = 1, 3 do
		r.junta("Cola" .. i, "Cola", if i == 1 then "Grupa" else "Cola" .. (i - 1), cola[i], 1, i)
		local g = if i == 3 then 0.36 else 0.36 + i * 0.09
		viga(r, "Cola" .. i, cola[i]:Lerp(cola[i + 1], -0.08), cola[i + 1], g, g, P, if i == 3 then lomo else pelo)
	end

	-- Patas de tres tramos
	for _, lado in ipairs(LADOS) do
		local s, L = lado[1] :: number, lado[2] :: string
		local h, c, m = V3(s * 0.62, 2.2, -1.0), V3(s * 0.64, 1.28, -0.82), V3(s * 0.62, 0.36, -1.0)
		r.junta("PataD" .. L, "Pata", "Pecho", h, s, 1)
		r.junta("CanaD" .. L, "Cana", "PataD" .. L, c, s, 1)
		r.junta("ZarpaD" .. L, "Zarpa", "CanaD" .. L, m, s, 1)
		viga(r, "PataD" .. L, h + V3(0, 0.3, 0), c + V3(0, -0.12, 0), 0.52, 0.76, P, pelo)
		viga(r, "CanaD" .. L, c, m, 0.38, 0.42, P, medio)
		local H, K, J = V3(s * 0.56, 2.3, 1.25), V3(s * 0.6, 1.42, 0.98), V3(s * 0.58, 0.82, 1.62)
		r.junta("PataT" .. L, "Pata", "Grupa", H, s, 2)
		r.junta("CanaT" .. L, "Cana", "PataT" .. L, K, s, 2)
		r.junta("ZarpaT" .. L, "Zarpa", "CanaT" .. L, J, s, 2)
		viga(r, "PataT" .. L, H + V3(0, 0.36, 0.1), K + V3(0, -0.1, 0), 0.56, 0.96, P, pelo)
		viga(r, "CanaT" .. L, K, J + V3(0, -0.06, 0.04), 0.38, 0.42, P, medio)
		viga(r, "ZarpaT" .. L, J + V3(0, 0.08, 0), V3(J.X, 0.2, 1.5), 0.32, 0.34, P, medio)
		for _, z in ipairs({ { "ZarpaD" .. L, m.X, -1.12 }, { "ZarpaT" .. L, J.X, 1.36 } }) do
			local n, x, pz = z[1] :: string, z[2] :: number, z[3] :: number
			r.caja(n, V3(0.5, 0.32, 0.7), CF(x, 0.16, pz), P, lomo)
			for i = -1, 1 do
				r.caja(n, V3(0.09, 0.1, 0.16), CF(x + i * 0.15, 0.06, pz - 0.4), MAT.Liso, marfil)
			end
		end
	end
	return acabar(r, padre)
end

-- ============================================================================
-- GOBLIN (ZonaGoblins) - goblin cabezon y encorvado: taparrabos, correa, hombrera de cuero y garrote
-- ============================================================================
function ModelosCriaturas.goblin(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local r = crearRig("Goblin", "Goblin", cfSuelo, V3(1.7, 3.2, 1.2), 160, 2.7)
	local piel = variar(rng, rgb(104, 140, 72), 10)
	local oscura, clara = oscurecer(piel, 0.78), piel:Lerp(rgb(196, 160, 120), 0.45)
	local cuero, cueroOsc = rgb(104, 70, 44), rgb(64, 44, 32)
	local PELLEJOS = { rgb(142, 104, 70), rgb(120, 86, 56), rgb(156, 118, 78), rgb(104, 80, 56) }
	local pellejo = PELLEJOS[rng:NextInteger(1, #PELLEJOS)]
	local madera, hierro = rgb(92, 66, 44), rgb(150, 146, 148)
	local L, C = MAT.Liso, MAT.Cuero

	r.junta("Tronco", "Cuerpo", nil, V3(0, 1.5, 0.06))
	r.junta("Cabeza", "Cabeza", "Tronco", V3(0, 2.72, -0.22))

	-- Pecho y vientre encorvados, cinturon con hebilla, correa cruzada y taparrabos
	local pecho = CF(0, 2.34, 0.02) * ANG(rad(-14), 0, 0)
	r.caja("Tronco", V3(1.42, 0.92, 0.92), pecho, L, piel)
	r.caja("Tronco", V3(1.14, 0.56, 0.8), CF(0, 1.72, 0.08) * ANG(rad(-5), 0, 0), L, oscura)
	r.caja("Tronco", V3(1.26, 0.26, 0.94), CF(0, 1.46, 0.06), C, cueroOsc)
	r.caja("Tronco", V3(0.28, 0.24, 0.06), CF(0, 1.46, -0.43), MAT.Metal, rgb(176, 146, 82))
	r.caja("Tronco", V3(0.22, 1.24, 0.98), pecho * CF(0, -0.06, 0) * ANG(0, 0, rad(-44)), C, cuero)
	r.junta("FaldaD", "Falda", "Tronco", V3(0, 1.4, -0.38), 1, 1)
	r.junta("FaldaT", "Falda", "Tronco", V3(0, 1.4, 0.44), 1, 2)
	r.pano("FaldaD", CF(0, 1.36, -0.44) * ANG(rad(6), 0, 0), 0.66, 0.5, 3, MAT.Pelo, pellejo)
	r.pano("FaldaT", CF(0, 1.36, 0.54) * ANG(rad(-6), 0, 0), 0.86, 0.42, 3, MAT.Pelo, oscurecer(pellejo, 0.85))

	cabezaDuende(r, V3(0, 3.22, -0.42), V3(1.26, 1.1, 1.06), { piel = piel, oscura = oscura, clara = clara, ojos = rgb(238, 196, 44), colmillo = 1, oreja = 0.86 })

	-- BRAZOS largos con manos grandes; hombrera en la izquierda y garrote en la derecha
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, c, m = V3(s * 0.9, 2.56, 0.0), V3(s * 0.97, 1.92, 0.08), V3(s * 0.97, 1.3, -0.16)
		r.junta("Brazo" .. N, "Brazo", "Tronco", h, s, nil, s > 0)
		r.junta("Antebrazo" .. N, "Antebrazo", "Brazo" .. N, c, s, nil, s > 0)
		viga(r, "Brazo" .. N, h + V3(0, 0.16, 0), c + V3(0, -0.08, 0), 0.42, 0.46, L, piel)
		viga(r, "Antebrazo" .. N, c + V3(0, 0.06, 0), m, 0.4, 0.42, L, piel)
		banda(r, "Antebrazo" .. N, c, m, 0.42, 0.92, 0.48, 0.5, C, if s < 0 then cuero else cueroOsc)
		mano(r, "Antebrazo" .. N, m, s, 0.76, piel, oscura)
	end
	r.caja("BrazoIzq", V3(0.62, 0.22, 0.72), CF(-0.94, 2.78, 0) * ANG(0, 0, rad(18)), C, cuero)
	r.caja("BrazoIzq", V3(0.14, 0.34, 0.66), CF(-1.2, 2.56, 0) * ANG(0, 0, rad(8)), C, cueroOsc)
	r.junta("Garrote", "Muneca", "AntebrazoDer", V3(0.97, 1.1, -0.24), 1, nil, true)
	local g0, g1 = V3(0.97, 0.96, 0.24), V3(0.97, 1.22, -1.5)
	viga(r, "Garrote", g0, g1, 0.2, 0.2, MAT.Madera, madera)
	banda(r, "Garrote", g0, g1, 0.52, 0.82, 0.38, 0.38, MAT.Madera, oscurecer(madera, 0.9))
	banda(r, "Garrote", g0, g1, 0.8, 1.02, 0.5, 0.5, MAT.Madera, oscurecer(madera, 0.78))
	for i = 0, 3 do
		local d = V3(cos(i * PI / 2), sin(i * PI / 2), 0)
		r.cuna("Garrote", V3(0.14, 0.26, 0.16), haciaArriba(g0:Lerp(g1, 0.9) + d * 0.34, d), MAT.Metal, hierro)
	end
	estela(r, "Garrote", g0:Lerp(g1, 0.65), g1 + V3(0, 0.02, -0.2), rgb(236, 226, 196), rgb(150, 132, 96))

	-- PIERNAS cortas con vendas y pies grandes
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, k, t = V3(s * 0.34, 1.5, 0.08), V3(s * 0.44, 0.88, -0.1), V3(s * 0.44, 0.24, 0.1)
		r.junta("Muslo" .. N, "Pierna", nil, h, s)
		r.junta("Espinilla" .. N, "Espinilla", "Muslo" .. N, k, s)
		r.junta("Pie" .. N, "Pie", "Espinilla" .. N, t, s)
		viga(r, "Muslo" .. N, h, k + V3(0, -0.08, 0), 0.48, 0.5, L, piel)
		viga(r, "Espinilla" .. N, k + V3(0, 0.06, 0), t, 0.42, 0.42, L, piel)
		banda(r, "Espinilla" .. N, k, t, 0.35, 0.85, 0.48, 0.48, MAT.Pelo, rgb(150, 136, 108))
		pie(r, "Pie" .. N, t, V3(0.54, 0.28, 0.72), L, piel, oscura)
	end
	return acabar(r, padre)
end

-- ============================================================================
-- BANDIDO (EnemigosMision) - salteador encapuchado con jubon de cuero, media capa y sable
-- ============================================================================
function ModelosCriaturas.bandido(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local r = crearRig("Bandido", "Bandido", cfSuelo, V3(2, 4.9, 1.5), 260, 4.1)
	local TELAS = { rgb(116, 50, 42), rgb(62, 82, 66), rgb(74, 70, 96), rgb(122, 86, 46) }
	local tunica = TELAS[(math.abs(semilla or 1) % #TELAS) + 1]
	local tunicaOsc = oscurecer(tunica, 0.74)
	local cuero, cueroOsc = rgb(104, 68, 44), rgb(62, 42, 32)
	local capucha = rgb(52, 48, 58)
	local panuelo = if tunica == TELAS[1] then rgb(52, 58, 70) else rgb(140, 40, 36)
	local piel = variar(rng, rgb(198, 150, 114), 10)
	local calza, acero, laton = rgb(86, 78, 66), rgb(172, 178, 190), rgb(190, 156, 82)
	local F, C, L = MAT.Pelo, MAT.Cuero, MAT.Liso

	r.junta("Tronco", "Cuerpo", nil, V3(0, 2.8, 0))
	r.junta("Cabeza", "Cabeza", "Tronco", V3(0, 4.55, -0.02))

	-- Jubon de cuero sobre la camisa, cinturon y bandolera
	r.caja("Tronco", V3(1.76, 1.62, 0.98), CF(0, 3.78, 0.02), F, tunica)
	r.caja("Tronco", V3(1.5, 1.5, 1.06), CF(0, 3.74, 0.02), C, cuero)
	r.caja("Tronco", V3(0.08, 1.3, 0.04), CF(0, 3.78, -0.53), C, cueroOsc)
	r.caja("Tronco", V3(1.6, 0.3, 1.1), CF(0, 2.92, 0.02), C, cueroOsc)
	r.caja("Tronco", V3(0.36, 0.3, 0.08), CF(0, 2.92, -0.56), MAT.Metal, laton)
	r.caja("Tronco", V3(0.22, 1.9, 1.14), CF(0, 3.74, 0.02) * ANG(0, 0, rad(-40)), C, cueroOsc)
	r.caja("Tronco", V3(0.4, 0.42, 0.26), CF(-0.6, 2.68, -0.56), C, cueroOsc) -- bolsa
	r.caja("Tronco", V3(0.44, 0.16, 0.3), CF(-0.6, 2.86, -0.56), C, cuero)

	-- Faldones de la tunica
	r.junta("FaldaD", "Falda", "Tronco", V3(0, 2.74, -0.44), 1, 1)
	r.junta("FaldaT", "Falda", "Tronco", V3(0, 2.74, 0.44), 1, 2)
	r.pano("FaldaD", CF(-0.38, 2.82, -0.5) * ANG(rad(5), 0, 0), 0.7, 0.72, 3, F, tunicaOsc)
	r.pano("FaldaD", CF(0.38, 2.82, -0.49) * ANG(rad(5), 0, 0), 0.7, 0.66, 3, F, tunicaOsc)
	r.pano("FaldaT", CF(0, 2.82, 0.56) * ANG(rad(-5), 0, 0), 1.44, 0.72, 5, F, tunicaOsc)

	-- Media capa en tres tramos con esclavina
	r.caja("Tronco", V3(2.0, 0.34, 1.2), CF(0, 4.5, 0.06), F, capucha)
	r.caja("Tronco", V3(1.3, 0.26, 1.24), CF(0, 4.3, 0.04), F, oscurecer(capucha, 0.86))
	local y = 4.35
	for i = 1, 3 do
		r.junta("Capa" .. i, "Capa", if i == 1 then "Tronco" else "Capa" .. (i - 1), V3(0, y, 0.6), 1, i)
		local ancho = 1.4 + i * 0.12
		if i < 3 then
			r.caja("Capa" .. i, V3(ancho, 0.86, 0.08), CF(0, y - 0.4, 0.66), F, if i == 1 then capucha else oscurecer(capucha, 0.88))
		else
			r.pano("Capa" .. i, CF(0, y + 0.03, 0.66), ancho, 0.7, 5, F, oscurecer(capucha, 0.72))
		end
		y -= 0.8
	end

	-- CABEZA: cara con panuelo bajo la capucha
	r.caja("Cabeza", V3(1.06, 1.1, 1.06), CF(0, 5.16, -0.04), L, piel)
	r.caja("Cabeza", V3(1.12, 0.46, 1.12), CF(0, 4.86, -0.06), F, panuelo)
	r.caja("Cabeza", V3(0.18, 0.24, 0.18), CF(0, 5.12, -0.62), L, oscurecer(piel, 0.92))
	r.caja("Cabeza", V3(1.3, 1.22, 0.94), CF(0, 5.26, 0.18), F, capucha)
	r.caja("Cabeza", V3(1.3, 0.28, 0.56), CF(0, 5.74, -0.42), F, capucha)
	r.cuna("Cabeza", V3(1.3, 0.24, 1.5), CF(0, 5.99, 0.05), F, capucha)
	for _, s in ipairs({ -1, 1 }) do
		r.caja("Cabeza", V3(0.16, 1.1, 0.5), CF(s * 0.57, 5.2, -0.42), F, capucha)
		r.caja("Cabeza", V3(0.26, 0.17, 0.06), CF(s * 0.25, 5.26, -0.56), L, rgb(238, 232, 220))
		r.caja("Cabeza", V3(0.1, 0.17, 0.06), CF(s * 0.23, 5.26, -0.575), L, rgb(40, 26, 20))
		r.caja("Cabeza", V3(0.36, 0.09, 0.1), CF(s * 0.26, 5.42, -0.57) * ANG(0, 0, s * rad(14)), F, rgb(44, 32, 26))
	end
	r.junta("PuntaCapucha", "Colgante", "Cabeza", V3(0, 5.75, 0.55), 1)
	r.cuna("PuntaCapucha", V3(0.8, 0.72, 0.9), CF(0, 5.6, 1.05) * ANG(0, PI, 0), F, oscurecer(capucha, 0.86))

	-- BRAZOS: manga, brazal de cuero y mano
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, c, m = V3(s * 1.16, 4.3, 0.02), V3(s * 1.22, 3.46, 0.1), V3(s * 1.22, 2.66, -0.1)
		r.junta("Brazo" .. N, "Brazo", "Tronco", h, s, nil, s > 0)
		r.junta("Antebrazo" .. N, "Antebrazo", "Brazo" .. N, c, s, nil, s > 0)
		viga(r, "Brazo" .. N, h + V3(0, 0.2, 0), c + V3(0, -0.12, 0), 0.62, 0.7, F, tunica)
		viga(r, "Antebrazo" .. N, c + V3(0, 0.08, 0), m, 0.54, 0.58, F, tunicaOsc)
		banda(r, "Antebrazo" .. N, c, m, 0.4, 0.96, 0.62, 0.66, C, cuero)
		mano(r, "Antebrazo" .. N, m, s, 0.8, piel, oscurecer(piel, 0.92))
	end
	r.caja("BrazoDer", V3(0.84, 0.24, 0.92), CF(1.2, 4.6, 0.02) * ANG(0, 0, rad(-14)), C, cueroOsc) -- hombrera
	r.caja("BrazoDer", V3(0.16, 0.42, 0.84), CF(1.56, 4.36, 0.02) * ANG(0, 0, rad(-6)), C, cueroOsc)

	-- SABLE de hoja curva en cuatro tramos
	r.junta("Sable", "Muneca", "AntebrazoDer", V3(1.22, 2.4, -0.16), 1, nil, true)
	local puno = V3(1.22, 2.28, -0.18)
	r.caja("Sable", V3(0.16, 0.16, 0.7), CF(puno + V3(0, 0, 0.04)), C, cueroOsc)
	r.caja("Sable", V3(0.34, 0.44, 0.1), CF(puno + V3(0, 0, -0.36)), MAT.Metal, laton)
	local curva = { puno + V3(0, 0.02, -0.36), puno + V3(0, 0.0, -0.94), puno + V3(0, 0.08, -1.45), puno + V3(0, 0.26, -1.95), puno + V3(0, 0.52, -2.36) }
	for i = 1, 4 do
		local a, b = curva[i], curva[i + 1]
		local cf = CFrame.lookAt((a + b) / 2, b)
		local alto = if i == 3 then 0.29 else 0.24
		if i < 4 then
			r.caja("Sable", V3(0.07, alto, (b - a).Magnitude + 0.06), cf, MAT.Metal, acero)
		else
			r.cuna("Sable", V3(0.07, alto, (b - a).Magnitude), cf * ANG(0, 0, PI), MAT.Metal, acero)
		end
	end
	estela(r, "Sable", curva[2], curva[5], rgb(240, 244, 255), rgb(150, 164, 190))

	-- PIERNAS: calzas y botas altas
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, k, t = V3(s * 0.4, 2.76, 0.02), V3(s * 0.43, 1.5, -0.06), V3(s * 0.43, 0.34, 0.04)
		r.junta("Muslo" .. N, "Pierna", nil, h, s)
		r.junta("Espinilla" .. N, "Espinilla", "Muslo" .. N, k, s)
		r.junta("Pie" .. N, "Pie", "Espinilla" .. N, t, s)
		viga(r, "Muslo" .. N, h, k + V3(0, -0.1, 0), 0.72, 0.76, F, calza)
		viga(r, "Espinilla" .. N, k + V3(0, 0.08, 0), t, 0.66, 0.7, C, cueroOsc)
		banda(r, "Espinilla" .. N, k, t, 0.12, 0.34, 0.78, 0.82, C, cuero) -- vuelta de la bota
		r.caja("Pie" .. N, V3(0.74, 0.44, 1.06), CF(t.X, 0.24, -0.16), C, cueroOsc)
		r.caja("Pie" .. N, V3(0.78, 0.1, 1.12), CF(t.X, 0.05, -0.17), C, rgb(40, 30, 26))
	end
	return acabar(r, padre)
end

-- ============================================================================
-- (2026-12-23) TROL, GUARDIAN y ESPIRITU DE AMATISTA y DUENDES DE ESPORAS con el mismo rig por datos
-- ============================================================================
-- Cristal facetado como el del Golem de Cuarzo: prisma de ocho caras y punta piramidal. `cf` en la base, su +Y hacia la punta.
local CRISTAL = { Profunda = rgb(92, 42, 146), Media = rgb(134, 70, 198), Clara = rgb(178, 122, 236), Lila = rgb(226, 200, 255), Nucleo = rgb(204, 128, 255) }
local function cristal(r: Rig, junta: string, cf: CFrame, ancho: number, largo: number, col: Color3)
	local cuerpo = largo * 0.66
	local punta = largo - cuerpo
	r.caja(junta, V3(ancho, cuerpo, ancho), cf * CF(0, cuerpo / 2, 0), MAT.Liso, col)
	r.caja(junta, V3(ancho * 0.98, cuerpo * 0.94, ancho * 0.98), cf * CF(0, cuerpo * 0.47, 0) * ANG(0, PI / 4, 0), MAT.Liso, col:Lerp(CRISTAL.Lila, 0.28))
	for i = 0, 1 do
		local p = cf * CF(0, cuerpo + punta / 2, 0) * ANG(0, i * PI, 0)
		r.cuna(junta, V3(ancho, punta, ancho / 2), p * CF(0, 0, -ancho / 4), MAT.Liso, col:Lerp(CRISTAL.Lila, if i == 0 then 0.55 else 0.25))
	end
end
local function luzEn(p: BasePart, col: Color3, brillo: number, alcance: number)
	local l = Instance.new("PointLight")
	l.Name = "LuzAmatista"
	l.Color = col
	l.Brightness = brillo
	l.Range = alcance
	l.Shadows = false
	l.Parent = p
end
local function polvoMagico(padre: Instance, nombre: string, a: Color3, b: Color3, ritmo: number, tam: number, sube: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(a, b)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(1, 2)
	e.Speed = NumberRange.new(0.3, 1.1)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = V3(0, sube, 0)
	e.Drag = 1.5
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-90, 90)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.25, tam), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = padre
end
-- Llama morada (la misma textura que la de los ojos de La Parca). Sale hacia arriba desde `pos`
local function llamaMorada(r: Rig, junta: string, pos: Vector3, tam: number, ritmo: number, radio: number)
	local at = Instance.new("Attachment")
	at.Name = "FuegoMorado"
	at.Parent = r.c.modelo:FindFirstChild(junta) :: BasePart
	at.WorldPosition = r.c.base * pos
	local f = Instance.new("ParticleEmitter")
	f.Name = "LlamaMorada"
	f.Texture = "rbxasset://textures/particles/fire_main.dds"
	f.Color = ColorSequence.new(rgb(190, 112, 255), rgb(96, 24, 214))
	f.LightEmission = 0.85
	f.LightInfluence = 0
	f.Rate = ritmo
	f.Lifetime = NumberRange.new(0.4, 0.8)
	f.Speed = NumberRange.new(1.2, 2.6)
	f.EmissionDirection = Enum.NormalId.Top
	f.SpreadAngle = Vector2.new(radio, radio)
	f.Acceleration = V3(0, 3, 0)
	f.Rotation = NumberRange.new(-20, 20)
	f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam), NumberSequenceKeypoint.new(1, tam * 0.1) })
	f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	f.Parent = at
end
local function neon(p: BasePart, t: number?): BasePart
	p.CastShadow = false
	p.Transparency = t or 0
	return p
end
-- Runas a ras de suelo de los que flotan: losas de luz en corro, sin disco
local function auraSuelo(r: Rig, radio: number)
	r.junta("Aura", "Aura", nil, V3(0, 0.05, 0))
	for i = 0, 7 do
		local a = i * PI / 4
		local largo = i % 2 == 0
		local p = neon(r.caja("Aura", V3(if largo then radio * 0.5 else radio * 0.26, 0.05, 0.16), CF(cos(a) * radio, 0.08, sin(a) * radio) * ANG(0, PI / 2 - a, 0), MAT.Neon, if largo then CRISTAL.Clara else CRISTAL.Lila), 0.3)
		if i % 4 == 0 then
			local at = Instance.new("Attachment")
			at.Parent = p
			polvoMagico(at, "PolvoAura", CRISTAL.Lila, CRISTAL.Clara, 3, 0.26, 1.6)
		end
	end
end

-- ============================================================================
-- TROL DE LAS CAVERNAS (ZonaMinasHierro) - mole de bloques encorvada con lajas de roca en el lomo y maza con pinchos
-- ============================================================================
function ModelosCriaturas.trol(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local r = crearRig("TrolCaverna", "Trol de las Cavernas", cfSuelo, V3(4.6, 8.4, 3), 2000, 6)
	local piel = variar(rng, rgb(104, 118, 104), 6)
	local oscura, clara = oscurecer(piel, 0.78), piel:Lerp(rgb(188, 178, 146), 0.35)
	local cuero, cueroOsc, pellejo = rgb(104, 72, 48), rgb(66, 46, 34), rgb(112, 88, 62)
	local hierro, madera = rgb(104, 104, 110), rgb(92, 66, 46)
	local L, C = MAT.Liso, MAT.Cuero

	r.junta("Tronco", "Cuerpo", nil, V3(0, 3.35, 0.1))
	r.junta("Cabeza", "Cabeza", "Tronco", V3(0, 7.3, -1.0))
	r.junta("Quijada", "Hocico", "Cabeza", V3(0, 7.45, -1.75))

	-- Tronco encorvado: pecho ancho, chepa, barriga mas clara, cinturon y taparrabos de piel
	local pecho = CF(0, 6.15, 0.05) * ANG(rad(-14), 0, 0)
	r.caja("Tronco", V3(4.0, 2.2, 2.5), pecho, L, piel)
	r.caja("Tronco", V3(3.0, 0.8, 2.0), pecho * CF(0, 1.3, 0.2), L, oscura)
	r.caja("Tronco", V3(1.7, 0.95, 0.24), pecho * CF(-0.92, 0.1, -1.28), L, clara) -- pectorales
	r.caja("Tronco", V3(1.7, 0.95, 0.24), pecho * CF(0.92, 0.1, -1.28), L, clara)
	r.caja("Tronco", V3(3.3, 1.7, 2.5), CF(0, 4.5, -0.05) * ANG(rad(6), 0, 0), L, piel)
	r.caja("Tronco", V3(2.3, 1.4, 0.3), CF(0, 4.5, -1.3) * ANG(rad(6), 0, 0), L, clara)
	r.caja("Tronco", V3(3.5, 0.55, 2.75), CF(0, 3.52, 0), C, cueroOsc)
	r.caja("Tronco", V3(0.8, 0.62, 0.16), CF(0, 3.52, -1.42), MAT.Metal, hierro)
	r.junta("FaldaD", "Falda", "Tronco", V3(0, 3.3, -1.1), 1, 1)
	r.junta("FaldaT", "Falda", "Tronco", V3(0, 3.3, 1.15), 1, 2)
	r.pano("FaldaD", CF(0, 3.4, -1.36) * ANG(rad(6), 0, 0), 1.9, 1.3, 4, MAT.Pelo, pellejo)
	r.pano("FaldaT", CF(0, 3.4, 1.4) * ANG(rad(-6), 0, 0), 2.5, 1.3, 4, MAT.Pelo, oscurecer(pellejo, 0.82))
	-- lajas de piedra en el lomo
	for i, v in ipairs({ { -0.95, 7.3, 1.35, 1.5, -14 }, { 0.85, 7.0, 1.5, 1.3, 12 }, { -0.1, 6.05, 1.6, 1.3, -5 } }) do
		local gris = 100 - i * 8
		r.caja("Tronco", V3(v[4], v[4] * 0.95, 0.55), CF(v[1], v[2], v[3]) * ANG(rad(-22), 0, rad(v[5])), MAT.Slate, rgb(gris, gris - 3, gris + 2))
		r.caja("Tronco", V3(v[4] * 0.7, v[4] * 0.7, 0.6), CF(v[1] + 0.1, v[2] + 0.25, v[3] + 0.12) * ANG(rad(-30), 0, rad(-v[5])), MAT.Slate, rgb(gris + 14, gris + 11, gris + 16))
	end

	-- CABEZA hundida entre los hombros, quijada saliente con dos colmillos grandes
	viga(r, "Cabeza", V3(0, 7.7, -1.3), V3(0, 6.8, -0.5), 1.6, 1.5, L, oscura)
	cabezaDuende(r, V3(0, 7.85, -1.75), V3(2.0, 1.75, 1.7), { piel = piel, oscura = oscura, clara = clara, ojos = rgb(255, 176, 56), colmillo = 1.4, oreja = 0.42, ceja = 9, juntaBoca = "Quijada" })

	-- BRAZOS largos con hombros de bloque, brazales y punos enormes
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, c, m = V3(s * 2.5, 6.75, -0.1), V3(s * 2.9, 4.75, 0.15), V3(s * 2.9, 2.85, -0.45)
		r.junta("Brazo" .. N, "Brazo", "Tronco", h, s, nil, s > 0)
		r.junta("Antebrazo" .. N, "Antebrazo", "Brazo" .. N, c, s, nil, s > 0)
		r.caja("Brazo" .. N, V3(1.6, 1.25, 1.75), CF(h + V3(s * 0.05, 0.1, 0)) * ANG(0, 0, rad(s * -12)), L, oscura)
		viga(r, "Brazo" .. N, h, c + V3(0, -0.2, 0), 1.2, 1.3, L, piel)
		viga(r, "Antebrazo" .. N, c + V3(0, 0.15, 0), m, 1.3, 1.35, L, piel)
		banda(r, "Antebrazo" .. N, c, m, 0.4, 0.92, 1.48, 1.54, C, cuero)
		banda(r, "Antebrazo" .. N, c, m, 0.58, 0.7, 1.56, 1.62, MAT.Metal, hierro)
		r.caja("Antebrazo" .. N, V3(1.5, 1.2, 1.5), CF(m + V3(0, -0.5, -0.1)), L, piel)
		for k = -1, 1 do -- nudillos
			r.caja("Antebrazo" .. N, V3(0.44, 0.62, 0.34), CF(m + V3(k * 0.49, -0.62, -0.92)), L, oscura)
		end
		r.caja("Antebrazo" .. N, V3(0.34, 0.7, 0.5), CF(m + V3(-s * 0.84, -0.45, -0.5)), L, oscura) -- pulgar
	end

	-- MAZA: tronco cuadrado con dos aros de hierro y pinchos
	local puno = V3(2.9, 2.3, -0.55)
	r.junta("Maza", "Muneca", "AntebrazoDer", puno, 1, nil, true)
	local g0, g1 = puno + V3(0, -0.12, 1.1), puno + V3(0, 0.3, -3.6)
	viga(r, "Maza", g0, g1, 0.5, 0.5, MAT.Madera, madera)
	banda(r, "Maza", g0, g1, 0.48, 0.74, 0.86, 0.86, MAT.Madera, oscurecer(madera, 0.92))
	banda(r, "Maza", g0, g1, 0.72, 1.02, 1.26, 1.26, MAT.Madera, oscurecer(madera, 0.82))
	banda(r, "Maza", g0, g1, 0.76, 0.81, 1.36, 1.36, MAT.Metal, hierro)
	banda(r, "Maza", g0, g1, 0.93, 0.98, 1.36, 1.36, MAT.Metal, hierro)
	local cab = CFrame.lookAt(g0:Lerp(g1, 0.87), g1)
	for i = 0, 3 do
		local d = cab:VectorToWorldSpace(V3(cos(i * PI / 2), sin(i * PI / 2), 0))
		r.cuna("Maza", V3(0.34, 0.5, 0.34), haciaArriba(cab.Position + d * 0.86, d), MAT.Metal, rgb(150, 148, 152))
	end
	estela(r, "Maza", g0:Lerp(g1, 0.6), g1 + V3(0, 0.04, -0.4), rgb(232, 224, 204), rgb(136, 118, 92))

	-- PIERNAS cortas y gruesas
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, k, t = V3(s * 0.95, 3.3, 0.1), V3(s * 1.12, 1.9, -0.12), V3(s * 1.12, 0.6, 0.12)
		r.junta("Muslo" .. N, "Pierna", nil, h, s)
		r.junta("Espinilla" .. N, "Espinilla", "Muslo" .. N, k, s)
		r.junta("Pie" .. N, "Pie", "Espinilla" .. N, t, s)
		viga(r, "Muslo" .. N, h + V3(0, 0.1, 0), k + V3(0, -0.15, 0), 1.45, 1.5, L, piel)
		viga(r, "Espinilla" .. N, k + V3(0, 0.1, 0), t + V3(0, -0.1, 0), 1.25, 1.3, L, oscura)
		r.caja("Espinilla" .. N, V3(0.95, 0.75, 0.3), CF(k + V3(0, 0, -0.68)), L, clara) -- rodilla
		pie(r, "Pie" .. N, t, V3(1.6, 0.66, 1.7), L, piel, oscura)
	end
	return acabar(r, padre)
end

-- ============================================================================
-- GUARDIAN DE AMATISTA (ZonaMinasAmatista) - coloso flotante de roca con el corazon, la corona y la cola de amatista
-- ============================================================================
function ModelosCriaturas.guardian(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local r = crearRig("GuardianAmatista", "Guardián de Amatista", cfSuelo, V3(3.6, 8.2, 2.8), 1750, 6.6)
	local geo = rgb(88, 80, 104)
	local geoOsc, geoCla = rgb(62, 54, 76), rgb(112, 102, 130)
	local K = CRISTAL
	-- Penasco como los de los golems: un bloque y otros dos algo girados que le comen las aristas
	local function roca(junta: string, tam: Vector3, cf: CFrame)
		local a = rng:NextNumber(7, 12) * (if rng:NextNumber() < 0.5 then -1 else 1)
		r.caja(junta, tam, cf, MAT.Slate, variar(rng, geo, 5))
		r.caja(junta, V3(tam.X * 0.9, tam.Y * 0.9, tam.Z * 1.06), cf * ANG(0, 0, rad(a)), MAT.Slate, variar(rng, geoCla, 5))
		r.caja(junta, V3(tam.X * 1.05, tam.Y * 0.8, tam.Z * 0.88), cf * ANG(rad(-a), rad(a * 0.8), 0), MAT.Slate, variar(rng, geoOsc, 5))
	end

	r.junta("Tronco", "Cuerpo", nil, V3(0, 4.7, 0))
	r.junta("Cabeza", "Cabeza", "Tronco", V3(0, 7.25, -0.1))

	-- Torso en V con el corazon de amatista engastado en su marco
	roca("Tronco", V3(3.5, 1.9, 2.1), CF(0, 6.35, 0.1))
	roca("Tronco", V3(2.2, 1.3, 1.6), CF(0, 4.85, 0.1))
	r.caja("Tronco", V3(1.55, 1.55, 0.3), CF(0, 6.2, -1.08) * ANG(0, 0, PI / 4), MAT.Slate, geoOsc)
	local corazon = neon(r.caja("Tronco", V3(1.0, 1.0, 0.4), CF(0, 6.2, -1.16) * ANG(0, 0, PI / 4), MAT.Neon, K.Nucleo))
	luzEn(corazon, K.Nucleo, 1.6, 14)
	polvoMagico(corazon, "PolvoAmatista", K.Lila, K.Clara, 5, 0.26, 0.8)
	for _, v in ipairs({ { 0, 7.0, 0.8, 2.6, 24, 0 }, { -1.05, 6.8, 0.6, 1.9, 26, 26 }, { 1.05, 6.8, 0.6, 1.7, 26, -26 } }) do -- cresta de la espalda
		cristal(r, "Tronco", CF(v[1], v[2], 0.95) * ANG(rad(v[5]), 0, rad(v[6])), v[3], v[4], if v[1] == 0 then K.Profunda else K.Media)
	end

	-- CABEZA: bloque con ceja en visera, dos ojos de luz y tres cristales por corona
	r.caja("Cabeza", V3(1.5, 1.2, 1.4), CF(0, 7.95, -0.25), MAT.Slate, geo)
	r.caja("Cabeza", V3(1.3, 0.4, 1.2), CF(0, 8.55, -0.2) * ANG(rad(-6), rad(5), 0), MAT.Slate, geoCla)
	r.caja("Cabeza", V3(1.2, 0.46, 1.1), CF(0, 7.4, -0.5) * ANG(rad(6), 0, 0), MAT.Slate, geoOsc)
	for _, s in ipairs({ -1, 1 }) do
		r.caja("Cabeza", V3(0.86, 0.3, 0.4), CF(s * 0.38, 8.24, -0.92) * ANG(rad(-8), 0, s * rad(14)), MAT.Slate, geoOsc)
		neon(r.caja("Cabeza", V3(0.4, 0.2, 0.12), CF(s * 0.36, 7.95, -0.94) * ANG(0, 0, s * rad(12)), MAT.Neon, rgb(240, 214, 255)))
		cristal(r, "Cabeza", CF(s * 0.5, 8.6, 0) * ANG(rad(6), 0, s * rad(-24)), 0.36, 1.1, K.Clara)
	end
	cristal(r, "Cabeza", CF(0, 8.65, 0) * ANG(rad(2), 0, 0), 0.5, 1.7, K.Media)

	-- BRAZOS de roca con un cristal en cada hombro y otro en el antebrazo
	for _, lado in ipairs(LADOS) do
		local s, N = lado[1] :: number, lado[2] :: string
		local h, c, m = V3(s * 2.2, 6.85, 0), V3(s * 2.6, 5.25, 0.1), V3(s * 2.65, 3.75, -0.25)
		r.junta("Brazo" .. N, "Brazo", "Tronco", h, s, nil, s > 0)
		r.junta("Antebrazo" .. N, "Antebrazo", "Brazo" .. N, c, s, nil, s > 0)
		roca("Brazo" .. N, V3(1.45, 1.2, 1.5), CF(h + V3(s * 0.1, 0.05, 0)) * ANG(0, 0, rad(s * -12)))
		viga(r, "Brazo" .. N, h, c, 0.95, 1.0, MAT.Slate, geoOsc)
		cristal(r, "Brazo" .. N, CF(h + V3(s * 0.25, 0.5, 0.05)) * ANG(0, 0, s * rad(-26)), 0.55, 1.6, K.Media)
		roca("Antebrazo" .. N, V3(1.25, (c - m).Magnitude + 0.3, 1.3), cfTramo(c + V3(0, 0.1, 0), m))
		cristal(r, "Antebrazo" .. N, haciaArriba(c:Lerp(m, 0.35) + V3(s * 0.5, 0, 0.1), V3(s, 0.75, 0.35)), 0.38, 1.05, K.Clara)
		r.caja("Antebrazo" .. N, V3(1.4, 1.0, 1.4), CF(m + V3(0, -0.4, -0.1)), MAT.Slate, geo)
		for k = -1, 1 do -- nudillos
			r.caja("Antebrazo" .. N, V3(0.4, 0.5, 0.34), CF(m + V3(k * 0.45, -0.48, -0.86)), MAT.Slate, geoCla)
		end
	end

	-- COLA de cristal en tres tramos (flota)
	local cola = { V3(0, 4.35, 0.08), V3(0, 3.2, 0.14), V3(0, 2.35, 0.24), V3(0, 1.5, 0.42) }
	for i = 1, 3 do
		local n = "Cola" .. i
		r.junta(n, "Cola", if i == 1 then "Tronco" else "Cola" .. (i - 1), cola[i], 1, i)
		cristal(r, n, haciaArriba(cola[i], cola[i + 1] - cola[i]), 1.25 - i * 0.26, 1.45, if i == 1 then K.Profunda elseif i == 2 then K.Media else K.Clara)
	end
	for i = 1, 4 do -- faldon de lajas
		local a = i * PI / 2 + PI / 4
		local p = V3(cos(a) * 0.95, 4.4, sin(a) * 0.75)
		r.junta("Esquirla" .. i, "Esquirla", "Tronco", p, 1, i)
		cristal(r, "Esquirla" .. i, haciaArriba(p, V3(cos(a) * 0.3, -1, sin(a) * 0.3)), 0.6, 1.8, if i % 2 == 0 then K.Media else K.Profunda)
	end
	auraSuelo(r, 2.4)
	return acabar(r, padre)
end

-- ============================================================================
-- ESPIRITU AMATISTA (ZonaMinasAmatista) - fantasma con cabeza de calabaza tallada que arde por dentro con fuego morado
-- ============================================================================
-- La cara es solo la silueta recortada (ojos, nariz y sonrisa dentada, sin pupilas). Sin brazos: tres cristales en orbita hacen
-- de manos. Juntas: Tronco (Cuerpo) -> Fuego (Llama), Corona, Jirones 1..3 (Cola); Orbita 2..4 (Orbe) y Aura.
function ModelosCriaturas.espiritu(padre: Instance, cfSuelo: CFrame): Model
	local r = crearRig("EspirituAmatista", "Espíritu Amatista", cfSuelo, V3(2.6, 7.6, 2.4), 1400, 6.2)
	local K = CRISTAL
	local L, F = MAT.Liso, MAT.Pelo
	local cascara, gajo, surco = rgb(92, 46, 150), rgb(112, 60, 176), rgb(44, 18, 80)
	local manto, mantoOsc = rgb(74, 40, 122), rgb(52, 26, 92)
	local fuego = rgb(100, 26, 230)

	r.junta("Tronco", "Cuerpo", nil, V3(0, 4.6, 0))
	r.junta("Fuego", "Llama", "Tronco", V3(0, 7.2, 0))

	-- CALABAZA: nucleo ancho, gajos a los lados y detras, y chaflan arriba y abajo
	local cy = 6.3
	r.caja("Tronco", V3(2.5, 1.8, 2.2), CF(0, cy, 0), L, cascara)
	for _, s in ipairs({ -1, 1 }) do
		r.caja("Tronco", V3(0.5, 1.5, 1.8), CF(s * 1.42, cy, 0.02), L, gajo)
		r.caja("Tronco", V3(0.08, 1.5, 0.06), CF(s * 1.2, cy, -1.1), L, surco)
		r.caja("Tronco", V3(0.62, 1.54, 0.4), CF(s * 0.7, cy, 1.18), L, gajo)
	end
	r.caja("Tronco", V3(0.5, 1.66, 0.5), CF(0, cy, 1.18), L, cascara)
	tejado(r, "Tronco", CF(0, cy + 0.9, 0), Vector2.new(2.5, 2.2), Vector2.new(1.4, 1.1), 0.36, L, gajo)
	tejado(r, "Tronco", CF(0, cy - 0.9, 0) * ANG(PI, 0, 0), Vector2.new(2.5, 2.2), Vector2.new(1.5, 1.2), 0.26, L, surco)

	-- CARA tallada: triangulos de luz con el borde del corte oscuro
	local z = -1.12
	for _, s in ipairs({ -1, 1 }) do
		local ojo = CF(s * 0.58, cy + 0.32, z) * ANG(0, 0, s * rad(20))
		triangulo(r, "Tronco", ojo, 1.1, 0.84, 0.1, L, surco)
		for _, p in ipairs(triangulo(r, "Tronco", ojo * CF(0, -0.05, -0.03), 0.84, 0.6, 0.1, MAT.Neon, fuego)) do
			neon(p)
		end
		llamaMorada(r, "Tronco", V3(s * 0.6, cy + 0.36, -1.2), 0.7, 14, 12)
	end
	for _, p in ipairs(triangulo(r, "Tronco", CF(0, cy - 0.06, z - 0.02), 0.3, 0.28, 0.1, MAT.Neon, fuego)) do
		neon(p)
	end
	-- sonrisa: tira de luz con las comisuras hacia arriba y dientes de la propia cascara
	r.caja("Tronco", V3(1.96, 0.54, 0.1), CF(0, cy - 0.52, z), L, surco)
	neon(r.caja("Tronco", V3(1.74, 0.38, 0.1), CF(0, cy - 0.52, z - 0.03), MAT.Neon, fuego))
	for _, s in ipairs({ -1, 1 }) do
		for _, p in ipairs(triangulo(r, "Tronco", CF(s * 0.92, cy - 0.3, z - 0.03) * ANG(0, 0, s * rad(-20)), 0.32, 0.5, 0.1, MAT.Neon, fuego)) do
			neon(p)
		end
		triangulo(r, "Tronco", CF(s * 0.4, cy - 0.42, z - 0.06) * ANG(0, 0, PI), 0.34, 0.25, 0.1, L, cascara)
	end
	triangulo(r, "Tronco", CF(0, cy - 0.61, z - 0.06), 0.36, 0.25, 0.1, L, cascara)
	triangulo(r, "Tronco", CF(0.68, cy - 0.62, z - 0.06), 0.28, 0.2, 0.1, L, cascara)
	triangulo(r, "Tronco", CF(-0.68, cy - 0.62, z - 0.06), 0.28, 0.2, 0.1, L, cascara)
	local candil = neon(r.caja("Tronco", V3(0.5, 0.3, 0.05), CF(0, cy, -1.02), MAT.Neon, fuego), 1)
	luzEn(candil, fuego, 1.1, 13)

	-- MELENA de fuego morado: lenguas en punta alrededor del rabo y llama viva
	for i = 0, 5 do
		local a = i * PI / 3 + PI / 6
		local d = V3(cos(a), 0, sin(a))
		local alto = if i % 2 == 0 then 1.3 else 0.9
		local cf = CFrame.lookAt(V3(0, cy + 1.1 + alto / 2, 0) + d * 0.62, V3(0, cy + 1.1 + alto / 2, 0) + d * 2) * ANG(rad(-16), 0, 0)
		for _, p in ipairs(triangulo(r, "Fuego", cf, 0.86, alto, 0.24, MAT.Neon, if i % 2 == 0 then fuego else rgb(72, 18, 176))) do
			neon(p, 0.2)
		end
	end
	for _, p in ipairs(triangulo(r, "Fuego", CF(0, cy + 2.0, 0), 0.8, 1.9, 0.6, MAT.Neon, rgb(136, 72, 250))) do
		neon(p, 0.15)
	end
	llamaMorada(r, "Fuego", V3(0, cy + 1.5, 0), 2.2, 30, 18)

	-- MANTO: esclavina en chaflan, cuerpo que se estrecha y broche de amatista
	r.caja("Tronco", V3(1.9, 0.42, 1.4), CF(0, 4.9, 0), F, manto)
	tejado(r, "Tronco", CF(0, 5.1, 0), Vector2.new(1.9, 1.4), Vector2.new(1.1, 0.9), 0.24, F, manto)
	r.pano("Tronco", CF(0, 4.74, -0.72) * ANG(rad(6), 0, 0), 1.7, 0.36, 5, F, mantoOsc)
	r.pano("Tronco", CF(0, 4.74, 0.72) * ANG(rad(-6), 0, 0), 1.7, 0.36, 5, F, mantoOsc)
	neon(r.caja("Tronco", V3(0.34, 0.34, 0.12), CF(0, 4.92, -0.76) * ANG(0, 0, PI / 4), MAT.Neon, K.Nucleo))
	r.caja("Tronco", V3(1.36, 1.0, 1.0), CF(0, 4.3, 0), F, mantoOsc)

	-- JIRONES: la cola en tres tramos que acaba en llama
	local cola = { V3(0, 3.95, 0), V3(0, 3.15, 0.1), V3(0, 2.4, 0.3), V3(0, 1.75, 0.6) }
	for i = 1, 3 do
		local n = "Jirones" .. i
		r.junta(n, "Cola", if i == 1 then "Tronco" else "Jirones" .. (i - 1), cola[i], 1, i)
		local g = 1.36 - i * 0.24
		viga(r, n, cola[i] + V3(0, 0.12, 0), cola[i + 1], g, g * 0.8, F, if i % 2 == 0 then mantoOsc else manto)
		if i < 3 then
			local b = cfTramo(cola[i], cola[i + 1]) * CF(0, -0.18, 0)
			r.pano(n, b * CF(0, 0, -g * 0.42) * ANG(rad(6), 0, 0), g * 0.96, 0.3, 4, F, if i % 2 == 0 then manto else mantoOsc)
			r.pano(n, b * CF(0, 0, g * 0.42) * ANG(rad(-6), 0, 0), g * 0.96, 0.3, 4, F, if i % 2 == 0 then manto else mantoOsc)
		end
	end
	local fin = cfTramo(cola[3], cola[4]) * CF(0, -0.75, 0) * ANG(PI, 0, 0)
	for _, p in ipairs(triangulo(r, "Jirones3", fin, 0.6, 0.9, 0.42, MAT.Neon, fuego)) do
		neon(p, 0.2)
	end
	llamaMorada(r, "Jirones3", cola[4], 0.7, 8, 30)

	-- Tres cristales que orbitan alrededor
	for i = 2, 4 do
		local a = i * PI * 2 / 3
		r.junta("Orbita" .. i, "Orbe", nil, V3(0, 4.6, 0), 1, i)
		cristal(r, "Orbita" .. i, CF(cos(a) * 2.2, 3.6 + i * 0.35, sin(a) * 2.2) * ANG(rad(16), a, rad(10)), 0.36, 1.0, if i % 2 == 0 then K.Media else K.Clara)
	end
	auraSuelo(r, 1.9)
	-- De aqui sale el orbe: delante de la boca
	local at = Instance.new("Attachment")
	at.Name = "PuntoMagia"
	at.Parent = r.c.modelo:FindFirstChild("Tronco") :: BasePart
	at.WorldPosition = cfSuelo * V3(0, cy - 0.5, -2.1)
	return acabar(r, padre)
end

-- ============================================================================
-- DUENDES DE ESPORAS (Mushroom Forest) - cinco oficios, cada uno con su hongo rojo por sombrero
-- ============================================================================
-- id: 1 Guardian (mazo), 2 Lancero, 3 Escudero (garrote y escudo), 4 Acechador (garras), 5 Chaman (baston). Los roles son
-- los de AnimadorEnemigos.POSES.DuendeEsporaArt_VarianteN. Mazo y garrote apuntan a -Z en reposo; lanza y baston, a +Y.
-- (v5) Hongo tallado: ala cuadrada, cupula en chaflan y topos blancos planos. Cambian su forma, el tamano y el arma.
local ROJO, ROJO_OSC, TOPO, LAMINAS = rgb(190, 44, 38), rgb(146, 30, 30), rgb(244, 238, 226), rgb(226, 206, 170)
-- Hongo: `cf` = centro de la cara de abajo del ala, +Y hacia la cima. `ancho` del ala, `ala` y `cupula` sus alturas
local function hongo(r: Rig, junta: string, cf: CFrame, ancho: number, ala: number, cupula: number, cima: number)
	r.caja(junta, V3(ancho * 0.8, ala * 0.5, ancho * 0.8), cf * CF(0, ala * 0.1, 0), MAT.Liso, LAMINAS)
	tejado(r, junta, cf * CF(0, ala * 0.62, 0) * ANG(PI, 0, 0), Vector2.new(ancho, ancho), Vector2.new(ancho * 0.84, ancho * 0.84), ala * 0.42, MAT.Liso, ROJO_OSC)
	r.caja(junta, V3(ancho, ala * 0.42, ancho), cf * CF(0, ala * 0.8, 0), MAT.Liso, ROJO)
	local base = cf * CF(0, ala, 0)
	tejado(r, junta, base, Vector2.new(ancho, ancho), Vector2.new(cima, cima), cupula, MAT.Liso, ROJO)
	-- topos: uno en la cima, dos desiguales en cada falda y uno en cada canto del ala
	local d = (ancho - cima) / 2
	local caida = math.atan2(cupula, d)
	local t = ancho * 0.17
	r.caja(junta, V3(cima * 0.5, 0.1, cima * 0.5), base * CF(cima * 0.08, cupula, 0), MAT.Liso, TOPO)
	for i = 0, 3 do
		local falda = base * ANG(0, i * PI / 2, 0) * CF(0, cupula / 2, -(cima / 2 + d / 2)) * ANG(-caida, 0, 0)
		local x = if i % 2 == 0 then 1 else -1
		r.caja(junta, V3(t * 1.25, 0.1, t * 1.25), falda * CF(x * t * 0.9, 0, t * 0.1), MAT.Liso, TOPO)
		r.caja(junta, V3(t * 0.75, 0.1, t * 0.75), falda * CF(-x * t * 1.2, 0, -t * 0.3), MAT.Liso, TOPO)
	end
end
type Oficio = { ancho: number, ala: number, cupula: number, cima: number, piel: Color3, ojos: Color3, gordo: number }
local OFICIOS: { Oficio } = {
	{ ancho = 3.7, ala = 0.62, cupula = 0.95, cima = 1.7, piel = rgb(102, 148, 66), ojos = rgb(255, 196, 64), gordo = 1.16 },
	{ ancho = 3.1, ala = 0.52, cupula = 1.2, cima = 1.0, piel = rgb(112, 166, 68), ojos = rgb(255, 206, 70), gordo = 1 },
	{ ancho = 3.3, ala = 0.6, cupula = 0.85, cima = 1.8, piel = rgb(120, 158, 74), ojos = rgb(255, 214, 90), gordo = 1.04 },
	{ ancho = 3.5, ala = 0.4, cupula = 0.5, cima = 1.5, piel = rgb(88, 134, 74), ojos = rgb(206, 255, 110), gordo = 0.9 },
	{ ancho = 2.9, ala = 0.5, cupula = 0.8, cima = 1.5, piel = rgb(126, 170, 92), ojos = rgb(214, 255, 250), gordo = 0.96 },
}
function ModelosCriaturas.duendeEspora(padre: Instance, cfSuelo: CFrame, id: number): Model
	local r = crearRig("DuendeEspora", "Duende de Esporas", cfSuelo, V3(2.8, 4.9, 2.2), 240, 4.8)
	local S = OFICIOS[id] or OFICIOS[1]
	local piel, oscura = S.piel, oscurecer(S.piel, 0.78)
	local rosa = piel:Lerp(rgb(222, 132, 128), 0.55)
	local cuero, cueroOsc, hueso = rgb(116, 78, 48), rgb(70, 48, 34), rgb(240, 232, 210)
	local madera, hoja = rgb(112, 80, 50), rgb(62, 116, 52)
	local acero = rgb(176, 182, 192)
	local L, C = MAT.Liso, MAT.Cuero
	local g = S.gordo

	r.junta("Cuerpo", "Cuerpo", nil, V3(0, 1.35, 0))
	r.junta("Cabeza", "Cabeza", "Cuerpo", V3(0, 2.95, -0.05))
	r.junta("Sombrero", "Sombrero", "Cabeza", V3(0, 4.35, 0))
	r.junta("Esporas", "Esporas", "Cuerpo", V3(0, 4.7, 0))

	-- Cuerpo, chaleco de hojas, cinturon y falda
	r.caja("Cuerpo", V3(1.5 * g, 1.3, 1.04 * g), CF(0, 2.24, 0), L, piel)
	r.caja("Cuerpo", V3(0.84 * g, 0.9, 0.06), CF(0, 2.1, -0.53 * g), L, rosa) -- barriga
	r.caja("Cuerpo", V3(1.62 * g, 0.26, 1.16 * g), CF(0, 2.78, 0), L, hoja)
	for _, s in ipairs({ -1, 1 }) do -- hojas en punta que cuelgan del cuello
		for _, z in ipairs({ -1, 1 }) do
			triangulo(r, "Cuerpo", CF(s * 0.44 * g, 2.44, z * 0.56 * g) * ANG(PI, 0, 0), 0.7 * g, 0.5, 0.12, L, oscurecer(hoja, if z < 0 then 1.12 else 0.85))
		end
	end
	r.caja("Cuerpo", V3(1.56 * g, 0.28, 1.12 * g), CF(0, 1.6, 0), C, cueroOsc)
	r.caja("Cuerpo", V3(0.3, 0.26, 0.08), CF(0, 1.6, -0.58 * g), MAT.Metal, rgb(196, 162, 84))
	r.junta("FaldaD", "Falda", "Cuerpo", V3(0, 1.5, -0.45 * g), 1, 1)
	r.junta("FaldaT", "Falda", "Cuerpo", V3(0, 1.5, 0.45 * g), 1, 2)
	r.pano("FaldaD", CF(0, 1.5, -0.55 * g) * ANG(rad(8), 0, 0), 1.2 * g, 0.34, 3, L, hoja)
	r.pano("FaldaT", CF(0, 1.5, 0.55 * g) * ANG(rad(-8), 0, 0), 1.2 * g, 0.34, 3, L, oscurecer(hoja, 0.82))

	cabezaDuende(r, V3(0, 3.62, -0.1), V3(1.8, 1.5, 1.5), { piel = piel, oscura = oscura, clara = rosa, ojos = S.ojos, colmillo = 0.8, oreja = 0.56, ceja = if id == 5 then -6 else 13, sinCima = true })

	-- Hongo rojo por sombrero; el del Chaman lleva un segundo piso
	hongo(r, "Sombrero", CF(0, 4.05, 0), S.ancho, S.ala, S.cupula, S.cima)
	if id == 5 then
		tejado(r, "Sombrero", CF(0, 4.05 + S.ala + S.cupula, 0), Vector2.new(1.5, 1.5), Vector2.new(0.5, 0.5), 0.9, L, ROJO)
	end
	for i = 0, 5 do -- esporas flotando
		local a = i * 2.4
		local d = 2.1 + (i % 2) * 0.5
		neon(r.caja("Esporas", Vector3.one * (0.1 + (i % 3) * 0.04), CF(cos(a) * d, 4.0 + (i * 7 % 5) * 0.42, sin(a) * d) * ANG(a, a, 0), MAT.Neon, rgb(255, 236, 150)), 0.15)
	end

	-- BRAZOS, manos y piernas
	for _, lado in ipairs(LADOS) do
		local s = lado[1] :: number
		local N = if s > 0 then "D" else "I"
		local h, c, m = V3(s * 1.0 * g, 2.6, 0), V3(s * 1.12 * g, 2.02, 0.06), V3(s * 1.12 * g, 1.42, -0.2)
		r.junta("Brazo" .. N, "Brazo", "Cuerpo", h, s, nil, s > 0)
		r.junta("Antebrazo" .. N, "Antebrazo", "Brazo" .. N, c, s, nil, s > 0)
		viga(r, "Brazo" .. N, h + V3(0, 0.14, 0), c + V3(0, -0.08, 0), 0.48 * g, 0.54 * g, L, piel)
		viga(r, "Antebrazo" .. N, c + V3(0, 0.06, 0), m, 0.46 * g, 0.48 * g, L, piel)
		if id == 1 or id == 3 then
			banda(r, "Antebrazo" .. N, c, m, 0.3, 0.95, 0.56 * g, 0.58 * g, C, cuero)
			r.caja("Brazo" .. N, V3(0.7 * g, 0.24, 0.78 * g), CF(h + V3(s * 0.02, 0.2, 0)) * ANG(0, 0, rad(s * -14)), C, cuero)
		else
			banda(r, "Antebrazo" .. N, c, m, 0.72, 0.95, 0.52 * g, 0.54 * g, C, cueroOsc)
		end
		mano(r, "Antebrazo" .. N, m, s, 0.82 * g, piel, oscura)
		if id == 4 then -- garras de hueso atadas a los dedos
			for i = -1, 1 do
				r.cuna("Antebrazo" .. N, V3(0.1, 0.66, 0.16), CF(m + V3(i * 0.17, -0.82, -0.26)) * ANG(PI + rad(24), 0, 0), L, hueso)
			end
		end
		local cad, tob = V3(s * 0.4 * g, 1.42, 0), V3(s * 0.44 * g, 0.34, 0.02)
		r.junta("Pierna" .. N, "Pierna", nil, cad, s)
		viga(r, "Pierna" .. N, cad, tob + V3(0, -0.1, 0), 0.54 * g, 0.56 * g, L, piel)
		banda(r, "Pierna" .. N, cad, tob, 0.62, 0.92, 0.62 * g, 0.64 * g, C, cuero)
		pie(r, "Pierna" .. N, tob, V3(0.66 * g, 0.34, 0.82), L, piel, oscura)
	end

	-- EQUIPO de cada oficio
	local puno = V3(1.12 * g, 1.06, -0.28)
	if id ~= 4 then
		r.junta("Arma", "Arma", "AntebrazoD", V3(1.12 * g, 1.24, -0.28), 1, nil, true)
	end
	if id == 1 then -- mazo de piedra
		local a, b = puno + V3(0, 0, 0.7), puno + V3(0, 0, -2.0)
		viga(r, "Arma", a, b, 0.24, 0.24, MAT.Madera, madera)
		r.caja("Arma", V3(0.9, 1.5, 0.9), CF(b), MAT.Slate, rgb(118, 114, 112))
		r.caja("Arma", V3(1.0, 0.26, 1.0), CF(b + V3(0, 0.42, 0)), MAT.Metal, rgb(90, 90, 96))
		r.caja("Arma", V3(1.0, 0.26, 1.0), CF(b + V3(0, -0.42, 0)), MAT.Metal, rgb(90, 90, 96))
		estela(r, "Arma", b + V3(0, 0.6, 0), b + V3(0, -0.6, 0), rgb(226, 220, 190), rgb(140, 120, 90))
	elseif id == 2 then -- lanza, echada hacia fuera para que no roce el hongo
		local eje = CF(puno) * ANG(0, 0, rad(-15))
		viga(r, "Arma", eje * V3(0, 3.6, 0), eje * V3(0, -0.85, 0), 0.2, 0.2, MAT.Madera, madera)
		r.caja("Arma", V3(0.34, 0.24, 0.34), eje * CF(0, 3.55, 0), C, cuero)
		r.caja("Arma", V3(0.5, 0.5, 0.12), eje * CF(0, 3.9, 0), MAT.Metal, acero)
		triangulo(r, "Arma", eje * CF(0, 4.55, 0), 0.5, 0.8, 0.12, MAT.Metal, acero)
		estela(r, "Arma", eje * V3(0, 3.9, 0), eje * V3(0, 4.8, 0), rgb(236, 240, 248), rgb(150, 164, 180))
	elseif id == 3 then -- garrote y escudo de seta
		local a, b = puno + V3(0, 0, 0.45), puno + V3(0, 0.05, -1.9)
		viga(r, "Arma", a, b, 0.22, 0.22, MAT.Madera, madera)
		banda(r, "Arma", a, b, 0.6, 1.02, 0.48, 0.48, MAT.Madera, oscurecer(madera, 0.82))
		banda(r, "Arma", a, b, 0.78, 0.86, 0.56, 0.56, MAT.Metal, rgb(120, 120, 126))
		estela(r, "Arma", b + V3(0, 0, 0.6), b + V3(0, 0, -0.2), rgb(230, 220, 190), rgb(150, 124, 86))
		r.junta("Escudo", "Escudo", "AntebrazoI", V3(-1.12, 1.3, -0.25), -1)
		hongo(r, "Escudo", CF(-1.18, 1.62, -0.56) * ANG(-PI / 2, 0, 0), 2.1, 0.24, 0.3, 1.0)
		r.caja("Escudo", V3(0.3, 1.5, 0.1), CF(-1.18, 1.62, -0.5), MAT.Madera, madera)
	elseif id == 5 then -- baston de seta con el orbe blanco
		local eje = CF(puno) * ANG(0, 0, rad(-15))
		viga(r, "Arma", eje * V3(0, 3.5, 0), eje * V3(0, -0.85, 0), 0.24, 0.24, MAT.Madera, madera)
		r.caja("Arma", V3(0.36, 0.3, 0.36), eje * CF(0, 0.9, 0), C, cuero)
		r.caja("Arma", V3(0.62, 0.24, 0.4), eje * CF(0, 3.55, 0), MAT.Madera, oscurecer(madera, 0.82))
		for _, x in ipairs({ -1, 1 }) do -- horquilla que sujeta el orbe
			r.caja("Arma", V3(0.16, 0.7, 0.2), eje * CF(x * 0.36, 3.95, 0) * ANG(0, 0, rad(-x * 8)), MAT.Madera, madera)
		end
		local o = eje * V3(0, 4.12, 0)
		local orbe = neon(r.caja("Arma", Vector3.one * 0.46, CF(o) * ANG(rad(45), rad(35), 0), MAT.Neon, rgb(250, 252, 255)))
		luzEn(orbe, rgb(226, 246, 255), 1.1, 9)
		polvoMagico(orbe, "PolvoOrbe", rgb(255, 255, 255), rgb(196, 255, 244), 6, 0.24, 0.6)
		local at = Instance.new("Attachment")
		at.Name = "PuntoMagia"
		at.Parent = r.c.modelo:FindFirstChild("Arma") :: BasePart
		at.WorldPosition = cfSuelo * o
	end
	return acabar(r, padre)
end

-- DUENDE REY: sentado en su trono (no pelea; MisionMineroService le pone el dialogo de la seta). `cfAsiento` = donde se apoya,
-- mirando hacia su LookVector. Misma talla que sus guardias a ESCALA_REY: hongo con corona, capa de armino y cetro de oro.
local ESCALA_REY = 1.9
function ModelosCriaturas.duendeRey(padre: Instance, cfAsiento: CFrame): Model
	local r = crearRig("DuendeRey", "Duende Rey", cfAsiento, V3(2, 3, 2), 100, 4)
	local piel = rgb(118, 166, 72)
	local oscura, rosa = oscurecer(piel, 0.78), piel:Lerp(rgb(222, 132, 128), 0.55)
	local hoja, oro, oroOsc = rgb(62, 116, 52), rgb(226, 178, 62), rgb(176, 130, 40)
	local grana, armino, rubi, zafiro = rgb(150, 28, 40), rgb(240, 236, 226), rgb(214, 34, 48), rgb(52, 96, 214)
	local L, M = MAT.Liso, MAT.Metal

	r.junta("Tronco", "Cuerpo", nil, V3(0, 0.6, 0))
	r.junta("Cabeza", "Cabeza", "Tronco", V3(0, 2, 0))

	-- Cuerpo orondo con barriga, cinturon de oro y chaleco de hojas
	local tripa = r.caja("Tronco", V3(1.9, 1.35, 1.35), CF(0, 0.98, 0.05), L, piel)
	r.caja("Tronco", V3(1.7, 0.5, 1.3), CF(0, 0.25, 0.05), L, oscurecer(hoja, 0.8))
	r.caja("Tronco", V3(1.16, 0.86, 0.12), CF(0, 0.98, -0.66), L, rosa)
	r.caja("Tronco", V3(1.98, 0.24, 1.44), CF(0, 0.5, 0.05), M, oro)
	r.caja("Tronco", V3(0.4, 0.36, 0.1), CF(0, 0.5, -0.7), L, rubi)
	for _, s in ipairs({ -1, 1 }) do
		triangulo(r, "Tronco", CF(s * 0.6, 1.24, -0.68) * ANG(PI, 0, 0), 0.72, 0.62, 0.12, L, oscurecer(hoja, 1.12))
	end
	-- Capa grana con cuello de armino y broche
	r.caja("Tronco", V3(2.5, 1.62, 0.16), CF(0, 0.84, 0.86) * ANG(rad(-6), 0, 0), MAT.Pelo, grana)
	r.caja("Tronco", V3(2.6, 0.24, 0.24), CF(0, 0.12, 0.94), MAT.Pelo, armino)
	r.caja("Tronco", V3(2.3, 0.36, 1.66), CF(0, 1.74, 0.08), MAT.Pelo, armino)
	for _, x in ipairs({ -0.92, -0.46, 0.46, 0.92 }) do
		r.caja("Tronco", V3(0.12, 0.16, 0.06), CF(x, 1.74 + (if math.abs(x) > 0.6 then 0.05 else -0.05), -0.76), L, rgb(40, 34, 36))
	end
	r.caja("Tronco", V3(0.36, 0.36, 0.1), CF(0, 1.72, -0.79) * ANG(0, 0, PI / 4), M, oro)
	r.caja("Tronco", V3(0.2, 0.2, 0.1), CF(0, 1.72, -0.84) * ANG(0, 0, PI / 4), L, zafiro)

	-- CABEZA somnolienta: parpados a medio cerrar, mofletes y colmillos
	cabezaDuende(r, V3(0, 2.62, -0.1), V3(2.0, 1.6, 1.6), { piel = piel, oscura = oscura, clara = rosa, ojos = rgb(255, 226, 120), colmillo = 0.8, oreja = 0.56, ceja = -5, sinCima = true })
	for _, s in ipairs({ -1, 1 }) do
		r.caja("Cabeza", V3(0.52, 0.15, 0.08), CF(s * 0.52, 2.79, -0.94), L, oscurecer(piel, 0.9)) -- parpado
		r.caja("Cabeza", V3(0.34, 0.22, 0.06), CF(s * 0.74, 2.44, -0.9), L, rosa)
	end

	-- HONGO y CORONA de oro con gemas
	hongo(r, "Cabeza", CF(0, 3.08, 0), 3.5, 0.56, 0.86, 1.9)
	local yc = 4.5
	for i = 0, 3 do
		local cara = CF(0, yc, 0) * ANG(0, i * PI / 2, 0)
		r.caja("Cabeza", V3(1.62, 0.34, 0.14), cara * CF(0, 0.17, -0.74), M, oro)
		r.caja("Cabeza", V3(1.66, 0.08, 0.18), cara * CF(0, 0.04, -0.74), M, oroOsc)
		triangulo(r, "Cabeza", cara * CF(0, 0.6, -0.74), 0.5, 0.56, 0.12, M, oro)
		for _, s in ipairs({ -1, 1 }) do
			triangulo(r, "Cabeza", cara * CF(s * 0.56, 0.51, -0.74), 0.42, 0.38, 0.12, M, oro)
		end
		r.caja("Cabeza", V3(0.2, 0.2, 0.08), cara * CF(0, 0.2, -0.82) * ANG(0, 0, PI / 4), L, if i % 2 == 0 then rubi else zafiro)
	end

	-- BRAZOS: el izquierdo descansa en la rodilla y el derecho sostiene el cetro
	for _, lado in ipairs(LADOS) do
		local s = lado[1] :: number
		local h, c, m = V3(s * 1.2, 1.62, 0), V3(s * 1.4, 0.98, -0.22), V3(s * 1.28, 0.76, -0.86)
		viga(r, "Tronco", h + V3(0, 0.1, 0), c + V3(0, -0.12, 0), 0.54, 0.58, L, piel)
		r.caja("Tronco", V3(0.5, 0.48, 0.74), CFrame.lookAt((c + m) / 2, m), L, piel)
		r.caja("Tronco", V3(0.58, 0.56, 0.24), CFrame.lookAt(c:Lerp(m, 0.7), m), M, oro)
		r.caja("Tronco", V3(0.5, 0.52, 0.5), CF(m + V3(0, 0, -0.2)), L, piel)
		r.caja("Tronco", V3(0.48, 0.5, 0.2), CF(m + V3(-s * 0.04, -0.02, -0.5)), L, oscura)
	end
	local eje = CF(1.28, 0.76, -1.1) * ANG(0, 0, rad(-15))
	viga(r, "Tronco", eje * V3(0, 2.3, 0), eje * V3(0, -0.72, 0), 0.18, 0.18, M, oro)
	r.caja("Tronco", V3(0.3, 0.16, 0.3), eje * CF(0, 1.96, 0), M, oroOsc)
	r.caja("Tronco", V3(0.3, 0.14, 0.3), eje * CF(0, -0.7, 0), M, oroOsc)
	hongo(r, "Tronco", eje * CF(0, 2.2, 0), 0.95, 0.2, 0.26, 0.46)
	neon(r.caja("Tronco", V3(0.26, 0.26, 0.26), eje * CF(0, 2.86, 0) * ANG(rad(45), rad(35), 0), MAT.Neon, rubi))

	-- PIERNAS estiradas sobre el cojin, con las plantas a la vista
	for _, s in ipairs({ -1, 1 }) do
		r.caja("Tronco", V3(0.66, 0.56, 1.0), CF(s * 0.58, 0.3, -0.86) * ANG(0, rad(s * -6), 0), L, piel)
		r.caja("Tronco", V3(0.72, 0.62, 0.2), CF(s * 0.63, 0.31, -1.26), M, oro)
		r.caja("Tronco", V3(0.72, 0.86, 0.34), CF(s * 0.66, 0.43, -1.5), L, piel)
		r.caja("Tronco", V3(0.5, 0.4, 0.06), CF(s * 0.66, 0.34, -1.68), L, rosa)
		for i = -1, 1 do
			r.caja("Tronco", V3(0.2, 0.24, 0.3), CF(s * 0.66 + i * 0.24, 0.92, -1.54), L, oscura)
		end
	end

	-- Esporas doradas alrededor del sombrero
	for i = 0, 5 do
		local a = i * PI / 3
		local p = neon(r.caja("Tronco", Vector3.one * (0.09 + (i % 3) * 0.03), CF(cos(a) * 2.1, 3.7 + (i * 3 % 4) * 0.28, sin(a) * 1.2 - 0.5) * ANG(a, a, 0), MAT.Neon, rgb(255, 236, 150)), 0.1)
		if i % 3 == 0 then
			polvoMagico(p, "Esporas", rgb(255, 236, 150), rgb(196, 255, 244), 2, 0.2, 0.25)
		end
	end
	local luz = Instance.new("PointLight")
	luz.Color, luz.Brightness, luz.Range, luz.Shadows = rgb(255, 226, 150), 0.7, 12, false
	luz.Parent = tripa

	-- Es una figura fija: sin Humanoid ni uniones. La barriga ("Cuerpo") es la pieza principal y la unica que choca
	local m = r.c.modelo
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Humanoid") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("BillboardGui") or d.Name == "HumanoidRootPart" or d:GetAttribute("RolIA") then
			d:Destroy()
		end
	end
	for _, atributo in ipairs({ "TipoEnemigo", "RigArticulado", "GiroFrontal" }) do
		m:SetAttribute(atributo, nil)
	end
	m.WorldPivot = cfAsiento
	m:ScaleTo(ESCALA_REY)
	tripa.Name = "Cuerpo"
	tripa.CanCollide = true
	tripa.CanQuery = true
	m.PrimaryPart = tripa
	tripa.PivotOffset = tripa.CFrame:ToObjectSpace(cfAsiento)
	m:SetAttribute("DuendeEsporas", "DuendeRey")
	m:SetAttribute("Rol", "ReyTrono")
	m.Parent = padre
	return m
end

-- ============================================================================
-- ARANA (ZonaTela) - viuda negra de bloques: abdomen en chaflan con el reloj de arena rojo y ocho patas quebradas
-- ============================================================================
function ModelosCriaturas.arana(padre: Instance, cfSuelo: CFrame, semilla: number?): Model
	local rng = nuevoAzar(semilla)
	local c = constructorCriatura("Arana", "Arana", "Arana", cfSuelo, V3(3.4, 2.0, 4.4), 1.0, 420, 2.6)

	local cuerpo = variar(rng, rgb(44, 40, 54), 6)
	local placa = cuerpo:Lerp(rgb(110, 92, 130), 0.3)
	local abdomenCol = variar(rng, rgb(54, 38, 66), 6)
	local pata = rgb(34, 31, 41)
	local articulacion = rgb(72, 52, 68)
	local banda_ = rgb(128, 40, 36)
	local mancha = rgb(196, 34, 30)
	local L = MAT.Liso
	local TIB = { UnidoA = "Tibia" }
	local FEM = { UnidoA = "Femur" }

	-- Cefalotorax con su placa dorsal, cabeza y pedicelo
	c.bloque("Torax", V3(1.5, 0.8, 1.6), CF(0, 1.25, -0.35), L, cuerpo)
	c.bloque("PlacaTorax", V3(1.06, 0.24, 1.2), CF(0, 1.7, -0.35), L, placa)
	c.bloque("Head", V3(1.06, 0.76, 0.7), CF(0, 1.24, -1.42), L, cuerpo)
	c.bloque("PlacaCabeza", V3(0.8, 0.16, 0.56), CF(0, 1.68, -1.38) * ANG(rad(-6), 0, 0), L, placa)
	c.bloque("Pedicelo", V3(0.46, 0.4, 0.7), CF(0, 1.4, 0.6), L, oscurecer(cuerpo, 0.85))

	-- Abdomen: bloque grande con hombros mas estrechos delante, detras y encima; reloj de arena rojo
	local ab = CF(0, 1.86, 1.95) * ANG(rad(10), 0, 0)
	c.bloque("Abdomen", V3(1.9, 1.4, 1.9), ab, MAT.Pelo, abdomenCol)
	c.bloque("AbdomenTrasero", V3(1.5, 1.7, 1.5), ab, MAT.Pelo, abdomenCol)
	c.bloque("AbdomenTrasero", V3(1.4, 1.04, 2.5), ab * CF(0, -0.05, 0), MAT.Pelo, oscurecer(abdomenCol, 0.84))
	c.bloque("AbdomenTrasero", V3(2.14, 0.9, 1.3), ab * CF(0, -0.05, 0), MAT.Pelo, oscurecer(abdomenCol, 0.84))
	for _, s in ipairs({ -1, 1 }) do -- dos triangulos que se tocan por la punta
		for _, x in ipairs({ -1, 1 }) do
			c.cuna("ManchaAbdomen", V3(0.1, 0.52, 0.34), ab * CF(0, 0.86, s * 0.25) * ANG(-s * PI / 2, 0, 0) * CF(x * 0.17, 0, 0) * ANG(0, -x * PI / 2, 0), L, mancha)
		end
		c.bloque("Hilera", V3(0.16, 0.16, 0.4), ab * CF(s * 0.16, -0.36, 1.35), L, articulacion)
	end

	-- 8 ojos rojos: par grande delante, par mediano a los lados y 4 pequenos encima
	for _, s in ipairs({ -1, 1 }) do
		c.bloque("Ojo", V3(0.26, 0.22, 0.08), CF(s * 0.2, 1.34, -1.78), MAT.Neon, rgb(235, 40, 40))
		c.bloque("Ojo", V3(0.16, 0.16, 0.08), CF(s * 0.44, 1.42, -1.78), MAT.Neon, rgb(220, 50, 50))
		c.bloque("Ojo", V3(0.1, 0.1, 0.08), CF(s * 0.12, 1.55, -1.78), MAT.Neon, rgb(200, 40, 40))
		c.bloque("Ojo", V3(0.1, 0.1, 0.08), CF(s * 0.3, 1.58, -1.78), MAT.Neon, rgb(200, 40, 40))
	end

	-- Queliceros con colmillos y gota de veneno; palpos de dos tramos
	for _, s in ipairs({ -1, 1 }) do
		local q0, q1 = V3(s * 0.24, 1.08, -1.72), V3(s * 0.22, 0.7, -1.98)
		c.seg("Quelicero", q0, q1, 0.36, 0.34, L, rgb(76, 46, 50))
		local f1 = V3(s * 0.13, 0.4, -1.9)
		c.seg("Colmillo", q1, f1, 0.13, 0.13, L, rgb(230, 222, 200))
		c.bloque("GotaVeneno", Vector3.one * 0.1, CF(f1 + V3(0, -0.07, 0)), MAT.Neon, rgb(120, 255, 90))
		local p0, p1, p2 = V3(s * 0.46, 1.05, -1.62), V3(s * 0.62, 0.85, -2.12), V3(s * 0.56, 0.5, -2.3)
		c.seg("Palpo", p0, p1, 0.17, 0.17, L, pata)
		c.seg("Palpo", p1, p2, 0.14, 0.14, L, articulacion)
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
			c.seg("Femur", R, K, 0.32, 0.32, L, pata)
			c.bloque("Rodilla", V3(0.4, 0.34, 0.4), CF(K) * ANG(0, -th, 0), L, articulacion, FEM)
			c.seg("Tibia", K, A, 0.26, 0.26, L, pata)
			c.seg("AnilloPata", K:Lerp(A, 0.5), K:Lerp(A, 0.66), 0.32, 0.32, L, banda_, TIB)
			c.seg("Metatarso", A:Lerp(K, 0.05), T, 0.18, 0.18, L, oscurecer(pata, 0.86), TIB)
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
-- Taparrabos de piel con su cinta y sus flecos (los del tendedero)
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
