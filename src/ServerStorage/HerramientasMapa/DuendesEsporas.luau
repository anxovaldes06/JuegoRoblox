--!strict
--[[
DuendesEsporas (ModuleScript en ServerStorage.HerramientasMapa, 2026-12-11)

Coloca los 6 Duendes de Esporas (diseño3d/DuendesEsporas/DuendesEsporas_v2_Roblox.glb, generado por
generar_duendes_esporas_v2.py: guardias articulados; tambien vale el antiguo DuendesEsporas_6_Roblox.glb) en Mushroom Forest:
  * DuendeRey (con corona): SENTADO en el TronoDeSeta ya construido (MushroomForest.construirTrono). Su marcador
    DuendeRey_Pivote_CentroAsiento se hace coincidir con el centro de la cara superior de TronoDeSeta.AsientoTrono y
    mira hacia donde mira el asiento (la entrada del bosque). El Seat se desactiva (Disabled) para que nadie se siente
    encima del rey.
  * DuendeLancero, DuendeEscudero, DuendeGuardian, DuendeAcechador y DuendeChaman: delante del trono, en el camino, en
    formacion de cuna (el Guardian en la punta, mas cerca de la entrada) mirando al acceso, cada uno asentado en el
    terreno por raycast. (2026-12-23) Todos se construyen por codigo (ModeloDuendeEspora.estatico y .rey); del .glb solo se usa que hay rey
    y el sitio de cada guardia.

Flujo (Command Bar):
	1) Importar el .glb con el importador 3D de Studio y dejar el modelo en ServerStorage.PlantillasEnemigos (o en
	   ServerStorage / Workspace: se busca por el nombre de sus mallas, "DuendeRey_Cuerpo", etc.).
	2) require(game.ServerStorage.HerramientasMapa.DuendesEsporas).aplicar()      -- aplicar(true) si ya habia plantillas
	   -> crea las plantillas limpias en ServerStorage.PlantillasEnemigos.DuendesEsporas (una Model por duende, escalada
	      con su marcador _Pivote_Escala = 10 studs, marcadores convertidos en Attachments) y los coloca.
	MushroomForest.aplicar() llama a colocar() al final si ya existen las plantillas (regenerar el bosque no los pierde).

Marcadores del .glb (tetraedros diminutos; aqui se convierten en Attachments del Cuerpo y se borran):
	<Duende>_Pivote_Base / _Pivote_Asiento (suelo / apoyo en el cojin), _Pivote_Frente (2 studs delante),
	_Pivote_Escala (10 studs por encima de la base), articulaciones de los guardias v2 (_Pivote_Cadera, _Cuello, _HombroD,
	_CodoD, _ManoD, _MusloD...), DuendeRey_Pivote_CentroAsiento (centro del cojin del trono).
]]

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local DuendesEsporas = {}

local ADELANTO_REY = 0.72 -- studs del centro del cojin hacia delante
DuendesEsporas.NOMBRES = { "DuendeRey", "DuendeLancero", "DuendeEscudero", "DuendeGuardian", "DuendeAcechador", "DuendeChaman" }
local NOMBRE_CARPETA = "DuendesEsporas"
local ESCALA_DISENO = 10 -- distancia (studs) entre _Pivote_Base/_Asiento y _Pivote_Escala en Blender

-- Formacion delante del trono: lateral (+ = derecha mirando a la entrada) y distancia al centro de la plataforma.
-- Escalones hasta 22, farolillos a 24.6 (x +-6.8): los guardias quedan por delante, dentro del camino (+-15).
type Puesto = { lateral: number, distancia: number, giro: number }
local FORMACION: { [string]: Puesto } = {
	DuendeGuardian = { lateral = 0, distancia = 45, giro = 0 },
	DuendeLancero = { lateral = -7.5, distancia = 41, giro = -6 },
	DuendeEscudero = { lateral = 7.5, distancia = 41, giro = 6 },
	DuendeAcechador = { lateral = -12.5, distancia = 35.5, giro = -14 },
	DuendeChaman = { lateral = 12.5, distancia = 35.5, giro = 14 },
}

local COLOR_ESPORA = Color3.fromRGB(255, 236, 150)
local COLOR_ESPORA_AZUL = Color3.fromRGB(150, 232, 255)
local COLOR_ORBE = Color3.fromRGB(232, 244, 255)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function contenedorPlantillas(crear: boolean): Folder?
	local pe = ServerStorage:FindFirstChild("PlantillasEnemigos")
	if not pe and crear then
		local f = Instance.new("Folder")
		f.Name = "PlantillasEnemigos"
		f.Parent = ServerStorage
		pe = f
	end
	if not pe then
		return nil
	end
	local c = pe:FindFirstChild(NOMBRE_CARPETA)
	if not c and crear then
		local f = Instance.new("Folder")
		f.Name = NOMBRE_CARPETA
		f.Parent = pe
		c = f
	end
	return if c and c:IsA("Folder") then c else nil
end

-- Modelo importado: el ancestro mas alto (bajo su contenedor) que contiene "DuendeRey_Cuerpo"; se ignoran las
-- plantillas ya preparadas
-- (si estan los dos .glb, el v2: es el que trae la pieza DuendeRey_Cuerpo junto a DuendeChaman_Orbe)
function DuendesEsporas.buscarImportado(): Instance?
	local antiguo: Instance? = nil
	local plantillas = contenedorPlantillas(false)
	for _, raiz in ipairs({ ServerStorage:FindFirstChild("PlantillasEnemigos"), ServerStorage, Workspace } :: { Instance? }) do
		if raiz then
			for _, d in ipairs(raiz:GetDescendants()) do
				if d.Name == "DuendeRey_Cuerpo" and d:IsA("BasePart") and not (plantillas and d:IsDescendantOf(plantillas)) then
					local m: Instance = d
					while m.Parent and m.Parent ~= raiz and m.Parent ~= Workspace and m.Parent ~= ServerStorage do
						m = m.Parent :: Instance
					end
					if m:FindFirstChild("DuendeChaman_Orbe", true) then
						return m
					end
					antiguo = antiguo or m
				end
			end
		end
	end
	return antiguo
end

local paramsTerreno = RaycastParams.new()
paramsTerreno.FilterType = Enum.RaycastFilterType.Include
paramsTerreno.FilterDescendantsInstances = { Workspace.Terrain }

local function suelo(x: number, z: number): number?
	local r = Workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -1200, 0), paramsTerreno)
	return if r then r.Position.Y else nil
end

--------------------------------------------------------------------------------
-- Plantillas: del modelo importado a una Model limpia por duende
--------------------------------------------------------------------------------

local function prepararDuende(importado: Instance, nombre: string, destino: Instance): (Model?, string?)
	local piezas: { BasePart } = {}
	local marcas: { [string]: BasePart } = {}
	local prefijo = nombre .. "_"
	for _, d in ipairs(importado:GetDescendants()) do
		if d:IsA("BasePart") and string.sub(d.Name, 1, #prefijo) == prefijo then
			local sufijo = string.sub(d.Name, #prefijo + 1)
			if string.sub(sufijo, 1, 7) == "Pivote_" then
				marcas[string.sub(sufijo, 8)] = d
			else
				table.insert(piezas, d)
			end
		end
	end
	local base = marcas.Base or marcas.Asiento
	local escala = marcas.Escala
	local frente = marcas.Frente
	if #piezas == 0 or not base or not escala or not frente then
		return nil, string.format("%s: faltan piezas o marcadores en el modelo importado", nombre)
	end
	local m = Instance.new("Model")
	m.Name = nombre
	local cuerpo: BasePart? = nil
	for _, p in ipairs(piezas) do
		local c = p:Clone()
		c.Name = string.sub(p.Name, #prefijo + 1) -- "Cuerpo", "Sombrero", "Corona"...
		c.Anchored = true
		c.Parent = m
		if c.Name == "Cuerpo" then
			cuerpo = c
		end
	end
	if not cuerpo then
		m:Destroy()
		return nil, nombre .. ": no hay malla Cuerpo"
	end
	local cuerpoP = cuerpo :: BasePart
	m.PrimaryPart = cuerpoP
	-- pivote: en la base (o el apoyo del asiento) mirando hacia el marcador Frente (en horizontal)
	local pBase = base.Position
	local haciaFrente = frente.Position - pBase
	haciaFrente = Vector3.new(haciaFrente.X, 0, haciaFrente.Z)
	if haciaFrente.Magnitude < 1e-3 then
		haciaFrente = Vector3.new(0, 0, -1)
	end
	m.WorldPivot = CFrame.lookAt(pBase, pBase + haciaFrente.Unit)
	-- marcadores -> Attachments del Cuerpo
	for clave, marcaParte in pairs(marcas) do
		local a = Instance.new("Attachment")
		a.Name = "Pivote" .. clave
		a.Parent = cuerpoP
		a.WorldPosition = marcaParte.Position
	end
	-- escala: la distancia base -> escala debe medir ESCALA_DISENO studs (sea cual sea la unidad del importador)
	local medida = (escala.Position - pBase).Magnitude
	if medida > 1e-4 and math.abs(ESCALA_DISENO / medida - 1) > 1e-3 then
		m:ScaleTo(m:GetScale() * ESCALA_DISENO / medida)
	end
	-- (asignar WorldPivot con PrimaryPart puesta no siempre se conserva: se fija el PivotOffset de la pieza)
	local att = cuerpoP:FindFirstChild(if marcas.Base then "PivoteBase" else "PivoteAsiento") :: Attachment?
	if att then
		cuerpoP.PivotOffset = cuerpoP.CFrame:ToObjectSpace(CFrame.lookAt(att.WorldPosition, att.WorldPosition + haciaFrente.Unit))
	end
	-- materiales: el cuerpo choca; el resto (sombrero, armas, capa, esporas) no estorba al pasar
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			p.CanCollide = p.Name == "Cuerpo" or p.Name == "Escudo"
			p.CanTouch = false
			p.CastShadow = p.Name ~= "Esporas" and p.Name ~= "Orbe"
			if p.Name == "Orbe" then
				-- orbe del baston del Chaman: blanco luminoso (de ahi sale el hechizo)
				for _, h in ipairs(p:GetChildren()) do
					if h:IsA("SurfaceAppearance") then
						h:Destroy()
					end
				end
				if p:IsA("MeshPart") then
					p.TextureID = ""
				end
				p.Material = Enum.Material.Neon
				p.Color = COLOR_ORBE
				local luzOrbe = Instance.new("PointLight")
				luzOrbe.Color = COLOR_ORBE
				luzOrbe.Brightness = 1.2
				luzOrbe.Range = 10
				luzOrbe.Shadows = false
				luzOrbe.Parent = p
			end
			if p.Name == "Esporas" then
				-- orbes luminosos: Neon sin textura, con luz tenue y alguna espora flotando
				for _, h in ipairs(p:GetChildren()) do
					if h:IsA("SurfaceAppearance") then
						h:Destroy()
					end
				end
				if p:IsA("MeshPart") then
					p.TextureID = ""
				end
				p.Material = Enum.Material.Neon
				p.Color = if nombre == "DuendeChaman" then COLOR_ESPORA_AZUL else COLOR_ESPORA
				p.CanQuery = false
				local luz = Instance.new("PointLight")
				luz.Color = p.Color
				luz.Brightness = 0.7
				luz.Range = if nombre == "DuendeRey" then 12 else 8
				luz.Shadows = false
				luz.Parent = p
				local e = Instance.new("ParticleEmitter")
				e.Name = "Esporas"
				e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				e.Rate = 3
				e.Lifetime = NumberRange.new(2.5, 4)
				e.Speed = NumberRange.new(0.2, 0.5)
				e.SpreadAngle = Vector2.new(180, 180)
				e.Acceleration = Vector3.new(0, 0.25, 0)
				e.LightEmission = 1
				e.LightInfluence = 0
				e.Color = ColorSequence.new(COLOR_ESPORA, COLOR_ESPORA_AZUL)
				e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.18), NumberSequenceKeypoint.new(1, 0) })
				e.Transparency = NumberSequence.new(0.2, 1)
				e.Parent = p
			end
		end
	end
	m:SetAttribute("DuendeEsporas", nombre)
	m:SetAttribute("Rol", if nombre == "DuendeRey" then "ReyTrono" else "GuardiaTrono")
	m.Parent = destino
	return m, nil
end

-- Crea (o rehace con forzar) las plantillas limpias en ServerStorage.PlantillasEnemigos.DuendesEsporas
function DuendesEsporas.prepararPlantillas(forzar: boolean?): (boolean, string)
	local existentes = contenedorPlantillas(false)
	if existentes and #existentes:GetChildren() == #DuendesEsporas.NOMBRES and not forzar then
		return true, "plantillas ya preparadas"
	end
	local importado = DuendesEsporas.buscarImportado()
	if not importado then
		return false, "no se encuentra el modelo importado (DuendesEsporas_6_Roblox.glb con 'DuendeRey_Cuerpo') en ServerStorage ni Workspace"
	end
	local destino = contenedorPlantillas(true) :: Folder
	destino:ClearAllChildren()
	-- el .glb importado no debe quedar en Workspace (se veria en el juego cerca del origen): se guarda intacto junto a
	-- las plantillas como DuendesEsporas_GLB
	if importado:IsDescendantOf(Workspace) then
		importado.Name = if importado:FindFirstChild("DuendeChaman_Orbe", true) then "DuendesEsporas_v2_GLB" else "DuendesEsporas_GLB"
		importado.Parent = destino.Parent
	end
	local errores = {}
	for _, nombre in ipairs(DuendesEsporas.NOMBRES) do
		local _, err = prepararDuende(importado, nombre, destino)
		if err then
			table.insert(errores, err)
		end
	end
	if #errores > 0 then
		return false, table.concat(errores, "; ")
	end
	return true, string.format("6 plantillas en %s (desde %s)", destino:GetFullName(), importado:GetFullName())
end

--------------------------------------------------------------------------------
-- Colocacion en Mushroom Forest
--------------------------------------------------------------------------------

function DuendesEsporas.colocar(): (boolean, string)
	local plantillas = contenedorPlantillas(false)
	if not plantillas or #plantillas:GetChildren() == 0 then
		return false, "no hay plantillas (ejecuta aplicar() tras importar el .glb)"
	end
	local bosque = Workspace:FindFirstChild("Mushroom Forest")
	local trono = bosque and bosque:FindFirstChild("TronoDeSeta")
	local asiento = trono and trono:FindFirstChild("AsientoTrono")
	local escalon = trono and trono:FindFirstChild("Escalon1")
	if not bosque or not trono or not asiento or not asiento:IsA("BasePart") or not escalon or not escalon:IsA("BasePart") then
		return false, "no hay Mushroom Forest con TronoDeSeta (ejecuta MushroomForest.aplicar())"
	end
	local previa = bosque:FindFirstChild(NOMBRE_CARPETA)
	if previa then
		previa:Destroy()
	end
	local carpeta = Instance.new("Folder")
	carpeta.Name = NOMBRE_CARPETA
	carpeta.Parent = bosque
	local informe = {}
	local Duendes = (require :: any)((ServerStorage:FindFirstChild("HerramientasMapa") :: any):FindFirstChild("ModeloDuendeEspora"):Clone())

	-- el asiento mira a la entrada (su LookVector); el trono, la plataforma y la formacion se orientan con el
	local frente = Vector3.new(asiento.CFrame.LookVector.X, 0, asiento.CFrame.LookVector.Z).Unit
	local derecha = frente:Cross(Vector3.yAxis) -- (mirando a la entrada, la derecha del observador del trono)

	for _, plantilla in ipairs(plantillas:GetChildren()) do
		if not plantilla:IsA("Model") then
			continue
		end
		local d = plantilla:Clone()
		local cuerpo = d.PrimaryPart
		if not cuerpo then
			d:Destroy()
			continue
		end
		if d.Name == "DuendeRey" then
			-- (2026-12-23) construido por codigo, como sus guardias; la plantilla del .glb solo indica que hay rey
			local cara = (asiento.CFrame * CFrame.new(0, asiento.Size.Y / 2, 0)).Position
			local giro = CFrame.lookAt(Vector3.zero, frente)
			d:Destroy()
			Duendes.rey(carpeta, CFrame.new(cara) * giro * CFrame.new(0, 0, -ADELANTO_REY))
			asiento.Disabled = true -- el trono ya tiene rey: nadie se sienta encima
			table.insert(informe, string.format("DuendeRey sentado en AsientoTrono (%.1f, %.1f, %.1f)", cara.X, cara.Y, cara.Z))
		else
			local puesto = FORMACION[d.Name]
			if not puesto then
				d:Destroy()
				continue
			end
			local centroTrono = Vector3.new(escalon.Position.X, 0, escalon.Position.Z)
			local p = centroTrono + frente * puesto.distancia + derecha * puesto.lateral
			local y = suelo(p.X, p.Z) or escalon.Position.Y
			local mira = CFrame.lookAt(Vector3.zero, frente) * CFrame.Angles(0, math.rad(-puesto.giro), 0)
			-- se alinea el Attachment PivoteBase (centro entre los pies, en la planta) con el punto del suelo, sin depender
			-- del pivote del modelo. Primero la orientacion, despues la posicion.
			d:PivotTo(CFrame.new(d:GetPivot().Position) * mira)
			local baseAtt = cuerpo:FindFirstChild("PivoteBase") :: Attachment?
			local pies = if baseAtt then baseAtt.WorldPosition else d:GetPivot().Position
			-- la planta: el suelo mas bajo bajo los dos pies (en la pendiente del camino un pie queda algo mas alto)
			local izq = (d:GetPivot() * CFrame.new(-0.7, 0, 0)).Position - d:GetPivot().Position
			local yPie = math.min(suelo(p.X + izq.X, p.Z + izq.Z) or y, suelo(p.X - izq.X, p.Z - izq.Z) or y, y)
			d:PivotTo(d:GetPivot() + (Vector3.new(p.X, yPie - 0.08, p.Z) - pies))
			y = yPie
			-- (2026-12-23) la plantilla solo da el sitio: el guardia se construye por codigo 
			local id = table.find(Duendes.PLANTILLAS, d.Name)
			if id then
				local nuevo = Duendes.estatico(carpeta, id, d:GetPivot())
				nuevo:SetAttribute("DuendeEsporas", d.Name)
				nuevo:SetAttribute("Rol", "GuardiaTrono")
				d:Destroy()
			else
				d.Parent = carpeta
			end
			table.insert(informe, string.format("%s en (%.1f, %.1f, %.1f)", d.Name, p.X, y, p.Z))
		end
	end
	return true, table.concat(informe, "; ")
end

-- Prepara las plantillas (si faltan) y coloca los 6 duendes. Una sola grabacion de ChangeHistory (Ctrl+Z).
function DuendesEsporas.aplicar(forzarPlantillas: boolean?): string
	local grabacion = ChangeHistoryService:TryBeginRecording("DuendesEsporas")
	local ok, res = pcall(function(): string
		local okP, msgP = DuendesEsporas.prepararPlantillas(forzarPlantillas)
		if not okP then
			return "ERROR plantillas: " .. msgP
		end
		local okC, msgC = DuendesEsporas.colocar()
		return (if okC then "" else "ERROR colocar: ") .. msgP .. "\n- " .. msgC
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	return "[DuendesEsporas] " .. (if ok then res else "ERROR: " .. tostring(res))
end

return DuendesEsporas
