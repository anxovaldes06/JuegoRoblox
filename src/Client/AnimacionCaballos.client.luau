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
	    (2026-12-23) MARCHA NUEVA: tres aires de verdad en lugar de un seno por pata. Paso (4 tiempos, lateral),
	    trote (2 tiempos, diagonales) y galope (pies, manos y suspension), con transiciones suaves entre ellos.
	    Cada pata tiene APOYO (el casco va pegado al suelo hacia atras a velocidad constante) y VUELO (se recoge
	    y se adelanta); el cuerpo bota y cabecea a contratiempo sin arrastrar los cascos, se inclina en las curvas,
	    frena sentandose atras y el jinete acompana el ritmo con la cintura.
	  - (2026-12-23) GESTOS en reposo para todos: respiracion, descansar una pata trasera, escarbar con la mano y
	    sacudir la cabeza. El caballo del Caballero Jinete no mueve el cuerpo (lleva encima al NPC, que es fijo).
	Todos los modelos deben tener ModelStreamingMode = Atomic (StreamingEnabled esta activo) para que
	lleguen al cliente con todos sus huesos cuando aparece la etiqueta.
	Se escribe Bone.CFrame / BasePart.CFrame solo en este cliente; el servidor no ve nada.
	Solo se anima a <= DISTANCIA studs de la camara.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ConfigMontura = require(ReplicatedStorage:WaitForChild("ConfigMontura"))
local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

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
type Hueso = { hueso: Bone, reposo: CFrame, lat: Vector3, arriba: Vector3, adelante: Vector3 }

type Establo = {
	modelo: Model,
	malla: BasePart,
	cuello: Hueso,
	cabeza: Hueso,
	cola1: Hueso?,
	cola2: Hueso?,
	cuerpo: Hueso?,
	patas: { Hueso }, -- FL, FR, BL, BR
	gesto: string, -- "" | "descansar" | "escarbar" | "sacudir" (en reposo)
	tGesto: number,
	pataGesto: number, -- indice en patas
	proximoGesto: number, -- s que faltan para el siguiente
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
	paso: number, -- fase de la zancada (0..1)
	marcha: number, -- 0 parado .. 1 galope (suavizado)
	aceleracion: number, -- studs/s^2 (suavizada; negativa = frena)
	giro: number, -- rad/s de giro (suavizado; + izquierda)
	jinete: Model?, -- personaje que lo monta (para que acompane el ritmo)
	velocidad: number, -- studs/s (suavizada)
	-- salto (solo monturas, 2026-12-05)
	aire: boolean, -- en pleno salto o caida
	bajando: boolean, -- ya paso el punto mas alto
	tAire: number, -- s en el aire (tope de seguridad)
	salto: number, -- 0 en el suelo .. 1 pose de salto (suavizado)
	subida: number, -- -1 cayendo .. +1 subiendo (suavizado)
	impacto: number, -- 1 al aterrizar .. 0 (amortiguacion de la caida)
	-- (2026-12-12) altura real sobre el suelo solido (monturas): RaizMontura y su altura de reposo (AlturaRaiz)
	raiz: BasePart?,
	alturaReposo: number?,
	paramsSuelo: RaycastParams?,
	refrescoSuelo: number,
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
			adelante = mundo:VectorToObjectSpace(frente),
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
	for _, nombre in ipairs({ "leg_FL", "leg_FR", "leg_BL", "leg_BR" }) do
		local hp = h(b(nombre))
		if hp then
			table.insert(patas, hp)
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
		cuerpo = if modo ~= "jinete" then h(b("body")) else nil,
		patas = patas,
		gesto = "",
		tGesto = 0,
		pataGesto = 3,
		proximoGesto = 3 + math.random() * 5,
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
		paso = math.random(),
		marcha = 0,
		aceleracion = 0,
		giro = 0,
		jinete = nil,
		velocidad = 0,
		aire = false,
		bajando = false,
		tAire = 0,
		salto = 0,
		subida = 0,
		impacto = 0,
		raiz = (function(): BasePart?
			local r = if modo == "montura" then modelo:FindFirstChild("RaizMontura") else nil
			return if r and r:IsA("BasePart") then r else nil
		end)(),
		alturaReposo = (function(): number?
			local a = modelo:GetAttribute("AlturaRaiz")
			return if type(a) == "number" then a else nil
		end)(),
		paramsSuelo = nil,
		refrescoSuelo = 0,
	}
	return true
end

local FUENTE_RITMO = "monturaRitmo" -- fuente de AnimacionJugador: la cintura del jinete sigue la zancada
local function soltarJinete(e: Establo)
	if e.jinete and e.jinete.Parent then
		AnimacionJugador.limpiarFuente(e.jinete, FUENTE_RITMO)
	end
	e.jinete = nil
end

local function quitarEstablo(modelo: Instance)
	local e = establos[modelo :: Model]
	if e then
		soltarJinete(e)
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

-- Igual, pero ademas sube `alza` studs el hueso por la vertical del mundo (recoger una pata, botar el cuerpo)
local function ponerAlzado(hx: Hueso, angulo: number, alza: number)
	hx.hueso.CFrame = hx.reposo * CFrame.new(hx.arriba * alza) * CFrame.fromAxisAngle(hx.lat, angulo)
end

-- GESTOS EN REPOSO (2026-12-23). `peso` = 1 parado .. 0 en marcha. Devuelve el giro extra de la cabeza (sacudida),
-- el cabeceo extra del cuello y, por pata, angulo (+ adelanta) y alzada.
local GESTOS = { descansar = 6.5, escarbar = 2.4, sacudir = 1.1 } :: { [string]: number }
local function animarGesto(e: Establo, t: number, dt: number, peso: number, permitido: boolean): (number, number, number, number)
	if e.gesto == "" then
		if not permitido or peso < 0.95 then
			return 0, 0, 0, 0
		end
		e.proximoGesto -= dt
		if e.proximoGesto <= 0 then
			local x = math.random()
			local nuevo: string = if x < 0.5 then "descansar" elseif x < 0.75 then "sacudir" else "escarbar"
			e.gesto = nuevo
			e.tGesto = 0
			e.pataGesto = if nuevo == "escarbar" then math.random(1, 2) else math.random(3, 4)
		end
		return 0, 0, 0, 0
	end
	-- Si echa a andar (o baja a comer) a mitad de un gesto, este acaba enseguida
	e.tGesto += dt * (if permitido and peso > 0.95 then 1 else 6)
	local dur = GESTOS[e.gesto]
	local p = e.tGesto / dur
	if p >= 1 then
		e.gesto = ""
		e.proximoGesto = 4 + math.random() * 7
		return 0, 0, 0, 0
	end
	local gesto: string = e.gesto
	local w = suave(p * 5) * suave((1 - p) * 5) * peso
	if gesto == "sacudir" then
		local fuerza = sin(p * math.pi) * peso
		return rad(20) * sin(p * math.pi * 7) * fuerza, rad(9) * fuerza, 0, 0
	elseif gesto == "escarbar" then
		-- tres zarpazos: la mano se adelanta recogida y rasca hacia atras pegada al suelo
		local c = (p * 3) % 1
		local ang = if c < 0.45 then suave(c / 0.45) else 1 - suave((c - 0.45) / 0.55)
		local alza = if c < 0.45 then sin(c / 0.45 * math.pi) else 0
		return 0, rad(10) * w, rad(24) * ang * w, 0.32 * alza * w
	end
	return 0, rad(3) * w, rad(9) * w, 0.12 * w + 0.02 * sin(t * 2) * w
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

	-- (2026-12-23) Cuerpo y patas: respira cargando el peso de un lado a otro, adelanta una mano para llegar a la
	-- paja y, de pie, algun gesto. El cuerpo se mueve sin arrastrar los cascos.
	local sacudida, cabeceo, angGesto, alzaGesto = animarGesto(e, t, dt, 1, e.estado == "mirar")
	giroLado += sacudida
	cuelloAng += cabeceo
	local respira = 0.035 * sin(t * 1.3 + f)
	local cuerpo = e.cuerpo
	if cuerpo then
		cuerpo.hueso.CFrame = cuerpo.reposo * CFrame.new(cuerpo.arriba * respira)
	else
		respira = 0
	end
	for i, pata in ipairs(e.patas) do
		local ang, alza = 0, -respira
		if i == 1 then
			ang += rad(9) * bajada
		elseif i == 2 then
			ang -= rad(4) * bajada
		end
		if i == e.pataGesto then
			ang += angGesto
			alza += alzaGesto
		end
		ponerAlzado(pata, e.signoPata * ang, alza)
	end

	poner(e.cuello, e.cuello.lat, s * cuelloAng)
	-- cabeceo + giro lateral de la cabeza
	local giro = if giroLado ~= 0 then CFrame.fromAxisAngle(e.cabeza.arriba, giroLado) else nil
	poner(e.cabeza, e.cabeza.lat, s * cabezaAng, giro)

	animarCola(e, t, dt, 0)
end

-- Salto (2026-12-05): se deduce de la velocidad vertical, que replica la fisica del jinete (ControlMontura le da
-- VEL_SALTO = 42 hacia arriba). Entra en el aire con mas de UMBRAL_SALTO studs/s hacia arriba (o cayendo de un
-- desnivel) y sale al volver a apoyarse despues de haber bajado: subir una cuesta al galope (vy < 15) no cuenta.
local UMBRAL_SALTO = 18
local SONIDO_CASCOS = "rbxasset://sounds/action_jump_land.mp3"
local TEXTURA_POLVO = "rbxasset://textures/particles/smoke_main.dds"

-- Al caer: golpe de cascos y polvo bajo el caballo (local a cada cliente)
local function aterrizaje(e: Establo)
	local tam = e.malla.Size
	local base = e.malla.Position - Vector3.new(0, tam.Y * 0.45, 0)
	local p = Instance.new("Part")
	p.Name = "PolvoSalto"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(base)
	local polvo = Instance.new("ParticleEmitter")
	polvo.Texture = TEXTURA_POLVO
	polvo.Rate = 0
	polvo.Lifetime = NumberRange.new(0.5, 0.9)
	polvo.Speed = NumberRange.new(4, 8)
	polvo.SpreadAngle = Vector2.new(180, 10)
	polvo.Drag = 3
	polvo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 2.6) })
	polvo.Transparency = NumberSequence.new(0.4, 1)
	polvo.Color = ColorSequence.new(Color3.fromRGB(196, 176, 140))
	polvo.Parent = p
	local s = Instance.new("Sound")
	s.SoundId = SONIDO_CASCOS
	s.Volume = 0.55
	s.PlaybackSpeed = 0.8 + math.random() * 0.1
	s.RollOffMaxDistance = 70
	s.Parent = p
	p.Parent = workspace.CurrentCamera or workspace
	polvo:Emit(14)
	s:Play()
	task.delay(1.5, function()
		p:Destroy()
	end)
end

-- (2026-12-12) Elevacion de la montura sobre su altura de reposo (RaizMontura - suelo SOLIDO - AlturaRaiz), o nil si no
-- se puede medir. Con ella la pose de salto solo entra si el caballo esta de verdad en el aire: antes bastaba la
-- velocidad vertical y el muelle de altura de ControlMontura (vy = error x 14, hasta 30) la disparaba en cualquier
-- escalon o pieza decorativa -> patas recogidas hasta 3 s, el caballo "flotando".
local function elevacion(e: Establo): number?
	if e.modo ~= "montura" then
		return nil
	end
	if not e.raiz then
		local r = e.modelo:FindFirstChild("RaizMontura")
		e.raiz = if r and r:IsA("BasePart") then r else nil
	end
	if not e.alturaReposo then
		local a = e.modelo:GetAttribute("AlturaRaiz")
		e.alturaReposo = if type(a) == "number" then a else nil
	end
	local raiz, altura = e.raiz, e.alturaReposo
	if not raiz or not altura or not raiz.Parent then
		return nil
	end
	local ahora = os.clock()
	if not e.paramsSuelo or ahora >= e.refrescoSuelo then
		e.paramsSuelo = ConfigMontura.parametrosSuelo({ e.modelo })
		e.refrescoSuelo = ahora + 0.5 + math.random() * 0.2
	end
	local r = workspace:Raycast(raiz.Position + Vector3.new(0, 2, 0), Vector3.new(0, -(altura + 40), 0), e.paramsSuelo)
	if not r then
		return nil
	end
	return raiz.Position.Y - r.Position.Y - altura
end

local function actualizarSalto(e: Establo, vy: number, dt: number)
	local elev = elevacion(e)
	if not e.aire then
		local despega = if elev
			then elev > ConfigMontura.ALTURA_EN_AIRE and math.abs(vy) > 4
			else vy > UMBRAL_SALTO or vy < -UMBRAL_SALTO * 1.5
		if despega then
			e.aire, e.bajando, e.tAire = true, vy < 0, 0
		end
	else
		e.tAire += dt
		if vy < -6 then
			e.bajando = true
		end
		local apoyado = if elev then elev < ConfigMontura.ALTURA_APOYADO and vy < 2 else e.bajando and vy > -3
		if apoyado or e.tAire > 3 then
			e.aire = false
			e.impacto = 1
			aterrizaje(e)
		end
	end
	e.salto += ((if e.aire then 1 else 0) - e.salto) * math.min(1, dt * (if e.aire then 16 else 12))
	e.subida += (clamp(vy / 40, -1, 1) - e.subida) * math.min(1, dt * 10)
	e.impacto = math.max(0, e.impacto - dt * 3)
end

-- Poses clave del salto (grados). Como un caballo real sobre un obstaculo:
--   despegue: manos recogidas arriba, pies estirados atras empujando, pecho alto, cabeza arriba;
--   cima:     "bascula": cuello estirado hacia delante y abajo, manos plegadas, pies siguiendo, cuerpo plano;
--   bajada:   manos estiradas por delante para recibir el suelo, pies recogidos bajo el cuerpo, pecho bajo y
--             cabeza que sube para equilibrar.
-- manos/pies: + adelanta el casco; cuerpo: + levanta el pecho; cuello: + lo baja/estira; cabeza: + hocico abajo.
type PoseSalto = { manos: number, pies: number, cuerpo: number, cuello: number, cabeza: number, cola: number }
local DESPEGUE: PoseSalto = { manos = 62, pies = -42, cuerpo = 16, cuello = 4, cabeza = -4, cola = 0.8 }
local CIMA: PoseSalto = { manos = 48, pies = -18, cuerpo = 0, cuello = 20, cabeza = 6, cola = 1 }
local BAJADA: PoseSalto = { manos = 22, pies = 18, cuerpo = -10, cuello = 6, cabeza = -10, cola = 0.6 }

-- Valor de la pose segun la subida (-1 cayendo .. 0 cima .. +1 subiendo)
local function poseSalto(campo: string, sube: number): number
	local cima = (CIMA :: any)[campo]
	if sube >= 0 then
		return cima + ((DESPEGUE :: any)[campo] - cima) * sube
	end
	return cima + ((BAJADA :: any)[campo] - cima) * -sube
end

-- AIRES (2026-12-23). Desfase de cada pata (FL, FR, BL, BR) en fracciones de zancada; los valores de un aire y del
-- siguiente estan elegidos cerca para que la transicion sea un cambio de ritmo y no un tropezon.
--   apoyo = parte de la zancada con el casco en el suelo; amp = grados; alza = studs que se recoge la pata en vuelo;
--   zancada = largos de caballo por ciclo.
type Aire = { desfase: { number }, apoyo: number, amp: number, alza: number, zancada: number }
local PASO: Aire = { desfase = { 0.25, 0.75, 1, 0.5 }, apoyo = 0.62, amp = 18, alza = 0.3, zancada = 0.85 }
local TROTE: Aire = { desfase = { 0.25, 0.75, 0.75, 0.25 }, apoyo = 0.48, amp = 25, alza = 0.55, zancada = 1.3 }
local GALOPE: Aire = { desfase = { 0.17, 0.3, 0.75, -0.13 }, apoyo = 0.3, amp = 37, alza = 0.7, zancada = 1.8 }

local function mezclar(a: number, b: number, c: number, aTrote: number, aGalope: number): number
	local x = a + (b - a) * aTrote
	return x + (c - x) * aGalope
end

-- Pata en la fase `f` (0..1): x = +1 casco delante .. -1 detras; alza = 0 apoyada .. 1 recogida
local function cicloPata(f: number, apoyo: number): (number, number)
	if f < apoyo then
		return 1 - 2 * f / apoyo, 0
	end
	local k = (f - apoyo) / (1 - apoyo)
	return -cos(k * math.pi), sin(k * math.pi)
end

-- El jinete acompana: se echa adelante al galopar, bota con la zancada y compensa el salto
local function ritmoJinete(e: Establo, inclinar: number, ladeo: number)
	local asiento = e.modelo:FindFirstChild("AsientoMontura", true)
	local hum = if asiento and asiento:IsA("Seat") then asiento.Occupant else nil
	local personaje = if hum then hum.Parent else nil
	if personaje ~= e.jinete then
		soltarJinete(e)
		e.jinete = if personaje and personaje:IsA("Model") then personaje else nil
	end
	if e.jinete then
		AnimacionJugador.establecer(e.jinete, FUENTE_RITMO, "Cintura", CFrame.Angles(inclinar, 0, ladeo))
	end
end

-- Montura de jugador: patas segun la velocidad horizontal (y pose de salto en el aire)
local function animarMontura(e: Establo, t: number, dt: number)
	local v = e.malla.AssemblyLinearVelocity
	actualizarSalto(e, v.Y, dt)
	local s0 = e.salto
	local sube = e.subida
	local anterior = e.velocidad
	e.velocidad += (Vector3.new(v.X, 0, v.Z).Magnitude - e.velocidad) * math.min(1, dt * 8)
	local vel = e.velocidad
	e.aceleracion += ((vel - anterior) / math.max(dt, 1e-3) - e.aceleracion) * math.min(1, dt * 7)
	e.giro += (clamp(e.malla.AssemblyAngularVelocity.Y, -4, 4) - e.giro) * math.min(1, dt * 7)
	local largo = math.max(4, e.malla.Size.X)
	local escala = largo / 9 -- la montura mide ~9 studs de largo: las alzadas estan medidas para ella
	-- 0 parado .. ~0.3 paso (14) .. ~0.7 trote (30) .. 1 galope (44), ConfigMontura
	e.marcha += (clamp(vel / 44, 0, 1) - e.marcha) * math.min(1, dt * 5)
	local m = e.marcha
	local aTrote = suave((vel - 16) / 8)
	local aGalope = suave((vel - 33) / 7)
	-- Al girar en el sitio tambien da pasos
	local andar = math.max(vel, math.abs(e.giro) * 2.6)
	local mueve = clamp(andar / 3.5, 0, 1)
	e.paso = (e.paso + andar * dt / (largo * mezclar(PASO.zancada, TROTE.zancada, GALOPE.zancada, aTrote, aGalope))) % 1
	local z = e.paso
	local apoyo = mezclar(PASO.apoyo, TROTE.apoyo, GALOPE.apoyo, aTrote, aGalope)
	local amp = rad(mezclar(PASO.amp, TROTE.amp, GALOPE.amp, aTrote, aGalope)) * mueve * clamp(0.45 + vel / 20, 0.45, 1)
	local recoge = mezclar(PASO.alza, TROTE.alza, GALOPE.alza, aTrote, aGalope) * mueve * escala
	local suelo = 1 - s0
	local quieto = 1 - clamp(andar / 3, 0, 1)
	local frena = clamp((-e.aceleracion - 14) / 26, 0, 1) * clamp(vel / 10, 0, 1) * suelo
	local imp = suave(e.impacto)
	local dosPi = 2 * math.pi

	-- CUERPO: baja en cada apoyo (dos veces por zancada), al galope cabecea (pecho arriba cuando empujan los pies y
	-- abajo cuando reciben las manos) y en las curvas se inclina hacia dentro
	local bote = (-0.035 * (1 - aTrote) * cos(4 * math.pi * z)
		- 0.09 * aTrote * (1 - aGalope) * cos(4 * math.pi * z)
		- 0.13 * aGalope * cos(4 * math.pi * (z - 0.3))) * mueve * escala
	bote = (bote + 0.03 * sin(t * 1.3 + e.fase) * quieto) * suelo - 0.03 * largo * imp - 0.12 * frena * escala
	local pecho = rad(4.5) * aGalope * cos(dosPi * (z - 0.3)) * suelo + rad(5) * frena
	pecho += rad(poseSalto("cuerpo", sube)) * s0 - rad(4) * imp
	local alabeo = (clamp(-e.giro * vel * 0.0016, -rad(6), rad(6)) + rad(1.6) * (1 - aTrote) * mueve * sin(dosPi * z)) * suelo
	local cuerpo = e.cuerpo
	if cuerpo then
		cuerpo.hueso.CFrame = cuerpo.reposo
			* CFrame.new(cuerpo.arriba * bote)
			* CFrame.fromAxisAngle(cuerpo.lat, -e.signoBajar * pecho)
			* CFrame.fromAxisAngle(cuerpo.adelante, alabeo)
	end

	-- PATAS: ciclo del aire + pose del salto + impacto + gestos. Cuelgan del cuerpo: se les resta su bote para que el
	-- casco no se hunda ni se despegue.
	local sacudida, cabeceoGesto, angGesto, alzaGesto = animarGesto(e, t, dt, quieto * suelo, true)
	local manosAire = rad(poseSalto("manos", sube))
	local piesAire = rad(poseSalto("pies", sube))
	for i, pata in ipairs(e.patas) do
		local delantera = i <= 2
		local desfase = mezclar(PASO.desfase[i], TROTE.desfase[i], GALOPE.desfase[i], aTrote, aGalope)
		local x, alza = cicloPata((z + desfase) % 1, apoyo)
		local ang = amp * x + (if delantera then rad(6) else rad(14)) * frena
		alza = alza * recoge
		if i == e.pataGesto then
			ang += angGesto
			alza += alzaGesto
		end
		if s0 > 0.001 then
			local escalonado = rad(if delantera then 6 else 4) * (if i % 2 == 1 then 1 else -1)
			ang = ang * suelo + ((if delantera then manosAire else piesAire) + escalonado) * s0
			alza = alza * suelo + (if delantera then 0.35 else 0.15) * escala * s0
		end
		ang += (if delantera then rad(-10) else rad(12)) * imp
		ponerAlzado(pata, e.signoPata * ang, alza - bote)
	end

	-- CUELLO Y CABEZA: parado mira a los lados; al paso cabecea dos veces por zancada; al galope se estira y se mueve a
	-- contratiempo del pecho; en las curvas mira hacia dentro y al frenar levanta la cabeza
	local f = e.fase
	local s = e.signoBajar
	local pasea = mueve * (1 - aTrote)
	local cuelloAng = rad(2) * sin(t * 1.1 + f) * quieto
		+ rad(4) * pasea * sin(4 * math.pi * z)
		+ rad(3) * aTrote * (1 - aGalope) * cos(4 * math.pi * z)
		+ aGalope * (rad(13) + rad(7) * cos(dosPi * (z - 0.38)))
		- rad(12) * frena
		+ cabeceoGesto
	local cabezaAng = rad(3) * sin(t * 0.7 + f * 2) * quieto
		- rad(2.5) * pasea * sin(4 * math.pi * z - 0.7)
		- rad(6) * aTrote * (1 - aGalope)
		- aGalope * (rad(8) + rad(4) * cos(dosPi * (z - 0.3)))
		+ rad(8) * frena
	local giroLado = rad(10) * sin(t * 0.35 + f) * quieto + clamp(e.giro * 0.14, -rad(16), rad(16)) + sacudida
	-- Salto: cuello y cabeza segun la fase (bascula en la cima); al aterrizar la cabeza sube para equilibrar
	cuelloAng = cuelloAng * suelo + rad(poseSalto("cuello", sube)) * s0 - rad(8) * imp
	cabezaAng = cabezaAng * suelo + rad(poseSalto("cabeza", sube)) * s0 - rad(6) * imp
	giroLado *= suelo
	poner(e.cuello, e.cuello.lat, s * cuelloAng, CFrame.fromAxisAngle(e.cuello.arriba, giroLado * 0.35))
	poner(e.cabeza, e.cabeza.lat, s * cabezaAng, CFrame.fromAxisAngle(e.cabeza.arriba, giroLado * 0.65))

	-- Cola: levantada al correr y tendida detras en el aire
	animarCola(e, t, dt, math.max(m, poseSalto("cola", sube) * s0))

	-- Jinete: - = hacia delante
	local cintura = -rad(3) * aTrote * (1 - aGalope) * (1 + cos(4 * math.pi * z))
		- aGalope * (rad(11) + rad(5) * cos(dosPi * (z - 0.3)))
	cintura = cintura * suelo - rad(12) * s0 * sube + rad(6) * frena - rad(10) * imp
	ritmoJinete(e, cintura, -alabeo * 0.7)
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
