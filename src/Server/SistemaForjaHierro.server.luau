--!strict
-- SistemaForjaHierro (2026-12-01): fundicion de hierro y forja de armadura de hierro en la HERRERIA de la plaza.
--
--   * HORNO (fragua, pieza MapaMedieval.Herreria.BrasasFragua): ProximityPrompt "FundirHierro" [E] (mantener
--     0.6 s). Cada uso cambia 1 Perfil.Hierro + 1 Perfil.Carbon por 1 Perfil.LingoteHierro. Validado aqui:
--     datos cargados, a <= ArmaduraHierro.ALCANCE_HORNO studs de la fragua, enfriamiento por jugador,
--     cerrojo y materiales suficientes; el cobro y la entrega son atomicos (mismo frame, sin yields). Si faltan
--     materiales se avisa de cuanto falta. Efecto: llamarada en la fragua, chispas, sonido y un lingote
--     incandescente que se enfria sobre la repisa (solo decoracion, sin colision).
--   * YUNQUE (pieza MapaMedieval.Herreria.YunqueMesa): ProximityPrompt "ForjarHierro" [E] -> AbrirForjaHierro
--     (servidor -> cliente) con el catalogo; la ventana es StarterGui.ForjaHierro. ForjarHierro(id) (cliente ->
--     servidor) forja una pieza del set de hierro siguiendo EXACTAMENTE el patron de la armadura de cuarzo
--     (SistemaPicapedrero): datos cargados, a <= ALCANCE_YUNQUE del yunque, pieza valida, que NO la posea
--     (ObjetosUnicos.sincronizar) y Lingotes suficientes; cobra, pone la marca (TieneCascoHierro...) y entrega
--     la Tool (sin Handle; atributos TipoArmadura, Defensa, Material = "Hierro"), que SistemaInventario lleva a
--     su ranura A1/A2/A3 si esta libre. Si no se puede entregar devuelve los lingotes.
--     Costes y Defensa (ArmaduraHierro): Casco 15 (+5), Coraza 25 (+8), Perneras 10 (+3) Lingotes.
--     PROGRESION: cada pieza de hierro queda BLOQUEADA hasta tener su equivalente de cuarzo (Casco de Cuarzo,
--     Coraza de Cuarzo, Perneras de Cuarzo; ArmaduraHierro.requisitos), validado aqui y mostrado en la ventana.
--   * Compra unica mientras se posea: borrar/perder la pieza pone la marca a 0 (SistemaInventario /
--     ObjetosUnicos) y el yunque la vuelve a ofrecer. Reentrega al reaparecer (solo si Roblox recrea la
--     Backpack), igual que el cuarzo. La pieza puesta la VISTE SistemaPicapedrero (un unico sistema para el
--     personaje y la ropa por capas) y la Defensa la calcula SistemaInventario (DefensaArmadura).
--   * API de servidor ServerStorage.EventosForja (BindableFunction FundirHierro(player) y AbrirYunque(player)):
--     mismo codigo y validaciones que los prompts; para pruebas y para futuras misiones/NPC.
--   * Los prompts se crean en runtime sobre piezas del mapa (no se guardan en el place) y se recrean si el
--     mapa se reconstruye. El "Hablar" del Herrero sigue en su NPC: con Exclusivity = OnePerButton Roblox
--     muestra solo el prompt [E] mas cercano (NPC, yunque o fragua).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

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

local AbrirForjaHierro = asegurarRemote("AbrirForjaHierro")
local ForjarHierro = asegurarRemote("ForjarHierro")
local Aviso = asegurarRemote("Aviso")

local NOMBRE_PROMPT_HORNO = "FundirHierro"
local NOMBRE_PROMPT_YUNQUE = "ForjarHierro"
local PIEZAS_HORNO = { "BrasasFragua", "CarbonLecho", "FraguaNucleo" }
local PIEZAS_YUNQUE = { "YunqueSuperficie", "YunqueMesa" }
local ENFRIAMIENTO_FUNDIR = 0.5
local ENFRIAMIENTO_PROMPT = 0.6
local ENFRIAMIENTO_FORJA = 0.5
local CARPETA_INVENTARIO = "InventarioDatos"

local SONIDO_YUNQUE = "rbxassetid://9119072660" -- "Shield Clang As Hit Metal Sword" (ProSoundEffects)
local SONIDO_FUNDIR = "rbxassetid://9118612665" -- "Rock Impact 7" (grave: el lingote cae en el molde)

--------------------------------------------------------------------------------
-- Plantillas de las piezas (Tools sin Handle, en memoria)
--------------------------------------------------------------------------------

local PLANTILLAS: { [string]: Tool } = {}
for _, nombre in ipairs(ArmaduraHierro.ORDEN) do
	local def = ArmaduraHierro.PIEZAS[nombre]
	local tool = Instance.new("Tool")
	tool.Name = def.nombre
	tool.ToolTip = def.visible
	ModelosEquipo.aplicarArmaduraHierro(tool, def.tipo) -- RequiresHandle = false, CanBeDropped = false
	tool:SetAttribute("TipoArmadura", def.tipo)
	tool:SetAttribute("Defensa", def.defensa)
	tool:SetAttribute("Material", ArmaduraHierro.MATERIAL_ARMADURA)
	PLANTILLAS[nombre] = tool
	ObjetosUnicos.registrarPlantilla(tool) -- (2026-12-06) para el almacen de Paco
end

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	if not perfil then
		return nil
	end
	local v = perfil:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		return v
	end
	-- Respaldo por si EstadisticasJugador aun no declaraba el campo (no deberia pasar)
	local nuevo = Instance.new("IntValue")
	nuevo.Name = nombre
	nuevo.Value = 0
	nuevo.Parent = perfil
	return nuevo
end

local function cantidad(player: Player, nombre: string): number
	local v = valorPerfil(player, nombre)
	return if v then v.Value else 0
end

local function raizDe(player: Player): BasePart?
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	return raiz
end

local function cerca(player: Player, pieza: BasePart?, alcance: number): boolean
	local raiz = raizDe(player)
	if not raiz or not pieza or not pieza.Parent then
		return false
	end
	return (raiz.Position - pieza.Position).Magnitude <= alcance
end

local function sonido(padre: BasePart, id: string, volumen: number, tono: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = tono
	s.RollOffMaxDistance = 70
	s.Parent = padre
	s:Play()
	Debris:AddItem(s, 3)
end

-- Emisor de chispas reutilizable en un Attachment de la pieza
local function chispas(pieza: BasePart, nombre: string, offset: Vector3): ParticleEmitter
	local at = pieza:FindFirstChild(nombre)
	if not at or not at:IsA("Attachment") then
		local nuevo = Instance.new("Attachment")
		nuevo.Name = nombre
		nuevo.Position = offset
		nuevo.Parent = pieza
		at = nuevo
	end
	local e = (at :: Attachment):FindFirstChildOfClass("ParticleEmitter")
	if e then
		return e
	end
	local em = Instance.new("ParticleEmitter")
	em.Rate = 0
	em.Lifetime = NumberRange.new(0.3, 0.7)
	em.Speed = NumberRange.new(8, 16)
	em.SpreadAngle = Vector2.new(60, 60)
	em.Acceleration = Vector3.new(0, -40, 0)
	em.LightEmission = 1
	em.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	em.Color = ColorSequence.new(Color3.fromRGB(255, 230, 140), Color3.fromRGB(255, 120, 40))
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.04) })
	em.Transparency = NumberSequence.new(0, 1)
	em.Orientation = Enum.ParticleOrientation.VelocityParallel
	em.Parent = at
	return em
end

--------------------------------------------------------------------------------
-- Piezas de la Herreria (horno y yunque)
--------------------------------------------------------------------------------

local horno: BasePart? = nil
local yunque: BasePart? = nil

local function buscarPieza(herreria: Instance, nombres: { string }): BasePart?
	for _, n in ipairs(nombres) do
		local p = herreria:FindFirstChild(n, true)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Fundicion: 1 Hierro + 1 Carbon -> 1 Lingote de Hierro
--------------------------------------------------------------------------------

local ultimaFundicion: { [Player]: number } = {}
local fundiendo: { [Player]: boolean } = {}

-- Lingote incandescente que se enfria sobre la repisa de la fragua (decoracion efimera, sin colision)
local function lingoteCaliente(p: BasePart)
	local lingote = Instance.new("Part")
	lingote.Name = "LingoteFundido"
	lingote.Anchored = true
	lingote.CanCollide = false
	lingote.CanQuery = false
	lingote.CanTouch = false
	lingote.CastShadow = false
	lingote.Material = Enum.Material.Neon
	lingote.Color = Color3.fromRGB(255, 150, 60)
	lingote.Size = Vector3.new(0.9, 0.28, 0.45)
	local base = p.CFrame * CFrame.new(math.random(-8, 8) / 10, p.Size.Y / 2 + 0.16, math.random(-3, 3) / 10)
	lingote.CFrame = base * CFrame.Angles(0, math.rad(math.random(-25, 25)), 0)
	lingote.Parent = p
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(255, 140, 50)
	luz.Brightness = 2
	luz.Range = 7
	luz.Parent = lingote
	task.delay(0.6, function()
		if lingote.Parent then
			lingote.Material = Enum.Material.Metal
			TweenService:Create(lingote, TweenInfo.new(1.6), { Color = Color3.fromRGB(150, 154, 162) }):Play()
			TweenService:Create(luz, TweenInfo.new(1.6), { Brightness = 0 }):Play()
		end
	end)
	Debris:AddItem(lingote, 3.2)
end

local function efectoFundicion(p: BasePart)
	chispas(p, "ChispasFundicion", Vector3.new(0, 0.5, 0)):Emit(28)
	sonido(p, SONIDO_FUNDIR, 0.55, 0.75)
	sonido(p, SONIDO_YUNQUE, 0.3, 0.6)
	-- Llamarada: la luz de la fragua se aviva un instante
	local luz = p:FindFirstChildOfClass("PointLight")
	if luz then
		local original = luz:GetAttribute("BrilloOriginal")
		if type(original) ~= "number" then
			original = luz.Brightness
			luz:SetAttribute("BrilloOriginal", original)
		end
		luz.Brightness = (original :: number) * 2.6
		TweenService:Create(luz, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = original }):Play()
	end
	lingoteCaliente(p)
end

local function textoFalta(hierro: number, carbon: number): string
	local faltas: { string } = {}
	if hierro < 1 then
		table.insert(faltas, "1 Hierro (pícalo en las Minas de Hierro)")
	end
	if carbon < 1 then
		table.insert(faltas, "1 Carbón (pícalo en las Minas de Carbón)")
	end
	return "Para fundir un Lingote de Hierro te falta: " .. table.concat(faltas, " y ")
end

local function fundir(player: Player)
	local ahora = os.clock()
	if fundiendo[player] or ahora - (ultimaFundicion[player] or 0) < ENFRIAMIENTO_FUNDIR then
		return
	end
	ultimaFundicion[player] = ahora
	fundiendo[player] = true
	local ok, err = pcall(function(): string?
		local p = horno
		if player:GetAttribute("DatosCargados") ~= true then
			Aviso:FireClient(player, "Tus datos aún se están cargando")
			return nil
		end
		if not p or not cerca(player, p, ArmaduraHierro.ALCANCE_HORNO) then
			Aviso:FireClient(player, "Acércate más al horno de la Herrería")
			return nil
		end
		local entradas = ArmaduraHierro.FUNDICION.entradas
		local vHierro = valorPerfil(player, "Hierro")
		local vCarbon = valorPerfil(player, "Carbon")
		local vLingote = valorPerfil(player, ArmaduraHierro.FUNDICION.salida)
		if not vHierro or not vCarbon or not vLingote then
			Aviso:FireClient(player, "Tus datos aún se están cargando")
			return nil
		end
		if vHierro.Value < entradas.Hierro or vCarbon.Value < entradas.Carbon then
			Aviso:FireClient(player, textoFalta(vHierro.Value, vCarbon.Value))
			return nil
		end
		-- Cobro y entrega atomicos (sin yields entre medias)
		vHierro.Value -= entradas.Hierro
		vCarbon.Value -= entradas.Carbon
		vLingote.Value += ArmaduraHierro.FUNDICION.cantidad
		Aviso:FireClient(
			player,
			string.format(
				"Has fundido 1 Lingote de Hierro (-1 Hierro, -1 Carbón). Lingotes: %d | Hierro: %d | Carbón: %d",
				vLingote.Value,
				vHierro.Value,
				vCarbon.Value
			)
		)
		efectoFundicion(p)
		return nil
	end)
	if not ok then
		warn("[SistemaForjaHierro] error al fundir: " .. tostring(err))
	end
	fundiendo[player] = nil
end

--------------------------------------------------------------------------------
-- Yunque: forja de la armadura de hierro
--------------------------------------------------------------------------------

local function ranuraEnInventario(player: Player, nombre: string): string?
	local carpeta = player:FindFirstChild(CARPETA_INVENTARIO)
	if not carpeta then
		return nil
	end
	for id, valor in pairs(carpeta:GetAttributes()) do
		if valor == nombre then
			return id
		end
	end
	return nil
end

-- Progresion: piezas de cuarzo que le faltan al jugador para poder forjar `nombre` (lista vacia = puede).
-- Cuenta lo que TIENE ahora mismo (Tool o inventario o reaparicion; ObjetosUnicos.sincronizar).
local function faltanDeCuarzo(player: Player, nombre: string): { string }
	local faltan: { string } = {}
	for _, req in ipairs(ArmaduraHierro.requisitos(nombre)) do
		if not ObjetosUnicos.sincronizar(player, req) then
			local def = ObjetosUnicos.definicion(req)
			table.insert(faltan, if def then def.visible else req)
		end
	end
	return faltan
end

local function datosForja(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local lingotes = cantidad(player, ArmaduraHierro.MATERIAL)
	local lista: { { [string]: any } } = {}
	for _, nombre in ipairs(ArmaduraHierro.ORDEN) do
		local def = ArmaduraHierro.PIEZAS[nombre]
		-- sincronizar: si la marca dice "forjada" pero la pieza ya no existe, se libera para volver a forjarla
		local comprado = ObjetosUnicos.sincronizar(player, nombre)
		local ranura = ranuraEnInventario(player, nombre)
		local faltan = faltanDeCuarzo(player, nombre)
		table.insert(lista, {
			id = nombre,
			nombre = def.visible,
			descripcion = def.descripcion,
			tipo = def.tipo,
			ranura = def.ranura,
			coste = def.coste,
			defensa = def.defensa,
			comprado = comprado,
			equipada = ranura == def.ranura,
			bloqueada = #faltan > 0, -- falta la pieza de cuarzo
			requisito = table.concat(faltan, ", "),
			puede = not comprado and #faltan == 0 and lingotes >= def.coste,
		})
	end
	return {
		titulo = "HERRERÍA - YUNQUE",
		subtitulo = "Forja armadura de hierro con tus Lingotes",
		lingotes = lingotes,
		hierro = cantidad(player, "Hierro"),
		carbon = cantidad(player, "Carbon"),
		articulos = lista,
		mensaje = mensaje,
		exito = exito,
		posicion = if yunque then yunque.Position else nil, -- el cliente cierra la ventana al alejarse
	}
end

local forjando: { [Player]: boolean } = {}
local ultimaForja: { [Player]: number } = {}

local function efectoYunque(p: BasePart)
	local e = chispas(p, "ChispasYunque", Vector3.new(0, 0.2, 0))
	e:Emit(30)
	sonido(p, SONIDO_YUNQUE, 0.7, 1.0)
	task.delay(0.28, function()
		if p.Parent then
			e:Emit(18)
			sonido(p, SONIDO_YUNQUE, 0.6, 1.12)
		end
	end)
end

local function procesarForja(player: Player, nombre: string)
	local ahora = os.clock()
	if forjando[player] or ahora - (ultimaForja[player] or 0) < ENFRIAMIENTO_FORJA then
		return
	end
	ultimaForja[player] = ahora
	forjando[player] = true

	local function responder(msg: string, exito: boolean)
		AbrirForjaHierro:FireClient(player, datosForja(player, msg, exito))
	end

	local ok, err = pcall(function(): string?
		local def = ArmaduraHierro.definicion(nombre)
		local plantilla = PLANTILLAS[nombre]
		local lingotes = valorPerfil(player, ArmaduraHierro.MATERIAL)
		local marca = ObjetosUnicos.marcaDe(player, nombre)
		if not def or not plantilla then
			return nil
		end
		if player:GetAttribute("DatosCargados") ~= true or not lingotes or not marca then
			responder("Tus datos aún se están cargando", false)
		elseif not cerca(player, yunque, ArmaduraHierro.ALCANCE_YUNQUE) then
			responder("Acércate más al yunque para forjar", false)
		elseif ObjetosUnicos.sincronizar(player, nombre) then
			responder(string.format("Ya tienes %s: no puedes forjar otra mientras la tengas", def.visible), false)
		elseif #faltanDeCuarzo(player, nombre) > 0 then
			responder(
				string.format("Bloqueada: antes necesitas %s (fórjala con el Picapedrero)", table.concat(faltanDeCuarzo(player, nombre), ", ")),
				false
			)
		elseif lingotes.Value < def.coste then
			responder(string.format("Te faltan %d Lingotes de Hierro (funde Hierro + Carbón en el horno)", def.coste - lingotes.Value), false)
		else
			-- Primero se cobra y se marca, despues se entrega (si falla se devuelve todo)
			lingotes.Value -= def.coste
			marca.Value = 1
			local entregada = ObjetosUnicos.entregar(player, plantilla)
			if not entregada then
				lingotes.Value += def.coste
				marca.Value = 0
				responder("No se pudo entregar ahora mismo; vuelve a intentarlo", false)
				return nil
			end
			-- SistemaInventario la pone en su ranura (A1/A2/A3) si esta libre; si no (p. ej. con la pieza de
			-- cuarzo puesta) queda en la mochila para cambiarla a mano
			responder(
				string.format("Has forjado: %s (-%d Lingotes). Va a su ranura (%s) si está libre; si no, a tu mochila [B]", def.visible, def.coste, def.tipo),
				true
			)
			Aviso:FireClient(player, string.format("%s forjada: +%d Defensa al ponerla en su ranura de armadura [B]", def.visible, def.defensa))
			local p = yunque
			if p then
				efectoYunque(p)
			end
		end
		return nil
	end)
	if not ok then
		warn("[SistemaForjaHierro] error en la forja: " .. tostring(err))
	end
	forjando[player] = nil
end

ForjarHierro.OnServerEvent:Connect(function(player: Player, id: any)
	if type(id) == "string" and ArmaduraHierro.es(id) then
		procesarForja(player, id)
	end
end)

-- API solo de servidor (ServerStorage.EventosForja): ejecuta EXACTAMENTE lo mismo que los prompts [E] (con
-- todas sus validaciones: distancia, enfriamiento, materiales...). La usan las pruebas en Studio (los prompts
-- no se muestran en una sesion de Play controlada por herramientas) y la podra usar una mision o un NPC.
do
	local carpeta = ServerStorage:FindFirstChild("EventosForja")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosForja"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local function bindable(nombre: string): BindableFunction
		local b = (carpeta :: Instance):FindFirstChild(nombre)
		if b and b:IsA("BindableFunction") then
			return b
		end
		local nuevo = Instance.new("BindableFunction")
		nuevo.Name = nombre
		nuevo.Parent = carpeta
		return nuevo
	end
	bindable("FundirHierro").OnInvoke = function(player: any): boolean
		if typeof(player) == "Instance" and player:IsA("Player") then
			fundir(player)
			return true
		end
		return false
	end
	bindable("AbrirYunque").OnInvoke = function(player: any): boolean
		if typeof(player) == "Instance" and player:IsA("Player") and cerca(player, yunque, ArmaduraHierro.ALCANCE_YUNQUE) then
			AbrirForjaHierro:FireClient(player, datosForja(player, nil, nil))
			return true
		end
		return false
	end
end

--------------------------------------------------------------------------------
-- Prompts [E]
--------------------------------------------------------------------------------

local ultimoPrompt: { [Player]: number } = {}

local function crearPrompt(pieza: BasePart, nombre: string, accion: string, objeto: string, mantener: number, alcance: number, altura: number): ProximityPrompt
	local previo = pieza:FindFirstChild("Punto" .. nombre)
	if previo then
		previo:Destroy()
	end
	local at = Instance.new("Attachment")
	at.Name = "Punto" .. nombre
	at.Position = Vector3.new(0, altura, 0)
	at.Parent = pieza
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = nombre
	prompt.ActionText = accion
	prompt.ObjectText = objeto
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = mantener
	prompt.MaxActivationDistance = alcance
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = at
	return prompt
end

local conexiones: { RBXScriptConnection } = {}

local function prepararHerreria(herreria: Instance)
	for _, c in ipairs(conexiones) do
		c:Disconnect()
	end
	table.clear(conexiones)
	horno = buscarPieza(herreria, PIEZAS_HORNO)
	yunque = buscarPieza(herreria, PIEZAS_YUNQUE)
	if not horno or not yunque then
		warn("[SistemaForjaHierro] La Herreria no tiene fragua (BrasasFragua) o yunque (YunqueMesa): sin fundicion/forja")
		return
	end
	local h = horno :: BasePart
	local y = yunque :: BasePart
	local pHorno = crearPrompt(h, NOMBRE_PROMPT_HORNO, "Fundir lingote", "Horno: 1 Hierro + 1 Carbón", 0.6, 8, 1.4)
	local pYunque = crearPrompt(y, NOMBRE_PROMPT_YUNQUE, "Forjar armadura", "Yunque de hierro", 0.25, 7, 1.2)
	table.insert(conexiones, pHorno.Triggered:Connect(fundir))
	table.insert(
		conexiones,
		pYunque.Triggered:Connect(function(player: Player)
			local ahora = os.clock()
			if ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT or not cerca(player, yunque, ArmaduraHierro.ALCANCE_YUNQUE) then
				return
			end
			ultimoPrompt[player] = ahora
			AbrirForjaHierro:FireClient(player, datosForja(player, nil, nil))
		end)
	)
end

local function vigilarMapa(mapa: Instance)
	local herreria = mapa:FindFirstChild("Herreria") or mapa:WaitForChild("Herreria", 30)
	if herreria then
		prepararHerreria(herreria)
	else
		warn("[SistemaForjaHierro] No existe MapaMedieval.Herreria")
	end
end

task.spawn(function()
	local mapa = Workspace:FindFirstChild("MapaMedieval") or Workspace:WaitForChild("MapaMedieval", 60)
	if mapa then
		vigilarMapa(mapa)
	end
end)
Workspace.ChildAdded:Connect(function(hijo)
	if hijo.Name == "MapaMedieval" then
		task.wait(0.5)
		vigilarMapa(hijo)
	end
end)

--------------------------------------------------------------------------------
-- Reentrega al reaparecer (solo cuando Roblox recrea la Backpack: no "regala" piezas perdidas)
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
	player.CharacterAppearanceLoaded:Connect(function()
		task.defer(reponer, player)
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
	ultimaFundicion[player] = nil
	fundiendo[player] = nil
	forjando[player] = nil
	ultimaForja[player] = nil
	ultimoPrompt[player] = nil
end)
