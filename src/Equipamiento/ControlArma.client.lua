--!strict
-- Control de las armas cuerpo a cuerpo en cliente (Espada y Maza con pinchos): Click Izquierdo (o R2 en
-- mando) + animacion de ataque.
--
-- Este LocalScript vive en la Tool ServerStorage.Espada; SistemaCombate clona una copia dentro de la Tool
-- MazaConPinchos (botin del Trol de las Cavernas), asi que se identifica el arma por el atributo
-- TipoArma = "Maza" de la Tool (ModelosEquipo.aplicarMaza).
--
--   * Espada: 4 tajos alternos (AnimacionCombate.tajo), enfriamiento 0.47 s, remote AnimacionCombate("Tajo").
--   * Maza:   2 mazazos alternos (AnimacionCombate.mazazo: carga lenta, descarga rapida y golpe seco con
--             sacudida de camara), enfriamiento 1.12 s, remote AnimacionCombate("Mazazo"). Mas dano y mas
--             lenta (lo decide SistemaCombate).
--
-- La animacion se reproduce sobre el personaje local al instante (sin esperar al servidor) y se avisa a
-- SistemaCombate: el servidor la valida y la publica en el atributo AnimTajo / AnimMazazo del Player, y
-- AnimacionJugadores la reproduce en el resto de clientes. El golpe (AtacarEnemigo) se envia justo en el
-- instante del impacto, no al pulsar. Con el escudo alzado (atributo Bloqueando) no se puede atacar.
--
-- (2026-12-04) Tactil: con el arma en la mano aparece el boton grande "Atacar" a la izquierda del boton de
-- saltar (ControladorInputs.botonTactil("Atacar")). Mantenerlo pulsado encadena golpes al ritmo del
-- enfriamiento; su velo muestra el enfriamiento. El golpe tactil no manda el objetivo bajo el dedo (seria lo
-- que hay detras del boton): el servidor elige el enemigo mas cercano.
--
-- (2026-12-05) Baculo de Amatista (TipoArma = "Baculo", SistemaMago clona aqui este script): no golpea cuerpo a
-- cuerpo, lanza RAYOS MORADOS. Al pulsar se anima el lanzamiento (AnimacionCombate.lanzamiento) y se envia
-- LanzarRayoBaculo(punto): el punto se obtiene con un raycast desde la camara (alcance 35 studs mas la distancia
-- camara-personaje) hacia el raton, o hacia el centro de la pantalla con el boton tactil Atacar / mando. El
-- servidor (SistemaCombate) valida enfriamiento (0.75 s) y estamina (10), elige el objetivo y hace caer el rayo
-- del cielo sobre el.
--
-- (2026-12-07) Arcos (TipoArma = "Arco"): al pulsar se reproduce el disparo (AnimacionCombate.disparoArco: apuntado
-- lateral, tensado hasta la mejilla y suelta) y se avisa AnimacionCombate("Arco", 1) para que SistemaCombate lo
-- publique en AnimArco y el resto de clientes lo vean. En FRACCION_SUELTA se dispara el BindableEvent "Disparo"
-- de la propia Tool (si existe) con el punto apuntado, para el arco jugable que lance la flecha.
--
-- (2026-12-09) Botin de los esqueletos vikingos (BotinEnemigos clona aqui este script):
--   * Hacha Vikinga (TipoArma = "Hacha"): 2 hachazos alternos (AnimacionCombate.hachazo), enfriamiento 0.78 s, remote
--     AnimacionCombate("Hachazo") y AtacarEnemigo en el impacto, como la Maza.
--   * Arco Esqueleto (TipoArma = "Arco"): al pulsar se anima el disparo y se envia DispararArco(punto): el punto sale
--     del mismo raycast camara -> raton que el Baculo (centro de la pantalla con el boton tactil Atacar o R2), con
--     ALCANCE_ARCO (70 studs). El servidor valida y lanza la flecha en la suelta. El arco se sujeta con la mano
--     izquierda: al equiparlo se suelda en local (ModelosEquipo.agarrarArco) sin esperar al servidor.
--
-- (2026-12-23) Guadana Espectral (TipoArma = "Guadana", recompensa de La Parca): 3 golpes alternos
-- (AnimacionCombate.guadanazo, enfriamiento 0.95 s, remote AnimacionCombate("Guadanazo")) y LANZA ESPECTRAL con la tecla
-- G, R1 del mando o el boton tactil Especial: LanzarGuadanaEspectral(punto), 4 s de enfriamiento y 30 de estamina.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local herramienta = script.Parent :: Tool
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent
local AnimacionCombateRemote = Remotes:WaitForChild("AnimacionCombate") :: RemoteEvent
local AnimacionCombate = require(ReplicatedStorage:WaitForChild("AnimacionCombate"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))

local tipoArma = herramienta:GetAttribute("TipoArma")
local esMaza = tipoArma == "Maza" or herramienta.Name == "MazaConPinchos"
local esBaculo = tipoArma == "Baculo" or herramienta.Name == "BaculoAmatista"
local esArco = tipoArma == "Arco" or herramienta.Name == "ArcoEsqueleto"
local esHacha = tipoArma == "Hacha" or herramienta.Name == "HachaVikinga"
local esGuadana = tipoArma == "Guadana" or herramienta.Name == "GuadanaEspectral"
local LanzarGuadana: RemoteEvent? = if esGuadana then Remotes:WaitForChild("LanzarGuadanaEspectral") :: RemoteEvent else nil
local DATOS_GUADANA = if esGuadana then require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")).RECOMPENSAS.guadana else nil
local LanzarRayoBaculo: RemoteEvent? = if esBaculo then Remotes:WaitForChild("LanzarRayoBaculo") :: RemoteEvent else nil
-- (2026-12-09) Lo crea SistemaCombate en runtime (asegurarRemote)
local DispararArco: RemoteEvent? = if esArco then Remotes:WaitForChild("DispararArco", 30) :: RemoteEvent? else nil
local ALCANCE_BACULO = 35 -- igual que SistemaCombate
local ALCANCE_ARCO = 70 -- igual que SistemaCombate
local ModelosEquipo = if esArco then require(ReplicatedStorage:WaitForChild("ModelosEquipo")) :: any else nil

-- Un poco mayores que los del servidor (espada 0.45, maza 1.05, hacha 0.75, baculo 0.75, arco 0.9) para no perder
-- golpes por latencia
local COOLDOWN_ATAQUE = if esArco then AnimacionCombate.DURACION_DISPARO_ARCO + 0.05
	elseif esBaculo then 0.8
	elseif esMaza then 1.12
	elseif esHacha then 0.78
	elseif DATOS_GUADANA then DATOS_GUADANA.enfriamiento + 0.03
	else 0.47
local NUM_VARIANTES = if esMaza then AnimacionCombate.NUM_VARIANTES_MAZA
	elseif esHacha then AnimacionCombate.NUM_VARIANTES_HACHA
	elseif esGuadana then AnimacionCombate.NUM_VARIANTES_GUADANA
	else AnimacionCombate.NUM_VARIANTES
local DURACION = if esMaza then AnimacionCombate.DURACION_MAZAZO
	elseif esHacha then AnimacionCombate.DURACION_HACHAZO
	elseif esGuadana then AnimacionCombate.DURACION_GUADANAZO
	else AnimacionCombate.DURACION_TAJO
local IMPACTO = if esMaza then AnimacionCombate.FRACCION_IMPACTO_MAZA
	elseif esHacha then AnimacionCombate.FRACCION_IMPACTO_HACHA
	elseif esGuadana then AnimacionCombate.FRACCION_IMPACTO_GUADANA
	else AnimacionCombate.FRACCION_IMPACTO

local equipada = false
local ultimo = 0
local siguiente = 1
local token = 0

local function personaje(): Model?
	return player.Character
end

local restaurarGiroAlDetener: (() -> ())? = nil

local function detenerAnimacion()
	token += 1
	if restaurarGiroAlDetener then
		restaurarGiroAlDetener()
	end
	local char = personaje()
	if char then
		AnimacionCombate.detenerTajo(char)
	end
end

-- Punto al que apunta el jugador: raycast desde la camara hacia el raton (o el centro de la pantalla en tactil y
-- mando). Si no toca nada, el final del rayo. Alcance: ALCANCE_BACULO mas lo que separa la camara del personaje.
local function puntoApuntado(char: Model, alCentro: boolean): Vector3?
	local camara = Workspace.CurrentCamera
	local raiz = char:FindFirstChild("HumanoidRootPart")
	if not camara or not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local pantalla = if alCentro or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		then camara.ViewportSize / 2
		else UserInputService:GetMouseLocation()
	local rayo = camara:ViewportPointToRay(pantalla.X, pantalla.Y)
	local largo = (camara.CFrame.Position - raiz.Position).Magnitude + (if esArco then ALCANCE_ARCO elseif DATOS_GUADANA then DATOS_GUADANA.disparo.alcance else ALCANCE_BACULO)
	local excluir: { Instance } = { char }
	local monturas = Workspace:FindFirstChild("Monturas")
	if monturas then
		table.insert(excluir, monturas)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.IgnoreWater = true
	local r = Workspace:Raycast(rayo.Origin, rayo.Direction * largo, params)
	return if r then r.Position else rayo.Origin + rayo.Direction * largo
end

-- (2026-12-10) Arco a pie: el personaje se encara hacia el punto apuntado al empezar el disparo y no se gira solo
-- (AutoRotate) hasta acabarlo, asi el brazo extendido con el arco apunta justo hacia donde el servidor lanza la
-- flecha. A caballo no se toca (gira la montura). Si AutoRotate ya estaba apagado (bloqueo de camara) se respeta.
local humanoideSinGiro: Humanoid? = nil

local function restaurarGiro()
	local hum = humanoideSinGiro
	humanoideSinGiro = nil
	if hum and hum.Parent then
		hum.AutoRotate = true
	end
end
restaurarGiroAlDetener = restaurarGiro -- al guardar el arco a mitad del disparo

local function encararDisparo(char: Model, apuntado: Vector3)
	if player:GetAttribute("Montado") == true then
		return
	end
	local raiz = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not raiz or not raiz:IsA("BasePart") or not hum then
		return
	end
	local plano = Vector3.new(apuntado.X, raiz.Position.Y, apuntado.Z)
	if (plano - raiz.Position).Magnitude < 0.5 then
		return
	end
	raiz.CFrame = CFrame.lookAt(raiz.Position, plano)
	if hum.AutoRotate then
		hum.AutoRotate = false
		humanoideSinGiro = hum
	end
	local miToken = token
	task.delay(AnimacionCombate.DURACION_DISPARO_ARCO, function()
		if token == miToken then
			restaurarGiro()
		end
	end)
end

local function lanzarRayo(char: Model, porToque: boolean?)
	local remoto = LanzarRayoBaculo
	if not remoto then
		return
	end
	local apuntado = puntoApuntado(char, porToque == true or not UserInputService.MouseEnabled)
	if not apuntado then
		return
	end
	token += 1
	AnimacionCombate.lanzamiento(char, true)
	remoto:FireServer(apuntado)
end

local function atacar(porToque: boolean?)
	local char = personaje()
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if player:GetAttribute("Bloqueando") == true then
		return
	end
	if esBaculo then
		lanzarRayo(char, porToque)
		return
	end
	if esArco then
		-- (2026-12-09) Arco Esqueleto: el servidor valida, publica AnimArco y lanza la flecha en la suelta
		local remoto = DispararArco
		local apuntado = puntoApuntado(char, porToque == true or not UserInputService.MouseEnabled)
		if not remoto or not apuntado then
			return
		end
		token += 1
		encararDisparo(char, apuntado)
		AnimacionCombate.disparoArco(char, true)
		remoto:FireServer(apuntado)
		return
	end

	local variante = siguiente
	siguiente = siguiente % NUM_VARIANTES + 1

	token += 1
	local miToken = token
	if esMaza then
		AnimacionCombate.mazazo(char, variante, true, true)
		AnimacionCombateRemote:FireServer("Mazazo", variante)
	elseif esHacha then
		AnimacionCombate.hachazo(char, variante, true, true)
		AnimacionCombateRemote:FireServer("Hachazo", variante)
	elseif esGuadana then
		AnimacionCombate.guadanazo(char, variante, true, true)
		AnimacionCombateRemote:FireServer("Guadanazo", variante)
	else
		AnimacionCombate.tajo(char, variante, true)
		AnimacionCombateRemote:FireServer("Tajo", variante)
	end

	-- Aviso al servidor en el momento del impacto (la mira se lee en ese instante)
	task.delay(DURACION * IMPACTO, function()
		if miToken == token and equipada and herramienta.Parent then
			-- Tactil: sin objetivo (el servidor busca el enemigo mas cercano)
			AtacarEnemigo:FireServer(if porToque then nil else mouse.Target)
		end
	end)
end

-- Un golpe si ya paso el enfriamiento (comun a raton, mando y boton tactil)
local function intentarAtaque(porToque: boolean): boolean
	local ahora = os.clock()
	if ahora - ultimo < COOLDOWN_ATAQUE then
		return false
	end
	ultimo = ahora
	herramienta:Activate()
	atacar(porToque)
	return true
end

--------------------------------------------------------------------------------
-- (2026-12-23) Lanza espectral de la guadana: G, R1 o boton tactil
--------------------------------------------------------------------------------

local ultimaLanza = -math.huge

-- El servidor publica cuando vuelve a estar lista (si rechaza la lanza por estamina no hay espera)
local function restoLanza(): number
	local hasta = player:GetAttribute("LanzaGuadanaHasta")
	return if type(hasta) == "number" then math.max(0, hasta - Workspace:GetServerTimeNow()) else 0
end

local function lanzarGuadana(alCentro: boolean)
	local remoto, datos = LanzarGuadana, DATOS_GUADANA
	local char = personaje()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not remoto or not datos or not char or not hum or hum.Health <= 0 or not equipada then
		return
	end
	local ahora = os.clock()
	if player:GetAttribute("Bloqueando") == true or restoLanza() > 0 or ahora - ultimaLanza < 1 or ahora - ultimo < 0.3 then
		return
	end
	local apuntado = puntoApuntado(char, alCentro)
	if not apuntado then
		return
	end
	ultimaLanza = ahora
	ultimo = ahora
	token += 1
	encararDisparo(char, apuntado)
	AnimacionCombate.guadanazo(char, AnimacionCombate.VARIANTE_LANZA_GUADANA, true, true)
	remoto:FireServer(apuntado)
end

--------------------------------------------------------------------------------
-- Boton tactil "Atacar" (solo con el arma en la mano)
--------------------------------------------------------------------------------

local pulsandoTactil = false
local conexionTactil: RBXScriptConnection? = nil

local function soltarTactil()
	pulsandoTactil = false
end

local function pulsarTactil()
	if pulsandoTactil then
		return
	end
	pulsandoTactil = true
	-- Mantener pulsado encadena golpes al ritmo del enfriamiento
	while pulsandoTactil and equipada and herramienta.Parent do
		intentarAtaque(true)
		task.wait(0.05)
	end
	pulsandoTactil = false
end

-- El boton se asigna siempre: ControladorInputs solo lo muestra con pantalla tactil (en el Emulador de Studio
-- se activa a mitad de partida, asi que no se puede decidir al arrancar)
local function mostrarBotonTactil(visible: boolean)
	if visible then
		-- Icono fijo de dos espadas para cualquier arma principal (Espada, Maza...): no cambia al equipar otra
		ControladorInputs.asignarBotonTactil("Atacar", herramienta, "⚔️", "ATACAR", pulsarTactil, soltarTactil)
		ControladorInputs.mostrarBotonTactil("Atacar", true, herramienta)
		if esGuadana then
			ControladorInputs.asignarBotonTactil("Especial", herramienta, "🌙", "LANZA", function()
				lanzarGuadana(true)
			end, nil)
			ControladorInputs.mostrarBotonTactil("Especial", true, herramienta)
		end
		if not conexionTactil then
			conexionTactil = RunService.Heartbeat:Connect(function()
				local resto = (ultimo + COOLDOWN_ATAQUE) - os.clock()
				local bloqueando = player:GetAttribute("Bloqueando") == true
				if DATOS_GUADANA then
					local cd = DATOS_GUADANA.disparo.enfriamiento
					ControladorInputs.estadoBotonTactil("Especial", math.clamp(restoLanza() / cd, 0, 1), "LANZA", nil, nil)
				end
				ControladorInputs.estadoBotonTactil(
					"Atacar",
					if bloqueando then 0.5 else math.clamp(resto / COOLDOWN_ATAQUE, 0, 1),
					if bloqueando then "GUARDIA" else "ATACAR",
					nil,
					nil
				)
			end)
		end
	else
		pulsandoTactil = false
		ControladorInputs.liberarBotonTactil("Atacar", herramienta)
		if esGuadana then
			ControladorInputs.liberarBotonTactil("Especial", herramienta)
		end
		if conexionTactil then
			conexionTactil:Disconnect()
			conexionTactil = nil
		end
	end
end

herramienta.Equipped:Connect(function()
	equipada = true
	mostrarBotonTactil(true)
	-- (2026-12-09) El arco va en la mano (derecha desde 2026-12-10): se suelda ya en local (el servidor lo replica despues)
	local char = personaje()
	if esArco and ModelosEquipo and char then
		pcall(ModelosEquipo.agarrarArco, herramienta, char)
	end
end)

-- (2026-12-10) Al subir de nivel SistemaCombate reconstruye el VisualArco (nuevo acabado): si esta en la mano se
-- vuelve a soldar ya en local, sin esperar a la junta que replica el servidor.
if esArco then
	herramienta.ChildAdded:Connect(function(hijo: Instance)
		local char = personaje()
		if hijo.Name == "VisualArco" and equipada and ModelosEquipo and char and herramienta.Parent == char then
			task.defer(function()
				if hijo.Parent == herramienta and herramienta.Parent == char then
					pcall(ModelosEquipo.agarrarArco, herramienta, char)
				end
			end)
		end
	end)
end

herramienta.Unequipped:Connect(function()
	equipada = false
	detenerAnimacion()
	mostrarBotonTactil(false)
end)

herramienta.AncestryChanged:Connect(function()
	if not herramienta:IsDescendantOf(game) then
		detenerAnimacion()
		mostrarBotonTactil(false)
	end
end)

-- Clic izquierdo (solo sin pantalla tactil: en movil se ataca con el boton Atacar, y tocar la pantalla es para
-- girar la camara) o R2 del mando
local function esEntradaAtaque(entradaUsuario: InputObject): boolean
	if entradaUsuario.KeyCode == Enum.KeyCode.ButtonR2 then
		return true
	end
	return entradaUsuario.UserInputType == Enum.UserInputType.MouseButton1 and not UserInputService.TouchEnabled
end

UserInputService.InputBegan:Connect(function(entradaUsuario: InputObject, procesado: boolean)
	if esGuadana and equipada and not procesado and (entradaUsuario.KeyCode == Enum.KeyCode.G or entradaUsuario.KeyCode == Enum.KeyCode.ButtonR1) then
		lanzarGuadana(entradaUsuario.KeyCode == Enum.KeyCode.ButtonR1)
		return
	end
	if procesado or not equipada or not esEntradaAtaque(entradaUsuario) then
		return
	end
	-- Baculo con mando: apunta al centro de la pantalla (como el boton tactil). Espada y maza, como siempre.
	intentarAtaque((esBaculo or esArco) and entradaUsuario.KeyCode == Enum.KeyCode.ButtonR2)
end)
