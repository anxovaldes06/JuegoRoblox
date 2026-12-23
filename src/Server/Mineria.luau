--!strict
-- Mineria (ModuleScript en ServerScriptService): picar vetas de Cuarzo, Carbon y Hierro con el Pico.
--
--   * Vetas: Models de Workspace.MapaMedieval con el atributo TipoRecurso = "Cuarzo" | "Carbon" | "Hierro"
--     (VetaCuarzo_N de ZonaGolems, VetaCarbon_N de ZonaCarbon y VetaHierro_N de ZonaMinasHierro).
--   * Hierro (2026-12-01): mismo sistema; +1 a Perfil.Hierro, que se funde con Carbon en el horno de la
--     Herreria (SistemaForjaHierro). Las piezas de mena llevan el atributo Mineral = true.
--   * Amatista (2026-12-05): VetaAmatista_N de ZonaMinasAmatista; +1 a Perfil.Amatista (se vende al Mercader).
--   * SistemaNPCsChozas llama a Mineria.golpear(player, character) en el instante del impacto de la
--     animacion del Pico. El servidor elige la veta: la mas cercana delante del jugador (sin confiar en
--     el cliente). Cada golpe suma +1 al IntValue Perfil.<Tipo>, que SistemaInventario muestra en la
--     mochila como material apilable.
--   * Cuarzo y Carbon siguen EXACTAMENTE el mismo sistema: solo se obtienen picando (no hay prompt de E
--     ni hace falta mision). Cada veta tiene CARGAS golpes; al agotarse se apaga (cristales/carbon
--     semitransparentes y sin luz) y se regenera a los REGENERACION segundos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local Mineria = {}

export type InfoMaterial = {
	visible: string,
	colores: { Color3 },
}

Mineria.MATERIALES = {
	Cuarzo = { visible = "Cuarzo", colores = { Color3.fromRGB(250, 230, 255), Color3.fromRGB(196, 150, 224) } },
	Carbon = { visible = "Carbón", colores = { Color3.fromRGB(34, 32, 34), Color3.fromRGB(255, 120, 40) } },
	Hierro = { visible = "Hierro", colores = { Color3.fromRGB(140, 76, 52), Color3.fromRGB(186, 188, 196) } },
	-- (2026-12-05) Vetas de las Minas de Amatista (VetaAmatista_N, ZonaMinasAmatista): mismo sistema que el hierro
	Amatista = { visible = "Amatista", colores = { Color3.fromRGB(150, 72, 220), Color3.fromRGB(232, 200, 255) } },
} :: { [string]: InfoMaterial }

local ALCANCE = 7 -- studs entre el HumanoidRootPart y la superficie de la veta
local CARGAS = 6 -- golpes por veta antes de agotarse
local REGENERACION = 45 -- segundos hasta que la veta vuelve a dar mineral
local TRANSPARENCIA_AGOTADA = 0.75

type Veta = {
	modelo: Model,
	tipo: string,
	partes: { [BasePart]: number }, -- piezas de mineral -> transparencia original
	luces: { Light },
}

local vetas: { [Model]: Veta } = {}
local ultimoAviso: { [Player]: number } = {}

local function remoteAviso(): RemoteEvent?
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local r = remotes and remotes:FindFirstChild("Aviso")
	return if r and r:IsA("RemoteEvent") then r else nil
end

local function avisar(player: Player, texto: string, limitar: boolean?)
	if limitar then
		local ahora = os.clock()
		if ahora - (ultimoAviso[player] or 0) < 1.2 then
			return
		end
		ultimoAviso[player] = ahora
	end
	local r = remoteAviso()
	if r then
		r:FireClient(player, texto)
	end
end

local function esPiezaMineral(p: BasePart, tipo: string): boolean
	if p:GetAttribute("Mineral") == true then
		return true
	end
	local n = string.lower(p.Name)
	if tipo == "Cuarzo" then
		return string.find(n, "cristal", 1, true) ~= nil or string.find(n, "vetacuarzo", 1, true) ~= nil
	elseif tipo == "Hierro" then
		return string.find(n, "mena", 1, true) ~= nil or string.find(n, "hierro", 1, true) ~= nil
	elseif tipo == "Amatista" then
		return string.find(n, "amatista", 1, true) ~= nil or string.find(n, "cristal", 1, true) ~= nil
	end
	return string.find(n, "carbon", 1, true) ~= nil or string.find(n, "brasa", 1, true) ~= nil
end

local function tipoDeVeta(m: Model): string?
	local t = m:GetAttribute("TipoRecurso")
	if type(t) == "string" and Mineria.MATERIALES[t] then
		return t
	end
	if string.find(m.Name, "VetaCarbon", 1, true) then
		return "Carbon"
	end
	if string.find(m.Name, "VetaCuarzo", 1, true) then
		return "Cuarzo"
	end
	if string.find(m.Name, "VetaHierro", 1, true) then
		return "Hierro"
	end
	if string.find(m.Name, "VetaAmatista", 1, true) then
		return "Amatista"
	end
	return nil
end

function Mineria.registrar(m: Model)
	if vetas[m] then
		return
	end
	local tipo = tipoDeVeta(m)
	if not tipo then
		return
	end
	local partes: { [BasePart]: number } = {}
	local luces: { Light } = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and esPiezaMineral(d, tipo) then
			partes[d] = d.Transparency
		elseif d:IsA("Light") then
			table.insert(luces, d)
		end
	end
	vetas[m] = { modelo = m, tipo = tipo, partes = partes, luces = luces }
	if type(m:GetAttribute("Cargas")) ~= "number" then
		m:SetAttribute("Cargas", CARGAS)
	end
	m:SetAttribute("Agotada", false)
	m.AncestryChanged:Connect(function(_, padre)
		if not padre then
			vetas[m] = nil
		end
	end)
end

local function escanear(raiz: Instance)
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("Model") then
			Mineria.registrar(d)
		end
	end
end

-- Punto de la caja del modelo mas cercano a 'pos' (y su distancia).
local function puntoMasCercano(m: Model, pos: Vector3): (Vector3, number)
	local cf, tam = m:GetBoundingBox()
	local local_ = cf:PointToObjectSpace(pos)
	local mitad = tam / 2
	local c = Vector3.new(
		math.clamp(local_.X, -mitad.X, mitad.X),
		math.clamp(local_.Y, -mitad.Y, mitad.Y),
		math.clamp(local_.Z, -mitad.Z, mitad.Z)
	)
	local mundo = cf:PointToWorldSpace(c)
	return mundo, (mundo - pos).Magnitude
end

local function vetaObjetivo(raiz: BasePart): (Veta?, Vector3?)
	local mejor: Veta? = nil
	local mejorPunto: Vector3? = nil
	local mejorD = ALCANCE
	local frente = Vector3.new(raiz.CFrame.LookVector.X, 0, raiz.CFrame.LookVector.Z)
	frente = if frente.Magnitude > 0.01 then frente.Unit else Vector3.new(0, 0, -1)
	for m, v in pairs(vetas) do
		if m.Parent then
			local punto, d = puntoMasCercano(m, raiz.Position)
			if d <= mejorD then
				local hacia = Vector3.new(punto.X - raiz.Position.X, 0, punto.Z - raiz.Position.Z)
				-- delante del jugador (o pegado a la roca)
				if d < 2.5 or hacia.Magnitude < 0.5 or frente:Dot(hacia.Unit) >= 0.15 then
					mejor = v
					mejorPunto = punto
					mejorD = d
				end
			end
		end
	end
	return mejor, mejorPunto
end

local function fijarAgotada(v: Veta, agotada: boolean)
	v.modelo:SetAttribute("Agotada", agotada)
	for parte, original in pairs(v.partes) do
		if parte.Parent then
			parte.Transparency = if agotada then math.max(original, TRANSPARENCIA_AGOTADA) else original
		end
	end
	for _, l in ipairs(v.luces) do
		if l.Parent then
			l.Enabled = not agotada
		end
	end
end

local function esquirlas(v: Veta, punto: Vector3)
	local info = Mineria.MATERIALES[v.tipo]
	local soporte = Instance.new("Part")
	soporte.Name = "EsquirlasMineria"
	soporte.Anchored = true
	soporte.CanCollide = false
	soporte.CanQuery = false
	soporte.CanTouch = false
	soporte.Transparency = 1
	soporte.Size = Vector3.new(0.2, 0.2, 0.2)
	soporte.CFrame = CFrame.new(punto)
	soporte.Parent = Workspace
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(6, 12)
	e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-260, 260)
	e.Color = ColorSequence.new(info.colores[1], info.colores[2])
	e.LightEmission = if v.tipo == "Carbon" then 0.3 elseif v.tipo == "Hierro" then 0.15 elseif v.tipo == "Amatista" then 0.8 else 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.08) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = soporte
	e:Emit(14)
	Debris:AddItem(soporte, 1.5)
end

local function sumarMaterial(player: Player, tipo: string): number
	local perfil = player:FindFirstChild("Perfil")
	if not perfil then
		return 0
	end
	local v = perfil:FindFirstChild(tipo)
	if not v or not v:IsA("IntValue") then
		local nuevo = Instance.new("IntValue")
		nuevo.Name = tipo
		nuevo.Value = 0
		nuevo.Parent = perfil
		v = nuevo
	end
	local valor = v :: IntValue
	valor.Value += 1
	return valor.Value
end

-- Golpe del Pico. Devuelve el tipo de mineral obtenido (o nil si no habia veta delante).
function Mineria.golpear(player: Player, character: Model): (string?, Vector3?)
	local raiz = character:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil, nil
	end
	local v, punto = vetaObjetivo(raiz)
	if not v or not punto then
		return nil, nil
	end
	local m = v.modelo
	local info = Mineria.MATERIALES[v.tipo]
	if m:GetAttribute("Agotada") == true then
		avisar(player, string.format("Veta de %s agotada: vuelve dentro de un rato", info.visible), true)
		return nil, punto
	end
	if player:GetAttribute("DatosCargados") ~= true then
		avisar(player, "Tus datos aún se están cargando", true)
		return nil, punto
	end

	local cargas = m:GetAttribute("Cargas")
	local restantes = (if type(cargas) == "number" then cargas else CARGAS) - 1
	m:SetAttribute("Cargas", math.max(0, restantes))
	local total = sumarMaterial(player, v.tipo)
	esquirlas(v, punto)
	avisar(player, string.format("+1 %s (llevas %d)", info.visible, total))

	if restantes <= 0 then
		fijarAgotada(v, true)
		task.delay(REGENERACION, function()
			if m.Parent then
				m:SetAttribute("Cargas", CARGAS)
				fijarAgotada(v, false)
			end
		end)
	end
	return v.tipo, punto
end

--------------------------------------------------------------------------------
-- Registro de vetas
--------------------------------------------------------------------------------

local mapasVigilados: { [Instance]: boolean } = {}
local function vigilarMapa(mapa: Instance)
	if mapasVigilados[mapa] then
		return
	end
	mapasVigilados[mapa] = true
	escanear(mapa)
	mapa.DescendantAdded:Connect(function(d)
		if d:IsA("Model") then
			-- las piezas llegan despues que el Model: se registra al final del frame
			task.defer(Mineria.registrar, d)
		end
	end)
end

local mapa = Workspace:FindFirstChild("MapaMedieval")
if mapa then
	vigilarMapa(mapa)
end
Workspace.ChildAdded:Connect(function(hijo)
	if hijo.Name == "MapaMedieval" then
		task.wait(0.2)
		vigilarMapa(hijo)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	ultimoAviso[player] = nil
end)

return Mineria
