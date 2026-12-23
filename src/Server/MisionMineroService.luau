--!strict
-- MisionMineroService (ModuleScript en ServerScriptService, 2026-12-22): autoridad de la cadena de mision del DEMOLEDOR
-- (NPC_Demoledor), los 5 DUENDES DE ESPORAS, el DUENDE REY y la SETA MISTERIOSA. Los nombres y los estados estan en
-- ReplicatedStorage.MisionMinero. Lo arranca SistemaNPCsChozas (dueno del NPC y de su tienda) con iniciar().
--
--   * Dialogos: ventana DialogoNPC (AbrirDialogoNPC / ContinuarDialogoNPC). El cliente solo manda (id, opcion): aqui se
--     comprueban distancia, vigencia del dialogo, cerrojo por UserId y estado, asi que un remote repetido o fuera de
--     orden no hace nada.
--   * Encuentro: los 5 guardias estaticos de Workspace["Mushroom Forest"].DuendesEsporas se retiran al arrancar (en Edit
--     no se tocan) y sus sitios pasan a ser los puntos de aparicion. Cada duende aparece si algun jugador conectado lo
--     necesita (MisionMinero.necesita) y se retira si ya nadie lo necesita. Siempre con SinReaparicion: la reaparicion
--     la decide este modulo, ESPERA_REAPARICION despues de morir y solo si alguien lo sigue necesitando. Resultado: en
--     la mision no vuelven para quien ya los derroto, y con la mision completada reaparecen siempre.
--   * Bajas: cuentan para todo jugador en EnCurso_Caza que haya golpeado al duende (el ultimo atacante siempre; los
--     demas si siguen a RADIO_PARTICIPANTES).
--   * Seta: objeto unico (ObjetosUnicos). Existe si y solo si el estado es ConSeta_PendienteEntrega: reponer() la
--     devuelve si falta en ese estado y la quita en cualquier otro. Se usa sin limite y no se gasta.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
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

local Aviso = asegurarRemote("Aviso")
local AbrirDialogoNPC = asegurarRemote("AbrirDialogoNPC")
local ContinuarDialogoNPC = asegurarRemote("ContinuarDialogoNPC")
local UsarSeta = asegurarRemote(MisionMinero.REMOTE_USAR_SETA)

local ESTADO = MisionMinero.ESTADO
local TOTAL = MisionMinero.TOTAL
local SETA = MisionMinero.SETA

local ALCANCE_MINERO = 18
local ALCANCE_PROMPT_REY = 16
local ALCANCE_REY = 22 -- desde el punto del prompt (delante del trono)
local PROMPT_MINERO = "HablarDemoledor"
local PROMPT_REY = "HablarDuendeRey"
local ENFRIAMIENTO_PROMPT = 0.5
local VIGENCIA_DIALOGO = 120
local ESPERA_REAPARICION = 12 -- igual que SistemaCombate.ESPERA_REAPARICION
local RADIO_PARTICIPANTES = 120
local INTERVALO_REVISION = 5

local MisionMineroService = {}

export type Config = {
	npcMinero: Model?,
	abrirTienda: (player: Player, mensaje: string?) -> (),
}

local npcMinero: Model? = nil
local abrirTienda: (player: Player, mensaje: string?) -> () = function() end
local puntoRey: Attachment? = nil

--------------------------------------------------------------------------------
-- Perfil
--------------------------------------------------------------------------------

local function campo(player: Player, nombre: string): IntValue?
	if player:GetAttribute("DatosCargados") ~= true then
		return nil
	end
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v else nil
end

local function estadoDe(player: Player): number?
	local v = campo(player, MisionMinero.CAMPO_ESTADO)
	return if v then v.Value else nil
end

local function mascaraDe(player: Player): number
	local v = campo(player, MisionMinero.CAMPO_DERROTADOS)
	return if v then v.Value else 0
end

local function publicar(player: Player)
	player:SetAttribute(MisionMinero.ATR_DERROTADOS, mascaraDe(player))
	player:SetAttribute(MisionMinero.ATR_ESTADO, MisionMinero.nombreEstado(estadoDe(player) or 0))
end

-- Guarda ya el Perfil (no se espera al autoguardado): un cierre brusco no deshace una transicion
local function guardarYa(player: Player)
	task.spawn(function()
		local carpeta = ServerStorage:FindFirstChild("EventosEstadisticas")
		local guardar = carpeta and carpeta:FindFirstChild("GuardarPerfil")
		if guardar and guardar:IsA("BindableFunction") then
			local ok, err = pcall(guardar.Invoke, guardar, player)
			if not ok then
				warn("[MisionMinero] guardar: " .. tostring(err))
			end
		end
	end)
end

local revisarEncuentro: () -> ()

local function cambiarEstado(player: Player, nuevo: number)
	local v = campo(player, MisionMinero.CAMPO_ESTADO)
	if v then
		v.Value = nuevo
		publicar(player)
		guardarYa(player)
		task.defer(revisarEncuentro)
	end
end

function MisionMineroService.completada(player: Player): boolean
	return estadoDe(player) == ESTADO.Completada
end

-- Texto del requisito si la tienda del Demoledor sigue bloqueada para el jugador; nil si ya puede comprar
function MisionMineroService.requisitoTienda(player: Player): string?
	return if MisionMineroService.completada(player) then nil else "Recupera la Seta misteriosa del Demoledor"
end

--------------------------------------------------------------------------------
-- Seta misteriosa
--------------------------------------------------------------------------------

local plantillaSeta: Tool
do
	local existente = ServerStorage:FindFirstChild(SETA)
	if existente and existente:IsA("Tool") then
		plantillaSeta = existente
	else
		plantillaSeta = Instance.new("Tool")
		plantillaSeta.Name = SETA
		plantillaSeta.Parent = ServerStorage
		warn("[MisionMinero] ServerStorage." .. SETA .. " no existia; se ha creado sin el LocalScript UsoSeta")
	end
	ModelosEquipo.aplicarSetaMisteriosa(plantillaSeta)
	plantillaSeta:SetAttribute("Ranura", 5)
	ObjetosUnicos.registrarPlantilla(plantillaSeta)
end

local function quitarSeta(player: Player)
	local tools = ObjetosUnicos.tools(player, SETA)
	for _, t in ipairs(tools) do
		t:Destroy()
	end
	local marca = ObjetosUnicos.marcaDe(player, SETA)
	local constaba = #tools > 0 or (marca ~= nil and marca.Value ~= 0) or ObjetosUnicos.enInventario(player, SETA)
	if marca then
		marca.Value = 0
	end
	if constaba then
		local carpeta = ServerStorage:FindFirstChild("EventosInventario")
		local quitar = carpeta and carpeta:FindFirstChild("QuitarObjeto")
		if quitar and quitar:IsA("BindableFunction") then
			pcall(quitar.Invoke, quitar, player, SETA)
		end
	end
end

-- Hace que la mochila coincida con el estado (idempotente). Devuelve si el jugador lleva la seta.
local function reponer(player: Player): boolean
	local estado = estadoDe(player)
	if not estado then
		return false
	end
	if estado ~= ESTADO.ConSeta_PendienteEntrega then
		quitarSeta(player)
		return false
	end
	local marca = ObjetosUnicos.marcaDe(player, SETA)
	if marca and marca.Value ~= 1 then
		marca.Value = 1
	end
	ObjetosUnicos.entregar(player, plantillaSeta)
	ObjetosUnicos.quitarDuplicados(player, SETA)
	return ObjetosUnicos.buscarTool(player, SETA) ~= nil
end

local turnoEfecto: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local ultimoUso: { [Player]: number } = {}

local function terminarEfecto(player: Player)
	turnoEfecto[player] = (turnoEfecto[player] or 0) + 1
	player:SetAttribute(MisionMinero.ATR_EFECTO, nil)
end

-- El efecto lo dibuja el cliente (EfectoSeta) mientras el atributo EfectoSetaActivo sea true
local function usarSeta(player: Player)
	local personaje = player.Character
	local hum = personaje and personaje:FindFirstChildOfClass("Humanoid")
	local tool = personaje and personaje:FindFirstChild(SETA)
	if not hum or hum.Health <= 0 or not tool or not tool:IsA("Tool") then
		return -- solo con la seta en la mano
	end
	if estadoDe(player) ~= ESTADO.ConSeta_PendienteEntrega then
		return
	end
	local ahora = os.clock()
	if ahora - (ultimoUso[player] or -math.huge) < MisionMinero.ENFRIAMIENTO_SETA then
		return
	end
	ultimoUso[player] = ahora
	local seq = player:GetAttribute(MisionMinero.ATR_ANIM_SETA)
	player:SetAttribute(MisionMinero.ATR_ANIM_SETA, (if type(seq) == "number" then seq else 0) + 1)
	-- el mareo empieza con el primer mordisco; si para entonces ya no la tiene en la mano, no ha comido nada
	task.wait(AnimacionesExtra.DURACION_SETA * AnimacionesExtra.MORDISCO_SETA)
	if player.Character ~= personaje or hum.Health <= 0 or tool.Parent ~= personaje or estadoDe(player) ~= ESTADO.ConSeta_PendienteEntrega then
		return
	end
	local turno = (turnoEfecto[player] or 0) + 1
	turnoEfecto[player] = turno
	player:SetAttribute(MisionMinero.ATR_EFECTO, true)
	task.delay(MisionMinero.DURACION_EFECTO, function()
		if player.Parent and turnoEfecto[player] == turno then
			terminarEfecto(player)
		end
	end)
end

--------------------------------------------------------------------------------
-- Encuentro
--------------------------------------------------------------------------------

type Punto = { plantilla: Model, cf: CFrame }
local puntos: { [number]: Punto } = {}
local vivos: { [number]: Model } = {}
local noAntesDe: { [number]: number } = {}
local ModeloDuendeEspora: any = nil

local function alguienNecesita(id: number): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		if MisionMinero.necesita(plr, id) then
			return true
		end
	end
	return false
end

local function acreditar(player: Player, id: number)
	local v = campo(player, MisionMinero.CAMPO_DERROTADOS)
	if not v or estadoDe(player) ~= ESTADO.EnCurso_Caza or MisionMinero.derrotado(v.Value, id) then
		return
	end
	v.Value = bit32.bor(v.Value, MisionMinero.bitDe(id))
	local n = MisionMinero.contar(v.Value)
	if n >= TOTAL then
		cambiarEstado(player, ESTADO.ListaParaReclamarSeta)
		Aviso:FireClient(player, "¡Los 5 duendes han caído! Habla con el Duende Rey en su trono")
	else
		publicar(player)
		guardarYa(player)
		Aviso:FireClient(player, string.format("Duendes de Esporas: %d / %d", n, TOTAL))
	end
end

local function alMorir(id: number, modelo: Model, participantes: { [number]: boolean })
	if vivos[id] == modelo then
		vivos[id] = nil
	end
	noAntesDe[id] = os.clock() + ESPERA_REAPARICION
	task.delay(ESPERA_REAPARICION + 0.1, revisarEncuentro)
	local ultimo = modelo:GetAttribute("UltimoAtacante")
	if type(ultimo) == "number" then
		participantes[ultimo] = true
	end
	local pos = modelo:GetPivot().Position
	for idUsuario in pairs(participantes) do
		local plr = Players:GetPlayerByUserId(idUsuario)
		if plr then
			local raiz = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			local cerca = raiz ~= nil and raiz:IsA("BasePart") and (raiz.Position - pos).Magnitude <= RADIO_PARTICIPANTES
			if idUsuario == ultimo or cerca then
				acreditar(plr, id)
			end
		end
	end
end

local function crearDuende(id: number)
	local punto = puntos[id]
	local ok, res = pcall(function(): Model
		local almacen = Instance.new("Folder")
		local modelo = ModeloDuendeEspora.crear(almacen, id, punto.plantilla, punto.cf) :: Model
		modelo:SetAttribute("SinReaparicion", true)
		CollectionService:AddTag(modelo, MisionMinero.ETIQUETA_DUENDE)
		modelo.Parent = Workspace -- lo recogen IAEnemigos y SistemaCombate (atributo TipoEnemigo)
		almacen:Destroy()
		return modelo
	end)
	if not ok then
		warn("[MisionMinero] no se pudo crear el duende " .. id .. ": " .. tostring(res))
		noAntesDe[id] = os.clock() + 60 -- no reintentar en bucle
		return
	end
	local modelo = res :: Model
	vivos[id] = modelo
	local participantes: { [number]: boolean } = {}
	modelo:GetAttributeChangedSignal("UltimoAtacante"):Connect(function()
		local atacante = modelo:GetAttribute("UltimoAtacante")
		if type(atacante) == "number" then
			participantes[atacante] = true
		end
	end)
	local hum = modelo:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Died:Once(function()
			alMorir(id, modelo, participantes)
		end)
	end
	modelo.AncestryChanged:Connect(function()
		if not modelo:IsDescendantOf(Workspace) and vivos[id] == modelo then
			vivos[id] = nil -- cayo del mapa o lo quito otro sistema: la revision lo repone
		end
	end)
end

revisarEncuentro = function()
	for id in pairs(puntos) do
		local modelo = vivos[id]
		if alguienNecesita(id) then
			if not modelo and os.clock() >= (noAntesDe[id] or 0) then
				crearDuende(id)
			end
		elseif modelo then
			vivos[id] = nil
			modelo:Destroy()
		end
	end
end

local function prepararRey(rey: Model)
	rey:SetAttribute(MisionMinero.ATR_ES_REY, true)
	local base = rey.PrimaryPart or rey:FindFirstChildWhichIsA("BasePart")
	if not base then
		return
	end
	-- El rey esta sentado en alto: el prompt va delante del trono, a la altura del jugador
	local at = Instance.new("Attachment")
	at.Name = "PuntoHablar"
	at.Parent = base
	at.WorldCFrame = rey:GetPivot() * CFrame.new(0, -1.5, -6)
	puntoRey = at
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_REY
	prompt.ActionText = "Hablar"
	prompt.ObjectText = "Duende Rey"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = ALCANCE_PROMPT_REY
	prompt.RequiresLineOfSight = false
	prompt.Parent = at
end

local function prepararEncuentro()
	local herramientas = ServerStorage:WaitForChild("HerramientasMapa", 30)
	local modulo = herramientas and herramientas:WaitForChild("ModeloDuendeEspora", 30)
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[MisionMinero] Falta ServerStorage.HerramientasMapa.ModeloDuendeEspora: no apareceran los duendes")
		return
	end
	ModeloDuendeEspora = require(modulo) :: any
	local bosque = Workspace:WaitForChild("Mushroom Forest", 30)
	local carpeta = bosque and bosque:WaitForChild("DuendesEsporas", 10)
	if not carpeta then
		warn("[MisionMinero] Falta Workspace['Mushroom Forest'].DuendesEsporas (HerramientasMapa.DuendesEsporas)")
		return
	end
	for id, nombre in ipairs(ModeloDuendeEspora.PLANTILLAS) do
		local estatico = carpeta:FindFirstChild(nombre)
		if estatico and estatico:IsA("Model") then
			puntos[id] = { plantilla = estatico:Clone(), cf = estatico:GetPivot() }
			estatico:Destroy()
		else
			warn("[MisionMinero] Falta el guardia " .. nombre .. ": la mision no se puede completar sin el")
		end
	end
	local rey = carpeta:FindFirstChild("DuendeRey")
	if rey and rey:IsA("Model") then
		prepararRey(rey)
	else
		warn("[MisionMinero] Falta el DuendeRey: no se puede reclamar la seta")
	end
	revisarEncuentro()
end

--------------------------------------------------------------------------------
-- Dialogos
--------------------------------------------------------------------------------

type Vigente = { id: string, hasta: number }
local vigente: { [Player]: Vigente } = {}
local ocupado: { [number]: boolean } = {} -- por UserId
local ultimoPrompt: { [Player]: number } = {}

local function dialogo(player: Player, id: string, datos: { [string]: any })
	datos.id = id
	datos.npc = if id == MisionMinero.DIALOGO_REY then "Duende Rey" else "Demoledor"
	vigente[player] = { id = id, hasta = os.clock() + VIGENCIA_DIALOGO }
	AbrirDialogoNPC:FireClient(player, datos)
end

local function cercaDe(player: Player, id: string): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		return false
	end
	if id == MisionMinero.DIALOGO_REY then
		return puntoRey ~= nil and (raiz.Position - (puntoRey :: Attachment).WorldPosition).Magnitude <= ALCANCE_REY
	end
	local npc = npcMinero
	return npc ~= nil and npc.Parent ~= nil and (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_MINERO
end

local OPCION_TIENDA = { id = "tienda", texto = "VER TIENDA" }
local OPCION_CERRAR = { id = "cerrar", texto = "CONTINUAR" }

local function hablarMinero(player: Player, estado: number)
	if estado == ESTADO.Completada then
		abrirTienda(player, "«Gracias por traerme la seta, amigo. Elige lo que quieras.»")
	elseif estado == ESTADO.NoIniciada then
		dialogo(player, MisionMinero.DIALOGO_MINERO, {
			titulo = "La seta robada",
			frase = "«¡Maldita sea mi suerte! Un duende de Mushroom Forest me ha robado la seta con extrañas propiedades que "
				.. "encontré en lo más hondo de la mina. Se la habrá llevado a su rey, que la guarda tras cinco guardias. "
				.. "Hasta que no la recupere no pienso vender ni un clavo. ¿Me la traes?»",
			objetivo = string.format("Derrota a los 5 duendes y trae la seta. Recompensa: abre su tienda, %s · Nivel recomendado: %d", Progresion.textoRecompensa("Demoledor"), Progresion.MISIONES.Demoledor.nivel),
			estado = "NUEVA MISIÓN",
			opciones = {
				{ id = "aceptar", texto = "ACEPTAR MISIÓN" },
				{ id = "rechazar", texto = "AHORA NO" },
				OPCION_TIENDA,
			},
		})
	elseif estado == ESTADO.EnCurso_Caza then
		local n = MisionMinero.contar(mascaraDe(player))
		local quedan = TOTAL - n
		dialogo(player, MisionMinero.DIALOGO_MINERO, {
			titulo = "La seta robada",
			frase = string.format(
				"«%s en pie delante del trono, en Mushroom Forest. Acaba con ellos y ese rey tragón tendrá que escucharte.»",
				if quedan == 1 then "Aún queda 1 duende" else string.format("Aún quedan %d duendes", quedan)
			),
			objetivo = string.format("Objetivo: Duendes de Esporas %d / %d", n, TOTAL),
			estado = "EN CURSO",
			opciones = { OPCION_CERRAR, OPCION_TIENDA },
		})
	elseif estado == ESTADO.ListaParaReclamarSeta then
		dialogo(player, MisionMinero.DIALOGO_MINERO, {
			titulo = "La seta robada",
			frase = "«¿Los cinco? ¡Bien hecho! Pero sigo sin ver mi seta. Vuelve a Mushroom Forest y exígesela al Duende Rey.»",
			objetivo = "Objetivo: habla con el Duende Rey en su trono",
			estado = "EN CURSO",
			opciones = { OPCION_CERRAR, OPCION_TIENDA },
		})
	else
		dialogo(player, MisionMinero.DIALOGO_MINERO, {
			titulo = "La seta robada",
			frase = "«¡Ese olor a colores! La tienes, ¿verdad? Dime que no le has dado un mordisco...»",
			objetivo = "Entrega la Seta misteriosa al Demoledor",
			estado = "MISIÓN CUMPLIDA",
			opciones = {
				{ id = "entregar", texto = "ENTREGAR SETA" },
				{ id = "cerrar", texto = "TODAVÍA NO" },
				OPCION_TIENDA,
			},
		})
	end
end

local function hablarRey(player: Player, estado: number)
	if estado == ESTADO.NoIniciada then
		dialogo(player, MisionMinero.DIALOGO_REY, {
			titulo = "El Duende Rey",
			frase = "«¿Un humano en mi bosque? No tengo nada que darte. Vete antes de que llame a mi guardia.»",
			objetivo = "",
			estado = "",
			boton = "CERRAR",
		})
	elseif estado == ESTADO.EnCurso_Caza then
		local quedan = TOTAL - MisionMinero.contar(mascaraDe(player))
		dialogo(player, MisionMinero.DIALOGO_REY, {
			titulo = "El Duende Rey",
			frase = if quedan == 1
				then "«¿La seta? ¡Es mía! Y todavía me queda un guardia para demostrártelo.»"
				else string.format("«¿La seta? ¡Es mía! Y todavía me quedan %d guardias para demostrártelo.»", quedan),
			objetivo = string.format("Objetivo: Duendes de Esporas %d / %d", TOTAL - quedan, TOTAL),
			estado = "EN CURSO",
			boton = "CERRAR",
		})
	elseif estado == ESTADO.ListaParaReclamarSeta then
		dialogo(player, MisionMinero.DIALOGO_REY, {
			titulo = "El Duende Rey se rinde",
			frase = "«¡Basta, basta! Mi guardia ha caído... Llévate la dichosa seta. Solo quería ver los colores. Te aviso: "
				.. "quien la prueba ve bailar el mundo.»",
			objetivo = "Recibirás: Seta misteriosa",
			estado = "MISIÓN CUMPLIDA",
			opciones = {
				{ id = "reclamar", texto = "RECUPERAR LA SETA" },
				{ id = "cerrar", texto = "AHORA NO" },
			},
		})
	elseif estado == ESTADO.ConSeta_PendienteEntrega then
		dialogo(player, MisionMinero.DIALOGO_REY, {
			titulo = "El Duende Rey",
			frase = "«Ya tienes la seta. Llévasela a tu Demoledor y déjame llorar en paz.»",
			objetivo = "Objetivo: entrega la Seta misteriosa al Demoledor",
			estado = "EN CURSO",
			boton = "CERRAR",
		})
	else
		dialogo(player, MisionMinero.DIALOGO_REY, {
			titulo = "El Duende Rey",
			frase = "«Otra vez tú... Mi guardia vuelve a crecer del suelo, como buenas setas. Entrena con ella si quieres, pero mi "
				.. "trono no se toca.»",
			objetivo = "",
			estado = "MISIÓN COMPLETADA",
			boton = "CERRAR",
		})
	end
end

local function aceptar(player: Player)
	local derrotados = campo(player, MisionMinero.CAMPO_DERROTADOS)
	if not derrotados or estadoDe(player) ~= ESTADO.NoIniciada then
		return
	end
	derrotados.Value = 0
	cambiarEstado(player, ESTADO.EnCurso_Caza)
	Aviso:FireClient(player, "Nueva misión: derrota a los 5 Duendes de Esporas en Mushroom Forest (0 / 5)")
end

local function reclamar(player: Player)
	if estadoDe(player) ~= ESTADO.ListaParaReclamarSeta then
		return
	end
	if not player:FindFirstChildOfClass("Backpack") then
		Aviso:FireClient(player, "No se pudo entregar ahora mismo; vuelve a hablar con el Duende Rey")
		return
	end
	cambiarEstado(player, ESTADO.ConSeta_PendienteEntrega)
	reponer(player)
	Aviso:FireClient(player, "Has recuperado la Seta misteriosa. Llévasela al Demoledor")
end

local function entregar(player: Player)
	if estadoDe(player) ~= ESTADO.ConSeta_PendienteEntrega then
		return
	end
	if not reponer(player) then
		Aviso:FireClient(player, "No llevas la Seta misteriosa encima; vuelve a intentarlo")
		return
	end
	cambiarEstado(player, ESTADO.Completada)
	quitarSeta(player)
	Progresion.pagarMision(player, "Demoledor")
	Aviso:FireClient(player, "¡Misión completada! " .. Progresion.textoRecompensa("Demoledor") .. ". El Demoledor te abre su tienda")
	dialogo(player, MisionMinero.DIALOGO_MINERO, {
		titulo = "Trato hecho",
		frase = "«¡Mi seta! Entera y sin mordiscos... o eso espero. Un trato es un trato: desde hoy mis picos y mis faroles están "
			.. "a tu disposición.»",
		objetivo = "Recompensa: " .. Progresion.textoRecompensa("Demoledor") .. " · Tienda desbloqueada: Pico y Linterna",
		estado = "MISIÓN COMPLETADA",
		opciones = { OPCION_TIENDA, { id = "cerrar", texto = "CERRAR" } },
	})
end

-- Un solo tramite a la vez por jugador
local function conCerrojo(player: Player, accion: () -> ())
	if ocupado[player.UserId] then
		return
	end
	ocupado[player.UserId] = true
	local ok, err = pcall(accion)
	ocupado[player.UserId] = nil
	if not ok then
		warn("[MisionMinero] " .. tostring(err))
	end
end

local function alPrompt(player: Player, id: string)
	local ahora = os.clock()
	if ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT or not cercaDe(player, id) then
		return
	end
	ultimoPrompt[player] = ahora
	conCerrojo(player, function()
		local estado = estadoDe(player)
		if not estado then
			Aviso:FireClient(player, "Tus datos aún se están cargando")
		elseif id == MisionMinero.DIALOGO_REY then
			hablarRey(player, estado)
		else
			hablarMinero(player, estado)
		end
	end)
end

local ACCIONES: { [string]: { [string]: (Player) -> () } } = {
	[MisionMinero.DIALOGO_MINERO] = {
		aceptar = aceptar,
		entregar = entregar,
		tienda = function(player)
			abrirTienda(player, nil)
		end,
	},
	[MisionMinero.DIALOGO_REY] = { reclamar = reclamar },
}

local function alContinuar(player: Player, id: any, opcion: any)
	local acciones = if type(id) == "string" then ACCIONES[id] else nil
	if not acciones then
		return -- dialogo de otro NPC
	end
	local v = vigente[player]
	if not v or v.id ~= id then
		return
	end
	vigente[player] = nil -- cada dialogo admite una sola respuesta
	local accion = if type(opcion) == "string" then acciones[opcion] else nil
	if accion and os.clock() <= v.hasta and cercaDe(player, id) then
		conCerrojo(player, function()
			accion(player)
		end)
	end
end

--------------------------------------------------------------------------------
-- Jugadores
--------------------------------------------------------------------------------

-- Deja el guardado coherente: las partidas antiguas llegan con todo a 0 (NoIniciada)
local function normalizar(player: Player)
	local estado = campo(player, MisionMinero.CAMPO_ESTADO)
	local derrotados = campo(player, MisionMinero.CAMPO_DERROTADOS)
	if not estado or not derrotados then
		warn("[MisionMinero] el Perfil de un jugador no tiene los campos de la mision")
		return
	end
	if estado.Value == ESTADO.NoIniciada then
		derrotados.Value = 0
	elseif estado.Value == ESTADO.EnCurso_Caza then
		if derrotados.Value == MisionMinero.TODOS then
			estado.Value = ESTADO.ListaParaReclamarSeta
		end
	else
		derrotados.Value = MisionMinero.TODOS
	end
end

local iniciados: { [Player]: boolean } = {}

local function alEntrar(player: Player)
	if iniciados[player] then
		return
	end
	iniciados[player] = true

	local function alAparecer(personaje: Model)
		terminarEfecto(player)
		local hum = personaje:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Once(function()
				terminarEfecto(player)
			end)
		end
		-- Roblox puede cambiar la Backpack justo despues de aparecer
		local fin = os.clock() + ObjetosUnicos.GRACIA_REAPARICION
		while os.clock() < fin and player.Parent and player.Character == personaje do
			reponer(player)
			task.wait(0.5)
		end
	end
	player.CharacterAdded:Connect(alAparecer)
	player.CharacterRemoving:Connect(function()
		terminarEfecto(player)
	end)

	while player.Parent and player:GetAttribute("DatosCargados") ~= true do
		player:GetAttributeChangedSignal("DatosCargados"):Wait()
	end
	if not player.Parent then
		return
	end
	normalizar(player)
	publicar(player)
	for _, nombre in ipairs({ MisionMinero.CAMPO_ESTADO, MisionMinero.CAMPO_DERROTADOS }) do
		local v = campo(player, nombre)
		if v then
			v.Changed:Connect(function()
				publicar(player)
			end)
		end
	end
	revisarEncuentro()
	if player.Character then
		alAparecer(player.Character)
	end
end

local function alSalir(player: Player)
	iniciados[player] = nil
	vigente[player] = nil
	ocupado[player.UserId] = nil
	ultimoPrompt[player] = nil
	ultimoUso[player] = nil
	task.delay(1, revisarEncuentro) -- retira los duendes que ya no necesita nadie
end

--------------------------------------------------------------------------------
-- Arranque
--------------------------------------------------------------------------------

local arrancado = false

function MisionMineroService.iniciar(config: Config)
	if arrancado then
		return
	end
	arrancado = true
	npcMinero = config.npcMinero
	abrirTienda = config.abrirTienda

	local npc = npcMinero
	if npc then
		npc:SetAttribute(MisionMinero.ATR_REQUISITO_TIENDA, MisionMinero.CAMPO_ESTADO)
		local prompt = npc:FindFirstChild(PROMPT_MINERO, true)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.ActionText = "Hablar"
			prompt.ObjectText = "Demoledor"
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == PROMPT_MINERO then
			alPrompt(player, MisionMinero.DIALOGO_MINERO)
		elseif prompt.Name == PROMPT_REY then
			alPrompt(player, MisionMinero.DIALOGO_REY)
		end
	end)
	ContinuarDialogoNPC.OnServerEvent:Connect(alContinuar)
	UsarSeta.OnServerEvent:Connect(usarSeta)

	Players.PlayerAdded:Connect(alEntrar)
	Players.PlayerRemoving:Connect(alSalir)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(alEntrar, p)
	end

	task.spawn(prepararEncuentro)
	task.spawn(function()
		while true do
			task.wait(INTERVALO_REVISION)
			revisarEncuentro()
			for _, p in ipairs(Players:GetPlayers()) do
				reponer(p)
			end
		end
	end)
end

return MisionMineroService
