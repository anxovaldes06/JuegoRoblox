--!strict
-- SistemaInventario: autoridad del inventario de cada jugador.
--   * 30 ranuras de mochila ("M1".."M30") y los huecos 1-5 de la barra rapida ("H1".."H5").
--   * Los huecos 1 y 2 son el ARMA PRINCIPAL y el ESCUDO: no se vacian. Guardan el nombre del objeto puesto
--     (por defecto Espada y Escudo) y solo se pueden cambiar por otro arma principal / escudo (desde la
--     mochila); el objeto anterior vuelve a la ranura de origen. Un arma o escudo desplazado se queda en su
--     ranura de la mochila, se ve en el inventario y se conserva al reconectar (la Espada ya no se enfunda
--     en el costado: no se dibuja sobre el personaje). Ni armas ni escudos pueden ir a los huecos 3-5.
--   * Cada objeto (Tool de la Backpack o del personaje, identificada por su nombre) ocupa una
--     ranura. La distribucion se guarda en el DataStore InventarioJugador_v1 y se publica como
--     atributos de Player.InventarioDatos (M1..M30, H1..H5, A1..A3 = nombre del objeto o "").
--   * Solo se puede tener en la mano un objeto que este en un hueco 3-5: si se equipa uno que esta
--     en la mochila (o se mueve a la mochila mientras esta en la mano) vuelve a la Backpack.
--   * Objetos unicos (Varita, Pico, Flauta; ver ObjetosUnicos): al eliminarlos o al PERDERLOS (la Tool
--     desaparece con el personaje vivo y estable) su marca del Perfil vuelve a 0, asi no se vuelven a
--     entregar solos y la tienda permite comprarlos de nuevo. Si aparece una segunda copia se destruye.
--   * Materiales apilables (Carbon, Cuarzo): no son Tools; ocupan UNA ranura de la mochila mientras el
--     contador Perfil.<Material> sea > 0 (la interfaz muestra "xN"). No se pueden poner en la barra.
--   * Armadura (2026-11-28): 3 ranuras "A1" (Casco), "A2" (Coraza) y "A3" (Pernera). Solo admiten una
--     Tool con el atributo TipoArmadura igual al tipo de la ranura ("Casco", "Coraza", "Pernera"). Las
--     piezas de armadura nunca se ponen en la barra (no se llevan en la mano). Una pieza nueva va a su
--     ranura si esta libre (si no, a la mochila); el resto de objetos nunca cae en estas ranuras.
--   * Defensa de la armadura (2026-11-29): cada vez que cambian A1..A3 se recalcula el atributo del Player
--     DefensaArmadura (suma de la Defensa de las piezas puestas en SU ranura: Coraza de Cuarzo 5 > Casco 3 >
--     Perneras 2, ver ArmaduraCuarzo; Coraza de Hierro 8 > Casco 5 > Perneras 3, ver ArmaduraHierro; otra
--     Tool de armadura puede declarar su atributo Defensa). Lo usan
--     SistemaCombate (mitigacion) y EstadisticasJugador (panel). Una pieza en la mochila no protege.
--   * Mascota (2026-12-04): ranura dedicada "AM1" (la del simbolo de la cara de conejo y el corazon) que SOLO
--     admite un invocador de mascota: Tool con TipoObjeto = "Mascota" (ReplicatedStorage.Mascotas, estilo
--     Terraria). Cualquier armadura, arma o material se rechaza con aviso, y un invocador nunca va a la barra
--     ni a una ranura de armadura. Un invocador nuevo va solo a AM1 si esta libre. Cada cambio de AM1 (mover,
--     quitar o borrar en la papelera) publica en el Player MascotaActiva (id de la criatura o ""): los clientes
--     (MascotasJugadores) hacen aparecer o desaparecer la mascota al instante. No es armadura: no da Defensa.
--     (La MONTURA, el caballo, es otra cosa: tecla V, SistemaMontura.)
-- Remotes (cliente -> servidor):
--   MoverObjetoInventario(origen: string, destino: string)  mueve o intercambia dos ranuras.
--   EliminarObjetoInventario(ranura: string)                destruye el objeto para siempre.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))

local RANURAS_MOCHILA = 30
local HUECOS_BARRA = { 3, 4, 5 }
-- (2026-12-04, noche) El Escudo heraldico NO es una Tool (lo crea SistemaCombate) y solo puede estar en H2.
-- La Espada si es una Tool normal desde ahora: si no esta en H1 se guarda en una ranura de la mochila, se
-- ve en el inventario y se conserva al reconectar (antes FIJOS la ocultaba y se perdia su ranura al cargar).
local FIJOS: { [string]: boolean } = { Escudo = true }
-- Objetos del juego que nunca se borran desde la Papelera: son el arma y el escudo por defecto.
-- (2026-12-05) El Baculo de Amatista (Mago Alfredo) tampoco: es un arma principal ganada con la mision.
local INDESTRUCTIBLES: { [string]: boolean } = { Espada = true, Escudo = true, BaculoAmatista = true, LibroDeLosMuertos = true, SetaMisteriosa = true }
-- Armas principales reconocidas por nombre (aunque su Tool aun no haya llegado: reaparicion, guardado viejo)
-- (2026-12-09) Hacha Vikinga y Arco Esqueleto (botin de los esqueletos vikingos): solo H1 o M1..M30, tambien al cargar
local ARMAS_POR_NOMBRE: { [string]: boolean } = { Espada = true, BaculoAmatista = true, HachaVikinga = true, ArcoEsqueleto = true, GuadanaEspectral = true }
-- Materiales apilables: nombre en la ranura = nombre del IntValue del Perfil con la cantidad.
-- (2026-12-01) Hierro (mena de las Minas de Hierro) y LingoteHierro (horno de la Herreria).
-- (2026-12-01) Tela y Savia: lo que se recoge con E en el bosque de aranas y el bosque de lobos.
local MATERIALES: { [string]: string } = {
	Carbon = "Carbón",
	Cuarzo = "Cuarzo",
	Hierro = "Mena de Hierro",
	LingoteHierro = "Lingote de Hierro",
	Tela = "Telaraña",
	Savia = "Savia",
	-- (2026-12-05) Minas de Amatista: mineral picado y el Nucleo (objeto especial de mision, botin del Guardian)
	Amatista = "Amatista",
	NucleoAmatista = "Núcleo de Amatista",
}
local CARPETA_DATOS = "InventarioDatos"
-- (2026-12-04, tarde) Mascotas: solo queda la Zanahoria Carmesí. Los guardados viejos pueden tener la
-- Zanahoria Dorada (se renombra conservando el objeto) o el Farol de Hada / Huevo de Dragón (se retiran).
-- (2026-12-05) El "Invocador Amatista Reluciente" paso a llamarse "Amatista Reluciente".
local MASCOTAS_RENOMBRADAS: { [string]: string } = { ZanahoriaDorada = "ZanahoriaCarmesi", InvocadorAmatistaReluciente = "AmatistaReluciente" }
local MASCOTAS_RETIRADAS: { [string]: boolean } = { FarolDeHada = true, HuevoDeDragon = true }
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
	player: Player,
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
-- (2026-12-04, tarde) Huecos 1 y 2 de la barra: arma principal y escudo. Ya no son fijos: guardan el nombre
-- del objeto puesto y se pueden cambiar por otro arma/escudo desde la mochila (el anterior vuelve a su ranura).
for _, id in ipairs({ "H1", "H2" }) do
	IDS_VALIDOS[id] = true
	table.insert(ORDEN_IDS, id)
end
for _, h in ipairs(HUECOS_BARRA) do
	IDS_VALIDOS["H" .. h] = true
	table.insert(ORDEN_IDS, "H" .. h)
end
for i = 1, RANURAS_MOCHILA do
	IDS_VALIDOS["M" .. i] = true
	table.insert(ORDEN_IDS, "M" .. i)
end

-- Ranuras de armadura: id -> TipoArmadura que admite
local RANURAS_ARMADURA: { [string]: string } = { A1 = "Casco", A2 = "Coraza", A3 = "Pernera" }
for _, id in ipairs({ "A1", "A2", "A3" }) do
	IDS_VALIDOS[id] = true
	table.insert(ORDEN_IDS, id)
end

-- Ranura de MASCOTA (AM1): solo invocadores de mascota (Tool con TipoObjeto = "Mascota")
local RANURA_MASCOTA = Mascotas.RANURA
local TIPO_MASCOTA = Mascotas.TIPO
IDS_VALIDOS[RANURA_MASCOTA] = true
table.insert(ORDEN_IDS, RANURA_MASCOTA)

local function esHueco(id: string): boolean
	return string.sub(id, 1, 1) == "H"
end

local function nombreVisible(nombre: string): string
	local def = ObjetosUnicos.definicion(nombre)
	if def then
		return def.visible
	end
	return MATERIALES[nombre] or nombre
end

local function esMaterial(nombre: string?): boolean
	return nombre ~= nil and MATERIALES[nombre] ~= nil
end

-- TipoArmadura ("Casco", "Coraza", "Pernera") de la Tool `nombre` del jugador, o nil si no es armadura.
local function tipoArmadura(player: Player, nombre: string?): string?
	if not nombre or esMaterial(nombre) then
		return nil
	end
	local tool = ObjetosUnicos.buscarTool(player, nombre)
	local tipo = tool and tool:GetAttribute("TipoArmadura")
	return if type(tipo) == "string" then tipo else nil
end

-- ¿Es un invocador de mascota? (Tool con TipoObjeto = "Mascota"; por nombre si la Tool aun no ha llegado)
local function esInvocador(player: Player, nombre: string?): boolean
	if not nombre or esMaterial(nombre) then
		return false
	end
	local tool = ObjetosUnicos.buscarTool(player, nombre)
	if tool then
		return tool:GetAttribute("TipoObjeto") == TIPO_MASCOTA
	end
	return Mascotas.es(nombre)
end

-- (2026-12-04, tarde) Arma principal (Espada, Maza...) y escudo, por nombre o por atributo de la Tool.
local function esArmaPrincipal(player: Player, nombre: string?): boolean
	if not nombre or esMaterial(nombre) then
		return false
	end
	if ARMAS_POR_NOMBRE[nombre] then
		return true
	end
	local tool = ObjetosUnicos.buscarTool(player, nombre)
	local tipo = tool and tool:GetAttribute("TipoArma")
	return type(tipo) == "string" and tipo ~= ""
end

local function esEscudo(player: Player, nombre: string?): boolean
	if not nombre or esMaterial(nombre) then
		return false
	end
	if nombre == "Escudo" then
		return true
	end
	local tool = ObjetosUnicos.buscarTool(player, nombre)
	return tool ~= nil and tool:GetAttribute("TipoObjeto") == "Escudo"
end

-- ¿Puede `nombre` (o nada) quedar en la ranura `id`? Devuelve el motivo si no.
local function admiteEn(player: Player, id: string, nombre: string?): (boolean, string?)
	if not nombre then
		if id == "H1" then
			return false, "El hueco 1 lleva siempre un arma principal: cambia una por otra"
		elseif id == "H2" then
			return false, "El hueco 2 lleva siempre un escudo: cambia uno por otro"
		end
		return true, nil
	end
	-- Huecos 1 y 2: arma principal y escudo (tambien en un intercambio)
	if id == "H1" then
		if not esArmaPrincipal(player, nombre) then
			return false, "El hueco 1 es solo para un arma principal (Espada, Maza...)"
		end
		return true, nil
	elseif id == "H2" then
		if not esEscudo(player, nombre) then
			return false, "El hueco 2 es solo para un escudo"
		end
		return true, nil
	end
	-- (2026-12-04, noche) H3-H5 son para herramientas (pico, varita, flauta...). Un arma principal o un
	-- escudo solo van a su hueco 1/2 o a la mochila, nunca a la barra rapida.
	if esHueco(id) and (esArmaPrincipal(player, nombre) or esEscudo(player, nombre)) then
		return false, "El arma principal va en el hueco 1 y el escudo en el 2 (o en la mochila)"
	end
	-- Ranura de mascota: solo invocadores (ni armaduras, ni armas, ni materiales)
	local invocador = esInvocador(player, nombre)
	if id == RANURA_MASCOTA then
		if not invocador then
			return false, "Esa ranura es solo para una mascota (un objeto que la invoque)"
		end
		return true, nil
	elseif invocador then
		if esHueco(id) or RANURAS_ARMADURA[id] then
			return false, "La mascota se pone en su ranura (la del conejo y el corazón)"
		end
		return true, nil
	end
	local requerido = RANURAS_ARMADURA[id]
	local tipo = tipoArmadura(player, nombre)
	if requerido then
		if tipo ~= requerido then
			return false, string.format("Esa ranura es solo para %s %s", if requerido == "Casco" then "un" else "una", requerido)
		end
	elseif tipo and esHueco(id) then
		return false, "La armadura se equipa en sus ranuras (Casco, Coraza, Pernera), no en la barra"
	end
	return true, nil
end

local function cantidadMaterial(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Pone a 0 la marca del Perfil de un objeto unico (lo elimino o lo perdio): no se vuelve a entregar
-- solo y la tienda lo puede vender otra vez.
local function liberarMarca(player: Player, nombre: string)
	if not ObjetosUnicos.es(nombre) then
		return
	end
	local marca = ObjetosUnicos.marcaDe(player, nombre)
	-- (2026-12-06) Guardado en el almacen de Paco (EN_ALMACEN): no se ha perdido, la marca se respeta
	if marca and marca.Value ~= 0 and marca.Value ~= ObjetosUnicos.EN_ALMACEN then
		marca.Value = 0
	end
end

--------------------------------------------------------------------------------
-- Tools del jugador
--------------------------------------------------------------------------------

local function toolsPresentes(player: Player): { [string]: Tool }
	local presentes: { [string]: Tool } = {}
	-- contenedores() evita el hueco de ipairs cuando no hay personaje o mochila
	for _, contenedor in ipairs(ObjetosUnicos.contenedores(player)) do
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") and not FIJOS[t.Name] then
				presentes[t.Name] = t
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

-- Defensa que suman las piezas puestas en las ranuras de armadura. Solo cuenta una pieza en la ranura de
-- su tipo (MoverObjetoInventario ya lo impone; aqui se vuelve a comprobar por si llega un guardado viejo).
-- Ademas suma el refuerzo comprado en la Herrería para esa ranura (Perfil.MejoraCasco/Coraza/Perneras,
-- +1 Defensa por nivel) mientras haya una pieza puesta.
local MEJORA_RANURA: { [string]: string } = { Casco = "MejoraCasco", Coraza = "MejoraCoraza", Pernera = "MejoraPerneras" }

local function mejoraRanura(player: Player, tipo: string): number
	local campo = MEJORA_RANURA[tipo]
	local perfil = player:FindFirstChild("Perfil")
	local v = campo and perfil and perfil:FindFirstChild(campo)
	return if v and v:IsA("IntValue") then math.max(0, v.Value) else 0
end

-- Criatura que invoca el objeto puesto en AM1 ("" si no hay ninguno). La Tool manda (atributo Mascota); si
-- aun no ha llegado (reaparicion) se usa la definicion por nombre.
local function criaturaActiva(e: Estado): string
	local nombre = e.ranuras[RANURA_MASCOTA]
	if not nombre then
		return ""
	end
	local tool = ObjetosUnicos.buscarTool(e.player, nombre)
	local criatura = tool and tool:GetAttribute(Mascotas.ATRIBUTO_MASCOTA)
	if type(criatura) == "string" and criatura ~= "" then
		return criatura
	end
	local def = Mascotas.definicion(nombre)
	return if def then def.criatura else ""
end

local function defensaArmadura(e: Estado): number
	local total = 0
	for id, requerido in pairs(RANURAS_ARMADURA) do
		local nombre = e.ranuras[id]
		if nombre then
			local def = ArmaduraCuarzo.definicion(nombre)
			if def then
				total += ArmaduraCuarzo.defensaEn(nombre, requerido)
			elseif ArmaduraHierro.es(nombre) then
				total += ArmaduraHierro.defensaEn(nombre, requerido)
			else
				-- Otra pieza de armadura: su Tool declara TipoArmadura y Defensa. (2026-12-09) Si la Tool aun no ha
				-- llegado (reaparicion) se lee de su plantilla registrada (Casco Vikingo, BotinEnemigos).
				local tool = ObjetosUnicos.buscarTool(e.player, nombre) or ObjetosUnicos.plantilla(nombre)
				local d = tool and tool:GetAttribute("Defensa")
				if tool and tool:GetAttribute("TipoArmadura") == requerido and type(d) == "number" then
					total += math.max(0, d)
				end
			end
			total += mejoraRanura(e.player, requerido)
		end
	end
	return total
end

local function publicar(e: Estado)
	for _, id in ipairs(ORDEN_IDS) do
		local valor = e.ranuras[id] or ""
		if e.carpeta:GetAttribute(id) ~= valor then
			e.carpeta:SetAttribute(id, valor)
		end
	end
	-- Mascota (AM1): los clientes la hacen aparecer / desaparecer en cuanto cambia este atributo
	local criatura = criaturaActiva(e)
	if e.player:GetAttribute(Mascotas.ATRIBUTO_ACTIVA) ~= criatura then
		e.player:SetAttribute(Mascotas.ATRIBUTO_ACTIVA, criatura)
	end
	local defensa = defensaArmadura(e)
	if e.player:GetAttribute(ArmaduraCuarzo.ATRIBUTO_DEFENSA) ~= defensa then
		e.player:SetAttribute(ArmaduraCuarzo.ATRIBUTO_DEFENSA, defensa)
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
				Aviso:FireClient(player, string.format("%s está en la mochila: ponlo en un hueco 3-5 para usarlo", nombreVisible(tool.Name)))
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
			local tipo = tool:GetAttribute("TipoArmadura")
			if tool:GetAttribute("TipoObjeto") == TIPO_MASCOTA then
				-- Invocador de mascota nuevo: a la ranura MASCOTA si esta libre; si no, a la mochila
				destino = if not e.ranuras[RANURA_MASCOTA] then RANURA_MASCOTA else primeraLibre(e, "M")
				tipo = TIPO_MASCOTA -- (nunca a la barra)
			elseif type(tipo) == "string" then
				-- Armadura nueva: a su ranura si esta libre; si no, a la mochila (nunca a la barra)
				for id, requerido in pairs(RANURAS_ARMADURA) do
					if requerido == tipo and not e.ranuras[id] then
						destino = id
					end
				end
				destino = destino or primeraLibre(e, "M")
			else
				-- (2026-12-04, noche) Armas y escudos solo a su hueco 1/2 o a la mochila, nunca a H3-H5.
				local arma = esArmaPrincipal(player, nombre)
				local escudo = esEscudo(player, nombre)
				if arma then
					destino = if not e.ranuras.H1 then "H1" else primeraLibre(e, "M")
				elseif escudo then
					destino = if not e.ranuras.H2 then "H2" else primeraLibre(e, "M")
				elseif type(preferido) == "number" and IDS_VALIDOS["H" .. preferido] and not e.ranuras["H" .. preferido] then
					destino = "H" .. preferido
				end
				if not destino then
					if arma or escudo then
						destino = primeraLibre(e, "M")
					else
						destino = primeraLibre(e, "M") or (if type(tipo) == "string" then nil else primeraLibre(e, "H"))
					end
				end
			end
			if destino then
				e.ranuras[destino] = nombre
				cambios = true
			else
				Aviso:FireClient(player, "Mochila llena: libera una ranura para guardar " .. nombreVisible(nombre))
			end
		end
	end

	-- (2026-12-04, noche) Sanea los huecos de la barra: H1 solo arma principal, H2 solo escudo y H3-H5
	-- ninguno de los dos. Guardados viejos podian dejar un arma en H3 o un escudo en H1; se devuelven a su
	-- hueco 1/2 si esta libre o a la mochila. Solo se clasifican Tools ya presentes: si aun no han llegado
	-- (reaparicion) se deja la ranura como esta y la ausencia la resuelve mas abajo.
	local reubicar: { [number]: { string } } = {}
	for id, nombre in pairs(e.ranuras) do
		if esMaterial(nombre) or not presentes[nombre] then
			continue
		end
		local arma = esArmaPrincipal(player, nombre)
		local escudo = esEscudo(player, nombre)
		local valido = if id == "H1" then arma elseif id == "H2" then escudo else not (arma or escudo)
		if not valido then
			table.insert(reubicar, { id, nombre })
		end
	end
	for _, par in ipairs(reubicar) do
		local id, nombre = par[1], par[2]
		e.ranuras[id] = nil
		local destino: string? = nil
		if esArmaPrincipal(player, nombre) and not e.ranuras.H1 then
			destino = "H1"
		elseif esEscudo(player, nombre) and not e.ranuras.H2 then
			destino = "H2"
		else
			destino = primeraLibre(e, "M")
		end
		if destino then
			e.ranuras[destino] = nombre
		end
		cambios = true
	end

	-- Materiales apilables: ocupan una ranura de la mochila mientras su contador sea > 0. Se espera a que
	-- el Perfil este cargado para no mover la ranura guardada a otra posicion.
	local perfilCargado = player:GetAttribute("DatosCargados") == true
	if perfilCargado then
		for material in pairs(MATERIALES) do
			local id = ranuraDe(e, material)
			local cantidad = cantidadMaterial(player, material)
			if cantidad > 0 and not id then
				local destino = primeraLibre(e, "M")
				if destino then
					e.ranuras[destino] = material
					cambios = true
				else
					Aviso:FireClient(player, "Mochila llena: libera una ranura para guardar " .. nombreVisible(material))
				end
			elseif cantidad <= 0 and id then
				e.ranuras[id] = nil
				cambios = true
			elseif id and esHueco(id) then
				-- un material nunca va en la barra rapida
				local destino = primeraLibre(e, "M")
				if destino then
					e.ranuras[id] = nil
					e.ranuras[destino] = material
					cambios = true
				end
			end
		end
	end

	local ahora = os.clock()
	for id, nombre in pairs(e.ranuras) do
		if esMaterial(nombre) then
			continue -- gestionado arriba por su contador
		end
		if FIJOS[nombre] then
			continue -- Espada / Escudo: no son Tools de la mochila, siempre existen (los gestiona SistemaCombate)
		end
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
				-- La Tool ya no existe con el personaje vivo y estable: se perdio (o se consumio).
				-- Para un objeto unico se libera su marca: se podra comprar de nuevo.
				-- (2026-12-04, tarde) Los huecos 1 y 2 nunca quedan vacios: vuelven a su objeto por defecto.
				e.ranuras[id] = if id == "H1" then "Espada" elseif id == "H2" then "Escudo" else nil
				e.ausentes[nombre] = nil
				liberarMarca(player, nombre)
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
			if type(id) == "string" and IDS_VALIDOS[id] and type(nombre) == "string" then
				-- Migracion de mascotas: la Zanahoria Dorada pasa a Carmesí; el Hada y el Dragón se retiran.
				nombre = MASCOTAS_RENOMBRADAS[nombre] or ObjetosUnicos.idActual(nombre)
				-- El Escudo heraldico solo en H2. La Espada, en H1 o en cualquier ranura de la mochila
				-- (antes se descartaba su ranura al reconectar y desaparecia del inventario).
				local permitido = not FIJOS[nombre] or (id == "H2" and nombre == "Escudo")
				-- (2026-12-05) Igual el Baculo de Amatista: solo H1 o M1..M30
				if ARMAS_POR_NOMBRE[nombre] and id ~= "H1" and string.sub(id, 1, 1) ~= "M" then
					permitido = false
				end
				if permitido and not MASCOTAS_RETIRADAS[nombre] and not usados[nombre] then
					ranuras[id] = nombre
					usados[nombre] = true
				end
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
	-- Los huecos 1 y 2 ya no son fijos: admiteEn valida que el 1 reciba un arma principal y el 2 un escudo.
	if origen == destino or not IDS_VALIDOS[origen] or not IDS_VALIDOS[destino] or not accionPermitida(e) then
		return
	end
	local item = e.ranuras[origen]
	if not item then
		return
	end
	local otro = e.ranuras[destino]
	-- Los materiales no se pueden equipar: nunca entran en un hueco de la barra (ni por intercambio)
	if (esMaterial(item) and esHueco(destino)) or (esMaterial(otro) and esHueco(origen)) then
		Aviso:FireClient(player, "Los materiales se guardan en la mochila: no se pueden poner en la barra")
		publicar(e) -- devuelve al cliente la distribucion real (deshace su movimiento optimista)
		return
	end
	-- Ranuras de armadura: cada una solo admite su tipo (tambien en un intercambio)
	local okDestino, motivoDestino = admiteEn(player, destino, item)
	local okOrigen, motivoOrigen = admiteEn(player, origen, otro)
	if not okDestino or not okOrigen then
		Aviso:FireClient(player, motivoDestino or motivoOrigen or "Movimiento no válido")
		publicar(e)
		return
	end
	e.ranuras[origen] = otro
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
		Aviso:FireClient(player, "El arma principal y el escudo no se eliminan: cámbialos por otros")
		return
	end
	if not IDS_VALIDOS[ranura] or not accionPermitida(e) then
		return
	end
	local item = e.ranuras[ranura]
	if not item then
		return
	end
	-- (2026-12-04, noche) La Espada puede estar en la mochila, pero no se borra: es el arma por defecto.
	if INDESTRUCTIBLES[item] then
		Aviso:FireClient(
			player,
			if item == "BaculoAmatista"
				then "El Báculo de Amatista no se puede eliminar"
				elseif item == "LibroDeLosMuertos" then "El Libro de los Muertos no se puede eliminar"
				elseif item == "SetaMisteriosa" then "La Seta misteriosa es un objeto de misión: no se puede eliminar"
				else "El arma principal y el escudo no se eliminan: cámbialos por otros"
		)
		return
	end
	if esMaterial(item) then
		-- Material apilable: se tira todo el monton (el contador del Perfil vuelve a 0)
		local perfil = player:FindFirstChild("Perfil")
		local valor = perfil and perfil:FindFirstChild(item)
		local cantidad = if valor and valor:IsA("IntValue") then valor.Value else 0
		if valor and valor:IsA("IntValue") then
			valor.Value = 0
		end
		e.ranuras[ranura] = nil
		e.sucio = true
		publicar(e)
		Aviso:FireClient(player, string.format("%s x%d eliminado", nombreVisible(item), cantidad))
		return
	end
	-- Primero el dato persistente, para que ningun sistema vuelva a entregarlo al detectar que falta
	-- (y la tienda permita comprarlo otra vez)
	liberarMarca(player, item)
	for _, t in ipairs(ObjetosUnicos.tools(player, item)) do
		t:Destroy()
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
			if ObjetosUnicos.es(hijo.Name) then
				-- Un objeto unico nunca puede estar dos veces (doble entrega, recogido del suelo...)
				task.defer(function()
					if player.Parent and ObjetosUnicos.quitarDuplicados(player, hijo.Name) > 0 then
						Aviso:FireClient(player, nombreVisible(hijo.Name) .. " duplicado retirado")
					end
				end)
			end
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

-- Renombra la Zanahoria Dorada a Zanahoria Carmesí (conservando la Tool y su icono nuevo) y retira de la
-- mochila y del personaje el Farol de Hada y el Huevo de Dragón. Devuelve true si cambio algo.
local function migrarMascotas(player: Player, e: Estado): boolean
	local cambios = false
	for _, tool in ipairs(ObjetosUnicos.tools(player, "ZanahoriaDorada")) do
		tool.Name = "ZanahoriaCarmesi"
		local visual = tool:FindFirstChild(Mascotas.VISUAL)
		if visual then
			visual:Destroy()
		end
		Mascotas.construirIcono("ZanahoriaCarmesi").Parent = tool
		cambios = true
	end
	for nombre in pairs(MASCOTAS_RETIRADAS) do
		for _, tool in ipairs(ObjetosUnicos.tools(player, nombre)) do
			tool:Destroy()
			cambios = true
		end
	end
	for id, nombre in pairs(e.ranuras) do
		local nuevo = MASCOTAS_RENOMBRADAS[nombre]
		if nuevo then
			e.ranuras[id] = nuevo
			cambios = true
		elseif MASCOTAS_RETIRADAS[nombre] then
			e.ranuras[id] = nil
			cambios = true
		end
	end
	return cambios
end

local function alEntrar(player: Player)
	if estados[player] then
		return
	end
	local carpeta = Instance.new("Folder")
	carpeta.Name = CARPETA_DATOS
	local e: Estado = {
		player = player,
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

	-- Materiales: cada cambio de su contador (minar, vender, recolectar) recoloca la mochila
	player:GetAttributeChangedSignal("DatosCargados"):Connect(function()
		programarReconciliar(player)
	end)

	task.spawn(function()
		local perfil = player:WaitForChild("Perfil", 30)
		if not perfil then
			return
		end
		local function vigilarMaterial(hijo: Instance)
			if hijo:IsA("IntValue") and MATERIALES[hijo.Name] then
				hijo.Changed:Connect(function()
					programarReconciliar(player)
				end)
				programarReconciliar(player)
			end
		end
		for _, hijo in ipairs(perfil:GetChildren()) do
			vigilarMaterial(hijo)
		end
		perfil.ChildAdded:Connect(vigilarMaterial)

		-- Refuerzo de armadura comprado en la Herrería: cambia la DefensaArmadura aunque las piezas no se muevan
		local CAMPOS_MEJORA: { [string]: boolean } = {}
		for _, campo in pairs(MEJORA_RANURA) do
			CAMPOS_MEJORA[campo] = true
		end
		local function vigilarMejora(hijo: Instance)
			if hijo:IsA("IntValue") and CAMPOS_MEJORA[hijo.Name] then
				hijo.Changed:Connect(function()
					publicar(e)
				end)
			end
		end
		for _, hijo in ipairs(perfil:GetChildren()) do
			vigilarMejora(hijo)
		end
		perfil.ChildAdded:Connect(vigilarMejora)
	end)

	local ranurasCargadas, okCarga = cargar(player)
	if not player.Parent then
		return
	end
	e.ranuras = ranurasCargadas
	e.puedeGuardar = okCarga
	e.cargado = true
	local cambios = migrarMascotas(player, e)
	-- Huecos 1 y 2: siempre con un arma principal y un escudo por defecto (los antiguos guardados no los tenian)
	if not e.ranuras.H1 then
		e.ranuras.H1 = "Espada"
		cambios = true
	end
	if not e.ranuras.H2 then
		e.ranuras.H2 = "Escudo"
		cambios = true
	end
	if cambios then
		e.sucio = true
	end
	publicar(e)
	reconciliar(player)
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

-- (2026-12-06) API de servidor para el almacen de Paco (SistemaAlmacen): ServerStorage.EventosInventario
--   QuitarObjeto(player, nombre) -> bool : vacia YA la ranura del objeto (sin esperar ESPERA_AUSENCIA) cuando su
--                                          Tool se guarda en el almacen. El hueco 1 vuelve a la Espada y el 2 al
--                                          Escudo. No toca la marca del Perfil (la pone SistemaAlmacen).
do
	local ServerStorage = game:GetService("ServerStorage")
	local carpeta = ServerStorage:FindFirstChild("EventosInventario")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosInventario"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local existente = (carpeta :: Instance):FindFirstChild("QuitarObjeto")
	local quitar: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		quitar = existente
	else
		quitar = Instance.new("BindableFunction")
		quitar.Name = "QuitarObjeto"
		quitar.Parent = carpeta
	end
	quitar.OnInvoke = function(player: any, nombre: any): boolean
		if typeof(player) ~= "Instance" or not player:IsA("Player") or type(nombre) ~= "string" then
			return false
		end
		local e = estados[player]
		if not e or not e.cargado then
			return false
		end
		local id = ranuraDe(e, nombre)
		if not id then
			return true
		end
		local porDefecto = if id == "H1" then "Espada" elseif id == "H2" then "Escudo" else nil
		if porDefecto then
			-- La Espada / el Escudo vuelven a su hueco (si estaban en la mochila, se mueven: no se duplican)
			local donde = ranuraDe(e, porDefecto)
			if donde then
				e.ranuras[donde] = nil
			end
		end
		e.ranuras[id] = porDefecto
		e.ausentes[nombre] = nil
		e.sucio = true
		publicar(e)
		aplicarReglaMano(player, e, false)
		return true
	end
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
