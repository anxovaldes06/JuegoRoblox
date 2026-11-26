--!strict
--[[
CrearCalderoBrebaje: caldero de bruja con brebaje verde frente a la Choza Grande (ejecutar en modo Edit).

USO (Command Bar):
  loadstring(game.ServerStorage.HerramientasMapa.CrearCalderoBrebaje.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.MapaMedieval.CalderoBrebaje lo
reconstruye desde cero.

QUE CREA (medido en Studio el 2026-11-27)
  - La puerta de la Choza Grande mira al norte (-Z); su frente queda en z ~ 278-281. El camino llega a
    la puerta en diagonal por el oeste (x -224..-204 entre z 262 y 278), asi que el caldero va a 8 studs
    de la puerta y desplazado al este, sin pisar el camino ni tapar la entrada: (-197, suelo, 270.5).
  - Hoguera: anillo de piedras, troncos cruzados, brasas de neon, llamas (ParticleEmitter) y luz
    calida.
  - Caldero de hierro torneado: 16 lados x 6 anillos que siguen un perfil panzudo, labio grueso, asas y
    tres patas apoyadas en el suelo. Las paredes, patas y piedras colisionan; fuego, brebaje, burbujas,
    vapor y cucharon no.
  - Brebaje verde de neon con capa de brillo, burbujas, vapor verde, chispas y luz verde.
  - Cucharon de madera apoyado en el labio.
  La animacion (burbujas que suben y revientan, superficie que ondula, brillo que late, cucharon que
  remueve y fuego que parpadea) la hace StarterPlayerScripts.AnimacionCaldero en cada cliente, sin
  trafico de red. El modelo lleva la etiqueta "CalderoBrebaje" y los atributos Centro,
  AlturaSuperficie y RadioBrebaje que lee ese script.
]]

-------------------------------------------------------------------------------
local POSICION_XZ = Vector2.new(-197, 270.5)
local ETIQUETA = "CalderoBrebaje"
local N_LADOS = 16
local ALTURA_BASE_OLLA = 0.95 -- la olla queda elevada sobre la hoguera
-- Perfil de la olla: { altura sobre su base, radio exterior }
local PERFIL: { { number } } = {
	{ 0.00, 1.05 },
	{ 0.35, 1.55 },
	{ 0.80, 1.85 },
	{ 1.30, 1.98 },
	{ 1.80, 1.92 },
	{ 2.25, 1.74 },
	{ 2.55, 1.66 },
}
local GROSOR_PARED = 0.22
local VERDE = Color3.fromRGB(86, 226, 64)
local VERDE_CLARO = Color3.fromRGB(176, 255, 120)
local VERDE_VAPOR = Color3.fromRGB(150, 240, 130)
local HIERRO = Color3.fromRGB(38, 38, 42)
local HIERRO_CLARO = Color3.fromRGB(70, 70, 76)
local MADERA = Color3.fromRGB(92, 62, 38)
local MADERA_CLARA = Color3.fromRGB(140, 100, 62)
local PIEDRA = Color3.fromRGB(96, 96, 98)
local FUEGO = Color3.fromRGB(255, 150, 60)
local TEXTURA_HUMO = "rbxasset://textures/particles/smoke_main.dds"
local TEXTURA_FUEGO = "rbxasset://textures/particles/fire_main.dds"
local TEXTURA_CHISPA = "rbxasset://textures/particles/sparkles_main.dds"
local SONIDO_BURBUJEO = "rbxassetid://9120552418" -- agua corriente del proyecto, grave y bajo
-------------------------------------------------------------------------------

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local mapa = Workspace:FindFirstChild("MapaMedieval")
if not mapa then
	warn("[CrearCalderoBrebaje] No existe Workspace.MapaMedieval")
	return "sin mapa"
end

local PI = math.pi
local V3, CF = Vector3.new, CFrame.new
local cos, sin = math.cos, math.sin
local rng = Random.new(20261127)

local grabacion = ChangeHistoryService:TryBeginRecording("CrearCalderoBrebaje")

local previo = mapa:FindFirstChild("CalderoBrebaje")
if previo then
	previo:Destroy()
end

-- Suelo real bajo el caldero (ignora la Choza Grande y cualquier caldero anterior).
local filtro = RaycastParams.new()
filtro.FilterType = Enum.RaycastFilterType.Exclude
local excluir: { Instance } = {}
local choza = Workspace:FindFirstChild("ChozaGrande")
if choza then
	table.insert(excluir, choza)
end
filtro.FilterDescendantsInstances = excluir
local function suelo(x: number, z: number): number
	local r = Workspace:Raycast(V3(x, 60, z), V3(0, -120, 0), filtro)
	return if r then r.Position.Y else 0
end

local cx, cz = POSICION_XZ.X, POSICION_XZ.Y
local y0 = suelo(cx, cz)
local yBase = y0 + ALTURA_BASE_OLLA

local modelo = Instance.new("Model")
modelo.Name = "CalderoBrebaje"
modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- llega entero al cliente (StreamingEnabled)

type Opciones = { colision: boolean?, sombra: boolean?, transparencia: number?, forma: Enum.PartType? }
local function parte(nombre: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, op: Opciones?): Part
	local o: Opciones = op or {}
	local p = Instance.new("Part")
	p.Name = nombre
	p.Shape = o.forma or Enum.PartType.Block
	p.Size = tam
	p.CFrame = cf
	p.Material = material
	p.Color = color
	p.Anchored = true
	p.CanCollide = if o.colision == nil then false else o.colision
	p.CanQuery = p.CanCollide
	p.CanTouch = false
	p.CastShadow = if o.sombra == nil then true else o.sombra
	p.Transparency = o.transparencia or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = modelo
	return p
end

-- Cilindro vertical (el eje de un Part cilindro es su X local).
local function disco(nombre: string, centro: Vector3, diametro: number, alto: number, material: Enum.Material, color: Color3, op: Opciones?): Part
	local o: Opciones = op or {}
	o.forma = Enum.PartType.Cylinder
	return parte(nombre, V3(alto, diametro, diametro), CF(centro) * CFrame.Angles(0, 0, PI / 2), material, color, o)
end

-- Barra cilindrica entre dos puntos.
local function barra(nombre: string, a: Vector3, b: Vector3, diametro: number, material: Enum.Material, color: Color3, op: Opciones?): Part
	local o: Opciones = op or {}
	o.forma = Enum.PartType.Cylinder
	local largo = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, PI / 2, 0)
	return parte(nombre, V3(largo, diametro, diametro), cf, material, color, o)
end

local function invisible(nombre: string, tam: Vector3, cf: CFrame): Part
	return parte(nombre, tam, cf, Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), { colision = false, sombra = false, transparencia = 1 })
end

local function emisor(padre: Instance, nombre: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	for k, v in pairs(props) do
		(e :: any)[k] = v
	end
	e.Parent = padre
	return e
end

local function luz(padre: Instance, nombre: string, color: Color3, brillo: number, rango: number, sombras: boolean): PointLight
	local l = Instance.new("PointLight")
	l.Name = nombre
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = sombras
	l.Parent = padre
	return l
end

-------------------------------------------------------------------------------
-- 0. Tierra pisada: la hierba decorativa del Terrain tapaba la hoguera. Se cambia Grass por Ground en
--    la capa superficial bajo el fuego (region alineada a la rejilla de voxeles de 4 studs).
-------------------------------------------------------------------------------
do
	local function alinear(v: number, haciaArriba: boolean): number
		return if haciaArriba then math.ceil(v / 4) * 4 else math.floor(v / 4) * 4
	end
	local minimo = V3(alinear(cx - 4, false), alinear(y0 - 4, false), alinear(cz - 4, false))
	local maximo = V3(alinear(cx + 4, true), alinear(y0 + 2, true), alinear(cz + 4, true))
	Workspace.Terrain:ReplaceMaterial(Region3.new(minimo, maximo), 4, Enum.Material.Grass, Enum.Material.Ground)
end

-------------------------------------------------------------------------------
-- 1. Hoguera
-------------------------------------------------------------------------------
for i = 0, 9 do
	local a = i / 10 * 2 * PI + rng:NextNumber(-0.12, 0.12)
	local r = 2.75 + rng:NextNumber(-0.15, 0.15)
	local s = rng:NextNumber(0.65, 0.95)
	parte(
		"PiedraHoguera",
		V3(s * 1.25, s * 0.7, s),
		CF(cx + cos(a) * r, y0 + s * 0.22, cz + sin(a) * r) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), a + rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.25, 0.25)),
		Enum.Material.Slate,
		PIEDRA:Lerp(Color3.fromRGB(70, 70, 74), rng:NextNumber()),
		{ colision = true }
	)
end
disco("CenizaHoguera", V3(cx, y0 + 0.03, cz), 4.6, 0.06, Enum.Material.Slate, Color3.fromRGB(46, 42, 40), { sombra = false })
for i = 0, 3 do
	local a = i / 4 * PI + 0.35
	local d = V3(cos(a), 0, sin(a))
	local p0 = V3(cx, y0 + 0.22, cz) - d * 1.45
	local p1 = V3(cx, y0 + 0.40, cz) + d * 1.45
	barra("TroncoHoguera", p0, p1, 0.36, Enum.Material.Wood, MADERA)
end
for i = 1, 7 do
	local a = rng:NextNumber(0, 2 * PI)
	local r = rng:NextNumber(0.1, 1.2)
	local s = rng:NextNumber(0.25, 0.45)
	parte(
		"Brasa",
		V3(s, s * 0.45, s * 0.8),
		CF(cx + cos(a) * r, y0 + 0.12, cz + sin(a) * r) * CFrame.Angles(0, rng:NextNumber(0, PI), 0),
		Enum.Material.Neon,
		Color3.fromRGB(255, rng:NextInteger(90, 140), 40),
		{ sombra = false }
	)
end
local fuego = invisible("FuegoHoguera", V3(1.6, 0.2, 1.6), CF(cx, y0 + 0.35, cz))
emisor(fuego, "Llamas", {
	Texture = TEXTURA_FUEGO,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 210, 110)),
		ColorSequenceKeypoint.new(0.5, FUEGO),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 50, 20)),
	}),
	LightEmission = 1,
	Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 0.15),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Lifetime = NumberRange.new(0.35, 0.6),
	Rate = 32,
	Speed = NumberRange.new(1.2, 2.2),
	SpreadAngle = Vector2.new(18, 18),
	EmissionDirection = Enum.NormalId.Top,
	RotSpeed = NumberRange.new(-60, 60),
	Rotation = NumberRange.new(0, 360),
})
emisor(fuego, "Pavesas", {
	Texture = TEXTURA_CHISPA,
	Color = ColorSequence.new(Color3.fromRGB(255, 170, 70)),
	LightEmission = 1,
	Size = NumberSequence.new(0.12, 0.02),
	Lifetime = NumberRange.new(0.8, 1.4),
	Rate = 5,
	Speed = NumberRange.new(2, 4),
	SpreadAngle = Vector2.new(35, 35),
	Acceleration = V3(0, 1.5, 0),
	EmissionDirection = Enum.NormalId.Top,
})
luz(fuego, "LuzFuego", FUEGO, 1.6, 14, true)

-------------------------------------------------------------------------------
-- 2. Olla de hierro torneada
-------------------------------------------------------------------------------
for k = 1, #PERFIL - 1 do
	local h0, r0 = PERFIL[k][1], PERFIL[k][2]
	local h1, r1 = PERFIL[k + 1][1], PERFIL[k + 1][2]
	local hm, rm = (h0 + h1) / 2, (r0 + r1) / 2
	local largo = math.sqrt((h1 - h0) ^ 2 + (r1 - r0) ^ 2)
	local inclinacion = math.atan2(r1 - r0, h1 - h0) -- >0: la pared se abre hacia arriba
	local ancho = 2 * rm * math.tan(PI / N_LADOS) + 0.06
	for i = 0, N_LADOS - 1 do
		local a = i / N_LADOS * 2 * PI
		local pos = V3(cx + cos(a) * rm, yBase + hm, cz + sin(a) * rm)
		-- -Z local mira al eje de la olla (+Z hacia fuera): girar +inclinacion sobre X lleva la Y
		-- local hacia +Z, es decir, abre el borde superior del tramo hacia fuera.
		local cf = CFrame.lookAt(pos, V3(cx, pos.Y, cz)) * CFrame.Angles(inclinacion, 0, 0)
		parte("ParedCaldero", V3(ancho, largo + 0.05, GROSOR_PARED), cf, Enum.Material.Metal, HIERRO, { colision = true })
	end
end
disco("FondoCaldero", V3(cx, yBase + 0.06, cz), 2.2, 0.14, Enum.Material.Metal, HIERRO, { colision = true })
-- Labio grueso
local hLabio, rLabio = PERFIL[#PERFIL][1], PERFIL[#PERFIL][2]
for i = 0, N_LADOS - 1 do
	local a = i / N_LADOS * 2 * PI
	local pos = V3(cx + cos(a) * (rLabio + 0.04), yBase + hLabio + 0.08, cz + sin(a) * (rLabio + 0.04))
	local ancho = 2 * (rLabio + 0.04) * math.tan(PI / N_LADOS) + 0.12
	parte("LabioCaldero", V3(ancho, 0.24, 0.36), CFrame.lookAt(pos, V3(cx, pos.Y, cz)), Enum.Material.Metal, HIERRO_CLARO, { colision = true })
end
-- Asas laterales (orejeta + aro de 5 tramos)
for _, lado in ipairs({ 1, -1 }) do
	local rA = 1.94
	parte("OrejetaAsa", V3(0.3, 0.35, 0.3), CF(cx + lado * rA, yBase + 1.95, cz), Enum.Material.Metal, HIERRO_CLARO)
	-- Aro semicircular que cuelga de la orejeta, en el plano tangente a la olla.
	local prev: Vector3? = nil
	for j = 0, 5 do
		local t = j / 5 * PI
		local p = V3(cx + lado * (rA + 0.18), yBase + 1.95 - sin(t) * 0.5, cz + cos(t) * 0.5)
		if prev then
			barra("AsaCaldero", prev, p, 0.09, Enum.Material.Metal, HIERRO_CLARO)
		end
		prev = p
	end
end
-- Tres patas hasta el suelo
for i = 0, 2 do
	local a = i / 3 * 2 * PI + PI / 6
	local arriba = V3(cx + cos(a) * 1.25, yBase + 0.25, cz + sin(a) * 1.25)
	local abajo = V3(cx + cos(a) * 1.75, y0 + 0.05, cz + sin(a) * 1.75)
	barra("PataCaldero", arriba, abajo, 0.28, Enum.Material.Metal, HIERRO, { colision = true })
	parte("PiePata", V3(0.42, 0.14, 0.42), CF(abajo.X, y0 + 0.07, abajo.Z), Enum.Material.Metal, HIERRO)
end

-------------------------------------------------------------------------------
-- 3. Brebaje verde
-------------------------------------------------------------------------------
local ySup = yBase + 2.22
local rInterior = 1.74 - GROSOR_PARED / 2 - 0.02 -- radio interior a la altura de la superficie
disco("InteriorCaldero", V3(cx, ySup - 0.30, cz), rInterior * 2, 0.5, Enum.Material.SmoothPlastic, Color3.fromRGB(20, 46, 18), { sombra = false })
local superficie = disco("BrebajeSuperficie", V3(cx, ySup, cz), rInterior * 2, 0.08, Enum.Material.Neon, VERDE, { sombra = false, transparencia = 0.05 })
disco("BrebajeBrillo", V3(cx, ySup + 0.05, cz), rInterior * 1.4, 0.02, Enum.Material.Neon, VERDE_CLARO, { sombra = false, transparencia = 0.55 })
for i = 1, 7 do
	local a = rng:NextNumber(0, 2 * PI)
	local r = rng:NextNumber(0, rInterior * 0.75)
	local d = rng:NextNumber(0.22, 0.42)
	parte(
		"BurbujaBrebaje",
		V3(d, d, d),
		CF(cx + cos(a) * r, ySup + 0.05, cz + sin(a) * r),
		Enum.Material.Neon,
		VERDE_CLARO,
		{ sombra = false, forma = Enum.PartType.Ball, transparencia = 0.2 }
	)
end
emisor(superficie, "Burbujas", {
	Texture = TEXTURA_CHISPA,
	Color = ColorSequence.new(VERDE_CLARO),
	LightEmission = 0.9,
	Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(1, 0.04),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Lifetime = NumberRange.new(0.5, 1.0),
	Rate = 14,
	Speed = NumberRange.new(0.8, 1.8),
	SpreadAngle = Vector2.new(25, 25),
	EmissionDirection = Enum.NormalId.Right, -- la X local del disco apunta hacia arriba
})
local vapor = invisible("VaporBrebaje", V3(2.4, 0.2, 2.4), CF(cx, ySup + 0.3, cz))
emisor(vapor, "Vapor", {
	Texture = TEXTURA_HUMO,
	Color = ColorSequence.new(VERDE_VAPOR),
	LightEmission = 0.35,
	Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 2.6),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(0.4, 0.8),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Lifetime = NumberRange.new(2.2, 3.4),
	Rate = 6,
	Speed = NumberRange.new(0.8, 1.4),
	SpreadAngle = Vector2.new(12, 12),
	RotSpeed = NumberRange.new(-25, 25),
	Rotation = NumberRange.new(0, 360),
	Acceleration = V3(0, 0.4, 0),
	EmissionDirection = Enum.NormalId.Top,
})
luz(vapor, "LuzBrebaje", VERDE, 1.4, 12, false)
local sonido = Instance.new("Sound")
sonido.Name = "Burbujeo"
sonido.SoundId = SONIDO_BURBUJEO
sonido.Volume = 0.25
sonido.PlaybackSpeed = 0.62
sonido.Looped = true
sonido.RollOffMode = Enum.RollOffMode.InverseTapered
sonido.RollOffMinDistance = 5
sonido.RollOffMaxDistance = 32
sonido.Playing = true
sonido.Parent = vapor

-------------------------------------------------------------------------------
-- 4. Cucharon de madera (lo hace girar AnimacionCaldero)
-------------------------------------------------------------------------------
local cucharon = Instance.new("Model")
cucharon.Name = "Cucharon"
cucharon.Parent = modelo
do
	local a = PI * 0.15
	local dentro = V3(cx + cos(a) * 0.55, ySup - 0.55, cz + sin(a) * 0.55)
	local fuera = V3(cx + cos(a) * 1.95, ySup + 1.75, cz + sin(a) * 1.95)
	local mango = barra("MangoCucharon", dentro, fuera, 0.16, Enum.Material.Wood, MADERA_CLARA)
	mango.Parent = cucharon
	local pala = parte("PalaCucharon", V3(0.55, 0.12, 0.7), CFrame.lookAt(dentro, fuera) * CF(0, 0, 0.2), Enum.Material.Wood, MADERA_CLARA)
	pala.Parent = cucharon
	cucharon.PrimaryPart = mango
end

-------------------------------------------------------------------------------
-- Cierre
-------------------------------------------------------------------------------
modelo:SetAttribute("Centro", V3(cx, yBase, cz))
modelo:SetAttribute("AlturaSuperficie", ySup)
modelo:SetAttribute("RadioBrebaje", rInterior)
modelo.PrimaryPart = superficie
modelo.Parent = mapa
CollectionService:AddTag(modelo, ETIQUETA)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

local n = 0
for _, d in ipairs(modelo:GetDescendants()) do
	if d:IsA("BasePart") then
		n += 1
	end
end
local texto = string.format("[CrearCalderoBrebaje] Caldero creado en (%.1f, %.2f, %.1f): %d piezas", cx, y0, cz, n)
print(texto)
return texto
