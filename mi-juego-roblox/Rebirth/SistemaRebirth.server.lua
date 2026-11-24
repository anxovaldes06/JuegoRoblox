--!strict
-- Sistema de Rebirth (servidor).
--
-- - Valida el coste en el servidor (nunca confia en el cliente).
-- - Reinicia el progreso de combate/economia y suma +1 a leaderstats.Rebirths.
-- - Aplica un multiplicador de Oro y XP (atributos en el jugador).
-- - Guarda el contador en su PROPIO DataStore. No toca el guardado de
--   EstadisticasJugador (Nivel, Oro, Fuerza, XP y Perfil siguen igual).
--
-- Si el DataStore no esta disponible (por ejemplo en Studio sin acceso a API),
-- el sistema funciona en memoria y NO guarda, para no sobrescribir datos reales.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SolicitarRebirth = Remotes:WaitForChild("SolicitarRebirth") :: RemoteEvent
local PedirEstadoRebirth = Remotes:WaitForChild("PedirEstadoRebirth") :: RemoteEvent
local EstadoRebirth = Remotes:WaitForChild("EstadoRebirth") :: RemoteEvent
local RebirthCompletado = Remotes:WaitForChild("RebirthCompletado") :: RemoteEvent
local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent

--------------------------------------------------------------------------------
-- Configuracion
--------------------------------------------------------------------------------

local COSTE_BASE = 1000        -- Coste del primer Rebirth.
local FACTOR_COSTE = 1.6       -- Cada Rebirth multiplica el coste por 1.6.
local MULT_POR_REBIRTH = 0.25  -- +25% de Oro y XP por cada Rebirth.
local MULT_MAXIMO = 25         -- Tope del multiplicador (x25).
local ENFRIAMIENTO = 4         -- Segundos entre solicitudes del mismo jugador.
local ESPERA_DATOS = 30        -- Maximo a esperar la carga de EstadisticasJugador.

local store = DataStoreService:GetDataStore("RebirthsJugador_v1")

type Estado = {
	rebirths: number,
	cargado: boolean,
	guardando: boolean,
	ultimo: number,
	ultimoEstado: number,
	oroAnterior: number,
	vidaXP: number,
}

local estados: { [Player]: Estado } = {}
local bonusActivo: { [Player]: boolean } = {}
local revisionPendiente: { [Player]: boolean } = {}

local function estadoDe(player: Player): Estado
	local e = estados[player]
	if e then
		return e
	end
	e = {
		rebirths = 0,
		cargado = false,
		guardando = false,
		ultimo = -math.huge,
		ultimoEstado = -math.huge,
		oroAnterior = 0,
		vidaXP = 0,
	}
	estados[player] = e
	return e
end

local function clave(player: Player): string
	return "jugador_" .. player.UserId
end

local function stat(player: Player, nombre: string): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		return v
	end
	return nil
end

local function valorStat(player: Player, nombre: string): number
	local v = stat(player, nombre)
	return if v then v.Value else 0
end

local function coste(rebirths: number): number
	return math.floor(COSTE_BASE * FACTOR_COSTE ^ rebirths)
end

local function multiplicador(rebirths: number): number
	return math.min(MULT_MAXIMO, 1 + MULT_POR_REBIRTH * rebirths)
end

-- XP "de por vida": sumar los umbrales ya superados mas el XP actual. Asi el
-- multiplicador se calcula bien aunque EstadisticasJugador reinicie el XP al
-- subir de nivel.
local function vidaTotal(nivel: number, xp: number): number
	local n = math.max(1, math.floor(nivel))
	return 100 * (n - 1) * n // 2 + xp
end

local function publicarAtributos(player: Player, rebirths: number)
	player:SetAttribute("Rebirths", rebirths)
	player:SetAttribute("CosteRebirth", coste(rebirths))
	player:SetAttribute("MultiplicadorRebirth", multiplicador(rebirths))
end

local function enviarEstado(player: Player)
	local rebirths = valorStat(player, "Rebirths")
	EstadoRebirth:FireClient(player, {
		rebirths = rebirths,
		coste = coste(rebirths),
		multiplicador = multiplicador(rebirths),
		oro = valorStat(player, "Oro"),
	})
end

--------------------------------------------------------------------------------
-- leaderstats.Rebirths
--------------------------------------------------------------------------------

local function asegurarRebirths(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = player:WaitForChild("leaderstats", ESPERA_DATOS) :: Folder?
	end
	if not stats then
		return nil
	end

	local existente = stats:FindFirstChild("Rebirths")
	if existente then
		if existente:IsA("IntValue") then
			return existente
		end
		warn("[Rebirth] leaderstats.Rebirths existe pero no es un IntValue; no se modifica.")
		return nil
	end

	local valor = Instance.new("IntValue")
	valor.Name = "Rebirths"
	valor.Value = 0
	valor.Parent = stats
	return valor
end

--------------------------------------------------------------------------------
-- DataStore
--------------------------------------------------------------------------------

local function cargar(player: Player): boolean
	local e = estadoDe(player)
	local ok, datos = pcall(function()
		return store:GetAsync(clave(player))
	end)

	if not ok then
		e.cargado = false
		-- No se toca e.rebirths: si ya habia un contador en memoria (por ejemplo
		-- tras renacer en una sesion sin DataStore), debe conservarse.
		warn(
			"[Rebirth] No se pudieron cargar los Rebirths de "
				.. player.Name
				.. ": "
				.. tostring(datos)
				.. " | Se jugara en memoria y NO se guardara para no sobrescribir datos reales."
		)
	else
		local n = 0
		if type(datos) == "number" then
			n = datos
		elseif type(datos) == "table" then
			local guardado = datos.rebirths
			if type(guardado) == "number" then
				n = guardado
			end
		end
		e.rebirths = math.max(0, math.floor(n))
		e.cargado = true
		print(string.format("[Rebirth] Cargados %d Rebirths para %s", e.rebirths, player.Name))
	end

	local valor = asegurarRebirths(player)
	if valor and ok then
		valor.Value = e.rebirths
	end
	publicarAtributos(player, e.rebirths)
	return e.cargado
end

local function guardar(player: Player)
	local e = estados[player]
	if not e then
		return
	end
	if not e.cargado then
		-- Sin carga fiable no se escribe: podriamos borrar un contador real.
		warn("[Rebirth] " .. player.Name .. " no tiene datos cargados; no se guarda.")
		return
	end
	if e.guardando then
		return
	end

	local valor = stat(player, "Rebirths")
	if valor then
		e.rebirths = valor.Value
	end

	e.guardando = true
	local ok, err = pcall(function()
		store:SetAsync(clave(player), {
			rebirths = e.rebirths,
			actualizado = os.time(),
		})
	end)
	e.guardando = false

	if ok then
		print(string.format("[Rebirth] Guardados %d Rebirths de %s", e.rebirths, player.Name))
	else
		warn("[Rebirth] No se pudieron guardar los Rebirths de " .. player.Name .. ": " .. tostring(err))
	end
end

--------------------------------------------------------------------------------
-- Multiplicador de Oro y XP
--------------------------------------------------------------------------------

local function conectarBonusOro(player: Player)
	local vOro = stat(player, "Oro")
	if not vOro then
		return
	end

	local e = estadoDe(player)
	e.oroAnterior = vOro.Value

	vOro.Changed:Connect(function()
		local actual = vOro.Value
		local previo = e.oroAnterior
		e.oroAnterior = actual

		if bonusActivo[player] or actual <= previo then
			return
		end

		local mult = player:GetAttribute("MultiplicadorRebirth") or 1
		if mult <= 1 then
			return
		end

		local extra = math.floor((actual - previo) * (mult - 1) + 1e-6)
		if extra <= 0 then
			return
		end

		bonusActivo[player] = true
		vOro.Value = actual + extra
		e.oroAnterior = vOro.Value
		bonusActivo[player] = nil
	end)
end

local function conectarBonusXP(player: Player)
	local vXP = stat(player, "XP")
	local vNivel = stat(player, "Nivel")
	if not vXP or not vNivel then
		return
	end

	local e = estadoDe(player)
	e.vidaXP = vidaTotal(vNivel.Value, vXP.Value)

	local function revisar()
		local vida = vidaTotal(vNivel.Value, vXP.Value)
		local previa = e.vidaXP
		e.vidaXP = vida

		if bonusActivo[player] or vida <= previa then
			return
		end

		local mult = player:GetAttribute("MultiplicadorRebirth") or 1
		if mult <= 1 then
			return
		end

		local extra = math.floor((vida - previa) * (mult - 1) + 1e-6)
		if extra <= 0 then
			return
		end

		bonusActivo[player] = true
		vXP.Value += extra
		e.vidaXP = vidaTotal(vNivel.Value, vXP.Value)
		bonusActivo[player] = nil
	end

	-- Se aplaza: al subir de nivel, EstadisticasJugador baja el XP y sube el
	-- Nivel por separado. Comprobar en diferido evita bonificar esos pasos
	-- intermedios como si fueran XP ganado.
	local function programar()
		if revisionPendiente[player] then
			return
		end
		revisionPendiente[player] = true
		task.defer(function()
			revisionPendiente[player] = nil
			if player.Parent then
				revisar()
			end
		end)
	end

	vXP.Changed:Connect(programar)
	vNivel.Changed:Connect(programar)
end

--------------------------------------------------------------------------------
-- Rebirth
--------------------------------------------------------------------------------

local function reiniciarProgreso(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local nivel = stats:FindFirstChild("Nivel")
		if nivel and nivel:IsA("IntValue") then
			nivel.Value = 1
		end
		local xp = stats:FindFirstChild("XP")
		if xp and xp:IsA("IntValue") then
			xp.Value = 0
		end
		local fuerza = stats:FindFirstChild("Fuerza")
		if fuerza and fuerza:IsA("IntValue") then
			fuerza.Value = 10
		end
	end

	-- Misiones (MisionMercader / MisionCazador) y PaseReclamado se conservan
	-- a proposito: no forman parte del progreso de combate.
	local perfil = player:FindFirstChild("Perfil")
	if perfil then
		local reinicio: { [string]: number } = {
			Estamina = 1,
			Defensa = 1,
			Afilado = 1,
			Savia = 0,
			Cuarzo = 0,
			Tela = 0,
		}
		for nombre, valor in pairs(reinicio) do
			local v = perfil:FindFirstChild(nombre)
			if v and v:IsA("IntValue") then
				v.Value = valor
			end
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function hacerRebirth(player: Player)
	local e = estadoDe(player)
	local ahora = os.clock()
	if ahora - e.ultimo < ENFRIAMIENTO then
		return
	end
	e.ultimo = ahora

	local vRebirths = stat(player, "Rebirths")
	local vOro = stat(player, "Oro")
	if not vRebirths or not vOro then
		Aviso:FireClient(player, "Tus estadisticas aun se estan cargando. Intentalo de nuevo en un momento.")
		return
	end

	-- Reintento de carga si el primer intento fallo (fallo temporal de red).
	if not e.cargado then
		cargar(player)
	end

	local actuales = vRebirths.Value
	local precio = coste(actuales)
	if vOro.Value < precio then
		Aviso:FireClient(player, string.format("Necesitas %d Oro para renacer (tienes %d).", precio, vOro.Value))
		enviarEstado(player)
		return
	end

	-- 1) Cobrar. 2) Reiniciar. 3) Sumar el Rebirth (el orden importa porque
	-- el XP/Nivel reiniciados no deben bonificar Oro por error).
	vOro.Value -= precio
	reiniciarProgreso(player)
	vRebirths.Value = actuales + 1

	local nuevos = vRebirths.Value
	local mult = multiplicador(nuevos)
	local precioSiguiente = coste(nuevos)
	publicarAtributos(player, nuevos)

	Aviso:FireClient(
		player,
		string.format("¡Rebirth %d! Multiplicador x%.2f · Proximo coste %d Oro", nuevos, mult, precioSiguiente)
	)
	RebirthCompletado:FireClient(player, {
		rebirths = nuevos,
		coste = precioSiguiente,
		multiplicador = mult,
		oro = vOro.Value,
	})
	enviarEstado(player)

	print(string.format("[Rebirth] %s renacio: total %d, multiplicador x%.2f", player.Name, nuevos, mult))
	task.spawn(guardar, player)
end

--------------------------------------------------------------------------------
-- Ciclo de vida
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	estadoDe(player)

	local valor = asegurarRebirths(player)
	if not valor then
		warn("[Rebirth] No se pudo crear leaderstats.Rebirths para " .. player.Name)
		return
	end

	cargar(player)

	-- Espera a que EstadisticasJugador aplique los valores del DataStore antes
	-- de tomar la referencia de Oro/XP (si no, el Oro cargado se multiplicaria).
	local inicio = os.clock()
	while player.Parent and player:GetAttribute("DatosCargados") ~= true and os.clock() - inicio < ESPERA_DATOS do
		task.wait(0.25)
	end
	if not player.Parent then
		return
	end

	conectarBonusOro(player)
	conectarBonusXP(player)

	valor.Changed:Connect(function()
		local e = estadoDe(player)
		e.rebirths = valor.Value
		publicarAtributos(player, valor.Value)
		enviarEstado(player)
	end)

	task.delay(2, function()
		if player.Parent then
			enviarEstado(player)
		end
	end)
end

SolicitarRebirth.OnServerEvent:Connect(hacerRebirth)

PedirEstadoRebirth.OnServerEvent:Connect(function(player: Player)
	local e = estadoDe(player)
	local ahora = os.clock()
	if ahora - e.ultimoEstado < 1 then
		return
	end
	e.ultimoEstado = ahora
	enviarEstado(player)
end)

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	guardar(player)
	estados[player] = nil
	bonusActivo[player] = nil
	revisionPendiente[player] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		guardar(player)
	end
	task.wait(1)
end)
