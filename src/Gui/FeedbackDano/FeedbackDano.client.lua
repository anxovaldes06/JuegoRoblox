--!strict
-- FeedbackDano: respuesta visual/sonora/fisica cuando un enemigo golpea al jugador local.
--   * Destello rojo + vinetas en los bordes (aparecen al instante y se desvanecen en 0.4 s)
--   * Sonido breve de impacto (o de bloqueo si el escudo absorbio el golpe)
--   * Sacudida de camara que no deriva (se deshace antes de que actue el script de camara)
--   * Retroceso: LinearVelocity temporal en el HumanoidRootPart propio
-- Los valores (direccion, fuerza, sacudida) los decide el servidor en IAEnemigos.
--
-- Sonidos: por defecto se usan archivos incluidos en el cliente de Roblox (rbxasset://).
-- Para usar los tuyos, pon en este ScreenGui los atributos SonidoImpacto / SonidoBloqueo
-- con un "rbxassetid://NUMERO".

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local FeedbackDano = Remotes:WaitForChild("FeedbackDano") :: RemoteEvent

local DURACION_DESTELLO = 0.4
local DURACION_RETROCESO = 0.16
local FUERZA_MAXIMA = 90
local VERTICAL_MAXIMA = 45

local SONIDO_IMPACTO_DEFECTO = "rbxasset://sounds/action_jump_land.mp3"
local SONIDO_BLOQUEO_DEFECTO = "rbxasset://sounds/action_jump_land.mp3"

--------------------------------------------------------------------------------
-- Construccion de la capa roja (sin imagenes externas)
--------------------------------------------------------------------------------

local function marcoBase(nombre: string): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	f.Active = false
	pcall(function()
		(f :: any).Interactable = false
	end)
	return f
end

local capa = marcoBase("CapaDano")
capa.Size = UDim2.fromScale(1, 1)
capa.ZIndex = 50
capa.Parent = gui

local destello = marcoBase("DestelloRojo")
destello.Size = UDim2.fromScale(1, 1)
destello.BackgroundColor3 = Color3.fromRGB(205, 18, 18)
destello.ZIndex = 50
destello.Parent = capa

local vinetas: { Frame } = {}

local function crearVineta(nombre: string, tam: UDim2, pos: UDim2, ancla: Vector2, rotacion: number)
	local v = marcoBase(nombre)
	v.Size = tam
	v.Position = pos
	v.AnchorPoint = ancla
	v.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	v.ZIndex = 51
	local g = Instance.new("UIGradient")
	g.Rotation = rotacion
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.45, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = v
	v.Parent = capa
	table.insert(vinetas, v)
end

crearVineta("VinetaArriba", UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0), Vector2.new(0, 0), 90)
crearVineta("VinetaAbajo", UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 1), Vector2.new(0, 1), 270)
crearVineta("VinetaIzquierda", UDim2.fromScale(0.22, 1), UDim2.fromScale(0, 0), Vector2.new(0, 0), 0)
crearVineta("VinetaDerecha", UDim2.fromScale(0.22, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0), 180)

local tweensActivos: { Tween } = {}
local INFO_DESVANECER = TweenInfo.new(DURACION_DESTELLO, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function destellar(colorVelo: Color3, inicioVelo: number, inicioVineta: number)
	for _, t in ipairs(tweensActivos) do
		t:Cancel()
	end
	table.clear(tweensActivos)

	destello.BackgroundColor3 = colorVelo
	destello.BackgroundTransparency = inicioVelo
	local t1 = TweenService:Create(destello, INFO_DESVANECER, { BackgroundTransparency = 1 })
	table.insert(tweensActivos, t1)
	t1:Play()

	for _, v in ipairs(vinetas) do
		v.BackgroundColor3 = if colorVelo.R > colorVelo.B then Color3.fromRGB(150, 0, 0) else colorVelo
		v.BackgroundTransparency = inicioVineta
		local t = TweenService:Create(v, INFO_DESVANECER, { BackgroundTransparency = 1 })
		table.insert(tweensActivos, t)
		t:Play()
	end
end

--------------------------------------------------------------------------------
-- Sonido
--------------------------------------------------------------------------------

local function crearSonido(nombre: string, atributo: string, defecto: string, volumen: number): Sound
	local s = Instance.new("Sound")
	s.Name = nombre
	local personalizado = gui:GetAttribute(atributo)
	s.SoundId = if type(personalizado) == "string" and personalizado ~= "" then personalizado else defecto
	s.Volume = volumen
	s.Parent = gui
	return s
end

local sonidoImpacto = crearSonido("SonidoImpacto", "SonidoImpacto", SONIDO_IMPACTO_DEFECTO, 1)
local sonidoBloqueo = crearSonido("SonidoBloqueo", "SonidoBloqueo", SONIDO_BLOQUEO_DEFECTO, 0.8)

local function reproducir(s: Sound, tono: number)
	s.PlaybackSpeed = tono * (0.95 + math.random() * 0.1)
	s.TimePosition = 0
	s:Play()
end

--------------------------------------------------------------------------------
-- Sacudida de camara
--------------------------------------------------------------------------------

local sacudidaInicio = 0
local sacudidaFin = 0
local sacudidaFuerza = 0
local desplazamientoAplicado: CFrame? = nil

-- Antes del script de camara: deshacer el desplazamiento del frame anterior
RunService:BindToRenderStep("SacudidaDanoAntes", Enum.RenderPriority.Camera.Value - 1, function()
	local camara = Workspace.CurrentCamera
	if camara and desplazamientoAplicado then
		camara.CFrame = camara.CFrame * desplazamientoAplicado:Inverse()
	end
	desplazamientoAplicado = nil
end)

-- Despues del script de camara: aplicar el nuevo desplazamiento
RunService:BindToRenderStep("SacudidaDanoDespues", Enum.RenderPriority.Camera.Value + 1, function()
	local ahora = os.clock()
	local camara = Workspace.CurrentCamera
	if not camara or ahora >= sacudidaFin then
		return
	end
	local k = (sacudidaFin - ahora) / math.max(0.001, sacudidaFin - sacudidaInicio)
	local a = sacudidaFuerza * k * k
	local t = ahora * 28
	local d = CFrame.new(math.noise(t, 3.1) * 0.25 * a, math.noise(t, 8.7) * 0.25 * a, 0)
		* CFrame.Angles(math.noise(t, 1.7) * 0.04 * a, math.noise(t, 5.3) * 0.04 * a, math.noise(t, 9.9) * 0.03 * a)
	camara.CFrame = camara.CFrame * d
	desplazamientoAplicado = d
end)

local function sacudir(fuerza: number, duracion: number)
	local ahora = os.clock()
	if ahora < sacudidaFin and fuerza < sacudidaFuerza then
		return
	end
	sacudidaInicio = ahora
	sacudidaFin = ahora + duracion
	sacudidaFuerza = fuerza
end

--------------------------------------------------------------------------------
-- Retroceso (el personaje pertenece a este cliente, por eso se aplica aqui)
--------------------------------------------------------------------------------

local retrocesoActual: LinearVelocity? = nil

local function aplicarRetroceso(direccion: Vector3, fuerza: number, vertical: number)
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		return
	end
	if retrocesoActual then
		retrocesoActual:Destroy()
		retrocesoActual = nil
	end

	local att = raiz:FindFirstChild("RootAttachment") or raiz:FindFirstChild("AtRetroceso")
	if not att or not att:IsA("Attachment") then
		att = Instance.new("Attachment")
		att.Name = "AtRetroceso"
		att.Parent = raiz
	end

	local lv = Instance.new("LinearVelocity")
	lv.Name = "RetrocesoDano"
	lv.Attachment0 = att :: Attachment
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = direccion * fuerza + Vector3.new(0, vertical, 0)
	lv.MaxForce = raiz.AssemblyMass * 4000
	lv.Parent = raiz
	retrocesoActual = lv

	task.delay(DURACION_RETROCESO, function()
		if retrocesoActual == lv then
			retrocesoActual = nil
		end
		lv:Destroy()
	end)
end

--------------------------------------------------------------------------------
-- Evento del servidor
--------------------------------------------------------------------------------

local function numero(v: any, minimo: number, maximo: number): number
	if type(v) ~= "number" or v ~= v then
		return minimo
	end
	return math.clamp(v, minimo, maximo)
end

FeedbackDano.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	local dano = numero(datos.dano, 0, 100000)
	local bloqueado = datos.bloqueado == true
	local guardiaRota = datos.guardiaRota == true
	local fuerza = numero(datos.fuerza, 0, FUERZA_MAXIMA)
	local vertical = numero(datos.vertical, 0, VERTICAL_MAXIMA)
	local intensidad = numero(datos.sacudida, 0, 1.5)

	local direccion = Vector3.zero
	if typeof(datos.direccion) == "Vector3" then
		local d = Vector3.new(datos.direccion.X, 0, datos.direccion.Z)
		if d.Magnitude > 0.01 then
			direccion = d.Unit
		end
	end

	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local vidaMax = if hum and hum.MaxHealth > 0 then hum.MaxHealth else 100
	local proporcion = math.clamp((dano / vidaMax) * 3, 0, 1)

	if dano > 0 then
		if bloqueado and not guardiaRota then
			destellar(Color3.fromRGB(205, 18, 18), 0.86, 0.55)
			reproducir(sonidoBloqueo, 1.6)
		else
			destellar(Color3.fromRGB(205, 18, 18), 0.72 - 0.27 * proporcion, 0.2 - 0.2 * proporcion)
			reproducir(sonidoImpacto, 0.8)
		end
	else
		-- Golpe anulado por el escudo: destello azulado suave, sin rojo
		destellar(Color3.fromRGB(150, 190, 255), 0.88, 0.8)
		reproducir(sonidoBloqueo, 1.8)
	end

	sacudir(intensidad, 0.22 + 0.12 * intensidad)

	if direccion.Magnitude > 0 and (fuerza > 0 or vertical > 0) then
		aplicarRetroceso(direccion, fuerza, vertical)
	end
end)