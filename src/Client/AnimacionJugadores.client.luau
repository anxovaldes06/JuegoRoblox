--!strict
-- AnimacionJugadores: reproduce en este cliente las animaciones procedurales de los DEMAS jugadores.
--
-- Los Motor6D.C0 / AnimationConstraint.Transform que cada cliente modifica no se replican, asi que los
-- servidores publican el estado en atributos del Player (se replican a todos):
--   * AnimTajo      : Vector2(seq, variante)   -> nuevo tajo de espada (SistemaCombate)
--   * AnimMazazo    : Vector2(seq, variante)   -> mazazo con la Maza con pinchos (SistemaCombate)
--   * AnimGuadana   : Vector2(seq, variante)   -> Guadana Espectral (SistemaCombate, 2026-12-23)
--   * AnimHachazo   : Vector2(seq, variante)   -> hachazo con el Hacha Vikinga (SistemaCombate, 2026-12-09)
--   * AnimBaculo    : Vector2(seq, 1)          -> lanzamiento de rayo con el Baculo de Amatista (SistemaCombate)
--   * AnimArco      : Vector2(seq, 1)          -> disparo con arco (Tools TipoArma = "Arco", SistemaCombate)
--   * Bloqueando    : bool                      -> guardia del escudo alzada / bajada
--   * AnimBloqueo   : number (seq)              -> golpe absorbido por el escudo
--   * AnimVoltereta : Vector2(seq, tipo)        -> voltereta procedural (tipo 1..4)
--   * AnimVarita      : number (seq)              -> soplar la Varita de Burbujas (SistemaAlquimista)
--   * AnimSeta      : number (seq)              -> mordisco a la Seta misteriosa (MisionMineroService)
--   * AnimPico      : Vector2(seq, procedural)  -> golpe de pico (SistemaNPCsChozas)
--   * AnimFlautaPan : Vector2(seq, procedural)  -> melodia de la flauta: siempre suena; se anima si
--                                                 procedural = 1 (con AnimationId el Animator ya replica)
--   * LinternaEquipada : bool                    -> brazo derecho sosteniendo la linterna (SistemaNPCsChozas)
--   * Montado       : bool                      -> pose de jinete a caballo (SistemaMontura)
--
-- AISLAMIENTO: cada jugador remoto tiene sus propias conexiones y solo se anima SU personaje actual
-- (jugador.Character en el momento del evento). El jugador local se anima desde sus LocalScripts
-- (prediccion inmediata) y aqui se omite. Al reaparecer o salir, el personaje viejo se limpia por
-- completo (todas sus fuentes y juntas vuelven al reposo) para que no quede ningun Transform colgado.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))
local AnimacionCombate = require(ReplicatedStorage:WaitForChild("AnimacionCombate"))
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local jugadorLocal = Players.LocalPlayer
local DISTANCIA_MAXIMA = 220 -- mas lejos no merece la pena animar

type Conexiones = { RBXScriptConnection }
local conexionesPorJugador: { [Player]: Conexiones } = {}

local function cercano(personaje: Model): boolean
	local camara = Workspace.CurrentCamera
	local raiz = personaje:FindFirstChild("HumanoidRootPart")
	if not camara or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - camara.CFrame.Position).Magnitude <= DISTANCIA_MAXIMA
end

local function personajeValido(jugador: Player): Model?
	local char = jugador.Character
	if char and char.Parent and char:FindFirstChildOfClass("Humanoid") then
		return char
	end
	return nil
end

-- Limpieza total de un personaje en ESTE cliente (no toca a ningun otro).
local function limpiarPersonaje(char: Model)
	AnimacionCombate.limpiar(char)
	AnimacionesExtra.detener(char)
	AnimacionJugador.limpiarPersonaje(char)
end

-- Lee un atributo Vector2(seq, flag) (o un numero antiguo) y devuelve el flag (1 por defecto).
local function flagDe(valor: any): number?
	if typeof(valor) == "Vector2" then
		return valor.Y
	elseif type(valor) == "number" then
		return 1
	end
	return nil
end

local function alCambiarTajo(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimTajo")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.tajo(char, valor.Y, true)
end

-- Mazazo con la Maza con pinchos (animacion propia, mas lenta, y golpe seco al final)
local function alMazazo(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimMazazo")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.mazazo(char, valor.Y, true, false)
end

-- (2026-12-09) Hachazo con el Hacha Vikinga (animacion propia, entre el tajo y el mazazo)
local function alHachazo(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimHachazo")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.hachazo(char, valor.Y, true, false)
end

-- (2026-12-23) Guadana Espectral (3 golpes y la lanza magica)
local function alGuadanazo(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimGuadana")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.guadanazo(char, valor.Y, true, false)
end

-- Lanzamiento de rayo con el Baculo de Amatista (el rayo lo dibuja ReaccionesCombate)
local function alLanzarRayo(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimBaculo")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.lanzamiento(char, false)
end

-- (2026-12-07) Disparo con arco: apuntado lateral, tensado y suelta (Tools con TipoArma = "Arco")
local function alDispararArco(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimArco")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionCombate.disparoArco(char, false)
end

local function alCambiarGuardia(jugador: Player)
	local char = personajeValido(jugador)
	if not char then
		return
	end
	AnimacionCombate.guardia(char, jugador:GetAttribute("Bloqueando") == true)
end

local function alBloquear(jugador: Player)
	local char = personajeValido(jugador)
	if not char or not cercano(char) then
		return
	end
	AnimacionCombate.bloqueo(char)
end

local function alVoltereta(jugador: Player)
	local char = personajeValido(jugador)
	local valor = jugador:GetAttribute("AnimVoltereta")
	if not char or typeof(valor) ~= "Vector2" or not cercano(char) then
		return
	end
	AnimacionesExtra.voltereta(char, math.clamp(math.floor(valor.Y), 1, #AnimacionesExtra.TIPOS_VOLTERETA))
end

-- (2026-12-23) Dash sombrio del Vestido de la Parca: DashDesde / DashHasta (Vector3) y AnimDash = seq, en ese orden
local function alDash(jugador: Player)
	local char = personajeValido(jugador)
	local desde, hasta = jugador:GetAttribute("DashDesde"), jugador:GetAttribute("DashHasta")
	if not char or typeof(desde) ~= "Vector3" or typeof(hasta) ~= "Vector3" or not cercano(char) then
		return
	end
	AnimacionesExtra.dashSombra(char, desde, hasta)
end

local function alSoplar(jugador: Player)
	local char = personajeValido(jugador)
	if not char or not cercano(char) then
		return
	end
	AnimacionesExtra.soplarBurbujas(char)
end

local function alComerSeta(jugador: Player)
	local char = personajeValido(jugador)
	if not char or not cercano(char) then
		return
	end
	AnimacionesExtra.comerSeta(char)
end

local function alPicar(jugador: Player)
	local char = personajeValido(jugador)
	local flag = flagDe(jugador:GetAttribute("AnimPico"))
	if not char or not flag or not cercano(char) then
		return
	end
	if flag >= 1 then
		AnimacionesExtra.picar(char)
	end
end

local function alTocarFlauta(jugador: Player)
	local char = personajeValido(jugador)
	local flag = flagDe(jugador:GetAttribute("AnimFlautaPan"))
	if not char or not flag or not cercano(char) then
		return
	end
	AnimacionesExtra.sonarFlauta(char) -- la melodia suena siempre
	if flag >= 1 then
		AnimacionesExtra.tocarFlauta(char)
	end
end

-- Linterna: el servidor publica LinternaEquipada (true al equiparla, false al guardarla) y aqui se
-- posa el brazo derecho de ese jugador. Al reaparecer se vuelve a aplicar el estado vigente.
local function alCambiarLinterna(jugador: Player)
	local char = personajeValido(jugador)
	if not char then
		return
	end
	AnimacionesExtra.sostenerLinterna(char, jugador:GetAttribute("LinternaEquipada") == true)
end

-- Montura: el servidor publica Montado (true al subir al caballo, false al bajar) y aqui se pone o se quita
-- la pose de jinete de ese jugador. Al reaparecer se vuelve a aplicar el estado vigente.
local function alCambiarMontado(jugador: Player)
	local char = personajeValido(jugador)
	if not char then
		return
	end
	AnimacionesExtra.montar(char, jugador:GetAttribute("Montado") == true)
end

local function desconectar(jugador: Player)
	local lista = conexionesPorJugador[jugador]
	if lista then
		for _, c in ipairs(lista) do
			c:Disconnect()
		end
	end
	conexionesPorJugador[jugador] = nil
end

local function vigilar(jugador: Player)
	if jugador == jugadorLocal then
		return
	end
	desconectar(jugador)
	local function al(atributo: string, fn: (Player) -> ()): RBXScriptConnection
		return jugador:GetAttributeChangedSignal(atributo):Connect(function()
			fn(jugador)
		end)
	end
	conexionesPorJugador[jugador] = {
		al("AnimTajo", alCambiarTajo),
		al("AnimMazazo", alMazazo),
		al("AnimHachazo", alHachazo),
		al("AnimGuadana", alGuadanazo),
		al("AnimBaculo", alLanzarRayo),
		al("AnimArco", alDispararArco),
		al("Bloqueando", alCambiarGuardia),
		al("AnimBloqueo", alBloquear),
		al("AnimVoltereta", alVoltereta),
		al("AnimDash", alDash),
		al("AnimVarita", alSoplar),
		al("AnimSeta", alComerSeta),
		al("AnimPico", alPicar),
		al("AnimFlautaPan", alTocarFlauta),
		al("LinternaEquipada", alCambiarLinterna),
		al("Montado", alCambiarMontado),
		jugador.CharacterAdded:Connect(function(char: Model)
			-- El personaje nuevo empieza en reposo; si el escudo sigue alzado se refleja enseguida
			char:WaitForChild("Humanoid", 10)
			if jugador.Character == char then
				alCambiarGuardia(jugador)
				alCambiarLinterna(jugador)
				alCambiarMontado(jugador)
			end
		end),
		jugador.CharacterRemoving:Connect(limpiarPersonaje),
	}
	-- Estado inicial (por si ya estaba en guardia o con la linterna al entrar este cliente)
	if jugador:GetAttribute("Bloqueando") == true then
		alCambiarGuardia(jugador)
	end
	if jugador:GetAttribute("LinternaEquipada") == true then
		alCambiarLinterna(jugador)
	end
	if jugador:GetAttribute("Montado") == true then
		alCambiarMontado(jugador)
	end
end

Players.PlayerAdded:Connect(vigilar)
Players.PlayerRemoving:Connect(function(jugador: Player)
	desconectar(jugador)
	local char = jugador.Character
	if char then
		limpiarPersonaje(char)
	end
end)
for _, jugador in ipairs(Players:GetPlayers()) do
	task.spawn(vigilar, jugador)
end

-- El personaje local tambien se limpia al reaparecer (sus LocalScripts de Tool mueren con el)
jugadorLocal.CharacterRemoving:Connect(limpiarPersonaje)
