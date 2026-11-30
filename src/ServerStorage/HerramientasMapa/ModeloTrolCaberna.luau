--!strict
--[[
ModeloTrolCaberna (ModuleScript): convierte el modelo importado del TROL DE LAS CAVERNAS (plantilla en
ServerStorage.PlantillasEnemigos.TrolCaberna) en el enemigo Nv 7 ConfigEnemigos.TrolCaberna.

La plantilla es el TrolCaberna importado (TrolCaberna_Roblox.glb) con sus mallas SEGMENTADAS en Studio
(segment_mesh, 2026-11-30) para poder articularlas:
  Trol_Cuerpo -> torso, head, left leg, right leg, left arm, right arm
  Trol_Ropa   -> apron and belt (... chest strap), shoulder pad, brazales y adornos sueltos
  Maza_Madera, Trol_Pelo (sin tocar)
Los nombres los puso la IA de segmentacion: se identifican por nombre y por posicion, nunca por el lado.

Resultado (rig compatible con IAEnemigos.planTrol):
  HumanoidRootPart (invisible) + Humanoid + BarraVida
  Torso (Cuerpo), Head (Cabeza), Pierna x2, Brazo (el de la maza, atributo ConMaza) y BrazoFijo (el otro,
  soldado al torso: su brazal forma parte del delantal y se separaria si se moviera).
  Maza, hombrera y brazal del brazo de la maza: UnidoA = "Brazo". Pelo: UnidoA = "Cabeza".
  En el modelo importado la maza apunta hacia atras; se gira 180 grados sobre la mano para que apunte al
  frente, como en el diseno original (generar_trol_cavernas.py: "la maza apunta al frente").

Uso:  M.crear(padre, plantilla, cfSuelo)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
      La plantilla lleva el atributo Frente (Vector3): hacia donde mira la cara en la plantilla.
]]

local ModeloTrolCaberna = {}

local V3, CF = Vector3.new, CFrame.new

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

-- Extremos del eje mas largo de una pieza
local function extremos(p: BasePart): (Vector3, Vector3)
	local s = p.Size
	local cf = p.CFrame
	if s.X >= s.Y and s.X >= s.Z then
		return cf * V3(s.X / 2, 0, 0), cf * V3(-s.X / 2, 0, 0)
	elseif s.Y >= s.Z then
		return cf * V3(0, s.Y / 2, 0), cf * V3(0, -s.Y / 2, 0)
	end
	return cf * V3(0, 0, s.Z / 2), cf * V3(0, 0, -s.Z / 2)
end

-- true si el centro de 'p' cae dentro de la caja de 'caja' ampliada 'margen' studs
local function dentroDe(p: BasePart, caja: BasePart, margen: number): boolean
	local local_ = caja.CFrame:PointToObjectSpace(p.Position)
	local m = caja.Size / 2 + V3(margen, margen, margen)
	return math.abs(local_.X) <= m.X and math.abs(local_.Y) <= m.Y and math.abs(local_.Z) <= m.Z
end

export type Informe = { piezas: number, brazo: number, cabeza: number, torso: number, mazaGirada: boolean }

function ModeloTrolCaberna.crear(padre: Instance, plantilla: Model, cfSuelo: CFrame): (Model, Informe)
	local copia = plantilla:Clone()
	local frenteAttr = plantilla:GetAttribute("Frente")
	local frentePlantilla = if typeof(frenteAttr) == "Vector3" then frenteAttr else V3(0, 0, -1)
	frentePlantilla = V3(frentePlantilla.X, 0, frentePlantilla.Z).Unit

	local partes: { BasePart } = {}
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(partes, d)
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy() -- las soldaduras de la importacion apuntaban a la malla del cuerpo sin segmentar
		end
	end

	local function buscar(fn: (string) -> boolean): { BasePart }
		local r = {}
		for _, p in ipairs(partes) do
			if fn(string.lower(p.Name)) then
				table.insert(r, p)
			end
		end
		return r
	end
	local maza = buscar(function(n) return string.find(n, "maza", 1, true) ~= nil end)[1]
	local pelo = buscar(function(n) return string.find(n, "pelo", 1, true) ~= nil end)[1]
	local cabeza = buscar(function(n) return n == "head" end)[1]
	local torso = buscar(function(n) return n == "torso" end)[1] or buscar(function(n) return n == "body" end)[1]
	local piernas = buscar(function(n) return string.find(n, "leg", 1, true) ~= nil end)
	local brazos = buscar(function(n) return n == "left arm" or n == "right arm" end)
	assert(maza and cabeza and torso and #brazos == 2, "[ModeloTrolCaberna] la plantilla no esta segmentada (faltan torso/head/arms/maza)")

	-- Brazo de la maza = el mas cercano a la maza
	local brazoMaza, brazoFijo = brazos[1], brazos[2]
	if (brazos[2].Position - maza.Position).Magnitude < (brazos[1].Position - maza.Position).Magnitude then
		brazoMaza, brazoFijo = brazos[2], brazos[1]
	end

	-- Marco de la plantilla: centro en el suelo bajo el torso, -Z = frente de la cara
	local minY = math.huge
	for _, p in ipairs(partes) do
		minY = math.min(minY, p.Position.Y - p.Size.Y / 2)
	end
	local origen = V3(torso.Position.X, minY, torso.Position.Z)
	local marcoPlantilla = CFrame.lookAt(origen, origen + frentePlantilla)
	-- Transformacion plantilla -> destino (mismo giro relativo)
	local transformar = cfSuelo * marcoPlantilla:Inverse()

	-- Maza al frente: si apunta hacia atras, girarla 180 grados sobre la mano (eje lateral del trol)
	local mazaGirada = false
	do
		local finBrazo = brazoMaza.Position - V3(0, brazoMaza.Size.Y / 2, 0)
		local a, b = extremos(maza)
		local mango = if (a - finBrazo).Magnitude <= (b - finBrazo).Magnitude then a else b
		local punta = if mango == a then b else a
		local dir = punta - mango
		if V3(dir.X, 0, dir.Z):Dot(frentePlantilla) < 0 then
			local lateral = frentePlantilla:Cross(V3(0, 1, 0)).Unit
			maza.CFrame = CF(mango) * CFrame.fromAxisAngle(lateral, math.pi) * CF(-mango) * maza.CFrame
			mazaGirada = true
		end
	end

	-- Piezas de ropa que van con el brazo de la maza (hombrera, brazal): pequenas y dentro de su caja
	local informe: Informe = { piezas = #partes, brazo = 0, cabeza = 0, torso = 0, mazaGirada = mazaGirada }
	local m = Instance.new("Model")
	m.Name = "TrolCaverna" -- nombre del modelo en Workspace; el tipo interno sigue siendo TrolCaberna
	m:SetAttribute("TipoEnemigo", "TrolCaberna")
	m:SetAttribute("GiroFrontal", 0)

	-- 1) Clasificar (en coordenadas de la plantilla, antes de mover nada)
	for _, p in ipairs(partes) do
		local n = string.lower(p.Name)
		if p == torso then
			p.Name = "Torso"
		elseif p == cabeza then
			p.Name = "Head"
		elseif p == brazoMaza then
			p.Name = "Brazo"
			p:SetAttribute("ConMaza", true)
		elseif p == brazoFijo then
			p.Name = "BrazoFijo"
		elseif table.find(piernas, p) then
			p.Name = "Pierna"
		elseif p == maza then
			p.Name = "Maza"
			p:SetAttribute("UnidoA", "Brazo")
			informe.brazo += 1
		elseif p == pelo then
			p.Name = "Pelo"
			p:SetAttribute("UnidoA", "Cabeza")
			informe.cabeza += 1
		else
			local grande = math.max(p.Size.X, p.Size.Y, p.Size.Z)
			if grande < 2.5 and dentroDe(p, brazoMaza, 0.4) then
				p:SetAttribute("UnidoA", "Brazo")
				informe.brazo += 1
			elseif dentroDe(p, cabeza, 0.2) then
				p:SetAttribute("UnidoA", "Cabeza")
				informe.cabeza += 1
			else
				informe.torso += 1
			end
			p.Name = "Ropa_" .. (string.gsub(n, "[^%w]", ""))
		end
	end
	-- 2) Llevar cada pieza a su sitio y aplanar la jerarquia
	for _, p in ipairs(partes) do
		p.Anchored = true
		p.CFrame = transformar * p.CFrame
		p.Parent = m
	end
	copia:Destroy()

	-- HumanoidRootPart: caja de colision del cuerpo, apoyada en el suelo y mirando al frente
	local cfMarco = cfSuelo
	local ancho = 3.6
	local fondo = 2.6
	local alto = (torso.Position - cfSuelo.Position).Y + torso.Size.Y / 2
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = V3(ancho, alto, fondo)
	hrp.CFrame = cfMarco * CF(0, alto / 2, 0)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.CastShadow = false
	hrp.Parent = m
	m.PrimaryPart = hrp

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 2600
	hum.Health = 2600
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	local cimaCabeza = (cabeza.Position.Y + cabeza.Size.Y / 2) - hrp.Position.Y
	barraVida(hrp, "Trol de las Cavernas", 2600, cimaCabeza + 1.6)

	m.Parent = padre
	return m, informe
end

return ModeloTrolCaberna
