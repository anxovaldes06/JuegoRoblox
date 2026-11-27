--!strict
-- SistemaNPCsChozas:
--   * Adopta o construye en Workspace a NPC_MedicoBrujo (ChozaGrande) y NPC_Demoledor (CasaMinero).
--   * Conecta sus ProximityPrompt (HablarDemoledor y HablarMedicoBrujo) para abrir sus tiendas:
--       - Demoledor vende el Pico (Ranura 4, Perfil.TienePico = 1).
--       - Medico Brujo vende la Flauta de Pan (Ranura 5, Perfil.TieneFlautaPan = 1).
--     Son objetos UNICOS: la posesion la decide ObjetosUnicos (Tool en Backpack/personaje o apuntada
--     en el inventario). Si el jugador la borra, la descarta o la pierde, la marca vuelve a 0 y la tienda
--     la ofrece otra vez. Nunca se entrega una segunda copia gratis ni se cobra dos veces.
--   * Vuelve a entregar las herramientas compradas cuando Roblox recrea la Backpack (reaparicion,
--     carga de la apariencia), y solo entonces.
--   * Uso del Pico (UsarPico): en el impacto pica la veta de Cuarzo/Carbon que tenga delante (Mineria),
--     chispas y sonido de roca para todos.
--   * Uso de la Flauta (UsarFlautaPan): notas musicales (servidor) y publicacion de AnimFlautaPan =
--     Vector2(seq, procedural) para que cada cliente reproduzca la animacion y la melodia (AnimacionesExtra).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local Mineria = require(ServerScriptService:WaitForChild("Mineria"))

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

local AbrirTiendaDemoledor = asegurarRemote("AbrirTiendaDemoledor")
local ComprarDemoledor = asegurarRemote("ComprarDemoledor")
local AbrirTiendaMedicoBrujo = asegurarRemote("AbrirTiendaMedicoBrujo")
local ComprarMedicoBrujo = asegurarRemote("ComprarMedicoBrujo")
local UsarPico = asegurarRemote("UsarPico")
local UsarFlautaPan = asegurarRemote("UsarFlautaPan")
local Aviso = asegurarRemote("Aviso")

--------------------------------------------------------------------------------
-- Configuracion
--------------------------------------------------------------------------------

local ALCANCE_TIENDA = 18
local ENFRIAMIENTO_PROMPT = 0.6 -- un mismo jugador no reabre la tienda mas rapido que esto

local NOMBRE_PICO = AnimacionesExtra.NOMBRE_PICO
local PRECIO_PICO = 120
local RANURA_PICO = 4
local GRIP_PICO = CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-75), 0, 0)
local DURACION_PICO = AnimacionesExtra.DURACION_PICO
local IMPACTO_PICO = AnimacionesExtra.IMPACTO_PICO -- fraccion de la animacion en la que golpea
local ENFRIAMIENTO_PICO = DURACION_PICO + 0.1

local NOMBRE_FLAUTA = AnimacionesExtra.NOMBRE_FLAUTA
local PRECIO_FLAUTA = 150
local RANURA_FLAUTA = 5
local GRIP_FLAUTA = CFrame.new(0, -0.05, 0.1) * CFrame.Angles(math.rad(-90), 0, 0)
local DURACION_FLAUTA = AnimacionesExtra.DURACION_FLAUTA
local ENFRIAMIENTO_FLAUTA = DURACION_FLAUTA + 0.5
local CURACION_FLAUTA = 10 -- Vida recuperada al completar una melodia

-- Sonidos (Creator Store, ProSoundEffects, publicos). El de la flauta lo reproduce cada cliente
-- (AnimacionesExtra.sonarFlauta) con carga segura y alternativas.
local SONIDO_PICO_VETA = "rbxassetid://9118612665" -- "Rock Impact 7 (SFX)"
local SONIDO_PICO_SUELO = "rbxassetid://9118598279" -- "Rock Hit Dirt Impact 14 (SFX)"

--------------------------------------------------------------------------------
-- Plantillas de Tools en ServerStorage
--------------------------------------------------------------------------------

local function obtenerPlantilla(nombre: string, avisoFalta: string): Tool
	local existente = ServerStorage:FindFirstChild(nombre)
	if existente and existente:IsA("Tool") then
		return existente
	end
	local t = Instance.new("Tool")
	t.Name = nombre
	t.Parent = ServerStorage
	warn(avisoFalta)
	return t
end

local picoTool = obtenerPlantilla(
	NOMBRE_PICO,
	"[SistemaNPCsChozas] ServerStorage.Pico no existia; se ha creado sin el LocalScript UsoPico"
)
ModelosEquipo.aplicarPico(picoTool)
picoTool.Grip = GRIP_PICO
picoTool.CanBeDropped = false
picoTool:SetAttribute("Ranura", RANURA_PICO)
picoTool:SetAttribute("DuracionPico", DURACION_PICO)

local flautaTool = obtenerPlantilla(
	NOMBRE_FLAUTA,
	"[SistemaNPCsChozas] ServerStorage.FlautaDePan no existia; se ha creado sin el LocalScript UsoFlautaPan"
)
ModelosEquipo.aplicarFlautaPan(flautaTool)
flautaTool.Grip = GRIP_FLAUTA
flautaTool.CanBeDropped = false
flautaTool:SetAttribute("Ranura", RANURA_FLAUTA)
flautaTool:SetAttribute("DuracionFlauta", DURACION_FLAUTA)

--------------------------------------------------------------------------------
-- Utilidades de jugador
--------------------------------------------------------------------------------

local function oroDe(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v else nil
end

--------------------------------------------------------------------------------
-- NPCs de las Chozas
--------------------------------------------------------------------------------

type Entrada = {
	npc: string,
	casa: string,
	modelo: string,
	prompt: string,
}

local NPCS: { Entrada } = {
	{ npc = "NPC_MedicoBrujo", casa = "ChozaGrande", modelo = "ModeloMedicoBrujo", prompt = "HablarMedicoBrujo" },
	{ npc = "NPC_Demoledor", casa = "CasaMinero", modelo = "ModeloDemoledor", prompt = "HablarDemoledor" },
}

local function preparar(entrada: Entrada): Model?
	local existente = Workspace:FindFirstChild(entrada.npc, true)
	if existente and existente:IsA("Model") then
		if existente.Parent ~= Workspace then
			existente.Parent = Workspace
		end
		if not existente:FindFirstChild(entrada.prompt, true) then
			warn(string.format("[SistemaNPCsChozas] %s no tiene el ProximityPrompt %s", entrada.npc, entrada.prompt))
		end
		return existente
	end

	local casa = Workspace:FindFirstChild(entrada.casa)
	if not casa or not casa:IsA("Model") then
		warn(string.format("[SistemaNPCsChozas] No existe Workspace.%s ni %s", entrada.casa, entrada.npc))
		return nil
	end

	local modulo = ServerStorage:FindFirstChild(entrada.modelo)
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[SistemaNPCsChozas] No existe ServerStorage." .. entrada.modelo)
		return nil
	end

	local Modelo = require(modulo) :: any
	local modelo = Modelo.construir(Modelo.punto(casa)) :: Model
	modelo.Parent = Workspace
	return modelo
end

local npcMedicoBrujo = preparar(NPCS[1])
local npcDemoledor = preparar(NPCS[2])

local function cercaDe(player: Player, modeloNPC: Model?): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not modeloNPC or not modeloNPC.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - modeloNPC:GetPivot().Position).Magnitude <= ALCANCE_TIENDA
end

--------------------------------------------------------------------------------
-- Tiendas de Demoledor y Medico Brujo
--------------------------------------------------------------------------------

type Articulo = {
	tool: Tool,
	nombre: string, -- nombre visible en la tienda
	descripcion: string,
	precio: number,
	ranura: number,
}

type Tienda = {
	titulo: string,
	subtitulo: string,
	articulo: Articulo,
	npc: Model?,
	remoteAbrir: RemoteEvent,
}

local TIENDA_DEMOLEDOR: Tienda = {
	titulo = "DEMOLEX - DEMOLEDOR",
	subtitulo = "Herramientas pesadas de mineria",
	articulo = {
		tool = picoTool,
		nombre = "Pico de Minero",
		descripcion = string.format(
			"Pico de hierro forjado con mango de nogal. Equipalo (tecla %d) y haz clic junto a una veta para picar Cuarzo o Carbon.",
			RANURA_PICO
		),
		precio = PRECIO_PICO,
		ranura = RANURA_PICO,
	},
	npc = npcDemoledor,
	remoteAbrir = AbrirTiendaDemoledor,
}

local TIENDA_MEDICO: Tienda = {
	titulo = "CHOZA DEL MEDICO BRUJO",
	subtitulo = "Reliquias sonoras y espirituales",
	articulo = {
		tool = flautaTool,
		nombre = "Flauta de Pan",
		descripcion = string.format(
			"Zampona de siete canas bendecida. Equipala (tecla %d) y haz clic para tocar una melodia calmante.",
			RANURA_FLAUTA
		),
		precio = PRECIO_FLAUTA,
		ranura = RANURA_FLAUTA,
	},
	npc = npcMedicoBrujo,
	remoteAbrir = AbrirTiendaMedicoBrujo,
}

local function datosTienda(player: Player, tienda: Tienda, mensaje: string?, exito: boolean?): { [string]: any }
	local oro = oroDe(player)
	local art = tienda.articulo
	-- sincronizar: si la marca dice "comprado" pero el objeto ya no existe, se libera para recomprar
	local comprado = ObjetosUnicos.sincronizar(player, art.tool.Name)
	return {
		titulo = tienda.titulo,
		subtitulo = tienda.subtitulo,
		oro = if oro then oro.Value else 0,
		articulos = {
			{
				id = art.tool.Name,
				nombre = art.nombre,
				descripcion = art.descripcion,
				precio = art.precio,
				comprado = comprado,
				puede = not comprado and oro ~= nil and oro.Value >= art.precio,
			},
		},
		mensaje = mensaje,
		exito = exito,
	}
end

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

local function procesarCompra(player: Player, tienda: Tienda)
	-- Cerrojo + enfriamiento: un doble clic o dos RemoteEvents seguidos no compran dos veces
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < 0.5 then
		return
	end
	ultimaCompra[player] = ahora
	comprando[player] = true

	local art = tienda.articulo
	local nombreTool = art.tool.Name
	local function responder(msg: string, exito: boolean)
		tienda.remoteAbrir:FireClient(player, datosTienda(player, tienda, msg, exito))
	end

	local ok, err = pcall(function(): string?
		local oro = oroDe(player)
		local marca = ObjetosUnicos.marcaDe(player, nombreTool)
		if player:GetAttribute("DatosCargados") ~= true or not oro or not marca then
			responder("Tus datos aun se estan cargando", false)
		elseif not cercaDe(player, tienda.npc) then
			responder("Acercate mas para comerciar", false)
		elseif ObjetosUnicos.sincronizar(player, nombreTool) then
			responder(string.format("Ya tienes %s (ranura %d)", art.nombre, art.ranura), false)
		elseif oro.Value < art.precio then
			responder(string.format("Te faltan %d de Oro", art.precio - oro.Value), false)
		else
			-- Validacion completa en servidor: primero se cobra y se marca, despues se entrega
			oro.Value -= art.precio
			marca.Value = 1
			local entregada = ObjetosUnicos.entregar(player, art.tool)
			if not entregada then
				-- Sin Backpack (reapareciendo): se devuelve todo para no cobrar sin entregar
				oro.Value += art.precio
				marca.Value = 0
				responder("No se pudo entregar ahora mismo; vuelve a intentarlo", false)
				return nil
			end
			responder(string.format("%s comprado (-%d Oro). Equipalo con la tecla %d", art.nombre, art.precio, art.ranura), true)
			Aviso:FireClient(player, string.format("Nueva herramienta en la ranura %d: %s", art.ranura, art.nombre))
		end
		return nil
	end)
	if not ok then
		warn("[SistemaNPCsChozas] error en la compra: " .. tostring(err))
	end
	comprando[player] = nil
end

ComprarDemoledor.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo == NOMBRE_PICO then
		procesarCompra(player, TIENDA_DEMOLEDOR)
	end
end)

ComprarMedicoBrujo.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo == NOMBRE_FLAUTA then
		procesarCompra(player, TIENDA_MEDICO)
	end
end)

-- ProximityPrompt: el Triggered puede llegar dos veces seguidas (doble pulsacion / dos prompts):
-- se ignora la repeticion y se valida la distancia en el servidor.
local ultimoPrompt: { [Player]: number } = {}
local function conectarPrompt(tienda: Tienda, nombrePrompt: string)
	local npc = tienda.npc
	if not npc then
		return
	end
	local prompt = npc:FindFirstChild(nombrePrompt, true)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	prompt.Triggered:Connect(function(player: Player)
		local ahora = os.clock()
		if ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT or not cercaDe(player, npc) then
			return
		end
		ultimoPrompt[player] = ahora
		tienda.remoteAbrir:FireClient(player, datosTienda(player, tienda, nil, nil))
	end)
end
conectarPrompt(TIENDA_DEMOLEDOR, "HablarDemoledor")
conectarPrompt(TIENDA_MEDICO, "HablarMedicoBrujo")

--------------------------------------------------------------------------------
-- Uso del Pico y de la Flauta de Pan (efectos visibles/audibles para todos)
--------------------------------------------------------------------------------

local ultimoPico: { [Player]: number } = {}
local secuenciaPico: { [Player]: number } = {}

local function reproducirSonido(padre: Instance, nombre: string, soundId: string, volumen: number, pitch: number, duracionMax: number?)
	local s = padre:FindFirstChild(nombre)
	local sonido: Sound
	if s and s:IsA("Sound") then
		sonido = s
	else
		sonido = Instance.new("Sound")
		sonido.Name = nombre
		sonido.RollOffMaxDistance = 60
		sonido.Parent = padre
	end
	if sonido.SoundId ~= soundId then
		sonido.SoundId = soundId
	end
	sonido.Volume = volumen
	sonido.PlaybackSpeed = pitch
	sonido.TimePosition = 0
	sonido:Play()
	if duracionMax then
		task.delay(duracionMax, function()
			if sonido.IsPlaying then
				sonido:Stop()
			end
		end)
	end
end

UsarPico.OnServerEvent:Connect(function(player: Player, procedural: any)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local pico = character and character:FindFirstChild(NOMBRE_PICO)
	if not character or not hum or hum.Health <= 0 or not pico or not pico:IsA("Tool") then
		return
	end

	local ahora = os.clock()
	if ahora - (ultimoPico[player] or 0) < ENFRIAMIENTO_PICO - 0.15 then
		return
	end
	ultimoPico[player] = ahora

	-- Se publica siempre: los demas clientes animan (si es procedural) y oyen el golpe
	secuenciaPico[player] = (secuenciaPico[player] or 0) + 1
	player:SetAttribute("AnimPico", Vector2.new(secuenciaPico[player], if procedural == true then 1 else 0))

	local golpePrevio = pico:GetAttribute("Golpe")
	local token = (if type(golpePrevio) == "number" then golpePrevio else 0) + 1
	pico:SetAttribute("Golpe", token)

	-- En el instante del impacto: picar la veta que tenga delante, chispas y sonido
	task.delay(DURACION_PICO * IMPACTO_PICO, function()
		if pico.Parent ~= character or pico:GetAttribute("Golpe") ~= token or hum.Health <= 0 then
			return
		end
		local handle = pico:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then
			return
		end
		-- Mineria: tipo de mineral obtenido ("Cuarzo" / "Carbon") o nil si no habia veta delante
		local ok, resultado = pcall(function(): string?
			local tipoMineral = Mineria.golpear(player, character)
			return tipoMineral
		end)
		if not ok then
			warn("[SistemaNPCsChozas] Mineria: " .. tostring(resultado))
		end
		local tipo: string? = if ok then resultado else nil
		local chispas = handle:FindFirstChild("Chispas", true)
		if chispas and chispas:IsA("ParticleEmitter") then
			chispas:Emit(if tipo then 22 else 10)
		end
		local polvo = handle:FindFirstChild("PolvoRoca", true)
		if polvo and polvo:IsA("ParticleEmitter") then
			polvo:Emit(if tipo then 12 else 6)
		end
		reproducirSonido(
			handle,
			"SonidoPico",
			if tipo then SONIDO_PICO_VETA else SONIDO_PICO_SUELO,
			if tipo then 0.8 else 0.55,
			0.92 + math.random() * 0.16,
			1.5
		)
	end)
end)

local ultimaFlauta: { [Player]: number } = {}
local secuenciaFlauta: { [Player]: number } = {}

UsarFlautaPan.OnServerEvent:Connect(function(player: Player, procedural: any)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local flauta = character and character:FindFirstChild(NOMBRE_FLAUTA)
	if not character or not hum or hum.Health <= 0 or not flauta or not flauta:IsA("Tool") then
		return
	end

	local ahora = os.clock()
	if ahora - (ultimaFlauta[player] or 0) < ENFRIAMIENTO_FLAUTA - 0.25 then
		return
	end
	ultimaFlauta[player] = ahora

	-- Vector2(seq, procedural): todos los clientes reproducen la melodia; la animacion solo si es procedural
	secuenciaFlauta[player] = (secuenciaFlauta[player] or 0) + 1
	player:SetAttribute("AnimFlautaPan", Vector2.new(secuenciaFlauta[player], if procedural == true then 1 else 0))

	local melodiaPrevia = flauta:GetAttribute("Melodia")
	local token = (if type(melodiaPrevia) == "number" then melodiaPrevia else 0) + 1
	flauta:SetAttribute("Melodia", token)

	local handle = flauta:FindFirstChild("Handle")
	local notas = handle and handle:FindFirstChild("NotasMusicales", true)
	if notas and notas:IsA("ParticleEmitter") then
		-- Las notas empiezan cuando la flauta llega a la boca (fin de la entrada de la animacion)
		task.delay(DURACION_FLAUTA * AnimacionesExtra.ENTRADA_FLAUTA, function()
			if flauta:GetAttribute("Melodia") == token and flauta.Parent == character then
				notas.Enabled = true
			end
		end)
	end

	-- Pequena curacion espiritual al terminar la melodia completa sin guardar la flauta
	task.delay(DURACION_FLAUTA * 0.85, function()
		if flauta.Parent == character and flauta:GetAttribute("Melodia") == token and hum.Health > 0 then
			if hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + CURACION_FLAUTA)
			end
		end
	end)

	task.delay(DURACION_FLAUTA * (1 - AnimacionesExtra.ENTRADA_FLAUTA), function()
		if notas and notas:IsA("ParticleEmitter") and flauta:GetAttribute("Melodia") == token then
			notas.Enabled = false
		end
	end)
end)

--------------------------------------------------------------------------------
-- Entrega al reaparecer: solo cuando Roblox recrea la Backpack (no "regala" objetos perdidos)
--------------------------------------------------------------------------------

local PLANTILLAS: { Tool } = { picoTool, flautaTool }

local function reponer(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	for _, plantilla in ipairs(PLANTILLAS) do
		local marca = ObjetosUnicos.marcaDe(player, plantilla.Name)
		if marca and marca.Value >= 1 then
			ObjetosUnicos.entregar(player, plantilla)
		end
		ObjetosUnicos.quitarDuplicados(player, plantilla.Name)
	end
end

local function alEntrar(player: Player)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end

	-- Durante la gracia de reaparicion la Backpack puede sustituirse: se repone cada 0.5 s.
	local function alAparecer(character: Model)
		local fin = os.clock() + ObjetosUnicos.GRACIA_REAPARICION
		while os.clock() < fin do
			if player.Character ~= character or not character.Parent or not player.Parent then
				return
			end
			reponer(player)
			task.wait(0.5)
		end
	end

	player.CharacterAdded:Connect(function(character)
		task.spawn(alAparecer, character)
	end)
	-- Momentos exactos en que Roblox recrea la Backpack (apariencia cargada / Backpack nueva)
	player.CharacterAppearanceLoaded:Connect(function()
		task.defer(reponer, player)
	end)
	player.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Backpack") then
			task.defer(reponer, player)
		end
	end)
	if player.Character then
		task.spawn(alAparecer, player.Character)
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

Players.PlayerRemoving:Connect(function(player)
	comprando[player] = nil
	ultimaCompra[player] = nil
	ultimoPrompt[player] = nil
	ultimoPico[player] = nil
	secuenciaPico[player] = nil
	ultimaFlauta[player] = nil
	secuenciaFlauta[player] = nil
end)
