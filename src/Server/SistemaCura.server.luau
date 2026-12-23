--!strict
-- SistemaCura (ServerScriptService, 2026-12-07): el CURA de la iglesia, la mision de los esqueletos del Cementerio,
-- el Libro de los Muertos y el ALTAR de la cruz y la rosa negra.
--
--   * NPC: adopta Workspace.NPC_Cura (o, si no existe, el NPC_Sacerdote importado junto a la iglesia, que se
--     renombra a NPC_Cura) y le asegura el ProximityPrompt "HablarCura" (E) y su cartel dorado.
--   * Mision (Perfil.MisionCura, autoridad del Perfil: EstadisticasJugador), en la ventana DialogoNPC:
--       MisionJineteMago < 4  -> "No tengo nada que decirte ahora mismo."
--       MisionCura 0          -> explica que los no muertos profanan el Cementerio y pide acabar con los 5
--                                esqueletos (3 guerreros y 2 arqueros). ACEPTAR -> MisionCura = 1.
--       MisionCura 1 (< 5/5)  -> recuerda cuantos quedan.
--       MisionCura 1 (5/5)    -> agradece, MisionCura = 2 y entrega el LIBRO DE LOS MUERTOS (objeto unico).
--       MisionCura 2          -> recuerda como usar el libro.
--   * Encuentro: 5 esqueletos (ModeloEsqueleto) en los puntos MapaMedieval.ZonaCementerio.PuntosEsqueletos
--     (Esqueleto1..5, atributo Tipo; 3 guerreros delante y 2 arqueros detras). Cada uno tiene un Id (1..5) y un
--     bit en Perfil.EsqueletosCementerio. Los esqueletos SOLO APARECEN AL ACEPTAR LA MISION (o al volver a entrar
--     un jugador que la tiene a medias: solo los que le faltan, para que no se quede atascada). Nunca reaparecen
--     por tiempo: al morir se marca su bit al que lo remato y a los companeros con la mision que esten cerca, no
--     vuelve (atributo SinReaparicion para SistemaCombate) y, aunque se reinicie el servidor o el jugador vuelva a
--     entrar, no vuelve a aparecer para el. Los que siguen vivos y ya nadie necesita (mision completada o jugador
--     que se fue) se retiran.
--   * Altar (ProximityPrompt "InvocarAltar", tecla E "Invocar", lo coloca HerramientasMapa.ZonaCementerio): solo
--     responde de noche (Lighting.ClockTime >= 20:00 o < 05:30) y con el Libro de los Muertos. Si se cumplen ambas,
--     dispara ServerStorage.EventosCementerio.InvocarJefe (BindableEvent: player, altar) -- gancho para el jefe --
--     con efectos en la cruz y la rosa.
--   * (2026-12-23) El jefe es La Parca (JefeCementerio): de dia o sin el libro el altar castiga (CastigoAltar) y el modo
--     farmeo se gana al DERROTARLA, no al invocarla (EstadoEncuentro). Quien ya la invoco antes de esta fecha lo conserva.
--   * (2026-12-09) MODO FARMEO: en cuanto se dispara InvocarJefe (lo dispare el altar o el futuro sistema del jefe),
--     el Cementerio pasa a modo farmeo PARA ESTE SERVIDOR (atributo ModoFarmeo = true en
--     ServerStorage.EventosCementerio) y se guarda en el Perfil de quien lo invoco (JefeCementerioInvocado = 1): cuando
--     ese jugador entra en cualquier servidor, ese servidor tambien pasa a modo farmeo. En modo farmeo aparecen los 5
--     esqueletos (aunque nadie tenga la mision) SIN SinReaparicion, asi que SistemaCombate los reaparece con normalidad
--     (prototipo y ESPERA_REAPARICION = 12 s, como cualquier enemigo) y se pueden farmear para su botin (BotinEnemigos).
--     Los que ya estaban vivos con SinReaparicion los reaparece este script con la misma espera. La mision no cambia:
--     cada muerte sigue marcando los bits de EsqueletosCementerio de quien la tenga aceptada.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))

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

local NOMBRE_NPC = "NPC_Cura"
local NOMBRE_NPC_IMPORTADO = "NPC_Sacerdote"
local NOMBRE_PROMPT = "HablarCura"
local NOMBRE_PROMPT_ALTAR = "InvocarAltar"
local ID_DIALOGO = "Cura"
local ALCANCE = 18
local ENFRIAMIENTO_PROMPT = 0.5
local VIGENCIA_DIALOGO = 120

local CAMPO_JINETE = "MisionJineteMago"
local CAMPO_MISION = "MisionCura"
local CAMPO_ESQUELETOS = "EsqueletosCementerio"
local JINETE_COMPLETADA = 4
local ACEPTADA = 1
local COMPLETADA = 2

local NOMBRE_LIBRO = "LibroDeLosMuertos"

-- Encuentro
local TOTAL = 5 -- bits 0..4 de Perfil.EsqueletosCementerio (todos = 31)
-- Formacion por defecto (si faltan los puntos del mapa): 3 guerreros delante y 2 arqueros detras
local TIPO_POR_ID = { "EsqueletoGuerrero", "EsqueletoGuerrero", "EsqueletoGuerrero", "EsqueletoArquero", "EsqueletoArquero" }
local RADIO_COMPANEROS = 90 -- studs: jugadores con la mision a esta distancia tambien cuentan la baja
local INTERVALO_REVISION = 5
-- (2026-12-09) Modo farmeo (tras invocar al jefe): reaparicion normal de los esqueletos
local CAMPO_JEFE = "JefeCementerioInvocado"
local ESPERA_REAPARICION = 12 -- igual que SistemaCombate.ESPERA_REAPARICION
local MARGEN_REAPARICION = 8 -- si SistemaCombate no lo ha devuelto en ESPERA + MARGEN, lo crea este script

-- Altar
local NOCHE_DESDE = 20
local NOCHE_HASTA = 5.5
local ENFRIAMIENTO_ALTAR = 20

--------------------------------------------------------------------------------
-- Plantilla del Libro de los Muertos (en memoria)
--------------------------------------------------------------------------------

local plantillaLibro: Tool = Instance.new("Tool")
plantillaLibro.Name = NOMBRE_LIBRO
ModelosEquipo.aplicarLibroDeLosMuertos(plantillaLibro)
plantillaLibro.CanBeDropped = false
ObjetosUnicos.registrarPlantilla(plantillaLibro) -- para el almacen de Paco

--------------------------------------------------------------------------------
-- Perfil
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		return v
	end
	-- Respaldo por si EstadisticasJugador aun no declaraba el campo
	if perfil and player:GetAttribute("DatosCargados") == true then
		local nuevo = Instance.new("IntValue")
		nuevo.Name = nombre
		nuevo.Value = 0
		nuevo.Parent = perfil
		return nuevo
	end
	return nil
end

local function cantidad(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function bitDe(id: number): number
	return bit32.lshift(1, id - 1)
end

local function derrotados(player: Player): number
	local mascara = cantidad(player, CAMPO_ESQUELETOS)
	local n = 0
	for id = 1, TOTAL do
		if bit32.btest(mascara, bitDe(id)) then
			n += 1
		end
	end
	return n
end

local function conMision(player: Player): boolean
	return player.Parent ~= nil and player:GetAttribute("DatosCargados") == true and cantidad(player, CAMPO_MISION) == ACEPTADA
end

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------

local function parteDe(modelo: Model): BasePart?
	for _, nombre in ipairs({ "HumanoidRootPart", "Torso", "UpperTorso", "Head" }) do
		local p = modelo:FindFirstChild(nombre, true)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return modelo.PrimaryPart or modelo:FindFirstChildWhichIsA("BasePart", true)
end

local function asegurarCartel(modelo: Model, parte: BasePart)
	if modelo:FindFirstChildWhichIsA("BillboardGui", true) then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "Cartel"
	bb.Size = UDim2.fromOffset(160, 36)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.MaxDistance = 60
	bb.AlwaysOnTop = false
	bb.Parent = parte
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.Text = "Cura"
	t.TextColor3 = Color3.fromRGB(255, 214, 110)
	t.TextStrokeTransparency = 0.35
	t.TextScaled = true
	t.Parent = bb
end

local function asegurarPrompt(modelo: Model)
	local existente = modelo:FindFirstChild(NOMBRE_PROMPT, true)
	if not existente then
		-- El NPC importado trae un ProximityPrompt generico: se reutiliza
		local generico = modelo:FindFirstChildWhichIsA("ProximityPrompt", true)
		if generico then
			generico.Name = NOMBRE_PROMPT
			existente = generico
		end
	end
	local parte = parteDe(modelo)
	if not existente then
		if not parte then
			warn("[SistemaCura] NPC_Cura no tiene ninguna pieza donde poner el prompt " .. NOMBRE_PROMPT)
			return
		end
		local nuevo = Instance.new("ProximityPrompt")
		nuevo.Name = NOMBRE_PROMPT
		nuevo.Parent = parte
		existente = nuevo
	end
	local prompt = existente :: ProximityPrompt
	prompt.ActionText = "Hablar"
	prompt.ObjectText = "Cura"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	if parte then
		asegurarCartel(modelo, parte)
	end
end

local function prepararNPC(): Model?
	local copias: { Model } = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d.Name == NOMBRE_NPC and d:IsA("Model") then
			table.insert(copias, d)
		end
	end
	if #copias == 0 then
		local importado = Workspace:FindFirstChild(NOMBRE_NPC_IMPORTADO, true)
		if importado and importado:IsA("Model") then
			importado.Name = NOMBRE_NPC
			table.insert(copias, importado)
		end
	end
	local elegido: Model? = nil
	for _, m in ipairs(copias) do
		if not elegido and m:FindFirstChild(NOMBRE_PROMPT, true) then
			elegido = m
		end
	end
	elegido = elegido or copias[1]
	for _, m in ipairs(copias) do
		if m ~= elegido then
			m:Destroy()
		end
	end
	if not elegido then
		warn("[SistemaCura] No hay Workspace.NPC_Cura (ni NPC_Sacerdote): la mision del Cura no estara disponible")
		return nil
	end
	asegurarPrompt(elegido)
	return elegido
end

local npc = prepararNPC()
Workspace.ChildAdded:Connect(function(hijo)
	if (hijo.Name == NOMBRE_NPC or hijo.Name == NOMBRE_NPC_IMPORTADO) and hijo:IsA("Model") and (not npc or not npc.Parent) then
		task.wait(0.2)
		npc = prepararNPC()
	end
end)

local function cercaDelCura(player: Player): boolean
	local modelo = npc
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not modelo or not modelo.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	local parte = parteDe(modelo)
	local punto = if parte then parte.Position else modelo:GetPivot().Position
	return (raiz.Position - punto).Magnitude <= ALCANCE
end

--------------------------------------------------------------------------------
-- Libro de los Muertos
--------------------------------------------------------------------------------

local function tieneLibro(player: Player): boolean
	return ObjetosUnicos.sincronizar(player, NOMBRE_LIBRO)
end

-- Entrega (o reentrega) el libro a quien completo la mision. No lo da si esta guardado en el almacen.
local function darLibro(player: Player): boolean
	local marca = ObjetosUnicos.marcaDe(player, NOMBRE_LIBRO)
	if not marca then
		return false
	end
	if marca.Value == ObjetosUnicos.EN_ALMACEN then
		return true
	end
	marca.Value = 1
	local tool = ObjetosUnicos.entregar(player, plantillaLibro)
	ObjetosUnicos.quitarDuplicados(player, NOMBRE_LIBRO)
	return tool ~= nil or ObjetosUnicos.buscarTool(player, NOMBRE_LIBRO) ~= nil
end

--------------------------------------------------------------------------------
-- Encuentro de los esqueletos
--------------------------------------------------------------------------------

local ModeloEsqueleto: any = nil
do
	local herramientas = ServerStorage:WaitForChild("HerramientasMapa", 30)
	local modulo = herramientas and herramientas:WaitForChild("ModeloEsqueleto", 30)
	if modulo and modulo:IsA("ModuleScript") then
		local ok, m = pcall(require, modulo)
		if ok then
			ModeloEsqueleto = m
		else
			warn("[SistemaCura] ModeloEsqueleto: " .. tostring(m))
		end
	else
		warn("[SistemaCura] Falta ServerStorage.HerramientasMapa.ModeloEsqueleto: no apareceran los esqueletos")
	end
end

type Punto = { id: number, tipo: string, cf: CFrame }

-- Puntos del mapa (HerramientasMapa.ZonaCementerio): Parts "Esqueleto1..5" con atributo Tipo, mirando al frente
local function puntosEsqueletos(): { Punto }
	local lista: { Punto } = {}
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local zona = mapa and mapa:FindFirstChild("ZonaCementerio")
	local carpeta = zona and zona:FindFirstChild("PuntosEsqueletos", true)
	if not carpeta then
		return lista
	end
	for id = 1, TOTAL do
		local p = carpeta:FindFirstChild("Esqueleto" .. id)
		if p and p:IsA("BasePart") then
			local tipo = p:GetAttribute("Tipo")
			local cf = p.CFrame
			-- punto del suelo bajo el marcador, mirando a su LookVector horizontal
			local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
			look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
			local suelo = Vector3.new(cf.Position.X, cf.Position.Y - p.Size.Y / 2, cf.Position.Z)
			table.insert(lista, {
				id = id,
				tipo = if type(tipo) == "string" then tipo else TIPO_POR_ID[id],
				cf = CFrame.lookAt(suelo, suelo + look),
			})
		end
	end
	return lista
end

local vivos: { [number]: Model } = {}
local creando: { [number]: boolean } = {}
local revisar: () -> ()
-- (2026-12-09) Modo farmeo del servidor y reapariciones en curso (id -> os.clock() de la muerte)
local modoFarmeo = false
local encuentroActivo = false -- (2026-12-23) La Parca esta en la arena
local pendientes: { [number]: number } = {}

local function puntoPorId(id: number): Punto?
	for _, p in ipairs(puntosEsqueletos()) do
		if p.id == id then
			return p
		end
	end
	return nil
end

local function plantillaDe(tipo: string): Model?
	local carpeta = ServerStorage:FindFirstChild("PlantillasEnemigos")
	local p = carpeta and carpeta:FindFirstChild(tipo)
	return if p and p:IsA("Model") then p else nil
end

-- Algun jugador conectado con la mision aceptada que aun no ha derrotado al esqueleto `id`
local function necesitado(id: number): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		if conMision(plr) and not bit32.btest(cantidad(plr, CAMPO_ESQUELETOS), bitDe(id)) then
			return true
		end
	end
	return false
end

local crearEsqueleto: (punto: Punto) -> ()

local function alMorir(id: number, modelo: Model)
	if vivos[id] == modelo then
		vivos[id] = nil
	end
	-- (2026-12-09) Modo farmeo: vuelve a aparecer. Sin SinReaparicion lo devuelve SistemaCombate (ESPERA_REAPARICION)
	-- y aqui solo se vigila; con SinReaparicion (creado antes de invocar al jefe) lo crea este script.
	if modoFarmeo then
		local sinReaparicion = modelo:GetAttribute("SinReaparicion") == true
		local marca = os.clock()
		pendientes[id] = marca
		task.delay(if sinReaparicion then ESPERA_REAPARICION else ESPERA_REAPARICION + MARGEN_REAPARICION, function()
			if pendientes[id] ~= marca then
				return -- ya reaparecio (o volvio a morir y hay otra espera en curso)
			end
			pendientes[id] = nil
			if modoFarmeo and not vivos[id] then
				local punto = puntoPorId(id)
				if punto then
					crearEsqueleto(punto)
				end
			end
		end)
	end
	local raiz = modelo.PrimaryPart
	local pos = if raiz then raiz.Position else modelo:GetPivot().Position
	local idAtacante = modelo:GetAttribute("UltimoAtacante")
	local acreditados = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if conMision(plr) then
			local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			local esAtacante = type(idAtacante) == "number" and plr.UserId == idAtacante
			local cerca = r ~= nil and r:IsA("BasePart") and (r.Position - pos).Magnitude <= RADIO_COMPANEROS
			if esAtacante or cerca then
				local v = valorPerfil(plr, CAMPO_ESQUELETOS)
				if v and not bit32.btest(v.Value, bitDe(id)) then
					v.Value = bit32.bor(v.Value, bitDe(id))
					acreditados += 1
					local n = derrotados(plr)
					Aviso:FireClient(
						plr,
						if n >= TOTAL
							then "¡Cementerio purificado! Vuelve con el Cura de la iglesia"
							else string.format("Esqueletos del Cementerio: %d / %d", n, TOTAL)
					)
				end
			end
		end
	end
	task.delay(1, revisar)
end

-- Sigue a un esqueleto del Cementerio vivo (creado aqui o devuelto por la reaparicion de SistemaCombate)
local function seguirEsqueleto(id: number, modelo: Model)
	vivos[id] = modelo
	pendientes[id] = nil
	local hum = modelo:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Died:Connect(function()
			alMorir(id, modelo)
		end)
	end
	modelo.AncestryChanged:Connect(function()
		if not modelo:IsDescendantOf(Workspace) and vivos[id] == modelo then
			vivos[id] = nil
		end
	end)
end

crearEsqueleto = function(punto: Punto)
	if not ModeloEsqueleto or creando[punto.id] or vivos[punto.id] or encuentroActivo then
		return
	end
	local plantilla = plantillaDe(punto.tipo)
	if not plantilla then
		warn("[SistemaCura] Falta ServerStorage.PlantillasEnemigos." .. punto.tipo .. ": no aparece el esqueleto " .. punto.id)
		return
	end
	creando[punto.id] = true
	local ok, resultado = pcall(function(): Model
		local almacen = Instance.new("Folder")
		local modelo: Model
		if ModeloEsqueleto.esPlantilla(plantilla) then
			modelo = ModeloEsqueleto.crear(almacen, plantilla, punto.cf, punto.tipo)
		else
			-- Plantilla ya convertida (con Humanoid): se clona tal cual
			modelo = plantilla:Clone()
			modelo:PivotTo(punto.cf * CFrame.new(0, modelo:GetExtentsSize().Y / 2, 0))
			modelo.Parent = almacen
		end
		modelo.Name = punto.tipo
		modelo:SetAttribute("TipoEnemigo", punto.tipo)
		-- (2026-12-09) En modo farmeo SistemaCombate lo reaparece con normalidad (sin SinReaparicion)
		modelo:SetAttribute("SinReaparicion", if modoFarmeo then nil else true)
		modelo:SetAttribute("EsqueletoCementerio", punto.id)
		modelo.Parent = Workspace
		almacen:Destroy()
		return modelo
	end)
	creando[punto.id] = nil
	if not ok then
		warn("[SistemaCura] no se pudo crear el esqueleto " .. punto.id .. ": " .. tostring(resultado))
		return
	end
	seguirEsqueleto(punto.id, resultado)
end

-- (2026-12-09) Reaparicion de SistemaCombate (modo farmeo): el clon nuevo llega a Workspace con el mismo
-- EsqueletoCementerio; se adopta para seguir contando las bajas de la mision y no duplicarlo.
Workspace.ChildAdded:Connect(function(hijo)
	if not hijo:IsA("Model") then
		return
	end
	local id = hijo:GetAttribute("EsqueletoCementerio")
	if type(id) ~= "number" or creando[id] or vivos[id] == hijo then
		return
	end
	if encuentroActivo then
		task.defer(function()
			hijo:Destroy() -- reaparicion pendiente de antes del combate con La Parca
		end)
		return
	end
	local anterior = vivos[id]
	if anterior and anterior.Parent and anterior:GetAttribute("Muerto") ~= true then
		-- Ya hay uno vivo en ese punto (no deberia pasar): se retira el clon sobrante
		task.defer(function()
			hijo:Destroy()
		end)
		return
	end
	seguirEsqueleto(id, hijo)
end)

-- Nadie cerca del esqueleto (para retirarlo sin que desaparezca delante de alguien)
local function nadieCerca(modelo: Model, radio: number): boolean
	local pos = modelo:GetPivot().Position
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") and (r.Position - pos).Magnitude <= radio then
			return false
		end
	end
	return true
end

-- Hace aparecer los esqueletos que le faltan a `player` (solo al ACEPTAR la mision o al volver a entrar con ella a
-- medias). Nunca por tiempo: un esqueleto muerto no vuelve a aparecer mientras nadie acepte o retome la mision.
local function aparecerPara(player: Player)
	if not conMision(player) then
		return
	end
	local mascara = cantidad(player, CAMPO_ESQUELETOS)
	for _, punto in ipairs(puntosEsqueletos()) do
		-- (2026-12-09) Tampoco si ya esta reapareciendo (modo farmeo)
		if not bit32.btest(mascara, bitDe(punto.id)) and not vivos[punto.id] and not pendientes[punto.id] then
			crearEsqueleto(punto)
		end
	end
end

-- Revision periodica: solo RETIRA los esqueletos vivos que ya nadie necesita (mision completada o el jugador se fue)
revisar = function()
	if modoFarmeo then
		return -- (2026-12-09) tras invocar al jefe se quedan siempre (se farmean)
	end
	for id, vivo in pairs(vivos) do
		if not necesitado(id) and vivo.Parent and vivo:GetAttribute("Muerto") ~= true and nadieCerca(vivo, 60) then
			-- Ya nadie lo necesita (la mision se completo o el jugador se fue): se retira
			vivos[id] = nil
			vivo:Destroy()
		end
	end
end

task.spawn(function()
	while true do
		task.wait(INTERVALO_REVISION)
		local ok, err = pcall(revisar)
		if not ok then
			warn("[SistemaCura] revision del encuentro: " .. tostring(err))
		end
	end
end)

--------------------------------------------------------------------------------
-- Dialogo
--------------------------------------------------------------------------------

local dialogoHasta: { [Player]: number } = {}
local ocupado: { [Player]: boolean } = {}
local ultimoPrompt: { [Player]: number } = {}

local function dialogo(player: Player, datos: { [string]: any })
	datos.id = ID_DIALOGO
	datos.npc = "Cura"
	dialogoHasta[player] = os.clock() + VIGENCIA_DIALOGO
	AbrirDialogoNPC:FireClient(player, datos)
end

local FRASE_ENCARGO = "«Gracias a Dios que has venido. Algo impío se ha despertado en el viejo Cementerio, al este, pasado "
	.. "el río: los muertos ya no descansan. Esqueletos de antiguos guerreros del norte, con hacha, escudo y "
	.. "arco, profanan las tumbas cada noche y nadie del pueblo se atreve a acercarse. Acaba con los cinco: tres "
	.. "guerreros y dos arqueros. Devuélveles el descanso y te confiaré algo que he guardado durante años.»"

local function hablar(player: Player)
	local jinete = valorPerfil(player, CAMPO_JINETE)
	local mision = valorPerfil(player, CAMPO_MISION)
	local esqueletos = valorPerfil(player, CAMPO_ESQUELETOS)
	if player:GetAttribute("DatosCargados") ~= true or not jinete or not mision or not esqueletos then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return
	end

	-- Estado 0: aun no ha terminado la mision del Jinete y el Mago
	if jinete.Value < JINETE_COMPLETADA then
		dialogo(player, {
			titulo = "El Cura",
			frase = "No tengo nada que decirte ahora mismo.",
			objetivo = "Quizá más adelante, cuando el Caballero Jinete y el Mago Alfredo hayan hecho las paces",
			estado = "",
			boton = "CERRAR",
		})
		return
	end

	if mision.Value < ACEPTADA then
		-- Estado 1: encargo con ACEPTAR / AHORA NO
		dialogo(player, {
			titulo = "Los muertos no descansan",
			frase = FRASE_ENCARGO,
			objetivo = string.format("Misión: derrota a los 5 esqueletos del Cementerio (3 guerreros y 2 arqueros) · Nivel recomendado: %d", Progresion.MISIONES.Cura.nivel),
			estado = "NUEVA MISIÓN",
			opciones = {
				{ id = "aceptar", texto = "ACEPTAR MISIÓN" },
				{ id = "rechazar", texto = "AHORA NO" },
			},
		})
		return
	end

	if mision.Value == ACEPTADA then
		local n = derrotados(player)
		if n >= TOTAL then
			-- Estado 3: mision cumplida -> recompensa (mismo frame: marca, mision y entrega)
			mision.Value = COMPLETADA
			Progresion.pagarMision(player, "Cura")
			local entregado = darLibro(player)
			dialogo(player, {
				titulo = "El descanso de los muertos",
				frase = "«Los cinco han caído… Puedo sentir la paz volviendo a las tumbas. Toma: este es el Libro de los "
					.. "Muertos. Lo he custodiado en la sacristía durante años, temiendo el día en que hiciera falta. "
					.. "Llévalo de noche al altar de la cruz y la rosa negra del Cementerio. Que Dios te acompañe.»",
				objetivo = if entregado
					then "Recompensa: Libro de los Muertos (en tu mochila [B]), " .. Progresion.textoRecompensa("Cura")
					else "Recompensa: Libro de los Muertos (te llegará al reaparecer), " .. Progresion.textoRecompensa("Cura"),
				estado = "MISIÓN CUMPLIDA",
				boton = "CONTINUAR",
			})
			return
		end
		-- Estado 2: en curso
		local quedan = TOTAL - n
		dialogo(player, {
			titulo = "Los muertos no descansan",
			frase = string.format(
				"«Aún quedan %d %s en pie en el Cementerio. No te confíes: los guerreros se cubren con el escudo y los arqueros disparan desde lejos.»",
				quedan,
				if quedan == 1 then "esqueleto" else "esqueletos"
			),
			objetivo = string.format("Objetivo: esqueletos del Cementerio %d / %d", n, TOTAL),
			estado = "EN CURSO",
			boton = "CONTINUAR",
		})
		return
	end

	-- Completada: recordatorio (y reentrega del libro si hiciera falta)
	if not tieneLibro(player) then
		darLibro(player)
	end
	dialogo(player, {
		titulo = "El Libro de los Muertos",
		frase = "«Las tumbas descansan gracias a ti. Recuerda: el libro solo despierta de noche, ante el altar de la cruz y la rosa negra del Cementerio. Ten cuidado con lo que invoques.»",
		objetivo = "",
		estado = "MISIÓN COMPLETADA",
		boton = "CONTINUAR",
	})
end

local function aceptar(player: Player)
	local jinete = valorPerfil(player, CAMPO_JINETE)
	local mision = valorPerfil(player, CAMPO_MISION)
	local esqueletos = valorPerfil(player, CAMPO_ESQUELETOS)
	if not jinete or not mision or not esqueletos or jinete.Value < JINETE_COMPLETADA or mision.Value ~= 0 then
		return
	end
	mision.Value = ACEPTADA
	esqueletos.Value = 0
	Aviso:FireClient(player, "Nueva misión: derrota a los 5 esqueletos del Cementerio (0 / 5)")
	-- Al aceptar se levantan los esqueletos en el Cementerio (unica vez que aparecen)
	task.defer(aparecerPara, player)
end

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= NOMBRE_PROMPT then
		return
	end
	local modelo = prompt:FindFirstAncestor(NOMBRE_NPC)
	if not modelo or (npc and modelo ~= npc) then
		return
	end
	local ahora = os.clock()
	if ocupado[player] or ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT then
		return
	end
	ultimoPrompt[player] = ahora
	if not cercaDelCura(player) then
		return
	end
	ocupado[player] = true
	local ok, err = pcall(hablar, player)
	ocupado[player] = nil
	if not ok then
		warn("[SistemaCura] error al hablar con el Cura: " .. tostring(err))
	end
end)

ContinuarDialogoNPC.OnServerEvent:Connect(function(player: Player, id: any, opcion: any)
	if id ~= ID_DIALOGO then
		return
	end
	local vigente = dialogoHasta[player]
	dialogoHasta[player] = nil
	if not vigente or os.clock() > vigente or ocupado[player] or not cercaDelCura(player) then
		return
	end
	if opcion == "aceptar" then
		ocupado[player] = true
		local ok, err = pcall(aceptar, player)
		ocupado[player] = nil
		if not ok then
			warn("[SistemaCura] error al aceptar la mision: " .. tostring(err))
		end
	end
end)

--------------------------------------------------------------------------------
-- Altar de la cruz y la rosa negra
--------------------------------------------------------------------------------

local eventos = ServerStorage:FindFirstChild("EventosCementerio")
if not eventos then
	eventos = Instance.new("Folder")
	eventos.Name = "EventosCementerio"
	eventos.Parent = ServerStorage
end
local InvocarJefe = (eventos :: Instance):FindFirstChild("InvocarJefe") :: BindableEvent?
if not InvocarJefe then
	local b = Instance.new("BindableEvent")
	b.Name = "InvocarJefe"
	b.Parent = eventos
	InvocarJefe = b
end

-- (2026-12-09) Modo farmeo del Cementerio para este servidor: aparecen los esqueletos que falten y, desde ahora,
-- reaparecen con normalidad. Idempotente.
local function activarFarmeo(motivo: string)
	if modoFarmeo then
		return
	end
	modoFarmeo = true
	if encuentroActivo then
		return -- saldran al acabar el combate con La Parca
	end
	;(eventos :: Instance):SetAttribute("ModoFarmeo", true)
	print("[SistemaCura] Cementerio en modo farmeo (" .. motivo .. "): los esqueletos reaparecen con normalidad")
	for _, punto in ipairs(puntosEsqueletos()) do
		if not vivos[punto.id] and not pendientes[punto.id] then
			crearEsqueleto(punto)
		end
	end
end

local function asegurarEvento(nombre: string): BindableEvent
	local existente = (eventos :: Instance):FindFirstChild(nombre)
	if existente and existente:IsA("BindableEvent") then
		return existente
	end
	local b = Instance.new("BindableEvent")
	b.Name = nombre
	b.Parent = eventos
	return b
end
local CastigoAltar = asegurarEvento("CastigoAltar") -- (player, motivo): lo ejecuta JefeCementerio
local EstadoEncuentro = asegurarEvento("EstadoEncuentro") -- (activo, victoria, participantes): lo dispara JefeCementerio

-- (2026-12-23) Encuentro de La Parca. Mientras dura no hay esqueletos en la arena; al terminar vuelven los que tocaban.
-- Con la victoria, los participantes quedan marcados (JefeCementerioInvocado = 1) y el servidor pasa a modo farmeo. Si se
-- pierde, el Cementerio queda como estaba.
EstadoEncuentro.Event:Connect(function(activo: any, victoria: any, participantes: any)
	encuentroActivo = activo == true
	if encuentroActivo then
		for id, modelo in pairs(table.clone(vivos)) do
			vivos[id] = nil
			modelo:Destroy()
		end
		table.clear(pendientes)
		return
	end
	if victoria == true then
		for _, plr in ipairs((participantes or {}) :: { Player }) do
			local marca = valorPerfil(plr, CAMPO_JEFE)
			if marca and marca.Value < 1 then
				marca.Value = 1
			end
		end
		activarFarmeo("La Parca derrotada")
	end
	if modoFarmeo then
		for _, punto in ipairs(puntosEsqueletos()) do
			if not vivos[punto.id] and not pendientes[punto.id] then
				crearEsqueleto(punto)
			end
		end
	else
		for _, plr in ipairs(Players:GetPlayers()) do
			aparecerPara(plr)
		end
	end
end)

local function esDeNoche(): boolean
	local h = Lighting.ClockTime
	return h >= NOCHE_DESDE or h < NOCHE_HASTA
end

local ultimoRitual = 0
local ultimoAvisoAltar: { [Player]: number } = {}

local function piezasAltar(altar: Instance, prefijo: string): { BasePart }
	local lista: { BasePart } = {}
	for _, d in ipairs(altar:GetDescendants()) do
		if d:IsA("BasePart") and string.sub(d.Name, 1, #prefijo) == prefijo then
			table.insert(lista, d)
		end
	end
	return lista
end

-- Efectos del ritual: la cruz se tine de rojo sangre y brilla, la rosa suelta petalos negros y humo, el anillo de
-- runas se enciende, retumba un trueno. Todo vuelve a su estado en ~6 s.
local function efectosRitual(altar: Instance, centro: Vector3)
	local cruz = piezasAltar(altar, "Cruz")
	local rosa = piezasAltar(altar, "Rosa")
	-- el anillo de runas es del modelo del cementerio (hermano del altar en MapaMedieval.ZonaCementerio)
	local runas = piezasAltar(altar.Parent or altar, "Luz_Runas")
	local colorSangre = Color3.fromRGB(170, 18, 24)
	for _, p in ipairs(cruz) do
		local color, material = p.Color, p.Material
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(60, 6, 10)
		TweenService:Create(p, TweenInfo.new(1.2), { Color = colorSangre }):Play()
		task.delay(6, function()
			if p.Parent then
				p.Material = material
				TweenService:Create(p, TweenInfo.new(1.5), { Color = color }):Play()
			end
		end)
	end
	for _, p in ipairs(runas) do
		local color, material = p.Color, p.Material
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(150, 60, 220)
		task.delay(6, function()
			if p.Parent then
				p.Material = material
				p.Color = color
			end
		end)
	end
	local base = Instance.new("Part")
	base.Name = "EfectoRitual"
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.CanTouch = false
	base.Transparency = 1
	base.Size = Vector3.new(1, 1, 1)
	base.CFrame = CFrame.new(centro)
	base.Parent = Workspace
	Debris:AddItem(base, 9)
	local luz = Instance.new("PointLight")
	luz.Color = colorSangre
	luz.Brightness = 0
	luz.Range = 28
	luz.Shadows = true
	luz.Parent = base
	TweenService:Create(luz, TweenInfo.new(1.2), { Brightness = 4 }):Play()
	task.delay(5.5, function()
		if luz.Parent then
			TweenService:Create(luz, TweenInfo.new(1.5), { Brightness = 0 }):Play()
		end
	end)
	local origenRosa = if #rosa > 0 then rosa[1] else base
	local petalos = Instance.new("ParticleEmitter")
	petalos.Name = "PetalosNegros"
	petalos.Color = ColorSequence.new(Color3.fromRGB(20, 6, 10), Color3.fromRGB(60, 8, 16))
	petalos.LightInfluence = 1
	petalos.Rate = 0
	petalos.Lifetime = NumberRange.new(2, 3.5)
	petalos.Speed = NumberRange.new(3, 7)
	petalos.SpreadAngle = Vector2.new(60, 60)
	petalos.Acceleration = Vector3.new(0, 2, 0)
	petalos.Drag = 1.5
	petalos.Rotation = NumberRange.new(0, 360)
	petalos.RotSpeed = NumberRange.new(-180, 180)
	petalos.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.1) })
	petalos.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) })
	petalos.Parent = origenRosa
	petalos:Emit(60)
	Debris:AddItem(petalos, 5)
	local humo = Instance.new("ParticleEmitter")
	humo.Name = "HumoRitual"
	humo.Color = ColorSequence.new(Color3.fromRGB(90, 20, 30), Color3.fromRGB(20, 10, 20))
	humo.Rate = 30
	humo.Lifetime = NumberRange.new(2, 3)
	humo.Speed = NumberRange.new(1, 3)
	humo.SpreadAngle = Vector2.new(180, 30)
	humo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
	humo.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	humo.Parent = base
	task.delay(4.5, function()
		humo.Enabled = false
	end)
	local trueno = Instance.new("Sound")
	trueno.SoundId = "rbxassetid://9118617342" -- "Rock Impact Large Hit Scrape 1": retumbo grave
	trueno.Volume = 1
	trueno.PlaybackSpeed = 0.55
	trueno.RollOffMaxDistance = 220
	trueno.Parent = base
	trueno:Play()
end

local function invocarEnAltar(player: Player, prompt: ProximityPrompt)
	local ahora = os.clock()
	if ahora - (ultimoAvisoAltar[player] or 0) < 0.8 then
		return
	end
	ultimoAvisoAltar[player] = ahora
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local parte = prompt.Parent
	if not raiz or not raiz:IsA("BasePart") or not parte or not parte:IsA("BasePart") then
		return
	end
	if (raiz.Position - parte.Position).Magnitude > prompt.MaxActivationDistance + 6 then
		return
	end
	if player:GetAttribute("DatosCargados") ~= true then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return
	end
	if encuentroActivo then
		Aviso:FireClient(player, "La Parca ya ha respondido a la llamada")
		return
	end
	-- (2026-12-23) Llamar a La Parca de dia o sin el libro se paga con la vida (JefeCementerio)
	if not esDeNoche() then
		CastigoAltar:Fire(player, "de dia")
		return
	end
	if not tieneLibro(player) or ObjetosUnicos.enAlmacen(player, NOMBRE_LIBRO) then
		CastigoAltar:Fire(player, "sin libro")
		return
	end
	if ahora - ultimoRitual < ENFRIAMIENTO_ALTAR then
		Aviso:FireClient(player, "El altar aún arde con el último ritual...")
		return
	end
	ultimoRitual = ahora
	local altar = prompt:FindFirstAncestorWhichIsA("Model") or parte
	Aviso:FireClient(player, "El Libro de los Muertos se abre solo... algo despierta bajo el Cementerio")
	efectosRitual(altar, parte.Position)
	-- Gancho para el jefe: (player, altar)
	if InvocarJefe then
		InvocarJefe:Fire(player, altar)
	end
end

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= NOMBRE_PROMPT_ALTAR then
		return
	end
	local ok, err = pcall(invocarEnAltar, player, prompt)
	if not ok then
		warn("[SistemaCura] error en el altar: " .. tostring(err))
	end
end)

--------------------------------------------------------------------------------
-- Jugadores: reentrega del libro y encuentro
--------------------------------------------------------------------------------

local function reponer(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	if cantidad(player, CAMPO_MISION) >= COMPLETADA then
		local marca = ObjetosUnicos.marcaDe(player, NOMBRE_LIBRO)
		if marca and marca.Value ~= ObjetosUnicos.EN_ALMACEN then
			-- Recompensa de mision: si la marca se perdio, se restaura (no se puede volver a conseguir de otra forma)
			if marca.Value < 1 then
				marca.Value = 1
			end
			ObjetosUnicos.entregar(player, plantillaLibro)
		end
	end
	ObjetosUnicos.quitarDuplicados(player, NOMBRE_LIBRO)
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
	-- Vuelve con la mision a medias: aparecen solo los esqueletos que aun no ha derrotado
	task.defer(aparecerPara, player)
	-- (2026-12-09) Ya invoco al jefe alguna vez: este servidor pasa a modo farmeo
	if player:GetAttribute("DatosCargados") == true and cantidad(player, CAMPO_JEFE) >= 1 then
		task.defer(activarFarmeo, "entra " .. player.Name .. ", que ya invoco al jefe")
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

Players.PlayerRemoving:Connect(function(player)
	ocupado[player] = nil
	ultimoPrompt[player] = nil
	dialogoHasta[player] = nil
	ultimoAvisoAltar[player] = nil
	task.delay(1, revisar)
end)
