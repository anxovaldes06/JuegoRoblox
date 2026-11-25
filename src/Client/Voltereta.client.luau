--!strict
-- Voltereta / esquiva (tecla Q o boton B del mando) con enfriamiento de 1.5 s.
--
-- La direccion sale de Humanoid.MoveDirection comparada con la camara: Adelante, Atras, Izquierda o
-- Derecha (quieto = Adelante). Durante la voltereta el personaje mira hacia donde mira la camara, de
-- modo que cada animacion direccional cuadra con el desplazamiento. El impulso es un LinearVelocity
-- en modo Plano (solo X/Z: la gravedad sigue actuando) que arranca rapido y se frena suavemente.
--
-- Animaciones: rellena ANIMACIONES con tus AnimationId ("rbxassetid://..."). Las que queden vacias usan
-- una voltereta procedural que solo ve el jugador local; las animaciones reales (Animator) se replican
-- solas al resto de jugadores, igual que el movimiento del personaje.

local ANIMACIONES: { [string]: string } = {
	Adelante = "", -- <-- AnimationId voltereta hacia delante
	Atras = "", -- <-- AnimationId voltereta hacia atras
	Izquierda = "", -- <-- AnimationId voltereta a la izquierda
	Derecha = "", -- <-- AnimationId voltereta a la derecha
}
local VELOCIDAD_ANIMACION = 1

local COOLDOWN = 1.5 -- segundos entre volteretas
local DURACION = 0.5 -- duracion del impulso / de la voltereta procedural
local VELOCIDAD_INICIAL = 44 -- studs/s al empezar
local VELOCIDAD_FINAL = 12 -- studs/s al terminar (luego el Humanoid retoma el control)

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local FUENTE = "voltereta"
local ACCION = "Voltereta"

local listaEn = 0
local rodando = false
local pistas: { [string]: AnimationTrack } = {}

player:SetAttribute("VolteretaCooldown", COOLDOWN) -- atributo local (lo lee la Hotbar)

local function plano(v: Vector3): Vector3
	local p = Vector3.new(v.X, 0, v.Z)
	return if p.Magnitude > 1e-3 then p.Unit else Vector3.zero
end

-- Direccion de la voltereta y tipo de animacion respecto a la camara
local function calcularDireccion(hum: Humanoid, raiz: BasePart): (Vector3, string, Vector3)
	local camara = Workspace.CurrentCamera
	local frente = plano(if camara then camara.CFrame.LookVector else raiz.CFrame.LookVector)
	if frente == Vector3.zero then
		frente = plano(raiz.CFrame.LookVector)
	end
	local derecha = frente:Cross(Vector3.yAxis) -- derecha en el plano horizontal
	local mov = plano(hum.MoveDirection)
	if mov == Vector3.zero then
		-- Quieto: hacia delante del personaje
		local delante = plano(raiz.CFrame.LookVector)
		return delante, "Adelante", delante
	end
	local f = mov:Dot(frente)
	local r = mov:Dot(derecha)
	local tipo: string
	if math.abs(f) >= math.abs(r) then
		tipo = if f > 0 then "Adelante" else "Atras"
	else
		tipo = if r > 0 then "Derecha" else "Izquierda"
	end
	return mov, tipo, frente
end

local function pistaPara(hum: Humanoid, tipo: string): AnimationTrack?
	local id = ANIMACIONES[tipo]
	if not id or id == "" then
		return nil
	end
	local existente = pistas[tipo]
	if existente then
		return existente
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local pista = animator:LoadAnimation(anim)
	pista.Priority = Enum.AnimationPriority.Action2
	pista.Looped = false
	pistas[tipo] = pista
	return pista
end

-- Voltereta procedural (sin AnimationId): giro completo de la raiz con el cuerpo encogido.
local function poseProcedural(char: Model, tipo: string, u: number)
	local e = 1 - (1 - u) * (1 - u) -- arranca rapido y frena
	local w = math.sin(math.pi * u) -- encogido: 0 -> 1 -> 0
	local giro = 2 * math.pi * e
	local rot: CFrame
	if tipo == "Adelante" then
		rot = CFrame.Angles(-giro, 0, 0)
	elseif tipo == "Atras" then
		rot = CFrame.Angles(giro, 0, 0)
	elseif tipo == "Izquierda" then
		rot = CFrame.Angles(0, 0, giro)
	else
		rot = CFrame.Angles(0, 0, -giro)
	end
	AnimacionJugador.establecer(char, FUENTE, "Raiz", CFrame.new(0, -1.7 * w, 0) * rot)
	AnimacionJugador.establecer(char, FUENTE, "Cuello", CFrame.Angles(-0.5 * w, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "Cintura", CFrame.Angles(-0.35 * w, 0, 0))
	for _, lado in ipairs({ "Der", "Izq" }) do
		AnimacionJugador.establecer(char, FUENTE, "Cadera" .. lado, CFrame.Angles(1.5 * w, 0, 0))
		AnimacionJugador.establecer(char, FUENTE, "Rodilla" .. lado, CFrame.Angles(-1.9 * w, 0, 0))
		AnimacionJugador.establecer(char, FUENTE, "Hombro" .. lado, CFrame.Angles(0.9 * w, 0, 0))
		AnimacionJugador.establecer(char, FUENTE, "Codo" .. lado, CFrame.Angles(1.2 * w, 0, 0))
		for _, j in ipairs({ "Cadera", "Rodilla", "Hombro", "Codo" }) do
			AnimacionJugador.anularAnimador(char, FUENTE, j .. lado, w)
		end
	end
end

local function rodar()
	if rodando or os.clock() < listaEn then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") then
		return
	end
	local estado = hum:GetState()
	if hum.Sit or hum.FloorMaterial == Enum.Material.Air
		or estado == Enum.HumanoidStateType.Swimming
		or estado == Enum.HumanoidStateType.Climbing
		or estado == Enum.HumanoidStateType.Ragdoll then
		return -- solo en el suelo
	end

	rodando = true
	listaEn = os.clock() + COOLDOWN
	player:SetAttribute("VolteretaListaEn", listaEn)

	local direccion, tipo, mirar = calcularDireccion(hum, raiz)

	-- Mirar hacia la camara durante la voltereta para que la animacion direccional cuadre
	local autoRotar = hum.AutoRotate
	hum.AutoRotate = false
	raiz.CFrame = CFrame.lookAt(raiz.Position, raiz.Position + mirar)

	-- Impulso: LinearVelocity en el plano horizontal (la Y queda libre para la gravedad)
	local adjunto = raiz:FindFirstChild("RootAttachment") or raiz:FindFirstChild("RootRigAttachment")
	local creado: Attachment? = nil
	if not adjunto or not adjunto:IsA("Attachment") then
		local a = Instance.new("Attachment")
		a.Name = "AdjuntoVoltereta"
		a.Parent = raiz
		creado = a
		adjunto = a
	end
	local impulso = Instance.new("LinearVelocity")
	impulso.Name = "ImpulsoVoltereta"
	impulso.Attachment0 = adjunto :: Attachment
	impulso.RelativeTo = Enum.ActuatorRelativeTo.World
	impulso.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	impulso.PrimaryTangentAxis = Vector3.xAxis
	impulso.SecondaryTangentAxis = Vector3.zAxis
	impulso.MaxForce = math.max(20000, raiz.AssemblyMass * 900)
	impulso.PlaneVelocity = Vector2.new(direccion.X, direccion.Z) * VELOCIDAD_INICIAL
	impulso.Parent = raiz

	local pista = pistaPara(hum, tipo)
	if pista then
		pista:Play(0.05, 1, VELOCIDAD_ANIMACION)
	end

	local inicio = os.clock()
	local conexion: RBXScriptConnection
	local function terminar()
		conexion:Disconnect()
		impulso:Destroy()
		if creado then
			creado:Destroy()
		end
		AnimacionJugador.limpiarFuente(char, FUENTE)
		if hum.Parent then
			hum.AutoRotate = autoRotar
		end
		rodando = false
	end
	conexion = RunService.Heartbeat:Connect(function()
		local u = (os.clock() - inicio) / DURACION
		if u >= 1 or not char.Parent or hum.Health <= 0 then
			terminar()
			return
		end
		-- frenado suave (ease-out)
		local v = VELOCIDAD_INICIAL + (VELOCIDAD_FINAL - VELOCIDAD_INICIAL) * (1 - (1 - u) * (1 - u))
		impulso.PlaneVelocity = Vector2.new(direccion.X, direccion.Z) * v
		if not pista then
			poseProcedural(char, tipo, u)
		end
	end)
end

local function manejar(_: string, estado: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if estado == Enum.UserInputState.Begin then
		rodar()
	end
	return Enum.ContextActionResult.Sink
end

-- ContextActionService no dispara la accion mientras se escribe en el chat
ContextActionService:BindAction(ACCION, manejar, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
ContextActionService:SetTitle(ACCION, "Rodar")
ContextActionService:SetPosition(ACCION, UDim2.new(1, -260, 1, -150))

player.CharacterAdded:Connect(function()
	pistas = {}
	rodando = false
end)
