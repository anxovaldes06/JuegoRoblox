--!strict
-- SistemaComercianteClandestino (ServerScriptService, 2026-12-09): el COMERCIANTE CLANDESTINO del puesto de
-- MedievalHouseWithStore (Workspace.NPC_ComercianteClandestino) y su tienda de pociones de mejora.
--
--   * Adopta Workspace.NPC_ComercianteClandestino (lo coloca en Edit HerramientasMapa.ColocarComercianteClandestino
--     con ServerStorage.ModeloComercianteClandestino) y su ProximityPrompt "HablarComercianteClandestino" (E).
--     Si no hay copia en Workspace lo construye al arrancar detras del mostrador del puesto (marcador
--     "PuntoComercianteClandestino" de RetocarCasas). Si hay varias copias deja una.
--   * Tienda: menu de NPC compartido (MenuNPCs, AbrirMenuNPC / AccionMenuNPC con tipo "ComercianteClandestino"),
--     pestana POCIONES con las 3 pociones temporales de ReplicatedStorage.Pociones:
--       - Poción de Reducción de Estamina (Perfil.PocionesEstamina)
--       - Poción de Aumento de Fuerza     (Perfil.PocionesFuerza)
--       - Poción de Aumento de Defensa    (Perfil.PocionesDefensa)
--     Se pagan con Oro (leaderstats.Oro). Compra de 1 o de 5 ("Comprar:<tipo>" / "Comprar5:<tipo>").
--   * Validacion autoritativa: datos cargados, <= 18 studs del NPC, cerrojo por jugador (pcall), enfriamiento
--     0.4 s, tipo valido y vendido aqui, tope de inventario y Oro suficiente. Cobro y entrega en el mismo frame.
--   * El uso de las pociones (barra de 4 huecos, Q / R) y los buffs los resuelve SistemaEconomia (UsarPocion);
--     los efectos en combate, SistemaCombate.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Pociones = require(ReplicatedStorage:WaitForChild("Pociones"))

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

local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")
local Aviso = asegurarRemote("Aviso")

local NOMBRE_NPC = "NPC_ComercianteClandestino"
local NOMBRE_PROMPT = "HablarComercianteClandestino"
local NOMBRE_TIENDA = "MedievalHouseWithStore"
local TIPO_MENU = "ComercianteClandestino"
local ALCANCE = 18 -- studs al NPC para comerciar
local ENFRIAMIENTO_PROMPT = 0.5
local ENFRIAMIENTO_COMPRA = 0.4
local LOTE = 5 -- compra multiple del boton secundario

-- Pociones que vende (en este orden)
local CATALOGO = { "Estamina", "Fuerza", "Defensa" }

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------

local function parteDe(modelo: Model): BasePart?
	for _, nombre in ipairs({ "Torso", "HumanoidRootPart", "UpperTorso", "Head" }) do
		local p = modelo:FindFirstChild(nombre)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return modelo.PrimaryPart or modelo:FindFirstChildWhichIsA("BasePart", true)
end

local function asegurarPrompt(modelo: Model)
	local existente = modelo:FindFirstChild(NOMBRE_PROMPT, true)
	if existente and existente:IsA("ProximityPrompt") then
		return
	end
	local parte = parteDe(modelo)
	if not parte then
		warn("[SistemaComercianteClandestino] El NPC no tiene ninguna pieza donde poner el prompt")
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = NOMBRE_PROMPT
	prompt.ActionText = "Hablar"
	prompt.ObjectText = "Comerciante Clandestino"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = parte
end

-- Construye el NPC en runtime con el modulo de ServerStorage (solo si no esta colocado en Edit)
local function construirNPC(): Model?
	local modulo = ServerStorage:FindFirstChild("ModeloComercianteClandestino")
	local tienda = Workspace:FindFirstChild(NOMBRE_TIENDA, true)
	if not modulo or not modulo:IsA("ModuleScript") or not tienda or not tienda:IsA("Model") then
		return nil
	end
	local ok, resultado = pcall(function()
		local Modelo = (require :: any)(modulo)
		local npc: Model = Modelo.construir(Modelo.punto(tienda))
		npc.Parent = Workspace
		return npc
	end)
	if not ok then
		warn("[SistemaComercianteClandestino] No se pudo construir el NPC: " .. tostring(resultado))
		return nil
	end
	return resultado
end

-- Se queda con una sola copia del NPC (la que tenga el prompt) y le asegura el prompt.
local function prepararNPC(): Model?
	local copias: { Model } = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d.Name == NOMBRE_NPC and d:IsA("Model") then
			table.insert(copias, d)
		end
	end
	local elegido: Model? = nil
	for _, m in ipairs(copias) do
		if not elegido and m:FindFirstChild(NOMBRE_PROMPT, true) then
			elegido = m
		end
	end
	elegido = elegido or copias[1]
	for _, m in ipairs(copias) do
		if m ~= elegido then
			m:Destroy()
		end
	end
	if #copias > 1 then
		warn(string.format("[SistemaComercianteClandestino] Habia %d copias de %s; se conserva una", #copias, NOMBRE_NPC))
	end
	if not elegido then
		elegido = construirNPC()
	end
	if not elegido then
		warn("[SistemaComercianteClandestino] No hay Workspace.NPC_ComercianteClandestino ni se pudo construir: la tienda de pociones no estara disponible")
		return nil
	end
	asegurarPrompt(elegido)
	return elegido
end

local npc = prepararNPC()
-- Si el NPC se coloca despues (Edit / herramienta de mapa), se adopta al aparecer
Workspace.ChildAdded:Connect(function(hijo)
	if hijo.Name == NOMBRE_NPC and hijo:IsA("Model") and (not npc or not npc.Parent) then
		task.wait(0.2)
		npc = prepararNPC()
	end
end)

local function cercaDelNPC(player: Player): boolean
	local modelo = npc
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not modelo or not modelo.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	local parte = parteDe(modelo)
	local punto = if parte then parte.Position else modelo:GetPivot().Position
	return (raiz.Position - punto).Magnitude <= ALCANCE
end

--------------------------------------------------------------------------------
-- Perfil
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v else nil
end

local function oroDe(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v else nil
end

--------------------------------------------------------------------------------
-- Tienda
--------------------------------------------------------------------------------

local function opcionPocion(player: Player, tipo: string, oro: number): { [string]: any }
	local def = Pociones.DEF[tipo]
	local tiene = Pociones.cantidad(player, tipo)
	local lleno = tiene >= def.maximo
	local puede = not lleno and oro >= def.precio
	local hueco = 0
	for i = 1, Pociones.HUECOS do
		if Pociones.tipoDeHueco(player, i) == tipo then
			hueco = i
		end
	end
	local lote = math.min(LOTE, def.maximo - tiene)
	local opcion: { [string]: any } = {
		id = "Comprar:" .. tipo,
		nombre = def.nombre,
		descripcion = def.descripcion,
		detalleTexto = string.format(
			"Llevas %d de %d  ·  %s",
			tiene,
			def.maximo,
			if hueco > 0 then string.format("hueco %d de la barra [R]", hueco) else "asígnala a un hueco de la barra"
		),
		vista = { tipo = "material", id = def.icono },
		costeTexto = string.format("%d Oro", def.precio),
		estado = if lleno then "AL MÁXIMO" elseif puede then "DISPONIBLE" else "ORO INSUFICIENTE",
		textoBoton = if lleno then "LLENO" else "COMPRAR",
		habilitado = puede,
	}
	if lote > 1 then
		opcion.botonSecundario = {
			id = "Comprar5:" .. tipo,
			texto = string.format("x%d (%d)", lote, def.precio * lote),
			habilitado = oro >= def.precio * lote,
		}
	end
	return opcion
end

local function abrirTienda(player: Player)
	local oroV = oroDe(player)
	local oro = if oroV then oroV.Value else 0
	local opciones = {}
	for _, tipo in ipairs(CATALOGO) do
		table.insert(opciones, opcionPocion(player, tipo, oro))
	end
	local partes = { string.format("Oro: %d", oro) }
	for _, tipo in ipairs(CATALOGO) do
		table.insert(partes, string.format("%s %d", Pociones.DEF[tipo].corto, Pociones.cantidad(player, tipo)))
	end
	AbrirMenuNPC:FireClient(player, {
		tipo = TIPO_MENU,
		titulo = "COMERCIANTE CLANDESTINO",
		resumen = table.concat(partes, "   ·   "),
		secciones = { { id = "Pociones", nombre = "POCIONES", opciones = opciones } },
	})
end

-- Compra `n` pociones de `tipo`. Cobro y entrega en el mismo frame (sin yields).
local function comprar(player: Player, tipo: string, n: number): (boolean, string)
	if player:GetAttribute("DatosCargados") ~= true then
		return false, "Tus datos aún se están cargando"
	end
	if not cercaDelNPC(player) then
		return false, "Acércate al Comerciante Clandestino para comprar"
	end
	local def = Pociones.definicion(tipo)
	if not def or not table.find(CATALOGO, tipo) then
		return false, "Esa poción no está a la venta"
	end
	local cantidad = valorPerfil(player, def.campo)
	local oro = oroDe(player)
	if not cantidad or not oro then
		return false, "Tus datos aún se están cargando"
	end
	local hueco = def.maximo - cantidad.Value
	if hueco <= 0 then
		return false, string.format("Llevas el máximo de %s (%d)", def.nombre, def.maximo)
	end
	local unidades = math.clamp(n, 1, hueco)
	local coste = def.precio * unidades
	if oro.Value < coste then
		return false, string.format("Te faltan %d de Oro", coste - oro.Value)
	end
	oro.Value -= coste
	cantidad.Value += unidades
	return true,
		string.format(
			"%s x%d comprada (-%d Oro). Asígnala a un hueco de la barra de pociones y bébela con [R]",
			def.nombre,
			unidades,
			coste
		)
end

local ocupado: { [Player]: boolean } = {}
local ultimoPrompt: { [Player]: number } = {}
local ultimaCompra: { [Player]: number } = {}

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, idAccion: any)
	if tipo ~= TIPO_MENU or type(idAccion) ~= "string" then
		return
	end
	local accion, pocion = string.match(idAccion, "^(%w+):(%w+)$")
	if (accion ~= "Comprar" and accion ~= "Comprar5") or type(pocion) ~= "string" then
		return
	end
	local ahora = os.clock()
	if ocupado[player] or ahora - (ultimaCompra[player] or 0) < ENFRIAMIENTO_COMPRA then
		return
	end
	ultimaCompra[player] = ahora
	ocupado[player] = true
	local ok, exito, mensaje = pcall(comprar, player, pocion, if accion == "Comprar5" then LOTE else 1)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaComercianteClandestino] error en la compra: " .. tostring(exito))
		return
	end
	Aviso:FireClient(player, mensaje)
	if cercaDelNPC(player) then
		abrirTienda(player)
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= NOMBRE_PROMPT then
		return
	end
	local modelo = prompt:FindFirstAncestor(NOMBRE_NPC)
	if not modelo or (npc and modelo ~= npc) then
		return
	end
	local ahora = os.clock()
	if ocupado[player] or ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT then
		return
	end
	ultimoPrompt[player] = ahora
	if not cercaDelNPC(player) then
		return
	end
	if player:GetAttribute("DatosCargados") ~= true then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return
	end
	ocupado[player] = true
	local ok, err = pcall(abrirTienda, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaComercianteClandestino] error al abrir la tienda: " .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	ocupado[player] = nil
	ultimoPrompt[player] = nil
	ultimaCompra[player] = nil
end)
