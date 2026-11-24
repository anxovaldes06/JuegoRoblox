--!strict
-- Estadisticas del jugador: leaderstats, guardado en DataStore, subida de nivel y vida maxima.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SubirNivel = Remotes:WaitForChild("SubirNivel") :: RemoteEvent

local store = DataStoreService:GetDataStore("EstadisticasJugador_v1")

local VALORES_POR_DEFECTO = { Nivel = 1, Oro = 100, Fuerza = 10, XP = 0 }

-- Valores que no deben salir en la lista de jugadores pero si se guardan.
local PERFIL_POR_DEFECTO = {
	Estamina = 1,
	Defensa = 1,
	Afilado = 1,
	Savia = 0,
	Cuarzo = 0,
	Tela = 0,
	MisionMercader = 5,
	MisionCazador = 5,
	PaseReclamado = 0,
}

local function vidaMaxima(nivel: number): number
	return 100 + (nivel - 1) * 20
end

local function clave(player: Player): string
	return "jugador_" .. player.UserId
end

local function aplicarVida(player: Player, curar: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local nivel = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Nivel")
	if not humanoid or not nivel then
		return
	end
	local maximo = vidaMaxima(nivel.Value)
	humanoid.MaxHealth = maximo
	if curar or humanoid.Health <= 0 then
		humanoid.Health = maximo
	else
		humanoid.Health = math.min(humanoid.Health, maximo)
	end
end

local function cargar(player: Player, stats: Folder, perfil: Folder)
	local ok, datos = pcall(function()
		return store:GetAsync(clave(player))
	end)
	if ok and type(datos) == "table" then
		-- Compatibilidad con el formato plano anterior (sin sub-tabla leaderstats).
		local guardadosStats = if type(datos.leaderstats) == "table" then datos.leaderstats else datos
		local guardadosPerfil = if type(datos.perfil) == "table" then datos.perfil else {}

		for nombre, _ in pairs(VALORES_POR_DEFECTO) do
			local obj = stats:FindFirstChild(nombre)
			if obj and type(guardadosStats[nombre]) == "number" then
				obj.Value = guardadosStats[nombre]
			end
		end
		for nombre, _ in pairs(PERFIL_POR_DEFECTO) do
			local obj = perfil:FindFirstChild(nombre)
			if obj and type(guardadosPerfil[nombre]) == "number" then
				obj.Value = guardadosPerfil[nombre]
			end
		end
	elseif not ok then
		warn("[EstadisticasJugador] no se pudo cargar " .. player.Name .. ": " .. tostring(datos))
	end

	local mm = perfil:FindFirstChild("MisionMercader") :: IntValue?
	local mc = perfil:FindFirstChild("MisionCazador") :: IntValue?
	if mm then mm.Value = math.clamp(mm.Value, 5, 50) end
	if mc then mc.Value = math.clamp(mc.Value, 5, 50) end

	-- Marca para que otros sistemas (Rebirth) sepan que la carga ya termino.
	player:SetAttribute("DatosCargados", true)
end

local function recogerValores(contenedor: Instance, valores: { [string]: number }, destino: { [string]: number })
	for nombre, defecto in pairs(valores) do
		local obj = contenedor:FindFirstChild(nombre)
		destino[nombre] = if obj and obj:IsA("IntValue") then obj.Value else defecto
	end
end

local function guardar(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not stats and not perfil then
		return
	end
	local datos: any = { leaderstats = {}, perfil = {} }
	if stats then
		recogerValores(stats, VALORES_POR_DEFECTO, datos.leaderstats)
	end
	if perfil then
		recogerValores(perfil, PERFIL_POR_DEFECTO, datos.perfil)
	end
	local ok, err = pcall(function()
		store:SetAsync(clave(player), datos)
	end)
	if not ok then
		warn("[EstadisticasJugador] no se pudo guardar " .. player.Name .. ": " .. tostring(err))
	end
end

-- Subir el XP dispara XP.Changed otra vez; sin esta proteccion el bucle anidado
-- regalaba niveles y Fuerza de mas en las subidas multiples.
local procesandoXP: { [Player]: boolean } = {}

local function subirNiveles(player: Player, stats: Folder)
	if procesandoXP[player] then
		return
	end
	procesandoXP[player] = true

	local nivel = stats.Nivel :: IntValue
	local xp = stats.XP :: IntValue
	local fuerza = stats.Fuerza :: IntValue

	local subio = false
	while xp.Value >= nivel.Value * 100 do
		xp.Value -= nivel.Value * 100
		nivel.Value += 1
		fuerza.Value += 5
		subio = true
	end

	procesandoXP[player] = nil

	if subio then
		aplicarVida(player, true)
		SubirNivel:FireClient(player, nivel.Value)
	end
end

local function crearEstadisticas(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	local creados: { [string]: IntValue } = {}
	for nombre, defecto in pairs(VALORES_POR_DEFECTO) do
		local valor = Instance.new("IntValue")
		valor.Name = nombre
		valor.Value = defecto
		valor.Parent = stats
		creados[nombre] = valor
	end

	local perfil = Instance.new("Folder")
	perfil.Name = "Perfil"
	for nombre, defecto in pairs(PERFIL_POR_DEFECTO) do
		local valor = Instance.new("IntValue")
		valor.Name = nombre
		valor.Value = defecto
		valor.Parent = perfil
	end

	stats.Parent = player
	perfil.Parent = player
	cargar(player, stats, perfil)

	local nivel = creados.Nivel
	local xp = creados.XP

	xp.Changed:Connect(function()
		subirNiveles(player, stats)
	end)
	nivel.Changed:Connect(function()
		aplicarVida(player, true)
	end)
end

local function alEntrar(player: Player)
	crearEstadisticas(player)
	aplicarVida(player, true)
end

local function alAparecer(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	aplicarVida(player, true)
	humanoid.Died:Connect(function()
		-- al reaparecer se vuelve a curar al maximo
		task.delay(3.5, function()
			if player.Character then
				aplicarVida(player, true)
			end
		end)
	end)
end

Players.PlayerAdded:Connect(function(player)
	alEntrar(player)
	player.CharacterAdded:Connect(function(character)
		alAparecer(player, character)
	end)
	if player.Character then
		alAparecer(player, player.Character)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	procesandoXP[player] = nil
	guardar(player)
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		guardar(player)
	end
	task.wait(1)
end)

-- Guardado automatico: si el servidor se cae, se pierde como maximo lo de los ultimos 3 minutos.
task.spawn(function()
	while true do
		task.wait(180)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(guardar, player)
		end
	end
end)
