--!strict
-- PantallaCarga (ReplicatedFirst): pantalla de carga medieval con titulo
-- en dos lineas ("THE KINGDOM'S" / "STRONGEST"), "LOADING..." animado letra
-- por letra, reflejo metalico dorado, barra ornamentada y chispas de antorcha.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Pega aqui el AssetId de tu imagen subida a Roblox:
local IMAGEN_FONDO_ID = "rbxassetid://113495058300715"

local TIEMPO_MINIMO_CARGA = 5.5
local TIEMPO_MAXIMO_ESPERA_DATOS = 8.0

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--------------------------------------------------------------------------------
-- Paleta y tipografia medieval
--------------------------------------------------------------------------------

local PALETA = {
	NocheFondo = Color3.fromRGB(12, 17, 28),
	HierroOscuro = Color3.fromRGB(24, 19, 16),
	OroBrillo = Color3.fromRGB(255, 250, 220),
	OroClaro = Color3.fromRGB(255, 228, 138),
	OroMedio = Color3.fromRGB(224, 172, 64),
	Bronce = Color3.fromRGB(138, 90, 26),
	TextoMarfil = Color3.fromRGB(245, 236, 216),
	ChispaNaranja = Color3.fromRGB(255, 145, 48),
	ChispaDorada = Color3.fromRGB(255, 216, 110),
}

local FUENTE_MEDIEVAL = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local FUENTE_CUERPO = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)

local COLOR_ORO_BRILLO = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, PALETA.Bronce),
	ColorSequenceKeypoint.new(0.28, PALETA.OroMedio),
	ColorSequenceKeypoint.new(0.50, PALETA.OroBrillo),
	ColorSequenceKeypoint.new(0.72, PALETA.OroClaro),
	ColorSequenceKeypoint.new(1.00, PALETA.Bronce),
})

--------------------------------------------------------------------------------
-- Construccion de la interfaz
--------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "PantallaCargaMedieval"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 100
gui.Parent = playerGui

local base = Instance.new("Frame")
base.Name = "Base"
base.Size = UDim2.fromScale(1, 1)
base.BackgroundColor3 = PALETA.NocheFondo
base.BorderSizePixel = 0
base.Parent = gui

local fondoRelleno = Instance.new("ImageLabel")
fondoRelleno.Name = "FondoRelleno"
fondoRelleno.Size = UDim2.fromScale(1, 1)
fondoRelleno.BackgroundTransparency = 1
fondoRelleno.Image = IMAGEN_FONDO_ID
fondoRelleno.ImageColor3 = Color3.fromRGB(115, 125, 145)
fondoRelleno.ScaleType = Enum.ScaleType.Crop
fondoRelleno.ZIndex = 1
fondoRelleno.Parent = base

local lienzoArte = Instance.new("Frame")
lienzoArte.Name = "LienzoArte"
lienzoArte.AnchorPoint = Vector2.new(0.5, 0.5)
lienzoArte.Position = UDim2.fromScale(0.5, 0.5)
lienzoArte.Size = UDim2.fromScale(1, 1)
lienzoArte.BackgroundTransparency = 1
lienzoArte.ZIndex = 2
lienzoArte.Parent = base

local aspectoArte = Instance.new("UIAspectRatioConstraint")
aspectoArte.AspectRatio = 1.79
aspectoArte.AspectType = Enum.AspectType.FitWithinMaxSize
aspectoArte.Parent = lienzoArte

local imagenPrincipal = Instance.new("ImageLabel")
imagenPrincipal.Name = "EmblemaReino"
imagenPrincipal.Size = UDim2.fromScale(1, 1)
imagenPrincipal.BackgroundTransparency = 1
imagenPrincipal.Image = IMAGEN_FONDO_ID
imagenPrincipal.ScaleType = Enum.ScaleType.Stretch
imagenPrincipal.ZIndex = 2
imagenPrincipal.Parent = lienzoArte

-- Viñeta superior sutil para resaltar el titulo del juego
local vinetaSuperior = Instance.new("Frame")
vinetaSuperior.Name = "VinetaSuperior"
vinetaSuperior.AnchorPoint = Vector2.new(0.5, 0)
vinetaSuperior.Position = UDim2.fromScale(0.5, 0)
vinetaSuperior.Size = UDim2.fromScale(1, 0.32)
vinetaSuperior.BackgroundColor3 = Color3.new(0, 0, 0)
vinetaSuperior.BorderSizePixel = 0
vinetaSuperior.ZIndex = 3
vinetaSuperior.Parent = base

local gradVinetaSup = Instance.new("UIGradient")
gradVinetaSup.Rotation = 90
gradVinetaSup.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.22),
	NumberSequenceKeypoint.new(0.55, 0.72),
	NumberSequenceKeypoint.new(1, 1),
})
gradVinetaSup.Parent = vinetaSuperior

-- Viñeta inferior sutil para resaltar la barra de progreso
local vinetaInferior = Instance.new("Frame")
vinetaInferior.Name = "VinetaInferior"
vinetaInferior.AnchorPoint = Vector2.new(0.5, 1)
vinetaInferior.Position = UDim2.fromScale(0.5, 1)
vinetaInferior.Size = UDim2.fromScale(1, 0.28)
vinetaInferior.BackgroundColor3 = Color3.new(0, 0, 0)
vinetaInferior.BorderSizePixel = 0
vinetaInferior.ZIndex = 3
vinetaInferior.Parent = base

local gradVinetaInf = Instance.new("UIGradient")
gradVinetaInf.Rotation = -90
gradVinetaInf.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.25),
	NumberSequenceKeypoint.new(0.55, 0.72),
	NumberSequenceKeypoint.new(1, 1),
})
gradVinetaInf.Parent = vinetaInferior

--------------------------------------------------------------------------------
-- Titulo en dos lineas: "THE KINGDOM'S" arriba y "STRONGEST" mas grande debajo
--------------------------------------------------------------------------------

local POS_Y_TITULO = 0.145

local contenedorTitulo = Instance.new("Frame")
contenedorTitulo.Name = "TituloJuego"
contenedorTitulo.AnchorPoint = Vector2.new(0.5, 0.5)
contenedorTitulo.Position = UDim2.fromScale(0.5, POS_Y_TITULO)
contenedorTitulo.Size = UDim2.fromScale(0.76, 0.21)
contenedorTitulo.BackgroundTransparency = 1
contenedorTitulo.ZIndex = 6
contenedorTitulo.Parent = base

local escalaTitulo = Instance.new("UIScale")
escalaTitulo.Scale = 0.86
escalaTitulo.Parent = contenedorTitulo

-- Linea 1: THE KINGDOM'S
local lblTituloSup = Instance.new("TextLabel")
lblTituloSup.Name = "TituloSuperior"
lblTituloSup.AnchorPoint = Vector2.new(0.5, 0.5)
lblTituloSup.Position = UDim2.fromScale(0.5, 0.20)
lblTituloSup.Size = UDim2.fromScale(0.72, 0.26)
lblTituloSup.BackgroundTransparency = 1
lblTituloSup.Text = "THE KINGDOM'S"
lblTituloSup.TextColor3 = Color3.new(1, 1, 1)
lblTituloSup.TextTransparency = 1
lblTituloSup.FontFace = FUENTE_MEDIEVAL
lblTituloSup.TextScaled = true
lblTituloSup.ZIndex = 7
lblTituloSup.Parent = contenedorTitulo

local tamMaxSup = Instance.new("UITextSizeConstraint")
tamMaxSup.MaxTextSize = 32
tamMaxSup.MinTextSize = 14
tamMaxSup.Parent = lblTituloSup

local gradTituloSup = Instance.new("UIGradient")
gradTituloSup.Rotation = 25
gradTituloSup.Color = COLOR_ORO_BRILLO
gradTituloSup.Offset = Vector2.new(-1, 0)
gradTituloSup.Parent = lblTituloSup

local bordeTituloSup = Instance.new("UIStroke")
bordeTituloSup.Color = PALETA.HierroOscuro
bordeTituloSup.Thickness = 2.4
bordeTituloSup.Transparency = 1
bordeTituloSup.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
bordeTituloSup.Parent = lblTituloSup

-- Linea 2: STRONGEST (mas grande e imponente)
local lblTituloInf = Instance.new("TextLabel")
lblTituloInf.Name = "TituloPrincipal"
lblTituloInf.AnchorPoint = Vector2.new(0.5, 0.5)
lblTituloInf.Position = UDim2.fromScale(0.5, 0.56)
lblTituloInf.Size = UDim2.fromScale(1, 0.52)
lblTituloInf.BackgroundTransparency = 1
lblTituloInf.Text = "STRONGEST"
lblTituloInf.TextColor3 = Color3.new(1, 1, 1)
lblTituloInf.TextTransparency = 1
lblTituloInf.FontFace = FUENTE_MEDIEVAL
lblTituloInf.TextScaled = true
lblTituloInf.ZIndex = 7
lblTituloInf.Parent = contenedorTitulo

local tamMaxInf = Instance.new("UITextSizeConstraint")
tamMaxInf.MaxTextSize = 74
tamMaxInf.MinTextSize = 24
tamMaxInf.Parent = lblTituloInf

local gradTituloInf = Instance.new("UIGradient")
gradTituloInf.Rotation = 25
gradTituloInf.Color = COLOR_ORO_BRILLO
gradTituloInf.Offset = Vector2.new(-1, 0)
gradTituloInf.Parent = lblTituloInf

local bordeTituloInf = Instance.new("UIStroke")
bordeTituloInf.Color = PALETA.HierroOscuro
bordeTituloInf.Thickness = 3.8
bordeTituloInf.Transparency = 1
bordeTituloInf.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
bordeTituloInf.Parent = lblTituloInf

-- Adorno inferior del titulo (dos lineas doradas + rombo central)
local adornoTitulo = Instance.new("Frame")
adornoTitulo.Name = "AdornoTitulo"
adornoTitulo.AnchorPoint = Vector2.new(0.5, 0.5)
adornoTitulo.Position = UDim2.fromScale(0.5, 0.90)
adornoTitulo.Size = UDim2.fromScale(0.48, 0.12)
adornoTitulo.BackgroundTransparency = 1
adornoTitulo.ZIndex = 7
adornoTitulo.Parent = contenedorTitulo

local lineaIzq = Instance.new("Frame")
lineaIzq.Name = "LineaIzq"
lineaIzq.AnchorPoint = Vector2.new(1, 0.5)
lineaIzq.Position = UDim2.fromScale(0.47, 0.5)
lineaIzq.Size = UDim2.new(0.47, 0, 0, 2)
lineaIzq.BackgroundColor3 = PALETA.OroClaro
lineaIzq.BackgroundTransparency = 1
lineaIzq.BorderSizePixel = 0
lineaIzq.ZIndex = 7
lineaIzq.Parent = adornoTitulo

local gradLineaIzq = Instance.new("UIGradient")
gradLineaIzq.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.35, 0.15),
	NumberSequenceKeypoint.new(1, 0),
})
gradLineaIzq.Parent = lineaIzq

local lineaDer = Instance.new("Frame")
lineaDer.Name = "LineaDer"
lineaDer.AnchorPoint = Vector2.new(0, 0.5)
lineaDer.Position = UDim2.fromScale(0.53, 0.5)
lineaDer.Size = UDim2.new(0.47, 0, 0, 2)
lineaDer.BackgroundColor3 = PALETA.OroClaro
lineaDer.BackgroundTransparency = 1
lineaDer.BorderSizePixel = 0
lineaDer.ZIndex = 7
lineaDer.Parent = adornoTitulo

local gradLineaDer = Instance.new("UIGradient")
gradLineaDer.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.65, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})
gradLineaDer.Parent = lineaDer

local gemaTitulo = Instance.new("Frame")
gemaTitulo.Name = "GemaCentral"
gemaTitulo.AnchorPoint = Vector2.new(0.5, 0.5)
gemaTitulo.Position = UDim2.fromScale(0.5, 0.5)
gemaTitulo.Size = UDim2.fromOffset(10, 10)
gemaTitulo.Rotation = 45
gemaTitulo.BackgroundColor3 = PALETA.OroBrillo
gemaTitulo.BackgroundTransparency = 1
gemaTitulo.BorderSizePixel = 0
gemaTitulo.ZIndex = 8
gemaTitulo.Parent = adornoTitulo

local bordeGema = Instance.new("UIStroke")
bordeGema.Color = PALETA.HierroOscuro
bordeGema.Thickness = 1.6
bordeGema.Transparency = 1
bordeGema.Parent = gemaTitulo

-- Animacion inicial del titulo
TweenService:Create(escalaTitulo, TweenInfo.new(0.9, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
TweenService:Create(lblTituloSup, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
TweenService:Create(bordeTituloSup, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0 }):Play()
TweenService:Create(lblTituloInf, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
TweenService:Create(bordeTituloInf, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0 }):Play()
TweenService:Create(lineaIzq, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
TweenService:Create(lineaDer, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
TweenService:Create(gemaTitulo, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
TweenService:Create(bordeGema, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0 }):Play()

--------------------------------------------------------------------------------
-- Texto "LOADING..." animado letra por letra
--------------------------------------------------------------------------------

local contenedorCinta = Instance.new("Frame")
contenedorCinta.Name = "CintaLoading"
contenedorCinta.AnchorPoint = Vector2.new(0.5, 0.5)
contenedorCinta.Position = UDim2.fromScale(0.5, 0.72) -- Ajusta Y si deseas subirlo o bajarlo
contenedorCinta.Size = UDim2.fromScale(0.28, 0.058)
contenedorCinta.BackgroundTransparency = 1
contenedorCinta.ZIndex = 5
contenedorCinta.Parent = lienzoArte

type LetraAnimada = {
	label: TextLabel,
	stroke: UIStroke,
	gradiente: UIGradient,
	xBase: number,
	indice: number,
	esPunto: boolean,
	indicePunto: number,
}

local CARACTERES = { "L", "O", "A", "D", "I", "N", "G", ".", ".", "." }
local POSICIONES_X = { 0.08, 0.19, 0.30, 0.41, 0.50, 0.59, 0.70, 0.80, 0.86, 0.92 }

local letras: { LetraAnimada } = {}

for i, char in ipairs(CARACTERES) do
	local esPunto = char == "."
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Letra_" .. i
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(POSICIONES_X[i], 0.5)
	lbl.Size = UDim2.fromScale(if esPunto then 0.08 else 0.14, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = char
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextTransparency = 1
	lbl.FontFace = FUENTE_MEDIEVAL
	lbl.TextScaled = true
	lbl.ZIndex = 6
	lbl.Parent = contenedorCinta

	local grad = Instance.new("UIGradient")
	grad.Rotation = 35
	grad.Color = COLOR_ORO_BRILLO
	grad.Offset = Vector2.new(-1, 0)
	grad.Parent = lbl

	local stroke = Instance.new("UIStroke")
	stroke.Color = PALETA.HierroOscuro
	stroke.Thickness = 2.4
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = lbl

	table.insert(letras, {
		label = lbl,
		stroke = stroke,
		gradiente = grad,
		xBase = POSICIONES_X[i],
		indice = i,
		esPunto = esPunto,
		indicePunto = if esPunto then i - 7 else 0,
	})
end

--------------------------------------------------------------------------------
-- Barra de progreso medieval ornamentada
--------------------------------------------------------------------------------

local marcoBarra = Instance.new("Frame")
marcoBarra.Name = "MarcoBarraMedieval"
marcoBarra.AnchorPoint = Vector2.new(0.5, 0.5)
marcoBarra.Position = UDim2.fromScale(0.5, 0.895)
marcoBarra.Size = UDim2.fromScale(0.36, 0.026)
marcoBarra.BackgroundColor3 = PALETA.HierroOscuro
marcoBarra.BackgroundTransparency = 0.12
marcoBarra.BorderSizePixel = 0
marcoBarra.ZIndex = 6
marcoBarra.Parent = base

local tamBarra = Instance.new("UISizeConstraint")
tamBarra.MinSize = Vector2.new(240, 14)
tamBarra.MaxSize = Vector2.new(540, 24)
tamBarra.Parent = marcoBarra

local esquinaBarra = Instance.new("UICorner")
esquinaBarra.CornerRadius = UDim.new(0.25, 0)
esquinaBarra.Parent = marcoBarra

local bordeExteriorBarra = Instance.new("UIStroke")
bordeExteriorBarra.Color = PALETA.OroMedio
bordeExteriorBarra.Thickness = 2
bordeExteriorBarra.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
bordeExteriorBarra.Parent = marcoBarra

local rellenoBarra = Instance.new("Frame")
rellenoBarra.Name = "Relleno"
rellenoBarra.AnchorPoint = Vector2.new(0, 0.5)
rellenoBarra.Position = UDim2.fromScale(0.012, 0.5)
rellenoBarra.Size = UDim2.fromScale(0.02, 0.68)
rellenoBarra.BackgroundColor3 = Color3.new(1, 1, 1)
rellenoBarra.BorderSizePixel = 0
rellenoBarra.ZIndex = 7
rellenoBarra.Parent = marcoBarra

local esquinaRelleno = Instance.new("UICorner")
esquinaRelleno.CornerRadius = UDim.new(0.25, 0)
esquinaRelleno.Parent = rellenoBarra

local gradRelleno = Instance.new("UIGradient")
gradRelleno.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, PALETA.Bronce),
	ColorSequenceKeypoint.new(0.5, PALETA.OroMedio),
	ColorSequenceKeypoint.new(1, PALETA.OroClaro),
})
gradRelleno.Parent = rellenoBarra

local remaches: { { frame: Frame, stroke: UIStroke } } = {}
for _, xPos in ipairs({ 0, 1 }) do
	local rombo = Instance.new("Frame")
	rombo.Name = "RemacheDorado"
	rombo.AnchorPoint = Vector2.new(0.5, 0.5)
	rombo.Position = UDim2.fromScale(xPos, 0.5)
	rombo.Size = UDim2.fromScale(0.032, 1.35)
	rombo.Rotation = 45
	rombo.BackgroundColor3 = PALETA.OroClaro
	rombo.BorderSizePixel = 0
	rombo.ZIndex = 8
	rombo.Parent = marcoBarra

	local aspRombo = Instance.new("UIAspectRatioConstraint")
	aspRombo.AspectRatio = 1
	aspRombo.Parent = rombo

	local bordeRombo = Instance.new("UIStroke")
	bordeRombo.Color = PALETA.HierroOscuro
	bordeRombo.Thickness = 1.6
	bordeRombo.Parent = rombo

	table.insert(remaches, { frame = rombo, stroke = bordeRombo })
end

local lblEstado = Instance.new("TextLabel")
lblEstado.Name = "EstadoCarga"
lblEstado.AnchorPoint = Vector2.new(0.5, 0)
lblEstado.Position = UDim2.fromScale(0.5, 0.922)
lblEstado.Size = UDim2.fromScale(0.45, 0.026)
lblEstado.BackgroundTransparency = 1
lblEstado.Text = "Forjando el reino...  0%"
lblEstado.TextColor3 = PALETA.TextoMarfil
lblEstado.FontFace = FUENTE_CUERPO
lblEstado.TextScaled = true
lblEstado.ZIndex = 6
lblEstado.Parent = base

local bordeEstado = Instance.new("UIStroke")
bordeEstado.Color = PALETA.HierroOscuro
bordeEstado.Thickness = 1.4
bordeEstado.Parent = lblEstado

local progresoActual = 0
local progresoObjetivo = 0.15
local textoFase = "Preparando armadura..."

local function cambiarFase(nuevoTexto: string, objetivo: number)
	progresoObjetivo = objetivo
	textoFase = nuevoTexto
	lblEstado.TextTransparency = 0.55
	TweenService:Create(
		lblEstado,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ TextTransparency = 0 }
	):Play()
end

--------------------------------------------------------------------------------
-- Chispas flotantes de antorcha
--------------------------------------------------------------------------------

local capaChispas = Instance.new("Frame")
capaChispas.Name = "CapaChispas"
capaChispas.Size = UDim2.fromScale(1, 1)
capaChispas.BackgroundTransparency = 1
capaChispas.ZIndex = 4
capaChispas.Parent = base

type Chispa = {
	frame: Frame,
	vx: number,
	vy: number,
	fase: number,
}

local chispas: { Chispa } = {}
local rng = Random.new()

for i = 1, 22 do
	local p = Instance.new("Frame")
	p.Name = "Chispa" .. i
	local tamPx = rng:NextInteger(3, 6)
	p.Size = UDim2.fromOffset(tamPx, tamPx)
	p.Position = UDim2.fromScale(rng:NextNumber(0.05, 0.95), rng:NextNumber(0.1, 1.0))
	p.BackgroundColor3 = if i % 2 == 0 then PALETA.ChispaNaranja else PALETA.ChispaDorada
	p.BackgroundTransparency = rng:NextNumber(0.2, 0.6)
	p.BorderSizePixel = 0
	p.ZIndex = 4
	p.Parent = capaChispas

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = p

	table.insert(chispas, {
		frame = p,
		vx = rng:NextNumber(-0.015, 0.015),
		vy = rng:NextNumber(0.05, 0.13),
		fase = rng:NextNumber(0, math.pi * 2),
	})
end

--------------------------------------------------------------------------------
-- Bucle de animacion y progreso real de carga
--------------------------------------------------------------------------------

local terminado = false
local inicio = os.clock()

local conexionRender = RunService.RenderStepped:Connect(function(dt: number)
	if terminado then
		return
	end
	local t = os.clock() - inicio

	-- Flotacion sutil + reflejo dorado escalonado en las dos lineas del titulo
	contenedorTitulo.Position = UDim2.fromScale(0.5, POS_Y_TITULO + math.sin(t * 1.8) * 0.006)

	local cicloSup = (t % 3.2) / 1.35
	local offsetSup = if cicloSup <= 1 then (-1 + cicloSup * 2) else 1
	gradTituloSup.Offset = Vector2.new(offsetSup, 0)

	local cicloInf = ((t - 0.18) % 3.2) / 1.35
	local offsetInf = if cicloInf >= 0 and cicloInf <= 1 then (-1 + cicloInf * 2) else 1
	gradTituloInf.Offset = Vector2.new(offsetInf, 0)

	-- Barrido de brillo dorado en "LOADING..." cada 2.4 segundos
	local cicloBrillo = (t % 2.4) / 1.15
	local posBrillo = if cicloBrillo <= 1 then (-0.4 + cicloBrillo * 1.8) else 2.0
	local puntosActivos = math.floor(t * 2.5) % 4

	for _, letra in ipairs(letras) do
		local retardo = 0.25 + (letra.indice - 1) * 0.07
		local entrada = math.clamp((t - retardo) / 0.35, 0, 1)
		local entradaSuave = 1 - (1 - entrada) * (1 - entrada)
		local desplazamientoEntrada = (1 - entradaSuave) * -0.45

		local onda = math.sin(t * 4.4 - letra.indice * 0.48)
		local amplitud = if letra.esPunto then 0.14 else 0.11
		local yFinal = 0.5 + desplazamientoEntrada + onda * amplitud * entradaSuave

		letra.label.Position = UDim2.fromScale(letra.xBase, yFinal)
		letra.label.Rotation = if letra.esPunto then 0 else math.cos(t * 4.4 - letra.indice * 0.48) * 3.2 * entradaSuave

		local transp = 1 - entradaSuave
		if letra.esPunto and entrada >= 1 then
			transp = if letra.indicePunto <= puntosActivos then 0 else 0.82
		end
		letra.label.TextTransparency = transp
		letra.stroke.Transparency = transp

		local offsetGrad = math.clamp((posBrillo - letra.xBase) * 1.4, -1, 1)
		letra.gradiente.Offset = Vector2.new(offsetGrad, 0)
	end

	-- Barra de progreso suavizada
	progresoActual += (progresoObjetivo - progresoActual) * math.min(1, dt * 6)
	local anchoRelleno = math.clamp(progresoActual * 0.976, 0.02, 0.976)
	rellenoBarra.Size = UDim2.fromScale(anchoRelleno, 0.68)
	lblEstado.Text = string.format("%s  %d%%", textoFase, math.floor(progresoActual * 100 + 0.5))

	-- Movimiento ascendente de chispas
	for _, ch in ipairs(chispas) do
		local pos = ch.frame.Position
		local nx = pos.X.Scale + (ch.vx + math.sin(t * 2 + ch.fase) * 0.012) * dt
		local ny = pos.Y.Scale - ch.vy * dt
		if ny < -0.03 then
			ny = 1.03
			nx = rng:NextNumber(0.05, 0.95)
		end
		ch.frame.Position = UDim2.fromScale(nx, ny)
	end
end)

task.spawn(function()
	if IMAGEN_FONDO_ID ~= "" and IMAGEN_FONDO_ID ~= "rbxassetid://0" then
		pcall(function()
			ContentProvider:PreloadAsync({ imagenPrincipal })
		end)
	end
	cambiarFase("Cargando tierras del reino...", 0.45)

	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	cambiarFase("Invocando al guerrero...", 0.78)

	local limiteDatos = os.clock() + TIEMPO_MAXIMO_ESPERA_DATOS
	while player:GetAttribute("DatosCargados") ~= true and os.clock() < limiteDatos do
		task.wait(0.1)
	end
	cambiarFase("¡Listo para la batalla!", 1.0)

	local restante = TIEMPO_MINIMO_CARGA - (os.clock() - inicio)
	if restante > 0 then
		task.wait(restante)
	end
	task.wait(0.35)

	-- Desvanecimiento final completo
	terminado = true
	conexionRender:Disconnect()

	local infoFade = TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(base, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(fondoRelleno, infoFade, { ImageTransparency = 1 }):Play()
	TweenService:Create(imagenPrincipal, infoFade, { ImageTransparency = 1 }):Play()
	TweenService:Create(vinetaSuperior, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(vinetaInferior, infoFade, { BackgroundTransparency = 1 }):Play()

	TweenService:Create(lblTituloSup, infoFade, { TextTransparency = 1 }):Play()
	TweenService:Create(bordeTituloSup, infoFade, { Transparency = 1 }):Play()
	TweenService:Create(lblTituloInf, infoFade, { TextTransparency = 1 }):Play()
	TweenService:Create(bordeTituloInf, infoFade, { Transparency = 1 }):Play()
	TweenService:Create(lineaIzq, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(lineaDer, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(gemaTitulo, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(bordeGema, infoFade, { Transparency = 1 }):Play()

	TweenService:Create(marcoBarra, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(bordeExteriorBarra, infoFade, { Transparency = 1 }):Play()
	TweenService:Create(rellenoBarra, infoFade, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(lblEstado, infoFade, { TextTransparency = 1 }):Play()
	TweenService:Create(bordeEstado, infoFade, { Transparency = 1 }):Play()

	for _, letra in ipairs(letras) do
		TweenService:Create(letra.label, infoFade, { TextTransparency = 1 }):Play()
		TweenService:Create(letra.stroke, infoFade, { Transparency = 1 }):Play()
	end
	for _, r in ipairs(remaches) do
		TweenService:Create(r.frame, infoFade, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(r.stroke, infoFade, { Transparency = 1 }):Play()
	end
	for _, ch in ipairs(chispas) do
		TweenService:Create(ch.frame, infoFade, { BackgroundTransparency = 1 }):Play()
	end

	task.wait(0.8)
	gui:Destroy()
end)