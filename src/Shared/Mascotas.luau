--!strict
-- Mascotas (ReplicatedStorage.Mascotas): definiciones compartidas (servidor y cliente) de las MASCOTAS
-- acompanantes, al estilo de Terraria. (No confundir con la MONTURA: el caballo va con [V], ver ConfigMontura.)
--
--   * Cada mascota se invoca con un objeto "invocador" (Tool UNICA, ObjetosUnicos) con los atributos
--     TipoObjeto = "Mascota" y Mascota = <id de la criatura>. No se lleva en la mano: va en la ranura MASCOTA
--     de la mochila (AM1, la del simbolo de la cara de conejo y el corazon). Mientras esta en AM1 la mascota
--     acompana al jugador; al quitarla, moverla a la mochila o borrarla, desaparece.
--   * SistemaInventario publica el atributo MascotaActiva (id de la criatura o "") del Player; cada cliente
--     dibuja y anima en local las mascotas de todos los jugadores (MascotasJugadores: sin trafico de red).
--   * Se compran en el establo, al Caballero Jinete (SistemaMontura) con Oro y materiales; SistemaMascotas
--     crea las Tools, las entrega y las repone al reaparecer.
--   * Son decorativas (como en Terraria).

local Mascotas = {}

Mascotas.TIPO = "Mascota" -- atributo TipoObjeto de las Tools invocadoras
Mascotas.RANURA = "AM1" -- ranura de SistemaInventario
Mascotas.VISUAL = "VisualMascota" -- Model dentro de la Tool (vista 3D del inventario)
Mascotas.ATRIBUTO_ACTIVA = "MascotaActiva" -- atributo del Player: id de la criatura invocada ("" = ninguna)
Mascotas.ATRIBUTO_MASCOTA = "Mascota" -- atributo de la Tool: id de la criatura que invoca

-- "Slime" (2026-12-05): salta como un slime de Minecraft (aplastarse -> salto estirado -> aterrizaje aplastado)
export type Movimiento = "Saltar" | "Flotar" | "Volar" | "Slime"

export type Definicion = {
	nombre: string, -- Tool.Name del invocador (id del inventario)
	visible: string, -- nombre del invocador
	criatura: string, -- id de la mascota que aparece
	nombreCriatura: string,
	marca: string, -- IntValue del Perfil: "lo tiene comprado"
	orden: number,
	oro: number,
	materiales: { [string]: number }, -- coste extra en materiales del Perfil
	descripcion: string,
	movimiento: Movimiento,
	altura: number, -- studs sobre el suelo (Flotar) o respecto a la cadera del dueno (Volar)
	luz: Color3?, -- PointLight de la mascota (nil = sin luz)
	soloBotin: boolean?, -- true = no se vende en el establo: solo se consigue como botin (BotinEnemigos)
	origen: string?, -- de donde sale (detalle del inventario)
}

-- (2026-12-04, tarde) La tienda se queda con una sola mascota: la Zanahoria Carmesí (antes Zanahoria Dorada).
-- Mismo diseno de zanahoria, ahora roja. Se retiraron el Farol de Hada y el Huevo de Dragón.
local DEFINICIONES: { [string]: Definicion } = {
	ZanahoriaCarmesi = {
		nombre = "ZanahoriaCarmesi",
		visible = "Zanahoria Carmesí",
		criatura = "Conejo",
		nombreCriatura = "Conejo de las Praderas",
		marca = "TieneZanahoriaCarmesi",
		orden = 1,
		oro = 150,
		materiales = {},
		descripcion = "Un conejito blanco te sigue a saltitos a todas partes.",
		movimiento = "Saltar",
		altura = 0,
		luz = nil,
	},
	-- (2026-12-05) Botin del 10% del Espiritu Amatista (Minas de Amatista). No se vende.
	AmatistaReluciente = {
		nombre = "AmatistaReluciente",
		visible = "Amatista Reluciente",
		criatura = "SlimeAmatista",
		nombreCriatura = "Slime Amatista",
		marca = "TieneAmatistaReluciente",
		orden = 2,
		oro = 0,
		materiales = {},
		descripcion = "Un slime rosa translúcido con cristales de amatista te sigue dando saltos blanditos.",
		movimiento = "Slime",
		altura = 0,
		luz = Color3.fromRGB(255, 120, 210),
		soloBotin = true,
		origen = "Botín del Espíritu Amatista (Minas de Amatista).",
	},
}
Mascotas.DEFINICIONES = DEFINICIONES
-- Todos los invocadores (plantillas, objetos unicos, inventario) y los que se venden en el establo
Mascotas.ORDEN = { "ZanahoriaCarmesi", "AmatistaReluciente" } :: { string }
Mascotas.TIENDA = { "ZanahoriaCarmesi" } :: { string }

Mascotas.NOMBRES_MATERIALES = {
	Savia = "Savia",
	Cuarzo = "Cuarzo",
	Tela = "Telaraña",
	LingoteHierro = "Lingotes de Hierro",
} :: { [string]: string }

function Mascotas.definicion(nombre: string?): Definicion?
	if not nombre then
		return nil
	end
	return DEFINICIONES[nombre]
end

function Mascotas.es(nombre: string?): boolean
	return nombre ~= nil and DEFINICIONES[nombre] ~= nil
end

-- Definicion a partir del id de la CRIATURA ("Conejo")
function Mascotas.porCriatura(criatura: string?): Definicion?
	if not criatura then
		return nil
	end
	for _, d in pairs(DEFINICIONES) do
		if d.criatura == criatura then
			return d
		end
	end
	return nil
end

-- "400 Oro + 6 Savia"
function Mascotas.textoCoste(nombre: string): string
	local d = DEFINICIONES[nombre]
	if not d then
		return ""
	end
	local partes = { string.format("%d Oro", d.oro) }
	for material, n in pairs(d.materiales) do
		table.insert(partes, string.format("%d %s", n, Mascotas.NOMBRES_MATERIALES[material] or material))
	end
	return table.concat(partes, " + ")
end

--------------------------------------------------------------------------------
-- Modelos (Parts, sin mallas externas)
--------------------------------------------------------------------------------
-- Cada pieza guarda en atributos:
--   Grupo   = "Cuerpo" | "OrejaIzq" | "OrejaDer" | "AlaIzq" | "AlaDer" | "Cola"  (lo anima MascotasJugadores)
--   Reposo  = CFrame de la pieza respecto al pivote del modelo
--   Pivote  = punto (respecto al pivote del modelo) sobre el que gira su grupo
-- El frente de las criaturas es -Z. El pivote del Conejo esta en el suelo (centro del cuerpo en las demas).

local function pieza(modelo: Model, nombre: string, grupo: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, forma: Enum.PartType?, pivote: Vector3?): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	p.Size = tam
	p.CFrame = cf
	p.Material = material
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if forma then
		p.Shape = forma
	end
	p:SetAttribute("Grupo", grupo)
	p:SetAttribute("Reposo", cf)
	p:SetAttribute("Pivote", pivote or Vector3.zero)
	p.Parent = modelo
	return p
end

local CF, V3 = CFrame.new, Vector3.new
local BOLA, CIL = Enum.PartType.Ball, Enum.PartType.Cylinder
local LISO, NEON, VIDRIO, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Glass, Enum.Material.Metal

local function conejo(m: Model)
	local blanco = Color3.fromRGB(246, 244, 238)
	local rosa = Color3.fromRGB(242, 150, 170)
	local negro = Color3.fromRGB(24, 22, 26)
	pieza(m, "Cuerpo", "Cuerpo", V3(1, 1, 1), CF(0, 0.55, 0.12), LISO, blanco, BOLA)
	pieza(m, "Grupa", "Cuerpo", V3(0.95, 0.95, 0.95), CF(0, 0.5, 0.45), LISO, blanco, BOLA)
	pieza(m, "Cabeza", "Cuerpo", V3(0.78, 0.78, 0.78), CF(0, 0.98, -0.36), LISO, blanco, BOLA)
	for _, x in ipairs({ -1, 1 }) do
		pieza(m, "Moflete", "Cuerpo", V3(0.4, 0.4, 0.4), CF(x * 0.17, 0.86, -0.6), LISO, blanco, BOLA)
		pieza(m, "Ojo", "Cuerpo", V3(0.15, 0.15, 0.15), CF(x * 0.2, 1.06, -0.66), LISO, negro, BOLA)
		pieza(m, "Brillo", "Cuerpo", V3(0.05, 0.05, 0.05), CF(x * 0.18, 1.1, -0.73), NEON, Color3.new(1, 1, 1), BOLA)
		local grupo = if x < 0 then "OrejaIzq" else "OrejaDer"
		local base = V3(x * 0.16, 1.28, -0.3)
		pieza(m, "Oreja", grupo, V3(0.2, 0.78, 0.1), CF(x * 0.2, 1.64, -0.3) * CFrame.Angles(0, 0, -x * 0.16), LISO, blanco, nil, base)
		pieza(m, "OrejaInterior", grupo, V3(0.11, 0.56, 0.04), CF(x * 0.2, 1.62, -0.36) * CFrame.Angles(0, 0, -x * 0.16), LISO, rosa, nil, base)
		pieza(m, "Mano", "Cuerpo", V3(0.28, 0.28, 0.28), CF(x * 0.2, 0.14, -0.18), LISO, blanco, BOLA)
		pieza(m, "Pie", "Cuerpo", V3(0.26, 0.16, 0.5), CF(x * 0.3, 0.08, 0.55), LISO, blanco)
	end
	pieza(m, "Nariz", "Cuerpo", V3(0.12, 0.12, 0.12), CF(0, 0.95, -0.75), LISO, rosa, BOLA)
	pieza(m, "Cola", "Cola", V3(0.4, 0.4, 0.4), CF(0, 0.62, 0.92), LISO, blanco, BOLA, V3(0, 0.6, 0.8))
end

--------------------------------------------------------------------------------
-- SLIME AMATISTA (2026-12-05)
--------------------------------------------------------------------------------
-- Segun la referencia diseño3d/Extra/SlimeRosaAmatista.jpg: cuboide achaflanado de baja poligonizacion de slime
-- ROSA VIBRANTE translucido (capa exterior de cristal + nucleo mas denso), esquirlas de amatista purpura
-- incrustadas cerca de todas las caras, DOS racimos de amatista en las esquinas de lo alto de la cabeza y, en la
-- cara frontal (-Z), dos ojos grandes redondos y FACETADOS gris carbon con brillos y mejillas ovaladas coral.
--
-- ESQUELETO SIMPLE (para el squash and stretch): cada pieza lleva el atributo Hueso:
--   "Centro" -> se DEFORMA con el cuerpo: su tamano y su posicion se escalan con (sx, sy, sz) respecto al
--               pivote (centro de la base), asi la masa se aplasta y se estira como una malla con piel;
--   "Cima"   -> va pegada a la tapa: su posicion sigue la escala pero su tamano no (cristales rigidos);
--   "Cara"   -> pegada a la cara frontal: igual que Cima (ojos y mejillas no se deforman).
-- MascotasJugadores aplica la deformacion cada frame (ver animarSlime). Pivote en el suelo, frente -Z.

Mascotas.SLIME = {
	ancho = 1.7, -- X
	alto = 1.45, -- Y
	fondo = 1.6, -- Z
}

local function slimeAmatista(m: Model)
	local S = Mascotas.SLIME
	local rosa = Color3.fromRGB(255, 96, 196)
	local rosaNucleo = Color3.fromRGB(236, 64, 172)
	local purpura = Color3.fromRGB(112, 40, 176)
	local lila = Color3.fromRGB(206, 160, 255)
	local mejilla = Color3.fromRGB(255, 128, 112) -- coral, como en la referencia

	local function p(nombre: string, hueso: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, transp: number?, forma: Enum.PartType?): Part
		local q = pieza(m, nombre, "Cuerpo", tam, cf, mat, color, forma)
		q.Transparency = transp or 0
		q:SetAttribute("Hueso", hueso)
		q:SetAttribute("TamReposo", tam)
		return q
	end
	-- Cristal de amatista (prisma + punta en dos cunas) como piezas de la mascota
	-- (Medido en Studio: con Glass los cristales salian rosa palido a traves del gel. Los de dentro brillan
	-- (Neon) y los de la cabeza son purpura macizo con la punta lila.)
	local function cristal(nombre: string, hueso: string, base: CFrame, ancho: number, alto: number, color: Color3)
		local cuerpo = alto * 0.68
		local interior = hueso == "Centro"
		p(nombre, hueso, V3(ancho, cuerpo, ancho), base * CF(0, cuerpo / 2, 0), if interior then NEON else LISO, color, if interior then 0.15 else 0)
		local h = alto - cuerpo
		for _, lado in ipairs({ -1, 1 }) do
			local w = Instance.new("WedgePart")
			w.Name = nombre .. "Punta"
			w.Anchored, w.CanCollide, w.CanTouch, w.CanQuery, w.CastShadow, w.Massless = true, false, false, false, false, true
			w.Size = V3(ancho, h, ancho / 2)
			local cf = base * CF(0, cuerpo + h / 2, lado * ancho / 4) * CFrame.Angles(0, if lado > 0 then math.pi else 0, 0)
			w.CFrame = cf
			w.Material = if interior then NEON else LISO
			w.Color = if interior then Color3.fromRGB(200, 140, 255) else lila
			w.Transparency = if interior then 0.15 else 0
			w:SetAttribute("Grupo", "Cuerpo")
			w:SetAttribute("Reposo", cf)
			w:SetAttribute("Pivote", Vector3.zero)
			w:SetAttribute("Hueso", hueso)
			w:SetAttribute("TamReposo", w.Size)
			w.Parent = m
		end
	end

	local yC = S.alto / 2
	-- Capa exterior translucida (el "gel") y nucleo mas denso
	p("Gel", "Centro", V3(S.ancho, S.alto, S.fondo), CF(0, yC, 0), VIDRIO, rosa, 0.42)
	local nucleo = p("Nucleo", "Centro", V3(S.ancho * 0.66, S.alto * 0.62, S.fondo * 0.62), CF(0, yC - 0.05, 0.05), LISO, rosaNucleo, 0.35)
	-- Chaflanes de las aristas verticales (cuboide redondeado de baja poli): prismas finos girados 45 grados
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			p("Chaflan", "Centro", V3(0.22, S.alto * 0.92, 0.22), CF(x * (S.ancho / 2 - 0.02), yC, z * (S.fondo / 2 - 0.02)) * CFrame.Angles(0, math.rad(45), 0), VIDRIO, rosa, 0.5)
		end
	end
	-- Esquirlas de amatista incrustadas dentro del gel, repartidas cerca de TODAS las caras (como en la imagen de
	-- referencia diseño3d/Extra/SlimeRosaAmatista.jpg: se ven desde el frente, el lado y la espalda)
	local dentro = {
		-- x, y, z, giro, ancho
		{ -0.5, 0.42, -0.62, 0.6, 0.15 }, -- frente, bajo los ojos
		{ 0.18, 0.28, -0.62, -0.7, 0.13 },
		{ -0.62, 0.95, 0.1, 1.1, 0.16 }, -- lado izquierdo
		{ -0.64, 0.4, -0.25, -0.4, 0.13 },
		{ 0.63, 0.85, -0.15, 0.8, 0.17 }, -- lado derecho
		{ 0.62, 0.35, 0.3, -1.2, 0.14 },
		{ -0.3, 0.5, 0.62, 0.9, 0.16 }, -- espalda
		{ 0.35, 0.95, 0.6, -0.5, 0.15 },
		{ 0.05, 0.3, 0.6, 1.4, 0.12 },
		{ 0.1, 0.75, 0.1, 0.3, 0.13 }, -- centro
	}
	for i, c in ipairs(dentro) do
		cristal("CristalInterior" .. i, "Centro", CF(c[1], c[2], c[3]) * CFrame.Angles(c[4], c[4] * 1.7, c[4] * 0.6), c[5], c[5] * 2.2, if i % 2 == 0 then purpura else Color3.fromRGB(160, 80, 230))
	end
	-- Dos racimos de amatista en las esquinas de lo alto de la cabeza (salen de la tapa hacia arriba y afuera)
	local yTapa = S.alto - 0.05
	for _, lado in ipairs({ -1, 1 }) do
		local raiz = CF(lado * 0.48, yTapa, 0.02)
		local cristales = {
			-- dx, dz, inclinacion lateral, inclinacion adelante, ancho, alto, color
			{ 0, 0, 0.12, 0, 0.22, 0.78, purpura },
			{ 0.15, 0.05, 0.55, 0.15, 0.16, 0.52, Color3.fromRGB(150, 70, 220) },
			{ -0.14, 0.04, -0.35, -0.1, 0.15, 0.48, Color3.fromRGB(170, 96, 236) },
			{ 0.03, -0.14, 0.2, -0.5, 0.14, 0.42, purpura },
			{ 0.05, 0.16, 0.25, 0.55, 0.13, 0.38, Color3.fromRGB(150, 70, 220) },
		}
		for i, c in ipairs(cristales) do
			cristal(
				"CristalCima" .. (if lado < 0 then "Izq" else "Der") .. i,
				"Cima",
				raiz * CF(lado * c[1], 0, c[2]) * CFrame.Angles(c[4], 0, -lado * c[3]),
				c[5],
				c[6],
				c[7]
			)
		end
	end
	-- Ojos grandes, redondos y abombados, gris carbon brillante (cristal pulido, como gemas talladas), hundidos a
	-- medias en la cara, con un brillo grande y otro pequeno. (Medido en Studio: con placas octogonales encima
	-- para marcar facetas los ojos parecian estrellas; la bola sola se parece mas a la referencia.)
	local zCara = -S.fondo / 2
	for _, x in ipairs({ -1, 1 }) do
		local centro = CF(x * 0.4, yC + 0.1, zCara)
		p("Ojo", "Cara", V3(0.5, 0.5, 0.5), centro * CF(0, 0, 0.1), VIDRIO, Color3.fromRGB(44, 38, 56), 0, BOLA).Reflectance = 0.25
		p("BrilloOjo", "Cara", V3(0.11, 0.11, 0.04), centro * CF(-x * 0.06, 0.08, -0.15) * CFrame.Angles(0, 0, math.rad(45)), NEON, Color3.new(1, 1, 1))
		p("BrilloOjoPeq", "Cara", V3(0.05, 0.05, 0.04), centro * CF(x * 0.08, -0.07, -0.14), NEON, Color3.fromRGB(230, 220, 255))
		-- Mejilla coral ovalada, bajo cada ojo y un poco hacia fuera (disco: el eje del Cylinder es X)
		p("Mejilla", "Cara", V3(0.05, 0.19, 0.31), CF(x * 0.57, yC - 0.27, zCara - 0.02) * CFrame.Angles(0, math.rad(90), 0), LISO, mejilla, 0, CIL)
	end
	-- (2026-12-05) Boca: sonrisa abierta entre los ojos y las mejillas: ovalo ancho y bajo ciruela oscuro, lengua
	-- rosa en la parte de abajo y comisuras curvadas hacia arriba. En el hueso Cara: sigue a la cara al botar sin
	-- deformarse. (Un Cylinder o una Ball de Roblox siempre son redondos; el ovalo es un elipsoide: SpecialMesh
	-- Sphere, que se estira al tamano de la pieza.)
	local yBoca = yC - 0.2
	local ciruela = Color3.fromRGB(86, 22, 58)
	local function ovalo(nombre: string, tam: Vector3, cf: CFrame, color: Color3)
		local q = p(nombre, "Cara", tam, cf, LISO, color)
		local malla = Instance.new("SpecialMesh")
		malla.MeshType = Enum.MeshType.Sphere
		malla.Parent = q
	end
	ovalo("Boca", V3(0.3, 0.14, 0.05), CF(0, yBoca, zCara - 0.02), ciruela)
	ovalo("Lengua", V3(0.16, 0.07, 0.05), CF(0, yBoca - 0.03, zCara - 0.035), Color3.fromRGB(255, 112, 150))
	for _, x in ipairs({ -1, 1 }) do
		-- Comisura: trazo corto que sube desde el extremo del ovalo
		p("Comisura", "Cara", V3(0.1, 0.035, 0.03), CF(x * 0.17, yBoca + 0.035, zCara - 0.03) * CFrame.Angles(0, 0, x * math.rad(38)), LISO, ciruela)
	end
	-- Luz rosa interior
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(255, 120, 210)
	luz.Brightness = 0.9
	luz.Range = 9
	luz.Shadows = false
	luz.Parent = nucleo
end

-- Modelo de la criatura (todas las piezas ancladas y sin colision), pivote en el origen.
function Mascotas.construirMascota(criatura: string): Model
	local m = Instance.new("Model")
	m.Name = "Mascota_" .. criatura
	if criatura == "SlimeAmatista" then
		slimeAmatista(m)
	else
		conejo(m)
	end
	m.WorldPivot = CFrame.identity
	return m
end

-- Amatista Reluciente: gema de amatista facetada (bipiramide) que brilla por dentro, engastada en
-- una gota de slime rosa, con un aro de laton y destellos.
local function iconoAmatistaReluciente(m: Model)
	local purpura = Color3.fromRGB(140, 60, 210)
	local lila = Color3.fromRGB(220, 180, 255)
	local rosa = Color3.fromRGB(255, 96, 196)
	-- Gota de slime (base) y aro
	-- (una Ball no admite tamano desigual: la gota es un disco grueso con una bola encima)
	pieza(m, "GotaSlime", "Cuerpo", V3(0.45, 1.6, 1.6), CF(0, -0.8, 0) * CFrame.Angles(0, 0, math.rad(90)), VIDRIO, rosa, CIL).Transparency = 0.25
	pieza(m, "GotaSlimeCima", "Cuerpo", V3(1.15, 1.15, 1.15), CF(0, -0.62, 0), VIDRIO, rosa, BOLA).Transparency = 0.35
	pieza(m, "Aro", "Cuerpo", V3(0.14, 1.25, 1.25), CF(0, -0.42, 0) * CFrame.Angles(0, 0, math.rad(90)), METAL, Color3.fromRGB(214, 170, 72), CIL)
	-- Gema facetada: un cubo apoyado sobre un vertice (se ve como una gema de caras triangulares) y otro mas
	-- pequeno girado por dentro que multiplica las facetas. (Medido en Studio: con cuatro pares de cunas la gema
	-- parecia una caja con tejado.)
	local vertice = CFrame.Angles(math.rad(45), 0, math.rad(35.264))
	pieza(m, "Gema", "Cuerpo", V3(0.95, 0.95, 0.95), CF(0, 0.1, 0) * vertice, VIDRIO, purpura).Transparency = 0.1
	pieza(m, "GemaFacetas", "Cuerpo", V3(0.8, 0.8, 0.8), CF(0, 0.1, 0) * CFrame.Angles(0, math.rad(45), 0) * vertice, VIDRIO, Color3.fromRGB(176, 104, 240)).Transparency = 0.25
	pieza(m, "CorazonGema", "Cuerpo", V3(0.42, 0.42, 0.42), CF(0, 0.1, 0), NEON, lila, BOLA)
	for i, d in ipairs({ V3(0.75, 0.6, 0.2), V3(-0.7, 0.25, 0.3), V3(0.3, 1.1, -0.1) }) do
		pieza(m, "Destello" .. i, "Cuerpo", V3(0.12, 0.12, 0.12), CF(d) * CFrame.Angles(0, 0, math.rad(45)), NEON, Color3.fromRGB(255, 220, 250))
	end
end

-- Icono 3D del invocador (inventario, menu del establo): recto y centrado, con el frente hacia +Z.
function Mascotas.construirIcono(nombre: string): Model
	local m = Instance.new("Model")
	m.Name = Mascotas.VISUAL
	if nombre == "AmatistaReluciente" then
		iconoAmatistaReluciente(m)
		local cfI, _ = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(cfI.Position)
		return m
	end
	-- Zanahoria Carmesí: mismo diseno que la antigua dorada, con el cuerpo rojo carmesí.
	local carmesi = Color3.fromRGB(190, 24, 44)
	local carmesiOscuro = Color3.fromRGB(132, 12, 30)
	local tramos = { { 0.72, 0.4 }, { 0.6, 0.0 }, { 0.46, -0.4 }, { 0.3, -0.78 }, { 0.14, -1.08 } }
	for i, t in ipairs(tramos) do
		pieza(m, "Tramo" .. i, "Cuerpo", V3(0.42, t[1], t[1]), CF(0, t[2], 0) * CFrame.Angles(0, 0, math.rad(90)), METAL, if i % 2 == 0 then carmesiOscuro else carmesi, CIL)
	end
	local verde = Color3.fromRGB(86, 176, 72)
	for i, a in ipairs({ -0.35, 0, 0.35 }) do
		pieza(m, "Hoja" .. i, "Cuerpo", V3(0.14, 0.7, 0.1), CF(math.sin(a) * 0.3, 0.92, 0) * CFrame.Angles(0, 0, -a), LISO, verde)
	end
	pieza(m, "Destello", "Cuerpo", V3(0.16, 0.16, 0.16), CF(0.2, 0.2, 0.34), NEON, Color3.fromRGB(255, 210, 210), BOLA)
	-- Pivote recto y centrado: si no, el Model hereda el giro de una pieza y sale torcido en el ViewportFrame
	local cf, _ = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position)
	return m
end

return Mascotas
