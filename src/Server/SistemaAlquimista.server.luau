--!strict
-- SistemaAlquimista: NPC Alquimista junto a Workspace.CasaAlquimista, su tienda y la Pipa de fumar.
--
--   * NPC: usa Workspace...NPC_Alquimista si ya existe (puedes colocarlo a mano en Studio); si no, lo
--     construye ServerStorage.ModeloAlquimista (mismo estilo de piezas que el Mercader, el Cazador y el
--     Herrero) delante de la puerta de la casa. El sitio lo marca la Part invisible y anclada
--     CasaAlquimista.PuntoAlquimista (su cara inferior es el suelo y su LookVector hacia donde mira el
--     NPC): muevela en Studio para recolocarlo. Sin marcador se usa OFFSET_NPC.
--   * ProximityPrompt (E) -> RemoteEvent AbrirTiendaAlquimista (servidor -> cliente, con el catalogo).
--   * ComprarAlquimista (cliente -> servidor): valida distancia, que no la tenga ya y Oro >= 100;
--     descuenta 100 de leaderstats.Oro, guarda Perfil.TienePipa = 1 y entrega la Tool "PipaDeFumar"
--     en la Backpack con el atributo Ranura = 3 (la Hotbar la coloca en la ranura 3).
--   * UsarPipa (cliente -> servidor): con la pipa equipada enciende el humo unos segundos (lo ven todos).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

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

local AbrirTiendaAlquimista = asegurarRemote("AbrirTiendaAlquimista")
local ComprarAlquimista = asegurarRemote("ComprarAlquimista")
local UsarPipa = asegurarRemote("UsarPipa")
local Aviso = asegurarRemote("Aviso")

--------------------------------------------------------------------------------
-- Configuracion
--------------------------------------------------------------------------------

local NOMBRE_CASA = "CasaAlquimista"
local NOMBRE_NPC = "NPC_Alquimista"
local NOMBRE_PIPA = "PipaDeFumar"
local PRECIO_PIPA = 100
local RANURA_PIPA = 3
local ALCANCE_TIENDA = 18 -- studs del NPC para poder comprar (el prompt se activa a 10)
-- Duracion y ventanas de calada / exhalacion: las mismas que usa la animacion (AnimacionesExtra)
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local DURACION_HUMO = AnimacionesExtra.DURACION_PIPA -- segundos que dura una calada completa
local ENFRIAMIENTO_PIPA = DURACION_HUMO + 0.5

-- Posicion por defecto del NPC respecto al pivote de la casa (delante de la puerta, cara -Z).
local OFFSET_NPC = Vector3.new(-8.3, 0, -19)
local ESCALA_REFERENCIA_CASA = 0.06 -- Model:GetScale() de CasaAlquimista cuando se midio OFFSET_NPC

-- Agarre de la pipa en la mano derecha (Tool.Grip). Ajustado en Studio con el rig R15.
local GRIP_PIPA = CFrame.new(0, -0.05, 0.1) * CFrame.Angles(math.rad(-90), 0, 0)

local CATALOGO = {
	{
		id = NOMBRE_PIPA,
		nombre = "Pipa de fumar",
		descripcion = "Pipa de brezo con boquilla de ebano. Equipala (tecla 3) y haz clic para fumar.",
		precio = PRECIO_PIPA,
	},
}

--------------------------------------------------------------------------------
-- Plantilla de la Tool
--------------------------------------------------------------------------------

local plantillaPipa = ServerStorage:FindFirstChild(NOMBRE_PIPA)
if not plantillaPipa or not plantillaPipa:IsA("Tool") then
	local t = Instance.new("Tool")
	t.Name = NOMBRE_PIPA
	t.Parent = ServerStorage
	plantillaPipa = t
	warn("[SistemaAlquimista] ServerStorage.PipaDeFumar no existia; se ha creado sin el LocalScript UsoPipa")
end
local pipaTool = plantillaPipa :: Tool
ModelosEquipo.aplicarPipa(pipaTool)
pipaTool.Grip = GRIP_PIPA
pipaTool:SetAttribute("Ranura", RANURA_PIPA)
pipaTool:SetAttribute("DuracionHumo", DURACION_HUMO)

--------------------------------------------------------------------------------
-- Utilidades de jugador
--------------------------------------------------------------------------------

local function valorPerfil(player: Player, nombre: string): IntValue?
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v else nil
end

local function oroDe(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v else nil
end

local function tienePipa(player: Player): boolean
	local v = valorPerfil(player, "TienePipa")
	return v ~= nil and v.Value >= 1
end

local function buscarPipa(player: Player): Tool?
	for _, cont in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if cont then
			local t = cont:FindFirstChild(NOMBRE_PIPA)
			if t and t:IsA("Tool") then
				return t
			end
		end
	end
	return nil
end

local function entregarPipa(player: Player)
	if buscarPipa(player) then
		return
	end
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	local pipa = pipaTool:Clone()
	pipa.Parent = mochila
end

--------------------------------------------------------------------------------
-- NPC Alquimista
--------------------------------------------------------------------------------

local npc: Model? = nil

local ModeloAlquimista = require(ServerStorage:WaitForChild("ModeloAlquimista"))

-- Punto del suelo delante de la casa (o el Part PuntoAlquimista si existe)
local function puntoNPC(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoAlquimista", true)
	if marcador and marcador:IsA("BasePart") then
		-- Posicion y orientacion del marcador; la altura se busca con un rayo (si la casa se recoloca o
		-- se apoya en el terreno, el NPC sigue de pie sobre lo que haya debajo: terreno o escalon).
		local cf = marcador.CFrame
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { marcador }
		local r = Workspace:Raycast(cf.Position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
		local suelo = if r then r.Position.Y else cf.Position.Y - marcador.Size.Y / 2
		return cf.Rotation + Vector3.new(cf.Position.X, suelo, cf.Position.Z)
	end
	-- Sin marcador: offset en ejes del mundo desde el pivote (la PrimaryPart de la casa es una lamina
	-- girada, asi que su orientacion no sirve). La puerta da a -Z (la calle).
	-- El offset se midio con la casa a escala 0.06; si se reescala (EscalarEntorno) el NPC la sigue.
	local pivote = casa:GetPivot().Position
	local factor = casa:GetScale() / ESCALA_REFERENCIA_CASA
	local base = pivote + OFFSET_NPC * factor
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { casa }
	local r = Workspace:Raycast(Vector3.new(base.X, pivote.Y + 40, base.Z), Vector3.new(0, -120, 0), params)
	local pos = Vector3.new(base.X, if r then r.Position.Y else pivote.Y, base.Z)
	return CFrame.lookAt(pos, pos - Vector3.zAxis)
end

local function prepararNPC(): Model?
	local casa = Workspace:FindFirstChild(NOMBRE_CASA)
	local existente = Workspace:FindFirstChild(NOMBRE_NPC, true)
	local modelo: Model? = if existente and existente:IsA("Model") then existente else nil

	if not modelo then
		if not casa or not casa:IsA("Model") then
			warn("[SistemaAlquimista] No existe Workspace." .. NOMBRE_CASA .. " ni un " .. NOMBRE_NPC)
			return nil
		end
		-- Mismo estilo que el Mercader, el Cazador y el Herrero (piezas ancladas, sin Humanoid)
		modelo = ModeloAlquimista.construir(puntoNPC(casa))
		;(modelo :: Model).Parent = casa
	end

	local m = modelo :: Model
	if not m:FindFirstChild("HablarAlquimista", true) then
		warn("[SistemaAlquimista] " .. NOMBRE_NPC .. " no tiene el ProximityPrompt HablarAlquimista")
		return nil
	end
	return m
end

--------------------------------------------------------------------------------
-- Tienda
--------------------------------------------------------------------------------

local function datosTienda(player: Player, mensaje: string?, exito: boolean?): { [string]: any }
	local oro = oroDe(player)
	local articulos = {}
	for _, a in ipairs(CATALOGO) do
		local comprado = a.id == NOMBRE_PIPA and tienePipa(player)
		table.insert(articulos, {
			id = a.id,
			nombre = a.nombre,
			descripcion = a.descripcion,
			precio = a.precio,
			comprado = comprado,
			puede = not comprado and oro ~= nil and oro.Value >= a.precio,
		})
	end
	return {
		oro = if oro then oro.Value else 0,
		articulos = articulos,
		mensaje = mensaje,
		exito = exito,
	}
end

local function cercaDelNPC(player: Player): boolean
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not npc.Parent or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_TIENDA
end

local comprando: { [Player]: boolean } = {}
local ultimaCompra: { [Player]: number } = {}

ComprarAlquimista.OnServerEvent:Connect(function(player: Player, idArticulo: any)
	if idArticulo ~= NOMBRE_PIPA then
		return
	end
	local ahora = os.clock()
	if comprando[player] or ahora - (ultimaCompra[player] or 0) < 0.5 then
		return
	end
	ultimaCompra[player] = ahora
	comprando[player] = true

	local function responder(msg: string, exito: boolean)
		AbrirTiendaAlquimista:FireClient(player, datosTienda(player, msg, exito))
	end

	local oro = oroDe(player)
	local marca = valorPerfil(player, "TienePipa")
	if player:GetAttribute("DatosCargados") ~= true or not oro or not marca then
		responder("Tus datos aun se estan cargando", false)
	elseif not cercaDelNPC(player) then
		responder("Acercate al Alquimista para comprar", false)
	elseif marca.Value >= 1 then
		entregarPipa(player) -- por si la perdio de algun modo
		responder("Ya tienes una Pipa de fumar (ranura 3)", false)
	elseif oro.Value < PRECIO_PIPA then
		responder(string.format("Te faltan %d de Oro", PRECIO_PIPA - oro.Value), false)
	else
		oro.Value -= PRECIO_PIPA
		marca.Value = 1
		entregarPipa(player)
		responder(string.format("Pipa de fumar comprada (-%d Oro). Equipala con la tecla 3", PRECIO_PIPA), true)
		Aviso:FireClient(player, "Nueva herramienta en la ranura 3: Pipa de fumar")
	end
	comprando[player] = nil
end)

--------------------------------------------------------------------------------
-- Uso de la pipa (humo visible para todos)
--------------------------------------------------------------------------------

local ultimaCalada: { [Player]: number } = {}

local function fijarHumo(pipa: Tool, activo: boolean)
	local handle = pipa:FindFirstChild("Handle")
	if not handle then
		return
	end
	for _, d in ipairs(handle:GetDescendants()) do
		if d:IsA("ParticleEmitter") then
			d.Enabled = activo
		end
	end
	local visual = pipa:FindFirstChild("VisualPipa")
	local brasa = visual and visual:FindFirstChild("Brasa")
	if brasa and brasa:IsA("BasePart") then
		brasa.Transparency = if activo then 0.05 else 0.6
		local luz = brasa:FindFirstChild("LuzBrasa")
		if luz and luz:IsA("PointLight") then
			luz.Brightness = if activo then 1.6 else 0
		end
	end
end

-- Emisor de la exhalacion en la boca del personaje (se crea una vez por personaje). Es del servidor,
-- asi que todos los clientes lo ven; como va en la cabeza, cada cliente lo dibuja donde esta la cabeza
-- animada (alzada al soltar el humo).
local function emisorBoca(character: Model): ParticleEmitter?
	local cabeza = character:FindFirstChild("Head")
	if not cabeza or not cabeza:IsA("BasePart") then
		return nil
	end
	local existente = cabeza:FindFirstChild("BocaHumo")
	if existente then
		return existente:FindFirstChild("Exhalacion") :: ParticleEmitter?
	end
	local a = Instance.new("Attachment")
	a.Name = "BocaHumo"
	-- boca: algo por debajo del centro y en la cara (-Z); el +Y del Attachment apunta al frente y arriba
	a.CFrame = CFrame.new(0, -cabeza.Size.Y * 0.22, -cabeza.Size.Z / 2 - 0.05) * CFrame.Angles(math.rad(-62), 0, 0)
	a.Parent = cabeza
	local e = Instance.new("ParticleEmitter")
	e.Name = "Exhalacion"
	e.Enabled = false
	e.Rate = 26
	e.Lifetime = NumberRange.new(1.4, 2.2)
	e.Speed = NumberRange.new(2.2, 3.4)
	e.SpreadAngle = Vector2.new(14, 14)
	e.Drag = 2.2
	e.Acceleration = Vector3.new(0.3, 1.3, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(236, 236, 240), Color3.fromRGB(190, 190, 198))
	e.LightInfluence = 0.6
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.35, 0.8),
		NumberSequenceKeypoint.new(1, 1.6),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.6, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = a
	return e
end

local secuenciaPipa: { [Player]: number } = {}

-- procedural == true: el cliente usa la animacion procedural; se publica AnimPipa para que los demas
-- clientes la reproduzcan (con un AnimationId real el Animator ya la replica sola).
UsarPipa.OnServerEvent:Connect(function(player: Player, procedural: any)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local pipa = character and character:FindFirstChild(NOMBRE_PIPA)
	if not character or not hum or hum.Health <= 0 or not pipa or not pipa:IsA("Tool") then
		return -- solo con la pipa equipada (en el personaje)
	end
	local ahora = os.clock()
	if ahora - (ultimaCalada[player] or 0) < ENFRIAMIENTO_PIPA - 0.25 then
		return
	end
	ultimaCalada[player] = ahora
	if procedural == true then
		secuenciaPipa[player] = (secuenciaPipa[player] or 0) + 1
		player:SetAttribute("AnimPipa", secuenciaPipa[player])
	end
	local token = (pipa:GetAttribute("Calada") or 0) + 1
	pipa:SetAttribute("Calada", token)
	fijarHumo(pipa, true) -- humo suave del extremo de la pipa durante toda la calada

	local function sigue(): boolean
		return pipa:GetAttribute("Calada") == token and pipa.Parent == character
	end
	local visual = pipa:FindFirstChild("VisualPipa")
	local brasa = visual and visual:FindFirstChild("Brasa")
	local luz = brasa and brasa:FindFirstChild("LuzBrasa")
	-- Caladas: la brasa se aviva
	for _, v in ipairs(AnimacionesExtra.CALADAS_PIPA) do
		task.delay(v[1] * DURACION_HUMO, function()
			if sigue() and luz and luz:IsA("PointLight") then
				luz.Brightness = 3
				task.delay((v[2] - v[1]) * DURACION_HUMO, function()
					if sigue() then
						luz.Brightness = 1.6
					end
				end)
			end
		end)
	end
	-- Exhalaciones: al alzar la cabeza con la pipa apartada sale el humo por la boca
	local boca = emisorBoca(character)
	if boca then
		for _, v in ipairs(AnimacionesExtra.EXHALACIONES_PIPA) do
			task.delay(v[1] * DURACION_HUMO, function()
				if sigue() then
					boca:Emit(6) -- bocanada inicial
					boca.Enabled = true
					task.delay((v[2] - v[1]) * DURACION_HUMO, function()
						boca.Enabled = false
					end)
				end
			end)
		end
	end
	task.delay(DURACION_HUMO, function()
		if pipa.Parent and pipa:GetAttribute("Calada") == token then
			fijarHumo(pipa, false)
		end
		if boca then
			boca.Enabled = false
		end
	end)
end)

--------------------------------------------------------------------------------
-- Jugadores
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	-- Esperar a que EstadisticasJugador cargue el Perfil (TienePipa viene del DataStore)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end
	-- En un servidor real Roblox puede sustituir la Backpack justo despues de CharacterAdded (la
	-- apariencia carga de forma asincrona) y la Tool entregada se perderia: durante los primeros
	-- segundos se comprueba cada medio segundo que la pipa siga ahi y si no se vuelve a entregar.
	local function alAparecer(character: Model)
		local fin = os.clock() + 12
		while os.clock() < fin do
			if player.Character ~= character or not character.Parent or not player.Parent then
				return
			end
			if tienePipa(player) and not buscarPipa(player) then
				entregarPipa(player)
			end
			task.wait(0.5)
		end
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(alAparecer, character)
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
	ultimaCalada[player] = nil
	secuenciaPipa[player] = nil
end)

npc = prepararNPC()
if npc then
	local prompt = npc:FindFirstChild("HablarAlquimista", true) :: ProximityPrompt
	prompt.Triggered:Connect(function(player: Player)
		AbrirTiendaAlquimista:FireClient(player, datosTienda(player, nil, nil))
	end)
end
