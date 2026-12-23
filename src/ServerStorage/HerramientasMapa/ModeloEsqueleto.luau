--!strict
--[[
ModeloEsqueleto (ModuleScript, 2026-12-07): convierte los ESQUELETOS VIKINGOS importados
(diseño3d/Esqueletos/EsqueletoGuerrero_Roblox.glb y EsqueletoArquero_Roblox.glb, generados por
generar_esqueletos_vikingos.py; plantillas en ServerStorage.PlantillasEnemigos.EsqueletoGuerrero / EsqueletoArquero)
en los enemigos Nv 8 ConfigEnemigos.EsqueletoGuerrero / EsqueletoArquero (mision del Cura, Cementerio).

El .glb trae una malla por pieza articulable (juntas de bola: el hueso hijo empieza dentro de la esfera del padre,
asi que al moverse no se abren huecos):
  Torso (caja toracica, columna y pelvis), Craneo, BrazoDer, AntebrazoDer (con la mano), BrazoIzq, AntebrazoIzq,
  PiernaDer, PiernaIzq (v3: ya no se usan), Casco, y segun el tipo:
    Guerrero: Hacha (gira en el puno derecho) y Escudo (redondo, en el antebrazo izquierdo)
    Arquero:  Arco (en la mano izquierda) y Carcaj (a la espalda)
  Pivote_<Pieza>: tetraedros en cada articulacion -> Attachment "PivoteIA" de la pieza (se borran)
  Pivote_Frente: delante de la cara -> hacia donde mira el modelo (se borra)
  Marca_<Punto>: puntos utiles -> Attachments (se borran las piezas):
    Marca_Flecha (cuerda del arco) -> "PuntoMagia" en el Arco: de ahi sale la flecha (IAEnemigos.puntoMagia)
    Marca_Filo (filo del hacha)    -> "Filo" en el Hacha
    Marca_OjoIzq / Marca_OjoDer    -> ojos: brasa azul fria (Neon + luz tenue) soldada al Craneo

Cada pieza recibe los atributos de IAEnemigos.planPorDatos (RolIA, PadreIA, ConArma, LadoIA, SoldarA). Poses en
AnimadorEnemigos.POSES.EsqueletoGuerrero / EsqueletoArquero (Cuerpo, Cabeza, Brazo, Antebrazo, Muneca, Pierna, Espinilla, Pie, Capa, Falda, Colgante, Flecha).
(2026-12-23, v3) Sobre esas mallas, vestir() monta el resto en Parts nativas (no hace falta volver a importar nada):
huesos de brazos, craneo y torso mas anchos, piernas nuevas con RODILLA y TOBILLO (sustituyen a PiernaDer / PiernaIzq,
que eran de una pieza), cota de malla o gambeson rotos, pieles, hombreras, grebas, trenzas, capa y faldones de tela con
vuelo, runas en las armas y un alma azul que arde entre las costillas. Ademas deja preparado lo que enciende
AnimadorEnemigos: "AlmaIA" (luz que crece al atacar), "EstelaIA" (Trail del hacha) y "TierraIA" (al salir de la tumba).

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

-- (v3) Cuanto se ensancha cada malla (el pivote no se mueve de su sitio) y cuanto se abren los hombros
local ANCHO = {
	torso = V3(1.36, 1, 1.32),
	cabeza = 1.28,
	brazo = V3(1.5, 1, 1.45),
	escudo = 1.4,
	hacha = 1.22,
	arco = 1.12,
}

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

--------------------------------------------------------------------------------------------------------------------
-- (2026-12-23, v3) Cuerpo y equipo en Parts nativas. Todo se coloca con el modelo de pie en el origen: +X es su
-- derecha, -Z su frente y Y = 0 el suelo.
--------------------------------------------------------------------------------------------------------------------
type Tinte = { Color3 | Enum.Material }
local function tinte(r: number, g: number, b: number, material: Enum.Material): Tinte
	return { Color3.fromRGB(r, g, b), material }
end
local M = Enum.Material
local T = {
	hueso = tinte(218, 211, 192, M.SmoothPlastic),
	huesoSombra = tinte(172, 162, 140, M.SmoothPlastic),
	malla = tinte(92, 97, 112, M.Metal),
	mallaOsc = tinte(66, 70, 84, M.Metal),
	hierro = tinte(112, 116, 128, M.Metal),
	cuero = tinte(108, 68, 44, M.Leather),
	cueroOsc = tinte(70, 46, 34, M.Leather),
	piel = tinte(98, 80, 64, M.Fabric),
	pielClara = tinte(134, 114, 92, M.Fabric),
	pelo = tinte(196, 140, 62, M.Fabric),
	peloOsc = tinte(158, 106, 46, M.Fabric),
	rojo = tinte(118, 34, 38, M.Fabric),
	gambeson = tinte(122, 118, 94, M.Fabric),
	gambesonOsc = tinte(92, 88, 70, M.Fabric),
	verde = tinte(62, 82, 66, M.Fabric),
	verdeOsc = tinte(44, 60, 52, M.Fabric),
	alma = tinte(120, 205, 255, M.Neon),
}

type Taller = { lista: { BasePart }, piezas: { [string]: BasePart } }

local function pieza(t: Taller, destino: string, tn: Tinte, forma: Enum.PartType, tam: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = "Visual" -- nunca el nombre de una articulacion
	p.Shape = forma
	p.Size = tam
	p.CFrame = cf
	p.Color = tn[1] :: Color3
	p.Material = tn[2] :: Enum.Material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = tam.X * tam.Y * tam.Z > 0.12
	p:SetAttribute("SoldarA", destino)
	table.insert(t.lista, p)
	return p
end

local function bloque(t: Taller, destino: string, tn: Tinte, tam: Vector3, cf: CFrame): Part
	return pieza(t, destino, tn, Enum.PartType.Block, tam, cf)
end

-- Elipsoide, o cilindro ovalado con el eje vertical: Part.Shape no los admite
local function redonda(t: Taller, destino: string, tn: Tinte, tam: Vector3, cf: CFrame, cilindro: boolean?): Part
	local p
	if cilindro then
		p = pieza(t, destino, tn, Enum.PartType.Block, V3(tam.Y, tam.X, tam.Z), cf * CFrame.Angles(0, 0, math.pi / 2))
	else
		p = pieza(t, destino, tn, Enum.PartType.Block, tam, cf)
	end
	local malla = Instance.new("SpecialMesh")
	malla.MeshType = if cilindro then Enum.MeshType.Cylinder else Enum.MeshType.Sphere
	malla.Parent = p
	return p
end

local function bola(t: Taller, destino: string, tn: Tinte, pos: Vector3, tam: number): Part
	return pieza(t, destino, tn, Enum.PartType.Ball, Vector3.one * tam, CF(pos))
end

local function varilla(t: Taller, destino: string, tn: Tinte, a: Vector3, b: Vector3, grosor: number): Part
	local d = b - a
	return pieza(t, destino, tn, Enum.PartType.Cylinder, V3(d.Magnitude, grosor, grosor), CFrame.lookAt((a + b) / 2, b, if math.abs(d.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(0, math.pi / 2, 0))
end

-- Jiron: triangulo de tela que cuelga de `cf` (centro de su borde de arriba; X = ancho)
local function jiron(t: Taller, destino: string, tn: Tinte, cf: CFrame, ancho: number, alto: number, grosor: number, espejo: boolean)
	local p = pieza(t, destino, tn, Enum.PartType.Wedge, V3(grosor, alto, ancho), cf * CF(0, -alto / 2, 0) * CFrame.Angles(0, if espejo then -math.pi / 2 else math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0))
	p.CastShadow = false
end

-- Pano rematado en jirones. `cf`: centro del borde de arriba
local function pano(t: Taller, destino: string, tn: Tinte, cf: CFrame, ancho: number, alto: number, dientes: number)
	bloque(t, destino, tn, V3(ancho, alto, 0.08), cf * CF(0, -alto / 2, 0))
	for i = 1, dientes do
		local a = ancho / dientes
		jiron(t, destino, tn, cf * CF(-ancho / 2 + a * (i - 0.5), -alto + 0.01, 0), a, 0.22 + 0.16 * ((i * 7) % 3), 0.08, i % 2 == 0)
	end
end

-- Articulacion sin malla propia: una Part invisible en el pivote, a la que se sueldan las piezas visibles
local function articulacion(t: Taller, nombre: string, rol: string, padre: string?, pivote: Vector3, lado: number?, indice: number?)
	local p = Instance.new("Part")
	p.Name = nombre
	p.Size = Vector3.one * 0.3
	p.Transparency = 1
	p.CastShadow = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = CF(pivote)
	p:SetAttribute("RolIA", rol)
	p:SetAttribute("PadreIA", padre)
	p:SetAttribute("LadoIA", lado)
	p:SetAttribute("IndiceIA", indice)
	p:SetAttribute("ConArma", false)
	local at = Instance.new("Attachment")
	at.Name = "PivoteIA"
	at.Parent = p
	table.insert(t.lista, p)
	t.piezas[nombre] = p
end

local CADERA, RODILLA, TOBILLO = V3(0.46, 3.24, 0.04), V3(0.5, 1.74, -0.04), V3(0.5, 0.3, 0.08)

local function piernas(t: Taller, guerrero: boolean)
	for lado, nombre in pairs({ [1] = "Der", [-1] = "Izq" }) do
		local function l(v: Vector3): Vector3
			return V3(v.X * lado, v.Y, v.Z)
		end
		local cadera, rodilla, tobillo = l(CADERA), l(RODILLA), l(TOBILLO)
		local muslo, espinilla, pie = "Muslo" .. nombre, "Espinilla" .. nombre, "Pie" .. nombre
		articulacion(t, muslo, "Pierna", nil, cadera, lado)
		articulacion(t, espinilla, "Espinilla", muslo, rodilla, lado)
		articulacion(t, pie, "Pie", espinilla, tobillo, lado)
		-- femur, rotula, tibia y perone
		bola(t, muslo, T.hueso, cadera, 0.42)
		varilla(t, muslo, T.hueso, cadera, rodilla, 0.27)
		redonda(t, muslo, T.hueso, V3(0.44, 0.34, 0.4), CF(rodilla + V3(0, 0.12, 0)))
		redonda(t, espinilla, T.hueso, V3(0.42, 0.34, 0.4), CF(rodilla - V3(0, 0.1, 0)))
		redonda(t, espinilla, T.huesoSombra, V3(0.24, 0.28, 0.16), CF(rodilla + V3(0, 0.02, -0.2)))
		varilla(t, espinilla, T.hueso, rodilla - V3(0.05 * lado, 0.1, 0.02), tobillo - V3(0.04 * lado, 0, 0), 0.23)
		varilla(t, espinilla, T.huesoSombra, rodilla + V3(0.13 * lado, -0.18, 0.06), tobillo + V3(0.1 * lado, 0.05, 0.03), 0.12)
		-- pie: talon, empeine y tres dedos
		bola(t, pie, T.hueso, tobillo, 0.3)
		redonda(t, pie, T.hueso, V3(0.3, 0.26, 0.36), CF(tobillo + V3(0, -0.17, 0.1)))
		bloque(t, pie, T.hueso, V3(0.34, 0.16, 0.5), CF(tobillo + V3(0, -0.2, -0.24)) * CFrame.Angles(-0.12, 0, 0))
		for i = -1, 1 do
			bloque(t, pie, if i == 0 then T.hueso else T.huesoSombra, V3(0.1, 0.11, 0.3), CF(tobillo + V3(i * 0.125, -0.24, -0.58)) * CFrame.Angles(0, -i * 0.12, 0))
		end
		-- espinillera: placa al frente y dos correas
		local eje = (rodilla + tobillo) / 2
		redonda(t, espinilla, if guerrero then T.hierro else T.cuero, V3(0.44, 0.86, 0.34), CF(eje + V3(0, 0.06, -0.09)), true)
		for _, y in ipairs({ -0.24, 0.32 }) do
			redonda(t, espinilla, T.cueroOsc, V3(0.5, 0.12, 0.46), CF(eje + V3(0, y, -0.03)), true)
		end
		if guerrero then
			bloque(t, espinilla, T.mallaOsc, V3(0.08, 0.8, 0.08), CF(eje + V3(0, 0.06, -0.26)))
		else
			-- vendas en el muslo
			for i = 0, 2 do
				redonda(t, muslo, T.gambesonOsc, V3(0.37, 0.12, 0.37), CF(cadera:Lerp(rodilla, 0.52 + i * 0.12)) * CFrame.Angles(0, 0, 0.18 * (if i % 2 == 0 then 1 else -1)), true)
			end
		end
	end
end

-- Alma azul entre las costillas: se ve arder por los huecos de la caja toracica
local function alma(t: Taller, y: number)
	local nucleo = redonda(t, "Torso", T.alma, V3(0.34, 0.5, 0.3), CF(0, y, 0.02))
	nucleo.Name = "AlmaIA"
	nucleo.CastShadow = false
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(110, 200, 255)
	luz.Brightness = 1.4
	luz.Range = 6
	luz.Shadows = false
	luz.Parent = nucleo
	local f = Instance.new("ParticleEmitter")
	f.Name = "Llama"
	f.Texture = "rbxasset://textures/particles/fire_main.dds"
	f.Color = ColorSequence.new(Color3.fromRGB(196, 236, 255), Color3.fromRGB(56, 130, 255))
	f.LightEmission = 0.9
	f.LightInfluence = 0
	f.Rate = 14
	f.Lifetime = NumberRange.new(0.4, 0.75)
	f.Speed = NumberRange.new(0.5, 1.2)
	f.SpreadAngle = Vector2.new(14, 14)
	f.EmissionDirection = Enum.NormalId.Top
	f.LockedToPart = true
	f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.1) })
	f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	f.Parent = nucleo
end

local function vestirGuerrero(t: Taller)
	-- cota de malla rota: cubre el pecho y se deshace en jirones sobre las costillas
	redonda(t, "Torso", T.malla, V3(1.74, 0.62, 1.12), CF(0, 5, 0.02), true)
	redonda(t, "Torso", T.mallaOsc, V3(1.8, 0.1, 1.18), CF(0, 4.72, 0.02), true)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2 + 0.2
		local cf = CF(math.sin(a) * 0.8, 4.7, 0.02 - math.cos(a) * 0.52) * CFrame.Angles(0, -a, 0)
		jiron(t, "Torso", if i % 3 == 0 then T.mallaOsc else T.malla, cf, 0.52, 0.28 + 0.2 * ((i * 5) % 3), 0.07, i % 2 == 0)
	end
	-- cuello de piel de lobo
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local tam = 0.5 + 0.08 * (i % 3)
		redonda(t, "Torso", if i % 2 == 0 then T.piel else T.pielClara, V3(tam, 0.36, 0.42), CF(math.sin(a) * 0.74, 5.36 + 0.05 * (i % 2), 0.06 - math.cos(a) * 0.5) * CFrame.Angles(0.35, -a, 0))
	end
	-- hebilla y colmillos en el cinto
	bloque(t, "Torso", T.hierro, V3(0.42, 0.34, 0.1), CF(0, 3.46, -0.62))
	bola(t, "Torso", T.hueso, V3(0, 3.48, -0.68), 0.22)
	-- hombreras: tres laminas de cuero con canto de hierro y un pincho
	for lado, brazo in pairs({ [1] = "BrazoDer", [-1] = "BrazoIzq" }) do
		for i = 0, 2 do
			local cf = CF((1.02 + i * 0.13) * lado, 5.24 - i * 0.2, 0.04) * CFrame.Angles(0, 0, -lado * (0.3 + i * 0.24))
			redonda(t, brazo, T.mallaOsc, V3(0.86 - i * 0.06, 0.24, 1.06 - i * 0.08), cf * CF(0, -0.05, 0))
			redonda(t, brazo, if i % 2 == 0 then T.cuero else T.cueroOsc, V3(0.82 - i * 0.06, 0.32, 1 - i * 0.08), cf)
		end
		for i = -1, 1 do
			bola(t, brazo, T.hierro, V3(1.16 * lado, 5.36, 0.04 + i * 0.27), 0.13)
		end
		-- brazal
		local ante = if lado > 0 then "AntebrazoDer" else "AntebrazoIzq"
		redonda(t, ante, T.cuero, V3(0.38, 0.52, 0.4), CF(1.28 * lado, 3.6, 0.04) * CFrame.Angles(0.28, 0, 0), true)
		redonda(t, ante, T.hierro, V3(0.42, 0.1, 0.44), CF(1.27 * lado, 3.83, 0.1) * CFrame.Angles(0.28, 0, 0), true)
		-- trenzas rubias que salen del casco
		local trenza = "Trenza" .. (if lado > 0 then "Der" else "Izq")
		articulacion(t, trenza, "Colgante", "Craneo", V3(0.44 * lado, 5.98, -0.14), lado)
		for i = 0, 4 do
			local g = 0.25 - i * 0.022
			redonda(t, trenza, if i % 2 == 0 then T.pelo else T.peloOsc, V3(g, 0.26, g), CF((0.46 + 0.015 * i) * lado, 5.88 - i * 0.2, -0.2 - 0.13 * math.min(i, 3) - 0.04 * i))
		end
		bola(t, trenza, T.hierro, V3(0.52 * lado, 4.9, -0.76), 0.18)
		jiron(t, trenza, T.pelo, CF(0.52 * lado, 4.86, -0.76), 0.16, 0.2, 0.12, lado > 0)
	end
	-- melena por detras del casco y protector nasal
	for i = -2, 2 do
		redonda(t, "Craneo", if i % 2 == 0 then T.pelo else T.peloOsc, V3(0.24, 0.72, 0.24), CF(i * 0.19, 5.72, 0.6 - 0.05 * math.abs(i)) * CFrame.Angles(-0.1, 0, 0))
	end
	bloque(t, "Craneo", T.hierro, V3(0.1, 0.34, 0.1), CF(0, 6.13, -0.44) * CFrame.Angles(0.08, 0, 0))
	-- capa roja hecha jirones, en tres tramos
	local anterior = "Torso"
	for i = 1, 3 do
		local nombre = "Capa" .. i
		local y, z = 5.34 - (i - 1) * 1, 0.62 + (i - 1) * 0.09
		articulacion(t, nombre, "Capa", anterior, V3(0, y, z), 1, i)
		local cf = CF(0, y + 0.03, z) * CFrame.Angles(-0.09, 0, 0)
		if i < 3 then
			bloque(t, nombre, T.rojo, V3(1.5 + i * 0.12, 1.06, 0.08), cf * CF(0, -0.53, 0))
		else
			pano(t, nombre, T.rojo, cf, 1.82, 0.62, 5)
		end
		anterior = nombre
	end
	-- tapete delantero y trasero
	for i = 1, 2 do
		local z = if i == 1 then -0.66 else 0.7
		articulacion(t, "Falda" .. i, "Falda", "Torso", V3(0, 3.34, z), 1, i)
		pano(t, "Falda" .. i, T.rojo, CF(0, 3.36, z) * CFrame.Angles(if i == 1 then 0.1 else -0.1, 0, 0), 0.78, 1.15, 3)
		bloque(t, "Falda" .. i, T.cuero, V3(0.84, 0.12, 0.12), CF(0, 3.3, z))
	end
end

local function vestirArquero(t: Taller)
	-- gambeson acolchado y roto, con costuras
	redonda(t, "Torso", T.gambeson, V3(1.62, 0.66, 1.06), CF(0, 4.98, 0.02), true)
	redonda(t, "Torso", T.cueroOsc, V3(1.67, 0.08, 1.11), CF(0, 4.67, 0.02), true)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2 + 0.2
		local cf = CF(math.sin(a) * 0.74, 4.66, 0.02 - math.cos(a) * 0.48) * CFrame.Angles(0, -a, 0)
		jiron(t, "Torso", if i % 3 == 0 then T.gambesonOsc else T.gambeson, cf, 0.5, 0.24 + 0.18 * ((i * 5) % 3), 0.07, i % 2 == 0)
	end
	for i = -2, 2 do
		bloque(t, "Torso", T.gambesonOsc, V3(0.04, 0.6, 0.04), CF(i * 0.27, 4.98, -0.49 + 0.045 * i * i))
	end
	-- esclavina verde con capucha caida
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local cf = CF(math.sin(a) * 0.86, 5.34, 0.05 - math.cos(a) * 0.56) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0.5, 0, 0)
		pano(t, "Torso", if i % 2 == 0 then T.verde else T.verdeOsc, cf, 0.52, 0.3, 2)
	end
	redonda(t, "Torso", T.verdeOsc, V3(1.5, 0.3, 1.02), CF(0, 5.37, 0.05), true)
	redonda(t, "Torso", T.verde, V3(1.06, 0.3, 0.86), CF(0, 5.52, 0.1), true)
	redonda(t, "Torso", T.verde, V3(0.86, 0.5, 0.5), CF(0, 5.5, 0.52) * CFrame.Angles(-0.35, 0, 0))
	for lado, ante in pairs({ [1] = "AntebrazoDer", [-1] = "AntebrazoIzq" }) do
		redonda(t, ante, T.cuero, V3(0.36, 0.56, 0.38), CF(1.28 * lado, 3.62, 0.04) * CFrame.Angles(0.28, 0, 0), true)
		redonda(t, ante, T.cueroOsc, V3(0.4, 0.09, 0.42), CF(1.27 * lado, 3.86, 0.1) * CFrame.Angles(0.28, 0, 0), true)
	end
	bloque(t, "Torso", T.hierro, V3(0.32, 0.3, 0.1), CF(0, 3.48, -0.66))
	for i = 1, 2 do
		local z = if i == 1 then -0.68 else 0.74
		articulacion(t, "Falda" .. i, "Falda", "Torso", V3(0, 3.36, z), 1, i)
		pano(t, "Falda" .. i, T.verde, CF(0, 3.38, z) * CFrame.Angles(if i == 1 then 0.1 else -0.1, 0, 0), 0.7, 1.05, 3)
		bloque(t, "Falda" .. i, T.cueroOsc, V3(0.76, 0.12, 0.12), CF(0, 3.32, z))
	end
end

-- Estela del filo del hacha (la enciende AnimadorEnemigos mientras cae el golpe)
local function estela(hacha: BasePart, filo: Vector3)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "EstelaA", "EstelaB"
	a.Parent, b.Parent = hacha, hacha
	a.WorldPosition = filo + V3(0, 0.42, 0)
	b.WorldPosition = filo - V3(0, 0.5, 0)
	local tr = Instance.new("Trail")
	tr.Name = "EstelaIA"
	tr.Attachment0 = a
	tr.Attachment1 = b
	tr.Color = ColorSequence.new(Color3.fromRGB(206, 238, 255), Color3.fromRGB(70, 150, 255))
	tr.LightEmission = 0.8
	tr.LightInfluence = 0
	tr.Lifetime = 0.22
	tr.MinLength = 0.05
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	tr.Enabled = false
	tr.Parent = hacha
end

-- Tierra que salta cuando el esqueleto sale de la tumba (la lanza AnimadorEnemigos con Emit)
local function tierra(hrp: BasePart, y: number)
	local at = Instance.new("Attachment")
	at.Name = "PuntoTierra"
	at.Position = V3(0, y, 0)
	at.Parent = hrp
	local f = Instance.new("ParticleEmitter")
	f.Name = "TierraIA"
	f.Texture = "rbxasset://textures/particles/smoke_main.dds"
	f.Color = ColorSequence.new(Color3.fromRGB(104, 82, 62), Color3.fromRGB(70, 58, 48))
	f.Enabled = false
	f.Lifetime = NumberRange.new(0.5, 1)
	f.Speed = NumberRange.new(5, 11)
	f.SpreadAngle = Vector2.new(48, 48)
	f.EmissionDirection = Enum.NormalId.Top
	f.Acceleration = V3(0, -26, 0)
	f.Rotation = NumberRange.new(0, 360)
	f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.5) })
	f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	f.Parent = at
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

	-- (v3) A los ejes del cuerpo: origen en el suelo bajo el torso, -Z = frente
	local suelo = math.huge
	for _, p in ipairs(lista) do
		suelo = math.min(suelo, p.Position.Y - p.Size.Y / 2)
	end
	local origen = V3(torso.Position.X, suelo, torso.Position.Z)
	local aCuerpo = CFrame.lookAt(origen, origen + frente):Inverse()
	for _, grupo in ipairs({ lista :: any, pivotesMarca, marcas }) do
		for _, p in pairs(grupo :: { [any]: BasePart }) do
			p.CFrame = aCuerpo * p.CFrame
		end
	end

	-- (v3) Mas cuerpo: cada grupo crece alrededor de su articulacion y esta se lleva a su sitio nuevo
	local function ensanchar(centro: Vector3, escalaGrupo: Vector3, destino: Vector3, nombres: { string }, puntos: { string }?)
		local function mover(p: BasePart?)
			if p then
				p.CFrame = CF(destino + (p.Position - centro) * escalaGrupo) * p.CFrame.Rotation
			end
		end
		for _, n in ipairs(nombres) do
			local p = piezas[n]
			mover(p)
			mover(pivotesMarca[n])
			if p then
				p.Size *= escalaGrupo
			end
		end
		for _, n in ipairs(puntos or {}) do
			mover(marcas[n])
		end
	end
	local function pivoteDe(nombre: string, respaldo: Vector3): Vector3
		local m = pivotesMarca[nombre]
		return if m then m.Position else respaldo
	end
	local uno = Vector3.one
	local cintura = pivoteDe("Torso", V3(0, 3.46, 0.11))
	ensanchar(cintura, ANCHO.torso, V3(0, cintura.Y, 0.08), { "Torso" })
	ensanchar(cintura, uno * 1.15, cintura + V3(0, -0.1, 0.16), { "Carcaj" })
	local cuello = pivoteDe("Craneo", V3(0, 5.3, 0.08))
	ensanchar(cuello, uno * ANCHO.cabeza, cuello + V3(0, 0.06, 0), { "Craneo", "Casco" }, { "OjoIzq", "OjoDer" })
	for lado, nombre in pairs({ [1] = "Der", [-1] = "Izq" }) do
		local hombro = pivoteDe("Brazo" .. nombre, V3(0.72 * lado, 5.1, 0.04))
		local codo = pivoteDe("Antebrazo" .. nombre, V3(0.88 * lado, 4.13, 0.16))
		local mano = if lado > 0 then pivoteDe("Hacha", V3(0.95, 3.1, -0.1)) else V3(-0.95, 3.1, -0.1)
		local hombro2 = V3(0.98 * lado, hombro.Y, hombro.Z)
		local codo2 = hombro2 + (codo - hombro) * ANCHO.brazo
		local mano2 = codo2 + (mano - codo) * ANCHO.brazo
		local antebrazo = piezas["Antebrazo" .. nombre]
		if lado > 0 then
			ensanchar(mano, uno * ANCHO.hacha, mano2, { "Hacha" }, { "Filo" })
		elseif antebrazo then
			local centro = antebrazo.Position
			ensanchar(centro, uno * ANCHO.escudo, codo2 + (centro - codo) * ANCHO.brazo, { "Escudo" })
			ensanchar(mano, uno * ANCHO.arco, mano2, { "Arco", "Flecha" }, { "Flecha" })
		end
		ensanchar(hombro, ANCHO.brazo, hombro2, { "Brazo" .. nombre })
		ensanchar(codo, ANCHO.brazo, codo2, { "Antebrazo" .. nombre })
		-- las piernas de una pieza se cambian por las articuladas de piernas()
		local vieja = piezas["Pierna" .. nombre]
		if vieja then
			table.remove(lista, table.find(lista, vieja))
			piezas["Pierna" .. nombre] = nil
			vieja:Destroy()
		end
	end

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
		estela(piezas.Hacha, marcas.Filo.Position)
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

	-- (v3) Piernas con rodilla, equipo, telas y el alma
	local taller: Taller = { lista = lista, piezas = piezas }
	piernas(taller, tipo == "EsqueletoGuerrero")
	if tipo == "EsqueletoGuerrero" then
		vestirGuerrero(taller)
	else
		vestirArquero(taller)
	end
	alma(taller, 4.3)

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

	local m = Instance.new("Model")
	m.Name = tipo
	m:SetAttribute("TipoEnemigo", tipo)
	m:SetAttribute("GiroFrontal", 0)
	m:SetAttribute("MuerteLenta", 2) -- lo que tarda en desarmarse (AnimadorEnemigos)
	for _, p in ipairs(lista) do
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = cfSuelo * p.CFrame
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
	tierra(hrp, 0.1 - alto / 2)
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
