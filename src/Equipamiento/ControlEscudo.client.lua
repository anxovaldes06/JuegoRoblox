--!strict
-- Control de Escudo en Cliente: Click Derecho, HUD y animacion procedural del escudo.
--
-- El modelo detallado del escudo (EscudoEquipado) lo construye y suelda el servidor en la mano izquierda
-- con un Motor6D "AgarreEscudo" (ver SistemaCombate.equiparEscudoVisual y ModelosEquipo.construirEscudo).
-- Aqui, solo en el cliente local:
--   * al mantener Click Derecho el brazo izquierdo sube y cruza al frente (AnimacionJugador) y el escudo
--     se desplaza de la posicion de reposo a la guardia, delante del torso;
--   * al recibir EscudoFeedback "bloqueo_exitoso" el escudo retrocede con un muelle y suelta chispas;
--   * con "guardia_rota" el escudo sale despedido hacia un lado y el brazo cae.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local EscudoEstado = Remotes:WaitForChild("EscudoEstado") :: RemoteEvent
local EscudoFeedback = Remotes:WaitForChild("EscudoFeedback") :: RemoteEvent
local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local bloqueandoLocal = false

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
gui.Parent = playerGui

local marco = Instance.new("Frame")
marco.Size = UDim2.fromOffset(190, 34)
marco.Position = UDim2.new(0.5, -95, 1, -112)
marco.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
marco.BackgroundTransparency = 0.2
marco.BorderSizePixel = 0
marco.Parent = gui

local cMarco = Instance.new("UICorner")
cMarco.CornerRadius = UDim.new(0, 8)
cMarco.Parent = marco

local textoEstado = Instance.new("TextLabel")
textoEstado.Size = UDim2.fromScale(1, 1)
textoEstado.BackgroundTransparency = 1
textoEstado.Font = Enum.Font.GothamBold
textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
textoEstado.TextSize = 12
textoEstado.Parent = marco

--------------------------------------------------------------------------------
-- Animacion procedural
--------------------------------------------------------------------------------

local VELOCIDAD_GUARDIA = 12
local guardia = 0 -- 0 = reposo, 1 = escudo al frente
local retroceso = 0 -- desplazamiento del muelle tras un bloqueo
local velRetroceso = 0
local roto = 0 -- 1 -> 0 tras una guardia rota
local chispas: ParticleEmitter? = nil
local ultimoModelo: Model? = nil

local function suave(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function obtenerChispas(raiz: BasePart): ParticleEmitter
	local e = chispas
	if e and e.Parent == raiz then
		return e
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
	chispas = nuevo
	return nuevo
end

local function modeloEscudo(char: Model): (Model?, BasePart?, Motor6D?)
	local m = char:FindFirstChild("EscudoEquipado")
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

local function limpiarAnimacion()
	guardia = 0
	retroceso = 0
	velRetroceso = 0
	roto = 0
	local char = player.Character
	if char then
		AnimacionJugador.limpiarFuente(char, "escudo")
	end
end

local escudoActivoAnterior = false

RunService.RenderStepped:Connect(function(dt: number)
	local char = player.Character
	if not char or not char.Parent then
		return
	end
	dt = math.min(dt, 0.1)

	local objetivo = if bloqueandoLocal then 1 else 0
	guardia += (objetivo - guardia) * math.min(1, dt * VELOCIDAD_GUARDIA)
	if math.abs(objetivo - guardia) < 0.002 then
		guardia = objetivo
	end

	-- Muelle del retroceso (bloqueo) y desvanecimiento de la guardia rota
	local acel = -190 * retroceso - 17 * velRetroceso
	velRetroceso += acel * dt
	retroceso += velRetroceso * dt
	if math.abs(retroceso) < 0.001 and math.abs(velRetroceso) < 0.01 then
		retroceso = 0
		velRetroceso = 0
	end
	roto = math.max(0, roto - dt * 1.7)

	local g = suave(guardia)
	local activo = g > 0.001 or retroceso ~= 0 or roto > 0
	local rig = AnimacionJugador.obtener(char)
	if not rig then
		return
	end

	if activo then
		-- Brazo izquierdo: sube al frente y cruza hacia el centro del pecho
		local elevacion = 1.2 * g - 0.5 * retroceso - 0.95 * roto
		local barrido = -0.8 * g + 0.2 * roto
		local hombro = CFrame.Angles(0, barrido, 0) * CFrame.Angles(elevacion, 0, 0)
		AnimacionJugador.establecer(char, "escudo", "HombroIzq", hombro)
		AnimacionJugador.establecer(char, "escudo", "CodoIzq", CFrame.Angles(0.95 * g + 0.35 * roto - 0.2 * retroceso, 0, 0))
		local factor = if rig.r15 then 1 else 0.6
		AnimacionJugador.establecer(
			char,
			"escudo",
			"Cintura",
			CFrame.Angles((0.05 * g - 0.1 * retroceso) * factor, (0.16 * g - 0.12 * roto) * factor, 0)
		)
		escudoActivoAnterior = true
	elseif escudoActivoAnterior then
		AnimacionJugador.limpiarFuente(char, "escudo")
		escudoActivoAnterior = false
	end

	-- Posicion del propio escudo: mezcla entre reposo en el brazo y guardia delante del torso
	local modelo, raiz, joint = modeloEscudo(char)
	if modelo ~= ultimoModelo then
		ultimoModelo = modelo
		chispas = nil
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
		* CFrame.new(0, 0, 0.55 * retroceso)
		* CFrame.Angles(-0.14 * retroceso, 0.1 * retroceso, 0)
	local mundo = mundoReposo:Lerp(mundoGuardia, g)
	if roto > 0 then
		mundo = mundo * CFrame.new(-0.9 * roto, -0.8 * roto, 0.3 * roto) * CFrame.Angles(0.2 * roto, 0.5 * roto, -0.85 * roto)
	end
	joint.C0 = mano.CFrame:ToObjectSpace(mundo)
end)

--------------------------------------------------------------------------------
-- Entradas y feedback del servidor
--------------------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if procesado then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 and not bloqueandoLocal then
		bloqueandoLocal = true
		textoEstado.Text = "ESCUDO: BLOQUEANDO"
		textoEstado.TextColor3 = Color3.fromRGB(110, 220, 255)
		EscudoEstado:FireServer(true)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and bloqueandoLocal then
		bloqueandoLocal = false
		textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
		textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
		EscudoEstado:FireServer(false)
	end
end)

player.CharacterAdded:Connect(function()
	bloqueandoLocal = false
	limpiarAnimacion()
	escudoActivoAnterior = false
	ultimoModelo = nil
	chispas = nil
end)

EscudoFeedback.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	bloqueandoLocal = datos.bloqueando == true

	if datos.evento == "guardia_rota" then
		roto = 1
		velRetroceso = 7
		textoEstado.Text = "ESCUDO: GUARDIA ROTA"
		textoEstado.TextColor3 = Color3.fromRGB(255, 95, 95)
	elseif datos.evento == "bloqueo_exitoso" then
		velRetroceso = 9
		local char = player.Character
		if char then
			local _, raiz = modeloEscudo(char)
			if raiz then
				obtenerChispas(raiz):Emit(12)
			end
		end
		textoEstado.Text = "ESCUDO: GOLPE BLOQUEADO"
		textoEstado.TextColor3 = Color3.fromRGB(120, 255, 145)
	elseif datos.enCooldown then
		textoEstado.Text = "ESCUDO: ENFRIANDO"
		textoEstado.TextColor3 = Color3.fromRGB(255, 185, 95)
	elseif bloqueandoLocal then
		textoEstado.Text = "ESCUDO: BLOQUEANDO"
		textoEstado.TextColor3 = Color3.fromRGB(110, 220, 255)
	else
		textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
		textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
	end
end)
