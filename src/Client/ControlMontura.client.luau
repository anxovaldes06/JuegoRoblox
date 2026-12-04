--!strict
-- ControlMontura (StarterPlayerScripts, 2026-12-04): entrada y conduccion de la MONTURA (el caballo del
-- jugador). (Las mascotas acompanantes son otra cosa: ranura AM1, MascotasJugadores.)
--
--   * [V] (o el boton Y del mando) y el boton tactil "Montura" (arriba del arco de botones de la derecha,
--     ControladorInputs) piden al servidor montar / bajar (remote AlternarMontura). No se dispara con un menu
--     abierto ni escribiendo en el chat. El enfriamiento lo marca el servidor (atributo MonturaListaEn) y se
--     ve en el boton tactil.
--   * Conduccion: el caballo es de este cliente en la red (SistemaMontura le da la propiedad), asi que aqui se
--     fijan cada frame la velocidad (LinearVelocity) y el giro (AlignOrientation) de su RaizMontura:
--       - Direccion relativa a la camara (WASD / joystick tactil / stick del mando): el caballo gira hacia
--         donde se pide con un giro maximo (mas lento al galope) y nunca anda de lado.
--       - Paso (joystick a medias), trote (a fondo / WASD) y galope (Shift, o el joystick/stick a fondo
--         durante ConfigMontura.TIEMPO_GALOPE s en movil y mando). Acelera y frena de forma progresiva.
--       - Flota sobre el suelo a su altura (raycast bajo la raiz); si no hay suelo, cae con la gravedad.
--     Espacio / el boton de saltar de Roblox bajan del caballo (el servidor lo guarda solo).
--   * Al montar: pose de jinete (AnimacionesExtra.montar: piernas abrazando el caballo y manos a las
--     riendas) y la camara se aleja un poco para ver el caballo entero.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ConfigMontura = require(ReplicatedStorage:WaitForChild("ConfigMontura"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AlternarMontura = Remotes:WaitForChild("AlternarMontura") :: RemoteEvent
local EstadoMontura = Remotes:WaitForChild("EstadoMontura") :: RemoteEvent

local player = Players.LocalPlayer
ControladorInputs.iniciar()

local ZOOM_MONTADO = 13 -- la camara se aleja hasta aqui al montar (luego se puede acercar con la rueda)

--------------------------------------------------------------------------------
-- Peticion al servidor (tecla V, boton Y del mando y boton tactil)
--------------------------------------------------------------------------------

local ultimoPedido = 0

local function restanteEnfriamiento(): number
	local lista = player:GetAttribute(ConfigMontura.ATRIBUTO_LISTA_EN)
	if type(lista) ~= "number" then
		return 0
	end
	return math.max(0, lista - Workspace:GetServerTimeNow())
end

local function pedirMontura()
	local ahora = os.clock()
	if ahora - ultimoPedido < 0.3 or restanteEnfriamiento() > 0.05 then
		return
	end
	ultimoPedido = ahora
	AlternarMontura:FireServer()
end

ControladorInputs.registrarMontura(pedirMontura)

local boton = ControladorInputs.asignarBotonTactil("Montura", script, "🐴", "MONTAR", pedirMontura, nil)

--------------------------------------------------------------------------------
-- Entrada de movimiento (PlayerModule de Roblox: teclado, joystick tactil y mando)
--------------------------------------------------------------------------------

local controles: any = nil
local function vectorEntrada(): Vector3?
	if not controles then
		local scripts = player:FindFirstChild("PlayerScripts")
		local modulo = scripts and scripts:FindFirstChild("PlayerModule")
		if modulo and modulo:IsA("ModuleScript") then
			local ok, pm = pcall(require, modulo)
			if ok and type(pm) == "table" and pm.GetControls then
				controles = pm:GetControls()
			end
		end
	end
	if controles then
		local ok, v = pcall(function()
			return controles:GetMoveVector()
		end)
		if ok and typeof(v) == "Vector3" then
			return v
		end
	end
	return nil
end

local function horizontal(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-4 then h.Unit else Vector3.zero
end

-- Direccion pedida en el mundo (relativa a la camara) con su intensidad 0..1
local function direccionPedida(hum: Humanoid): Vector3
	local entrada = vectorEntrada()
	local camara = Workspace.CurrentCamera
	if entrada and camara then
		local delante = horizontal(camara.CFrame.LookVector)
		local derecha = horizontal(camara.CFrame.RightVector)
		local v = derecha * entrada.X - delante * entrada.Z
		return if v.Magnitude > 1 then v.Unit else v
	end
	-- Respaldo: MoveDirection ya viene en el mundo y relativo a la camara
	return hum.MoveDirection
end

local function esAnalogico(): boolean
	local ultimo = UserInputService:GetLastInputType()
	return ultimo == Enum.UserInputType.Touch or string.find(ultimo.Name, "Gamepad", 1, true) ~= nil
end

local function pideGalope(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL3)
end

--------------------------------------------------------------------------------
-- Estado de la montura
--------------------------------------------------------------------------------

type Activa = {
	modelo: Model,
	raiz: BasePart,
	velocidadLineal: LinearVelocity,
	giro: AlignOrientation,
	altura: number,
	yaw: number,
	velocidad: number,
	vy: number,
	aFondo: number,
	personaje: Model,
}

local activa: Activa? = nil
local rayos = RaycastParams.new()
rayos.FilterType = Enum.RaycastFilterType.Exclude
rayos.IgnoreWater = true

local function yawDe(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end

local function envolver(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function alejarCamara()
	local minimo = player.CameraMinZoomDistance
	if minimo >= ZOOM_MONTADO or player.CameraMaxZoomDistance < ZOOM_MONTADO then
		return
	end
	player.CameraMinZoomDistance = ZOOM_MONTADO
	task.delay(0.2, function()
		player.CameraMinZoomDistance = minimo
	end)
end

local function empezar(modelo: Model, char: Model)
	local raiz = modelo:FindFirstChild("RaizMontura")
	local lv = raiz and raiz:FindFirstChild("VelocidadMontura")
	local ao = raiz and raiz:FindFirstChild("GiroMontura")
	if not (raiz and raiz:IsA("BasePart") and lv and lv:IsA("LinearVelocity") and ao and ao:IsA("AlignOrientation")) then
		return
	end
	local altura = modelo:GetAttribute("AlturaRaiz")
	activa = {
		modelo = modelo,
		raiz = raiz,
		velocidadLineal = lv,
		giro = ao,
		altura = if type(altura) == "number" then altura else 3.9,
		yaw = yawDe(raiz.CFrame.LookVector),
		velocidad = 0,
		vy = 0,
		aFondo = 0,
		personaje = char,
	}
	rayos.FilterDescendantsInstances = { modelo, char }
	AnimacionesExtra.montar(char, true)
	alejarCamara()
end

local function terminar()
	local a = activa
	activa = nil
	if a and a.personaje.Parent then
		AnimacionesExtra.montar(a.personaje, false)
	end
end

-- Montura del jugador en la que esta sentado ahora mismo (o nil)
local function monturaActual(): (Model?, Model?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local asiento = hum and hum.SeatPart
	local modelo = asiento and asiento.Parent
	if char and modelo and modelo:IsA("Model") and CollectionService:HasTag(modelo, ConfigMontura.ETIQUETA) and modelo:GetAttribute("Dueno") == player.UserId then
		return modelo, char
	end
	return nil, char
end

local function conducir(a: Activa, dt: number)
	local hum = a.personaje:FindFirstChildOfClass("Humanoid")
	if not hum or not a.raiz.Parent then
		return
	end
	local pedido = direccionPedida(hum)
	local intensidad = math.min(1, pedido.Magnitude)

	-- Galope: Shift (PC) / L3 (mando), o el joystick a fondo un rato en movil y mando
	if intensidad > 0.95 then
		a.aFondo += dt
	else
		a.aFondo = 0
	end
	local galope = pideGalope() or (esAnalogico() and a.aFondo >= ConfigMontura.TIEMPO_GALOPE)

	local objetivo = 0
	if intensidad >= 0.12 then
		objetivo = if galope then ConfigMontura.VEL_GALOPE elseif intensidad > 0.6 then ConfigMontura.VEL_TROTE else ConfigMontura.VEL_PASO
		-- Girar hacia donde se pide (mas despacio cuanto mas rapido va)
		local diferencia = envolver(yawDe(pedido) - a.yaw)
		local rapidez = math.clamp((a.velocidad - ConfigMontura.VEL_TROTE) / (ConfigMontura.VEL_GALOPE - ConfigMontura.VEL_TROTE), 0, 1)
		local giroMax = (ConfigMontura.GIRO + (ConfigMontura.GIRO_GALOPE - ConfigMontura.GIRO) * rapidez) * dt
		a.yaw = envolver(a.yaw + math.clamp(diferencia, -giroMax, giroMax))
		-- Si se pide ir hacia atras, frena para dar la vuelta
		if math.abs(diferencia) > math.rad(100) then
			objetivo = math.min(objetivo, ConfigMontura.VEL_PASO * 0.6)
		end
	end
	if a.velocidad < objetivo then
		a.velocidad = math.min(objetivo, a.velocidad + ConfigMontura.ACELERACION * dt)
	else
		a.velocidad = math.max(objetivo, a.velocidad - ConfigMontura.FRENADO * dt)
	end

	-- Altura: flota a su altura sobre lo que tenga debajo; si no hay suelo cerca, cae
	local pos = a.raiz.Position
	local suelo = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -(a.altura + 10), 0), rayos)
	local gravedad = Workspace.Gravity
	if suelo then
		local error = (suelo.Position.Y + a.altura) - pos.Y
		if error > -1.5 then
			a.vy = math.clamp(error * 10, -30, 30)
		else
			a.vy = math.max(a.vy - gravedad * dt, -90)
		end
	else
		a.vy = math.max(a.vy - gravedad * dt, -90)
	end

	local frente = Vector3.new(-math.sin(a.yaw), 0, -math.cos(a.yaw))
	a.velocidadLineal.VectorVelocity = frente * a.velocidad + Vector3.new(0, a.vy, 0)
	a.giro.CFrame = CFrame.fromOrientation(0, a.yaw, 0)
end

RunService.PreSimulation:Connect(function(dt: number)
	local modelo, char = monturaActual()
	local a = activa
	if modelo and char then
		if not a or a.modelo ~= modelo then
			terminar()
			empezar(modelo, char)
			a = activa
		end
		if a then
			conducir(a, dt)
		end
	elseif a then
		terminar()
	end
end)

player.CharacterRemoving:Connect(function()
	activa = nil
end)

--------------------------------------------------------------------------------
-- Boton tactil: visible si tiene caballo; MONTAR / BAJAR y velo de enfriamiento
--------------------------------------------------------------------------------

local COLOR_MONTADO = Color3.fromRGB(110, 220, 140)
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	if not boton then
		return
	end
	acumulado += dt
	if acumulado < 0.1 then
		return
	end
	acumulado = 0
	local tiene = player:GetAttribute(ConfigMontura.ATRIBUTO_TIENE) == true
	ControladorInputs.mostrarBotonTactil("Montura", tiene, script)
	local montado = player:GetAttribute(ConfigMontura.ATRIBUTO_MONTADO) == true
	local resto = restanteEnfriamiento()
	ControladorInputs.estadoBotonTactil(
		"Montura",
		resto / ConfigMontura.ENFRIAMIENTO,
		if resto > 0.05 then string.format("%.1fs", resto) elseif montado then "BAJAR" else "MONTAR",
		if montado then COLOR_MONTADO else nil,
		nil
	)
end)

-- El servidor confirma cada cambio (el mensaje, si lo hay, ya llega por el remote Aviso al HUD)
EstadoMontura.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	if datos.montado ~= true and activa then
		terminar()
	end
end)
