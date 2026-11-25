--!strict
-- Control de Escudo en cliente: entrada, HUD y animacion de guardia del jugador local.
--
-- Reglas (las decide SistemaCombate):
--   * Alzar el escudo cuesta estamina UNA vez. Mientras esta alzado no se gasta nada mas.
--   * Absorbe el 100% de UN golpe; despues baja solo y entra en enfriamiento.
--   * Si no llega ningun golpe se baja al soltar la tecla o a los 2.5 s, con un enfriamiento corto.
--
-- Entrada: tecla F, gatillo L2 del mando o boton tactil. El Click Derecho solo alza el escudo cuando el
-- raton esta bloqueado en el centro (Shift-Lock o primera persona); en camara normal el Click Derecho
-- sigue sirviendo para girar la camara y no toca el escudo ni la estamina.
--
-- La animacion (brazo, torso, cabeza y el modelo EscudoEquipado) la hace AnimacionCombate; el resto
-- de clientes la ven gracias a AnimacionJugadores (atributos Bloqueando y AnimBloqueo del Player).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local EscudoEstado = Remotes:WaitForChild("EscudoEstado") :: RemoteEvent
local EscudoFeedback = Remotes:WaitForChild("EscudoFeedback") :: RemoteEvent
local AnimacionCombate = require(ReplicatedStorage:WaitForChild("AnimacionCombate"))

local ACCION_ESCUDO = "AlzarEscudo"
local TECLA_ESCUDO = Enum.KeyCode.F
local BOTON_MANDO = Enum.KeyCode.ButtonL2

local C_LISTO = Color3.fromRGB(190, 220, 255)
local C_GUARDIA = Color3.fromRGB(110, 220, 255)
local C_BLOQUEO = Color3.fromRGB(120, 255, 145)
local C_ENFRIANDO = Color3.fromRGB(255, 185, 95)
local C_ERROR = Color3.fromRGB(255, 95, 95)
local C_SUB = Color3.fromRGB(150, 158, 178)

-- La ranura 2 de la Hotbar alterna el escudo entre la mano y la espalda (atributo del servidor).
local function escudoEnMano(): boolean
	return player:GetAttribute("EscudoEnMano") ~= false
end

-- Estado local (prediccion; el servidor corrige con EscudoFeedback)
local pulsado = false -- la entrada del escudo esta mantenida
local guardiaLocal = false
local listoEn = 0 -- tiempo de servidor en que se puede volver a alzar
local cooldownTotal = 1
local guardiaHasta = 0 -- tiempo de servidor en que la guardia se baja sola
local guardiaTotal = 2.5
local costeActivacion = 12
local mensaje = ""
local colorMensaje = C_LISTO
local mensajeHasta = 0

local function ahoraServidor(): number
	return Workspace:GetServerTimeNow()
end

--------------------------------------------------------------------------------
-- HUD
--------------------------------------------------------------------------------

local prev = playerGui:FindFirstChild("HudEscudoGui")
if prev then
	prev:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "HudEscudoGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local marco = Instance.new("Frame")
marco.Size = UDim2.fromOffset(210, 40)
marco.Position = UDim2.new(0.5, -105, 1, -142) -- encima de la Hotbar (StarterGui.Hotbar)
marco.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
marco.BackgroundTransparency = 0.2
marco.BorderSizePixel = 0
marco.Parent = gui

local cMarco = Instance.new("UICorner")
cMarco.CornerRadius = UDim.new(0, 8)
cMarco.Parent = marco

local textoEstado = Instance.new("TextLabel")
textoEstado.Size = UDim2.new(1, 0, 0, 26)
textoEstado.BackgroundTransparency = 1
textoEstado.Font = Enum.Font.GothamBold
textoEstado.Text = "ESCUDO: LISTO [F]"
textoEstado.TextColor3 = C_LISTO
textoEstado.TextSize = 12
textoEstado.Parent = marco

local fondoBarra = Instance.new("Frame")
fondoBarra.Position = UDim2.new(0, 10, 1, -11)
fondoBarra.Size = UDim2.new(1, -20, 0, 5)
fondoBarra.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
fondoBarra.BorderSizePixel = 0
fondoBarra.Parent = marco

local cFondo = Instance.new("UICorner")
cFondo.CornerRadius = UDim.new(1, 0)
cFondo.Parent = fondoBarra

local barra = Instance.new("Frame")
barra.Size = UDim2.fromScale(1, 1)
barra.BackgroundColor3 = C_LISTO
barra.BorderSizePixel = 0
barra.Parent = fondoBarra

local cBarra = Instance.new("UICorner")
cBarra.CornerRadius = UDim.new(1, 0)
cBarra.Parent = barra

local function mostrarMensaje(txt: string, color: Color3, duracion: number)
	mensaje = txt
	colorMensaje = color
	mensajeHasta = os.clock() + duracion
end

RunService.RenderStepped:Connect(function()
	local t = ahoraServidor()
	local texto: string
	local color: Color3
	local fraccion: number
	local colorBarra: Color3

	if guardiaLocal then
		texto = "ESCUDO: EN GUARDIA"
		color = C_GUARDIA
		fraccion = math.clamp((guardiaHasta - t) / math.max(0.1, guardiaTotal), 0, 1)
		colorBarra = C_GUARDIA
	elseif not escudoEnMano() then
		texto = "ESCUDO: A LA ESPALDA [2]"
		color = C_SUB
		fraccion = 0
		colorBarra = C_SUB
	elseif t < listoEn then
		texto = string.format("ESCUDO: RECARGANDO %.1fs", listoEn - t)
		color = C_ENFRIANDO
		fraccion = 1 - math.clamp((listoEn - t) / math.max(0.1, cooldownTotal), 0, 1)
		colorBarra = C_ENFRIANDO
	else
		texto = "ESCUDO: LISTO [F]"
		color = C_LISTO
		fraccion = 1
		colorBarra = C_BLOQUEO
	end
	if os.clock() < mensajeHasta then
		texto = mensaje
		color = colorMensaje
	end

	textoEstado.Text = texto
	textoEstado.TextColor3 = color
	barra.Size = UDim2.fromScale(fraccion, 1)
	barra.BackgroundColor3 = colorBarra
end)

--------------------------------------------------------------------------------
-- Guardia local
--------------------------------------------------------------------------------

local function fijarGuardiaLocal(activa: boolean)
	guardiaLocal = activa
	local char = player.Character
	if char then
		AnimacionCombate.guardia(char, activa)
	end
end

local function alzar()
	if pulsado then
		return
	end
	pulsado = true
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if not escudoEnMano() then
		mostrarMensaje("ESCUDO A LA ESPALDA: PULSA 2", C_ENFRIANDO, 0.9)
		return
	end
	if ahoraServidor() < listoEn then
		mostrarMensaje("ESCUDO: AUN RECARGANDO", C_ENFRIANDO, 0.6)
		return
	end
	local estamina = player:GetAttribute("EstaminaActual")
	if type(estamina) == "number" and estamina < costeActivacion then
		mostrarMensaje("ESCUDO: SIN ESTAMINA", C_ERROR, 0.9)
		return
	end
	guardiaHasta = ahoraServidor() + guardiaTotal
	fijarGuardiaLocal(true)
	EscudoEstado:FireServer(true)
end

local function bajar()
	if not pulsado then
		return
	end
	pulsado = false
	if guardiaLocal then
		fijarGuardiaLocal(false)
	end
	EscudoEstado:FireServer(false)
end

--------------------------------------------------------------------------------
-- Entradas
--------------------------------------------------------------------------------

-- F, L2 y boton tactil. ContextActionService no dispara la accion mientras se escribe en el chat.
local function manejarAccion(_: string, estado: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if estado == Enum.UserInputState.Begin then
		alzar()
	elseif estado == Enum.UserInputState.End or estado == Enum.UserInputState.Cancel then
		bajar()
	end
	return Enum.ContextActionResult.Sink
end

ContextActionService:BindAction(ACCION_ESCUDO, manejarAccion, true, TECLA_ESCUDO, BOTON_MANDO)
ContextActionService:SetTitle(ACCION_ESCUDO, "Escudo")
ContextActionService:SetPosition(ACCION_ESCUDO, UDim2.new(1, -190, 1, -150))

-- Click Derecho solo con el raton bloqueado (Shift-Lock / primera persona): ahi no gira la camara.
local clickDerechoActivo = false

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if procesado or input.UserInputType ~= Enum.UserInputType.MouseButton2 then
		return
	end
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		clickDerechoActivo = true
		alzar()
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and clickDerechoActivo then
		clickDerechoActivo = false
		bajar()
	end
end)

player.CharacterAdded:Connect(function()
	pulsado = false
	clickDerechoActivo = false
	guardiaLocal = false
	guardiaHasta = 0
end)

--------------------------------------------------------------------------------
-- Respuesta del servidor
--------------------------------------------------------------------------------

EscudoFeedback.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	if type(datos.listoEn) == "number" then
		listoEn = datos.listoEn
	end
	if type(datos.cooldownTotal) == "number" and datos.cooldownTotal > 0 then
		cooldownTotal = datos.cooldownTotal
	end
	if type(datos.guardiaTotal) == "number" and datos.guardiaTotal > 0 then
		guardiaTotal = datos.guardiaTotal
	end
	if type(datos.guardiaHasta) == "number" and datos.guardiaHasta > 0 then
		guardiaHasta = datos.guardiaHasta
	end
	if type(datos.costeActivacion) == "number" then
		costeActivacion = datos.costeActivacion
	end

	-- Si el jugador ya solto la tecla, ignoramos un "alzado" que llega con retraso.
	local bloqueando = datos.bloqueando == true and pulsado
	if bloqueando ~= guardiaLocal then
		fijarGuardiaLocal(bloqueando)
	end

	local evento = datos.evento
	if evento == "bloqueo_exitoso" then
		local char = player.Character
		if char then
			AnimacionCombate.bloqueo(char)
		end
		mostrarMensaje("ESCUDO: GOLPE BLOQUEADO!", C_BLOQUEO, 0.9)
	elseif evento == "guardia_agotada" then
		mostrarMensaje("ESCUDO: GUARDIA AGOTADA", C_ENFRIANDO, 0.8)
	elseif evento == "sin_estamina" then
		mostrarMensaje("ESCUDO: SIN ESTAMINA", C_ERROR, 0.9)
	end
end)
