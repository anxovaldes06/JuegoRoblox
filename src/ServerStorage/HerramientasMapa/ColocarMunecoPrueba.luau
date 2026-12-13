--!strict
-- ColocarMunecoPrueba (HerramientasMapa, 2026-12-12; idempotente, Ctrl+Z en Edit)
--
-- Muneco de entrenamiento (Training Dummy) del puesto del Cazador, segun diseño3d/Extra/muñecoDePruebas.webp:
-- saco de arpillera relleno de paja con la boca y el faldon deshilachados, diana pintada en el pecho (anillos
-- crema / rojo / amarillo y centro rojo vivo), cabeza de saco atada al cuello con cuerda de canamo, cara cosida,
-- remiendos y costuras toscas, camisa vieja desgarrada sobre los hombros, travesano de madera gastada que
-- atraviesa el saco (brazos) con manojos de paja atados en las puntas, y poste vertical clavado en una cruceta
-- con riostras y estacas. Todo con Parts (sin mallas), asi que se puede retocar en Studio.
--
-- Queda en Workspace.MapaMedieval.ZonaCazador.MunecoPrueba_Cazador:
--   * Sin Humanoid: NO puede morir y ningun sistema de enemigos lo recoge (IAEnemigos, misiones, botin, retratos).
--   * Atributo EsMunecoPrueba = true y tag "MunecoPrueba" (ConfigEnemigos.MUNECO_PRUEBA): SistemaCombate lo
--     registra, recibe golpes de Espada, Maza, Hacha, Baculo y Arco y registra el dano sin restar nada.
--   * HitboxMuneco: pieza anclada e invisible (con colision) = centro del golpe en el servidor y lo que paran
--     rayos y flechas. Las piezas visibles no colisionan (el cliente las balancea).
--   * Motor6D JuntaPoste (Base -> PosteSuperior, pivote en el casquillo), JuntaBrazos (-> Travesano) y
--     JuntaCabeza (-> Cabeza): ReaccionesCombate los balancea en cada cliente con muelles amortiguados.
--   * ParticleEmitters BriznasFaldon / BriznasPecho / PolvoPecho (Rate 0): el cliente los dispara con :Emit().
--   * Rotulo con el nombre "MUÑECO DE ENTRENAMIENTO" (sin prompt ni mas texto).
--   * ModelStreamingMode = Atomic: llega entero a cada cliente (el place usa StreamingEnabled).
--
-- Posicion: marcador ZonaCazador.PuntoMunecoPrueba (Part o Attachment) si existe; si no, el pivote del muneco
-- anterior (puedes moverlo/girarlo en Studio y volver a ejecutar sin perder el sitio); si no, POSICION_DEFECTO
-- mirando a MIRAR_HACIA_DEFECTO (hueco libre del campamento, al sur del Cazador, de cara a la plaza).
--
-- Uso (Edit, Command Bar):
--   require(game.ServerStorage.HerramientasMapa.ColocarMunecoPrueba:Clone()).aplicar()
-- (el :Clone() evita que require devuelva una version en cache del modulo tras actualizarlo)
-- En el juego, SistemaCombate llama a .asegurar() al arrancar: si el muneco no esta en el place lo construye
-- (no duplica: si ya existe no hace nada).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos", 10) :: ModuleScript) :: any
local CFG = ConfigEnemigos.MUNECO_PRUEBA

local ColocarMunecoPrueba = {}

ColocarMunecoPrueba.VERSION = 1
local NOMBRE: string = CFG.NOMBRE
local NOMBRE_HITBOX: string = CFG.HITBOX
local MARCADOR = "PuntoMunecoPrueba"
local POSICION_DEFECTO = Vector3.new(-204.5, 0, 24)
local MIRAR_HACIA_DEFECTO = Vector3.new(-190, 0, 31)
local SEMILLA = 1207 -- mismo aspecto en cada reconstruccion

local V3, CF, ANG, rad = Vector3.new, CFrame.new, CFrame.Angles, math.rad
local PI = math.pi
local MAT = Enum.Material
local BOLA = Enum.PartType.Ball
local CILINDRO = Enum.PartType.Cylinder

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local C = {
	Arpillera = CFG.COLOR_ARPILLERA :: Color3,
	ArpilleraOscura = rgb(146, 112, 72),
	Remiendo = rgb(122, 94, 62),
	RemiendoClaro = rgb(198, 174, 126),
	Costura = rgb(74, 54, 36),
	Paja = CFG.COLOR_PAJA :: Color3,
	PajaMedia = rgb(214, 180, 96),
	PajaOscura = CFG.COLOR_PAJA_OSCURA :: Color3,
	Cuerda = rgb(158, 124, 78),
	CuerdaOscura = rgb(122, 92, 56),
	Madera = rgb(112, 82, 54),
	MaderaOscura = rgb(80, 58, 38),
	MaderaGastada = rgb(128, 112, 92),
	Camisa = rgb(126, 136, 140), -- lino azul grisaceo desteñido: se distingue del saco
	CamisaSucia = rgb(104, 110, 112),
	Crema = rgb(238, 226, 192),
	Rojo = rgb(192, 38, 34),
	RojoVivo = rgb(235, 20, 20),
	Amarillo = rgb(242, 206, 104),
	Negro = rgb(28, 22, 18),
	Boca = rgb(74, 40, 26),
	Agujero = rgb(58, 42, 28),
	Hierro = rgb(68, 66, 64),
	Hierba = rgb(84, 128, 58),
	HierbaClara = rgb(118, 158, 72),
}

--------------------------------------------------------------------------------
-- Constructor de piezas (coordenadas locales del muneco: origen en el suelo, Y arriba, -Z = frente/diana)
--------------------------------------------------------------------------------

type Grupo = "Estatico" | "Poste" | "Brazos" | "Cabeza"

type Constructor = {
	pieza: (grupo: Grupo, nombre: string, tam: Vector3, cfLocal: CFrame, material: Enum.Material, color: Color3, forma: Enum.PartType?) -> Part,
	cilV: (grupo: Grupo, nombre: string, centro: Vector3, diametro: number, alto: number, material: Enum.Material, color: Color3) -> Part,
	cilX: (grupo: Grupo, nombre: string, centro: Vector3, diametro: number, largo: number, material: Enum.Material, color: Color3) -> Part,
	discoZ: (grupo: Grupo, nombre: string, centro: Vector3, diametro: number, grosor: number, material: Enum.Material, color: Color3) -> Part,
	vara: (grupo: Grupo, nombre: string, a: Vector3, b: Vector3, grosor: number, material: Enum.Material, color: Color3) -> Part,
	grupos: { [string]: { BasePart } },
}

local function crearConstructor(modelo: Model, cfModelo: CFrame): Constructor
	local grupos: { [string]: { BasePart } } = { Estatico = {}, Poste = {}, Brazos = {}, Cabeza = {} }

	local function pieza(grupo: Grupo, nombre: string, tam: Vector3, cfLocal: CFrame, material: Enum.Material, color: Color3, forma: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = nombre
		p.Shape = forma or Enum.PartType.Block
		p.Size = tam
		p.CFrame = cfModelo * cfLocal
		p.Material = material
		p.Color = color
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = grupo == "Estatico"
		p.CanCollide = false -- la colision la pone HitboxMuneco (las piezas visibles se balancean en el cliente)
		p.CanTouch = false
		p.CanQuery = true -- mouse.Target y las flechas las detectan (munecoDe sube hasta el Model)
		p.Massless = grupo ~= "Estatico"
		p.Parent = modelo
		table.insert(grupos[grupo], p)
		return p
	end

	local function cilV(grupo: Grupo, nombre: string, centro: Vector3, diametro: number, alto: number, material: Enum.Material, color: Color3): Part
		return pieza(grupo, nombre, V3(alto, diametro, diametro), CF(centro) * ANG(0, 0, PI / 2), material, color, CILINDRO)
	end

	local function cilX(grupo: Grupo, nombre: string, centro: Vector3, diametro: number, largo: number, material: Enum.Material, color: Color3): Part
		return pieza(grupo, nombre, V3(largo, diametro, diametro), CF(centro), material, color, CILINDRO)
	end

	-- Disco plano mirando al frente (-Z)
	local function discoZ(grupo: Grupo, nombre: string, centro: Vector3, diametro: number, grosor: number, material: Enum.Material, color: Color3): Part
		return pieza(grupo, nombre, V3(grosor, diametro, diametro), CF(centro) * ANG(0, PI / 2, 0), material, color, CILINDRO)
	end

	-- Listón de seccion cuadrada de `a` a `b`
	local function vara(grupo: Grupo, nombre: string, a: Vector3, b: Vector3, grosor: number, material: Enum.Material, color: Color3): Part
		local d = b - a
		local largo = math.max(0.05, d.Magnitude)
		local arriba = if math.abs(d.Unit.Y) > 0.98 then Vector3.zAxis else Vector3.yAxis
		return pieza(grupo, nombre, V3(grosor, grosor, largo), CFrame.lookAt((a + b) / 2, b, arriba), material, color)
	end

	return { pieza = pieza, cilV = cilV, cilX = cilX, discoZ = discoZ, vara = vara, grupos = grupos }
end

--------------------------------------------------------------------------------
-- Modelo
--------------------------------------------------------------------------------

-- Construye el muneco con su pivote (centro del suelo, frente = LookVector) en `cfModelo`. No lo emparenta.
function ColocarMunecoPrueba.construir(cfModelo: CFrame): Model
	local modelo = Instance.new("Model")
	modelo.Name = NOMBRE
	local K = crearConstructor(modelo, cfModelo)
	local pieza, cilV, cilX, discoZ, vara = K.pieza, K.cilV, K.cilX, K.discoZ, K.vara
	local azar = Random.new(SEMILLA)
	local function rnd(a: number, b: number): number
		return a + azar:NextNumber() * (b - a)
	end
	local function elegir<T>(lista: { T }): T
		return lista[azar:NextInteger(1, #lista)]
	end
	local PAJAS = { C.Paja, C.PajaMedia, C.PajaOscura }
	local function brizna(grupo: Grupo, base: Vector3, dir: Vector3, largo: number, grosor: number?)
		vara(grupo, "Brizna", base, base + dir.Unit * largo, grosor or rnd(0.035, 0.06), MAT.Fabric, elegir(PAJAS))
	end
	-- Puntadas cortas a lo largo de un borde (en el marco `marco`, de `desde` a `hasta`)
	local function puntadas(grupo: Grupo, marco: CFrame, desde: Vector3, hasta: Vector3, n: number, angulo: number)
		for i = 0, n - 1 do
			local t = if n == 1 then 0.5 else i / (n - 1)
			local p = desde:Lerp(hasta, t)
			pieza(grupo, "Puntada", V3(0.04, 0.2, 0.035), marco * CF(p) * ANG(0, 0, angulo), MAT.Fabric, C.Costura)
		end
	end
	-- Remiendo cosido (parche plano mirando a -Z de `marco`)
	local function remiendo(grupo: Grupo, marco: CFrame, ancho: number, alto: number, color: Color3)
		pieza(grupo, "Remiendo", V3(ancho, alto, 0.03), marco, MAT.Fabric, color)
		local fuera = -0.025
		puntadas(grupo, marco, V3(-ancho / 2 + 0.08, alto / 2, fuera), V3(ancho / 2 - 0.08, alto / 2, fuera), 3, PI / 2)
		puntadas(grupo, marco, V3(-ancho / 2 + 0.08, -alto / 2, fuera), V3(ancho / 2 - 0.08, -alto / 2, fuera), 3, PI / 2)
		puntadas(grupo, marco, V3(-ancho / 2, -alto / 2 + 0.08, fuera), V3(-ancho / 2, alto / 2 - 0.08, fuera), 2, 0)
		puntadas(grupo, marco, V3(ancho / 2, -alto / 2 + 0.08, fuera), V3(ancho / 2, alto / 2 - 0.08, fuera), 2, 0)
	end

	------------------------------------------------------------------ SOPORTE (anclado)
	local base = cilV("Estatico", "Base", V3(0, 0.5, 0), 0.95, 0.8, MAT.Wood, C.MaderaOscura) -- casquillo 0.1..0.9
	cilV("Estatico", "AroBase", V3(0, 0.8, 0), 1.02, 0.1, MAT.CorrodedMetal, C.Hierro)
	cilV("Estatico", "AroBase", V3(0, 0.28, 0), 1.02, 0.1, MAT.CorrodedMetal, C.Hierro)
	-- Cruceta en X medio enterrada
	pieza("Estatico", "Cruceta", V3(4.6, 0.3, 0.6), CF(0, 0.1, 0) * ANG(0, rad(45), 0), MAT.WoodPlanks, C.Madera)
	pieza("Estatico", "Cruceta", V3(4.6, 0.34, 0.6), CF(0, 0.14, 0) * ANG(0, rad(-45), 0), MAT.WoodPlanks, C.MaderaGastada)
	for i = 0, 3 do
		local a = rad(45) + i * PI / 2
		local dir = V3(math.cos(a), 0, math.sin(a))
		-- Riostra del extremo de la cruceta al casquillo
		vara("Estatico", "Riostra", dir * 1.75 + V3(0, 0.3, 0), dir * 0.42 + V3(0, 0.82, 0), 0.2, MAT.Wood, C.Madera)
		-- Estaca clavada en el extremo y su clavo
		local pe = dir * 2.08
		pieza("Estatico", "Estaca", V3(0.2, 0.8, 0.2), CF(pe.X, 0.22, pe.Z) * ANG(rnd(-0.1, 0.1), rnd(0, PI), rnd(-0.1, 0.1)), MAT.Wood, C.MaderaOscura)
		pieza("Estatico", "Clavo", V3(0.1, 0.06, 0.1), CF(dir.X * 1.6, 0.33, dir.Z * 1.6), MAT.Metal, C.Hierro)
	end
	-- Matas de hierba alrededor del poste (como en el dibujo)
	for _ = 1, 6 do
		local a = rnd(0, 2 * PI)
		local r = rnd(0.7, 1.9)
		local centro = V3(math.cos(a) * r, 0, math.sin(a) * r)
		for _ = 1, 3 do
			local inclinacion = rnd(0.15, 0.6)
			local giro = rnd(0, 2 * PI)
			local alto = rnd(0.45, 1.05)
			local punta = centro + V3(math.cos(giro) * math.sin(inclinacion), math.cos(inclinacion), math.sin(giro) * math.sin(inclinacion)) * alto
			vara("Estatico", "Hierba", centro, punta, 0.07, MAT.Grass, if azar:NextNumber() < 0.5 then C.Hierba else C.HierbaClara)
		end
	end

	-- Hitbox: centro del golpe en el servidor, colision para los jugadores y lo que paran rayos y flechas
	local hitbox = pieza("Estatico", NOMBRE_HITBOX, V3(2.5, 7.7, 1.9), CF(0, 4.25, 0), MAT.SmoothPlastic, C.Arpillera)
	hitbox.Transparency = 1
	hitbox.CanCollide = true
	hitbox.CastShadow = false

	------------------------------------------------------------------ POSTE Y CUERPO (se balancean con JuntaPoste)
	local poste = cilV("Poste", "PosteSuperior", V3(0, 3.7, 0), 0.42, 5.9, MAT.Wood, C.Madera) -- 0.75..6.65
	pieza("Poste", "NudoMadera", V3(0.13, 0.13, 0.13), CF(0.18, 1.25, -0.08), MAT.Wood, C.MaderaOscura, BOLA)
	pieza("Poste", "GrietaPoste", V3(0.04, 0.5, 0.03), CF(-0.09, 1.2, -0.19) * ANG(0, 0, rad(4)), MAT.Wood, C.MaderaOscura)

	-- Saco: seccion central plana por delante (para la diana) con laterales redondos y hombros en capsula; por
	-- abajo se estrecha como un jarron hasta la cuerda de la cintura (los bultos laterales acaban por encima de ella)
	pieza("Poste", "Cuerpo", V3(1.3, 2.8, 1.5), CF(0, 4.4, 0), MAT.Fabric, C.Arpillera)
	cilX("Poste", "CuerpoHombros", V3(0, 5.8, 0), 1.5, 1.3, MAT.Fabric, C.Arpillera)
	pieza("Poste", "CuerpoBajo", V3(1.5, 1.5, 1.5), CF(0, 3.0, 0), MAT.Fabric, C.Arpillera, BOLA)
	for _, s in ipairs({ -1, 1 }) do
		cilV("Poste", "CuerpoLado", V3(s * 0.65, 4.4, 0), 1.5, 2.8, MAT.Fabric, C.Arpillera)
		pieza("Poste", "Hombro", V3(1.5, 1.5, 1.5), CF(s * 0.65, 5.8, 0), MAT.Fabric, C.Arpillera, BOLA)
		pieza("Poste", "Talle", V3(1.56, 1.56, 1.56), CF(s * 0.65, 3.22, 0), MAT.Fabric, C.Arpillera, BOLA)
	end
	-- Boca del saco fruncida bajo la cuerda de la cintura, con pliegues
	cilV("Poste", "CinturaSaco", V3(0, 2.32, 0), 0.95, 0.42, MAT.Fabric, C.ArpilleraOscura)
	for i = 0, 7 do
		local a = i * PI / 4 + 0.2
		pieza("Poste", "Pliegue", V3(0.08, 0.5, 0.1), CF(math.cos(a) * 0.47, 2.4, math.sin(a) * 0.47) * ANG(0, -a, 0), MAT.Fabric, C.Remiendo)
	end
	cilV("Poste", "CuerdaCintura", V3(0, 2.3, 0), 1.06, 0.1, MAT.Fabric, C.Cuerda)
	cilV("Poste", "CuerdaCintura", V3(0, 2.4, 0), 1.04, 0.09, MAT.Fabric, C.CuerdaOscura)
	pieza("Poste", "NudoCintura", V3(0.28, 0.28, 0.28), CF(0.4, 2.36, -0.41), MAT.Fabric, C.Cuerda, BOLA)
	vara("Poste", "CaboCuerda", V3(0.42, 2.3, -0.43), V3(0.52, 1.72, -0.58), 0.07, MAT.Fabric, C.Cuerda)
	vara("Poste", "CaboCuerda", V3(0.34, 2.3, -0.45), V3(0.3, 1.86, -0.64), 0.07, MAT.Fabric, C.CuerdaOscura)

	-- Faldon de paja deshilachado (dos coronas de manojos abiertos hacia fuera) y briznas sueltas
	for i = 0, 19 do
		local a = i * 2 * PI / 20 + rnd(-0.08, 0.08)
		local h = rnd(0.8, 1.18)
		pieza("Poste", "FaldonPaja", V3(rnd(0.26, 0.36), h, 0.07), CF(0, 2.28, 0) * ANG(0, a, 0) * CF(0, 0, -0.46) * ANG(rad(rnd(22, 34)), 0, 0) * CF(0, -h / 2, 0), MAT.Fabric, elegir(PAJAS))
	end
	for i = 0, 13 do
		local a = i * 2 * PI / 14 + 0.11
		local h = rnd(0.65, 0.9)
		pieza("Poste", "FaldonPaja", V3(0.3, h, 0.07), CF(0, 2.25, 0) * ANG(0, a, 0) * CF(0, 0, -0.38) * ANG(rad(14), 0, 0) * CF(0, -h / 2, 0), MAT.Fabric, elegir(PAJAS))
	end
	for _ = 1, 30 do
		local a = rnd(0, 2 * PI)
		local r0 = rnd(0.55, 0.85)
		local fuera = V3(math.cos(a), 0, math.sin(a))
		brizna("Poste", V3(fuera.X * r0, rnd(1.45, 1.85), fuera.Z * r0), fuera * rnd(0.25, 0.8) + V3(0, -1, 0), rnd(0.35, 0.8))
	end

	-- Diana pintada en el pecho (de fuera a dentro; cada disco 0.012 por delante del anterior)
	local Z_FRENTE = -0.75
	local Y_DIANA = 4.5
	local anillos: { { any } } = {
		{ 1.7, C.Crema, "DianaAnillo" },
		{ 1.42, C.Rojo, "DianaAnillo" },
		{ 1.1, C.Crema, "DianaAnillo" },
		{ 0.8, C.Rojo, "DianaAnillo" },
		{ 0.52, C.Amarillo, "DianaAnillo" },
		{ 0.24, C.RojoVivo, "DianaCentro" },
	}
	for i, anillo in ipairs(anillos) do
		discoZ("Poste", anillo[3], V3(0, Y_DIANA, Z_FRENTE - 0.01 - i * 0.012), anillo[1], 0.03, MAT.SmoothPlastic, anillo[2])
	end
	pieza("Poste", "GotaPintura", V3(0.07, 0.24, 0.02), CF(0.26, 3.72, -0.81), MAT.SmoothPlastic, C.Rojo)
	pieza("Poste", "GotaPintura", V3(0.05, 0.14, 0.02), CF(-0.5, 3.88, -0.81), MAT.SmoothPlastic, C.Rojo)
	-- Agujeros de golpes anteriores con paja asomando
	for _, h in ipairs({ V3(0.3, 4.76, 0), V3(-0.42, 4.28, 0), V3(0.05, 4.42, 0) }) do
		discoZ("Poste", "AgujeroDiana", V3(h.X, h.Y, -0.85), 0.13, 0.01, MAT.Fabric, C.Agujero)
		for _ = 1, 3 do
			brizna("Poste", V3(h.X, h.Y, -0.84), V3(rnd(-0.6, 0.6), rnd(-0.6, 0.5), -1), rnd(0.18, 0.34), 0.03)
		end
	end

	-- Costuras toscas: laterales y espalda
	for _, s in ipairs({ -1, 1 }) do
		local marco = CF(s * 1.415, 0, 0) * ANG(0, -s * PI / 2, 0) -- frente del marco = hacia fuera del lateral
		vara("Poste", "Costura", V3(s * 1.405, 3.05, 0), V3(s * 1.405, 5.75, 0), 0.045, MAT.Fabric, C.Costura)
		puntadas("Poste", marco, V3(0, 3.2, -0.01), V3(0, 5.6, -0.01), 8, rad(35))
	end
	vara("Poste", "Costura", V3(0, 3.05, 0.765), V3(0, 5.75, 0.765), 0.045, MAT.Fabric, C.Costura)
	puntadas("Poste", CF(0, 0, 0.77) * ANG(0, PI, 0), V3(0, 3.2, -0.01), V3(0, 5.6, -0.01), 8, rad(-35))
	-- Paja reventando por las costuras
	for _, s in ipairs({ -1, 1 }) do
		for _ = 1, 3 do
			brizna("Poste", V3(s * 1.4, rnd(3.3, 5.3), rnd(-0.05, 0.05)), V3(s, rnd(-0.4, 0.5), rnd(-0.5, 0.5)), rnd(0.2, 0.42), 0.035)
		end
	end
	-- Remiendos (delante, bajo la diana, y detras)
	remiendo("Poste", CF(-0.32, 3.32, -0.765) * ANG(0, 0, rad(-6)), 0.5, 0.4, C.Remiendo)
	remiendo("Poste", CF(0.35, 4.85, 0.765) * ANG(0, PI, rad(5)), 0.7, 0.55, C.RemiendoClaro)

	-- Cuello fruncido y cuerda de canamo atada (con nudo y cabos sobre el pecho)
	cilV("Poste", "CuelloSaco", V3(0, 6.62, 0), 0.78, 0.42, MAT.Fabric, C.ArpilleraOscura)
	cilV("Poste", "CuerdaCuello", V3(0, 6.58, 0), 0.9, 0.09, MAT.Fabric, C.Cuerda)
	cilV("Poste", "CuerdaCuello", V3(0, 6.67, 0), 0.88, 0.08, MAT.Fabric, C.CuerdaOscura)
	pieza("Poste", "NudoCuello", V3(0.24, 0.24, 0.24), CF(-0.3, 6.62, -0.36), MAT.Fabric, C.Cuerda, BOLA)
	vara("Poste", "CaboCuerda", V3(-0.31, 6.58, -0.38), V3(-0.38, 6.08, -0.78), 0.06, MAT.Fabric, C.Cuerda)
	vara("Poste", "CaboCuerda", V3(-0.27, 6.58, -0.4), V3(-0.2, 6.0, -0.8), 0.06, MAT.Fabric, C.CuerdaOscura)

	-- Camisa vieja desgarrada sobre los hombros y la espalda
	cilX("Poste", "CamisaHombros", V3(0, 5.8, 0), 1.6, 1.32, MAT.Fabric, C.Camisa)
	for _, s in ipairs({ -1, 1 }) do
		pieza("Poste", "CamisaHombro", V3(1.6, 1.6, 1.6), CF(s * 0.65, 5.8, 0), MAT.Fabric, C.Camisa, BOLA)
	end
	-- Atadura en X donde el travesano cruza el saco (por delante, sobre la camisa)
	vara("Poste", "AtaduraCruz", V3(-0.42, 5.76, -0.83), V3(0.42, 5.36, -0.83), 0.08, MAT.Fabric, C.Cuerda)
	vara("Poste", "AtaduraCruz", V3(0.42, 5.76, -0.84), V3(-0.42, 5.36, -0.84), 0.08, MAT.Fabric, C.CuerdaOscura)
	local function jirones(marco: CFrame, ancho: number, n: number)
		for i = 0, n - 1 do
			local x = -ancho / 2 + (i + 0.5) * ancho / n + rnd(-0.05, 0.05)
			local largo = rnd(0.25, 0.7)
			pieza("Poste", "JironCamisa", V3(rnd(0.14, 0.26), largo, 0.04), marco * CF(x, -largo / 2 + 0.04, 0) * ANG(0, 0, rnd(-0.25, 0.25)), MAT.Fabric, if i % 2 == 0 then C.Camisa else C.CamisaSucia)
		end
	end
	local espalda = CF(0, 4.95, 0.79) * ANG(0, PI, 0)
	pieza("Poste", "CamisaEspalda", V3(1.34, 1.8, 0.05), espalda, MAT.Fabric, C.Camisa)
	jirones(espalda * CF(0, -0.9, 0), 1.3, 5)
	discoZ("Poste", "AgujeroCamisa", V3(-0.3, 5.2, 0.82), 0.16, 0.01, MAT.Fabric, C.Agujero)
	for _, s in ipairs({ -1, 1 }) do
		local a = rad(50)
		local p = V3(s * (0.65 + 0.78 * math.sin(a)), 4.95, 0.78 * math.cos(a))
		local lado = CFrame.lookAt(p, p + V3(s * math.sin(a), 0, math.cos(a)))
		pieza("Poste", "CamisaEspaldaLado", V3(0.72, 1.8, 0.05), lado, MAT.Fabric, C.CamisaSucia)
		jirones(lado * CF(0, -0.9, 0), 0.7, 3)
	end

	------------------------------------------------------------------ BRAZOS (travesano, JuntaBrazos)
	local Y_BRAZOS = 5.45
	local travesano = cilX("Brazos", "Travesano", V3(0, Y_BRAZOS, 0), 0.32, 6.8, MAT.Wood, C.MaderaGastada)
	for _, s in ipairs({ -1, 1 }) do
		-- Punta de madera tosca (corte oscuro, nudo y grieta)
		cilX("Brazos", "CorteTravesano", V3(s * 3.4, Y_BRAZOS, 0), 0.3, 0.03, MAT.Wood, C.MaderaOscura)
		pieza("Brazos", "NudoMadera", V3(0.11, 0.11, 0.11), CF(s * 3.27, Y_BRAZOS + 0.14, -0.04), MAT.Wood, C.MaderaOscura, BOLA)
		pieza("Brazos", "GrietaTravesano", V3(0.5, 0.025, 0.03), CF(s * 2.02, Y_BRAZOS + 0.155, 0.02) * ANG(0, rad(3), 0), MAT.Wood, C.MaderaOscura)
		-- Manga rota de la camisa
		local xm = s * 1.62
		cilX("Brazos", "Manga", V3(xm, Y_BRAZOS, 0), 0.74, 0.6, MAT.Fabric, C.Camisa)
		for k = 0, 2 do
			local largo = rnd(0.25, 0.5)
			pieza("Brazos", "JironManga", V3(0.13, largo, 0.04), CF(xm + s * 0.24, Y_BRAZOS - 0.34 - largo / 2, -0.2 + k * 0.2) * ANG(rnd(-0.2, 0.2), 0, s * rnd(0.05, 0.3)), MAT.Fabric, C.CamisaSucia)
		end
		-- Atadura de cuerda entre la manga y el manojo
		cilX("Brazos", "AtaduraBrazo", V3(s * 2.0, Y_BRAZOS, 0), 0.42, 0.18, MAT.Fabric, C.Cuerda)
		vara("Brazos", "AtaduraBrazo", V3(s * 1.93, Y_BRAZOS + 0.2, -0.12), V3(s * 2.07, Y_BRAZOS - 0.2, 0.12), 0.06, MAT.Fabric, C.CuerdaOscura)
		-- Manojo de paja atado (como en el dibujo) con puntas abiertas
		local xb = s * 2.65
		cilX("Brazos", "ManojoBrazo", V3(xb, Y_BRAZOS, 0), 0.95, 1.0, MAT.Grass, C.Paja)
		cilX("Brazos", "ManojoBrazo", V3(xb, Y_BRAZOS, 0), 0.82, 1.18, MAT.Grass, C.PajaMedia)
		for _, x in ipairs({ 2.28, 3.02 }) do
			cilX("Brazos", "AtaduraManojo", V3(s * x, Y_BRAZOS, 0), 1.0, 0.1, MAT.Fabric, C.Cuerda)
		end
		for _ = 1, 12 do
			local y, z = rnd(-0.38, 0.38), rnd(-0.38, 0.38)
			brizna("Brazos", V3(s * 3.18, Y_BRAZOS + y, z), V3(s, y * 1.6 + rnd(-0.3, 0.3), z * 1.6 + rnd(-0.3, 0.3)), rnd(0.3, 0.7))
		end
		for _ = 1, 6 do
			local y, z = rnd(-0.35, 0.35), rnd(-0.35, 0.35)
			brizna("Brazos", V3(s * 2.12, Y_BRAZOS + y, z), V3(-s * 0.5, y * 2 + rnd(-0.2, 0.2), z * 2), rnd(0.18, 0.36), 0.035)
		end
	end

	------------------------------------------------------------------ CABEZA (saco atado, JuntaCabeza)
	local Y_CAB = 7.4
	local cabeza = pieza("Cabeza", "Cabeza", V3(0.6, 1.2, 1.1), CF(0, Y_CAB, 0), MAT.Fabric, C.Arpillera)
	for _, s in ipairs({ -1, 1 }) do
		cilV("Cabeza", "CabezaLado", V3(s * 0.3, Y_CAB, 0), 1.1, 1.2, MAT.Fabric, C.Arpillera)
	end
	-- Boca del saco abierta arriba: interior oscuro, fleco deshilachado y paja asomando
	pieza("Cabeza", "InteriorSaco", V3(1.28, 0.02, 0.78), CF(0, 8.005, 0), MAT.Fabric, C.Agujero)
	for i = 0, 17 do
		local a = i * 2 * PI / 18
		local p = V3(math.cos(a) * 0.84, 7.98, math.sin(a) * 0.54)
		local normal = V3(math.cos(a) / 0.84, 0, math.sin(a) / 0.54).Unit
		local alto = rnd(0.2, 0.42)
		pieza("Cabeza", "FlecoCabeza", V3(0.24, alto, 0.05), CFrame.lookAt(p, p + normal) * ANG(-rad(rnd(12, 30)), 0, rnd(-0.2, 0.2)) * CF(0, alto / 2, 0), MAT.Fabric, if i % 2 == 0 then C.Arpillera else C.ArpilleraOscura)
	end
	for _ = 1, 12 do
		local x, z = rnd(-0.5, 0.5), rnd(-0.28, 0.28)
		brizna("Cabeza", V3(x, 7.95, z), V3(x * 1.2, 1, z * 1.2), rnd(0.35, 0.85))
	end
	-- Cara: ojos con pupila, cejas cosidas, boca con dos dientes y cicatriz cosida en la frente
	for _, s in ipairs({ -1, 1 }) do
		discoZ("Cabeza", "Ojo", V3(s * 0.28, 7.56, -0.565), 0.32, 0.03, MAT.SmoothPlastic, C.Crema)
		discoZ("Cabeza", "Pupila", V3(s * 0.26, 7.53, -0.585), 0.13, 0.02, MAT.SmoothPlastic, C.Negro)
		pieza("Cabeza", "CejaCosida", V3(0.26, 0.045, 0.02), CF(s * 0.28, 7.78, -0.565) * ANG(0, 0, s * rad(10)), MAT.Fabric, C.Costura)
	end
	pieza("Cabeza", "Boca", V3(0.38, 0.2, 0.03), CF(0, 7.12, -0.565), MAT.SmoothPlastic, C.Boca)
	for _, s in ipairs({ -1, 1 }) do
		pieza("Cabeza", "Diente", V3(0.09, 0.08, 0.02), CF(s * 0.06, 7.18, -0.585), MAT.SmoothPlastic, C.Crema)
	end
	vara("Cabeza", "CicatrizCosida", V3(0.14, 7.96, -0.57), V3(0.03, 7.84, -0.57), 0.04, MAT.Fabric, C.Costura)
	puntadas("Cabeza", CF(0, 0, -0.57), V3(0.12, 7.93, -0.005), V3(0.05, 7.86, -0.005), 2, PI / 2 - 0.5)
	-- Costura lateral y remiendo detras
	vara("Cabeza", "Costura", V3(-0.855, 6.85, 0), V3(-0.855, 7.92, 0), 0.04, MAT.Fabric, C.Costura)
	puntadas("Cabeza", CF(-0.86, 0, 0) * ANG(0, PI / 2, 0), V3(0, 6.95, -0.01), V3(0, 7.82, -0.01), 4, rad(35))
	remiendo("Cabeza", CF(0.12, 7.42, 0.565) * ANG(0, PI, rad(-8)), 0.42, 0.36, C.RemiendoClaro)

	------------------------------------------------------------------ Soldaduras y articulaciones
	local function soldarGrupo(grupo: string, duena: BasePart)
		for _, p in ipairs(K.grupos[grupo]) do
			if p ~= duena then
				local w = Instance.new("WeldConstraint")
				w.Part0 = duena
				w.Part1 = p
				w.Parent = p
			end
		end
	end
	soldarGrupo("Poste", poste)
	soldarGrupo("Brazos", travesano)
	soldarGrupo("Cabeza", cabeza)

	local function junta(nombre: string, parte0: BasePart, parte1: BasePart, pivoteLocal: Vector3)
		local pivote = cfModelo * CF(pivoteLocal) -- orientado como el muneco: el cliente gira en este marco
		local m = Instance.new("Motor6D")
		m.Name = nombre
		m.Part0 = parte0
		m.Part1 = parte1
		m.C0 = parte0.CFrame:ToObjectSpace(pivote)
		m.C1 = parte1.CFrame:ToObjectSpace(pivote)
		m.Parent = parte0
	end
	junta("JuntaPoste", base, poste, V3(0, 0.9, 0))
	junta("JuntaBrazos", poste, travesano, V3(0, Y_BRAZOS, 0))
	junta("JuntaCabeza", poste, cabeza, V3(0, 6.62, 0))

	------------------------------------------------------------------ Particulas (Rate 0: el cliente usa :Emit)
	local function adjunto(nombre: string, cfLocal: CFrame): Attachment
		local att = Instance.new("Attachment")
		att.Name = nombre
		att.CFrame = poste.CFrame:ToObjectSpace(cfModelo * cfLocal)
		att.Parent = poste
		return att
	end
	local texturaBrizna = "rbxasset://textures/particles/SquareParticle.png"
	local function briznas(padre: Attachment, nombre: string, direccion: Enum.NormalId, velocidad: NumberRange)
		local e = Instance.new("ParticleEmitter")
		e.Name = nombre
		e.Texture = texturaBrizna
		e.Rate = 0
		e.EmissionDirection = direccion
		e.Color = ColorSequence.new(C.Paja, C.PajaOscura)
		e.LightEmission = 0
		e.LightInfluence = 1
		e.Lifetime = NumberRange.new(0.9, 1.6)
		e.Speed = velocidad
		e.SpreadAngle = Vector2.new(45, 45)
		e.Acceleration = V3(0, -16, 0)
		e.Drag = 2.2
		e.Size = NumberSequence.new(0.2, 0.17)
		e.Squash = NumberSequence.new(2.4) -- particula estirada: brizna fina
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-240, 240)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.75, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = padre
	end
	local faldon = adjunto("EmisorFaldon", CF(0, 1.6, 0))
	briznas(faldon, "BriznasFaldon", Enum.NormalId.Bottom, NumberRange.new(1, 3.5))
	local pecho = adjunto("EmisorPecho", CF(0, Y_DIANA, -0.86) * ANG(-PI / 2, 0, 0)) -- +Y del adjunto = frente
	briznas(pecho, "BriznasPecho", Enum.NormalId.Top, NumberRange.new(3, 7))
	local polvo = Instance.new("ParticleEmitter")
	polvo.Name = "PolvoPecho"
	polvo.Texture = "rbxasset://textures/particles/smoke_main.dds"
	polvo.Rate = 0
	polvo.Color = ColorSequence.new(rgb(200, 176, 128), rgb(150, 128, 92))
	polvo.LightInfluence = 0.9
	polvo.Lifetime = NumberRange.new(0.5, 0.95)
	polvo.Speed = NumberRange.new(1.5, 4)
	polvo.SpreadAngle = Vector2.new(70, 70)
	polvo.Drag = 3
	polvo.Rotation = NumberRange.new(0, 360)
	polvo.RotSpeed = NumberRange.new(-40, 40)
	polvo.Size = NumberSequence.new(0.5, 1.6)
	polvo.Transparency = NumberSequence.new(0.55, 1)
	polvo.Parent = pecho

	------------------------------------------------------------------ Rotulo (solo el nombre)
	local rotulo = Instance.new("BillboardGui")
	rotulo.Name = "EtiquetaMuneco"
	rotulo.Size = UDim2.fromOffset(240, 24)
	rotulo.StudsOffsetWorldSpace = V3(0, 4.85, 0) -- sobre la cabeza (centro del hitbox a 4.25)
	rotulo.MaxDistance = 55
	rotulo.LightInfluence = 0
	rotulo.Adornee = hitbox
	rotulo.Parent = hitbox
	local titulo = Instance.new("TextLabel")
	titulo.Name = "Titulo"
	titulo.BackgroundTransparency = 1
	titulo.Size = UDim2.new(1, 0, 0, 24)
	titulo.Font = Enum.Font.GothamBlack
	titulo.TextSize = 18
	titulo.Text = "MUÑECO DE ENTRENAMIENTO" -- (string.upper no convierte la ñ)
	titulo.TextColor3 = rgb(255, 224, 140)
	titulo.TextStrokeTransparency = 0.25
	titulo.TextStrokeColor3 = rgb(40, 24, 10)
	titulo.Parent = rotulo

	------------------------------------------------------------------ Modelo
	base.PivotOffset = base.CFrame:ToObjectSpace(cfModelo) -- pivote del Model = centro del suelo, mirando al frente
	modelo.PrimaryPart = base
	modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	modelo:SetAttribute(CFG.ATRIBUTO, true)
	modelo:SetAttribute("VersionMuneco", ColocarMunecoPrueba.VERSION)
	modelo:SetAttribute("VidaInfinita", true)
	CollectionService:AddTag(modelo, CFG.ETIQUETA)
	return modelo
end

--------------------------------------------------------------------------------
-- Colocacion
--------------------------------------------------------------------------------

local function zonaCazador(): Instance?
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	return mapa and mapa:FindFirstChild("ZonaCazador")
end

-- Todos los munecos de prueba de Workspace (por nombre o por atributo)
local function existentes(): { Model }
	local lista: { Model } = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and (d.Name == NOMBRE or d:GetAttribute(CFG.ATRIBUTO) == true) then
			table.insert(lista, d)
		end
	end
	return lista
end

local function alSuelo(x: number, z: number, excluir: { Instance }, yReferencia: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local r = Workspace:Raycast(V3(x, yReferencia + 40, z), V3(0, -160, 0), params)
	return if r then r.Position.Y else yReferencia
end

-- CFrame del pivote (centro del suelo, LookVector = frente) donde va el muneco
function ColocarMunecoPrueba.punto(): CFrame
	local zona = zonaCazador()
	local marcador = zona and zona:FindFirstChild(MARCADOR, true)
	if marcador and marcador:IsA("BasePart") then
		return marcador.CFrame
	elseif marcador and marcador:IsA("Attachment") then
		return marcador.WorldCFrame
	end
	local previo = existentes()[1]
	if previo then
		return previo:GetPivot()
	end
	local excluir: { Instance } = {}
	local y = alSuelo(POSICION_DEFECTO.X, POSICION_DEFECTO.Z, excluir, 0)
	local pos = V3(POSICION_DEFECTO.X, y, POSICION_DEFECTO.Z)
	return CFrame.lookAt(pos, V3(MIRAR_HACIA_DEFECTO.X, y, MIRAR_HACIA_DEFECTO.Z))
end

local function colocar(cf: CFrame?): (Model, number)
	local zona = zonaCazador()
	if not zona then
		error("No existe Workspace.MapaMedieval.ZonaCazador")
	end
	local destino = cf or ColocarMunecoPrueba.punto()
	local borrados = 0
	for _, m in ipairs(existentes()) do
		m:Destroy()
		borrados += 1
	end
	local modelo = ColocarMunecoPrueba.construir(destino)
	modelo.Parent = zona
	return modelo, borrados
end

-- Comprobaciones basicas: devuelve "OK ..." o la lista de problemas
function ColocarMunecoPrueba.verificar(modelo: Model): string
	local problemas: { string } = {}
	local piezas, ancladas, soldadas = 0, 0, 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			piezas += 1
			if d.Anchored then
				ancladas += 1
			end
		elseif d:IsA("WeldConstraint") then
			soldadas += 1
		end
	end
	for _, nombre in ipairs({ "JuntaPoste", "JuntaBrazos", "JuntaCabeza" }) do
		local j = modelo:FindFirstChild(nombre, true)
		if not j or not j:IsA("Motor6D") or not j.Part0 or not j.Part1 then
			table.insert(problemas, "falta " .. nombre)
		end
	end
	if not modelo:FindFirstChild(NOMBRE_HITBOX, true) then
		table.insert(problemas, "falta " .. NOMBRE_HITBOX)
	end
	if modelo:FindFirstChildWhichIsA("Humanoid", true) then
		table.insert(problemas, "tiene Humanoid (lo registraria como enemigo)")
	end
	if not CollectionService:HasTag(modelo, CFG.ETIQUETA) or modelo:GetAttribute(CFG.ATRIBUTO) ~= true then
		table.insert(problemas, "sin tag/atributo")
	end
	for _, nombre in ipairs({ "BriznasFaldon", "BriznasPecho", "PolvoPecho" }) do
		if not modelo:FindFirstChild(nombre, true) then
			table.insert(problemas, "falta " .. nombre)
		end
	end
	if #problemas > 0 then
		return "PROBLEMAS: " .. table.concat(problemas, ", ")
	end
	return string.format("OK · %d piezas (%d ancladas) · %d soldaduras · 3 Motor6D", piezas, ancladas, soldadas)
end

-- Edit (Command Bar): reconstruye el muneco (borra TODAS las copias previas) con deshacer (Ctrl+Z)
function ColocarMunecoPrueba.aplicar(cf: CFrame?): Model?
	local enEdit = not RunService:IsRunning()
	local historial = if enEdit then game:GetService("ChangeHistoryService") else nil
	local grabacion = if historial then historial:TryBeginRecording("ColocarMunecoPrueba") else nil
	local ok, modelo, borrados = pcall(colocar, cf)
	if historial and grabacion then
		historial:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		warn("[ColocarMunecoPrueba] Error: " .. tostring(modelo))
		return nil
	end
	local m = modelo :: Model
	local p = m:GetPivot()
	print(string.format(
		"[ColocarMunecoPrueba] %s en (%.2f, %.2f, %.2f) mirando (%.2f, %.2f) · %d copias previas borradas · verificar: %s",
		m:GetFullName(), p.Position.X, p.Position.Y, p.Position.Z, p.LookVector.X, p.LookVector.Z, borrados, ColocarMunecoPrueba.verificar(m)
	))
	return m
end

-- Runtime (SistemaCombate al arrancar): si ya hay un muneco en Workspace no hace nada; si no, lo construye.
function ColocarMunecoPrueba.asegurar(): Model?
	local previo = existentes()[1]
	if previo then
		return previo
	end
	if not zonaCazador() then
		warn("[ColocarMunecoPrueba] No existe Workspace.MapaMedieval.ZonaCazador: no se coloca el muneco")
		return nil
	end
	local modelo = colocar(nil)
	print("[ColocarMunecoPrueba] Muneco creado en el arranque (no estaba guardado en el place): " .. ColocarMunecoPrueba.verificar(modelo))
	return modelo
end

return ColocarMunecoPrueba
