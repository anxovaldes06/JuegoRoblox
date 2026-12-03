--[[
	AnimacionCaballos (StarterPlayerScripts, LocalScript, sin trafico de red)
	Animacion procedural y local de los caballos:
	  - Caballo del establo (Model con etiqueta "CaballoEstablo", o Workspace.Caballo): malla con huesos
	    root/body/neck/head/tail1/tail2 importada de caballo_armadura_animado.glb.
	    Ciclo: de pie mirando -> baja la cabeza a la paja -> mastica -> levanta la cabeza. La cola se
	    mueve siempre de lado a lado, con algun coletazo de vez en cuando.
	  - Caballo del jinete (etiqueta "JineteCaballo", la pone ModeloJinete.preparar): es una copia del
	    caballo del establo (CaballoMontura); no come, solo respira, mira a los lados y mueve la cola.
	    Si el jinete aun tiene el caballo de bloques del GLB, se mueve la pieza ColaCaballo.
	Ambos modelos deben tener ModelStreamingMode = Atomic (StreamingEnabled esta activo) para que
	lleguen al cliente con todos sus huesos/piezas cuando aparece la etiqueta.
	Se escribe Bone.CFrame / BasePart.CFrame solo en este cliente; el servidor no ve nada.
	Solo se anima a <= DISTANCIA studs de la camara.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local DISTANCIA = 140

-- Pose de comer (grados), ajustada en Studio sobre el caballo del establo
local CUELLO_COMER = 72
local CABEZA_COMER = 30

local rad, sin, clamp = math.rad, math.sin, math.clamp

local function suave(x: number): number
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--------------------------------------------------------------------------------
-- Caballo del establo (huesos)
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
	lateral: Vector3, -- eje "derecha" del caballo en mundo
	signoBajar: number,
	come: boolean, -- false = caballo montado: nunca baja la cabeza a la paja
	fase: number,
	estado: string,
	tEstado: number,
	durEstado: number,
	coletazo: number,
}

local establos: { [Model]: Establo } = {}

-- Devuelve true si el modelo tiene un caballo con huesos (y queda registrado)
local function registrarEstablo(modelo: Instance, come: boolean): boolean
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

	establos[modelo] = {
		modelo = modelo,
		malla = malla,
		cuello = h(cuello) :: Hueso,
		cabeza = h(cabeza) :: Hueso,
		cola1 = h(b("tail1")),
		cola2 = h(b("tail2")),
		lateral = lateral,
		signoBajar = signo,
		come = come,
		fase = math.random() * 10,
		estado = "mirar",
		tEstado = 0,
		durEstado = 2 + math.random() * 3,
		coletazo = 0,
	}
	return true
end

local function quitarEstablo(modelo: Instance)
	local e = establos[modelo :: Model]
	if e then
		for _, h in { e.cuello, e.cabeza, e.cola1, e.cola2 } do
			if h and h.hueso.Parent then
				h.hueso.CFrame = h.reposo
			end
		end
	end
	establos[modelo :: Model] = nil
end

-- Maquina de estados: mirar -> bajar -> comer -> subir -> mirar
local function siguienteEstado(e: Establo)
	if not e.come then
		e.estado, e.durEstado = "mirar", 4 + math.random() * 4
	elseif e.estado == "mirar" then
		e.estado, e.durEstado = "bajar", 1.4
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

local function poner(h: Hueso, eje: Vector3, angulo: number, extra: CFrame?)
	local cf = h.reposo * CFrame.fromAxisAngle(eje, angulo)
	h.hueso.CFrame = if extra then cf * extra else cf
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
	local cuelloAng = rad(CUELLO_COMER) * bajada
	local cabezaAng = rad(CABEZA_COMER) * bajada
	local giroLado = 0

	if e.estado == "comer" then
		-- masticar: cabeceo corto y rapido + tirones para arrancar paja
		cabezaAng += rad(4) * sin(t * 9 + f) + rad(3) * math.max(0, sin(t * 1.7 + f)) ^ 6
		cuelloAng += rad(2.5) * sin(t * 2.3 + f)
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

	-- Cola: vaiven continuo + coletazo de vez en cuando (moscas)
	local c1, c2 = e.cola1, e.cola2
	if c1 then
		if e.coletazo <= 0 and math.random() < dt * 0.12 then
			e.coletazo = 1
		end
		local golpe = 0
		if e.coletazo > 0 then
			e.coletazo = math.max(0, e.coletazo - dt * 1.3)
			golpe = rad(28) * sin((1 - e.coletazo) * math.pi * 3) * e.coletazo
		end
		local vaiven = rad(12) * sin(t * 1.6 + f) + golpe
		poner(c1, c1.arriba, vaiven, CFrame.fromAxisAngle(c1.lat, rad(4) * sin(t * 0.9 + f)))
		if c2 then
			poner(c2, c2.arriba, rad(16) * sin(t * 1.6 + f - 0.9) + golpe * 0.6)
		end
	end
end

--------------------------------------------------------------------------------
-- Caballo del jinete (pieza ColaCaballo)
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
	if registrarEstablo(modelo, false) then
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

local function animarCola(c: Cola, t: number)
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
		alta(m)
	end
	CollectionService:GetInstanceAddedSignal(etiqueta):Connect(alta)
	CollectionService:GetInstanceRemovedSignal(etiqueta):Connect(baja)
end

local function registrarComedor(modelo: Instance)
	registrarEstablo(modelo, true)
end

conectar("CaballoEstablo", registrarComedor, quitarEstablo)
conectar("JineteCaballo", registrarJinete, quitarJinete)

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
			animarEstablo(e, t, dt)
		end
	end

	for modelo, c in pairs(colas) do
		if not c.pieza.Parent or not modelo:IsDescendantOf(workspace) then
			colas[modelo] = nil
		elseif (c.pieza.Position - pos).Magnitude <= DISTANCIA then
			animarCola(c, t)
		end
	end
end)
