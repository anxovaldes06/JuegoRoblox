--!strict
-- ObjetosUnicos (ModuleScript en ServerScriptService): unica fuente de verdad sobre la POSESION de las
-- herramientas que solo se pueden tener una vez (Varita, Pico, Flauta de Pan, Linterna, Maza con pinchos), de
-- las piezas de armadura (Casco, Coraza y Perneras de Cuarzo y de Hierro, ver ReplicatedStorage.ArmaduraCuarzo
-- y ReplicatedStorage.ArmaduraHierro) y de los invocadores de mascota (ReplicatedStorage.Mascotas).
--
-- Un jugador "posee" un objeto unico si se cumple cualquiera de estas condiciones:
--   1. la Tool esta en su Backpack o en su personaje;
--   2. SistemaInventario la tiene apuntada en una ranura (Player.InventarioDatos M1..M30 / H3..H5 / A1..A3),
--      lo que cubre el instante de la reaparicion, cuando la Tool aun no se ha vuelto a entregar;
--   3. su marca de Perfil (TieneVaritaBurbujas, TienePico, TieneFlautaPan, TieneLinterna, TieneCascoCuarzo,
--      TieneCorazaCuarzo, TienePernerasCuarzo) vale 1 y el personaje esta reapareciendo (la Tool se esta
--      recreando).
-- Si la marca vale 1 pero el objeto no esta en ningun sitio con el personaje vivo y estable, el objeto
-- se ha PERDIDO (borrado, descartado, destruido...): la marca se pone a 0 y se puede volver a comprar.
--
-- Los consumibles (Pociones) NO pasan por aqui: son un contador del Perfil y se compran varias veces.
--
-- (2026-12-06) ALMACEN DE PACO (SistemaAlmacen): una marca con valor EN_ALMACEN (-1) significa "lo tiene guardado
-- en su almacen personal". Es suyo (las tiendas no venden otro: sincronizar devuelve true), pero no esta en la
-- mochila: entregar NO lo vuelve a dar al reaparecer y SistemaInventario no libera la marca al ver que falta.
-- Al retirarlo, SistemaAlmacen pone la marca a 1 y lo entrega con la plantilla registrada (registrarPlantilla).

local ObjetosUnicos = {}

ObjetosUnicos.EN_ALMACEN = -1

-- Plantilla (Tool) de cada objeto unico, para poder devolver un objeto guardado aunque su sistema no lo este
-- entregando ahora. Cada sistema registra las suyas al arrancar; entregar() tambien las registra por si acaso.
local plantillas: { [string]: Tool } = {}

function ObjetosUnicos.registrarPlantilla(tool: Tool)
	plantillas[tool.Name] = tool
end

function ObjetosUnicos.plantilla(nombre: string): Tool?
	return plantillas[nombre]
end

export type Definicion = {
	nombre: string, -- Tool.Name
	marca: string, -- IntValue de Perfil que dice "lo ha comprado"
	visible: string, -- nombre para avisos
	ranura: number, -- hueco preferido de la Hotbar (0 = no va en la barra: armadura)
}

-- (2026-12-23) Objetos que han cambiado de id: SistemaInventario y SistemaAlmacen traducen las partidas guardadas con el
-- nombre viejo (y EstadisticasJugador, su marca de Perfil). No borrar: sin esto quien lo tenia lo perderia.
local RENOMBRADOS: { [string]: string } = { PipaDeFumar = "VaritaBurbujas" }

local DEFINICIONES: { [string]: Definicion } = {
	VaritaBurbujas = { nombre = "VaritaBurbujas", marca = "TieneVaritaBurbujas", visible = "Varita de Burbujas", ranura = 3 },
	Pico = { nombre = "Pico", marca = "TienePico", visible = "Pico de Minero", ranura = 4 },
	FlautaDePan = { nombre = "FlautaDePan", marca = "TieneFlautaPan", visible = "Flauta de Pan", ranura = 5 },
	Linterna = { nombre = "Linterna", marca = "TieneLinterna", visible = "Linterna de Minero", ranura = 4 },
	-- Armadura de cuarzo del Picapedrero (ArmaduraCuarzo): no va en la barra (ranura 0); SistemaInventario la
	-- coloca en su ranura de armadura A1..A3. Se recompra si se elimina o se pierde, igual que las demas.
	CascoCuarzo = { nombre = "CascoCuarzo", marca = "TieneCascoCuarzo", visible = "Casco de Cuarzo", ranura = 0 },
	CorazaCuarzo = { nombre = "CorazaCuarzo", marca = "TieneCorazaCuarzo", visible = "Coraza de Cuarzo", ranura = 0 },
	PernerasCuarzo = { nombre = "PernerasCuarzo", marca = "TienePernerasCuarzo", visible = "Perneras de Cuarzo", ranura = 0 },
	-- Armadura de hierro del yunque de la Herreria (ArmaduraHierro, SistemaForjaHierro): mismo trato.
	CascoHierro = { nombre = "CascoHierro", marca = "TieneCascoHierro", visible = "Casco de Hierro", ranura = 0 },
	CorazaHierro = { nombre = "CorazaHierro", marca = "TieneCorazaHierro", visible = "Coraza de Hierro", ranura = 0 },
	PernerasHierro = { nombre = "PernerasHierro", marca = "TienePernerasHierro", visible = "Perneras de Hierro", ranura = 0 },
	-- Maza con pinchos: botin (10%) del Trol de las Cavernas (SistemaCombate). Arma de la barra (hueco 3 si
	-- esta libre). Si se elimina o se pierde, el Trol puede volver a soltarla.
	MazaConPinchos = { nombre = "MazaConPinchos", marca = "TieneMazaPinchos", visible = "Maza con pinchos", ranura = 3 },
	-- (2026-12-05) Baculo de Amatista: tienda del Mago Alfredo (SistemaMago, 30 Amatista). Arma principal: solo
	-- H1 o la mochila (SistemaInventario). SistemaMago lo reentrega al reaparecer.
	BaculoAmatista = { nombre = "BaculoAmatista", marca = "TieneBaculoAmatista", visible = "Báculo de Amatista", ranura = 1 },
	-- (2026-12-07) Libro de los Muertos: recompensa de la mision del Cura (SistemaCura). Objeto de mision: va a
	-- la mochila (ranura 0), no se puede eliminar (SistemaInventario) y SistemaCura lo reentrega si falta.
	LibroDeLosMuertos = { nombre = "LibroDeLosMuertos", marca = "TieneLibroDeLosMuertos", visible = "Libro de los Muertos", ranura = 0 },
	-- (2026-12-09) Botin de los Esqueletos Vikingos del Cementerio (BotinEnemigos, 15% cada uno). El Casco va a su
	-- ranura A1; el Hacha y el Arco son armas principales (solo H1 o la mochila). BotinEnemigos los reentrega al
	-- reaparecer; si se eliminan o se pierden, los esqueletos pueden volver a soltarlos.
	CascoVikingo = { nombre = "CascoVikingo", marca = "TieneCascoVikingo", visible = "Casco Vikingo", ranura = 0 },
	HachaVikinga = { nombre = "HachaVikinga", marca = "TieneHachaVikinga", visible = "Hacha Vikinga", ranura = 1 },
	ArcoEsqueleto = { nombre = "ArcoEsqueleto", marca = "TieneArcoEsqueleto", visible = "Arco Esqueleto", ranura = 1 },
	-- (2026-12-23) Recompensas de La Parca (JefeCementerio): arma principal y vestido (ranura A2). BotinEnemigos las
	-- reentrega al reaparecer; si se eliminan, otra victoria las devuelve.
	GuadanaEspectral = { nombre = "GuadanaEspectral", marca = "TieneGuadanaEspectral", visible = "Guadaña Espectral", ranura = 1 },
	VestidoParca = { nombre = "VestidoParca", marca = "TieneVestidoParca", visible = "Vestido de la Parca", ranura = 0 },
	-- (2026-12-22) Seta misteriosa: objeto de la mision del Demoledor (MisionMineroService la entrega, la repone y la
	-- retira). No se elimina ni se guarda en el almacen de Paco.
	SetaMisteriosa = { nombre = "SetaMisteriosa", marca = "TieneSetaMisteriosa", visible = "Seta misteriosa", ranura = 5 },
}
-- Invocadores de mascota (2026-12-04, ReplicatedStorage.Mascotas): se compran en el establo (SistemaMontura),
-- los entrega SistemaMascotas y van a la ranura MASCOTA (AM1) de la mochila (ranura 0: nunca a la barra).
do
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
	for _, nombre in ipairs(Mascotas.ORDEN) do
		local d = Mascotas.DEFINICIONES[nombre]
		DEFINICIONES[nombre] = { nombre = d.nombre, marca = d.marca, visible = d.visible, ranura = 0 }
	end
end
ObjetosUnicos.DEFINICIONES = DEFINICIONES

-- Segundos desde que aparece el personaje durante los que una Tool ausente NO cuenta como perdida
-- (Roblox puede sustituir la Backpack justo despues de CharacterAdded). Igual que SistemaInventario.
ObjetosUnicos.GRACIA_REAPARICION = 6

local CARPETA_INVENTARIO = "InventarioDatos"

-- Cerrojo por jugador y objeto: dos entregas en el mismo frame no pueden clonar dos Tools.
local entregando: { [Player]: { [string]: boolean } } = {}
local aparecio: { [Player]: number } = {}

-- Id vigente de un objeto guardado con un nombre antiguo
function ObjetosUnicos.idActual(id: string): string
	return RENOMBRADOS[id] or id
end

function ObjetosUnicos.es(nombre: string): boolean
	return DEFINICIONES[nombre] ~= nil
end

function ObjetosUnicos.definicion(nombre: string): Definicion?
	return DEFINICIONES[nombre]
end

local function marcaDe(player: Player, nombre: string): IntValue?
	local def = DEFINICIONES[nombre]
	local perfil = player:FindFirstChild("Perfil")
	if not def or not perfil then
		return nil
	end
	local v = perfil:FindFirstChild(def.marca)
	if v and v:IsA("IntValue") then
		return v
	end
	-- Respaldo por si EstadisticasJugador aun no declaraba el campo
	local creado = Instance.new("IntValue")
	creado.Name = def.marca
	creado.Value = 0
	creado.Parent = perfil
	return creado
end
ObjetosUnicos.marcaDe = marcaDe

-- Personaje y Backpack del jugador. (Ojo: un literal { player.Character, mochila } con el personaje a nil
-- deja un hueco y ipairs se detiene antes de revisar la mochila; por eso se construye a mano.)
function ObjetosUnicos.contenedores(player: Player): { Instance }
	local lista: { Instance } = {}
	local character = player.Character
	if character then
		table.insert(lista, character)
	end
	local mochila = player:FindFirstChildOfClass("Backpack")
	if mochila then
		table.insert(lista, mochila)
	end
	return lista
end

-- Todas las Tools con ese nombre en la Backpack y en el personaje.
function ObjetosUnicos.tools(player: Player, nombre: string): { Tool }
	local lista: { Tool } = {}
	for _, contenedor in ipairs(ObjetosUnicos.contenedores(player)) do
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") and t.Name == nombre then
				table.insert(lista, t)
			end
		end
	end
	return lista
end

function ObjetosUnicos.buscarTool(player: Player, nombre: string): Tool?
	return ObjetosUnicos.tools(player, nombre)[1]
end

-- La distribucion del inventario (SistemaInventario) apunta este objeto en alguna ranura.
function ObjetosUnicos.enInventario(player: Player, nombre: string): boolean
	local carpeta = player:FindFirstChild(CARPETA_INVENTARIO)
	if not carpeta then
		return false
	end
	for _, valor in pairs(carpeta:GetAttributes()) do
		if valor == nombre then
			return true
		end
	end
	return false
end

-- El personaje esta vivo y lleva el tiempo suficiente en el mundo como para fiarse de su Backpack.
function ObjetosUnicos.personajeEstable(player: Player): boolean
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	return os.clock() - (aparecio[player] or 0) >= ObjetosUnicos.GRACIA_REAPARICION
end

-- true si la marca dice que lo tiene guardado en el almacen de Paco
function ObjetosUnicos.enAlmacen(player: Player, nombre: string): boolean
	local marca = DEFINICIONES[nombre] and marcaDe(player, nombre)
	return marca ~= nil and marca.Value == ObjetosUnicos.EN_ALMACEN
end

-- true si el jugador tiene ahora mismo el objeto (en mano, en la Backpack o guardado en el inventario).
function ObjetosUnicos.lleva(player: Player, nombre: string): boolean
	return ObjetosUnicos.buscarTool(player, nombre) ~= nil or ObjetosUnicos.enInventario(player, nombre)
end

-- Comprueba la marca del Perfil contra la realidad. Si el objeto se perdio, pone la marca a 0.
-- Devuelve si el jugador lo posee (despues de la comprobacion).
function ObjetosUnicos.sincronizar(player: Player, nombre: string): boolean
	local marca = marcaDe(player, nombre)
	if ObjetosUnicos.buscarTool(player, nombre) then
		if marca and marca.Value < 1 then
			marca.Value = 1 -- tiene la Tool (p. ej. de un guardado antiguo): la marca lo refleja
		end
		return true
	end
	-- Guardado en el almacen de Paco: es suyo aunque no lo lleve encima
	if marca and marca.Value == ObjetosUnicos.EN_ALMACEN then
		return true
	end
	-- Sin Tool: solo cuenta como suyo si la marca dice que lo compro. (Una ranura del inventario sin
	-- marca es un resto de un guardado viejo y no da derecho a que se le vuelva a entregar.)
	if not marca or marca.Value < 1 then
		return false
	end
	if ObjetosUnicos.enInventario(player, nombre) or not ObjetosUnicos.personajeEstable(player) then
		-- reapareciendo, o la Tool acaba de desaparecer y SistemaInventario aun espera para liberarla
		return true
	end
	marca.Value = 0 -- perdido: se puede volver a comprar
	return false
end

-- Elimina copias sobrantes (deja una sola Tool de cada objeto unico).
function ObjetosUnicos.quitarDuplicados(player: Player, nombre: string): number
	local lista = ObjetosUnicos.tools(player, nombre)
	if #lista <= 1 then
		return 0
	end
	-- Se conserva la que esta en la mano (si hay alguna)
	local conservar = lista[1]
	for _, t in ipairs(lista) do
		if t.Parent == player.Character then
			conservar = t
			break
		end
	end
	local quitadas = 0
	for _, t in ipairs(lista) do
		if t ~= conservar then
			t:Destroy()
			quitadas += 1
		end
	end
	return quitadas
end

-- Entrega una copia de la plantilla si no tiene ninguna. Devuelve la Tool (nueva o existente).
function ObjetosUnicos.entregar(player: Player, plantilla: Tool): Tool?
	local nombre = plantilla.Name
	if not plantillas[nombre] then
		plantillas[nombre] = plantilla
	end
	-- Guardado en el almacen de Paco: no se entrega (lo devuelve SistemaAlmacen al retirarlo)
	local marcaActual = DEFINICIONES[nombre] and marcaDe(player, nombre)
	if marcaActual and marcaActual.Value == ObjetosUnicos.EN_ALMACEN then
		return nil
	end
	local existente = ObjetosUnicos.buscarTool(player, nombre)
	if existente then
		return existente
	end
	local porJugador = entregando[player]
	if not porJugador then
		porJugador = {}
		entregando[player] = porJugador
	end
	if porJugador[nombre] then
		return nil
	end
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return nil
	end
	porJugador[nombre] = true
	local copia = plantilla:Clone()
	copia.CanBeDropped = false -- con la Hotbar propia no se tira con Retroceso (evita duplicados en el suelo)
	copia.Parent = mochila
	task.defer(function()
		local p = entregando[player]
		if p then
			p[nombre] = nil
		end
	end)
	return copia
end

-- Marca el momento en que aparece un personaje (para la gracia de reaparicion).
function ObjetosUnicos.registrarAparicion(player: Player)
	aparecio[player] = os.clock()
end

function ObjetosUnicos.olvidar(player: Player)
	entregando[player] = nil
	aparecio[player] = nil
end

-- El modulo se carga una sola vez por servidor (require cachea): aqui se registran las apariciones
-- de todos los jugadores para que cualquier sistema que lo use comparta el mismo reloj de gracia.
do
	local Players = game:GetService("Players")
	local function alEntrar(player: Player)
		player.CharacterAdded:Connect(function()
			ObjetosUnicos.registrarAparicion(player)
		end)
		if player.Character then
			ObjetosUnicos.registrarAparicion(player)
		end
	end
	Players.PlayerAdded:Connect(alEntrar)
	for _, p in ipairs(Players:GetPlayers()) do
		alEntrar(p)
	end
	Players.PlayerRemoving:Connect(ObjetosUnicos.olvidar)
end

return ObjetosUnicos
