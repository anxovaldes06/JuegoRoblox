--!strict
-- Recoleccion de Tela, Cuarzo y Savia, Tienda con Oro y Pase de Batalla.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

local Aviso = asegurarRemote("Aviso")
local AbrirTienda = asegurarRemote("AbrirTienda")
local CatalogoTienda = asegurarRemote("CatalogoTienda")
local Comprar = asegurarRemote("Comprar")
local PedirCatalogo = asegurarRemote("PedirCatalogo")
local PedirPase = asegurarRemote("PedirPase")
local ReclamarPase = asegurarRemote("ReclamarPase")
local EstadoPase = asegurarRemote("EstadoPase")
local Recolectar = asegurarRemote("Recolectar")

local COOLDOWN_RECURSO = 18
local ALCANCE_RECOLECCION = 14

local RECOMPENSA_RECURSO: { [string]: { xp: number, oro: number } } = {
	Tela = { xp = 20, oro = 15 },
	Savia = { xp = 25, oro = 20 },
	Cuarzo = { xp = 35, oro = 30 },
}

--------------------------------------------------------------------------------
-- Utilidades de perfil y stats
--------------------------------------------------------------------------------

local function perfil(player: Player): Folder?
	return player:FindFirstChild("Perfil") :: Folder?
end

local function valor(player: Player, nombre: string): number
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarPerfil(player: Player, nombre: string, cantidad: number)
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

local function valorStat(player: Player, nombre: string): number
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarStat(player: Player, nombre: string, cantidad: number)
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

--------------------------------------------------------------------------------
-- Tienda (objetos y mejoras con Oro)
--------------------------------------------------------------------------------

local function precioPocion(): number
	return 40
end

local function precioEstamina(player: Player): number
	return 60 + (valor(player, "Estamina") - 1) * 45
end

local function precioFuerza(player: Player): number
	return 90 + math.max(0, math.floor((valorStat(player, "Fuerza") - 10) / 3)) * 55
end

local function precioDefensa(player: Player): number
	return 75 + (valor(player, "Defensa") - 1) * 50
end

local function precioAfilado(player: Player): number
	return 80 + (valor(player, "Afilado") - 1) * 60
end

local function generarCatalogo(player: Player)
	local oroActual = valorStat(player, "Oro")
	local items = {
		{
			id = "PocionVida",
			nombre = "Pocion de Vida",
			detalle = "Restaura el 100% de tu salud al instante",
			costoOro = precioPocion(),
			puede = oroActual >= precioPocion(),
		},
		{
			id = "Fuerza",
			nombre = "Entrenamiento de Fuerza",
			detalle = string.format("Actual: %d (+5 Fuerza permanente)", valorStat(player, "Fuerza")),
			costoOro = precioFuerza(player),
			puede = oroActual >= precioFuerza(player),
		},
		{
			id = "Estamina",
			nombre = "Elixir de Estamina",
			detalle = string.format("Nivel %d (+10 Estamina maxima)", valor(player, "Estamina")),
			costoOro = precioEstamina(player),
			puede = oroActual >= precioEstamina(player),
		},
		{
			id = "Defensa",
			nombre = "Refuerzo de Armadura",
			detalle = string.format("Nivel %d (+1 Defensa)", valor(player, "Defensa")),
			costoOro = precioDefensa(player),
			puede = oroActual >= precioDefensa(player),
		},
		{
			id = "Afilado",
			nombre = "Piedra de Afilar",
			detalle = string.format("Nivel %d (+4 Dano con espada)", valor(player, "Afilado")),
			costoOro = precioAfilado(player),
			puede = oroActual >= precioAfilado(player),
		},
	}
	return {
		oro = oroActual,
		items = items,
	}
end

local function enviarCatalogo(player: Player)
	CatalogoTienda:FireClient(player, generarCatalogo(player))
end

local cooldownCompra: { [Player]: number } = {}

Comprar.OnServerEvent:Connect(function(player: Player, itemId: any)
	if type(itemId) ~= "string" then
		return
	end
	local ahora = os.clock()
	if ahora - (cooldownCompra[player] or 0) < 0.2 then
		return
	end
	cooldownCompra[player] = ahora

	local oroActual = valorStat(player, "Oro")

	if itemId == "PocionVida" then
		local costo = precioPocion()
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health >= hum.MaxHealth then
			Aviso:FireClient(player, "Ya tienes la vida al maximo")
			return
		end
		sumarStat(player, "Oro", -costo)
		hum.Health = hum.MaxHealth
		Aviso:FireClient(player, string.format("Salud restaurada (-%d Oro)", costo))
	elseif itemId == "Fuerza" then
		local costo = precioFuerza(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarStat(player, "Fuerza", 5)
		Aviso:FireClient(player, string.format("Fuerza +5 (-%d Oro)", costo))
	elseif itemId == "Estamina" then
		local costo = precioEstamina(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Estamina", 1)
		Aviso:FireClient(player, string.format("Estamina mejorada (-%d Oro)", costo))
	elseif itemId == "Defensa" then
		local costo = precioDefensa(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Defensa", 1)
		Aviso:FireClient(player, string.format("Defensa +1 (-%d Oro)", costo))
	elseif itemId == "Afilado" then
		local costo = precioAfilado(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Afilado", 1)
		Aviso:FireClient(player, string.format("Espada afilada (-%d Oro)", costo))
	else
		return
	end

	enviarCatalogo(player)
end)

PedirCatalogo.OnServerEvent:Connect(function(player: Player)
	enviarCatalogo(player)
end)

--------------------------------------------------------------------------------
-- Pase de Batalla
--------------------------------------------------------------------------------

local NIVELES_PASE = 10

local function construirEstadoPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local tiers = {}
	for i = 1, NIVELES_PASE do
		local requisito = i * 2
		local estado = if i <= reclamado
			then "reclamado"
			elseif nivel >= requisito then "disponible"
			else "bloqueado"
		table.insert(tiers, {
			tier = i,
			requisito = requisito,
			oro = 120 * i,
			xp = 60 * i,
			estado = estado,
		})
	end
	return {
		nivel = nivel,
		reclamado = reclamado,
		maxTiers = NIVELES_PASE,
		tiers = tiers,
	}
end

PedirPase.OnServerEvent:Connect(function(player: Player)
	EstadoPase:FireClient(player, construirEstadoPase(player))
end)

ReclamarPase.OnServerEvent:Connect(function(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local siguiente = reclamado + 1
	if siguiente > NIVELES_PASE then
		Aviso:FireClient(player, "Pase completado al 100%")
		return
	end
	if nivel < siguiente * 2 then
		Aviso:FireClient(player, string.format("Requiere Nivel %d para reclamar", siguiente * 2))
		return
	end
	sumarPerfil(player, "PaseReclamado", 1)
	sumarStat(player, "Oro", 120 * siguiente)
	sumarStat(player, "XP", 60 * siguiente)
	Aviso:FireClient(player, string.format("Recompensa Pase %d reclamada: +%d Oro, +%d XP", siguiente, 120 * siguiente, 60 * siguiente))
	EstadoPase:FireClient(player, construirEstadoPase(player))
end)

--------------------------------------------------------------------------------
-- Recoleccion en MapaMedieval (Tela, Cuarzo y Savia con tecla E)
--------------------------------------------------------------------------------

local nodosRegistrados: { [Model]: { tipo: string, partes: { [BasePart]: number }, prompt: ProximityPrompt } } = {}

local function notificarMisionRecurso(player: Player, tipoRecurso: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnRecursoRecolectado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, tipoRecurso, xp, oro)
	end
end

local function esParteRecolectable(parte: BasePart, tipo: string): boolean
	if tipo == "Cuarzo" then
		return string.find(parte.Name, "CristalCuarzo", 1, true) ~= nil
	elseif tipo == "Savia" then
		return string.find(parte.Name, "Savia", 1, true) ~= nil
			or string.find(parte.Name, "Cubo", 1, true) ~= nil
			or string.find(parte.Name, "Espita", 1, true) ~= nil
	elseif tipo == "Tela" then
		return string.find(parte.Name, "Tela", 1, true) ~= nil
			or string.find(parte.Name, "Capullo", 1, true) ~= nil
			or string.find(parte.Name, "HiloTela", 1, true) ~= nil
	end
	return true
end

local function ocultarRecurso(modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info then
		return
	end
	modelo:SetAttribute("Disponible", false)
	info.prompt.Enabled = false
	for parte, _ in pairs(info.partes) do
		if parte.Parent then
			parte.Transparency = 1
			parte.CanQuery = false
		end
	end
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("PointLight") then
			desc.Enabled = false
		end
	end
end

local function restaurarRecurso(modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info then
		return
	end
	modelo:SetAttribute("Disponible", true)
	info.prompt.Enabled = true
	for parte, transOriginal in pairs(info.partes) do
		if parte.Parent then
			parte.Transparency = transOriginal
			parte.CanQuery = true
		end
	end
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("PointLight") then
			desc.Enabled = true
		end
	end
end

local function procesarRecoleccion(player: Player, modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info or not modelo:GetAttribute("Disponible") then
		return
	end

	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raiz then
		return
	end

	local posNodo = modelo:GetPivot().Position
	if (raiz.Position - posNodo).Magnitude > ALCANCE_RECOLECCION then
		return
	end

	ocultarRecurso(modelo)

	local tipo = info.tipo
	local recompensa = RECOMPENSA_RECURSO[tipo] or { xp = 20, oro = 15 }

	sumarPerfil(player, tipo, 1)
	sumarStat(player, "XP", recompensa.xp)
	sumarStat(player, "Oro", recompensa.oro)
	notificarMisionRecurso(player, tipo, recompensa.xp, recompensa.oro)

	task.delay(COOLDOWN_RECURSO, function()
		if modelo.Parent then
			restaurarRecurso(modelo)
		end
	end)
end

local function registrarNodoRecurso(modelo: Model, tipo: string)
	if nodosRegistrados[modelo] then
		return
	end

	local partes: { [BasePart]: number } = {}
	local anclaPrompt: BasePart? = nil

	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("BasePart") and esParteRecolectable(desc, tipo) then
			partes[desc] = desc.Transparency
			if not anclaPrompt then
				anclaPrompt = desc
			end
		end
	end

	if not anclaPrompt then
		anclaPrompt = modelo:FindFirstChildWhichIsA("BasePart")
	end
	if not anclaPrompt then
		return
	end

	local prompt = anclaPrompt:FindFirstChild("PromptRecolectar") :: ProximityPrompt?
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PromptRecolectar"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.ActionText = "Recolectar"
		prompt.ObjectText = tipo
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.Parent = anclaPrompt
	end

	modelo:SetAttribute("Disponible", true)
	modelo:SetAttribute("TipoRecurso", tipo)

	nodosRegistrados[modelo] = {
		tipo = tipo,
		partes = partes,
		prompt = prompt,
	}

	prompt.Triggered:Connect(function(player: Player)
		procesarRecoleccion(player, modelo)
	end)
end

local function configurarZonasRecoleccion(mapa: Instance)
	-- 1. ZonaTela: Nodos de tela y arboles con TieneTela
	local zonaTela = mapa:FindFirstChild("ZonaTela")
	if zonaTela then
		for _, desc in ipairs(zonaTela:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TipoRecurso") == "Tela" or string.find(desc.Name, "NodoTela", 1, true) or desc:GetAttribute("TieneTela") then
					registrarNodoRecurso(desc, "Tela")
				end
			end
		end
	end

	-- 2. ZonaCuarzo: SOLO vetas con cuarzo (ignora rocas normales sin cuarzo)
	local zonaCuarzo = mapa:FindFirstChild("ZonaCuarzo")
	if zonaCuarzo then
		for _, desc in ipairs(zonaCuarzo:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TipoRecurso") == "Cuarzo" or string.find(desc.Name, "VetaCuarzo", 1, true) then
					registrarNodoRecurso(desc, "Cuarzo")
				end
			end
		end
	end

	-- 3. ZonaSavia: SOLO arboles con savia colgante (TieneSavia / ArbolSavia)
	local zonaSavia = mapa:FindFirstChild("ZonaSavia")
	if zonaSavia then
		for _, desc in ipairs(zonaSavia:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TieneSavia") or string.find(desc.Name, "ArbolSavia", 1, true) then
					registrarNodoRecurso(desc, "Savia")
				end
			end
		end
	end
end

-- Remote de respaldo por si el cliente envia E manualmente
Recolectar.OnServerEvent:Connect(function(player: Player, objetivo: any)
	if typeof(objetivo) == "Instance" then
		local modelo = if objetivo:IsA("Model") then objetivo else objetivo:FindFirstAncestorOfClass("Model")
		if modelo and nodosRegistrados[modelo] then
			procesarRecoleccion(player, modelo)
		end
	end
end)

local mapaInicial = Workspace:FindFirstChild("MapaMedieval")
if mapaInicial then
	configurarZonasRecoleccion(mapaInicial)
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "MapaMedieval" then
		task.wait(0.2)
		configurarZonasRecoleccion(child)
	end
end)

-- NPCs de tienda si existen en el mundo
task.spawn(function()
	for _, nombreNpc in ipairs({ "NPC_Mercader", "NPC_Cazador" }) do
		local npc = Workspace:FindFirstChild(nombreNpc)
		if npc then
			local torso = npc:FindFirstChild("Torso") or npc:FindFirstChild("HumanoidRootPart")
			local prompt = torso and torso:FindFirstChildWhichIsA("ProximityPrompt")
			if prompt then
				prompt.Triggered:Connect(function(player: Player)
					AbrirTienda:FireClient(player)
					enviarCatalogo(player)
				end)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	cooldownCompra[player] = nil
end)