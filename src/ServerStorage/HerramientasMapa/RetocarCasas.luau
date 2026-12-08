--[[
	RetocarCasas (2026-12-08) - herramienta de mapa (Command Bar, modo Edit):
		loadstring(game.ServerStorage.HerramientasMapa.RetocarCasas.Source)().aplicar()

	MedievalHouse_6
		- Sin interior: muebles, escaleras, entreplanta, vigas y suelo del piso de arriba, luces y lena fuera
		  (se quedan el suelo de la planta baja, el tejado y los hastiales).
		- Fachada rehecha y simetrica: muros macizos (ladrillo abajo, enlucido crema arriba), puerta en arco de
		  piedra al centro delante y detras, y las mismas ventanas amarillas con rejilla de rombos repartidas por
		  las cuatro caras. Entramado del piso alto ligero: esquineros, solera, carrera, antepecho y montantes.
	MedievalHouseWithStore
		- Paredes de enlucido crema, vigas marron, ventanas amarillas con barrotes oscuros.
		- Tenderete: lona roja y blanca mas viva, dintel entre los postes, sin el suelo de piedra y con un puesto
		  de mercado (mostrador con fruta, pan, quesos y tinajas, toneles y sacos). La cenefa de banderines cuelga
		  de una cuerda que sigue el borde inferior real de la lona (faldones en 45 grados y punta del frente).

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
local function entramado(padre: Instance, c: Cara, ventanasU: { number }, w: number, h: number, vVentana: number)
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
	if not hayCentral then
		viga("Montante", 0, H / 2, 0.5, H - 1.2)
	end
	for _, s in ipairs({ -1, 1 }) do
		barraCara(padre, "Jabalcon", c, s * (L / 2 - 0.6), vAntepecho + 0.2, s * (extremo + 0.25), H - 0.6, d, 0.42, 0.3, VIGA, Enum.Material.WoodPlanks)
	end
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

	-- 4) Composicion simetrica. Delante y detras (muros en Z): puerta en arco al centro y dos ventanas en la
	-- planta baja, tres ventanas arriba. Laterales: dos ventanas abajo y dos arriba.
	local W, Hv = 3.0, 4.0
	local nV, nP = 0, 0
	for _, c in ipairs(carasBajas) do
		local vV = 6.4
		if c.frontal then
			nP += puertaArco(fachadas, c, 0)
			for _, s in ipairs({ -1, 1 }) do
				nV += ventana(fachadas, c, s * 7.2, vV, W, Hv, true)
			end
		else
			for _, s in ipairs({ -1, 1 }) do
				nV += ventana(fachadas, c, s * 6.5, vV, W, Hv, true)
			end
		end
	end
	for _, c in ipairs(carasAltas) do
		local vV = c.alto / 2 + 0.35
		local us = if c.frontal then { -7, 0, 7 } else { -6.5, 6.5 }
		for _, uw in ipairs(us) do
			nV += ventana(fachadas, c, uw, vV, W, Hv, false)
		end
		entramado(fachadas, c, us, W, Hv, vV)
	end
	informe.casa6Ventanas = 2 * (2 + 3) + 2 * (2 + 2)
	informe.casa6PiezasVentanasPuertas = nV + nP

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

	-- Mostrador
	local LARGO, ALTO, FONDO = 18, 3.2, 2.8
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

	-- Toneles a los lados del mostrador
	local TONEL = Color3.fromRGB(122, 84, 52)
	local ARO = Color3.fromRGB(58, 56, 56)
	for _, s in ipairs({ -1, 1 }) do
		local base = P(s * (LARGO / 2 + 1.35), 0, 0.2)
		cilindro(puesto, "Tonel", 2.6, 1.9, base, TONEL, Enum.Material.WoodPlanks, true)
		for _, y in ipairs({ 0.45, 2.0 }) do
			cilindro(puesto, "Aro", 0.16, 1.98, base + Vector3.new(0, y, 0), ARO, Enum.Material.Metal)
		end
		cilindro(puesto, "Tapa", 0.08, 1.7, base + Vector3.new(0, 2.6, 0), TONEL:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.WoodPlanks)
	end
	-- manzanas sobre un tonel
	for i = 0, 3 do
		bola(genero, "Manzana", 0.55, P(-(LARGO / 2 + 1.35) + (i % 2 - 0.5) * 0.6, 2.95, (math.floor(i / 2) - 0.5) * 0.6 + 0.2), Color3.fromRGB(176, 28, 30))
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
	-- taburete del tendero
	cilindro(puesto, "Taburete", 1.9, 1.1, P(0, 0, -2.4), MADERA_PUESTO, Enum.Material.WoodPlanks, true)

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
	return informe
end

return RetocarCasas
