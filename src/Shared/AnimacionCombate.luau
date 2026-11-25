--!strict
-- AnimacionCombate (solo cliente): animaciones procedurales de Espada y Escudo para CUALQUIER personaje.
--
-- Los cambios de Motor6D.C0 hechos en un cliente no se replican, asi que cada cliente anima a todos los
-- personajes visibles:
--   * el jugador local se anima al instante desde ControlArma / ControlEscudo (sin esperar al servidor);
--   * los demas jugadores se animan desde AnimacionJugadores, que escucha los atributos que publica
--     SistemaCombate en el Player: AnimTajo (Vector2 seq, variante), Bloqueando (bool) y AnimBloqueo (seq).
--
-- Las rotaciones se escriben a traves de AnimacionJugador (fuentes "espada" y "escudo"), que las mezcla
-- en un orden fijo sobre los Motor6D. El escudo detallado (EscudoEquipado) se mueve con su Motor6D
-- "AgarreEscudo" entre la posicion de reposo (atributo C0Reposo) y la guardia delante del torso.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local AnimacionCombate = {}

AnimacionCombate.DURACION_TAJO = 0.44 -- menor que el cooldown del servidor (0.45)
AnimacionCombate.FRACCION_IMPACTO = 0.46 -- instante del tajo en el que el cliente avisa al servidor
AnimacionCombate.NUM_VARIANTES = 3

local SONIDO_TAJO = "rbxasset://sounds/swordslash.wav"
local SONIDO_BLOQUEO = "rbxassetid://9119072660" -- "Shield Clang As Hit Metal Sword" (ProSoundEffects)

--------------------------------------------------------------------------------
-- Poses de la espada
--------------------------------------------------------------------------------

-- th: elevacion del hombro derecho (+ sube al frente), ph: barrido horizontal (+ hacia la izquierda),
-- ze: giro del brazo, co: flexion del codo, yaw/pit: giro e inclinacion de la cintura, cab: cabeza.
type Pose = { th: number, ph: number, ze: number, co: number, yaw: number, pit: number, cab: number }

local function pose(th: number, ph: number, ze: number, co: number, yaw: number, pit: number, cab: number?): Pose
	return { th = th, ph = ph, ze = ze, co = co, yaw = yaw, pit = pit, cab = cab or 0 }
end

local REPOSO = pose(0, 0, 0, 0, 0, 0, 0)

-- Cada variante: reposo -> preparacion -> tajo -> remate (y vuelta a reposo)
local VARIANTES: { { Pose } } = {
	{ -- 1. Tajo diagonal: de arriba-derecha a abajo-izquierda
		REPOSO,
		pose(1.05, -0.55, 0, 0.55, -0.38, -0.05, 0.05),
		pose(-0.7, 0.8, 0.1, -0.35, 0.42, 0.12, -0.08),
		pose(-0.85, 0.95, 0.12, -0.4, 0.5, 0.15, -0.1),
	},
	{ -- 2. Reves horizontal: de izquierda a derecha
		REPOSO,
		pose(0.35, 0.95, 0, 0.4, 0.45, 0, 0),
		pose(0.05, -0.95, 0, -0.1, -0.5, 0.06, -0.04),
		pose(0, -1.1, 0, -0.15, -0.58, 0.08, -0.05),
	},
	{ -- 3. Golpe vertical descendente: espada por encima de la cabeza y caida al frente
		REPOSO,
		pose(1.3, 0.05, 0, 0.75, 0.05, -0.14, 0.1),
		pose(-0.7, 0.12, 0, -0.3, 0.04, 0.24, -0.14),
		pose(-0.88, 0.16, 0, -0.36, 0.05, 0.28, -0.16),
	},
}

-- Fases (fraccion de DURACION_TAJO)
local FIN_PREPARACION = 0.28
local FIN_TAJO = 0.52
local FIN_REMATE = 0.68

local function suave(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function salida(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function entrada(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * t
end

local function mezclar(a: Pose, b: Pose, t: number): Pose
	return {
		th = a.th + (b.th - a.th) * t,
		ph = a.ph + (b.ph - a.ph) * t,
		ze = a.ze + (b.ze - a.ze) * t,
		co = a.co + (b.co - a.co) * t,
		yaw = a.yaw + (b.yaw - a.yaw) * t,
		pit = a.pit + (b.pit - a.pit) * t,
		cab = a.cab + (b.cab - a.cab) * t,
	}
end

local function poseEn(variante: { Pose }, u: number): Pose
	if u < FIN_PREPARACION then
		return mezclar(variante[1], variante[2], salida(u / FIN_PREPARACION))
	elseif u < FIN_TAJO then
		return mezclar(variante[2], variante[3], entrada((u - FIN_PREPARACION) / (FIN_TAJO - FIN_PREPARACION)))
	elseif u < FIN_REMATE then
		return mezclar(variante[3], variante[4], salida((u - FIN_TAJO) / (FIN_REMATE - FIN_TAJO)))
	end
	return mezclar(variante[4], variante[1], suave((u - FIN_REMATE) / (1 - FIN_REMATE)))
end

--------------------------------------------------------------------------------
-- Estado por personaje
--------------------------------------------------------------------------------

type Estado = {
	personaje: Model,
	-- espada
	tajoInicio: number?,
	tajoVariante: number,
	sonidoPendiente: boolean,
	espadaActiva: boolean,
	-- escudo
	guardiaObjetivo: boolean,
	mantenerHasta: number, -- tras un bloqueo la guardia se sostiene un instante para que se vea el retroceso
	guardia: number,
	velGuardia: number,
	retroceso: number,
	velRetroceso: number,
	escudoActivo: boolean,
	modeloEscudo: Model?,
	chispas: ParticleEmitter?,
}

local estados: { [Model]: Estado } = {}

local function obtenerEstado(personaje: Model): Estado
	local e = estados[personaje]
	if e then
		return e
	end
	local nuevo: Estado = {
		personaje = personaje,
		tajoInicio = nil,
		tajoVariante = 1,
		sonidoPendiente = false,
		espadaActiva = false,
		guardiaObjetivo = false,
		mantenerHasta = 0,
		guardia = 0,
		velGuardia = 0,
		retroceso = 0,
		velRetroceso = 0,
		escudoActivo = false,
		modeloEscudo = nil,
		chispas = nil,
	}
	estados[personaje] = nuevo
	return nuevo
end

local function raizDe(personaje: Model): BasePart?
	local r = personaje:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

local function reproducirSonido(personaje: Model, id: string, volumen: number, tono: number)
	local raiz = raizDe(personaje)
	if not raiz then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = tono
	s.RollOffMaxDistance = 80
	s.Parent = raiz
	s:Play()
	task.delay(2, function()
		s:Destroy()
	end)
end

local function piezasEscudo(personaje: Model): (Model?, BasePart?, Motor6D?)
	local m = personaje:FindFirstChild("EscudoEquipado")
	if not m or not m:IsA("Model") then
		return nil, nil, nil
	end
	local raiz = m.PrimaryPart
	local joint = if raiz then raiz:FindFirstChild("AgarreEscudo") else nil
	if raiz and joint and joint:IsA("Motor6D") then
		return m, raiz, joint
	end
	return m, nil, nil
end

local function obtenerChispas(e: Estado, raiz: BasePart): ParticleEmitter
	local actual = e.chispas
	if actual and actual.Parent == raiz then
		return actual
	end
	local nuevo = Instance.new("ParticleEmitter")
	nuevo.Name = "ChispasBloqueo"
	nuevo.Rate = 0
	nuevo.Lifetime = NumberRange.new(0.22, 0.4)
	nuevo.Speed = NumberRange.new(10, 20)
	nuevo.SpreadAngle = Vector2.new(180, 180)
	nuevo.Acceleration = Vector3.new(0, -26, 0)
	nuevo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) })
	nuevo.Color = ColorSequence.new(Color3.fromRGB(255, 236, 150), Color3.fromRGB(255, 150, 60))
	nuevo.LightEmission = 1
	nuevo.Transparency = NumberSequence.new(0, 1)
	nuevo.Parent = raiz
	e.chispas = nuevo
	return nuevo
end

--------------------------------------------------------------------------------
-- API publica
--------------------------------------------------------------------------------

-- Inicia un tajo de espada (variante 1..NUM_VARIANTES).
function AnimacionCombate.tajo(personaje: Model, variante: number, conSonido: boolean?)
	local e = obtenerEstado(personaje)
	e.tajoVariante = math.clamp(math.floor(variante), 1, #VARIANTES)
	e.tajoInicio = os.clock()
	e.sonidoPendiente = conSonido ~= false
end

-- Corta el tajo en curso (p. ej. al guardar la espada) sin tocar el escudo.
function AnimacionCombate.detenerTajo(personaje: Model)
	local e = estados[personaje]
	if e then
		e.tajoInicio = nil
		e.sonidoPendiente = false
	end
	AnimacionJugador.limpiarFuente(personaje, "espada")
	if e then
		e.espadaActiva = false
	end
end

-- Sube (true) o baja (false) la guardia del escudo.
function AnimacionCombate.guardia(personaje: Model, activa: boolean)
	local e = obtenerEstado(personaje)
	if activa and not e.guardiaObjetivo then
		e.mantenerHasta = 0
	end
	e.guardiaObjetivo = activa
end

-- Golpe absorbido por el escudo: retroceso con muelle, chispas y sonido metalico.
function AnimacionCombate.bloqueo(personaje: Model)
	local e = obtenerEstado(personaje)
	e.velRetroceso = 9
	e.mantenerHasta = os.clock() + 0.32
	local _, raiz = piezasEscudo(personaje)
	if raiz then
		obtenerChispas(e, raiz):Emit(14)
	end
	reproducirSonido(personaje, SONIDO_BLOQUEO, 0.7, 1.15)
end

-- Devuelve el personaje a la pose de reposo y olvida su estado.
function AnimacionCombate.limpiar(personaje: Model)
	estados[personaje] = nil
	AnimacionJugador.limpiarFuente(personaje, "espada")
	AnimacionJugador.limpiarFuente(personaje, "escudo")
	local _, _, joint = piezasEscudo(personaje)
	if joint then
		local reposo = joint:GetAttribute("C0Reposo")
		if typeof(reposo) == "CFrame" then
			joint.C0 = reposo
		end
	end
end

-- Indica si el personaje esta en mitad de un tajo.
function AnimacionCombate.atacando(personaje: Model): boolean
	local e = estados[personaje]
	if not e or not e.tajoInicio then
		return false
	end
	return os.clock() - e.tajoInicio < AnimacionCombate.DURACION_TAJO
end

--------------------------------------------------------------------------------
-- Paso por fotograma
--------------------------------------------------------------------------------

local function pasoEspada(e: Estado, rig: AnimacionJugador.Rig)
	local inicio = e.tajoInicio
	if not inicio then
		if e.espadaActiva then
			AnimacionJugador.limpiarFuente(e.personaje, "espada")
			e.espadaActiva = false
		end
		return
	end
	local u = (os.clock() - inicio) / AnimacionCombate.DURACION_TAJO
	if u >= 1 then
		e.tajoInicio = nil
		AnimacionJugador.limpiarFuente(e.personaje, "espada")
		e.espadaActiva = false
		return
	end
	if e.sonidoPendiente and u >= FIN_PREPARACION then
		e.sonidoPendiente = false
		reproducirSonido(e.personaje, SONIDO_TAJO, 0.55, 0.95 + 0.1 * math.random())
	end

	local p = poseEn(VARIANTES[e.tajoVariante], u)
	local giro = if rig.r15 then 1 else 0.6
	local char = e.personaje
	AnimacionJugador.establecer(char, "espada", "HombroDer", CFrame.Angles(0, p.ph, 0) * CFrame.Angles(p.th, 0, 0) * CFrame.Angles(0, 0, p.ze))
	AnimacionJugador.establecer(char, "espada", "CodoDer", CFrame.Angles(p.co, 0, 0))
	AnimacionJugador.establecer(char, "espada", "Cintura", CFrame.Angles(p.pit * giro, p.yaw * giro, 0))
	AnimacionJugador.establecer(char, "espada", "Cuello", CFrame.Angles(p.cab, -p.yaw * 0.35, 0))
	e.espadaActiva = true
end

local function pasoEscudo(e: Estado, rig: AnimacionJugador.Rig, dt: number)
	local ahora = os.clock()
	local objetivo = if e.guardiaObjetivo or ahora < e.mantenerHasta then 1 else 0

	-- Muelle ligeramente subamortiguado: la guardia "entra" con un pequeno rebote
	local acelG = 320 * (objetivo - e.guardia) - 28 * e.velGuardia
	e.velGuardia += acelG * dt
	e.guardia = math.clamp(e.guardia + e.velGuardia * dt, -0.05, 1.12)
	if objetivo == 0 and e.guardia < 0.002 and math.abs(e.velGuardia) < 0.02 then
		e.guardia = 0
		e.velGuardia = 0
	end

	-- Muelle del retroceso al absorber un golpe
	local acelR = -190 * e.retroceso - 17 * e.velRetroceso
	e.velRetroceso += acelR * dt
	e.retroceso += e.velRetroceso * dt
	if math.abs(e.retroceso) < 0.001 and math.abs(e.velRetroceso) < 0.01 then
		e.retroceso = 0
		e.velRetroceso = 0
	end

	local g = math.max(0, e.guardia)
	local r = e.retroceso
	local activo = g > 0.001 or r ~= 0
	local char = e.personaje

	if activo then
		-- Brazo izquierdo: sube al frente y cruza hacia el centro del pecho
		local elevacion = 1.2 * g - 0.5 * r
		local barrido = -0.8 * g
		AnimacionJugador.establecer(char, "escudo", "HombroIzq", CFrame.Angles(0, barrido, 0) * CFrame.Angles(elevacion, 0, 0))
		AnimacionJugador.establecer(char, "escudo", "CodoIzq", CFrame.Angles(0.95 * g - 0.2 * r, 0, 0))
		local factor = if rig.r15 then 1 else 0.6
		AnimacionJugador.establecer(char, "escudo", "Cintura", CFrame.Angles((0.07 * g - 0.12 * r) * factor, 0.16 * g * factor, 0))
		-- Cabeza ligeramente agachada tras el escudo
		AnimacionJugador.establecer(char, "escudo", "Cuello", CFrame.Angles(-0.1 * g + 0.08 * r, 0, 0))
		e.escudoActivo = true
	elseif e.escudoActivo then
		AnimacionJugador.limpiarFuente(char, "escudo")
		e.escudoActivo = false
	end

	-- Posicion del propio escudo: mezcla entre reposo en el brazo y guardia delante del torso
	local modelo, raiz, joint = piezasEscudo(char)
	if modelo ~= e.modeloEscudo then
		e.modeloEscudo = modelo
		e.chispas = nil
	end
	if not (raiz and joint) then
		return
	end
	local reposoAttr = joint:GetAttribute("C0Reposo")
	local reposo = if typeof(reposoAttr) == "CFrame" then reposoAttr else joint.C0
	local torso = rig.torso
	local mano = joint.Part0
	if not activo or not torso or not mano then
		if joint.C0 ~= reposo then
			joint.C0 = reposo
		end
		return
	end

	local mundoReposo = mano.CFrame * reposo
	local mundoGuardia = torso.CFrame
		* CFrame.new(-0.3, 0.15, -1.55)
		* CFrame.Angles(math.rad(6), 0, 0)
		* CFrame.new(0, 0, 0.55 * r)
		* CFrame.Angles(-0.14 * r, 0.1 * r, 0)
	joint.C0 = mano.CFrame:ToObjectSpace(mundoReposo:Lerp(mundoGuardia, math.clamp(g, 0, 1.05)))
end

if RunService:IsClient() then
	RunService.RenderStepped:Connect(function(dt: number)
		dt = math.min(dt, 0.1)
		for personaje, e in pairs(estados) do
			if not personaje.Parent then
				estados[personaje] = nil
			else
				local rig = AnimacionJugador.obtener(personaje)
				if rig then
					pasoEspada(e, rig)
					pasoEscudo(e, rig, dt)
				end
			end
		end
	end)
end

return AnimacionCombate
