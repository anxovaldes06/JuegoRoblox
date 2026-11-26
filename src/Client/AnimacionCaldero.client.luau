--!strict
-- AnimacionCaldero: anima en el cliente los calderos con la etiqueta "CalderoBrebaje" (los crea
-- HerramientasMapa.CrearCalderoBrebaje). Todo es local: las piezas siguen ancladas en el servidor y no
-- se replica nada.
--   * Burbujas de neon que suben desde el brebaje, crecen y revientan en un punto nuevo.
--   * Superficie que ondula y cambia de tono; capa de brillo que late.
--   * Cucharon que remueve en circulo, con un ligero cabeceo.
--   * Luz verde del brebaje que pulsa y luz de la hoguera que parpadea.
-- Solo se anima si la camara esta a menos de DISTANCIA_MAX studs.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ETIQUETA = "CalderoBrebaje"
local DISTANCIA_MAX = 140
local VERDE = Color3.fromRGB(86, 226, 64)
local VERDE_INTENSO = Color3.fromRGB(46, 196, 70)
local VELOCIDAD_REMOVER = 0.9 -- rad/s

type Burbuja = {
	parte: BasePart,
	tam: number,
	fase: number,
	duracion: number,
	offset: Vector3,
}

type Caldero = {
	modelo: Model,
	centro: Vector3,
	ySup: number,
	radio: number,
	superficie: BasePart?,
	superficieCF: CFrame,
	brillo: BasePart?,
	brilloTam: Vector3,
	cucharon: Model?,
	cucharonRel: CFrame, -- pivote del cucharon relativo al eje del caldero
	luzBrebaje: PointLight?,
	luzFuego: PointLight?,
	burbujas: { Burbuja },
	t: number,
}

local rng = Random.new()
local calderos: { [Model]: Caldero } = {}

local function puntoAleatorio(c: Caldero): Vector3
	local a = rng:NextNumber(0, 2 * math.pi)
	local r = math.sqrt(rng:NextNumber()) * c.radio * 0.72
	return Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end

local function registrar(inst: Instance)
	if not inst:IsA("Model") or calderos[inst] then
		return
	end
	local modelo = inst :: Model
	local centro = modelo:GetAttribute("Centro")
	local ySup = modelo:GetAttribute("AlturaSuperficie")
	local radio = modelo:GetAttribute("RadioBrebaje")
	if typeof(centro) ~= "Vector3" or type(ySup) ~= "number" or type(radio) ~= "number" then
		return
	end

	local superficie = modelo:FindFirstChild("BrebajeSuperficie")
	local brillo = modelo:FindFirstChild("BrebajeBrillo")
	local cucharon = modelo:FindFirstChild("Cucharon")
	local vapor = modelo:FindFirstChild("VaporBrebaje")
	local fuego = modelo:FindFirstChild("FuegoHoguera")

	local c: Caldero = {
		modelo = modelo,
		centro = centro,
		ySup = ySup,
		radio = radio,
		superficie = if superficie and superficie:IsA("BasePart") then superficie else nil,
		superficieCF = if superficie and superficie:IsA("BasePart") then superficie.CFrame else CFrame.identity,
		brillo = if brillo and brillo:IsA("BasePart") then brillo else nil,
		brilloTam = if brillo and brillo:IsA("BasePart") then brillo.Size else Vector3.one,
		cucharon = if cucharon and cucharon:IsA("Model") then cucharon else nil,
		cucharonRel = CFrame.identity,
		luzBrebaje = if vapor then vapor:FindFirstChildWhichIsA("PointLight") else nil,
		luzFuego = if fuego then fuego:FindFirstChildWhichIsA("PointLight") else nil,
		burbujas = {},
		t = rng:NextNumber(0, 10),
	}
	if c.cucharon then
		c.cucharonRel = CFrame.new(centro):ToObjectSpace(c.cucharon:GetPivot())
	end
	for _, d in ipairs(modelo:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "BurbujaBrebaje" then
			local b: Burbuja = {
				parte = d,
				tam = d.Size.X,
				fase = rng:NextNumber(),
				duracion = rng:NextNumber(0.9, 1.6),
				offset = Vector3.zero,
			}
			b.offset = puntoAleatorio(c)
			table.insert(c.burbujas, b)
		end
	end
	calderos[modelo] = c
end

local function quitar(inst: Instance)
	if inst:IsA("Model") then
		calderos[inst] = nil
	end
end

local function animar(c: Caldero, dt: number)
	c.t += dt
	local t = c.t

	-- Superficie: ondula y alterna entre dos verdes.
	if c.superficie then
		c.superficie.CFrame = c.superficieCF + Vector3.new(0, math.sin(t * 2.1) * 0.035, 0)
		c.superficie.Color = VERDE:Lerp(VERDE_INTENSO, (math.sin(t * 1.3) + 1) / 2)
	end
	if c.brillo then
		local k = 1 + math.sin(t * 2.7) * 0.12
		c.brillo.Size = Vector3.new(c.brilloTam.X, c.brilloTam.Y * k, c.brilloTam.Z * k)
		c.brillo.Transparency = 0.5 + math.sin(t * 3.4) * 0.12
		c.brillo.CFrame = c.superficieCF + Vector3.new(0, 0.05 + math.sin(t * 2.1) * 0.035, 0)
	end

	-- Burbujas: suben 0.35 studs, crecen y se desvanecen; despues reaparecen en otro punto.
	for _, b in ipairs(c.burbujas) do
		b.fase += dt / b.duracion
		if b.fase >= 1 then
			b.fase -= 1
			b.duracion = rng:NextNumber(0.9, 1.6)
			b.offset = puntoAleatorio(c)
		end
		local f = b.fase
		local s = b.tam * (0.35 + f * 0.9)
		b.parte.Size = Vector3.new(s, s, s)
		b.parte.Transparency = if f < 0.8 then 0.15 + f * 0.2 else 0.31 + (f - 0.8) * 3.45
		b.parte.CFrame = CFrame.new(c.centro.X + b.offset.X, c.ySup - 0.1 + f * 0.35, c.centro.Z + b.offset.Z)
	end

	-- Cucharon: gira alrededor del eje con un leve cabeceo.
	if c.cucharon then
		local giro = CFrame.Angles(0, t * VELOCIDAD_REMOVER, 0) * CFrame.Angles(math.sin(t * 1.8) * 0.05, 0, 0)
		c.cucharon:PivotTo(CFrame.new(c.centro) * giro * c.cucharonRel)
	end

	-- Luces.
	if c.luzBrebaje then
		c.luzBrebaje.Brightness = 1.3 + math.sin(t * 2.3) * 0.35
	end
	if c.luzFuego then
		c.luzFuego.Brightness = 1.4 + math.noise(t * 4.0, 0.5) * 0.9 + math.sin(t * 13) * 0.08
	end
end

for _, inst in ipairs(CollectionService:GetTagged(ETIQUETA)) do
	registrar(inst)
end
CollectionService:GetInstanceAddedSignal(ETIQUETA):Connect(function(inst)
	-- Con StreamingEnabled el modelo llega entero (Atomic); se espera un frame para sus hijos.
	task.defer(registrar, inst)
end)
CollectionService:GetInstanceRemovedSignal(ETIQUETA):Connect(quitar)

RunService.RenderStepped:Connect(function(dt: number)
	local camara = Workspace.CurrentCamera
	if not camara then
		return
	end
	local pos = camara.CFrame.Position
	for modelo, c in pairs(calderos) do
		if not modelo.Parent then
			calderos[modelo] = nil
		elseif (c.centro - pos).Magnitude <= DISTANCIA_MAX then
			animar(c, dt)
		end
	end
end)
