--!strict
-- SistemaInventario: autoridad del inventario de cada jugador.
--   * 30 ranuras de mochila ("M1".."M30") y los huecos 3, 4 y 5 de la barra rapida ("H3".."H5").
--   * Los huecos 1 (Espada) y 2 (Escudo) son fijos: no forman parte del inventario, no se mueven
--     ni se eliminan.
--   * Cada objeto (Tool de la Backpack o del personaje, identificada por su nombre) ocupa una
--     ranura. La distribucion se guarda en el DataStore InventarioJugador_v1 y se publica como
--     atributos de Player.InventarioDatos (M1..M30, H3..H5 = nombre del objeto o "").
--   * Solo se puede tener en la mano un objeto que este en un hueco 3-5: si se equipa uno que esta
--     en la mochila (o se mueve a la mochila mientras esta en la mano) vuelve a la Backpack.
-- Remotes (cliente -> servidor):
--   MoverObjetoInventario(origen: string, destino: string)  mueve o intercambia dos ranuras.
--   EliminarObjetoInventario(ranura: string)                destruye el objeto para siempre.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RANURAS_MOCHILA = 30
local HUECOS_BARRA = { 3, 4, 5 }
local FIJOS: { [string]: boolean } = { Espada = true, Escudo = true }
-- Al eliminar estos objetos se pone a 0 el IntValue del Perfil que los vuelve a entregar al aparecer.
local PERSISTENCIA_AL_ELIMINAR: { [string]: string } = { PipaDeFumar = "TienePipa" }
local CARPETA_DATOS = "InventarioDatos"
local ESPERA_AUSENCIA = 3 -- s sin la Tool (con el personaje vivo) antes de liberar su ranura
local EDAD_MINIMA_PERSONAJE = 6 -- s desde que aparece: durante la reaparicion las Tools se recrean
local INTERVALO_GUARDADO = 90
local ENFRIAMIENTO_ACCION = 0.05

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

local MoverObjetoInventario = asegurarRemote("MoverObjetoInventario")
local EliminarObjetoInventario = asegurarRemote("EliminarObjetoInventario")
local Aviso = asegurarRemote("Aviso")

local almacen: DataStore? = nil
do
	local ok, resultado = pcall(function()
		return DataStoreService:GetDataStore("InventarioJugador_v1")
	end)
	if ok then
		almacen = resultado
	end
end
local avisoDataStore = false

type Estado = {
	ranuras: { [string]: string },
	carpeta: Folder,
	cargado: boolean,
	puedeGuardar: boolean,
	sucio: boolean,
	ultimaAccion: number,
	ausentes: { [string]: number },
	aparecio: number,
	revisionProgramada: boolean,
}

local estados: { [Player]: Estado } = {}

local IDS_VALIDOS: { [string]: boolean } = {}
local ORDEN_IDS: { string } = {}
for _, h in ipairs(HUECOS_BARRA) do
	IDS_VALIDOS["H" .. h] = true
	table.insert(ORDEN_IDS, "H" .. h)
end
for i = 1, RANURAS_MOCHILA do
	IDS_VALIDOS["M" .. i] = true
	table.insert(ORDEN_IDS, "M" .. i)
end

local function esHueco(id: string): boolean
	return string.sub(id, 1, 1) == "H"
end

local function nombreVisible(nombre: string): string
	local nombres: { [string]: string } = { PipaDeFumar = "Pipa de Fumar" }
	return nombres[nombre] or nombre
end

--------------------------------------------------------------------------------
-- Tools del jugador
--------------------------------------------------------------------------------

local function toolsPresentes(player: Player): { [string]: Tool }
	local presentes: { [string]: Tool } = {}
	for _, contenedor in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
		if contenedor then
			for _, t in ipairs(contenedor:GetChildren()) do
				if t:IsA("Tool") and not FIJOS[t.Name] then
					presentes[t.Name] = t
				end
			end
		end
	end
	return presentes
end

local function ranuraDe(e: Estado, nombre: string): string?
	for id, item in pairs(e.ranuras) do
		if item == nombre then
			return id
		end
	end
	return nil
end

local function primeraLibre(e: Estado, prefijo: string): string?
	for _, id in ipairs(ORDEN_IDS) do
		if string.sub(id, 1, 1) == prefijo and not e.ranuras[id] then
			return id
		end
	end
	return nil
end

local function publicar(e: Estado)
	for _, id in ipairs(ORDEN_IDS) do
		local valor = e.ranuras[id] or ""
		if e.carpeta:GetAttribute(id) ~= valor then
			e.carpeta:SetAttribute(id, valor)
		end
	end
end

-- Un objeto que no esta en un hueco 3-5 no se puede tener en la mano: vuelve a la Backpack.
local function devolverALaMochila(player: Player, tool: Tool, avisar: boolean)
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila or tool.Parent == mochila then
		return
	end
	task.defer(function()
		if tool.Parent and tool.Parent == player.Character then
			tool.Parent = mochila
			if avisar then
				Aviso:FireClient(player, string.format("%s esta en la mochila: ponlo en un hueco 3-5 para usarlo", nombreVisible(tool.Name)))
			end
		end
	end)
end

local function aplicarReglaMano(player: Player, e: Estado, avisar: boolean)
	local character = player.Character
	if not character then
		return
	end
	for _, t in ipairs(character:GetChildren()) do
		if t:IsA("Tool") and not FIJOS[t.Name] then
			local id = ranuraDe(e, t.Name)
			if not id or not esHueco(id) then
				devolverALaMochila(player, t, avisar)
			end
		end
	end
end

local reconciliar: (player: Player) -> ()

local function personajeEstable(player: Player, e: Estado): boolean
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0 and os.clock() - e.aparecio >= EDAD_MINIMA_PERSONAJE
end

-- Coloca los objetos nuevos y libera las ranuras de los que desaparecen (consumidos o destruidos).
reconciliar = function(player: Player)
	local e = estados[player]
	if not e or not e.cargado then
		return
	end
	local presentes = toolsPresentes(player)
	local cambios = false

	for nombre, tool in pairs(presentes) do
		e.ausentes[nombre] = nil
		if not ranuraDe(e, nombre) then
			local preferido = tool:GetAttribute("Ranura")
			local destino: string? = nil
			if type(preferido) == "number" and IDS_VALIDOS["H" .. preferido] and not e.ranuras["H" .. preferido] then
				destino = "H" .. preferido
			end
			destino = destino or primeraLibre(e, "M") or primeraLibre(e, "H")
			if destino then
				e.ranuras[destino] = nombre
				cambios = true
			else
				Aviso:FireClient(player, "Mochila llena: libera una ranura para guardar " .. nombreVisible(nombre))
			end
		end
	end

	local ahora = os.clock()
	for id, nombre in pairs(e.ranuras) do
		if not presentes[nombre] then
			if not personajeEstable(player, e) then
				-- Reapareciendo: las Tools se estan recreando. Se vuelve a mirar cuando sea estable.
				e.ausentes[nombre] = nil
				if not e.revisionProgramada then
					e.revisionProgramada = true
					task.delay(EDAD_MINIMA_PERSONAJE + 0.5, function()
						e.revisionProgramada = false
						reconciliar(player)
					end)
				end
			elseif not e.ausentes[nombre] then
				e.ausentes[nombre] = ahora
				task.delay(ESPERA_AUSENCIA + 0.1, reconciliar, player)
			elseif ahora - e.ausentes[nombre] >= ESPERA_AUSENCIA then
				e.ranuras[id] = nil
				e.ausentes[nombre] = nil
				cambios = true
			end
		end
	end

	if cambios then
		e.sucio = true
		publicar(e)
	end
	aplicarReglaMano(player, e, false)
end

local pendientes: { [Player]: boolean } = {}
local function programarReconciliar(player: Player)
	if pendientes[player] then
		return
	end
	pendientes[player] = true
	task.defer(function()
		pendientes[player] = nil
		if player.Parent then
			reconciliar(player)
		end
	end)
end

--------------------------------------------------------------------------------
-- DataStore
--------------------------------------------------------------------------------

local function clave(player: Player): string
	return "jugador_" .. tostring(player.UserId)
end

local function cargar(player: Player): ({ [string]: string }, boolean)
	local ranuras: { [string]: string } = {}
	local ds = almacen
	if not ds then
		return ranuras, false
	end
	local ok, datos = pcall(function()
		return ds:GetAsync(clave(player))
	end)
	if not ok then
		if not avisoDataStore then
			avisoDataStore = true
			warn("[SistemaInventario] DataStore no disponible (se usa un inventario temporal): " .. tostring(datos))
		end
		return ranuras, false
	end
	if type(datos) == "table" and type(datos.r) == "table" then
		local usados: { [string]: boolean } = {}
		for id, nombre in pairs(datos.r) do
			if type(id) == "string" and IDS_VALIDOS[id] and type(nombre) == "string" and not FIJOS[nombre] and not usados[nombre] then
				ranuras[id] = nombre
				usados[nombre] = true
			end
		end
	end
	return ranuras, true
end

local function guardar(player: Player, e: Estado)
	local ds = almacen
	if not ds or not e.cargado or not e.puedeGuardar or not e.sucio then
		return
	end
	local copia: { [string]: string } = {}
	for id, nombre in pairs(e.ranuras) do
		copia[id] = nombre
	end
	local ok, err = pcall(function()
		ds:UpdateAsync(clave(player), function()
			return { v = 1, r = copia }
		end)
	end)
	if ok then
		e.sucio = false
	elseif not avisoDataStore then
		avisoDataStore = true
		warn("[SistemaInventario] No se pudo guardar el inventario: " .. tostring(err))
	end
end

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

local function accionPermitida(e: Estado): boolean
	local ahora = os.clock()
	if ahora - e.ultimaAccion < ENFRIAMIENTO_ACCION then
		return false
	end
	e.ultimaAccion = ahora
	return true
end

local function esFijo(id: any): boolean
	return id == "H1" or id == "H2"
end

MoverObjetoInventario.OnServerEvent:Connect(function(player: Player, origen: any, destino: any)
	local e = estados[player]
	if not e or not e.cargado or type(origen) ~= "string" or type(destino) ~= "string" then
		return
	end
	if esFijo(origen) or esFijo(destino) then
		Aviso:FireClient(player, "La Espada y el Escudo son fijos en los huecos 1 y 2")
		return
	end
	if origen == destino or not IDS_VALIDOS[origen] or not IDS_VALIDOS[destino] or not accionPermitida(e) then
		return
	end
	local item = e.ranuras[origen]
	if not item then
		return
	end
	e.ranuras[origen] = e.ranuras[destino]
	e.ranuras[destino] = item
	e.sucio = true
	publicar(e)
	aplicarReglaMano(player, e, false)
end)

EliminarObjetoInventario.OnServerEvent:Connect(function(player: Player, ranura: any)
	local e = estados[player]
	if not e or not e.cargado or type(ranura) ~= "string" then
		return
	end
	if esFijo(ranura) then
		Aviso:FireClient(player, "La Espada y el Escudo no se pueden eliminar")
		return
	end
	if not IDS_VALIDOS[ranura] or not accionPermitida(e) then
		return
	end
	local item = e.ranuras[ranura]
	if not item or FIJOS[item] then
		return
	end
	-- Primero el dato persistente, para que ningun sistema vuelva a entregarlo al detectar que falta
	local campo = PERSISTENCIA_AL_ELIMINAR[item]
	local perfil = player:FindFirstChild("Perfil")
	local valor = campo and perfil and perfil:FindFirstChild(campo)
	if valor and valor:IsA("IntValue") then
		valor.Value = 0
	end
	for _, contenedor in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if contenedor then
			for _, t in ipairs(contenedor:GetChildren()) do
				if t:IsA("Tool") and t.Name == item then
					t:Destroy()
				end
			end
		end
	end
	e.ranuras[ranura] = nil
	e.ausentes[item] = nil
	e.sucio = true
	publicar(e)
	Aviso:FireClient(player, nombreVisible(item) .. " eliminado")
end)

--------------------------------------------------------------------------------
-- Ciclo de vida
--------------------------------------------------------------------------------

local function vigilarContenedor(player: Player, contenedor: Instance)
	contenedor.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Tool") then
			programarReconciliar(player)
			local e = estados[player]
			if e and e.cargado and contenedor == player.Character and not FIJOS[hijo.Name] then
				local id = ranuraDe(e, hijo.Name)
				if id and not esHueco(id) then
					devolverALaMochila(player, hijo, true)
				end
			end
		end
	end)
	contenedor.ChildRemoved:Connect(function(hijo)
		if hijo:IsA("Tool") then
			programarReconciliar(player)
		end
	end)
end

local function alEntrar(player: Player)
	if estados[player] then
		return
	end
	local carpeta = Instance.new("Folder")
	carpeta.Name = CARPETA_DATOS
	local e: Estado = {
		ranuras = {},
		carpeta = carpeta,
		cargado = false,
		puedeGuardar = false,
		sucio = false,
		ultimaAccion = 0,
		ausentes = {},
		aparecio = os.clock(),
		revisionProgramada = false,
	}
	estados[player] = e
	publicar(e)
	carpeta.Parent = player

	player.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Backpack") then
			vigilarContenedor(player, hijo)
			programarReconciliar(player)
		end
	end)
	local mochila = player:FindFirstChildOfClass("Backpack")
	if mochila then
		vigilarContenedor(player, mochila)
	end
	local function alAparecer(character: Model)
		e.aparecio = os.clock()
		vigilarContenedor(player, character)
		programarReconciliar(player)
	end
	player.CharacterAdded:Connect(alAparecer)
	if player.Character then
		alAparecer(player.Character)
	end

	local ranurasCargadas, okCarga = cargar(player)
	if not player.Parent then
		return
	end
	e.ranuras = ranurasCargadas
	e.puedeGuardar = okCarga
	e.cargado = true
	publicar(e)
	reconciliar(player)
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

Players.PlayerRemoving:Connect(function(player)
	local e = estados[player]
	if e then
		guardar(player, e)
	end
	estados[player] = nil
	pendientes[player] = nil
end)

game:BindToClose(function()
	for player, e in pairs(estados) do
		guardar(player, e)
	end
end)

task.spawn(function()
	while true do
		task.wait(INTERVALO_GUARDADO)
		for player, e in pairs(estados) do
			if e.sucio then
				task.spawn(guardar, player, e)
			end
		end
	end
end)
