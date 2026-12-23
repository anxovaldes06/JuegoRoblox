--!strict
-- SistemaAlmacen (ServerScriptService, 2026-12-06): ALMACEN PERSONAL de cada jugador, custodiado por PACO en el
-- AlmacenMedieval_Roblox. Autoridad total del servidor; el cliente (StarterGui.AlmacenPaco) solo pide acciones.
--
--   * NPC: adopta Workspace.NPC_Paco (lo deja MejorarAlmacen en Edit con ServerStorage.ModeloPaco); si no existe lo
--     construye en el marcador "PuntoPaco" del almacen (o en PUNTO_RESPALDO). Prompt "HablarPaco" (E).
--   * Dialogo (ventana DialogoNPC): Paco pregunta si quieres guardar o recoger; opciones "entrar" (abre el almacen)
--     y "no". ContinuarDialogoNPC("Paco", opcion) solo vale si se le mostro el dialogo y sigue a <= 18 studs.
--   * Capacidad: PAGINAS (5) x RANURAS_POR_PAGINA (30) = 150 ranuras "P1_S1" .. "P5_S30". Cada ranura guarda una
--     herramienta unica ({ t = "tool", id }) o un monton de un material ({ t = "mat", id, n }).
--       - Herramientas: cualquier objeto unico (ObjetosUnicos: Varita, Pico, Flauta, Linterna, armaduras de cuarzo y
--         hierro, Maza, Baculo, invocadores de mascota). Al guardarlo su marca del Perfil pasa a EN_ALMACEN (-1): sigue
--         siendo suyo (no se compra otro), no se reentrega al reaparecer y el inventario no lo da por perdido. Al
--         retirarlo la marca vuelve a 1 y se entrega con la plantilla registrada (ObjetosUnicos.plantilla).
--       - Materiales del Perfil (Tela, Savia, Cuarzo, Carbon, Hierro, LingoteHierro, Amatista, NucleoAmatista): se
--         descuentan al guardar y se suman al retirar, apilando en la ranura del mismo material.
--       - La Espada base y el Escudo heraldico no se guardan (no dejar al jugador desarmado).
--   * Remotes: AbrirAlmacenPaco (S->C, estado), AccionAlmacenPaco (C->S: accion, datos), ActualizarAlmacenPaco (S->C).
--     Acciones: "guardar" { tipo, id, cantidad?, destino?, pagina? }, "retirar" { ranura, cantidad? },
--     "mover" { desde, hasta } (hasta = ranura o "P1".."P5" = primer hueco de esa pagina), "cerrar".
--   * Validacion: DatosCargados, almacen cargado, ventana abierta, <= 18 studs de Paco, cerrojo por UserId,
--     enfriamiento 0.15 s y existencia real del objeto/cantidad antes de moverlo.
--   * Privacidad y persistencia: DataStore "AlmacenPaco_v1", clave tostring(UserId). Cada jugador solo recibe su
--     propio estado (FireClient). Se guarda 2 s despues de cada cambio (almacen y, justo despues, el Perfil:
--     EventosEstadisticas.GuardarPerfil), al salir y al cerrar el servidor. Si la carga falla no se opera ni se
--     guarda (no se pisa lo guardado con un almacen vacio).
--   * Reconciliacion al cargar: una herramienta del almacen que el jugador ya tiene fuera (marca 1) se quita del
--     almacen (no se duplica); una marca EN_ALMACEN sin herramienta en el almacen vuelve a 1 y se le entrega (no se
--     pierde).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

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

local AbrirAlmacenPaco = asegurarRemote("AbrirAlmacenPaco")
local AccionAlmacenPaco = asegurarRemote("AccionAlmacenPaco")
local ActualizarAlmacenPaco = asegurarRemote("ActualizarAlmacenPaco")
local AbrirDialogoNPC = asegurarRemote("AbrirDialogoNPC")
local ContinuarDialogoNPC = asegurarRemote("ContinuarDialogoNPC")
local Aviso = asegurarRemote("Aviso")

local PAGINAS = 5
local RANURAS_POR_PAGINA = 30
local TOTAL_RANURAS = PAGINAS * RANURAS_POR_PAGINA
local ALCANCE = 18
local ENFRIAMIENTO = 0.15
local ENFRIAMIENTO_PROMPT = 0.5
local VIGENCIA_DIALOGO = 120
local RETRASO_GUARDADO = 2
local NOMBRE_NPC = "NPC_Paco"
local NOMBRE_PROMPT = "HablarPaco"
local ID_DIALOGO = "Paco"
local NOMBRE_ALMACEN = "AlmacenMedieval_Roblox"
-- Donde se planta Paco si el almacen aun no tiene el marcador PuntoPaco: detras del mostrador, mirando a la calle
local PUNTO_RESPALDO = CFrame.lookAt(Vector3.new(-142.4, 0.4, 58.8), Vector3.new(-150, 0.4, 58.8))

local MATERIALES: { [string]: string } = {
	Tela = "Telaraña",
	Savia = "Savia",
	Cuarzo = "Cuarzo",
	Carbon = "Carbón",
	Hierro = "Mena de Hierro",
	LingoteHierro = "Lingote de Hierro",
	Amatista = "Amatista",
	NucleoAmatista = "Núcleo de Amatista",
}
local ORDEN_MATERIALES = { "Tela", "Savia", "Cuarzo", "Carbon", "Hierro", "LingoteHierro", "Amatista", "NucleoAmatista" }
local PROHIBIDOS: { [string]: boolean } = { Espada = true, Escudo = true, SetaMisteriosa = true }

local almacen: DataStore? = nil
do
	local ok, resultado = pcall(function()
		return DataStoreService:GetDataStore("AlmacenPaco_v1")
	end)
	if ok then
		almacen = resultado
	else
		warn("[SistemaAlmacen] DataStore no disponible: " .. tostring(resultado))
	end
end

--------------------------------------------------------------------------------
-- Estado por jugador (clave: UserId)
--------------------------------------------------------------------------------

type Ranura = { t: string, id: string, n: number? }
type Estado = {
	ranuras: { [string]: Ranura },
	cargado: boolean, -- datos del almacen leidos (o almacen nuevo)
	puedeGuardar: boolean, -- false si la carga fallo: nunca se pisa lo guardado
	reconciliado: boolean,
	sucio: boolean,
	guardadoProgramado: boolean,
	abierto: boolean,
	dialogoHasta: number,
}

local estados: { [number]: Estado } = {}
local ocupado: { [number]: boolean } = {}
local ultimaAccion: { [number]: number } = {}
local ultimoPrompt: { [number]: number } = {}

local function idRanura(pagina: number, ranura: number): string
	return string.format("P%d_S%d", pagina, ranura)
end

local function ranuraValida(id: any): (number?, number?)
	if type(id) ~= "string" then
		return nil, nil
	end
	local p, s = string.match(id, "^P(%d)_S(%d%d?)$")
	local pn, sn = tonumber(p), tonumber(s)
	if pn and sn and pn >= 1 and pn <= PAGINAS and sn >= 1 and sn <= RANURAS_POR_PAGINA then
		return pn, sn
	end
	return nil, nil
end

local function primerHueco(e: Estado, pagina: number?): string?
	local desde, hasta = 1, PAGINAS
	if pagina then
		desde, hasta = pagina, pagina
	end
	for p = desde, hasta do
		for s = 1, RANURAS_POR_PAGINA do
			local id = idRanura(p, s)
			if not e.ranuras[id] then
				return id
			end
		end
	end
	return nil
end

local function ranuraDeMaterial(e: Estado, material: string): string?
	for id, r in pairs(e.ranuras) do
		if r.t == "mat" and r.id == material then
			return id
		end
	end
	return nil
end

local function ocupadas(e: Estado): number
	local n = 0
	for _ in pairs(e.ranuras) do
		n += 1
	end
	return n
end

--------------------------------------------------------------------------------
-- Perfil, inventario y nombres
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v else nil
end

local function nombreVisible(id: string): string
	local def = ObjetosUnicos.definicion(id)
	if def then
		return def.visible
	end
	return MATERIALES[id] or id
end

-- Ranura del inventario (M1.., H1.., A1.., AM1) en la que esta el objeto, o nil
local function ranuraInventario(player: Player, nombre: string): string?
	local datos = player:FindFirstChild("InventarioDatos")
	if not datos then
		return nil
	end
	for id, valor in pairs(datos:GetAttributes()) do
		if valor == nombre then
			return id
		end
	end
	return nil
end

local function huecosMochila(player: Player): number
	local datos = player:FindFirstChild("InventarioDatos")
	if not datos then
		return 0
	end
	local libres = 0
	for i = 1, 30 do
		local v = datos:GetAttribute("M" .. i)
		if v == nil or v == "" then
			libres += 1
		end
	end
	return libres
end

-- Objetos que el jugador puede guardar ahora: herramientas unicas presentes y materiales con cantidad
local function listarMochila(player: Player): { { [string]: any } }
	local lista: { { [string]: any } } = {}
	local vistos: { [string]: boolean } = {}
	for _, contenedor in ipairs(ObjetosUnicos.contenedores(player)) do
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") and ObjetosUnicos.es(t.Name) and not PROHIBIDOS[t.Name] and not vistos[t.Name] then
				vistos[t.Name] = true
				table.insert(lista, { tipo = "tool", id = t.Name, nombre = nombreVisible(t.Name), ranura = ranuraInventario(player, t.Name) })
			end
		end
	end
	table.sort(lista, function(a, b)
		return (a.nombre :: string) < (b.nombre :: string)
	end)
	for _, mat in ipairs(ORDEN_MATERIALES) do
		local v = valorPerfil(player, mat)
		if v and v.Value > 0 then
			table.insert(lista, { tipo = "mat", id = mat, nombre = MATERIALES[mat], n = v.Value })
		end
	end
	return lista
end

local function estadoCliente(player: Player, e: Estado, mensaje: string?, exito: boolean?): { [string]: any }
	local ranuras: { [string]: { [string]: any } } = {}
	for id, r in pairs(e.ranuras) do
		ranuras[id] = { tipo = r.t, id = r.id, n = r.n, nombre = nombreVisible(r.id) }
	end
	return {
		paginas = PAGINAS,
		porPagina = RANURAS_POR_PAGINA,
		total = TOTAL_RANURAS,
		ocupadas = ocupadas(e),
		ranuras = ranuras,
		mochila = listarMochila(player),
		huecosMochila = huecosMochila(player),
		mensaje = mensaje,
		exito = exito,
	}
end

--------------------------------------------------------------------------------
-- DataStore
--------------------------------------------------------------------------------

local function clave(player: Player): string
	return tostring(player.UserId)
end

local function guardarPerfil(player: Player)
	local carpeta = ServerStorage:FindFirstChild("EventosEstadisticas")
	local f = carpeta and carpeta:FindFirstChild("GuardarPerfil")
	if f and f:IsA("BindableFunction") then
		pcall(function()
			f:Invoke(player)
		end)
	end
end

local function guardarAlmacen(player: Player, e: Estado): boolean
	local ds = almacen
	if not ds or not e.cargado or not e.puedeGuardar then
		return false
	end
	local copia: { [string]: { [string]: any } } = {}
	for id, r in pairs(e.ranuras) do
		copia[id] = { t = r.t, id = r.id, n = r.n }
	end
	local ok, err = pcall(function()
		ds:UpdateAsync(clave(player), function()
			return { v = 1, r = copia }
		end)
	end)
	if ok then
		e.sucio = false
	else
		warn("[SistemaAlmacen] No se pudo guardar el almacen de " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

-- Guarda el almacen y, si salio bien, el Perfil: asi las marcas EN_ALMACEN y los materiales viajan juntos
local function programarGuardado(player: Player, e: Estado)
	e.sucio = true
	if e.guardadoProgramado then
		return
	end
	e.guardadoProgramado = true
	task.delay(RETRASO_GUARDADO, function()
		e.guardadoProgramado = false
		if player.Parent and estados[player.UserId] == e and e.sucio then
			if guardarAlmacen(player, e) then
				guardarPerfil(player)
			end
		end
	end)
end

local function cargar(player: Player): ({ [string]: Ranura }, boolean)
	local ranuras: { [string]: Ranura } = {}
	local ds = almacen
	if not ds then
		return ranuras, false
	end
	local datos: any = nil
	local ok = false
	for intento = 1, 3 do
		local exito, resultado = pcall(function()
			return ds:GetAsync(clave(player))
		end)
		if exito then
			datos = resultado
			ok = true
			break
		end
		warn(string.format("[SistemaAlmacen] Carga del almacen de %s fallo (intento %d): %s", player.Name, intento, tostring(resultado)))
		task.wait(1.5 * intento)
	end
	if not ok then
		return ranuras, false
	end
	if type(datos) == "table" and type(datos.r) == "table" then
		for id, r in pairs(datos.r) do
			if ranuraValida(id) and type(r) == "table" and type(r.id) == "string" then
				if r.t == "tool" then
					ranuras[id] = { t = "tool", id = ObjetosUnicos.idActual(r.id) }
				elseif r.t == "mat" and MATERIALES[r.id] and type(r.n) == "number" and r.n >= 1 then
					ranuras[id] = { t = "mat", id = r.id, n = math.floor(r.n) }
				end
			end
		end
	end
	return ranuras, true
end

-- Deja coherentes el almacen y las marcas del Perfil (ver cabecera)
local function reconciliar(player: Player, e: Estado)
	local enAlmacen: { [string]: boolean } = {}
	local cambios = false
	for id, r in pairs(e.ranuras) do
		if r.t == "tool" then
			if not ObjetosUnicos.es(r.id) or enAlmacen[r.id] then
				e.ranuras[id] = nil
				cambios = true
			else
				local marca = ObjetosUnicos.marcaDe(player, r.id)
				if ObjetosUnicos.buscarTool(player, r.id) or (marca and marca.Value == 1) then
					-- Ya lo tiene fuera: la copia del almacen sobra
					warn(string.format("[SistemaAlmacen] %s ya tiene %s fuera del almacen: se retira la copia guardada", player.Name, r.id))
					e.ranuras[id] = nil
					cambios = true
				else
					if marca and marca.Value ~= ObjetosUnicos.EN_ALMACEN then
						marca.Value = ObjetosUnicos.EN_ALMACEN
					end
					enAlmacen[r.id] = true
				end
			end
		end
	end
	for nombre in pairs(ObjetosUnicos.DEFINICIONES) do
		local perfil = player:FindFirstChild("Perfil")
		local def = ObjetosUnicos.definicion(nombre)
		local marca = def and perfil and perfil:FindFirstChild(def.marca)
		if marca and marca:IsA("IntValue") and marca.Value == ObjetosUnicos.EN_ALMACEN and not enAlmacen[nombre] then
			-- Se retiro pero el almacen no llego a guardarse: vuelve a ser suyo y se le entrega
			marca.Value = 1
			local plantilla = ObjetosUnicos.plantilla(nombre)
			if plantilla then
				ObjetosUnicos.entregar(player, plantilla)
			end
			warn(string.format("[SistemaAlmacen] %s tenia %s marcado en el almacen sin estar guardado: devuelto", player.Name, nombre))
		end
	end
	e.reconciliado = true
	if cambios then
		programarGuardado(player, e)
	end
end

--------------------------------------------------------------------------------
-- NPC Paco
--------------------------------------------------------------------------------

local function puntoPaco(): CFrame
	local casa = Workspace:FindFirstChild(NOMBRE_ALMACEN)
	local marcador = casa and casa:FindFirstChild("PuntoPaco", true)
	if marcador and marcador:IsA("BasePart") then
		local mira = Vector3.new(marcador.CFrame.LookVector.X, 0, marcador.CFrame.LookVector.Z)
		local pie = marcador.Position - Vector3.new(0, marcador.Size.Y / 2, 0)
		return CFrame.lookAt(pie, pie + (if mira.Magnitude > 0.1 then mira.Unit else Vector3.new(-1, 0, 0)))
	end
	return PUNTO_RESPALDO
end

local function prepararNPC(): Model?
	local existente = Workspace:FindFirstChild(NOMBRE_NPC)
	if existente and existente:IsA("Model") then
		return existente
	end
	local modulo = ServerStorage:FindFirstChild("ModeloPaco")
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[SistemaAlmacen] No hay Workspace.NPC_Paco ni ServerStorage.ModeloPaco: el almacen de Paco no estara disponible")
		return nil
	end
	-- El Paco importado (mallas sin prompt) no puede convivir con el nuevo
	local importado = Workspace:FindFirstChild("NPC_PacoTendero")
	if importado then
		importado.Parent = ServerStorage
	end
	local ModeloPaco = require(modulo) :: any
	local m = ModeloPaco.construir(puntoPaco()) :: Model
	m.Parent = Workspace
	return m
end

local npc = prepararNPC()

local function puntoNPC(): Vector3?
	local m = npc
	if not m or not m.Parent then
		return nil
	end
	local torso = m:FindFirstChild("Torso")
	return if torso and torso:IsA("BasePart") then torso.Position else m:GetPivot().Position
end

local function cerca(player: Player, distancia: number?): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local p = puntoNPC()
	if not raiz or not raiz:IsA("BasePart") or not p then
		return false
	end
	return (raiz.Position - p).Magnitude <= (distancia or ALCANCE)
end

--------------------------------------------------------------------------------
-- Acciones
--------------------------------------------------------------------------------

local function quitarDelInventario(player: Player, nombre: string)
	local carpeta = ServerStorage:FindFirstChild("EventosInventario")
	local f = carpeta and carpeta:FindFirstChild("QuitarObjeto")
	if f and f:IsA("BindableFunction") then
		pcall(function()
			f:Invoke(player, nombre)
		end)
	end
end

local function cantidadPedida(valor: any, maximo: number): number?
	if type(valor) ~= "number" or valor ~= valor then
		return nil
	end
	local n = math.min(math.floor(valor), math.floor(maximo))
	-- (probado en Play: con maximo 0 devolvia 0 y "guardaba" una pila vacia de un material que no se tenia)
	if n < 1 then
		return nil
	end
	return n
end

-- Ranura de destino para algo nuevo: la pedida (si sirve), la pagina pedida o el primer hueco
local function destinoPara(e: Estado, tipo: string, id: string, datos: { [string]: any }): string?
	if tipo == "mat" then
		local pila = ranuraDeMaterial(e, id)
		if pila then
			return pila
		end
	end
	local pedido = datos.destino
	if ranuraValida(pedido) and not e.ranuras[pedido :: string] then
		return pedido :: string
	end
	local pagina = if type(datos.pagina) == "number" then math.floor(datos.pagina) else nil
	if pagina and pagina >= 1 and pagina <= PAGINAS then
		local hueco = primerHueco(e, pagina)
		if hueco then
			return hueco
		end
	end
	return primerHueco(e, nil)
end

local function guardar(player: Player, e: Estado, datos: { [string]: any }): (boolean, string)
	local tipo, id = datos.tipo, datos.id
	if type(id) ~= "string" then
		return false, "Objeto no válido"
	end
	if id == "SetaMisteriosa" then
		return false, "Paco: «Esa seta me mira raro. Llévatela a su dueño.»"
	end
	if PROHIBIDOS[id] then
		return false, "Paco: «La Espada y el Escudo te hacen falta ahí fuera; esos no los guardo.»"
	end
	if tipo == "tool" then
		if not ObjetosUnicos.es(id) then
			return false, "Ese objeto no se puede guardar"
		end
		local tools = ObjetosUnicos.tools(player, id)
		if #tools == 0 then
			return false, "No llevas " .. nombreVisible(id)
		end
		local marca = ObjetosUnicos.marcaDe(player, id)
		if not marca then
			return false, "Tus datos aún se están cargando"
		end
		local destino = destinoPara(e, "tool", id, datos)
		if not destino then
			return false, "Tu almacén está lleno"
		end
		-- Marca primero (para que nadie lo de por perdido ni lo reentregue), luego se quita y se apunta
		marca.Value = ObjetosUnicos.EN_ALMACEN
		for _, t in ipairs(tools) do
			t:Destroy()
		end
		quitarDelInventario(player, id)
		e.ranuras[destino] = { t = "tool", id = id }
		return true, string.format("%s guardado en el almacén", nombreVisible(id))
	elseif tipo == "mat" then
		if not MATERIALES[id] then
			return false, "Ese material no se puede guardar"
		end
		local v = valorPerfil(player, id)
		local tiene = if v then v.Value else 0
		local n = cantidadPedida(datos.cantidad, tiene)
		if not v or not n then
			return false, "No tienes " .. MATERIALES[id]
		end
		local destino = destinoPara(e, "mat", id, datos)
		if not destino then
			return false, "Tu almacén está lleno"
		end
		v.Value -= n
		local r = e.ranuras[destino]
		if r and r.t == "mat" and r.id == id then
			r.n = (r.n or 0) + n
		else
			e.ranuras[destino] = { t = "mat", id = id, n = n }
		end
		return true, string.format("Guardado: %s x%d", MATERIALES[id], n)
	end
	return false, "Objeto no válido"
end

local function retirar(player: Player, e: Estado, datos: { [string]: any }): (boolean, string)
	local id = datos.ranura
	if not ranuraValida(id) then
		return false, "Ranura no valida"
	end
	local r = e.ranuras[id :: string]
	if not r then
		return false, "Esa ranura está vacía"
	end
	if r.t == "tool" then
		if ObjetosUnicos.buscarTool(player, r.id) then
			return false, "Ya llevas " .. nombreVisible(r.id)
		end
		if huecosMochila(player) < 1 then
			return false, "Tu mochila está llena: haz sitio antes de recoger"
		end
		local plantilla = ObjetosUnicos.plantilla(r.id)
		local marca = ObjetosUnicos.marcaDe(player, r.id)
		if not plantilla or not marca then
			return false, nombreVisible(r.id) .. " no se puede recoger ahora mismo; vuelve a intentarlo"
		end
		marca.Value = 1
		if not ObjetosUnicos.entregar(player, plantilla) then
			marca.Value = ObjetosUnicos.EN_ALMACEN
			return false, "No se pudo entregar ahora mismo; vuelve a intentarlo"
		end
		e.ranuras[id :: string] = nil
		-- (va al primer hueco libre: barra rapida o mochila)
		return true, string.format("%s recogido: ya está en tu inventario", nombreVisible(r.id))
	end
	-- Material
	local v = valorPerfil(player, r.id)
	local n = cantidadPedida(datos.cantidad, r.n or 0)
	if not v or not n then
		return false, "Cantidad no valida"
	end
	if v.Value <= 0 and huecosMochila(player) < 1 then
		return false, "Tu mochila está llena: haz sitio antes de recoger"
	end
	v.Value += n
	r.n = (r.n or 0) - n
	if (r.n :: number) <= 0 then
		e.ranuras[id :: string] = nil
	end
	return true, string.format("Recogido: %s x%d", MATERIALES[r.id] or r.id, n)
end

local function mover(e: Estado, datos: { [string]: any }): (boolean, string)
	local desde, hasta = datos.desde, datos.hasta
	if not ranuraValida(desde) then
		return false, "Ranura no valida"
	end
	local origen = e.ranuras[desde :: string]
	if not origen then
		return false, "Esa ranura está vacía"
	end
	-- "P1".."P5": primer hueco de esa pagina
	if type(hasta) == "string" then
		local pag = tonumber(string.match(hasta, "^P(%d)$"))
		if pag then
			if pag < 1 or pag > PAGINAS then
				return false, "Página no valida"
			end
			local hueco = primerHueco(e, pag)
			if not hueco then
				return false, string.format("La página %d está llena", pag)
			end
			hasta = hueco
		end
	end
	if not ranuraValida(hasta) or hasta == desde then
		return false, "Destino no válido"
	end
	local destino = e.ranuras[hasta :: string]
	if destino and destino.t == "mat" and origen.t == "mat" and destino.id == origen.id then
		destino.n = (destino.n or 0) + (origen.n or 0)
		e.ranuras[desde :: string] = nil
	else
		e.ranuras[hasta :: string] = origen
		e.ranuras[desde :: string] = destino
	end
	return true, ""
end

local function responder(player: Player, e: Estado, mensaje: string?, exito: boolean?)
	ActualizarAlmacenPaco:FireClient(player, estadoCliente(player, e, mensaje, exito))
end

AccionAlmacenPaco.OnServerEvent:Connect(function(player: Player, accion: any, datos: any)
	local uid = player.UserId
	local e = estados[uid]
	if not e or type(accion) ~= "string" then
		return
	end
	if accion == "cerrar" then
		e.abierto = false
		return
	end
	local ahora = os.clock()
	if ocupado[uid] or ahora - (ultimaAccion[uid] or 0) < ENFRIAMIENTO then
		return
	end
	ultimaAccion[uid] = ahora
	if type(datos) ~= "table" then
		datos = {}
	end
	if not e.abierto then
		return
	end
	if player:GetAttribute("DatosCargados") ~= true or not e.cargado or not e.reconciliado then
		responder(player, e, "Tus datos aún se están cargando", false)
		return
	end
	if not cerca(player) then
		e.abierto = false
		responder(player, e, "Acércate a Paco para usar tu almacén", false)
		return
	end
	ocupado[uid] = true
	local ok, exito, mensaje = pcall(function(): (boolean, string)
		if accion == "guardar" then
			return guardar(player, e, datos)
		elseif accion == "retirar" then
			return retirar(player, e, datos)
		elseif accion == "mover" then
			return mover(e, datos)
		end
		return false, "Acción no valida"
	end)
	ocupado[uid] = nil
	if not ok then
		warn("[SistemaAlmacen] error en la accion " .. accion .. ": " .. tostring(exito))
		responder(player, e, "No se pudo completar la acción", false)
		return
	end
	if exito then
		programarGuardado(player, e)
	end
	-- La mochila tarda un frame en reflejar la Tool entregada o quitada
	task.defer(function()
		if player.Parent then
			responder(player, e, if mensaje ~= "" then mensaje else nil, exito)
		end
	end)
end)

--------------------------------------------------------------------------------
-- Dialogo con Paco
--------------------------------------------------------------------------------

local function hablar(player: Player)
	local e = estados[player.UserId]
	if player:GetAttribute("DatosCargados") ~= true or not e or not e.cargado or not e.reconciliado then
		Aviso:FireClient(player, "Paco: «Un momento, viajero, estoy buscando tus llaves...» (tus datos aún se están cargando)")
		return
	end
	if not e.puedeGuardar then
		Aviso:FireClient(player, "Paco: «Hoy no encuentro tu registro. Vuelve en un rato.» (no se pudo cargar tu almacén)")
		return
	end
	e.dialogoHasta = os.clock() + VIGENCIA_DIALOGO
	AbrirDialogoNPC:FireClient(player, {
		id = ID_DIALOGO,
		npc = "Paco",
		titulo = "Almacén de Paco",
		frase = "«¡Hola, viajero! Este almacén está vigilado día y noche. Tengo cinco arcones reservados para tus cosas y nadie más podrá verlos ni tocarlos. ¿Quieres guardar o recoger objetos?»",
		objetivo = "",
		estado = "",
		opciones = {
			{ id = "entrar", texto = "Entrar al almacén (Guardar / Recoger)" },
			{ id = "no", texto = "Ahora no" },
		},
	})
end

ContinuarDialogoNPC.OnServerEvent:Connect(function(player: Player, id: any, opcion: any)
	if id ~= ID_DIALOGO then
		return
	end
	local uid = player.UserId
	local e = estados[uid]
	if not e then
		return
	end
	local vigente = e.dialogoHasta
	e.dialogoHasta = 0
	if opcion ~= "entrar" or os.clock() > vigente or ocupado[uid] then
		return
	end
	if not cerca(player) or player:GetAttribute("DatosCargados") ~= true or not e.cargado or not e.reconciliado then
		return
	end
	e.abierto = true
	AbrirAlmacenPaco:FireClient(player, estadoCliente(player, e, nil, nil))
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= NOMBRE_PROMPT or not prompt:FindFirstAncestor(NOMBRE_NPC) then
		return
	end
	local uid = player.UserId
	local ahora = os.clock()
	if ocupado[uid] or ahora - (ultimoPrompt[uid] or 0) < ENFRIAMIENTO_PROMPT then
		return
	end
	ultimoPrompt[uid] = ahora
	if not cerca(player) then
		return
	end
	local ok, err = pcall(hablar, player)
	if not ok then
		warn("[SistemaAlmacen] error al hablar con Paco: " .. tostring(err))
	end
end)

--------------------------------------------------------------------------------
-- Ciclo de vida
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	local uid = player.UserId
	if estados[uid] then
		return
	end
	local e: Estado = {
		ranuras = {},
		cargado = false,
		puedeGuardar = false,
		reconciliado = false,
		sucio = false,
		guardadoProgramado = false,
		abierto = false,
		dialogoHasta = 0,
	}
	estados[uid] = e
	local ranuras, ok = cargar(player)
	if not player.Parent or estados[uid] ~= e then
		return
	end
	e.ranuras = ranuras
	e.puedeGuardar = ok
	e.cargado = true
	-- La reconciliacion necesita el Perfil cargado (marcas del DataStore de EstadisticasJugador)
	for _ = 1, 300 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end
	if not player.Parent or estados[uid] ~= e then
		return
	end
	if ok and player:GetAttribute("DatosCargados") == true then
		reconciliar(player, e)
	elseif not ok then
		warn("[SistemaAlmacen] El almacen de " .. player.Name .. " no se pudo cargar: queda cerrado esta sesion")
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

Players.PlayerRemoving:Connect(function(player)
	local uid = player.UserId
	local e = estados[uid]
	if e and e.sucio then
		guardarAlmacen(player, e)
	end
	estados[uid] = nil
	ocupado[uid] = nil
	ultimaAccion[uid] = nil
	ultimoPrompt[uid] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		local e = estados[player.UserId]
		if e and e.sucio then
			guardarAlmacen(player, e)
		end
	end
end)
