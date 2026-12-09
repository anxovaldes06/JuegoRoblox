--!strict
-- Recoleccion libre de Tela y Savia (con E), Tienda, Herreria y Pase de Batalla.
-- (Cuarzo, Carbon y Hierro solo se pican con el Pico: Mineria. La fundicion de Hierro + Carbon en el horno y
-- la forja de armadura de hierro en el yunque de la Herreria estan en SistemaForjaHierro.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Comercio = require(ReplicatedStorage:WaitForChild("Comercio"))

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
local AbrirHerreria = asegurarRemote("AbrirHerreria")
local CatalogoTienda = asegurarRemote("CatalogoTienda")
local CatalogoHerreria = asegurarRemote("CatalogoHerreria")
local Comprar = asegurarRemote("Comprar")
local MejorarHerreria = asegurarRemote("MejorarHerreria")
local PedirCatalogo = asegurarRemote("PedirCatalogo")
local PedirHerreria = asegurarRemote("PedirHerreria")
local PedirPase = asegurarRemote("PedirPase")
local ReclamarPase = asegurarRemote("ReclamarPase")
local EstadoPase = asegurarRemote("EstadoPase")
local Recolectar = asegurarRemote("Recolectar")
local UsarPocion = asegurarRemote("UsarPocion")

local COOLDOWN_RECURSO = 18
local ALCANCE_RECOLECCION = 14
local ALCANCE_HERRERO = 18

-- Recoleccion: Oro x0.7; la XP por recurso se mantiene (solo sube en contratos y pase).
-- (2026-12-09) Recolectar ya da el material (que se vende al Mercader): el Oro directo baja para que recolectar
-- no rinda mas que combatir (antes 11 / 14 Oro y la Tela se vendia a 35).
local RECOMPENSA_RECURSO: { [string]: { xp: number, oro: number } } = {
	Tela = { xp = 20, oro = 6 },
	Savia = { xp = 25, oro = 8 },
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
-- Herreria (Mejora de Espada y Escudo a cambio de Oro)
--------------------------------------------------------------------------------

-- (2026-12-09) Rebalanceo: las mejoras de la Herreria suben algo mas por nivel (la curva de Oro por baja es
-- ahora mas plana arriba) para que cada nivel cueste ~3-4 bajas de tu tramo. Antes 85 + 65 por nivel.
local function precioEspada(player: Player): number
	return 90 + (valor(player, "Afilado") - 1) * 75
end

local function precioEscudo(player: Player): number
	return 90 + (valor(player, "NivelEscudo") - 1) * 75
end

-- Mejora de la Maza con pinchos (solo si se tiene el botin del Trol) y refuerzo de cada ranura de armadura.
-- Los tres refuerzos de armadura suman +1 Defensa por nivel mientras haya una pieza puesta en su ranura
-- (SistemaInventario los incluye en DefensaArmadura).
local BONO_DANO_MEJORA = 4
local MEJORA_ARMADURA: { [string]: { campo: string, pieza: string } } = {
	Casco = { campo = "MejoraCasco", pieza = "Casco" },
	Coraza = { campo = "MejoraCoraza", pieza = "Coraza" },
	Pernera = { campo = "MejoraPerneras", pieza = "Perneras" },
}

local function precioMaza(player: Player): number
	return 140 + (math.max(1, valor(player, "NivelMaza")) - 1) * 100 -- antes 120 + 90
end

local function nivelMejoraArmadura(player: Player, tipo: string): number
	local def = MEJORA_ARMADURA[tipo]
	return if def then math.max(0, valor(player, def.campo)) else 0
end

local function precioMejoraArmadura(player: Player, tipo: string): number
	return 120 + nivelMejoraArmadura(player, tipo) * 85 -- antes 113 + 75
end

local function generarHerreria(player: Player)
	local oroActual = valorStat(player, "Oro")
	local nvEspada = math.max(1, valor(player, "Afilado"))
	local nvEscudo = math.max(1, valor(player, "NivelEscudo"))
	local cEspada = precioEspada(player)
	local cEscudo = precioEscudo(player)

	return {
		oro = oroActual,
		items = {
			{
				id = "Espada",
				nombre = string.format("Forjar Espada (Nivel %d -> %d)", nvEspada, nvEspada + 1),
				detalle = string.format("Aumenta +4 de dano con espada (Bono actual: +%d)", nvEspada * 4),
				costoOro = cEspada,
				puede = oroActual >= cEspada,
			},
			{
				id = "Escudo",
				nombre = string.format("Reforzar Escudo (Nivel %d -> %d)", nvEscudo, nvEscudo + 1),
				detalle = "Escudo [F]: -6% enfriamiento, -1 estamina al alzarlo y +1 Defensa",
				costoOro = cEscudo,
				puede = oroActual >= cEscudo,
			},
		},
	}
end

local function enviarHerreria(player: Player)
	CatalogoHerreria:FireClient(player, generarHerreria(player))
end

local cooldownForja: { [Player]: number } = {}

local function cercaDeNPC(player: Player, nombre: string, alcance: number): boolean
	local npc = Workspace:FindFirstChild(nombre)
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not npc or not raiz or not npc:IsA("Model") then
		return true
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= alcance
end

local function forjarEquipo(player: Player, equipoId: any)
	if type(equipoId) ~= "string" then
		return
	end
	local oroActual = valorStat(player, "Oro")
	if equipoId == "Espada" then
		local costo = precioEspada(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar la Espada")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Afilado", 1)
		Aviso:FireClient(player, string.format("Espada mejorada a Nivel %d (-%d Oro)", valor(player, "Afilado"), costo))
	elseif equipoId == "Escudo" then
		local costo = precioEscudo(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar el Escudo")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "NivelEscudo", 1)
		sumarPerfil(player, "Defensa", 1)
		Aviso:FireClient(player, string.format("Escudo mejorado a Nivel %d (-%d Oro)", valor(player, "NivelEscudo"), costo))
	elseif equipoId == "Maza" then
		-- (2026-12-06) 1 = la lleva, -1 = guardada en el almacen de Paco: en los dos casos es suya
		if valor(player, "TieneMazaPinchos") == 0 then
			Aviso:FireClient(player, "Necesitas la Maza con pinchos (botín del Trol de las Cavernas)")
			return
		end
		local costo = precioMaza(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar la Maza")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "NivelMaza", 1)
		Aviso:FireClient(
			player,
			string.format(
				"Maza mejorada a Nivel %d (+%d daño base, x2.2 en el mazazo) (-%d Oro)",
				valor(player, "NivelMaza"),
				BONO_DANO_MEJORA,
				costo
			)
		)
	else
		local def = MEJORA_ARMADURA[equipoId]
		if not def then
			return
		end
		local costo = precioMejoraArmadura(player, equipoId)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para reforzar la armadura")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, def.campo, 1)
		Aviso:FireClient(
			player,
			string.format(
				"%s reforzada a Nivel %d (+1 Defensa con la pieza puesta) (-%d Oro)",
				def.pieza,
				nivelMejoraArmadura(player, equipoId),
				costo
			)
		)
	end

	enviarHerreria(player)
end

MejorarHerreria.OnServerEvent:Connect(function(player: Player, equipoId: any)
	local ahora = os.clock()
	if ahora - (cooldownForja[player] or 0) < 0.25 then
		return
	end
	cooldownForja[player] = ahora
	if not cercaDeNPC(player, "NPC_Herrero", ALCANCE_HERRERO) then
		Aviso:FireClient(player, "Acercate al Herrero para forjar")
		return
	end
	forjarEquipo(player, equipoId)
end)

PedirHerreria.OnServerEvent:Connect(function(player: Player)
	enviarHerreria(player)
end)

--------------------------------------------------------------------------------
-- Pociones (2026-12-09): consumo UNIFICADO por tipo (ReplicatedStorage.Pociones)
--   * Curacion (Mercader): cura al instante. Compra unica en comprarPocion (catalogo de MenuJuego, id
--     "Pocion"/"PocionVida", y pestana COMPRAR del Mercader).
--   * Estamina / Fuerza / Defensa (Comerciante Clandestino, SistemaComercianteClandestino): buffs temporales.
--     El servidor publica el atributo del Player `def.atributo` = fin del buff (Workspace:GetServerTimeNow())
--     y SistemaCombate aplica el efecto mientras siga vigente.
--   * UsarPocion(hueco 1..4 | tipo | nil = Curacion): todo se valida aqui (datos cargados, vivo, cantidad,
--     enfriamiento por tipo, vida no llena para la curacion). El cliente no decide nada.
--   * ConfigurarPociones("asignar", hueco, tipo|"") / ("activo", hueco): los 4 huecos de la barra de pociones
--     (Perfil.HuecoPocion1..4 y HuecoPocionActivo, guardados en el DataStore por EstadisticasJugador).
--------------------------------------------------------------------------------

local ServerStorage = game:GetService("ServerStorage")
local Pociones = require(ReplicatedStorage:WaitForChild("Pociones"))
local ConfigurarPociones = asegurarRemote("ConfigurarPociones")

local DEF_CURACION = Pociones.DEF.Curacion
local MAX_POCIONES = DEF_CURACION.maximo -- debe coincidir con EstadisticasJugador
local FRACCION_CURACION = 0.45 -- 45% de la vida maxima...
local CURACION_MINIMA = 70 -- ...con un minimo de +70 HP

local function precioPocion(): number
	return DEF_CURACION.precio
end

local function curacionPocion(humanoid: Humanoid): number
	return math.max(CURACION_MINIMA, math.floor(humanoid.MaxHealth * FRACCION_CURACION))
end

-- Consumible: se puede comprar tantas veces como se quiera (hasta MAX_POCIONES en el inventario).
-- No pasa por ObjetosUnicos: es un contador del Perfil, no una Tool unica.
local function comprarPocion(player: Player): boolean
	if player:GetAttribute("DatosCargados") ~= true then
		Aviso:FireClient(player, "Tus datos aun se estan cargando")
		return false
	end
	if valor(player, "Pociones") >= MAX_POCIONES then
		Aviso:FireClient(player, string.format("Llevas el maximo de pociones (%d)", MAX_POCIONES))
		return false
	end
	local costo = precioPocion()
	if valorStat(player, "Oro") < costo then
		Aviso:FireClient(player, "Oro insuficiente para la Pocion de Curacion")
		return false
	end
	sumarStat(player, "Oro", -costo)
	sumarPerfil(player, "Pociones", 1)
	Aviso:FireClient(player, string.format("Pocion de Curacion comprada (-%d Oro). Bebela desde la barra de pociones [R]", costo))
	return true
end

local ultimoUso: { [Player]: { [string]: number } } = {}
local ultimoAvisoPocion: { [Player]: number } = {}
local ultimaConfig: { [Player]: number } = {}

-- Los avisos de rechazo se limitan para que mantener R pulsada no inunde el HUD
local function avisoPocion(player: Player, texto: string)
	local ahora = os.clock()
	if ahora - (ultimoAvisoPocion[player] or 0) < 0.8 then
		return
	end
	ultimoAvisoPocion[player] = ahora
	Aviso:FireClient(player, texto)
end

-- Aura de color alrededor del personaje mientras dura el buff (la ven todos los jugadores)
local function auraBuff(player: Player, def: Pociones.Definicion, duracion: number)
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return
	end
	local nombre = "AuraPocion_" .. def.id
	local previa = raiz:FindFirstChild(nombre)
	if previa then
		previa:Destroy()
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	e.Rate = 7
	e.Lifetime = NumberRange.new(0.8, 1.3)
	e.Speed = NumberRange.new(0.6, 1.6)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 2.5, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(def.color, def.color:Lerp(Color3.new(1, 1, 1), 0.45))
	e.LightEmission = 0.7
	e.Parent = raiz
	e:Emit(18) -- estallido al beberla
	task.delay(duracion, function()
		if e.Parent then
			e:Destroy()
		end
	end)
end

local function quitarBuffs(player: Player)
	for _, tipo in ipairs(Pociones.ORDEN) do
		local def = Pociones.DEF[tipo]
		if def.atributo then
			player:SetAttribute(def.atributo, nil)
		end
		local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local aura = raiz and raiz:FindFirstChild("AuraPocion_" .. tipo)
		if aura then
			aura:Destroy()
		end
	end
end

-- Activa (o renueva entera) la duracion del buff. Devuelve el instante de fin en tiempo de servidor.
local function aplicarBuff(player: Player, def: Pociones.Definicion): number
	local duracion = def.duracion or 0
	local fin = Workspace:GetServerTimeNow() + duracion
	player:SetAttribute(def.atributo :: string, fin)
	auraBuff(player, def, duracion)
	task.delay(duracion + 0.05, function()
		-- Caduca solo si nadie lo ha renovado mientras tanto
		if player.Parent and player:GetAttribute(def.atributo :: string) == fin then
			player:SetAttribute(def.atributo :: string, nil)
		end
	end)
	return fin
end

-- Bebe una pocion del tipo pedido. Toda la validacion es del servidor.
local function usarPocion(player: Player, tipo: string, hueco: number?)
	local def = Pociones.definicion(tipo)
	if not def then
		return
	end
	if player:GetAttribute("DatosCargados") ~= true then
		avisoPocion(player, "Tus datos aun se estan cargando")
		return
	end
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local usos = ultimoUso[player] or {}
	ultimoUso[player] = usos
	local ahora = os.clock()
	local listo = (usos[def.id] or -math.huge) + def.enfriamiento
	if ahora < listo then
		avisoPocion(player, string.format("%s en enfriamiento (%.1fs)", def.corto, listo - ahora))
		return
	end
	if valor(player, def.campo) <= 0 then
		local donde = if def.tienda == "Mercader" then "el Mercader" else "el Comerciante Clandestino"
		avisoPocion(player, string.format("No te quedan: %s (la vende %s)", def.nombre, donde))
		return
	end

	local datos: { [string]: any } = {
		tipo = def.id,
		hueco = hueco,
		enfriamiento = def.enfriamiento,
	}
	if def.id == "Curacion" then
		if hum.Health >= hum.MaxHealth then
			avisoPocion(player, "Ya tienes la vida al maximo")
			return
		end
		usos[def.id] = ahora
		sumarPerfil(player, def.campo, -1)
		local antes = hum.Health
		hum.Health = math.min(hum.MaxHealth, hum.Health + curacionPocion(hum))
		datos.curado = math.floor(hum.Health - antes + 0.5)
		datos.restantes = valor(player, def.campo)
		Aviso:FireClient(player, string.format("Pocion usada: +%d HP (quedan %d)", datos.curado, datos.restantes))
	else
		usos[def.id] = ahora
		local renovada = Pociones.activo(player, def.id)
		sumarPerfil(player, def.campo, -1)
		datos.fin = aplicarBuff(player, def)
		datos.duracion = def.duracion
		datos.restantes = valor(player, def.campo)
		Aviso:FireClient(
			player,
			string.format(
				"%s: %s%s (quedan %d)",
				def.nombre,
				def.efectoTexto,
				if renovada then " · duración renovada" else "",
				datos.restantes
			)
		)
	end
	UsarPocion:FireClient(player, datos)
end

-- UsarPocion(hueco 1..4) desde la barra; UsarPocion("Fuerza") por tipo; UsarPocion() = Curacion (compatibilidad)
UsarPocion.OnServerEvent:Connect(function(player: Player, arg: any)
	if arg == nil then
		usarPocion(player, "Curacion", nil)
	elseif type(arg) == "number" and arg == arg then
		local hueco = math.floor(arg)
		if hueco < 1 or hueco > Pociones.HUECOS then
			return
		end
		local tipo = Pociones.tipoDeHueco(player, hueco)
		if not tipo then
			avisoPocion(player, "Ese hueco está vacío: asígnale una poción")
			return
		end
		usarPocion(player, tipo, hueco)
	elseif type(arg) == "string" then
		usarPocion(player, arg, nil)
	end
end)

-- Huecos de la barra de pociones. Asignar un tipo que ya esta en otro hueco los INTERCAMBIA (no hay dos
-- huecos con la misma pocion); "" vacia el hueco.
ConfigurarPociones.OnServerEvent:Connect(function(player: Player, accion: any, a: any, b: any)
	local ahora = os.clock()
	if ahora - (ultimaConfig[player] or 0) < 0.12 then
		return
	end
	ultimaConfig[player] = ahora
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	local p = perfil(player)
	if not p or type(a) ~= "number" or a ~= a then
		return
	end
	local hueco = math.floor(a)
	if hueco < 1 or hueco > Pociones.HUECOS then
		return
	end
	if accion == "activo" then
		local v = p:FindFirstChild(Pociones.CAMPO_ACTIVO)
		if v and v:IsA("IntValue") then
			v.Value = hueco
		end
	elseif accion == "asignar" then
		if type(b) ~= "string" then
			return
		end
		local codigo = 0
		if b ~= "" then
			local def = Pociones.definicion(b)
			if not def then
				return
			end
			codigo = def.codigo
		end
		local destino = p:FindFirstChild(Pociones.CAMPOS_HUECO[hueco])
		if not destino or not destino:IsA("IntValue") then
			return
		end
		if codigo ~= 0 then
			for i, campo in ipairs(Pociones.CAMPOS_HUECO) do
				local otro = p:FindFirstChild(campo)
				if i ~= hueco and otro and otro:IsA("IntValue") and otro.Value == codigo then
					otro.Value = destino.Value -- intercambio
				end
			end
		end
		destino.Value = codigo
	end
end)

-- Los buffs no sobreviven a la muerte
local function vigilarMuerte(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.Died:Connect(function()
			quitarBuffs(player)
		end)
	end
end
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		vigilarMuerte(player, character)
	end)
end)
for _, player in ipairs(Players:GetPlayers()) do
	player.CharacterAdded:Connect(function(character)
		vigilarMuerte(player, character)
	end)
	if player.Character then
		task.spawn(vigilarMuerte, player, player.Character)
	end
end

-- API de servidor (pruebas, botin y recompensas): ServerStorage.EventosPociones.DarPociones(player, tipo, n)
-- suma n pociones de ese tipo respetando el tope. Devuelve (ok, cantidadFinal | motivo).
do
	local carpeta = ServerStorage:FindFirstChild("EventosPociones")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosPociones"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local existente = (carpeta :: Instance):FindFirstChild("DarPociones")
	local bindable: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		bindable = existente
	else
		bindable = Instance.new("BindableFunction")
		bindable.Name = "DarPociones"
		bindable.Parent = carpeta
	end
	bindable.OnInvoke = function(player: any, tipo: any, n: any): (boolean, any)
		if typeof(player) ~= "Instance" or not player:IsA("Player") then
			return false, "jugador no valido"
		end
		local def = Pociones.definicion(tipo)
		if not def then
			return false, "tipo de pocion no valido"
		end
		local p = perfil(player)
		local v = p and p:FindFirstChild(def.campo)
		if not v or not v:IsA("IntValue") then
			return false, "perfil sin cargar"
		end
		local cantidad = if type(n) == "number" then math.floor(n) else 1
		v.Value = math.clamp(v.Value + cantidad, 0, def.maximo)
		return true, v.Value
	end
end

--------------------------------------------------------------------------------
-- Tienda (objetos y mejoras con Oro)
--------------------------------------------------------------------------------

-- (2026-12-09) Mejoras permanentes con Oro: +5 Fuerza o +1 Defensa por Oro eran mas rentables que un punto de
-- atributo; ahora escalan mas deprisa. Antes: Estamina 90 + 68, Fuerza 135 + 83 por tramo, Defensa 113 + 75.
local function precioEstamina(player: Player): number
	return 100 + (valor(player, "Estamina") - 1) * 75
end

local function precioFuerza(player: Player): number
	return 160 + math.max(0, math.floor((valorStat(player, "Fuerza") - 10) / 3)) * 100
end

local function precioDefensa(player: Player): number
	return 150 + (valor(player, "Defensa") - 1) * 100
end

local function generarCatalogo(player: Player)
	local oroActual = valorStat(player, "Oro")
	local items = {
		{
			id = "Pocion",
			nombre = "Pocion de Curacion",
			detalle = string.format("Cura el %d%% de la vida (min. %d HP). Tienes %d [R]", math.floor(FRACCION_CURACION * 100 + 0.5), CURACION_MINIMA, valor(player, "Pociones")),
			costoOro = precioPocion(),
			puede = oroActual >= precioPocion() and valor(player, "Pociones") < MAX_POCIONES,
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

	if itemId == "Pocion" or itemId == "PocionVida" then
		comprarPocion(player) -- misma compra que el menu del Mercader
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

-- Pase: Oro x0.7 y XP x1.5 (mismo criterio que contratos y subida de nivel).
local function recompensaPase(tier: number): (number, number)
	return math.floor(120 * tier * 0.7), math.floor(60 * tier * 1.5)
end

local function construirEstadoPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local tiers = {}
	for i = 1, NIVELES_PASE do
		local requisito = i * 2
		local oroPase, xpPase = recompensaPase(i)
		local estado = if i <= reclamado
			then "reclamado"
			elseif nivel >= requisito then "disponible"
			else "bloqueado"
		table.insert(tiers, {
			tier = i,
			requisito = requisito,
			oro = oroPase,
			xp = xpPase,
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
	local oroPase, xpPase = recompensaPase(siguiente)
	sumarPerfil(player, "PaseReclamado", 1)
	sumarStat(player, "Oro", oroPase)
	sumarStat(player, "XP", xpPase)
	Aviso:FireClient(player, string.format("Recompensa Pase %d reclamada: +%d Oro, +%d XP", siguiente, oroPase, xpPase))
	EstadoPase:FireClient(player, construirEstadoPase(player))
end)

--------------------------------------------------------------------------------
-- Recoleccion en MapaMedieval (Tela y Savia con tecla E)
-- (2026-12-02) Libre: ya no hace falta ninguna mision (el Mercader no da misiones). Lo recogido son
-- materiales de la mochila (Perfil.Tela / Perfil.Savia) que se venden al Mercader.
-- El Cuarzo NO se recoge con E: igual que el Carbon, solo se obtiene picando su veta con el Pico
-- (Mineria). Aqui solo se limpian los prompts antiguos que pudieran quedar en esas vetas.
--------------------------------------------------------------------------------

local nodosRegistrados: { [Model]: { tipo: string, partes: { [BasePart]: number }, prompt: ProximityPrompt } } = {}

-- Aviso al HUD (SistemaMisiones muestra "+1 Tela (+XP, +Oro)")
local function notificarRecurso(player: Player, tipoRecurso: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnRecursoRecolectado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, tipoRecurso, xp, oro)
	end
end

local function esParteRecolectable(parte: BasePart, tipo: string): boolean
	if tipo == "Savia" then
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
	-- Veta agotada a golpe de Pico (Mineria): no se puede recolectar hasta que se regenere
	if modelo:GetAttribute("Agotada") == true then
		Aviso:FireClient(player, "Esta veta esta agotada: espera a que vuelva a brillar")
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
	local recompensa = RECOMPENSA_RECURSO[tipo] or { xp = 20, oro = 11 }

	sumarPerfil(player, tipo, 1)
	sumarStat(player, "XP", recompensa.xp)
	sumarStat(player, "Oro", recompensa.oro)
	notificarRecurso(player, tipo, recompensa.xp, recompensa.oro)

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

	-- 2. Cuarzo y Carbon: NO se recogen con E (solo con el Pico, Mineria). Se quitan los prompts de
	--    recoleccion que pudieran haber quedado guardados en sus vetas.
	for _, desc in ipairs(mapa:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == "PromptRecolectar" then
			local veta = desc:FindFirstAncestorWhichIsA("Model")
			local tipo = veta and veta:GetAttribute("TipoRecurso")
			if tipo == "Cuarzo" or tipo == "Carbon" or tipo == "Hierro" then
				desc:Destroy()
			end
		end
	end

	-- 3. ZonaBosque: Unico bosque de lobos con arboles seleccionados de savia
	local zonaBosque = mapa:FindFirstChild("ZonaBosque")
	if zonaBosque then
		for _, desc in ipairs(zonaBosque:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TieneSavia") or string.find(desc.Name, "ArbolSavia", 1, true) then
					registrarNodoRecurso(desc, "Savia")
				end
			end
		end
	end
end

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

-- ============================================================================
-- MENU VISUAL UNIFICADO PARA NPC_Mercader Y NPC_Herrero (con secciones)
-- ============================================================================
-- El servidor envia TODAS las secciones de golpe y el cliente dibuja la pestana que el jugador elija:
--   * Mercader: COMPRAR (pociones y elixir de estamina) y VENDER (materiales de recoleccion, de uno en uno
--     o todo de golpe). Precios en ReplicatedStorage.Comercio.
--   * Herrero: ARMAS (espada, escudo y maza) y ARMADURAS (refuerzo de Casco, Coraza y Perneras).
-- Tras cada accion se vuelve a enviar el menu completo con los datos al dia. El menu del Cazador (contratos
-- de caza agrupados por nivel) lo envia SistemaMisiones.
local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")

local function iconoMaterial(id: string): { [string]: any }
	return { tipo = "material", id = id }
end

-- Icono 3D del refuerzo de una ranura de armadura: pieza GENERICA de acero (MedievalUI.modeloArmaduraGenerica),
-- porque el refuerzo es de la ranura y vale para cualquier pieza que se ponga en ella.
local function iconoArmadura(_player: Player, tipo: string): { [string]: any }
	return { tipo = "armaduraGenerica", id = tipo }
end

local function seccionComprar(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local pociones = valor(player, "Pociones")
	local cPocion = precioPocion()
	local lleno = pociones >= MAX_POCIONES
	local cEst = precioEstamina(player)
	local nvEst = math.max(1, valor(player, "Estamina"))
	return {
		id = "Comprar",
		nombre = "COMPRAR",
		opciones = {
			{
				id = "Pocion",
				nombre = "Poción de Curación",
				descripcion = string.format(
					"Cura el %d%% de tu vida (mín. %d PV). Asígnala a un hueco de la barra de pociones y bébela con [R].",
					math.floor(FRACCION_CURACION * 100 + 0.5),
					CURACION_MINIMA
				),
				detalleTexto = string.format("Llevas %d de %d", pociones, MAX_POCIONES),
				vista = iconoMaterial("PocionCuracion"),
				costeTexto = string.format("%d Oro", cPocion),
				estado = if lleno then "AL MÁXIMO" elseif oro >= cPocion then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = if lleno then "LLENO" else "COMPRAR",
				habilitado = oro >= cPocion and not lleno,
			},
			{
				id = "Estamina",
				nombre = string.format("Elixir de Estamina · Nv.%d", nvEst),
				descripcion = "Sube la estamina máxima: aguantas más con el escudo y en combate.",
				detalleTexto = string.format("Nv.%d → Nv.%d · +10 estamina", nvEst, nvEst + 1),
				vista = iconoMaterial("ElixirEstamina"),
				costeTexto = string.format("%d Oro", cEst),
				estado = if oro >= cEst then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "COMPRAR",
				habilitado = oro >= cEst,
			},
		},
	}
end

local function seccionVender(player: Player): { [string]: any }
	local opciones: { { [string]: any } } = {}
	for _, m in ipairs(Comercio.VENTA) do
		local cantidad = valor(player, m.id)
		local hay = cantidad > 0
		table.insert(opciones, {
			id = "Vender:" .. m.id,
			nombre = m.nombre,
			descripcion = m.descripcion,
			detalleTexto = string.format("Tienes %d  ·  %d Oro por unidad", cantidad, m.precio),
			vista = iconoMaterial(m.id),
			costeTexto = string.format("%d Oro c/u", m.precio),
			estado = if hay then "EN VENTA" else "NO TIENES",
			textoBoton = if hay then "VENDER 1" else "SIN MATERIAL",
			habilitado = hay,
			botonSecundario = if cantidad > 1
				then { id = "VenderTodo:" .. m.id, texto = string.format("VENDER TODO (%d)", cantidad) }
				else nil,
		})
	end
	return { id = "Vender", nombre = "VENDER", opciones = opciones }
end

local function seccionArmas(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local nvEspada = math.max(1, valor(player, "Afilado"))
	local nvEscudo = math.max(1, valor(player, "NivelEscudo"))
	local nvMaza = math.max(1, valor(player, "NivelMaza"))
	local cEsp = precioEspada(player)
	local cEsc = precioEscudo(player)
	local cMaza = precioMaza(player)
	local tieneMaza = valor(player, "TieneMazaPinchos") ~= 0 -- 1 o -1 (guardada en el almacen de Paco)
	return {
		id = "Armas",
		nombre = "ARMAS",
		opciones = {
			{
				id = "Espada",
				nombre = string.format("Espada · Nv.%d", nvEspada),
				descripcion = "Aumenta el daño de todos tus golpes.",
				detalleTexto = string.format("Nv.%d → Nv.%d  ·  +4 daño", nvEspada, nvEspada + 1),
				vista = { tipo = "arma", id = "Espada", nivel = nvEspada + 1 },
				costeTexto = string.format("%d Oro", cEsp),
				estado = if oro >= cEsp then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "MEJORAR",
				habilitado = oro >= cEsp,
			},
			{
				id = "Escudo",
				nombre = string.format("Escudo · Nv.%d", nvEscudo),
				descripcion = "Escudo [F]: menos enfriamiento y menos estamina al alzarlo.",
				detalleTexto = string.format("Nv.%d → Nv.%d  ·  +1 Defensa", nvEscudo, nvEscudo + 1),
				vista = { tipo = "escudo", id = "Escudo", nivel = nvEscudo + 1 },
				costeTexto = string.format("%d Oro", cEsc),
				estado = if oro >= cEsc then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "MEJORAR",
				habilitado = oro >= cEsc,
			},
			{
				id = "Maza",
				nombre = string.format("Maza con pinchos · Nv.%d", nvMaza),
				descripcion = if tieneMaza
					then "Golpe seco y pesado (x2.2 el daño de la espada, más lento)."
					else "Botín del Trol de las Cavernas: cae un 10% de las veces.",
				detalleTexto = if tieneMaza
					then string.format("Nv.%d → Nv.%d  ·  +%d daño base", nvMaza, nvMaza + 1, BONO_DANO_MEJORA)
					else "Consigue la Maza para poder mejorarla",
				vista = { tipo = "arma", id = "MazaConPinchos", nivel = nvMaza },
				costeTexto = if tieneMaza then string.format("%d Oro", cMaza) else "Sin maza",
				estado = if not tieneMaza then "BLOQUEADA" elseif oro >= cMaza then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = if tieneMaza then "MEJORAR" else "SIN MAZA",
				habilitado = tieneMaza and oro >= cMaza,
			},
		},
	}
end

local function seccionArmaduras(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local opciones: { { [string]: any } } = {}
	for _, tipo in ipairs({ "Casco", "Coraza", "Pernera" }) do
		local def = MEJORA_ARMADURA[tipo]
		local nivel = nivelMejoraArmadura(player, tipo)
		local costo = precioMejoraArmadura(player, tipo)
		table.insert(opciones, {
			id = tipo,
			nombre = string.format("Refuerzo de %s · Nv.%d", def.pieza, nivel),
			descripcion = "+1 Defensa a la pieza puesta en la ranura de " .. string.lower(def.pieza) .. ".",
			detalleTexto = string.format("Nv.%d → Nv.%d  ·  Defensa +%d", nivel, nivel + 1, nivel + 1),
			vista = iconoArmadura(player, tipo),
			costeTexto = string.format("%d Oro", costo),
			estado = if oro >= costo then "DISPONIBLE" else "ORO INSUFICIENTE",
			textoBoton = "REFORZAR",
			habilitado = oro >= costo,
		})
	end
	return { id = "Armaduras", nombre = "ARMADURAS", opciones = opciones }
end

local function enviarMenuNPC(player: Player, tipo: string)
	local oro = valorStat(player, "Oro")

	if tipo == "Herrero" then
		-- La fundicion (horno [E]: 1 Hierro + 1 Carbon -> 1 Lingote) y la forja de armadura de hierro (yunque [E])
		-- las gestiona SistemaForjaHierro con sus propios prompts; aqui se recuerdan los materiales.
		AbrirMenuNPC:FireClient(player, {
			tipo = "Herrero",
			titulo = "HERRERO · FORJA DE EQUIPO",
			resumen = string.format(
				"Oro: %d   ·   Espada Nv.%d   ·   Escudo Nv.%d   ·   Maza Nv.%d   ·   Hierro %d / Carbón %d / Lingotes %d",
				oro,
				math.max(1, valor(player, "Afilado")),
				math.max(1, valor(player, "NivelEscudo")),
				math.max(1, valor(player, "NivelMaza")),
				valor(player, "Hierro"),
				valor(player, "Carbon"),
				valor(player, "LingoteHierro")
			),
			secciones = { seccionArmas(player), seccionArmaduras(player) },
		})
	elseif tipo == "Mercader" then
		AbrirMenuNPC:FireClient(player, {
			tipo = "Mercader",
			titulo = "MERCADER",
			resumen = string.format("Oro: %d   ·   Pociones: %d/%d", oro, valor(player, "Pociones"), MAX_POCIONES),
			-- (2026-12-02) El Mercader solo comercia: no da misiones (las misiones son del Cazador)
			secciones = { seccionComprar(player), seccionVender(player) },
		})
	end
	-- El menu del Cazador (contratos por fases) lo gestiona SistemaMisiones.
end

local NPCS_MENU: { [string]: string } = {
	Herrero = "NPC_Herrero",
	Mercader = "NPC_Mercader",
	Cazador = "NPC_Cazador",
}

-- Venta de un material de recoleccion (Cuarzo, Carbon, Tela, Savia, Hierro o Lingote). Acepta la cantidad
-- pedida por el cliente pero la valida contra el Perfil: nunca se vende lo que no se tiene.
local function venderMaterial(player: Player, materialId: string, todo: boolean)
	local m = Comercio.materialVenta(materialId)
	if not m then
		return
	end
	local cantidad = valor(player, materialId)
	if cantidad <= 0 then
		Aviso:FireClient(player, "No tienes " .. m.nombre .. " para vender")
		return
	end
	local n = if todo then cantidad else 1
	sumarPerfil(player, materialId, -n)
	local ganancia = m.precio * n
	sumarStat(player, "Oro", ganancia)
	Aviso:FireClient(player, string.format("%s x%d vendido: +%d Oro", m.nombre, n, ganancia))
end

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, idAccion: any)
	if type(tipo) ~= "string" or type(idAccion) ~= "string" then
		return
	end
	if tipo == "Cazador" then
		return -- los contratos de caza los procesa SistemaMisiones
	end
	local ahora = os.clock()
	if ahora - (cooldownForja[player] or 0) < 0.25 then
		return
	end
	cooldownForja[player] = ahora

	local nombreNPC = NPCS_MENU[tipo]
	if not nombreNPC then
		return
	end
	if not cercaDeNPC(player, nombreNPC, ALCANCE_HERRERO) then
		Aviso:FireClient(player, "Acercate al NPC para usar el menu")
		return
	end

	if tipo == "Herrero" then
		forjarEquipo(player, idAccion)
	elseif tipo == "Mercader" then
		if idAccion == "Pocion" then
			comprarPocion(player) -- misma compra que el catalogo de la Tienda
		elseif idAccion == "Estamina" then
			local c = precioEstamina(player)
			if valorStat(player, "Oro") >= c then
				sumarStat(player, "Oro", -c)
				sumarPerfil(player, "Estamina", 1)
				Aviso:FireClient(player, string.format("Elixir comprado: Estamina Nv.%d (-%d Oro)", valor(player, "Estamina"), c))
			else
				Aviso:FireClient(player, "Oro insuficiente para el Elixir de Estamina")
			end
		else
			-- "Vender:<material>" / "VenderTodo:<material>"
			local accion, material = string.match(idAccion, "^(%a+):(.+)$")
			if type(accion) == "string" and type(material) == "string" then
				if accion == "Vender" then
					venderMaterial(player, material, false)
				elseif accion == "VenderTodo" then
					venderMaterial(player, material, true)
				end
			end
		end
	end
	-- La mision del Cazador la gestiona SistemaMisiones mediante AceptarMision.
	enviarMenuNPC(player, tipo)
end)

local promptsMenuConectados: { [Instance]: boolean } = {}
local function conectarMenuPrompt(nombreNPC: string, nombrePrompt: string, tipoMenu: string)
	local function intentar(npc: Instance?)
		if not npc or promptsMenuConectados[npc] then
			return
		end
		local torso = npc:FindFirstChild("Torso") or npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChildWhichIsA("BasePart")
		local prompt = torso and torso:FindFirstChild(nombrePrompt)
		if not prompt or not prompt:IsA("ProximityPrompt") then
			return
		end
		promptsMenuConectados[npc] = true
		prompt.Triggered:Connect(function(player: Player)
			enviarMenuNPC(player, tipoMenu)
		end)
	end
	intentar(Workspace:FindFirstChild(nombreNPC))
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == nombreNPC then
			task.wait(0.1)
			intentar(child)
		end
	end)
end

conectarMenuPrompt("NPC_Herrero", "HablarHerrero", "Herrero")
conectarMenuPrompt("NPC_Mercader", "HablarMercader", "Mercader")
-- NPC_Cazador: el prompt lo conecta SistemaMisiones para abrir los contratos de caza.

Players.PlayerRemoving:Connect(function(player)
	cooldownCompra[player] = nil
	cooldownForja[player] = nil
	ultimoUso[player] = nil
	ultimoAvisoPocion[player] = nil
	ultimaConfig[player] = nil
end)