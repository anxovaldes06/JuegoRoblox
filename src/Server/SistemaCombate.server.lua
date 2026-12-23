--!strict
-- Sistema de combate unificado: Arana, Golem, Lobo, Bandidos, Espada y Escudo.
-- El cliente solo envia intenciones (AtacarEnemigo/EscudoEstado/AnimacionCombate); el servidor resuelve todo.
-- Atributos publicados en el Player (se replican a todos los clientes):
--   Bloqueando (bool), EstaminaActual/EstaminaMaxima, CosteVoltereta, AnimTajo (Vector2 seq, variante),
--   AnimMazazo (Vector2 seq, variante), AnimBloqueo (seq), AnimVoltereta (Vector2 seq, tipo).
--
-- Maza con pinchos (2026-12-01): botin del Trol de las Cavernas (PROBABILIDAD_MAZA_TROL = 10% al morir, para
-- quien le dio el ultimo golpe y solo si no la tiene ya; objeto unico con marca Perfil.TieneMazaPinchos, se
-- reentrega al reaparecer). Arma de la barra (Tool "MazaConPinchos", hueco 3 si esta libre) con su propio
-- golpe: dano = (Fuerza + Afilado * 4) * MULTIPLICADOR_MAZA (x2.2, la espada x1), enfriamiento 1.05 s (espada
-- 0.45), 14 de estamina (espada 6), golpe contundente que ignora la mitad de la resistencia del enemigo,
-- empuja mas, aturde 0.55 s y hace tambalear 0.3 s incluso a los pesados (Golems, Trol). Animacion propia
-- (AnimacionCombate.mazazo) y golpe seco: ReaccionCombate lleva arma = "maza".
--
-- Baculo de Amatista (2026-12-05): arma principal a distancia (Tool "BaculoAmatista", la vende el Mago Alfredo en
-- SistemaMago). El cliente (ControlArma) envia LanzarRayoBaculo(puntoApuntado: Vector3). Aqui se valida: baculo en
-- la mano, sin guardia, enfriamiento ENFRIAMIENTO_BACULO (0.75 s) y COSTE_ESTAMINA_BACULO (10). Se publica el
-- atributo AnimBaculo (Vector2 seq, 1) para que los demas clientes animen el lanzamiento y, RETRASO_RAYO despues
-- (cuando el baculo baja apuntando), se busca el objetivo EN EL SERVIDOR con un rayo desde la punta del baculo
-- (Attachment PuntaMagia) hasta ALCANCE_BACULO (35) studs: paredes y terreno lo cortan; si no toca a un enemigo
-- se acepta el enemigo vivo mas cercano a la trayectoria dentro de un pasillo estrecho. El rayo CAE DEL CIELO
-- sobre ese enemigo (o sobre el suelo apuntado si no hay ninguno). Dano magico = Fuerza * MULTIPLICADOR_BACULO +
-- BASE_BACULO, reducido por la resistencia del enemigo. ReaccionCombate { tipo = "rayo", punto } a todos los
-- clientes (ReaccionesCombate dibuja los rayos desde el cielo) y { tipo = "golpe", arma = "baculo" } si impacta.
--
-- (2026-12-09) Botin de los Esqueletos Vikingos (BotinEnemigos crea las Tools):
--   * Hacha Vikinga (Tool "HachaVikinga", TipoArma = "Hacha"): cuerpo a cuerpo con dano (Fuerza + Afilado * 4) * 1.6,
--     enfriamiento 0.75 s, 10 de estamina, ignora un cuarto de la resistencia; animacion propia publicada en
--     AnimHachazo (Vector2 seq, variante) y funda al costado (HachaEnfundada) cuando esta en H1 guardada.
--   * Arco Esqueleto (Tool "ArcoEsqueleto", TipoArma = "Arco"): remote DispararArco(punto) -> validacion,
--     AnimArco y flecha simulada en el servidor (ver "Arco Esqueleto" mas abajo). Dano Fuerza * 1.15 + 10.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ServerScriptService = game:GetService("ServerScriptService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local DatosPrimerJefe = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")) -- (2026-12-23) La Parca y su equipo
-- (2026-12-22) MisionMinero.visiblePara(player, modelo): los Duendes de Esporas solo existen para quien los necesita; ni
-- golpean ni reciben golpes de los demas (para cualquier otro enemigo siempre es true)
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
-- (2026-12-05) Botin especial de las Minas de Amatista (Nucleo de Amatista y Amatista Reluciente)
local BotinEnemigos = require(ServerScriptService:WaitForChild("BotinEnemigos"))
-- (2026-12-09) Buffs de las pociones del Comerciante Clandestino (Estamina / Fuerza / Defensa)
local Pociones = require(ReplicatedStorage:WaitForChild("Pociones"))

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

local AtacarArma = asegurarRemote("AtacarArma")
local AtacarEnemigo = asegurarRemote("AtacarEnemigo")
local EscudoEstado = asegurarRemote("EscudoEstado")
local EscudoFeedback = asegurarRemote("EscudoFeedback")
local Aviso = asegurarRemote("Aviso")
-- Cliente -> servidor: "Tajo" al iniciar la animacion de ataque. El servidor la valida y la publica
-- en el atributo AnimTajo del Player para que los demas clientes la reproduzcan (AnimacionJugadores).
local AnimacionCombateRemote = asegurarRemote("AnimacionCombate")
-- Servidor -> todos los clientes: reacciones visuales de los enemigos (ReaccionesCombate).
--   { tipo = "golpe", modelo, direccion, punto, dano, letal, atacante }   al recibir un espadazo
--   { tipo = "bloqueado", ... }                                        lo envia IAEnemigos al bloquear
local ReaccionCombate = asegurarRemote("ReaccionCombate")
-- Cliente -> servidor (Hotbar, ranura 2): alternar el escudo entre la mano y la espalda.
-- El estado se publica en el atributo EscudoEnMano del Player (true por defecto).
local AlternarEscudo = asegurarRemote("AlternarEscudo")
-- Cliente -> servidor (Baculo de Amatista): punto al que apunta el jugador (Vector3). El servidor traza el rayo.
local LanzarRayoBaculo = asegurarRemote("LanzarRayoBaculo")
-- (2026-12-09) Cliente -> servidor (Arco Esqueleto): punto apuntado (Vector3). El servidor lanza y simula la flecha.
local DispararArco = asegurarRemote("DispararArco")
-- (2026-12-23) Guadana Espectral (recompensa de La Parca, BotinEnemigos). LanzarGuadanaEspectral: cliente -> servidor,
-- punto apuntado (Vector3). Los numeros salen de DatosPrimerJefe.RECOMPENSAS.guadana.
local GUADANA = {
	NOMBRE = "GuadanaEspectral",
	DATOS = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")).RECOMPENSAS.guadana,
	MULTIPLICADOR = 1.6, -- (espada + danoBase) * 1.6: algo menos de ritmo que el hacha, mas dano por golpe
	PENETRACION = 0.35,
	EMPUJE = 22,
	ATURDIDO = 0.38,
	EMPUJE_HOZ = 6, -- la hoz que sale en cada golpe casi no mueve
	ATURDIDO_HOZ = 0.12,
	VARIANTES = 3,
	remoto = asegurarRemote("LanzarGuadanaEspectral"),
	lista = {} :: { [Player]: number }, -- os.clock() en que se puede volver a lanzar
	secuencia = {} :: { [Player]: number },
}

-- Reaccion fisica al espadazo: empujon y micro-aturdimiento (lo respeta IAEnemigos via AturdidoHasta).
local EMPUJE_GOLPE = 16
local ATURDIDO_GOLPE = 0.22

-- (2026-12-09) Rebalanceo de estamina: atacar cuesta algo mas (la regeneracion no empieza hasta RETRASO_REGEN
-- despues del ultimo gasto, asi que encadenar tajos vacia la barra) y defenderse cuesta menos (alzar el escudo
-- y rodar), para premiar bloquear y esquivar frente a atacar sin parar.
local ENFRIAMIENTO_ATAQUE = 0.45
local ALCANCE_MAXIMO = 15
local COSTE_ESTAMINA_ESPADA = 7 -- antes 6
local BONO_AFILADO = 4
local ESPERA_REAPARICION = 12
local VARIANTES_TAJO = 4

-- Maza con pinchos: mas dano y mas lenta que la espada, golpe seco y contundente
local NOMBRE_MAZA = "MazaConPinchos"
local MULTIPLICADOR_MAZA = 2.2 -- sobre el dano de la espada (Fuerza + Afilado * BONO_AFILADO)
local ENFRIAMIENTO_MAZA = 1.05 -- espada 0.45
local ENFRIAMIENTO_ARCO = 0.9 -- disparo con arco (2026-12-09: la animacion dura 0.88 s)
local COSTE_ESTAMINA_MAZA = 15 -- antes 14
local PENETRACION_MAZA = 0.5 -- ignora la mitad de la resistencia del enemigo (golpe contundente)
local EMPUJE_MAZA = 26
local ATURDIDO_MAZA = 0.55
local TAMBALEO_PESADO_MAZA = 0.3 -- los pesados (Golems, Trol) no se empujan, pero el mazazo los hace tambalear
local VARIANTES_MAZAZO = 2
local RANURA_MAZA = 3
local PROBABILIDAD_MAZA_TROL = 0.10 -- se puede forzar en pruebas con el atributo ProbabilidadMazaTrol del script
local TIPO_TROL = "TrolCaverna"

-- Baculo de Amatista: rayos morados a distancia
local NOMBRE_BACULO = "BaculoAmatista"
local ENFRIAMIENTO_BACULO = 0.75
local COSTE_ESTAMINA_BACULO = 12 -- antes 10
local ALCANCE_BACULO = 35 -- studs desde la punta del baculo (2026-12-05: recortado de 55)
local PASILLO_BACULO = 2.2 -- radio minimo del pasillo de tolerancia alrededor del rayo
local RETRASO_RAYO = 0.32 -- s desde el aviso hasta que cae el rayo (AnimacionCombate: 0.65 * 0.5, baculo abajo)
local MULTIPLICADOR_BACULO = 1.25 -- sobre la Fuerza
local BASE_BACULO = 12 -- dano magico base
local DISTANCIA_PUNTA_MAXIMA = 8 -- la punta del baculo no puede estar mas lejos del jugador (antitrampas)

-- (2026-12-09) Hacha Vikinga (botin del Esqueleto Guerrero, BotinEnemigos): entre la espada y la maza
local NOMBRE_HACHA = "HachaVikinga"
local MULTIPLICADOR_HACHA = 1.6 -- sobre el dano de la espada (espada x1, maza x2.2)
local ENFRIAMIENTO_HACHA = 0.75 -- espada 0.45, maza 1.05
local COSTE_ESTAMINA_HACHA = 10 -- espada 6, maza 14
local PENETRACION_HACHA = 0.25 -- ignora un cuarto de la resistencia (maza la mitad)
local EMPUJE_HACHA = 20
local ATURDIDO_HACHA = 0.35
local VARIANTES_HACHAZO = 2

-- (2026-12-09) Arco Esqueleto (botin del Esqueleto Arquero): flechas reales simuladas en el servidor
local NOMBRE_ARCO = "ArcoEsqueleto"
local COSTE_ESTAMINA_ARCO = 8
local ALCANCE_ARCO = 70 -- studs de recorrido maximo de la flecha
local VELOCIDAD_FLECHA = 110 -- studs/s
local GRAVEDAD_FLECHA = 22 -- studs/s^2 (parabola suave; se compensa al apuntar)
local RETRASO_FLECHA = 0.63 -- s hasta la suelta (AnimacionCombate: DURACION_DISPARO_ARCO 0.88 * FRACCION_SUELTA 0.72)
local MULTIPLICADOR_ARCO = 1.15 -- sobre la Fuerza
local BASE_ARCO = 10
local RADIO_FLECHA = 1.1 -- tolerancia alrededor de la raiz del enemigo (modelos finos, latencia)
local DISTANCIA_ARCO_MAXIMA = 8 -- el punto de salida no puede estar mas lejos del jugador (antitrampas)

-- Escudo: bloquea el 100% del dano de UN golpe por uso.
-- Estamina (2026-11-28): alzar el escudo tiene un coste inicial y, mientras sigue alzado, drena estamina
-- de forma progresiva (el drenaje crece con el tiempo que lleva en guardia). Si la estamina llega a 0 la
-- guardia se rompe: el escudo baja solo y entra en un enfriamiento largo. La voltereta tambien cuesta.
-- Tras cualquier gasto la regeneracion espera RETRASO_REGEN antes de empezar.
local REGEN_ESTAMINA_SEG = 16 -- antes 14
local RETRASO_REGEN = 0.75 -- s sin regenerar despues de gastar estamina (antes 0.8)
local COSTE_ACTIVACION_ESCUDO = 15 -- se paga al alzar el escudo (-1 por nivel de escudo, minimo 9; antes 18/10)
local COSTE_ACTIVACION_MINIMO = 9
local DRENAJE_ESCUDO_BASE = 8 -- estamina/s al empezar la guardia (antes 9)
local DRENAJE_ESCUDO_RAMPA = 6 -- estamina/s que se suman por cada segundo en guardia
local DRENAJE_ESCUDO_MAXIMO = 26 -- tope del drenaje (estamina/s; antes 28)
local COOLDOWN_TRAS_BLOQUEO = 2.0 -- tras absorber un golpe
local COOLDOWN_TRAS_GUARDIA = 1.0 -- tras bajar el escudo (soltar la tecla) sin haber bloqueado
local COOLDOWN_GUARDIA_ROTA = 2.5 -- tras agotar la estamina con el escudo alzado
local COSTE_VOLTERETA = 18 -- estamina por voltereta (el cliente no rueda si no llega; antes 20)

-- Vida, dano, resistencia y recompensas de cada enemigo: ReplicatedStorage.ConfigEnemigos
-- (curva Duende -> Bandido -> Arana -> Lobo -> Golem de Cuarzo).
-- Valores si el modelo no es de ningun tipo conocido (no deberia ocurrir):
local RECOMPENSA_DESCONOCIDO = { xp = 40, oro = 21, danoBase = 23 }

local plantillaEspada = ServerStorage:FindFirstChild("Espada")
local golpeReciente: { [Player]: number } = {}

-- Plantilla de la Maza con pinchos (en memoria, no se crea nada en ServerStorage). Lleva una copia del
-- LocalScript ControlArma de la Espada, que detecta TipoArma = "Maza" y usa los mazazos.
local plantillaMaza: Tool = Instance.new("Tool")
plantillaMaza.Name = NOMBRE_MAZA
ModelosEquipo.aplicarMaza(plantillaMaza) -- Handle, VisualMaza, ToolTip, TipoArma = "Maza", CanBeDropped = false
plantillaMaza:SetAttribute("Ranura", RANURA_MAZA)
ObjetosUnicos.registrarPlantilla(plantillaMaza) -- (2026-12-06) para el almacen de Paco
do
	local control = plantillaEspada and plantillaEspada:FindFirstChild("ControlArma")
	if control then
		control:Clone().Parent = plantillaMaza
	else
		warn("[SistemaCombate] ServerStorage.Espada no tiene ControlArma: la Maza con pinchos no podra atacar")
	end
end

type DatosEscudo = {
	bloqueando: boolean,
	estamina: number,
	maxEstamina: number,
	cooldownHasta: number, -- os.clock() a partir del cual se puede volver a alzar
	cooldownTotal: number, -- duracion del ultimo enfriamiento (para la barra del HUD)
	guardiaDesde: number, -- os.clock() en que se alzo la guardia actual (0 = bajada)
	regenDesde: number, -- os.clock() a partir del cual la estamina vuelve a regenerarse
	ultimoTajo: number,
	seqTajo: number,
	seqMazazo: number,
	seqHachazo: number,
	seqArco: number,
	seqBaculo: number,
	seqBloqueo: number,
}
local estadosEscudo: { [Player]: DatosEscudo } = {}
-- (2026-12-09) Dueno de cada estado, para aplicar el buff de la Pocion de Reduccion de Estamina en cualquier
-- gasto (tajos, mazazos, rayos, flechas, escudo alzado y su drenaje, voltereta): ver gastarEstamina.
local jugadorDeEstado: { [DatosEscudo]: Player } = setmetatable({}, { __mode = "k" }) :: any

local prototipos = ServerStorage:FindFirstChild("PrototiposEnemigos")
if not prototipos then
	prototipos = Instance.new("Folder")
	prototipos.Name = "PrototiposEnemigos"
	prototipos.Parent = ServerStorage
end

local enemigosActivos: { [Model]: boolean } = {}
local contadorPrototipos = 0
-- (2026-12-12) Munecos de prueba (Model -> HitboxMuneco): ver la seccion "Muneco de prueba"
local munecosPrueba: { [Model]: BasePart } = {}
local MUNECO = ConfigEnemigos.MUNECO_PRUEBA

local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Defensa con la que se mitiga el dano: Perfil.Defensa (minimo 1) + la armadura equipada en A1..A3
-- (atributo DefensaArmadura que publica SistemaInventario: Coraza de Cuarzo 5 > Casco 3 > Perneras 2).
-- La formula esta en ReplicatedStorage.Progresion.mitigacion (la misma que ensena el panel de atributos)
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))

local function defensaTotal(player: Player): number
	local extra = player:GetAttribute("DefensaArmadura")
	local armadura = if type(extra) == "number" then math.max(0, extra) else 0
	return math.max(1, valorPerfil(player, "Defensa")) + armadura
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
		v.Value += cantidad
	end
end

-- Estado unico de Estamina/Bloqueo: lo usan la espada, el escudo y el dano recibido.
local function maxEstamina(player: Player): number
	return Progresion.estaminaMaxima(valorPerfil(player, "Estamina"))
end

local function obtenerEstado(player: Player): DatosEscudo
	local e = estadosEscudo[player]
	if e then
		e.maxEstamina = maxEstamina(player)
		return e
	end
	local maxE = maxEstamina(player)
	e = {
		bloqueando = false,
		estamina = maxE,
		maxEstamina = maxE,
		cooldownHasta = 0,
		cooldownTotal = 0,
		guardiaDesde = 0,
		regenDesde = 0,
		ultimoTajo = 0,
		seqTajo = 0,
		seqMazazo = 0,
		seqHachazo = 0,
		seqArco = 0,
		seqBaculo = 0,
		seqBloqueo = 0,
	}
	estadosEscudo[player] = e
	jugadorDeEstado[e] = player
	return e
end

-- El nivel del escudo (Herreria) acorta el enfriamiento y abarata alzarlo.
local function nivelEscudoDe(player: Player): number
	return math.max(1, valorPerfil(player, "NivelEscudo"))
end

local function costeActivacion(player: Player): number
	return math.max(COSTE_ACTIVACION_MINIMO, COSTE_ACTIVACION_ESCUDO - (nivelEscudoDe(player) - 1))
end

-- Drenaje del escudo alzado (estamina/s) tras `segundos` en guardia. Crece linealmente desde
-- DRENAJE_ESCUDO_BASE hasta DRENAJE_ESCUDO_MAXIMO; cada nivel de escudo lo reduce un 5% (hasta -30%).
local function drenajeEscudo(player: Player, segundos: number): number
	local bruto = math.min(DRENAJE_ESCUDO_MAXIMO, DRENAJE_ESCUDO_BASE + DRENAJE_ESCUDO_RAMPA * math.max(0, segundos))
	local factor = math.max(0.7, 1 - (nivelEscudoDe(player) - 1) * 0.05)
	return bruto * factor
end

-- Coste real de una accion para el jugador (con la Pocion de Reduccion de Estamina, x0.6). Usarlo tambien en
-- las comprobaciones "estamina < coste" para que cuadren con lo que se cobra.
local function costeEstaminaReal(player: Player, base: number): number
	return base * Pociones.factorCosteEstamina(player)
end

-- Gasta estamina (sin bajar de 0) y retrasa la regeneracion. `cantidad` es el coste BASE: el buff de
-- estamina se aplica aqui.
local function gastarEstamina(e: DatosEscudo, cantidad: number)
	local dueno = jugadorDeEstado[e]
	local real = if dueno then costeEstaminaReal(dueno, cantidad) else cantidad
	e.estamina = math.max(0, e.estamina - real)
	e.regenDesde = os.clock() + RETRASO_REGEN
end

local function duracionCooldown(player: Player, base: number): number
	local factor = math.max(0.6, 1 - (nivelEscudoDe(player) - 1) * 0.06)
	return base * factor
end

-- Convierte un instante de os.clock() a tiempo de servidor (workspace:GetServerTimeNow) para el cliente.
local function aTiempoServidor(instante: number): number
	return Workspace:GetServerTimeNow() + (instante - os.clock())
end

local function sincronizar(player: Player, evento: string?)
	local e = obtenerEstado(player)
	local ahora = os.clock()
	player:SetAttribute("Bloqueando", e.bloqueando)
	player:SetAttribute("EstaminaActual", math.floor(e.estamina))
	player:SetAttribute("EstaminaMaxima", e.maxEstamina)
	-- El escudo detallado conserva sus materiales; al bloquear solo se activa su resplandor.
	local escudo = player.Character and player.Character:FindFirstChild("EscudoEquipado")
	if escudo then
		local resplandor = escudo:FindFirstChild("Resplandor")
		if resplandor and resplandor:IsA("Highlight") then
			resplandor.Enabled = e.bloqueando
		end
	end
	EscudoFeedback:FireClient(player, {
		bloqueando = e.bloqueando,
		estamina = e.estamina,
		maxEstamina = e.maxEstamina,
		enCooldown = ahora < e.cooldownHasta,
		listoEn = aTiempoServidor(e.cooldownHasta),
		cooldownTotal = e.cooldownTotal,
		-- Drenaje de la guardia para el HUD: el cliente lo calcula en vivo con
		-- min(drenajeMax, drenajeBase + drenajeRampa * segundosEnGuardia) desde guardiaDesde (tiempo de servidor)
		guardiaDesde = if e.bloqueando then aTiempoServidor(e.guardiaDesde) else 0,
		-- (2026-12-09) Con la Pocion de Reduccion de Estamina los costes y el drenaje que se ven son los reales
		drenajeBase = costeEstaminaReal(player, drenajeEscudo(player, 0)),
		drenajeRampa = costeEstaminaReal(player, drenajeEscudo(player, 1) - drenajeEscudo(player, 0)),
		drenajeMax = costeEstaminaReal(player, drenajeEscudo(player, math.huge)),
		costeActivacion = math.ceil(costeEstaminaReal(player, costeActivacion(player))),
		costeVoltereta = math.ceil(costeEstaminaReal(player, COSTE_VOLTERETA)),
		evento = evento,
	})
end

-- Baja la guardia y arranca el enfriamiento del escudo.
local function bajarGuardia(player: Player, e: DatosEscudo, cooldownBase: number, evento: string)
	e.bloqueando = false
	e.guardiaDesde = 0
	e.cooldownTotal = duracionCooldown(player, cooldownBase)
	e.cooldownHasta = os.clock() + e.cooldownTotal
	sincronizar(player, evento)
end

-- Si el escudo esta alzado absorbe el 100% del golpe y se baja (un bloqueo por uso).
-- Devuelve (dano restante, bloqueado, guardiaRota). guardiaRota se mantiene por compatibilidad con
-- IAEnemigos / FeedbackDano: la guardia solo se rompe al agotar la estamina con el escudo alzado
-- (bucle de estamina), y entonces ya no hay escudo que bloquee el golpe.
local function aplicarDanoConEscudo(player: Player, danoBruto: number): (number, boolean, boolean)
	local e = obtenerEstado(player)
	if not e.bloqueando then
		return danoBruto, false, false
	end
	e.seqBloqueo += 1
	player:SetAttribute("AnimBloqueo", e.seqBloqueo)
	bajarGuardia(player, e, COOLDOWN_TRAS_BLOQUEO, "bloqueo_exitoso")
	return 0, true, false
end

-- Arma principal en la mano: "espada", "maza", "baculo" (a distancia) o nil (enfundada / otra herramienta).
local function armaEnMano(player: Player): string?
	local character = player.Character
	if not character then
		return nil
	end
	if plantillaEspada and character:FindFirstChild(plantillaEspada.Name) then
		return "espada"
	end
	local maza = character:FindFirstChild(NOMBRE_MAZA)
	if maza and maza:IsA("Tool") then
		return "maza"
	end
	local baculo = character:FindFirstChild(NOMBRE_BACULO)
	if baculo and baculo:IsA("Tool") then
		return "baculo"
	end
	-- (2026-12-09) Botin de los esqueletos vikingos
	local hacha = character:FindFirstChild(NOMBRE_HACHA)
	if hacha and hacha:IsA("Tool") then
		return "hacha"
	end
	local arco = character:FindFirstChild(NOMBRE_ARCO)
	if arco and arco:IsA("Tool") then
		return "arco"
	end
	local guadana = character:FindFirstChild(GUADANA.NOMBRE)
	if guadana and guadana:IsA("Tool") then
		return "guadana"
	end
	return nil
end

-- Dano BASE de cada arma (sin buffs). Usar danoDe(), que aplica la Pocion de Aumento de Fuerza.
local function danoBaseDe(player: Player, arma: string?): number
	local fuerza = math.max(10, valorStat(player, "Fuerza"))
	local espada = fuerza + valorPerfil(player, "Afilado") * BONO_AFILADO
	if arma == "maza" then
		-- Mejora de la Maza en la Herrería (Perfil.NivelMaza): +BONO_AFILADO por nivel, antes del x2.2
		local maza = espada + (math.max(1, valorPerfil(player, "NivelMaza")) - 1) * BONO_AFILADO
		return math.floor(maza * MULTIPLICADOR_MAZA + 0.5)
	elseif arma == "baculo" then
		-- Dano magico: Fuerza escalada + base + mejora de Herreria (NivelBaculo)
		local bonoBaculo = (math.max(1, valorPerfil(player, "NivelBaculo")) - 1) * BONO_AFILADO
		return math.floor(fuerza * MULTIPLICADOR_BACULO + BASE_BACULO + bonoBaculo + 0.5)
	elseif arma == "hacha" then
		-- (2026-12-09) Hacha Vikinga: base de la espada (Fuerza + Afilado) + mejora de Herreria (NivelHacha), x1.6
		local hacha = espada + (math.max(1, valorPerfil(player, "NivelHacha")) - 1) * BONO_AFILADO
		return math.floor(hacha * MULTIPLICADOR_HACHA + 0.5)
	elseif arma == "arco" then
		-- (2026-12-09) Flecha del Arco Esqueleto: Fuerza escalada + base + mejora de Herreria (NivelArco)
		local bonoArco = (math.max(1, valorPerfil(player, "NivelArco")) - 1) * BONO_AFILADO
		return math.floor(fuerza * MULTIPLICADOR_ARCO + BASE_ARCO + bonoArco + 0.5)
	elseif arma == "guadana" then
		-- mejora de Herreria (NivelGuadana), como la maza y el hacha
		local bono = (math.max(1, valorPerfil(player, "NivelGuadana")) - 1) * BONO_AFILADO
		return math.floor((espada + GUADANA.DATOS.danoBase + bono) * GUADANA.MULTIPLICADOR + 0.5)
	elseif arma == "espada" then
		return espada
	end
	return fuerza
end

-- (2026-12-09) Dano que hace el jugador con `arma`, con el buff de la Pocion de Aumento de Fuerza (x1.25)
local function danoDe(player: Player, arma: string?): number
	local base = danoBaseDe(player, arma)
	local factor = Pociones.factorDano(player)
	if factor == 1 then
		return base
	end
	return math.max(1, math.floor(base * factor + 0.5))
end

-- (Mejoras de Herreria) Bonos unicos por arma segun su nivel (1..10)
local function costeEstaminaEspada(player: Player): number
	local nv = math.max(1, valorPerfil(player, "Afilado"))
	return math.max(4, COSTE_ESTAMINA_ESPADA - (nv - 1) * 0.3)
end

local function aturdidoMaza(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelMaza"))
	return ATURDIDO_MAZA + (nv - 1) * 0.05
end

local function tambaleoMaza(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelMaza"))
	return TAMBALEO_PESADO_MAZA + (nv - 1) * 0.03
end

local function penetracionHacha(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelHacha"))
	return math.min(0.65, PENETRACION_HACHA + (nv - 1) * 0.04)
end

local function costeEstaminaArco(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelArco"))
	return math.max(4.5, COSTE_ESTAMINA_ARCO - (nv - 1) * 0.35)
end

local function velocidadFlecha(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelArco"))
	return VELOCIDAD_FLECHA + (nv - 1) * 6
end

local function alcanceBaculo(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelBaculo"))
	return ALCANCE_BACULO + (nv - 1) * 2
end

local function costeEstaminaBaculo(player: Player): number
	local nv = math.max(1, valorPerfil(player, "NivelBaculo"))
	return math.max(7.5, COSTE_ESTAMINA_BACULO - (nv - 1) * 0.4)
end

--------------------------------------------------------------------------------
-- Enfundado: escudo en la espalda y espada en la cintura
--------------------------------------------------------------------------------
-- El escudo no es una Tool (se lleva a la vez que la espada): la ranura 2 de la Hotbar lo alterna
-- entre la mano izquierda (EscudoEquipado, se puede alzar con F) y la espalda (EscudoEnfundado).
-- Las armas principales si son Tools: la del hueco 1, guardada, se ve enfundada en el costado; las demas
-- quedan en su ranura de la mochila del inventario sin dibujarse.

local ENFRIAMIENTO_ALTERNAR_ESCUDO = 0.4
local ultimoAlternarEscudo: { [Player]: number } = {}

-- Offsets respecto a los Attachments del rig (R15) o al Torso (R6). Ejes del Part0: X derecha,
-- Y arriba, -Z delante. La hoja de la espada va a lo largo de +Y de su Handle y el escudo mira a -Z.
local FUNDA_ESCUDO_R15 = CFrame.new(0, -0.05, 0.36) * CFrame.Angles(0, math.pi, math.rad(-6))
local FUNDA_ESCUDO_R6 = CFrame.new(0, 0.1, 0.86) * CFrame.Angles(0, math.pi, math.rad(-6))

local function escudoEnMano(player: Player): boolean
	return player:GetAttribute("EscudoEnMano") ~= false
end

-- Pieza del cuerpo y C0 de la junta: se usa el Attachment pedido si existe (respeta la escala del avatar).
local function anclajeCuerpo(character: Model, parteR15: string, adjunto: string, offR15: CFrame, offR6: CFrame): (BasePart?, CFrame)
	local parte = character:FindFirstChild(parteR15)
	if parte and parte:IsA("BasePart") then
		local att = parte:FindFirstChild(adjunto)
		local base = if att and att:IsA("Attachment") then att.CFrame else CFrame.identity
		return parte, base * offR15
	end
	local torso = character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso, offR6
	end
	return nil, CFrame.identity
end

-- Suelda un modelo enfundado al cuerpo con un Motor6D (no lo usa ningun Animator: nombre propio).
local function soldarAlCuerpo(modelo: Model, parte: BasePart, c0: CFrame, nombreJunta: string)
	local raiz = modelo.PrimaryPart :: BasePart
	modelo:PivotTo(parte.CFrame * c0)
	local junta = Instance.new("Motor6D")
	junta.Name = nombreJunta
	junta.Part0 = parte
	junta.Part1 = raiz
	junta.C0 = c0
	junta.C1 = CFrame.identity
	junta.Parent = raiz
end

local function esperarParte(character: Model, nombres: { string }): BasePart?
	for _ = 1, 50 do
		for _, n in ipairs(nombres) do
			local p = character:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				return p
			end
		end
		if not character.Parent then
			return nil
		end
		task.wait(0.1)
	end
	return nil
end

-- Escudo en la espalda (UpperTorso / BodyBackAttachment)
local function enfundarEscudo(player: Player, character: Model)
	if not esperarParte(character, { "UpperTorso", "Torso" }) then
		return
	end
	local parte, c0 = anclajeCuerpo(character, "UpperTorso", "BodyBackAttachment", FUNDA_ESCUDO_R15, FUNDA_ESCUDO_R6)
	if not parte then
		return
	end
	local modelo = ModelosEquipo.crearEscudoEnfundado(math.max(1, valorPerfil(player, "NivelEscudo")))
	if not modelo.PrimaryPart then
		modelo:Destroy()
		return
	end
	soldarAlCuerpo(modelo, parte, c0, "FundaEscudo")
	local duplicado = character:FindFirstChild("EscudoEnfundado")
	if duplicado then
		duplicado:Destroy()
	end
	modelo.Parent = character
end

-- (2026-12-04, noche) Funda del costado izquierdo: SOLO el arma principal del hueco 1 cuando el jugador la
-- guarda (Tool en la Backpack). Las armas que estan en la mochila del inventario no se dibujan.
local FUNDA_ESPADA_R15 = CFrame.new(-1.05, 0.35, -0.1) * CFrame.Angles(math.rad(148), 0, math.rad(12))
local FUNDA_ESPADA_R6 = CFrame.new(-1.15, -0.4, -0.05) * CFrame.Angles(math.rad(148), 0, math.rad(12))
local FUNDA_MAZA_R15 = CFrame.new(-1.02, 0.42, -0.02) * CFrame.Angles(math.rad(160), 0, math.rad(26))
local FUNDA_MAZA_R6 = CFrame.new(-1.12, -0.35, 0.02) * CFrame.Angles(math.rad(160), 0, math.rad(26))

local function armaDelHueco1(player: Player): string?
	local datos = player:FindFirstChild("InventarioDatos")
	local h1 = datos and datos:GetAttribute("H1")
	return if type(h1) == "string" and h1 ~= "" then h1 else nil
end

local function actualizarEspadaEnfundada(player: Player)
	local character = player.Character
	if not character then
		return
	end
	for _, nombre in ipairs({ "EspadaEnfundada", "MazaEnfundada", "BaculoEnfundado", "HachaEnfundada", "GuadanaEnfundada" }) do
		local previa = character:FindFirstChild(nombre)
		if previa then
			previa:Destroy()
		end
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not hum or hum.Health <= 0 or not mochila then
		return
	end
	-- Solo se enfunda el arma del HUECO 1 cuando no esta en la mano (Maza en H1 guardada -> Maza al costado).
	-- Un arma que esta en la mochila del inventario (fuera de H1) no se dibuja sobre el personaje.
	local h1 = armaDelHueco1(player) or (plantillaEspada and plantillaEspada.Name)
	for _, datosArma in ipairs({
		{ nombre = plantillaEspada and plantillaEspada.Name, crear = ModelosEquipo.crearEspadaEnfundada, funda = "FundaEspada", r15 = FUNDA_ESPADA_R15, r6 = FUNDA_ESPADA_R6 },
		{ nombre = NOMBRE_MAZA, crear = ModelosEquipo.crearMazaEnfundada, funda = "FundaMaza", r15 = FUNDA_MAZA_R15, r6 = FUNDA_MAZA_R6 },
		-- (2026-12-09) Hacha Vikinga en H1 guardada: al costado como la Maza
		{ nombre = NOMBRE_HACHA, crear = ModelosEquipo.crearHachaEnfundada, funda = "FundaHacha", r15 = FUNDA_MAZA_R15, r6 = FUNDA_MAZA_R6 },
		-- (2026-12-23) Guadana Espectral: cruzada a la espalda, con la hoja por encima del hombro izquierdo
		{
			nombre = GUADANA.NOMBRE,
			crear = ModelosEquipo.crearGuadanaEnfundada,
			funda = "FundaGuadana",
			r15 = CFrame.new(0, -0.35, 0.3) * CFrame.Angles(0, 0, math.rad(-32)) * CFrame.Angles(0, math.rad(90), 0),
			r6 = CFrame.new(0, -0.2, 0.8) * CFrame.Angles(0, 0, math.rad(-32)) * CFrame.Angles(0, math.rad(90), 0),
			espalda = true,
		},
		-- (2026-12-05) El Baculo de Amatista NO se dibuja enfundado: guardado no se ve sobre el personaje
		-- (2026-12-09) Tampoco el Arco Esqueleto
	}) do
		if datosArma.nombre and datosArma.nombre == h1 then
			local tool = mochila:FindFirstChild(datosArma.nombre)
			if tool and tool:IsA("Tool") then
				local parte, c0 = anclajeCuerpo(
					character,
					if datosArma.espalda then "UpperTorso" else "LowerTorso",
					if datosArma.espalda then "BodyBackAttachment" else "WaistCenterAttachment",
					datosArma.r15,
					datosArma.r6
				)
				local modelo = parte and datosArma.crear(tool)
				if modelo and modelo.PrimaryPart then
					soldarAlCuerpo(modelo, parte, c0, datosArma.funda)
					modelo.Parent = character
				elseif modelo then
					modelo:Destroy()
				end
			end
		end
	end
end

-- Escudo heraldico detallado (ModelosEquipo) unido a la mano izquierda con un Motor6D "AgarreEscudo".
-- Cada cliente (AnimacionCombate) anima ese Motor6D y el brazo para la guardia; aqui solo se construye.
-- Posicion de reposo (ejes de la mano: X derecha, Y arriba, -Z delante): centrado sobre el antebrazo,
-- con la cara mirando hacia fuera y al frente. Antes iba a -0.55 en X y girado 55 grados, demasiado
-- separado del brazo (sobresalia por el costado); ahora el asa queda pegada al antebrazo (~0.16 studs)
-- y el escudo cubre el costado sin despegarse del cuerpo.
-- Si el jugador lo tiene enfundado (EscudoEnMano = false) se coloca en la espalda.
local ESCUDO_REPOSO_R15 = CFrame.new(-0.36, 0.8, -0.06) * CFrame.Angles(0, math.rad(40), 0)
local ESCUDO_REPOSO_R6 = CFrame.new(-0.45, 0.1, -0.05) * CFrame.Angles(0, math.rad(40), 0)
local function equiparEscudoVisual(player: Player, character: Model)
	for _, nombre in ipairs({ "EscudoEquipado", "EscudoEnfundado" }) do
		local previo = character:FindFirstChild(nombre)
		if previo then
			previo:Destroy()
		end
	end

	-- (2026-12-04, noche) El escudo heraldico virtual solo se dibuja (en la mano o en la espalda) si es el que
	-- ocupa el hueco 2 en este momento. Si el jugador puso otro escudo en H2, este queda en el inventario.
	local datos = player:FindFirstChild("InventarioDatos")
	local enHueco2 = datos and datos:GetAttribute("H2")
	if type(enHueco2) == "string" and enHueco2 ~= "" and enHueco2 ~= "Escudo" then
		return
	end

	if not escudoEnMano(player) then
		enfundarEscudo(player, character)
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local r15 = humanoid.RigType == Enum.HumanoidRigType.R15

	-- Las extremidades pueden tardar unos instantes en existir al reaparecer
	local mano = esperarParte(character, { if r15 then "LeftHand" else "Left Arm" })
	if not mano or not character.Parent or not escudoEnMano(player) then
		return
	end

	local nivelEscudo = math.max(1, valorPerfil(player, "NivelEscudo"))
	local modelo = ModelosEquipo.construirEscudo(nivelEscudo)
	modelo.Name = "EscudoEquipado"
	local raiz = modelo.PrimaryPart
	if not raiz then
		modelo:Destroy()
		return
	end

	local reposo = if r15 then ESCUDO_REPOSO_R15 else ESCUDO_REPOSO_R6
	modelo:PivotTo(mano.CFrame * reposo)

	local agarre = Instance.new("Motor6D")
	agarre.Name = "AgarreEscudo"
	agarre.Part0 = mano
	agarre.Part1 = raiz
	agarre.C0 = reposo
	agarre.C1 = CFrame.identity
	agarre:SetAttribute("C0Reposo", reposo)
	agarre.Parent = raiz

	-- Otra llamada pudo crear un escudo mientras esperabamos: nos quedamos solo con el ultimo
	for _, nombre in ipairs({ "EscudoEquipado", "EscudoEnfundado" }) do
		local duplicado = character:FindFirstChild(nombre)
		if duplicado then
			duplicado:Destroy()
		end
	end
	modelo.Parent = character
end

local function nivelEspada(player: Player): number
	return math.max(1, valorPerfil(player, "Afilado"))
end

-- Reconstruye el aspecto de la Espada (Mochila y Personaje) cuando sube el nivel de Afilado.
local function actualizarVisualEspada(player: Player)
	if not plantillaEspada then
		return
	end
	local nivel = nivelEspada(player)
	local nombreEspada = plantillaEspada.Name
	local function revisar(contenedor: Instance?)
		if not contenedor then
			return
		end
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") and t.Name == nombreEspada then
				ModelosEquipo.aplicarEspada(t, nivel)
			end
		end
	end
	revisar(player:FindFirstChildOfClass("Backpack"))
	revisar(player.Character)
	actualizarEspadaEnfundada(player) -- la copia de la cintura tambien cambia de aspecto
end

-- Efectos visuales unicos por arma al alcanzar Nivel 5 (sutil) y Nivel 10 (maximo con luz)
type ConfigParticula = {
	campo: string,
	colorA: Color3,
	colorB: Color3,
	luz: Color3,
	aceleracion: Vector3,
	velocidad: NumberRange,
}

local EFECTOS_ARMA: { [string]: ConfigParticula } = {
	-- (2026-12-10) Espada electrica: chispas azules por TODA la hoja y rayos que la envuelven (ver rayosEspada)
	Espada = {
		campo = "Afilado",
		colorA = Color3.fromRGB(110, 190, 255),
		colorB = Color3.fromRGB(225, 245, 255),
		luz = Color3.fromRGB(110, 185, 255),
		aceleracion = Vector3.new(0, 0.6, 0),
		velocidad = NumberRange.new(0.2, 0.7),
	},
	MazaConPinchos = {
		campo = "NivelMaza",
		colorA = Color3.fromRGB(255, 115, 35),
		colorB = Color3.fromRGB(255, 200, 60),
		luz = Color3.fromRGB(255, 110, 30),
		aceleracion = Vector3.new(0, 3.2, 0),
		velocidad = NumberRange.new(0.6, 1.6),
	},
	HachaVikinga = {
		campo = "NivelHacha",
		colorA = Color3.fromRGB(130, 220, 255),
		colorB = Color3.fromRGB(225, 248, 255),
		luz = Color3.fromRGB(120, 210, 255),
		aceleracion = Vector3.new(0, -1.2, 0),
		velocidad = NumberRange.new(0.5, 1.3),
	},
	ArcoEsqueleto = {
		campo = "NivelArco",
		colorA = Color3.fromRGB(90, 245, 185),
		colorB = Color3.fromRGB(210, 255, 235),
		luz = Color3.fromRGB(80, 235, 175),
		aceleracion = Vector3.new(0, 1.0, 0),
		velocidad = NumberRange.new(0.3, 0.9),
	},
	BaculoAmatista = {
		campo = "NivelBaculo",
		colorA = Color3.fromRGB(185, 85, 255),
		colorB = Color3.fromRGB(235, 190, 255),
		luz = Color3.fromRGB(180, 80, 255),
		aceleracion = Vector3.new(0, 2.0, 0),
		velocidad = NumberRange.new(0.5, 1.4),
	},
	GuadanaEspectral = {
		campo = "NivelGuadana",
		colorA = Color3.fromRGB(150, 60, 255),
		colorB = Color3.fromRGB(230, 180, 255),
		luz = Color3.fromRGB(165, 70, 255),
		aceleracion = Vector3.new(0, 1.6, 0),
		velocidad = NumberRange.new(0.4, 1.2),
	},
}

-- (2026-12-10) Soportes de los efectos de nivel: los Attachments "PuntaArma" / "PuntaArmaB" que ModelosEquipo deja en
-- el FILO o la PUNTA de cada arma (punta de la hoja, centro de la cabeza de la maza, filo del hacha, puntas de las
-- palas del arco); el Baculo usa su "PuntaMagia" (punta del cristal). Antes colgaban del Handle (el puno) y el Arco,
-- sin Handle, no tenia ninguno. El Handle solo queda como ultimo recurso para Tools antiguas.
local function soportesEfectos(tool: Tool): { Instance }
	local lista: { Instance } = {}
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("Attachment") and (d.Name == "PuntaArma" or d.Name == "PuntaArmaB") then
			table.insert(lista, d)
		end
	end
	if #lista == 0 then
		local soporte = tool:FindFirstChild("PuntaMagia", true) or tool:FindFirstChild("Handle")
		if soporte then
			table.insert(lista, soporte)
		end
	end
	return lista
end

-- (2026-12-10) Rayos azules que envuelven la hoja de la Espada: anclajes en zigzag a los dos lados de la hoja (de la
-- base a la punta) unidos por Beams curvos que pasan por delante y por detras del filo. El servidor solo los crea
-- (etiqueta "RayoArma"); cada cliente los hace chisporrotear (AnimacionCombate: curva y parpadeo al azar).
local CollectionService = game:GetService("CollectionService")
local ETIQUETA_RAYO = "RayoArma"

local function rayosEspada(hoja: BasePart, cfg: ConfigParticula, esMaximo: boolean)
	local alto = hoja.Size.Y
	local medio = hoja.Size.X / 2 + 0.05
	local puntos = if esMaximo then 9 else 6
	local anclas: { Attachment } = {}
	for i = 0, puntos - 1 do
		local t = i / (puntos - 1)
		local a = Instance.new("Attachment")
		a.Name = "AnclaRayo"
		-- eje X del Attachment (direccion de la curva del Beam) = grosor de la hoja: el arco rodea el filo
		a.CFrame = CFrame.fromMatrix(Vector3.new((if i % 2 == 0 then -1 else 1) * medio, alto * (-0.46 + 1.0 * t), 0), Vector3.zAxis, Vector3.yAxis)
		a.Parent = hoja
		table.insert(anclas, a)
	end
	local function rayo(a0: Attachment, a1: Attachment, curva: number, ancho: number)
		local b = Instance.new("Beam")
		b.Name = "RayoNivelArma"
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.CurveSize0 = curva
		b.CurveSize1 = -curva
		b.Segments = 12
		b.Width0 = ancho
		b.Width1 = ancho * 0.5
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Color = ColorSequence.new(cfg.colorB, cfg.colorA)
		b.Transparency = NumberSequence.new(0.05)
		b.Parent = hoja
		CollectionService:AddTag(b, ETIQUETA_RAYO)
	end
	for i = 1, #anclas - 1 do
		rayo(anclas[i], anclas[i + 1], if i % 2 == 0 then 0.3 else -0.3, if esMaximo then 0.06 else 0.045)
	end
	if esMaximo then
		-- segunda espiral, mas fina y saltando de dos en dos, para que el rayo envuelva la hoja entera
		for i = 1, #anclas - 2, 2 do
			rayo(anclas[i], anclas[i + 2], if i % 4 == 1 then 0.45 else -0.45, 0.035)
		end
	end
end

local function aplicarParticulasTool(tool: Tool, nivel: number)
	local cfg = EFECTOS_ARMA[tool.Name]
	if not cfg then
		return
	end
	-- Restos de efectos anteriores en cualquier parte de la Tool (tambien los que colgaban del Handle)
	for _, d in ipairs(tool:GetDescendants()) do
		if (d.Name == "ParticulasNivelArma" and d:IsA("ParticleEmitter"))
			or (d.Name == "LuzNivelArma" and d:IsA("Light"))
			or (d.Name == "RayoNivelArma" and d:IsA("Beam"))
			or (d.Name == "AnclaRayo" and d:IsA("Attachment"))
		then
			d:Destroy()
		end
	end

	if nivel < 5 then
		return
	end

	local esMaximo = nivel >= 10

	-- (2026-12-10) Espada: el emisor va en la propia hoja (una BasePart emite desde todo su volumen: chispas por todo
	-- el filo, no solo en la punta), la luz en el centro de la hoja y los rayos azules envolviendola.
	local visualEspada = tool:FindFirstChild("VisualEspada")
	local hoja = visualEspada and visualEspada:FindFirstChild("HojaNucleo")
	if hoja and hoja:IsA("BasePart") then
		local e = Instance.new("ParticleEmitter")
		e.Name = "ParticulasNivelArma"
		e.Rate = if esMaximo then 30 else 14
		e.Lifetime = NumberRange.new(0.2, if esMaximo then 0.5 else 0.35)
		e.Speed = cfg.velocidad
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = cfg.aceleracion
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(cfg.colorB, cfg.colorA)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if esMaximo then 0.22 else 0.15),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = hoja
		rayosEspada(hoja, cfg, esMaximo)
		if esMaximo then
			local luz = Instance.new("PointLight")
			luz.Name = "LuzNivelArma"
			luz.Color = cfg.luz
			luz.Range = 8
			luz.Brightness = 1.8
			luz.Shadows = false
			luz.Parent = hoja
		end
		return
	end

	for i, soporte in ipairs(soportesEfectos(tool)) do
		local e = Instance.new("ParticleEmitter")
		e.Name = "ParticulasNivelArma"
		e.Rate = if esMaximo then 18 else 8
		e.Lifetime = NumberRange.new(0.45, if esMaximo then 0.95 else 0.7)
		e.Speed = cfg.velocidad
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = cfg.aceleracion
		e.LightEmission = if esMaximo then 0.9 else 0.6
		e.Color = ColorSequence.new(cfg.colorA, cfg.colorB)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if esMaximo then 0.28 else 0.18),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if esMaximo then 0.15 else 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = soporte

		-- Una sola luz por arma (en el primer soporte: la punta principal)
		if esMaximo and i == 1 then
			local luz = Instance.new("PointLight")
			luz.Name = "LuzNivelArma"
			luz.Color = cfg.luz
			luz.Range = 7
			luz.Brightness = 1.6
			luz.Shadows = false
			luz.Parent = soporte
		end
	end
end

-- (2026-12-10) Aspecto por nivel de las armas del Herrero (como actualizarVisualEspada con Afilado): cada Tool guarda
-- su nivel en el atributo NivelArma y solo se reconstruye si no coincide con el del Perfil, asi que se puede llamar
-- en cada entrega / equipar / guardar sin coste. Las plantillas (SistemaMago, BotinEnemigos, la Maza de aqui y el
-- almacen de Paco) entregan siempre Nv.1: la primera revision tras la entrega la pone a su nivel real. El Arco
-- equipado se vuelve a soldar a la mano derecha (su Visual, con la junta AgarreArco, se ha reconstruido).
type VisualArmaNivel = { campo: string, aplicar: (Tool, number?) -> () }
local VISUAL_ARMAS: { [string]: VisualArmaNivel } = {
	[NOMBRE_MAZA] = { campo = "NivelMaza", aplicar = ModelosEquipo.aplicarMaza },
	[NOMBRE_HACHA] = { campo = "NivelHacha", aplicar = ModelosEquipo.aplicarHachaVikinga },
	[NOMBRE_ARCO] = { campo = "NivelArco", aplicar = ModelosEquipo.aplicarArcoEsqueleto },
	[NOMBRE_BACULO] = { campo = "NivelBaculo", aplicar = ModelosEquipo.aplicarBaculoAmatista },
	[GUADANA.NOMBRE] = { campo = "NivelGuadana", aplicar = ModelosEquipo.aplicarGuadanaEspectral },
}

local function actualizarVisualArmas(player: Player)
	local character = player.Character
	local function revisar(contenedor: Instance?)
		if not contenedor then
			return
		end
		for _, t in ipairs(contenedor:GetChildren()) do
			local def = if t:IsA("Tool") then VISUAL_ARMAS[t.Name] else nil
			if def then
				local nivel = math.clamp(valorPerfil(player, def.campo), 1, ModelosEquipo.NIVEL_MAX_ARMA)
				if t:GetAttribute("NivelArma") ~= nivel then
					local ok, err = pcall(def.aplicar, t :: Tool, nivel)
					if not ok then
						warn("[SistemaCombate] aspecto de " .. t.Name .. ": " .. tostring(err))
					elseif character and t.Parent == character and t:GetAttribute("TipoArma") == "Arco" then
						ModelosEquipo.agarrarArco(t :: Tool, character)
					end
				end
			end
		end
	end
	revisar(player:FindFirstChildOfClass("Backpack"))
	revisar(character)
end

local function actualizarParticulasArmas(player: Player)
	local function revisar(contenedor: Instance?)
		if not contenedor then
			return
		end
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") then
				local cfg = EFECTOS_ARMA[t.Name]
				if cfg then
					aplicarParticulasTool(t, math.max(1, valorPerfil(player, cfg.campo)))
				end
			end
		end
	end
	revisar(player:FindFirstChildOfClass("Backpack"))
	revisar(player.Character)
end


local function tieneEspada(player: Player): boolean
	if not plantillaEspada then
		return true
	end
	for _, cont in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		local t = cont and cont:FindFirstChild(plantillaEspada.Name)
		if t and t:IsA("Tool") then
			return true
		end
	end
	return false
end

local function darArma(player: Player, character: Model)
	if not plantillaEspada then
		return
	end
	if tieneEspada(player) then
		return -- ya la tiene (CharacterAppearanceLoaded y el vigilante pueden coincidir)
	end
	-- Dos llamadas en el mismo instante clonarian dos espadas: el atributo hace de cerrojo breve.
	if character:GetAttribute("DandoEspada") then
		return
	end
	character:SetAttribute("DandoEspada", true)
	task.delay(0.2, function()
		if character.Parent then
			character:SetAttribute("DandoEspada", nil)
		end
	end)
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	for _, t in ipairs(mochila:GetChildren()) do
		if t:IsA("Tool") and t.Name == plantillaEspada.Name then
			t:Destroy()
		end
	end
	local arma = plantillaEspada:Clone()
	arma.CanBeDropped = false -- con la Hotbar propia no se debe poder tirar con Retroceso
	arma:SetAttribute("Ranura", 1) -- ranura de la Hotbar
	ModelosEquipo.aplicarEspada(arma, nivelEspada(player))
	arma.Parent = mochila
	-- (2026-12-04, noche) Solo se lleva en la mano si la Espada es el arma del hueco 1: si el jugador puso otra
	-- arma principal (la Maza), la Espada queda en la mochila y el inventario le asigna su ranura. El H1 lo
	-- publica SistemaInventario despues de leer el DataStore: se espera a que exista para no equiparla antes
	-- de saber que arma lleva el hueco 1 (era el fallo: Espada en la mano con la Maza en H1).
	task.defer(function()
		local datos = player:FindFirstChild("InventarioDatos")
		local esperas = 0
		while datos and datos:GetAttribute("H1") == nil and player.Parent and player.Character == character and esperas < 50 do
			task.wait(0.1)
			esperas += 1
		end
		local enHueco1 = datos and datos:GetAttribute("H1")
		if type(enHueco1) == "string" and enHueco1 ~= "" and enHueco1 ~= arma.Name then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and arma.Parent == mochila and player.Character == character then
			humanoid:EquipTool(arma)
		end
	end)
end

-- En un servidor real la apariencia del avatar carga de forma asincrona y Roblox sustituye la Backpack
-- justo despues de CharacterAdded: una Tool dada en ese instante acaba en la Backpack vieja y se pierde
-- (en Play en solitario no pasa porque la apariencia carga al momento). Por eso, durante los primeros
-- segundos de cada aparicion, se comprueba cada medio segundo que la espada exista y si no se vuelve a dar.
-- Con varios clientes la carga del avatar puede tardar mucho mas de unos segundos, asi que la
-- vigilancia dura mientras el personaje siga vivo (comprobar cada segundo cuesta muy poco).
local function asegurarEspada(player: Player, character: Model)
	task.spawn(function()
		while player.Parent and player.Character == character and character.Parent do
			local hum = character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health <= 0 then
				return
			end
			if hum and character:FindFirstChild("HumanoidRootPart") and not tieneEspada(player) then
				-- Si una sola llamada falla (p. ej. la Tool se clona mientras la Backpack se sustituye),
				-- el vigilante debe seguir vivo: con varios clientes esto ocurre varias veces.
				local ok, err = pcall(darArma, player, character)
				if not ok then
					warn("[Combate] No se pudo dar la espada a " .. player.Name .. ": " .. tostring(err))
				end
			end
			task.wait(if os.clock() - (character:GetAttribute("Aparecio") or 0) < 15 then 0.25 else 1)
		end
	end)
end

local function obtenerParteRaizEnemigo(modelo: Model): BasePart?
	-- (2026-12-12) Muneco de prueba: su centro es el HitboxMuneco (el PrimaryPart es la base, en el suelo)
	local hitboxMuneco = munecosPrueba[modelo]
	if hitboxMuneco then
		return hitboxMuneco
	end
	if modelo.PrimaryPart then
		return modelo.PrimaryPart
	end
	local hrp = modelo:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	local torso = modelo:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return modelo:FindFirstChildWhichIsA("BasePart")
end

-- (2026-12-09) Barra estandar de ConfigEnemigos (relleno, color y "X / Y" con Health / MaxHealth)
local function actualizarBarraVidaEnemigo(modelo: Model, humanoid: Humanoid)
	ConfigEnemigos.actualizarBarraVida(modelo, humanoid)
end

local function ocultarEnemigo(modelo: Model)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") then
			d.Enabled = false -- (2026-12-23) tambien ojos, llamas y cuerdas: seguian encendidos donde murio
		end
	end
end

local function configDe(modelo: Model): ConfigEnemigos.ConfigTipo?
	local tipo = ConfigEnemigos.tipoDeModelo(modelo)
	return if tipo then ConfigEnemigos.TIPOS[tipo] else nil
end

-- (xp, oro, dano por golpe) del enemigo segun su tipo.
local function obtenerInfoEnemigo(modelo: Model): (number, number, number)
	local cfg = configDe(modelo)
	if cfg then
		return cfg.xp, cfg.oro, cfg.dano
	end
	return RECOMPENSA_DESCONOCIDO.xp, RECOMPENSA_DESCONOCIDO.oro, RECOMPENSA_DESCONOCIDO.danoBase
end

local function nombreVisible(modelo: Model): string
	local cfg = configDe(modelo)
	return if cfg then cfg.nombreMostrar else modelo.Name
end

-- Aplica la vida maxima de la curva de dificultad y rotula la barra con "Nombre · Nv N".
-- Se hace antes de clonar el prototipo, asi que las reapariciones ya nacen con estos valores.
local function aplicarBalance(modelo: Model, humanoid: Humanoid)
	local cfg = configDe(modelo)
	if not cfg then
		return
	end
	if humanoid.MaxHealth ~= cfg.vidaMaxima then
		humanoid.MaxHealth = cfg.vidaMaxima
	end
	humanoid.Health = cfg.vidaMaxima
	modelo:SetAttribute("NivelEnemigo", cfg.nivel)
	modelo:SetAttribute("ResistenciaDano", cfg.resistencia)
	-- (2026-12-09) Barra unica de nombre / nivel / vida (sustituye la del constructor). Se pone antes de guardar el
	-- prototipo, asi que las reapariciones nacen ya con ella.
	ConfigEnemigos.asegurarBarraVida(modelo, humanoid)
end

local function notificarMisionDerrota(player: Player, nombreEnemigo: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnEnemigoDerrotado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, nombreEnemigo, xp, oro)
	end
end

-- Dano recibido: primero Escudo, despues Defensa de Perfil + armadura equipada (defensaTotal).
-- Devuelve (danoAplicado o nil si no se aplico, bloqueado, guardiaRota) para IAEnemigos.
local function danarJugador(player: Player, danoBruto: number, nombreEnemigo: string, sinEscudo: boolean?): (number?, boolean, boolean)
	-- nombreEnemigo es el nombre visible (Duende, Gólem de Cuarzo...), solo se usa en el aviso
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil, false, false
	end

	local danoReducido, bloqueo, guardiaRota = danoBruto, false, false
	if not sinEscudo then
		danoReducido, bloqueo, guardiaRota = aplicarDanoConEscudo(player, danoBruto)
	end
	if bloqueo then
		Aviso:FireClient(player, string.format("Golpe de %s bloqueado por el Escudo", nombreEnemigo))
		return danoReducido, true, guardiaRota
	end

	local mitigacion = Progresion.mitigacion(defensaTotal(player))
	-- (2026-12-09) Pocion de Aumento de Defensa: x0.75 sobre lo que queda tras Defensa y armadura
	local danoFinal = math.max(1, math.floor(danoReducido * (1 - mitigacion) * Pociones.factorDanoRecibido(player)))
	hum:TakeDamage(danoFinal)
	return danoFinal, false, false
end

-- Puente server-only para IAEnemigos: el dano de los ataques de la IA pasa por aqui,
-- asi el Escudo, la Estamina y la Defensa siguen teniendo una unica autoridad.
local EventosCombate = ServerStorage:FindFirstChild("EventosCombate")
if not EventosCombate then
	EventosCombate = Instance.new("Folder")
	EventosCombate.Name = "EventosCombate"
	EventosCombate.Parent = ServerStorage
end
local DanarJugadorPorEnemigo = EventosCombate:FindFirstChild("DanarJugadorPorEnemigo")
if not DanarJugadorPorEnemigo or not DanarJugadorPorEnemigo:IsA("BindableFunction") then
	DanarJugadorPorEnemigo = Instance.new("BindableFunction")
	DanarJugadorPorEnemigo.Name = "DanarJugadorPorEnemigo"
	DanarJugadorPorEnemigo.Parent = EventosCombate
end

local registrarEnemigo: (modelo: Model, carpetaPadre: Instance) -> ()

-- Pesados (golems, Trol de las Cavernas): un tajo no los empuja ni los aturde.
local function esPesado(modelo: Model): boolean
	local cfg = configDe(modelo)
	if cfg and cfg.pesado == true then
		return true
	end
	local tipo = modelo:GetAttribute("TipoEnemigo")
	return tipo == "Golem" or string.find(modelo.Name, "Golem", 1, true) ~= nil
end

-- Reaccion generica de cualquier enemigo a un espadazo: aviso visual a todos los clientes
-- (destello, particulas, numero de dano, sacudida del cuerpo), empujon y micro-aturdimiento.
local function reaccionarAlGolpe(player: Player, modelo: Model, raizEnemigo: BasePart, raizJugador: BasePart, dano: number, letal: boolean, arma: string?)
	local delta = raizEnemigo.Position - raizJugador.Position
	local plano = Vector3.new(delta.X, 0, delta.Z)
	local dir = if plano.Magnitude > 0.05 then plano.Unit else raizJugador.CFrame.LookVector
	local alto = math.max(1, raizEnemigo.Size.Y)
	local maza = arma == "maza"
	ReaccionCombate:FireAllClients({
		tipo = "golpe",
		modelo = modelo,
		direccion = dir,
		punto = raizEnemigo.Position - dir * math.min(1.5, raizEnemigo.Size.Magnitude * 0.3) + Vector3.new(0, alto * 0.25, 0),
		dano = dano,
		letal = letal,
		atacante = player.UserId,
		arma = arma, -- "maza": golpe seco (sonido grave, polvo, onda y sacudida mayores) en ReaccionesCombate
	})
	if letal then
		return
	end
	if esPesado(modelo) then
		-- Un espadazo no mueve a un pesado; el mazazo lo hace tambalear un instante (sin empujarlo)
		if maza then
			modelo:SetAttribute("AturdidoHasta", os.clock() + tambaleoMaza(player))
		end
		return
	end
	local hacha = arma == "hacha" -- (2026-12-09) Hacha Vikinga: empuje y aturdimiento intermedios
	modelo:SetAttribute("AturdidoHasta", os.clock() + (if maza then aturdidoMaza(player) elseif hacha then ATURDIDO_HACHA elseif arma == "guadana" then GUADANA.ATURDIDO elseif arma == "hoz" then GUADANA.ATURDIDO_HOZ else ATURDIDO_GOLPE))
	if arma ~= "baculo" then
		local empuje = if maza then EMPUJE_MAZA elseif hacha then EMPUJE_HACHA elseif arma == "guadana" then GUADANA.EMPUJE elseif arma == "hoz" then GUADANA.EMPUJE_HOZ elseif arma == "arco" then 8 else EMPUJE_GOLPE
		local v = raizEnemigo.AssemblyLinearVelocity
		raizEnemigo.AssemblyLinearVelocity = Vector3.new(dir.X * empuje, math.max(v.Y, if maza then 9 else 4), dir.Z * empuje)
	end
end
-- (2026-12-07) Guardia con escudo (Esqueleto Guerrero, ConfigEnemigos.guardia): mientras IAEnemigos tiene el
-- atributo Guardia = true, un golpe que llega por delante (dentro del cono `angulo`) pierde `reduccion` del dano.
-- Devuelve la fraccion que absorbe (0 si no la para).
local function reduccionGuardia(modelo: Model, raizEnemigo: BasePart, desde: Vector3): number
	if modelo:GetAttribute("Guardia") ~= true then
		return 0
	end
	local cfg = configDe(modelo)
	local guardia = cfg and cfg.guardia
	if not guardia then
		return 0
	end
	local g = modelo:GetAttribute("GiroFrontal")
	local giro = if type(g) == "number" then math.rad(g) else 0
	local f = (raizEnemigo.CFrame * CFrame.Angles(0, giro, 0)).LookVector
	local frente = Vector3.new(f.X, 0, f.Z)
	local hacia = Vector3.new(desde.X - raizEnemigo.Position.X, 0, desde.Z - raizEnemigo.Position.Z)
	if frente.Magnitude < 0.05 or hacia.Magnitude < 0.05 then
		return guardia.reduccion
	end
	if frente.Unit:Dot(hacia.Unit) >= math.cos(math.rad(guardia.angulo)) then
		return guardia.reduccion
	end
	return 0
end

-- (2026-12-12) Efectos de nivel maximo (Nv.10) de las armas: se definen en su seccion (tras el Muneco de prueba)
local efectoNivelMaximo: (player: Player, modelo: Model, arma: string, dano: number, punto: Vector3?) -> ()

-- Escarcha del Hacha Nv.10: el objetivo recibe +12% de dano de TODAS las fuentes mientras dure
local function factorVulnerable(modelo: Model): number
	local hasta = modelo:GetAttribute("EscarchaHasta")
	if type(hasta) == "number" and os.clock() < hasta then
		return 1 + Progresion.EFECTOS_NV10.hacha.vulnerable
	end
	return 1
end

-- Golpe parado por el escudo de un enemigo: chispas y "clang" en todos los clientes, sin empujon ni aturdimiento
local function reaccionarAlEscudo(player: Player, modelo: Model, raizEnemigo: BasePart, raizJugador: BasePart, dano: number)
	local delta = raizEnemigo.Position - raizJugador.Position
	local plano = Vector3.new(delta.X, 0, delta.Z)
	local dir = if plano.Magnitude > 0.05 then plano.Unit else raizJugador.CFrame.LookVector
	ReaccionCombate:FireAllClients({
		tipo = "golpe",
		escudo = true,
		modelo = modelo,
		direccion = dir,
		punto = raizEnemigo.Position - dir * 1.6 + Vector3.new(0, 0.6, 0),
		dano = dano,
		atacante = player.UserId,
	})
end

-- Enfriamiento, guardia y estamina de un golpe cuerpo a cuerpo (Espada / Maza / Hacha). Si se puede golpear cobra
-- la estamina, marca el golpe y devuelve true. (2026-12-12) Lo comparten los enemigos y el muneco de prueba, asi el
-- ritmo y el DPS que se miden en el muneco son los reales.
local function cobrarGolpe(player: Player, arma: string): boolean
	local maza = arma == "maza"
	local hacha = arma == "hacha"
	local ahora = os.clock()
	-- Margen de 0.05 s por la latencia del aviso del cliente (el cliente espera 1.12 s con la maza, 0.78 con el hacha)
	local enfriamiento = if maza then ENFRIAMIENTO_MAZA - 0.05 elseif hacha then ENFRIAMIENTO_HACHA - 0.05 elseif arma == "guadana" then GUADANA.DATOS.enfriamiento - 0.05 else ENFRIAMIENTO_ATAQUE
	if ahora - (golpeReciente[player] or 0) < enfriamiento then
		return false
	end

	local estado = obtenerEstado(player)
	if estado.bloqueando then
		return false -- con el escudo alzado no se ataca
	end

	local coste = if maza then COSTE_ESTAMINA_MAZA elseif hacha then COSTE_ESTAMINA_HACHA elseif arma == "guadana" then GUADANA.DATOS.estamina else costeEstaminaEspada(player)
	if estado.estamina < costeEstaminaReal(player, coste) then
		Aviso:FireClient(player, "Estamina insuficiente")
		return false
	end
	gastarEstamina(estado, coste)
	sincronizar(player, nil)

	golpeReciente[player] = ahora
	return true
end

local function aplicarGolpeEnemigo(player: Player, modelo: Model, arma: string)
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") or not MisionMinero.visiblePara(player, modelo) then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raizEnemigo = obtenerParteRaizEnemigo(modelo)
	if not humanoid or humanoid.Health <= 0 or not raizEnemigo then
		return
	end

	local character = player.Character
	local humJugador = character and character:FindFirstChildOfClass("Humanoid")
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humJugador or humJugador.Health <= 0 or not raizJugador then
		return
	end

	if (raizJugador.Position - raizEnemigo.Position).Magnitude > ALCANCE_MAXIMO then
		return
	end

	if not cobrarGolpe(player, arma) then
		return
	end
	local maza = arma == "maza"
	local hacha = arma == "hacha"

	local dano = danoDe(player, arma)
	-- Resistencia del enemigo (Lobo 10%, Golem de Cuarzo 30%...): reduce el dano de cada golpe. La maza es
	-- contundente y solo sufre la mitad de esa resistencia.
	local cfg = configDe(modelo)
	if cfg and cfg.resistencia > 0 then
		local resistencia = if maza then cfg.resistencia * (1 - PENETRACION_MAZA)
			elseif hacha then cfg.resistencia * (1 - penetracionHacha(player))
			elseif arma == "guadana" then cfg.resistencia * (1 - GUADANA.PENETRACION)
			else cfg.resistencia
		dano = math.max(1, math.floor(dano * (1 - resistencia) + 0.5))
	end
	local parado = reduccionGuardia(modelo, raizEnemigo, raizJugador.Position)
	if parado > 0 then
		dano = math.max(1, math.floor(dano * (1 - parado) + 0.5))
	end
	dano = math.max(1, math.floor(dano * factorVulnerable(modelo) + 0.5)) -- (2026-12-12) Escarcha del Hacha Nv.10
	modelo:SetAttribute("UltimoAtacante", player.UserId)
	humanoid.Health = math.max(0, humanoid.Health - dano)
	actualizarBarraVidaEnemigo(modelo, humanoid)
	if parado > 0 and humanoid.Health > 0 then
		reaccionarAlEscudo(player, modelo, raizEnemigo, raizJugador, dano)
		return -- parado por el escudo: sin efecto de nivel
	end
	reaccionarAlGolpe(player, modelo, raizEnemigo, raizJugador, dano, humanoid.Health <= 0, arma)
	if humanoid.Health > 0 then
		efectoNivelMaximo(player, modelo, arma, dano, nil)
	end
end

--------------------------------------------------------------------------------
-- Maza con pinchos: botin del Trol de las Cavernas y reentrega
--------------------------------------------------------------------------------

local function probabilidadMaza(): number
	local forzada = script:GetAttribute("ProbabilidadMazaTrol")
	if type(forzada) == "number" then
		return math.clamp(forzada, 0, 1)
	end
	return PROBABILIDAD_MAZA_TROL
end

-- Maza que cae girando sobre el sitio del Trol y se desvanece (solo decoracion, sin colision ni prompt).
local function mazaCayendo(punto: Vector3)
	local visual = plantillaMaza:FindFirstChild("VisualMaza")
	if not visual or not visual:IsA("Model") then
		return
	end
	local copia = visual:Clone() :: Model
	copia.Name = "MazaSoltada"
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	local brillo = Instance.new("Highlight")
	brillo.FillColor = Color3.fromRGB(255, 214, 120)
	brillo.FillTransparency = 0.6
	brillo.OutlineColor = Color3.fromRGB(255, 226, 150)
	brillo.Parent = copia
	copia.Parent = Workspace
	local inicio = os.clock()
	local origen = CFrame.new(punto + Vector3.new(0, 6, 0))
	local suelo = CFrame.new(punto + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(80))
	task.spawn(function()
		while copia.Parent and os.clock() - inicio < 0.6 do
			local t = (os.clock() - inicio) / 0.6
			copia:PivotTo(origen:Lerp(suelo, t * t) * CFrame.Angles(t * 6, 0, 0))
			RunService.Heartbeat:Wait()
		end
		if copia.Parent then
			copia:PivotTo(suelo)
		end
	end)
	task.delay(3.5, function()
		copia:Destroy()
	end)
end

-- 10% al derrotar a un Trol de las Cavernas: entrega la Maza a quien le dio el ultimo golpe (si no la tiene).
local function intentarSoltarMaza(player: Player, modelo: Model)
	if ConfigEnemigos.tipoDeModelo(modelo) ~= TIPO_TROL then
		return
	end
	if player:GetAttribute("DatosCargados") ~= true or math.random() >= probabilidadMaza() then
		return
	end
	if ObjetosUnicos.sincronizar(player, NOMBRE_MAZA) then
		Aviso:FireClient(player, "El Trol ha soltado otra Maza con pinchos, pero ya tienes la tuya")
		return
	end
	local marca = ObjetosUnicos.marcaDe(player, NOMBRE_MAZA)
	if not marca then
		return
	end
	marca.Value = 1
	local entregada = ObjetosUnicos.entregar(player, plantillaMaza)
	if not entregada then
		marca.Value = 0
		return
	end
	local raiz = obtenerParteRaizEnemigo(modelo)
	if raiz then
		local base = raiz.Position - Vector3.new(0, raiz.Size.Y / 2, 0)
		mazaCayendo(base)
	end
	Aviso:FireClient(player, "¡El Trol de las Cavernas ha soltado su Maza con pinchos! Está en tu barra/mochila [B]")
end

local function reponerMaza(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	local marca = ObjetosUnicos.marcaDe(player, NOMBRE_MAZA)
	if marca and marca.Value >= 1 then
		ObjetosUnicos.entregar(player, plantillaMaza)
	end
	ObjetosUnicos.quitarDuplicados(player, NOMBRE_MAZA)
end

(DanarJugadorPorEnemigo :: BindableFunction).OnInvoke = function(player: any, modelo: any): (number?, boolean, boolean)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil, false, false
	end
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") then
		return nil, false, false
	end
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") then
		return nil, false, false
	end
	if not MisionMinero.visiblePara(player, modelo) then
		return nil, false, false
	end
	local humEnemigo = modelo:FindFirstChildOfClass("Humanoid")
	if not humEnemigo or humEnemigo.Health <= 0 then
		return nil, false, false
	end
	-- (2026-12-23) Voltereta con invulnerabilidad: solo contra La Parca y su cortejo (atributo RespetaEsquiva)
	if modelo:GetAttribute("RespetaEsquiva") == true then
		local hasta = player:GetAttribute("EsquivaHasta")
		if type(hasta) == "number" and os.clock() < hasta then
			return nil, false, false
		end
	end
	local _, _, danoBase = obtenerInfoEnemigo(modelo)
	local multiplicador = modelo:GetAttribute("MultiplicadorDano")
	if type(multiplicador) == "number" and multiplicador > 0 then
		danoBase = math.floor(danoBase * multiplicador)
	end
	-- (2026-12-23) Ejecucion de La Parca: el escudo no la para, solo frena la mitad
	if modelo:GetAttribute("IgnoraEscudo") == true then
		return danarJugador(player, if obtenerEstado(player).bloqueando then danoBase * 0.5 else danoBase, nombreVisible(modelo), true)
	end
	return danarJugador(player, danoBase, nombreVisible(modelo))
end

registrarEnemigo = function(modelo: Model, carpetaPadre: Instance)
	if enemigosActivos[modelo] then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raiz = obtenerParteRaizEnemigo(modelo)
	if not humanoid or not raiz then
		return
	end

	-- Eliminar cualquier ProximityPrompt de los enemigos: NUNCA se atacan con E
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc:Destroy()
		end
	end

	enemigosActivos[modelo] = true
	modelo:SetAttribute("Muerto", false)
	aplicarBalance(modelo, humanoid)

	-- (2026-12-07) SinReaparicion = true (esqueletos de la mision del Cura, SistemaCura): al morir no vuelve ni se
	-- guarda prototipo; quien lo crea decide si reaparece (por jugador, segun su progreso guardado).
	local sinReaparicion = modelo:GetAttribute("SinReaparicion") == true
	local protoId = modelo:GetAttribute("PrototipoId")
	if type(protoId) ~= "string" and not sinReaparicion then
		contadorPrototipos += 1
		protoId = modelo.Name .. "_" .. tostring(contadorPrototipos)
		modelo:SetAttribute("PrototipoId", protoId)

		local copia = modelo:Clone()
		copia.Name = protoId
		copia.Parent = prototipos
	end

	local pivotOriginal = modelo:GetPivot()

	actualizarBarraVidaEnemigo(modelo, humanoid)
	humanoid.HealthChanged:Connect(function()
		actualizarBarraVidaEnemigo(modelo, humanoid)
	end)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		actualizarBarraVidaEnemigo(modelo, humanoid)
	end)

	-- Contraataque periodico cuando un jugador esta en combate cercano.
	-- Si IAEnemigos controla este enemigo (atributo IAControlada), el ataque lo gestiona la IA
	-- y este bucle no hace nada, para no golpear dos veces.
	task.spawn(function()
		local _, _, danoBase = obtenerInfoEnemigo(modelo)
		while modelo.Parent and enemigosActivos[modelo] and not modelo:GetAttribute("Muerto") and humanoid.Health > 0 do
			task.wait(1.8)
			if not modelo.Parent or modelo:GetAttribute("Muerto") or humanoid.Health <= 0 then
				break
			end
			if modelo:GetAttribute("IAControlada") == true then
				continue
			end
			local masCercano: Player? = nil
			local mejorDist = 9.5
			for _, plr in ipairs(Players:GetPlayers()) do
				local char = plr.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humP = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and humP and humP.Health > 0 and MisionMinero.visiblePara(plr, modelo) then
					local d = (hrp.Position - raiz.Position).Magnitude
					if d <= mejorDist then
						mejorDist = d
						masCercano = plr
					end
				end
			end
			if masCercano then
				danarJugador(masCercano, danoBase, nombreVisible(modelo))
			end
		end
	end)

	humanoid.Died:Connect(function()
		if modelo:GetAttribute("Muerto") then
			return
		end
		modelo:SetAttribute("Muerto", true)
		enemigosActivos[modelo] = nil

		local idAtacante = modelo:GetAttribute("UltimoAtacante")
		local atacante = if type(idAtacante) == "number" then Players:GetPlayerByUserId(idAtacante) else nil
		-- (2026-12-23) La Parca y su cortejo (RecompensaCompartida): XP y oro para todos los que estan en el encuentro
		if modelo:GetAttribute("RecompensaCompartida") == true then
			local xp, oro = obtenerInfoEnemigo(modelo)
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr:GetAttribute("ParticipaJefe") == true then
					sumarStat(plr, "XP", xp)
					sumarStat(plr, "Oro", oro)
					notificarMisionDerrota(plr, modelo.Name, xp, oro)
				end
			end
		elseif atacante and atacante.Parent then
			local xp, oro = obtenerInfoEnemigo(modelo)
			sumarStat(atacante, "XP", xp)
			sumarStat(atacante, "Oro", oro)
			notificarMisionDerrota(atacante, modelo.Name, xp, oro)
			-- Trol de las Cavernas: 10% de soltar su Maza con pinchos
			local okMaza, errMaza = pcall(intentarSoltarMaza, atacante, modelo)
			if not okMaza then
				warn("[SistemaCombate] botin de la maza: " .. tostring(errMaza))
			end
			-- Guardian de Amatista (10% Nucleo) y Espiritu Amatista (10% Amatista Reluciente)
			local okBotin, errBotin = pcall(BotinEnemigos.alDerrotar, atacante, modelo, ConfigEnemigos.tipoDeModelo(modelo))
			if not okBotin then
				warn("[SistemaCombate] botin de amatista: " .. tostring(errBotin))
			end
		end

		-- (2026-12-23) MuerteLenta: segundos que el cuerpo sigue a la vista mientras acaba su animacion de muerte
		local lenta = modelo:GetAttribute("MuerteLenta")
		if type(lenta) == "number" and lenta > 0 then
			task.delay(lenta, ocultarEnemigo, modelo)
		else
			ocultarEnemigo(modelo)
		end

		if sinReaparicion then
			task.delay(ESPERA_REAPARICION, function()
				modelo:Destroy()
			end)
			return
		end

		task.delay(ESPERA_REAPARICION, function()
			local proto = prototipos:FindFirstChild(protoId :: string)
			if proto and proto:IsA("Model") and carpetaPadre.Parent then
				local nuevo = proto:Clone()
				nuevo.Name = modelo.Name
				nuevo:SetAttribute("PrototipoId", protoId)
				nuevo:SetAttribute("Reaparecido", true) -- (2026-12-23) IAEnemigos: hace su animacion de aparicion
				nuevo:PivotTo(pivotOriginal)
				nuevo.Parent = carpetaPadre
				modelo:Destroy()
				registrarEnemigo(nuevo, carpetaPadre)
			else
				modelo:Destroy()
			end
		end)
	end)
end

local function buscarEnemigoCercano(player: Player, raizJugador: BasePart): Model?
	local mirar = raizJugador.CFrame.LookVector
	local planoMirar = Vector3.new(mirar.X, 0, mirar.Z)
	if planoMirar.Magnitude < 0.01 then
		return nil
	end
	planoMirar = planoMirar.Unit

	local mejor: Model? = nil
	local mejorDist = ALCANCE_MAXIMO

	for modelo, activo in pairs(enemigosActivos) do
		if activo and modelo.Parent and not modelo:GetAttribute("Muerto") and MisionMinero.visiblePara(player, modelo) then
			local hum = modelo:FindFirstChildOfClass("Humanoid")
			local raizEnemigo = obtenerParteRaizEnemigo(modelo)
			if hum and hum.Health > 0 and raizEnemigo then
				local delta = raizEnemigo.Position - raizJugador.Position
				local dist = delta.Magnitude
				local plano = Vector3.new(delta.X, 0, delta.Z)
				if dist <= ALCANCE_MAXIMO and plano.Magnitude > 0.01 then
					if plano.Unit:Dot(planoMirar) > -0.15 and dist < mejorDist then
						mejor = modelo
						mejorDist = dist
					end
				end
			end
		end
	end
	return mejor
end

--------------------------------------------------------------------------------
-- (2026-12-12) Muneco de prueba (Training Dummy) del puesto del Cazador
--------------------------------------------------------------------------------
-- Model con EsMunecoPrueba = true y tag MunecoPrueba (HerramientasMapa.ColocarMunecoPrueba), SIN Humanoid: nunca
-- muere ni pierde vida (salud infinita) y no entra en enemigosActivos (sin IA, contraataque, XP, oro, misiones ni
-- botin). Recibe golpes de todas las armas por las mismas rutas que los enemigos:
--   * Espada / Maza / Hacha: AtacarEnemigo (mouse.Target o lo mas cercano delante) y AtacarArma, con cobrarGolpe
--     (mismo enfriamiento y estamina que contra un enemigo).
--   * Baculo: trazarRayo lo alcanza (raycast al HitboxMuneco o pasillo de tolerancia).
--   * Arco: la flecha choca con el HitboxMuneco y se queda clavada.
-- Dano = el EXACTO del arma (danoDe: Fuerza, Afilado / mejoras de Herreria y pocion de Fuerza; sin resistencia ni
-- guardia). Se registra en el Model (UltimoDano, UltimaArma, GolpesRecibidos, DanoAcumulado) y en la tanda de cada
-- jugador (golpes, total, maximo y DPS; se cierra tras MUNECO.VENTANA_TANDA s sin golpear) y se avisa a todos:
-- ReaccionCombate { tipo = "golpe", muneco = true, modelo, direccion, punto, dano, atacante, arma, golpes, total,
-- maximo, dps } -> ReaccionesCombate (balanceo, paja, golpe sordo, numero de dano y "¡GOLPE DE PRUEBA!").
-- Depuracion: atributo DepurarMuneco = true en este script imprime cada golpe en la consola del servidor.

type TandaMuneco = { golpes: number, total: number, maximo: number, primerDano: number, inicio: number, ultimo: number }
local tandasMuneco: { [Player]: TandaMuneco } = {}

local function munecoDe(inst: Instance?): Model?
	local modelo = ConfigEnemigos.munecoDe(inst)
	return if modelo and munecosPrueba[modelo] then modelo else nil
end

-- Anota `dano` en el muneco (atributos replicados) y en la tanda del jugador. `origen`: el arma o el efecto de nivel
-- ("quemadura", "espectral", "vortice"). Devuelve la tanda y su DPS.
local function anotarMuneco(player: Player, modelo: Model, dano: number, origen: string): (TandaMuneco, number)
	local ahora = os.clock()
	local tanda = tandasMuneco[player]
	if not tanda or ahora - tanda.ultimo > MUNECO.VENTANA_TANDA then
		tanda = { golpes = 0, total = 0, maximo = 0, primerDano = dano, inicio = ahora, ultimo = ahora }
		tandasMuneco[player] = tanda
	end
	local t = tanda :: TandaMuneco
	t.golpes += 1
	t.total += dano
	t.maximo = math.max(t.maximo, dano)
	t.ultimo = ahora
	-- DPS de la tanda: dano de los golpes 2..N entre el tiempo del 1º al ultimo (exacto a ritmo constante)
	local transcurrido = ahora - t.inicio
	local dps = if t.golpes > 1 and transcurrido > 0.05 then (t.total - t.primerDano) / transcurrido else 0

	-- Registro replicado en el Model: solo se acumula, nunca se resta vida
	modelo:SetAttribute("UltimoDano", dano)
	modelo:SetAttribute("UltimaArma", origen)
	modelo:SetAttribute("GolpesRecibidos", (tonumber(modelo:GetAttribute("GolpesRecibidos")) or 0) + 1)
	modelo:SetAttribute("DanoAcumulado", (tonumber(modelo:GetAttribute("DanoAcumulado")) or 0) + dano)
	if script:GetAttribute("DepurarMuneco") == true then
		print(string.format("[SistemaCombate] Muneco de prueba: %s · %s -> %d (tanda: %d golpes, %d total, max %d, %.1f DPS)",
			player.Name, origen, dano, t.golpes, t.total, t.maximo, dps))
	end
	return t, dps
end

-- Registra el golpe en el muneco y lo publica. `punto` / `direccion` opcionales (la flecha da el punto exacto).
local function golpearMuneco(player: Player, modelo: Model, raizJugador: BasePart, arma: string, punto: Vector3?, direccion: Vector3?, mult: number?)
	local hitbox = munecosPrueba[modelo]
	if not hitbox or not hitbox.Parent then
		return
	end
	-- Dano exacto del arma (con la Escarcha del Hacha Nv.10 si esta activa, igual que en un enemigo)
	local dano = math.max(1, math.floor(danoDe(player, arma) * (mult or 1) * factorVulnerable(modelo) + 0.5))
	local t, dps = anotarMuneco(player, modelo, dano, arma)

	local dir = direccion
	if not dir or dir.Magnitude < 0.01 then
		local delta = hitbox.Position - raizJugador.Position
		local plano = Vector3.new(delta.X, 0, delta.Z)
		dir = if plano.Magnitude > 0.05 then plano.Unit else raizJugador.CFrame.LookVector
	end
	local d = (dir :: Vector3).Unit
	local impacto = punto
	if not impacto then
		-- Superficie del saco del lado del atacante, a la altura de la diana
		local horizontal = Vector3.new(d.X, 0, d.Z)
		local enLocal = hitbox.CFrame:VectorToObjectSpace(horizontal)
		local medio = math.abs(enLocal.X) * 1.3 + math.abs(enLocal.Z) * 0.8
		impacto = hitbox.Position - horizontal * medio + Vector3.new(0, 0.25, 0)
	end
	ReaccionCombate:FireAllClients({
		tipo = "golpe",
		muneco = true,
		modelo = modelo,
		direccion = d,
		punto = impacto,
		dano = dano,
		atacante = player.UserId,
		arma = arma,
		golpes = t.golpes,
		total = t.total,
		maximo = t.maximo,
		dps = math.floor(dps * 10 + 0.5) / 10,
	})
	if not mult then -- (la hoz y la lanza de la guadana no llevan efecto de nivel)
		efectoNivelMaximo(player, modelo, arma, dano, impacto) -- (2026-12-12) los efectos Nv.10 tambien se prueban aqui
	end
end

local function golpearMunecoCuerpoACuerpo(player: Player, modelo: Model, arma: string)
	local hitbox = munecosPrueba[modelo]
	local character = player.Character
	local humJugador = character and character:FindFirstChildOfClass("Humanoid")
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hitbox or not humJugador or humJugador.Health <= 0 or not raizJugador then
		return
	end
	if (raizJugador.Position - hitbox.Position).Magnitude > ALCANCE_MAXIMO then
		return
	end
	if not cobrarGolpe(player, arma) then
		return
	end
	golpearMuneco(player, modelo, raizJugador, arma)
end

-- Muneco mas cercano delante del jugador (mismo cono y alcance que buscarEnemigoCercano) y su distancia
local function buscarMunecoCercano(raizJugador: BasePart): (Model?, number)
	local mirar = raizJugador.CFrame.LookVector
	local planoMirar = Vector3.new(mirar.X, 0, mirar.Z)
	if planoMirar.Magnitude < 0.01 then
		return nil, math.huge
	end
	planoMirar = planoMirar.Unit
	local mejor: Model? = nil
	local mejorDist = ALCANCE_MAXIMO
	for modelo, hitbox in pairs(munecosPrueba) do
		if modelo.Parent and hitbox.Parent then
			local delta = hitbox.Position - raizJugador.Position
			local dist = delta.Magnitude
			local plano = Vector3.new(delta.X, 0, delta.Z)
			if dist <= mejorDist and plano.Magnitude > 0.01 and plano.Unit:Dot(planoMirar) > -0.15 then
				mejor = modelo
				mejorDist = dist
			end
		end
	end
	return mejor, mejorDist
end

-- Golpe sin objetivo concreto: el enemigo o el muneco mas cercano delante del jugador
local function golpearMasCercano(player: Player, raizJugador: BasePart, arma: string)
	local enemigo = buscarEnemigoCercano(player, raizJugador)
	local muneco, distMuneco = buscarMunecoCercano(raizJugador)
	if muneco then
		local raizEnemigo = enemigo and obtenerParteRaizEnemigo(enemigo)
		if not raizEnemigo or distMuneco < (raizEnemigo.Position - raizJugador.Position).Magnitude then
			golpearMunecoCuerpoACuerpo(player, muneco, arma)
			return
		end
	end
	if enemigo then
		aplicarGolpeEnemigo(player, enemigo, arma)
	end
end

local function registrarMuneco(inst: Instance)
	if not inst:IsA("Model") or munecosPrueba[inst] or not inst:IsDescendantOf(Workspace) then
		return
	end
	if inst:GetAttribute(MUNECO.ATRIBUTO) ~= true or inst:FindFirstChildWhichIsA("Humanoid", true) then
		return
	end
	local hitbox = inst:FindFirstChild(MUNECO.HITBOX, true)
	if not hitbox or not hitbox:IsA("BasePart") then
		warn("[SistemaCombate] " .. inst:GetFullName() .. " es un muneco de prueba sin " .. MUNECO.HITBOX .. ": vuelve a colocarlo con ColocarMunecoPrueba")
		return
	end
	munecosPrueba[inst] = hitbox
	inst.AncestryChanged:Connect(function()
		if not inst:IsDescendantOf(Workspace) then
			munecosPrueba[inst] = nil
		end
	end)
end

CollectionService:GetInstanceAddedSignal(MUNECO.ETIQUETA):Connect(registrarMuneco)
CollectionService:GetInstanceRemovedSignal(MUNECO.ETIQUETA):Connect(function(inst: Instance)
	if inst:IsA("Model") then
		munecosPrueba[inst] = nil
	end
end)
for _, inst in ipairs(CollectionService:GetTagged(MUNECO.ETIQUETA)) do
	registrarMuneco(inst)
end
-- Si el place no tiene el muneco guardado (no se ejecuto ColocarMunecoPrueba en Edit) se construye al arrancar.
-- Para no crearlo: atributo SinMunecoPrueba = true en este script.
task.spawn(function()
	if next(munecosPrueba) or script:GetAttribute("SinMunecoPrueba") == true then
		return
	end
	local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
	local modulo = herramientas and herramientas:FindFirstChild("ColocarMunecoPrueba")
	if modulo and modulo:IsA("ModuleScript") then
		local ok, err = pcall(function()
			(require :: any)(modulo).asegurar()
		end)
		if not ok then
			warn("[SistemaCombate] No se pudo colocar el muneco de prueba: " .. tostring(err))
		end
	end
end)

--------------------------------------------------------------------------------
-- (2026-12-12) Efectos de nivel maximo (Nv.10) de las armas (numeros en Progresion.EFECTOS_NV10)
--------------------------------------------------------------------------------
-- Se aplican tras cada impacto que no mata ni para un escudo (aplicarGolpeEnemigo, aplicarRayoEnemigo,
-- aplicarFlechaEnemigo) y tambien en el Muneco de prueba (golpearMuneco), que anota el dano extra sin morir:
--   espada  Chispazo: RalentizadoHasta / FactorRalentizado / LentitudAtaques (IAEnemigos frena al enemigo y espacia
--           sus ataques) durante 1 s; la mitad de efecto en los pesados.
--   maza    Quemadura: 3 ticks (1 por segundo) del 10% del golpe; un mazazo nuevo la refresca (no se acumula).
--   hacha   Escarcha: EscarchaHasta -> factorVulnerable (+12% de dano de todas las fuentes) durante 3 s.
--   arco    Flecha espectral: la 3a flecha seguida al mismo objetivo (en 6 s) hace +60% extra.
--   baculo  Vortice arcano: en el impacto, 2 pulsos del 10% a todo lo que este a 7 studs (incluido el objetivo).
-- Los clientes los dibujan con ReaccionCombate { tipo = "efecto", efecto, modelo?, punto, dano?, duracion?, radio? }.

local EFECTOS = Progresion.EFECTOS_NV10

local function nivelMaximoArma(player: Player, arma: string): boolean
	local campo = Progresion.CAMPO_NIVEL_ARMA[arma]
	return campo ~= nil and valorPerfil(player, campo) >= Progresion.NIVEL_EFECTO_ARMA
end

-- Raiz del objetivo si sigue siendo valido (enemigo vivo y activo, o muneco de prueba)
local function raizObjetivo(modelo: Model): BasePart?
	local hitbox = munecosPrueba[modelo]
	if hitbox then
		return if hitbox.Parent then hitbox else nil
	end
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") or not modelo.Parent then
		return nil
	end
	local hum = modelo:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return obtenerParteRaizEnemigo(modelo)
end

local function avisarEfecto(player: Player, efecto: string, modelo: Model?, punto: Vector3, extra: { [string]: any }?)
	local datos: { [string]: any } = { tipo = "efecto", efecto = efecto, modelo = modelo, punto = punto, atacante = player.UserId }
	if extra then
		for k, v in pairs(extra) do
			datos[k] = v
		end
	end
	ReaccionCombate:FireAllClients(datos)
end

-- Dano adicional de un efecto. Al muneco solo se le anota; a un enemigo se le resta (si muere, el Died de
-- registrarEnemigo da la XP / oro / botin a UltimoAtacante como con cualquier golpe).
local function danoEfecto(player: Player, modelo: Model, cantidad: number, efecto: string)
	local raiz = raizObjetivo(modelo)
	if not raiz or cantidad <= 0 or not MisionMinero.visiblePara(player, modelo) then
		return
	end
	local dano = math.max(1, math.floor(cantidad * factorVulnerable(modelo) + 0.5))
	if munecosPrueba[modelo] then
		anotarMuneco(player, modelo, dano, efecto)
	else
		local hum = modelo:FindFirstChildOfClass("Humanoid") :: Humanoid
		modelo:SetAttribute("UltimoAtacante", player.UserId)
		hum.Health = math.max(0, hum.Health - dano)
		actualizarBarraVidaEnemigo(modelo, hum)
	end
	avisarEfecto(player, efecto, modelo, raiz.Position, { dano = dano })
end

local function resistenciaDe(modelo: Model): number
	local cfg = configDe(modelo)
	return if cfg then cfg.resistencia else 0
end

-- Espada: Chispazo (ralentiza 1 s)
local function chispazo(player: Player, modelo: Model, punto: Vector3)
	local cfg = EFECTOS.espada
	modelo:SetAttribute("RalentizadoHasta", os.clock() + cfg.duracion)
	modelo:SetAttribute("FactorRalentizado", 1 - (if esPesado(modelo) then cfg.ralentizarPesado else cfg.ralentizar))
	modelo:SetAttribute("LentitudAtaques", cfg.enfriamientoAtaques)
	avisarEfecto(player, "chispazo", modelo, punto, { duracion = cfg.duracion })
end

-- Maza: Quemadura (una por objetivo; un mazazo nuevo la refresca con su dano)
type Quemadura = { player: Player, porTick: number, restantes: number }
local quemaduras: { [Model]: Quemadura } = {}
local function quemar(player: Player, modelo: Model, danoGolpe: number, punto: Vector3)
	local cfg = EFECTOS.maza
	local porTick = math.max(1, math.floor(danoGolpe * cfg.porTick + 0.5))
	avisarEfecto(player, "quemadura", modelo, punto, { duracion = cfg.ticks * cfg.intervalo })
	local q = quemaduras[modelo]
	if q then
		q.player, q.porTick, q.restantes = player, porTick, cfg.ticks
		return
	end
	quemaduras[modelo] = { player = player, porTick = porTick, restantes = cfg.ticks }
	task.spawn(function()
		while true do
			task.wait(cfg.intervalo)
			local actual = quemaduras[modelo]
			if not actual or not raizObjetivo(modelo) then
				quemaduras[modelo] = nil
				return
			end
			actual.restantes -= 1
			danoEfecto(actual.player, modelo, actual.porTick, "quemadura")
			if actual.restantes <= 0 then
				quemaduras[modelo] = nil
				return
			end
		end
	end)
end

-- Hacha: Escarcha (+12% de dano recibido)
local function escarcha(player: Player, modelo: Model, punto: Vector3)
	local cfg = EFECTOS.hacha
	modelo:SetAttribute("EscarchaHasta", os.clock() + cfg.duracion)
	avisarEfecto(player, "escarcha", modelo, punto, { duracion = cfg.duracion })
end

-- Arco: Flecha espectral (cada 3a flecha seguida al mismo objetivo)
type RachaArco = { modelo: Model, n: number, t: number }
local rachasArco: { [Player]: RachaArco } = {}
local function flechaEspectral(player: Player, modelo: Model, danoFlecha: number)
	local cfg = EFECTOS.arco
	local ahora = os.clock()
	local r = rachasArco[player]
	if r and r.modelo == modelo and ahora - r.t <= cfg.ventana then
		r.n += 1
		r.t = ahora
	else
		r = { modelo = modelo, n = 1, t = ahora }
		rachasArco[player] = r
	end
	local racha = r :: RachaArco
	if racha.n >= cfg.cadaN then
		racha.n = 0
		danoEfecto(player, modelo, danoFlecha * cfg.extra, "espectral")
	end
end

-- Baculo: Vortice arcano en `centro`
local function vortice(player: Player, centro: Vector3)
	local cfg = EFECTOS.baculo
	avisarEfecto(player, "vortice", nil, centro, { duracion = cfg.duracion, radio = cfg.radio })
	local base = danoDe(player, "baculo")
	for i = 1, cfg.pulsos do
		task.delay(0.55 + (i - 1) * 0.7, function()
			local alcanzados: { Model } = {}
			local function probar(modelo: Model)
				local raiz = raizObjetivo(modelo)
				if raiz and (raiz.Position - centro).Magnitude <= cfg.radio + raiz.Size.Magnitude * 0.25 then
					table.insert(alcanzados, modelo)
				end
			end
			for modelo in pairs(enemigosActivos) do
				probar(modelo)
			end
			for modelo in pairs(munecosPrueba) do
				probar(modelo)
			end
			for _, modelo in ipairs(alcanzados) do
				danoEfecto(player, modelo, base * cfg.porPulso * (1 - resistenciaDe(modelo)), "vortice")
			end
		end)
	end
end

efectoNivelMaximo = function(player: Player, modelo: Model, arma: string, dano: number, punto: Vector3?)
	if not nivelMaximoArma(player, arma) then
		return
	end
	local ok, err = pcall(function()
		local raiz = raizObjetivo(modelo)
		if arma == "baculo" then
			local centro = punto or (raiz and raiz.Position)
			if centro then
				vortice(player, centro)
			end
			return
		end
		if not raiz then
			return
		end
		local p = punto or raiz.Position
		if arma == "espada" then
			chispazo(player, modelo, p)
		elseif arma == "maza" then
			quemar(player, modelo, dano, p)
		elseif arma == "hacha" then
			escarcha(player, modelo, p)
		elseif arma == "arco" then
			flechaEspectral(player, modelo, dano)
		elseif arma == "guadana" then
			-- (2026-12-23) Cosecha de almas: el filo devuelve vida
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * EFECTOS.guadana.cura)
				avisarEfecto(player, "cosecha", modelo, p)
			end
		end
	end)
	if not ok then
		warn("[SistemaCombate] efecto Nv.10 de " .. arma .. ": " .. tostring(err))
	end
end

-- Ataque por Click Izquierdo (MouseButton1)
AtacarEnemigo.OnServerEvent:Connect(function(player: Player, objetivoClick: any)
	local character = player.Character
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raizJugador then
		return
	end

	-- Con el arma enfundada (en la Backpack) o con otra herramienta en la mano no se hace dano:
	-- antes Main.client enviaba este remote en cada clic sin arma y el golpe "a punetazos" restaba vida.
	local arma = armaEnMano(player)
	if not arma or arma == "baculo" or arma == "arco" then
		return -- el baculo y el arco no golpean cuerpo a cuerpo: rayos (LanzarRayoBaculo) y flechas (DispararArco)
	end

	if typeof(objetivoClick) == "Instance" then
		local modelo = if objetivoClick:IsA("Model") then objetivoClick else objetivoClick:FindFirstAncestorOfClass("Model")
		if modelo and enemigosActivos[modelo] then
			aplicarGolpeEnemigo(player, modelo, arma)
			return
		end
		-- (2026-12-12) Clic sobre cualquier pieza del muneco de prueba
		local muneco = munecoDe(objetivoClick)
		if muneco then
			golpearMunecoCuerpoACuerpo(player, muneco, arma)
			return
		end
	end

	golpearMasCercano(player, raizJugador, arma)
end)

AtacarArma.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raizJugador then
		return
	end
	local arma = armaEnMano(player)
	if not arma or arma == "baculo" or arma == "arco" then
		return -- arma enfundada (sin dano), baculo (solo rayos) o arco (solo flechas)
	end
	golpearMasCercano(player, raizJugador, arma)
end)

--------------------------------------------------------------------------------
-- Baculo de Amatista: rayo morado a distancia (validado y trazado en el servidor)
--------------------------------------------------------------------------------

local rayoReciente: { [Player]: number } = {}

-- Origen del rayo: la punta del cristal (PuntaMagia) si esta donde debe; si no, delante de la cabeza.
local function puntaBaculo(character: Model, raiz: BasePart): Vector3
	local tool = character:FindFirstChild(NOMBRE_BACULO)
	local punta = tool and tool:FindFirstChild("PuntaMagia", true)
	if punta and punta:IsA("Attachment") then
		local p = punta.WorldPosition
		if (p - raiz.Position).Magnitude <= DISTANCIA_PUNTA_MAXIMA then
			return p
		end
	end
	local cabeza = character:FindFirstChild("Head")
	if cabeza and cabeza:IsA("BasePart") then
		return cabeza.Position + raiz.CFrame.LookVector * 1.2
	end
	return raiz.Position + Vector3.new(0, 1.5, 0)
end

-- Enemigo activo (o muneco de prueba, 2026-12-12) al que pertenece una pieza (o nil)
local function enemigoDe(inst: Instance?): Model?
	local actual = inst
	while actual and actual ~= Workspace do
		if actual:IsA("Model") and (enemigosActivos[actual] or munecosPrueba[actual]) then
			return actual
		end
		actual = actual.Parent
	end
	return nil
end

-- Enemigos que no existen para el jugador: sus rayos y flechas los atraviesan
local function excluirInvisibles(player: Player, excluir: { Instance })
	for modelo in pairs(enemigosActivos) do
		if not MisionMinero.visiblePara(player, modelo) then
			table.insert(excluir, modelo)
		end
	end
end

-- Traza el rayo: raycast desde `origen` en `direccion` (unitaria) hasta ALCANCE_BACULO. Las piezas solidas
-- (paredes, terreno) lo cortan. Si no toca a un enemigo directamente se acepta el enemigo vivo mas cercano a la
-- trayectoria (antes del corte) dentro de un pasillo estrecho, para perdonar la latencia y los modelos finos.
-- Devuelve (punto de impacto, enemigo alcanzado o nil).
local function trazarRayo(player: Player, character: Model, origen: Vector3, direccion: Vector3, alcancePedido: number?): (Vector3, Model?)
	local alcanceMax = alcancePedido or ALCANCE_BACULO
	local excluir: { Instance } = { character }
	excluirInvisibles(player, excluir)
	local monturas = Workspace:FindFirstChild("Monturas")
	if monturas then
		table.insert(excluir, monturas)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.IgnoreWater = true
	params.RespectCanCollide = true -- zonas invisibles y adornos sin colision no cortan el rayo
local resultado = Workspace:Raycast(origen, direccion * alcanceMax, params)
	if resultado then
		local golpeado = enemigoDe(resultado.Instance)
		if golpeado and not golpeado:GetAttribute("Muerto") then
			return resultado.Position, golpeado
		end
	end
	local largo = if resultado then (resultado.Position - origen).Magnitude else alcanceMax
	local mejor: Model? = nil
	local mejorT = math.huge
	local mejorPunto = origen + direccion * largo
	for modelo, activo in pairs(enemigosActivos) do
		if activo and modelo.Parent and not modelo:GetAttribute("Muerto") and MisionMinero.visiblePara(player, modelo) then
			local hum = modelo:FindFirstChildOfClass("Humanoid")
			local raizEnemigo = obtenerParteRaizEnemigo(modelo)
			if hum and hum.Health > 0 and raizEnemigo then
				local t = (raizEnemigo.Position - origen):Dot(direccion)
				if t > 0 and t <= largo + 1.5 and t < mejorT then
					local cercano = origen + direccion * t
					local radio = math.clamp(raizEnemigo.Size.Magnitude * 0.45, PASILLO_BACULO, PASILLO_BACULO * 2)
					if (raizEnemigo.Position - cercano).Magnitude <= radio then
						mejor = modelo
						mejorT = t
						mejorPunto = cercano:Lerp(raizEnemigo.Position, 0.6)
					end
				end
			end
		end
	end
	-- (2026-12-12) Munecos de prueba en el mismo pasillo de tolerancia
	for modelo, hitbox in pairs(munecosPrueba) do
		if modelo.Parent and hitbox.Parent then
			local t = (hitbox.Position - origen):Dot(direccion)
			if t > 0 and t <= largo + 1.5 and t < mejorT then
				local cercano = origen + direccion * t
				if (hitbox.Position - cercano).Magnitude <= PASILLO_BACULO * 1.5 then
					mejor = modelo
					mejorT = t
					mejorPunto = cercano:Lerp(hitbox.Position, 0.6)
				end
			end
		end
	end
	return mejorPunto, mejor
end

-- Dano magico del rayo a un enemigo (respeta su resistencia; sin penetracion)
local function aplicarRayoEnemigo(player: Player, modelo: Model, raizJugador: BasePart)
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") or not MisionMinero.visiblePara(player, modelo) then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raizEnemigo = obtenerParteRaizEnemigo(modelo)
	if not humanoid or humanoid.Health <= 0 or not raizEnemigo then
		return
	end
	if (raizEnemigo.Position - raizJugador.Position).Magnitude > alcanceBaculo(player) + DISTANCIA_PUNTA_MAXIMA then
		return
	end
	local dano = danoDe(player, "baculo")
	local cfg = configDe(modelo)
	if cfg and cfg.resistencia > 0 then
		dano = math.max(1, math.floor(dano * (1 - cfg.resistencia) + 0.5))
	end
	dano = math.max(1, math.floor(dano * factorVulnerable(modelo) + 0.5)) -- (2026-12-12) Escarcha del Hacha Nv.10
	modelo:SetAttribute("UltimoAtacante", player.UserId)
	humanoid.Health = math.max(0, humanoid.Health - dano)
	actualizarBarraVidaEnemigo(modelo, humanoid)
	reaccionarAlGolpe(player, modelo, raizEnemigo, raizJugador, dano, humanoid.Health <= 0, "baculo")
	-- Vortice del Baculo Nv.10: en el sitio del impacto aunque el objetivo haya caido (dana a los de alrededor)
	efectoNivelMaximo(player, modelo, "baculo", dano, raizEnemigo.Position)
end

local function vectorValido(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	for _, c in ipairs({ v.X, v.Y, v.Z }) do
		if c ~= c or math.abs(c) > 1e6 then
			return false
		end
	end
	return true
end

LanzarRayoBaculo.OnServerEvent:Connect(function(player: Player, puntoPedido: any)
	if not vectorValido(puntoPedido) then
		return
	end
	local apuntado = puntoPedido :: Vector3
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") then
		return
	end
	if armaEnMano(player) ~= "baculo" then
		return
	end
	local ahora = os.clock()
	-- Margen de 0.05 s por la latencia (el cliente espera 0.8 s)
	if ahora - (rayoReciente[player] or -math.huge) < ENFRIAMIENTO_BACULO - 0.05 then
		return
	end
	local estado = obtenerEstado(player)
	if estado.bloqueando then
		return -- con el escudo alzado no se lanza
	end
local costeB = costeEstaminaBaculo(player)
	if estado.estamina < costeEstaminaReal(player, costeB) then
		Aviso:FireClient(player, "Estamina insuficiente")
		return
	end
	rayoReciente[player] = ahora
	gastarEstamina(estado, costeB)
	sincronizar(player, nil)
	-- Los demas clientes animan el lanzamiento (AnimacionJugadores)
	estado.seqBaculo += 1
	player:SetAttribute("AnimBaculo", Vector2.new(estado.seqBaculo, 1))

	local personaje: Model = character
	local humano: Humanoid = hum
	local raizJugador: BasePart = raiz
	task.delay(RETRASO_RAYO, function()
		-- En el instante del rayo tiene que seguir vivo y con el baculo en la mano
		if not player.Parent or player.Character ~= personaje or humano.Health <= 0 or armaEnMano(player) ~= "baculo" then
			return
		end
		local origen = puntaBaculo(personaje, raizJugador)
		local delta = apuntado - origen
		local direccion = if delta.Magnitude > 0.5 then delta.Unit else raizJugador.CFrame.LookVector
			local punto, objetivo = trazarRayo(player, personaje, origen, direccion, alcanceBaculo(player))
		if objetivo then
			-- El rayo cae del cielo justo sobre el enemigo alcanzado
			local raizEnemigo = obtenerParteRaizEnemigo(objetivo)
			if raizEnemigo then
				punto = raizEnemigo.Position
			end
			if munecosPrueba[objetivo] then
				golpearMuneco(player, objetivo, raizJugador, "baculo") -- (2026-12-12) registra el dano, sin restar vida
			else
				aplicarRayoEnemigo(player, objetivo, raizJugador)
			end
		else
			-- Sin enemigo: el rayo cae en el suelo bajo el punto apuntado
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { personaje }
			params.IgnoreWater = true
			params.RespectCanCollide = true
			local suelo = Workspace:Raycast(punto + Vector3.new(0, 1, 0), Vector3.new(0, -30, 0), params)
			if suelo then
				punto = suelo.Position
			end
		end
		ReaccionCombate:FireAllClients({
			tipo = "rayo",
			lanzador = personaje,
			atacante = player.UserId,
			origen = origen,
			punto = punto, -- donde cae el rayo del cielo
			impacto = objetivo ~= nil,
			objetivo = objetivo,
		})
	end)
end)

--------------------------------------------------------------------------------
-- (2026-12-09) Arco Esqueleto: flechas reales (validadas y simuladas en el servidor)
--------------------------------------------------------------------------------
-- El cliente (ControlArma) envia DispararArco(puntoApuntado) al empezar el disparo. Aqui se valida: arco en la mano,
-- sin guardia, enfriamiento ENFRIAMIENTO_ARCO (0.9 s) y COSTE_ESTAMINA_ARCO (8); se publica AnimArco para los demas
-- clientes y, RETRASO_FLECHA despues (la suelta de la animacion), sale la flecha: Parts ancladas en
-- Workspace.ProyectilesJugadores que este script mueve cada Heartbeat (como las flechas de los esqueletos en
-- IAEnemigos) en parabola (VELOCIDAD_FLECHA, GRAVEDAD_FLECHA, apuntada para caer en el punto pedido) hasta
-- ALCANCE_ARCO studs. Por paso: primero los enemigos vivos cerca de la trayectoria (pasillo RADIO_FLECHA) y despues
-- un raycast (las piezas sin colision que no son de un enemigo no la paran). Al enemigo le hace danoDe("arco")
-- reducido por su resistencia (y por su escudo si lo para de frente); en el suelo o en una pared se queda clavada.

local disparoReciente: { [Player]: number } = {}
local carpetaFlechas: Folder? = nil

local function contenedorFlechas(): Folder
	local f = carpetaFlechas
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "ProyectilesJugadores"
	nueva.Parent = Workspace
	carpetaFlechas = nueva
	return nueva
end

local function piezaFlecha(nombre: string, tam: Vector3, color: Color3, material: Enum.Material): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Size = tam
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- Flecha del jugador: astil claro, punta de hierro y plumas de hueso y rojo (frente = -Z). Devuelve piezas,
-- desplazamientos respecto al centro del astil y el Model.
local function crearFlechaJugador(): ({ BasePart }, { CFrame }, Model)
	local modelo = Instance.new("Model")
	modelo.Name = "FlechaArcoEsqueleto"
	local astil = piezaFlecha("Astil", Vector3.new(0.12, 0.12, 2.6), Color3.fromRGB(160, 116, 70), Enum.Material.Wood)
	local punta = piezaFlecha("Punta", Vector3.new(0.24, 0.24, 0.44), Color3.fromRGB(70, 70, 76), Enum.Material.Metal)
	local plumaA = piezaFlecha("PlumaA", Vector3.new(0.03, 0.34, 0.58), Color3.fromRGB(236, 232, 222), Enum.Material.Fabric)
	local plumaB = piezaFlecha("PlumaB", Vector3.new(0.34, 0.03, 0.58), Color3.fromRGB(168, 52, 42), Enum.Material.Fabric)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.08, 1.1)
	a0.Parent = astil
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.08, 1.1)
	a1.Parent = astil
	local estela = Instance.new("Trail")
	estela.Name = "Estela"
	estela.Attachment0 = a0
	estela.Attachment1 = a1
	estela.Lifetime = 0.25
	estela.FaceCamera = true
	estela.LightEmission = 0.3
	estela.Color = ColorSequence.new(Color3.fromRGB(240, 236, 220), Color3.fromRGB(180, 176, 166))
	estela.Transparency = NumberSequence.new(0.35, 1)
	estela.WidthScale = NumberSequence.new(1, 0.2)
	estela.Parent = astil
	local piezas = { astil, punta, plumaA, plumaB }
	local desplazamientos = {
		CFrame.identity,
		CFrame.new(0, 0, -1.48) * CFrame.Angles(0, 0, math.rad(45)),
		CFrame.new(0, 0, 1.02),
		CFrame.new(0, 0, 1.02),
	}
	for _, p in ipairs(piezas) do
		p.Parent = modelo
	end
	modelo.PrimaryPart = astil
	modelo.Parent = contenedorFlechas()
	return piezas, desplazamientos, modelo
end

-- Direccion de tiro para que la flecha (velocidad v, gravedad g) caiga en `destino` (tiro tenso)
local function direccionBalistica(origen: Vector3, destino: Vector3, v: number, g: number): Vector3
	local delta = destino - origen
	local horizontal = Vector3.new(delta.X, 0, delta.Z)
	local d = horizontal.Magnitude
	if d < 0.5 or g <= 0 then
		return if delta.Magnitude > 0.05 then delta.Unit else Vector3.new(0, 0, -1)
	end
	local v2 = v * v
	local disc = v2 * v2 - g * (g * d * d + 2 * delta.Y * v2)
	local angulo = if disc < 0 then math.rad(40) else math.atan((v2 - math.sqrt(disc)) / (g * d))
	return horizontal.Unit * math.cos(angulo) + Vector3.yAxis * math.sin(angulo)
end

-- Distancia de un punto al segmento a-b y fraccion t (0..1) del punto mas cercano
local function distanciaSegmento(punto: Vector3, a: Vector3, b: Vector3): (number, number)
	local ab = b - a
	local largo2 = ab:Dot(ab)
	local t = if largo2 > 1e-6 then math.clamp((punto - a):Dot(ab) / largo2, 0, 1) else 0
	return (punto - (a + ab * t)).Magnitude, t
end

-- Origen de la flecha: a la altura del hombro, delante de la cabeza y hacia el punto apuntado. (En el servidor el
-- brazo no esta animado: las poses son locales de cada cliente, asi que no se usa la mano.)
local function salidaFlecha(character: Model, raiz: BasePart, apuntado: Vector3): Vector3
	local cabeza = character:FindFirstChild("Head")
	local base = if cabeza and cabeza:IsA("BasePart") then cabeza.Position - Vector3.new(0, 0.3, 0) else raiz.Position + Vector3.new(0, 1.3, 0)
	local hacia = Vector3.new(apuntado.X - base.X, 0, apuntado.Z - base.Z)
	local frente = if hacia.Magnitude > 0.1 then hacia.Unit else Vector3.new(raiz.CFrame.LookVector.X, 0, raiz.CFrame.LookVector.Z).Unit
	local salida = base + frente * 1.6
	if (salida - raiz.Position).Magnitude > DISTANCIA_ARCO_MAXIMA then
		return raiz.Position + Vector3.new(0, 1.3, 0)
	end
	return salida
end

-- Dano de una flecha a un enemigo (respeta su resistencia y su escudo frontal)
local function aplicarFlechaEnemigo(player: Player, modelo: Model, raizJugador: BasePart, desde: Vector3)
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") or not MisionMinero.visiblePara(player, modelo) then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raizEnemigo = obtenerParteRaizEnemigo(modelo)
	if not humanoid or humanoid.Health <= 0 or not raizEnemigo then
		return
	end
	local dano = danoDe(player, "arco")
	local cfg = configDe(modelo)
	if cfg and cfg.resistencia > 0 then
		dano = math.max(1, math.floor(dano * (1 - cfg.resistencia) + 0.5))
	end
	local parado = reduccionGuardia(modelo, raizEnemigo, desde)
	if parado > 0 then
		dano = math.max(1, math.floor(dano * (1 - parado) + 0.5))
	end
	dano = math.max(1, math.floor(dano * factorVulnerable(modelo) + 0.5)) -- (2026-12-12) Escarcha del Hacha Nv.10
	modelo:SetAttribute("UltimoAtacante", player.UserId)
	humanoid.Health = math.max(0, humanoid.Health - dano)
	actualizarBarraVidaEnemigo(modelo, humanoid)
	if parado > 0 and humanoid.Health > 0 then
		reaccionarAlEscudo(player, modelo, raizEnemigo, raizJugador, dano)
		return -- parada por el escudo: no cuenta para la Flecha espectral
	end
	reaccionarAlGolpe(player, modelo, raizEnemigo, raizJugador, dano, humanoid.Health <= 0, "arco")
	if humanoid.Health > 0 then
		efectoNivelMaximo(player, modelo, "arco", dano, nil)
	end
end

local function lanzarFlecha(player: Player, character: Model, raizJugador: BasePart, apuntado: Vector3)
	local vel = velocidadFlecha(player)
	local origen = salidaFlecha(character, raizJugador, apuntado)
	local destino = apuntado
	if (destino - origen).Magnitude > ALCANCE_ARCO then
		destino = origen + (destino - origen).Unit * ALCANCE_ARCO
	end
	local velocidad = direccionBalistica(origen, destino, vel, GRAVEDAD_FLECHA) * vel
	local piezas, desplazamientos, modelo = crearFlechaJugador()

	local excluir: { Instance } = { contenedorFlechas() }
	excluirInvisibles(player, excluir)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excluir, plr.Character)
		end
	end
	local monturas = Workspace:FindFirstChild("Monturas")
	if monturas then
		table.insert(excluir, monturas)
	end
	local proyectilesEnemigos = Workspace:FindFirstChild("ProyectilesEnemigos")
	if proyectilesEnemigos then
		table.insert(excluir, proyectilesEnemigos)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.IgnoreWater = true
	params.RespectCanCollide = false -- las piezas de los enemigos pueden no colisionar; se filtra abajo

	local cframes = table.create(#piezas)
	local function colocar(pos: Vector3, haciaDonde: Vector3)
		local base = CFrame.lookAt(pos, pos + haciaDonde)
		for i, off in ipairs(desplazamientos) do
			cframes[i] = base * off
		end
		Workspace:BulkMoveTo(piezas, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local pos = origen
	colocar(pos, velocidad)

	local recorrido = 0
	local terminado = false
	local conexion: RBXScriptConnection? = nil
	-- `enMuneco`: clavada en un muneco de prueba (su reaccion ya la envio golpearMuneco)
	local function acabar(clavada: Vector3?, enMuneco: boolean?)
		if terminado then
			return
		end
		terminado = true
		if conexion then
			conexion:Disconnect()
		end
		if clavada and velocidad.Magnitude > 0.1 then
			local estela = piezas[1]:FindFirstChild("Estela")
			if estela then
				estela:Destroy()
			end
			colocar(clavada - velocidad.Unit * 0.9, velocidad)
			if not enMuneco then
				ReaccionCombate:FireAllClients({ tipo = "flecha", punto = clavada, direccion = velocidad.Unit, atacante = player.UserId })
			end
			task.delay(if enMuneco then 4 else 6, function()
				modelo:Destroy()
			end)
		else
			modelo:Destroy()
		end
	end

	-- Primer choque con algo solido a lo largo de `paso` (ignora piezas sin colision que no son de un enemigo)
	local function choqueSolido(desde: Vector3, paso: Vector3): (RaycastResult?, Model?)
		for _ = 1, 4 do
			local r = Workspace:Raycast(desde, paso, params)
			if not r then
				return nil, nil
			end
			local enemigo = enemigoDe(r.Instance)
			if enemigo then
				return r, enemigo
			end
			if r.Instance == Workspace.Terrain or (r.Instance:IsA("BasePart") and r.Instance.CanCollide) then
				return r, nil
			end
			params:AddToFilter(r.Instance)
		end
		return nil, nil
	end

	conexion = RunService.Heartbeat:Connect(function(dt: number)
		if terminado then
			return
		end
		velocidad -= Vector3.new(0, GRAVEDAD_FLECHA * dt, 0)
		local paso = velocidad * dt
		-- 1) Enemigos vivos cerca de la trayectoria de este paso (el mas cercano al origen del paso)
		local mejor: Model? = nil
		local mejorT = math.huge
		for enemigo, activo in pairs(enemigosActivos) do
			if activo and enemigo.Parent and not enemigo:GetAttribute("Muerto") and MisionMinero.visiblePara(player, enemigo) then
				local raizEnemigo = obtenerParteRaizEnemigo(enemigo)
				local hum = enemigo:FindFirstChildOfClass("Humanoid")
				if raizEnemigo and hum and hum.Health > 0 then
					local radio = math.clamp(raizEnemigo.Size.Magnitude * 0.35, RADIO_FLECHA, 3)
					local d, t = distanciaSegmento(raizEnemigo.Position, pos, pos + paso)
					if d <= radio and t < mejorT then
						mejor = enemigo
						mejorT = t
					end
				end
			end
		end
		-- 2) Raycast: una pieza de un enemigo (o de un muneco de prueba), el terreno o una pieza solida
		local choque, enemigoRayo = choqueSolido(pos, paso)
		-- (2026-12-12) Muneco de prueba: si no hay un enemigo antes, la flecha se clava en el y registra el golpe
		if choque and enemigoRayo and munecosPrueba[enemigoRayo]
			and (not mejor or (choque.Position - pos).Magnitude <= mejorT * paso.Magnitude + 0.5) then
			golpearMuneco(player, enemigoRayo, raizJugador, "arco", choque.Position, velocidad.Unit)
			acabar(choque.Position, true)
			return
		end
		if choque and not mejor and enemigoRayo then
			mejor = enemigoRayo
			mejorT = (choque.Position - pos).Magnitude / math.max(paso.Magnitude, 1e-3)
		end
		if mejor and (not choque or enemigoRayo or mejorT * paso.Magnitude <= (choque.Position - pos).Magnitude + 0.5) then
			aplicarFlechaEnemigo(player, mejor, raizJugador, origen)
			acabar(nil)
			return
		end
		if choque then
			acabar(choque.Position)
			return
		end
		pos += paso
		recorrido += paso.Magnitude
		colocar(pos, velocidad)
		if recorrido >= ALCANCE_ARCO + 5 then
			acabar(nil)
		end
	end)
	task.delay((ALCANCE_ARCO + 5) / VELOCIDAD_FLECHA + 2, function()
		acabar(nil) -- seguridad: nunca queda una flecha volando
	end)
end

DispararArco.OnServerEvent:Connect(function(player: Player, puntoPedido: any)
	if not vectorValido(puntoPedido) then
		return
	end
	local apuntado = puntoPedido :: Vector3
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") then
		return
	end
	if armaEnMano(player) ~= "arco" then
		return
	end
	local ahora = os.clock()
	-- Margen de 0.05 s por la latencia (el cliente espera DURACION_DISPARO_ARCO + 0.05)
	if ahora - (disparoReciente[player] or -math.huge) < ENFRIAMIENTO_ARCO - 0.05 then
		return
	end
	local estado = obtenerEstado(player)
	if estado.bloqueando then
		return -- con el escudo alzado no se dispara
	end
	local costeA = costeEstaminaArco(player)
	if estado.estamina < costeEstaminaReal(player, costeA) then
		Aviso:FireClient(player, "Estamina insuficiente")
		return
	end
	disparoReciente[player] = ahora
	gastarEstamina(estado, costeA)
	sincronizar(player, nil)
	-- Los demas clientes animan el disparo (AnimacionJugadores)
	estado.ultimoTajo = ahora
	estado.seqArco += 1
	player:SetAttribute("AnimArco", Vector2.new(estado.seqArco, 1))

	local personaje: Model = character
	local humano: Humanoid = hum
	local raizJugador: BasePart = raiz
	task.delay(RETRASO_FLECHA, function()
		-- En la suelta tiene que seguir vivo y con el arco en la mano
		if not player.Parent or player.Character ~= personaje or humano.Health <= 0 or armaEnMano(player) ~= "arco" then
			return
		end
		local ok, err = pcall(lanzarFlecha, player, personaje, raizJugador, apuntado)
		if not ok then
			warn("[SistemaCombate] flecha del arco: " .. tostring(err))
		end
	end)
end)

--------------------------------------------------------------------------------
-- (2026-12-23) Guadana Espectral: lanza magica
--------------------------------------------------------------------------------
-- Media guadana morada que vuela recta hacia el punto apuntado, atraviesa hasta `perfora` enemigos y se deshace contra
-- lo solido. El servidor la simula y dana; los clientes la dibujan (EncuentroJefe, tipo = "lanza") con el mismo origen,
-- direccion y hora de salida.
-- Ademas cada golpe normal suelta una HOZ (DATOS.hoz): corta distancia, frena girando y atraviesa hasta 4 enemigos.
do
	local D = GUADANA.DATOS.disparo
	local HOZ = GUADANA.DATOS.hoz
	local Geometria = require(ReplicatedStorage:WaitForChild("GeometriaJefe"))
	local RETRASO = GUADANA.DATOS.duracion * GUADANA.DATOS.impacto
	local encuentro = asegurarRemote("EncuentroJefe")

	function GUADANA.animar(player: Player, variante: number)
		local n = (GUADANA.secuencia[player] or 0) + 1
		GUADANA.secuencia[player] = n
		player:SetAttribute("AnimGuadana", Vector2.new(n, variante))
	end

	local function danar(player: Player, modelo: Model, raizJugador: BasePart, desde: Vector3, mult: number, arma: string): boolean
		if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") or not MisionMinero.visiblePara(player, modelo) then
			return false
		end
		local humanoid = modelo:FindFirstChildOfClass("Humanoid")
		local raizEnemigo = obtenerParteRaizEnemigo(modelo)
		if not humanoid or humanoid.Health <= 0 or not raizEnemigo then
			return false
		end
		local cfg = configDe(modelo)
		local dano = danoDe(player, "guadana") * mult * (1 - (if cfg then cfg.resistencia else 0))
		local parado = reduccionGuardia(modelo, raizEnemigo, desde)
		dano = math.max(1, math.floor(dano * (1 - parado) * factorVulnerable(modelo) + 0.5))
		modelo:SetAttribute("UltimoAtacante", player.UserId)
		humanoid.Health = math.max(0, humanoid.Health - dano)
		actualizarBarraVidaEnemigo(modelo, humanoid)
		if parado > 0 and humanoid.Health > 0 then
			reaccionarAlEscudo(player, modelo, raizEnemigo, raizJugador, dano)
		else
			reaccionarAlGolpe(player, modelo, raizEnemigo, raizJugador, dano, humanoid.Health <= 0, arma)
		end
		return true
	end

	type Vuelo = { mult: number, alcance: number, radio: number, perfora: number, velocidad: number?, duracion: number? }

	-- `vuelo.duracion`: frena hasta pararse (hoz). Sin ella, velocidad constante (lanza).
	local function lanzar(player: Player, origen: Vector3, raizJugador: BasePart, apuntado: Vector3, vuelo: Vuelo)
		local hoz = vuelo.duracion ~= nil
		local delta = apuntado - origen
		local dir = if delta.Magnitude > 0.5 then delta.Unit else raizJugador.CFrame.LookVector
		-- Hasta donde llega: lo primero solido que no sea un enemigo
		local excluir: { Instance } = {}
		for modelo in pairs(enemigosActivos) do
			table.insert(excluir, modelo)
		end
		for modelo in pairs(munecosPrueba) do
			table.insert(excluir, modelo)
		end
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then
				table.insert(excluir, plr.Character)
			end
		end
		local monturas = Workspace:FindFirstChild("Monturas")
		if monturas then
			table.insert(excluir, monturas)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = excluir
		params.IgnoreWater = true
		params.RespectCanCollide = true
		local choque = Workspace:Raycast(origen, dir * vuelo.alcance, params)
		local largo = if choque then math.max(1, (choque.Position - origen).Magnitude) else vuelo.alcance
		local id = player.UserId .. "_" .. (GUADANA.secuencia[player] or 0)
		encuentro:FireAllClients({
			tipo = "lanza", id = id, origen = origen, dir = dir, largo = largo, velocidad = vuelo.velocidad, inicio = Workspace:GetServerTimeNow(),
			alcance = vuelo.alcance, duracion = vuelo.duracion,
		})

		local tocados: { [Model]: boolean } = {}
		local quedan = vuelo.perfora
		local recorrido = 0
		local t0 = os.clock()
		local fin = false
		while not fin and quedan > 0 and player.Parent do
			RunService.Heartbeat:Wait()
			local t = os.clock() - t0
			local nuevo = if hoz
				then Geometria.recorridoHoz(t, vuelo.alcance, vuelo.duracion :: number)
				else t * (vuelo.velocidad :: number)
			nuevo = math.min(largo, nuevo)
			fin = if hoz then t >= (vuelo.duracion :: number) or (choque ~= nil and nuevo >= largo) else nuevo >= largo
			local a, b = origen + dir * recorrido, origen + dir * nuevo
			recorrido = nuevo
			local function alcanza(raiz: BasePart): boolean
				return distanciaSegmento(raiz.Position, a, b) <= vuelo.radio + math.clamp(raiz.Size.Magnitude * 0.2, 0, 2.5)
			end
			for modelo, activo in pairs(enemigosActivos) do
				if quedan > 0 and activo and not tocados[modelo] and modelo.Parent then
					local raiz = obtenerParteRaizEnemigo(modelo)
					if raiz and alcanza(raiz) then
						tocados[modelo] = true
						if danar(player, modelo, raizJugador, origen, vuelo.mult, if hoz then "hoz" else "guadana") then
							quedan -= 1
						end
					end
				end
			end
			for modelo, hitbox in pairs(munecosPrueba) do
				if quedan > 0 and not tocados[modelo] and hitbox.Parent and alcanza(hitbox) then
					tocados[modelo] = true
					quedan -= 1
					golpearMuneco(player, modelo, raizJugador, "guadana", nil, dir, vuelo.mult)
				end
			end
		end
		encuentro:FireAllClients({ tipo = "finLanza", id = id, punto = origen + dir * math.min(recorrido, largo) })
	end

	-- Hacia donde sale la hoz: el enemigo (o muneco) mas cercano delante del jugador; si no hay, al frente
	local function apuntarHoz(player: Player, raiz: BasePart, alcance: number): Vector3
		local mirada = raiz.CFrame.LookVector
		local frente = Vector3.new(mirada.X, 0, mirada.Z)
		frente = if frente.Magnitude > 0.05 then frente.Unit else Vector3.zAxis
		local mejor: Vector3?, menor = nil, alcance + 4
		local function probar(p: BasePart?)
			if not p then
				return
			end
			local d = p.Position - raiz.Position
			local h = Vector3.new(d.X, 0, d.Z)
			-- cono de 40 grados y sin tiros casi verticales
			if h.Magnitude < menor and (h.Magnitude < 4 or frente:Dot(h.Unit) >= 0.766) and math.abs(d.Y) < math.max(6, h.Magnitude * 0.7) then
				mejor, menor = p.Position, h.Magnitude
			end
		end
		for modelo, activo in pairs(enemigosActivos) do
			if activo and modelo.Parent and not modelo:GetAttribute("Muerto") and MisionMinero.visiblePara(player, modelo) then
				probar(obtenerParteRaizEnemigo(modelo))
			end
		end
		for _, hitbox in pairs(munecosPrueba) do
			probar(if hitbox.Parent then hitbox else nil)
		end
		return mejor or raiz.Position + frente * alcance
	end

	-- La llama el aviso de animacion "Guadanazo". Sin estamina para la hoz el golpe es solo fisico.
	function GUADANA.lanzarHoz(player: Player, personaje: Model)
		local estado = obtenerEstado(player)
		local hum = personaje:FindFirstChildOfClass("Humanoid")
		local raiz = personaje:FindFirstChild("HumanoidRootPart")
		if not hum or not raiz or not raiz:IsA("BasePart") or estado.estamina < costeEstaminaReal(player, HOZ.estamina) then
			return
		end
		task.delay(RETRASO, function()
			if not player.Parent or player.Character ~= personaje or hum.Health <= 0 or armaEnMano(player) ~= "guadana" then
				return
			end
			gastarEstamina(estado, HOZ.estamina)
			sincronizar(player, nil)
			local nivel = math.clamp(valorPerfil(player, "NivelGuadana"), 1, GUADANA.DATOS.nivelMaximo)
			local vuelo: Vuelo = {
				mult = HOZ.mult, radio = HOZ.radio, perfora = HOZ.perfora, duracion = HOZ.duracion,
				alcance = HOZ.alcance + (nivel - 1) * HOZ.alcancePorNivel,
			}
			local ok, err = pcall(lanzar, player, raiz.Position + Vector3.new(0, 0.4, 0), raiz, apuntarHoz(player, raiz, vuelo.alcance), vuelo)
			if not ok then
				warn("[SistemaCombate] hoz de la guadana: " .. tostring(err))
			end
		end)
	end

	GUADANA.remoto.OnServerEvent:Connect(function(player: Player, puntoPedido: any)
		if not vectorValido(puntoPedido) then
			return
		end
		local character = player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local raiz = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") or armaEnMano(player) ~= "guadana" then
			return
		end
		local ahora = os.clock()
		local estado = obtenerEstado(player)
		if ahora < (GUADANA.lista[player] or 0) or estado.bloqueando then
			return
		end
		if estado.estamina < costeEstaminaReal(player, D.estamina) then
			Aviso:FireClient(player, "Estamina insuficiente")
			return
		end
		GUADANA.lista[player] = ahora + D.enfriamiento - 0.05
		player:SetAttribute("LanzaGuadanaHasta", Workspace:GetServerTimeNow() + D.enfriamiento)
		gastarEstamina(estado, D.estamina)
		sincronizar(player, nil)
		estado.ultimoTajo = ahora
		GUADANA.animar(player, 4)
		local personaje: Model, humano: Humanoid, raizJugador: BasePart = character, hum, raiz
		task.delay(RETRASO, function()
			if not player.Parent or player.Character ~= personaje or humano.Health <= 0 or armaEnMano(player) ~= "guadana" then
				return
			end
			local ok, err = pcall(lanzar, player, salidaFlecha(personaje, raizJugador, puntoPedido), raizJugador, puntoPedido, D :: any)
			if not ok then
				warn("[SistemaCombate] lanza de la guadana: " .. tostring(err))
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		GUADANA.lista[player] = nil
		GUADANA.secuencia[player] = nil
	end)
end

-- Escudo: el cliente solo avisa de si mantiene la tecla del escudo (F / L2); el servidor decide.
-- Alzarlo tiene un coste inicial; mientras sigue alzado el Heartbeat drena estamina cada vez mas rapido
-- y, si se agota, rompe la guardia (ver el bucle de estamina al final del script).
EscudoEstado.OnServerEvent:Connect(function(player: Player, activar: any)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local e = obtenerEstado(player)
	local ahora = os.clock()

	if activar == true then
		if e.bloqueando then
			return
		end
		if not escudoEnMano(player) then
			Aviso:FireClient(player, "El escudo está en tu espalda: equípalo con la tecla 2")
			sincronizar(player, "enfundado")
			return
		end
		if ahora < e.cooldownHasta then
			sincronizar(player, "cooldown")
			return
		end
		local coste = costeActivacion(player)
		if e.estamina < costeEstaminaReal(player, coste) then
			Aviso:FireClient(player, "Estamina insuficiente para alzar el Escudo")
			sincronizar(player, "sin_estamina")
			return
		end
		gastarEstamina(e, coste)
		e.bloqueando = true
		e.guardiaDesde = ahora
		sincronizar(player, "activar")
	elseif e.bloqueando then
		bajarGuardia(player, e, COOLDOWN_TRAS_GUARDIA, "desactivar")
	end
end)

-- Hotbar ranura 2: el escudo pasa de la mano a la espalda (o al reves). El servidor decide y publica
-- el resultado en el atributo EscudoEnMano; si estaba alzado se baja antes de enfundarlo.
AlternarEscudo.OnServerEvent:Connect(function(player: Player, quiereEnMano: any)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not hum or hum.Health <= 0 then
		return
	end
	local ahora = os.clock()
	if ahora - (ultimoAlternarEscudo[player] or 0) < ENFRIAMIENTO_ALTERNAR_ESCUDO then
		return
	end
	ultimoAlternarEscudo[player] = ahora

	local nuevo = if type(quiereEnMano) == "boolean" then quiereEnMano else not escudoEnMano(player)
	if nuevo == escudoEnMano(player) then
		return
	end
	local e = obtenerEstado(player)
	if not nuevo and e.bloqueando then
		bajarGuardia(player, e, COOLDOWN_TRAS_GUARDIA, "desactivar")
	end
	player:SetAttribute("EscudoEnMano", nuevo)
	task.spawn(equiparEscudoVisual, player, character)
end)

-- Voltereta: el cliente la ejecuta al instante (solo si ve estamina suficiente en EstaminaActual) y
-- avisa SIEMPRE, tambien con AnimationIds propios. Aqui se valida (vivo, enfriamiento y estamina), se
-- cobra COSTE_VOLTERETA y, si es la procedural, se publica en el atributo AnimVoltereta =
-- Vector2(seq, tipo 1..4) para los demas clientes.
local ENFRIAMIENTO_VOLTERETA = 1.5
local TIPOS_VOLTERETA = 4
local volteretas: { [Player]: { seq: number, t: number } } = {}

local function registrarVoltereta(player: Player, tipo: number, procedural: boolean)
	local v = volteretas[player] or { seq = 0, t = 0 }
	volteretas[player] = v
	local ahora = os.clock()
	if ahora - v.t < ENFRIAMIENTO_VOLTERETA - 0.25 then
		return -- margen por latencia
	end
	local e = obtenerEstado(player)
	if e.estamina < costeEstaminaReal(player, COSTE_VOLTERETA) - 0.5 then
		-- El cliente ya comprueba la estamina; esto solo pasa por latencia o con un cliente modificado.
		Aviso:FireClient(player, "Estamina insuficiente para rodar")
		sincronizar(player, "sin_estamina_voltereta")
		return
	end
	gastarEstamina(e, COSTE_VOLTERETA)
	sincronizar(player, nil)
	v.t = ahora
	-- (2026-12-23) i-frames de la voltereta frente a La Parca y su cortejo (reloj del servidor, ver DanarJugadorPorEnemigo)
	player:SetAttribute("EsquivaHasta", ahora + DatosPrimerJefe.ENCUENTRO.iframesVoltereta)
	if procedural then
		v.seq += 1
		player:SetAttribute("AnimVoltereta", Vector2.new(v.seq, math.clamp(math.floor(tipo), 1, TIPOS_VOLTERETA)))
	end
end

-- (2026-12-23) DASH SOMBRIO (Vestido de la Parca). Como la voltereta, el cliente se mueve al instante (la fisica de su
-- personaje es suya) y avisa con origen y destino. Aqui se valida (vestido puesto, vivo, a pie, sin guardia, distancia,
-- enfriamiento y estamina), se cobra, se da la esquiva y se publica para que los demas clientes vean el humo.
do
	local DASH = require(ReplicatedStorage:WaitForChild("AnimacionesExtra")).DASH
	local DashSombra = asegurarRemote("DashSombra")
	local ultimos: { [Player]: { t: number, seq: number } } = setmetatable({}, { __mode = "k" }) :: any
	local function valido(v: any): boolean
		return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e5
	end
	DashSombra.OnServerEvent:Connect(function(player: Player, desde: any, hasta: any)
		local character = player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local raiz = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") or not valido(desde) or not valido(hasta) then
			return
		end
		local e = obtenerEstado(player)
		if not character:FindFirstChild(DASH.pieza) or hum.Sit or player:GetAttribute("Montado") == true or e.bloqueando then
			return
		end
		if (hasta - desde).Magnitude > DASH.distancia * 1.6 or math.min((raiz.Position - desde).Magnitude, (raiz.Position - hasta).Magnitude) > 20 then
			return
		end
		local u = ultimos[player] or { t = -math.huge, seq = 0 }
		ultimos[player] = u
		local ahora = os.clock()
		if ahora - u.t < DASH.enfriamiento - 0.3 then
			return -- margen por latencia
		end
		if e.estamina < costeEstaminaReal(player, DASH.estamina) - 0.5 then
			Aviso:FireClient(player, "Estamina insuficiente para el dash")
			sincronizar(player, "sin_estamina_voltereta")
			return
		end
		gastarEstamina(e, DASH.estamina)
		sincronizar(player, nil)
		u.t = ahora
		u.seq += 1
		local previa = player:GetAttribute("EsquivaHasta")
		player:SetAttribute("EsquivaHasta", math.max(if type(previa) == "number" then previa else 0, ahora + DASH.esquiva))
		player:SetAttribute("DashDesde", desde)
		player:SetAttribute("DashHasta", hasta)
		player:SetAttribute("AnimDash", u.seq)
	end)
end

-- Animaciones de combate (tajo y voltereta): se validan y se publican para el resto de clientes.
-- "Voltereta" admite un tercer argumento: false si el cliente usa una AnimationTrack propia (el Animator
-- ya la replica y solo hay que cobrar la estamina).
AnimacionCombateRemote.OnServerEvent:Connect(function(player: Player, accion: any, variante: any, procedural: any)
	if (accion ~= "Tajo" and accion ~= "Mazazo" and accion ~= "Hachazo" and accion ~= "Guadanazo" and accion ~= "Voltereta" and accion ~= "Arco") or type(variante) ~= "number" or variante ~= variante then
		return
	end
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not hum or hum.Health <= 0 then
		return
	end
	if accion == "Voltereta" then
		registrarVoltereta(player, variante, procedural ~= false)
		return
	end
	if accion == "Arco" then
		-- (2026-12-07) Disparo con arco: solo con una Tool TipoArma = "Arco" en la mano; se publica en AnimArco
		local arco = character:FindFirstChildOfClass("Tool")
		if not arco or arco:GetAttribute("TipoArma") ~= "Arco" then
			return
		end
		local e = obtenerEstado(player)
		local ahora = os.clock()
		if e.bloqueando or ahora - e.ultimoTajo < ENFRIAMIENTO_ARCO then
			return
		end
		e.ultimoTajo = ahora
		e.seqArco += 1
		player:SetAttribute("AnimArco", Vector2.new(e.seqArco, 1))
		return
	end
	-- El arma de la mano tiene que ser la de la animacion
	local arma = armaEnMano(player)
	local armaDeLaAnimacion = if accion == "Mazazo" then "maza" elseif accion == "Hachazo" then "hacha" elseif accion == "Guadanazo" then "guadana" else "espada"
	if arma ~= armaDeLaAnimacion then
		return
	end
	local e = obtenerEstado(player)
	local ahora = os.clock()
	local enfriamiento = if accion == "Mazazo" then ENFRIAMIENTO_MAZA elseif accion == "Hachazo" then ENFRIAMIENTO_HACHA elseif accion == "Guadanazo" then GUADANA.DATOS.enfriamiento else ENFRIAMIENTO_ATAQUE
	if e.bloqueando or ahora - e.ultimoTajo < enfriamiento - 0.08 then
		return
	end
	e.ultimoTajo = ahora
	if accion == "Mazazo" then
		e.seqMazazo += 1
		player:SetAttribute("AnimMazazo", Vector2.new(e.seqMazazo, math.clamp(math.floor(variante), 1, VARIANTES_MAZAZO)))
	elseif accion == "Hachazo" then
		-- (2026-12-09) Hacha Vikinga: los demas clientes la animan con AnimHachazo (AnimacionJugadores)
		e.seqHachazo += 1
		player:SetAttribute("AnimHachazo", Vector2.new(e.seqHachazo, math.clamp(math.floor(variante), 1, VARIANTES_HACHAZO)))
	elseif accion == "Guadanazo" then
		GUADANA.animar(player, math.clamp(math.floor(variante), 1, GUADANA.VARIANTES))
		GUADANA.lanzarHoz(player, character)
	else
		e.seqTajo += 1
		player:SetAttribute("AnimTajo", Vector2.new(e.seqTajo, math.clamp(math.floor(variante), 1, VARIANTES_TAJO)))
	end
end)

-- Escaneo de enemigos (Arana, Golem, Lobo y Bandidos)
local function esModeloEnemigo(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(inst) then
		return false
	end
	local hum = inst:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	if inst.Name == "NPC_Mercader" or inst.Name == "NPC_Cazador" or inst.Name == "NPC_Herrero"
		or inst.Name == "NPC_Mago" or inst.Name == "NPC_Jinete" then
		return false
	end
	return true
end

local function escanearCarpeta(contenedor: Instance)
	for _, desc in ipairs(contenedor:GetDescendants()) do
		if esModeloEnemigo(desc) and desc.Parent then
			registrarEnemigo(desc :: Model, desc.Parent)
		end
	end
end

local enemigosMision = Workspace:FindFirstChild("EnemigosMision")
if enemigosMision then
	escanearCarpeta(enemigosMision)
end

local mapaMedieval = Workspace:FindFirstChild("MapaMedieval")
if mapaMedieval then
	escanearCarpeta(mapaMedieval)
end

-- Enemigos sueltos directamente en Workspace (sin zona todavia): solo con atributo TipoEnemigo, asi los
-- NPC_* con Humanoid de Workspace no se registran como enemigos. Reaparecen en Workspace.
local function enemigoSuelto(inst: Instance): boolean
	return type(inst:GetAttribute("TipoEnemigo")) == "string" and esModeloEnemigo(inst)
end
for _, hijo in ipairs(Workspace:GetChildren()) do
	if enemigoSuelto(hijo) then
		registrarEnemigo(hijo :: Model, Workspace)
	end
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "MapaMedieval" or child.Name == "EnemigosMision" then
		task.wait(0.2)
		escanearCarpeta(child)
	elseif enemigoSuelto(child) then
		registrarEnemigo(child :: Model, Workspace)
	end
end)

-- Estamina: con el escudo alzado se drena cada frame (cada vez mas deprisa segun el tiempo en guardia)
-- y al llegar a 0 la guardia se rompe. Con el escudo bajado se regenera, salvo durante RETRASO_REGEN
-- despues de cualquier gasto (escudo, espada o voltereta). Mover la camara no gasta nada.
RunService.Heartbeat:Connect(function(dt: number)
	local ahora = os.clock()
	for player, e in pairs(estadosEscudo) do
		if player.Parent then
			e.maxEstamina = maxEstamina(player)
			if e.bloqueando then
				local anterior = math.floor(e.estamina)
				gastarEstamina(e, drenajeEscudo(player, ahora - e.guardiaDesde) * dt)
				if e.estamina <= 0 then
					Aviso:FireClient(player, "Sin estamina: tu guardia se ha roto")
					bajarGuardia(player, e, COOLDOWN_GUARDIA_ROTA, "guardia_rota")
				elseif math.floor(e.estamina) ~= anterior then
					player:SetAttribute("EstaminaActual", math.floor(e.estamina))
				end
			elseif ahora >= e.regenDesde and e.estamina < e.maxEstamina then
				local anterior = math.floor(e.estamina)
				e.estamina = math.min(e.maxEstamina, e.estamina + REGEN_ESTAMINA_SEG * dt)
				if math.floor(e.estamina) ~= anterior then
					player:SetAttribute("EstaminaActual", math.floor(e.estamina))
				end
			end
		end
	end
end)

local function alEntrar(player: Player)
	local perfil = player:WaitForChild("Perfil", 10)
	obtenerEstado(player)
	-- Coste publicado para que el cliente (Voltereta, Hotbar) no ruede sin estamina suficiente. Con la Pocion
	-- de Reduccion de Estamina baja (y vuelve al caducar: SistemaEconomia borra el atributo del buff).
	local function publicarCosteVoltereta()
		player:SetAttribute("CosteVoltereta", math.ceil(costeEstaminaReal(player, COSTE_VOLTERETA)))
	end
	publicarCosteVoltereta()
	local atributoBuff = Pociones.DEF.Estamina.atributo
	if atributoBuff then
		player:GetAttributeChangedSignal(atributoBuff):Connect(publicarCosteVoltereta)
	end
	sincronizar(player, "inicio")

	local nivelEscudo = perfil and perfil:FindFirstChild("NivelEscudo")
	if nivelEscudo and nivelEscudo:IsA("IntValue") then
		nivelEscudo.Changed:Connect(function()
			if player.Character then
				equiparEscudoVisual(player, player.Character)
			end
		end)
	end

	local afilado = perfil and perfil:FindFirstChild("Afilado")
	if afilado and afilado:IsA("IntValue") then
		afilado.Changed:Connect(function()
			actualizarVisualEspada(player)
			actualizarParticulasArmas(player)
		end)
	end

	for _, campoNivel in ipairs({ "NivelMaza", "NivelHacha", "NivelArco", "NivelBaculo", "NivelGuadana" }) do
		local nv = perfil and perfil:FindFirstChild(campoNivel)
		if nv and nv:IsA("IntValue") then
			nv.Changed:Connect(function()
				-- (2026-12-10) primero el aspecto del nuevo tramo/nivel (y la funda, que copia el visual), luego los efectos
				actualizarVisualArmas(player)
				actualizarEspadaEnfundada(player)
				actualizarParticulasArmas(player)
			end)
		end
	end

	-- Espada enfundada: se revisa cada vez que una Tool entra o sale del personaje o de la Backpack
	-- (al equipar/desequipar la Tool pasa de un contenedor a otro; se evalua al final del frame).
	local revisionPendiente = false
	local function programarRevision()
		if revisionPendiente then
			return
		end
		revisionPendiente = true
		task.defer(function()
			revisionPendiente = false
			actualizarVisualArmas(player) -- (2026-12-10) armas recien entregadas (plantilla Nv.1) -> su nivel real
			actualizarEspadaEnfundada(player)
			actualizarParticulasArmas(player)
		end)
	end
	local function revisarFunda(hijo: Instance)
		if hijo:IsA("Tool") then
			programarRevision()
		end
	end
	-- La Backpack se recrea en cada aparicion (y a veces justo despues de CharacterAdded): se vigila
	-- cualquier Backpack nueva que reciba el jugador.
	local function vigilarMochila(mochila: Instance)
		if mochila:IsA("Backpack") then
			mochila.ChildAdded:Connect(revisarFunda)
			mochila.ChildRemoved:Connect(revisarFunda)
			programarRevision() -- reevaluar la funda con la Backpack nueva
		end
	end
	player.ChildAdded:Connect(vigilarMochila)
	local mochilaActual = player:FindFirstChildOfClass("Backpack")
	if mochilaActual then
		vigilarMochila(mochilaActual)
	end

	-- (2026-12-04, noche) Al cambiar el arma del hueco 1 (intercambio en el inventario) las Tools no se
	-- mueven, pero si cambia cual se lleva en la mano: hay que rehacer la funda del costado.
	local datosInv = player:WaitForChild("InventarioDatos", 20)
	if datosInv then
		datosInv:GetAttributeChangedSignal("H1"):Connect(programarRevision)
		programarRevision()
		-- El escudo dibujado (mano o espalda) sigue al objeto del hueco 2
		datosInv:GetAttributeChangedSignal("H2"):Connect(function()
			if player.Character then
				task.spawn(equiparEscudoVisual, player, player.Character)
			end
		end)
	end

	local function prepararPersonaje(character: Model)
		character.ChildAdded:Connect(revisarFunda)
		character.ChildRemoved:Connect(revisarFunda)
		local hum = character:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				local funda = character:FindFirstChild("EspadaEnfundada")
				if funda then
					funda:Destroy()
				end
			end)
		end
		character:SetAttribute("Aparecio", os.clock())
		darArma(player, character)
		asegurarEspada(player, character)
		equiparEscudoVisual(player, character)
		-- Maza con pinchos: durante la gracia de reaparicion la Backpack puede sustituirse; se repone cada 0.5 s
		task.spawn(function()
			for _ = 1, 100 do
				if player:GetAttribute("DatosCargados") == true or not player.Parent then
					break
				end
				task.wait(0.1)
			end
			local fin = os.clock() + ObjetosUnicos.GRACIA_REAPARICION
			while os.clock() < fin do
				if player.Character ~= character or not character.Parent or not player.Parent then
					return
				end
				pcall(reponerMaza, player)
				task.wait(0.5)
			end
		end)
	end

	if player:GetAttribute("EscudoEnMano") == nil then
		player:SetAttribute("EscudoEnMano", true)
	end

	player.CharacterAdded:Connect(function(character)
		local e = obtenerEstado(player)
		e.bloqueando = false
		e.guardiaDesde = 0
		e.estamina = e.maxEstamina -- se reaparece descansado
		e.regenDesde = 0
		sincronizar(player, "inicio")
		prepararPersonaje(character)
	end)
	-- Con varios clientes la apariencia se carga despues de CharacterAdded y es cuando Roblox sustituye
	-- la Backpack; esto avisa en el momento exacto para devolver la espada sin esperar al vigilante.
	player.CharacterAppearanceLoaded:Connect(function(character)
		if player.Character == character then
			task.defer(darArma, player, character)
			task.defer(reponerMaza, player)
		end
	end)
	player.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Backpack") then
			task.defer(reponerMaza, player)
		end
	end)
	if player.Character then
		prepararPersonaje(player.Character)
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player)
	golpeReciente[player] = nil
	rayoReciente[player] = nil
	disparoReciente[player] = nil
	estadosEscudo[player] = nil
	ultimoAlternarEscudo[player] = nil
	volteretas[player] = nil
	tandasMuneco[player] = nil
	rachasArco[player] = nil
end)