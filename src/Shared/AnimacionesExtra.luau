--!strict
-- AnimacionesExtra (solo cliente): voltereta y pipa procedurales para CUALQUIER personaje.
--
-- Igual que AnimacionCombate con los tajos: los cambios de juntas que hace un cliente no se replican,
-- asi que cada cliente anima a todos los personajes visibles:
--   * el jugador local se anima al instante desde Voltereta / UsoPipa;
--   * los demas jugadores se animan desde AnimacionJugadores, que escucha los atributos del Player que
--     publica el servidor: AnimVoltereta = Vector2(seq, tipo) (SistemaCombate) y AnimPipa = seq
--     (SistemaAlquimista).
-- Si se configura un AnimationId real en Voltereta / UsoPipa se usa el Animator (que ya se replica solo)
-- y no se publica nada de esto.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local AnimacionesExtra = {}

AnimacionesExtra.TIPOS_VOLTERETA = { "Adelante", "Atras", "Izquierda", "Derecha" }
AnimacionesExtra.DURACION_VOLTERETA = 0.5
AnimacionesExtra.DURACION_PIPA = 4
AnimacionesExtra.NOMBRE_PIPA = "PipaDeFumar"

-- Una reproduccion activa por personaje y fuente ("voltereta" / "pipa")
local activas: { [Model]: { [string]: RBXScriptConnection } } = {}

local function detener(personaje: Model, fuente: string)
	local porFuente = activas[personaje]
	local c = porFuente and porFuente[fuente]
	if c then
		c:Disconnect()
		porFuente[fuente] = nil
	end
	AnimacionJugador.limpiarFuente(personaje, fuente)
end

-- Reproduce 'pose(personaje, u)' con u = 0..1 durante 'duracion' segundos. 'seguir' permite cortarla.
local function reproducir(personaje: Model, fuente: string, duracion: number, pose: (Model, number) -> (), seguir: ((Model, number) -> boolean)?)
	detener(personaje, fuente)
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - inicio) / duracion
		if u >= 1 or not personaje.Parent or (seguir and not seguir(personaje, u)) then
			detener(personaje, fuente)
			return
		end
		pose(personaje, u)
	end)
	activas[personaje] = activas[personaje] or {}
	activas[personaje][fuente] = conexion
end

--------------------------------------------------------------------------------
-- VOLTERETA: giro completo de la raiz con el cuerpo encogido
--------------------------------------------------------------------------------

local function poseVoltereta(personaje: Model, tipo: string, u: number)
	local e = 1 - (1 - u) * (1 - u) -- arranca rapido y frena
	local w = math.sin(math.pi * u) -- encogido: 0 -> 1 -> 0
	local giro = 2 * math.pi * e
	local rot: CFrame
	if tipo == "Atras" then
		rot = CFrame.Angles(giro, 0, 0)
	elseif tipo == "Izquierda" then
		rot = CFrame.Angles(0, 0, giro)
	elseif tipo == "Derecha" then
		rot = CFrame.Angles(0, 0, -giro)
	else
		rot = CFrame.Angles(-giro, 0, 0)
	end
	local F = "voltereta"
	AnimacionJugador.establecer(personaje, F, "Raiz", CFrame.new(0, -1.7 * w, 0) * rot)
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(-0.5 * w, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(-0.35 * w, 0, 0))
	for _, lado in ipairs({ "Der", "Izq" }) do
		AnimacionJugador.establecer(personaje, F, "Cadera" .. lado, CFrame.Angles(1.5 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Rodilla" .. lado, CFrame.Angles(-1.9 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Hombro" .. lado, CFrame.Angles(0.9 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(1.2 * w, 0, 0))
		for _, j in ipairs({ "Cadera", "Rodilla", "Hombro", "Codo" }) do
			AnimacionJugador.anularAnimador(personaje, F, j .. lado, w)
		end
	end
end

-- tipo: "Adelante" | "Atras" | "Izquierda" | "Derecha" (o su indice 1..4)
function AnimacionesExtra.voltereta(personaje: Model, tipo: string | number)
	local nombre = if type(tipo) == "number" then AnimacionesExtra.TIPOS_VOLTERETA[tipo] or "Adelante" else tipo
	reproducir(personaje, "voltereta", AnimacionesExtra.DURACION_VOLTERETA, function(p, u)
		poseVoltereta(p, nombre, u)
	end)
end

--------------------------------------------------------------------------------
-- PIPA: fotogramas clave (fraccion de DURACION_PIPA)
--   subir a la boca -> calada (pecho y cabeza se elevan) -> apartarla y soltar el humo -> segunda
--   calada -> bajarla. Pose "Boca": angulos buscados en Studio midiendo el Attachment "Boquilla"
--   respecto a la cabeza (R15): la boquilla queda en la boca y la cazoleta cuelga ante el pecho.
--------------------------------------------------------------------------------

type Pose = { w: number, giro: number, alza: number, codo: number, muneca: number, cuello: number, pecho: number }

local REPOSO: Pose = { w = 0, giro = 0, alza = 0, codo = 0, muneca = 0, cuello = 0, pecho = 0 }
local BOCA: Pose = { w = 1, giro = 1.2, alza = 0.55, codo = 1.5, muneca = -1.8, cuello = 0.04, pecho = 0 }
-- cuello/pecho positivos = cabeza y pecho hacia arriba (rotacion en X de la junta)
local CALADA: Pose = { w = 1, giro = 1.2, alza = 0.6, codo = 1.5, muneca = -1.8, cuello = 0.16, pecho = 0.07 }
local APARTADA: Pose = { w = 1, giro = 0.85, alza = 0.3, codo = 1.25, muneca = -1.3, cuello = 0.3, pecho = 0.03 }

local FOTOGRAMAS: { { any } } = {
	{ 0.0, REPOSO },
	{ 0.1, BOCA },
	{ 0.28, CALADA },
	{ 0.36, APARTADA },
	{ 0.54, APARTADA },
	{ 0.62, BOCA },
	{ 0.74, CALADA },
	{ 0.8, APARTADA },
	{ 0.93, APARTADA },
	{ 1.0, REPOSO },
}

-- Ventanas (fraccion de DURACION_PIPA) que usa el servidor para sincronizar efectos con la animacion:
--   CALADAS: la brasa se aviva; EXHALACIONES: cabeza alzada con la pipa apartada -> humo por la boca.
AnimacionesExtra.CALADAS_PIPA = { { 0.1, 0.28 }, { 0.62, 0.74 } }
AnimacionesExtra.EXHALACIONES_PIPA = { { 0.34, 0.55 }, { 0.79, 0.95 } }

local function mezclar(a: Pose, b: Pose, k: number): Pose
	local r = {} :: any
	for clave, v in pairs(a) do
		r[clave] = v + ((b :: any)[clave] - v) * k
	end
	return r
end

local function poseEn(u: number): Pose
	for i = 1, #FOTOGRAMAS - 1 do
		local t0, p0 = FOTOGRAMAS[i][1], FOTOGRAMAS[i][2]
		local t1, p1 = FOTOGRAMAS[i + 1][1], FOTOGRAMAS[i + 1][2]
		if u <= t1 then
			local k = math.clamp((u - t0) / math.max(1e-3, t1 - t0), 0, 1)
			k = k * k * (3 - 2 * k) -- suavizado (ease in-out)
			return mezclar(p0, p1, k)
		end
	end
	return REPOSO
end

local function posePipa(personaje: Model, u: number)
	local p = poseEn(u)
	local F = "pipa"
	AnimacionJugador.establecer(personaje, F, "HombroDer", CFrame.Angles(0, p.giro, 0) * CFrame.Angles(p.alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoDer", CFrame.Angles(p.codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaDer", CFrame.Angles(p.muneca, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(p.cuello, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(p.pecho, 0, 0))
	for _, j in ipairs({ "HombroDer", "CodoDer", "MunecaDer" }) do
		AnimacionJugador.anularAnimador(personaje, F, j, p.w)
	end
end

-- Se corta sola si el personaje deja de llevar la pipa en la mano
function AnimacionesExtra.fumar(personaje: Model)
	reproducir(personaje, "pipa", AnimacionesExtra.DURACION_PIPA, posePipa, function(p, u)
		return u < 0.05 or p:FindFirstChild(AnimacionesExtra.NOMBRE_PIPA) ~= nil
	end)
end

function AnimacionesExtra.detener(personaje: Model, fuente: string?)
	if fuente then
		detener(personaje, fuente)
	else
		detener(personaje, "voltereta")
		detener(personaje, "pipa")
	end
end

return AnimacionesExtra
