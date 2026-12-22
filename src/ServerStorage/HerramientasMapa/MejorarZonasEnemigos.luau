--!strict
--[[
MejorarZonasEnemigos (ModuleScript en ServerStorage.HerramientasMapa, 2026-12-22): repaso visual de las zonas de enemigos
ya construidas, sin reconstruir el mapa y con un mismo estilo (rocas talladas de pocas caras, colores planos, luz solo
donde hay algo que brille).

USO (Edit, Command Bar):  require(game.ServerStorage.HerramientasMapa.MejorarZonasEnemigos).aplicar()

  * Golems de Cuarzo y de Carbon: sustituidos en su sitio por ModelosGolems (mismo nombre, tipo, posicion y giro).
  * ZonaGolems: cristales violetas en vez de Neon blanco quemado, rocas con las aristas rotas, brotes de cristal, piedras
    en pie con vetas y motas en el aire.
  * ZonaCarbon: brasas naranjas en vez de amarillas, rocas talladas, montones de carbon, faroles y grietas en el suelo.
  * ZonaTela: tierra umbria entre los arboles, telaranas de verdad (radios y anillos), capullos, huevos y huesos.
  * ZonaBosque: savia ambar en vez de tubos de Neon, guarida de los lobos, helechos y troncos caidos.
  * ZonaGoblins: charcos de barro que ya no parecen discos azules.

Idempotente: lo anadido va en la carpeta MejorasZona de cada zona (o se llama CantoRoca / HiloTelarana) y se rehace en
cada ejecucion con la misma semilla. Las vetas picables conservan su Model, nombre y atributos. Un solo Ctrl+Z.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local MejorarZonasEnemigos = {}

local V3, CF, ANG = Vector3.new, CFrame.new, CFrame.Angles
local PI, rad, sin, cos = math.pi, math.rad, math.sin, math.cos
local MAT = Enum.Material
local rgb = Color3.fromRGB

local NOMBRE = "MejorasZona"
local rng = Random.new(1)

local function rnd(a: number, b: number): number
	return rng:NextNumber(a, b)
end

local function variar(c: Color3, d: number): Color3
	local k = rnd(-d, d) / 255
	return Color3.new(math.clamp(c.R + k, 0, 1), math.clamp(c.G + k, 0, 1), math.clamp(c.B + k, 0, 1))
end

--------------------------------------------------------------------------------
-- Piezas
--------------------------------------------------------------------------------

local function pieza(padre: Instance, clase: string, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, choca: boolean?): BasePart
	local p = Instance.new(clase :: any) :: BasePart
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = choca == true
	p.CanTouch = false
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = padre
	return p
end

local function bloque(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, choca: boolean?): BasePart
	return pieza(padre, "Part", nombre, tam, cf, mat, color, choca)
end

-- Elipsoide (bloque con malla esferica): huevos, capullos, craneos
local function huevo(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3): BasePart
	local p = bloque(padre, nombre, tam, cf, mat, color)
	local malla = Instance.new("SpecialMesh")
	malla.MeshType = Enum.MeshType.Sphere
	malla.Parent = p
	return p
end

-- Barra fina de a hasta b
local function hilo(padre: Instance, nombre: string, a: Vector3, b: Vector3, grosor: number, mat: Enum.Material, color: Color3, transparencia: number?): BasePart
	local p = bloque(padre, nombre, V3(grosor, grosor, math.max(0.05, (b - a).Magnitude)), CFrame.lookAt((a + b) / 2, b), mat, color)
	p.Transparency = transparencia or 0
	p.CastShadow = false
	return p
end

local function luz(p: BasePart, color: Color3, brillo: number, rango: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = p
end

-- Roca tallada: tres bloques girados que se comen las aristas unos a otros
local function roca(padre: Instance, cf: CFrame, tam: Vector3, color: Color3, choca: boolean?)
	local a = rnd(10, 18)
	bloque(padre, "RocaTallada", tam, cf, MAT.Slate, variar(color, 6), choca)
	bloque(padre, "RocaTallada", V3(tam.X * 0.88, tam.Y * 0.92, tam.Z * 1.06), cf * ANG(rad(a * 0.4), rad(8), rad(a)), MAT.Slate, variar(color:Lerp(rgb(255, 255, 255), 0.09), 5))
	bloque(padre, "RocaTallada", V3(tam.X * 1.06, tam.Y * 0.8, tam.Z * 0.86), cf * ANG(rad(-a), rad(a), 0), MAT.Slate, variar(color:Lerp(rgb(0, 0, 0), 0.16), 5))
end

local CUARZO = rgb(176, 122, 214)
local CUARZO_CLARO = rgb(226, 190, 250)

local function cristal(padre: Instance, cf: CFrame, ancho: number, alto: number)
	local cuerpo = alto * 0.7
	bloque(padre, "CristalTallado", V3(ancho, cuerpo, ancho), cf * CF(0, cuerpo / 2, 0), MAT.SmoothPlastic, CUARZO)
	bloque(padre, "CristalTallado", V3(ancho * 0.98, cuerpo * 0.94, ancho * 0.98), cf * CF(0, cuerpo * 0.47, 0) * ANG(0, PI / 4, 0), MAT.SmoothPlastic, CUARZO:Lerp(CUARZO_CLARO, 0.45))
	for k = 0, 3 do
		pieza(padre, "CornerWedgePart", "CristalTallado", V3(ancho / 2, alto - cuerpo, ancho / 2), cf * CF(0, cuerpo + (alto - cuerpo) / 2, 0) * ANG(0, k * PI / 2, 0) * CF(-ancho / 4, 0, ancho / 4),
			MAT.SmoothPlastic, if k % 2 == 0 then CUARZO_CLARO else CUARZO)
	end
end

local function hierba(padre: Instance, pos: Vector3, color: Color3, s: number)
	for k = 1, 5 do
		local a = k / 5 * 2 * PI + rnd(-0.4, 0.4)
		local h = rnd(0.8, 1.5) * s
		pieza(padre, "WedgePart", "Hierba", V3(0.1, h, 0.34 * s), CF(pos) * ANG(0, a, 0) * CF(0, h / 2 - 0.1, -0.22 * s) * ANG(rad(rnd(-26, -10)), 0, 0), MAT.SmoothPlastic, variar(color, 12))
	end
end

local function hueso(padre: Instance, cf: CFrame, largo: number)
	local color = rgb(226, 216, 192)
	bloque(padre, "Hueso", V3(0.24, 0.24, largo), cf, MAT.SmoothPlastic, color)
	for _, s in ipairs({ -1, 1 }) do
		bloque(padre, "Hueso", V3(0.5, 0.3, 0.26), cf * CF(0, 0, s * largo / 2) * ANG(0, rad(12), 0), MAT.SmoothPlastic, color)
	end
end

-- Motas que flotan despacio en una caja de `tam`
local function motas(padre: Instance, pos: Vector3, tam: Vector3, color: Color3, ritmo: number, tamano: number)
	local p = bloque(padre, "Motas", tam, CF(pos), MAT.SmoothPlastic, color)
	p.Transparency = 1
	p.CanQuery = false
	p.CastShadow = false
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(4, 7)
	e.Speed = NumberRange.new(0.2, 0.7)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, tamano), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.25, 0.9)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = p
end

--------------------------------------------------------------------------------
-- Terreno y huecos libres
--------------------------------------------------------------------------------

local soloTerreno = RaycastParams.new()
soloTerreno.FilterType = Enum.RaycastFilterType.Include
soloTerreno.FilterDescendantsInstances = { Workspace.Terrain }

local function suelo(x: number, z: number): number?
	local r = Workspace:Raycast(V3(x, 60, z), V3(0, -120, 0), soloTerreno)
	return if r then r.Position.Y else nil
end

-- Sitio libre en el anillo [dMin, dMax] alrededor de (cx, cz), separado de lo que ya hay y del punto central del camino
local function sitio(cx: number, cz: number, dMin: number, dMax: number, r: number): Vector3?
	for _ = 1, 24 do
		local a, d = rnd(0, 2 * PI), math.sqrt(rnd(dMin * dMin, dMax * dMax))
		local x, z = cx + cos(a) * d, cz + sin(a) * d
		local y = suelo(x, z)
		if y and math.abs(y) < 6 then
			local p = V3(x, y, z)
			local estorba = false
			for _, otro in ipairs(Workspace:GetPartBoundsInRadius(p + V3(0, 1.5, 0), r)) do
				if otro ~= Workspace.Terrain and otro.Name ~= "Motas" then
					estorba = true
					break
				end
			end
			if not estorba then
				return p
			end
		end
	end
	return nil
end

-- Mancha irregular: cambia la hierba del terreno por `nuevo` en celdas de 4 studs (no toca la forma)
local function mancha(cx: number, cz: number, radio: number, nuevo: Enum.Material)
	for x = math.floor((cx - radio) / 4) * 4, cx + radio, 4 do
		for z = math.floor((cz - radio) / 4) * 4, cz + radio, 4 do
			local d = V3(x + 2 - cx, 0, z + 2 - cz).Magnitude
			if d < radio * (0.72 + 0.4 * math.noise(x / 13.7, z / 13.7, 4.2)) then
				local region = Region3.new(V3(x, -8, z), V3(x + 4, 12, z + 4))
				Workspace.Terrain:ReplaceMaterial(region, 4, MAT.Grass, nuevo)
				Workspace.Terrain:ReplaceMaterial(region, 4, MAT.LeafyGrass, nuevo)
			end
		end
	end
end

local function carpetaDe(zona: Instance): Folder
	local previa = zona:FindFirstChild(NOMBRE)
	if previa then
		previa:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = NOMBRE
	f.Parent = zona
	return f
end

local function centroDe(carpeta: Instance): Vector3
	local suma, n = Vector3.zero, 0
	for _, c in ipairs(carpeta:GetChildren()) do
		if c:IsA("Model") then
			suma += c:GetPivot().Position
			n += 1
		end
	end
	return if n > 0 then suma / n else Vector3.zero
end

-- Rompe las aristas de las rocas grandes de la zona con dos bloques girados (dentro del mismo Model: las vetas se vacian
-- enteras al picarlas)
local function tallarRocas(zona: Instance, nombres: { [string]: boolean }): number
	local n = 0
	for _, d in ipairs(zona:GetDescendants()) do
		if d.Name == "CantoRoca" then
			d:Destroy()
		end
	end
	for _, d in ipairs(zona:GetDescendants()) do
		if d:IsA("Part") and nombres[d.Name] then
			local t = d.Size
			local a = rnd(9, 15) * (if n % 2 == 0 then 1 else -1)
			bloque(d.Parent :: Instance, "CantoRoca", V3(t.X * 0.9, t.Y * 0.94, t.Z * 1.05), d.CFrame * ANG(rad(a * 0.3), rad(a * 0.6), rad(a)), d.Material, d.Color:Lerp(rgb(255, 255, 255), 0.08))
			bloque(d.Parent :: Instance, "CantoRoca", V3(t.X * 1.05, t.Y * 0.84, t.Z * 0.88), d.CFrame * ANG(rad(-a), rad(-a * 0.8), 0), d.Material, d.Color:Lerp(rgb(0, 0, 0), 0.14))
			n += 1
		end
	end
	return n
end

--------------------------------------------------------------------------------
-- Golems: sustituir en su sitio
--------------------------------------------------------------------------------

-- Atributos que describen el rig o el estado en Play del modelo viejo: no pasan al nuevo
local NO_HEREDAR: { [string]: boolean } = {
	RigProcedural = true, AlturaCaderaIA = true, GiroFrontal = true, PrototipoId = true, IAControlada = true, EstadoIA = true,
	AtaqueSeq = true, Muerto = true, Rodando = true, AturdidoHasta = true, UltimoAtacante = true, ModeloVersion = true,
}

local function renovarGolems(zona: Instance, constructor: (Instance, CFrame, number?) -> Model): number
	local enemigos = zona:FindFirstChild("Enemigos")
	local n = 0
	for i, viejo in ipairs(if enemigos then enemigos:GetChildren() else {}) do
		local raiz = viejo:IsA("Model") and viejo.PrimaryPart
		if raiz then
			local giro = viejo:GetAttribute("GiroFrontal")
			local cf = raiz.CFrame * ANG(0, if type(giro) == "number" then rad(giro) else 0, 0)
			local p = raiz.Position
			local y = suelo(p.X, p.Z) or (p.Y - raiz.Size.Y / 2)
			local pies = V3(p.X, y, p.Z)
			local mira = V3(cf.LookVector.X, 0, cf.LookVector.Z).Unit
			local nuevo = constructor(viejo.Parent :: Instance, CFrame.lookAt(pies, pies + mira), 40 + i)
			for clave, valor in pairs(viejo:GetAttributes()) do
				if not NO_HEREDAR[clave] and nuevo:GetAttribute(clave) == nil then
					nuevo:SetAttribute(clave, valor)
				end
			end
			for _, etiqueta in ipairs(CollectionService:GetTags(viejo)) do
				CollectionService:AddTag(nuevo, etiqueta)
			end
			viejo:Destroy()
			n += 1
		end
	end
	return n
end

--------------------------------------------------------------------------------
-- Zonas
--------------------------------------------------------------------------------

local function zonaCuarzo(zona: Instance, Golems: any): string
	rng = Random.new(2201)
	local golems = renovarGolems(zona, Golems.cuarzo)
	local f = carpetaDe(zona)
	for _, d in ipairs(zona:GetDescendants()) do
		if d:IsA("BasePart") and (d.Name == "CristalCuarzo" or d.Name == "CristalCuarzoPunta") and not d:FindFirstAncestor(NOMBRE) then
			local punta = d.Name == "CristalCuarzoPunta"
			d.Material = MAT.SmoothPlastic
			d.Transparency = 0
			d.Color = if punta then CUARZO_CLARO else CUARZO
		elseif d:IsA("BasePart") and (d.Name == "VetaCuarzo" or d.Name == "VetaArco") then
			d.Color = rgb(186, 112, 238)
			d.Transparency = 0
		elseif d:IsA("PointLight") and d.Parent and d.Parent.Name == "CristalCuarzo" then
			d.Color = rgb(196, 140, 255)
		end
	end
	local rocas = tallarRocas(zona, { RocaBase = true, RocaLado1 = true, RocaLado2 = true, MonticuloGeoda = true, PilarRoto = true, PilarArco = true, DintelArco = true })
	local formaciones = zona:FindFirstChild("Formaciones")
	local c = if formaciones then centroDe(formaciones) else V3(520, 0, -520)
	-- brotes de cristal con su roca
	for k = 1, 11 do
		local p = sitio(c.X, c.Z, 8, 54, 3)
		if p then
			roca(f, CF(p) * ANG(0, rnd(0, PI), 0) * CF(0, 0.3, 0), V3(2.2, 1.3, 1.8), rgb(112, 108, 126), true)
			for j = 1, 4 do
				local a = j / 4 * 2 * PI + rnd(-0.5, 0.5)
				cristal(f, CF(p) * ANG(0, a, 0) * CF(0, 0.5, -0.4) * ANG(rad(rnd(-38, -12)), 0, 0), rnd(0.35, 0.6), rnd(1.4, 2.9))
			end
			if k % 3 == 0 then
				local foco = bloque(f, "FocoCristal", V3(0.4, 0.4, 0.4), CF(p + V3(0, 1.4, 0)), MAT.Neon, rgb(196, 140, 255))
				luz(foco, rgb(190, 130, 255), 0.7, 11)
			end
		end
	end
	-- piedras en pie alrededor del claro, con una veta
	for _ = 1, 8 do
		local p = sitio(c.X, c.Z, 40, 58, 3.2)
		if p then
			local alto = rnd(4, 7)
			local cf = CF(p) * ANG(rad(rnd(-7, 7)), rnd(0, PI), rad(rnd(-7, 7)))
			roca(f, cf * CF(0, alto / 2 - 0.5, 0), V3(1.9, alto, 1.5), rgb(98, 94, 110), true)
			bloque(f, "VetaPiedra", V3(0.18, alto * 0.55, 0.12), cf * CF(0.1, alto * 0.5, -0.84) * ANG(0, 0, rad(14)), MAT.Neon, rgb(186, 112, 238))
		end
	end
	for _ = 1, 26 do
		local p = sitio(c.X, c.Z, 24, 60, 1.2)
		if p then
			hierba(f, p, rgb(96, 128, 104), 1)
		end
	end
	motas(f, V3(c.X, 7, c.Z), V3(70, 10, 70), rgb(220, 180, 255), 10, 0.28)
	return string.format("Cuarzo: %d golems, %d rocas talladas", golems, rocas)
end

local function zonaCarbon(zona: Instance, Golems: any): string
	rng = Random.new(2202)
	local golems = renovarGolems(zona, Golems.carbon)
	local f = carpetaDe(zona)
	local BRASA, CLARA = rgb(238, 92, 24), rgb(250, 116, 30)
	local suaves = { NucleoBrasas = CLARA, FarolMina = CLARA, FarolBrasa = CLARA, GrietaBrasa = BRASA, BrasaVeta = BRASA, BrasaTronco = BRASA, BocaFumarola = BRASA } :: { [string]: Color3 }
	local enemigos = zona:FindFirstChild("Enemigos")
	for _, d in ipairs(zona:GetDescendants()) do
		if d:IsA("BasePart") and suaves[d.Name] and not (enemigos and d:IsDescendantOf(enemigos)) then
			d.Color = suaves[d.Name]
		end
	end
	local rocas = tallarRocas(zona, { RocaBase = true, RocaLado1 = true, RocaLado2 = true, MonticuloCarbon = true })
	local c = zona:GetAttribute("Centro")
	local centro = if typeof(c) == "Vector3" then c else V3(-104, 0, 530)
	-- el nucleo del pozo era un cubo liso: carbones al rojo encima
	local nucleo = zona:FindFirstChild("NucleoBrasas", true)
	if nucleo and nucleo:IsA("BasePart") then
		for k = 1, 10 do
			local a = k / 10 * 2 * PI
			local t = rnd(0.8, 1.4)
			bloque(f, "CarbonPozo", V3(t, t * 0.8, t), nucleo.CFrame * CF(cos(a) * 1.2, rnd(0.1, 0.8), sin(a) * 1.2) * ANG(rnd(0, 3), rnd(0, 3), 0), MAT.Slate, variar(rgb(40, 36, 38), 6))
		end
	end
	-- montones de carbon, a veces con una pala clavada
	for k = 1, 7 do
		local p = sitio(centro.X, centro.Z, 14, 46, 3)
		if p then
			for j = 1, 9 do
				local a, d = rnd(0, 2 * PI), rnd(0, 1.5)
				local t = rnd(0.7, 1.3)
				bloque(f, "CarbonMonton", V3(t, t * 0.85, t), CF(p + V3(cos(a) * d, 0.3 + (1.5 - d) * 0.6, sin(a) * d)) * ANG(rnd(0, 3), rnd(0, 3), 0), MAT.Slate, variar(rgb(42, 38, 41), 7))
				if j == 1 then
					bloque(f, "BrasaMonton", V3(0.7, 0.4, 0.7), CF(p + V3(0.3, 1.1, 0.2)) * ANG(0.3, 0.8, 0.2), MAT.Neon, BRASA)
				end
			end
			if k % 3 == 1 then
				local pala = CF(p + V3(1.5, 1.7, 0)) * ANG(rad(-12), 0, rad(16))
				bloque(f, "PalaMango", V3(0.2, 3.2, 0.2), pala, MAT.Wood, rgb(110, 78, 48))
				bloque(f, "PalaHoja", V3(0.85, 1, 0.12), pala * CF(0, -1.9, 0), MAT.Metal, rgb(84, 84, 90))
			end
		end
	end
	-- faroles de mina
	for _ = 1, 5 do
		local p = sitio(centro.X, centro.Z, 20, 42, 2)
		if p then
			local cf = CF(p) * ANG(0, rnd(0, 2 * PI), 0)
			bloque(f, "PosteFarol", V3(0.42, 5.4, 0.42), cf * CF(0, 2.5, 0) * ANG(0, 0, rad(3)), MAT.Wood, rgb(78, 56, 38), true)
			bloque(f, "BrazoFarol", V3(0.28, 0.28, 1.8), cf * CF(0, 4.9, -0.7), MAT.Wood, rgb(78, 56, 38))
			bloque(f, "TapaFarol", V3(0.8, 0.18, 0.8), cf * CF(0, 4.62, -1.4), MAT.Metal, rgb(48, 46, 50))
			local vidrio = bloque(f, "VidrioFarol", V3(0.54, 0.7, 0.54), cf * CF(0, 4.18, -1.4), MAT.Neon, CLARA)
			bloque(f, "TapaFarol", V3(0.7, 0.14, 0.7), cf * CF(0, 3.76, -1.4), MAT.Metal, rgb(48, 46, 50))
			luz(vidrio, BRASA, 1.3, 16)
		end
	end
	-- grietas incandescentes en el suelo: quebradas de tres tramos
	for _ = 1, 9 do
		local p = sitio(centro.X, centro.Z, 10, 44, 1.6)
		if p then
			local dir = rnd(0, 2 * PI)
			local a = p
			for _ = 1, 3 do
				dir += rnd(-0.7, 0.7)
				local b = a + V3(cos(dir), 0, sin(dir)) * rnd(1.4, 2.6)
				b = V3(b.X, (suelo(b.X, b.Z) or b.Y), b.Z)
				local tramo = hilo(f, "GrietaSuelo", a + V3(0, 0.02, 0), b + V3(0, 0.02, 0), 0.16, MAT.Neon, BRASA)
				tramo.Size = V3(0.26, 0.1, tramo.Size.Z + 0.12)
				a = b
			end
		end
	end
	motas(f, V3(centro.X, 5, centro.Z), V3(60, 8, 60), rgb(255, 140, 60), 9, 0.22)
	return string.format("Carbon: %d golems, %d rocas talladas", golems, rocas)
end

local function zonaTela(zona: Instance): string
	rng = Random.new(2203)
	local f = carpetaDe(zona)
	local arboles = zona:FindFirstChild("Arboles")
	assert(arboles, "ZonaTela sin Arboles")
	for _, d in ipairs(arboles:GetDescendants()) do
		if d.Name == "HiloTelarana" then
			d:Destroy()
		end
	end
	local SEDA = rgb(236, 238, 244)
	local c = centroDe(arboles)
	mancha(c.X, c.Z, 44, MAT.Ground)
	mancha(c.X - 8, c.Z + 4, 24, MAT.Mud)
	-- las telaranas colgantes eran tablillas: ahora son un velo casi invisible con radios y anillos
	local telas = 0
	for _, d in ipairs(arboles:GetDescendants()) do
		if d:IsA("BasePart") and string.sub(d.Name, 1, 16) == "TelaranaColgante" then
			d.Transparency = 0.86
			d.Size = V3(d.Size.X, d.Size.Y, 0.05)
			telas += 1
			local w, h = d.Size.X / 2, d.Size.Y / 2
			local puntas: { Vector3 } = {}
			for k = 0, 7 do
				local a = k / 8 * 2 * PI
				table.insert(puntas, V3(cos(a) * w, sin(a) * h, 0))
			end
			for k, p in ipairs(puntas) do
				hilo(d.Parent :: Instance, "HiloTelarana", d.CFrame * V3(0, 0, 0), d.CFrame * (p * 1.05), 0.05, MAT.Fabric, SEDA, 0.1)
				local q = puntas[k % 8 + 1]
				for _, r in ipairs({ 0.38, 0.68, 0.95 }) do
					hilo(d.Parent :: Instance, "HiloTelarana", d.CFrame * (p * r), d.CFrame * (q * r), 0.045, MAT.Fabric, SEDA, 0.15)
				end
			end
		elseif d:IsA("BasePart") and string.sub(d.Name, 1, 8) == "HiloTela" and d.Size.Y > 0.15 then
			d.Size = if d.Size.X > d.Size.Z then V3(d.Size.X, 0.12, 0.12) else V3(0.12, 0.12, d.Size.Z)
		end
	end
	-- capullos colgando y hilos entre arboles vecinos
	local lista = arboles:GetChildren()
	for i, arbol in ipairs(lista) do
		if not arbol:IsA("Model") then
			continue
		end
		local p = arbol:GetPivot().Position
		local y0 = suelo(p.X, p.Z) or 0
		local otro = lista[i % #lista + 1]
		if otro:IsA("Model") then
			local q = otro:GetPivot().Position
			local hacia = V3(q.X - p.X, 0, q.Z - p.Z)
			if hacia.Magnitude < 42 then
				for k = 1, 2 do
					local ya, yb = y0 + rnd(9.5, 12.5), y0 + rnd(9.5, 12.5) -- por encima de la vista del jugador
					local a, b = V3(p.X, ya, p.Z), V3(q.X, yb, q.Z)
					local medio = (a + b) / 2 - V3(0, rnd(0.8, 2.2), 0) -- se comba en el centro
					hilo(f, "HiloSeda", a, medio, 0.06, MAT.Fabric, SEDA, 0.25)
					hilo(f, "HiloSeda", medio, b, 0.06, MAT.Fabric, SEDA, 0.25)
					if k == 1 then
						local largo = rnd(1.8, 2.6)
						local alto = medio.Y - rnd(1.4, 2.6)
						hilo(f, "HiloSeda", medio, V3(medio.X, alto, medio.Z), 0.1, MAT.Fabric, SEDA)
						local cap = CF(medio.X, alto - largo / 2, medio.Z) * ANG(0, rnd(0, PI), rad(rnd(-6, 6)))
						huevo(f, "Capullo", V3(1.05, largo, 1.05), cap, MAT.Fabric, rgb(222, 220, 214))
						for j = -1, 1 do
							huevo(f, "VueltaCapullo", V3(1.14 - math.abs(j) * 0.2, 0.2, 1.14 - math.abs(j) * 0.2), cap * CF(0, j * largo * 0.24, 0) * ANG(rad(10 * j + 8), 0, 0), MAT.Fabric, rgb(198, 194, 190))
						end
					end
				end
			end
		end
	end
	-- puestas de huevos y huesos de las presas
	for k = 1, 6 do
		local p = sitio(c.X, c.Z, 6, 36, 2.4)
		if p then
			huevo(f, "Nido", V3(4, 0.35, 4), CF(p + V3(0, 0.05, 0)), MAT.Fabric, rgb(214, 214, 218))
			for _ = 1, 6 do
				local a, d = rnd(0, 2 * PI), rnd(0.2, 1.2)
				local t = rnd(0.7, 1.15)
				huevo(f, "HuevoArana", V3(t, t * 1.3, t), CF(p + V3(cos(a) * d, t * 0.5, sin(a) * d)) * ANG(rnd(-0.3, 0.3), 0, rnd(-0.3, 0.3)), MAT.SmoothPlastic, variar(rgb(206, 220, 176), 8))
			end
			if k % 2 == 0 then
				for _ = 1, 3 do
					hueso(f, CF(p + V3(rnd(-2.6, 2.6), 0.2, rnd(-2.6, 2.6))) * ANG(0, rnd(0, PI), 0), rnd(1, 1.7))
				end
			end
		end
	end
	for _ = 1, 24 do
		local p = sitio(c.X, c.Z, 6, 42, 1.2)
		if p then
			hierba(f, p, rgb(74, 98, 62), 1.1)
		end
	end
	motas(f, V3(c.X, 5, c.Z), V3(60, 7, 60), rgb(214, 224, 236), 7, 0.2)
	return string.format("Aranas: %d telaranas", telas)
end

local function zonaBosque(zona: Instance): string
	rng = Random.new(2204)
	local f = carpetaDe(zona)
	local savia = 0
	for _, d in ipairs(zona:GetDescendants()) do
		if d:IsA("BasePart") then
			if string.sub(d.Name, 1, 13) == "SaviaColgante" or string.sub(d.Name, 1, 9) == "GotaSavia" or d.Name == "SaviaCubo" or d.Name == "ChorroSavia" then
				-- resina ambar: translucida y brillante, sin Neon (de lejos parecian fluorescentes)
				d.Material = MAT.SmoothPlastic
				d.Color = if string.sub(d.Name, 1, 4) == "Gota" then rgb(232, 154, 44) else rgb(206, 122, 30)
				d.Transparency = 0.08
				d.Reflectance = 0.12
				savia += 1
			end
		end
	end
	local enemigos = zona:FindFirstChild("Enemigos")
	local c = if enemigos then centroDe(enemigos) else V3(-505, 0, -505)
	-- guarida: tres penascos y una losa por techo, con el interior oscuro y huesos en la entrada
	local g = sitio(c.X, c.Z, 14, 46, 8)
	if g then
		local cf = CFrame.lookAt(g, V3(c.X, g.Y, c.Z))
		local gris = rgb(104, 100, 98)
		roca(f, cf * CF(-4.2, 2, 1), V3(3.6, 5.4, 6), gris, true)
		roca(f, cf * CF(4.2, 2, 1), V3(3.6, 5.2, 6), gris, true)
		roca(f, cf * CF(0, 2.2, 4.4), V3(8, 6, 3), gris, true)
		roca(f, cf * CF(0, 5.4, 1.2) * ANG(rad(-7), 0, rad(3)), V3(11, 2, 8), rgb(118, 114, 110), true)
		bloque(f, "FondoGuarida", V3(5.4, 4.6, 0.3), cf * CF(0, 2.2, 2.7), MAT.SmoothPlastic, rgb(16, 14, 14))
		for k = 1, 3 do -- zarpazos en la roca
			bloque(f, "Zarpazo", V3(0.12, 1.7, 0.1), cf * CF(-4.6 + k * 0.4, 3, -2.28) * ANG(0, 0, rad(-18)), MAT.SmoothPlastic, rgb(58, 54, 52))
		end
		for _ = 1, 7 do
			hueso(f, cf * CF(rnd(-3.5, 3.5), 0.2, rnd(-6.5, -2.5)) * ANG(0, rnd(0, PI), 0), rnd(0.9, 1.8))
		end
	end
	for _ = 1, 5 do -- troncos caidos con musgo
		local p = sitio(c.X, c.Z, 12, 58, 3.4)
		if p then
			local cf = CF(p + V3(0, 0.6, 0)) * ANG(0, rnd(0, PI), rad(rnd(-3, 3)))
			local largo = rnd(5, 8)
			local t = bloque(f, "TroncoCaido", V3(largo, 1.5, 1.5), cf, MAT.Wood, rgb(94, 68, 46), true) :: Part
			t.Shape = Enum.PartType.Cylinder
			local corte = bloque(f, "CorteTronco", V3(largo + 0.08, 1.2, 1.2), cf, MAT.SmoothPlastic, rgb(176, 138, 92)) :: Part
			corte.Shape = Enum.PartType.Cylinder
			bloque(f, "Musgo", V3(largo * 0.55, 0.3, 1.05), cf * CF(rnd(-0.8, 0.8), 0.68, 0), MAT.SmoothPlastic, rgb(92, 128, 58))
		end
	end
	for _ = 1, 34 do
		local p = sitio(c.X, c.Z, 6, 62, 1.2)
		if p then
			hierba(f, p, rgb(66, 116, 58), 1.35)
		end
	end
	return string.format("Bosque: %d piezas de savia, guarida %s", savia, if g then "colocada" else "SIN SITIO")
end

local function zonaGoblins(zona: Instance): string
	local n = 0
	for _, d in ipairs(zona:GetChildren()) do
		if d.Name == "Charco" and d:IsA("BasePart") then
			n += 1
			d.Material = MAT.Mud
			d.Color = rgb(74, 58, 38)
			d.Transparency = 0
			d.Reflectance = 0
			d.Size = V3(0.08 + n * 0.012, d.Size.Y, d.Size.Z) -- grosores distintos: donde se cruzan no parpadean
		end
	end
	return string.format("Duendes: %d charcos", n)
end

--------------------------------------------------------------------------------

-- require de una copia: en Edit require cachea el modulo y no veria cambios posteriores
local function cargar(nombre: string): any
	local h = ServerStorage:FindFirstChild("HerramientasMapa")
	local m = h and h:FindFirstChild(nombre)
	assert(m and m:IsA("ModuleScript"), "Falta ServerStorage.HerramientasMapa." .. nombre)
	return require(m:Clone() :: any)
end

-- soloZona: "ZonaGolems", "ZonaCarbon", "ZonaTela", "ZonaBosque" o "ZonaGoblins"; nil = todas
function MejorarZonasEnemigos.aplicar(soloZona: string?): string
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	assert(mapa, "No existe Workspace.MapaMedieval")
	local Golems = cargar("ModelosGolems")
	local tareas: { { any } } = {
		{ "ZonaGolems", function(z: Instance) return zonaCuarzo(z, Golems) end },
		{ "ZonaCarbon", function(z: Instance) return zonaCarbon(z, Golems) end },
		{ "ZonaTela", zonaTela },
		{ "ZonaBosque", zonaBosque },
		{ "ZonaGoblins", zonaGoblins },
	}
	local grabacion = ChangeHistoryService:TryBeginRecording("MejorarZonasEnemigos")
	local informe: { string } = {}
	local ok, err = pcall(function()
		for _, t in ipairs(tareas) do
			local zona = mapa:FindFirstChild(t[1])
			if zona and (soloZona == nil or soloZona == t[1]) then
				table.insert(informe, t[2](zona))
				task.wait()
			end
		end
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	assert(ok, "[MejorarZonasEnemigos] " .. tostring(err))
	return "[MejorarZonasEnemigos] " .. table.concat(informe, " | ")
end

return MejorarZonasEnemigos
