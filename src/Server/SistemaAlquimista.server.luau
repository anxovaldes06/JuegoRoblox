--!strict
-- SistemaAlquimista: NPC Alquimista junto a Workspace.CasaAlquimista, su tienda y la Pipa de fumar.
--
--   * NPC: usa Workspace...NPC_Alquimista si ya existe (puedes colocarlo a mano en Studio); si no, lo
--     crea delante de la puerta de la casa. El sitio lo marca la Part invisible y anclada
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
local DURACION_HUMO = 4 -- segundos de humo por calada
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

local function vestirAlquimista(modelo: Model)
	local cabeza = modelo:FindFirstChild("Head")
	if not cabeza or not cabeza:IsA("BasePart") then
		return
	end
	local function pieza(nombre: string, forma: Enum.PartType, tam: Vector3, off: CFrame, color: Color3, mat: Enum.Material)
		local p = Instance.new("Part")
		p.Name = nombre
		p.Shape = forma
		p.Size = tam
		p.Color = color
		p.Material = mat
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = cabeza.CFrame * off
		local w = Instance.new("WeldConstraint")
		w.Part0 = cabeza
		w.Part1 = p
		w.Parent = p
		p.Parent = modelo
	end
	local morado = Color3.fromRGB(74, 44, 110)
	local oro = Color3.fromRGB(214, 172, 74)
	-- Sombrero de ala ancha y copa conica (cilindros apilados)
	pieza("SombreroAla", Enum.PartType.Cylinder, Vector3.new(0.12, 2.3, 2.3), CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2), morado, Enum.Material.Fabric)
	pieza("SombreroBanda", Enum.PartType.Cylinder, Vector3.new(0.18, 1.25, 1.25), CFrame.new(0, 0.66, 0) * CFrame.Angles(0, 0, math.pi / 2), oro, Enum.Material.Fabric)
	for i = 1, 5 do
		local d = 1.15 - i * 0.2
		pieza("SombreroCopa" .. i, Enum.PartType.Cylinder, Vector3.new(0.3, d, d), CFrame.new(0.03 * i, 0.68 + i * 0.27, 0.04 * i) * CFrame.Angles(0, 0, math.pi / 2), morado, Enum.Material.Fabric)
	end
	-- Barba blanca
	pieza("Barba", Enum.PartType.Block, Vector3.new(0.75, 0.9, 0.25), CFrame.new(0, -0.55, -0.48), Color3.fromRGB(232, 232, 228), Enum.Material.Fabric)
end

local function crearNPC(): Model?
	local desc = Instance.new("HumanoidDescription")
	local piel = Color3.fromRGB(222, 184, 150)
	local tunica = Color3.fromRGB(74, 44, 110)
	desc.HeadColor = piel
	desc.LeftArmColor = tunica
	desc.RightArmColor = tunica
	desc.TorsoColor = tunica
	desc.LeftLegColor = Color3.fromRGB(52, 30, 80)
	desc.RightLegColor = Color3.fromRGB(52, 30, 80)
	local ok, modelo = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not modelo then
		warn("[SistemaAlquimista] No se pudo crear el NPC: " .. tostring(modelo))
		return nil
	end
	modelo.Name = NOMBRE_NPC
	vestirAlquimista(modelo)
	return modelo
end

-- Punto del suelo delante de la casa (o el Part PuntoAlquimista si existe)
local function puntoNPC(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoAlquimista", true)
	if marcador and marcador:IsA("BasePart") then
		return marcador.CFrame * CFrame.new(0, -marcador.Size.Y / 2, 0) -- cara inferior = suelo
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
		modelo = crearNPC()
		if not modelo then
			return nil
		end
		local hum = modelo:FindFirstChildOfClass("Humanoid") :: Humanoid
		local destino = puntoNPC(casa)
		-- HipHeight + media altura del HumanoidRootPart = distancia del suelo al centro del HRP
		local hrp = modelo:FindFirstChild("HumanoidRootPart") :: BasePart
		local alto = hum.HipHeight + hrp.Size.Y / 2
		modelo:PivotTo(destino + Vector3.new(0, alto, 0))
		modelo.Parent = casa
	end

	local m = modelo :: Model
	local hum = m:FindFirstChildOfClass("Humanoid")
	local hrp = m:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or not hrp:IsA("BasePart") then
		warn("[SistemaAlquimista] " .. NOMBRE_NPC .. " necesita Humanoid y HumanoidRootPart")
		return nil
	end
	hrp.Anchored = true -- el NPC no se mueve ni se puede empujar
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.MaxHealth = math.huge
	hum.Health = math.huge
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)

	if not hrp:FindFirstChild("CartelAlquimista") then
		local cartel = Instance.new("BillboardGui")
		cartel.Name = "CartelAlquimista"
		cartel.Size = UDim2.fromOffset(200, 46)
		cartel.StudsOffset = Vector3.new(0, 4.2, 0)
		cartel.MaxDistance = 60
		cartel.AlwaysOnTop = false
		cartel.Parent = hrp
		local nombre = Instance.new("TextLabel")
		nombre.Size = UDim2.new(1, 0, 0.6, 0)
		nombre.BackgroundTransparency = 1
		nombre.Font = Enum.Font.GothamBold
		nombre.Text = "Alquimista"
		nombre.TextColor3 = Color3.fromRGB(200, 160, 255)
		nombre.TextStrokeTransparency = 0.4
		nombre.TextScaled = true
		nombre.Parent = cartel
		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, 0, 0.4, 0)
		sub.Position = UDim2.fromScale(0, 0.6)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.Text = "Pipas y curiosidades"
		sub.TextColor3 = Color3.fromRGB(230, 225, 240)
		sub.TextStrokeTransparency = 0.5
		sub.TextScaled = true
		sub.Parent = cartel
	end

	local prompt = hrp:FindFirstChild("HablarAlquimista")
	if not prompt or not prompt:IsA("ProximityPrompt") then
		local p = Instance.new("ProximityPrompt")
		p.Name = "HablarAlquimista"
		p.Parent = hrp
		prompt = p
	end
	local pr = prompt :: ProximityPrompt
	pr.ActionText = "Comerciar"
	pr.ObjectText = "Alquimista"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 10
	pr.RequiresLineOfSight = false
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

UsarPipa.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local pipa = character and character:FindFirstChild(NOMBRE_PIPA)
	if not hum or hum.Health <= 0 or not pipa or not pipa:IsA("Tool") then
		return -- solo con la pipa equipada (en el personaje)
	end
	local ahora = os.clock()
	if ahora - (ultimaCalada[player] or 0) < ENFRIAMIENTO_PIPA - 0.25 then
		return
	end
	ultimaCalada[player] = ahora
	local token = (pipa:GetAttribute("Calada") or 0) + 1
	pipa:SetAttribute("Calada", token)
	fijarHumo(pipa, true)
	task.delay(DURACION_HUMO, function()
		if pipa.Parent and pipa:GetAttribute("Calada") == token then
			fijarHumo(pipa, false)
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
	local function alAparecer()
		if tienePipa(player) then
			player:WaitForChild("Backpack", 10)
			entregarPipa(player)
		end
	end
	player.CharacterAdded:Connect(function()
		task.defer(alAparecer)
	end)
	if player.Character then
		alAparecer()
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
end)

npc = prepararNPC()
if npc then
	local prompt = (npc:FindFirstChild("HumanoidRootPart") :: BasePart):FindFirstChild("HablarAlquimista") :: ProximityPrompt
	prompt.Triggered:Connect(function(player: Player)
		AbrirTiendaAlquimista:FireClient(player, datosTienda(player, nil, nil))
	end)
end
