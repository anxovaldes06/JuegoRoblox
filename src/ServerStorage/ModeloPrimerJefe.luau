--!strict
--[[
ModeloPrimerJefe (ModuleScript, 2026-12-23): construye a La Parca y a su cortejo (JefeParca, SecuazMago, SecuazVelocista,
SecuazTitan, SecuazGuerrero) listos para IAEnemigos.planPorDatos: HumanoidRootPart (unica pieza que colisiona), Humanoid y
una pieza por articulacion con RolIA / PadreIA / LadoIA / IndiceIA / ConArma y su Attachment PivoteIA.

Dos origenes, mismo resultado:
  1. ServerStorage.PlantillasEnemigos.<Tipo>: el .glb de diseño3d/PrimerJefe importado con el 3D Importer. Se colocan las
     mallas por las marcas Pivote_* y Marca_* del archivo; no hay que poner atributos a mano.
  2. Si no hay plantilla, ServerStorage.PiezasPrimerJefe.<Tipo> (generado por el mismo script de Blender) en Parts nativas.

Uso:  M.crear(tipo, cfSuelo)  -- cfSuelo: entre los pies, mirando hacia donde mira el modelo. Devuelve el Model sin Parent
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

local ModeloPrimerJefe = {}

local ALTURA_CADERA = 0.8 -- separacion entre el suelo y la caja que colisiona
-- Caja del HumanoidRootPart: es lo que alcanzan espadas, flechas y rayos
local CAJAS: { [string]: Vector3 } = {
	JefeParca = Vector3.new(3.6, 11, 2.6),
	SecuazMago = Vector3.new(2.6, 6, 2),
	SecuazVelocista = Vector3.new(2.4, 5.2, 2),
	SecuazTitan = Vector3.new(4.6, 8.6, 3.2),
	SecuazGuerrero = Vector3.new(3, 6.4, 2.2),
}
local VOLUMEN_SOMBRA = 0.35 -- las piezas menores no proyectan sombra

-- Llamas pequenas en los puntos magicos (sockets del .glb): ojos de La Parca, hoja del Mago, hoces del Velocista
local LLAMAS: { [string]: { [string]: { color: Color3, tam: number, ritmo: number } } } = {
	JefeParca = {
		OjoDer = { color = Color3.fromRGB(178, 86, 255), tam = 0.45, ritmo = 16 },
		OjoIzq = { color = Color3.fromRGB(178, 86, 255), tam = 0.45, ritmo = 16 },
		PuntoMagia = { color = Color3.fromRGB(150, 70, 235), tam = 0.9, ritmo = 10 },
	},
	SecuazMago = { PuntoMagia = { color = Color3.fromRGB(190, 110, 255), tam = 1.1, ritmo = 22 } },
	SecuazVelocista = {
		Filo = { color = Color3.fromRGB(96, 226, 255), tam = 0.5, ritmo = 12 },
		FiloIzq = { color = Color3.fromRGB(96, 226, 255), tam = 0.5, ritmo = 12 },
	},
}

local function llama(at: Attachment, color: Color3, tam: number, ritmo: number)
	local f = Instance.new("ParticleEmitter")
	f.Name = "Llama"
	f.Texture = "rbxasset://textures/particles/fire_main.dds"
	f.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
	f.LightEmission = 0.85
	f.Lifetime = NumberRange.new(0.35, 0.7)
	f.Speed = NumberRange.new(1, 2.4)
	f.EmissionDirection = Enum.NormalId.Top
	f.SpreadAngle = Vector2.new(18, 18)
	f.Acceleration = Vector3.new(0, 3, 0)
	f.Rate = ritmo
	f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam), NumberSequenceKeypoint.new(1, 0) })
	f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	f.Parent = at
end

local prototipos: { [string]: Model } = {}

local function datosDe(tipo: string): any
	return require((ServerStorage:WaitForChild("PiezasPrimerJefe") :: any):WaitForChild(tipo)) :: any
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function inerte(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
end

local function adjunto(nombre: string, parte: BasePart, mundo: Vector3)
	local at = Instance.new("Attachment")
	at.Name = nombre
	at.Parent = parte
	at.WorldPosition = mundo
end

-- Una Part a partir de { forma, color, sx, sy, sz, x, y, z, qx, qy, qz, qw }
function ModeloPrimerJefe.parte(d: { number }): Part
	local p = ModelosEquipo.parteGenerada(d)
	p.CastShadow = p.Size.X * p.Size.Y * p.Size.Z > VOLUMEN_SOMBRA
	return p
end

local function hueso(def: any, pivote: Vector3): Part
	local p = Instance.new("Part")
	p.Name = def.nombre
	p.Size = Vector3.new(0.3, 0.3, 0.3)
	p.Transparency = 1
	p.CastShadow = false
	p.CanQuery = false
	p.CFrame = CFrame.new(pivote)
	return p
end

local function aplicarAtributos(p: BasePart, def: any)
	for nombre, valor in pairs(def.atributos) do
		p:SetAttribute(nombre, valor)
	end
	if def.pivote then
		adjunto("PivoteIA", p, v3(def.pivote))
	end
end

local function desdeParts(tipo: string, datos: any): Model
	local m = Instance.new("Model")
	local huesos: { [string]: BasePart } = {}
	for _, def in ipairs(datos.piezas) do
		local h = hueso(def, v3(def.pivote))
		inerte(h)
		aplicarAtributos(h, def)
		h.Parent = m
		huesos[def.nombre] = h
		for i, d in ipairs(def.partes) do
			local p = ModeloPrimerJefe.parte(d)
			inerte(p)
			p.CanQuery = false
			p.Name = "Visual" -- nunca el nombre de una articulacion
			p:SetAttribute("SoldarA", def.nombre)
			p.Parent = m
		end
	end
	for nombre, s in pairs(datos.sockets) do
		if huesos[s.pieza] then
			adjunto(nombre, huesos[s.pieza], v3(s.pos))
		end
	end
	return m
end

-- .glb importado: el origen y el giro salen de las marcas Pivote_Torso, Pivote_Cabeza y Pivote_Frente
local function desdePlantilla(tipo: string, plantilla: Model, datos: any): Model?
	local copia = plantilla:Clone()
	local function marca(nombre: string): BasePart?
		local p = copia:FindFirstChild(nombre, true)
		return if p and p:IsA("BasePart") then p else nil
	end
	local torso, cabeza, frente = marca("Pivote_Torso"), marca("Pivote_Cabeza"), marca("Pivote_Frente")
	local defs: { [string]: any } = {}
	for _, def in ipairs(datos.piezas) do
		defs[def.nombre] = def
	end
	if not torso or not cabeza or not frente then
		warn("[ModeloPrimerJefe] PlantillasEnemigos." .. tipo .. " no tiene las marcas Pivote_*: se usan Parts")
		return nil
	end
	local esperada = v3(defs.Cabeza.pivote) - v3(defs.Torso.pivote)
	local escala = esperada.Magnitude / math.max(0.01, (cabeza.Position - torso.Position).Magnitude)
	if math.abs(escala - 1) > 0.01 then
		copia:ScaleTo(copia:GetScale() * escala)
	end
	local mirar = frente.Position - torso.Position
	mirar = Vector3.new(mirar.X, 0, mirar.Z)
	local giro = CFrame.lookAt(Vector3.zero, if mirar.Magnitude > 0.01 then mirar.Unit else -Vector3.zAxis)
	local origen = CFrame.new(torso.Position) * giro * CFrame.new(-v3(defs.Torso.pivote))
	local aOrigen = origen:Inverse()

	local m = Instance.new("Model")
	local encontradas: { [string]: BasePart } = {}
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = aOrigen * d.CFrame
			local base = string.match(d.Name, "^(.+)_Brillo$")
			if defs[d.Name] then
				encontradas[d.Name] = d
			elseif base and defs[base] then
				d.Material = Enum.Material.Neon
				d:SetAttribute("SoldarA", base)
			else
				continue -- Pivote_*, Marca_* y cualquier otra marca
			end
			for _, j in ipairs(d:GetDescendants()) do
				if j:IsA("JointInstance") or j:IsA("WeldConstraint") then
					j:Destroy()
				end
			end
			inerte(d)
			d.CanQuery = false
			d.Parent = m
		end
	end
	copia:Destroy()
	for nombre, def in pairs(defs) do
		local p = encontradas[nombre]
		if not p then
			warn("[ModeloPrimerJefe] a la plantilla " .. tipo .. " le falta la malla " .. nombre .. ": se usan Parts")
			m:Destroy()
			return nil
		end
		aplicarAtributos(p, def)
	end
	for nombre, s in pairs(datos.sockets) do
		if encontradas[s.pieza] then
			adjunto(nombre, encontradas[s.pieza], v3(s.pos))
		end
	end
	return m
end

local function construir(tipo: string): Model
	local datos = datosDe(tipo)
	local carpeta = ServerStorage:FindFirstChild("PlantillasEnemigos")
	local plantilla = carpeta and carpeta:FindFirstChild(tipo)
	local m = if plantilla and plantilla:IsA("Model") then desdePlantilla(tipo, plantilla, datos) else nil
	local modelo = m or desdeParts(tipo, datos)
	modelo.Name = tipo
	modelo:SetAttribute("ModeloImportado", m ~= nil)

	local caja = CAJAS[tipo]
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = caja
	hrp.CFrame = CFrame.new(0, ALTURA_CADERA + caja.Y / 2, 0)
	hrp.Transparency = 1
	hrp.CastShadow = false
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.Parent = modelo
	modelo.PrimaryPart = hrp

	-- Luz del aura: morada y tenue, para leer la silueta de noche
	local luz = Instance.new("PointLight")
	luz.Name = "LuzAura"
	luz.Color = Color3.fromRGB(186, 150, 245)
	luz.Brightness = if tipo == "JefeParca" then 1.4 else 0.8
	luz.Range = if tipo == "JefeParca" then 22 else 13
	luz.Shadows = false
	luz.Parent = hrp

	for nombre, ll in pairs(LLAMAS[tipo] or {}) do
		local at = modelo:FindFirstChild(nombre, true)
		if at and at:IsA("Attachment") then
			llama(at, ll.color, ll.tam, ll.ritmo)
		end
	end

	local hum = Instance.new("Humanoid")
	local cfg = ConfigEnemigos.obtener(tipo)
	hum.MaxHealth = cfg.vidaMaxima
	hum.Health = cfg.vidaMaxima
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = modelo

	modelo:SetAttribute("TipoEnemigo", tipo)
	modelo:SetAttribute("GiroFrontal", 0)
	modelo:SetAttribute("AlturaCaderaFija", ALTURA_CADERA)
	return modelo
end

-- Distancia del suelo al centro del HumanoidRootPart (para colocar el modelo con PivotTo)
function ModeloPrimerJefe.alturaRaiz(tipo: string): number
	return ALTURA_CADERA + CAJAS[tipo].Y / 2
end

function ModeloPrimerJefe.crear(tipo: string, cfSuelo: CFrame): Model
	assert(CAJAS[tipo], "[ModeloPrimerJefe] tipo desconocido: " .. tostring(tipo))
	local proto = prototipos[tipo]
	if not proto then
		proto = construir(tipo)
		prototipos[tipo] = proto
	end
	local m = proto:Clone()
	m:PivotTo(cfSuelo * CFrame.new(0, ModeloPrimerJefe.alturaRaiz(tipo), 0))
	return m
end

return ModeloPrimerJefe
