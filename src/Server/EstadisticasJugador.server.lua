--!strict
-- Estadisticas del jugador, DataStore, subida de nivel (1 punto por nivel) y atributos.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
if not Remotes then
	Remotes = Instance.new("Folder")
	Remotes.Name = "Remotes"
	Remotes.Parent = ReplicatedStorage
end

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

local SubirNivel = asegurarRemote("SubirNivel")
local GastarPuntoAtributo = asegurarRemote("GastarPuntoAtributo")
local EstadoAtributos = asegurarRemote("EstadoAtributos")
local Aviso = asegurarRemote("Aviso")

local store = DataStoreService:GetDataStore("EstadisticasJugador_v2")

local PUNTOS_POR_NIVEL = 1
local BONO_FUERZA_PUNTO = 3
local BONO_ESTAMINA_PUNTO = 1
local BONO_VIDA_PUNTO = 1
local BONO_DEFENSA_PUNTO = 1

local VALORES_POR_DEFECTO = {
	Nivel = 1,
	Oro = 100,
	Fuerza = 10,
	XP = 0,
}

local PERFIL_POR_DEFECTO = {
	Estamina = 1,
	Vida = 1,
	Defensa = 1,
	Afilado = 1,
	NivelEscudo = 1,
	-- Herreria (secciones del menu del Herrero, 2026-12-01): nivel de la maza con pinchos y refuerzo de
	-- cada ranura de armadura (Casco/Coraza/Perneras). Los refuerzos suman +1 Defensa por nivel SOLO
	-- mientras haya una pieza puesta en esa ranura (SistemaInventario los incluye en DefensaArmadura).
	NivelMaza = 1,
	NivelHacha = 1,
	NivelArco = 1,
	NivelBaculo = 1,
	NivelGuadana = 1,
	MejoraCasco = 0,
	MejoraCoraza = 0,
	MejoraPerneras = 0,
	PuntosAtributo = 0,
	Savia = 0,
	Cuarzo = 0,
	Carbon = 0, -- Carbon picado en la ZonaCarbon con el Pico (Mineria); material apilable del inventario
	Hierro = 0, -- Mena de hierro picada en las Minas de Hierro (Mineria); material apilable del inventario
	LingoteHierro = 0, -- 1 Hierro + 1 Carbon en el horno de la Herreria (SistemaForjaHierro); material apilable
	-- (2026-12-05) Minas de Amatista: Amatista picada con el Pico (Mineria, se vende al Mercader) y el Nucleo de
	-- Amatista, objeto especial de MISION (botin del 10% del Guardian de Amatista, BotinEnemigos). Ambos son
	-- materiales apilables del inventario.
	Amatista = 0,
	NucleoAmatista = 0,
	Tela = 0,
	MisionMercader = 5,
	MisionCazador = 5,
	PaseReclamado = 0,
	Pociones = 0, -- Pociones de Curacion en inventario (Mercader; se usan con R)
	-- (2026-12-09) Pociones del Comerciante Clandestino (ReplicatedStorage.Pociones): consumibles temporales
	PocionesEstamina = 0, -- Pocion de Reduccion de Estamina
	PocionesFuerza = 0, -- Pocion de Aumento de Fuerza
	PocionesDefensa = 0, -- Pocion de Aumento de Defensa
	-- Barra de 4 huecos de pociones (BarraPociones): codigo de la pocion de cada hueco (0 vacio, 1 Curacion,
	-- 2 Estamina, 3 Fuerza, 4 Defensa) y hueco activo (1..4, Q lo cambia y R lo bebe)
	HuecoPocion1 = 1,
	HuecoPocion2 = 2,
	HuecoPocion3 = 3,
	HuecoPocion4 = 4,
	HuecoPocionActivo = 1,
	TieneVaritaBurbujas = 0, -- 1 = compro la Varita de Burbujas al Alquimista (SistemaAlquimista la entrega al aparecer)
	TienePico = 0, -- 1 = compro el Pico al Demoledor (SistemaNPCsChozas lo entrega al aparecer)
	TieneFlautaPan = 0, -- 1 = compro la Flauta de Pan al Medico Brujo (SistemaNPCsChozas la entrega al aparecer)
	TieneLinterna = 0,
	-- Armadura de cuarzo del Picapedrero (SistemaPicapedrero la entrega al aparecer; 0 = la perdio o la borro)
	TieneCascoCuarzo = 0,
	TieneCorazaCuarzo = 0,
	TienePernerasCuarzo = 0,
	-- Armadura de hierro del yunque de la Herreria (SistemaForjaHierro; mismo patron que la de cuarzo)
	TieneCascoHierro = 0,
	TieneCorazaHierro = 0,
	TienePernerasHierro = 0,
	-- Maza con pinchos: botin (10%) del Trol de las Cavernas (SistemaCombate la reentrega al aparecer)
	TieneMazaPinchos = 0,
	-- Montura (2026-12-04, SistemaMontura): 1 = compro su caballo en el establo (se invoca con V).
	-- Se publica en el atributo TieneMontura (bool) del Player.
	TieneMontura = 0,
	-- Invocadores de mascota comprados en el establo (ReplicatedStorage.Mascotas; mismo patron que la armadura
	-- de cuarzo: SistemaMascotas los reentrega al aparecer, 0 = lo perdio o lo borro). La mascota que va
	-- PUESTA no se guarda aqui: es la ranura AM1 del inventario (SistemaInventario, InventarioJugador_v1).
	-- (2026-12-04, tarde) Solo queda la Zanahoria Carmesí; el Farol de Hada y el Huevo de Dragón se retiraron.
	TieneZanahoriaCarmesi = 0,
	-- (2026-12-05) Amatista Reluciente (Slime Amatista): NO se compra, es botin del 10% del Espiritu
	-- Amatista (BotinEnemigos). Mismo trato que los demas invocadores (SistemaMascotas lo reentrega).
	TieneAmatistaReluciente = 0,
	-- (2026-12-05) Cadena de mision Caballero Jinete <-> Mago Alfredo (SistemaJinete / SistemaMago):
	--   0 bloqueada/disponible, 1 hablar con el Mago, 2 conseguir un Nucleo de Amatista, 3 volver con el Jinete,
	--   4 completada (tiendas del Jinete y del Mago abiertas).
	MisionJineteMago = 0,
	-- Baculo de Amatista (tienda del Mago Alfredo, 30 Amatista): arma principal unica (ObjetosUnicos), hueco H1.
	TieneBaculoAmatista = 0,
	-- (2026-12-07) Mision del Cura (SistemaCura), disponible con MisionJineteMago = 4:
	--   0 sin aceptar, 1 aceptada (matar los 5 esqueletos del Cementerio), 2 completada (Libro de los Muertos).
	MisionCura = 0,
	-- Esqueletos de la mision ya derrotados por este jugador (mascara de bits 0..31, uno por esqueleto): los que
	-- tienen su bit no vuelven a aparecer para el.
	EsqueletosCementerio = 0,
	-- Libro de los Muertos (recompensa del Cura): objeto unico (ObjetosUnicos) que habilita el altar del Cementerio.
	TieneLibroDeLosMuertos = 0,
	-- (2026-12-09) Botin de los Esqueletos Vikingos (BotinEnemigos, 15% cada uno): objetos unicos (ObjetosUnicos;
	-- 1 = lo tiene, -1 = guardado en el almacen de Paco). Casco Vikingo (A1, Guerrero), Hacha Vikinga (arma
	-- principal, Guerrero) y Arco Esqueleto (arma principal, Arquero).
	TieneCascoVikingo = 0,
	TieneHachaVikinga = 0,
	TieneArcoEsqueleto = 0,
	-- (2026-12-23) Recompensas de La Parca: Guadana Espectral y Vestido (mismo trato que el botin vikingo)
	TieneGuadanaEspectral = 0,
	TieneVestidoParca = 0,
	-- 1 = este jugador ya invoco al jefe en el altar del Cementerio: desde entonces los esqueletos del Cementerio
	-- reaparecen con normalidad (modo farmeo) en cualquier servidor en el que este (SistemaCura).
	JefeCementerioInvocado = 0,
	-- (2026-12-22) Mision del Demoledor (MisionMineroService; estados en ReplicatedStorage.MisionMinero): 0 sin aceptar,
	-- 1 cazando a los 5 Duendes de Esporas, 2 reclamar la seta al Duende Rey, 3 lleva la seta, 4 completada (tienda del
	-- Demoledor abierta y duendes con reaparicion ilimitada). Los guardados antiguos empiezan en 0.
	MisionMinero = 0,
	-- Duendes de Esporas ya derrotados en la mision (mascara de bits 0..31, uno por duende)
	DuendesEsporaDerrotados = 0,
	-- 1 = lleva la Seta misteriosa (objeto unico de la mision; solo en el estado 3)
	TieneSetaMisteriosa = 0,
}

-- Atributos del Player que reflejan campos del Perfil (los leen los clientes sin esperar a la carpeta)
local ATRIBUTO_TIENE_MONTURA = "TieneMontura"

-- Defensa extra de la armadura equipada (A1..A3): la publica SistemaInventario en este atributo del Player.
-- No se guarda en el Perfil: se recalcula siempre con lo que lleva puesto.
local ATRIBUTO_DEFENSA_ARMADURA = "DefensaArmadura"

local function defensaArmadura(player: Player): number
	local v = player:GetAttribute(ATRIBUTO_DEFENSA_ARMADURA)
	return if type(v) == "number" then math.max(0, v) else 0
end

local MAX_POCIONES = 20 -- tope de inventario (debe coincidir con ReplicatedStorage.Pociones)
local MAX_POCIONES_BUFF = 10 -- tope de cada pocion del Comerciante Clandestino (ReplicatedStorage.Pociones)

-- (2026-12-09) Formulas compartidas con el HUD y el panel de atributos (ReplicatedStorage.Progresion)
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))

local function vidaMaxima(nivel: number, nivelVida: number): number
	return Progresion.vidaMaxima(nivel, nivelVida)
end

local function clave(player: Player): string
	return "jugador_" .. tostring(player.UserId)
end

local function aplicarVida(player: Player, curar: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local stats = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	local nivel = stats and stats:FindFirstChild("Nivel") :: IntValue?
	local nivelVida = perfil and perfil:FindFirstChild("Vida") :: IntValue?
	if not humanoid or not nivel then
		return
	end
	local vVida = if nivelVida then nivelVida.Value else 1
	local maximo = vidaMaxima(nivel.Value, vVida)
	humanoid.MaxHealth = maximo
	if curar or humanoid.Health <= 0 then
		humanoid.Health = maximo
	else
		humanoid.Health = math.min(humanoid.Health, maximo)
	end
end

local function enviarEstadoAtributos(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not stats or not perfil then
		return
	end
	local puntos = perfil:FindFirstChild("PuntosAtributo") :: IntValue?
	local fuerza = stats:FindFirstChild("Fuerza") :: IntValue?
	local estamina = perfil:FindFirstChild("Estamina") :: IntValue?
	local vida = perfil:FindFirstChild("Vida") :: IntValue?
	local defensa = perfil:FindFirstChild("Defensa") :: IntValue?
	local nivel = stats:FindFirstChild("Nivel") :: IntValue?

	local defensaBase = if defensa then defensa.Value else 1
	local extraArmadura = defensaArmadura(player)
	EstadoAtributos:FireClient(player, {
		puntos = if puntos then puntos.Value else 0,
		fuerza = if fuerza then fuerza.Value else 10,
		estamina = if estamina then estamina.Value else 1,
		vida = if vida then vida.Value else 1,
		defensa = defensaBase,
		defensaArmadura = extraArmadura, -- piezas equipadas (cuarzo 5/3/2, hierro 8/5/3: Coraza > Casco > Perneras)
		defensaTotal = math.max(1, defensaBase) + extraArmadura, -- la que usa SistemaCombate
		vidaMax = vidaMaxima(if nivel then nivel.Value else 1, if vida then vida.Value else 1),
		estaminaMax = Progresion.estaminaMaxima(if estamina then estamina.Value else 1),
		mitigacion = Progresion.mitigacion(math.max(1, defensaBase) + extraArmadura),
		xpSiguiente = Progresion.xpParaSubir(if nivel then nivel.Value else 1),
	})
end

local function cargar(player: Player, stats: Folder, perfil: Folder)
	local ok, datos = pcall(function()
		return store:GetAsync(clave(player))
	end)
	if ok and type(datos) == "table" then
		local guardadosStats = if type(datos.leaderstats) == "table" then datos.leaderstats else datos
		local guardadosPerfil = if type(datos.perfil) == "table" then datos.perfil else {}

		for nombre, _ in pairs(VALORES_POR_DEFECTO) do
			local obj = stats:FindFirstChild(nombre)
			if obj and obj:IsA("IntValue") and type(guardadosStats[nombre]) == "number" then
				obj.Value = guardadosStats[nombre]
			end
		end
		for nombre, _ in pairs(PERFIL_POR_DEFECTO) do
			local obj = perfil:FindFirstChild(nombre)
			if obj and obj:IsA("IntValue") and type(guardadosPerfil[nombre]) == "number" then
				obj.Value = guardadosPerfil[nombre]
			end
		end
	elseif not ok then
		warn("[EstadisticasJugador] Error al cargar datos de " .. player.Name .. ": " .. tostring(datos))
	end

	-- Migracion de mascotas (2026-12-04, tarde): la antigua Zanahoria Dorada pasa a ser la Zanahoria Carmesí.
	-- El Farol de Hada y el Huevo de Dragón se retiraron de la tienda y del inventario.
	local zanahoria = perfil:FindFirstChild("TieneZanahoriaCarmesi")
	if zanahoria and zanahoria:IsA("IntValue") then
		local vieja = if ok and type(datos) == "table" and type(datos.perfil) == "table" then datos.perfil.TieneZanahoriaDorada else nil
		if zanahoria.Value < 1 and type(vieja) == "number" and vieja >= 1 then
			zanahoria.Value = 1
		end
	end

	-- (2026-12-23) La Varita de Burbujas sustituye a un objeto retirado del Alquimista: quien lo compro conserva la suya
	-- (1 = comprada, -1 = guardada en el almacen de Paco)
	local varita = perfil:FindFirstChild("TieneVaritaBurbujas")
	if varita and varita:IsA("IntValue") and ok and type(datos) == "table" and type(datos.perfil) == "table" then
		local vieja = datos.perfil.TienePipa
		if datos.perfil.TieneVaritaBurbujas == nil and type(vieja) == "number" then
			varita.Value = math.clamp(vieja, -1, 1)
		end
	end

	local mm = perfil:FindFirstChild("MisionMercader") :: IntValue?
	local mc = perfil:FindFirstChild("MisionCazador") :: IntValue?
	if mm then
		mm.Value = math.clamp(mm.Value, 5, 50)
	end
	if mc then
		mc.Value = math.clamp(mc.Value, 5, 50)
	end
	local pociones = perfil:FindFirstChild("Pociones") :: IntValue?
	if pociones then
		pociones.Value = math.clamp(pociones.Value, 0, MAX_POCIONES)
	end
	-- (2026-12-09) Pociones del Comerciante Clandestino y huecos de la barra de pociones
	for _, nombre in ipairs({ "PocionesEstamina", "PocionesFuerza", "PocionesDefensa" }) do
		local v = perfil:FindFirstChild(nombre) :: IntValue?
		if v then
			v.Value = math.clamp(v.Value, 0, MAX_POCIONES_BUFF)
		end
	end
	for i = 1, 4 do
		local v = perfil:FindFirstChild("HuecoPocion" .. i) :: IntValue?
		if v then
			v.Value = math.clamp(v.Value, 0, 4)
		end
	end
	local huecoActivo = perfil:FindFirstChild("HuecoPocionActivo") :: IntValue?
	if huecoActivo then
		huecoActivo.Value = math.clamp(huecoActivo.Value, 1, 4)
	end
	local misionJinete = perfil:FindFirstChild("MisionJineteMago") :: IntValue?
	if misionJinete then
		misionJinete.Value = math.clamp(misionJinete.Value, 0, 4)
	end
	local misionCura = perfil:FindFirstChild("MisionCura") :: IntValue?
	if misionCura then
		misionCura.Value = math.clamp(misionCura.Value, 0, 2)
	end
	local esqueletos = perfil:FindFirstChild("EsqueletosCementerio") :: IntValue?
	if esqueletos then
		esqueletos.Value = math.clamp(esqueletos.Value, 0, 31)
	end
	local libro = perfil:FindFirstChild("TieneLibroDeLosMuertos") :: IntValue?
	if libro then
		-- (2026-12-09) -1 = guardado en el almacen de Paco (ObjetosUnicos.EN_ALMACEN): antes se acotaba a 0..1 y el
		-- libro guardado se daba por perdido al volver a entrar
		libro.Value = math.clamp(libro.Value, -1, 1)
	end
	-- (2026-12-09) Botin de los Esqueletos Vikingos: 0/1, o -1 si esta guardado en el almacen de Paco
	for _, nombre in ipairs({ "TieneCascoVikingo", "TieneHachaVikinga", "TieneArcoEsqueleto", "TieneGuadanaEspectral", "TieneVestidoParca" }) do
		local v = perfil:FindFirstChild(nombre) :: IntValue?
		if v then
			v.Value = math.clamp(v.Value, -1, 1)
		end
	end
	local jefeCementerio = perfil:FindFirstChild("JefeCementerioInvocado") :: IntValue?
	if jefeCementerio then
		jefeCementerio.Value = math.clamp(jefeCementerio.Value, 0, 1)
	end
	-- (2026-12-22) Mision del Demoledor
	for nombre, maximo in pairs({ MisionMinero = 4, DuendesEsporaDerrotados = 31, TieneSetaMisteriosa = 1 }) do
		local v = perfil:FindFirstChild(nombre) :: IntValue?
		if v then
			v.Value = math.clamp(v.Value, 0, maximo)
		end
	end

	player:SetAttribute("DatosCargados", ok)
end

local function recogerValores(contenedor: Instance, valores: { [string]: number }, destino: { [string]: number })
	for nombre, defecto in pairs(valores) do
		local obj = contenedor:FindFirstChild(nombre)
		destino[nombre] = if obj and obj:IsA("IntValue") then obj.Value else defecto
	end
end

local function guardar(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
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
		store:UpdateAsync(clave(player), function()
			return datos
		end)
	end)
	if not ok then
		warn("[EstadisticasJugador] Error al guardar datos de " .. player.Name .. ": " .. tostring(err))
	end
end

local procesandoXP: { [Player]: boolean } = {}

local function subirNiveles(player: Player, stats: Folder, perfil: Folder)
	if procesandoXP[player] then
		return
	end
	procesandoXP[player] = true

	local nivel = stats:FindFirstChild("Nivel") :: IntValue
	local xp = stats:FindFirstChild("XP") :: IntValue
	local puntos = perfil:FindFirstChild("PuntosAtributo") :: IntValue

	local subio = false
	while xp.Value >= Progresion.xpParaSubir(nivel.Value) do
		xp.Value -= Progresion.xpParaSubir(nivel.Value)
		nivel.Value += 1
		puntos.Value += PUNTOS_POR_NIVEL
		subio = true
	end

	procesandoXP[player] = nil

	if subio then
		aplicarVida(player, true)
		enviarEstadoAtributos(player)
		SubirNivel:FireClient(player, nivel.Value, puntos.Value)
	end
end

local function crearEstadisticas(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	for nombre, defecto in pairs(VALORES_POR_DEFECTO) do
		local valor = Instance.new("IntValue")
		valor.Name = nombre
		valor.Value = defecto
		valor.Parent = stats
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

	local nivel = stats:FindFirstChild("Nivel") :: IntValue
	local xp = stats:FindFirstChild("XP") :: IntValue
	local vida = perfil:FindFirstChild("Vida") :: IntValue
	local puntos = perfil:FindFirstChild("PuntosAtributo") :: IntValue
	local fuerza = stats:FindFirstChild("Fuerza") :: IntValue
	local estamina = perfil:FindFirstChild("Estamina") :: IntValue
	local defensa = perfil:FindFirstChild("Defensa") :: IntValue

	xp.Changed:Connect(function()
		subirNiveles(player, stats, perfil)
	end)
	-- (2026-12-09) Con la curva nueva un perfil guardado puede traer ya XP de sobra para subir
	task.defer(subirNiveles, player, stats, perfil)
	nivel.Changed:Connect(function()
		aplicarVida(player, true)
		enviarEstadoAtributos(player)
	end)
	vida.Changed:Connect(function()
		aplicarVida(player, false)
		enviarEstadoAtributos(player)
	end)
	puntos.Changed:Connect(function()
		enviarEstadoAtributos(player)
	end)
	fuerza.Changed:Connect(function()
		enviarEstadoAtributos(player)
	end)
	estamina.Changed:Connect(function()
		enviarEstadoAtributos(player)
	end)
	defensa.Changed:Connect(function()
		enviarEstadoAtributos(player)
	end)
	-- Equipar o quitar una pieza de armadura cambia la Defensa total del panel
	player:GetAttributeChangedSignal(ATRIBUTO_DEFENSA_ARMADURA):Connect(function()
		enviarEstadoAtributos(player)
	end)

	-- Montura: el Perfil manda; el atributo es para los clientes (boton tactil y tecla V)
	local tieneMontura = perfil:FindFirstChild("TieneMontura") :: IntValue
	local function publicarMontura()
		player:SetAttribute(ATRIBUTO_TIENE_MONTURA, tieneMontura.Value >= 1)
	end
	tieneMontura.Changed:Connect(publicarMontura)
	publicarMontura()
end

-- Validacion en servidor: solo 1 atributo mejorado por punto de subida de nivel
local cooldownGasto: { [Player]: number } = {}

GastarPuntoAtributo.OnServerEvent:Connect(function(player: Player, atributo: any)
	if type(atributo) ~= "string" then
		return
	end
	local ahora = os.clock()
	if ahora - (cooldownGasto[player] or 0) < 0.2 then
		return
	end
	cooldownGasto[player] = ahora

	local stats = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not stats or not perfil then
		return
	end

	local puntos = perfil:FindFirstChild("PuntosAtributo") :: IntValue?
	if not puntos or puntos.Value < 1 then
		Aviso:FireClient(player, "No tienes puntos de atributo disponibles")
		return
	end

	if atributo == "Fuerza" then
		local fuerza = stats:FindFirstChild("Fuerza") :: IntValue?
		if fuerza then
			puntos.Value -= 1
			fuerza.Value += BONO_FUERZA_PUNTO
			Aviso:FireClient(player, string.format("Fuerza aumentada (+%d)", BONO_FUERZA_PUNTO))
		end
	elseif atributo == "Estamina" then
		local estamina = perfil:FindFirstChild("Estamina") :: IntValue?
		if estamina then
			puntos.Value -= 1
			estamina.Value += BONO_ESTAMINA_PUNTO
			Aviso:FireClient(player, "Estamina máxima aumentada (+10)")
		end
	elseif atributo == "Vida" then
		local vida = perfil:FindFirstChild("Vida") :: IntValue?
		if vida then
			puntos.Value -= 1
			vida.Value += BONO_VIDA_PUNTO
			aplicarVida(player, true)
			Aviso:FireClient(player, "Vida máxima aumentada (+25)")
		end
	elseif atributo == "Defensa" then
		local defensa = perfil:FindFirstChild("Defensa") :: IntValue?
		if defensa then
			puntos.Value -= 1
			defensa.Value += BONO_DEFENSA_PUNTO
			Aviso:FireClient(player, "Defensa aumentada (+1)")
		end
	else
		return
	end

	enviarEstadoAtributos(player)
end)

local function alEntrar(player: Player)
	crearEstadisticas(player)
	aplicarVida(player, true)
	task.delay(1, function()
		if player.Parent then
			enviarEstadoAtributos(player)
		end
	end)
end

local function alAparecer(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	aplicarVida(player, true)
	humanoid.Died:Connect(function()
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

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(function()
		if not player:FindFirstChild("leaderstats") then
			alEntrar(player)
		end
		if player.Character then
			alAparecer(player, player.Character)
		end
	end)
end

Players.PlayerRemoving:Connect(function(player)
	procesandoXP[player] = nil
	cooldownGasto[player] = nil
	guardar(player)
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		guardar(player)
	end
	task.wait(1)
end)

task.spawn(function()
	while true do
		task.wait(180)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(guardar, player)
		end
	end
end)

-- (2026-12-06) API de servidor: ServerStorage.EventosEstadisticas.GuardarPerfil(player). La usa el almacen de Paco
-- (SistemaAlmacen) justo despues de guardar el almacen, para que el Perfil (marcas EN_ALMACEN y materiales) y el
-- almacen queden guardados casi a la vez.
do
	local ServerStorage = game:GetService("ServerStorage")
	local carpeta = ServerStorage:FindFirstChild("EventosEstadisticas")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosEstadisticas"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local existente = (carpeta :: Instance):FindFirstChild("GuardarPerfil")
	local bindable: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		bindable = existente
	else
		bindable = Instance.new("BindableFunction")
		bindable.Name = "GuardarPerfil"
		bindable.Parent = carpeta
	end
	bindable.OnInvoke = function(player: any): boolean
		if typeof(player) == "Instance" and player:IsA("Player") and player.Parent then
			guardar(player)
			return true
		end
		return false
	end
end