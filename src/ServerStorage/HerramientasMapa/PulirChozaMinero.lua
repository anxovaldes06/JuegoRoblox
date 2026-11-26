--!strict
--[[
PulirChozaMinero: corrige la geometria de Workspace.CasaMinero (Choza del Minero) y de su carrito.
Ejecutar en modo Edit desde la Command Bar:
  _G.MODO_PULIR_CHOZA = "previsualizar"  -- opcional: "analizar" | "previsualizar" | "limpiar" | "aplicar"
  loadstring(game.ServerStorage.HerramientasMapa.PulirChozaMinero.Source)()
Sin _G.MODO_PULIR_CHOZA se usa "aplicar". "aplicar" se puede deshacer con Ctrl+Z y no se repite
(atributo PulidoChozaMinero en el modelo).

POR QUE EDITA MALLAS
  La choza es una importacion con UNA MeshPart por material (Madera, MaderaOscura, Hierro, Acero,
  Cristal, Carbon...): las ruedas, los postes, las ventanas y las herramientas son trozos de esas
  mallas, no piezas sueltas. Para moverlos se cargan las mallas con EditableMesh, se separan en sus
  componentes conectados (cada objeto), se editan los vertices y, en modo "aplicar", se publican como
  assets de malla nuevos (AssetService:CreateAssetAsync) y se aplican a las mismas MeshPart con
  ApplyMesh. Los assets originales no se modifican.

QUE CORRIGE (medido en Studio el 2026-11-26)
  1. Vigas atravesando ventanas: los postes van cada 30 grados sobre la elipse del muro y las 4
     ventanas (cristal + aro + cruz) estaban justo en 4 de ellos (a 0.4-0.9 studs del centro del
     cristal). Cada ventana se lleva al punto medio entre su poste y el poste lateral (+-90 grados),
     orientada segun la cara del muro y reducida a ESCALA_VENTANAS para que el aro no toque los postes.
  2. Z-fighting cristal/aro (7.7 studs2 de caras coplanarias): el cristal se separa SEPARACION_ZFIGHT
     de cada cara del aro (tambien en el ventanuco del tejado). Farol: el cristal (LuzFaroles) era
     coplanario con su armazon de hierro; se reduce un 3 %.
  3. Carrito minero: las 4 ruedas (malla Carbon) estaban asimetricas (1.95 / 1.55 studs del eje),
     fuera de los railes (+-1.2) y hundidas 0.2 en ellos, y el chasis girado 11 grados respecto a la
     via. El chasis y su carga se alinean con la via; las ruedas quedan simetricas sobre cada rail,
     a la misma altura, apoyadas en la cara superior del rail y con el eje perpendicular a la via.
  4. Via enterrada: las 9 traviesas quedaban bajo la losa de la parcela y la cara superior de los
     railes a 0.01 studs de ella (Z-fighting). La via, el carrito y las ruedas suben lo necesario
     para que las traviesas apoyen en la losa.
  5. Objetos atravesando superficies: la pala (hoja de Acero, mango de Madera y empunadura) se
     clavaba en el poste junto a la puerta: se aparta hasta dejar HOLGURA studs.
     Se comprueba ademas que ningun objeto penetra en el muro de yeso (no habia ninguno).
     Las piedras del cimiento que abrazan el pie de los postes son decoracion intencionada.
  6. Texturas: no hay Texture/Decal/SurfaceAppearance; cada malla usa una textura en mosaico
     (TextureID). Ninguna cara invertida. El canto de la puerta redonda (PuertaVerde) tenia las UV
     estiradas (anisotropia > 3 en 36 caras): se reproyectan en caja con la densidad media de la
     puerta. Materiales fisicos coherentes (sonido de pasos, densidad): MATERIALES.
]]

-------------------------------------------------------------------------------
local VERSION = 1
local ESCALA_VENTANAS = 0.88
local SEPARACION_ZFIGHT = 0.02
local HUNDIR_TRAVIESAS = 0.04 -- studs que las traviesas quedan dentro de la losa
local HOLGURA = 0.05
local REDUCCION_FAROL = 0.97
local ANISOTROPIA_MAXIMA = 3
local MATERIALES: { [string]: Enum.Material } = {
	Yeso = Enum.Material.Plaster,
	Madera = Enum.Material.Wood,
	MaderaOscura = Enum.Material.Wood,
	PuertaVerde = Enum.Material.Wood,
	Piedra = Enum.Material.Slate,
	PiedraOscura = Enum.Material.Slate,
	Roca = Enum.Material.Rock,
	Ladrillo = Enum.Material.Brick,
	Hierro = Enum.Material.Metal,
	Acero = Enum.Material.Metal,
	Oro = Enum.Material.Metal,
	Carbon = Enum.Material.Basalt,
	Musgo = Enum.Material.Fabric,
	TNT = Enum.Material.Wood,
}
-------------------------------------------------------------------------------

local AssetService = game:GetService("AssetService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Workspace = game:GetService("Workspace")

local modoGlobal = (_G :: any).MODO_PULIR_CHOZA
local MODO: string = if type(modoGlobal) == "string" then modoGlobal else "aplicar"
;(_G :: any).MODO_PULIR_CHOZA = nil

local choza = Workspace:FindFirstChild("CasaMinero")
if not choza or not choza:IsA("Model") then
	warn("[PulirChozaMinero] No existe Workspace.CasaMinero")
	return "sin choza"
end
local modeloChoza = choza :: Model
local informe: { string } = {}
local function anotar(texto: string)
	table.insert(informe, texto)
end

-- ============================================================================
-- LIMPIAR PREVISUALIZACION
-- ============================================================================
local function limpiarVista()
	local carpeta = Workspace:FindFirstChild("VistaPreviaChozaMinero")
	if carpeta then
		carpeta:Destroy()
	end
	for _, d in ipairs(modeloChoza:GetDescendants()) do
		if d:IsA("BasePart") then
			local t = d:GetAttribute("TransparenciaAntesVista")
			if type(t) == "number" then
				d.Transparency = t
				d:SetAttribute("TransparenciaAntesVista", nil)
			end
		end
	end
end

if MODO == "limpiar" then
	limpiarVista()
	return "vista previa eliminada"
end
limpiarVista()

if MODO == "aplicar" and modeloChoza:GetAttribute("PulidoChozaMinero") == VERSION then
	return "[PulirChozaMinero] ya aplicado (version " .. VERSION .. "); no se repite"
end

-- ============================================================================
-- MALLAS Y COMPONENTES
-- ============================================================================
type Comp = {
	nombreMalla: string,
	verts: { number },
	normales: { number },
	caras: { number },
	centro: Vector3,
	mn: Vector3,
	mx: Vector3,
	tam: Vector3,
	usado: boolean,
}

type Malla = {
	nombre: string,
	parte: MeshPart,
	em: EditableMesh,
	centro: Vector3, -- centro de la caja de la malla original (espacio de malla)
	comps: { Comp },
	editada: boolean,
}

local mallas: { [string]: Malla } = {}

local function mundo(m: Malla, p: Vector3): Vector3
	return m.parte.CFrame:PointToWorldSpace(p - m.centro)
end

local function aMalla(m: Malla, w: Vector3): Vector3
	return m.parte.CFrame:PointToObjectSpace(w) + m.centro
end

local function cargar(nombre: string): Malla?
	local parte = modeloChoza:FindFirstChild(nombre, true)
	if not parte or not parte:IsA("MeshPart") then
		warn("[PulirChozaMinero] falta la malla " .. nombre)
		return nil
	end
	local em = AssetService:CreateEditableMeshAsync(Content.fromUri(parte.MeshId), { FixedSize = false })
	local vmin = Vector3.new(math.huge, math.huge, math.huge)
	local vmax = -vmin
	local pos: { [number]: Vector3 } = {}
	for _, v in ipairs(em:GetVertices()) do
		local p = em:GetPosition(v)
		pos[v] = p
		vmin = vmin:Min(p)
		vmax = vmax:Max(p)
	end
	local m: Malla = { nombre = nombre, parte = parte, em = em, centro = (vmin + vmax) / 2, comps = {}, editada = false }

	-- Componentes conectados (los vertices duplicados por costuras se unen por posicion)
	local padre: { [number]: number } = {}
	local function raiz(x: number): number
		while padre[x] ~= x do
			padre[x] = padre[padre[x]]
			x = padre[x]
		end
		return x
	end
	local function unir(a: number, b: number)
		local ra, rb = raiz(a), raiz(b)
		if ra ~= rb then
			padre[ra] = rb
		end
	end
	local porClave: { [string]: number } = {}
	for v, p in pairs(pos) do
		padre[v] = v
		local k = string.format("%.3f,%.3f,%.3f", p.X, p.Y, p.Z)
		local otro = porClave[k]
		if otro then
			unir(v, otro)
		else
			porClave[k] = v
		end
	end
	local caras = em:GetFaces()
	for _, f in ipairs(caras) do
		local vs = em:GetFaceVertices(f)
		for i = 2, #vs do
			unir(vs[1], vs[i])
		end
	end
	local porRaiz: { [number]: Comp } = {}
	for v, p in pairs(pos) do
		local r = raiz(v)
		local c = porRaiz[r]
		local w = mundo(m, p)
		if not c then
			c = { nombreMalla = nombre, verts = {}, normales = {}, caras = {}, centro = w, mn = w, mx = w, tam = Vector3.zero, usado = false }
			porRaiz[r] = c
			table.insert(m.comps, c)
		end
		local cc = c :: Comp
		table.insert(cc.verts, v)
		cc.mn = cc.mn:Min(w)
		cc.mx = cc.mx:Max(w)
	end
	for _, f in ipairs(caras) do
		local vs = em:GetFaceVertices(f)
		local c = porRaiz[raiz(vs[1])]
		table.insert(c.caras, f)
		for _, n in ipairs(em:GetFaceNormals(f)) do
			table.insert(c.normales, n)
		end
	end
	for _, c in ipairs(m.comps) do
		c.centro = (c.mn + c.mx) / 2
		c.tam = c.mx - c.mn
	end
	mallas[nombre] = m
	return m
end

local function puntos(c: Comp): { Vector3 }
	local m = mallas[c.nombreMalla]
	local lista = {}
	for _, v in ipairs(c.verts) do
		table.insert(lista, mundo(m, m.em:GetPosition(v)))
	end
	return lista
end

-- Puntos de prueba de un componente: vertices, puntos de cada arista (1/4, 1/2, 3/4) y centro de
-- cada cara. Asi una barra larga no puede atravesar un poste sin que ningun punto quede dentro.
local function muestras(c: Comp): { Vector3 }
	local m = mallas[c.nombreMalla]
	local lista = {}
	for _, f in ipairs(c.caras) do
		local vs = m.em:GetFaceVertices(f)
		local p = {}
		for _, v in ipairs(vs) do
			table.insert(p, mundo(m, m.em:GetPosition(v)))
		end
		for i = 1, #p do
			local a, b = p[i], p[i % #p + 1]
			table.insert(lista, a)
			table.insert(lista, a:Lerp(b, 0.25))
			table.insert(lista, a:Lerp(b, 0.5))
			table.insert(lista, a:Lerp(b, 0.75))
		end
		if #p == 3 then
			table.insert(lista, (p[1] + p[2] + p[3]) / 3)
		end
	end
	return lista
end

-- Rotacion horizontal: angulos medidos desde +X hacia +Z (en grados)
local function rotY(v: Vector3, grados: number): Vector3
	local a = math.rad(grados)
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c - v.Z * s, v.Y, v.X * s + v.Z * c)
end

local function dir(grados: number): Vector3
	local a = math.rad(grados)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local function angulo(v: Vector3): number
	return math.deg(math.atan2(v.Z, v.X))
end

local function envolver(grados: number, periodo: number): number
	local mitad = periodo / 2
	return (grados + mitad) % periodo - mitad
end

-- Aplica una transformacion (en mundo) a un componente; giroNormal rota sus normales.
local function transformar(c: Comp, fn: (Vector3) -> Vector3, giroNormal: number?)
	local m = mallas[c.nombreMalla]
	for _, v in ipairs(c.verts) do
		local w = fn(mundo(m, m.em:GetPosition(v)))
		m.em:SetPosition(v, aMalla(m, w))
	end
	if giroNormal and math.abs(giroNormal) > 1e-4 then
		local hechos: { [number]: boolean } = {}
		for _, n in ipairs(c.normales) do
			if not hechos[n] then
				hechos[n] = true
				-- La MeshPart solo esta girada sobre Y: un giro en Y del mundo es el mismo en la malla
				m.em:SetNormal(n, rotY(m.em:GetNormal(n), giroNormal))
			end
		end
	end
	local pts = puntos(c)
	local mn, mx = pts[1], pts[1]
	for _, p in ipairs(pts) do
		mn = mn:Min(p)
		mx = mx:Max(p)
	end
	c.mn, c.mx, c.centro, c.tam = mn, mx, (mn + mx) / 2, mx - mn
	c.usado = true
	m.editada = true
end

-- Angulo (0..180) de la direccion horizontal en la que el conjunto es mas estrecho, y esa anchura.
local function ejeMinimo(pts: { Vector3 }): (number, number)
	local function anchura(g: number): number
		local u = dir(g)
		local mn, mx = math.huge, -math.huge
		for _, p in ipairs(pts) do
			local d = p:Dot(u)
			mn = math.min(mn, d)
			mx = math.max(mx, d)
		end
		return mx - mn
	end
	local mejor, ang = math.huge, 0
	for g = 0, 179, 1 do
		local w = anchura(g)
		if w < mejor then
			mejor, ang = w, g
		end
	end
	local base = ang
	for g = base - 1, base + 1, 0.02 do
		local w = anchura(g)
		if w < mejor then
			mejor, ang = w, g
		end
	end
	return ang % 180, mejor
end

local function distXZ(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- ============================================================================
-- MODO "sinPublicar": lo que se puede corregir sin publicar mallas
-- ============================================================================
-- 1. Sube la choza DESFASE_VIA studs para que las traviesas (enterradas bajo la losa) apoyen en ella y
--    la cara superior de los railes deje de coincidir con la losa (Z-fighting). El desfase queda en el
--    atributo DesfaseAsentamiento, que respeta IntegrarEstructuras.
-- 2. La malla Carbon solo contiene las 4 ruedas, 4 trozos de carbon y el remate de la chimenea: se
--    oculta (no se borra) y se reconstruye con piezas reales (CarbonPiezas): ruedas cilindricas
--    simetricas sobre cada rail, a la misma altura, con el eje perpendicular a la via y ancladas.
local DESFASE_VIA = 0.30
local NOMBRE_PIEZAS_CARBON = "CarbonPiezas"

local function restaurarCarbon()
	local carbon = modeloChoza:FindFirstChild("Carbon", true)
	if not carbon or not carbon:IsA("MeshPart") then
		return
	end
	local piezas = carbon.Parent and carbon.Parent:FindFirstChild(NOMBRE_PIEZAS_CARBON)
	if piezas then
		piezas:Destroy()
	end
	local t = carbon:GetAttribute("TransparenciaAntesReconstruir")
	if type(t) == "number" then
		carbon.Transparency = t
		carbon.CanCollide = true
		carbon.CanQuery = true
		carbon:SetAttribute("TransparenciaAntesReconstruir", nil)
	end
end

if MODO == "sinPublicar" then
	local grabacionSP = ChangeHistoryService:TryBeginRecording("PulirChozaMinero_sinPublicar")
	-- 1. Subir la choza (una sola vez)
	if modeloChoza:GetAttribute("DesfaseAsentamiento") ~= DESFASE_VIA then
		local previo = modeloChoza:GetAttribute("DesfaseAsentamiento")
		local yaSubido = if type(previo) == "number" then previo else 0
		modeloChoza:PivotTo(modeloChoza:GetPivot() + Vector3.new(0, DESFASE_VIA - yaSubido, 0))
		modeloChoza:SetAttribute("DesfaseAsentamiento", DESFASE_VIA)
		anotar(string.format("Choza subida %.2f studs: traviesas sobre la losa y railes sin Z-fighting", DESFASE_VIA - yaSubido))
	end
	-- 2. Reconstruir Carbon con piezas
	restaurarCarbon()
	local acero = cargar("Acero")
	local carbonM = cargar("Carbon")
	local carbon = modeloChoza:FindFirstChild("Carbon", true)
	if not acero or not carbonM or not carbon or not carbon:IsA("MeshPart") then
		return "faltan las mallas Acero/Carbon"
	end
	local railes: { Comp } = {}
	for _, c in ipairs(acero.comps) do
		if math.max(c.tam.X, c.tam.Z) > 8 then
			table.insert(railes, c)
		end
	end
	if #railes ~= 2 then
		return "no se reconocen los 2 railes"
	end
	local todos: { Vector3 } = {}
	for _, r in ipairs(railes) do
		for _, p in ipairs(puntos(r)) do
			table.insert(todos, p)
		end
	end
	local angTrav = ejeMinimo(todos)
	local uVia, uTrav = dir((angTrav + 90) % 180), dir(angTrav)
	local T = (railes[1].centro + railes[2].centro) / 2
	T = Vector3.new(T.X, 0, T.Z)
	local ancho = math.abs((railes[1].centro - railes[2].centro):Dot(uTrav))
	local topeRail = math.max(railes[1].mx.Y, railes[2].mx.Y)

	local modelo = Instance.new("Model")
	modelo.Name = NOMBRE_PIEZAS_CARBON
	local function pieza(nombre: string, tam: Vector3, cf: CFrame, color: Color3, material: Enum.Material, forma: Enum.PartType?, colision: boolean): Part
		local p = Instance.new("Part")
		p.Name = nombre
		p.Size = tam
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.Shape = forma or Enum.PartType.Block
		p.Anchored = true
		p.CanCollide = colision
		p.Locked = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = modelo
		return p
	end
	local hierroOscuro = Color3.fromRGB(38, 38, 42)
	local carbonColor = Color3.fromRGB(28, 28, 31)
	local ruedas, carga, otras = {}, {}, {}
	for _, c in ipairs(carbonM.comps) do
		if c.tam.Y > 1.3 and c.tam.Y < 1.7 and c.centro.Y < 1.6 then
			table.insert(ruedas, c)
		elseif c.centro.Y > 15 then
			table.insert(otras, c)
		else
			table.insert(carga, c)
		end
	end
	if #ruedas ~= 4 then
		return "no se reconocen las 4 ruedas"
	end
	local largo = 0
	for _, w in ipairs(ruedas) do
		largo += math.abs((w.centro - T):Dot(uVia))
	end
	largo /= #ruedas
	local filas = {}
	for i, w in ipairs(ruedas) do
		local rel = w.centro - T
		local sa = if rel:Dot(uVia) >= 0 then 1 else -1
		local sc = if rel:Dot(uTrav) >= 0 then 1 else -1
		local _, grosor = ejeMinimo(puntos(w))
		local diametro = w.tam.Y
		local centro = T + uVia * (sa * largo) + uTrav * (sc * ancho / 2) + Vector3.new(0, topeRail + diametro / 2, 0)
		-- El eje del cilindro (X de la pieza) va a lo largo de la travesia: rueda paralela a la via
		local cf = CFrame.fromMatrix(centro, uTrav, Vector3.yAxis)
		pieza("Rueda" .. i, Vector3.new(grosor, diametro, diametro), cf, hierroOscuro, Enum.Material.Metal, Enum.PartType.Cylinder, true)
		pieza("Buje" .. i, Vector3.new(grosor + 0.06, diametro * 0.36, diametro * 0.36), cf, Color3.fromRGB(92, 90, 88), Enum.Material.Metal, Enum.PartType.Cylinder, false)
		local r2 = centro - T
		table.insert(filas, string.format("(via %.2f, travesia %.2f, y %.2f)", r2:Dot(uVia), r2:Dot(uTrav), centro.Y))
	end
	-- Ejes entre las ruedas de cada lado de la via
	for _, sa in ipairs({ 1, -1 }) do
		local centro = T + uVia * (sa * largo) + Vector3.new(0, topeRail + ruedas[1].tam.Y / 2, 0)
		pieza("Eje", Vector3.new(ancho + 0.3, 0.16, 0.16), CFrame.fromMatrix(centro, uTrav, Vector3.yAxis), Color3.fromRGB(70, 68, 66), Enum.Material.Metal, Enum.PartType.Cylinder, false)
	end
	-- Trozos de carbon de la carga (dos bloques girados = terron irregular)
	for i, c in ipairs(carga) do
		local s = c.tam * 0.8
		local giro1 = CFrame.Angles(math.rad(17 * i), math.rad(41 * i), math.rad(23 * i))
		local giro2 = CFrame.Angles(math.rad(-31 * i), math.rad(13 * i), math.rad(37 * i))
		pieza("Carbon" .. i, s, CFrame.new(c.centro) * giro1, carbonColor, Enum.Material.Slate, nil, false)
		pieza("CarbonB" .. i, s * 0.8, CFrame.new(c.centro) * giro2, carbonColor, Enum.Material.Slate, nil, false)
	end
	-- Remate (hollin) de la chimenea
	for _, c in ipairs(otras) do
		local g, w = ejeMinimo(puntos(c))
		local u = dir(g)
		local l = 0
		for _, p in ipairs(puntos(c)) do
			l = math.max(l, math.abs((p - c.centro):Dot(Vector3.new(-u.Z, 0, u.X))) * 2)
		end
		pieza("RemateChimenea", Vector3.new(w, math.max(c.tam.Y, 0.1), l), CFrame.fromMatrix(c.centro, u, Vector3.yAxis), carbonColor, Enum.Material.Slate, nil, false)
	end
	carbon:SetAttribute("TransparenciaAntesReconstruir", carbon.Transparency)
	carbon.Transparency = 1
	carbon.CanCollide = false
	carbon.CanQuery = false
	modelo.Parent = carbon.Parent
	for _, m in pairs(mallas) do
		m.em:Destroy()
	end
	modeloChoza:SetAttribute("PulidoChozaMineroParcial", VERSION)
	if grabacionSP then
		ChangeHistoryService:FinishRecording(grabacionSP, Enum.FinishRecordingOperation.Commit)
	end
	anotar(string.format("Carbon reconstruido con piezas: 4 ruedas, %d trozos de carbon, %d remates. Via a %.2f grados, ancho %.2f", #carga, #otras, (angTrav + 90) % 180, ancho))
	anotar("Ruedas: " .. table.concat(filas, " "))
	local texto = table.concat(informe, "\n")
	print("[PulirChozaMinero]\n" .. texto)
	return texto
end

-- En "aplicar", si antes se uso "sinPublicar", se vuelve a la malla Carbon original para editarla
if MODO == "aplicar" then
	restaurarCarbon()
end

-- ============================================================================
-- CARGA
-- ============================================================================
for _, nombre in ipairs({ "Yeso", "Cristal", "Madera", "MaderaOscura", "Carbon", "Acero", "Hierro", "CristalAzul", "Roca", "PuertaVerde" }) do
	if not cargar(nombre) then
		return "faltan mallas"
	end
end

local yeso = mallas.Yeso.comps[1]
local C = Vector3.new(yeso.centro.X, 0, yeso.centro.Z)

-- Poligono del muro (XZ, relativo a C, en orden angular)
local poligono: { Vector2 } = {}
do
	local vistos: { [string]: boolean } = {}
	for _, p in ipairs(puntos(yeso)) do
		local k = string.format("%.1f,%.1f", p.X, p.Z)
		if not vistos[k] then
			vistos[k] = true
			table.insert(poligono, Vector2.new(p.X - C.X, p.Z - C.Z))
		end
	end
	table.sort(poligono, function(a, b)
		return math.atan2(a.Y, a.X) < math.atan2(b.Y, b.X)
	end)
end

-- Distancia desde C hasta el muro en la direccion `grados` y normal exterior de esa cara.
local function muroEn(grados: number): (number, Vector3)
	local d = Vector2.new(math.cos(math.rad(grados)), math.sin(math.rad(grados)))
	local mejor, normal = math.huge, Vector3.new(d.X, 0, d.Y)
	for i = 1, #poligono do
		local a, b = poligono[i], poligono[i % #poligono + 1]
		local e = b - a
		local den = d.X * e.Y - d.Y * e.X
		if math.abs(den) > 1e-9 then
			local t = (a.X * e.Y - a.Y * e.X) / den
			local s = (a.X * d.Y - a.Y * d.X) / den
			if t > 0 and s >= -1e-6 and s <= 1 + 1e-6 and t < mejor then
				mejor = t
				local n = Vector2.new(e.Y, -e.X).Unit
				if n:Dot(d) < 0 then
					n = -n
				end
				normal = Vector3.new(n.X, 0, n.Y)
			end
		end
	end
	return mejor, normal
end

local postes: { Comp } = {}
for _, c in ipairs(mallas.MaderaOscura.comps) do
	if c.tam.Y > 9 and c.tam.X < 1.1 and c.tam.Z < 1.1 then
		table.insert(postes, c)
	end
end
anotar(string.format("Postes: %d; muro: %d vertices", #postes, #poligono))

local function verticesEnPostes(grupo: { Comp }, holgura: number): number
	local n = 0
	for _, poste in ipairs(postes) do
		local mn = poste.mn - Vector3.new(holgura, 0, holgura)
		local mx = poste.mx + Vector3.new(holgura, 0, holgura)
		for _, c in ipairs(grupo) do
			for _, p in ipairs(muestras(c)) do
				if p.X > mn.X and p.X < mx.X and p.Y > mn.Y and p.Y < mx.Y and p.Z > mn.Z and p.Z < mx.Z then
					n += 1
				end
			end
		end
	end
	return n
end

-- ============================================================================
-- 1-2. VENTANAS: FUERA DE LOS POSTES Y SIN Z-FIGHTING
-- ============================================================================
local function separarCristal(cristal: Comp, normal: Vector3, centro: Vector3): (Vector3) -> Vector3
	local mnA, mxA = math.huge, -math.huge
	for _, p in ipairs(puntos(cristal)) do
		local a = (p - centro):Dot(normal)
		mnA = math.min(mnA, a)
		mxA = math.max(mxA, a)
	end
	local grosor = math.max(mxA - mnA, 1e-3)
	local medio = (mnA + mxA) / 2
	local factor = math.max(0.2, (grosor - 2 * SEPARACION_ZFIGHT) / grosor)
	return function(p: Vector3): Vector3
		local d = p - centro
		local a = d:Dot(normal)
		local q = d - normal * a
		return centro + normal * (medio + (a - medio) * factor) + q * 0.985
	end
end

local function normalHorizontal(c: Comp): Vector3
	local g = ejeMinimo(puntos(c))
	local n = dir(g)
	local radial = Vector3.new(c.centro.X - C.X, 0, c.centro.Z - C.Z)
	if n:Dot(radial) < 0 then
		n = -n
	end
	return n
end

local ventanasMovidas = 0
for _, cristal in ipairs(mallas.Cristal.comps) do
	local radial = Vector3.new(cristal.centro.X - C.X, 0, cristal.centro.Z - C.Z)
	if cristal.tam.Y > 2 and cristal.tam.Y < 4 and cristal.centro.Y < 8 and cristal.centro.Y > 3 then
		-- Grupo de la ventana: cristal, aro (Madera) y cruz (MaderaOscura)
		local grupo: { Comp } = { cristal }
		for _, nombre in ipairs({ "Madera", "MaderaOscura" }) do
			for _, c in ipairs(mallas[nombre].comps) do
				if distXZ(c.centro, cristal.centro) < 0.6 and math.abs(c.centro.Y - cristal.centro.Y) < 0.5 and c.tam.Magnitude < 7 and c.tam.Y < 9 then
					table.insert(grupo, c)
				end
			end
		end
		local phiViejo = angulo(radial)
		local cruce: Comp? = nil
		local lateral: Comp? = nil
		local dCruce, dLateral = math.huge, math.huge
		local objetivoLateral = if phiViejo >= 0 then 90 else -90
		for _, poste in ipairs(postes) do
			local phi = angulo(Vector3.new(poste.centro.X - C.X, 0, poste.centro.Z - C.Z))
			local d1 = math.abs(envolver(phi - phiViejo, 360))
			if d1 < dCruce then
				dCruce, cruce = d1, poste
			end
			local d2 = math.abs(envolver(phi - objetivoLateral, 360))
			if d2 < dLateral then
				dLateral, lateral = d2, poste
			end
		end
		if cruce and lateral and cruce ~= lateral and dCruce < 8 then
			local phiCruce = angulo(Vector3.new(cruce.centro.X - C.X, 0, cruce.centro.Z - C.Z))
			local phiLateral = angulo(Vector3.new(lateral.centro.X - C.X, 0, lateral.centro.Z - C.Z))
			local phiNuevo = (phiCruce + phiLateral) / 2
			local nViejo = normalHorizontal(cristal)
			-- Altura del cristal sobre la cara del muro (medida segun la normal de esa cara)
			local rViejo, nCaraVieja = muroEn(phiViejo)
			local puntoViejo = C + dir(phiViejo) * rViejo
			local altura = (Vector3.new(cristal.centro.X, 0, cristal.centro.Z) - puntoViejo):Dot(nCaraVieja)
			local rNuevo, nNuevo = muroEn(phiNuevo)
			local centroNuevo = C + dir(phiNuevo) * rNuevo + nNuevo * altura + Vector3.new(0, cristal.centro.Y, 0)
			local giro = envolver(angulo(nNuevo) - angulo(nViejo), 360)
			local fondo = 0
			local originales: { [Comp]: { Vector3 } } = {}
			for _, c in ipairs(grupo) do
				originales[c] = muestras(c)
				for _, p in ipairs(originales[c]) do
					fondo = math.max(fondo, -(p - cristal.centro):Dot(nViejo))
				end
			end
			local origen = cristal.centro
			local ajusteCristal = separarCristal(cristal, nViejo, origen)
			local function colocar(escala: number): (Vector3) -> Vector3
				return function(p: Vector3): Vector3
					local d = rotY((p - origen) * escala, giro)
					return centroNuevo + d - nNuevo * ((1 - escala) * fondo)
				end
			end
			-- La mayor escala (<= ESCALA_VENTANAS) con la que el grupo no toca ningun poste
			local escala = ESCALA_VENTANAS
			while escala > 0.7 do
				local f = colocar(escala)
				local choques = 0
				for _, poste in ipairs(postes) do
					local mn = poste.mn - Vector3.new(HOLGURA, 0, HOLGURA)
					local mx = poste.mx + Vector3.new(HOLGURA, 0, HOLGURA)
					for _, c in ipairs(grupo) do
						for _, p0 in ipairs(originales[c]) do
							local p = f(p0)
							if p.X > mn.X and p.X < mx.X and p.Y > mn.Y and p.Y < mx.Y and p.Z > mn.Z and p.Z < mx.Z then
								choques += 1
							end
						end
					end
				end
				if choques == 0 then
					break
				end
				escala -= 0.02
			end
			local f = colocar(escala)
			for _, c in ipairs(grupo) do
				local esCristal = c == cristal
				transformar(c, function(p: Vector3): Vector3
					return f(if esCristal then ajusteCristal(p) else p)
				end, giro)
			end
			ventanasMovidas += 1
			do -- comprobacion: extension de cada pieza en el plano de la ventana (debe quedar centrada)
				local t = Vector3.new(-nNuevo.Z, 0, nNuevo.X)
				local filas = {}
				for _, c in ipairs(grupo) do
					local b1, b2 = math.huge, -math.huge
					for _, p in ipairs(puntos(c)) do
						local d = (p - cristal.centro):Dot(t)
						b1 = math.min(b1, d)
						b2 = math.max(b2, d)
					end
					table.insert(filas, string.format("%s[%.2f,%.2f]", c.nombreMalla, b1, b2))
				end
				anotar("  plano de la ventana: " .. table.concat(filas, " "))
			end
			anotar(string.format(
				"Ventana %.0f -> %.1f grados (entre postes %.1f y %.1f), giro %.1f, escala %.2f; vertices en postes: %d",
				phiViejo,
				phiNuevo,
				phiCruce,
				phiLateral,
				giro,
				escala,
				verticesEnPostes(grupo, 0.02)
			))
		end
	elseif cristal.centro.Y > 12 then
		-- Ventanuco del tejado: solo separar el cristal del aro
		local n = normalHorizontal(cristal)
		transformar(cristal, separarCristal(cristal, n, cristal.centro), nil)
		anotar("Ventanuco del tejado: cristal separado del aro")
	end
end

-- ============================================================================
-- 3-4. VIA, CARRITO Y RUEDAS
-- ============================================================================
local railes: { Comp } = {}
for _, c in ipairs(mallas.Acero.comps) do
	if math.max(c.tam.X, c.tam.Z) > 8 then
		table.insert(railes, c)
	end
end
local cuerpo: Comp? = nil
for _, c in ipairs(mallas.Hierro.comps) do
	if c.tam.Y > 1.6 and c.tam.Y < 2.4 and math.max(c.tam.X, c.tam.Z) > 3 then
		cuerpo = c
	end
end
local ruedas: { Comp } = {}
for _, c in ipairs(mallas.Carbon.comps) do
	if c.tam.Y > 1.3 and c.tam.Y < 1.7 and c.centro.Y < 1.6 then
		table.insert(ruedas, c)
	end
end

if #railes == 2 and cuerpo and #ruedas == 4 then
	local chasis = cuerpo :: Comp
	local todosRailes: { Vector3 } = {}
	for _, r in ipairs(railes) do
		for _, p in ipairs(puntos(r)) do
			table.insert(todosRailes, p)
		end
	end
	local angTravesia = ejeMinimo(todosRailes) -- perpendicular a la via
	local angVia = (angTravesia + 90) % 180
	local uVia, uTrav = dir(angVia), dir(angTravesia)
	local T = (railes[1].centro + railes[2].centro) / 2
	T = Vector3.new(T.X, 0, T.Z)
	local ancho = math.abs((railes[1].centro - railes[2].centro):Dot(uTrav))
	local topeRail = math.max(railes[1].mx.Y, railes[2].mx.Y)

	-- Traviesas
	local traviesas: { Comp } = {}
	for _, c in ipairs(mallas.MaderaOscura.comps) do
		if c.tam.Y < 0.3 and c.centro.Y < 0.5 and math.max(c.tam.X, c.tam.Z) > 1.5 and distXZ(c.centro, T) < 9 then
			table.insert(traviesas, c)
		end
	end
	local baseTraviesas = math.huge
	for _, c in ipairs(traviesas) do
		baseTraviesas = math.min(baseTraviesas, c.mn.Y)
	end

	-- Losa de la parcela (o terreno) bajo la via
	local suelo = 0
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local parcelas = mapa and mapa:FindFirstChild("Parcelas")
	local encontrada = false
	if parcelas then
		for _, p in ipairs(parcelas:GetChildren()) do
			local s = p:FindFirstChild("Suelo")
			if s and s:IsA("BasePart") then
				local rel = s.CFrame:PointToObjectSpace(Vector3.new(T.X, s.Position.Y, T.Z))
				if math.abs(rel.X) <= s.Size.X / 2 and math.abs(rel.Z) <= s.Size.Z / 2 then
					suelo = s.Position.Y + s.Size.Y / 2
					encontrada = true
				end
			end
		end
	end
	if not encontrada then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { Workspace.Terrain }
		local r = Workspace:Raycast(Vector3.new(T.X, 200, T.Z), Vector3.new(0, -400, 0), params)
		suelo = if r then r.Position.Y else 0
	end
	local subir = if #traviesas > 0 then math.max(0, (suelo - HUNDIR_TRAVIESAS) - baseTraviesas) else 0

	for _, c in ipairs(traviesas) do
		transformar(c, function(p)
			return p + Vector3.new(0, subir, 0)
		end, nil)
	end
	for _, r in ipairs(railes) do
		transformar(r, function(p)
			return p + Vector3.new(0, subir, 0)
		end, nil)
	end
	topeRail += subir

	-- Chasis y carga: se giran para alinearse con la via y suben con ella
	local angChasis = ejeMinimo(puntos(chasis))
	local giroChasis = envolver(angVia - angChasis, 90)
	local carga: { Comp } = { chasis }
	for _, nombre in ipairs({ "Madera", "MaderaOscura", "Carbon", "CristalAzul", "Roca", "Hierro" }) do
		for _, c in ipairs(mallas[nombre].comps) do
			if c ~= chasis and not c.usado and distXZ(c.centro, chasis.centro) < 3.3 and c.centro.Y > chasis.mn.Y - 0.2 then
				table.insert(carga, c)
			end
		end
	end
	local pivote = Vector3.new(chasis.centro.X, 0, chasis.centro.Z)
	for _, c in ipairs(carga) do
		transformar(c, function(p)
			local d = p - pivote
			return T + rotY(d, giroChasis) + Vector3.new(0, subir, 0)
		end, giroChasis)
	end

	-- Ruedas simetricas sobre los railes
	local largo = 0
	for _, w in ipairs(ruedas) do
		largo += math.abs((w.centro - T):Dot(uVia))
	end
	largo /= #ruedas
	for _, w in ipairs(ruedas) do
		local rel = w.centro - T
		local sa = if rel:Dot(uVia) >= 0 then 1 else -1
		local sc = if rel:Dot(uTrav) >= 0 then 1 else -1
		local radio = w.tam.Y / 2
		local destino = T + uVia * (sa * largo) + uTrav * (sc * ancho / 2) + Vector3.new(0, topeRail + radio, 0)
		local angEje = ejeMinimo(puntos(w))
		local giroRueda = envolver(angTravesia - angEje, 180)
		local origen = w.centro
		transformar(w, function(p)
			return destino + rotY(p - origen, giroRueda)
		end, giroRueda)
	end
	local filas = {}
	for _, w in ipairs(ruedas) do
		local rel = w.centro - T
		table.insert(filas, string.format("(via %.2f, travesia %.2f, y %.2f)", rel:Dot(uVia), rel:Dot(uTrav), w.centro.Y))
	end
	anotar(string.format("Via a %.2f grados, ancho %.2f; traviesas %d subidas %.2f (losa y=%.2f); chasis girado %.2f grados con %d piezas de carga", angVia, ancho, #traviesas, subir, suelo, giroChasis, #carga - 1))
	anotar("Ruedas: " .. table.concat(filas, " "))
else
	anotar(string.format("Carrito no reconocido (railes %d, chasis %s, ruedas %d): sin cambios", #railes, tostring(cuerpo ~= nil), #ruedas))
end

-- ============================================================================
-- 5. PALA CLAVADA EN EL POSTE
-- ============================================================================
do
	local hoja: Comp? = nil
	for _, c in ipairs(mallas.Acero.comps) do
		if not c.usado and c.centro.Y < 2 and math.max(c.tam.X, c.tam.Z) < 3 then
			hoja = c
		end
	end
	if hoja then
		local h = hoja :: Comp
		local grupo: { Comp } = { h }
		local mango: Comp? = nil
		for _, c in ipairs(mallas.Madera.comps) do
			if not c.usado and c.tam.Y > 4.5 and distXZ(c.centro, h.centro) < 1.2 then
				mango = c
				table.insert(grupo, c)
			end
		end
		if mango then
			local tope = (mango :: Comp).mx.Y
			for _, c in ipairs(mallas.MaderaOscura.comps) do
				if not c.usado and c.tam.Y < 1 and distXZ(c.centro, (mango :: Comp).centro) < 1.0 and math.abs(c.centro.Y - tope) < 0.8 then
					table.insert(grupo, c)
				end
			end
		end
		local antes = verticesEnPostes(grupo, HOLGURA)
		if antes > 0 then
			-- Direccion: desde el poste mas cercano hacia la pala
			local cercano: Comp = postes[1]
			for _, p in ipairs(postes) do
				if distXZ(p.centro, h.centro) < distXZ(cercano.centro, h.centro) then
					cercano = p
				end
			end
			local d = Vector3.new(h.centro.X - cercano.centro.X, 0, h.centro.Z - cercano.centro.Z)
			d = if d.Magnitude > 1e-3 then d.Unit else Vector3.new(0, 0, -1)
			local total = 0
			for _ = 1, 60 do
				for _, c in ipairs(grupo) do
					transformar(c, function(p)
						return p + d * 0.05
					end, nil)
				end
				total += 0.05
				if verticesEnPostes(grupo, HOLGURA) == 0 then
					break
				end
			end
			anotar(string.format("Pala (%d piezas): %d vertices dentro del poste -> apartada %.2f studs; ahora %d", #grupo, antes, total, verticesEnPostes(grupo, HOLGURA)))
		else
			anotar("Pala: no atraviesa ningun poste")
		end
	end
end

-- Objetos (no estructurales) que penetran en el muro: se sacan segun la normal de la cara del muro.
-- Las piezas de anclaje (puerta, marco, bisagras, aldaba y jabalcones del alero) entran en el muro a
-- proposito y no se tocan.
local centroPuerta = mallas.PuertaVerde.comps[1].centro
local function esAnclaje(c: Comp): boolean
	if c.tam.Y > 9 and c.tam.X < 1.1 and c.tam.Z < 1.1 then
		return true -- poste
	end
	if c.centro.Y > 8.5 then
		return true -- jabalcones y vigas del alero / tejado
	end
	return distXZ(c.centro, centroPuerta) < 3 and c.centro.Y < 9.5
end

local function dentroDelMuro(pts: { Vector3 }): (number, number)
	local n, prof = 0, 0
	for _, p in ipairs(pts) do
		if p.Y > 0.4 and p.Y < 10.8 then
			local q = Vector2.new(p.X - C.X, p.Z - C.Z)
			local r = muroEn(math.deg(math.atan2(q.Y, q.X)))
			if q.Magnitude < r - 0.02 then
				n += 1
				prof = math.max(prof, r - q.Magnitude)
			end
		end
	end
	return n, prof
end

local MALLAS_OBJETOS = { "Madera", "MaderaOscura", "Hierro", "Acero", "Cristal", "Carbon", "CristalAzul", "Roca" }
do
	local candidatos: { Comp } = {}
	for _, nombre in ipairs(MALLAS_OBJETOS) do
		for _, c in ipairs(mallas[nombre].comps) do
			if not c.usado and not esAnclaje(c) then
				table.insert(candidatos, c)
			end
		end
	end
	local asignado: { [Comp]: boolean } = {}
	local function tocan(a: Comp, b: Comp): boolean
		local m = 0.05
		return a.mn.X - m < b.mx.X and b.mn.X - m < a.mx.X and a.mn.Y - m < b.mx.Y and b.mn.Y - m < a.mx.Y and a.mn.Z - m < b.mx.Z and b.mn.Z - m < a.mx.Z
	end
	for _, semilla in ipairs(candidatos) do
		local n0 = dentroDelMuro(puntos(semilla))
		if n0 > 0 and not asignado[semilla] then
			-- Objeto completo: la pieza que penetra y todas las que se tocan con ella
			local grupo: { Comp } = { semilla }
			asignado[semilla] = true
			local i = 1
			while i <= #grupo do
				for _, c in ipairs(candidatos) do
					if not asignado[c] and tocan(grupo[i], c) then
						asignado[c] = true
						table.insert(grupo, c)
					end
				end
				i += 1
			end
			local todos: { Vector3 } = {}
			local mn, mx = grupo[1].mn, grupo[1].mx
			for _, c in ipairs(grupo) do
				mn = mn:Min(c.mn)
				mx = mx:Max(c.mx)
			end
			local centro = (mn + mx) / 2
			local _, normal = muroEn(angulo(Vector3.new(centro.X - C.X, 0, centro.Z - C.Z)))
			local antes = 0
			for _, c in ipairs(grupo) do
				antes += (dentroDelMuro(puntos(c)))
			end
			local originales: { [Comp]: { Vector3 } } = {}
			for _, c in ipairs(grupo) do
				originales[c] = muestras(c)
			end
			-- Eje de giro: la pieza mas larga del objeto (el mango), entre sus dos vertices mas alejados
			local larga = grupo[1]
			for _, c in ipairs(grupo) do
				if c.tam.Magnitude > larga.tam.Magnitude then
					larga = c
				end
			end
			local pa, pb = originales[larga][1], originales[larga][1]
			for _, p in ipairs(originales[larga]) do
				for _, q in ipairs(originales[larga]) do
					if (p - q).Magnitude > (pa - pb).Magnitude then
						pa, pb = p, q
					end
				end
			end
			if pa.Y > pb.Y then
				pa, pb = pb, pa -- pa = apoyo en el suelo
			end
			local eje = (pb - pa).Unit
			-- Cuanto hay que sacar el objeto (segun la normal del muro) para que no toque muro ni postes
			local function empuje(giro: number): number?
				local rot = CFrame.fromAxisAngle(eje, math.rad(giro))
				local d = 0
				while d <= 4 do
					local enMuro, enPoste = 0, 0
					for _, c in ipairs(grupo) do
						local pts = {}
						for _, p in ipairs(originales[c]) do
							table.insert(pts, pa + rot:VectorToWorldSpace(p - pa) + normal * d)
						end
						enMuro += (dentroDelMuro(pts))
						for _, poste in ipairs(postes) do
							local pmn = poste.mn - Vector3.new(HOLGURA, 0, HOLGURA)
							local pmx = poste.mx + Vector3.new(HOLGURA, 0, HOLGURA)
							for _, p in ipairs(pts) do
								if p.X > pmn.X and p.X < pmx.X and p.Y > pmn.Y and p.Y < pmx.Y and p.Z > pmn.Z and p.Z < pmx.Z then
									enPoste += 1
								end
							end
						end
					end
					if enMuro == 0 and enPoste == 0 then
						return d
					end
					d += 0.05
				end
				return nil
			end
			-- Primero solo sacarlo; si hay que alejarlo mucho, se prueba a girarlo sobre su eje largo
			local mejorGiro, mejorD = 0, empuje(0)
			if not mejorD or mejorD > 0.6 then
				for _, g in ipairs({ 90, -90, 45, -45 }) do
					local d = empuje(g)
					if d and (not mejorD or d < mejorD) then
						mejorGiro, mejorD = g, d
					end
				end
			end
			local total = mejorD or 0
			local rot = CFrame.fromAxisAngle(eje, math.rad(mejorGiro))
			for _, c in ipairs(grupo) do
				transformar(c, function(p)
					return pa + rot:VectorToWorldSpace(p - pa) + normal * total
				end, nil)
				if mejorGiro ~= 0 then
					-- normales: mismo giro alrededor del eje (la MeshPart solo esta girada en Y)
					local m = mallas[c.nombreMalla]
					local rotMalla = m.parte.CFrame.Rotation:Inverse() * rot * m.parte.CFrame.Rotation
					local hechas: { [number]: boolean } = {}
					for _, n in ipairs(c.normales) do
						if not hechas[n] then
							hechas[n] = true
							m.em:SetNormal(n, rotMalla:VectorToWorldSpace(m.em:GetNormal(n)))
						end
					end
				end
			end
			anotar(string.format("  giro sobre su eje largo: %d grados", mejorGiro))
			for _, c in ipairs(grupo) do
				for _, p in ipairs(puntos(c)) do
					table.insert(todos, p)
				end
			end
			local despues = dentroDelMuro(todos)
			anotar(string.format(
				"Objeto en (%.1f, %.1f, %.1f) con %d piezas: %d vertices dentro del muro -> sacado %.2f studs; ahora %d en el muro y %d en postes",
				centro.X,
				centro.Y,
				centro.Z,
				#grupo,
				antes,
				total,
				despues,
				verticesEnPostes(grupo, HOLGURA)
			))
		end
	end
end

-- Comprobacion final: ningun objeto (salvo anclajes) dentro del muro de yeso
do
	local dentro = 0
	local peores: { string } = {}
	for _, nombre in ipairs(MALLAS_OBJETOS) do
		for _, c in ipairs(mallas[nombre].comps) do
			if esAnclaje(c) then
				continue
			end
			local n, prof = 0, 0
			for _, p in ipairs(puntos(c)) do
				if p.Y > 0.4 and p.Y < 10.8 then
					local q = Vector2.new(p.X - C.X, p.Z - C.Z)
					local r = muroEn(math.deg(math.atan2(q.Y, q.X)))
					if q.Magnitude < r - 0.02 then
						n += 1
						prof = math.max(prof, r - q.Magnitude)
					end
				end
			end
			dentro += n
			if n > 0 then
				table.insert(peores, string.format("%s(%.1f,%.1f,%.1f) %d v, %.2f", nombre, c.centro.X, c.centro.Y, c.centro.Z, n, prof))
			end
		end
	end
	anotar(string.format("Vertices de objetos dentro del muro de yeso: %d %s", dentro, table.concat(peores, "; ")))
end

-- ============================================================================
-- 6. UV ESTIRADAS DEL CANTO DE LA PUERTA
-- ============================================================================
do
	local m = mallas.PuertaVerde
	local em = m.em
	local datos = {}
	for _, f in ipairs(em:GetFaces()) do
		local vs, us = em:GetFaceVertices(f), em:GetFaceUVs(f)
		if #vs == 3 and #us == 3 then
			local p1, p2, p3 = em:GetPosition(vs[1]), em:GetPosition(vs[2]), em:GetPosition(vs[3])
			local u1, u2, u3 = em:GetUV(us[1]), em:GetUV(us[2]), em:GetUV(us[3])
			local e1, e2 = p2 - p1, p3 - p1
			local cr = e1:Cross(e2)
			if cr.Magnitude > 1e-6 then
				local x = e1.Unit
				local y = cr.Unit:Cross(x)
				local q1, q2 = Vector2.new(e1:Dot(x), e1:Dot(y)), Vector2.new(e2:Dot(x), e2:Dot(y))
				local d1, d2 = u2 - u1, u3 - u1
				local det = q1.X * q2.Y - q2.X * q1.Y
				local a = (d1.X * q2.Y - d2.X * q1.Y) / det
				local b = (d2.X * q1.X - d1.X * q2.X) / det
				local c = (d1.Y * q2.Y - d2.Y * q1.Y) / det
				local d = (d2.Y * q1.X - d1.Y * q2.X) / det
				local s2 = a * a + b * b + c * c + d * d
				local dj = math.abs(a * d - b * c)
				local disc = math.sqrt(math.max(0, s2 * s2 / 4 - dj * dj))
				local smax = math.sqrt(s2 / 2 + disc)
				local smin = math.sqrt(math.max(0, s2 / 2 - disc))
				table.insert(datos, { f = f, vs = vs, n = cr.Unit, dens = math.sqrt(dj), aniso = if smin > 1e-6 then smax / smin else 999, area = cr.Magnitude / 2 })
			end
		end
	end
	-- densidad de referencia: mediana ponderada por area de las caras bien mapeadas
	local buenas = {}
	local areaBuena = 0
	for _, dd in ipairs(datos) do
		if dd.aniso <= ANISOTROPIA_MAXIMA then
			table.insert(buenas, dd)
			areaBuena += dd.area
		end
	end
	table.sort(buenas, function(x, y)
		return x.dens < y.dens
	end)
	local densidad, acum = 0.14, 0
	for _, dd in ipairs(buenas) do
		acum += dd.area
		if acum >= areaBuena / 2 then
			densidad = dd.dens
			break
		end
	end
	local arregladas = 0
	for _, dd in ipairs(datos) do
		if dd.aniso > ANISOTROPIA_MAXIMA then
			-- Proyeccion en caja sobre el plano mas alineado con la cara
			local n = dd.n
			local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
			local nuevos = {}
			for _, v in ipairs(dd.vs) do
				local p = em:GetPosition(v)
				local uv = if ax >= ay and ax >= az then Vector2.new(p.Z, p.Y) elseif ay >= az then Vector2.new(p.X, p.Z) else Vector2.new(p.X, p.Y)
				table.insert(nuevos, em:AddUV(uv * densidad))
			end
			em:SetFaceUVs(dd.f, nuevos)
			arregladas += 1
		end
	end
	if arregladas > 0 then
		m.editada = true
	end
	anotar(string.format("Puerta: %d caras con UV estiradas reproyectadas (densidad %.3f uv/stud)", arregladas, densidad))
end

-- ============================================================================
-- VERIFICACION: caras coplanarias cristal/aro tras la correccion
-- ============================================================================
local function trianguloMundo(m: Malla, f: number): { Vector3 }
	local lista = {}
	for _, v in ipairs(m.em:GetFaceVertices(f)) do
		table.insert(lista, mundo(m, m.em:GetPosition(v)))
	end
	return lista
end

local function areaCoplanaria(a: Malla, b: Malla): number
	local function proy(p: Vector3, eje: number): Vector2
		if eje == 1 then
			return Vector2.new(p.Y, p.Z)
		elseif eje == 2 then
			return Vector2.new(p.X, p.Z)
		end
		return Vector2.new(p.X, p.Y)
	end
	local function orientar(t: { Vector2 }): { Vector2 }
		local s = (t[2].X - t[1].X) * (t[3].Y - t[1].Y) - (t[2].Y - t[1].Y) * (t[3].X - t[1].X)
		return if s < 0 then { t[1], t[3], t[2] } else t
	end
	local function recortar(sujeto: { Vector2 }, clip: { Vector2 }): { Vector2 }
		local salida = sujeto
		for i = 1, #clip do
			local a1, b1 = clip[i], clip[i % #clip + 1]
			local entrada = salida
			salida = {}
			if #entrada == 0 then
				break
			end
			local function dentro(p: Vector2): boolean
				return (b1.X - a1.X) * (p.Y - a1.Y) - (b1.Y - a1.Y) * (p.X - a1.X) >= 0
			end
			local function cruce(p: Vector2, q: Vector2): Vector2
				local den = (a1.X - b1.X) * (p.Y - q.Y) - (a1.Y - b1.Y) * (p.X - q.X)
				local t = ((a1.X - p.X) * (p.Y - q.Y) - (a1.Y - p.Y) * (p.X - q.X)) / den
				return Vector2.new(a1.X + t * (b1.X - a1.X), a1.Y + t * (b1.Y - a1.Y))
			end
			for j = 1, #entrada do
				local p, q = entrada[j], entrada[j % #entrada + 1]
				if dentro(q) then
					if not dentro(p) then
						table.insert(salida, cruce(p, q))
					end
					table.insert(salida, q)
				elseif dentro(p) then
					table.insert(salida, cruce(p, q))
				end
			end
		end
		return salida
	end
	local function area(poly: { Vector2 }): number
		local s = 0
		for i = 1, #poly do
			local p, q = poly[i], poly[i % #poly + 1]
			s += p.X * q.Y - q.X * p.Y
		end
		return math.abs(s) / 2
	end
	local ta, tb = {}, {}
	for _, f in ipairs(a.em:GetFaces()) do
		local t = trianguloMundo(a, f)
		local n = (t[2] - t[1]):Cross(t[3] - t[1])
		if #t == 3 and n.Magnitude > 1e-6 then
			table.insert(ta, { p = t, n = n.Unit })
		end
	end
	for _, f in ipairs(b.em:GetFaces()) do
		local t = trianguloMundo(b, f)
		local n = (t[2] - t[1]):Cross(t[3] - t[1])
		if #t == 3 and n.Magnitude > 1e-6 then
			table.insert(tb, { p = t, n = n.Unit })
		end
	end
	local total = 0
	for _, x in ipairs(ta) do
		for _, y in ipairs(tb) do
			local dot = x.n:Dot(y.n)
			if math.abs(math.abs(dot) - 1) < 0.001 and math.abs(x.n:Dot(x.p[1]) - x.n:Dot(y.p[1])) < 0.01 then
				local n = x.n
				local eje = if math.abs(n.X) >= math.abs(n.Y) and math.abs(n.X) >= math.abs(n.Z) then 1 elseif math.abs(n.Y) >= math.abs(n.Z) then 2 else 3
				local pa = orientar({ proy(x.p[1], eje), proy(x.p[2], eje), proy(x.p[3], eje) })
				local pb = orientar({ proy(y.p[1], eje), proy(y.p[2], eje), proy(y.p[3], eje) })
				local inter = recortar(pa, pb)
				if #inter >= 3 then
					total += area(inter)
				end
			end
		end
	end
	return total
end
anotar(string.format("Area coplanaria cristal/aro tras corregir: %.3f studs2 (antes 7.713)", areaCoplanaria(mallas.Cristal, mallas.Madera)))
anotar(string.format("Ventanas recolocadas: %d", ventanasMovidas))

if MODO == "analizar" then
	for _, m in pairs(mallas) do
		m.em:Destroy()
	end
	return table.concat(informe, "\n")
end

-- ============================================================================
-- RESULTADO: VISTA PREVIA O PUBLICACION
-- ============================================================================
-- Caja nueva de la malla -> Size y CFrame de la MeshPart.
-- Una MeshPart creada desde EditableMesh dibuja los vertices tal cual respecto a su origen, mientras
-- que una malla publicada se puede recentrar en su caja. Para que ambas coincidan con la original
-- (centrada en el origen de malla) la caja se hace simetrica respecto a m.centro con dos triangulos
-- diminutos (0.001 studs) en esquinas opuestas: asi el centro no cambia y el CFrame es el mismo.
local function nuevaCaja(m: Malla): (Vector3, CFrame)
	local em = m.em
	local vmin = Vector3.new(math.huge, math.huge, math.huge)
	local vmax = -vmin
	for _, f in ipairs(em:GetFaces()) do
		for _, v in ipairs(em:GetFaceVertices(f)) do
			local p = em:GetPosition(v)
			vmin = vmin:Min(p)
			vmax = vmax:Max(p)
		end
	end
	local e = (vmax - m.centro):Max(m.centro - vmin)
	if ((vmin + vmax) / 2 - m.centro).Magnitude > 1e-4 then
		local d = 0.001
		local function marca(esquina: Vector3, signo: number)
			local a = em:AddVertex(esquina)
			local b = em:AddVertex(esquina - Vector3.new(d * signo, 0, 0))
			local c = em:AddVertex(esquina - Vector3.new(0, d * signo, 0))
			em:AddTriangle(a, b, c)
		end
		marca(m.centro + e, 1)
		marca(m.centro - e, -1)
	end
	return e * 2, m.parte.CFrame
end

if MODO == "previsualizar" then
	local carpeta = Instance.new("Folder")
	carpeta.Name = "VistaPreviaChozaMinero"
	carpeta.Parent = Workspace
	local n = 0
	for _, m in pairs(mallas) do
		if m.editada then
			local tam, cf = nuevaCaja(m)
			local vista = AssetService:CreateMeshPartAsync(Content.fromObject(m.em))
			vista.Name = m.nombre .. "_Vista"
			vista.Size = tam -- = MeshSize: escala 1
			vista.CFrame = cf
			vista.Anchored = true
			vista.CanCollide = false
			pcall(function()
				vista.TextureID = m.parte.TextureID
			end)
			vista.Parent = carpeta
			m.parte:SetAttribute("TransparenciaAntesVista", m.parte.Transparency)
			m.parte.Transparency = 1
			n += 1
		end
	end
	anotar(string.format("Vista previa: %d mallas en Workspace.VistaPreviaChozaMinero (originales ocultas). Modo 'limpiar' para quitarla.", n))
	return table.concat(informe, "\n")
end

-- glTF 2.0 (un solo archivo, buffer embebido en base64) de una malla corregida. Se usa cuando
-- CreateAssetAsync no esta disponible: el glTF se sube con la API de Assets de Open Cloud como
-- Model y luego se aplica con _G.MALLAS_PULIDAS = { Nombre = idDeMalla, ... }.
local function exportarGltf(m: Malla): string
	local HttpService = game:GetService("HttpService")
	local em = m.em
	local indicePorClave: { [string]: number } = {}
	local pos: { Vector3 } = {}
	local nor: { Vector3 } = {}
	local uvs: { Vector2 } = {}
	local indices: { number } = {}
	for _, f in ipairs(em:GetFaces()) do
		local vs, ns, us = em:GetFaceVertices(f), em:GetFaceNormals(f), em:GetFaceUVs(f)
		for i = 1, #vs do
			local clave = tostring(vs[i]) .. ":" .. tostring(ns[i] or 0) .. ":" .. tostring(us[i] or 0)
			local idx = indicePorClave[clave]
			if not idx then
				idx = #pos
				indicePorClave[clave] = idx
				table.insert(pos, em:GetPosition(vs[i]))
				table.insert(nor, if ns[i] then em:GetNormal(ns[i]) else Vector3.yAxis)
				table.insert(uvs, if us[i] then em:GetUV(us[i]) else Vector2.zero)
			end
			table.insert(indices, idx)
		end
	end
	local n, k = #pos, #indices
	local bytesPos, bytesNor, bytesUv, bytesIdx = n * 12, n * 12, n * 8, k * 4
	local b = buffer.create(bytesPos + bytesNor + bytesUv + bytesIdx)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for i, p in ipairs(pos) do
		local o = (i - 1) * 12
		buffer.writef32(b, o, p.X)
		buffer.writef32(b, o + 4, p.Y)
		buffer.writef32(b, o + 8, p.Z)
		mn = mn:Min(p)
		mx = mx:Max(p)
		local q = nor[i]
		local o2 = bytesPos + (i - 1) * 12
		buffer.writef32(b, o2, q.X)
		buffer.writef32(b, o2 + 4, q.Y)
		buffer.writef32(b, o2 + 8, q.Z)
		local o3 = bytesPos + bytesNor + (i - 1) * 8
		buffer.writef32(b, o3, uvs[i].X)
		buffer.writef32(b, o3 + 4, uvs[i].Y)
	end
	for i, idx in ipairs(indices) do
		buffer.writeu32(b, bytesPos + bytesNor + bytesUv + (i - 1) * 4, idx)
	end
	-- base64
	local alfabeto = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local partes = table.create(math.ceil(buffer.len(b) / 3))
	local total = buffer.len(b)
	for i = 0, total - 1, 3 do
		local a1 = buffer.readu8(b, i)
		local a2 = if i + 1 < total then buffer.readu8(b, i + 1) else 0
		local a3 = if i + 2 < total then buffer.readu8(b, i + 2) else 0
		local v = a1 * 65536 + a2 * 256 + a3
		local c1 = bit32.extract(v, 18, 6) + 1
		local c2 = bit32.extract(v, 12, 6) + 1
		local c3 = bit32.extract(v, 6, 6) + 1
		local c4 = bit32.extract(v, 0, 6) + 1
		local s = string.sub(alfabeto, c1, c1) .. string.sub(alfabeto, c2, c2)
		s ..= if i + 1 < total then string.sub(alfabeto, c3, c3) else "="
		s ..= if i + 2 < total then string.sub(alfabeto, c4, c4) else "="
		table.insert(partes, s)
	end
	local gltf = {
		asset = { version = "2.0", generator = "PulirChozaMinero" },
		scene = 0,
		scenes = { { nodes = { 0 } } },
		nodes = { { mesh = 0, name = m.nombre } },
		meshes = { { name = m.nombre, primitives = { { attributes = { POSITION = 0, NORMAL = 1, TEXCOORD_0 = 2 }, indices = 3, mode = 4 } } } },
		buffers = { { byteLength = buffer.len(b), uri = "data:application/octet-stream;base64," .. table.concat(partes) } },
		bufferViews = {
			{ buffer = 0, byteOffset = 0, byteLength = bytesPos, target = 34962 },
			{ buffer = 0, byteOffset = bytesPos, byteLength = bytesNor, target = 34962 },
			{ buffer = 0, byteOffset = bytesPos + bytesNor, byteLength = bytesUv, target = 34962 },
			{ buffer = 0, byteOffset = bytesPos + bytesNor + bytesUv, byteLength = bytesIdx, target = 34963 },
		},
		accessors = {
			{ bufferView = 0, componentType = 5126, count = n, type = "VEC3", min = { mn.X, mn.Y, mn.Z }, max = { mx.X, mx.Y, mx.Z } },
			{ bufferView = 1, componentType = 5126, count = n, type = "VEC3" },
			{ bufferView = 2, componentType = 5126, count = n, type = "VEC2" },
			{ bufferView = 3, componentType = 5125, count = k, type = "SCALAR" },
		},
	}
	return HttpService:JSONEncode(gltf)
end

if MODO == "exportar" then
	local nombre = (_G :: any).EXPORTAR_MALLA
	;(_G :: any).EXPORTAR_MALLA = nil
	local m = if type(nombre) == "string" then mallas[nombre] else nil
	if not m or not m.editada then
		return "exportar: malla no editada o desconocida: " .. tostring(nombre)
	end
	nuevaCaja(m)
	local texto = exportarGltf(m)
	for _, otra in pairs(mallas) do
		otra.em:Destroy()
	end
	return texto
end

if MODO ~= "aplicar" then
	return "modo desconocido: " .. MODO
end

-- Ids de mallas ya publicadas (Open Cloud) para cuando CreateAssetAsync no esta disponible
local idsPublicados: { [string]: number } = {}
do
	local g = (_G :: any).MALLAS_PULIDAS
	;(_G :: any).MALLAS_PULIDAS = nil
	if type(g) == "table" then
		for k, v in pairs(g) do
			if type(k) == "string" and tonumber(v) then
				idsPublicados[k] = tonumber(v) :: number
			end
		end
	end
end

local grabacion = ChangeHistoryService:TryBeginRecording("PulirChozaMinero")
local publicadas, fallidas = 0, 0
for _, m in pairs(mallas) do
	if m.editada then
		local ok, err = pcall(function()
			local tam, cf = nuevaCaja(m)
			local idAsset: number? = idsPublicados[m.nombre]
			if not idAsset then
				local fuente = AssetService:CreateMeshPartAsync(Content.fromObject(m.em))
				local resultado, id = AssetService:CreateAssetAsync(fuente, Enum.AssetType.Mesh, {
					Name = "CasaMinero_" .. m.nombre .. "_v" .. VERSION,
					Description = "Choza del Minero: malla " .. m.nombre .. " corregida (PulirChozaMinero)",
				})
				if resultado ~= Enum.CreateAssetResult.Success then
					error("CreateAssetAsync: " .. tostring(resultado))
				end
				idAsset = id
			end
			local publicada = AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. tostring(idAsset)), {
				CollisionFidelity = m.parte.CollisionFidelity,
				RenderFidelity = m.parte.RenderFidelity,
			})
			if m.parte:GetAttribute("MallaOriginal") == nil then
				m.parte:SetAttribute("MallaOriginal", m.parte.MeshId) -- para poder volver atras
			end
			m.parte:ApplyMesh(publicada)
			m.parte.Size = tam
			m.parte.CFrame = cf
			anotar(string.format("Publicada %s -> rbxassetid://%s", m.nombre, tostring(idAsset)))
		end)
		if ok then
			publicadas += 1
		else
			fallidas += 1
			anotar("ERROR publicando " .. m.nombre .. ": " .. tostring(err))
		end
	end
end

-- Ajustes de pieza (no requieren publicar)
local farol = modeloChoza:FindFirstChild("LuzFaroles", true)
if farol and farol:IsA("BasePart") and farol:GetAttribute("FarolReducido") ~= true then
	farol.Size *= REDUCCION_FAROL
	farol:SetAttribute("FarolReducido", true)
	anotar("Cristal del farol reducido al " .. math.floor(REDUCCION_FAROL * 100) .. " % (sin caras coplanarias con el hierro)")
end
for _, d in ipairs(modeloChoza:GetDescendants()) do
	if d:IsA("BasePart") and MATERIALES[d.Name] then
		d.Material = MATERIALES[d.Name]
	end
end
anotar("Materiales fisicos asignados por pieza (pasos y densidad coherentes)")

if fallidas == 0 then
	modeloChoza:SetAttribute("PulidoChozaMinero", VERSION)
end
for _, m in pairs(mallas) do
	m.em:Destroy()
end
if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end
anotar(string.format("Mallas publicadas: %d, fallidas: %d", publicadas, fallidas))
local texto = table.concat(informe, "\n")
print("[PulirChozaMinero]\n" .. texto)
return texto
