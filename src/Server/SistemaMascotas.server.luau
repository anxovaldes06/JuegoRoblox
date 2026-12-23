--!strict
-- SistemaMascotas (ServerScriptService, 2026-12-04): invocadores de MASCOTA (estilo Terraria).
-- (La MONTURA, el caballo de la tecla V, es SistemaMontura: no tiene nada que ver con esto.)
--
--   * Plantillas: una Tool por definicion de ReplicatedStorage.Mascotas (sin Handle, no se lleva en la mano)
--     con los atributos TipoObjeto = "Mascota" y Mascota = <criatura>, y su icono 3D (VisualMascota) para la
--     mochila. Son objetos UNICOS (ObjetosUnicos): marca del Perfil TieneZanahoriaCarmesi.
--   * Compra: ServerStorage.EventosMascotas.ComprarMascota (BindableFunction) -> (ok, mensaje). La usa el
--     menu del establo (SistemaMontura, Caballero Jinete), que ya ha comprobado la distancia. Aqui se valida
--     todo lo demas con cerrojo y enfriamiento: datos cargados, que no lo tenga ya, Oro y materiales. El cobro
--     y la entrega son atomicos (si la entrega falla se devuelve todo).
--   * SistemaInventario coloca el invocador en la ranura MASCOTA (AM1) si esta libre y publica MascotaActiva;
--     los clientes (MascotasJugadores) dibujan la mascota siguiendo a su dueno.
--   * Reentrega al reaparecer (solo si Roblox recrea la Backpack), igual que la armadura de hierro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

local ENFRIAMIENTO_COMPRA = 0.5
-- (2026-12-05) El establo solo vende con la mision del Jinete y el Mago completada (Perfil.MisionJineteMago = 4).
-- El botin (EntregarMascotaBotin) no depende de la mision.
local CAMPO_MISION = "MisionJineteMago"
local MISION_COMPLETADA = 4

--------------------------------------------------------------------------------
-- Plantillas
--------------------------------------------------------------------------------

local PLANTILLAS: { [string]: Tool } = {}
for _, nombre in ipairs(Mascotas.ORDEN) do
	local def = Mascotas.DEFINICIONES[nombre]
	local tool = Instance.new("Tool")
	tool.Name = def.nombre
	tool.ToolTip = def.visible
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool:SetAttribute("TipoObjeto", Mascotas.TIPO)
	tool:SetAttribute(Mascotas.ATRIBUTO_MASCOTA, def.criatura)
	local visual = Mascotas.construirIcono(def.nombre)
	visual.Parent = tool
	PLANTILLAS[nombre] = tool
	ObjetosUnicos.registrarPlantilla(tool) -- (2026-12-06) para el almacen de Paco
end

--------------------------------------------------------------------------------
-- Compra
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

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

local function comprar(player: Player, nombre: string): (boolean, string)
	local def = Mascotas.definicion(nombre)
	local plantilla = PLANTILLAS[nombre]
	if not def or not plantilla then
		return false, "Esa mascota no existe"
	end
	if def.soloBotin then
		return false, string.format("%s no se vende: %s", def.visible, def.origen or "es un botín")
	end
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < ENFRIAMIENTO_COMPRA then
		return false, "Espera un momento"
	end
	comprando[player] = true
	ultimaCompra[player] = ahora
	local ok, exito, mensaje = pcall(function(): (boolean, string)
		if player:GetAttribute("DatosCargados") ~= true then
			return false, "Tus datos aún se están cargando"
		end
		local mision = valorPerfil(player, CAMPO_MISION)
		if not mision or mision.Value ~= MISION_COMPLETADA then
			return false, "El establo del Caballero Jinete sigue cerrado: completa su misión primero"
		end
		if ObjetosUnicos.sincronizar(player, nombre) then
			return false, string.format("Ya tienes %s", def.visible)
		end
		local oro = oroDe(player)
		local marca = ObjetosUnicos.marcaDe(player, nombre)
		if not oro or not marca then
			return false, "Tus datos aún se están cargando"
		end
		if oro.Value < def.oro then
			return false, string.format("Te faltan %d de Oro", def.oro - oro.Value)
		end
		local cobros: { { valor: IntValue, cantidad: number } } = {}
		for material, cantidad in pairs(def.materiales) do
			local v = valorPerfil(player, material)
			local tiene = if v then v.Value else 0
			if not v or tiene < cantidad then
				return false, string.format("Te faltan %d de %s", cantidad - tiene, Mascotas.NOMBRES_MATERIALES[material] or material)
			end
			table.insert(cobros, { valor = v, cantidad = cantidad })
		end
		-- Cobro, marca y entrega en el mismo frame (sin yields)
		oro.Value -= def.oro
		for _, c in ipairs(cobros) do
			c.valor.Value -= c.cantidad
		end
		marca.Value = 1
		if not ObjetosUnicos.entregar(player, plantilla) then
			oro.Value += def.oro
			for _, c in ipairs(cobros) do
				c.valor.Value += c.cantidad
			end
			marca.Value = 0
			return false, "No se pudo entregar ahora mismo; vuelve a intentarlo"
		end
		return true, string.format("%s: ponlo en la ranura MASCOTA de tu mochila [B] y %s te acompañara", def.visible, def.nombreCriatura)
	end)
	comprando[player] = nil
	if not ok then
		warn("[SistemaMascotas] error en la compra: " .. tostring(exito))
		return false, "No se pudo completar la compra"
	end
	return exito, mensaje
end

-- API de servidor (ServerStorage.EventosMascotas), mismo patron que EventosForja
do
	local carpeta = ServerStorage:FindFirstChild("EventosMascotas")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosMascotas"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local existente = (carpeta :: Instance):FindFirstChild("ComprarMascota")
	local bindable: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		bindable = existente
	else
		bindable = Instance.new("BindableFunction")
		bindable.Name = "ComprarMascota"
		bindable.Parent = carpeta
	end
	bindable.OnInvoke = function(player: any, nombre: any): (boolean, string)
		if typeof(player) ~= "Instance" or not player:IsA("Player") or type(nombre) ~= "string" then
			return false, "Petición no válida"
		end
		return comprar(player, nombre)
	end

	-- (2026-12-05) Invocadores de BOTIN (Amatista Reluciente): EntregarMascotaBotin(player, nombre)
	-- -> (entregado, yaLoTenia). Marca + entrega atomicas; la usa BotinEnemigos al derrotar al Espiritu Amatista.
	local existenteBotin = (carpeta :: Instance):FindFirstChild("EntregarMascotaBotin")
	local botin: BindableFunction
	if existenteBotin and existenteBotin:IsA("BindableFunction") then
		botin = existenteBotin
	else
		botin = Instance.new("BindableFunction")
		botin.Name = "EntregarMascotaBotin"
		botin.Parent = carpeta
	end
	botin.OnInvoke = function(player: any, nombre: any): (boolean, boolean)
		if typeof(player) ~= "Instance" or not player:IsA("Player") or type(nombre) ~= "string" then
			return false, false
		end
		local plantilla = PLANTILLAS[nombre]
		if not plantilla or player:GetAttribute("DatosCargados") ~= true then
			return false, false
		end
		if ObjetosUnicos.sincronizar(player, nombre) then
			return false, true
		end
		local marca = ObjetosUnicos.marcaDe(player, nombre)
		if not marca then
			return false, false
		end
		marca.Value = 1
		if not ObjetosUnicos.entregar(player, plantilla) then
			marca.Value = 0
			return false, false
		end
		return true, false
	end
end

--------------------------------------------------------------------------------
-- Reentrega al reaparecer (solo cuando Roblox recrea la Backpack: no "regala" invocadores perdidos)
--------------------------------------------------------------------------------

local function reponer(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	for nombre, plantilla in pairs(PLANTILLAS) do
		local marca = ObjetosUnicos.marcaDe(player, nombre)
		if marca and marca.Value >= 1 then
			ObjetosUnicos.entregar(player, plantilla)
		end
		ObjetosUnicos.quitarDuplicados(player, nombre)
	end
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
	comprando[player] = nil
	ultimaCompra[player] = nil
end)
