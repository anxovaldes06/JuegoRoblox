--!strict
-- SistemaAlquimista: NPC Alquimista junto a Workspace.CasaAlquimista, su tienda y la Varita de Burbujas.
--
--   * NPC: usa Workspace.NPC_Alquimista si ya existe (lo deja ColocarNPCAlquimista en Edit, al lado
--     del Herrero, el Mercader y el Cazador, para verlo sin dar Play); si no, lo construye aqui con
--     ServerStorage.ModeloAlquimista (mismo estilo de piezas). En ambos casos el sitio lo marca la
--     Part invisible CasaAlquimista.PuntoAlquimista (su LookVector da la cara del NPC); ModeloAlquimista.punto
--     calcula la posicion comun. Mueve el marcador o vuelve a ejecutar ColocarNPCAlquimista para recolocarlo.
--   * ProximityPrompt (E) -> RemoteEvent AbrirTiendaAlquimista (servidor -> cliente, con el catalogo).
--   * ComprarAlquimista (cliente -> servidor): valida distancia, que no la tenga ya y Oro >= 100;
--     descuenta 100 de leaderstats.Oro, guarda Perfil.TieneVaritaBurbujas = 1 y entrega la Tool "VaritaBurbujas"
--     en la Backpack con el atributo Ranura = 3 (la Hotbar la coloca en la ranura 3).
--   * UsarVarita (cliente -> servidor): con la varita equipada sopla burbujas unos segundos (lo ven todos).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
-- Posesion de objetos unicos (Tool en Backpack/personaje o apuntada en el inventario)
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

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

local AbrirTiendaAlquimista = asegurarRemote("AbrirTiendaAlquimista")
local ComprarAlquimista = asegurarRemote("ComprarAlquimista")
local UsarVarita = asegurarRemote("UsarVarita")
local Aviso = asegurarRemote("Aviso")

--------------------------------------------------------------------------------
-- Configuracion
--------------------------------------------------------------------------------

local NOMBRE_CASA = "CasaAlquimista"
local NOMBRE_NPC = "NPC_Alquimista"
local NOMBRE_VARITA = "VaritaBurbujas"
local PRECIO_VARITA = 150 -- antes 100; todos los precios de compra x1.5
local RANURA_VARITA = 3
local ALCANCE_TIENDA = 18 -- studs del NPC para poder comprar (el prompt se activa a 10)
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local ENFRIAMIENTO_VARITA = AnimacionesExtra.DURACION_VARITA + 0.5

-- Agarre en la mano derecha (Tool.Grip): por la mitad baja del mango, con el aro arriba
local GRIP_VARITA = CFrame.new(0, -0.3, 0)

local CATALOGO = {
	{
		id = NOMBRE_VARITA,
		nombre = "Varita de Burbujas",
		descripcion = "Varita de madera con aro de amatista y jabón alquímico. Equípala (tecla 3) y haz clic para soplar burbujas de colores.",
		precio = PRECIO_VARITA,
	},
}

--------------------------------------------------------------------------------
-- Plantilla de la Tool
--------------------------------------------------------------------------------

local plantillaVarita = ServerStorage:FindFirstChild(NOMBRE_VARITA)
if not plantillaVarita or not plantillaVarita:IsA("Tool") then
	local t = Instance.new("Tool")
	t.Name = NOMBRE_VARITA
	t.Parent = ServerStorage
	plantillaVarita = t
	warn("[SistemaAlquimista] ServerStorage.VaritaBurbujas no existia; se ha creado sin el LocalScript UsoVarita")
end
local varitaTool = plantillaVarita :: Tool
ModelosEquipo.aplicarVarita(varitaTool)
varitaTool.Grip = GRIP_VARITA
varitaTool.CanBeDropped = false
varitaTool:SetAttribute("Ranura", RANURA_VARITA)
ObjetosUnicos.registrarPlantilla(varitaTool) -- (2026-12-06) para el almacen de Paco

--------------------------------------------------------------------------------
-- Utilidades de jugador
--------------------------------------------------------------------------------

local function oroDe(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v else nil
end

-- La posesion real (y la recompra tras perderla) la decide ObjetosUnicos.
local function tieneVarita(player: Player): boolean
	return ObjetosUnicos.sincronizar(player, NOMBRE_VARITA)
end

local function entregarVarita(player: Player): Tool?
	return ObjetosUnicos.entregar(player, varitaTool)
end

--------------------------------------------------------------------------------
-- NPC Alquimista
--------------------------------------------------------------------------------

local npc: Model? = nil

local ModeloAlquimista = require(ServerStorage:WaitForChild("ModeloAlquimista"))

local function prepararNPC(): Model?
	local casa = Workspace:FindFirstChild(NOMBRE_CASA)
	local existente = Workspace:FindFirstChild(NOMBRE_NPC, true)
	local modelo: Model? = if existente and existente:IsA("Model") then existente else nil

	if not modelo then
		if not casa or not casa:IsA("Model") then
			warn("[SistemaAlquimista] No existe Workspace." .. NOMBRE_CASA .. " ni un " .. NOMBRE_NPC)
			return nil
		end
		-- Mismo estilo que el Mercader, el Cazador y el Herrero (piezas ancladas, sin Humanoid)
		modelo = ModeloAlquimista.construir(ModeloAlquimista.punto(casa))
		;(modelo :: Model).Parent = casa
	end

	local m = modelo :: Model
	if not m:FindFirstChild("HablarAlquimista", true) then
		warn("[SistemaAlquimista] " .. NOMBRE_NPC .. " no tiene el ProximityPrompt HablarAlquimista")
		return nil
	end
	return m
end

--------------------------------------------------------------------------------
-- Tienda
--------------------------------------------------------------------------------

local function datosTienda(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local oro = oroDe(player)
	local articulos = {}
	for _, a in ipairs(CATALOGO) do
		local comprado = a.id == NOMBRE_VARITA and tieneVarita(player)
		table.insert(articulos, {
			id = a.id,
			nombre = a.nombre,
			descripcion = a.descripcion,
			precio = a.precio,
			comprado = comprado,
			puede = not comprado and oro ~= nil and oro.Value >= a.precio,
		})
	end
	return {
		oro = if oro then oro.Value else 0,
		articulos = articulos,
		mensaje = mensaje,
		exito = exito,
	}
end

local function cercaDelNPC(player: Player): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not npc.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_TIENDA
end

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

ComprarAlquimista.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo ~= NOMBRE_VARITA then
		return
	end
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < 0.5 then
		return
	end
	ultimaCompra[player] = ahora
	comprando[player] = true

	local function responder(msg: string, exito: boolean)
		AbrirTiendaAlquimista:FireClient(player, datosTienda(player, msg, exito))
	end

	local ok, err = pcall(function(): string?
		local oro = oroDe(player)
		local marca = ObjetosUnicos.marcaDe(player, NOMBRE_VARITA)
		if player:GetAttribute("DatosCargados") ~= true or not oro or not marca then
			responder("Tus datos aún se están cargando", false)
		elseif not cercaDelNPC(player) then
			responder("Acércate al Alquimista para comprar", false)
		elseif tieneVarita(player) then
			-- La tiene (en mano, en la mochila o guardada): no se cobra ni se regala otra
			responder("Ya tienes una Varita de Burbujas (ranura 3)", false)
		elseif oro.Value < PRECIO_VARITA then
			responder(string.format("Te faltan %d de Oro", PRECIO_VARITA - oro.Value), false)
		else
			oro.Value -= PRECIO_VARITA
			marca.Value = 1
			if not entregarVarita(player) then
				oro.Value += PRECIO_VARITA -- sin Backpack (reapareciendo): no se cobra sin entregar
				marca.Value = 0
				responder("No se pudo entregar ahora mismo; vuelve a intentarlo", false)
				return nil
			end
			responder(string.format("Varita de Burbujas comprada (-%d Oro). Equípala con la tecla 3", PRECIO_VARITA), true)
			Aviso:FireClient(player, "Nueva herramienta en la ranura 3: Varita de Burbujas")
		end
		return nil
	end)
	if not ok then
		warn("[SistemaAlquimista] error en la compra: " .. tostring(err))
	end
	comprando[player] = nil
end)

--------------------------------------------------------------------------------
-- Uso de la varita: se valida y se publica AnimVarita = seq; cada cliente dibuja la animacion y las burbujas
--------------------------------------------------------------------------------

local ultimoSoplido: { [Player]: number } = {}
local secuenciaVarita: { [Player]: number } = {}

UsarVarita.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local varita = character and character:FindFirstChild(NOMBRE_VARITA)
	if not character or not hum or hum.Health <= 0 or not varita or not varita:IsA("Tool") then
		return -- solo con la varita equipada (en el personaje)
	end
	local ahora = os.clock()
	if ahora - (ultimoSoplido[player] or 0) < ENFRIAMIENTO_VARITA - 0.25 then
		return
	end
	ultimoSoplido[player] = ahora
	secuenciaVarita[player] = (secuenciaVarita[player] or 0) + 1
	player:SetAttribute("AnimVarita", secuenciaVarita[player])
end)

--------------------------------------------------------------------------------
-- Jugadores
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	-- Esperar a que EstadisticasJugador cargue el Perfil (TieneVaritaBurbujas viene del DataStore)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end
	-- En un servidor real Roblox puede sustituir la Backpack justo despues de CharacterAdded (la
	-- apariencia carga de forma asincrona) y la Tool entregada se perderia: se repone en esos momentos
	-- (gracia de reaparicion, CharacterAppearanceLoaded y Backpack nueva). Fuera de ellos una varita que
	-- desaparece se considera perdida y se puede volver a comprar.
	local function reponer()
		if player:GetAttribute("DatosCargados") ~= true then
			return
		end
		local marca = ObjetosUnicos.marcaDe(player, NOMBRE_VARITA)
		if marca and marca.Value >= 1 then
			entregarVarita(player)
		end
		ObjetosUnicos.quitarDuplicados(player, NOMBRE_VARITA)
	end
	local function alAparecer(character: Model)
		local fin = os.clock() + ObjetosUnicos.GRACIA_REAPARICION
		while os.clock() < fin do
			if player.Character ~= character or not character.Parent or not player.Parent then
				return
			end
			reponer()
			task.wait(0.5)
		end
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(alAparecer, character)
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		task.defer(reponer)
	end)
	player.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Backpack") then
			task.defer(reponer)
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
	ultimoSoplido[player] = nil
	secuenciaVarita[player] = nil
end)

npc = prepararNPC()
if npc then
	local prompt = npc:FindFirstChild("HablarAlquimista", true) :: ProximityPrompt
	local ultimoPrompt: { [Player]: number } = {}
	prompt.Triggered:Connect(function(player: Player)
		-- Doble disparo del prompt: se ignora la repeticion; la distancia se valida en el servidor
		local ahora = os.clock()
		if ahora - (ultimoPrompt[player] or 0) < 0.6 or not cercaDelNPC(player) then
			return
		end
		ultimoPrompt[player] = ahora
		AbrirTiendaAlquimista:FireClient(player, datosTienda(player, nil, nil))
	end)
	Players.PlayerRemoving:Connect(function(player)
		ultimoPrompt[player] = nil
	end)
end
