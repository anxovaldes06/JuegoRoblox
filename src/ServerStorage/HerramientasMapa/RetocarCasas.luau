--[[
	RetocarCasas (2026-12-08) - herramienta de mapa (Command Bar, modo Edit):
		loadstring(game.ServerStorage.HerramientasMapa.RetocarCasas.Source)().aplicar()

	MedievalHouse_6
		- Sin interior: muebles, escaleras, entreplanta, vigas y suelo del piso de arriba, luces y lena fuera
		  (se quedan el suelo de la planta baja, el tejado y los hastiales).
		- Fachada rehecha: muros macizos (ladrillo abajo, enlucido crema arriba), puerta en arco de piedra al
		  centro de la fachada delantera (la de la puerta original) y ventanas amarillas con rejilla de rombos en
		  la delantera y los laterales. La fachada trasera queda lisa (sin puerta ni ventanas), con el mismo
		  entramado ligero continuo. Entramado del piso alto: esquineros, solera, carrera, antepecho y montantes.
		- Columnas de piedra (pilastras con basa y capitel) en las cuatro esquinas de la planta baja, desde el
		  suelo hasta la viga del voladizo del piso alto.
	MedievalHouseWithStore
		- Paredes de enlucido crema, vigas marron, ventanas amarillas con barrotes oscuros.
		- Tenderete: lona roja y blanca mas viva, dintel entre los postes, sin el suelo de piedra y con un puesto
		  de mercado (mostrador con fruta, pan, quesos y tinajas, toneles y sacos). La cenefa de banderines cuelga
		  de una cuerda que sigue el borde inferior real de la lona (faldones en 45 grados y punta del frente).
		- El mostrador y el genero de encima estan a escala 0.8 alrededor de la base (se ve mejor al tendero).
		- Part invisible "PuntoComercianteClandestino" detras del mostrador (pies del NPC, LookVector a la calle)
		  para ModeloComercianteClandestino.punto(tienda).

	Idempotente: la primera vez guarda una copia intacta de cada casa en ServerStorage.RespaldoCasas; las
	siguientes ejecuciones sustituyen la casa por esa copia y vuelven a aplicar los retoques.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local RetocarCasas = {}

-- Paleta de las casas del pueblo (MedievalHouse_1/3/4)
local CREMA = Color3.fromRGB(218, 207, 168)
local VIGA = Color3.fromRGB(86, 66, 54)
local VIGA_OSCURA = Color3.fromRGB(57, 43, 35)
local LADRILLO = Color3.fromRGB(126, 104, 63)
local TEJA = Color3.fromRGB(104, 42, 38)
local TEJADO_TIENDA = Color3.fromRGB(88, 60, 45)
local LUZ_VENTANA = Color3.fromRGB(190, 130, 0)
local TRANSPARENCIA_VENTANA = 0.2
local PIEDRA = Color3.fromRGB(176, 176, 164)
local MADERA_PUERTA = Color3.fromRGB(96, 66, 44)
local HIERRO = Color3.fromRGB(46, 46, 50)
local PIEDRA_COLUMNA = Color3.fromRGB(124, 124, 118)
local PIEDRA_MOLDURA = Color3.fromRGB(146, 146, 139)
-- Tenderete
local ROJO = Color3.fromRGB(178, 30, 34)
local BLANCO = Color3.fromRGB(240, 234, 220)
local CUERDA = Color3.fromRGB(86, 70, 52)
local MADERA_PUESTO = Color3.fromRGB(112, 80, 54)
local MADERA_CAJA = Color3.fromRGB(150, 112, 72)

local function parecido(c: Color3, r: number, g: number, b: number): boolean
	return math.abs(c.R * 255 - r) < 6 and math.abs(c.G * 255 - g) < 6 and math.abs(c.B * 255 - b) < 6
end

-- Caja (alineada a los ejes) en coordenadas del mundo de una pieza o de un modelo entero
local function cajaMundo(inst: Instance): (Vector3, Vector3)
	local mn = Vector3.one * math.huge
	local mx = -Vector3.one * math.huge
	local partes = if inst:IsA("BasePart") then { inst } else inst:GetDescendants()
	for _, p in ipairs(partes) do
		if p:IsA("BasePart") then
			local h = p.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local v = p.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
						mn = mn:Min(v)
						mx = mx:Max(v)
					end
				end
			end
		end
	end
	return mn, mx
end

local function segundaMayor(s: Vector3): number
	local t = { s.X, s.Y, s.Z }
	table.sort(t)
	return t[2]
end

local function contarPartes(inst: Instance): number
	if inst:IsA("BasePart") then
		return 1
	end
	local n = 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

-- Copia intacta en ServerStorage.RespaldoCasas (la primera vez) y casa restaurada desde ella (las siguientes)
local function prepararCasa(nombre: string): Model
	local respaldo = ServerStorage:FindFirstChild("RespaldoCasas")
	if not respaldo then
		respaldo = Instance.new("Folder")
		respaldo.Name = "RespaldoCasas"
		respaldo.Parent = ServerStorage
	end
	local actual = workspace:FindFirstChild(nombre)
	local copia = respaldo:FindFirstChild(nombre)
	if not copia then
		assert(actual and actual:IsA("Model"), "No existe workspace." .. nombre)
		copia = actual:Clone()
		copia.Parent = respaldo
		return actual
	end
	if actual then
		actual:Destroy()
	end
	local nueva = copia:Clone()
	nueva.Parent = workspace
	return nueva
end

local function bloque(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, color: Color3, material: Enum.Material, colision: boolean?, clase: string?): BasePart
	local p = Instance.new(clase or "Part") :: BasePart
	p.Name = nombre
	p.Size = tam
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = colision == true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = padre
	return p
end

-- Cilindro vertical (el eje del Part cilindro es X)
local function cilindro(padre: Instance, nombre: string, alto: number, diametro: number, base: Vector3, color: Color3, material: Enum.Material, colision: boolean?): BasePart
	local p = bloque(padre, nombre, Vector3.new(alto, diametro, diametro), CFrame.new(base + Vector3.new(0, alto / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), color, material, colision)
	;(p :: Part).Shape = Enum.PartType.Cylinder
	return p
end

local function bola(padre: Instance, nombre: string, diametro: number, centro: Vector3, color: Color3, material: Enum.Material?): BasePart
	local p = bloque(padre, nombre, Vector3.one * diametro, CFrame.new(centro), color, material or Enum.Material.SmoothPlastic)
	;(p :: Part).Shape = Enum.PartType.Ball
	return p
end

-- Elipsoide (pan, sacos): Part con SpecialMesh de esfera, que se ajusta al tamano del Part
local function ovoide(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, color: Color3, material: Enum.Material): BasePart
	local p = bloque(padre, nombre, tam, cf, color, material)
	local malla = Instance.new("SpecialMesh")
	malla.MeshType = Enum.MeshType.Sphere
	malla.Parent = p
	return p
end

----------------------------------------------------------------------------------------------------
-- Cara exterior de un muro: origen en el centro de la cara exterior, a ras de la base del muro;
-- r = horizontal a lo largo del muro, n = normal hacia fuera. frontal = muro de delante/detras (normal en Z).
type Cara = { origen: Vector3, r: Vector3, n: Vector3, largo: number, alto: number, frontal: boolean }

local function caraDeMuro(m: BasePart, centroCasa: Vector3): Cara
	local ejes = { { m.CFrame.RightVector, m.Size.X }, { m.CFrame.UpVector, m.Size.Y }, { m.CFrame.LookVector, m.Size.Z } }
	local vertical = nil
	local horiz = {}
	for _, e in ipairs(ejes) do
		if math.abs(e[1].Y) > 0.9 then
			vertical = e
		else
			table.insert(horiz, e)
		end
	end
	assert(vertical and #horiz == 2, "muro no vertical: " .. m:GetFullName())
	table.sort(horiz, function(a, b)
		return a[2] < b[2]
	end)
	local grosor, nEje = horiz[1][2], horiz[1][1]
	local largo, rEje = horiz[2][2], horiz[2][1]
	local n = Vector3.new(nEje.X, 0, nEje.Z).Unit
	if (m.Position - centroCasa):Dot(n) < 0 then
		n = -n
	end
	local r = Vector3.new(rEje.X, 0, rEje.Z).Unit
	local base = m.Position - Vector3.new(0, vertical[2] / 2, 0)
	return { origen = base + n * grosor / 2, r = r, n = n, largo = largo, alto = vertical[2], frontal = math.abs(n.Z) > math.abs(n.X) }
end

-- u: a lo largo del muro, v: altura sobre la base, d: hacia fuera desde la cara exterior
local function enCara(c: Cara, u: number, v: number, d: number): Vector3
	return c.origen + c.r * u + Vector3.yAxis * v + c.n * d
end

local function cajaCara(padre: Instance, nombre: string, c: Cara, u: number, v: number, d: number, ancho: number, alto: number, fondo: number, color: Color3, material: Enum.Material): BasePart
	return bloque(padre, nombre, Vector3.new(ancho, alto, fondo), CFrame.fromMatrix(enCara(c, u, v, d), c.r, Vector3.yAxis), color, material)
end

local function barraCara(padre: Instance, nombre: string, c: Cara, u1: number, v1: number, u2: number, v2: number, d: number, grosor: number, fondo: number, color: Color3, material: Enum.Material): BasePart
	local a, b = enCara(c, u1, v1, d), enCara(c, u2, v2, d)
	return bloque(padre, nombre, Vector3.new((b - a).Magnitude, fondo, grosor), CFrame.fromMatrix((a + b) / 2, (b - a).Unit, c.n), color, material)
end

local function discoCara(padre: Instance, nombre: string, c: Cara, u: number, v: number, d: number, diametro: number, fondo: number, color: Color3, material: Enum.Material): BasePart
	local p = bloque(padre, nombre, Vector3.new(fondo, diametro, diametro), CFrame.fromMatrix(enCara(c, u, v, d), c.n, Vector3.yAxis), color, material)
	;(p :: Part).Shape = Enum.PartType.Cylinder
	return p
end

-- Ventana montada sobre el muro: cristal amarillo, rejilla de rombos, marco oscuro y (en la planta de
-- ladrillo) alfeizar y dintel de piedra.
local function ventana(padre: Instance, c: Cara, u: number, v: number, w: number, h: number, piedra: boolean): number
	local m = Instance.new("Model")
	m.Name = "Ventana"
	m.Parent = padre
	local cristal = cajaCara(m, "Cristal", c, u, v, 0.04, w, h, 0.06, LUZ_VENTANA, Enum.Material.Neon)
	cristal.Transparency = TRANSPARENCIA_VENTANA
	cristal.CastShadow = false
	-- rejilla: dos familias de barras a 45 grados recortadas al rectangulo del cristal
	local paso = 0.78
	local r2 = math.sqrt(0.5)
	for _, fam in ipairs({ { 1, 1 }, { 1, -1 } }) do
		local ax, ay = fam[1] * r2, fam[2] * r2
		local px, py = -ay, ax
		local k = math.floor((w / 2 + h / 2) * r2 / paso)
		for i = -k, k do
			local ox, oy = i * paso * px, i * paso * py
			local t1a, t1b = (-w / 2 - ox) / ax, (w / 2 - ox) / ax
			local t2a, t2b = (-h / 2 - oy) / ay, (h / 2 - oy) / ay
			local tmin = math.max(math.min(t1a, t1b), math.min(t2a, t2b))
			local tmax = math.min(math.max(t1a, t1b), math.max(t2a, t2b))
			if tmax - tmin > 0.25 then
				local reja = barraCara(m, "Reja", c, u + ox + tmin * ax, v + oy + tmin * ay, u + ox + tmax * ax, v + oy + tmax * ay, 0.11, 0.1, 0.08, VIGA_OSCURA, Enum.Material.Metal)
				reja.CastShadow = false
			end
		end
	end
	local mg = 0.3
	cajaCara(m, "Marco", c, u, v + h / 2 + mg / 2, 0.14, w + 2 * mg, mg, 0.28, VIGA_OSCURA, Enum.Material.WoodPlanks)
	cajaCara(m, "Marco", c, u, v - h / 2 - mg / 2, 0.14, w + 2 * mg, mg, 0.28, VIGA_OSCURA, Enum.Material.WoodPlanks)
	cajaCara(m, "Marco", c, u - w / 2 - mg / 2, v, 0.14, mg, h, 0.28, VIGA_OSCURA, Enum.Material.WoodPlanks)
	cajaCara(m, "Marco", c, u + w / 2 + mg / 2, v, 0.14, mg, h, 0.28, VIGA_OSCURA, Enum.Material.WoodPlanks)
	cajaCara(m, "Parteluz", c, u, v, 0.15, 0.16, h, 0.2, VIGA_OSCURA, Enum.Material.WoodPlanks)
	if piedra then
		cajaCara(m, "Alfeizar", c, u, v - h / 2 - mg - 0.15, 0.28, w + 1.1, 0.3, 0.56, PIEDRA, Enum.Material.Slate)
		cajaCara(m, "Dintel", c, u, v + h / 2 + mg + 0.22, 0.18, w + 1.1, 0.44, 0.36, PIEDRA, Enum.Material.Slate)
	end
	return contarPartes(m)
end

-- Puerta de madera en arco de medio punto con marco de piedra, clave, juntas de tablas, herrajes y escalon
local function puertaArco(padre: Instance, c: Cara, u: number): number
	local m = Instance.new("Model")
	m.Name = "Puerta"
	m.Parent = padre
	local A = 4.4 -- ancho de la hoja
	local R = A / 2
	local hRecta = 6.0 -- altura hasta el arranque del arco
	local Rp = R + 0.7 -- radio exterior del arco de piedra
	cajaCara(m, "Escalon", c, u, 0, 0.9, A + 2.4, 0.5, 1.8, PIEDRA, Enum.Material.Slate).CanCollide = true
	cajaCara(m, "Jambas", c, u, hRecta / 2, 0.11, 2 * Rp, hRecta, 0.22, PIEDRA, Enum.Material.Slate)
	discoCara(m, "Arco", c, u, hRecta, 0.11, 2 * Rp, 0.22, PIEDRA, Enum.Material.Slate)
	cajaCara(m, "Clave", c, u, hRecta + Rp - 0.3, 0.2, 0.9, 1.05, 0.4, PIEDRA:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Slate)
	cajaCara(m, "Hoja", c, u, hRecta / 2, 0.32, A, hRecta, 0.22, MADERA_PUERTA, Enum.Material.WoodPlanks)
	discoCara(m, "HojaArco", c, u, hRecta, 0.32, A, 0.22, MADERA_PUERTA, Enum.Material.WoodPlanks)
	local junta = MADERA_PUERTA:Lerp(Color3.new(0, 0, 0), 0.45)
	for _, du in ipairs({ -1.1, 0, 1.1 }) do
		local tope = hRecta + math.sqrt(R * R - du * du) - 0.2
		cajaCara(m, "Junta", c, u + du, (0.15 + tope) / 2, 0.44, 0.08, tope - 0.15, 0.04, junta, Enum.Material.Wood)
	end
	for _, v in ipairs({ 1.3, 4.7 }) do
		cajaCara(m, "Herraje", c, u, v, 0.46, A - 0.3, 0.28, 0.06, HIERRO, Enum.Material.Metal)
		for _, s in ipairs({ -1, 1 }) do
			bola(m, "Clavo", 0.16, enCara(c, u + s * (A / 2 - 0.4), v, 0.5), HIERRO, Enum.Material.Metal)
		end
	end
	cajaCara(m, "Bocallave", c, u + 1.45, 3.0, 0.46, 0.34, 0.6, 0.05, HIERRO, Enum.Material.Metal)
	bola(m, "Tirador", 0.3, enCara(c, u + 1.45, 3.05, 0.6), HIERRO, Enum.Material.Metal)
	return contarPartes(m)
end

-- Entramado del piso alto, sin recargar: esquineros, solera, carrera, antepecho bajo las ventanas, montantes
-- a los lados de cada ventana (y uno central si no hay ventana en medio) y un jabalcon en cada pano extremo.
-- Un muro sin ventanas pasa montantesU (montantes repartidos a intervalos iguales) y conserva el antepecho a la
-- misma altura que las demas caras, para que el entramado siga continuo.
local function entramado(padre: Instance, c: Cara, ventanasU: { number }, w: number, h: number, vVentana: number, montantesU: { number }?)
	local L, H = c.largo, c.alto
	local d = 0.17
	local function viga(nombre: string, u: number, v: number, ancho: number, alto: number)
		cajaCara(padre, nombre, c, u, v, d, ancho, alto, 0.34, VIGA, Enum.Material.WoodPlanks)
	end
	viga("Solera", 0, 0.3, L, 0.6)
	viga("Carrera", 0, H - 0.3, L, 0.6)
	local vAntepecho = vVentana - h / 2 - 0.55
	viga("Antepecho", 0, vAntepecho, L, 0.4)
	for _, s in ipairs({ -1, 1 }) do
		viga("Esquinero", s * (L / 2 - 0.3), H / 2, 0.6, H)
	end
	local extremo = 0
	local hayCentral = false
	for _, uw in ipairs(ventanasU) do
		for _, s in ipairs({ -1, 1 }) do
			viga("Montante", uw + s * (w / 2 + 0.55), H / 2, 0.5, H - 1.2)
		end
		extremo = math.max(extremo, math.abs(uw) + w / 2 + 0.55)
		hayCentral = hayCentral or math.abs(uw) < 0.01
	end
	if montantesU then
		for _, um in ipairs(montantesU) do
			viga("Montante", um, H / 2, 0.5, H - 1.2)
			extremo = math.max(extremo, math.abs(um))
		end
	elseif not hayCentral then
		viga("Montante", 0, H / 2, 0.5, H - 1.2)
	end
	for _, s in ipairs({ -1, 1 }) do
		barraCara(padre, "Jabalcon", c, s * (L / 2 - 0.6), vAntepecho + 0.2, s * (extremo + 0.25), H - 0.6, d, 0.42, 0.3, VIGA, Enum.Material.WoodPlanks)
	end
end

-- Esquina (en planta, y = 0) donde se cortan los planos exteriores de dos muros perpendiculares
local function esquinaDeCaras(a: Cara, b: Cara): Vector3?
	local den = a.r:Dot(b.n)
	if math.abs(den) < 0.5 then
		return nil
	end
	local t = (b.origen - a.origen):Dot(b.n) / den
	local p = a.origen + a.r * t
	return Vector3.new(p.X, 0, p.Z)
end

-- Pilastra de piedra en una esquina de la planta baja: plinto y toro (basa), fuste de mamposteria y collarino
-- y abaco (capitel). Seccion cuadrada; el fuste sobresale SAL de cada cara y el resto queda empotrado en el
-- muro. Devuelve el centro del fuste en planta y la mitad del ancho mayor (plinto/abaco).
local COLUMNA_ANCHO, COLUMNA_SAL, COLUMNA_VUELO = 1.5, 0.3, 0.5
local function pilastra(padre: Instance, esquina: Vector3, nA: Vector3, nB: Vector3, y0: number, y1: number): (Vector3, number)
	local m = Instance.new("Model")
	m.Name = "Columna"
	m.Parent = padre
	local S = COLUMNA_ANCHO
	local eje = esquina - (nA + nB) * (S / 2 - COLUMNA_SAL)
	local function tramo(nombre: string, ancho: number, ya: number, yb: number, color: Color3, material: Enum.Material)
		local centro = Vector3.new(eje.X, (ya + yb) / 2, eje.Z)
		bloque(m, nombre, Vector3.new(ancho, yb - ya, ancho), CFrame.lookAt(centro, centro + nA), color, material, true)
	end
	tramo("Plinto", S + COLUMNA_VUELO, y0 - 0.1, y0 + 0.45, PIEDRA_MOLDURA, Enum.Material.Slate)
	tramo("Toro", S + 0.26, y0 + 0.45, y0 + 0.75, PIEDRA_MOLDURA, Enum.Material.Slate)
	tramo("Fuste", S, y0 + 0.75, y1 - 0.75, PIEDRA_COLUMNA, Enum.Material.Cobblestone)
	tramo("Collarino", S + 0.26, y1 - 0.75, y1 - 0.45, PIEDRA_MOLDURA, Enum.Material.Slate)
	tramo("Abaco", S + COLUMNA_VUELO, y1 - 0.45, y1, PIEDRA_MOLDURA, Enum.Material.Slate)
	return eje, (S + COLUMNA_VUELO) / 2
end

local function retocarCasa6(informe)
	local casa = prepararCasa("MedievalHouse_6")
	local puerta = casa:FindFirstChild("E to Open Door")

	-- Hueco interior: entre los cuatro muros de piedra de la planta baja (menos 1 stud de margen)
	local muros = {}
	for _, h in ipairs(casa:GetChildren()) do
		if h:IsA("BasePart") and h.Material == Enum.Material.Cobblestone and h.Size.Y > 10 then
			table.insert(muros, h)
		end
	end
	assert(#muros >= 4, "MedievalHouse_6: no encuentro los muros de piedra")
	local mnM, mxM = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, m in ipairs(muros) do
		local a, b = cajaMundo(m)
		mnM, mxM = mnM:Min(a), mxM:Max(b)
	end
	local centroCasa = (mnM + mxM) / 2
	local x0, x1, z0, z1 = mnM.X + 1, mxM.X - 1, mnM.Z + 1, mxM.Z - 1
	-- La puerta original marca la fachada delantera (la de enfrente es la trasera)
	local refDelante: Vector3? = nil
	if puerta then
		local a, b = cajaMundo(puerta)
		refDelante = (a + b) / 2
	end

	-- 1) Interior fuera (se conservan el tejado, por encima de y 25, y el suelo de la planta baja)
	local quitadas = 0
	for _, h in ipairs(casa:GetChildren()) do
		if h == puerta or not (h:IsA("BasePart") or h:IsA("Model")) then
			continue
		end
		local a, b = cajaMundo(h)
		local c = (a + b) / 2
		local dentro = c.X > x0 and c.X < x1 and c.Z > z0 and c.Z < z1
		local tejado = c.Y > 25
		local sueloBajo = c.Y < 1 and math.max(b.X - a.X, b.Z - a.Z) > 20
		if dentro and not tejado and not sueloBajo then
			quitadas += contarPartes(h)
			h:Destroy()
		end
	end
	informe.casa6Interior = quitadas
	for _, d in ipairs(casa:GetDescendants()) do
		if d:IsA("Light") then
			d:Destroy()
		end
	end

	-- 2) Fachada original fuera (puertas, ventanas, contraventanas, vigas y aspas): se queda solo lo
	-- estructural -> suelo, faldones, hastiales, vigas del voladizo y los muros (que se cambian por macizos)
	local hastiales = {}
	local murosBajos, murosAltos = {}, {}
	local fuera = 0
	local yViga = math.huge -- cara inferior de las vigas del voladizo (tope de las columnas)
	for _, h in ipairs(casa:GetChildren()) do
		if not (h:IsA("BasePart") or h:IsA("Model")) then
			continue
		end
		local a, b = cajaMundo(h)
		local c, t = (a + b) / 2, b - a
		local esSuelo = c.Y < 1 and math.max(t.X, t.Z) > 20
		local esTejado = h:IsA("BasePart") and c.Y > 25 and segundaMayor(h.Size) > 10
		local esHastial = h:IsA("Model") and c.Y > 25 and t.Y > 12 and math.min(t.X, t.Z) < 1.5
		local esVoladizo = h:IsA("BasePart") and math.abs(c.Y - 13.7) < 0.7 and math.max(t.X, t.Z) > 25 and t.Y >= 1.2
		local esMuro = h:IsA("UnionOperation") and t.Y > 9
		if esVoladizo then
			yViga = math.min(yViga, a.Y)
		end
		if esHastial then
			table.insert(hastiales, { modelo = h, mn = a, mx = b })
		elseif esMuro then
			table.insert(if h.Material == Enum.Material.Cobblestone then murosBajos else murosAltos, h)
		elseif not (esSuelo or esTejado or esVoladizo) then
			fuera += contarPartes(h)
			h:Destroy()
		end
	end
	informe.casa6FachadaVieja = fuera
	assert(#murosBajos == 4 and #murosAltos == 4, string.format("MedievalHouse_6: muros %d bajos / %d altos", #murosBajos, #murosAltos))

	-- 3) Muros macizos (sin los huecos de las ventanas viejas): ladrillo abajo, enlucido crema arriba
	local fachadas = Instance.new("Model")
	fachadas.Name = "Fachadas"
	fachadas.Parent = casa
	local function macizo(u: BasePart, material: Enum.Material, color: Color3): BasePart
		local p = bloque(fachadas, "Muro", u.Size, u.CFrame, color, material, true)
		p.CanTouch = true
		u:Destroy()
		return p
	end
	local carasBajas, carasAltas = {}, {}
	for _, u in ipairs(murosBajos) do
		table.insert(carasBajas, caraDeMuro(macizo(u, Enum.Material.Brick, LADRILLO), centroCasa))
	end
	for _, u in ipairs(murosAltos) do
		table.insert(carasAltas, caraDeMuro(macizo(u, Enum.Material.Concrete, CREMA), centroCasa))
	end

	-- 4) Composicion. Delantera (muro en Z con la puerta original): puerta en arco al centro y dos ventanas en
	-- la planta baja, tres ventanas arriba. Laterales: dos ventanas abajo y dos arriba. Trasera: muro liso (sin
	-- puerta ni ventanas) con el entramado continuo arriba.
	local function esTrasera(c: Cara): boolean
		if not c.frontal then
			return false
		end
		if refDelante then
			return (refDelante - centroCasa):Dot(c.n) < 0
		end
		return c.n.Z > 0 -- sin puerta de referencia: la original estaba en la cara -Z
	end
	local function nombreCara(c: Cara): string
		if c.frontal then
			return if esTrasera(c) then "trasera" else "delantera"
		end
		return if c.n.X > 0 then "lateral +X" else "lateral -X"
	end
	local W, Hv = 3.0, 4.0
	local nV, nP, nPuertas = 0, 0, 0
	local porCara: { [string]: { number } } = {}
	local huecos: { [Cara]: { { number } } } = {} -- tramos [u0, u1] ocupados por puertas y ventanas (planta baja)
	for _, c in ipairs(carasBajas) do
		local nombre = nombreCara(c)
		porCara[nombre] = porCara[nombre] or { 0, 0 }
		huecos[c] = {}
		local vV = 6.4
		local us = {}
		if c.frontal and not esTrasera(c) then
			nP += puertaArco(fachadas, c, 0)
			nPuertas += 1
			table.insert(huecos[c], { -3.4, 3.4 }) -- escalon (el elemento mas ancho de la puerta)
			us = { -7.2, 7.2 }
		elseif not c.frontal then
			us = { -6.5, 6.5 }
		end
		for _, uw in ipairs(us) do
			nV += ventana(fachadas, c, uw, vV, W, Hv, true)
			table.insert(huecos[c], { uw - (W + 1.1) / 2, uw + (W + 1.1) / 2 }) -- alfeizar y dintel
		end
		porCara[nombre][1] += #us
	end
	for _, c in ipairs(carasAltas) do
		local nombre = nombreCara(c)
		porCara[nombre] = porCara[nombre] or { 0, 0 }
		local vV = c.alto / 2 + 0.35
		if esTrasera(c) then
			local paso = (c.largo / 2 - 0.3) / 3
			entramado(fachadas, c, {}, W, Hv, vV, { -2 * paso, -paso, 0, paso, 2 * paso })
		else
			local us = if c.frontal then { -7, 0, 7 } else { -6.5, 6.5 }
			for _, uw in ipairs(us) do
				nV += ventana(fachadas, c, uw, vV, W, Hv, false)
			end
			porCara[nombre][2] += #us
			entramado(fachadas, c, us, W, Hv, vV)
		end
	end
	local total = 0
	local textos = {}
	for _, nombre in ipairs({ "delantera", "trasera", "lateral -X", "lateral +X" }) do
		local v = porCara[nombre] or { 0, 0 }
		total += v[1] + v[2]
		table.insert(textos, string.format("%s %d (%d abajo + %d arriba)", nombre, v[1] + v[2], v[1], v[2]))
	end
	informe.casa6Ventanas = total
	informe.casa6VentanasPorFachada = table.concat(textos, ", ")
	informe.casa6Puertas = nPuertas
	informe.casa6PiezasVentanasPuertas = nV + nP

	-- 4b) Columnas de piedra en las esquinas de la planta baja: desde el suelo hasta la viga del voladizo
	local columnas = Instance.new("Model")
	columnas.Name = "Columnas"
	columnas.Parent = casa
	local rpSuelo = RaycastParams.new()
	rpSuelo.FilterType = Enum.RaycastFilterType.Include
	rpSuelo.FilterDescendantsInstances = { workspace.Terrain }
	local nCol, holgura = 0, math.huge
	local yCol0, yCol1 = math.huge, -math.huge
	for _, a in ipairs(carasBajas) do
		if not a.frontal then
			continue
		end
		for _, b in ipairs(carasBajas) do
			if b.frontal then
				continue
			end
			local esq = esquinaDeCaras(a, b)
			if not esq then
				continue
			end
			local yMuro = math.min(a.origen.Y, b.origen.Y)
			local afuera = esq + (a.n + b.n) * 0.4
			local r = workspace:Raycast(Vector3.new(afuera.X, yMuro + 20, afuera.Z), Vector3.new(0, -60, 0), rpSuelo)
			local y0 = math.min(yMuro, if r then r.Position.Y else yMuro)
			local topeMuro = math.min(a.origen.Y + a.alto, b.origen.Y + b.alto)
			local y1 = if yViga < topeMuro + 0.5 and yViga > y0 + 6 then yViga else topeMuro
			local eje, mitad = pilastra(columnas, esq, a.n, b.n, y0, y1)
			nCol += 1
			yCol0, yCol1 = math.min(yCol0, y0), math.max(yCol1, y1)
			for _, c in ipairs({ a, b }) do
				local uc = (eje - c.origen):Dot(c.r)
				for _, h in ipairs(huecos[c]) do
					holgura = math.min(holgura, math.max(h[1] - (uc + mitad), (uc - mitad) - h[2]))
				end
			end
		end
	end
	if holgura < 0.3 then
		warn(string.format("[RetocarCasas] MedievalHouse_6: una columna queda a %.2f studs de una puerta/ventana", holgura))
	end
	informe.casa6Columnas = nCol
	informe.casa6PiezasColumnas = contarPartes(columnas)
	informe.casa6ColumnasAltura = string.format("y %.2f -> %.2f", yCol0, yCol1)
	informe.casa6ColumnasHolgura = holgura

	-- 5) Hastiales (triangulos de los extremos bajo el tejado): enlucido crema con pendolon, puente y jabalcones
	local vigasHastial = Instance.new("Model")
	vigasHastial.Name = "VigasHastial"
	vigasHastial.Parent = casa
	for _, hs in ipairs(hastiales) do
		for _, d in ipairs(hs.modelo:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Material = Enum.Material.Concrete
				d.Color = CREMA
			end
		end
		local a, b = hs.mn, hs.mx
		local planoX = (b.X - a.X) > (b.Z - a.Z)
		local ancho = if planoX then b.X - a.X else b.Z - a.Z
		local alto = b.Y - a.Y
		local c = (a + b) / 2
		local haciaFuera: Vector3
		local cara: number
		if planoX then
			local s = if c.Z > centroCasa.Z then 1 else -1
			haciaFuera = Vector3.new(0, 0, s)
			cara = if s > 0 then b.Z else a.Z
		else
			local s = if c.X > centroCasa.X then 1 else -1
			haciaFuera = Vector3.new(s, 0, 0)
			cara = if s > 0 then b.X else a.X
		end
		local eje = if planoX then Vector3.xAxis else Vector3.zAxis
		local function plano(v: Vector3): Vector3
			if planoX then
				return Vector3.new(v.X, v.Y, cara) + haciaFuera * 0.15
			end
			return Vector3.new(cara, v.Y, v.Z) + haciaFuera * 0.15
		end
		local base = Vector3.new(c.X, a.Y, c.Z)
		local function viga(nombre: string, desde: Vector3, hasta: Vector3, grosor: number)
			local pz = bloque(vigasHastial, nombre, Vector3.new(grosor, grosor, (hasta - desde).Magnitude), CFrame.lookAt((desde + hasta) / 2, hasta), VIGA, Enum.Material.WoodPlanks)
			pz.CastShadow = false
		end
		viga("Pendolon", plano(base + Vector3.new(0, 0.1, 0)), plano(base + Vector3.new(0, alto * 0.86, 0)), 0.45)
		local hP = alto * 0.42
		local anchoP = ancho * (1 - hP / alto) - 0.5
		viga("Puente", plano(base + Vector3.new(0, hP, 0) - eje * anchoP / 2), plano(base + Vector3.new(0, hP, 0) + eje * anchoP / 2), 0.45)
		for _, s in ipairs({ -1, 1 }) do
			viga("Jabalcon", plano(base + Vector3.new(0, 0.3, 0) + eje * s * anchoP * 0.42), plano(base + Vector3.new(0, hP, 0) + eje * s * 0.25), 0.35)
		end
	end
	informe.casa6Hastiales = #hastiales

	-- 6) Lo que queda de la casa original (faldones y vigas del voladizo): paleta de las demas casas
	for _, d in ipairs(casa:GetChildren()) do
		if d:IsA("BasePart") and (d.Material == Enum.Material.WoodPlanks or d.Material == Enum.Material.Wood) then
			d.Material = Enum.Material.WoodPlanks
			d.Color = if d.Position.Y > 24 and segundaMayor(d.Size) > 10 then TEJA else VIGA
		end
	end
	informe.casa6Partes = contarPartes(casa)
end

----------------------------------------------------------------------------------------------------
-- MedievalHouseWithStore
----------------------------------------------------------------------------------------------------

-- Cenefa de banderines (triangulos hacia abajo, rojo/blanco alternos) colgando del borde del toldo.
-- El toldo tiene faldones inclinados y una punta en el centro del frente, asi que la cenefa no va a una
-- altura fija: recibe la polilinea del borde inferior real de la lona (muestreada con rayos) y la sigue, con
-- un cordel entre los anclajes. Cada banderin son dos WedgePart en espejo; el WedgePart girado 180 grados en
-- Y local tiene el lado completo arriba y la punta abajo en su +Z local, que apunta al centro del banderin.
local function cenefa(padre: Instance, puntos: { Vector3 }, fuera: Vector3, indice0: number): (number, number)
	if #puntos < 2 then
		return 0, 0
	end
	local acumulado = { 0 }
	for i = 1, #puntos - 1 do
		acumulado[i + 1] = acumulado[i] + (puntos[i + 1] - puntos[i]).Magnitude
	end
	local total = acumulado[#puntos]
	if total < 0.5 then
		return 0, 0
	end
	local function puntoEn(s: number): Vector3
		for i = 1, #puntos - 1 do
			if s <= acumulado[i + 1] or i == #puntos - 1 then
				local t = math.clamp((s - acumulado[i]) / math.max(acumulado[i + 1] - acumulado[i], 1e-4), 0, 1)
				return puntos[i]:Lerp(puntos[i + 1], t)
			end
		end
		return puntos[#puntos]
	end
	local n = math.max(1, math.floor(total / 1.6 + 0.5))
	local paso = total / n
	local anclas = {}
	for i = 0, n do
		anclas[i] = puntoEn(paso * i) + fuera * 0.07
	end
	local cuerdas = 0
	for i = 0, n - 1 do
		local d = anclas[i + 1] - anclas[i]
		if d.Magnitude > 0.08 then
			bloque(padre, "Cuerda", Vector3.new(0.1, 0.1, d.Magnitude), CFrame.lookAt((anclas[i] + anclas[i + 1]) / 2, anclas[i + 1]), CUERDA, Enum.Material.Fabric)
			cuerdas += 1
		end
	end
	local alto = 0.9
	for i = 0, n - 1 do
		local a, b = anclas[i], anclas[i + 1]
		local d = b - a
		local e = d.Unit
		local medio = (a + b) / 2
		local color = if (i + indice0) % 2 == 0 then ROJO else BLANCO
		for _, s in ipairs({ -1, 1 }) do
			local pos = medio + e * s * d.Magnitude / 4 - Vector3.new(0, alto / 2 + 0.06, 0)
			local vy = Vector3.new(0, -1, 0)
			local vz = -e * s
			local vx = vy:Cross(vz)
			local w = bloque(padre, "Banderin", Vector3.new(0.08, alto, d.Magnitude / 2), CFrame.fromMatrix(pos, vx, vy, vz), color, Enum.Material.Fabric, false, "WedgePart")
			w.CastShadow = false
		end
	end
	return n, cuerdas
end

local function retocarTienda(informe)
	local tienda = prepararCasa("MedievalHouseWithStore")
	local mnT, mxT = cajaMundo(tienda)

	local telas = {}
	local postes = {}
	local quitar = {}
	local n = { paredes = 0, vigas = 0, ventanas = 0, barrotes = 0 }
	for _, d in ipairs(tienda:GetDescendants()) do
		if not d:IsA("BasePart") then
			continue
		end
		local m, c = d.Material, d.Color
		if m == Enum.Material.Fabric then
			table.insert(telas, d)
			d.Color = if c.G < 0.5 then ROJO else BLANCO
		elseif m == Enum.Material.Wood and parecido(c, 255, 204, 153) then
			d.Material = Enum.Material.Concrete
			d.Color = CREMA
			n.paredes += 1
		elseif m == Enum.Material.Wood then
			d.Material = Enum.Material.WoodPlanks
			if d.Position.Y > 24 and segundaMayor(d.Size) > 10 then
				d.Color = TEJADO_TIENDA
			else
				d.Color = VIGA
			end
			n.vigas += 1
			if d.Size.Y > 10 and d.Position.Y < 9 then
				table.insert(postes, d) -- postes del toldo (los de la casa empiezan mas arriba)
			end
		elseif m == Enum.Material.Glass then
			d.Material = Enum.Material.Neon
			d.Color = LUZ_VENTANA
			d.Transparency = TRANSPARENCIA_VENTANA
			n.ventanas += 1
		elseif m == Enum.Material.Plastic and parecido(c, 248, 248, 248) then
			d.Material = Enum.Material.WoodPlanks
			d.Color = VIGA_OSCURA
			n.barrotes += 1
		elseif m == Enum.Material.Cobblestone and d.Size.Y < 0.5 then
			table.insert(quitar, d) -- suelo de piedra del tenderete
		end
	end
	for _, d in ipairs(quitar) do
		d:Destroy()
	end
	informe.tienda = string.format("paredes %d, vigas %d, cristales %d, barrotes %d, suelo quitado %d", n.paredes, n.vigas, n.ventanas, n.barrotes, #quitar)
	assert(#telas > 0 and #postes >= 2, "MedievalHouseWithStore: no encuentro el toldo o sus postes")

	local puesto = Instance.new("Model")
	puesto.Name = "PuestoMercado"
	puesto.Parent = tienda

	-- Toldo: caja de la lona. El frente (abierto a la calle) es el lado del toldo opuesto a la casa.
	local mnL, mxL = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, t in ipairs(telas) do
		local a, b = cajaMundo(t)
		mnL, mxL = mnL:Min(a), mxL:Max(b)
	end
	local frenteZ = if (mnL.Z + mxL.Z) / 2 > (mnT.Z + mxT.Z) / 2 then 1 else -1
	local zFrente = if frenteZ > 0 then mxL.Z else mnL.Z
	local zFondo = if frenteZ > 0 then mnL.Z else mxL.Z
	local yBorde = mnL.Y + 0.15
	-- Borde inferior real de la lona: se lanza un rayo hacia arriba contra las telas a lo largo de cada lado
	-- (la lona tiene faldones en 45 grados y una punta en el frente, por eso el borde no esta a una altura fija)
	local paramsLona = RaycastParams.new()
	paramsLona.FilterType = Enum.RaycastFilterType.Include
	paramsLona.FilterDescendantsInstances = telas
	local function bordeLona(a: Vector3, b: Vector3, dentro: Vector3): { Vector3 }
		local puntos = {}
		local n = math.max(2, math.ceil((b - a).Magnitude / 0.6))
		for i = 0, n do
			local u = a:Lerp(b, i / n)
			local p = u + dentro * 0.06
			local r = workspace:Raycast(Vector3.new(p.X, mnL.Y - 3, p.Z), Vector3.new(0, 12, 0), paramsLona)
			if r then
				-- 5 cm por encima del canto: el banderin queda montado sobre la lona (sin rendijas de aire)
				table.insert(puntos, Vector3.new(u.X, r.Position.Y + 0.05, u.Z))
			end
		end
		return puntos
	end
	local esquinaI = Vector3.new(mnL.X, 0, zFrente)
	local esquinaD = Vector3.new(mxL.X, 0, zFrente)
	local nb, nc = cenefa(puesto, bordeLona(esquinaI, esquinaD, Vector3.new(0, 0, -frenteZ)), Vector3.new(0, 0, frenteZ), 0)
	local n2, c2 = cenefa(puesto, bordeLona(esquinaI, Vector3.new(mnL.X, 0, zFondo), Vector3.xAxis), -Vector3.xAxis, 1)
	local n3, c3 = cenefa(puesto, bordeLona(esquinaD, Vector3.new(mxL.X, 0, zFondo), -Vector3.xAxis), Vector3.xAxis, 1)
	informe.banderines = nb + n2 + n3
	informe.cuerda = nc + c2 + c3

	-- Dintel entre los dos postes delanteros (solo los que estan bajo el toldo)
	for i = #postes, 1, -1 do
		local p = postes[i].Position
		if p.X < mnL.X - 1 or p.X > mxL.X + 1 or p.Z < mnL.Z - 1 or p.Z > mxL.Z + 1 then
			table.remove(postes, i)
		end
	end
	assert(#postes >= 2, "MedievalHouseWithStore: no encuentro los postes del toldo")
	table.sort(postes, function(a, b)
		return a.Position.X < b.Position.X
	end)
	local pI, pD = postes[1], postes[#postes]
	local yDintel = math.min(yBorde - 0.6, pI.Position.Y + pI.Size.Y / 2 - 0.5)
	local dI = Vector3.new(pI.Position.X, yDintel, pI.Position.Z)
	local dD = Vector3.new(pD.Position.X, yDintel, pD.Position.Z)
	bloque(puesto, "Dintel", Vector3.new(0.55, 0.55, (dD - dI).Magnitude + 0.5), CFrame.lookAt((dI + dD) / 2, dD), VIGA, Enum.Material.WoodPlanks, true)

	-- Suelo bajo el puesto
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local cx = (pI.Position.X + pD.Position.X) / 2
	local cz = pI.Position.Z - frenteZ * 2.8 -- mostrador un poco por detras de la linea de postes
	local r = workspace:Raycast(Vector3.new(cx, 30, cz), Vector3.new(0, -60, 0), rp)
	local suelo = if r then r.Position.Y else 0

	-- Marco local del puesto: X a lo largo del mostrador, +Z hacia la calle
	local marco = CFrame.lookAt(Vector3.new(cx, suelo, cz), Vector3.new(cx, suelo, cz) - Vector3.new(0, 0, frenteZ))
	-- (lookAt mira a -Z: asi el +Z local queda hacia la calle)
	local function L(x: number, y: number, z: number): CFrame
		return marco * CFrame.new(x, y, z)
	end
	local function P(x: number, y: number, z: number): Vector3
		return marco:PointToWorldSpace(Vector3.new(x, y, z))
	end

	-- Mostrador. Se construye con las medidas de siempre y despues se escala (con el genero de encima) alrededor
	-- del centro de su base, a ras de suelo: la base sigue en el suelo y el genero queda sobre el tablero nuevo.
	local LARGO, ALTO, FONDO = 18, 3.2, 2.8
	local ESCALA_MOSTRADOR = 0.8
	local mostrador = Instance.new("Model")
	mostrador.Name = "Mostrador"
	mostrador.Parent = puesto
	bloque(mostrador, "Tablero", Vector3.new(LARGO, 0.35, FONDO), L(0, ALTO, 0), MADERA_PUESTO, Enum.Material.WoodPlanks, true)
	bloque(mostrador, "Frontal", Vector3.new(LARGO - 0.3, ALTO - 0.2, 0.25), L(0, (ALTO - 0.2) / 2, FONDO / 2 - 0.25), MADERA_PUESTO, Enum.Material.WoodPlanks, true)
	for i = 0, 6 do
		local x = -LARGO / 2 + 0.6 + i * (LARGO - 1.2) / 6
		bloque(mostrador, "Liston", Vector3.new(0.4, ALTO - 0.25, 0.12), L(x, (ALTO - 0.25) / 2, FONDO / 2 - 0.08), VIGA, Enum.Material.WoodPlanks)
	end
	bloque(mostrador, "Zocalo", Vector3.new(LARGO, 0.3, FONDO - 0.2), L(0, 0.15, 0), VIGA, Enum.Material.WoodPlanks, true)
	bloque(mostrador, "Balda", Vector3.new(LARGO - 0.6, 0.22, FONDO - 0.6), L(0, 1.3, -0.1), MADERA_PUESTO, Enum.Material.WoodPlanks)
	for _, s in ipairs({ -1, 1 }) do
		bloque(mostrador, "Lateral", Vector3.new(0.3, ALTO - 0.2, FONDO), L(s * (LARGO / 2 - 0.15), (ALTO - 0.2) / 2, 0), VIGA, Enum.Material.WoodPlanks, true)
	end

	-- Mercancia sobre el tablero
	local yTab = ALTO + 0.175
	local genero = Instance.new("Model")
	genero.Name = "Genero"
	genero.Parent = puesto
	local function caja(x: number, color: Color3, diam: number, nx: number, nz: number, nombre: string)
		local c = bloque(genero, "Caja" .. nombre, Vector3.new(2.3, 0.75, 1.8), L(x, yTab + 0.375, 0), MADERA_CAJA, Enum.Material.WoodPlanks)
		c.CanCollide = false
		local paso = math.min(2.0 / nx, 1.5 / nz)
		for i = 0, nx - 1 do
			for j = 0, nz - 1 do
				local px = x + (i - (nx - 1) / 2) * paso
				local pz = (j - (nz - 1) / 2) * paso
				local varia = ((i * 7 + j * 3) % 5) / 40 -- tonos un poco distintos
				bola(genero, nombre, diam, P(px, yTab + 0.75 + diam * 0.2, pz), color:Lerp(Color3.new(0, 0, 0), varia))
			end
		end
	end
	caja(-7.4, Color3.fromRGB(176, 28, 30), 0.58, 3, 2, "Manzana")
	caja(-4.8, Color3.fromRGB(226, 128, 30), 0.6, 3, 2, "Naranja")
	caja(-2.2, Color3.fromRGB(96, 150, 58), 0.78, 2, 2, "Col")
	-- cesta de pan
	bloque(genero, "Cesta", Vector3.new(2.2, 0.5, 1.6), L(0.5, yTab + 0.25, 0), Color3.fromRGB(184, 146, 88), Enum.Material.Fabric)
	for i, dx in ipairs({ -0.6, 0, 0.6 }) do
		-- hogazas alargadas, tumbadas a lo largo del mostrador (de frente se ven alargadas, no redondas)
		ovoide(genero, "Pan", Vector3.new(1.0, 0.48, 0.55), L(0.5 + dx * 0.9, yTab + 0.6, (i - 2) * 0.42) * CFrame.Angles(0, 0.2 * (i - 2), 0), Color3.fromRGB(150, 92, 44), Enum.Material.SmoothPlastic)
	end
	-- quesos
	local QUESO = Color3.fromRGB(226, 186, 72)
	cilindro(genero, "Queso", 0.45, 1.2, P(3.1, yTab, 0.1), QUESO, Enum.Material.SmoothPlastic)
	cilindro(genero, "Queso", 0.45, 1.1, P(3.15, yTab + 0.45, 0.1), QUESO, Enum.Material.SmoothPlastic)
	cilindro(genero, "Queso", 0.42, 1.0, P(4.4, yTab, -0.3), QUESO:Lerp(Color3.new(1, 1, 1), 0.15), Enum.Material.SmoothPlastic)
	-- tinajas de barro
	local BARRO = Color3.fromRGB(122, 72, 48)
	for i, x in ipairs({ 5.8, 6.6, 7.4, 8.1 }) do
		local alto = if i % 2 == 0 then 0.95 else 1.15
		cilindro(genero, "Tinaja", alto, 0.62, P(x, yTab, if i % 2 == 0 then 0.35 else -0.25), BARRO, Enum.Material.Slate)
		cilindro(genero, "Tapon", 0.14, 0.4, P(x, yTab + alto, if i % 2 == 0 then 0.35 else -0.25), Color3.fromRGB(120, 88, 60), Enum.Material.Wood)
	end

	-- Escala 0.8 del mostrador y su genero alrededor del centro de la base (marco, a la cota del suelo)
	local function escalar(modelo: Model, pivote: CFrame, k: number)
		for _, d in ipairs(modelo:GetDescendants()) do
			if d:IsA("BasePart") then
				local rel = pivote:ToObjectSpace(d.CFrame)
				d.Size *= k
				d.CFrame = pivote * (rel.Rotation + rel.Position * k)
			end
		end
		modelo.WorldPivot = pivote
	end
	escalar(mostrador, marco, ESCALA_MOSTRADOR)
	escalar(genero, marco, ESCALA_MOSTRADOR)
	local largoM, fondoM = LARGO * ESCALA_MOSTRADOR, FONDO * ESCALA_MOSTRADOR
	local tableroY = (ALTO + 0.175) * ESCALA_MOSTRADOR -- cara de arriba del tablero sobre el suelo
	local mnMo = cajaMundo(mostrador)
	local tablero = mostrador:FindFirstChild("Tablero") :: BasePart
	local topeTablero = tablero.Position.Y + tablero.Size.Y / 2
	local mnGe = Vector3.one * math.huge
	for _, d in ipairs(genero:GetChildren()) do
		if d:IsA("BasePart") and (d.Name:sub(1, 4) == "Caja" or d.Name == "Cesta" or d.Name == "Queso" or d.Name == "Tinaja") then
			mnGe = mnGe:Min((cajaMundo(d))) -- piezas que apoyan directamente en el tablero
		end
	end
	informe.mostrador = string.format(
		"escala %.2f (largo %.2f, alto del tablero %.2f, fondo %.2f; antes %.0f / %.2f / %.2f); base a %+.3f del suelo; genero apoyado a %+.3f del tablero",
		ESCALA_MOSTRADOR, largoM, tableroY, fondoM, LARGO, ALTO + 0.175, FONDO, mnMo.Y - suelo, mnGe.Y - topeTablero
	)

	-- Toneles a los lados del mostrador (tamano de siempre, arrimados a los extremos del mostrador escalado)
	local TONEL = Color3.fromRGB(122, 84, 52)
	local ARO = Color3.fromRGB(58, 56, 56)
	local xTonel = largoM / 2 + 1.35
	for _, s in ipairs({ -1, 1 }) do
		local base = P(s * xTonel, 0, 0.2)
		cilindro(puesto, "Tonel", 2.6, 1.9, base, TONEL, Enum.Material.WoodPlanks, true)
		for _, y in ipairs({ 0.45, 2.0 }) do
			cilindro(puesto, "Aro", 0.16, 1.98, base + Vector3.new(0, y, 0), ARO, Enum.Material.Metal)
		end
		cilindro(puesto, "Tapa", 0.08, 1.7, base + Vector3.new(0, 2.6, 0), TONEL:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.WoodPlanks)
	end
	-- manzanas sobre un tonel (fuera del modelo escalado: el tonel no cambia de tamano)
	local generoTonel = Instance.new("Model")
	generoTonel.Name = "GeneroTonel"
	generoTonel.Parent = puesto
	for i = 0, 3 do
		bola(generoTonel, "Manzana", 0.55, P(-xTonel + (i % 2 - 0.5) * 0.6, 2.95, (math.floor(i / 2) - 0.5) * 0.6 + 0.2), Color3.fromRGB(176, 28, 30))
	end

	-- Sacos de grano detras del mostrador y cajas apiladas junto a la pared
	local SACO = Color3.fromRGB(196, 170, 124)
	for i, x in ipairs({ -6.0, -4.7, 5.6 }) do
		local base = P(x, 0, -2.6 - (i % 2) * 0.4)
		ovoide(puesto, "Saco", Vector3.new(1.3, 1.8, 1.15), CFrame.new(base + Vector3.new(0, 0.85, 0)) * marco.Rotation, SACO, Enum.Material.Fabric)
		cilindro(puesto, "Atadura", 0.22, 0.42, base + Vector3.new(0, 1.6, 0), SACO:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Fabric)
	end
	local fondoLibre = math.abs(zFondo - cz) - 1.6 -- hasta la pared de la casa
	bloque(puesto, "CajaApilada", Vector3.new(2.2, 1.6, 2.0), L(7.2, 0.8, -fondoLibre), MADERA_CAJA, Enum.Material.WoodPlanks, true)
	bloque(puesto, "CajaApilada", Vector3.new(1.9, 1.4, 1.8), L(7.0, 2.3, -fondoLibre) * CFrame.Angles(0, 0.25, 0), MADERA_CAJA:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.WoodPlanks, true)
	-- taburete del tendero (a un lado: el centro, detras del mostrador, es el sitio del NPC)
	cilindro(puesto, "Taburete", 1.9, 1.1, P(3.0, 0, -2.5), MADERA_PUESTO, Enum.Material.WoodPlanks, true)

	-- Punto del Comerciante Clandestino: detras del mostrador (lado de la casa), centrado, a DIST_NPC del borde
	-- trasero del tablero; Y = suelo donde pisa y LookVector (-Z) hacia la calle.
	-- Lo lee ModeloComercianteClandestino.punto(tienda) (FindFirstChild recursivo).
	local NPC_ANCHO, NPC_FONDO, NPC_ALTO = 2.2, 1.4, 5.4
	local DIST_NPC = 1.8
	local bordeTrasero = fondoM / 2
	local zNPC = -(bordeTrasero + DIST_NPC)
	local pNPC = P(0, 0, zNPC)
	local rNPC = workspace:Raycast(Vector3.new(pNPC.X, suelo + 30, pNPC.Z), Vector3.new(0, -60, 0), rp)
	local sueloNPC = if rNPC then rNPC.Position.Y else suelo
	local posNPC = Vector3.new(pNPC.X, sueloNPC, pNPC.Z)
	local alCalle = marco:VectorToWorldSpace(Vector3.zAxis) -- +Z local del puesto = calle
	local haciaCasa = -alCalle
	local marca = bloque(puesto, "PuntoComercianteClandestino", Vector3.one, CFrame.lookAt(posNPC, posNPC + alCalle), BLANCO, Enum.Material.SmoothPlastic)
	marca.Transparency = 1
	marca.CanCollide = false
	marca.CanQuery = false
	marca.CanTouch = false
	marca.CastShadow = false

	-- Comprobacion con numeros: hueco entre el mostrador y el muro de la casa, holgura del NPC y obstaculos
	local sinPuesto = { puesto, workspace.Terrain } :: { Instance }
	for _, t in ipairs(telas) do
		table.insert(sinPuesto, t)
	end
	local rpMuro = RaycastParams.new()
	rpMuro.FilterType = Enum.RaycastFilterType.Exclude
	rpMuro.FilterDescendantsInstances = sinPuesto
	local distMuro = math.huge
	for _, x in ipairs({ -NPC_ANCHO / 2, 0, NPC_ANCHO / 2 }) do
		for _, y in ipairs({ 0.5, 2.5, 4.5 }) do
			local o = P(x, y, -bordeTrasero)
			local rMuro = workspace:Raycast(o, haciaCasa * 40, rpMuro)
			distMuro = math.min(distMuro, if rMuro then rMuro.Distance else 40)
		end
	end
	local hueco = distMuro -- del borde trasero del tablero al muro de la casa
	local libreDelante = DIST_NPC - NPC_FONDO / 2
	local libreDetras = hueco - DIST_NPC - NPC_FONDO / 2
	-- a los lados: rayos desde el centro del NPC contra todo lo que no sea suelo ni la propia marca
	local rpLado = RaycastParams.new()
	rpLado.FilterType = Enum.RaycastFilterType.Exclude
	rpLado.FilterDescendantsInstances = { workspace.Terrain, marca }
	local lados = {}
	for i, s in ipairs({ -1, 1 }) do
		local d = 10
		for _, y in ipairs({ 0.3, 1.0, 2.5, 4.5 }) do
			local rLado = workspace:Raycast(posNPC + Vector3.new(0, y, 0), marco.RightVector * s * 10, rpLado)
			if rLado then
				d = math.min(d, rLado.Distance)
			end
		end
		lados[i] = d - NPC_ANCHO / 2
	end
	-- caja del NPC (2.2 x 5.4 x 1.4 desde 0.2 sobre el suelo): no debe tocar nada con CanQuery
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { workspace.Terrain, marca }
	local solapes = {}
	local cajaNPC = marca.CFrame + Vector3.new(0, 0.2 + NPC_ALTO / 2, 0)
	for _, p in ipairs(workspace:GetPartBoundsInBox(cajaNPC, Vector3.new(NPC_ANCHO, NPC_ALTO, NPC_FONDO), op)) do
		table.insert(solapes, p.Name)
	end
	-- el mismo rayo que usa ModeloComercianteClandestino.sueloEn (desde 6 studs por encima, sin la marca)
	local rpEn = RaycastParams.new()
	rpEn.FilterType = Enum.RaycastFilterType.Exclude
	rpEn.FilterDescendantsInstances = { marca }
	local rEn = workspace:Raycast(posNPC + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), rpEn)
	local cabe = libreDelante > 0.3 and libreDetras > 0.3 and lados[1] > 0.2 and lados[2] > 0.2 and #solapes == 0
	informe.npc = string.format(
		"PuntoComercianteClandestino en (%.2f, %.2f, %.2f), LookVector (%.2f, %.2f, %.2f) hacia la calle; hueco tablero-muro %.2f studs; NPC %.1f x %.1f a %.1f del tablero: libre %.2f delante, %.2f detras, %.2f / %.2f a los lados; solapes: %s; sueloEn -> %s a %+.3f; %s",
		posNPC.X, posNPC.Y, posNPC.Z, alCalle.X, alCalle.Y, alCalle.Z, hueco, NPC_ANCHO, NPC_FONDO, DIST_NPC,
		libreDelante, libreDetras, lados[1], lados[2],
		if #solapes == 0 then "ninguno" else table.concat(solapes, ", "),
		if rEn then rEn.Instance.Name else "nada", (if rEn then rEn.Position.Y else posNPC.Y) - sueloNPC,
		if cabe then "CABE" else "NO CABE"
	)
	if not cabe then
		warn("[RetocarCasas] El NPC no cabe bien detras del mostrador: " .. informe.npc)
	end

	informe.puestoPartes = contarPartes(puesto)
end

function RetocarCasas.aplicar()
	local informe = {}
	local grabacion = ChangeHistoryService:TryBeginRecording("RetocarCasas")
	local ok, err = pcall(function()
		retocarCasa6(informe)
		retocarTienda(informe)
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[RetocarCasas] " .. tostring(err), 0)
	end
	local i = informe
	print("[RetocarCasas] ---------------- Resumen ----------------")
	print(string.format("MedievalHouse_6: %d piezas (interior quitado %d, fachada vieja quitada %d, %d hastiales; %d piezas en puertas y ventanas)", i.casa6Partes, i.casa6Interior, i.casa6FachadaVieja, i.casa6Hastiales, i.casa6PiezasVentanasPuertas))
	print(string.format("  Ventanas: %d -> %s", i.casa6Ventanas, i.casa6VentanasPorFachada))
	print(string.format("  Puertas: %d (arco de piedra en la delantera); fachada trasera lisa, sin puerta ni ventanas", i.casa6Puertas))
	print(string.format("  Columnas de piedra: %d (%d piezas), %s, holgura minima con puertas/ventanas %.2f studs", i.casa6Columnas, i.casa6PiezasColumnas, i.casa6ColumnasAltura, i.casa6ColumnasHolgura))
	print("MedievalHouseWithStore: " .. i.tienda)
	print("  Mostrador: " .. i.mostrador)
	print(string.format("  Puesto: %d piezas, %d banderines, %d tramos de cuerda", i.puestoPartes, i.banderines, i.cuerda))
	print("  NPC: " .. i.npc)
	return informe
end

return RetocarCasas
