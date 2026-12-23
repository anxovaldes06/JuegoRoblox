--!strict
-- SistemaPicapedrero: forja de armadura de cuarzo del Picapedrero.
--   * Adopta Workspace.NPC_Picapedrero (lo deja en Edit HerramientasMapa.ColocarZonaPicapedrero) o, si no
--     existe, lo construye en runtime junto a CasaPicapedrero con ServerStorage.ModeloPicapedrero. Si hay
--     varias copias del NPC se queda con una y destruye las demas (nunca dos prompts).
--   * ProximityPrompt "HablarPicapedrero" -> AbrirTiendaPicapedrero (servidor -> cliente) con el catalogo.
--   * ComprarPicapedrero(id) (cliente -> servidor), validado aqui: datos cargados, a <= 18 studs del NPC,
--     pieza valida, que NO la posea (Tool en Backpack/personaje, apuntada en el inventario A1..A3/M/H o
--     marca del Perfil mientras reaparece; ObjetosUnicos.sincronizar) y Cuarzo suficiente. Se descuenta
--     Perfil.Cuarzo, se pone la marca y se entrega la Tool, que SistemaInventario lleva sola a su ranura
--     (A1 Casco, A2 Coraza, A3 Pernera) si esta libre. Si no se puede entregar se devuelve todo.
--     Costes: Casco 30, Coraza 60, Perneras 20 Cuarzo (ArmaduraCuarzo).
--   * Compra unica mientras se tenga: si la pieza se elimina en la papelera o se pierde, SistemaInventario /
--     ObjetosUnicos ponen su marca a 0 y la tienda la vuelve a ofrecer.
--   * Reentrega al reaparecer (solo cuando Roblox recrea la Backpack), igual que SistemaNPCsChozas.
--   * Armadura visible: las piezas puestas en su ranura se visten en el personaje
--     (ModelosEquipo.vestirArmaduraCuarzo / vestirArmaduraHierro, Weld a cada parte del cuerpo) y se ven en
--     todos los clientes. Este script viste TAMBIEN el set de hierro de la Herreria (SistemaForjaHierro solo lo
--     forja y lo reentrega), para que un unico sistema gestione el personaje y la ropa por capas (2026-12-09:
--     tambien el Casco Vikingo, botin del Esqueleto Guerrero que entrega BotinEnemigos);
--     con el Casco puesto se ocultan los sombreros y el pelo (Accessory Hat/Hair) para que no lo atraviesen;
--     con la Coraza y las Perneras se RETIRA (y se devuelve al quitarlas) la ropa por capas que las tapaba
--     (ver TAPADOS: hacerla transparente borraba tambien los brazos/piernas que cubria).
--     La Defensa la calcula SistemaInventario (atributo DefensaArmadura) y la aplica SistemaCombate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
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

local AbrirTiendaPicapedrero = asegurarRemote("AbrirTiendaPicapedrero")
local ComprarPicapedrero = asegurarRemote("ComprarPicapedrero")
local Aviso = asegurarRemote("Aviso")

local NOMBRE_NPC = "NPC_Picapedrero"
local NOMBRE_PROMPT = "HablarPicapedrero"
local NOMBRES_CASA = { "CasaPicapedrero", "CasaDelPicapedrero", "ChozaPicapedrero" }
local ALCANCE_TIENDA = ArmaduraCuarzo.ALCANCE_TIENDA
local ENFRIAMIENTO_PROMPT = 0.6
local ENFRIAMIENTO_COMPRA = 0.5
local CARPETA_INVENTARIO = "InventarioDatos"
local ATRIBUTO_OCULTO = "OcultoPorCasco" -- transparencia original de un accesorio tapado por el casco

--------------------------------------------------------------------------------
-- Plantillas de las piezas (Tools sin Handle, en memoria: no se crean instancias en ServerStorage)
--------------------------------------------------------------------------------

local PLANTILLAS: { [string]: Tool } = {}
for _, nombre in ipairs(ArmaduraCuarzo.ORDEN) do
	local def = ArmaduraCuarzo.PIEZAS[nombre]
	local tool = Instance.new("Tool")
	tool.Name = def.nombre
	tool.ToolTip = def.visible
	ModelosEquipo.aplicarArmaduraCuarzo(tool, def.tipo) -- RequiresHandle = false, CanBeDropped = false
	tool:SetAttribute("TipoArmadura", def.tipo)
	tool:SetAttribute("Defensa", def.defensa)
	tool:SetAttribute("Material", ArmaduraCuarzo.MATERIAL)
	PLANTILLAS[nombre] = tool
	ObjetosUnicos.registrarPlantilla(tool) -- (2026-12-06) para el almacen de Paco
end

--------------------------------------------------------------------------------
-- NPC
--------------------------------------------------------------------------------

local function buscarCasa(): Model?
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	for _, nombre in ipairs(NOMBRES_CASA) do
		local directa = Workspace:FindFirstChild(nombre)
		if directa and directa:IsA("Model") then
			return directa
		end
		local enMapa = mapa and mapa:FindFirstChild(nombre, true)
		if enMapa and enMapa:IsA("Model") then
			return enMapa
		end
	end
	return nil
end

local function prepararNPC(): Model?
	-- Todas las copias (en Workspace o anidadas): se conserva la que tenga el prompt
	local copias: { Model } = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d.Name == NOMBRE_NPC and d:IsA("Model") then
			table.insert(copias, d)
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
	if #copias > 1 then
		warn(string.format("[SistemaPicapedrero] Habia %d copias de %s; se conserva una", #copias, NOMBRE_NPC))
	end
	if elegido then
		if elegido.Parent ~= Workspace then
			elegido.Parent = Workspace
		end
		if not elegido:FindFirstChild(NOMBRE_PROMPT, true) then
			warn(string.format("[SistemaPicapedrero] %s no tiene el ProximityPrompt %s", NOMBRE_NPC, NOMBRE_PROMPT))
		end
		return elegido
	end

	local casa = buscarCasa()
	local modulo = ServerStorage:FindFirstChild("ModeloPicapedrero")
	if not casa then
		warn("[SistemaPicapedrero] No hay NPC_Picapedrero ni CasaPicapedrero en Workspace: la forja de cuarzo no estara disponible")
		return nil
	end
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[SistemaPicapedrero] No existe ServerStorage.ModeloPicapedrero")
		return nil
	end
	local Modelo = require(modulo) :: any
	local modelo = Modelo.construir(Modelo.punto(casa)) :: Model
	modelo.Parent = Workspace
	return modelo
end

local npc = prepararNPC()

local function cercaDelNPC(player: Player): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not npc.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_TIENDA
end

--------------------------------------------------------------------------------
-- Tienda
--------------------------------------------------------------------------------

local function cuarzoDe(player: Player): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(ArmaduraCuarzo.MATERIAL)
	return if v and v:IsA("IntValue") then v else nil
end

-- Ranura del inventario en la que esta la pieza ("A1", "M4"...) o nil.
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

local function datosTienda(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local cuarzo = cuarzoDe(player)
	local cantidad = if cuarzo then cuarzo.Value else 0
	local lista: { { [string]: any } } = {}
	for _, nombre in ipairs(ArmaduraCuarzo.ORDEN) do
		local def = ArmaduraCuarzo.PIEZAS[nombre]
		-- sincronizar: si la marca dice "comprada" pero la pieza ya no existe, se libera para recomprar
		local comprado = ObjetosUnicos.sincronizar(player, nombre)
		local ranura = ranuraEnInventario(player, nombre)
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
			puede = not comprado and cantidad >= def.coste,
		})
	end
	return {
		titulo = "PICAPEDRERO - FORJA DE CUARZO",
		subtitulo = "Cambia tu Cuarzo por armadura",
		cuarzo = cantidad,
		articulos = lista,
		mensaje = mensaje,
		exito = exito,
	}
end

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

local function procesarCompra(player: Player, nombre: string)
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < ENFRIAMIENTO_COMPRA then
		return
	end
	ultimaCompra[player] = ahora
	comprando[player] = true

	local function responder(msg: string, exito: boolean)
		AbrirTiendaPicapedrero:FireClient(player, datosTienda(player, msg, exito))
	end

	-- (devuelve string? como en SistemaNPCsChozas: pcall exige un valor de retorno tipado)
	local ok, err = pcall(function(): string?
		local def = ArmaduraCuarzo.definicion(nombre)
		local plantilla = PLANTILLAS[nombre]
		local cuarzo = cuarzoDe(player)
		local marca = ObjetosUnicos.marcaDe(player, nombre)
		if not def or not plantilla then
			return nil
		end
		-- (2026-12-05) Sin el Pico del Demoledor no se trabaja el cuarzo (eslabon de la mision del Jinete)
		local perfil = player:FindFirstChild("Perfil")
		local pico = perfil and perfil:FindFirstChild("TienePico")
		local tienePico = pico ~= nil and pico:IsA("IntValue") and (pico.Value == 1 or pico.Value == ObjetosUnicos.EN_ALMACEN)
		if player:GetAttribute("DatosCargados") ~= true or not cuarzo or not marca then
			responder("Tus datos aún se están cargando", false)
		elseif not tienePico then
			responder("Necesitas el Pico de Minero del Demoledor para forjar armadura de cuarzo", false)
		elseif not cercaDelNPC(player) then
			responder("Acércate más al Picapedrero para comerciar", false)
		elseif ObjetosUnicos.sincronizar(player, nombre) then
			responder(string.format("Ya tienes %s: no puedes forjar otra mientras la tengas", def.visible), false)
		elseif cuarzo.Value < def.coste then
			responder(string.format("Te faltan %d de Cuarzo", def.coste - cuarzo.Value), false)
		else
			-- Primero se cobra y se marca, despues se entrega (si falla se devuelve todo)
			cuarzo.Value -= def.coste
			marca.Value = 1
			local entregada = ObjetosUnicos.entregar(player, plantilla)
			if not entregada then
				cuarzo.Value += def.coste
				marca.Value = 0
				responder("No se pudo entregar ahora mismo; vuelve a intentarlo", false)
				return nil
			end
			responder(string.format("Has forjado: %s (-%d Cuarzo). Ya está en su ranura de armadura (%s)", def.visible, def.coste, def.tipo), true)
			Aviso:FireClient(player, string.format("%s en tu mochila [B]: +%d Defensa equipada", def.visible, def.defensa))
		end
		return nil
	end)
	if not ok then
		warn("[SistemaPicapedrero] error en la compra: " .. tostring(err))
	end
	comprando[player] = nil
end

ComprarPicapedrero.OnServerEvent:Connect(function(player: Player, id: any)
	if type(id) == "string" and ArmaduraCuarzo.es(id) then
		procesarCompra(player, id)
	end
end)

local ultimoPrompt: { [Player]: number } = {}
do
	local prompt = npc and npc:FindFirstChild(NOMBRE_PROMPT, true)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(function(player: Player)
			local ahora = os.clock()
			if ahora - (ultimoPrompt[player] or 0) < ENFRIAMIENTO_PROMPT or not cercaDelNPC(player) then
				return
			end
			ultimoPrompt[player] = ahora
			AbrirTiendaPicapedrero:FireClient(player, datosTienda(player, nil, nil))
		end)
	end
end

--------------------------------------------------------------------------------
-- Armadura visible en el personaje
--------------------------------------------------------------------------------

local TIPOS_RANURA: { [string]: string } = { A1 = "Casco", A2 = "Coraza", A3 = "Pernera" }

-- Accesorios que tapa cada pieza:
--   * Casco: sombreros y pelo (lo atravesaban).
--   * Coraza: camisetas, camisas, chaquetas, jerseis y tunicas por capas (asomaban por los costados).
--   * Perneras: pantalones, shorts y faldas/tunicas por capas (se dibujaban POR ENCIMA de las placas: medido
--     el 2026-11-29 con una tunica DressSkirt que solo dejaba ver la rodillera).
-- La ropa POR CAPAS (Handle con WrapLayer) se RETIRA del personaje y se guarda en
-- ServerStorage.RopaGuardadaArmadura.<UserId>; al quitarse la pieza vuelve con Humanoid:AddAccessory. No se
-- puede ocultar con Transparency: Roblox no dibuja las partes del cuerpo que tapa la ropa por capas (las
-- elimina como superficies ocultas), asi que al hacerla transparente desaparecian tambien los brazos, el
-- torso o las piernas (medido en Play: "brazos invisibles"). Los accesorios rigidos (sombreros) si se ocultan
-- con Transparency (atributo OcultoPorArmadura con la original).
local TAPADOS: { [string]: { Enum.AccessoryType } } = {
	Casco = { Enum.AccessoryType.Hat, Enum.AccessoryType.Hair },
	Coraza = {
		Enum.AccessoryType.TShirt,
		Enum.AccessoryType.Shirt,
		Enum.AccessoryType.Jacket,
		Enum.AccessoryType.Sweater,
		Enum.AccessoryType.DressSkirt,
	},
	Pernera = { Enum.AccessoryType.Pants, Enum.AccessoryType.Shorts, Enum.AccessoryType.DressSkirt },
}
local ATRIBUTO_RIGIDO = "OcultoPorArmadura"
-- Atributos de versiones anteriores (transparencia guardada): se restauran al pasar por aqui
local ATRIBUTOS_ANTIGUOS = { ATRIBUTO_OCULTO, "OcultoPorPerneras" }
local CARPETA_ROPA = "RopaGuardadaArmadura"

local function guardaRopa(player: Player, crear: boolean): Folder?
	local raiz = ServerStorage:FindFirstChild(CARPETA_ROPA)
	if not raiz then
		if not crear then
			return nil
		end
		raiz = Instance.new("Folder")
		raiz.Name = CARPETA_ROPA
		raiz.Parent = ServerStorage
	end
	local nombre = tostring(player.UserId)
	local f = (raiz :: Instance):FindFirstChild(nombre)
	if not f and crear then
		local nueva = Instance.new("Folder")
		nueva.Name = nombre
		nueva.Parent = raiz
		f = nueva
	end
	return if f and f:IsA("Folder") then f else nil
end

local function esPorCapas(acc: Accessory): boolean
	local h = acc:FindFirstChild("Handle")
	return h ~= nil and h:FindFirstChildOfClass("WrapLayer") ~= nil
end

-- Restaura la transparencia guardada (esta version o anteriores) de un accesorio.
local function destapar(acc: Accessory)
	for _, d in ipairs(acc:GetDescendants()) do
		if d:IsA("BasePart") then
			for _, atributo in ipairs({ ATRIBUTO_RIGIDO, table.unpack(ATRIBUTOS_ANTIGUOS) }) do
				local original = d:GetAttribute(atributo)
				if type(original) == "number" then
					d.Transparency = original
				end
				if original ~= nil then
					d:SetAttribute(atributo, nil)
				end
			end
		end
	end
end

-- Deja tapados (o devueltos) los accesorios segun las piezas puestas.
local function ajustarRopa(player: Player, character: Model, hum: Humanoid, puestas: { [string]: boolean }, todo: boolean)
	local tapar: { [Enum.AccessoryType]: boolean } = {}
	if todo then
		for _, t in ipairs(Enum.AccessoryType:GetEnumItems()) do
			tapar[t :: Enum.AccessoryType] = true
		end
	end
	for tipo, tipos in pairs(TAPADOS) do
		if puestas[tipo] then
			for _, t in ipairs(tipos) do
				tapar[t] = true
			end
		end
	end
	for _, acc in ipairs(character:GetChildren()) do
		if acc:IsA("Accessory") then
			if tapar[acc.AccessoryType] then
				if esPorCapas(acc) then
					destapar(acc) -- por si venia transparente de la version anterior
					acc.Parent = guardaRopa(player, true)
				else
					for _, d in ipairs(acc:GetDescendants()) do
						if d:IsA("BasePart") and d:GetAttribute(ATRIBUTO_RIGIDO) == nil then
							d:SetAttribute(ATRIBUTO_RIGIDO, d.Transparency)
							d.Transparency = 1
						end
					end
				end
			else
				destapar(acc)
			end
		end
	end
	local guardada = guardaRopa(player, false)
	if guardada then
		for _, acc in ipairs(guardada:GetChildren()) do
			if acc:IsA("Accessory") and not tapar[acc.AccessoryType] then
				hum:AddAccessory(acc)
			end
		end
	end
end

-- La ropa guardada pertenece a un personaje concreto: al reaparecer el nuevo trae la suya.
local function olvidarRopa(player: Player)
	local guardada = guardaRopa(player, false)
	if guardada then
		guardada:Destroy()
	end
end

local vistiendo: { [Player]: boolean } = {}

-- Estilos de armadura que se visten aqui (2026-12-01: tambien el set de hierro de la Herreria, que forja
-- SistemaForjaHierro). Un unico sitio viste el personaje y gestiona la ropa por capas, asi dos sistemas no se
-- pelean por ocultar/devolver la misma tunica.
-- (2026-12-09) Tambien el Casco Vikingo (botin del Esqueleto Guerrero, BotinEnemigos): estilo "Vikingo".
-- (2026-12-23) Y el Vestido de la Parca (recompensa del jefe): estilo "Parca".
local ESTILOS = { "Cuarzo", "Hierro", "Vikingo", "Parca" }
local PIEZAS_VIKINGAS: { [string]: string } = { CascoVikingo = "Casco" }

-- Estilo ("Cuarzo" | "Hierro" | "Vikingo") y TipoArmadura de una pieza, o nil si no es armadura conocida.
local function piezaArmadura(nombre: string): (string?, string?)
	local vikinga = PIEZAS_VIKINGAS[nombre]
	if vikinga then
		return "Vikingo", vikinga
	end
	if nombre == "VestidoParca" then
		return "Parca", "Coraza"
	end
	local c = ArmaduraCuarzo.definicion(nombre)
	if c then
		return "Cuarzo", c.tipo
	end
	local h = ArmaduraHierro.definicion(nombre)
	if h then
		return "Hierro", h.tipo
	end
	return nil, nil
end

-- (2026-12-23) El Vestido de la Parca es una tunica de cuerpo ENTERO: mientras esta en la pechera no se dibujan el casco,
-- las perneras, el pelo, la ropa ni el cuerpo (solo las manos). La Defensa de esas piezas sigue contando: la calcula
-- SistemaInventario por ranuras.
local ATRIBUTO_VESTIDO = "OcultoPorVestido"
local VISIBLES_CON_VESTIDO: { [string]: boolean } = { LeftHand = true, RightHand = true, HumanoidRootPart = true }

local function ocultarCuerpo(character: Model, ocultar: boolean)
	local function aplicar(d: any)
		local original = d:GetAttribute(ATRIBUTO_VESTIDO)
		if ocultar and original == nil then
			d:SetAttribute(ATRIBUTO_VESTIDO, d.Transparency)
			d.Transparency = 1
		elseif not ocultar and type(original) == "number" then
			d.Transparency = original
			d:SetAttribute(ATRIBUTO_VESTIDO, nil)
		end
	end
	for _, parte in ipairs(character:GetChildren()) do
		if parte:IsA("BasePart") and not VISIBLES_CON_VESTIDO[parte.Name] then
			aplicar(parte)
			for _, d in ipairs(parte:GetChildren()) do
				if d:IsA("Decal") then
					aplicar(d) -- la cara
				end
			end
		end
	end
end

local function vestirEstilo(character: Model, estilo: string, tipo: string): Model?
	if estilo == "Vikingo" then
		return if tipo == "Casco" then ModelosEquipo.vestirCascoVikingo(character) else nil
	end
	if estilo == "Parca" then
		return if tipo == "Coraza" then ModelosEquipo.vestirVestidoParca(character) else nil
	end
	if estilo == "Hierro" then
		return ModelosEquipo.vestirArmaduraHierro(character, tipo)
	end
	return ModelosEquipo.vestirArmaduraCuarzo(character, tipo)
end

-- Deja en el personaje exactamente las piezas (de cuarzo o de hierro) que estan en su ranura de armadura.
local function actualizarArmadura(player: Player)
	local character = player.Character
	local carpeta = player:FindFirstChild(CARPETA_INVENTARIO)
	if not character or not character.Parent or not carpeta then
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local puestas: { [string]: boolean } = {}
	local tunica = false
	for id, tipo in pairs(TIPOS_RANURA) do
		tunica = tunica or (tipo == "Coraza" and carpeta:GetAttribute(id) == "VestidoParca")
	end
	for id, tipo in pairs(TIPOS_RANURA) do
		local valor = carpeta:GetAttribute(id)
		local nombre = if type(valor) == "string" then valor else ""
		local estilo, tipoPieza = piezaArmadura(nombre)
		local quiere = estilo ~= nil and tipoPieza == tipo and not (tunica and tipo ~= "Coraza")
		for _, e in ipairs(ESTILOS) do
			local puesta = character:FindFirstChild("Armadura" .. e .. "_" .. tipo)
			if quiere and e == estilo then
				if not puesta or puesta:GetAttribute("Pieza") ~= nombre then
					local modelo = vestirEstilo(character, e, tipo)
					if modelo then
						modelo:SetAttribute("Pieza", nombre)
					end
				end
			elseif puesta then
				puesta:Destroy()
			end
		end
		if quiere then
			puestas[tipo] = true
		end
	end
	ajustarRopa(player, character, hum, puestas, tunica)
	ocultarCuerpo(character, tunica)
end

local function programarArmadura(player: Player)
	if vistiendo[player] then
		return
	end
	vistiendo[player] = true
	task.defer(function()
		vistiendo[player] = nil
		if player.Parent then
			actualizarArmadura(player)
		end
	end)
end

-- Rehace las piezas puestas (el cuerpo cambia de tamano al cargar la apariencia).
local function revestir(player: Player)
	local character = player.Character
	if not character then
		return
	end
	for _, tipo in pairs(TIPOS_RANURA) do
		for _, e in ipairs(ESTILOS) do
			local puesta = character:FindFirstChild("Armadura" .. e .. "_" .. tipo)
			if puesta then
				puesta:Destroy()
			end
		end
	end
	programarArmadura(player)
end

--------------------------------------------------------------------------------
-- Entrega al reaparecer (solo cuando Roblox recrea la Backpack: no "regala" piezas perdidas)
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
	-- La armadura sigue a la distribucion del inventario (A1..A3)
	task.spawn(function()
		local carpeta = player:WaitForChild(CARPETA_INVENTARIO, 60)
		if not carpeta then
			return
		end
		carpeta.AttributeChanged:Connect(function(id: string)
			if TIPOS_RANURA[id] then
				programarArmadura(player)
			end
		end)
		programarArmadura(player)
	end)

	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end

	local function alAparecer(character: Model)
		-- Accesorios que llegan despues (apariencia) tambien se ocultan bajo el casco
		character.ChildAdded:Connect(function(hijo)
			if hijo:IsA("Accessory") then
				programarArmadura(player)
			end
		end)
		local hum = character:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				vistiendo[player] = nil
			end)
		end
		programarArmadura(player)
		-- Durante la gracia de reaparicion la Backpack puede sustituirse: se repone cada 0.5 s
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
		olvidarRopa(player) -- la ropa guardada era del personaje anterior
		task.spawn(alAparecer, character)
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		task.defer(reponer, player)
		task.defer(revestir, player)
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
	comprando[player] = nil
	ultimaCompra[player] = nil
	ultimoPrompt[player] = nil
	vistiendo[player] = nil
	olvidarRopa(player)
end)
