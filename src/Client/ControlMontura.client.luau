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
--         (2026-12-12) El suelo es SOLO lo solido (ConfigMontura.parametrosSuelo): sin plantas ni piezas sin
--         colision, ni personajes, monturas, enemigos o proyectiles (antes el caballo flotaba encima de ellos).
--     (2026-12-05) Espacio / el boton de saltar (tactil o A del mando) hacen SALTAR al caballo
--     (ConfigMontura.VEL_SALTO, solo apoyado en el suelo y con ENFRIAMIENTO_SALTO tras caer); mientras va
--     montado el estado Jumping del Humanoid esta desactivado, asi que saltar ya no baja del caballo: para
--     bajar, V / boton Montura. Las patas del salto las anima AnimacionCaballos en todos los clientes.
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
	enAire: boolean, -- saltando (la altura la manda la gravedad, no el suelo)
	listoSalto: number, -- os.clock() a partir del cual puede volver a saltar
	agachando: number, -- s que faltan de impulso antes de despegar (0 = no)
	amortiguando: number, -- s que faltan de amortiguar la caida (0 = no)
	giroBloqueado: boolean, -- este frame no cabia girado (pegado a una pared)
	yawPendiente: number, -- giro que no cabia (para buscar hueco)
}

local activa: Activa? = nil
-- (2026-12-12) Suelo del caballo: SOLO lo solido (RespectCanCollide) y sin personajes, monturas, enemigos ni
-- proyectiles (ConfigMontura.parametrosSuelo). Antes valia cualquier pieza consultable y el caballo flotaba
-- AlturaRaiz por encima de plantas, orbes invisibles, enemigos u otros jugadores. Se refresca cada REFRESCO_SUELO s.
local rayos = ConfigMontura.parametrosSuelo()
local REFRESCO_SUELO = 0.5
local siguienteRefresco = 0
-- Obstaculos (paredes, postes, estructuras): solo lo que colisiona de verdad
local obstaculos = RaycastParams.new()
obstaculos.FilterType = Enum.RaycastFilterType.Exclude
obstaculos.IgnoreWater = true
obstaculos.RespectCanCollide = true
local PENDIENTE_ANDABLE = 0.6 -- normal.Y por encima de esto es suelo (rampa), no pared
-- Sonda local (solo en este cliente) para comprobar si el cuerpo cabe girado: la caja del caballo es alargada y,
-- al girar pegada a una pared, se metia en ella y la fisica la expulsaba de lado (y hacia arriba)
local sondaGiro = Instance.new("Part")
sondaGiro.Name = "SondaGiroMontura"
sondaGiro.Anchored = true
sondaGiro.CanCollide = false
sondaGiro.CanQuery = false
sondaGiro.CanTouch = false
sondaGiro.Transparency = 1
sondaGiro.Parent = Workspace
local solapes = OverlapParams.new()
solapes.FilterType = Enum.RaycastFilterType.Exclude
solapes.RespectCanCollide = true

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
		enAire = false,
		listoSalto = 0,
		agachando = 0,
		amortiguando = 0,
		giroBloqueado = false,
		yawPendiente = 0,
	}
	rayos = ConfigMontura.parametrosSuelo({ modelo, char })
	siguienteRefresco = os.clock() + REFRESCO_SUELO
	obstaculos.FilterDescendantsInstances = { modelo, char }
	solapes.FilterDescendantsInstances = { modelo, char, sondaGiro }
	-- Giro rigido: un golpe contra una esquina ya no tuerce al caballo (iba de lado tras chocar). El caballo es
	-- de este cliente en la red, asi que el cambio local manda en la simulacion.
	ao.RigidityEnabled = true
	-- Saltar hace saltar al caballo: sin el estado Jumping el jinete no se baja de la silla al pulsar Espacio
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	AnimacionesExtra.montar(char, true)
	alejarCamara()
end

local function terminar()
	local a = activa
	activa = nil
	if a and a.personaje.Parent then
		local hum = a.personaje:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		AnimacionesExtra.montar(a.personaje, false)
	end
end

-- Altura del suelo SOLIDO bajo la raiz del caballo (nil si no hay suelo cerca)
local function sueloBajo(a: Activa): RaycastResult?
	if os.clock() >= siguienteRefresco then
		siguienteRefresco = os.clock() + REFRESCO_SUELO
		rayos = ConfigMontura.parametrosSuelo({ a.modelo, a.personaje })
	end
	return Workspace:Raycast(a.raiz.Position + Vector3.new(0, 2, 0), Vector3.new(0, -(a.altura + 10), 0), rayos)
end

-- Salto del caballo (Espacio / boton de saltar): solo apoyado en el suelo y fuera del enfriamiento. Primero se
-- agacha para tomar impulso (TIEMPO_AGACHE) y despues despega (conducir).
local function saltar()
	local a = activa
	if not a or a.enAire or a.agachando > 0 or os.clock() < a.listoSalto or not a.raiz.Parent then
		return
	end
	local suelo = sueloBajo(a)
	if not suelo or a.raiz.Position.Y > suelo.Position.Y + a.altura + 0.6 then
		return -- cayendo o en el aire
	end
	a.agachando = ConfigMontura.TIEMPO_AGACHE
	a.amortiguando = 0
end

-- ¿Choca la caja del cuerpo con algo solido orientada a `yaw` (y desplazada `desvio`)? El terreno no cuenta: las
-- cuestas no son pared.
local function chocaGirado(a: Activa, yaw: number, desvio: Vector3?): boolean
	sondaGiro.Size = a.raiz.Size * Vector3.new(0.95, 0.75, 0.97)
	sondaGiro.CFrame = CFrame.new(a.raiz.Position + Vector3.new(0, 0.25, 0) + (desvio or Vector3.zero)) * CFrame.fromOrientation(0, yaw, 0)
	for _, p in ipairs(Workspace:GetPartsInPart(sondaGiro, solapes)) do
		if not p:IsA("Terrain") then
			return true
		end
	end
	return false
end

-- Gira hacia `yaw` solo si el cuerpo cabe en la nueva orientacion. Si ya estaba encajado (p. ej. empujado por
-- otro), gira igualmente para que nunca se quede atascado.
local function girarA(a: Activa, yaw: number)
	if yaw == a.yaw then
		return
	end
	if chocaGirado(a, yaw) and not chocaGirado(a, a.yaw) then
		a.giroBloqueado = true -- conducir lo aparta un poco para hacerse sitio
		a.yawPendiente = yaw
		return
	end
	a.yaw = yaw
end


-- Primer obstaculo solido en `desplazamiento` con la caja del cuerpo (RaizMontura). Ignora el suelo y las rampas.
local function obstaculo(a: Activa, desplazamiento: Vector3): RaycastResult?
	if desplazamiento.Magnitude < 0.05 then
		return nil
	end
	-- Caja algo mas estrecha y algo elevada: no roza el suelo ni se engancha con bordillos
	local caja = a.raiz.CFrame * CFrame.new(0, 0.25, 0)
	local tam = a.raiz.Size * Vector3.new(0.9, 0.75, 0.95)
	local r = Workspace:Blockcast(caja, tam, desplazamiento, obstaculos)
	if r and r.Normal.Y < PENDIENTE_ANDABLE then
		return r
	end
	return nil
end

UserInputService.JumpRequest:Connect(function()
	if activa then
		saltar()
	end
end)

-- Hacia donde apartarse para que quepa girado: prueba a un lado, al otro, atras y adelante (1.5 studs) y devuelve
-- la primera direccion libre en la que el cuerpo ya cabria con el giro pedido (nil si ninguna)
local function huecoParaGirar(a: Activa, frente: Vector3): Vector3?
	local derecha = frente:Cross(Vector3.yAxis)
	for _, dir in ipairs({ derecha, -derecha, -frente, frente }) do
		local desvio = dir * 1.5
		if not obstaculo(a, desvio) and not chocaGirado(a, a.yawPendiente, desvio) then
			return dir
		end
	end
	return nil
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
	a.giroBloqueado = false
	if intensidad >= 0.12 then
		objetivo = if galope then ConfigMontura.VEL_GALOPE elseif intensidad > 0.6 then ConfigMontura.VEL_TROTE else ConfigMontura.VEL_PASO
		-- Girar hacia donde se pide (mas despacio cuanto mas rapido va)
		local diferencia = envolver(yawDe(pedido) - a.yaw)
		local rapidez = math.clamp((a.velocidad - ConfigMontura.VEL_TROTE) / (ConfigMontura.VEL_GALOPE - ConfigMontura.VEL_TROTE), 0, 1)
		local giroMax = (ConfigMontura.GIRO + (ConfigMontura.GIRO_GALOPE - ConfigMontura.GIRO) * rapidez) * dt
		girarA(a, envolver(a.yaw + math.clamp(diferencia, -giroMax, giroMax)))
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

	-- Agache: al tomar impulso y al amortiguar la caida el cuerpo baja AGACHE_SALTO (curva suave)
	local agache = 0
	if a.agachando > 0 then
		a.agachando -= dt
		agache = ConfigMontura.AGACHE_SALTO * math.clamp(1 - a.agachando / ConfigMontura.TIEMPO_AGACHE, 0, 1)
		if a.agachando <= 0 then
			-- Despega
			a.agachando = 0
			a.enAire = true
			a.vy = ConfigMontura.VEL_SALTO
		end
	elseif a.amortiguando > 0 then
		a.amortiguando = math.max(0, a.amortiguando - dt)
		agache = ConfigMontura.AGACHE_SALTO * math.sin(math.pi * (1 - a.amortiguando / ConfigMontura.TIEMPO_AMORTIGUAR))
	end

	-- Altura: flota a su altura sobre lo que tenga debajo; si no hay suelo cerca, cae. En pleno salto manda la
	-- gravedad hasta que vuelve a bajar a su altura sobre el suelo (aterriza y amortigua).
	local pos = a.raiz.Position
	local suelo = sueloBajo(a)
	local gravedad = Workspace.Gravity
	if a.enAire then
		a.vy = math.max(a.vy - gravedad * dt, -90)
		-- Techo o saliente encima: el salto se corta en vez de empujar al caballo de lado
		if a.vy > 0 and obstaculo(a, Vector3.new(0, a.vy * dt + 0.4, 0)) then
			a.vy = 0
		end
		if a.vy <= 0 and suelo and pos.Y <= suelo.Position.Y + a.altura + 0.15 then
			a.enAire = false
			a.vy = 0
			a.amortiguando = ConfigMontura.TIEMPO_AMORTIGUAR
			a.listoSalto = os.clock() + ConfigMontura.ENFRIAMIENTO_SALTO
		end
	elseif suelo then
		local error = (suelo.Position.Y + a.altura - agache) - pos.Y
		if error > -1.5 then
			a.vy = math.clamp(error * 14, -30, 30)
		else
			a.vy = math.max(a.vy - gravedad * dt, -90)
		end
	else
		a.vy = math.max(a.vy - gravedad * dt, -90)
	end

	-- Obstaculos: nunca se empuja contra una pared (eso hacia que el caballo saliera de lado). De frente se
	-- para; de refilon sigue, quitando la parte de la velocidad que va contra la pared.
	local frente = Vector3.new(-math.sin(a.yaw), 0, -math.cos(a.yaw))
	local plano = frente * a.velocidad
	if a.velocidad > 0.3 then
		local choque = obstaculo(a, frente * (a.velocidad * dt + 1.2))
		if choque then
			local n = Vector3.new(choque.Normal.X, 0, choque.Normal.Z)
			if n.Magnitude > 1e-3 then
				n = n.Unit
				local contra = frente:Dot(n) -- < 0: va hacia la pared
				if contra < -0.35 then
					a.velocidad = 0
					plano = Vector3.zero
				elseif contra < 0 then
					-- De refilon (menos de ~20 grados): gira suave hasta ir paralelo a la pared y avanza a lo largo
					-- de ella mirando hacia donde va (no de lado)
					local tangente = frente - n * contra
					if tangente.Magnitude > 1e-3 then
						local giro = envolver(yawDe(tangente.Unit) - a.yaw)
						girarA(a, envolver(a.yaw + math.clamp(giro, -4 * dt, 4 * dt)))
						frente = Vector3.new(-math.sin(a.yaw), 0, -math.cos(a.yaw))
					end
					plano = frente * a.velocidad
					plano -= n * math.min(0, plano:Dot(n))
				end
			end
		end
	end

	-- No cabe girado (pegado a una pared) y apenas avanza: se aparta despacio hacia donde si cabria girado
	if a.giroBloqueado and a.velocidad < ConfigMontura.VEL_PASO and not a.enAire then
		local hueco = huecoParaGirar(a, frente)
		if hueco then
			plano = hueco * 5
		end
	end

	a.velocidadLineal.VectorVelocity = plano + Vector3.new(0, a.vy, 0)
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
