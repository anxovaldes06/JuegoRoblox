--!strict
-- MedievalUI (ReplicatedStorage.MedievalUI)
-- Utilidades de construcción de interfaz con estética medieval (madera oscura y bordes dorados).
-- Utiliza exclusivamente Scale + UIAspectRatioConstraint + UISizeConstraint para adaptarse a PC, Tablet y Móvil.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

-- Invocadores de mascota (ranura MASCOTA / AM1 de la mochila): nombres e icono 3D
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
local ModelosAmatista = require(ReplicatedStorage:WaitForChild("ModelosAmatista"))

local MedievalUI = {}

MedievalUI.Paleta = {
	MaderaOscura = Color3.fromRGB(28, 20, 15),
	MaderaMedia = Color3.fromRGB(46, 33, 24),
	MaderaClara = Color3.fromRGB(68, 49, 35),
	Pergamino = Color3.fromRGB(232, 216, 184),
	Oro = Color3.fromRGB(224, 178, 72),
	OroBrillante = Color3.fromRGB(255, 218, 115),
	OroApagado = Color3.fromRGB(145, 114, 54),
	TextoClaro = Color3.fromRGB(246, 239, 224),
	TextoSecundario = Color3.fromRGB(198, 184, 158),
	VerdeActivo = Color3.fromRGB(76, 168, 92),
	RojoCerrar = Color3.fromRGB(168, 52, 48),
	Sombra = Color3.fromRGB(10, 7, 5),
}

MedievalUI.Fuentes = {
	Titulo = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	Cuerpo = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold),
	Negrita = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy),
}

function MedievalUI.esTactil(): boolean
	return UserInputService.TouchEnabled
end

-- Quita los atajos de teclado entre corchetes ("[B]", "[E]", "[Esc]", "[F]"...) si la pantalla es tactil EN
-- ESTE MOMENTO: en movil no hay teclas. Los textos del juego (y los avisos del servidor) escriben siempre el
-- atajo asi, entre corchetes y al final de la frase, para que se pueda quitar sin romperla.
function MedievalUI.sinTeclas(texto: string): string
	if not UserInputService.TouchEnabled then
		return texto
	end
	local limpio = string.gsub(texto, "%s*%[%w+%]", "")
	limpio = string.gsub(limpio, "  +", " ")
	return (string.gsub(limpio, "%s+([%.,:;])", "%1"))
end

function MedievalUI.prepararScreenGui(gui: ScreenGui, orden: number)
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = orden
end

function MedievalUI.redondear(inst: Instance, escalaRadio: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(escalaRadio or 0.14, 0)
	corner.Parent = inst
	return corner
end

function MedievalUI.borde(inst: Instance, color: Color3?, grosor: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color or MedievalUI.Paleta.Oro
	stroke.Thickness = grosor or 2
	stroke.Parent = inst
	return stroke
end

-- Degradado vertical (arriba -> abajo) sobre el color de fondo de `inst` (que debe ser blanco o claro para que
-- el degradado mande; si no, se multiplica con BackgroundColor3).
function MedievalUI.degradado(inst: Instance, arriba: Color3, abajo: Color3, rotacion: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(arriba, abajo)
	g.Rotation = rotacion or 90
	g.Parent = inst
	return g
end

-- Fondo de madera con veta: color base blanco + degradado de MaderaClara a MaderaOscura.
function MedievalUI.fondoMadera(frame: GuiObject, claro: Color3?, oscuro: Color3?)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	MedievalUI.degradado(frame, claro or MedievalUI.Paleta.MaderaMedia, oscuro or MedievalUI.Paleta.MaderaOscura)
end

-- Realce al pasar el raton: el boton se aclara y su borde brilla. No hace nada en tactil.
function MedievalUI.efectoHover(boton: GuiButton, borde: UIStroke?)
	local original = boton.BackgroundColor3
	local bordeOriginal = if borde then borde.Color else nil
	boton.MouseEnter:Connect(function()
		if not boton.Active then
			return
		end
		original = boton.BackgroundColor3
		boton.BackgroundColor3 = original:Lerp(Color3.new(1, 1, 1), 0.14)
		if borde then
			borde.Color = MedievalUI.Paleta.OroBrillante
		end
	end)
	boton.MouseLeave:Connect(function()
		boton.BackgroundColor3 = original
		if borde and bordeOriginal then
			borde.Color = bordeOriginal
		end
	end)
end

function MedievalUI.limitarTamano(inst: Instance, minPx: Vector2?, maxPx: Vector2?): UISizeConstraint
	local constraint = Instance.new("UISizeConstraint")
	if minPx then
		constraint.MinSize = minPx
	end
	if maxPx then
		constraint.MaxSize = maxPx
	end
	constraint.Parent = inst
	return constraint
end

function MedievalUI.aspecto(inst: Instance, ratio: number): UIAspectRatioConstraint
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = ratio
	aspect.Parent = inst
	return aspect
end

function MedievalUI.panelMadera(padre: Instance, nombre: string, pos: UDim2, tam: UDim2, ancla: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = nombre
	frame.Position = pos
	frame.Size = tam
	frame.AnchorPoint = ancla or Vector2.new(0, 0)
	frame.BackgroundTransparency = 0.04
	frame.BorderSizePixel = 0
	frame.Parent = padre
	MedievalUI.fondoMadera(frame, Color3.fromRGB(52, 38, 28), MedievalUI.Paleta.MaderaOscura)

	MedievalUI.redondear(frame, 0.04)
	MedievalUI.borde(frame, MedievalUI.Paleta.Oro, 2.2)
	return frame
end

-- Texto legible sobre madera: contorno suave (separa las letras del fondo y del icono de detras) y
-- topes de tamano. Sin `minPx`, el texto sigue encogiendose si hace falta, pero nunca por debajo del
-- minimo indicado ni por encima del maximo (evita titulos gigantes en pantallas grandes).
function MedievalUI.textoLegible(lbl: TextLabel | TextButton, minPx: number?, maxPx: number?): UITextSizeConstraint
	-- Luau no deja escribir propiedades sobre una union de clases; se accede por `any`.
	local t = lbl :: any
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.TextStrokeColor3 = MedievalUI.Paleta.Sombra
	if t.TextStrokeTransparency > 0.7 then
		t.TextStrokeTransparency = 0.7
	end
	local tope = lbl:FindFirstChildOfClass("UITextSizeConstraint")
	if not tope then
		local nuevo = Instance.new("UITextSizeConstraint")
		nuevo.Parent = lbl
		tope = nuevo
	end
	local limite = tope :: UITextSizeConstraint
	limite.MinTextSize = minPx or 1
	limite.MaxTextSize = maxPx or 100
	return limite
end

function MedievalUI.etiqueta(
	padre: Instance,
	nombre: string,
	texto: string,
	pos: UDim2,
	tam: UDim2,
	color: Color3?,
	fuente: Font?,
	alineacion: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = nombre
	lbl.BackgroundTransparency = 1
	lbl.Position = pos
	lbl.Size = tam
	lbl.Text = texto
	lbl.TextColor3 = color or MedievalUI.Paleta.TextoClaro
	lbl.FontFace = fuente or MedievalUI.Fuentes.Cuerpo
	lbl.TextScaled = true
	lbl.TextXAlignment = alineacion or Enum.TextXAlignment.Center
	lbl.Parent = padre
	MedievalUI.textoLegible(lbl, nil, 64)
	return lbl
end

function MedievalUI.botonMedieval(
	padre: Instance,
	nombre: string,
	texto: string,
	pos: UDim2,
	tam: UDim2,
	colorFondo: Color3?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = nombre
	btn.Position = pos
	btn.Size = tam
	btn.BackgroundColor3 = colorFondo or MedievalUI.Paleta.MaderaMedia
	btn.AutoButtonColor = true
	btn.BorderSizePixel = 0
	btn.Text = texto
	btn.TextColor3 = MedievalUI.Paleta.TextoClaro
	btn.FontFace = MedievalUI.Fuentes.Negrita
	btn.TextScaled = true
	btn.Parent = padre
	MedievalUI.textoLegible(btn, nil, 40)

	MedievalUI.redondear(btn, 0.16)
	MedievalUI.borde(btn, MedievalUI.Paleta.OroApagado, 1.8)
	-- Garantiza área táctil cómoda en móviles (>= 44x44 px)
	MedievalUI.limitarTamano(btn, Vector2.new(44, 44), nil)
	return btn
end

-- ============================================================================
-- OBJETOS: NOMBRE VISIBLE Y VISTA 3D (compartido por Hotbar e Inventario)
-- ============================================================================
local NOMBRES_OBJETOS: { [string]: string } = {
	VaritaBurbujas = "Varita de Burbujas",
	Pico = "Pico de Minero",
	Linterna = "Linterna Antigua",
	FlautaDePan = "Flauta de Pan",
	Espada = "Espada",
	Escudo = "Escudo",
	Carbon = "Carbón",
	Cuarzo = "Cuarzo",
	Tela = "Telaraña",
	Savia = "Savia",
	PocionCuracion = "Poción de Curación",
	PocionEstamina = "Poción de Reducción de Estamina",
	PocionFuerza = "Poción de Aumento de Fuerza",
	PocionDefensa = "Poción de Aumento de Defensa",
	CascoCuarzo = "Casco de Cuarzo",
	CorazaCuarzo = "Coraza de Cuarzo",
	PernerasCuarzo = "Perneras de Cuarzo",
	Hierro = "Mena de Hierro",
	LingoteHierro = "Lingote de Hierro",
	CascoHierro = "Casco de Hierro",
	CorazaHierro = "Coraza de Hierro",
	PernerasHierro = "Perneras de Hierro",
	MazaConPinchos = "Maza con pinchos",
	BaculoAmatista = "Báculo de Amatista",
	Amatista = "Amatista",
	NucleoAmatista = "Núcleo de Amatista",
	LibroDeLosMuertos = "Libro de los Muertos",
	-- (2026-12-09) Botin de los Esqueletos Vikingos
	CascoVikingo = "Casco Vikingo",
	HachaVikinga = "Hacha Vikinga",
	ArcoEsqueleto = "Arco Esqueleto",
	GuadanaEspectral = "Guadaña Espectral",
	VestidoParca = "Vestido de la Parca",
	SetaMisteriosa = "Seta misteriosa",
}

-- Descripcion corta de los objetos que no son armadura (detalle de la mochila).
local DESCRIPCIONES: { [string]: string } = {
	Carbon = "Carbón de las vetas de la Mina. Combustible del horno de la Herrería [E].",
	Cuarzo = "Cristal de cuarzo picado en las vetas. Material de la armadura de cuarzo.",
	Tela = "Telaraña recogida con E en el bosque de arañas. Se vende al Mercader.",
	Savia = "Savia dorada recogida con E en los árboles del bosque de lobos. Se vende al Mercader.",
	Hierro = "Mena de hierro de las Minas de Hierro. Fúndela con Carbón en el horno de la Herrería [E].",
	LingoteHierro = "Lingote de hierro fundido. Con él se forja la armadura de hierro en el yunque de la Herrería [E].",
	MazaConPinchos = "Botín del Trol de las Cavernas. Golpe seco y pesado: más daño que la espada, pero más lenta.",
	BaculoAmatista = "Arma principal del Mago Alfredo (hueco 1). Hace caer rayos del cielo sobre el enemigo al que apuntas (35 studs). No se puede eliminar.",
	Amatista = "Cristal de amatista picado en las Minas de Amatista. El Mercader lo compra a buen precio.",
	NucleoAmatista = "OBJETO DE MISIÓN. Geoda que guardaba un Guardián de Amatista: roca por fuera y, por dentro, cuarzo blanco y amatista púrpura alrededor de un corazón que brilla. No se vende.",
	LibroDeLosMuertos = "Grimorio antiguo entregado por el Cura. Úsalo de noche en el altar de la cruz y la rosa negra del cementerio. No se puede eliminar.",
	HachaVikinga = "Botín del Esqueleto Guerrero. Arma principal (hueco 1): hachazos más fuertes que la espada y más rápidos que la maza.",
	ArcoEsqueleto = "Botín del Esqueleto Arquero. Arma principal (hueco 1): dispara flechas reales hacia donde apuntas (hasta 70 studs).",
	GuadanaEspectral = "Botín de La Parca. Arma principal (hueco 1): tres golpes amplios que además lanzan una hoz morada a media distancia y, con [G], una lanza espectral que atraviesa a 3 enemigos (30 de estamina, cada 4 s). Se mejora en el Herrero.",
	VestidoParca = "Botín de La Parca. Túnica negra de cuerpo entero para la ranura de Coraza: +11 de Defensa. Tapa el casco y las perneras, que siguen dando su Defensa. DASH SOMBRÍO: pulsa dos veces una dirección (botón SOMBRA en móvil) y te desvaneces en humo 16 pasos más allá (25 de estamina, cada 7 s).",
	VaritaBurbujas = "Varita del Alquimista (tecla 3). Haz clic para soplar burbujas de colores que ven todos los jugadores.",
	SetaMisteriosa = "OBJETO DE MISIÓN. La seta que le robaron al Demoledor. Equípala y haz clic para darle un mordisquito: 15 segundos de mareo de colores. No se gasta, no se vende y no se puede eliminar.",
}

-- Objetos especiales de MISION (borde y etiqueta propios en la mochila; el Mercader no los compra)
MedievalUI.OBJETOS_MISION = { NucleoAmatista = true, SetaMisteriosa = true } :: { [string]: boolean }
function MedievalUI.esObjetoMision(nombre: string?): boolean
	return nombre ~= nil and MedievalUI.OBJETOS_MISION[nombre] == true
end

function MedievalUI.descripcionObjeto(id: string): string?
	local mascota = Mascotas.definicion(id)
	if mascota then
		local texto = string.format("Invoca: %s. %s", mascota.nombreCriatura, mascota.descripcion)
		return if mascota.origen then texto .. " " .. mascota.origen else texto
	end
	return DESCRIPCIONES[id]
end

-- Materiales apilables del inventario (no son Tools): la cantidad es el IntValue Perfil.<nombre>.
MedievalUI.MATERIALES = {
	Carbon = true,
	Cuarzo = true,
	Hierro = true,
	LingoteHierro = true,
	Tela = true,
	Savia = true,
	Amatista = true,
	NucleoAmatista = true,
} :: { [string]: boolean }

function MedievalUI.esMaterial(nombre: string?): boolean
	return nombre ~= nil and MedievalUI.MATERIALES[nombre] == true
end

function MedievalUI.cantidadMaterial(jugador: Player, nombre: string): number
	local perfil = jugador:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Modelo pequeno (solo piezas) para la vista 3D de un material.
function MedievalUI.modeloMaterial(nombre: string): Model
	if nombre == "Amatista" then
		return ModelosAmatista.construirAmatista()
	elseif nombre == "NucleoAmatista" then
		return ModelosAmatista.construirNucleo()
	end
	local modelo = Instance.new("Model")
	local function pieza(tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, forma: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = tam
		p.CFrame = cf
		p.Material = mat
		p.Color = color
		if forma then
			p.Shape = forma
		end
		p.Parent = modelo
		return p
	end
	if nombre == "Carbon" then
		local negro = Color3.fromRGB(30, 28, 30)
		pieza(Vector3.new(1.3, 0.9, 1.1), CFrame.Angles(0.3, 0.4, 0.2), Enum.Material.Slate, negro)
		pieza(Vector3.new(0.9, 0.7, 0.8), CFrame.new(0.9, -0.2, 0.3) * CFrame.Angles(0.6, 1.1, 0.4), Enum.Material.Slate, Color3.fromRGB(40, 38, 42))
		pieza(Vector3.new(0.8, 0.6, 0.7), CFrame.new(-0.8, -0.25, -0.2) * CFrame.Angles(1.0, 0.2, 0.7), Enum.Material.Slate, negro)
		pieza(Vector3.new(0.5, 0.12, 0.08), CFrame.new(0.1, 0.2, -0.56) * CFrame.Angles(0, 0, 0.5), Enum.Material.Neon, Color3.fromRGB(255, 110, 30))
	elseif nombre == "Tela" then
		-- Ovillo de telaraña: bola de hilo con hebras sueltas (icono del Mercader al venderla)
		local hilo = Color3.fromRGB(236, 234, 228)
		pieza(Vector3.new(1.5, 1.5, 1.5), CFrame.Angles(0.2, 0.5, 0.1), Enum.Material.Fabric, hilo, Enum.PartType.Ball)
		pieza(Vector3.new(2.6, 0.08, 0.08), CFrame.new(0.1, 0.15, -0.3) * CFrame.Angles(0, 0.2, 0.35), Enum.Material.Fabric, Color3.fromRGB(214, 212, 206))
		pieza(Vector3.new(2.2, 0.07, 0.07), CFrame.new(-0.2, -0.35, 0.2) * CFrame.Angles(0.5, 0, -0.4), Enum.Material.Fabric, hilo)
		pieza(Vector3.new(1.4, 0.07, 0.07), CFrame.new(0.45, 0.55, 0.1) * CFrame.Angles(0.2, 1.1, 0.8), Enum.Material.Fabric, Color3.fromRGB(206, 204, 198))
	elseif nombre == "Savia" then
		-- Gotas de resina ambar sobre un nudo de rama
		local ambar = Color3.fromRGB(222, 152, 38)
		pieza(Vector3.new(2.2, 0.45, 0.45), CFrame.Angles(0, 0, 0.25), Enum.Material.Wood, Color3.fromRGB(96, 68, 44))
		pieza(Vector3.new(0.9, 0.9, 0.9), CFrame.new(-0.35, 0.45, 0), Enum.Material.Glass, ambar, Enum.PartType.Ball)
		pieza(Vector3.new(0.6, 0.6, 0.6), CFrame.new(0.35, 0.9, 0.15), Enum.Material.Glass, Color3.fromRGB(236, 178, 60), Enum.PartType.Ball)
		pieza(Vector3.new(0.35, 0.8, 0.35), CFrame.new(0.35, 0.35, 0.15), Enum.Material.Glass, ambar)
		pieza(Vector3.new(0.22, 0.22, 0.22), CFrame.new(0.05, 1.25, 0.05), Enum.Material.Neon, Color3.fromRGB(255, 214, 120), Enum.PartType.Ball)
	elseif nombre == "PocionCuracion" then
		-- Matraz redondo de cristal con el liquido rojo a la vista (el ViewportFrame no refracta el Glass: el
		-- vidrio es SmoothPlastic semitransparente y el liquido va dentro, mas pequeno), cuello con anilla de
		-- laton, corcho con lacre y una cruz blanca de sanacion en la etiqueta.
		local vidrio = Color3.fromRGB(214, 236, 246)
		local rojo = Color3.fromRGB(222, 40, 58)
		local laton = Color3.fromRGB(214, 168, 72)
		pieza(Vector3.new(1.7, 1.7, 1.7), CFrame.new(0, -0.35, 0), Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Ball).Transparency = 0.62
		pieza(Vector3.new(1.45, 1.45, 1.45), CFrame.new(0, -0.42, 0), Enum.Material.SmoothPlastic, rojo, Enum.PartType.Ball)
		pieza(Vector3.new(0.5, 0.5, 0.5), CFrame.new(-0.32, -0.05, 0.55), Enum.Material.Neon, Color3.fromRGB(255, 130, 140), Enum.PartType.Ball)
		pieza(Vector3.new(0.16, 0.16, 0.16), CFrame.new(-0.45, 0.2, 0.78), Enum.Material.Neon, Color3.fromRGB(255, 255, 255), Enum.PartType.Ball)
		pieza(Vector3.new(0.5, 0.75, 0.5), CFrame.new(0, 0.75, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.45
		pieza(Vector3.new(0.38, 0.5, 0.38), CFrame.new(0, 0.62, 0), Enum.Material.SmoothPlastic, rojo)
		pieza(Vector3.new(0.62, 0.14, 0.62), CFrame.new(0, 0.48, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(0.56, 0.42, 0.56), CFrame.new(0, 1.28, 0), Enum.Material.Wood, Color3.fromRGB(156, 110, 66))
		pieza(Vector3.new(0.64, 0.14, 0.64), CFrame.new(0, 1.5, 0), Enum.Material.SmoothPlastic, Color3.fromRGB(150, 24, 34))
		-- Etiqueta de pergamino con la cruz
		pieza(Vector3.new(0.82, 0.62, 0.08), CFrame.new(0, -0.35, 0.84), Enum.Material.SmoothPlastic, Color3.fromRGB(236, 220, 180))
		pieza(Vector3.new(0.14, 0.44, 0.06), CFrame.new(0, -0.35, 0.9), Enum.Material.SmoothPlastic, Color3.fromRGB(196, 30, 44))
		pieza(Vector3.new(0.44, 0.14, 0.06), CFrame.new(0, -0.35, 0.9), Enum.Material.SmoothPlastic, Color3.fromRGB(196, 30, 44))
	elseif nombre == "ElixirEstamina" then
		-- Botella alta y facetada de elixir verde: hombros, cuello largo, tapon de laton y un rayo dorado
		-- (energia) en la etiqueta. Silueta distinta de la pocion para reconocerla de un vistazo.
		local vidrio = Color3.fromRGB(206, 240, 222)
		local verde = Color3.fromRGB(46, 206, 96)
		local laton = Color3.fromRGB(222, 176, 70)
		local vertical = CFrame.Angles(0, 0, math.rad(90)) -- el eje de un Cylinder es X
		pieza(Vector3.new(1.9, 1.3, 1.3), CFrame.new(0, -0.45, 0) * vertical, Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Cylinder).Transparency = 0.6
		pieza(Vector3.new(1.6, 1.1, 1.1), CFrame.new(0, -0.55, 0) * vertical, Enum.Material.SmoothPlastic, verde, Enum.PartType.Cylinder)
		pieza(Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 0.5, 0), Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Ball).Transparency = 0.55
		pieza(Vector3.new(0.7, 0.7, 0.7), CFrame.new(0, 0.42, 0), Enum.Material.SmoothPlastic, verde, Enum.PartType.Ball)
		pieza(Vector3.new(0.34, 0.7, 0.34), CFrame.new(0, 1.15, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.4
		pieza(Vector3.new(0.5, 0.16, 0.5), CFrame.new(0, 0.86, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(0.46, 0.34, 0.46), CFrame.new(0, 1.62, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(0.26, 0.26, 0.26), CFrame.new(0, 1.86, 0), Enum.Material.Metal, laton, Enum.PartType.Ball)
		pieza(Vector3.new(0.3, 0.9, 0.3), CFrame.new(-0.3, -0.4, 0.5), Enum.Material.Neon, Color3.fromRGB(150, 255, 180)).Transparency = 0.35
		-- Etiqueta con rayo
		pieza(Vector3.new(0.84, 0.78, 0.08), CFrame.new(0, -0.5, 0.66), Enum.Material.SmoothPlastic, Color3.fromRGB(236, 220, 180))
		pieza(Vector3.new(0.14, 0.4, 0.06), CFrame.new(0.06, -0.36, 0.72) * CFrame.Angles(0, 0, math.rad(-25)), Enum.Material.Neon, Color3.fromRGB(255, 196, 40))
		pieza(Vector3.new(0.3, 0.1, 0.06), CFrame.new(0, -0.52, 0.72), Enum.Material.Neon, Color3.fromRGB(255, 196, 40))
		pieza(Vector3.new(0.14, 0.4, 0.06), CFrame.new(-0.06, -0.68, 0.72) * CFrame.Angles(0, 0, math.rad(-25)), Enum.Material.Neon, Color3.fromRGB(255, 196, 40))
	elseif nombre == "PocionEstamina" then
		-- (2026-12-09) Reduccion de Estamina: frasco ancho y achatado (cantimplora de cristal) con liquido
		-- turquesa, correa de cuero, tapon de laton y una PLUMA (ligereza) en la etiqueta.
		local vidrio = Color3.fromRGB(214, 244, 240)
		local turquesa = Color3.fromRGB(46, 196, 180)
		local laton = Color3.fromRGB(214, 168, 72)
		local cuerpo = pieza(Vector3.new(1.9, 1.9, 1.9), CFrame.new(0, -0.3, 0), Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Ball)
		cuerpo.Transparency = 0.6
		local m1 = Instance.new("SpecialMesh")
		m1.MeshType = Enum.MeshType.Sphere
		m1.Scale = Vector3.new(1, 1, 0.62)
		m1.Parent = cuerpo
		local liquido = pieza(Vector3.new(1.62, 1.62, 1.62), CFrame.new(0, -0.38, 0), Enum.Material.SmoothPlastic, turquesa, Enum.PartType.Ball)
		local m2 = Instance.new("SpecialMesh")
		m2.MeshType = Enum.MeshType.Sphere
		m2.Scale = Vector3.new(1, 1, 0.6)
		m2.Parent = liquido
		pieza(Vector3.new(0.4, 0.4, 0.4), CFrame.new(-0.4, -0.05, 0.42), Enum.Material.Neon, Color3.fromRGB(170, 255, 240), Enum.PartType.Ball)
		pieza(Vector3.new(0.46, 0.6, 0.46), CFrame.new(0, 0.86, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.45
		pieza(Vector3.new(0.56, 0.14, 0.56), CFrame.new(0, 0.6, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(0.5, 0.3, 0.5), CFrame.new(0, 1.28, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 1.5, 0), Enum.Material.Metal, laton, Enum.PartType.Ball)
		-- Correa de cuero alrededor del frasco
		pieza(Vector3.new(2.0, 0.16, 1.3), CFrame.new(0, -0.3, 0), Enum.Material.Leather, Color3.fromRGB(110, 70, 40))
		-- Etiqueta con pluma
		pieza(Vector3.new(0.86, 0.7, 0.08), CFrame.new(0, -0.32, 0.6), Enum.Material.SmoothPlastic, Color3.fromRGB(236, 220, 180))
		pieza(Vector3.new(0.12, 0.6, 0.06), CFrame.new(0, -0.32, 0.66) * CFrame.Angles(0, 0, math.rad(-32)), Enum.Material.SmoothPlastic, Color3.fromRGB(40, 120, 112))
		pieza(Vector3.new(0.26, 0.44, 0.05), CFrame.new(0.05, -0.24, 0.67) * CFrame.Angles(0, 0, math.rad(-32)), Enum.Material.SmoothPlastic, Color3.fromRGB(60, 170, 156))
	elseif nombre == "PocionFuerza" then
		-- (2026-12-09) Aumento de Fuerza: botella cuadrada y robusta de liquido naranja ardiente, tapon de hierro
		-- con remaches y dos espadas cruzadas en la etiqueta.
		local vidrio = Color3.fromRGB(250, 226, 206)
		local naranja = Color3.fromRGB(244, 108, 30)
		local hierro = Color3.fromRGB(72, 70, 76)
		pieza(Vector3.new(1.45, 1.75, 1.1), CFrame.new(0, -0.35, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.6
		pieza(Vector3.new(1.25, 1.45, 0.9), CFrame.new(0, -0.45, 0), Enum.Material.SmoothPlastic, naranja)
		pieza(Vector3.new(0.3, 1.2, 0.3), CFrame.new(-0.42, -0.4, 0.38), Enum.Material.Neon, Color3.fromRGB(255, 190, 90)).Transparency = 0.35
		pieza(Vector3.new(0.9, 0.3, 0.8), CFrame.new(0, 0.62, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.5
		pieza(Vector3.new(0.42, 0.5, 0.42), CFrame.new(0, 0.98, 0), Enum.Material.SmoothPlastic, vidrio).Transparency = 0.45
		pieza(Vector3.new(0.6, 0.36, 0.6), CFrame.new(0, 1.36, 0), Enum.Material.Metal, hierro)
		for _, x in ipairs({ -0.2, 0.2 }) do
			pieza(Vector3.new(0.1, 0.1, 0.1), CFrame.new(x, 1.36, 0.31), Enum.Material.Metal, Color3.fromRGB(200, 160, 70), Enum.PartType.Ball)
		end
		-- Etiqueta con espadas cruzadas
		pieza(Vector3.new(0.9, 0.82, 0.08), CFrame.new(0, -0.38, 0.56), Enum.Material.SmoothPlastic, Color3.fromRGB(236, 220, 180))
		for _, ang in ipairs({ 40, -40 }) do
			local giro = CFrame.new(0, -0.38, 0.62) * CFrame.Angles(0, 0, math.rad(ang))
			pieza(Vector3.new(0.08, 0.66, 0.05), giro, Enum.Material.SmoothPlastic, Color3.fromRGB(120, 124, 134))
			pieza(Vector3.new(0.26, 0.06, 0.05), giro * CFrame.new(0, -0.2, 0), Enum.Material.SmoothPlastic, Color3.fromRGB(150, 40, 30))
		end
	elseif nombre == "PocionDefensa" then
		-- (2026-12-09) Aumento de Defensa: vial alto de liquido azul acero con anillas de hierro y un escudo en
		-- la etiqueta.
		local vidrio = Color3.fromRGB(214, 228, 250)
		local azul = Color3.fromRGB(56, 116, 236)
		local acero = Color3.fromRGB(150, 158, 172)
		local vertical = CFrame.Angles(0, 0, math.rad(90)) -- el eje de un Cylinder es X
		pieza(Vector3.new(2.2, 1.15, 1.15), CFrame.new(0, -0.35, 0) * vertical, Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Cylinder).Transparency = 0.6
		pieza(Vector3.new(1.85, 0.95, 0.95), CFrame.new(0, -0.48, 0) * vertical, Enum.Material.SmoothPlastic, azul, Enum.PartType.Cylinder)
		for _, y in ipairs({ -1.3, 0.6 }) do
			pieza(Vector3.new(0.14, 1.24, 1.24), CFrame.new(0, y, 0) * vertical, Enum.Material.Metal, acero, Enum.PartType.Cylinder)
		end
		pieza(Vector3.new(0.28, 1.4, 0.28), CFrame.new(-0.32, -0.4, 0.4), Enum.Material.Neon, Color3.fromRGB(150, 200, 255)).Transparency = 0.35
		pieza(Vector3.new(0.5, 0.36, 0.36), CFrame.new(0, 0.96, 0) * vertical, Enum.Material.SmoothPlastic, vidrio, Enum.PartType.Cylinder).Transparency = 0.45
		pieza(Vector3.new(0.34, 0.52, 0.52), CFrame.new(0, 1.3, 0) * vertical, Enum.Material.Metal, acero, Enum.PartType.Cylinder)
		pieza(Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, 1.55, 0), Enum.Material.Metal, acero, Enum.PartType.Ball)
		-- Etiqueta con escudo
		pieza(Vector3.new(0.78, 0.84, 0.08), CFrame.new(0, -0.4, 0.56), Enum.Material.SmoothPlastic, Color3.fromRGB(236, 220, 180))
		pieza(Vector3.new(0.46, 0.36, 0.05), CFrame.new(0, -0.3, 0.62), Enum.Material.SmoothPlastic, Color3.fromRGB(40, 80, 170))
		-- Punta del escudo: cuadrado girado 45 grados bajo el rectangulo
		pieza(Vector3.new(0.33, 0.33, 0.05), CFrame.new(0, -0.47, 0.62) * CFrame.Angles(0, 0, math.rad(45)), Enum.Material.SmoothPlastic, Color3.fromRGB(40, 80, 170))
		pieza(Vector3.new(0.06, 0.5, 0.055), CFrame.new(0, -0.38, 0.63), Enum.Material.SmoothPlastic, Color3.fromRGB(230, 196, 90))
	elseif nombre == "Hierro" then
		-- Mena: roca parda con nodulos de hematites rojiza y destellos metalicos
		local roca = Color3.fromRGB(96, 86, 80)
		local oxido = Color3.fromRGB(132, 72, 50)
		pieza(Vector3.new(1.4, 1.0, 1.2), CFrame.Angles(0.25, 0.5, 0.15), Enum.Material.Slate, roca)
		pieza(Vector3.new(0.8, 0.65, 0.7), CFrame.new(0.55, 0.35, -0.3) * CFrame.Angles(0.7, 0.3, 0.4), Enum.Material.Rock, oxido)
		pieza(Vector3.new(0.6, 0.5, 0.55), CFrame.new(-0.6, 0.25, -0.35) * CFrame.Angles(0.2, 1.0, 0.6), Enum.Material.Rock, oxido)
		pieza(Vector3.new(0.3, 0.3, 0.3), CFrame.new(0.1, 0.55, -0.45) * CFrame.Angles(0.8, 0.8, 0), Enum.Material.Metal, Color3.fromRGB(176, 178, 186))
		pieza(Vector3.new(0.22, 0.22, 0.22), CFrame.new(-0.25, 0.1, -0.62) * CFrame.Angles(0.3, 0.6, 0.9), Enum.Material.Metal, Color3.fromRGB(150, 152, 160))
	elseif nombre == "LingoteHierro" then
		-- Dos lingotes trapezoidales apilados en cruz
		local acero = Color3.fromRGB(150, 154, 162)
		for i, cf in ipairs({ CFrame.new(0, -0.25, 0), CFrame.new(0, 0.3, 0) * CFrame.Angles(0, math.rad(80), 0) }) do
			pieza(Vector3.new(2.0, 0.45, 0.8), cf, Enum.Material.Metal, if i == 1 then acero else Color3.fromRGB(128, 132, 140))
			pieza(Vector3.new(1.7, 0.12, 0.6), cf * CFrame.new(0, 0.27, 0), Enum.Material.Metal, Color3.fromRGB(176, 180, 188))
		end
	else
		local lila = Color3.fromRGB(238, 206, 248)
		pieza(Vector3.new(0.55, 2.0, 0.55), CFrame.Angles(0, 0, 0.15), Enum.Material.Glass, lila)
		pieza(Vector3.new(0.45, 1.4, 0.45), CFrame.new(0.55, -0.3, 0.1) * CFrame.Angles(0.1, 0, -0.45), Enum.Material.Neon, Color3.fromRGB(250, 230, 255))
		pieza(Vector3.new(0.4, 1.2, 0.4), CFrame.new(-0.5, -0.35, -0.1) * CFrame.Angles(-0.1, 0, 0.5), Enum.Material.Glass, lila)
		pieza(Vector3.new(1.6, 0.4, 1.2), CFrame.new(0, -1.0, 0), Enum.Material.Rock, Color3.fromRGB(120, 120, 124))
	end
	-- Pivote recto en el origen (si no, el Model puede heredar el giro de una pieza y el objeto sale tumbado)
	modelo.WorldPivot = CFrame.identity
	return modelo
end

-- Pieza de armadura GENERICA (acero pulido con ribetes de laton) para las tarjetas de refuerzo de la Herreria:
-- representa la ranura (Casco, Coraza o Pernera) sin depender de que pieza lleve puesta el jugador.
-- El frente mira a +Z (hacia la camara de encuadrarVista).
function MedievalUI.modeloArmaduraGenerica(tipo: string): Model
	local modelo = Instance.new("Model")
	modelo.Name = "Armadura" .. tipo
	local acero = Color3.fromRGB(176, 184, 196)
	local aceroOscuro = Color3.fromRGB(110, 118, 132)
	local laton = Color3.fromRGB(218, 170, 70)
	local cuero = Color3.fromRGB(104, 64, 38)
	local ranura = Color3.fromRGB(26, 24, 30)
	local function pieza(tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, forma: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = tam
		p.CFrame = cf
		p.Material = mat
		p.Color = color
		p.Reflectance = if mat == Enum.Material.Metal then 0.08 else 0
		if forma then
			p.Shape = forma
		end
		p.Parent = modelo
		return p
	end
	-- Cilindro vertical (el eje de un Cylinder es X)
	local function columna(alto: number, diametro: number, pos: Vector3, mat: Enum.Material, color: Color3): Part
		return pieza(Vector3.new(alto, diametro, diametro), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), mat, color, Enum.PartType.Cylinder)
	end

	if tipo == "Casco" then
		-- Yelmo cerrado: cupula, cuerpo cilindrico, visera con rendija, nasal, aro de laton y penacho rojo
		pieza(Vector3.new(1.62, 1.62, 1.62), CFrame.new(0, 0.32, 0), Enum.Material.Metal, acero, Enum.PartType.Ball)
		columna(1.15, 1.62, Vector3.new(0, -0.3, 0), Enum.Material.Metal, acero)
		columna(0.16, 1.7, Vector3.new(0, -0.86, 0), Enum.Material.Metal, laton)
		columna(0.12, 1.66, Vector3.new(0, 0.32, 0), Enum.Material.Metal, laton)
		pieza(Vector3.new(1.3, 0.14, 0.2), CFrame.new(0, -0.05, 0.76), Enum.Material.SmoothPlastic, ranura)
		pieza(Vector3.new(0.18, 1.0, 0.16), CFrame.new(0, -0.25, 0.84), Enum.Material.Metal, aceroOscuro)
		for _, x in ipairs({ -0.38, -0.22, 0.22, 0.38 }) do
			pieza(Vector3.new(0.07, 0.24, 0.1), CFrame.new(x, -0.45, 0.79), Enum.Material.SmoothPlastic, ranura)
		end
		pieza(Vector3.new(0.2, 0.55, 1.5), CFrame.new(0, 1.25, -0.05), Enum.Material.Fabric, Color3.fromRGB(184, 36, 42))
		pieza(Vector3.new(0.26, 0.22, 0.4), CFrame.new(0, 1.08, 0.2), Enum.Material.Metal, laton)
	elseif tipo == "Coraza" then
		-- Peto con arista central, placa frontal, hombreras redondas, gola, cinturon con hebilla y faldar
		pieza(Vector3.new(1.9, 2.0, 1.0), CFrame.new(0, 0, 0), Enum.Material.Metal, acero)
		pieza(Vector3.new(1.55, 1.55, 0.18), CFrame.new(0, 0.12, 0.54), Enum.Material.Metal, Color3.fromRGB(196, 204, 214))
		pieza(Vector3.new(0.14, 1.5, 0.12), CFrame.new(0, 0.12, 0.66), Enum.Material.Metal, laton)
		pieza(Vector3.new(1.0, 0.26, 1.05), CFrame.new(0, 1.02, 0), Enum.Material.Metal, aceroOscuro)
		for _, lado in ipairs({ -1, 1 }) do
			pieza(Vector3.new(1.0, 1.0, 1.0), CFrame.new(lado * 1.0, 0.78, 0), Enum.Material.Metal, acero, Enum.PartType.Ball)
			pieza(Vector3.new(0.5, 0.12, 1.08), CFrame.new(lado * 1.05, 0.5, 0) * CFrame.Angles(0, 0, math.rad(-lado * 20)), Enum.Material.Metal, laton)
		end
		pieza(Vector3.new(1.95, 0.26, 1.06), CFrame.new(0, -0.82, 0), Enum.Material.Leather, cuero)
		pieza(Vector3.new(0.34, 0.3, 0.1), CFrame.new(0, -0.82, 0.56), Enum.Material.Metal, laton)
		for i, x in ipairs({ -0.62, 0, 0.62 }) do
			pieza(Vector3.new(0.56, 0.5, 0.12), CFrame.new(x, -1.2, 0.46) * CFrame.Angles(math.rad(-8), 0, 0), Enum.Material.Metal, if i == 2 then acero else aceroOscuro)
		end
	else
		-- Perneras: cinturon, quijotes, rodilleras con aleta, grebas y escarpes
		pieza(Vector3.new(1.7, 0.3, 0.9), CFrame.new(0, 1.15, 0), Enum.Material.Leather, cuero)
		pieza(Vector3.new(0.3, 0.26, 0.1), CFrame.new(0, 1.15, 0.47), Enum.Material.Metal, laton)
		for _, lado in ipairs({ -1, 1 }) do
			local x = lado * 0.43
			columna(0.95, 0.74, Vector3.new(x, 0.55, 0), Enum.Material.Metal, acero)
			pieza(Vector3.new(0.56, 0.56, 0.56), CFrame.new(x, 0.0, 0.08), Enum.Material.Metal, laton, Enum.PartType.Ball)
			pieza(Vector3.new(0.62, 0.12, 0.2), CFrame.new(x, 0.0, 0.3), Enum.Material.Metal, aceroOscuro)
			columna(0.95, 0.66, Vector3.new(x, -0.55, 0), Enum.Material.Metal, acero)
			pieza(Vector3.new(0.12, 0.8, 0.1), CFrame.new(x, -0.55, 0.33), Enum.Material.Metal, aceroOscuro)
			pieza(Vector3.new(0.7, 0.3, 1.0), CFrame.new(x, -1.12, 0.16), Enum.Material.Metal, aceroOscuro)
			pieza(Vector3.new(0.6, 0.12, 0.5), CFrame.new(x, -0.96, 0.4), Enum.Material.Metal, laton)
		end
	end
	-- Pivote recto en el origen: si no, el Model puede heredar el giro de una pieza (el casco salia tumbado)
	modelo.WorldPivot = CFrame.identity
	return modelo
end

-- ¿Es un invocador de mascota? (por su definicion o por el atributo TipoObjeto de la Tool)
function MedievalUI.esInvocadorMascota(id: string?, tool: Tool?): boolean
	if Mascotas.es(id) then
		return true
	end
	return tool ~= nil and tool:GetAttribute("TipoObjeto") == Mascotas.TIPO
end

-- Icono 3D de un invocador de mascota (recto y centrado), aunque el jugador no tenga la Tool.
function MedievalUI.modeloInvocadorMascota(id: string): Model
	return Mascotas.construirIcono(id)
end

-- Nombre legible de un objeto: tabla propia, luego el ToolTip de la Tool y por ultimo su Name.
function MedievalUI.nombreObjeto(id: string, tool: Tool?): string
	local fijo = NOMBRES_OBJETOS[id]
	if fijo then
		return fijo
	end
	local mascota = Mascotas.definicion(id)
	if mascota then
		return mascota.visible
	end
	if tool and tool.ToolTip ~= "" then
		return tool.ToolTip
	end
	return id
end

-- Orientacion con la que se presenta cada objeto en su ViewportFrame.
function MedievalUI.giroVista(nombre: string): CFrame
	if nombre == "Espada" then
		return CFrame.Angles(0, 0, math.rad(-45))
	elseif nombre == "VaritaBurbujas" then
		return CFrame.Angles(0, 0, math.rad(-32)) * CFrame.Angles(0, math.rad(78), 0)
	elseif nombre == "Pico" then
		return CFrame.Angles(math.rad(12), math.rad(30), math.rad(-42))
	elseif nombre == "Linterna" then
		-- Vista 3/4 derecha (sin inclinacion) para que el farol se vea recto en su ranura del inventario
		return CFrame.Angles(0, math.rad(28), 0)
	elseif nombre == "FlautaDePan" then
		return CFrame.Angles(math.rad(-8), math.rad(18), math.rad(-16))
	elseif nombre == "CascoCuarzo" or nombre == "CorazaCuarzo" or nombre == "PernerasCuarzo"
		or nombre == "CascoHierro" or nombre == "CorazaHierro" or nombre == "PernerasHierro" or nombre == "CascoVikingo" or nombre == "VestidoParca" then
		-- Armadura (cuarzo o hierro): su frente es -Z (como el personaje) y la camara mira desde +Z, asi que se
		-- gira media vuelta mas un poco (vista 3/4) y se inclina hacia la camara para ver tambien la parte de arriba.
		local giro = if nombre == "PernerasCuarzo" or nombre == "PernerasHierro" then 20 else 28
		return CFrame.Angles(math.rad(12), math.pi + math.rad(giro), 0)
	elseif nombre == "MazaConPinchos" then
		return CFrame.Angles(math.rad(-10), math.rad(25), math.rad(-38))
	elseif nombre == "BaculoAmatista" then
		-- Vara en diagonal con el cristal arriba a la derecha y un leve 3/4 para ver las garras del engarce
		return CFrame.Angles(math.rad(-8), math.rad(22), math.rad(-42))
	elseif nombre == "LibroDeLosMuertos" then
		-- Grimorio de pie con la tapa (cara -Z) hacia la camara en 3/4 y un poco desde arriba
		return CFrame.Angles(math.rad(10), math.pi + math.rad(24), 0)
	elseif nombre == "SetaMisteriosa" then
		return CFrame.Angles(math.rad(14), math.rad(20), math.rad(-8))
	elseif nombre == "HachaVikinga" then
		-- (2026-12-09) Hoja de perfil (su plano YZ hacia la camara), mango en diagonal y la cabeza arriba a la derecha
		return CFrame.Angles(0, 0, math.rad(-40)) * CFrame.Angles(0, math.rad(-75), 0)
	elseif nombre == "GuadanaEspectral" then
		return CFrame.Angles(0, 0, math.rad(-28)) * CFrame.Angles(0, math.rad(-80), 0)
	elseif nombre == "ArcoEsqueleto" then
		-- (2026-12-09) Arco de perfil (se ve la curva de las palas y la cuerda), algo inclinado
		return CFrame.Angles(0, 0, math.rad(-30)) * CFrame.Angles(0, math.rad(-80), 0)
	elseif Mascotas.es(nombre) then
		-- Invocador de mascota: el icono ya mira a +Z (la camara); recto, con un leve 3/4 y vista desde arriba
		return CFrame.Angles(math.rad(10), math.rad(-18), 0)
	end
	return CFrame.Angles(math.rad(-12), math.rad(35), 0)
end

-- Copia visual de una Tool (sin scripts, particulas, estelas ni luces) lista para un ViewportFrame.
function MedievalUI.modeloDeTool(tool: Tool): Model?
	local visual = tool:FindFirstChild("VisualEspada")
		or tool:FindFirstChild("VisualVarita")
		or tool:FindFirstChild("VisualPico")
		or tool:FindFirstChild("VisualLinterna")
		or tool:FindFirstChild("VisualFlautaPan")
		or tool:FindFirstChild("VisualArmadura")
		or tool:FindFirstChild("VisualMaza")
		or tool:FindFirstChild("VisualBaculo")
		or tool:FindFirstChild("VisualLibro")
		or tool:FindFirstChild("VisualSeta")
		or tool:FindFirstChild("VisualHacha")
		or tool:FindFirstChild("VisualArco")
		or tool:FindFirstChild("VisualGuadana")
		or tool:FindFirstChild(Mascotas.VISUAL)
		or tool:FindFirstChild("Handle")
	if not visual then
		-- Invocador de mascota sin modelo dentro de la Tool: se dibuja su icono
		if tool:GetAttribute("TipoObjeto") == Mascotas.TIPO then
			local icono = Mascotas.construirIcono(tool.Name)
			local envoltorio = Instance.new("Model")
			icono.Parent = envoltorio
			envoltorio.WorldPivot = icono.WorldPivot
			return envoltorio
		end
		return nil
	end
	local modelo = Instance.new("Model")
	local copia = visual:Clone()
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
			d:Destroy()
		end
	end
	copia.Parent = modelo
	-- (2026-12-04) El giro del icono tiene que salir SIEMPRE respecto a los ejes del propio objeto (los del
	-- Handle), si no giroVista lo presenta cada vez de una forma. Antes el modelo heredaba el WorldPivot del
	-- visual, que en un Model sin PrimaryPart es fijo en el mundo y no sigue a las piezas: tras equipar y
	-- guardar la Tool (mano, montura, funda...) la Varita, el Pico o la Maza salian girados al azar. Tampoco
	-- vale el Handle de la Tool: en la mochila del cliente su CFrame puede ir desfasado de las piezas.
	local handle = tool:FindFirstChild("Handle")
	local handlePieza: BasePart? = if handle and handle:IsA("BasePart") then handle else nil
	if copia:IsA("Model") and (copia.Name == "VisualArmadura" or copia.Name == Mascotas.VISUAL) then
		-- Armadura e invocador de mascota: el Model trae su pivote centrado y sin giro (piezas ancladas)
		modelo.WorldPivot = copia.WorldPivot
	elseif copia.Name == "VisualLinterna" then
		-- Linterna: la referencia es la empunadura del asa (soldada al Handle, mismos ejes: +Y = vertical).
		-- El cuerpo cuelga de un Motor6D que se balancea al andar o al galopar; si la Tool se guardo a mitad
		-- del vaiven, se devuelven a la vertical las piezas soldadas al ancla.
		local empunadura = copia:FindFirstChild("EmpunaduraAsa")
		local refLinterna: BasePart? = if empunadura and empunadura:IsA("BasePart") then empunadura else handlePieza
		if refLinterna then
			local giro = refLinterna.CFrame.Rotation
			local ancla = copia:FindFirstChild("AnclaCuerpo")
			if ancla and ancla:IsA("BasePart") then
				local delta = (CFrame.new(ancla.Position) * giro) * ancla.CFrame:Inverse()
				for _, pieza in ipairs(copia:GetDescendants()) do
					if pieza:IsA("BasePart") then
						local w = pieza:FindFirstChildOfClass("WeldConstraint")
						if pieza == ancla or (w and w.Part0 == ancla) then
							pieza.CFrame = delta * pieza.CFrame
						end
					end
				end
			end
			modelo.WorldPivot = CFrame.new(refLinterna.Position) * giro
		end
	elseif copia:IsA("Model") and copia.PrimaryPart then
		-- Espada, Maza, Pico, Varita, Flauta: ModelosEquipo deja el pivote del visual en el marco del Handle
		-- (PrimaryPart + PivotOffset), que viaja con las piezas
		modelo.WorldPivot = copia:GetPivot()
	elseif handlePieza then
		-- Respaldo (Tools construidas sin ese pivote)
		modelo.WorldPivot = handlePieza.CFrame
	end
	return modelo
end

-- Coloca `modelo` en `vista` con el giro indicado y encuadra la camara para que quepa entero.
function MedievalUI.encuadrarVista(vista: ViewportFrame, modelo: Model, giro: CFrame, margen: number?)
	vista:ClearAllChildren()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vista
	vista.CurrentCamera = cam
	modelo:PivotTo(giro)
	modelo.Parent = vista
	local cf, tam = modelo:GetBoundingBox()
	local radio = tam.Magnitude / 2
	local distancia = radio / math.tan(math.rad(cam.FieldOfView / 2)) * (margen or 1.1)
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, distancia), cf.Position)
end

-- Muestra una Tool en un ViewportFrame (o lo vacia si no tiene parte visual). Devuelve si pinto algo.
function MedievalUI.vistaTool(vista: ViewportFrame, tool: Tool?, margen: number?): boolean
	if not tool then
		vista:ClearAllChildren()
		return false
	end
	local modelo = MedievalUI.modeloDeTool(tool)
	if not modelo then
		vista:ClearAllChildren()
		return false
	end
	MedievalUI.encuadrarVista(vista, modelo, MedievalUI.giroVista(tool.Name), margen)
	return true
end

-- Vista 3D de cualquier objeto del inventario: material apilable (modelo propio) o Tool.
function MedievalUI.vistaObjeto(vista: ViewportFrame, nombre: string, tool: Tool?, margen: number?): boolean
	if MedievalUI.esMaterial(nombre) then
		MedievalUI.encuadrarVista(vista, MedievalUI.modeloMaterial(nombre), CFrame.Angles(math.rad(-15), math.rad(30), 0), margen)
		return true
	end
	-- Invocador de mascota: su icono, aunque la Tool aun no haya llegado al cliente
	if Mascotas.es(nombre) and not tool then
		MedievalUI.encuadrarVista(vista, Mascotas.construirIcono(nombre), MedievalUI.giroVista(nombre), margen)
		return true
	end
	return MedievalUI.vistaTool(vista, tool, margen)
end

-- Busca una Tool por nombre en el personaje y en la Backpack del jugador.
-- (Sin literal { Character, Backpack }: con el personaje a nil ipairs se pararia antes de la mochila.)
function MedievalUI.buscarTool(jugador: Player, nombre: string): Tool?
	local character = jugador.Character
	local t = character and character:FindFirstChild(nombre)
	if t and t:IsA("Tool") then
		return t
	end
	local mochila = jugador:FindFirstChildOfClass("Backpack")
	local m = mochila and mochila:FindFirstChild(nombre)
	if m and m:IsA("Tool") then
		return m
	end
	return nil
end

return MedievalUI