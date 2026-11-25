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
-- { inicio de la calada, retraso de la bocanada } en fracciones de DURACION_HUMO; coinciden con los
-- fotogramas CALADA y APARTADA/BOCA de UsoPipa (calada 0.12-0.33 -> bocanada 0.42; 0.66-0.8 -> 0.88)
local MOMENTOS_BOCANADA = { { 0.12, 0.3 }, { 0.66, 0.22 } }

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

-- Paleta steampunk
local C_CUERO = Color3.fromRGB(92, 58, 36) -- abrigo, mangas y guantes (BodyColors)
local C_CUERO_OSCURO = Color3.fromRGB(56, 36, 24)
local C_PANTALON = Color3.fromRGB(46, 42, 44)
local C_CHALECO = Color3.fromRGB(110, 32, 38)
local C_LATON = Color3.fromRGB(198, 152, 70)
local C_COBRE = Color3.fromRGB(172, 98, 58)
local C_HIERRO = Color3.fromRGB(52, 50, 54)
local C_CHISTERA = Color3.fromRGB(38, 30, 28)
local C_CANAS = Color3.fromRGB(214, 210, 204)
local C_PIEL = Color3.fromRGB(222, 184, 150)

type ExtraPieza = { transparencia: number?, reflejo: number? }

-- Pieza decorativa soldada a una parte del cuerpo (offset en los ejes de esa parte: X derecha,
-- Y arriba, -Z delante). Los cilindros tienen su eje en X: usa EJE_Y / EJE_Z para girarlos.
local EJE_Y = CFrame.Angles(0, 0, math.pi / 2)
local EJE_Z = CFrame.Angles(0, math.pi / 2, 0)

local function pieza(modelo: Model, parte: BasePart, nombre: string, forma: Enum.PartType, tam: Vector3, off: CFrame, color: Color3, mat: Enum.Material, extra: ExtraPieza?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Shape = forma
	p.Size = tam
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	if extra then
		p.Transparency = extra.transparencia or 0
		p.Reflectance = extra.reflejo or 0
	end
	p.CFrame = parte.CFrame * off
	local w = Instance.new("WeldConstraint")
	w.Part0 = parte
	w.Part1 = p
	w.Parent = p
	p.Parent = modelo
	return p
end

-- Engranaje plano (aro + dientes + eje) mirando a -Z de la parte, centrado en 'centro'
local function engranaje(modelo: Model, parte: BasePart, nombre: string, centro: Vector3, radio: number, color: Color3)
	local base = CFrame.new(centro)
	pieza(modelo, parte, nombre, Enum.PartType.Cylinder, Vector3.new(0.06, radio * 2, radio * 2), base * EJE_Z, color, Enum.Material.Metal, { reflejo = 0.15 })
	pieza(modelo, parte, nombre .. "Eje", Enum.PartType.Cylinder, Vector3.new(0.09, radio * 0.7, radio * 0.7), base * EJE_Z, C_HIERRO, Enum.Material.Metal)
	for i = 0, 7 do
		local a = i * math.pi / 4
		local d = CFrame.Angles(0, 0, a) * CFrame.new(0, radio + 0.035, 0)
		pieza(modelo, parte, nombre .. "Diente", Enum.PartType.Block, Vector3.new(radio * 0.42, 0.09, 0.06), base * d, color, Enum.Material.Metal)
	end
end

local function vapor(padre: Attachment)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Vapor"
	e.Rate = 5
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Speed = NumberRange.new(1.5, 2.5)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Acceleration = Vector3.new(0.4, 1, 0)
	e.Drag = 1
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(240, 240, 245))
	e.LightInfluence = 0.5
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1.1) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = padre
end

local function vestirAlquimista(modelo: Model)
	local function parte(n: string): BasePart?
		local p = modelo:FindFirstChild(n)
		return if p and p:IsA("BasePart") then p else nil
	end
	local cabeza, torso, cadera = parte("Head"), parte("UpperTorso"), parte("LowerTorso")
	local antebrazoIzq, manoDer = parte("LeftLowerArm"), parte("RightHand")
	if not cabeza or not torso or not cadera then
		return
	end
	local H, T, L = cabeza.Size, torso.Size, cadera.Size
	local cara = -H.Z / 2

	-- CABEZA: chistera con gafas de laton, monoculo, bigote y barba corta
	local yAla = H.Y / 2 + 0.02
	pieza(modelo, cabeza, "ChisteraAla", Enum.PartType.Cylinder, Vector3.new(0.08, 1.75, 1.75), CFrame.new(0, yAla, 0) * EJE_Y, C_CHISTERA, Enum.Material.Fabric)
	pieza(modelo, cabeza, "ChisteraCopa", Enum.PartType.Cylinder, Vector3.new(1.15, 1.1, 1.1), CFrame.new(0, yAla + 0.6, 0) * EJE_Y, C_CHISTERA, Enum.Material.Fabric)
	pieza(modelo, cabeza, "ChisteraBanda", Enum.PartType.Cylinder, Vector3.new(0.22, 1.13, 1.13), CFrame.new(0, yAla + 0.17, 0) * EJE_Y, C_COBRE, Enum.Material.Leather)
	pieza(modelo, cabeza, "ChisteraHebilla", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.05), CFrame.new(0.38, yAla + 0.17, -0.45) * CFrame.Angles(0, math.rad(-40), 0), C_LATON, Enum.Material.Metal, { reflejo = 0.2 })
	engranaje(modelo, cabeza, "ChisteraEngranaje", Vector3.new(-0.33, yAla + 0.62, -0.57), 0.17, C_LATON)
	for _, lado in ipairs({ -1, 1 }) do
		local pos = CFrame.new(lado * 0.23, yAla + 0.34, -0.6)
		pieza(modelo, cabeza, "GafaAro", Enum.PartType.Cylinder, Vector3.new(0.2, 0.42, 0.42), pos * EJE_Z, C_LATON, Enum.Material.Metal, { reflejo = 0.25 })
		pieza(modelo, cabeza, "GafaLente", Enum.PartType.Cylinder, Vector3.new(0.05, 0.3, 0.3), pos * CFrame.new(0, 0, -0.09) * EJE_Z, Color3.fromRGB(255, 170, 60), Enum.Material.Neon, { transparencia = 0.35 })
	end
	-- monoculo en el ojo derecho con cadenita
	pieza(modelo, cabeza, "MonoculoAro", Enum.PartType.Cylinder, Vector3.new(0.05, 0.34, 0.34), CFrame.new(0.22, 0.13, cara - 0.03) * EJE_Z, C_LATON, Enum.Material.Metal, { reflejo = 0.3 })
	pieza(modelo, cabeza, "MonoculoLente", Enum.PartType.Cylinder, Vector3.new(0.02, 0.27, 0.27), CFrame.new(0.22, 0.13, cara - 0.05) * EJE_Z, Color3.fromRGB(200, 230, 255), Enum.Material.Glass, { transparencia = 0.5 })
	pieza(modelo, cabeza, "MonoculoCadena", Enum.PartType.Block, Vector3.new(0.03, 0.55, 0.03), CFrame.new(0.36, -0.15, cara - 0.02) * CFrame.Angles(0, 0, math.rad(12)), C_LATON, Enum.Material.Metal)
	-- bigote de manillar y barba corta
	for _, lado in ipairs({ -1, 1 }) do
		pieza(modelo, cabeza, "Bigote", Enum.PartType.Block, Vector3.new(0.36, 0.11, 0.1), CFrame.new(lado * 0.17, -0.13, cara - 0.04) * CFrame.Angles(0, 0, lado * math.rad(-14)), C_CANAS, Enum.Material.Fabric)
		pieza(modelo, cabeza, "BigotePunta", Enum.PartType.Ball, Vector3.new(0.11, 0.11, 0.11), CFrame.new(lado * 0.36, -0.06, cara - 0.04), C_CANAS, Enum.Material.Fabric)
	end
	pieza(modelo, cabeza, "Barba", Enum.PartType.Block, Vector3.new(0.62, 0.3, 0.16), CFrame.new(0, -0.42, cara + 0.02), C_CANAS, Enum.Material.Fabric)

	-- TORSO: chaleco burdeos, solapas, botones y engranaje de laton, hombrera de cobre y correas
	local frente = -T.Z / 2
	pieza(modelo, torso, "Chaleco", Enum.PartType.Block, Vector3.new(T.X * 0.5, T.Y * 0.92, 0.05), CFrame.new(0, -0.02, frente - 0.02), C_CHALECO, Enum.Material.Fabric)
	for _, lado in ipairs({ -1, 1 }) do
		pieza(modelo, torso, "Solapa", Enum.PartType.Block, Vector3.new(0.26, T.Y * 0.85, 0.06), CFrame.new(lado * T.X * 0.3, 0.02, frente - 0.04) * CFrame.Angles(0, 0, lado * math.rad(-7)), C_CUERO_OSCURO, Enum.Material.Leather)
		pieza(modelo, torso, "Correa", Enum.PartType.Block, Vector3.new(0.18, 0.06, T.Z + 0.12), CFrame.new(lado * 0.45, T.Y / 2 + 0.02, 0), C_CUERO_OSCURO, Enum.Material.Leather)
	end
	for i, y in ipairs({ 0.45, 0.15, -0.15, -0.45 }) do
		pieza(modelo, torso, "Boton" .. i, Enum.PartType.Ball, Vector3.new(0.12, 0.12, 0.12), CFrame.new(0.13, y * T.Y / 1.6, frente - 0.06), C_LATON, Enum.Material.Metal, { reflejo = 0.3 })
	end
	pieza(modelo, torso, "Cadenita", Enum.PartType.Block, Vector3.new(0.42, 0.03, 0.03), CFrame.new(-0.05, -0.2, frente - 0.06) * CFrame.Angles(0, 0, math.rad(-18)), C_LATON, Enum.Material.Metal)
	engranaje(modelo, torso, "EngranajePecho", Vector3.new(-T.X * 0.3, T.Y * 0.22, frente - 0.1), 0.2, C_LATON)
	pieza(modelo, torso, "Hombrera", Enum.PartType.Ball, Vector3.new(1.0, 0.55, 1.05), CFrame.new(T.X / 2 + 0.12, T.Y / 2 - 0.08, 0), C_COBRE, Enum.Material.Metal, { reflejo = 0.15 })
	for i = -1, 1 do
		pieza(modelo, torso, "Remache", Enum.PartType.Ball, Vector3.new(0.1, 0.1, 0.1), CFrame.new(T.X / 2 + 0.12 + i * 0.25, T.Y / 2 + 0.17, -0.2), C_LATON, Enum.Material.Metal)
	end

	-- MOCHILA: dos tanques, manometro, tuberia de cobre y chimenea con vapor
	local espalda = T.Z / 2
	pieza(modelo, torso, "TanquePrincipal", Enum.PartType.Cylinder, Vector3.new(1.4, 0.78, 0.78), CFrame.new(-0.36, 0.05, espalda + 0.42) * EJE_Y, C_COBRE, Enum.Material.Metal, { reflejo = 0.12 })
	pieza(modelo, torso, "TanqueAro1", Enum.PartType.Cylinder, Vector3.new(0.08, 0.84, 0.84), CFrame.new(-0.36, 0.45, espalda + 0.42) * EJE_Y, C_LATON, Enum.Material.Metal)
	pieza(modelo, torso, "TanqueAro2", Enum.PartType.Cylinder, Vector3.new(0.08, 0.84, 0.84), CFrame.new(-0.36, -0.35, espalda + 0.42) * EJE_Y, C_LATON, Enum.Material.Metal)
	pieza(modelo, torso, "TanqueSecundario", Enum.PartType.Cylinder, Vector3.new(1.0, 0.52, 0.52), CFrame.new(0.42, -0.12, espalda + 0.33) * EJE_Y, C_LATON, Enum.Material.Metal, { reflejo = 0.2 })
	pieza(modelo, torso, "Manometro", Enum.PartType.Cylinder, Vector3.new(0.1, 0.36, 0.36), CFrame.new(0.42, 0.5, espalda + 0.33) * EJE_Y, C_LATON, Enum.Material.Metal)
	pieza(modelo, torso, "ManometroCristal", Enum.PartType.Cylinder, Vector3.new(0.02, 0.28, 0.28), CFrame.new(0.42, 0.56, espalda + 0.33) * EJE_Y, Color3.fromRGB(245, 240, 220), Enum.Material.Glass, { transparencia = 0.2 })
	pieza(modelo, torso, "Tuberia", Enum.PartType.Cylinder, Vector3.new(1.1, 0.12, 0.12), CFrame.new(0.05, 0.62, espalda + 0.3) * CFrame.Angles(0, 0, math.rad(-35)), C_COBRE, Enum.Material.Metal)
	local chimenea = pieza(modelo, torso, "Chimenea", Enum.PartType.Cylinder, Vector3.new(0.75, 0.24, 0.24), CFrame.new(-0.36, 1.1, espalda + 0.42) * EJE_Y, C_HIERRO, Enum.Material.Metal)
	pieza(modelo, torso, "ChimeneaBoca", Enum.PartType.Cylinder, Vector3.new(0.1, 0.34, 0.34), CFrame.new(-0.36, 1.46, espalda + 0.42) * EJE_Y, C_LATON, Enum.Material.Metal)
	local salida = Instance.new("Attachment")
	salida.Name = "SalidaVapor"
	salida.Position = Vector3.new(0.4, 0, 0) -- extremo superior (el eje del cilindro es X)
	salida.Orientation = Vector3.new(0, 0, -90) -- su +Y apunta al +X de la chimenea (hacia arriba)
	salida.Parent = chimenea
	vapor(salida)

	-- CADERA: cinturon con hebilla, viales brillantes y faldones del abrigo
	pieza(modelo, cadera, "Cinturon", Enum.PartType.Block, Vector3.new(L.X + 0.06, 0.22, L.Z + 0.06), CFrame.new(0, 0.05, 0), C_CUERO_OSCURO, Enum.Material.Leather)
	pieza(modelo, cadera, "Hebilla", Enum.PartType.Block, Vector3.new(0.32, 0.24, 0.05), CFrame.new(0, 0.05, -L.Z / 2 - 0.05), C_LATON, Enum.Material.Metal, { reflejo = 0.3 })
	local colores = { Color3.fromRGB(90, 255, 140), Color3.fromRGB(80, 190, 255), Color3.fromRGB(210, 110, 255) }
	for i, x in ipairs({ -0.75, -0.48, 0.62 }) do
		local base = CFrame.new(x, -0.12, -L.Z / 2 - 0.1)
		pieza(modelo, cadera, "Vial" .. i, Enum.PartType.Cylinder, Vector3.new(0.34, 0.16, 0.16), base * EJE_Y, colores[i], Enum.Material.Neon, { transparencia = 0.15 })
		pieza(modelo, cadera, "VialTapon" .. i, Enum.PartType.Cylinder, Vector3.new(0.07, 0.19, 0.19), base * CFrame.new(0, 0.2, 0) * EJE_Y, C_LATON, Enum.Material.Metal)
	end
	for _, lado in ipairs({ -1, 1 }) do
		pieza(modelo, cadera, "Faldon", Enum.PartType.Block, Vector3.new(L.X / 2 - 0.05, 1.9, 0.08), CFrame.new(lado * (L.X / 4 + 0.02), -1.0, L.Z / 2 + 0.08) * CFrame.Angles(math.rad(6), 0, 0), C_CUERO, Enum.Material.Leather)
		pieza(modelo, cadera, "FaldonLateral", Enum.PartType.Block, Vector3.new(0.08, 1.7, L.Z * 0.8), CFrame.new(lado * (L.X / 2 + 0.06), -0.9, 0.05) * CFrame.Angles(0, 0, lado * math.rad(4)), C_CUERO, Enum.Material.Leather)
	end

	-- BRAZOS: guantelete mecanico en el antebrazo izquierdo y matraz brillante en la mano derecha
	if antebrazoIzq then
		local S = antebrazoIzq.Size
		pieza(modelo, antebrazoIzq, "Guantelete", Enum.PartType.Block, Vector3.new(S.X + 0.1, S.Y * 0.75, S.Z + 0.1), CFrame.new(0, -0.05, 0), C_LATON, Enum.Material.Metal, { reflejo = 0.15 })
		pieza(modelo, antebrazoIzq, "GuanteleteTubo", Enum.PartType.Cylinder, Vector3.new(S.Y * 0.6, 0.13, 0.13), CFrame.new(-S.X / 2 - 0.08, -0.05, 0) * EJE_Y, Color3.fromRGB(80, 230, 255), Enum.Material.Neon, { transparencia = 0.1 })
		local base = CFrame.new(0, -0.05, -S.Z / 2 - 0.06)
		pieza(modelo, antebrazoIzq, "GuanteleteEngranaje", Enum.PartType.Cylinder, Vector3.new(0.06, 0.34, 0.34), base * EJE_Z, C_COBRE, Enum.Material.Metal)
	end
	if manoDer then
		local base = CFrame.new(0, -manoDer.Size.Y / 2 - 0.22, -0.05)
		local matraz = pieza(modelo, manoDer, "Matraz", Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), base, Color3.fromRGB(190, 240, 255), Enum.Material.Glass, { transparencia = 0.45 })
		pieza(modelo, manoDer, "MatrazLiquido", Enum.PartType.Ball, Vector3.new(0.38, 0.38, 0.38), base * CFrame.new(0, -0.04, 0), Color3.fromRGB(90, 255, 140), Enum.Material.Neon, { transparencia = 0.2 })
		pieza(modelo, manoDer, "MatrazCuello", Enum.PartType.Cylinder, Vector3.new(0.26, 0.14, 0.14), base * CFrame.new(0, 0.3, 0) * EJE_Y, Color3.fromRGB(190, 240, 255), Enum.Material.Glass, { transparencia = 0.45 })
		local luz = Instance.new("PointLight")
		luz.Color = Color3.fromRGB(90, 255, 140)
		luz.Brightness = 0.8
		luz.Range = 5
		luz.Shadows = false
		luz.Parent = matraz
	end
end

local function crearNPC(): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = C_PIEL
	desc.LeftArmColor = C_CUERO -- mangas del abrigo y guantes de cuero
	desc.RightArmColor = C_CUERO
	desc.TorsoColor = C_CUERO
	desc.LeftLegColor = C_PANTALON -- pantalon y botas oscuras
	desc.RightLegColor = C_PANTALON
	local ok, modelo = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not modelo then
		warn("[SistemaAlquimista] No se pudo crear el NPC: " .. tostring(modelo))
		return nil
	end
	modelo.Name = NOMBRE_NPC
	-- Fuera los accesorios por defecto (el pelo tapaba la chistera)
	for _, hijo in ipairs(modelo:GetChildren()) do
		if hijo:IsA("Accessory") or hijo:IsA("Hat") then
			hijo:Destroy()
		end
	end
	vestirAlquimista(modelo)
	return modelo
end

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
	-- Bocanadas sincronizadas con la animacion de UsoPipa: la brasa se aviva en cada calada y al
	-- apartar la pipa sale una bocanada del extremo (la cazoleta).
	local handle = pipa:FindFirstChild("Handle")
	local emisor = handle and handle:FindFirstChild("Humo", true)
	local visual = pipa:FindFirstChild("VisualPipa")
	local brasa = visual and visual:FindFirstChild("Brasa")
	local luz = brasa and brasa:FindFirstChild("LuzBrasa")
	for _, momento in ipairs(MOMENTOS_BOCANADA) do
		task.delay(momento[1] * DURACION_HUMO, function()
			if pipa:GetAttribute("Calada") ~= token or not pipa.Parent then
				return
			end
			if luz and luz:IsA("PointLight") then
				luz.Brightness = 3 -- calada: la brasa se aviva
				task.delay(0.6, function()
					if pipa:GetAttribute("Calada") == token then
						luz.Brightness = 1.6
					end
				end)
			end
			if emisor and emisor:IsA("ParticleEmitter") then
				task.delay(momento[2] * DURACION_HUMO, function()
					if pipa:GetAttribute("Calada") == token then
						emisor:Emit(10) -- bocanada
					end
				end)
			end
		end)
	end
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
