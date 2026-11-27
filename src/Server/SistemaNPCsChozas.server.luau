--!strict
-- SistemaNPCsChozas:
--   * Adopta o construye en Workspace a NPC_MedicoBrujo (ChozaGrande) y NPC_Demoledor (CasaMinero).
--   * Conecta sus ProximityPrompt (HablarDemoledor y HablarMedicoBrujo) para abrir sus tiendas:
--       - Demoledor vende el Pico (Ranura 4, Perfil.TienePico = 1).
--       - Medico Brujo vende la Flauta de Pan (Ranura 5, Perfil.TieneFlautaPan = 1).
--   * Entrega automaticamente las herramientas compradas al entrar o reaparecer.
--   * Gestiona en servidor el uso del Pico (UsarPico: chispas y sonido) y de la Flauta (UsarFlautaPan:
--     notas musicales, melodia y ligera regeneracion espiritual).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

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

local NOMBRE_PICO = "Pico"
local PRECIO_PICO = 120
local RANURA_PICO = 4
local GRIP_PICO = CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-75), 0, 0)
local DURACION_PICO = AnimacionesExtra.DURACION_PICO
local ENFRIAMIENTO_PICO = DURACION_PICO + 0.1

local NOMBRE_FLAUTA = "FlautaDePan"
local PRECIO_FLAUTA = 150
local RANURA_FLAUTA = 5
local GRIP_FLAUTA = CFrame.new(0, -0.05, 0.1) * CFrame.Angles(math.rad(-90), 0, 0)
local DURACION_FLAUTA = AnimacionesExtra.DURACION_FLAUTA
local ENFRIAMIENTO_FLAUTA = DURACION_FLAUTA + 0.5
local CURACION_FLAUTA = 10 -- Vida recuperada al completar una melodia

local SONIDO_PICO_ID = "rbxassetid://9114221890"
local SONIDO_FLAUTA_ID = "rbxassetid://1843404009"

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
picoTool:SetAttribute("Ranura", RANURA_PICO)
picoTool:SetAttribute("DuracionPico", DURACION_PICO)

local flautaTool = obtenerPlantilla(
	NOMBRE_FLAUTA,
	"[SistemaNPCsChozas] ServerStorage.FlautaDePan no existia; se ha creado sin el LocalScript UsoFlautaPan"
)
ModelosEquipo.aplicarFlautaPan(flautaTool)
flautaTool.Grip = GRIP_FLAUTA
flautaTool:SetAttribute("Ranura", RANURA_FLAUTA)
flautaTool:SetAttribute("DuracionFlauta", DURACION_FLAUTA)

--------------------------------------------------------------------------------
-- Utilidades de jugador e inventario
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	if not perfil then
		return nil
	end
	local v = perfil:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		return v
	end
	-- Respaldo por si EstadisticasJugador aun no tenia el campo declarado
	local creado = Instance.new("IntValue")
	creado.Name = nombre
	creado.Value = 0
	creado.Parent = perfil
	return creado
end

local function oroDe(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v else nil
end

local function tieneObjeto(player: Player, clavePerfil: string): boolean
	local v = valorPerfil(player, clavePerfil)
	return v ~= nil and v.Value >= 1
end

local function buscarTool(player: Player, nombreTool: string): Tool?
	for _, cont in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if cont then
			local t = cont:FindFirstChild(nombreTool)
			if t and t:IsA("Tool") then
				return t
			end
		end
	end
	return nil
end

local function entregarTool(player: Player, plantilla: Tool)
	if buscarTool(player, plantilla.Name) then
		return
	end
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	local copia = plantilla:Clone()
	copia.Parent = mochila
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

local function datosTiendaDemoledor(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local oro = oroDe(player)
	local comprado = tieneObjeto(player, "TienePico")
	return {
		titulo = "DEMOLEX - DEMOLEDOR",
		subtitulo = "Herramientas pesadas de mineria",
		oro = if oro then oro.Value else 0,
		articulos = {
			{
				id = NOMBRE_PICO,
				nombre = "Pico de Minero",
				descripcion = string.format(
					"Pico de hierro forjado con mango de nogal. Equipalo (tecla %d) y haz clic para picar roca.",
					RANURA_PICO
				),
				precio = PRECIO_PICO,
				comprado = comprado,
				puede = not comprado and oro ~= nil and oro.Value >= PRECIO_PICO,
			},
		},
		mensaje = mensaje,
		exito = exito,
	}
end

local function datosTiendaMedicoBrujo(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local oro = oroDe(player)
	local comprado = tieneObjeto(player, "TieneFlautaPan")
	return {
		titulo = "CHOZA DEL MEDICO BRUJO",
		subtitulo = "Reliquias sonoras y espirituales",
		oro = if oro then oro.Value else 0,
		articulos = {
			{
				id = NOMBRE_FLAUTA,
				nombre = "Flauta de Pan",
				descripcion = string.format(
					"Zampoa de siete canas bendecida. Equipala (tecla %d) y haz clic para tocar una melodia calmante.",
					RANURA_FLAUTA
				),
				precio = PRECIO_FLAUTA,
				comprado = comprado,
				puede = not comprado and oro ~= nil and oro.Value >= PRECIO_FLAUTA,
			},
		},
		mensaje = mensaje,
		exito = exito,
	}
end

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

local function procesarCompra(
	player: Player,
	npcObjetivo: Model?,
	clavePerfil: string,
	plantilla: Tool,
	precio: number,
	ranura: number,
	nombreVisible: string,
	remoteTienda: RemoteEvent,
	constructorDatos: (Player, string?, boolean?) -> { [string]: any }
)
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < 0.5 then
		return
	end
	ultimaCompra[player] = ahora
	comprando[player] = true

	local function responder(msg: string, exito: boolean)
		remoteTienda:FireClient(player, constructorDatos(player, msg, exito))
	end

	local oro = oroDe(player)
	local marca = valorPerfil(player, clavePerfil)
	if player:GetAttribute("DatosCargados") ~= true or not oro or not marca then
		responder("Tus datos aun se estan cargando", false)
	elseif not cercaDe(player, npcObjetivo) then
		responder("Acercate mas para comerciar", false)
	elseif marca.Value >= 1 then
		entregarTool(player, plantilla)
		responder(string.format("Ya tienes %s (ranura %d)", nombreVisible, ranura), false)
	elseif oro.Value < precio then
		responder(string.format("Te faltan %d de Oro", precio - oro.Value), false)
	else
		oro.Value -= precio
		marca.Value = 1
		entregarTool(player, plantilla)
		responder(string.format("%s comprado (-%d Oro). Equipalo con la tecla %d", nombreVisible, precio, ranura), true)
		Aviso:FireClient(player, string.format("Nueva herramienta en la ranura %d: %s", ranura, nombreVisible))
	end

	comprando[player] = nil
end

ComprarDemoledor.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo ~= NOMBRE_PICO then
		return
	end
	procesarCompra(
		player,
		npcDemoledor,
		"TienePico",
		picoTool,
		PRECIO_PICO,
		RANURA_PICO,
		"Pico de Minero",
		AbrirTiendaDemoledor,
		datosTiendaDemoledor
	)
end)

ComprarMedicoBrujo.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo ~= NOMBRE_FLAUTA then
		return
	end
	procesarCompra(
		player,
		npcMedicoBrujo,
		"TieneFlautaPan",
		flautaTool,
		PRECIO_FLAUTA,
		RANURA_FLAUTA,
		"Flauta de Pan",
		AbrirTiendaMedicoBrujo,
		datosTiendaMedicoBrujo
	)
end)

if npcDemoledor then
	local prompt = npcDemoledor:FindFirstChild("HablarDemoledor", true) :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			AbrirTiendaDemoledor:FireClient(player, datosTiendaDemoledor(player, nil, nil))
		end)
	end
end

if npcMedicoBrujo then
	local prompt = npcMedicoBrujo:FindFirstChild("HablarMedicoBrujo", true) :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			AbrirTiendaMedicoBrujo:FireClient(player, datosTiendaMedicoBrujo(player, nil, nil))
		end)
	end
end

--------------------------------------------------------------------------------
-- Uso del Pico y de la Flauta de Pan (efectos visibles/audibles para todos)
--------------------------------------------------------------------------------

local ultimoPico: { [Player]: number } = {}
local secuenciaPico: { [Player]: number } = {}

local function reproducirSonido(padre: Instance, nombre: string, soundId: string, volumen: number, pitch: number, duracionMax: number?)
	local s = padre:FindFirstChild(nombre) :: Sound?
	if not s then
		s = Instance.new("Sound")
		s.Name = nombre
		s.SoundId = soundId
		s.RollOffMaxDistance = 45
		s.Parent = padre
	end
	local sonido = s :: Sound
	sonido.Volume = volumen
	sonido.PlaybackSpeed = pitch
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

	if procedural == true then
		secuenciaPico[player] = (secuenciaPico[player] or 0) + 1
		player:SetAttribute("AnimPico", secuenciaPico[player])
	end

	local token = (pico:GetAttribute("Golpe") or 0) + 1
	pico:SetAttribute("Golpe", token)

	-- En el instante del impacto (~44% de la animacion) emite chispas y sonido
	task.delay(DURACION_PICO * 0.44, function()
		if pico.Parent ~= character or pico:GetAttribute("Golpe") ~= token then
			return
		end
		local handle = pico:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then
			return
		end
		local chispas = handle:FindFirstChild("Chispas", true)
		if chispas and chispas:IsA("ParticleEmitter") then
			chispas:Emit(14)
		end
		reproducirSonido(handle, "SonidoPico", SONIDO_PICO_ID, 0.65, 0.92 + math.random() * 0.16, 1.2)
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

	if procedural == true then
		secuenciaFlauta[player] = (secuenciaFlauta[player] or 0) + 1
		player:SetAttribute("AnimFlautaPan", secuenciaFlauta[player])
	end

	local token = (flauta:GetAttribute("Melodia") or 0) + 1
	flauta:SetAttribute("Melodia", token)

	local handle = flauta:FindFirstChild("Handle")
	local notas = handle and handle:FindFirstChild("NotasMusicales", true)
	if notas and notas:IsA("ParticleEmitter") then
		notas.Enabled = true
	end
	if handle then
		reproducirSonido(handle, "SonidoFlauta", SONIDO_FLAUTA_ID, 0.55, 1.0, DURACION_FLAUTA)
	end

	-- Pequena curacion espiritual al terminar la melodia completa sin guardar la flauta
	task.delay(DURACION_FLAUTA * 0.85, function()
		if flauta.Parent == character and flauta:GetAttribute("Melodia") == token and hum.Health > 0 then
			if hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + CURACION_FLAUTA)
			end
		end
	end)

	task.delay(DURACION_FLAUTA, function()
		if notas and notas:IsA("ParticleEmitter") then
			notas.Enabled = false
		end
	end)
end)

--------------------------------------------------------------------------------
-- Entrega persistente al entrar / reaparecer
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end

	local function alAparecer(character: Model)
		local fin = os.clock() + 12
		while os.clock() < fin do
			if player.Character ~= character or not character.Parent or not player.Parent then
				return
			end
			if tieneObjeto(player, "TienePico") and not buscarTool(player, NOMBRE_PICO) then
				entregarTool(player, picoTool)
			end
			if tieneObjeto(player, "TieneFlautaPan") and not buscarTool(player, NOMBRE_FLAUTA) then
				entregarTool(player, flautaTool)
			end
			task.wait(0.5)
		end
	end

	player.CharacterAdded:Connect(function(character)
		task.spawn(alAparecer, character)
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
	ultimoPico[player] = nil
	secuenciaPico[player] = nil
	ultimaFlauta[player] = nil
	secuenciaFlauta[player] = nil
end)