--[[
	AmueblarIglesia  (Command Bar, modo Edit, idempotente, Ctrl+Z)

	Rellena el interior de Workspace.Church (modelo importado: muros, tejado y torre, sin nada dentro).
	Todo se crea en Workspace.Church.InteriorIglesia, que se borra y se rehace al volver a ejecutar.

	loadstring(game.ServerStorage.HerramientasMapa.AmueblarIglesia.Source)()

	MEDIDAS (espacio local del pivote de Church, tomadas con raycasts el 2026-12-03)
	  - Suelo de adoquin a y = -44.16; techo plano a y = -19.35 (unos 25 studs de alto).
	  - Nave: muros interiores a x = +-17.0..17.2, fachada (puerta) a z = -29.5, puerta en x = 0.
	  - Cabecera: a partir de z ~ 18 los muros giran 45 grados y se juntan en un vertice en (0, 35.2)
	    (x + z = 35.2): el abside es un triangulo.
	  - Ventanas laterales en z = -24.1, -12.2, -0.3, 11.6 (alfeizar a ~12 studs del suelo).

	QUE CREA
	  - Suelo de tarima (WoodPlanks) en toda la nave y alfombra roja por el pasillo central.
	  - Presbiterio de marmol elevado 1.4 (escalon + plataforma + dos cunas que rellenan el abside)
	    con comulgatorio de madera abierto en el centro.
	  - Altar de marmol con mantel, frontal, cruz dorada, dos candeleros, misal y caliz.
	  - Crucifijo al fondo, en el vertice del abside: cruz de madera sobre peana y el Cristo del
	    cruceiro (copia de Workspace.Cruceiro.Cristo, escalada x2.9 y de piedra), con foco calido.
	  - Dos ciriales altos a los lados del crucifijo.
	  - 16 bancos (8 filas x 2) con reclinatorio, dejando pasillo central y pasillos laterales.
	  - 3 lamparas de arana de hierro colgadas del techo, 8 velas + 4 velas cada una.
	  - 8 apliques con vela en los muros (6 laterales entre ventanas y 2 en la fachada).
	  - Pulpito de madera, 2 pilas de agua bendita junto a la puerta, 2 tapices rojos en el abside
	    y 2 jarrones con flores junto al comulgatorio.
	  - Bajo el interior, la hierba del terreno pasa a Ground (sus briznas asomaban por la tarima).
	Luces: todas calidas; las de vela llevan VelaFX = true y BrilloBase, y el modelo la etiqueta
	"IglesiaVelas" para que StarterPlayerScripts.AnimacionVelas las haga parpadear en cada cliente.
	Solo las lamparas de arana proyectan sombras.
]]

local CollectionService = game:GetService("CollectionService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local NOMBRE_IGLESIA = "Church"
local NOMBRE_INTERIOR = "InteriorIglesia"
local ETIQUETA = "IglesiaVelas"

-- Medidas del interior (espacio local del pivote de Church)
local SUELO_Y_DEFECTO = -44.16 -- se recalcula con un raycast
local TECHO_Y = -19.35
local NAVE_X = 17.3 -- media anchura interior (los muros estan a +-17.0..17.2)
local PUERTA_Z = -29.5 -- cara interior de la fachada
local PRESBITERIO_Z = 12 -- borde delantero del presbiterio
local CABECERA_Z = 18 -- arranque de los muros en diagonal
local VERTICE_Z = 35.6 -- vertice del abside (un poco metido en el muro)
local ALTO_PRESBITERIO = 1.4
local ESCALA_CRISTO = 2.9

local C = {
	tarima = Color3.fromRGB(122, 84, 52),
	madera = Color3.fromRGB(96, 60, 36),
	maderaClara = Color3.fromRGB(128, 86, 52),
	maderaOscura = Color3.fromRGB(62, 38, 24),
	marmol = Color3.fromRGB(222, 216, 204),
	marmolOscuro = Color3.fromRGB(176, 168, 156),
	piedra = Color3.fromRGB(150, 146, 138),
	cristo = Color3.fromRGB(176, 171, 160),
	alfombra = Color3.fromRGB(128, 22, 30),
	oro = Color3.fromRGB(214, 172, 66),
	hierro = Color3.fromRGB(48, 46, 44),
	cera = Color3.fromRGB(246, 238, 214),
	llama = Color3.fromRGB(255, 190, 80),
	luz = Color3.fromRGB(255, 176, 104),
	tela = Color3.fromRGB(244, 240, 230),
	tapiz = Color3.fromRGB(120, 18, 28),
	agua = Color3.fromRGB(110, 160, 190),
	hoja = Color3.fromRGB(70, 110, 52),
	paginas = Color3.fromRGB(236, 226, 200),
}

local CILINDRO = Enum.PartType.Cylinder
local BOLA = Enum.PartType.Ball
local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- el eje del cilindro (X) pasa a Y

local iglesia = workspace:FindFirstChild(NOMBRE_IGLESIA)
if not iglesia then
	warn("[AmueblarIglesia] No encuentro Workspace." .. NOMBRE_IGLESIA)
	return
end
local piv = iglesia:GetPivot()

local interior: Model
local resumen = { piezas = 0, luces = 0, bancos = 0 }

--------------------------------------------------------------------------------
-- Ayudantes
--------------------------------------------------------------------------------

local paramsMuros = RaycastParams.new()
paramsMuros.FilterType = Enum.RaycastFilterType.Include

-- raycast en espacio local; devuelve el punto local de impacto o nil
local function rayoLocal(origen: Vector3, direccion: Vector3): Vector3?
	local r = workspace:Raycast(piv:PointToWorldSpace(origen), piv:VectorToWorldSpace(direccion), paramsMuros)
	return r and piv:PointToObjectSpace(r.Position) or nil
end

local function grupo(nombre: string): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m.Parent = interior
	return m
end

type Opciones = {
	forma: Enum.PartType?,
	sinColision: boolean?,
	sinSombra: boolean?,
	transparencia: number?,
	reflejo: number?,
}

local function pieza(padre: Instance, nombre: string, tamano: Vector3, cf: CFrame, material: Enum.Material, color: Color3, op: Opciones?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	if op and op.forma then
		p.Shape = op.forma
	end
	p.Size = tamano
	p.CFrame = piv * cf
	p.Material = material
	p.Color = color
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if op then
		if op.sinColision then
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
		end
		if op.sinSombra then
			p.CastShadow = false
		end
		if op.transparencia then
			p.Transparency = op.transparencia
		end
		if op.reflejo then
			p.Reflectance = op.reflejo
		end
	end
	p.Parent = padre
	resumen.piezas += 1
	return p
end

-- cilindro vertical con la base en `base` (local)
local function columna(padre: Instance, nombre: string, base: Vector3, alto: number, diametro: number, material: Enum.Material, color: Color3, op: Opciones?): Part
	local o: Opciones = table.clone(op or {}) -- copia: no tocar la tabla del llamador
	o.forma = CILINDRO
	return pieza(padre, nombre, Vector3.new(alto, diametro, diametro), CFrame.new(base + Vector3.new(0, alto / 2, 0)) * VERTICAL, material, color, o)
end

local function luzVela(padre: Instance, brillo: number, rango: number, sombras: boolean?): PointLight
	local l = Instance.new("PointLight")
	l.Color = C.luz
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = sombras == true
	l:SetAttribute("VelaFX", true)
	l:SetAttribute("BrilloBase", brillo)
	l.Parent = padre
	resumen.luces += 1
	return l
end

-- vela con la base en `base`; si se pasa brillo lleva luz propia
local function vela(padre: Instance, base: Vector3, alto: number, diametro: number, brillo: number?, rango: number?)
	columna(padre, "Vela", base, alto, diametro, Enum.Material.SmoothPlastic, C.cera, { sinSombra = true, sinColision = true })
	local d = diametro * 1.05
	local llama = pieza(padre, "Llama", Vector3.new(d, d, d), CFrame.new(base + Vector3.new(0, alto + d * 0.45, 0)),
		Enum.Material.Neon, C.llama, { forma = BOLA, sinColision = true, sinSombra = true })
	if brillo then
		luzVela(llama, brillo, rango or 10)
	end
	return llama
end

-- cuna horizontal con forma de triangulo rectangulo (angulo recto en R; R, P y Q en el plano XZ)
local function cuna(padre: Instance, nombre: string, R: Vector3, P: Vector3, Q: Vector3, yCentro: number, alto: number, material: Enum.Material, color: Color3)
	local ejeY = (Q - R).Unit
	local ejeZ = (R - P).Unit
	local ejeX = ejeY:Cross(ejeZ)
	local centro = (P + Q) / 2
	local w = Instance.new("WedgePart")
	w.Name = nombre
	w.Size = Vector3.new(alto, (Q - R).Magnitude, (P - R).Magnitude)
	w.CFrame = piv * CFrame.fromMatrix(Vector3.new(centro.X, yCentro, centro.Z), ejeX, ejeY, ejeZ)
	w.Material = material
	w.Color = color
	w.Anchored = true
	w.Parent = padre
	resumen.piezas += 1
	return w
end

-- aro horizontal hecho de segmentos
local function aro(padre: Instance, centro: Vector3, radio: number, grosor: number, lados: number, material: Enum.Material, color: Color3)
	local largo = 2 * radio * math.tan(math.pi / lados) + grosor * 0.6
	for i = 0, lados - 1 do
		local a = i * 2 * math.pi / lados
		pieza(padre, "Aro", Vector3.new(grosor, grosor, largo), CFrame.new(centro) * CFrame.Angles(0, a, 0) * CFrame.new(radio, 0, 0),
			material, color, { sinColision = true, sinSombra = true })
	end
end

--------------------------------------------------------------------------------
-- Partes del interior
--------------------------------------------------------------------------------

local F = SUELO_Y_DEFECTO -- suelo de adoquin
local T -- suelo de tarima (F + 0.2)
local P -- suelo del presbiterio (F + ALTO_PRESBITERIO)

local function construirSuelo()
	local m = grupo("Suelo")
	local z0, z1 = PUERTA_Z - 0.9, PRESBITERIO_Z
	pieza(m, "Tarima", Vector3.new(NAVE_X * 2, 0.2, z1 - z0), CFrame.new(0, F + 0.1, (z0 + z1) / 2),
		Enum.Material.WoodPlanks, C.tarima)
	local a0, a1 = PUERTA_Z + 0.2, PRESBITERIO_Z - 1.4
	pieza(m, "Alfombra", Vector3.new(4, 0.06, a1 - a0), CFrame.new(0, T + 0.03, (a0 + a1) / 2),
		Enum.Material.Fabric, C.alfombra, { sinColision = true })
	for _, s in ipairs({ -1, 1 }) do
		pieza(m, "RibeteAlfombra", Vector3.new(0.18, 0.07, a1 - a0), CFrame.new(s * 1.85, T + 0.035, (a0 + a1) / 2),
			Enum.Material.Fabric, C.oro, { sinColision = true, sinSombra = true })
	end
end

local function construirPresbiterio()
	local m = grupo("Presbiterio")
	-- escalon y plataforma
	pieza(m, "Escalon", Vector3.new(NAVE_X * 2, ALTO_PRESBITERIO / 2, 1.4),
		CFrame.new(0, F + ALTO_PRESBITERIO / 4, PRESBITERIO_Z - 0.7), Enum.Material.Marble, C.marmolOscuro)
	local largo = CABECERA_Z - PRESBITERIO_Z + 0.1
	pieza(m, "Plataforma", Vector3.new(NAVE_X * 2, ALTO_PRESBITERIO, largo),
		CFrame.new(0, F + ALTO_PRESBITERIO / 2, PRESBITERIO_Z + largo / 2), Enum.Material.Marble, C.marmol)
	-- el abside triangular, con dos cunas
	for _, s in ipairs({ -1, 1 }) do
		cuna(m, "PlataformaAbside", Vector3.new(0, 0, CABECERA_Z), Vector3.new(s * (NAVE_X + 0.3), 0, CABECERA_Z),
			Vector3.new(0, 0, VERTICE_Z), F + ALTO_PRESBITERIO / 2, ALTO_PRESBITERIO, Enum.Material.Marble, C.marmol)
	end

	-- comulgatorio: barandilla de madera con hueco central de 6 studs
	local zr = PRESBITERIO_Z + 0.5
	for _, s in ipairs({ -1, 1 }) do
		local x0, x1 = s * 3, s * (NAVE_X - 0.4)
		local cx, lx = (x0 + x1) / 2, math.abs(x1 - x0)
		pieza(m, "Pasamanos", Vector3.new(lx, 0.3, 0.6), CFrame.new(cx, P + 2.55, zr), Enum.Material.Wood, C.maderaOscura)
		pieza(m, "Zocalo", Vector3.new(lx, 0.3, 0.5), CFrame.new(cx, P + 0.15, zr), Enum.Material.Wood, C.maderaOscura)
		pieza(m, "Poste", Vector3.new(0.6, 2.9, 0.6), CFrame.new(x0, P + 1.45, zr), Enum.Material.Wood, C.maderaOscura)
		pieza(m, "Remate", Vector3.new(0.5, 0.5, 0.5), CFrame.new(x0, P + 3.1, zr), Enum.Material.Metal, C.oro, { forma = BOLA, sinSombra = true })
		local n = math.floor(lx / 1.1)
		for i = 1, n - 1 do
			local x = x0 + s * i * (lx / n)
			columna(m, "Balaustre", Vector3.new(x, P + 0.3, zr), 2.1, 0.32, Enum.Material.Wood, C.madera, { sinSombra = true })
		end
	end
end

local function construirAltar()
	local m = grupo("Altar")
	local z = 23.8
	pieza(m, "Basamento", Vector3.new(7, 3, 2.6), CFrame.new(0, P + 1.5, z), Enum.Material.Marble, C.marmol)
	pieza(m, "Mesa", Vector3.new(7.8, 0.35, 3.2), CFrame.new(0, P + 3.175, z), Enum.Material.Marble, C.marmolOscuro)
	local yMantel = P + 3.38
	pieza(m, "Mantel", Vector3.new(8, 0.06, 3.4), CFrame.new(0, yMantel, z), Enum.Material.Fabric, C.tela, { sinSombra = true })
	local zFrente = z - 1.72
	pieza(m, "Frontal", Vector3.new(8, 1.2, 0.06), CFrame.new(0, yMantel - 0.6, zFrente), Enum.Material.Fabric, C.tela, { sinColision = true })
	pieza(m, "CenefaFrontal", Vector3.new(8, 0.16, 0.08), CFrame.new(0, yMantel - 1.12, zFrente - 0.02), Enum.Material.Fabric, C.oro, { sinColision = true, sinSombra = true })
	-- cruz dorada en el frente del basamento
	local zc = z - 1.34
	pieza(m, "CruzFrontal", Vector3.new(0.3, 1.3, 0.08), CFrame.new(0, P + 1.1, zc), Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })
	pieza(m, "CruzFrontal", Vector3.new(0.95, 0.3, 0.08), CFrame.new(0, P + 1.35, zc), Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })

	-- candeleros
	for _, s in ipairs({ -1, 1 }) do
		local b = Vector3.new(s * 3, yMantel + 0.03, z + 0.5)
		columna(m, "PieCandelero", b, 0.12, 0.7, Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })
		columna(m, "Candelero", b + Vector3.new(0, 0.12, 0), 1.0, 0.18, Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })
		columna(m, "Arandela", b + Vector3.new(0, 1.12, 0), 0.08, 0.55, Enum.Material.Metal, C.oro, { sinColision = true })
		vela(m, b + Vector3.new(0, 1.2, 0), 1.2, 0.3, 0.8, 9)
	end

	-- misal abierto
	local yl = yMantel + 0.03
	for _, s in ipairs({ -1, 1 }) do
		pieza(m, "TapaMisal", Vector3.new(0.75, 0.08, 1.0), CFrame.new(-1.3 + s * 0.36, yl + 0.06, z - 0.2) * CFrame.Angles(0, 0, math.rad(-s * 8)),
			Enum.Material.Fabric, C.alfombra, { sinColision = true, sinSombra = true })
		pieza(m, "Paginas", Vector3.new(0.68, 0.08, 0.92), CFrame.new(-1.3 + s * 0.35, yl + 0.13, z - 0.2) * CFrame.Angles(0, 0, math.rad(-s * 8)),
			Enum.Material.SmoothPlastic, C.paginas, { sinColision = true, sinSombra = true })
	end
	-- caliz
	local bc = Vector3.new(1.1, yl, z - 0.1)
	columna(m, "PieCaliz", bc, 0.06, 0.45, Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.15 })
	columna(m, "TalloCaliz", bc + Vector3.new(0, 0.06, 0), 0.4, 0.1, Enum.Material.Metal, C.oro, { sinColision = true })
	columna(m, "CopaCaliz", bc + Vector3.new(0, 0.46, 0), 0.32, 0.36, Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.15 })
end

local function buscarCristo(): MeshPart?
	local cruceiro = workspace:FindFirstChild("Cruceiro")
	local c = cruceiro and cruceiro:FindFirstChild("Cristo")
	if c and c:IsA("MeshPart") then
		return c
	end
	for _, hijo in ipairs(workspace:GetChildren()) do
		if hijo:IsA("Model") and hijo:FindFirstChild("Llama_1") then
			local x = hijo:FindFirstChild("Cristo")
			if x and x:IsA("MeshPart") then
				return x
			end
		end
	end
	return nil
end

local function construirCrucifijo()
	local m = grupo("Crucifijo")
	local zCruz = 31.4
	pieza(m, "Peana", Vector3.new(3.2, 1.6, 2.0), CFrame.new(0, P + 0.8, zCruz - 0.2), Enum.Material.Marble, C.marmolOscuro)
	pieza(m, "MolduraPeana", Vector3.new(3.5, 0.25, 2.3), CFrame.new(0, P + 1.6, zCruz - 0.2), Enum.Material.Marble, C.marmol)
	local base = P + 1.72
	local alto = 15
	pieza(m, "Mastil", Vector3.new(0.9, alto, 0.7), CFrame.new(0, base + alto / 2, zCruz), Enum.Material.Wood, C.maderaOscura)
	local yBrazo = base + alto - 3.6
	pieza(m, "Travesano", Vector3.new(6.8, 0.9, 0.7), CFrame.new(0, yBrazo, zCruz), Enum.Material.Wood, C.maderaOscura)
	pieza(m, "Titulo", Vector3.new(1.7, 0.7, 0.1), CFrame.new(0, yBrazo + 1.6, zCruz - 0.4), Enum.Material.Wood, C.paginas, { sinColision = true, sinSombra = true })
	-- Cristo de piedra: copia del Cristo del cruceiro
	local fuente = buscarCristo()
	local yCristo = yBrazo - 2.6 -- las manos (arriba del todo de la figura) quedan sobre el travesano
	if fuente then
		local cristo = fuente:Clone()
		cristo:ClearAllChildren()
		for nombre in pairs(cristo:GetAttributes()) do
			cristo:SetAttribute(nombre, nil)
		end
		for _, tag in ipairs(CollectionService:GetTags(cristo)) do
			CollectionService:RemoveTag(cristo, tag)
		end
		cristo.Name = "CristoPiedra"
		cristo.Size = fuente.Size * ESCALA_CRISTO
		cristo.TextureID = ""
		cristo.Material = Enum.Material.Limestone
		cristo.Color = C.cristo
		cristo.Anchored = true
		cristo.CanCollide = false
		cristo.CanTouch = false
		-- en el cruceiro el Cristo mira hacia su LookVector; aqui mira a la puerta (-Z local)
		cristo.CFrame = piv * CFrame.new(0, yCristo, zCruz - 0.35 - cristo.Size.Z / 2)
		cristo.Parent = m
		resumen.piezas += 1
	else
		warn("[AmueblarIglesia] No encuentro el Cristo del cruceiro: la cruz queda sin figura.")
	end
	-- foco calido sobre el Cristo, desde delante y arriba
	local foco = Instance.new("Attachment")
	foco.Name = "FocoCristo"
	foco.Parent = m:FindFirstChild("Mastil")
	local objetivo = piv:PointToWorldSpace(Vector3.new(0, yCristo, zCruz - 1))
	local desde = piv:PointToWorldSpace(Vector3.new(0, yBrazo + 5, zCruz - 9))
	foco.WorldCFrame = CFrame.lookAt(desde, objetivo)
	local sl = Instance.new("SpotLight")
	sl.Face = Enum.NormalId.Front
	sl.Color = C.luz
	sl.Brightness = 2.5
	sl.Range = 18
	sl.Angle = 40
	sl.Shadows = true
	sl.Parent = foco
	resumen.luces += 1

	-- ciriales a los lados del crucifijo
	for _, s in ipairs({ -1, 1 }) do
		local b = Vector3.new(s * 4.8, P, 27)
		columna(m, "PieCirial", b, 0.3, 1.4, Enum.Material.Metal, C.oro, { reflejo = 0.1 })
		columna(m, "Cirial", b + Vector3.new(0, 0.3, 0), 4.2, 0.3, Enum.Material.Metal, C.oro, { reflejo = 0.1 })
		pieza(m, "Nudo", Vector3.new(0.6, 0.6, 0.6), CFrame.new(b + Vector3.new(0, 2.4, 0)), Enum.Material.Metal, C.oro, { forma = BOLA, sinSombra = true })
		columna(m, "Arandela", b + Vector3.new(0, 4.5, 0), 0.15, 0.9, Enum.Material.Metal, C.oro, { sinSombra = true })
		vela(m, b + Vector3.new(0, 4.65, 0), 1.6, 0.45, 1.2, 12)
	end
end

local function construirBancos()
	local m = grupo("Bancos")
	local largo = 11.5
	local fila = 0
	for z = -20, 6, 3.6 do
		fila += 1
		for _, s in ipairs({ -1, 1 }) do
			local b = Instance.new("Model")
			b.Name = string.format("Banco_%d_%s", fila, s < 0 and "Izq" or "Der")
			b.Parent = m
			local cx = s * (3 + largo / 2)
			pieza(b, "Asiento", Vector3.new(largo, 0.3, 1.6), CFrame.new(cx, T + 1.55, z), Enum.Material.Wood, C.maderaClara)
			pieza(b, "Respaldo", Vector3.new(largo, 2.3, 0.25), CFrame.new(cx, T + 2.85, z - 0.85) * CFrame.Angles(math.rad(-8), 0, 0),
				Enum.Material.Wood, C.madera)
			pieza(b, "Barandal", Vector3.new(largo, 0.22, 0.45), CFrame.new(cx, T + 4.0, z - 1.0), Enum.Material.Wood, C.maderaOscura, { sinSombra = true })
			pieza(b, "Reclinatorio", Vector3.new(largo, 0.3, 0.6), CFrame.new(cx, T + 0.5, z - 1.75), Enum.Material.Wood, C.maderaOscura, { sinSombra = true })
			for _, e in ipairs({ -1, 1 }) do
				pieza(b, "Costado", Vector3.new(0.3, 4.2, 2.8), CFrame.new(cx + e * (largo / 2 - 0.15), T + 2.1, z - 0.6),
					Enum.Material.Wood, C.maderaOscura)
			end
			pieza(b, "Travesano", Vector3.new(largo - 0.6, 0.25, 0.25), CFrame.new(cx, T + 0.4, z + 0.1), Enum.Material.Wood, C.maderaOscura, { sinSombra = true })
			resumen.bancos += 1
		end
	end
end

local function construirLampara(padre: Instance, z: number)
	local m = Instance.new("Model")
	m.Name = "LamparaArana"
	m.Parent = padre
	local y = F + 13 -- centro del aro inferior
	local nc = { sinColision = true, sinSombra = true }
	columna(m, "Floron", Vector3.new(0, TECHO_Y - 0.25, z), 0.25, 1.4, Enum.Material.Metal, C.hierro, nc)
	columna(m, "Cadena", Vector3.new(0, y + 1.6, z), TECHO_Y - 0.25 - (y + 1.6), 0.16, Enum.Material.Metal, C.hierro, nc)
	-- eslabones decorativos a lo largo de la cadena
	for yy = y + 2.4, TECHO_Y - 1, 1.3 do
		pieza(m, "Eslabon", Vector3.new(0.08, 0.45, 0.3), CFrame.new(0, yy, z), Enum.Material.Metal, C.hierro, nc)
	end
	columna(m, "Fuste", Vector3.new(0, y - 0.8, z), 2.4, 0.45, Enum.Material.Metal, C.hierro, nc)
	pieza(m, "BolaInferior", Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, y - 1.0, z), Enum.Material.Metal, C.oro, { forma = BOLA, sinColision = true, sinSombra = true, reflejo = 0.1 })
	pieza(m, "BolaSuperior", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, y + 1.7, z), Enum.Material.Metal, C.oro, { forma = BOLA, sinColision = true, sinSombra = true })
	-- aro inferior: 8 velas
	local centro = Vector3.new(0, y, z)
	aro(m, centro, 3.0, 0.22, 16, Enum.Material.Metal, C.hierro)
	for i = 0, 7 do
		local a = i * math.pi / 4
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		if i % 2 == 0 then
			pieza(m, "Brazo", Vector3.new(3.0, 0.16, 0.16), CFrame.new(centro + dir * 1.5) * CFrame.Angles(0, -a, 0),
				Enum.Material.Metal, C.hierro, nc)
		end
		local b = centro + dir * 3.0 + Vector3.new(0, 0.11, 0)
		columna(m, "Platillo", b, 0.08, 0.5, Enum.Material.Metal, C.oro, nc)
		vela(m, b + Vector3.new(0, 0.08, 0), 0.9, 0.24)
	end
	-- aro superior: 4 velas
	local centro2 = Vector3.new(0, y + 1.1, z)
	aro(m, centro2, 1.6, 0.16, 10, Enum.Material.Metal, C.hierro)
	for i = 0, 3 do
		local a = i * math.pi / 2 + math.pi / 4
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		pieza(m, "Brazo", Vector3.new(1.6, 0.12, 0.12), CFrame.new(centro2 + dir * 0.8) * CFrame.Angles(0, -a, 0), Enum.Material.Metal, C.hierro, nc)
		local b = centro2 + dir * 1.6 + Vector3.new(0, 0.08, 0)
		columna(m, "Platillo", b, 0.08, 0.4, Enum.Material.Metal, C.oro, nc)
		vela(m, b + Vector3.new(0, 0.08, 0), 0.7, 0.2)
	end
	-- la luz de la lampara (una por lampara, con sombras)
	local nucleo = pieza(m, "NucleoLuz", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, y + 0.5, z), Enum.Material.SmoothPlastic, C.hierro,
		{ sinColision = true, sinSombra = true, transparencia = 1 })
	luzVela(nucleo, 1.7, 26, true)
end

local function construirLamparas()
	local m = grupo("LamparasArana")
	for _, z in ipairs({ -16, -3, 9 }) do
		construirLampara(m, z)
	end
end

local function aplique(padre: Instance, pared: Vector3, normal: Vector3)
	-- pared: punto local del muro; normal: horizontal hacia dentro
	local m = Instance.new("Model")
	m.Name = "Aplique"
	m.Parent = padre
	local nc = { sinColision = true, sinSombra = true }
	local giro = CFrame.lookAt(Vector3.zero, normal) -- -Z mira hacia dentro
	local function en(dist: number, dy: number): Vector3
		return pared + normal * dist + Vector3.new(0, dy, 0)
	end
	pieza(m, "Placa", Vector3.new(0.8, 1.5, 0.12), CFrame.new(en(0.06, 0)) * giro, Enum.Material.Metal, C.hierro, nc)
	pieza(m, "Brazo", Vector3.new(0.14, 0.14, 1.0), CFrame.new(en(0.55, -0.35)) * giro, Enum.Material.Metal, C.hierro, nc)
	local b = en(1.05, -0.3)
	columna(m, "Platillo", b, 0.1, 0.55, Enum.Material.Metal, C.oro, nc)
	vela(m, b + Vector3.new(0, 0.1, 0), 1.0, 0.3, 1.1, 16)
end

local function construirApliques()
	local m = grupo("Apliques")
	local y = F + 7.5
	for _, z in ipairs({ -18.15, -6.25, 5.65 }) do
		for _, s in ipairs({ -1, 1 }) do
			local hit = rayoLocal(Vector3.new(s * 12, y, z), Vector3.new(s * 12, 0, 0))
			local x = hit and hit.X or s * 17.0
			aplique(m, Vector3.new(x, y, z), Vector3.new(-s, 0, 0))
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		local hit = rayoLocal(Vector3.new(s * 6.5, y, PUERTA_Z + 6), Vector3.new(0, 0, -12))
		local zz = hit and hit.Z or PUERTA_Z
		aplique(m, Vector3.new(s * 6.5, y, zz), Vector3.new(0, 0, 1))
	end
end

local function construirPulpito()
	local m = grupo("Pulpito")
	local x, z = -11, 15.6
	pieza(m, "Cuerpo", Vector3.new(2.4, 3.2, 2.4), CFrame.new(x, P + 1.6, z), Enum.Material.Wood, C.madera)
	pieza(m, "Cornisa", Vector3.new(2.8, 0.25, 2.8), CFrame.new(x, P + 3.3, z), Enum.Material.Wood, C.maderaOscura)
	pieza(m, "Base", Vector3.new(2.8, 0.3, 2.8), CFrame.new(x, P + 0.15, z), Enum.Material.Wood, C.maderaOscura)
	pieza(m, "Atril", Vector3.new(2.0, 0.15, 1.3), CFrame.new(x, P + 3.65, z - 0.35) * CFrame.Angles(math.rad(-18), 0, 0), Enum.Material.Wood, C.maderaOscura)
	pieza(m, "Libro", Vector3.new(1.3, 0.12, 0.9), CFrame.new(x, P + 3.78, z - 0.38) * CFrame.Angles(math.rad(-18), 0, 0), Enum.Material.Fabric, C.alfombra, { sinColision = true, sinSombra = true })
	pieza(m, "Hojas", Vector3.new(1.2, 0.06, 0.82), CFrame.new(x, P + 3.86, z - 0.41) * CFrame.Angles(math.rad(-18), 0, 0), Enum.Material.SmoothPlastic, C.paginas, { sinColision = true, sinSombra = true })
	local zf = z - 1.24
	pieza(m, "Cruz", Vector3.new(0.25, 1.2, 0.06), CFrame.new(x, P + 1.9, zf), Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })
	pieza(m, "Cruz", Vector3.new(0.8, 0.25, 0.06), CFrame.new(x, P + 2.1, zf), Enum.Material.Metal, C.oro, { sinColision = true, reflejo = 0.1 })
end

local function construirPilas()
	local m = grupo("PilasAguaBendita")
	for _, s in ipairs({ -1, 1 }) do
		local b = Vector3.new(s * 4.8, T, PUERTA_Z + 1.6)
		pieza(m, "Basa", Vector3.new(1.4, 0.3, 1.4), CFrame.new(b + Vector3.new(0, 0.15, 0)), Enum.Material.Granite, C.piedra)
		columna(m, "Pie", b + Vector3.new(0, 0.3, 0), 2.1, 0.8, Enum.Material.Granite, C.piedra)
		columna(m, "Concha", b + Vector3.new(0, 2.4, 0), 0.6, 2.0, Enum.Material.Granite, C.piedra)
		columna(m, "Agua", b + Vector3.new(0, 2.96, 0), 0.06, 1.6, Enum.Material.Glass, C.agua, { sinColision = true, sinSombra = true, transparencia = 0.25 })
	end
end

local function construirTapices()
	local m = grupo("Tapices")
	for _, s in ipairs({ -1, 1 }) do
		-- muro diagonal del abside, entre las dos ventanas
		local n = Vector3.new(-s, 0, -1).Unit -- normal hacia dentro
		local origen = Vector3.new(s * 6.5, F + 7, 22)
		local hit = rayoLocal(origen, -n * 12)
		local pared = hit or Vector3.new(s * 10.6, F + 7, 24.6)
		local giro = CFrame.lookAt(Vector3.zero, n)
		local function en(dist: number, dy: number, dx: number): Vector3
			local derecha = Vector3.new(0, 1, 0):Cross(n) -- horizontal a lo largo del muro
			return Vector3.new(pared.X, F + 7, pared.Z) + n * dist + Vector3.new(0, dy, 0) + derecha * dx
		end
		local nc = { sinColision = true, sinSombra = true }
		pieza(m, "Tapiz", Vector3.new(3.2, 7, 0.1), CFrame.new(en(0.25, 0, 0)) * giro, Enum.Material.Fabric, C.tapiz, nc)
		pieza(m, "Varilla", Vector3.new(3.9, 0.2, 0.2), CFrame.new(en(0.3, 3.6, 0)) * giro, Enum.Material.Metal, C.oro, nc)
		pieza(m, "Fleco", Vector3.new(3.2, 0.3, 0.12), CFrame.new(en(0.27, -3.6, 0)) * giro, Enum.Material.Fabric, C.oro, nc)
		pieza(m, "CruzTapiz", Vector3.new(0.35, 2.4, 0.05), CFrame.new(en(0.33, 0.6, 0)) * giro, Enum.Material.Fabric, C.oro, nc)
		pieza(m, "CruzTapiz", Vector3.new(1.5, 0.35, 0.05), CFrame.new(en(0.33, 1.1, 0)) * giro, Enum.Material.Fabric, C.oro, nc)
	end
end

local function construirFlores()
	local m = grupo("Flores")
	local colores = { Color3.fromRGB(236, 232, 220), Color3.fromRGB(196, 40, 52), Color3.fromRGB(240, 200, 70) }
	for _, s in ipairs({ -1, 1 }) do
		local b = Vector3.new(s * 4.6, P, PRESBITERIO_Z + 1.6)
		columna(m, "Jarron", b, 1.4, 1.1, Enum.Material.Marble, C.marmolOscuro)
		columna(m, "Boca", b + Vector3.new(0, 1.4, 0), 0.15, 1.3, Enum.Material.Metal, C.oro, { sinSombra = true })
		local nc = { forma = BOLA, sinColision = true, sinSombra = true }
		for i = 0, 4 do
			local a = i * 2 * math.pi / 5
			local off = Vector3.new(math.cos(a) * 0.4, 1.9 + (i % 2) * 0.3, math.sin(a) * 0.4)
			pieza(m, "Hojas", Vector3.new(0.9, 0.9, 0.9), CFrame.new(b + off), Enum.Material.Grass, C.hoja, nc)
			pieza(m, "Flor", Vector3.new(0.35, 0.35, 0.35), CFrame.new(b + off * 1.25 + Vector3.new(0, 0.45, 0)), Enum.Material.SmoothPlastic, colores[i % 3 + 1], nc)
		end
	end
end

-- La hierba del terreno que hay bajo la iglesia asomaba entre la tarima: bajo el interior pasa a Ground.
local function quitarHierbaBajoSuelo()
	local a = piv:PointToWorldSpace(Vector3.new(-16, F - 6, PUERTA_Z + 1.5))
	local b = piv:PointToWorldSpace(Vector3.new(16, F + 2, VERTICE_Z - 1.5))
	local region = Region3.new(a:Min(b), a:Max(b)):ExpandToGrid(4)
	workspace.Terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
end

--------------------------------------------------------------------------------
-- Ejecucion
--------------------------------------------------------------------------------

local grabacion = ChangeHistoryService:TryBeginRecording("AmueblarIglesia")

local ok, err = pcall(function()
	local viejo = iglesia:FindFirstChild(NOMBRE_INTERIOR)
	if viejo then
		viejo:Destroy()
	end

	-- solo los muros del edificio cuentan para los raycasts (el interior aun no esta en Workspace)
	paramsMuros.FilterDescendantsInstances = { iglesia }
	local suelo = rayoLocal(Vector3.new(0, SUELO_Y_DEFECTO + 4, 0), Vector3.new(0, -10, 0))
	F = suelo and suelo.Y or SUELO_Y_DEFECTO
	T = F + 0.2
	P = F + ALTO_PRESBITERIO

	quitarHierbaBajoSuelo()

	interior = Instance.new("Model")
	interior.Name = NOMBRE_INTERIOR

	construirSuelo()
	construirPresbiterio()
	construirAltar()
	construirCrucifijo()
	construirBancos()
	construirLamparas()
	construirApliques()
	construirPulpito()
	construirPilas()
	construirTapices()
	construirFlores()

	interior.WorldPivot = piv * CFrame.new(0, F + 8, 2)
	pcall(function()
		interior.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	CollectionService:AddTag(interior, ETIQUETA)
	interior.Parent = iglesia
end)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
end

if ok then
	print(string.format("[AmueblarIglesia] OK: %d piezas, %d bancos, %d luces (suelo local y = %.2f), etiqueta %s.",
		resumen.piezas, resumen.bancos, resumen.luces, F, ETIQUETA))
else
	if interior then
		interior:Destroy()
	end
	warn("[AmueblarIglesia] Error: " .. tostring(err))
end
