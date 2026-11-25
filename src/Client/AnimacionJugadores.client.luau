--!strict
-- AnimacionJugadores: reproduce en este cliente las animaciones de combate de los DEMAS jugadores.
--
-- Los Motor6D.C0 que cada cliente modifica en su propio personaje no se replican, asi que SistemaCombate
-- publica el estado de combate en atributos del Player (se replican a todos):
--   * AnimTajo    : Vector2(seq, variante) -> nuevo tajo de espada
--   * Bloqueando  : bool                    -> guardia del escudo alzada / bajada
--   * AnimBloqueo : number (seq)            -> golpe absorbido por el escudo
--   * AnimVoltereta : Vector2(seq, tipo)    -> voltereta procedural (tipo 1..4, SistemaCombate)
--   * AnimPipa    : number (seq)            -> calada de la pipa (SistemaAlquimista)
-- El jugador local se anima desde ControlArma / ControlEscudo / Voltereta / UsoPipa (prediccion
-- inmediata) y aqui se omite.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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
	if char and char.Parent then
		return char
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

local function alFumar(jugador: Player)
	local char = personajeValido(jugador)
	if not char or not cercano(char) then
		return
	end
	AnimacionesExtra.fumar(char)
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
	conexionesPorJugador[jugador] = {
		jugador:GetAttributeChangedSignal("AnimTajo"):Connect(function()
			alCambiarTajo(jugador)
		end),
		jugador:GetAttributeChangedSignal("Bloqueando"):Connect(function()
			alCambiarGuardia(jugador)
		end),
		jugador:GetAttributeChangedSignal("AnimBloqueo"):Connect(function()
			alBloquear(jugador)
		end),
		jugador:GetAttributeChangedSignal("AnimVoltereta"):Connect(function()
			alVoltereta(jugador)
		end),
		jugador:GetAttributeChangedSignal("AnimPipa"):Connect(function()
			alFumar(jugador)
		end),
		jugador.CharacterAdded:Connect(function(char: Model)
			-- El personaje nuevo empieza en reposo; si el escudo sigue alzado se refleja enseguida
			char:WaitForChild("Humanoid", 10)
			alCambiarGuardia(jugador)
		end),
		jugador.CharacterRemoving:Connect(function(char: Model)
			AnimacionCombate.limpiar(char)
			AnimacionesExtra.detener(char)
		end),
	}
	-- Estado inicial (por si ya estaba en guardia al entrar este cliente)
	if jugador:GetAttribute("Bloqueando") == true then
		alCambiarGuardia(jugador)
	end
end

Players.PlayerAdded:Connect(vigilar)
Players.PlayerRemoving:Connect(desconectar)
for _, jugador in ipairs(Players:GetPlayers()) do
	task.spawn(vigilar, jugador)
end
