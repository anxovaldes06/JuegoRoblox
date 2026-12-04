--!strict
--[[
ZonaCarbon (ModuleScript): construye la ZONA DE CARBON al sur del mapa (Workspace.MapaMedieval.ZonaCarbon),
con la misma estructura que la Zona de Golems y Cuarzo:

  ZonaCarbon/
    Formaciones/  VetaCarbon_N  (Model, TipoRecurso = "Carbon"): roca basaltica con vetas de carbon y
                  brasas. Se pican con el Pico (Mineria): +1 Carbon por golpe, se agotan y se regeneran.
    Decoracion/   Bocamina con railes y vagoneta, pozo de brasas central, columnas de basalto, fumarolas,
                  arboles calcinados, escombros y trozos de carbon. Lo grande colisiona; lo menudo no.
    Enemigos/     GolemCarbon (x3) junto a los 3 primeros nidos. Rig compatible con IAEnemigos.planGolem
                  (Torso, Head, Pierna, Pie, Brazo; Puno y piezas de brazo con UnidoA = "Brazo").
    Camino/       (opcional) camino de tierra desde el final de la Calle Sur.

Enemigo original de la zona: un coloso de roca negra y carbon con un nucleo de brasas en el pecho, grietas
incandescentes, carbon humeante a la espalda y punos de basalto. Ataca con un pisoton igneo en area y una
embestida rodante (IAEnemigos + ConfigEnemigos.GolemCarbon).

Uso:
  * Suelto (Command Bar, modo Edit):  loadstring(game.ServerStorage.HerramientasMapa.CrearZonaCarbon.Source)()
  * Dentro del constructor completo: MapaParte2 lo llama en la seccion "ZonaCarbon".
Es idempotente: si ya existe MapaMedieval.ZonaCarbon la sustituye. Todo queda anclado.
]]

local Workspace = game:GetService("Workspace")

local ZonaCarbon = {}

ZonaCarbon.CENTRO = Vector3.new(-100, 0, 520)
ZonaCarbon.RADIO = 52
-- Camino de tierra: del final de la Calle Sur (-160, 220) a la entrada norte de la zona
ZonaCarbon.CAMINO = {
	Vector3.new(-160, 0, 220),
	Vector3.new(-130, 0, 400),
	Vector3.new(-108, 0, 466),
}

export type Opciones = {
	camino: boolean?, -- construir el camino de tierra (el constructor completo ya lo hace)
	limpiarVegetacion: boolean?, -- quitar flores, rocas y arboles de MapaMedieval.Vegetacion dentro de la zona
	pintarSuelo: boolean?, -- suelo de Terrain de basalto/pizarra
}

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local PI, rad, cos, sin = math.pi, math.rad, math.cos, math.sin
local MAT = Enum.Material

local COL = {
	Basalto = Color3.fromRGB(58, 56, 60),
	BasaltoOscuro = Color3.fromRGB(42, 40, 44),
	Carbon = Color3.fromRGB(24, 22, 24),
	CarbonBrillo = Color3.fromRGB(46, 44, 50),
	Brasa = Color3.fromRGB(255, 110, 30),
	BrasaClara = Color3.fromRGB(255, 176, 70),
	Ceniza = Color3.fromRGB(96, 92, 90),
	MaderaQuemada = Color3.fromRGB(46, 36, 30),
	Madera = Color3.fromRGB(92, 64, 40),
	Hierro = Color3.fromRGB(70, 70, 76),
	Tierra = Color3.fromRGB(110, 92, 70),
}

local rng = Random.new(5150)
local function rnd(a: number, b: number): number
	return rng:NextNumber(a, b)
end
local function rndI(a: number, b: number): number
	return rng:NextInteger(a, b)
end
local function varia(c: Color3, d: number): Color3
	local function k(v: number): number
		return math.clamp(math.floor(v * 255 + rnd(-d, d)), 0, 255)
	end
	return Color3.fromRGB(k(c.R), k(c.G), k(c.B))
end

type Extra = {
	forma: Enum.PartType?,
	colision: boolean?,
	transparencia: number?,
	reflejo: number?,
	mineral: boolean?,
	unidoA: string?,
}

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local e: Extra = extra or {}
	if e.forma then
		p.Shape = e.forma
	end
	local colision = e.colision ~= false
	p.CanCollide = colision
	p.CanTouch = colision
	p.CastShadow = colision
	p.Transparency = e.transparencia or 0
	p.Reflectance = e.reflejo or 0
	if e.mineral then
		p:SetAttribute("Mineral", true)
	end
	if e.unidoA then
		p:SetAttribute("UnidoA", e.unidoA)
	end
	p.Parent = padre
	return p
end

local function carpeta(padre: Instance, nombre: string): Folder
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

local function luz(padre: BasePart, color: Color3, brillo: number, rango: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = padre
	return l
end

-- Emisores reutilizables
local function emisorHumo(padre: Instance, ritmo: number, tam: number, oscuro: boolean): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Humo"
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(3, 5)
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Acceleration = V3(0.4, 1.2, 0)
	e.Drag = 0.6
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-25, 25)
	e.LightInfluence = 0.8
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = if oscuro
		then ColorSequence.new(Color3.fromRGB(60, 56, 56), Color3.fromRGB(120, 116, 114))
		else ColorSequence.new(Color3.fromRGB(150, 146, 140), Color3.fromRGB(200, 198, 196))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam * 0.5), NumberSequenceKeypoint.new(1, tam * 2.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.6, 0.75), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = padre
	return e
end

local function emisorBrasas(padre: Instance, ritmo: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Brasas"
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(1, 2)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(30, 30)
	e.Acceleration = V3(0, 3, 0)
	e.LightEmission = 1
	e.Color = ColorSequence.new(COL.BrasaClara, COL.Brasa)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0, 1)
	e.Parent = padre
	return e
end

local function emisorFuego(padre: Instance, tam: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Llamas"
	e.Rate = 22
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(2, 4)
	e.SpreadAngle = Vector2.new(15, 15)
	e.Acceleration = V3(0, 4, 0)
	e.LightEmission = 1
	e.Texture = "rbxasset://textures/particles/fire_main.dds"
	e.Color = ColorSequence.new(COL.BrasaClara, COL.Brasa)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam), NumberSequenceKeypoint.new(1, tam * 0.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = padre
	return e
end

-- Altura del Terrain en (x, z) (0 si no hay suelo)
local parametrosSuelo = RaycastParams.new()
parametrosSuelo.FilterType = Enum.RaycastFilterType.Include
parametrosSuelo.FilterDescendantsInstances = { Workspace.Terrain }
local function sueloEn(x: number, z: number): number
	local r = Workspace:Raycast(V3(x, 250, z), V3(0, -500, 0), parametrosSuelo)
	return if r then r.Position.Y else 0
end

-- Ocupacion local (para no superponer formaciones, decoracion y enemigos)
local ocupados: { { number } } = {}
local function libre(x: number, z: number, r: number): boolean
	for _, o in ipairs(ocupados) do
		local dx, dz = x - o[1], z - o[2]
		local m = o[3] + r
		if dx * dx + dz * dz < m * m then
			return false
		end
	end
	return true
end
local function ocupar(x: number, z: number, r: number)
	table.insert(ocupados, { x, z, r })
end

--------------------------------------------------------------------------------
-- Suelo y limpieza
--------------------------------------------------------------------------------

local Y_RELLENO = -4 -- igual que el constructor: bloques en y -6..-2, la superficie sigue en y = 0

local function pintarCirculo(cx: number, cz: number, radio: number, material: Enum.Material)
	local T = Workspace.Terrain
	for k = 0, 3 do
		T:FillBlock(CF(cx, Y_RELLENO, cz) * ANG(0, k * PI / 8, 0), V3(radio * 2, 4, radio * 2), material)
	end
end

local function pintarSuelo()
	local C, R = ZonaCarbon.CENTRO, ZonaCarbon.RADIO
	-- Anillos: pizarra en el borde, basalto en el interior y lava agrietada alrededor del pozo de brasas
	pintarCirculo(C.X, C.Z, R + 6, MAT.Slate)
	pintarCirculo(C.X, C.Z, R - 4, MAT.Basalt)
	pintarCirculo(C.X, C.Z, 9, MAT.CrackedLava)
	-- Manchas de pizarra dentro del basalto para que no quede uniforme
	for _ = 1, 10 do
		local a, d = rnd(0, 2 * PI), rnd(10, R - 12)
		pintarCirculo(C.X + cos(a) * d, C.Z + sin(a) * d, rnd(4, 8), MAT.Slate)
	end
	-- Pequenos desniveles (la superficie a +0.4 deja hierba en el voxel [0, 4) que los bloques de y -6..-2
	-- no tocan): se cambia SOLO el material de la hierba en celdas de 8 x 8 dentro del circulo, sin tocar
	-- la forma del terreno.
	local T = Workspace.Terrain
	local radio = R + 6
	for x = C.X - radio, C.X + radio, 8 do
		for z = C.Z - radio, C.Z + radio, 8 do
			local dx, dz = x - C.X, z - C.Z
			if dx * dx + dz * dz <= radio * radio then
				local region = Region3.new(V3(x - 4, -8, z - 4), V3(x + 4, 24, z + 4)):ExpandToGrid(4)
				local interior = dx * dx + dz * dz <= (R - 4) * (R - 4)
				T:ReplaceMaterial(region, 4, MAT.Grass, if interior then MAT.Basalt else MAT.Slate)
				T:ReplaceMaterial(region, 4, MAT.LeafyGrass, if interior then MAT.Basalt else MAT.Slate)
			end
		end
	end
end

local function pintarCamino()
	local P = ZonaCarbon.CAMINO
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		local dir = b - a
		local mid = (a + b) / 2
		local cf = CFrame.lookAt(V3(mid.X, Y_RELLENO, mid.Z), V3(mid.X, Y_RELLENO, mid.Z) + dir)
		Workspace.Terrain:FillBlock(cf, V3(10, 4, dir.Magnitude + 2), MAT.Ground)
		-- La hierba decorativa no debe asomar por las losas del camino (desniveles de pocos decimales)
		local pasos = math.ceil(dir.Magnitude / 6)
		for k = 0, pasos do
			local p = a + dir * (k / pasos)
			local region = Region3.new(V3(p.X - 6, -8, p.Z - 6), V3(p.X + 6, 24, p.Z + 6)):ExpandToGrid(4)
			Workspace.Terrain:ReplaceMaterial(region, 4, MAT.Grass, MAT.Ground)
			Workspace.Terrain:ReplaceMaterial(region, 4, MAT.LeafyGrass, MAT.Ground)
		end
	end
end

local function construirCamino(raiz: Instance)
	local f = carpeta(raiz, "Camino")
	local P = ZonaCarbon.CAMINO
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		local dir = b - a
		local largo = dir.Magnitude
		dir = dir.Unit
		local mid = (a + b) / 2
		local base = V3(mid.X, -0.07, mid.Z)
		local cf = CFrame.lookAt(base, base + dir)
		parte(f, "BaseCaminoTierra", V3(8, 0.3, largo + 1), cf, MAT.Ground, Color3.fromRGB(132, 108, 78))
		for _, s in ipairs({ -1, 1 }) do
			parte(f, "Rodada", V3(0.9, 0.3, largo + 1), cf * CF(s * 8 * 0.22, 0.03, 0), MAT.Ground, Color3.fromRGB(104, 84, 60))
		end
		-- Cerca del final el camino se oscurece con polvo de carbon
		local t = rnd(2, 5)
		local lado = V3(-dir.Z, 0, dir.X)
		while t < largo do
			local p = a + dir * t + lado * rnd(-3.4, 3.4)
			local s = rnd(0.35, 0.8)
			local negro = i == #P - 1 and rng:NextNumber() < 0.7
			parte(f, if negro then "CarbonCamino" else "PiedraCamino", V3(s, s * 0.45, s * rnd(0.8, 1.2)),
				CF(p.X, 0.12, p.Z) * ANG(0, rnd(0, PI), 0), MAT.Slate, if negro then varia(COL.Carbon, 6) else varia(COL.Ceniza, 12),
				{ colision = false })
			t += rnd(3, 6)
		end
	end
	-- Poste indicador con farol de brasas en la entrada
	local fin = P[#P]
	local dirFin = (P[#P] - P[#P - 1]).Unit
	local lado = V3(-dirFin.Z, 0, dirFin.X)
	local pos = fin + lado * 6
	local y = sueloEn(pos.X, pos.Z)
	parte(f, "PosteCartel", V3(0.5, 6, 0.5), CF(pos.X, y + 3, pos.Z), MAT.Wood, COL.MaderaQuemada)
	local cartel = parte(f, "CartelZonaCarbon", V3(4, 1.4, 0.25), CFrame.lookAt(V3(pos.X, y + 4.6, pos.Z), V3(pos.X, y + 4.6, pos.Z) - dirFin), MAT.WoodPlanks, COL.Madera)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(400, 140)
	sg.LightInfluence = 0.4
	sg.Parent = cartel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "MINAS DE CARBÓN\n¡Cuidado con los gólems!"
	t.TextScaled = true
	t.TextWrapped = true
	t.Font = Enum.Font.Antique
	t.TextColor3 = Color3.fromRGB(255, 196, 120)
	t.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	t.TextStrokeTransparency = 0.5
	t.Parent = sg
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0, 10)
	margen.PaddingRight = UDim.new(0, 10)
	margen.PaddingTop = UDim.new(0, 8)
	margen.PaddingBottom = UDim.new(0, 8)
	margen.Parent = t
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 100
	tope.Parent = t
	local farol = parte(f, "FarolBrasa", V3(0.7, 0.9, 0.7), CF(pos.X, y + 6.3, pos.Z), MAT.Neon, COL.Brasa, { colision = false, transparencia = 0.15 })
	luz(farol, COL.Brasa, 1.4, 16)
end

-- Quita flores, matas, rocas y arboles sueltos de la Vegetacion que caigan dentro de la zona o del camino
local function limpiarVegetacion(mapa: Instance)
	local veg = mapa:FindFirstChild("Vegetacion")
	if not veg then
		return 0
	end
	local C, R = ZonaCarbon.CENTRO, ZonaCarbon.RADIO + 8
	local P = ZonaCarbon.CAMINO
	local function dentro(p: Vector3): boolean
		local dx, dz = p.X - C.X, p.Z - C.Z
		if dx * dx + dz * dz < R * R then
			return true
		end
		for i = 1, #P - 1 do
			local a, b = P[i], P[i + 1]
			local ab = V3(b.X - a.X, 0, b.Z - a.Z)
			local ap = V3(p.X - a.X, 0, p.Z - a.Z)
			local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
			if (ap - ab * t).Magnitude < 7 then
				return true
			end
		end
		return false
	end
	local quitadas = 0
	-- Modelos enteros (arboles, arbustos, parches de flores) y piezas sueltas (rocas, briznas).
	-- Ojo: Workspace tambien es un Model, asi que "suelta" = sin Model ancestro DENTRO de Vegetacion.
	local function sueltaEnVegetacion(p: Instance): boolean
		local m = p:FindFirstAncestorWhichIsA("Model")
		return m == nil or not m:IsDescendantOf(veg)
	end
	for _, d in ipairs(veg:GetDescendants()) do
		if d.Parent and (d:IsA("Model") or (d:IsA("BasePart") and sueltaEnVegetacion(d))) then
			local pos = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
			if dentro(pos) then
				d:Destroy()
				quitadas += 1
			end
		end
	end
	return quitadas
end

--------------------------------------------------------------------------------
-- Formaciones de carbon (vetas picables)
--------------------------------------------------------------------------------

local function trozoCarbon(padre: Instance, nombre: string, centro: CFrame, s: number, mineral: boolean)
	parte(padre, nombre, V3(rnd(0.7, 1.3), rnd(0.5, 0.9), rnd(0.7, 1.2)) * s, centro * ANG(rnd(-0.6, 0.6), rnd(0, PI), rnd(-0.6, 0.6)),
		MAT.Slate, varia(COL.Carbon, 5), { reflejo = 0.04, mineral = mineral })
end

local function formacionCarbon(padre: Instance, nombre: string, x: number, z: number, s: number): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m:SetAttribute("TipoRecurso", "Carbon")
	m.Parent = padre
	local y = sueloEn(x, z)
	local base = CF(x, y, z) * ANG(0, rnd(0, 2 * PI), 0)

	-- Roca madre de basalto y dos laterales
	local roca = parte(m, "RocaBase", V3(5.4, 3.8, 4.8) * s, base * CF(0, 1.5 * s, 0) * ANG(rad(4), 0, rad(-5)), MAT.Basalt, varia(COL.Basalto, 8))
	parte(m, "RocaLado1", V3(3.2, 2.4, 3.0) * s, base * CF(2.5 * s, 0.9 * s, 1.0 * s) * ANG(0, rad(28), rad(8)), MAT.Slate, varia(COL.BasaltoOscuro, 8))
	parte(m, "RocaLado2", V3(2.8, 2.0, 2.7) * s, base * CF(-2.3 * s, 0.75 * s, -0.9 * s) * ANG(rad(-6), rad(-22), 0), MAT.Basalt, varia(COL.Basalto, 8))
	m.PrimaryPart = roca

	-- Vetas de carbon que asoman de la roca (las piezas que se "vacian" al agotarla)
	for k = 1, 5 do
		local ang = (k / 5) * 2 * PI + rnd(-0.3, 0.3)
		local cf = roca.CFrame * CF(cos(ang) * 2.4 * s, rnd(-0.4, 1.4) * s, sin(ang) * 2.1 * s) * ANG(0, -ang, rad(rnd(-30, 30)))
		parte(m, "CarbonVeta", V3(rnd(1.4, 2.2), rnd(0.5, 0.8), 0.6) * s, cf, MAT.Slate, varia(COL.Carbon, 4), { reflejo = 0.05, mineral = true })
	end
	-- Corona de carbon encima
	for _ = 1, rndI(3, 5) do
		trozoCarbon(m, "CarbonVeta", roca.CFrame * CF(rnd(-1.6, 1.6) * s, 2.0 * s, rnd(-1.4, 1.4) * s), s * 1.3, true)
	end
	-- Grietas de brasas
	local primera: BasePart? = nil
	for k = 1, 3 do
		local lado = if k % 2 == 0 then 1 else -1
		local cfV = roca.CFrame * CF(rnd(-1.6, 1.6) * s, rnd(-0.8, 0.8) * s, (2.4 * s + 0.02) * lado) * ANG(0, 0, rad(rnd(-60, 60)))
		local b = parte(m, "BrasaVeta", V3(rnd(2.0, 3.2) * s, 0.16 * s, 0.1), cfV, MAT.Neon, COL.Brasa, { colision = false, transparencia = 0.1, mineral = true })
		primera = primera or b
	end
	if primera then
		luz(primera, COL.Brasa, 0.9, 12)
	end
	-- Carbon suelto al pie (sin colision)
	for _ = 1, 5 do
		local a, d = rnd(0, 2 * PI), rnd(2.8, 3.6) * s
		local p = V3(x + cos(a) * d, 0, z + sin(a) * d)
		parte(m, "CarbonTrozo", V3(rnd(0.5, 0.9), rnd(0.35, 0.6), rnd(0.5, 0.8)) * s,
			CF(p.X, sueloEn(p.X, p.Z) + 0.2 * s, p.Z) * ANG(rnd(-0.5, 0.5), rnd(0, PI), rnd(-0.5, 0.5)),
			MAT.Slate, varia(COL.Carbon, 5), { colision = false, mineral = true })
	end
	ocupar(x, z, 4.6 * s)
	return m
end

--------------------------------------------------------------------------------
-- Decoracion
--------------------------------------------------------------------------------

local function columnasBasalto(padre: Instance, x: number, z: number, s: number)
	local y = sueloEn(x, z)
	for k = 1, rndI(4, 7) do
		local a, d = rnd(0, 2 * PI), rnd(0, 2.2) * s
		local alto = rnd(3, 9) * s
		local r = rnd(0.8, 1.3) * s
		-- columnas prismaticas (cilindro de pie) con la cara superior algo inclinada
		parte(padre, "ColumnaBasalto", V3(alto, r * 2, r * 2), CF(x + cos(a) * d, y + alto / 2 - 0.3, z + sin(a) * d) * ANG(rnd(-0.06, 0.06), rnd(0, PI), PI / 2 + rnd(-0.06, 0.06)),
			MAT.Basalt, varia(COL.BasaltoOscuro, 8), { forma = Enum.PartType.Cylinder })
		if k == 1 then
			parte(padre, "CarbonColumna", V3(1.2, 0.6, 1.0) * s, CF(x + cos(a) * d, y + alto - 0.1, z + sin(a) * d), MAT.Slate, COL.Carbon, { colision = false })
		end
	end
	ocupar(x, z, 3.5 * s)
end

local function fumarola(padre: Instance, x: number, z: number)
	local y = sueloEn(x, z)
	for k = 1, 6 do
		local a = k / 6 * 2 * PI
		parte(padre, "PiedraFumarola", V3(1.2, 0.8, 1.0), CF(x + cos(a) * 1.4, y + 0.3, z + sin(a) * 1.4) * ANG(rnd(-0.3, 0.3), a, rnd(-0.3, 0.3)),
			MAT.Basalt, varia(COL.BasaltoOscuro, 10), { colision = false })
	end
	local boca = parte(padre, "BocaFumarola", V3(0.2, 1.8, 1.8), CF(x, y + 0.05, z) * ANG(0, 0, PI / 2), MAT.Neon, COL.Brasa,
		{ forma = Enum.PartType.Cylinder, colision = false, transparencia = 0.2 })
	local at = Instance.new("Attachment")
	at.CFrame = ANG(0, 0, -PI / 2) -- +Y del adjunto hacia arriba del mundo
	at.Parent = boca
	emisorHumo(at, 5, 1.4, false)
	emisorBrasas(at, 4)
	luz(boca, COL.Brasa, 0.8, 10)
	ocupar(x, z, 2.5)
end

local function arbolCalcinado(padre: Instance, x: number, z: number, s: number)
	local m = Instance.new("Model")
	m.Name = "ArbolCalcinado"
	m.Parent = padre
	local y = sueloEn(x, z)
	local alto = rnd(6, 10) * s
	local inclin = ANG(rnd(-0.12, 0.12), rnd(0, PI), rnd(-0.12, 0.12))
	local tronco = parte(m, "Tronco", V3(alto, 1.0 * s, 1.0 * s), CF(x, y, z) * inclin * CF(0, alto / 2, 0) * ANG(0, 0, PI / 2), MAT.Wood, COL.MaderaQuemada,
		{ forma = Enum.PartType.Cylinder })
	m.PrimaryPart = tronco
	for _ = 1, rndI(2, 4) do
		local h = rnd(0.45, 0.9) * alto
		local largo = rnd(1.8, 3.4) * s
		local base = CF(x, y, z) * inclin * CF(0, h, 0) * ANG(0, rnd(0, 2 * PI), rad(rnd(35, 65)))
		parte(m, "Rama", V3(0.35, largo, 0.35) * V3(s, 1, s), base * CF(0, largo / 2, 0), MAT.Wood, COL.MaderaQuemada, { colision = false })
	end
	-- Brasas en las grietas del tronco
	parte(m, "BrasaTronco", V3(0.12, alto * 0.35, 0.1), tronco.CFrame * CF(0, 0, -0.5 * s) * ANG(0, 0, PI / 2), MAT.Neon, COL.Brasa, { colision = false, transparencia = 0.25 })
	ocupar(x, z, 1.6 * s)
end

local function bocamina(padre: Instance, x: number, z: number, mirarA: Vector3)
	local y = sueloEn(x, z)
	local base = CFrame.lookAt(V3(x, y, z), V3(mirarA.X, y, mirarA.Z))
	local m = Instance.new("Model")
	m.Name = "Bocamina"
	m.Parent = padre
	local function P(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
		return parte(m, nombre, tam, base * cf, mat, color, extra)
	end
	-- Ladera de basalto con la boca de la mina (la pared queda detras, +Z local)
	P("LaderaMina", V3(22, 13, 9), CF(0, 5.5, 6) * ANG(rad(-8), 0, 0), MAT.Basalt, COL.Basalto)
	P("LaderaMina", V3(12, 9, 8), CF(-11, 3.8, 4) * ANG(0, rad(20), rad(6)), MAT.Slate, COL.BasaltoOscuro)
	P("LaderaMina", V3(12, 10, 8), CF(11, 4, 4.5) * ANG(0, rad(-18), rad(-5)), MAT.Basalt, varia(COL.Basalto, 8))
	-- Hueco oscuro de la galeria
	P("GaleriaOscura", V3(6.4, 7.2, 0.4), CF(0, 3.6, 1.35), MAT.SmoothPlastic, Color3.fromRGB(8, 7, 8), { colision = false })
	-- Entibado de madera
	for _, sx in ipairs({ -3.6, 3.6 }) do
		P("PosteEntibado", V3(0.9, 8, 0.9), CF(sx, 4, 1), MAT.Wood, COL.Madera)
	end
	P("DintelEntibado", V3(9, 1, 1.1), CF(0, 8.4, 1), MAT.Wood, COL.Madera)
	P("Tornapuntas", V3(0.5, 3, 0.5), CF(-2.6, 7.2, 1) * ANG(0, 0, rad(45)), MAT.Wood, COL.MaderaQuemada, { colision = false })
	P("Tornapuntas", V3(0.5, 3, 0.5), CF(2.6, 7.2, 1) * ANG(0, 0, rad(-45)), MAT.Wood, COL.MaderaQuemada, { colision = false })
	-- Farol de brasas colgado del dintel
	local farol = P("FarolMina", V3(0.8, 1.1, 0.8), CF(0, 7.2, 0.2), MAT.Neon, COL.BrasaClara, { colision = false, transparencia = 0.1 })
	luz(farol, COL.Brasa, 1.6, 20)
	-- Railes que salen de la mina hacia la zona (-Z local)
	for _, sx in ipairs({ -1.2, 1.2 }) do
		P("Rail", V3(0.25, 0.25, 16), CF(sx, 0.32, -6.5), MAT.Metal, COL.Hierro, { colision = false, reflejo = 0.1 })
	end
	for k = 0, 7 do
		P("Traviesa", V3(3.4, 0.22, 0.6), CF(0, 0.12, 1 - k * 2), MAT.Wood, COL.MaderaQuemada, { colision = false })
	end
	-- Vagoneta cargada de carbon
	local cfV = CF(0, 0, -9)
	P("VagonetaCaja", V3(3.0, 1.6, 4.0), cfV * CF(0, 1.35, 0), MAT.Wood, COL.Madera)
	P("VagonetaAro", V3(3.1, 0.2, 4.1), cfV * CF(0, 2.15, 0), MAT.Metal, COL.Hierro, { colision = false })
	for _, sx in ipairs({ -1.2, 1.2 }) do
		for _, sz in ipairs({ -1.3, 1.3 }) do
			P("Rueda", V3(0.25, 0.9, 0.9), cfV * CF(sx, 0.45, sz), MAT.Metal, COL.Hierro, { forma = Enum.PartType.Cylinder, colision = false })
		end
	end
	for _ = 1, 7 do
		local p = cfV * CF(rnd(-1.1, 1.1), 2.3, rnd(-1.6, 1.6))
		parte(m, "CarbonVagoneta", V3(rnd(0.6, 1.0), rnd(0.5, 0.8), rnd(0.6, 1.0)), base * p * ANG(rnd(0, PI), rnd(0, PI), 0), MAT.Slate, varia(COL.Carbon, 5), { colision = false })
	end
	-- Herramientas abandonadas
	P("PalaMango", V3(0.2, 3.4, 0.2), CF(4.6, 1.6, -1.5) * ANG(rad(-14), 0, rad(10)), MAT.Wood, COL.Madera, { colision = false })
	P("PalaHoja", V3(0.9, 1.0, 0.1), CF(4.9, 0.3, -1.9) * ANG(rad(-14), 0, rad(10)), MAT.Metal, COL.Hierro, { colision = false })
	ocupar(x, z, 12)
	ocupar((base * CF(0, 0, -9)).Position.X, (base * CF(0, 0, -9)).Position.Z, 3.5)
end

local function pozoBrasas(padre: Instance, x: number, z: number)
	local y = sueloEn(x, z)
	local base = CF(x, y, z)
	local m = Instance.new("Model")
	m.Name = "PozoDeBrasas"
	m.Parent = padre
	-- Monticulo de carbon con grietas incandescentes
	parte(m, "MonticuloCarbon", V3(11, 3.5, 10), base * CF(0, 1.0, 0) * ANG(rad(4), rad(18), rad(-3)), MAT.Slate, COL.Carbon)
	parte(m, "MonticuloCarbon", V3(7, 3, 7), base * CF(1.2, 2.6, -0.6) * ANG(0, rad(-30), rad(7)), MAT.Basalt, COL.BasaltoOscuro)
	for k = 1, 8 do
		local a = k / 8 * 2 * PI
		parte(m, "GrietaBrasa", V3(rnd(3, 5), 0.25, 0.35), base * CF(cos(a) * 3.2, 2.2 + rnd(-0.3, 0.5), sin(a) * 3.0) * ANG(rnd(-0.4, 0.4), -a, rnd(-0.3, 0.3)),
			MAT.Neon, COL.Brasa, { colision = false, transparencia = 0.05 })
	end
	local nucleo = parte(m, "NucleoBrasas", V3(2.4, 1.4, 2.4), base * CF(0.6, 4.1, -0.4), MAT.Neon, COL.BrasaClara, { colision = false, transparencia = 0.05 })
	luz(nucleo, COL.Brasa, 3, 32)
	local at = Instance.new("Attachment")
	at.Parent = nucleo
	emisorFuego(at, 2.4)
	emisorBrasas(at, 12)
	local atHumo = Instance.new("Attachment")
	atHumo.Position = V3(0, 2, 0)
	atHumo.Parent = nucleo
	emisorHumo(atHumo, 6, 2.5, true)
	-- Anillo de rocas alrededor
	for k = 1, 12 do
		local a = k / 12 * 2 * PI
		parte(m, "PiedraPozo", V3(rnd(1.6, 2.4), rnd(1.0, 1.6), rnd(1.4, 2.0)), base * CF(cos(a) * 7.2, 0.5, sin(a) * 7.2) * ANG(rnd(-0.3, 0.3), a, rnd(-0.3, 0.3)),
			MAT.Basalt, varia(COL.Basalto, 10))
	end
	ocupar(x, z, 9)
end

--------------------------------------------------------------------------------
-- Golem de Carbon (rig compatible con IAEnemigos.planGolem)
--------------------------------------------------------------------------------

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
	fondo.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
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
	lblNombre.TextColor3 = Color3.fromRGB(246, 242, 232)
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

local function soldar(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

function ZonaCarbon.crearGolemCarbon(padre: Instance, x: number, z: number, yaw: number): Model
	local s = 1.12
	local y = sueloEn(x, z)
	local m = Instance.new("Model")
	m.Name = "GolemCarbon"
	m:SetAttribute("TipoEnemigo", "GolemCarbon")
	m:SetAttribute("GiroFrontal", 0)
	m.Parent = padre

	local hrpY = 3.2 * s
	local base = CF(x, y + hrpY, z) * ANG(0, yaw, 0)
	local hrp = parte(m, "HumanoidRootPart", V3(4.2, 6.4, 3.0) * s, base, MAT.SmoothPlastic, Color3.fromRGB(80, 80, 80), { transparencia = 1 })
	m.PrimaryPart = hrp
	local hum = Instance.new("Humanoid")
	-- = ConfigEnemigos.GolemCarbon.vidaMaxima (antes 1300 en la vista previa y 1950 en el juego)
	hum.MaxHealth = 1950
	hum.Health = 1950
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	barraVida(hrp, "Gólem de Carbón", 1950, 5.4)

	local function Q(nombre: string, tam: Vector3, off: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): Part
		local p = parte(m, nombre, tam * s, base * (CF(off.Position * s) * off.Rotation), mat, color, extra)
		soldar(hrp, p)
		return p
	end
	local NC = { colision = false }

	-- Piernas y pies de basalto
	for _, sx in ipairs({ -1.05, 1.05 }) do
		Q("Pierna", V3(1.4, 2.7, 1.5), CF(sx, -1.85, 0), MAT.Basalt, varia(COL.BasaltoOscuro, 6))
		Q("Pie", V3(1.6, 0.55, 1.9), CF(sx, -2.92, -0.15), MAT.Slate, COL.Carbon)
		Q("GrietaPierna", V3(0.1, 1.6, 0.06), CF(sx + 0.2, -1.6, -0.77) * ANG(0, 0, rad(10)), MAT.Neon, COL.Brasa, { colision = false, unidoA = "Pierna" })
	end
	-- Torso macizo con nucleo de brasas en el pecho
	Q("Torso", V3(3.8, 3.0, 2.4), CF(0, 0.85, 0), MAT.Basalt, COL.Basalto)
	local nucleo = Q("NucleoBrasa", V3(1.3, 1.3, 0.45), CF(0, 0.9, -1.15) * ANG(0, 0, rad(45)), MAT.Neon, COL.BrasaClara, NC)
	luz(nucleo, COL.Brasa, 2.2, 18)
	Q("MarcoNucleo", V3(1.9, 1.9, 0.3), CF(0, 0.9, -1.1) * ANG(0, 0, rad(45)), MAT.Slate, COL.Carbon, NC)
	-- Grietas incandescentes por el pecho y la espalda
	local grietas: { { cf: CFrame, largo: number } } = {
		{ cf = CF(-0.9, 1.6, -1.22) * ANG(0, 0, rad(30)), largo = 1.4 },
		{ cf = CF(1.0, 0.1, -1.22) * ANG(0, 0, rad(-40)), largo = 1.6 },
		{ cf = CF(0.6, 1.9, -1.22) * ANG(0, 0, rad(70)), largo = 1.0 },
		{ cf = CF(-1.2, 0.6, 1.22) * ANG(0, 0, rad(-20)), largo = 1.5 },
	}
	for _, g in ipairs(grietas) do
		Q("GrietaBrasa", V3(0.12, g.largo, 0.06), g.cf, MAT.Neon, COL.Brasa, NC)
	end
	-- Cabeza encajada entre los hombros con ojos de brasa
	Q("Head", V3(1.8, 1.4, 1.7), CF(0, 2.8, -0.2), MAT.Basalt, COL.BasaltoOscuro)
	Q("Ceja", V3(1.9, 0.35, 0.5), CF(0, 3.2, -0.95) * ANG(rad(-12), 0, 0), MAT.Slate, COL.Carbon, NC)
	for _, sx in ipairs({ -0.4, 0.4 }) do
		Q("Ojo", V3(0.32, 0.16, 0.12), CF(sx, 2.9, -1.06), MAT.Neon, COL.BrasaClara, NC)
	end
	-- Carbon humeante a la espalda (chimenea de brasas)
	for k = 1, 6 do
		Q("CarbonEspalda", V3(rnd(0.8, 1.3), rnd(0.7, 1.1), rnd(0.8, 1.2)), CF(rnd(-1.3, 1.3), 1.6 + rnd(0, 1.0), 1.25 + rnd(0, 0.35)) * ANG(rnd(0, PI), rnd(0, PI), 0),
			MAT.Slate, varia(COL.Carbon, 5), NC)
		if k <= 2 then
			Q("BrasaEspalda", V3(0.5, 0.35, 0.5), CF(if k == 1 then -0.6 else 0.7, 2.55, 1.5), MAT.Neon, COL.Brasa, NC)
		end
	end
	local chimenea = Q("ChimeneaBrasa", V3(0.8, 0.4, 0.8), CF(0, 2.75, 1.45), MAT.Neon, COL.BrasaClara, NC)
	local atFuego = Instance.new("Attachment")
	atFuego.Name = "FuegoEspalda"
	atFuego.Parent = chimenea
	emisorFuego(atFuego, 1.2)
	emisorHumo(atFuego, 4, 1.1, true)
	-- Estela de brasas (la enciende IAEnemigos al rodar)
	local estela = emisorBrasas(atFuego, 40)
	estela.Name = "EstelaBrasas"
	estela.Enabled = false
	estela.SpreadAngle = Vector2.new(180, 180)
	estela.Speed = NumberRange.new(4, 9)
	-- Hombros y brazos con punos de basalto
	for _, lado in ipairs({ -1, 1 }) do
		Q("Hombro", V3(1.5, 1.5, 1.6), CF(lado * 2.2, 1.75, 0), MAT.Slate, COL.Carbon)
		Q("CarbonHombro", V3(0.8, 0.9, 0.8), CF(lado * 2.3, 2.6, 0.1) * ANG(rad(15), 0, rad(-lado * 20)), MAT.Slate, varia(COL.Carbon, 5), NC)
		Q("Brazo", V3(1.25, 3.2, 1.3), CF(lado * 2.45, 0, -0.15) * ANG(rad(8), 0, 0), MAT.Basalt, COL.Basalto)
		Q("Puno", V3(1.6, 1.3, 1.6), CF(lado * 2.5, -1.85, -0.4), MAT.Basalt, COL.BasaltoOscuro, { unidoA = "Brazo" })
		Q("GrietaBrazo", V3(0.1, 1.8, 0.06), CF(lado * 2.45, 0.1, -0.82) * ANG(0, 0, rad(lado * 12)), MAT.Neon, COL.Brasa, { colision = false, unidoA = "Brazo" })
	end
	return m
end

--------------------------------------------------------------------------------
-- Construccion completa
--------------------------------------------------------------------------------

function ZonaCarbon.construir(mapa: Instance, opciones: Opciones?): Folder
	local op: Opciones = opciones or {}
	table.clear(ocupados)
	rng = Random.new(5150) -- mismo resultado en cada ejecucion

	local anterior = mapa:FindFirstChild("ZonaCarbon")
	if anterior then
		anterior:Destroy()
	end
	if op.limpiarVegetacion ~= false then
		limpiarVegetacion(mapa)
	end
	if op.pintarSuelo ~= false then
		pintarSuelo()
		if op.camino ~= false then
			pintarCamino()
		end
	end

	local f = carpeta(mapa, "ZonaCarbon")
	f:SetAttribute("Centro", ZonaCarbon.CENTRO)
	f:SetAttribute("Radio", ZonaCarbon.RADIO)
	local fFormaciones = carpeta(f, "Formaciones")
	local fDeco = carpeta(f, "Decoracion")
	local fEnemigos = carpeta(f, "Enemigos")
	if op.camino ~= false then
		construirCamino(f)
	end

	local cx, cz = ZonaCarbon.CENTRO.X, ZonaCarbon.CENTRO.Z
	-- Ejes locales: "adelante" mira a la entrada (norte, hacia el camino), "lado" hacia el este
	local entrada = ZonaCarbon.CAMINO[#ZonaCarbon.CAMINO]
	local haciaEntrada = V3(entrada.X - cx, 0, entrada.Z - cz).Unit
	local lateral = V3(-haciaEntrada.Z, 0, haciaEntrada.X)
	local function local2D(adelante: number, lado: number): (number, number)
		local p = V3(cx, 0, cz) + haciaEntrada * adelante + lateral * lado
		return p.X, p.Z
	end
	-- El camino que entra queda libre
	for t = 0, ZonaCarbon.RADIO, 6 do
		local x, z = local2D(ZonaCarbon.RADIO - t, 0)
		ocupar(x, z, 4)
	end

	-- Pozo de brasas central y bocamina al fondo (sur), mirando al centro
	do
		local x, z = local2D(2, 0)
		pozoBrasas(fDeco, x, z)
	end
	do
		local x, z = local2D(-ZonaCarbon.RADIO + 10, 4)
		bocamina(fDeco, x, z, V3(cx, 0, cz))
	end

	-- Formaciones de carbon: las 3 primeras son los nidos de los Golems
	local formaciones = {
		{ 14, -20, 1.3 }, { -6, 24, 1.3 }, { -24, -14, 1.25 },
		{ 22, 14, 1.1 }, { 4, -36, 1.05 }, { -30, 26, 1.1 }, { 30, -8, 1.0 },
		{ -12, -30, 1.15 }, { 36, 22, 1.0 }, { -38, 4, 1.1 }, { 10, 38, 1.0 }, { -20, 40, 0.95 },
	}
	local nidos: { { x: number, z: number, s: number } } = {}
	for i, d in ipairs(formaciones) do
		local x, z = local2D(d[1], d[2])
		if libre(x, z, 4.2 * d[3]) then
			formacionCarbon(fFormaciones, "VetaCarbon_" .. i, x, z, d[3])
			if #nidos < 3 then
				table.insert(nidos, { x = x, z = z, s = d[3] })
			end
		end
	end

	-- Columnas de basalto, fumarolas y arboles calcinados
	for _ = 1, 7 do
		local a, dd = rnd(0, 2 * PI), rnd(18, ZonaCarbon.RADIO - 4)
		local x, z = cx + cos(a) * dd, cz + sin(a) * dd
		if libre(x, z, 4) then
			columnasBasalto(fDeco, x, z, rnd(0.9, 1.3))
		end
	end
	for _ = 1, 5 do
		local a, dd = rnd(0, 2 * PI), rnd(10, ZonaCarbon.RADIO - 8)
		local x, z = cx + cos(a) * dd, cz + sin(a) * dd
		if libre(x, z, 3) then
			fumarola(fDeco, x, z)
		end
	end
	for _ = 1, 8 do
		local a, dd = rnd(0, 2 * PI), rnd(ZonaCarbon.RADIO - 14, ZonaCarbon.RADIO + 4)
		local x, z = cx + cos(a) * dd, cz + sin(a) * dd
		if libre(x, z, 2.5) then
			arbolCalcinado(fDeco, x, z, rnd(0.9, 1.25))
		end
	end

	-- Escombros, ceniza y trozos de carbon por el suelo (sin colision)
	for _ = 1, 60 do
		local a, dd = rnd(0, 2 * PI), rnd(6, ZonaCarbon.RADIO)
		local x, z = cx + cos(a) * dd, cz + sin(a) * dd
		if libre(x, z, 1) then
			local y = sueloEn(x, z)
			local sz = rnd(0.5, 1.4)
			if rng:NextNumber() < 0.55 then
				parte(fDeco, "CarbonSuelto", V3(sz, sz * 0.6, sz * rnd(0.8, 1.2)), CF(x, y + sz * 0.2, z) * ANG(rnd(-0.4, 0.4), rnd(0, PI), rnd(-0.4, 0.4)),
					MAT.Slate, varia(COL.Carbon, 5), { colision = false })
			else
				parte(fDeco, "Escombro", V3(sz, sz * 0.6, sz * rnd(0.8, 1.2)), CF(x, y + sz * 0.2, z) * ANG(rnd(-0.4, 0.4), rnd(0, PI), rnd(-0.4, 0.4)),
					if rng:NextNumber() < 0.5 then MAT.Basalt else MAT.Slate, varia(COL.Basalto, 10), { colision = false })
			end
		end
	end

	-- Golems de Carbon junto a sus nidos, mirando hacia fuera del nido
	for i, n in ipairs(nidos) do
		local mejorX, mejorZ = n.x, n.z
		for intento = 0, 7 do
			local ang = (i * 1.7 + intento * PI / 4)
			local d = 5.5 * n.s + 4
			local gx, gz = n.x + cos(ang) * d, n.z + sin(ang) * d
			if libre(gx, gz, 3.2) then
				mejorX, mejorZ = gx, gz
				break
			end
		end
		ocupar(mejorX, mejorZ, 3.2)
		ZonaCarbon.crearGolemCarbon(fEnemigos, mejorX, mejorZ, math.atan2(mejorX - n.x, mejorZ - n.z) + PI)
	end

	return f
end

return ZonaCarbon
