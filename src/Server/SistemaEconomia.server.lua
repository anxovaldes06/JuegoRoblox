--!strict
-- Recoleccion libre de Tela y Savia (con E), Tienda, Herreria y Pase de Batalla.
-- (Cuarzo, Carbon y Hierro solo se pican con el Pico: Mineria. La fundicion de Hierro + Carbon en el horno y
-- la forja de armadura de hierro en el yunque de la Herreria estan en SistemaForjaHierro.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Comercio = require(ReplicatedStorage:WaitForChild("Comercio"))
-- (2026-12-12) Texto de los efectos de nivel maximo (Nv.10) de cada arma
local EFECTOS_NV10 = require(ReplicatedStorage:WaitForChild("Progresion")).EFECTOS_NV10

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
local NIVEL_MAX_ARMA = 10
local NIVEL_MAX_REFUERZO = require(ReplicatedStorage:WaitForChild("Progresion")).NIVEL_MAX_REFUERZO
local DATOS_GUADANA = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")).RECOMPENSAS.guadana
local BONO_DANO_MEJORA = 4
local NIVEL_MATERIAL_ARMA = 5 -- a partir de Nv.5 (para subir a Nv.6..10) pide Oro + material

local function precioEspada(player: Player): number
	return 90 + (math.max(1, valor(player, "Afilado")) - 1) * 75
end

local function precioEscudo(player: Player): number
	return 90 + (math.max(1, valor(player, "NivelEscudo")) - 1) * 75
end

local function precioMaza(player: Player): number
	return 140 + (math.max(1, valor(player, "NivelMaza")) - 1) * 100
end

local function precioHacha(player: Player): number
	return 125 + (math.max(1, valor(player, "NivelHacha")) - 1) * 90
end

local function precioArco(player: Player): number
	return 125 + (math.max(1, valor(player, "NivelArco")) - 1) * 90
end

local function precioBaculo(player: Player): number
	return 140 + (math.max(1, valor(player, "NivelBaculo")) - 1) * 100
end

local function precioGuadana(player: Player): number
	return 220 + (math.max(1, valor(player, "NivelGuadana")) - 1) * 140
end

-- Material requerido para mejorar un arma desde `nivelActual` a `nivelActual + 1` (nil si < NIVEL_MATERIAL_ARMA)
type CosteMaterial = { campo: string, nombre: string, cantidad: number }

local function materialMejoraArma(equipoId: string, nivelActual: number): CosteMaterial?
	if nivelActual < NIVEL_MATERIAL_ARMA then
		return nil
	end
	local tramo = nivelActual - NIVEL_MATERIAL_ARMA + 1 -- 1 en Nv.5->6 ... 5 en Nv.9->10
	if equipoId == "Casco" or equipoId == "Coraza" or equipoId == "Pernera" then
		tramo = math.ceil(tramo / 2) -- son tres piezas: 1, 1, 2, 2 y 3 lingotes
	end
	if equipoId == "Baculo" or equipoId == "Guadana" then
		return { campo = "Amatista", nombre = "Amatista", cantidad = tramo * 2 }
	elseif equipoId == "Arco" then
		return { campo = "Cuarzo", nombre = "Cuarzo", cantidad = tramo * 2 }
	end
	return {
		campo = "LingoteHierro",
		nombre = if tramo == 1 then "Lingote" else "Lingotes",
		cantidad = tramo,
	}
end

local function textoCosteArma(oro: number, mat: CosteMaterial?, alMaximo: boolean): string
	if alMaximo then
		return "Nivel máximo"
	end
	if mat then
		return string.format("%d Oro + %d %s", oro, mat.cantidad, mat.nombre)
	end
	return string.format("%d Oro", oro)
end

-- Mismas formulas que SistemaCombate.danoBaseDe para mostrar el dano real en las tarjetas del Herrero
local function calcularDanoArma(player: Player, equipoId: string, nivelEvaluado: number): number
	local fuerza = math.max(10, valorStat(player, "Fuerza"))
	local afilado = math.max(1, valor(player, "Afilado"))
	if equipoId == "Espada" then
		return fuerza + nivelEvaluado * BONO_DANO_MEJORA
	elseif equipoId == "Maza" then
		local base = fuerza + afilado * BONO_DANO_MEJORA + (nivelEvaluado - 1) * BONO_DANO_MEJORA
		return math.floor(base * 2.2 + 0.5)
	elseif equipoId == "Hacha" then
		local base = fuerza + afilado * BONO_DANO_MEJORA + (nivelEvaluado - 1) * BONO_DANO_MEJORA
		return math.floor(base * 1.6 + 0.5)
	elseif equipoId == "Guadana" then
		local base = fuerza + afilado * BONO_DANO_MEJORA + DATOS_GUADANA.danoBase + (nivelEvaluado - 1) * BONO_DANO_MEJORA
		return math.floor(base * 1.6 + 0.5)
	elseif equipoId == "Arco" then
		return math.floor(fuerza * 1.15 + 10 + (nivelEvaluado - 1) * BONO_DANO_MEJORA + 0.5)
	elseif equipoId == "Baculo" then
		return math.floor(fuerza * 1.25 + 12 + (nivelEvaluado - 1) * BONO_DANO_MEJORA + 0.5)
	end
	return fuerza
end

local MEJORA_ARMADURA: { [string]: { campo: string, pieza: string } } = {
	Casco = { campo = "MejoraCasco", pieza = "Casco" },
	Coraza = { campo = "MejoraCoraza", pieza = "Coraza" },
	Pernera = { campo = "MejoraPerneras", pieza = "Perneras" },
}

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
				detalle = string.format("Aumenta +4 de daño con espada (Bono actual: +%d)", nvEspada * 4),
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

local function cobrarMejoraArma(player: Player, equipoId: string, nivelActual: number, costoOro: number, maximo: number?): boolean
	local tope = maximo or NIVEL_MAX_ARMA
	if nivelActual >= tope then
		Aviso:FireClient(player, string.format("Este equipo ya está al nivel máximo (Nv.%d)", tope))
		return false
	end
	if valorStat(player, "Oro") < costoOro then
		Aviso:FireClient(player, "Oro insuficiente para mejorar este equipo")
		return false
	end
	local mat = materialMejoraArma(equipoId, nivelActual)
	if mat and valor(player, mat.campo) < mat.cantidad then
		Aviso:FireClient(player, string.format("Necesitas %d %s para mejorar a Nv.%d", mat.cantidad, mat.nombre, nivelActual + 1))
		return false
	end
	sumarStat(player, "Oro", -costoOro)
	if mat then
		sumarPerfil(player, mat.campo, -mat.cantidad)
	end
	return true
end

local function forjarEquipo(player: Player, equipoId: any)
	if type(equipoId) ~= "string" then
		return
	end
	local oroActual = valorStat(player, "Oro")

	if equipoId == "Espada" then
		local nv = math.max(1, valor(player, "Afilado"))
		local costo = precioEspada(player)
		if not cobrarMejoraArma(player, "Espada", nv, costo) then
			return
		end
		sumarPerfil(player, "Afilado", 1)
		local nuevo = valor(player, "Afilado")
		Aviso:FireClient(player, string.format("Espada mejorada a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Espada", nuevo)))
	elseif equipoId == "Escudo" then
		local nv = math.max(1, valor(player, "NivelEscudo"))
		local costo = precioEscudo(player)
		if not cobrarMejoraArma(player, "Escudo", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelEscudo", 1)
		sumarPerfil(player, "Defensa", 1)
		Aviso:FireClient(player, string.format("Escudo mejorado a Nv.%d (+1 Defensa)", valor(player, "NivelEscudo")))
	elseif equipoId == "Maza" then
		if valor(player, "TieneMazaPinchos") == 0 then
			Aviso:FireClient(player, "Necesitas la Maza con pinchos")
			return
		end
		local nv = math.max(1, valor(player, "NivelMaza"))
		local costo = precioMaza(player)
		if not cobrarMejoraArma(player, "Maza", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelMaza", 1)
		local nuevo = valor(player, "NivelMaza")
		Aviso:FireClient(player, string.format("Maza mejorada a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Maza", nuevo)))
	elseif equipoId == "Hacha" then
		if valor(player, "TieneHachaVikinga") == 0 then
			Aviso:FireClient(player, "Necesitas el Hacha Vikinga")
			return
		end
		local nv = math.max(1, valor(player, "NivelHacha"))
		local costo = precioHacha(player)
		if not cobrarMejoraArma(player, "Hacha", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelHacha", 1)
		local nuevo = valor(player, "NivelHacha")
		Aviso:FireClient(player, string.format("Hacha Vikinga mejorada a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Hacha", nuevo)))
	elseif equipoId == "Guadana" then
		if valor(player, "TieneGuadanaEspectral") == 0 then
			Aviso:FireClient(player, "Necesitas la Guadaña Espectral de La Parca")
			return
		end
		local nv = math.max(1, valor(player, "NivelGuadana"))
		local costo = precioGuadana(player)
		if not cobrarMejoraArma(player, "Guadana", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelGuadana", 1)
		local nuevo = valor(player, "NivelGuadana")
		Aviso:FireClient(player, string.format("Guadaña Espectral mejorada a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Guadana", nuevo)))
	elseif equipoId == "Arco" then
		if valor(player, "TieneArcoEsqueleto") == 0 then
			Aviso:FireClient(player, "Necesitas el Arco Esqueleto")
			return
		end
		local nv = math.max(1, valor(player, "NivelArco"))
		local costo = precioArco(player)
		if not cobrarMejoraArma(player, "Arco", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelArco", 1)
		local nuevo = valor(player, "NivelArco")
		Aviso:FireClient(player, string.format("Arco Esqueleto mejorado a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Arco", nuevo)))
	elseif equipoId == "Baculo" then
		if valor(player, "TieneBaculoAmatista") == 0 then
			Aviso:FireClient(player, "Necesitas el Báculo de Amatista")
			return
		end
		local nv = math.max(1, valor(player, "NivelBaculo"))
		local costo = precioBaculo(player)
		if not cobrarMejoraArma(player, "Baculo", nv, costo) then
			return
		end
		sumarPerfil(player, "NivelBaculo", 1)
		local nuevo = valor(player, "NivelBaculo")
		Aviso:FireClient(player, string.format("Báculo de Amatista mejorado a Nv.%d (Daño: %d)", nuevo, calcularDanoArma(player, "Baculo", nuevo)))
	else
		local def = MEJORA_ARMADURA[equipoId]
		if not def then
			return
		end
		local costo = precioMejoraArmadura(player, equipoId)
		if not cobrarMejoraArma(player, equipoId, nivelMejoraArmadura(player, equipoId), costo, NIVEL_MAX_REFUERZO) then
			return
		end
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
		Aviso:FireClient(player, "Acércate al Herrero para forjar")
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
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return false
	end
	if valor(player, "Pociones") >= MAX_POCIONES then
		Aviso:FireClient(player, string.format("Llevas el máximo de pociones (%d)", MAX_POCIONES))
		return false
	end
	local costo = precioPocion()
	if valorStat(player, "Oro") < costo then
		Aviso:FireClient(player, "Oro insuficiente para la Poción de Curación")
		return false
	end
	sumarStat(player, "Oro", -costo)
	sumarPerfil(player, "Pociones", 1)
	Aviso:FireClient(player, string.format("Poción de Curación comprada (-%d Oro). Bébela desde la barra de pociones [R]", costo))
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
		avisoPocion(player, "Tus datos aún se están cargando")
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
			avisoPocion(player, "Ya tienes la vida al máximo")
			return
		end
		usos[def.id] = ahora
		sumarPerfil(player, def.campo, -1)
		local antes = hum.Health
		hum.Health = math.min(hum.MaxHealth, hum.Health + curacionPocion(hum))
		datos.curado = math.floor(hum.Health - antes + 0.5)
		datos.restantes = valor(player, def.campo)
		Aviso:FireClient(player, string.format("Poción usada: +%d HP (quedan %d)", datos.curado, datos.restantes))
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
			return false, "jugador no válido"
		end
		local def = Pociones.definicion(tipo)
		if not def then
			return false, "tipo de poción no válido"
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
			nombre = "Poción de Curación",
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
			detalle = string.format("Nivel %d (+10 Estamina máxima)", valor(player, "Estamina")),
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
		Aviso:FireClient(player, "Esta veta está agotada: espera a que vuelva a brillar")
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

local function construirOpcionArma(
	player: Player,
	id: string,
	nombreBase: string,
	nivel: number,
	costoOro: number,
	descripcion: string,
	detalle: string,
	vista: { [string]: any }
): { [string]: any }
	local oro = valorStat(player, "Oro")
	local alMaximo = nivel >= NIVEL_MAX_ARMA
	local mat = if not alMaximo then materialMejoraArma(id, nivel) else nil
	local tieneOro = oro >= costoOro
	local tieneMat = not mat or valor(player, mat.campo) >= mat.cantidad
	local puede = not alMaximo and tieneOro and tieneMat

	local estado = if alMaximo then "AL MÁXIMO"
		elseif not tieneOro then "ORO INSUFICIENTE"
		elseif not tieneMat and mat then "FALTA " .. string.upper(mat.nombre)
		else "DISPONIBLE"

	return {
		id = id,
		nombre = string.format("%s · Nv.%d/%d", nombreBase, nivel, NIVEL_MAX_ARMA),
		descripcion = descripcion,
		detalleTexto = detalle,
		vista = vista,
		costeTexto = textoCosteArma(costoOro, mat, alMaximo),
		estado = estado,
		textoBoton = if alMaximo then "MÁXIMO" else "MEJORAR",
		habilitado = puede,
	}
end

local function seccionArmas(player: Player): { [string]: any }
	local opciones: { { [string]: any } } = {}

	-- Espada
	local nvEsp = math.max(1, valor(player, "Afilado"))
	local dEsp1 = calcularDanoArma(player, "Espada", nvEsp)
	local dEsp2 = calcularDanoArma(player, "Espada", nvEsp + 1)
	local estEsp1 = math.max(4, 7 - (nvEsp - 1) * 0.3)
	local estEsp2 = math.max(4, 7 - nvEsp * 0.3)
	table.insert(opciones, construirOpcionArma(
		player, "Espada", "Espada", nvEsp, precioEspada(player),
		"Aumenta el daño y reduce el gasto de estamina. " .. EFECTOS_NV10.espada.texto .. ".",
		if nvEsp >= NIVEL_MAX_ARMA
			then string.format("Daño: %d  ·  Estamina: %.1f (Máximo)", dEsp1, estEsp1)
			else string.format("Daño: %d → %d  ·  Estamina: %.1f → %.1f", dEsp1, dEsp2, estEsp1, estEsp2),
		{ tipo = "arma", id = "Espada", nivel = math.min(NIVEL_MAX_ARMA, nvEsp + 1) }
	))

	-- Escudo
	local nvEsc = math.max(1, valor(player, "NivelEscudo"))
	table.insert(opciones, construirOpcionArma(
		player, "Escudo", "Escudo", nvEsc, precioEscudo(player),
		"Escudo [F]: menos enfriamiento, menos estamina al alzarlo y +1 Defensa.",
		if nvEsc >= NIVEL_MAX_ARMA
			then "Nivel máximo alcanzado"
			else string.format("Nv.%d → Nv.%d  ·  +1 Defensa y -6%% enfriamiento", nvEsc, nvEsc + 1),
		{ tipo = "escudo", id = "Escudo", nivel = math.min(NIVEL_MAX_ARMA, nvEsc + 1) }
	))

	-- Maza con pinchos (solo si la posee)
	if valor(player, "TieneMazaPinchos") ~= 0 then
		local nv = math.max(1, valor(player, "NivelMaza"))
		local d1, d2 = calcularDanoArma(player, "Maza", nv), calcularDanoArma(player, "Maza", nv + 1)
		local stun1, stun2 = 0.55 + (nv - 1) * 0.05, 0.55 + nv * 0.05
		table.insert(opciones, construirOpcionArma(
			player, "Maza", "Maza con pinchos", nv, precioMaza(player),
			"Golpe pesado (x2.2) con mayor aturdimiento. " .. EFECTOS_NV10.maza.texto .. ".",
			if nv >= NIVEL_MAX_ARMA
				then string.format("Daño: %d  ·  Aturdimiento: %.2fs (Máximo)", d1, stun1)
				else string.format("Daño: %d → %d  ·  Aturdimiento: %.2fs → %.2fs", d1, d2, stun1, stun2),
			{ tipo = "arma", id = "MazaConPinchos", nivel = math.min(NIVEL_MAX_ARMA, nv + 1) }
		))
	end

	-- Hacha Vikinga (solo si la posee)
	if valor(player, "TieneHachaVikinga") ~= 0 then
		local nv = math.max(1, valor(player, "NivelHacha"))
		local d1, d2 = calcularDanoArma(player, "Hacha", nv), calcularDanoArma(player, "Hacha", nv + 1)
		local pen1 = math.min(65, 25 + (nv - 1) * 4)
		local pen2 = math.min(65, 25 + nv * 4)
		table.insert(opciones, construirOpcionArma(
			player, "Hacha", "Hacha Vikinga", nv, precioHacha(player),
			"Golpe contundente (x1.6) que penetra armadura. " .. EFECTOS_NV10.hacha.texto .. ".",
			if nv >= NIVEL_MAX_ARMA
				then string.format("Daño: %d  ·  Penetración: %d%% (Máximo)", d1, pen1)
				else string.format("Daño: %d → %d  ·  Penetración: %d%% → %d%%", d1, d2, pen1, pen2),
			{ tipo = "arma", id = "HachaVikinga", nivel = math.min(NIVEL_MAX_ARMA, nv + 1) }
		))
	end

	-- Arco Esqueleto (solo si lo posee)
	if valor(player, "TieneArcoEsqueleto") ~= 0 then
		local nv = math.max(1, valor(player, "NivelArco"))
		local d1, d2 = calcularDanoArma(player, "Arco", nv), calcularDanoArma(player, "Arco", nv + 1)
		local vel1, vel2 = 110 + (nv - 1) * 6, 110 + nv * 6
		table.insert(opciones, construirOpcionArma(
			player, "Arco", "Arco Esqueleto", nv, precioArco(player),
			"Flechas más rápidas y menos gasto de estamina. " .. EFECTOS_NV10.arco.texto .. ".",
			if nv >= NIVEL_MAX_ARMA
				then string.format("Daño: %d  ·  Vel. flecha: %d (Máximo)", d1, vel1)
				else string.format("Daño: %d → %d  ·  Vel. flecha: %d → %d", d1, d2, vel1, vel2),
			{ tipo = "arma", id = "ArcoEsqueleto", nivel = math.min(NIVEL_MAX_ARMA, nv + 1) }
		))
	end

	-- Báculo de Amatista (solo si lo posee)
	if valor(player, "TieneBaculoAmatista") ~= 0 then
		local nv = math.max(1, valor(player, "NivelBaculo"))
		local d1, d2 = calcularDanoArma(player, "Baculo", nv), calcularDanoArma(player, "Baculo", nv + 1)
		local alc1, alc2 = 35 + (nv - 1) * 2, 35 + nv * 2
		table.insert(opciones, construirOpcionArma(
			player, "Baculo", "Báculo de Amatista", nv, precioBaculo(player),
			"Rayos con mayor alcance y menor coste de estamina. " .. EFECTOS_NV10.baculo.texto .. ".",
			if nv >= NIVEL_MAX_ARMA
				then string.format("Daño: %d  ·  Alcance: %d studs (Máximo)", d1, alc1)
				else string.format("Daño: %d → %d  ·  Alcance: %d → %d studs", d1, d2, alc1, alc2),
			{ tipo = "arma", id = "BaculoAmatista", nivel = math.min(NIVEL_MAX_ARMA, nv + 1) }
		))
	end

	-- Guadaña Espectral (2026-12-23, solo si la posee)
	if valor(player, "TieneGuadanaEspectral") ~= 0 then
		local nv = math.max(1, valor(player, "NivelGuadana"))
		local d1, d2 = calcularDanoArma(player, "Guadana", nv), calcularDanoArma(player, "Guadana", nv + 1)
		local hoz = DATOS_GUADANA.hoz
		local alc1, alc2 = hoz.alcance + (nv - 1) * hoz.alcancePorNivel, hoz.alcance + nv * hoz.alcancePorNivel
		table.insert(opciones, construirOpcionArma(
			player, "Guadana", "Guadaña Espectral", nv, precioGuadana(player),
			"Golpes, hoz y lanza más fuertes, y la hoz llega más lejos. " .. EFECTOS_NV10.guadana.texto .. ".",
			if nv >= NIVEL_MAX_ARMA
				then string.format("Daño: %d  ·  Hoz: %.0f studs (Máximo)", d1, alc1)
				else string.format("Daño: %d → %d  ·  Hoz: %.1f → %.1f studs", d1, d2, alc1, alc2),
			{ tipo = "arma", id = "GuadanaEspectral", nivel = math.min(NIVEL_MAX_ARMA, nv + 1) }
		))
	end

	return {
		id = "Armas",
		nombre = "ARMAS",
		opciones = opciones,
	}
end

local function seccionArmaduras(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local opciones: { { [string]: any } } = {}
	for _, tipo in ipairs({ "Casco", "Coraza", "Pernera" }) do
		local def = MEJORA_ARMADURA[tipo]
		local nivel = nivelMejoraArmadura(player, tipo)
		local costo = precioMejoraArmadura(player, tipo)
		local alMaximo = nivel >= NIVEL_MAX_REFUERZO
		local mat = if alMaximo then nil else materialMejoraArma(tipo, nivel)
		local tieneMat = not mat or valor(player, mat.campo) >= mat.cantidad
		table.insert(opciones, {
			id = tipo,
			nombre = string.format("Refuerzo de %s · Nv.%d/%d", def.pieza, nivel, NIVEL_MAX_REFUERZO),
			descripcion = "+1 Defensa por nivel con " .. (if tipo == "Casco" then "un casco puesto." elseif tipo == "Coraza" then "una coraza puesta." else "unas perneras puestas."),
			detalleTexto = if alMaximo
				then string.format("Defensa +%d (Máximo)", nivel)
				else string.format("Defensa +%d → +%d", nivel, nivel + 1),
			vista = iconoArmadura(player, tipo),
			costeTexto = textoCosteArma(costo, mat, alMaximo),
			estado = if alMaximo then "AL MÁXIMO"
				elseif oro < costo then "ORO INSUFICIENTE"
				elseif not tieneMat and mat then "FALTA " .. string.upper(mat.nombre)
				else "DISPONIBLE",
			textoBoton = if alMaximo then "MÁXIMO" else "REFORZAR",
			habilitado = not alMaximo and oro >= costo and tieneMat,
		})
	end
	return { id = "Armaduras", nombre = "ARMADURAS", opciones = opciones }
end

local function enviarMenuNPC(player: Player, tipo: string)
	local oro = valorStat(player, "Oro")
	if tipo == "Herrero" then
		local partes: { string } = {
			string.format("Oro: %d", oro),
			string.format("Espada Nv.%d", math.max(1, valor(player, "Afilado"))),
			string.format("Escudo Nv.%d", math.max(1, valor(player, "NivelEscudo"))),
		}
		if valor(player, "TieneMazaPinchos") ~= 0 then
			table.insert(partes, string.format("Maza Nv.%d", math.max(1, valor(player, "NivelMaza"))))
		end
		if valor(player, "TieneHachaVikinga") ~= 0 then
			table.insert(partes, string.format("Hacha Nv.%d", math.max(1, valor(player, "NivelHacha"))))
		end
		if valor(player, "TieneArcoEsqueleto") ~= 0 then
			table.insert(partes, string.format("Arco Nv.%d", math.max(1, valor(player, "NivelArco"))))
		end
		if valor(player, "TieneBaculoAmatista") ~= 0 then
			table.insert(partes, string.format("Báculo Nv.%d", math.max(1, valor(player, "NivelBaculo"))))
		end
		if valor(player, "TieneGuadanaEspectral") ~= 0 then
			table.insert(partes, string.format("Guadaña Nv.%d", math.max(1, valor(player, "NivelGuadana"))))
		end
		table.insert(
			partes,
			string.format("Lingotes %d / Cuarzo %d / Amatista %d", valor(player, "LingoteHierro"), valor(player, "Cuarzo"), valor(player, "Amatista"))
		)

		AbrirMenuNPC:FireClient(player, {
			tipo = "Herrero",
			titulo = "HERRERO · FORJA DE EQUIPO",
			resumen = table.concat(partes, "  ·  "),
			secciones = { seccionArmas(player), seccionArmaduras(player) },
		})
	elseif tipo == "Mercader" then
		AbrirMenuNPC:FireClient(player, {
			tipo = "Mercader",
			titulo = "MERCADER · COMPRA Y VENTA",
			resumen = string.format("Oro: %d  ·  Pociones: %d/%d", oro, valor(player, "Pociones"), MAX_POCIONES),
			secciones = { seccionComprar(player), seccionVender(player) },
		})
	end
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
		Aviso:FireClient(player, "Acércate al NPC para usar el menú")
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