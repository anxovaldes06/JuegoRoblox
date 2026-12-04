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
--   * Son decorativas (como en Terraria); el Hada da luz.

local Mascotas = {}

Mascotas.TIPO = "Mascota" -- atributo TipoObjeto de las Tools invocadoras
Mascotas.RANURA = "AM1" -- ranura de SistemaInventario
Mascotas.VISUAL = "VisualMascota" -- Model dentro de la Tool (vista 3D del inventario)
Mascotas.ATRIBUTO_ACTIVA = "MascotaActiva" -- atributo del Player: id de la criatura invocada ("" = ninguna)
Mascotas.ATRIBUTO_MASCOTA = "Mascota" -- atributo de la Tool: id de la criatura que invoca

export type Movimiento = "Saltar" | "Flotar" | "Volar"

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
}

local DEFINICIONES: { [string]: Definicion } = {
	ZanahoriaDorada = {
		nombre = "ZanahoriaDorada",
		visible = "Zanahoria Dorada",
		criatura = "Conejo",
		nombreCriatura = "Conejo de las Praderas",
		marca = "TieneZanahoriaDorada",
		orden = 1,
		oro = 150,
		materiales = {},
		descripcion = "Un conejito blanco te sigue a saltitos a todas partes.",
		movimiento = "Saltar",
		altura = 0,
		luz = nil,
	},
	FarolDeHada = {
		nombre = "FarolDeHada",
		visible = "Farol de Hada",
		criatura = "Hada",
		nombreCriatura = "Hada del Bosque",
		marca = "TieneFarolDeHada",
		orden = 2,
		oro = 400,
		materiales = { Savia = 6 },
		descripcion = "Un hada luminosa revolotea a tu lado y alumbra el camino de noche.",
		movimiento = "Flotar",
		altura = 4.4,
		luz = Color3.fromRGB(214, 255, 190),
	},
	HuevoDeDragon = {
		nombre = "HuevoDeDragon",
		visible = "Huevo de Dragón",
		criatura = "Dragoncito",
		nombreCriatura = "Dragoncito de Amatista",
		marca = "TieneHuevoDeDragon",
		orden = 3,
		oro = 900,
		materiales = { Cuarzo = 8 },
		descripcion = "Un dragoncito de amatista vuela sobre tu hombro batiendo las alas.",
		movimiento = "Volar",
		altura = 2.2,
		luz = nil,
	},
}
Mascotas.DEFINICIONES = DEFINICIONES
Mascotas.ORDEN = { "ZanahoriaDorada", "FarolDeHada", "HuevoDeDragon" } :: { string }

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

-- Definicion a partir del id de la CRIATURA ("Conejo", "Hada"...)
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
-- El frente de las criaturas es -Z. El pivote del Conejo esta en el suelo; el del Hada y el Dragoncito en
-- el centro del cuerpo.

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

local function hada(m: Model, luz: Color3)
	local nucleo = pieza(m, "Nucleo", "Cuerpo", V3(0.55, 0.55, 0.55), CF(0, 0, 0), NEON, Color3.fromRGB(255, 244, 178), BOLA)
	local aura = pieza(m, "Aura", "Cuerpo", V3(1, 1, 1), CF(0, 0, 0), NEON, Color3.fromRGB(190, 255, 205), BOLA)
	aura.Transparency = 0.78
	pieza(m, "Gorro", "Cuerpo", V3(0.18, 0.3, 0.18), CF(0, 0.36, 0) * CFrame.Angles(0, 0, 0.2), LISO, Color3.fromRGB(110, 190, 90))
	local alaColor = Color3.fromRGB(196, 240, 255)
	for _, x in ipairs({ -1, 1 }) do
		local grupo = if x < 0 then "AlaIzq" else "AlaDer"
		local pivote = V3(x * 0.12, 0.04, 0.12)
		local a = pieza(m, "AlaSup", grupo, V3(0.04, 0.62, 0.42), CF(x * 0.42, 0.22, 0.14) * CFrame.Angles(0, x * 0.35, -x * 0.55), VIDRIO, alaColor, nil, pivote)
		local b = pieza(m, "AlaInf", grupo, V3(0.04, 0.4, 0.3), CF(x * 0.34, -0.16, 0.16) * CFrame.Angles(0, x * 0.3, x * 0.5), VIDRIO, alaColor, nil, pivote)
		a.Transparency = 0.35
		b.Transparency = 0.35
	end
	local l = Instance.new("PointLight")
	l.Color = luz
	l.Brightness = 1.6
	l.Range = 12
	l.Shadows = false
	l.Parent = nucleo
	local chispas = Instance.new("ParticleEmitter")
	chispas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chispas.Rate = 7
	chispas.Lifetime = NumberRange.new(0.6, 1.1)
	chispas.Speed = NumberRange.new(0.4, 1.2)
	chispas.SpreadAngle = Vector2.new(180, 180)
	chispas.Size = NumberSequence.new(0.18, 0)
	chispas.Color = ColorSequence.new(luz)
	chispas.LightEmission = 1
	chispas.Transparency = NumberSequence.new(0.2, 1)
	chispas.Parent = nucleo
end

local function dragoncito(m: Model)
	local amatista = Color3.fromRGB(150, 98, 212)
	local claro = Color3.fromRGB(222, 202, 246)
	local hueso = Color3.fromRGB(246, 232, 200)
	pieza(m, "Cuerpo", "Cuerpo", V3(0.85, 0.85, 0.85), CF(0, 0, 0.05), LISO, amatista, BOLA)
	pieza(m, "Vientre", "Cuerpo", V3(0.6, 0.6, 0.6), CF(0, -0.13, -0.14), LISO, claro, BOLA)
	pieza(m, "Cabeza", "Cuerpo", V3(0.62, 0.62, 0.62), CF(0, 0.36, -0.55), LISO, amatista, BOLA)
	pieza(m, "Hocico", "Cuerpo", V3(0.34, 0.24, 0.34), CF(0, 0.28, -0.88), LISO, amatista)
	for _, x in ipairs({ -1, 1 }) do
		pieza(m, "Ojo", "Cuerpo", V3(0.13, 0.13, 0.13), CF(x * 0.16, 0.46, -0.78), NEON, Color3.fromRGB(255, 222, 90), BOLA)
		pieza(m, "Cuerno", "Cuerpo", V3(0.08, 0.3, 0.08), CF(x * 0.13, 0.7, -0.46) * CFrame.Angles(0.45, 0, x * 0.22), LISO, hueso)
		pieza(m, "PataDel", "Cuerpo", V3(0.2, 0.2, 0.2), CF(x * 0.22, -0.4, -0.08), LISO, amatista, BOLA)
		pieza(m, "PataTras", "Cuerpo", V3(0.22, 0.22, 0.22), CF(x * 0.22, -0.36, 0.3), LISO, amatista, BOLA)
		local grupo = if x < 0 then "AlaIzq" else "AlaDer"
		local pivote = V3(x * 0.25, 0.24, 0.1)
		pieza(m, "Ala", grupo, V3(0.82, 0.05, 0.5), CF(x * 0.62, 0.3, 0.12) * CFrame.Angles(0, 0, x * 0.18), LISO, claro, nil, pivote)
		pieza(m, "AlaHueso", grupo, V3(0.84, 0.08, 0.08), CF(x * 0.62, 0.33, -0.12) * CFrame.Angles(0, 0, x * 0.18), LISO, amatista, nil, pivote)
	end
	pieza(m, "ColaBase", "Cola", V3(0.24, 0.24, 0.6), CF(0, -0.06, 0.72) * CFrame.Angles(0.3, 0, 0), LISO, amatista, nil, V3(0, 0, 0.42))
	pieza(m, "ColaPunta", "Cola", V3(0.14, 0.14, 0.42), CF(0, -0.22, 1.1) * CFrame.Angles(0.35, 0, 0), LISO, amatista, nil, V3(0, 0, 0.42))
	pieza(m, "ColaFlecha", "Cola", V3(0.32, 0.05, 0.26), CF(0, -0.3, 1.36) * CFrame.Angles(0.35, 0, 0), LISO, claro, nil, V3(0, 0, 0.42))
end

-- Modelo de la criatura (todas las piezas ancladas y sin colision), pivote en el origen.
function Mascotas.construirMascota(criatura: string): Model
	local m = Instance.new("Model")
	m.Name = "Mascota_" .. criatura
	local def = Mascotas.porCriatura(criatura)
	if criatura == "Hada" then
		hada(m, if def and def.luz then def.luz else Color3.fromRGB(214, 255, 190))
	elseif criatura == "Dragoncito" then
		dragoncito(m)
	else
		conejo(m)
	end
	m.WorldPivot = CFrame.identity
	return m
end

-- Icono 3D del invocador (inventario, menu del establo): recto y centrado, con el frente hacia +Z.
function Mascotas.construirIcono(nombre: string): Model
	local m = Instance.new("Model")
	m.Name = Mascotas.VISUAL
	if nombre == "FarolDeHada" then
		local bronce = Color3.fromRGB(176, 126, 64)
		pieza(m, "Base", "Cuerpo", V3(0.2, 0.9, 0.9), CF(0, -0.75, 0) * CFrame.Angles(0, 0, math.rad(90)), METAL, bronce, CIL)
		local vidrio = pieza(m, "Vidrio", "Cuerpo", V3(0.75, 1.1, 0.75), CF(0, 0, 0), VIDRIO, Color3.fromRGB(210, 255, 225))
		vidrio.Transparency = 0.55
		pieza(m, "Luz", "Cuerpo", V3(0.5, 0.5, 0.5), CF(0, 0, 0), NEON, Color3.fromRGB(230, 255, 170), BOLA)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				pieza(m, "Varilla", "Cuerpo", V3(0.08, 1.15, 0.08), CF(x * 0.4, 0, z * 0.4), METAL, bronce)
			end
			pieza(m, "Alita", "Cuerpo", V3(0.04, 0.5, 0.34), CF(x * 0.55, 0.35, 0) * CFrame.Angles(0, 0, -x * 0.6), VIDRIO, Color3.fromRGB(196, 240, 255))
		end
		pieza(m, "Tapa", "Cuerpo", V3(0.95, 0.16, 0.95), CF(0, 0.64, 0), METAL, bronce)
		pieza(m, "Asa", "Cuerpo", V3(0.12, 0.5, 0.5), CF(0, 0.95, 0) * CFrame.Angles(0, math.rad(90), 0), METAL, bronce, CIL)
	elseif nombre == "HuevoDeDragon" then
		local lila = Color3.fromRGB(176, 128, 226)
		pieza(m, "Nido", "Cuerpo", V3(0.3, 1.5, 1.5), CF(0, -0.78, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.Material.Wood, Color3.fromRGB(120, 86, 52), CIL)
		pieza(m, "Huevo", "Cuerpo", V3(1.15, 1.15, 1.15), CF(0, -0.1, 0), LISO, lila, BOLA)
		pieza(m, "HuevoAlto", "Cuerpo", V3(0.9, 0.9, 0.9), CF(0, 0.32, 0), LISO, lila, BOLA)
		for i, p in ipairs({ V3(0.3, 0.2, 0.42), V3(-0.38, -0.05, 0.36), V3(0.05, 0.55, 0.34), V3(-0.15, -0.35, 0.5), V3(0.42, -0.3, 0.3) }) do
			pieza(m, "Mancha" .. i, "Cuerpo", V3(0.2, 0.2, 0.2), CF(p), Enum.Material.Neon, Color3.fromRGB(110, 64, 170), BOLA)
		end
	else -- ZanahoriaDorada
		local oro = Color3.fromRGB(240, 182, 58)
		local tramos = { { 0.72, 0.4 }, { 0.6, 0.0 }, { 0.46, -0.4 }, { 0.3, -0.78 }, { 0.14, -1.08 } }
		for i, t in ipairs(tramos) do
			pieza(m, "Tramo" .. i, "Cuerpo", V3(0.42, t[1], t[1]), CF(0, t[2], 0) * CFrame.Angles(0, 0, math.rad(90)), METAL, oro, CIL)
		end
		local verde = Color3.fromRGB(86, 176, 72)
		for i, a in ipairs({ -0.35, 0, 0.35 }) do
			pieza(m, "Hoja" .. i, "Cuerpo", V3(0.14, 0.7, 0.1), CF(math.sin(a) * 0.3, 0.92, 0) * CFrame.Angles(0, 0, -a), LISO, verde)
		end
		pieza(m, "Destello", "Cuerpo", V3(0.16, 0.16, 0.16), CF(0.2, 0.2, 0.34), NEON, Color3.fromRGB(255, 250, 210), BOLA)
	end
	-- Pivote recto y centrado: si no, el Model hereda el giro de una pieza y sale torcido en el ViewportFrame
	local cf, _ = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position)
	return m
end

return Mascotas
