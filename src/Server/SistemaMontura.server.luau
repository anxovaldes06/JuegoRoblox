--!strict
-- SistemaMontura (ServerScriptService, 2026-12-04): autoridad de la MONTURA (el caballo del jugador, tecla V).
-- (Las MASCOTAS acompanantes son otra cosa: ranura AM1, SistemaMascotas / MascotasJugadores.)
--
--   * Establo: el ProximityPrompt "HablarJinete" del Caballero Jinete lo atiende SistemaJinete (mision del
--     Jinete y el Mago, 2026-12-05): tras su ventana de dialogo (o directo con la mision completada) llama a
--     ServerStorage.EventosMontura.AbrirEstablo (BindableFunction), que abre su menu (AbrirMenuNPC, el mismo
--     menu de NPC que el Mercader y el Herrero). Hasta Perfil.MisionJineteMago = 4 el menu se ve con todo
--     BLOQUEADO y no se compra nada (validado aqui y en SistemaMascotas).
--     Dos pestanas:
--       - MONTURA: comprar el caballo (ConfigMontura.PRECIO_CABALLO Oro) -> Perfil.TieneMontura = 1.
--       - MASCOTAS: invocadores de mascota (ReplicatedStorage.Mascotas); la compra la hace SistemaMascotas
--         (ServerStorage.EventosMascotas.ComprarMascota).
--     Las acciones llegan por AccionMenuNPC("Jinete", id) y se validan aqui (distancia al jinete, cerrojo).
--   * AlternarMontura (cliente -> servidor, sin argumentos): tecla V / boton tactil Montura.
--       - Desmontado: valida que tenga caballo, que este vivo y en el suelo, que no este aturdido, ni en
--         guardia, ni a mitad de un tajo / mazazo / voltereta, ni dentro de una estructura cerrada (iglesia,
--         casas, torre...), y que haya sitio junto a el. Invoca su caballo (copia de
--         ServerStorage.PlantillaCaballo a ConfigMontura.ALTURA_CABALLO, ModelStreamingMode = Atomic,
--         etiqueta MonturaJugador) mirando hacia donde mira el jugador, lo sienta en la silla (Seat) a la altura
--         justa de su cadera y le da la propiedad de red del caballo: lo conduce ControlMontura.
--       - Montado: lo baja por el lado libre del caballo y guarda el caballo con una nube de polvo y un sonido.
--     Enfriamiento ConfigMontura.ENFRIAMIENTO entre invocar y guardar (atributo MonturaListaEn del Player).
--     Espacio / boton de saltar hacen saltar al caballo (ControlMontura desactiva el estado Jumping del jinete,
--     asi que ya no le bajan de la silla); para bajar, V. Si aun asi deja la silla, muere o reaparece, el caballo
--     se guarda solo.
--   * EstadoMontura (servidor -> cliente): { montado, listaEn, mensaje? } tras cada cambio.
--   * Atributos del Player: Montado (bool; AnimacionJugadores pone la pose de jinete en los demas
--     clientes), MonturaListaEn, TieneMontura (lo publica EstadisticasJugador).
--   * Antitrampas: el caballo es del cliente en la red; el servidor mide su velocidad horizontal y, si supera
--     VEL_GALOPE x MARGEN_VELOCIDAD varias veces seguidas, lo baja del caballo.
--   * API de servidor ServerStorage.EventosMontura.AlternarMontura (BindableFunction, para pruebas en Studio).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ConfigMontura = require(ReplicatedStorage:WaitForChild("ConfigMontura"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local ModeloJinete = require(ServerStorage:WaitForChild("HerramientasMapa"):WaitForChild("ModeloJinete"))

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

local AlternarMontura = asegurarRemote("AlternarMontura")
local EstadoMontura = asegurarRemote("EstadoMontura")
local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")
local Aviso = asegurarRemote("Aviso")

local ETIQUETA = ConfigMontura.ETIQUETA
local TIPO_MENU = "Jinete"
-- (2026-12-05) El establo solo abre con la mision del Jinete y el Mago completada
local CAMPO_MISION = "MisionJineteMago"
local MISION_COMPLETADA = 4
local AVISO_ESTABLO_CERRADO = "El establo del Caballero Jinete sigue cerrado: habla con él para ganarte su confianza"
local SONIDO_CASCOS = "rbxasset://sounds/action_jump_land.mp3"
local TEXTURA_POLVO = "rbxasset://textures/particles/smoke_main.dds"

-- Cadera del jinete sobre la silla (studs): radio del muslo + cuero
local CADERA_SOBRE_SILLA = 0.45
-- Tras un tajo / mazazo / voltereta no se puede montar durante estos segundos
local BLOQUEO_COMBATE = 0.8
-- Estructuras cerradas: no se puede invocar el caballo dentro (Workspace.<nombre> o que empiece asi)
local ESTRUCTURAS: { string } = {
	"Church",
	"CasaAlquimista",
	"CasaMinero",
	"CasaPicapedrero",
	"TorreMago",
	"ChozaGrande",
	"HigherHouse",
	"MedievalHouse", -- MedievalHouse_1.._6 y MedievalHouseWithStore
}

--------------------------------------------------------------------------------
-- Plantilla y medidas del caballo
--------------------------------------------------------------------------------

local plantilla: Model? = nil
local asientoLocal: Vector3? = nil -- asiento en el espacio de la malla (medido en el caballo del establo)

local function prepararPlantilla(): Model?
	if plantilla and plantilla.Parent then
		return plantilla
	end
	local ok, err = pcall(ModeloJinete.calibrarEstablo)
	if not ok then
		warn("[SistemaMontura] No se pudo calibrar el establo: " .. tostring(err))
	end
	local p = ServerStorage:FindFirstChild("PlantillaCaballo") or Workspace:FindFirstChild("Caballo")
	if not p or not p:IsA("Model") or not ModeloJinete.mallaConHuesos(p) then
		warn("[SistemaMontura] Falta ServerStorage.PlantillaCaballo (o Workspace.Caballo): no hay caballos")
		return nil
	end
	plantilla = p
	-- La silla se mide con raycasts en el caballo del establo (esta en Workspace); misma malla y escala
	local establo = Workspace:FindFirstChild("Caballo")
	local malla = establo and ModeloJinete.mallaConHuesos(establo)
	if malla then
		local perfil = ModeloJinete.medirMontura(malla)
		asientoLocal = malla.CFrame:PointToObjectSpace(perfil.asiento)
	end
	return p
end

local function horizontal(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-4 then h.Unit else Vector3.new(0, 0, -1)
end

--------------------------------------------------------------------------------
-- Estado por jugador
--------------------------------------------------------------------------------

type Montura = {
	modelo: Model,
	raiz: BasePart,
	asiento: Seat,
	malla: BasePart,
	conexiones: { RBXScriptConnection },
	ultimaPos: Vector3,
	avisos: number,
	guardando: boolean,
}

local monturas: { [Player]: Montura } = {}
local cerrojo: { [Player]: boolean } = {}
local listaEn: { [Player]: number } = {} -- os.clock()
local ultimoCombate: { [Player]: number } = {}

local carpetaMonturas = Workspace:FindFirstChild("Monturas")
if not carpetaMonturas then
	local f = Instance.new("Folder")
	f.Name = "Monturas"
	f.Parent = Workspace
	carpetaMonturas = f
end

local function publicarEstado(player: Player, mensaje: string?)
	local montado = monturas[player] ~= nil
	local restante = math.max(0, (listaEn[player] or 0) - os.clock())
	local listaServidor = Workspace:GetServerTimeNow() + restante
	player:SetAttribute(ConfigMontura.ATRIBUTO_MONTADO, montado)
	player:SetAttribute(ConfigMontura.ATRIBUTO_LISTA_EN, listaServidor)
	EstadoMontura:FireClient(player, { montado = montado, listaEn = listaServidor, mensaje = mensaje })
end

local function avisar(player: Player, mensaje: string)
	Aviso:FireClient(player, mensaje)
	EstadoMontura:FireClient(player, {
		montado = monturas[player] ~= nil,
		listaEn = player:GetAttribute(ConfigMontura.ATRIBUTO_LISTA_EN),
		mensaje = mensaje,
	})
end

local function tieneMontura(player: Player): boolean
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild("TieneMontura")
	return v ~= nil and v:IsA("IntValue") and v.Value >= 1
end

--------------------------------------------------------------------------------
-- Comprobaciones
--------------------------------------------------------------------------------

-- Cajas (CFrame + tamano) de las estructuras cerradas, recalculadas cada minuto
local cajasEstructuras: { { modelo: Model, cf: CFrame, tam: Vector3 } } = {}
local cajasEn = -math.huge

local function esEstructura(nombre: string): boolean
	for _, prefijo in ipairs(ESTRUCTURAS) do
		if string.sub(nombre, 1, #prefijo) == prefijo then
			return true
		end
	end
	return false
end

local function actualizarCajas()
	if os.clock() - cajasEn < 60 then
		return
	end
	cajasEn = os.clock()
	table.clear(cajasEstructuras)
	for _, hijo in ipairs(Workspace:GetChildren()) do
		if hijo:IsA("Model") and esEstructura(hijo.Name) then
			local cf, tam = hijo:GetBoundingBox()
			table.insert(cajasEstructuras, { modelo = hijo, cf = cf, tam = tam })
		end
	end
end

-- Dentro de una estructura cerrada: el punto esta en su caja Y tiene un techo de esa estructura encima
local function dentroDeEstructura(pos: Vector3, excluir: { Instance }): string?
	actualizarCajas()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	for _, c in ipairs(cajasEstructuras) do
		if c.modelo.Parent then
			local l = c.cf:PointToObjectSpace(pos)
			local medio = c.tam / 2 - Vector3.new(0.5, 0, 0.5)
			if math.abs(l.X) <= medio.X and math.abs(l.Y) <= medio.Y and math.abs(l.Z) <= medio.Z then
				local techo = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, 45, 0), params)
				if techo and techo.Instance:IsDescendantOf(c.modelo) then
					return c.modelo.Name
				end
			end
		end
	end
	return nil
end

local ESTADOS_PROHIBIDOS: { [Enum.HumanoidStateType]: string } = {
	[Enum.HumanoidStateType.Dead] = "Estas muerto",
	[Enum.HumanoidStateType.Ragdoll] = "Estas en el suelo",
	[Enum.HumanoidStateType.FallingDown] = "Estas en el suelo",
	[Enum.HumanoidStateType.PlatformStanding] = "No puedes montar ahora",
	[Enum.HumanoidStateType.Swimming] = "No puedes montar nadando",
	[Enum.HumanoidStateType.Climbing] = "No puedes montar trepando",
	[Enum.HumanoidStateType.Seated] = "Ya estas sentado",
	[Enum.HumanoidStateType.Freefall] = "Tienes que estar en el suelo",
	[Enum.HumanoidStateType.Jumping] = "Tienes que estar en el suelo",
}

local function motivoNoMontar(player: Player, hum: Humanoid, raiz: BasePart): string?
	if hum.Health <= 0 then
		return "Estas muerto"
	end
	local prohibido = ESTADOS_PROHIBIDOS[hum:GetState()]
	if prohibido then
		return prohibido
	end
	if hum.Sit or hum.FloorMaterial == Enum.Material.Air then
		return "Tienes que estar en el suelo"
	end
	local char = hum.Parent
	local aturdido = player:GetAttribute("AturdidoHasta") or (char and char:GetAttribute("AturdidoHasta"))
	if type(aturdido) == "number" and aturdido > os.clock() then
		return "Estas aturdido"
	end
	if player:GetAttribute("Bloqueando") == true then
		return "Baja el escudo para montar"
	end
	if os.clock() - (ultimoCombate[player] or -math.huge) < BLOQUEO_COMBATE then
		return "Termina el ataque o la voltereta antes de montar"
	end
	local excluir: { Instance } = {}
	if char then
		table.insert(excluir, char)
	end
	local estructura = dentroDeEstructura(raiz.Position, excluir)
	if estructura then
		return "No cabe un caballo aquí dentro: sal al exterior"
	end
	return nil
end

--------------------------------------------------------------------------------
-- Efectos
--------------------------------------------------------------------------------

local function nubePolvo(pos: Vector3, cantidad: number)
	local p = Instance.new("Part")
	p.Name = "PolvoMontura"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEXTURA_POLVO
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(180, 30)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
	e.Transparency = NumberSequence.new(0.35, 1)
	e.Color = ColorSequence.new(Color3.fromRGB(196, 176, 140))
	e.Parent = p
	local s = Instance.new("Sound")
	s.SoundId = SONIDO_CASCOS
	s.Volume = 0.45
	s.PlaybackSpeed = 0.72
	s.RollOffMaxDistance = 60
	s.Parent = p
	p.Parent = Workspace
	e:Emit(cantidad)
	s:Play()
	Debris:AddItem(p, 2)
end

--------------------------------------------------------------------------------
-- Caballo
--------------------------------------------------------------------------------

-- Copia la plantilla a escala, mirando a `frente`, con la malla centrada en `centroMalla`.
local function crearCaballo(player: Player, centroMalla: Vector3, frente: Vector3): (Model?, BasePart?, Seat?, BasePart?)
	local p = prepararPlantilla()
	if not p then
		return nil, nil, nil, nil
	end
	local modelo = p:Clone()
	modelo.Name = "Montura_" .. tostring(player.UserId)
	for _, etiqueta in ipairs(CollectionService:GetTags(modelo)) do
		CollectionService:RemoveTag(modelo, etiqueta)
	end
	ModeloJinete.escalarCaballo(modelo)
	local malla = ModeloJinete.mallaConHuesos(modelo)
	if not malla then
		modelo:Destroy()
		return nil, nil, nil, nil
	end
	local cabeza = malla:FindFirstChild("head", true)
	local sx = if cabeza and cabeza:IsA("Bone") and malla.CFrame:PointToObjectSpace(cabeza.WorldPosition).X < 0 then -1 else 1
	local rot = CFrame.fromMatrix(Vector3.zero, frente * sx, Vector3.yAxis)
	modelo:PivotTo(CFrame.new(centroMalla) * rot * malla.CFrame:ToObjectSpace(modelo:GetPivot()))

	-- Solo la raiz colisiona (caja del cuerpo, por encima de las patas): la malla y los adornos no, asi el
	-- caballo no se engancha con bordillos ni con las esquinas de las paredes.
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	local tam = malla.Size
	local raiz = Instance.new("Part")
	raiz.Name = "RaizMontura"
	raiz.Size = Vector3.new(tam.Z * 0.8, tam.Y * 0.28, tam.X * 0.6)
	raiz.Transparency = 1
	raiz.CanCollide = true
	raiz.CanTouch = false
	raiz.CanQuery = false
	raiz.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 1, 1)
	-- (2026-12-12) El CABALLO manda en el ensamblaje caballo + jinete. Sin esto, al sentarse (SeatWeld) Roblox
	-- elegia como raiz el HumanoidRootPart del jugador y recolocaba el CABALLO bajo el: la malla quedaba con el
	-- centro en el suelo (~3.7 studs hundida) y ControlMontura lo subia a 30 studs/s, lo que AnimacionCaballos
	-- tomaba por un salto (patas recogidas ~3 s: el caballo "flotando" al montar).
	raiz.RootPriority = 127
	local centroCuerpo = malla.Position + frente * (-0.075 * tam.X) + Vector3.yAxis * (0.03 * tam.Y)
	raiz.CFrame = CFrame.lookAt(centroCuerpo, centroCuerpo + frente)
	raiz.Parent = modelo
	modelo.PrimaryPart = raiz
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d ~= raiz then
			local w = Instance.new("WeldConstraint")
			w.Part0 = raiz
			w.Part1 = d
			w.Parent = d
		end
	end

	-- Silla: la parte de arriba del Seat queda en el asiento medido
	local local_ = asientoLocal or Vector3.new(-sx * 0.1024 * tam.X, 0.205 * tam.Y, 0)
	local puntoAsiento = malla.CFrame:PointToWorldSpace(local_)
	local asiento = Instance.new("Seat")
	asiento.Name = "AsientoMontura"
	asiento.Size = Vector3.new(1.6, 0.4, 1.6)
	asiento.Transparency = 1
	asiento.CanCollide = false
	asiento.CanTouch = false -- nadie se sienta por tocarlo: solo el servidor sienta al dueno
	asiento.CanQuery = false
	asiento.Massless = true
	asiento.Anchored = false
	asiento.CFrame = CFrame.lookAt(puntoAsiento, puntoAsiento + frente) * CFrame.new(0, -asiento.Size.Y / 2, 0)
	asiento.Parent = modelo
	local w = Instance.new("WeldConstraint")
	w.Part0 = raiz
	w.Part1 = asiento
	w.Parent = asiento

	-- Motor: velocidad y giro los fija el cliente del jinete (ControlMontura, propietario de red)
	local at = Instance.new("Attachment")
	at.Name = "AtMontura"
	at.Parent = raiz
	local lv = Instance.new("LinearVelocity")
	lv.Name = "VelocidadMontura"
	lv.Attachment0 = at
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = 1e7
	lv.VectorVelocity = Vector3.zero
	lv.Parent = raiz
	local ao = Instance.new("AlignOrientation")
	ao.Name = "GiroMontura"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = at
	ao.MaxTorque = 1e7
	ao.Responsiveness = 30
	ao.CFrame = CFrame.lookAt(Vector3.zero, frente)
	ao.Parent = raiz

	modelo:SetAttribute("Dueno", player.UserId)
	modelo:SetAttribute("AlturaRaiz", raiz.Position.Y - (malla.Position.Y - tam.Y / 2))
	modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(modelo, ETIQUETA)
	modelo.Parent = carpetaMonturas
	return modelo, raiz, asiento, malla
end

-- Hueco libre junto al jugador para un caballo mirando a `frente`. Devuelve el centro de la malla.
local function buscarHueco(char: Model, raiz: BasePart, frente: Vector3): Vector3?
	local p = prepararPlantilla()
	local mallaPlantilla = p and ModeloJinete.mallaConHuesos(p)
	if not mallaPlantilla then
		return nil
	end
	local escala = ConfigMontura.ALTURA_CABALLO / mallaPlantilla.Size.Y
	local tam = mallaPlantilla.Size * escala -- largo (X), alto (Y), ancho (Z)
	local derecha = frente:Cross(Vector3.yAxis)
	local excluir: { Instance } = { char }
	for _, m in ipairs(CollectionService:GetTagged(ETIQUETA)) do
		table.insert(excluir, m)
	end
	-- (2026-12-12) Suelo SOLIDO (ConfigMontura.parametrosSuelo): antes el caballo podia aparecer encima de una planta
	-- o de una pieza invisible sin colision y ControlMontura lo mantenia flotando a esa altura. Con agua: se rechaza.
	local rayos = ConfigMontura.parametrosSuelo(excluir, true)
	local solape = OverlapParams.new()
	solape.FilterType = Enum.RaycastFilterType.Exclude
	solape.FilterDescendantsInstances = excluir
	solape.RespectCanCollide = true
	local lado = tam.Z / 2 + 2
	for _, desplazamiento in ipairs({ derecha * lado, -derecha * lado, -frente * (tam.X * 0.6), frente * (tam.X * 0.6) }) do
		local punto = raiz.Position + desplazamiento
		local suelo = Workspace:Raycast(punto + Vector3.new(0, 6, 0), Vector3.new(0, -24, 0), rayos)
		if suelo and suelo.Material ~= Enum.Material.Water then
			local centro = Vector3.new(punto.X, suelo.Position.Y + tam.Y / 2, punto.Z)
			-- Caja del cuerpo y el cuello (por encima de las rodillas): ahi no puede haber paredes ni postes
			local caja = CFrame.lookAt(centro, centro + frente) * CFrame.new(0, tam.Y * 0.05, 0)
			local ocupado = Workspace:GetPartBoundsInBox(caja, Vector3.new(tam.Z * 0.95, tam.Y * 0.6, tam.X * 0.85), solape)
			if #ocupado == 0 then
				return centro
			end
		end
	end
	return nil
end

-- Altura del HumanoidRootPart sobre la cadera (para sentarlo justo en la silla, sea cual sea el avatar)
local function caderaEnRaiz(char: Model, raiz: BasePart): number
	local inferior = char:FindFirstChild("LowerTorso")
	local adjunto = inferior and inferior:FindFirstChild("RightHipRigAttachment")
	if adjunto and adjunto:IsA("Attachment") then
		return raiz.CFrame:PointToObjectSpace(adjunto.WorldPosition).Y
	end
	local torso = char:FindFirstChild("Torso") -- R6
	if torso and torso:IsA("BasePart") then
		return -1
	end
	return -0.6
end

local guardar: (player: Player, motivo: string?) -> ()

local function invocar(player: Player): (boolean, string?)
	if not tieneMontura(player) then
		return false, "Aún no tienes caballo: cómpralo al Caballero Jinete del establo"
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or not raiz or not raiz:IsA("BasePart") then
		return false, "No puedes montar ahora"
	end
	local motivo = motivoNoMontar(player, hum, raiz)
	if motivo then
		return false, motivo
	end
	local frente = horizontal(raiz.CFrame.LookVector)
	local centro = buscarHueco(char, raiz, frente)
	if not centro then
		return false, "No hay sitio para tu caballo aquí"
	end
	local caderaY = caderaEnRaiz(char, raiz)
	local modelo, raizCaballo, asiento, malla = crearCaballo(player, centro, frente)
	if not modelo or not raizCaballo or not asiento or not malla then
		return false, "Tu caballo no ha podido venir"
	end
	nubePolvo(raizCaballo.Position - Vector3.new(0, 1.5, 0), 16)

	local m: Montura = {
		modelo = modelo,
		raiz = raizCaballo,
		asiento = asiento,
		malla = malla,
		conexiones = {},
		ultimaPos = raizCaballo.Position,
		avisos = 0,
		guardando = false,
	}
	monturas[player] = m

	-- (2026-12-12) El jinete se coloca YA sobre la silla (donde lo dejara la SeatWeld de abajo): con el caballo como
	-- raiz del ensamblaje (RootPriority) el que se mueve al soldar es el jugador, y asi no hay tiron.
	-- (`raiz` es aqui el HumanoidRootPart del jugador: su CFrame final es asiento * C0 de la SeatWeld)
	local sobreSilla = asiento.CFrame * CFrame.new(0, asiento.Size.Y / 2 + CADERA_SOBRE_SILLA - caderaY, 0)
	local desfase = char:GetPivot():ToObjectSpace(raiz.CFrame)
	char:PivotTo(sobreSilla * desfase:Inverse())
	raiz.AssemblyLinearVelocity = Vector3.zero

	asiento:Sit(hum)
	local fin = os.clock() + 1
	while asiento.Occupant ~= hum and os.clock() < fin and player.Parent do
		task.wait()
	end
	if asiento.Occupant ~= hum or monturas[player] ~= m then
		guardar(player, nil)
		return false, "No has podido subir al caballo"
	end
	-- Altura exacta: la cadera del avatar justo sobre la silla y el cuerpo mirando al frente del caballo
	local soldadura = asiento:FindFirstChild("SeatWeld")
	if soldadura and soldadura:IsA("Weld") then
		soldadura.C0 = CFrame.new(0, asiento.Size.Y / 2 + CADERA_SOBRE_SILLA - caderaY, 0)
		soldadura.C1 = CFrame.identity
	end
	pcall(function()
		raizCaballo:SetNetworkOwner(player)
	end)

	-- Si salta del caballo (o se le cae la soldadura) se guarda solo
	table.insert(m.conexiones, asiento:GetPropertyChangedSignal("Occupant"):Connect(function()
		if asiento.Occupant ~= hum and monturas[player] == m then
			guardar(player, nil)
		end
	end))
	table.insert(m.conexiones, hum.Died:Connect(function()
		if monturas[player] == m then
			guardar(player, nil)
		end
	end))
	return true, nil
end

-- Baja al jugador por el lado libre y guarda el caballo
guardar = function(player: Player, motivo: string?)
	local m = monturas[player]
	if not m or m.guardando then
		return
	end
	m.guardando = true
	monturas[player] = nil
	for _, c in ipairs(m.conexiones) do
		c:Disconnect()
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local raizJugador = char and char:FindFirstChild("HumanoidRootPart")
	local soldadura = m.asiento:FindFirstChild("SeatWeld")
	if soldadura then
		soldadura:Destroy()
	end
	if hum and hum.Sit then
		hum.Sit = false
	end
	-- Lado libre del caballo (derecha o izquierda) para dejar al jugador de pie
	if char and hum and hum.Health > 0 and raizJugador and raizJugador:IsA("BasePart") and m.raiz.Parent then
		local frente = horizontal(m.raiz.CFrame.LookVector)
		local derecha = frente:Cross(Vector3.yAxis)
		local excluir: { Instance } = { char, m.modelo }
		-- (2026-12-12) el jugador baja a suelo SOLIDO (no encima de una planta o de otro jugador)
		local rayos = ConfigMontura.parametrosSuelo(excluir, true) -- (como antes, el agua tambien detiene el rayo)
		local solape = OverlapParams.new()
		solape.FilterType = Enum.RaycastFilterType.Exclude
		solape.FilterDescendantsInstances = excluir
		solape.RespectCanCollide = true
		local ancho = m.malla.Size.Z
		local destino: Vector3? = nil
		for _, lado in ipairs({ derecha, -derecha, -frente }) do
			local punto = m.raiz.Position + lado * (ancho / 2 + 2)
			local suelo = Workspace:Raycast(punto + Vector3.new(0, 4, 0), Vector3.new(0, -20, 0), rayos)
			if suelo then
				local pie = suelo.Position + Vector3.new(0, 3, 0)
				if #Workspace:GetPartBoundsInBox(CFrame.new(pie), Vector3.new(2, 4.5, 2), solape) == 0 then
					destino = pie
					break
				end
			end
		end
		local p = destino or (m.raiz.Position + Vector3.new(0, 4, 0))
		char:PivotTo(CFrame.lookAt(p, p + frente))
		raizJugador.AssemblyLinearVelocity = Vector3.zero
	end
	-- El caballo se va con una nube de polvo
	if m.raiz.Parent then
		nubePolvo(m.raiz.Position - Vector3.new(0, 1.5, 0), 22)
		m.raiz.Anchored = true
	end
	task.delay(0.15, function()
		m.modelo:Destroy()
	end)
	listaEn[player] = os.clock() + ConfigMontura.ENFRIAMIENTO
	if player.Parent then
		publicarEstado(player, motivo)
	end
end

local function alternar(player: Player)
	if cerrojo[player] then
		return
	end
	local ahora = os.clock()
	local espera = (listaEn[player] or 0) - ahora
	if espera > 0 then
		avisar(player, string.format("Espera %.1f s para volver a llamar a tu caballo", espera))
		return
	end
	cerrojo[player] = true
	local ok, err = pcall(function()
		if monturas[player] then
			guardar(player, nil)
		else
			local exito, motivo = invocar(player)
			if exito then
				listaEn[player] = os.clock() + ConfigMontura.ENFRIAMIENTO
				publicarEstado(player, nil)
			else
				listaEn[player] = os.clock() + 0.5
				avisar(player, motivo or "No puedes montar ahora")
			end
		end
	end)
	cerrojo[player] = nil
	if not ok then
		warn("[SistemaMontura] error al alternar la montura: " .. tostring(err))
	end
end

AlternarMontura.OnServerEvent:Connect(function(player: Player)
	alternar(player)
end)

--------------------------------------------------------------------------------
-- Establo: menu del Caballero Jinete (caballo + mascotas)
--------------------------------------------------------------------------------

local function oroDe(player: Player): number
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Oro")
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function perfilValor(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function establoAbierto(player: Player): boolean
	return perfilValor(player, CAMPO_MISION) == MISION_COMPLETADA
end

local function jinete(): Instance?
	return Workspace:FindFirstChild("NPC_Jinete") or Workspace:FindFirstChild("CaballeroJinete")
end

local function cercaDelJinete(player: Player): boolean
	local npc = jinete()
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not npc or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	local punto = npc:FindFirstChild("Torso", true) or npc:FindFirstChild("HumanoidRootPart")
	if not punto or not punto:IsA("BasePart") then
		return false
	end
	return (raiz.Position - punto.Position).Magnitude <= ConfigMontura.ALCANCE_JINETE
end

-- Con la mision sin completar el establo se ve, pero cada articulo sale BLOQUEADO (y el servidor no vende)
local function bloquearOpcion(opcion: { [string]: any }): { [string]: any }
	if opcion.estado == "ES TUYO" then
		return opcion
	end
	opcion.estado = "MISIÓN PENDIENTE"
	opcion.textoBoton = "BLOQUEADO"
	opcion.habilitado = false
	opcion.detalleTexto = "Completa la misión del Caballero Jinete para comprarlo"
	return opcion
end

local function seccionMontura(player: Player): { [string]: any }
	local oro = oroDe(player)
	local precio = ConfigMontura.PRECIO_CABALLO
	local tiene = tieneMontura(player)
	return {
		id = "Montura",
		nombre = "Monturas", -- mismo formato que la pestana "Mascotas"
		opciones = {
			{
				id = "Caballo",
				nombre = "Caballo de Guerra",
				descripcion = "Tu propio caballo: llámalo o guárdalo con el botón Montura [V].",
				detalleTexto = string.format(
					"Paso %d · Trote %d · Galope %d studs/s [Shift]",
					ConfigMontura.VEL_PASO,
					ConfigMontura.VEL_TROTE,
					ConfigMontura.VEL_GALOPE
				),
				vista = { tipo = "caballo", id = "Caballo" },
				costeTexto = if tiene then "Comprado" else string.format("%d Oro", precio),
				estado = if tiene then "ES TUYO" elseif oro >= precio then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = if tiene then "ES TUYO" else "COMPRAR",
				habilitado = not tiene and oro >= precio,
			},
		},
	}
end

local function seccionMascotas(player: Player): { [string]: any }
	local oro = oroDe(player)
	local opciones: { { [string]: any } } = {}
	-- (2026-12-05) Solo las mascotas de la tienda: la Amatista Reluciente es botin, no se vende
	for _, nombre in ipairs(Mascotas.TIENDA) do
		local def = Mascotas.DEFINICIONES[nombre]
		local tiene = ObjetosUnicos.sincronizar(player, nombre)
		local faltan: { string } = {}
		for material, cantidad in pairs(def.materiales) do
			if perfilValor(player, material) < cantidad then
				table.insert(faltan, Mascotas.NOMBRES_MATERIALES[material] or material)
			end
		end
		local puede = not tiene and oro >= def.oro and #faltan == 0
		table.insert(opciones, {
			id = "Mascota:" .. nombre,
			nombre = def.visible,
			descripcion = string.format("Invoca: %s. %s", def.nombreCriatura, def.descripcion),
			detalleTexto = if tiene
				then "Ya lo tienes: ponlo en la ranura MASCOTA de tu mochila [B]"
				else "Va a la ranura MASCOTA (conejo y corazón) de tu mochila",
			vista = { tipo = "mascota", id = nombre },
			costeTexto = if tiene then "Comprado" else Mascotas.textoCoste(nombre),
			estado = if tiene
				then "ES TUYO"
				elseif #faltan > 0 then "FALTA " .. string.upper(table.concat(faltan, ", "))
				elseif oro < def.oro then "ORO INSUFICIENTE"
				else "DISPONIBLE",
			textoBoton = if tiene then "COMPRADO" else "COMPRAR",
			habilitado = puede,
		})
	end
	return { id = "Mascotas", nombre = "Mascotas", opciones = opciones }
end

local function enviarMenu(player: Player)
	local abierto = establoAbierto(player)
	local montura = seccionMontura(player)
	local mascotas = seccionMascotas(player)
	if not abierto then
		for _, seccion in ipairs({ montura, mascotas }) do
			for _, opcion in ipairs(seccion.opciones) do
				bloquearOpcion(opcion)
			end
		end
	end
	AbrirMenuNPC:FireClient(player, {
		tipo = TIPO_MENU,
		titulo = "ESTABLO · CABALLERO JINETE",
		resumen = if abierto
			then string.format(
				"Oro: %d   ·   Caballo: %s   ·   Montar o bajar: botón Montura [V]",
				oroDe(player),
				if tieneMontura(player) then "sí" else "no"
			)
			else string.format("Establo cerrado hasta completar la misión del Caballero Jinete   ·   Oro: %d", oroDe(player)),
		secciones = { montura, mascotas },
	})
end

local function comprarCaballo(player: Player)
	if not establoAbierto(player) then
		Aviso:FireClient(player, AVISO_ESTABLO_CERRADO)
		return
	end
	if tieneMontura(player) then
		Aviso:FireClient(player, "Ya tienes caballo: llámalo con el botón Montura [V]")
		return
	end
	local stats = player:FindFirstChild("leaderstats")
	local oro = stats and stats:FindFirstChild("Oro")
	local perfil = player:FindFirstChild("Perfil")
	local marca = perfil and perfil:FindFirstChild("TieneMontura")
	if player:GetAttribute("DatosCargados") ~= true or not oro or not oro:IsA("IntValue") or not marca or not marca:IsA("IntValue") then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return
	end
	local precio = ConfigMontura.PRECIO_CABALLO
	if oro.Value < precio then
		Aviso:FireClient(player, string.format("Te faltan %d de Oro para el caballo", precio - oro.Value))
		return
	end
	oro.Value -= precio
	marca.Value = 1
	Aviso:FireClient(player, "¡Ya tienes caballo! Llámalo con el botón Montura [V]")
end

local comprarMascotaBindable: BindableFunction? = nil
local function comprarMascota(player: Player, nombre: string)
	if not comprarMascotaBindable then
		local carpeta = ServerStorage:FindFirstChild("EventosMascotas") or ServerStorage:WaitForChild("EventosMascotas", 5)
		local b = carpeta and carpeta:FindFirstChild("ComprarMascota")
		if b and b:IsA("BindableFunction") then
			comprarMascotaBindable = b
		end
	end
	local b = comprarMascotaBindable
	if not b then
		Aviso:FireClient(player, "La tienda de mascotas no está disponible")
		return
	end
	local ok, exito, mensaje = pcall(function()
		return b:Invoke(player, nombre)
	end)
	if not ok then
		warn("[SistemaMontura] ComprarMascota fallo: " .. tostring(exito))
		return
	end
	Aviso:FireClient(player, if exito then "Has comprado: " .. tostring(mensaje) else tostring(mensaje))
end

local ultimaAccion: { [Player]: number } = {}

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, idAccion: any)
	if tipo ~= TIPO_MENU or type(idAccion) ~= "string" then
		return
	end
	local ahora = os.clock()
	if ahora - (ultimaAccion[player] or 0) < 0.3 or cerrojo[player] then
		return
	end
	ultimaAccion[player] = ahora
	if not cercaDelJinete(player) then
		Aviso:FireClient(player, "Acércate al Caballero Jinete para usar el establo")
		return
	end
	if not establoAbierto(player) then
		Aviso:FireClient(player, AVISO_ESTABLO_CERRADO)
		return
	end
	cerrojo[player] = true
	local ok, err = pcall(function()
		if idAccion == "Caballo" then
			comprarCaballo(player)
		else
			local nombre = string.match(idAccion, "^Mascota:(.+)$")
			if nombre and Mascotas.es(nombre) then
				comprarMascota(player, nombre)
			end
		end
	end)
	cerrojo[player] = nil
	if not ok then
		warn("[SistemaMontura] error en el establo: " .. tostring(err))
	end
	enviarMenu(player)
end)

-- (2026-12-05) El prompt "HablarJinete" lo atiende SistemaJinete (dialogo y mision); tras el dialogo (o directo
-- con la mision completada) llama aqui: ServerStorage.EventosMontura.AbrirEstablo(player) -> abierto (bool).
-- Sin la mision completada el menu se abre con todo BLOQUEADO (las compras se rechazan igualmente aqui y en
-- SistemaMascotas).
local function abrirEstablo(player: Player): boolean
	if player:GetAttribute("DatosCargados") ~= true then
		Aviso:FireClient(player, "Tus datos aún se están cargando")
		return false
	end
	if not cercaDelJinete(player) then
		Aviso:FireClient(player, "Acércate al Caballero Jinete para usar el establo")
		return false
	end
	ultimaAccion[player] = os.clock()
	enviarMenu(player)
	return true
end

--------------------------------------------------------------------------------
-- Ciclo de vida, combate y antitrampas
--------------------------------------------------------------------------------

local function vigilarJugador(player: Player)
	-- Tajos, mazazos y volteretas (SistemaCombate los publica): durante un momento no se puede montar
	for _, atributo in ipairs({ "AnimTajo", "AnimMazazo", "AnimBaculo", "AnimVoltereta" }) do
		player:GetAttributeChangedSignal(atributo):Connect(function()
			ultimoCombate[player] = os.clock()
		end)
	end
	player.CharacterRemoving:Connect(function()
		guardar(player, nil)
	end)
	player:SetAttribute(ConfigMontura.ATRIBUTO_MONTADO, false)
end

Players.PlayerAdded:Connect(vigilarJugador)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(vigilarJugador, p)
end

Players.PlayerRemoving:Connect(function(player)
	local m = monturas[player]
	monturas[player] = nil
	if m then
		for _, c in ipairs(m.conexiones) do
			c:Disconnect()
		end
		m.modelo:Destroy()
	end
	cerrojo[player] = nil
	listaEn[player] = nil
	ultimoCombate[player] = nil
	ultimaAccion[player] = nil
end)

-- Velocidad horizontal del caballo (lo mueve el cliente): si se pasa del galope con margen varias veces
-- seguidas, se le baja del caballo.
local VELOCIDAD_MAXIMA = ConfigMontura.VEL_GALOPE * ConfigMontura.MARGEN_VELOCIDAD
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.5 then
		return
	end
	local intervalo = acumulado
	acumulado = 0
	for player, m in pairs(monturas) do
		if not m.raiz.Parent then
			guardar(player, nil)
			continue
		end
		local pos = m.raiz.Position
		local d = Vector3.new(pos.X - m.ultimaPos.X, 0, pos.Z - m.ultimaPos.Z).Magnitude
		m.ultimaPos = pos
		if d / intervalo > VELOCIDAD_MAXIMA then
			m.avisos += 1
			if m.avisos >= 3 then
				warn(string.format("[SistemaMontura] %s iba a %.0f studs/s a caballo: se le baja", player.Name, d / intervalo))
				guardar(player, "Tu caballo se ha cansado")
			end
		else
			m.avisos = 0
		end
	end
end)

-- API solo de servidor para pruebas en Studio (los remotes no se pueden disparar desde la barra de comandos)
do
	local carpeta = ServerStorage:FindFirstChild("EventosMontura")
	if not carpeta then
		local nueva = Instance.new("Folder")
		nueva.Name = "EventosMontura"
		nueva.Parent = ServerStorage
		carpeta = nueva
	end
	local existente = (carpeta :: Instance):FindFirstChild("AlternarMontura")
	local bindable: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		bindable = existente
	else
		bindable = Instance.new("BindableFunction")
		bindable.Name = "AlternarMontura"
		bindable.Parent = carpeta
	end
	bindable.OnInvoke = function(player: any): boolean
		if typeof(player) == "Instance" and player:IsA("Player") then
			alternar(player)
			return monturas[player] ~= nil
		end
		return false
	end

	-- Apertura del establo (la usa SistemaJinete cuando la mision esta completada)
	local existenteEstablo = (carpeta :: Instance):FindFirstChild("AbrirEstablo")
	local establo: BindableFunction
	if existenteEstablo and existenteEstablo:IsA("BindableFunction") then
		establo = existenteEstablo
	else
		establo = Instance.new("BindableFunction")
		establo.Name = "AbrirEstablo"
		establo.Parent = carpeta
	end
	establo.OnInvoke = function(player: any): boolean
		if typeof(player) == "Instance" and player:IsA("Player") then
			return abrirEstablo(player)
		end
		return false
	end
end

-- Prepara la plantilla y la medida de la silla al arrancar (sin esperar al primer jugador)
task.spawn(prepararPlantilla)
