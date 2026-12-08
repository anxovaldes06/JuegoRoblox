--!strict
--[[
ModeloEsqueleto (ModuleScript, 2026-12-07): convierte los ESQUELETOS VIKINGOS importados
(diseño3d/Esqueletos/EsqueletoGuerrero_Roblox.glb y EsqueletoArquero_Roblox.glb, generados por
generar_esqueletos_vikingos.py; plantillas en ServerStorage.PlantillasEnemigos.EsqueletoGuerrero / EsqueletoArquero)
en los enemigos Nv 8 ConfigEnemigos.EsqueletoGuerrero / EsqueletoArquero (mision del Cura, Cementerio).

El .glb trae una malla por pieza articulable (juntas de bola: el hueso hijo empieza dentro de la esfera del padre,
asi que al moverse no se abren huecos):
  Torso (caja toracica, columna y pelvis), Craneo, BrazoDer, AntebrazoDer (con la mano), BrazoIzq, AntebrazoIzq,
  PiernaDer, PiernaIzq, Casco, y segun el tipo:
    Guerrero: Hacha (gira en el puno derecho) y Escudo (redondo, en el antebrazo izquierdo)
    Arquero:  Arco (en la mano izquierda) y Carcaj (a la espalda)
  Pivote_<Pieza>: tetraedros en cada articulacion -> Attachment "PivoteIA" de la pieza (se borran)
  Pivote_Frente: delante de la cara -> hacia donde mira el modelo (se borra)
  Marca_<Punto>: puntos utiles -> Attachments (se borran las piezas):
    Marca_Flecha (cuerda del arco) -> "PuntoMagia" en el Arco: de ahi sale la flecha (IAEnemigos.puntoMagia)
    Marca_Filo (filo del hacha)    -> "Filo" en el Hacha
    Marca_OjoIzq / Marca_OjoDer    -> ojos: brasa azul fria (Neon + luz tenue) soldada al Craneo

Cada pieza recibe los atributos de IAEnemigos.planPorDatos (RolIA, PadreIA, ConArma, LadoIA, SoldarA). Poses en
AnimadorEnemigos.POSES.EsqueletoGuerrero / EsqueletoArquero (Cuerpo, Cabeza, Brazo, Antebrazo, Muneca, Pierna).
El modelo se escala a ALTURA[tipo] studs (el importador puede traerlo en metros o en studs).

Uso:  M.crear(padre, plantilla, cfSuelo, tipo?)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
      M.tipoDePlantilla(modelo) -> "EsqueletoGuerrero" | "EsqueletoArquero" | nil
]]

local ModeloEsqueleto = {}

local V3, CF = Vector3.new, CFrame.new

-- Alto total (de los pies a lo mas alto del casco) en studs
local ALTURA: { [string]: number } = {
	EsqueletoGuerrero = 6.9, -- con los cuernos
	EsqueletoArquero = 6.4,
}
local VIDA: { [string]: number } = { EsqueletoGuerrero = 2300, EsqueletoArquero = 1500 }
local NOMBRE: { [string]: string } = { EsqueletoGuerrero = "Esqueleto Guerrero", EsqueletoArquero = "Esqueleto Arquero" }

type Def = { rol: string?, padre: string?, arma: boolean?, soldarA: string? }

local function defs(tipo: string): { [string]: Def }
	local guerrero = tipo == "EsqueletoGuerrero"
	return {
		Torso = { rol = "Cuerpo" },
		Craneo = { rol = "Cabeza", padre = "Torso" },
		-- Guerrero: el brazo del arma es el derecho (hacha); Arquero: el izquierdo (arco)
		BrazoDer = { rol = "Brazo", padre = "Torso", arma = guerrero },
		AntebrazoDer = { rol = "Antebrazo", padre = "BrazoDer", arma = guerrero },
		Hacha = { rol = "Muneca", padre = "AntebrazoDer", arma = true },
		BrazoIzq = { rol = "Brazo", padre = "Torso", arma = not guerrero },
		AntebrazoIzq = { rol = "Antebrazo", padre = "BrazoIzq", arma = not guerrero },
		PiernaDer = { rol = "Pierna" },
		PiernaIzq = { rol = "Pierna" },
		Casco = { soldarA = "Craneo" },
		Escudo = { soldarA = "AntebrazoIzq" },
		Arco = { soldarA = "AntebrazoIzq" },
		-- (v2) flecha montada: articulada (Motor6D "Flecha") para que AnimadorEnemigos la retrase al tensar, la suelte de
		-- golpe y la oculte hasta que la mano vuelve del carcaj
		Flecha = { rol = "Flecha", padre = "AntebrazoIzq" },
		Carcaj = { soldarA = "Torso" },
	}
end

local function barraVida(adornee: BasePart, nombreMostrar: string, vida: number, offsetY: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = Color3.fromRGB(24, 28, 20)
	fondo.BackgroundTransparency = 0.25
	fondo.BorderSizePixel = 0
	fondo.Parent = bb
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0, 6)
	c1.Parent = fondo

	local lblNombre = Instance.new("TextLabel")
	lblNombre.Name = "Nombre"
	lblNombre.BackgroundTransparency = 1
	lblNombre.Position = UDim2.fromOffset(6, 2)
	lblNombre.Size = UDim2.new(1, -12, 0, 18)
	lblNombre.Font = Enum.Font.GothamBold
	lblNombre.Text = nombreMostrar
	lblNombre.TextColor3 = Color3.fromRGB(226, 240, 206)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = Color3.fromRGB(52, 34, 34)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = Color3.fromRGB(88, 212, 92)
	relleno.BorderSizePixel = 0
	relleno.Parent = barraBg
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0, 4)
	c3.Parent = relleno

	local lblHp = Instance.new("TextLabel")
	lblHp.Name = "TextoVida"
	lblHp.BackgroundTransparency = 1
	lblHp.Size = UDim2.fromScale(1, 1)
	lblHp.Font = Enum.Font.GothamBold
	lblHp.Text = string.format("%d / %d", vida, vida)
	lblHp.TextColor3 = Color3.fromRGB(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

-- Nombre de la pieza sin el sufijo que a veces anade el importador (".001") ni el prefijo del tipo
local function limpio(nombre: string): string
	local n = string.gsub(nombre, "%.%d+$", "")
	n = string.gsub(n, "^EsqueletoGuerrero_", "")
	n = string.gsub(n, "^EsqueletoArquero_", "")
	return n
end

-- "EsqueletoGuerrero" / "EsqueletoArquero" si 'modelo' es un esqueleto importado (sin Humanoid, con Pivote_Craneo)
function ModeloEsqueleto.tipoDePlantilla(modelo: Instance): string?
	if not modelo:IsA("Model") or modelo:FindFirstChildWhichIsA("Humanoid", true) then
		return nil
	end
	local craneo, hacha, arco = false, false, false
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			if n == "Pivote_Craneo" then
				craneo = true
			elseif n == "Hacha" or n == "Escudo" then
				hacha = true
			elseif n == "Arco" or n == "Carcaj" then
				arco = true
			end
		end
	end
	if not craneo then
		return nil
	end
	if hacha then
		return "EsqueletoGuerrero"
	elseif arco then
		return "EsqueletoArquero"
	end
	return nil
end

function ModeloEsqueleto.esPlantilla(modelo: Instance): boolean
	return ModeloEsqueleto.tipoDePlantilla(modelo) ~= nil
end

-- Ojo: brasa azul fria dentro de la cuenca del craneo
local function crearOjo(nombre: string, pos: Vector3, tam: number): BasePart
	local ojo = Instance.new("Part")
	ojo.Name = nombre
	ojo.Shape = Enum.PartType.Ball
	ojo.Size = Vector3.one * tam
	ojo.Material = Enum.Material.Neon
	ojo.Color = Color3.fromRGB(120, 200, 255)
	ojo.CFrame = CF(pos)
	ojo.Anchored = true
	ojo.CanCollide = false
	ojo.CanTouch = false
	ojo.CanQuery = false
	ojo.CastShadow = false
	ojo.Massless = true
	ojo:SetAttribute("SoldarA", "Craneo")
	return ojo
end

export type Informe = { tipo: string, piezas: number, pivotes: number, soldadas: number, escala: number }

function ModeloEsqueleto.crear(padre: Instance, plantilla: Model, cfSuelo: CFrame, tipoForzado: string?): (Model, Informe)
	local tipo = tipoForzado or ModeloEsqueleto.tipoDePlantilla(plantilla)
	assert(tipo == "EsqueletoGuerrero" or tipo == "EsqueletoArquero", "[ModeloEsqueleto] la plantilla no es un esqueleto vikingo")
	local DEFS = defs(tipo)

	local copia = plantilla:Clone()
	-- Escala: alto de las piezas (sin marcadores) -> ALTURA[tipo]
	local minY, maxY = math.huge, -math.huge
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			if string.sub(n, 1, 7) ~= "Pivote_" and string.sub(n, 1, 6) ~= "Marca_" then
				minY = math.min(minY, d.Position.Y - d.Size.Y / 2)
				maxY = math.max(maxY, d.Position.Y + d.Size.Y / 2)
			end
		end
	end
	local escala = 1
	if maxY > minY then
		escala = ALTURA[tipo] / (maxY - minY)
		if math.abs(escala - 1) > 0.01 then
			copia:ScaleTo(copia:GetScale() * escala)
		end
	end

	local piezas: { [string]: BasePart } = {}
	local pivotesMarca: { [string]: BasePart } = {}
	local marcas: { [string]: BasePart } = {}
	local lista: { BasePart } = {}
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			d.Name = n
			if string.sub(n, 1, 7) == "Pivote_" then
				pivotesMarca[string.sub(n, 8)] = d
			elseif string.sub(n, 1, 6) == "Marca_" then
				marcas[string.sub(n, 7)] = d
			else
				piezas[n] = d
				table.insert(lista, d)
			end
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	local torso = piezas.Torso
	local craneo = piezas.Craneo
	assert(torso and craneo and piezas.BrazoDer and piezas.BrazoIzq, "[ModeloEsqueleto] faltan piezas (Torso, Craneo, brazos)")

	-- Frente: del torso hacia el marcador Pivote_Frente (horizontal)
	local mf = pivotesMarca.Frente
	local frente = if mf then mf.Position - torso.Position else V3(0, 0, -1)
	frente = V3(frente.X, 0, frente.Z)
	frente = if frente.Magnitude > 1e-3 then frente.Unit else V3(0, 0, -1)

	-- Pivotes -> Attachment PivoteIA en su pieza
	local pivotes = 0
	for nombre, marca in pairs(pivotesMarca) do
		local pieza = piezas[nombre]
		if pieza then
			local at = Instance.new("Attachment")
			at.Name = "PivoteIA"
			at.Parent = pieza
			at.WorldPosition = marca.Position
			pivotes += 1
		end
	end

	-- Marcas -> Attachments utiles y ojos. (v2) El orbe se mide con la distancia real entre los dos ojos (66 mm en
	-- el modelo de Blender; la cuenca mide ~50 mm): asi encaja en el fondo de la cuenca a cualquier escala.
	local tamOjo = 0.1
	if marcas.OjoIzq and marcas.OjoDer then
		local separacion = (marcas.OjoIzq.Position - marcas.OjoDer.Position).Magnitude
		tamOjo = separacion * (30 / 66)
	end
	if marcas.Flecha and piezas.Arco then
		local at = Instance.new("Attachment")
		at.Name = "PuntoMagia"
		at.Parent = piezas.Arco
		at.WorldPosition = marcas.Flecha.Position
	end
	-- Cuerda dinamica del arco: dos Beams desde las puntas del arco hasta el culatin de la flecha (Attachment en la
	-- Flecha): al retrasar la flecha la cuerda forma una V y al soltar vuelve recta. Las puntas salen del eje largo
	-- del arco a partir del centro de la cuerda (Marca_Flecha).
	if marcas.Flecha and piezas.Arco and piezas.Flecha then
		local arco = piezas.Arco
		local s = arco.Size
		local eje = if s.Z >= s.X and s.Z >= s.Y then arco.CFrame.LookVector elseif s.Y >= s.X then arco.CFrame.UpVector else arco.CFrame.RightVector
		local largo = math.max(s.X, s.Y, s.Z)
		local culatinPos = marcas.Flecha.Position
		local culatin = Instance.new("Attachment")
		culatin.Name = "Culatin"
		culatin.Parent = piezas.Flecha
		culatin.WorldPosition = culatinPos
		for i, signo in ipairs({ 1, -1 }) do
			local punta = Instance.new("Attachment")
			punta.Name = "PuntaArco" .. i
			punta.Parent = arco
			punta.WorldPosition = culatinPos + eje * signo * largo * 0.475
			local cuerda = Instance.new("Beam")
			cuerda.Name = "Cuerda" .. i
			cuerda.Attachment0 = punta
			cuerda.Attachment1 = culatin
			cuerda.Width0 = 0.045
			cuerda.Width1 = 0.045
			cuerda.Segments = 1
			cuerda.FaceCamera = true
			cuerda.LightInfluence = 1
			cuerda.Color = ColorSequence.new(Color3.fromRGB(214, 200, 168))
			cuerda.Transparency = NumberSequence.new(0)
			cuerda.Parent = arco
		end
	end
	if marcas.Filo and piezas.Hacha then
		local at = Instance.new("Attachment")
		at.Name = "Filo"
		at.Parent = piezas.Hacha
		at.WorldPosition = marcas.Filo.Position
	end
	for _, lado in ipairs({ "OjoIzq", "OjoDer" }) do
		local m = marcas[lado]
		if m then
			local ojo = crearOjo(lado, m.Position, tamOjo)
			ojo.Parent = copia
			table.insert(lista, ojo)
			piezas[lado] = ojo
			-- brillo intenso alrededor del orbe y una llamita espectral que sube de la cuenca
			local luz = Instance.new("PointLight")
			luz.Color = Color3.fromRGB(110, 205, 255)
			luz.Brightness = 1.6
			luz.Range = 3.5
			luz.Shadows = false
			luz.Parent = ojo
			local llama = Instance.new("ParticleEmitter")
			llama.Name = "LlamaEspectral"
			llama.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			llama.Color = ColorSequence.new(Color3.fromRGB(200, 240, 255), Color3.fromRGB(70, 160, 255))
			llama.LightEmission = 1
			llama.LightInfluence = 0
			llama.Rate = 14
			llama.Lifetime = NumberRange.new(0.25, 0.45)
			llama.Speed = NumberRange.new(0.4, 0.9)
			llama.SpreadAngle = Vector2.new(12, 12)
			llama.EmissionDirection = Enum.NormalId.Top
			llama.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tamOjo * 1.3), NumberSequenceKeypoint.new(1, 0) })
			llama.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
			llama.Parent = ojo
		end
	end

	-- Atributos de articulacion para IAEnemigos.planPorDatos
	local soldadas = 0
	for nombre, pieza in pairs(piezas) do
		local def = DEFS[nombre]
		if def and def.rol then
			pieza:SetAttribute("RolIA", def.rol)
			if def.padre then
				pieza:SetAttribute("PadreIA", def.padre)
			end
			pieza:SetAttribute("ConArma", def.arma == true)
		elseif def and def.soldarA then
			pieza:SetAttribute("SoldarA", if piezas[def.soldarA] then def.soldarA else "Torso")
			soldadas += 1
		elseif pieza:GetAttribute("SoldarA") then
			soldadas += 1
		end
	end

	-- Plantilla -> destino: origen en el suelo bajo el torso, -Z = frente
	local suelo = math.huge
	for _, p in ipairs(lista) do
		suelo = math.min(suelo, p.Position.Y - p.Size.Y / 2)
	end
	local origen = V3(torso.Position.X, suelo, torso.Position.Z)
	local transformar = cfSuelo * CFrame.lookAt(origen, origen + frente):Inverse()

	local m = Instance.new("Model")
	m.Name = tipo
	m:SetAttribute("TipoEnemigo", tipo)
	m:SetAttribute("GiroFrontal", 0)
	for _, p in ipairs(lista) do
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = transformar * p.CFrame
		p.Parent = m
	end
	-- Lado de cada articulacion (balanceo alterno de brazos y piernas)
	for _, p in ipairs(lista) do
		if p:GetAttribute("RolIA") then
			local local_ = cfSuelo:PointToObjectSpace(p.Position)
			p:SetAttribute("LadoIA", if local_.X >= 0 then 1 else -1)
		end
	end
	copia:Destroy()

	-- HumanoidRootPart: caja de colision del cuerpo, apoyada en el suelo y mirando al frente
	local alto = (torso.Position - cfSuelo.Position).Y + torso.Size.Y / 2
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = V3(math.max(2.2, torso.Size.X * 0.9), alto, math.max(1.6, torso.Size.Z * 0.9))
	hrp.CFrame = cfSuelo * CF(0, alto / 2, 0)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.CastShadow = false
	hrp.Parent = m
	m.PrimaryPart = hrp

	local vida = VIDA[tipo]
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = vida
	hum.Health = vida
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	local cima = (craneo.Position.Y + craneo.Size.Y / 2) - hrp.Position.Y
	barraVida(hrp, NOMBRE[tipo], vida, cima + 1.6)

	m.Parent = padre
	return m, { tipo = tipo, piezas = #lista, pivotes = pivotes, soldadas = soldadas, escala = escala }
end

return ModeloEsqueleto
