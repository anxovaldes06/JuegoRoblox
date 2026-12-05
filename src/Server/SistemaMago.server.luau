--!strict
-- SistemaMago (ServerScriptService, 2026-12-05): el MAGO ALFREDO de la torre (Workspace.NPC_Mago).
--
--   * Adopta Workspace.NPC_Mago y su ProximityPrompt "HablarMago" (tecla E). Si el NPC no trae el prompt se le
--     crea uno en su HumanoidRootPart / Torso. Si hay varias copias del NPC se conserva la que tiene el prompt.
--   * Mision Caballero Jinete <-> Mago Alfredo (Perfil.MisionJineteMago; la autoridad del Perfil es
--     EstadisticasJugador). Aqui se resuelven los pasos del Mago, siempre en el servidor y al hablar con el:
--       1 -> 2  "Hablar con el Mago": acepta hablar del Jinete si le traes 1 Nucleo de Amatista (botin del
--               Guardian de Amatista, BotinEnemigos). Si ya lo llevas, se pasa directo a la entrega.
--       2 -> 3  "Conseguir el Nucleo": con Perfil.NucleoAmatista >= 1 se consume uno, el Mago perdona al Jinete
--               y ABRE SU TIENDA. (El paso 3 -> 4 lo cierra el Jinete: SistemaJinete.)
--   * Tienda (menu de NPC compartido: AbrirMenuNPC / AccionMenuNPC con tipo "Mago"): bloqueada con la mision
--     < 3. Vende el BACULO DE AMATISTA por 30 Amatista: compra unica (ObjetosUnicos, marca TieneBaculoAmatista),
--     validada con cerrojo, enfriamiento y distancia (<= 18 studs). La Tool va a H1 si esta libre o a la
--     mochila (SistemaInventario) y se reentrega al reaparecer.
--   * La Tool "BaculoAmatista" se construye en memoria (ModelosEquipo.aplicarBaculoAmatista) con una copia del
--     LocalScript ControlArma de ServerStorage.Espada, que detecta TipoArma = "Baculo" y dispara los rayos
--     (el combate lo resuelve SistemaCombate).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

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

local NOMBRE_NPC = "NPC_Mago"
local NOMBRE_PROMPT = "HablarMago"
local TIPO_MENU = "Mago"
local ALCANCE = 18 -- studs al Mago para hablar y comerciar
local ENFRIAMIENTO_PROMPT = 0.5
local ENFRIAMIENTO_COMPRA = 0.5

local NOMBRE_BACULO = "BaculoAmatista"
local ID_COMPRA_BACULO = "Baculo"
local PRECIO_AMATISTA = 30
local MATERIAL = "Amatista"

local CAMPO_MISION = "MisionJineteMago"
local CAMPO_NUCLEO = "NucleoAmatista"
-- Estados de Perfil.MisionJineteMago
local HABLAR_MAGO = 1
local CONSEGUIR_NUCLEO = 2
local VOLVER_JINETE = 3

--------------------------------------------------------------------------------
-- Plantilla del Baculo de Amatista (en memoria)
--------------------------------------------------------------------------------

local plantillaBaculo: Tool = Instance.new("Tool")
plantillaBaculo.Name = NOMBRE_BACULO
ModelosEquipo.aplicarBaculoAmatista(plantillaBaculo) -- Handle, VisualBaculo, PuntaMagia, TipoArma = "Baculo"
plantillaBaculo.CanBeDropped = false
plantillaBaculo.RequiresHandle = true
plantillaBaculo:SetAttribute("Ranura", 1) -- arma principal: hueco 1 si esta libre (si no, mochila)
task.spawn(function()
	local espada = ServerStorage:WaitForChild("Espada", 30)
	local control = espada and espada:WaitForChild("ControlArma", 30)
	if control then
		control:Clone().Parent = plantillaBaculo
	else
		warn("[SistemaMago] ServerStorage.Espada no tiene ControlArma: el Baculo de Amatista no podra disparar")
	end
end)

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------

local function parteDe(modelo: Model): BasePart?
	for _, nombre in ipairs({ "HumanoidRootPart", "Torso", "UpperTorso", "Head" }) do
		local p = modelo:FindFirstChild(nombre)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return modelo.PrimaryPart or modelo:FindFirstChildWhichIsA("BasePart", true)
end

local function asegurarPrompt(modelo: Model)
	if modelo:FindFirstChild(NOMBRE_PROMPT, true) then
		return
	end
	local parte = parteDe(modelo)
	if not parte then
		warn("[SistemaMago] NPC_Mago no tiene ninguna pieza donde poner el prompt " .. NOMBRE_PROMPT)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = NOMBRE_PROMPT
	prompt.ActionText = "Hablar"
	prompt.ObjectText = "Mago Alfredo"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parte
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
		warn(string.format("[SistemaMago] Habia %d copias de %s; se conserva una", #copias, NOMBRE_NPC))
	end
	if not elegido then
		warn("[SistemaMago] No hay Workspace.NPC_Mago: la mision del Jinete y la tienda del Mago no estaran disponibles")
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

local function cercaDelMago(player: Player): boolean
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

local function cantidad(player: Player, nombre: string): number
	local v = valorPerfil(player, nombre)
	return if v then v.Value else 0
end

--------------------------------------------------------------------------------
-- Menus (dialogo y tienda)
--------------------------------------------------------------------------------

local VISTA_NUCLEO = { tipo = "material", id = CAMPO_NUCLEO }
local VISTA_BACULO = { tipo = "arma", id = NOMBRE_BACULO }

local function abrirMenu(player: Player, resumen: string, secciones: { { [string]: any } })
	AbrirMenuNPC:FireClient(player, {
		tipo = TIPO_MENU,
		titulo = "TORRE DEL MAGO · MAGO ALFREDO",
		resumen = resumen,
		secciones = secciones,
	})
end

-- Tarjeta de dialogo (sin accion: el boton solo muestra el estado)
local function tarjetaDialogo(id: string, nombre: string, frase: string, objetivo: string, estado: string, vista: { [string]: any }?): { [string]: any }
	return {
		id = id,
		nombre = nombre,
		descripcion = frase,
		detalleTexto = objetivo,
		vista = vista,
		estado = estado,
		textoBoton = estado,
		habilitado = false,
	}
end

local function seccionTienda(player: Player): { [string]: any }
	local amatista = cantidad(player, MATERIAL)
	local tiene = ObjetosUnicos.sincronizar(player, NOMBRE_BACULO)
	local puede = not tiene and amatista >= PRECIO_AMATISTA
	return {
		id = "Baculos",
		nombre = "Báculos",
		opciones = {
			{
				id = ID_COMPRA_BACULO,
				nombre = "Báculo de Amatista",
				descripcion = "Arma principal (hueco 1). Lanza rayos morados a distancia hacia donde apuntas.",
				detalleTexto = if tiene
					then "Ya es tuyo: ponlo en el hueco 1 de tu mochila [B]"
					else string.format("Alcance 55 studs · Daño mágico · Tienes %d Amatista", amatista),
				vista = VISTA_BACULO,
				costeTexto = if tiene then "Comprado" else string.format("%d Amatista", PRECIO_AMATISTA),
				estado = if tiene then "ES TUYO" elseif puede then "DISPONIBLE" else "FALTA AMATISTA",
				textoBoton = if tiene then "ES TUYO" else "COMPRAR",
				habilitado = puede,
			},
		},
	}
end

local function abrirTienda(player: Player)
	local mision = cantidad(player, CAMPO_MISION)
	local resumen = string.format("Amatista: %d   ·   El Báculo cuesta %d Amatista", cantidad(player, MATERIAL), PRECIO_AMATISTA)
	if mision == VOLVER_JINETE then
		resumen ..= "   ·   Misión: vuelve con el Caballero Jinete"
	end
	abrirMenu(player, resumen, { seccionTienda(player) })
end

-- Tienda cerrada (mision < 3): dialogo del paso actual y el baculo bloqueado
local function abrirBloqueada(player: Player, tarjeta: { [string]: any }, resumen: string)
	local baculo = {
		id = "BaculoBloqueado",
		nombre = "Báculo de Amatista",
		descripcion = "«Mis artefactos solo son para quien se gane mi confianza.»",
		detalleTexto = string.format("Precio: %d Amatista (tienda cerrada)", PRECIO_AMATISTA),
		vista = VISTA_BACULO,
		costeTexto = string.format("%d Amatista", PRECIO_AMATISTA),
		estado = "TIENDA CERRADA",
		textoBoton = "CERRADA",
		habilitado = false,
	}
	abrirMenu(player, resumen, {
		{ id = "Mision", nombre = "Misión", opciones = { tarjeta } },
		{ id = "Tienda", nombre = "Tienda", opciones = { baculo } },
	})
end

--------------------------------------------------------------------------------
-- Conversacion (pasos de la mision)
--------------------------------------------------------------------------------

local ocupado: { [Player]: boolean } = {}
local ultimoPrompt: { [Player]: number } = {}
local ultimaCompra: { [Player]: number } = {}

local function hablar(player: Player)
	local mision = valorPerfil(player, CAMPO_MISION)
	local nucleo = valorPerfil(player, CAMPO_NUCLEO)
	if player:GetAttribute("DatosCargados") ~= true or not mision or not nucleo then
		Aviso:FireClient(player, "Tus datos aun se estan cargando")
		return
	end

	if mision.Value < HABLAR_MAGO then
		Aviso:FireClient(player, "Mago Alfredo: «Mi torre no está abierta a extraños.»")
		abrirBloqueada(
			player,
			tarjetaDialogo(
				"Dialogo",
				"Mago Alfredo",
				"«¿Un visitante? Mi torre no está abierta a extraños. Vuelve cuando alguien responda por ti.»",
				"Quizá el Caballero Jinete del establo te necesite",
				"SIN MISIÓN",
				nil
			),
			"El Mago Alfredo no comercia con desconocidos"
		)
		return
	end

	if mision.Value == HABLAR_MAGO then
		-- Acepta hablar del Jinete, pero exige una prueba de valor
		mision.Value = CONSEGUIR_NUCLEO
		if nucleo.Value < 1 then
			Aviso:FireClient(player, "Mago Alfredo: «Tráeme un Núcleo de Amatista y hablaremos de ese caballero.»")
		end
	end

	if mision.Value == CONSEGUIR_NUCLEO then
		if nucleo.Value >= 1 then
			-- Entrega: consume 1 Nucleo, perdona al Jinete y abre la tienda (mismo frame, sin yields)
			nucleo.Value -= 1
			mision.Value = VOLVER_JINETE
			Aviso:FireClient(player, "Mago Alfredo: «¡Un Núcleo auténtico! Perdono a ese caballero. Y mi tienda queda abierta para ti.»")
			abrirTienda(player)
			return
		end
		abrirBloqueada(
			player,
			tarjetaDialogo(
				"Dialogo",
				"El perdón tiene un precio",
				"«¿El Jinete se negó a ayudarme en las Cuevas de Amatista y ahora pide perdón? Demuestra tu valor: derrota a las criaturas de las Minas de Amatista y tráeme un Núcleo.»",
				string.format("Objetivo: Núcleo de Amatista %d / 1 (Guardián de Amatista)", nucleo.Value),
				"EN CURSO",
				VISTA_NUCLEO
			),
			"Misión: consigue 1 Núcleo de Amatista en las Minas de Amatista y vuelve con el Mago"
		)
		return
	end

	-- 3 (vuelve con el Jinete) o 4 (completada): tienda abierta
	abrirTienda(player)
end

--------------------------------------------------------------------------------
-- Compra del Baculo
--------------------------------------------------------------------------------

local function comprarBaculo(player: Player): (boolean, string)
	if player:GetAttribute("DatosCargados") ~= true then
		return false, "Tus datos aun se estan cargando"
	end
	if cantidad(player, CAMPO_MISION) < VOLVER_JINETE then
		return false, "La tienda del Mago Alfredo aún está cerrada para ti"
	end
	if not cercaDelMago(player) then
		return false, "Acércate al Mago Alfredo para comerciar"
	end
	if ObjetosUnicos.sincronizar(player, NOMBRE_BACULO) then
		return false, "Ya tienes el Báculo de Amatista"
	end
	local amatista = valorPerfil(player, MATERIAL)
	local marca = ObjetosUnicos.marcaDe(player, NOMBRE_BACULO)
	if not amatista or not marca then
		return false, "Tus datos aun se estan cargando"
	end
	if amatista.Value < PRECIO_AMATISTA then
		return false, string.format("Te faltan %d de Amatista", PRECIO_AMATISTA - amatista.Value)
	end
	if not plantillaBaculo:FindFirstChild("ControlArma") then
		return false, "El Báculo aún no está listo; vuelve a intentarlo en un momento"
	end
	-- Cobro, marca y entrega en el mismo frame; si la entrega falla se devuelve todo
	amatista.Value -= PRECIO_AMATISTA
	marca.Value = 1
	if not ObjetosUnicos.entregar(player, plantillaBaculo) then
		amatista.Value += PRECIO_AMATISTA
		marca.Value = 0
		return false, "No se pudo entregar ahora mismo; vuelve a intentarlo"
	end
	return true, "¡Báculo de Amatista! Ponlo en el hueco 1 de tu mochila [B] y dispara con clic / Atacar"
end

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, idAccion: any)
	if tipo ~= TIPO_MENU or idAccion ~= ID_COMPRA_BACULO then
		return
	end
	local ahora = os.clock()
	if ocupado[player] or ahora - (ultimaCompra[player] or 0) < ENFRIAMIENTO_COMPRA then
		return
	end
	ultimaCompra[player] = ahora
	ocupado[player] = true
	local ok, exito, mensaje = pcall(comprarBaculo, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaMago] error en la compra: " .. tostring(exito))
		return
	end
	Aviso:FireClient(player, mensaje)
	if exito or cantidad(player, CAMPO_MISION) >= VOLVER_JINETE then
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
	if not cercaDelMago(player) then
		return
	end
	ocupado[player] = true
	local ok, err = pcall(hablar, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaMago] error al hablar con el Mago: " .. tostring(err))
	end
end)

--------------------------------------------------------------------------------
-- Reentrega al reaparecer (solo cuando Roblox recrea la Backpack: no "regala" baculos perdidos)
--------------------------------------------------------------------------------

local function reponer(player: Player)
	if player:GetAttribute("DatosCargados") ~= true or not plantillaBaculo:FindFirstChild("ControlArma") then
		return
	end
	local marca = ObjetosUnicos.marcaDe(player, NOMBRE_BACULO)
	if marca and marca.Value >= 1 then
		ObjetosUnicos.entregar(player, plantillaBaculo)
	end
	ObjetosUnicos.quitarDuplicados(player, NOMBRE_BACULO)
end

local function alEntrar(player: Player)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end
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
	ocupado[player] = nil
	ultimoPrompt[player] = nil
	ultimaCompra[player] = nil
end)
