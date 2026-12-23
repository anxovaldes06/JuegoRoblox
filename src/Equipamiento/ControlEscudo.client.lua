--!strict
-- Control de Escudo en cliente: entrada, HUD y animacion de guardia del jugador local.
--
-- Reglas (las decide SistemaCombate):
--   * Alzar el escudo tiene un coste inicial de estamina y, mientras sigue alzado, la drena de forma
--     progresiva (cuanto mas tiempo en guardia, mas rapido). La estamina no se regenera en guardia.
--   * Si la estamina llega a 0 la guardia se ROMPE: el escudo baja solo y el enfriamiento es mas largo.
--   * Absorbe el 100% de UN golpe; despues baja solo y entra en enfriamiento.
--   * Si no llega ningun golpe se baja al soltar la tecla, con un enfriamiento corto.
--
-- Entrada: tecla F, gatillo L2 del mando o boton tactil. El Click Derecho solo alza el escudo cuando el
-- raton esta bloqueado en el centro (Shift-Lock o primera persona); en camara normal el Click Derecho
-- sigue sirviendo para girar la camara y no toca el escudo ni la estamina.
--
-- La animacion (brazo, torso, cabeza y el modelo EscudoEquipado) la hace AnimacionCombate; el resto
-- de clientes la ven gracias a AnimacionJugadores (atributos Bloqueando y AnimBloqueo del Player).
--
-- (2026-12-04) Tactil: ya no se crea el boton de ContextActionService ("Escudo"/F) ni se ve el marco de texto
-- "ESCUDO: LISTO [F]" (con su [F] y su [2]). Queda UN solo boton ergonomico de guardia en el arco de botones
-- de la derecha (ControladorInputs.botonTactil("Escudo"), encima-izquierda del de atacar): se MANTIENE
-- pulsado para alzar el escudo y se suelta para bajarlo (igual que la F). Su velo muestra el enfriamiento y,
-- en guardia, la estamina que se va gastando; el rotulo dice GUARDIA / 1.2s / SIN EST. Solo aparece con el
-- escudo en la mano (atributo EscudoEnMano).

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
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))

-- Tactil o no se mira EN CADA FRAME: el Emulador de Studio activa la pantalla tactil a mitad de partida
local function esTactil(): boolean
	return UserInputService.TouchEnabled
end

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
-- Drenaje de la guardia (lo envia el servidor): min(drenajeMax, drenajeBase + drenajeRampa * segundos)
local guardiaDesde = 0 -- tiempo de servidor en que se alzo la guardia actual
local drenajeBase, drenajeRampa, drenajeMax = 9, 6, 28
local costeActivacion = 18

local function drenajeActual(t: number): number
	if guardiaDesde <= 0 then
		return drenajeBase
	end
	return math.min(drenajeMax, drenajeBase + drenajeRampa * math.max(0, t - guardiaDesde))
end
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
marco.Visible = not esTactil() -- en tactil el estado va en el propio boton del escudo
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
		-- En guardia la barra es la estamina que queda (se vacia mientras el escudo siga alzado)
		local actual = player:GetAttribute("EstaminaActual")
		local maxima = player:GetAttribute("EstaminaMaxima")
		fraccion = if type(actual) == "number" and type(maxima) == "number" and maxima > 0
			then math.clamp(actual / maxima, 0, 1)
			else 1
		texto = string.format("ESCUDO: EN GUARDIA (-%d/s)", math.floor(drenajeActual(t) + 0.5))
		local critico = fraccion < 0.25
		color = if critico then C_ERROR else C_GUARDIA
		colorBarra = if critico then C_ERROR else C_GUARDIA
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
	-- En tactil no se ve el marco de texto (con su [F] y su [2]): el estado va en el boton
	marco.Visible = not esTactil()

	-- Boton tactil: solo con el escudo en la mano; velo = enfriamiento o estamina gastada en guardia
	do
		local enMano = escudoEnMano()
		ControladorInputs.mostrarBotonTactil("Escudo", enMano, script)
		if enMano then
			local velo, rotulo, borde = 0, "ESCUDO", C_BLOQUEO
			local estamina = player:GetAttribute("EstaminaActual")
			if guardiaLocal then
				velo, rotulo, borde = 1 - fraccion, "GUARDIA", if fraccion < 0.25 then C_ERROR else C_GUARDIA
			elseif t < listoEn then
				velo, rotulo, borde = 1 - fraccion, string.format("%.1fs", listoEn - t), C_ENFRIANDO
			elseif type(estamina) == "number" and estamina < costeActivacion then
				velo, rotulo, borde = 0.65, "SIN EST.", C_ERROR
			end
			if os.clock() < mensajeHasta and colorMensaje == C_BLOQUEO then
				rotulo, borde = "¡BLOQUEO!", C_BLOQUEO
			end
			ControladorInputs.estadoBotonTactil("Escudo", velo, rotulo, borde, if borde == C_ERROR then C_ERROR else nil)
		end
	end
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
		mostrarMensaje("ESCUDO: AÚN RECARGANDO", C_ENFRIANDO, 0.6)
		return
	end
	local estamina = player:GetAttribute("EstaminaActual")
	if type(estamina) == "number" and estamina < costeActivacion then
		mostrarMensaje("ESCUDO: SIN ESTAMINA", C_ERROR, 0.9)
		return
	end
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

-- Sin boton tactil de ContextActionService: en movil se usa el boton propio del arco (abajo)
ContextActionService:BindAction(ACCION_ESCUDO, manejarAccion, false, TECLA_ESCUDO, BOTON_MANDO)

-- Tactil: un unico boton de guardia (mantener pulsado = escudo alzado), encima-izquierda del de atacar. Se crea
-- siempre; ControladorInputs solo lo muestra con pantalla tactil.
ControladorInputs.asignarBotonTactil("Escudo", script, "🛡️", "ESCUDO", alzar, bajar)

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
	guardiaDesde = 0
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
	guardiaDesde = if type(datos.guardiaDesde) == "number" then datos.guardiaDesde else 0
	if type(datos.drenajeBase) == "number" then
		drenajeBase = datos.drenajeBase
	end
	if type(datos.drenajeRampa) == "number" then
		drenajeRampa = datos.drenajeRampa
	end
	if type(datos.drenajeMax) == "number" then
		drenajeMax = datos.drenajeMax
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
	elseif evento == "guardia_rota" then
		-- La estamina se agoto con el escudo alzado: el servidor lo bajo y alargo el enfriamiento
		pulsado = false
		mostrarMensaje("ESCUDO: GUARDIA ROTA (SIN ESTAMINA)", C_ERROR, 1.4)
	elseif evento == "sin_estamina" then
		mostrarMensaje("ESCUDO: SIN ESTAMINA", C_ERROR, 0.9)
	end
end)
