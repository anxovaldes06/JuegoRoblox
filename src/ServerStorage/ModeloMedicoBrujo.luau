--!strict
-- ModeloMedicoBrujo (ModuleScript en ServerStorage)
-- Contrato identico a ModeloAlquimista: Model con HumanoidRootPart (PrimaryPart, transparente) a 3 studs
-- del suelo mirando hacia -Z, y Torso con ProximityPrompt "HablarMedicoBrujo".

local ModeloMedicoBrujo = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, cos, sin, PI = math.rad, math.cos, math.sin, math.pi
local MAT = Enum.Material

local OFFSET_NPC = V3(8.3, 0, -19)
local ESCALA_REFERENCIA_CASA = 0.06

-- Caja envolvente en ejes del mundo (la Choza Grande es una unica malla importada).
local function cajaMundo(modelo: Model): (Vector3, Vector3)
	local minV = V3(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			local cf, s = d.CFrame, d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local p = cf:PointToWorldSpace(V3(s.X * sx, s.Y * sy, s.Z * sz))
						minV = minV:Min(p)
						maxV = maxV:Max(p)
					end
				end
			end
		end
	end
	return minV, maxV
end

-- Altura del suelo bajo un punto, ignorando la propia casa.
local function sueloBajo(x: number, z: number, excluir: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	local r = Workspace:Raycast(V3(x, 400, z), V3(0, -800, 0), params)
	return if r then r.Position.Y else 0
end

function ModeloMedicoBrujo.punto(casa: Model): CFrame
	local marcador = casa:FindFirstChild("PuntoMedicoBrujo", true)
	if marcador and marcador:IsA("BasePart") then
		local cf = marcador.CFrame
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { marcador }
		local r = Workspace:Raycast(cf.Position + V3(0, 3, 0), V3(0, -12, 0), params)
		local suelo = if r then r.Position.Y else cf.Position.Y - marcador.Size.Y / 2
		return cf.Rotation + V3(cf.Position.X, suelo, cf.Position.Z)
	end

	-- Choza Grande: no tiene puerta separada. La fachada mira a -Z (la del caldero), asi que el
	-- NPC se planta delante, 3.5 studs a la izquierda de la entrada para no tapar la puerta.
	local minV, maxV = cajaMundo(casa)
	if maxV.X > minV.X and maxV.Z > minV.Z then
		local centro = (minV + maxV) / 2
		local frente = casa:GetPivot().LookVector * V3(1, 0, 1)
		if frente.Magnitude < 0.1 then
			frente = -Vector3.zAxis
		end
		frente = frente.Unit
		local derecha = frente:Cross(Vector3.yAxis)
		local profundidad = 0
		for _, d in ipairs(casa:GetDescendants()) do
			if d:IsA("BasePart") then
				local cf, s = d.CFrame, d.Size / 2
				for _, sx in ipairs({ -1, 1 }) do
					for _, sy in ipairs({ -1, 1 }) do
						for _, sz in ipairs({ -1, 1 }) do
							local p = cf:PointToWorldSpace(V3(s.X * sx, s.Y * sy, s.Z * sz))
							profundidad = math.max(profundidad, (p - centro):Dot(frente))
						end
					end
				end
			end
		end
		local xz = centro + frente * (profundidad + 3.5) - derecha * 3.5
		local pos = V3(xz.X, sueloBajo(xz.X, xz.Z, { casa }), xz.Z)
		return CFrame.lookAt(pos, pos + frente)
	end

	local pivote = casa:GetPivot().Position
	local factor = casa:GetScale() / ESCALA_REFERENCIA_CASA
	local base = pivote + OFFSET_NPC * factor
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { casa }
	local r = Workspace:Raycast(V3(base.X, pivote.Y + 40, base.Z), V3(0, -120, 0), params)
	local pos = V3(base.X, if r then r.Position.Y else pivote.Y, base.Z)
	return CFrame.lookAt(pos, pos - Vector3.zAxis)
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

local DORADO = rgb(220, 170, 60)
local ORO_BRILLO = rgb(242, 194, 58)

local C = {
	piel = rgb(94, 146, 68),
	ojo = rgb(255, 206, 44),
	ceja = 10,
	hueso = rgb(232, 224, 202),
	huesoOscuro = rgb(186, 176, 154),
	tela = rgb(94, 42, 112),
	telaSec = rgb(148, 36, 54),
	cuero = rgb(72, 46, 30),
	madera = rgb(84, 52, 32),
	pintura = rgb(52, 218, 194),
	vudu = rgb(92, 255, 146),
}

type Extra = { [string]: any }

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra and extra.Shape then
		p.Shape = extra.Shape
	end
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then
				(p :: any)[k] = v
			end
		end
	end
	p.Parent = padre
	return p
end

local function cilindroCF(padre: Instance, nombre: string, cf: CFrame, radio: number, alto: number, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local e: Extra = { Shape = Enum.PartType.Cylinder }
	if extra then
		for k, v in pairs(extra) do
			e[k] = v
		end
	end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end

local function segmento(padre: Instance, nombre: string, a: Vector3, b: Vector3, sx: number, sy: number, mat: Enum.Material, color: Color3): BasePart
	local cf = CFrame.lookAt((a + b) / 2, b)
	return parte(padre, nombre, V3(sx, sy, (b - a).Magnitude + 0.04), cf, mat, color)
end

local function etiqueta(hrp: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaMedicoBrujo"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(195, 42)
	bb.StudsOffset = V3(0, 5.1, 0) -- altura extra por la calavera y el penacho de plumas
	bb.MaxDistance = 60
	bb.Parent = hrp
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "MÉDICO BRUJO"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

local function auraVudu(padre: BasePart)
	local a = Instance.new("Attachment")
	a.Name = "AuraVudu"
	a.Parent = padre
	local e = Instance.new("ParticleEmitter")
	e.Name = "EspirituVudu"
	e.Rate = 7
	e.Lifetime = NumberRange.new(0.8, 1.5)
	e.Speed = NumberRange.new(0.6, 1.4)
	e.SpreadAngle = Vector2.new(35, 35)
	e.EmissionDirection = Enum.NormalId.Top
	e.Drag = 1.5
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(92, 255, 146)),
		ColorSequenceKeypoint.new(1, rgb(60, 210, 235)),
	})
	e.LightEmission = 0.8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.04) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = a
end

-- Dibuja una cadena curva de oro con cuentas entre el lado izquierdo y derecho del pecho
local function cadenaPecho(m: Model, tb: CFrame, nombre: string, ancho: number, yArriba: number, yAbajo: number, z: number, grosor: number)
	local pasos = 6
	local puntos: { Vector3 } = {}
	for i = 0, pasos do
		local t = i / pasos
		local x = -ancho + t * (ancho * 2)
		local u = (t - 0.5) * 2
		local y = yAbajo + (yArriba - yAbajo) * (u * u)
		local p = (tb * CF(x, y, z)).Position
		table.insert(puntos, p)
	end
	for i = 1, #puntos - 1 do
		segmento(m, nombre .. "Eslabon", puntos[i], puntos[i + 1], grosor, grosor, MAT.Metal, ORO_BRILLO)
		parte(m, nombre .. "Cuenta", V3(grosor * 1.45, grosor * 1.45, grosor * 1.45), CF(puntos[i]), MAT.Metal, DORADO, { Shape = Enum.PartType.Ball })
	end
end

function ModeloMedicoBrujo.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "NPC_MedicoBrujo"
	local base = cfSuelo * CF(0, 3, 0)
	local c = C

	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- Postura ligeramente encorvada de chaman goblin
	local tb = base * CF(0, -1, 0) * CFrame.Angles(rad(-6), rad(-4), rad(1)) * CF(0, 1, 0)
	local cab = tb * CF(0, 1.78, -0.05)

	-- PIERNAS DESNUDAS DE GOBLIN, SANDALIAS TRIBALES Y TOBILLERAS DE ORO
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.86, 2.0, 0.86), base * CF(s * 0.5, -2.0, 0), MAT.SmoothPlastic, c.piel, { CanCollide = true })
		P("Pie" .. n, V3(0.92, 0.36, 1.2), base * CF(s * 0.5, -2.76, -0.14), MAT.SmoothPlastic, oscurecer(c.piel, 0.94))
		P("Suela" .. n, V3(0.98, 0.12, 1.26), base * CF(s * 0.5, -2.94, -0.14), MAT.Leather, c.cuero)
		P("TiraSandalia" .. n, V3(0.96, 0.1, 0.22), base * CF(s * 0.5, -2.62, -0.35), MAT.Leather, c.cuero)
		P("TobilleraOro" .. n, V3(0.96, 0.2, 0.96), base * CF(s * 0.5, -2.42, 0), MAT.Metal, ORO_BRILLO)
		P("MarcaPierna" .. n, V3(0.42, 0.12, 0.05), base * CF(s * 0.5, -1.7, -0.45), MAT.SmoothPlastic, c.pintura)
	end

	-- TORSO DESNUDO VERDE, PINTURAS TRIBALES Y TAPARRABOS
	local torso = P("Torso", V3(1.96, 2.0, 0.98), tb, MAT.SmoothPlastic, c.piel, { CanCollide = true })
	for _, s in ipairs({ -1, 1 }) do
		-- (2026-12-23) hombro CUADRADO: bloque recto a ras del torso; el brazo nace dentro de el
		P("Hombro", V3(0.88, 0.8, 0.9), tb * CF(s * 1.38, 0.62, 0), MAT.SmoothPlastic, c.piel)
		P("AroHombroOro", V3(0.94, 0.14, 0.96), tb * CF(s * 1.38, 0.28, 0), MAT.Metal, ORO_BRILLO)
		P("PinturaPecho" .. (s < 0 and "I" or "D"), V3(0.5, 0.1, 0.04), tb * CF(s * 0.52, 0.45, -0.51) * CFrame.Angles(0, 0, rad(s * -18)), MAT.SmoothPlastic, c.pintura)
		P("PinturaCostilla" .. (s < 0 and "I" or "D"), V3(0.45, 0.08, 0.04), tb * CF(s * 0.58, 0.05, -0.51) * CFrame.Angles(0, 0, rad(s * 12)), MAT.SmoothPlastic, c.pintura)
	end

	-- TAPARRABOS MORADO Y CINTURON DE HUESO/ORO
	P("CinturonTribal", V3(2.1, 0.34, 1.12), tb * CF(0, -0.84, 0), MAT.Leather, c.cuero)
	P("CinturonOro", V3(2.14, 0.12, 1.15), tb * CF(0, -0.84, 0), MAT.Metal, ORO_BRILLO)
	P("TaparrabosFrente", V3(0.92, 1.28, 0.12), tb * CF(0, -1.55, -0.54) * CFrame.Angles(rad(-5), 0, 0), MAT.Fabric, c.tela)
	P("TaparrabosRibete", V3(0.96, 0.14, 0.14), tb * CF(0, -2.16, -0.6) * CFrame.Angles(rad(-5), 0, 0), MAT.Metal, ORO_BRILLO)
	P("TaparrabosFranja", V3(0.28, 1.15, 0.14), tb * CF(0, -1.52, -0.55) * CFrame.Angles(rad(-5), 0, 0), MAT.Fabric, c.telaSec)
	P("TaparrabosAtras", V3(1.1, 1.2, 0.12), tb * CF(0, -1.5, 0.54) * CFrame.Angles(rad(6), 0, 0), MAT.Fabric, c.tela)
	for _, s in ipairs({ -1, 1 }) do
		P("FaldillaLado" .. (s < 0 and "I" or "D"), V3(0.14, 0.95, 0.96), tb * CF(s * 1.04, -1.36, 0), MAT.Fabric, c.telaSec)
		P("ColmilloCinto" .. (s < 0 and "I" or "D"), V3(0.14, 0.36, 0.14), tb * CF(s * 0.58, -1.12, -0.58) * CFrame.Angles(0, 0, rad(s * -18)), MAT.SmoothPlastic, c.hueso)
	end
	-- Mini calavera en la hebilla
	P("HebillaCalavera", V3(0.34, 0.3, 0.16), tb * CF(0, -0.84, -0.62), MAT.SmoothPlastic, c.hueso)
	for _, s in ipairs({ -1, 1 }) do
		P("HebillaOjo", V3(0.08, 0.08, 0.06), tb * CF(s * 0.08, -0.82, -0.71), MAT.SmoothPlastic, rgb(18, 16, 20))
	end

	-- CADENAS DE ORO Y AMULETO EN EL PECHO
	P("CollarBase", V3(1.12, 0.18, 0.98), tb * CF(0, 0.94, -0.02), MAT.Metal, ORO_BRILLO)
	cadenaPecho(m, tb, "CadenaSup", 0.62, 0.9, 0.34, -0.54, 0.08)
	cadenaPecho(m, tb, "CadenaMed", 0.74, 0.88, -0.02, -0.57, 0.09)
	cadenaPecho(m, tb, "CadenaInf", 0.82, 0.82, -0.38, -0.59, 0.07)
	-- Medallon central de oro con gema turquesa
	cilindroCF(m, "MedallonOro", tb * CF(0, 0.02, -0.61) * CFrame.Angles(rad(90), 0, 0), 0.24, 0.08, MAT.Metal, ORO_BRILLO)
	P("MedallonGema", V3(0.2, 0.2, 0.1), tb * CF(0, 0.02, -0.64) * CFrame.Angles(0, 0, rad(45)), MAT.Neon, c.pintura)

	-- ABANICO DE PLUMAS DE COLORES DETRAS DE LA CABEZA Y ESPALDA
	local coloresPluma = {
		rgb(218, 44, 48),   -- rojo
		rgb(245, 132, 36),  -- naranja
		rgb(250, 212, 52),  -- amarillo
		rgb(46, 206, 178),  -- turquesa
		rgb(138, 66, 214),  -- morado
		rgb(242, 68, 72),   -- carmesi central
		rgb(138, 66, 214),  -- morado
		rgb(46, 206, 178),  -- turquesa
		rgb(250, 212, 52),  -- amarillo
		rgb(245, 132, 36),  -- naranja
		rgb(218, 44, 48),   -- rojo
	}
	local centroPenacho = tb * CF(0, 1.48, 0.66) * CFrame.Angles(rad(14), 0, 0)
	P("SoportePlumas", V3(1.1, 0.72, 0.24), centroPenacho * CF(0, -0.1, 0), MAT.Leather, c.cuero)
	P("AroSoporteOro", V3(0.7, 0.45, 0.28), centroPenacho * CF(0, -0.1, 0), MAT.Metal, DORADO)

	local totalPlumas = #coloresPluma
	for i = 1, totalPlumas do
		local t = (i - 1) / (totalPlumas - 1) -- 0..1
		local ang = rad(-76 + t * 152)
		local largo = 2.05 + (1 - math.abs(t - 0.5) * 2) * 0.75
		local pf = centroPenacho * CFrame.Angles(0, 0, ang) * CF(0, largo * 0.52, (i % 2 == 0) and 0.06 or -0.02)
		local col = coloresPluma[i]
		P("Pluma" .. i, V3(0.36, largo, 0.08), pf, MAT.Fabric, col)
		P("PlumaPunta" .. i, V3(0.24, 0.42, 0.09), pf * CF(0, largo * 0.48, 0), MAT.Fabric, oscurecer(col, 0.72))
		P("PlumaTallo" .. i, V3(0.06, largo * 0.92, 0.1), pf, MAT.SmoothPlastic, c.hueso)
	end

	-- CARA DE GOBLIN (orejas largas puntiagudas, colmillos, ojos brillantes)
	P("Cabeza", V3(1.18, 1.22, 1.18), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.54, 0.4, 0.54), tb * CF(0, 1.1, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "I" or "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.08, -0.59), MAT.SmoothPlastic, rgb(28, 22, 24))
		P("Iris" .. n, V3(0.18, 0.16, 0.06), cab * CF(s * 0.28, 0.08, -0.625), MAT.Neon, c.ojo)
		P("Pupila" .. n, V3(0.06, 0.12, 0.06), cab * CF(s * 0.28, 0.08, -0.655), MAT.SmoothPlastic, rgb(12, 8, 8))
		P("Parpado" .. n, V3(0.34, 0.07, 0.08), cab * CF(s * 0.28, 0.2, -0.59), MAT.SmoothPlastic, oscurecer(c.piel, 0.8))
		P("Ceja" .. n, V3(0.4, 0.11, 0.09), cab * CF(s * 0.28, 0.32, -0.6) * CFrame.Angles(0, 0, rad(s * -c.ceja)), MAT.SmoothPlastic, oscurecer(c.piel, 0.65))
		-- Orejas largas de goblin hacia afuera con aro de oro
		local oreja = cab * CF(s * 0.82, 0.06, 0.04) * CFrame.Angles(0, rad(s * -14), rad(s * 18))
		P("Oreja" .. n, V3(0.68, 0.26, 0.16), oreja, MAT.SmoothPlastic, oscurecer(c.piel, 0.95))
		P("OrejaPunta" .. n, V3(0.32, 0.15, 0.12), oreja * CF(s * 0.42, 0.04, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.88))
		cilindroCF(m, "PendienteOro" .. n, oreja * CF(s * 0.12, -0.18, 0) * CFrame.Angles(rad(90), 0, 0), 0.11, 0.05, MAT.Metal, ORO_BRILLO)
		-- Pintura facial en mejillas
		P("PinturaMejilla" .. n, V3(0.28, 0.08, 0.04), cab * CF(s * 0.4, -0.15, -0.6), MAT.SmoothPlastic, c.pintura)
		P("Colmillo" .. n, V3(0.08, 0.15, 0.08), cab * CF(s * 0.16, -0.32, -0.66), MAT.SmoothPlastic, c.hueso)
	end
	P("Nariz", V3(0.24, 0.34, 0.34), cab * CF(0, -0.08, -0.69) * CFrame.Angles(rad(-12), 0, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	P("NarizPunta", V3(0.2, 0.16, 0.2), cab * CF(0, -0.2, -0.82), MAT.SmoothPlastic, oscurecer(c.piel, 0.85))
	P("Boca", V3(0.46, 0.09, 0.05), cab * CF(0, -0.36, -0.63), MAT.SmoothPlastic, rgb(48, 22, 24))
	P("Labio", V3(0.38, 0.05, 0.04), cab * CF(0, -0.42, -0.63), MAT.SmoothPlastic, oscurecer(c.piel, 0.82))

	-- CALAVERA CEREMONIAL EN LA CABEZA (estilo casco/mascara chamanica)
	local cal = cab * CF(0, 0.56, -0.08) * CFrame.Angles(rad(-8), 0, 0)
	P("CalaveraCraneo", V3(1.26, 0.52, 1.3), cal * CF(0, 0.32, 0.06), MAT.SmoothPlastic, c.hueso)
	P("CalaveraCima", V3(0.94, 0.18, 0.98), cal * CF(0, 0.66, 0.06), MAT.SmoothPlastic, c.hueso)
	P("CalaveraFrente", V3(1.16, 0.46, 0.54), cal * CF(0, 0.12, -0.44), MAT.SmoothPlastic, c.hueso)
	P("CalaveraPomuloI", V3(0.36, 0.26, 0.34), cal * CF(-0.44, -0.12, -0.52), MAT.SmoothPlastic, c.huesoOscuro)
	P("CalaveraPomuloD", V3(0.36, 0.26, 0.34), cal * CF(0.44, -0.12, -0.52), MAT.SmoothPlastic, c.huesoOscuro)
	P("CalaveraHocico", V3(0.68, 0.26, 0.38), cal * CF(0, -0.14, -0.62), MAT.SmoothPlastic, c.hueso)
	for _, s in ipairs({ -1, 1 }) do
		P("CalaveraCuenca" .. (s < 0 and "I" or "D"), V3(0.3, 0.26, 0.12), cal * CF(s * 0.28, 0.08, -0.68), MAT.SmoothPlastic, rgb(20, 18, 22))
		P("CalaveraBrillo" .. (s < 0 and "I" or "D"), V3(0.1, 0.1, 0.06), cal * CF(s * 0.28, 0.08, -0.73), MAT.Neon, c.vudu)
		-- Cuernos/huesos laterales en la calavera
		local cuerno = cal * CF(s * 0.68, 0.45, -0.05) * CFrame.Angles(rad(10), 0, rad(s * -38))
		cilindroCF(m, "CalaveraCuerno" .. (s < 0 and "I" or "D"), cuerno, 0.11, 0.55, MAT.SmoothPlastic, c.huesoOscuro)
		cilindroCF(m, "CalaveraCuernoAro" .. (s < 0 and "I" or "D"), cuerno * CF(0, -0.14, 0), 0.13, 0.08, MAT.Metal, ORO_BRILLO)
	end
	P("CalaveraFosaNasal", V3(0.14, 0.16, 0.1), cal * CF(0, -0.04, -0.78), MAT.SmoothPlastic, rgb(22, 18, 22))
	for i = -2, 2 do
		P("CalaveraDiente", V3(0.1, 0.14, 0.08), cal * CF(i * 0.13, -0.28, -0.76), MAT.SmoothPlastic, c.hueso)
	end
	-- Diadema de oro alrededor de la calavera
	P("DiademaOro", V3(1.34, 0.1, 1.38), cal * CF(0, 0.42, 0.06), MAT.Metal, ORO_BRILLO)

	-- BRAZOS DESNUDOS CON BRAZALETES Y MUNECAS DE ORO
	local function brazo(lado: number, p1: number, r1: number, p2: number): CFrame
		local n = lado < 0 and "Izq" or "Der"
		local sh = tb * CF(lado * 1.38, 0.8, 0) * CFrame.Angles(p1, 0, r1)
		P("BrazoSup" .. n, V3(0.8, 0.97, 0.8), sh * CF(0, -0.705, 0), MAT.SmoothPlastic, c.piel)
		P("BrazaleteSup" .. n, V3(0.88, 0.22, 0.88), sh * CF(0, -0.55, 0), MAT.Metal, ORO_BRILLO)
		local codo = sh * CF(0, -1.18, 0)
		P("Codo" .. n, V3(0.74, 0.72, 0.74), codo * CFrame.Angles(p2 / 2, 0, 0), MAT.SmoothPlastic, c.piel)
		local el = codo * CFrame.Angles(p2, 0, 0)
		P("Antebrazo" .. n, V3(0.7, 1.12, 0.7), el * CF(0, -0.54, 0), MAT.SmoothPlastic, c.piel)
		P("MunequeraOro" .. n, V3(0.78, 0.26, 0.78), el * CF(0, -0.96, 0), MAT.Metal, ORO_BRILLO)
		P("Mano" .. n, V3(0.58, 0.56, 0.46), el * CF(0, -1.32, 0), MAT.SmoothPlastic, c.piel)
		P("Dedos" .. n, V3(0.54, 0.26, 0.42), el * CF(0, -1.64, -0.02), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
		P("Pulgar" .. n, V3(0.15, 0.32, 0.18), el * CF(-lado * 0.28, -1.36, -0.1), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
		return el * CF(0, -1.42, 0)
	end

	-- Mano derecha sosteniendo el cetro; mano izquierda sosteniendo una pocima/totem brillante
	local manoD = brazo(1, rad(24), rad(6), rad(52))
	local manoI = brazo(-1, rad(18), rad(-7), rad(42))

	-- CETRO CEREMONIAL (madera, anillos de oro, calavera, plumas y orbe vudu)
	local cfCetro = CF(manoD.Position) * (base - base.Position) * CFrame.Angles(rad(-12), 0, rad(5))
	cilindroCF(m, "CetroPalo", cfCetro * CF(0, 0.55, -0.22), 0.11, 4.7, MAT.Wood, c.madera)
	for _, y in ipairs({ -1.35, -0.1, 1.25, 2.35 }) do
		cilindroCF(m, "CetroAroOro", cfCetro * CF(0, y, -0.22), 0.15, 0.14, MAT.Metal, ORO_BRILLO)
	end
	-- Calavera en lo alto del cetro
	local cabezaCetro = cfCetro * CF(0, 2.75, -0.22)
	P("CetroCalavera", V3(0.56, 0.48, 0.6), cabezaCetro * CF(0, 0.04, 0), MAT.SmoothPlastic, c.hueso)
	P("CetroMandibula", V3(0.38, 0.2, 0.36), cabezaCetro * CF(0, -0.24, -0.18), MAT.SmoothPlastic, c.huesoOscuro)
	for _, s in ipairs({ -1, 1 }) do
		P("CetroOjo", V3(0.14, 0.14, 0.08), cabezaCetro * CF(s * 0.14, 0.04, -0.32), MAT.Neon, c.vudu)
		-- Plumas laterales del cetro
		P("CetroPluma" .. (s < 0 and "I" or "D"), V3(0.18, 0.85, 0.06), cabezaCetro * CF(s * 0.42, -0.22, 0.06) * CFrame.Angles(0, 0, rad(s * -24)), MAT.Fabric, s < 0 and rgb(245, 132, 36) or rgb(46, 206, 178))
	end
	-- Orbe vudu flotante sobre el cetro
	local orbe = P("CetroOrbe", V3(0.42, 0.42, 0.42), cabezaCetro * CF(0, 0.62, 0), MAT.Neon, c.vudu, { Shape = Enum.PartType.Ball, Transparency = 0.1 })
	local luz = Instance.new("PointLight")
	luz.Color = c.vudu
	luz.Brightness = 1.2
	luz.Range = 9
	luz.Shadows = false
	luz.Parent = orbe
	auraVudu(orbe)

	-- FRASCO TOTEMICO VUDU EN LA MANO IZQUIERDA
	local cfTotem = CF(manoI.Position) * (base - base.Position)
	P("TotemCuerpo", V3(0.46, 0.56, 0.46), cfTotem * CF(0, 0.28, -0.2), MAT.Wood, c.cuero, { Shape = Enum.PartType.Ball })
	cilindroCF(m, "TotemAroOro", cfTotem * CF(0, 0.28, -0.2), 0.25, 0.08, MAT.Metal, ORO_BRILLO)
	P("TotemGema", V3(0.18, 0.18, 0.18), cfTotem * CF(0, 0.58, -0.2), MAT.Neon, rgb(180, 90, 255), { Shape = Enum.PartType.Ball })

	etiqueta(hrp)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HablarMedicoBrujo"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Hablar"
	pr.ObjectText = "Médico Brujo"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = torso

	return m
end

return ModeloMedicoBrujo