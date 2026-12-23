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
		descripcion = "Un conejito blanco con pañuelo carmesí te sigue a saltos a todas partes.",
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
		descripcion = "Un cubo de slime rosa con una corona de amatista te sigue dando saltos blanditos.",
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
--   Grupo   = "Cuerpo" | "Cabeza" | "OrejaIzq" | "OrejaDer" | "PataDel" | "PataTras" | "Cola" | "AlaIzq" | "AlaDer"
--             (lo anima MascotasJugadores; las orejas cuelgan de la cabeza)
--   Reposo  = CFrame de la pieza respecto al pivote del modelo
--   Pivote  = punto (respecto al pivote del modelo) sobre el que gira su grupo
-- El frente de las criaturas es -Z. El pivote del Conejo esta en el suelo (centro del cuerpo en las demas).

local function pieza(modelo: Model, nombre: string, grupo: string, tam: Vector3, cf: CFrame, material: Enum.Material, color: Color3, pivote: Vector3?): Part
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
	p:SetAttribute("Grupo", grupo)
	p:SetAttribute("Reposo", cf)
	p:SetAttribute("Pivote", pivote or Vector3.zero)
	p.Parent = modelo
	return p
end

local CF, V3 = CFrame.new, Vector3.new
local LISO, NEON, VIDRIO, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Glass, Enum.Material.Metal

-- (2026-12-23) CONEJO EN BLOQUES: misma talla cuadrada que enemigos y NPC. Pecho y grupa a dos alturas, cabeza de una
-- pieza con hocico, orejas de punta tostada y un panuelo carmesi con cascabel (el color de su zanahoria).
local function conejo(m: Model)
	local blanco, crema = Color3.fromRGB(244, 241, 234), Color3.fromRGB(226, 216, 200)
	local tostado, rosa = Color3.fromRGB(176, 142, 108), Color3.fromRGB(236, 146, 164)
	local negro, carmesi = Color3.fromRGB(26, 22, 28), Color3.fromRGB(178, 28, 46)
	local cuello = V3(0, 0.86, -0.34)
	-- Cuerpo
	pieza(m, "Grupa", "Cuerpo", V3(0.98, 0.86, 0.72), CF(0, 0.6, 0.42), LISO, blanco)
	pieza(m, "Pecho", "Cuerpo", V3(0.8, 0.7, 0.72), CF(0, 0.6, -0.14), LISO, blanco)
	pieza(m, "Pechera", "Cuerpo", V3(0.52, 0.44, 0.08), CF(0, 0.52, -0.52), LISO, crema)
	pieza(m, "Lomo", "Cuerpo", V3(0.6, 0.08, 0.5), CF(0, 1.05, 0.42), LISO, tostado)
	-- Panuelo y cascabel
	pieza(m, "Panuelo", "Cuerpo", V3(0.86, 0.16, 0.6), CF(0, 0.92, -0.26), Enum.Material.Fabric, carmesi)
	pieza(m, "PanueloPico", "Cuerpo", V3(0.3, 0.3, 0.08), CF(0, 0.76, -0.58) * CFrame.Angles(0, 0, math.rad(45)), Enum.Material.Fabric, carmesi)
	pieza(m, "Cascabel", "Cuerpo", V3(0.15, 0.15, 0.12), CF(0, 0.74, -0.64), METAL, Color3.fromRGB(226, 178, 62))
	-- Cabeza
	pieza(m, "Cabeza", "Cabeza", V3(0.78, 0.68, 0.7), CF(0, 1.3, -0.46), LISO, blanco, cuello)
	pieza(m, "Hocico", "Cabeza", V3(0.44, 0.28, 0.12), CF(0, 1.14, -0.86), LISO, crema, cuello)
	pieza(m, "Nariz", "Cabeza", V3(0.16, 0.1, 0.06), CF(0, 1.24, -0.93), LISO, rosa, cuello)
	pieza(m, "Dientes", "Cabeza", V3(0.14, 0.1, 0.05), CF(0, 0.98, -0.89), LISO, Color3.new(1, 1, 1), cuello)
	-- Cola
	pieza(m, "Cola", "Cola", V3(0.36, 0.36, 0.28), CF(0, 0.76, 0.9), LISO, crema, V3(0, 0.74, 0.76))
	for _, x in ipairs({ -1, 1 }) do
		pieza(m, "Ojo", "Cabeza", V3(0.14, 0.19, 0.05), CF(x * 0.25, 1.38, -0.81), LISO, negro, cuello)
		pieza(m, "Brillo", "Cabeza", V3(0.05, 0.06, 0.03), CF(x * 0.22, 1.43, -0.84), NEON, Color3.new(1, 1, 1), cuello)
		-- Orejas
		local grupo = if x < 0 then "OrejaIzq" else "OrejaDer"
		local base = V3(x * 0.2, 1.62, -0.36)
		local oreja = CF(base) * CFrame.Angles(math.rad(6), 0, -x * math.rad(7))
		pieza(m, "Oreja", grupo, V3(0.24, 0.66, 0.14), oreja * CF(0, 0.33, 0), LISO, blanco, base)
		pieza(m, "OrejaPunta", grupo, V3(0.24, 0.18, 0.14), oreja * CF(0, 0.75, 0), LISO, tostado, base)
		pieza(m, "OrejaInterior", grupo, V3(0.12, 0.54, 0.04), oreja * CF(0, 0.34, -0.07), LISO, rosa, base)
		-- Patas
		pieza(m, "Mano", "PataDel", V3(0.24, 0.4, 0.26), CF(x * 0.25, 0.2, -0.26), LISO, blanco, V3(0, 0.4, -0.22))
		pieza(m, "Muslo", "PataTras", V3(0.2, 0.46, 0.52), CF(x * 0.52, 0.42, 0.44), LISO, blanco, V3(0, 0.46, 0.52))
		pieza(m, "Pie", "PataTras", V3(0.28, 0.16, 0.64), CF(x * 0.44, 0.08, 0.3), LISO, crema, V3(0, 0.46, 0.52))
	end
end

--------------------------------------------------------------------------------
-- SLIME AMATISTA (2026-12-05)
--------------------------------------------------------------------------------
-- (2026-12-23) EN BLOQUES, como los enemigos: cubo de slime ROSA translucido con un faldon mas ancho abajo y una tapa
-- mas estrecha arriba, nucleo macizo, unas pocas esquirlas de amatista dentro, una corona de tres cristales y cara de
-- piezas cuadradas (ojos carbon con brillo, mejillas coral y sonrisa). Antes: 10 esquirlas, 10 cristales en la cabeza
-- con ojos de bola y chaflanes, segun diseño3d/Extra/SlimeRosaAmatista.jpg.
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

	local function p(nombre: string, hueso: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, transp: number?): Part
		local q = pieza(m, nombre, "Cuerpo", tam, cf, mat, color)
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
	-- Gel translucido: cuerpo, faldon y tapa. (SmoothPlastic y no Glass: el cristal oculta lo translucido de detras)
	p("Gel", "Centro", V3(S.ancho, S.alto - 0.2, S.fondo), CF(0, (S.alto - 0.2) / 2 + 0.06, 0), LISO, rosa, 0.38)
	p("GelFaldon", "Centro", V3(S.ancho + 0.2, 0.34, S.fondo + 0.2), CF(0, 0.17, 0), LISO, rosa, 0.25)
	p("GelTapa", "Centro", V3(S.ancho - 0.36, 0.14, S.fondo - 0.36), CF(0, S.alto - 0.07, 0), LISO, Color3.fromRGB(255, 140, 214), 0.25)
	local nucleo = p("Nucleo", "Centro", V3(S.ancho * 0.56, S.alto * 0.5, S.fondo * 0.52), CF(0, yC - 0.05, 0.1), LISO, rosaNucleo)
	-- Esquirlas dentro del gel, una cerca de cada cara
	for i, c in ipairs({
		{ -0.58, 0.8, 0.2, 0.5, 0.17 }, -- x, y, z, giro, ancho
		{ 0.6, 0.5, 0.1, -0.5, 0.16 },
		{ 0.3, 0.78, 0.54, 0.4, 0.17 },
		{ -0.34, 0.44, 0.6, -0.6, 0.15 },
	}) do
		cristal("CristalInterior" .. i, "Centro", CF(c[1], c[2], c[3]) * CFrame.Angles(c[4], 0, c[4]), c[5], c[5] * 2, if i % 2 == 0 then purpura else Color3.fromRGB(160, 80, 230))
	end
	-- Corona: un cristal grande y dos pequenos
	for i, c in ipairs({
		{ 0, 0.12, 0, 0.32, 0.86 }, -- x, z, inclinacion, ancho, alto
		{ -0.36, 0.02, 0.32, 0.24, 0.54 },
		{ 0.36, 0.02, -0.32, 0.24, 0.6 },
	}) do
		cristal("CristalCima" .. i, "Cima", CF(c[1], S.alto - 0.06, c[2]) * CFrame.Angles(0, 0, c[3]), c[4], c[5], if i == 1 then purpura else Color3.fromRGB(150, 70, 220))
	end
	-- Cara de piezas cuadradas
	local zCara = -S.fondo / 2
	local carbon, ciruela = Color3.fromRGB(40, 32, 52), Color3.fromRGB(92, 22, 62)
	for _, x in ipairs({ -1, 1 }) do
		p("Ojo", "Cara", V3(0.32, 0.4, 0.08), CF(x * 0.4, yC + 0.14, zCara - 0.02), LISO, carbon)
		p("BrilloOjo", "Cara", V3(0.12, 0.13, 0.04), CF(x * 0.4 - 0.07, yC + 0.24, zCara - 0.06), NEON, Color3.new(1, 1, 1))
		p("Mejilla", "Cara", V3(0.24, 0.12, 0.05), CF(x * 0.6, yC - 0.2, zCara - 0.02), LISO, mejilla)
		p("Comisura", "Cara", V3(0.09, 0.09, 0.05), CF(x * 0.2, yC - 0.13, zCara - 0.02), LISO, ciruela)
	end
	p("Boca", "Cara", V3(0.34, 0.13, 0.05), CF(0, yC - 0.22, zCara - 0.02), LISO, ciruela)
	p("Lengua", "Cara", V3(0.18, 0.06, 0.05), CF(0, yC - 0.25, zCara - 0.035), LISO, Color3.fromRGB(255, 112, 150))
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
	-- Cubo de slime con faldon y aro de laton (2026-12-23: en bloques, como la mascota)
	pieza(m, "GotaSlime", "Cuerpo", V3(1.6, 0.36, 1.6), CF(0, -0.86, 0), LISO, rosa).Transparency = 0.15
	pieza(m, "GotaSlimeCima", "Cuerpo", V3(1.24, 0.46, 1.24), CF(0, -0.5, 0), LISO, rosa).Transparency = 0.25
	pieza(m, "Aro", "Cuerpo", V3(1.34, 0.14, 1.34), CF(0, -0.42, 0), METAL, Color3.fromRGB(214, 170, 72))
	-- Gema facetada: un cubo apoyado sobre un vertice (se ve como una gema de caras triangulares) y otro mas
	-- pequeno girado por dentro que multiplica las facetas. (Medido en Studio: con cuatro pares de cunas la gema
	-- parecia una caja con tejado.)
	local vertice = CFrame.Angles(math.rad(45), 0, math.rad(35.264))
	pieza(m, "Gema", "Cuerpo", V3(0.95, 0.95, 0.95), CF(0, 0.1, 0) * vertice, VIDRIO, purpura).Transparency = 0.1
	pieza(m, "GemaFacetas", "Cuerpo", V3(0.8, 0.8, 0.8), CF(0, 0.1, 0) * CFrame.Angles(0, math.rad(45), 0) * vertice, VIDRIO, Color3.fromRGB(176, 104, 240)).Transparency = 0.25
	pieza(m, "CorazonGema", "Cuerpo", V3(0.42, 0.42, 0.42), CF(0, 0.1, 0), NEON, lila)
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
		pieza(m, "Tramo" .. i, "Cuerpo", V3(t[1] * 0.92, 0.42, t[1] * 0.92), CF(0, t[2], 0), LISO, if i % 2 == 0 then carmesiOscuro else carmesi)
	end
	local verde = Color3.fromRGB(86, 176, 72)
	for i, a in ipairs({ -0.35, 0, 0.35 }) do
		pieza(m, "Hoja" .. i, "Cuerpo", V3(0.14, 0.7, 0.1), CF(math.sin(a) * 0.3, 0.92, 0) * CFrame.Angles(0, 0, -a), LISO, verde)
	end
	pieza(m, "Destello", "Cuerpo", V3(0.16, 0.16, 0.16), CF(0.2, 0.42, 0.34), NEON, Color3.fromRGB(255, 210, 210))
	-- Pivote recto y centrado: si no, el Model hereda el giro de una pieza y sale torcido en el ViewportFrame
	local cf, _ = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position)
	return m
end

return Mascotas
