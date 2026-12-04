--[[
	AnimacionCaballos (StarterPlayerScripts, LocalScript, sin trafico de red)
	Animacion procedural y local de los caballos (malla con huesos root/body/neck/head/tail1/tail2/leg_*
	importada de caballo_armadura_animado.glb):
	  - Caballo del establo (etiqueta "CaballoEstablo", o Workspace.Caballo).
	    Ciclo: de pie mirando -> baja la cabeza a la paja -> mastica -> levanta la cabeza. La cola se
	    mueve siempre de lado a lado, con algun coletazo de vez en cuando.
	    (2026-12-04) La pose de comer ya no es fija (cuello 72 + cabeza 30): con el caballo a 7.4 studs
	    (ModeloJinete) el hocico se quedaba ~1 stud por encima del heno, y bajar solo el cuello no basta (su
	    hueso pivota a media altura y pasados ~90 grados el hocico retrocede). Ahora se resuelve como pasta un
	    caballo de verdad: el cuello baja y la cabeza se endereza para que el hocico apunte casi en vertical
	    (HOCICO_VERTICAL), y con raycasts se busca el angulo de cuello con el que el hocico queda a
	    HOLGURA_HOCICO sobre lo que tiene debajo (heno o suelo): ni se entierra ni se queda en el aire.
	    Medido en Studio sobre el establo: cuello 62 grados y cabeza -10.
	  - Caballo del jinete (etiqueta "JineteCaballo", la pone ModeloJinete.preparar): copia del caballo
	    del establo (CaballoMontura); no come, solo respira, mira a los lados y mueve la cola.
	    Si el jinete aun tiene el caballo de bloques del GLB, se mueve la pieza ColaCaballo.
	  - Monturas de los jugadores (etiqueta "MonturaJugador", SistemaMontura): patas al paso, trote y galope
	    segun la velocidad horizontal (AssemblyLinearVelocity, que replica la fisica del jinete), cuerpo que
	    sube y baja, cabeza que cabecea al galope y cola levantada al correr. Parado: respira, mira y mueve
	    la cola como el del jinete.
	Todos los modelos deben tener ModelStreamingMode = Atomic (StreamingEnabled esta activo) para que
	lleguen al cliente con todos sus huesos cuando aparece la etiqueta.
	Se escribe Bone.CFrame / BasePart.CFrame solo en este cliente; el servidor no ve nada.
	Solo se anima a <= DISTANCIA studs de la camara.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DISTANCIA = 140

-- Pose de comer (grados). CUELLO_COMER / CABEZA_COMER son el respaldo si el raycast no encuentra el heno
-- (aun sin cargar por el streaming).
local CUELLO_COMER = 72
local CABEZA_COMER = 30
local CUELLO_MIN, CUELLO_MAX = 35, 110
local CABEZA_MIN, CABEZA_MAX = -40, 45
-- El hocico acaba 12 grados por delante de la vertical (pastando)
local HOCICO_VERTICAL = math.rad(12)
-- Hocico: esquina delantera-inferior de la cabeza, en fracciones de Size (X = largo hacia la cabeza,
-- Y = alto) desde el centro de la malla. Medido con raycasts en Studio sobre la malla del establo.
local HOCICO = Vector2.new(0.48, 0.21)
local HOLGURA_HOCICO = 0.08 -- studs sobre el heno

local rad, sin, cos, clamp = math.rad, math.sin, math.cos, math.clamp

local function suave(x: number): number
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function horizontal(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-4 then h.Unit else Vector3.zAxis
end

--------------------------------------------------------------------------------
-- Caballos con huesos
--------------------------------------------------------------------------------

-- lat / arriba: ejes "derecha del caballo" y "vertical del mundo" en el espacio local del hueso en reposo
type Hueso = { hueso: Bone, reposo: CFrame, lat: Vector3, arriba: Vector3 }

type Establo = {
	modelo: Model,
	malla: BasePart,
	cuello: Hueso,
	cabeza: Hueso,
	cola1: Hueso?,
	cola2: Hueso?,
	cuerpo: Hueso?,
	patas: { Hueso }, -- FL, FR, BL, BR (solo monturas de jugador)
	lateral: Vector3, -- eje "derecha" del caballo en mundo (en reposo)
	frente: Vector3,
	signoBajar: number,
	signoPata: number, -- giro sobre "lat" que adelanta el casco
	modo: string, -- "establo" (come) | "jinete" (quieto) | "montura" (camina segun su velocidad)
	fase: number,
	estado: string,
	tEstado: number,
	durEstado: number,
	coletazo: number,
	-- comer (solo establo)
	posCuello: Vector3,
	relCabeza: Vector3,
	relHocico: Vector3,
	cuelloComer: number?, -- grados calculados con raycast (nil = aun no)
	cabezaComer: number?,
	ultimoIntento: number,
	-- marcha (solo monturas)
	paso: number, -- fase de la zancada (rad)
	marcha: number, -- 0 parado .. 1 galope (suavizado)
	velocidad: number, -- studs/s (suavizada)
}

local establos: { [Model]: Establo } = {}

-- Devuelve true si el modelo tiene un caballo con huesos (y queda registrado)
local function registrarEstablo(modelo: Instance, modo: string): boolean
	if not modelo:IsA("Model") then
		return false
	end
	if establos[modelo] then
		return true
	end
	local function b(nombre: string): Bone?
		local x = modelo:FindFirstChild(nombre, true)
		return if x and x:IsA("Bone") then x else nil
	end
	local cuello, cabeza = b("neck"), b("head")
	local patI, patD = b("leg_FL"), b("leg_FR")
	if not (cuello and cabeza and patI and patD) then
		return false
	end
	local malla = cuello:FindFirstAncestorWhichIsA("BasePart")
	if not malla then
		return false
	end
	local lateral = (patD.WorldPosition - patI.WorldPosition).Unit
	-- Frente: la cabeza en el eje largo (X) de la malla (el importador puede invertirlo)
	local sx = if malla.CFrame:PointToObjectSpace(cabeza.WorldPosition).X >= 0 then 1 else -1
	local frente = horizontal(malla.CFrame.RightVector * sx)

	-- Se toma la pose de reposo tal cual esta (Transform en identidad, sin animaciones locales previas)
	local function h(x: Bone?): Hueso?
		if not x then
			return nil
		end
		local mundo = x.WorldCFrame
		return {
			hueso = x,
			reposo = x.CFrame,
			lat = mundo:VectorToObjectSpace(lateral),
			arriba = mundo:VectorToObjectSpace(Vector3.yAxis),
		}
	end

	-- Signo de giro que hace bajar la cabeza
	local v = cabeza.WorldPosition - cuello.WorldPosition
	local prueba = CFrame.fromAxisAngle(lateral, 0.3):VectorToWorldSpace(v)
	local signo = if prueba.Y < v.Y then 1 else -1
	-- Signo de giro que adelanta la pata (el casco esta debajo del hueso)
	local casco = CFrame.fromAxisAngle(lateral, 0.3):VectorToWorldSpace(Vector3.new(0, -1, 0))
	local signoPata = if casco:Dot(frente) > 0 then 1 else -1

	local patas: { Hueso } = {}
	if modo == "montura" then
		for _, nombre in ipairs({ "leg_FL", "leg_FR", "leg_BL", "leg_BR" }) do
			local hp = h(b(nombre))
			if hp then
				table.insert(patas, hp)
			end
		end
	end

	local tam = malla.Size
	local hocico = malla.Position + frente * (HOCICO.X * tam.X) + Vector3.yAxis * (HOCICO.Y * tam.Y)

	establos[modelo] = {
		modelo = modelo,
		malla = malla,
		cuello = h(cuello) :: Hueso,
		cabeza = h(cabeza) :: Hueso,
		cola1 = h(b("tail1")),
		cola2 = h(b("tail2")),
		cuerpo = if modo == "montura" then h(b("body")) else nil,
		patas = patas,
		lateral = lateral,
		frente = frente,
		signoBajar = signo,
		signoPata = signoPata,
		modo = modo,
		fase = math.random() * 10,
		estado = "mirar",
		tEstado = 0,
		durEstado = 2 + math.random() * 3,
		coletazo = 0,
		posCuello = cuello.WorldPosition,
		relCabeza = cabeza.WorldPosition - cuello.WorldPosition,
		relHocico = hocico - cabeza.WorldPosition,
		cuelloComer = nil,
		cabezaComer = nil,
		ultimoIntento = -math.huge,
		paso = math.random() * math.pi * 2,
		marcha = 0,
		velocidad = 0,
	}
	return true
end

local function quitarEstablo(modelo: Instance)
	local e = establos[modelo :: Model]
	if e then
		local lista = { e.cuello, e.cabeza, e.cola1, e.cola2, e.cuerpo }
		for _, p in ipairs(e.patas) do
			table.insert(lista, p)
		end
		for _, hx in pairs(lista) do
			if hx and hx.hueso.Parent then
				hx.hueso.CFrame = hx.reposo
			end
		end
	end
	establos[modelo :: Model] = nil
end

-- Pose de comer (grados de cuello y de cabeza) con la que el hocico llega al heno. nil si aun no hay nada
-- debajo. Para cada angulo de cuello la cabeza se gira lo justo para que el hocico apunte casi en vertical.
local function calcularPoseComer(e: Establo): (number?, number?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluir: { Instance } = { e.modelo }
	for _, jugador in ipairs(Players:GetPlayers()) do
		if jugador.Character then
			table.insert(excluir, jugador.Character)
		end
	end
	params.FilterDescendantsInstances = excluir
	params.IgnoreWater = true
	-- Angulo (bajo la horizontal) con el que apunta el hocico en reposo y giro total que lo deja vertical
	local alfa = math.atan2(-e.relHocico.Y, e.relHocico:Dot(e.frente))
	local giroTotal = math.pi / 2 - alfa - HOCICO_VERTICAL
	local function cabezaPara(cuello: number): number
		return clamp(giroTotal - cuello, rad(CABEZA_MIN), rad(CABEZA_MAX))
	end
	local function hocicoCon(cuello: number): Vector3
		local r1 = CFrame.fromAxisAngle(e.lateral, e.signoBajar * cuello)
		local r2 = CFrame.fromAxisAngle(e.lateral, e.signoBajar * (cuello + cabezaPara(cuello)))
		return e.posCuello + r1:VectorToWorldSpace(e.relCabeza) + r2:VectorToWorldSpace(e.relHocico)
	end
	local anterior: number? = nil -- margen (hocico - objetivo) del grado anterior
	for grados = CUELLO_MIN, CUELLO_MAX do
		local p = hocicoCon(rad(grados))
		local hit = workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), params)
		if hit then
			local margen = p.Y - (hit.Position.Y + HOLGURA_HOCICO)
			if margen <= 0 then
				-- Interpolacion entre el grado anterior (aun por encima) y este (ya toca)
				local cuello = if anterior and anterior > 0 then grados - 1 + anterior / (anterior - margen) else grados
				return cuello, math.deg(cabezaPara(rad(cuello)))
			end
			anterior = margen
		end
	end
	return nil, nil
end

-- Maquina de estados: mirar -> bajar -> comer -> subir -> mirar
local function siguienteEstado(e: Establo)
	if e.modo ~= "establo" then
		e.estado, e.durEstado = "mirar", 4 + math.random() * 4
	elseif e.estado == "mirar" then
		e.estado, e.durEstado = "bajar", 1.4
		-- El heno puede llegar mas tarde que el caballo (StreamingEnabled): se reintenta hasta encontrarlo
		if not e.cuelloComer and os.clock() - e.ultimoIntento > 2 then
			e.ultimoIntento = os.clock()
			e.cuelloComer, e.cabezaComer = calcularPoseComer(e)
		end
	elseif e.estado == "bajar" then
		e.estado, e.durEstado = "comer", 3.5 + math.random() * 4
	elseif e.estado == "comer" then
		-- a veces sigue comiendo un poco mas antes de levantar la cabeza
		if math.random() < 0.3 then
			e.estado, e.durEstado = "comer", 2 + math.random() * 2
		else
			e.estado, e.durEstado = "subir", 1.6
		end
	else
		e.estado, e.durEstado = "mirar", 3 + math.random() * 5
	end
	e.tEstado = 0
end

local function poner(hx: Hueso, eje: Vector3, angulo: number, extra: CFrame?)
	local cf = hx.reposo * CFrame.fromAxisAngle(eje, angulo)
	hx.hueso.CFrame = if extra then cf * extra else cf
end

local function animarCola(e: Establo, t: number, dt: number, alzada: number)
	local c1, c2 = e.cola1, e.cola2
	if not c1 then
		return
	end
	local f = e.fase
	if e.coletazo <= 0 and math.random() < dt * 0.12 then
		e.coletazo = 1
	end
	local golpe = 0
	if e.coletazo > 0 then
		e.coletazo = math.max(0, e.coletazo - dt * 1.3)
		golpe = rad(28) * sin((1 - e.coletazo) * math.pi * 3) * e.coletazo
	end
	local amplitud = 1 - 0.6 * alzada -- al galope la cola va levantada y se mueve menos de lado
	local vaiven = (rad(12) * sin(t * 1.6 + f) + golpe) * amplitud
	-- alzada: la cola se levanta. El mismo giro que baja la cabeza (delante del cuello) sube la cola (detras
	-- del cuerpo), como un balancin: por eso lleva el mismo signo signoBajar.
	local levantar = CFrame.fromAxisAngle(c1.lat, rad(4) * sin(t * 0.9 + f) + e.signoBajar * rad(38) * alzada)
	poner(c1, c1.arriba, vaiven, levantar)
	if c2 then
		poner(c2, c2.arriba, (rad(16) * sin(t * 1.6 + f - 0.9) + golpe * 0.6) * amplitud, CFrame.fromAxisAngle(c2.lat, e.signoBajar * rad(20) * alzada))
	end
end

local function animarEstablo(e: Establo, t: number, dt: number)
	e.tEstado += dt
	if e.tEstado >= e.durEstado then
		siguienteEstado(e)
	end
	local p = e.tEstado / e.durEstado
	local f = e.fase

	-- Cuanto baja la cabeza (0 = arriba, 1 = en la paja)
	local bajada
	if e.estado == "bajar" then
		bajada = suave(p)
	elseif e.estado == "comer" then
		bajada = 1
	elseif e.estado == "subir" then
		bajada = 1 - suave(p)
	else
		bajada = 0
	end

	local s = e.signoBajar
	local cuelloAng = rad(e.cuelloComer or CUELLO_COMER) * bajada
	local cabezaAng = rad(e.cabezaComer or CABEZA_COMER) * bajada
	local giroLado = 0

	if e.estado == "comer" then
		-- masticar: cabeceo corto y rapido + tirones para arrancar paja (siempre hacia arriba: el hocico no
		-- baja de la altura calculada)
		cabezaAng -= rad(3) * (0.5 + 0.5 * sin(t * 9 + f)) + rad(3) * math.max(0, sin(t * 1.7 + f)) ^ 6
		cuelloAng -= rad(2) * (0.5 + 0.5 * sin(t * 2.3 + f))
	elseif e.estado == "mirar" then
		-- de pie: respira y mira un poco a los lados
		cuelloAng += rad(2) * sin(t * 1.1 + f)
		cabezaAng += rad(3) * sin(t * 0.7 + f * 2)
		giroLado = rad(10) * sin(t * 0.35 + f)
	end

	poner(e.cuello, e.cuello.lat, s * cuelloAng)
	-- cabeceo + giro lateral de la cabeza
	local giro = if giroLado ~= 0 then CFrame.fromAxisAngle(e.cabeza.arriba, giroLado) else nil
	poner(e.cabeza, e.cabeza.lat, s * cabezaAng, giro)

	animarCola(e, t, dt, 0)
end

-- Montura de jugador: patas segun la velocidad horizontal
local function animarMontura(e: Establo, t: number, dt: number)
	local v = e.malla.AssemblyLinearVelocity
	local objetivo = Vector3.new(v.X, 0, v.Z).Magnitude
	e.velocidad += (objetivo - e.velocidad) * math.min(1, dt * 8)
	local vel = e.velocidad
	local largo = math.max(4, e.malla.Size.X)
	-- 0 parado .. ~0.3 paso (14) .. ~0.7 trote (30) .. 1 galope (44), ConfigMontura
	local marchaObjetivo = clamp(vel / 44, 0, 1)
	e.marcha += (marchaObjetivo - e.marcha) * math.min(1, dt * 5)
	local m = e.marcha
	-- Zancada: mas larga cuanto mas rapido (0.8 largos de caballo al paso, 1.5 al galope) para que las patas
	-- no se vuelvan un borron
	e.paso = (e.paso + vel * dt * (2 * math.pi) / (largo * (0.8 + 0.7 * m))) % (2 * math.pi)
	local fase = e.paso
	local galope = clamp((vel - 34) / 8, 0, 1)
	local amp = rad(6 + 24 * m) * clamp(vel / 3, 0, 1)
	-- Trote: diagonales (FL+BR / FR+BL). Galope: manos casi juntas y pies juntos, a contratiempo.
	local desfases = {
		{ 0, 0 }, -- FL
		{ math.pi, 0.55 }, -- FR
		{ math.pi, math.pi + 0.2 }, -- BL
		{ 0, math.pi + 0.75 }, -- BR
	}
	for i, pata in ipairs(e.patas) do
		local d = desfases[i]
		local desfase = d[1] + (d[2] - d[1]) * galope
		local ang = amp * sin(fase + desfase)
		poner(pata, pata.lat, e.signoPata * ang)
	end
	-- Cuerpo: dos rebotes por zancada
	local cuerpo = e.cuerpo
	if cuerpo then
		local rebote = 0.012 * largo * m * (0.5 + 0.5 * cos(2 * fase))
		local cabeceo = rad(2.5) * galope * sin(fase)
		cuerpo.hueso.CFrame = cuerpo.reposo * CFrame.new(cuerpo.arriba * rebote) * CFrame.fromAxisAngle(cuerpo.lat, cabeceo)
	end
	-- Cabeza y cuello: parado mira a los lados; en marcha cabecea con la zancada
	local f = e.fase
	local s = e.signoBajar
	local quieto = 1 - clamp(vel / 4, 0, 1)
	local cuelloAng = rad(2) * sin(t * 1.1 + f) * quieto + (rad(5) * m + rad(6) * galope * sin(fase + 0.6))
	local cabezaAng = rad(3) * sin(t * 0.7 + f * 2) * quieto - rad(8) * m * (1 - galope) + rad(4) * galope * sin(fase + 1.2)
	local giroLado = rad(10) * sin(t * 0.35 + f) * quieto
	poner(e.cuello, e.cuello.lat, s * cuelloAng)
	poner(e.cabeza, e.cabeza.lat, s * cabezaAng, if giroLado ~= 0 then CFrame.fromAxisAngle(e.cabeza.arriba, giroLado) else nil)
	animarCola(e, t, dt, m)
end

--------------------------------------------------------------------------------
-- Caballo de bloques del GLB (pieza ColaCaballo)
--------------------------------------------------------------------------------

type Cola = {
	pieza: BasePart,
	reposo: CFrame,
	enganche: Vector3, -- punto de giro en espacio local de la pieza
	ultimo: CFrame,
	fase: number,
}

local colas: { [Model]: Cola } = {}

local function registrarJinete(modelo: Instance)
	if not modelo:IsA("Model") or colas[modelo] then
		return
	end
	-- Montura con huesos (copia del caballo del establo)
	if registrarEstablo(modelo, "jinete") then
		return
	end
	local cola = modelo:FindFirstChild("ColaCaballo", true)
	local cuerpo = modelo:FindFirstChild("CuerpoCaballo", true)
	if not (cola and cola:IsA("BasePart") and cuerpo and cuerpo:IsA("BasePart")) then
		return
	end
	-- Enganche: extremo del eje largo de la cola mas cercano al cuerpo
	local tam = cola.Size
	local ejeLargo = if tam.Y >= tam.X and tam.Y >= tam.Z
		then Vector3.yAxis * tam.Y / 2
		elseif tam.Z >= tam.X then Vector3.zAxis * tam.Z / 2
		else Vector3.xAxis * tam.X / 2
	local a, b = cola.CFrame:PointToWorldSpace(ejeLargo), cola.CFrame:PointToWorldSpace(-ejeLargo)
	local enganche = if (a - cuerpo.Position).Magnitude < (b - cuerpo.Position).Magnitude then ejeLargo else -ejeLargo
	colas[modelo] = {
		pieza = cola,
		reposo = cola.CFrame,
		enganche = enganche,
		ultimo = cola.CFrame,
		fase = math.random() * 10,
	}
end

local function quitarJinete(modelo: Instance)
	quitarEstablo(modelo)
	local c = colas[modelo :: Model]
	if c and c.pieza.Parent then
		c.pieza.CFrame = c.reposo
	end
	colas[modelo :: Model] = nil
end

local function animarColaBloques(c: Cola, t: number)
	-- Si el servidor ha movido el modelo, tomar la nueva pose como reposo
	if c.pieza.CFrame ~= c.ultimo then
		c.reposo = c.pieza.CFrame
	end
	local pivote = c.reposo:PointToWorldSpace(c.enganche)
	local giro = rad(14) * sin(t * 1.5 + c.fase) + rad(6) * sin(t * 3.7 + c.fase * 1.3)
	local cf = CFrame.new(pivote) * CFrame.fromAxisAngle(Vector3.yAxis, giro) * CFrame.new(-pivote) * c.reposo
	c.pieza.CFrame = cf
	c.ultimo = cf
end

--------------------------------------------------------------------------------

local function conectar(etiqueta: string, alta: (Instance) -> (), baja: (Instance) -> ())
	for _, m in ipairs(CollectionService:GetTagged(etiqueta)) do
		task.spawn(alta, m)
	end
	CollectionService:GetInstanceAddedSignal(etiqueta):Connect(alta)
	CollectionService:GetInstanceRemovedSignal(etiqueta):Connect(baja)
end

local function registrarComedor(modelo: Instance)
	registrarEstablo(modelo, "establo")
end

-- Las monturas llegan enteras (Atomic) pero pueden etiquetarse un frame antes de emparentarse
local function registrarMontura(modelo: Instance)
	if not registrarEstablo(modelo, "montura") then
		task.delay(0.25, function()
			if modelo.Parent and CollectionService:HasTag(modelo, "MonturaJugador") then
				registrarEstablo(modelo, "montura")
			end
		end)
	end
end

conectar("CaballoEstablo", registrarComedor, quitarEstablo)
conectar("JineteCaballo", registrarJinete, quitarJinete)
conectar("MonturaJugador", registrarMontura, quitarEstablo)

-- Respaldo por nombre si el caballo del establo no tiene etiqueta
local porNombre = workspace:FindFirstChild("Caballo")
if porNombre then
	registrarComedor(porNombre)
end

local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += dt
	local camara = workspace.CurrentCamera
	if not camara then
		return
	end
	local pos = camara.CFrame.Position

	for modelo, e in pairs(establos) do
		if not e.malla.Parent or not modelo:IsDescendantOf(workspace) then
			establos[modelo] = nil
		elseif (e.malla.Position - pos).Magnitude <= DISTANCIA then
			if e.modo == "montura" then
				animarMontura(e, t, dt)
			else
				animarEstablo(e, t, dt)
			end
		end
	end

	for modelo, c in pairs(colas) do
		if not c.pieza.Parent or not modelo:IsDescendantOf(workspace) then
			colas[modelo] = nil
		elseif (c.pieza.Position - pos).Magnitude <= DISTANCIA then
			animarColaBloques(c, t)
		end
	end
end)
