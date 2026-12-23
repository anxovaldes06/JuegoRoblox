--!strict
--[[
	SistemaJinete (ServerScriptService)
	Al arrancar el juego asegura que el Caballero Jinete exista en Workspace y tenga todo lo que pone
	ModeloJinete.preparar: montura con la armadura del jinete, caballero sentado en la silla, piezas ancladas,
	HumanoidRootPart, etiqueta "JINETE" y ProximityPrompt "HablarJinete" (tecla E).
	  - Antes calibra la escala del caballo del establo y de ServerStorage.PlantillaCaballo
	    (ModeloJinete.calibrarEstablo), por si no se ejecuto la herramienta en Edit.
	  - Si ya hay un NPC_Jinete (o CaballeroJinete) colocado en Edit, lo prepara en su sitio.
	  - Si no hay ninguno (borrado o deshecho en Studio), lo construye en POSICION mirando a MIRA.
	ModeloJinete es idempotente: si ya esta preparado no mueve ni duplica nada.

	(2026-12-05) Mision Caballero Jinete <-> Mago Alfredo (Perfil.MisionJineteMago). Este script atiende el
	prompt "HablarJinete" (antes lo hacia SistemaMontura) y decide en el servidor:
	  - 0: si falta algun requisito (Pico del Demoledor, armadura de Cuarzo completa del Picapedrero y armadura de
	       Hierro completa de la Herreria) explica que falta; si los cumple, el Jinete pide perdon al Mago Alfredo
	       por no ayudarle en las Cuevas de Amatista -> 1.
	  - 1 / 2: recuerda el objetivo (los pasos 1 -> 2 -> 3 los resuelve SistemaMago).
	  - 3: agradece el perdon del Mago -> 4.
	  - 4: abre directamente el establo (SistemaMontura: ServerStorage.EventosMontura.AbrirEstablo).
	Los mensajes de la mision van APARTE, en la ventana DialogoNPC (remote AbrirDialogoNPC); al pulsar CONTINUAR
	(ContinuarDialogoNPC "Jinete", solo si se le mostro un dialogo y sigue cerca) se abre el establo. Mientras la
	mision no este completada el establo se ve pero no vende nada (SistemaMontura / SistemaMascotas).
]]

local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))

-- Sitio del jinete si hay que crearlo: suelo bajo el caballo y punto hacia el que mira
local POSICION = Vector3.new(-172.2, 0, 136.8)
local MIRA = Vector3.new(1, 0, 0)

--------------------------------------------------------------------------------
-- Preparacion del NPC
--------------------------------------------------------------------------------

local function alturaSuelo(x: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluir = {}
	for _, jugador in ipairs(Players:GetPlayers()) do
		if jugador.Character then
			table.insert(excluir, jugador.Character)
		end
	end
	params.FilterDescendantsInstances = excluir
	local hit = Workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), params)
	return if hit then hit.Position.Y else 0
end

do
	local herramientas = ServerStorage:WaitForChild("HerramientasMapa", 30)
	local moduloJinete = herramientas and herramientas:WaitForChild("ModeloJinete", 30)
	if not moduloJinete then
		warn("[SistemaJinete] Falta ServerStorage.HerramientasMapa.ModeloJinete")
	else
		local ok, err = pcall(function()
			local ModeloJinete = require(moduloJinete :: ModuleScript) :: any
			ModeloJinete.calibrarEstablo()
			local modelo = Workspace:FindFirstChild("NPC_Jinete") or Workspace:FindFirstChild("CaballeroJinete")
			if modelo and modelo:IsA("Model") then
				ModeloJinete.preparar(modelo, nil)
			else
				local suelo = Vector3.new(POSICION.X, alturaSuelo(POSICION.X, POSICION.Z), POSICION.Z)
				local nuevo = ModeloJinete.construir(CFrame.lookAt(suelo, suelo + MIRA))
				nuevo.Parent = Workspace
				warn("[SistemaJinete] No habia NPC_Jinete en Workspace: creado en " .. tostring(suelo))
			end
		end)
		if not ok then
			warn("[SistemaJinete] No se pudo preparar el jinete: " .. tostring(err))
		end
	end
end

--------------------------------------------------------------------------------
-- Mision del Jinete
--------------------------------------------------------------------------------

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local function asegurarRemote(nombre: string): RemoteEvent
	local existente = Remotes:FindFirstChild(nombre)
	if existente and existente:IsA("RemoteEvent") then
		return existente
	end
	local nuevo = Instance.new("RemoteEvent")
	nuevo.Name = nombre
	nuevo.Parent = Remotes
	return nuevo
end

-- Dialogo aparte (ventana DialogoNPC): servidor -> cliente y CONTINUAR (cliente -> servidor) abre el establo
local AbrirDialogoNPC = asegurarRemote("AbrirDialogoNPC")
local ContinuarDialogoNPC = asegurarRemote("ContinuarDialogoNPC")
local Aviso = asegurarRemote("Aviso")

local NOMBRE_PROMPT = "HablarJinete"
local NOMBRES_NPC = { "NPC_Jinete", "CaballeroJinete" }
local ID_DIALOGO = "Jinete"
local ALCANCE = 18
local ENFRIAMIENTO_PROMPT = 0.5
local VIGENCIA_DIALOGO = 120 -- s que un dialogo abierto sigue dando paso al establo

local CAMPO_MISION = "MisionJineteMago"
-- 0 = bloqueada / disponible
local HABLAR_MAGO = 1
local CONSEGUIR_NUCLEO = 2
local VOLVER_JINETE = 3
local COMPLETADA = 4

local function jinete(): Model?
	for _, nombre in ipairs(NOMBRES_NPC) do
		local m = Workspace:FindFirstChild(nombre)
		if m and m:IsA("Model") then
			return m
		end
	end
	return nil
end

local function cercaDelJinete(player: Player): boolean
	local npc = jinete()
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	local punto = npc:FindFirstChild("Torso", true) or npc:FindFirstChild("HumanoidRootPart")
	local pos = if punto and punto:IsA("BasePart") then punto.Position else npc:GetPivot().Position
	return (raiz.Position - pos).Magnitude <= ALCANCE
end

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v else nil
end

-- Lo tiene: marca a 1, o guardado en el almacen de Paco (EN_ALMACEN)
local function marcaUno(player: Player, nombreObjeto: string): boolean
	local def = ObjetosUnicos.definicion(nombreObjeto)
	local v = def and valorPerfil(player, def.marca)
	return v ~= nil and (v.Value == 1 or v.Value == ObjetosUnicos.EN_ALMACEN)
end

-- Piezas del set que ya tiene (marca del Perfil a 1)
local function piezasDe(player: Player, orden: { string }): number
	local n = 0
	for _, nombre in ipairs(orden) do
		if marcaUno(player, nombre) then
			n += 1
		end
	end
	return n
end

-- Requisitos de la cadena (Pico -> armadura de Cuarzo -> armadura de Hierro). Devuelve la lista de lo que falta.
local function requisitosPendientes(player: Player): { string }
	local faltan: { string } = {}
	if not marcaUno(player, "Pico") then
		table.insert(faltan, "el Pico de Minero del Demoledor")
	end
	local cuarzo = piezasDe(player, ArmaduraCuarzo.ORDEN)
	if cuarzo < #ArmaduraCuarzo.ORDEN then
		table.insert(faltan, string.format("la armadura de Cuarzo del Picapedrero (%d/%d)", cuarzo, #ArmaduraCuarzo.ORDEN))
	end
	local hierro = piezasDe(player, ArmaduraHierro.ORDEN)
	if hierro < #ArmaduraHierro.ORDEN then
		table.insert(faltan, string.format("la armadura de Hierro de la Herrería (%d/%d)", hierro, #ArmaduraHierro.ORDEN))
	end
	return faltan
end

-- Dialogo pendiente por jugador: CONTINUAR solo abre el establo si antes se le mostro un dialogo
local dialogoHasta: { [Player]: number } = {}

-- Ventana de dialogo de la mision (aparte); al pulsar CONTINUAR se abre el establo
local function dialogo(player: Player, titulo: string, frase: string, objetivo: string, estado: string)
	dialogoHasta[player] = os.clock() + VIGENCIA_DIALOGO
	AbrirDialogoNPC:FireClient(player, {
		id = ID_DIALOGO,
		npc = "Caballero Jinete",
		titulo = titulo,
		frase = frase,
		objetivo = objetivo,
		estado = estado,
		boton = "VER ESTABLO",
	})
end

local abrirEstabloBindable: BindableFunction? = nil
local function abrirEstablo(player: Player)
	if not abrirEstabloBindable then
		local carpeta = ServerStorage:FindFirstChild("EventosMontura") or ServerStorage:WaitForChild("EventosMontura", 5)
		local b = carpeta and carpeta:FindFirstChild("AbrirEstablo")
		if b and b:IsA("BindableFunction") then
			abrirEstabloBindable = b
		end
	end
	local b = abrirEstabloBindable
	if not b then
		Aviso:FireClient(player, "El establo no está disponible ahora mismo")
		return
	end
	local ok, err = pcall(function()
		b:Invoke(player)
	end)
	if not ok then
		warn("[SistemaJinete] AbrirEstablo fallo: " .. tostring(err))
	end
end

local function hablar(player: Player)
	local mision = valorPerfil(player, CAMPO_MISION)
	if player:GetAttribute("DatosCargados") ~= true or not mision then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return
	end

	if mision.Value >= COMPLETADA then
		abrirEstablo(player)
		return
	end

	if mision.Value == VOLVER_JINETE then
		mision.Value = COMPLETADA
		Progresion.pagarMision(player, "JineteMago")
		dialogo(
			player,
			"El perdón del Mago",
			"«¡El Mago Alfredo me ha perdonado! Gracias, amigo. Desde hoy mi establo está abierto para ti: caballos y mascotas.»",
			"Recompensa: " .. Progresion.textoRecompensa("JineteMago") .. " · El establo ya vende caballo y mascotas",
			"MISIÓN COMPLETADA"
		)
		return
	end

	if mision.Value == HABLAR_MAGO or mision.Value == CONSEGUIR_NUCLEO then
		dialogo(
			player,
			"El perdón del Mago",
			"«¿Has hablado ya con el Mago Alfredo? Hasta que me perdone, no podré venderte nada de mi establo.»",
			if mision.Value == HABLAR_MAGO
				then "Objetivo: habla con el Mago Alfredo en su torre"
				else "Objetivo: lleva 1 Núcleo de Amatista al Mago Alfredo",
			"EN CURSO"
		)
		return
	end

	-- Disponible (0): primero los requisitos de la cadena
	local faltan = requisitosPendientes(player)
	if #faltan > 0 then
		dialogo(
			player,
			"Aún no confío en ti",
			"«Un jinete necesita buen equipo. Vuelve cuando tengas tu pico y las armaduras de cuarzo y de hierro completas, y hablaremos.»",
			"Te falta: " .. table.concat(faltan, ", "),
			"BLOQUEADA"
		)
		return
	end

	mision.Value = HABLAR_MAGO
	dialogo(
		player,
		"El perdón del Mago",
		"«Le negué mi ayuda al Mago Alfredo cuando buscaba un objeto en las Cuevas de Amatista. Ve a su torre y pídele que me perdone; hasta entonces mi establo seguirá cerrado.»",
		string.format("Objetivo: habla con el Mago Alfredo en su torre · Nivel recomendado: %d", Progresion.MISIONES.JineteMago.nivel),
		"NUEVA MISIÓN"
	)
end

local ocupado: { [Player]: boolean } = {}
local ultimoPrompt: { [Player]: number } = {}

-- El prompt lo crea ModeloJinete (y se recrea al preparar el NPC): se escucha por nombre en el servicio
ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= NOMBRE_PROMPT then
		return
	end
	local ahora = os.clock()
	if ocupado[player] or ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT then
		return
	end
	ultimoPrompt[player] = ahora
	if not cercaDelJinete(player) then
		return
	end
	ocupado[player] = true
	local ok, err = pcall(hablar, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaJinete] error al hablar con el Jinete: " .. tostring(err))
	end
end)

-- CONTINUAR en la ventana de dialogo: abre el establo (bloqueado hasta completar la mision; SistemaMontura)
ContinuarDialogoNPC.OnServerEvent:Connect(function(player: Player, id: any)
	if id ~= ID_DIALOGO then
		return
	end
	local vigente = dialogoHasta[player]
	dialogoHasta[player] = nil
	if not vigente or os.clock() > vigente or ocupado[player] then
		return
	end
	if not cercaDelJinete(player) then
		return
	end
	ocupado[player] = true
	local ok, err = pcall(abrirEstablo, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaJinete] error al abrir el establo: " .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	ocupado[player] = nil
	ultimoPrompt[player] = nil
	dialogoHasta[player] = nil
end)
