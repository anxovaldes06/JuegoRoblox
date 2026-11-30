--!strict
--[[
ModeloEspirituAmatista (ModuleScript): convierte el modelo importado del ESPIRITU AMATISTA
(diseño3d/EspirituAmatista/EspirituAmatista_Roblox.glb, plantilla en ServerStorage.PlantillasEnemigos)
en el enemigo Nv 7 ConfigEnemigos.EspirituAmatista (mago a distancia).

El .glb no trae texturas: en Blender los colores salen de la emision de los shaders (color base negro),
que Roblox no importa. Aqui se le dan los materiales y colores del render (spirit_turnaround.png):
  Amethyst_Spirit_Body  -> Torso: cristal violeta translucido (Glass)
  Spirit_Fire_Aura      -> Llama: aura de fuego espectral (Neon violeta muy translucido)
  Spirit_Eyes / Mouth / Nose -> cara de calabaza Neon lila casi blanco
  Spirit_Eye_Flames     -> llamas de los ojos Neon magenta
  Spirit_Wisps          -> Cola: jirones Neon violeta translucidos
  Spirit_Particles      -> Orbe_1: chispas de amatista Neon que giran alrededor
  + luz violeta, destellos, AuraSuelo (disco a ras de suelo: fija la altura de flote) y PuntoMagia
    (Attachment delante de la boca: de ahi sale el orbe magico).
Rig compatible con IAEnemigos.planFlotante (Torso, Llama, Cola, Orbe_1, AuraSuelo al HRP).

Uso:  M.crear(padre, plantilla, cfSuelo)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
]]

local ModeloEspirituAmatista = {}

local V3, CF = Vector3.new, CFrame.new

ModeloEspirituAmatista.ALTO = 7.2 -- studs desde la punta inferior hasta lo alto del aura
ModeloEspirituAmatista.FLOTE = 2.0 -- studs entre el suelo y la punta inferior (flota sobre su aura)

local COL = {
	Cuerpo = Color3.fromRGB(168, 110, 245),
	Aura = Color3.fromRGB(150, 70, 255),
	Cara = Color3.fromRGB(250, 222, 255),
	LlamaOjos = Color3.fromRGB(226, 140, 255),
	Jirones = Color3.fromRGB(140, 72, 230),
	Chispas = Color3.fromRGB(240, 204, 255),
	Luz = Color3.fromRGB(176, 96, 255),
	Suelo = Color3.fromRGB(124, 58, 184),
}

type Estilo = { nombre: string, material: Enum.Material, color: Color3, transparencia: number, reflejo: number? }

-- Reconoce cada malla del .glb por su nombre (el importador puede anadir sufijos como ".001")
local function estiloDe(nombre: string): Estilo?
	local n = string.lower(nombre)
	if string.find(n, "body", 1, true) then
		return { nombre = "Torso", material = Enum.Material.Glass, color = COL.Cuerpo, transparencia = 0.3, reflejo = 0.05 }
	elseif string.find(n, "aura", 1, true) then
		return { nombre = "Llama", material = Enum.Material.Neon, color = COL.Aura, transparencia = 0.78 }
	elseif string.find(n, "flame", 1, true) then
		return { nombre = "LlamaOjos", material = Enum.Material.Neon, color = COL.LlamaOjos, transparencia = 0.15 }
	elseif string.find(n, "eye", 1, true) then
		return { nombre = "Ojos", material = Enum.Material.Neon, color = COL.Cara, transparencia = 0 }
	elseif string.find(n, "mouth", 1, true) then
		return { nombre = "Boca", material = Enum.Material.Neon, color = COL.Cara, transparencia = 0 }
	elseif string.find(n, "nose", 1, true) then
		return { nombre = "Nariz", material = Enum.Material.Neon, color = COL.Cara, transparencia = 0 }
	elseif string.find(n, "wisp", 1, true) then
		return { nombre = "Cola", material = Enum.Material.Neon, color = COL.Jirones, transparencia = 0.45 }
	elseif string.find(n, "particle", 1, true) then
		return { nombre = "Orbe_1", material = Enum.Material.Neon, color = COL.Chispas, transparencia = 0 }
	end
	return nil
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
	fondo.BackgroundColor3 = Color3.fromRGB(26, 18, 34)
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
	lblNombre.TextColor3 = Color3.fromRGB(232, 214, 255)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = Color3.fromRGB(52, 34, 52)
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

local function destellos(padre: Instance, ritmo: number, extension: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "PolvoAmatista"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(COL.Chispas, COL.Luz)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(1.0, 2.0)
	e.Speed = NumberRange.new(0.3, 1.2)
	e.SpreadAngle = Vector2.new(extension, extension)
	e.Acceleration = V3(0, 1.2, 0)
	e.Drag = 1.5
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-90, 90)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Parent = padre
	return e
end

-- Caja (en ejes del mundo) que envuelve las piezas
local function cajaDe(partes: { BasePart }): (Vector3, Vector3)
	local minV = V3(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, p in ipairs(partes) do
		local cf, s = p.CFrame, p.Size / 2
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local v = cf * V3(s.X * sx, s.Y * sy, s.Z * sz)
					minV = minV:Min(v)
					maxV = maxV:Max(v)
				end
			end
		end
	end
	return minV, maxV
end

export type Informe = { piezas: number, escala: number, desconocidas: number }

function ModeloEspirituAmatista.crear(padre: Instance, plantilla: Instance, cfSuelo: CFrame): (Model, Informe)
	local copia = plantilla:Clone()
	local partes: { BasePart } = {}
	local cuerpo: BasePart? = nil
	local caraPiezas: { BasePart } = {}
	local desconocidas = 0
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			local est = estiloDe(d.Name)
			if est then
				d.Name = est.nombre
				d.Material = est.material
				d.Color = est.color
				d.Transparency = est.transparencia
				d.Reflectance = est.reflejo or 0
				if d:IsA("MeshPart") then
					d.TextureID = "" -- sin textura: el color lo da Color
				end
				d.CastShadow = est.nombre == "Torso"
				if est.nombre == "Torso" then
					cuerpo = d
				elseif est.nombre == "Ojos" or est.nombre == "Boca" or est.nombre == "Nariz" then
					table.insert(caraPiezas, d)
				end
			else
				desconocidas += 1
			end
			table.insert(partes, d)
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	assert(cuerpo, "[ModeloEspirituAmatista] la plantilla no tiene la malla Amethyst_Spirit_Body")
	local torso = cuerpo :: BasePart

	-- Frente de la plantilla: del centro del cuerpo hacia la cara (ojos, boca y nariz)
	local centroCara = V3()
	for _, p in ipairs(caraPiezas) do
		centroCara += p.Position
	end
	local frente = if #caraPiezas > 0 then (centroCara / #caraPiezas) - torso.Position else V3(0, 0, -1)
	frente = V3(frente.X, 0, frente.Z)
	frente = if frente.Magnitude > 1e-3 then frente.Unit else V3(0, 0, -1)

	-- Escala: el conjunto mide ALTO studs
	local minV, maxV = cajaDe(partes)
	local escala = ModeloEspirituAmatista.ALTO / math.max(0.01, maxV.Y - minV.Y)
	local base = V3(torso.Position.X, minV.Y, torso.Position.Z) -- punta inferior, bajo el cuerpo
	local marcoPlantilla = CFrame.lookAt(base, base + frente)
	local destino = cfSuelo * CF(0, ModeloEspirituAmatista.FLOTE, 0)

	local m = Instance.new("Model")
	m.Name = "EspirituAmatista"
	m:SetAttribute("TipoEnemigo", "EspirituAmatista")
	m:SetAttribute("GiroFrontal", 0)
	for _, p in ipairs(partes) do
		local rel = marcoPlantilla:ToObjectSpace(p.CFrame)
		p.Size *= escala
		p.CFrame = destino * (CF(rel.Position * escala) * rel.Rotation)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.Parent = m
	end
	copia:Destroy()

	-- HumanoidRootPart: envuelve el cuerpo (sin el aura), invisible
	local cuerpoAlto = torso.Size.Y
	local centro = torso.Position
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = V3(math.max(2, torso.Size.X * 0.9), cuerpoAlto * 0.8, math.max(2, torso.Size.Z * 0.9))
	hrp.CFrame = CFrame.lookAt(centro, centro + cfSuelo.LookVector)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.CastShadow = false
	hrp.Parent = m
	m.PrimaryPart = hrp

	-- Luz violeta en el pecho y polvo de amatista
	local luz = Instance.new("PointLight")
	luz.Name = "LuzAmatista"
	luz.Color = COL.Luz
	luz.Brightness = 2.4
	luz.Range = 16
	luz.Shadows = false
	luz.Parent = torso
	destellos(torso, 8, 180)

	-- Punto de magia: delante de la boca (de ahi sale el orbe; IAEnemigos.puntoMagia)
	local boca = m:FindFirstChild("Boca")
	local refBoca = if boca and boca:IsA("BasePart") then boca.Position else centro + V3(0, cuerpoAlto * 0.2, 0)
	local punto = Instance.new("Attachment")
	punto.Name = "PuntoMagia"
	punto.Parent = torso
	punto.WorldPosition = refBoca + cfSuelo.LookVector * 1.6

	-- Aura en el suelo (la pieza mas baja: fija la altura de flote) con destellos que suben
	local aura = Instance.new("Part")
	aura.Name = "AuraSuelo"
	aura.Shape = Enum.PartType.Cylinder
	aura.Size = V3(0.1, 4.4, 4.4)
	aura.CFrame = cfSuelo * CF(0, 0.06, 0) * CFrame.Angles(0, 0, math.pi / 2)
	aura.Material = Enum.Material.Neon
	aura.Color = COL.Suelo
	aura.Transparency = 0.75
	aura.Anchored = true
	aura.CanCollide = false
	aura.CanTouch = false
	aura.CastShadow = false
	aura.Parent = m
	local atAura = Instance.new("Attachment")
	atAura.CFrame = CFrame.Angles(0, 0, -math.pi / 2) -- +Y del attachment hacia arriba
	atAura.Parent = aura
	destellos(atAura, 6, 25)

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 1600
	hum.Health = 1600
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	local _, maxFinal = cajaDe(partes)
	barraVida(hrp, "Espíritu Amatista", 1600, (maxFinal.Y - hrp.Position.Y) + 1.2)

	m.Parent = padre
	return m, { piezas = #partes, escala = escala, desconocidas = desconocidas }
end

return ModeloEspirituAmatista
