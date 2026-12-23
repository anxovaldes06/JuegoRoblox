--!strict
-- Voltereta / esquiva (tecla LeftShift, solo a pie, o boton B del mando) con enfriamiento de 1.5 s.
-- (2026-12-09: antes Q; Q cambia ahora el hueco de pocion activo y R bebe la del hueco.)
--
-- La direccion sale de Humanoid.MoveDirection comparada con la camara: Adelante, Atras, Izquierda o
-- Derecha (quieto = Adelante). Durante la voltereta el personaje mira hacia donde mira la camara, de
-- modo que cada animacion direccional cuadra con el desplazamiento. El impulso es un LinearVelocity
-- en modo Plano (solo X/Z: la gravedad sigue actuando) que arranca rapido y se frena suavemente.
--
-- Animaciones: rellena ANIMACIONES con tus AnimationId ("rbxassetid://..."); el Animator las replica
-- solo. Las que queden vacias usan la voltereta procedural de AnimacionesExtra: este cliente la
-- reproduce al instante y el servidor publica el atributo AnimVoltereta para que los demas clientes la
-- vean (AnimacionJugadores).
--
-- Estamina: cada voltereta cuesta Player.CosteVoltereta (lo publica SistemaCombate, 20 por defecto).
-- Si EstaminaActual no llega, no se rueda. Se avisa SIEMPRE al servidor (remote AnimacionCombate
-- "Voltereta", tipo, procedural) porque es quien cobra la estamina.
--
-- (2026-12-04) Tactil: en vez del boton de ContextActionService hay un boton propio y compacto "Rodar" en el
-- arco de la derecha (ControladorInputs.botonTactil("Rodar"), justo encima del boton de saltar, sin pisarlo):
-- su velo muestra el enfriamiento y avisa en rojo "SIN EST." si no hay estamina. Se oculta a caballo.

-- (2026-12-23) DASH SOMBRIO: con el Vestido de la Parca puesto, teletransporte corto entre humo negro (16 studs, 7 s de
-- recarga, 25 de estamina; constantes en AnimacionesExtra.DASH).
--   PC: doble toque a W/A/S/D (o flechas arriba/abajo) hacia donde te quieres mover. Movil: boton propio "SOMBRA" en el
--   arco, hacia donde apunta el joystick (quieto = hacia delante). Mando: pulsar el stick izquierdo (L3).
--   No atraviesa paredes ni salta precipicios: recorre el camino por tramos siguiendo el suelo y se queda en el ultimo
--   punto libre. Si pasa a traves de enemigos y NPC. No se puede en el aire, a caballo, con el escudo alzado ni rodando.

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
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local AnimacionCombateRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AnimacionCombate") :: RemoteEvent

local ACCION = "Voltereta"
local COSTE_POR_DEFECTO = 20
local COSTE_DASH_REFERENCIA = 18 -- COSTE_VOLTERETA base del servidor: CosteVoltereta / 18 = rebaja de las pociones

local listaEn = 0
local avisoEstaminaHasta = 0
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

local function costeVoltereta(): number
	local c = player:GetAttribute("CosteVoltereta")
	return if type(c) == "number" then c else COSTE_POR_DEFECTO
end

-- Estamina que publica el servidor (si aun no ha llegado, se deja rodar y el servidor decide).
local function hayEstamina(): boolean
	local actual = player:GetAttribute("EstaminaActual")
	return type(actual) ~= "number" or actual >= costeVoltereta()
end

-- Aviso local breve (mismo efecto visual que el remote Aviso, sin esperar al servidor).
local function avisarSinEstamina()
	local ahora = os.clock()
	if ahora < avisoEstaminaHasta then
		return
	end
	avisoEstaminaHasta = ahora + 1.2
	player:SetAttribute("VolteretaSinEstamina", ahora) -- la Hotbar parpadea en rojo
end

local function rodar()
	if rodando or os.clock() < listaEn then
		return
	end
	if not hayEstamina() then
		avisarSinEstamina()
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
	local indiceTipo = table.find(AnimacionesExtra.TIPOS_VOLTERETA, tipo) or 1
	if pista then
		pista:Play(0.05, 1, VELOCIDAD_ANIMACION) -- el Animator la replica solo
		AnimacionCombateRemote:FireServer("Voltereta", indiceTipo, false) -- solo cobra la estamina
	else
		-- Procedural: al instante aqui y, via servidor (atributo AnimVoltereta), en los demas clientes
		AnimacionesExtra.voltereta(char, tipo)
		AnimacionCombateRemote:FireServer("Voltereta", indiceTipo, true)
	end

	local inicio = os.clock()
	local conexion: RBXScriptConnection
	local function terminar()
		conexion:Disconnect()
		impulso:Destroy()
		if creado then
			creado:Destroy()
		end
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
	end)
end

--------------------------------------------------------------------------------
-- DASH SOMBRIO (Vestido de la Parca)
--------------------------------------------------------------------------------

local DASH = AnimacionesExtra.DASH
local DashSombra = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DashSombra") :: RemoteEvent
local VENTANA_DOBLE = 0.27 -- s maximos entre las dos pulsaciones
local TOQUE_CORTO = 0.2 -- s: la primera pulsacion tiene que ser un toque, no ir andando
local PASO_DASH = 1.6 -- studs de cada tramo
local ESCALON = 2.4 -- studs que puede subir en un tramo
local CAIDA = 6 -- studs que puede bajar en un tramo (mas = precipicio: se queda en el borde)
local dashListoEn = 0
player:SetAttribute("DashCooldown", DASH.enfriamiento)

local function llevaVestido(): boolean
	local char = player.Character
	return char ~= nil and char:FindFirstChild(DASH.pieza) ~= nil
end

local function costeDash(): number
	return DASH.estamina * (costeVoltereta() / COSTE_DASH_REFERENCIA)
end

local function hayEstaminaDash(): boolean
	local actual = player:GetAttribute("EstaminaActual")
	return type(actual) ~= "number" or actual >= costeDash()
end

-- Ultimo punto libre hacia `direccion`: tramo a tramo, cuerpo contra paredes y rayo al suelo.
local function destinoDash(char: Model, hum: Humanoid, raiz: BasePart, direccion: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.CollisionGroup = raiz.CollisionGroup
	params.RespectCanCollide = true
	params.IgnoreWater = false
	local excluir: { Instance } = { char }
	params.FilterDescendantsInstances = excluir
	-- Los seres vivos (enemigos, NPC, jugadores) no son pared: se quitan del filtro y se repite
	local function lanzar(consulta: () -> RaycastResult?): RaycastResult?
		for _ = 1, 12 do
			local r = consulta()
			if not r then
				return nil
			end
			local ser: Model? = r.Instance:FindFirstAncestorOfClass("Model")
			while ser and not ser:FindFirstChildOfClass("Humanoid") do
				ser = ser:FindFirstAncestorOfClass("Model")
			end
			if not ser then
				return r
			end
			table.insert(excluir, ser)
			params.FilterDescendantsInstances = excluir
		end
		return consulta()
	end
	local alturaRaiz = hum.HipHeight + raiz.Size.Y / 2
	local caja = Vector3.new(1.8, 3.6, 1.8)
	local centroCaja = 0.7 + caja.Y / 2 -- por encima de los bordillos
	local pies = raiz.Position - Vector3.new(0, alturaRaiz, 0)
	local recorrido = 0
	while recorrido < DASH.distancia - 0.01 do
		local avance = direccion * math.min(PASO_DASH, DASH.distancia - recorrido)
		local arriba = pies + Vector3.new(0, ESCALON + 0.3, 0)
		local suelo = lanzar(function()
			return Workspace:Raycast(arriba + avance, Vector3.new(0, -(ESCALON + 0.3 + CAIDA), 0), params)
		end)
		if not suelo or suelo.Material == Enum.Material.Water or suelo.Normal.Y < 0.5 then
			break
		end
		local sube = math.max(0, suelo.Position.Y - pies.Y)
		local desde = CFrame.new(pies + Vector3.new(0, centroCaja, 0))
		if sube > 0.05 and lanzar(function()
			return Workspace:Blockcast(desde, caja, Vector3.new(0, sube, 0), params)
		end) then
			break
		end
		if lanzar(function()
			return Workspace:Blockcast(desde + Vector3.new(0, sube, 0), caja, avance, params)
		end) then
			break
		end
		pies = suelo.Position
		recorrido += avance.Magnitude
	end
	if recorrido < DASH.minimo then
		return nil
	end
	return pies + Vector3.new(0, alturaRaiz + 0.05, 0)
end

local function dash(direccion: Vector3?)
	if rodando or os.clock() < dashListoEn or not llevaVestido() or ControladorInputs.hayMenuAbierto() then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") or raiz.Anchored then
		return
	end
	local estado = hum:GetState()
	if hum.Sit or hum.SeatPart or player:GetAttribute("Montado") == true or player:GetAttribute("Bloqueando") == true
		or hum.FloorMaterial == Enum.Material.Air
		or estado == Enum.HumanoidStateType.Swimming
		or estado == Enum.HumanoidStateType.Climbing
		or estado == Enum.HumanoidStateType.Ragdoll then
		return
	end
	if not hayEstaminaDash() then
		player:SetAttribute("DashSinEstamina", os.clock())
		return
	end
	local dir = plano(direccion or hum.MoveDirection)
	if dir == Vector3.zero then
		dir = plano(raiz.CFrame.LookVector)
	end
	local destino = destinoDash(char, hum, raiz, dir)
	if not destino then
		return -- pared o borde pegados: no se gasta
	end
	dashListoEn = os.clock() + DASH.enfriamiento
	player:SetAttribute("DashListoEn", dashListoEn)

	local origen = raiz.Position
	AnimacionesExtra.dashSombra(char, origen, destino)
	char:PivotTo(CFrame.lookAt(destino, destino + dir) * raiz.CFrame:ToObjectSpace(char:GetPivot()))
	raiz.AssemblyLinearVelocity = dir * 14
	DashSombra:FireServer(origen, destino)

	-- La camara no salta: recorre la distancia en un instante
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.Heartbeat:Connect(function()
		local u = (os.clock() - inicio) / 0.18
		if u >= 1 or not raiz.Parent then
			conexion:Disconnect()
			hum.CameraOffset = Vector3.zero
			return
		end
		hum.CameraOffset = raiz.CFrame:VectorToObjectSpace((origen - destino) * (1 - u) ^ 2)
	end)
end

-- PC: doble toque de una direccion. Se compara con la camara, igual que al andar; si se mantiene otra tecla
-- (W + doble D) el dash sale en diagonal.
do
	local TECLAS: { [Enum.KeyCode]: Vector2 } = {
		[Enum.KeyCode.W] = Vector2.new(0, 1),
		[Enum.KeyCode.Up] = Vector2.new(0, 1),
		[Enum.KeyCode.S] = Vector2.new(0, -1),
		[Enum.KeyCode.Down] = Vector2.new(0, -1),
		[Enum.KeyCode.A] = Vector2.new(-1, 0),
		[Enum.KeyCode.D] = Vector2.new(1, 0),
	}
	local ultimaTecla: Enum.KeyCode? = nil
	local pulsadaEn, toqueEn = 0, -1
	UserInputService.InputBegan:Connect(function(input: InputObject)
		local tecla = input.KeyCode
		if tecla == Enum.KeyCode.ButtonL3 then
			dash(nil)
			return
		end
		if not TECLAS[tecla] or UserInputService:GetFocusedTextBox() then
			return
		end
		local ahora = os.clock()
		local doble = tecla == ultimaTecla and toqueEn > 0 and ahora - pulsadaEn <= VENTANA_DOBLE
		ultimaTecla, pulsadaEn, toqueEn = tecla, ahora, -1
		if not doble then
			return
		end
		ultimaTecla = nil
		local suma = Vector2.zero
		for t, v in pairs(TECLAS) do
			if t == tecla or UserInputService:IsKeyDown(t) then
				suma += v
			end
		end
		local camara = Workspace.CurrentCamera
		local frente = plano(if camara then camara.CFrame.LookVector else Vector3.zero)
		if frente ~= Vector3.zero and suma.Magnitude > 0 then
			dash(frente * suma.Y + frente:Cross(Vector3.yAxis) * suma.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == ultimaTecla then
			toqueEn = if os.clock() - pulsadaEn <= TOQUE_CORTO then os.clock() else -1
		end
	end)
end

-- A caballo (atributo Montado o sentado en la silla) Shift es el GALOPE de ControlMontura: la voltereta no
-- se dispara y la tecla se deja pasar (ControlMontura lee IsKeyDown, que no depende de CAS).
local function vaMontado(): boolean
	if player:GetAttribute("Montado") == true then
		return true
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and (hum.Sit or hum.SeatPart ~= nil)
end

local function manejar(_: string, estado: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if vaMontado() or ControladorInputs.hayMenuAbierto() then
		return Enum.ContextActionResult.Pass
	end
	if estado == Enum.UserInputState.Begin then
		rodar()
	end
	return Enum.ContextActionResult.Sink
end

-- (2026-12-09) La voltereta pasa de Q a LeftShift (Q cambia el hueco de pocion activo; ver BarraPociones).
-- ContextActionService no dispara la accion mientras se escribe en el chat. Sin boton tactil de CAS: en
-- movil se usa el boton propio del arco (abajo). Prioridad alta para ganar al Shift-Lock de Roblox, que
-- ademas se mueve a LeftControl / RightShift (abajo).
ContextActionService:BindActionAtPriority(
	ACCION,
	manejar,
	false,
	Enum.ContextActionPriority.High.Value,
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.ButtonB
)

-- El Shift-Lock de Roblox (MouseLockController del PlayerModule) usa LeftShift por defecto. Se reasigna a
-- LeftControl y RightShift con su StringValue "BoundKeys" (el modulo escucha sus cambios), asi LeftShift
-- queda solo para rodar y el bloqueo de camara sigue disponible.
task.spawn(function()
	local scripts = player:WaitForChild("PlayerScripts", 20)
	local modulo = scripts and scripts:WaitForChild("PlayerModule", 20)
	local camara = modulo and modulo:WaitForChild("CameraModule", 20)
	local bloqueo = camara and camara:WaitForChild("MouseLockController", 20)
	if not bloqueo then
		return
	end
	local teclas = bloqueo:FindFirstChild("BoundKeys")
	if not teclas then
		teclas = bloqueo:WaitForChild("BoundKeys", 10)
	end
	if not teclas then
		local nuevo = Instance.new("StringValue")
		nuevo.Name = "BoundKeys"
		nuevo.Parent = bloqueo
		teclas = nuevo
	end
	if teclas and teclas:IsA("StringValue") then
		teclas.Value = "LeftControl,RightShift"
	end
end)

player.CharacterAdded:Connect(function()
	pistas = {}
	rodando = false
end)

-- Boton tactil "Rodar": enfriamiento en el velo y aviso de estamina. Se crea siempre: ControladorInputs solo lo
-- muestra mientras haya pantalla tactil (el Emulador de Studio la activa a mitad de partida).
do
	ControladorInputs.asignarBotonTactil("Rodar", script, "🌀", "RODAR", rodar, nil)
	ControladorInputs.asignarBotonTactil("Sombra", script, "💨", "SOMBRA", function()
		dash(nil)
	end, nil)
	local MORADO = Color3.fromRGB(150, 96, 214)
	local ROJO = Color3.fromRGB(226, 76, 76)
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.05 then
			return
		end
		acumulado = 0
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		-- A caballo no se rueda (rodar() ya lo impide): se esconde para no ocupar el arco
		ControladorInputs.mostrarBotonTactil("Rodar", hum ~= nil and not hum.Sit, script)
		local resto = listaEn - os.clock()
		local sinEstamina = not hayEstamina() or os.clock() < avisoEstaminaHasta
		if sinEstamina then
			ControladorInputs.estadoBotonTactil("Rodar", math.max(0.6, resto / COOLDOWN), "SIN EST.", ROJO, ROJO)
		elseif resto > 0 then
			ControladorInputs.estadoBotonTactil("Rodar", resto / COOLDOWN, string.format("%.1fs", resto), nil, nil)
		else
			ControladorInputs.estadoBotonTactil("Rodar", 0, "RODAR", nil, nil)
		end
		-- Dash sombrio: el boton solo existe con el Vestido de la Parca puesto
		local vestido = llevaVestido()
		player:SetAttribute("DashDisponible", vestido) -- atributo local (lo lee la Hotbar)
		ControladorInputs.mostrarBotonTactil("Sombra", vestido and hum ~= nil and not hum.Sit, script)
		local restoDash = dashListoEn - os.clock()
		if restoDash > 0 then
			ControladorInputs.estadoBotonTactil("Sombra", restoDash / DASH.enfriamiento, string.format("%.1fs", restoDash), nil, nil)
		elseif not hayEstaminaDash() then
			ControladorInputs.estadoBotonTactil("Sombra", 0.6, "SIN EST.", ROJO, ROJO)
		else
			ControladorInputs.estadoBotonTactil("Sombra", 0, "SOMBRA", MORADO, nil)
		end
	end)
end
