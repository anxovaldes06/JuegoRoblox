--!strict
-- MenuJuego (StarterGui.MenuJuego.MenuJuego)
-- Menú Principal con tecla [Tab] o botón táctil en HUD, BlurEffect y 3 pestañas:
--   1. Opciones (Volumen Música/Efectos táctil+ratón, Calidad/Sombras, Ocultar HUD, Volver a la Plaza)
--   2. Tienda (Contenedor "Próximamente")
--   3. Pases (Contenedor "Próximamente")

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent :: ScreenGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local VolverAPlaza = Remotes:WaitForChild("VolverAPlaza") :: RemoteEvent

MedievalUI.prepararScreenGui(gui, 30)
ControladorInputs.iniciar()

-- ============================================================================
-- EFECTO BLUR EN CÁMARA
-- ============================================================================
local blur = Lighting:FindFirstChild("MenuBlurEffect") :: BlurEffect?
if not blur then
	blur = Instance.new("BlurEffect")
	blur.Name = "MenuBlurEffect"
	blur.Size = 0
	blur.Enabled = true
	blur.Parent = Lighting
end

-- ============================================================================
-- GRUPOS DE SONIDO (MÚSICA Y EFECTOS)
-- ============================================================================
local function asegurarSoundGroup(nombre: string): SoundGroup
	local sg = SoundService:FindFirstChild(nombre)
	if sg and sg:IsA("SoundGroup") then
		return sg
	end
	local nuevo = Instance.new("SoundGroup")
	nuevo.Name = nombre
	nuevo.Volume = 0.8
	nuevo.Parent = SoundService
	return nuevo
end

local grupoMusica = asegurarSoundGroup("Musica")
local grupoEfectos = asegurarSoundGroup("Efectos")

-- ============================================================================
-- INTERFAZ PRINCIPAL (100% SCALE)
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "FondoMenu"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = MedievalUI.Paleta.Sombra
fondo.BackgroundTransparency = 0.45
fondo.Visible = false
fondo.ZIndex = 40
fondo.Parent = gui

local ventana = MedievalUI.panelMadera(
	fondo,
	"VentanaMenuPrincipal",
	UDim2.fromScale(0.5, 0.5),
	UDim2.fromScale(0.62, 0.72),
	Vector2.new(0.5, 0.5)
)
ventana.ZIndex = 41
MedievalUI.limitarTamano(ventana, Vector2.new(340, 320), Vector2.new(780, 600))

-- Cabecera con título y botón visible de cierre (X)
local cabecera = Instance.new("Frame")
cabecera.Size = UDim2.fromScale(1, 0.12)
cabecera.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
cabecera.BorderSizePixel = 0
cabecera.ZIndex = 42
cabecera.Parent = ventana
MedievalUI.redondear(cabecera, 0.12)

local lblTitulo = MedievalUI.etiqueta(
	cabecera,
	"TituloMenu",
	"MENÚ DEL REINO",
	UDim2.fromScale(0.04, 0.15),
	UDim2.fromScale(0.75, 0.7),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo,
	Enum.TextXAlignment.Left
)
lblTitulo.ZIndex = 43

local btnCerrar = MedievalUI.botonMedieval(
	cabecera,
	"BtnCerrarX",
	"X",
	UDim2.fromScale(0.97, 0.5),
	UDim2.fromScale(0.085, 0.75),
	MedievalUI.Paleta.RojoCerrar
)
btnCerrar.AnchorPoint = Vector2.new(1, 0.5)
btnCerrar.ZIndex = 43
MedievalUI.aspecto(btnCerrar, 1)
btnCerrar.Activated:Connect(function()
	ControladorInputs.cerrarTodasLasVentanas()
end)

-- Barra de Pestañas (Opciones, Tienda, Pases)
local barraPestanas = Instance.new("Frame")
barraPestanas.Position = UDim2.fromScale(0.04, 0.145)
barraPestanas.Size = UDim2.fromScale(0.92, 0.1)
barraPestanas.BackgroundTransparency = 1
barraPestanas.ZIndex = 42
barraPestanas.Parent = ventana

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.Padding = UDim.new(0.025, 0)
tabLayout.Parent = barraPestanas

local contenedorContenido = Instance.new("Frame")
contenedorContenido.Position = UDim2.fromScale(0.04, 0.27)
contenedorContenido.Size = UDim2.fromScale(0.92, 0.68)
contenedorContenido.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
contenedorContenido.BackgroundTransparency = 0.35
contenedorContenido.BorderSizePixel = 0
contenedorContenido.ZIndex = 42
contenedorContenido.Parent = ventana
MedievalUI.redondear(contenedorContenido, 0.04)

local paginas: { [string]: Frame } = {}
local botonesTab: { [string]: TextButton } = {}

local function seleccionarPestana(nombre: string)
	for id, pagina in pairs(paginas) do
		pagina.Visible = (id == nombre)
	end
	for id, btn in pairs(botonesTab) do
		local activa = (id == nombre)
		btn.BackgroundColor3 = if activa then MedievalUI.Paleta.MaderaClara else MedievalUI.Paleta.MaderaOscura
		local stroke = btn:FindFirstChildOfClass("UIStroke") or MedievalUI.borde(btn)
		stroke.Color = if activa then MedievalUI.Paleta.OroBrillante else MedievalUI.Paleta.OroApagado
		stroke.Thickness = if activa then 2.4 else 1.5
	end
end

local function crearPestana(orden: number, id: string, etiquetaTexto: string): Frame
	local btn = MedievalUI.botonMedieval(barraPestanas, "Tab_" .. id, etiquetaTexto, UDim2.new(), UDim2.fromScale(0.31, 1))
	btn.LayoutOrder = orden
	btn.ZIndex = 43
	botonesTab[id] = btn

	local pagina = Instance.new("Frame")
	pagina.Name = "Pagina_" .. id
	pagina.Size = UDim2.fromScale(1, 1)
	pagina.BackgroundTransparency = 1
	pagina.Visible = false
	pagina.ZIndex = 43
	pagina.Parent = contenedorContenido
	paginas[id] = pagina

	btn.Activated:Connect(function()
		seleccionarPestana(id)
	end)
	return pagina
end

-- ============================================================================
-- PESTAÑA 1: OPCIONES
-- ============================================================================
local pagOpciones = crearPestana(1, "Opciones", "Opciones")

local optLayout = Instance.new("UIListLayout")
optLayout.Padding = UDim.new(0.035, 0)
optLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
optLayout.VerticalAlignment = Enum.VerticalAlignment.Center
optLayout.SortOrder = Enum.SortOrder.LayoutOrder
optLayout.Parent = pagOpciones

-- Helper para crear Sliders táctiles y de ratón 100% Scale
local function crearSliderVolumen(orden: number, tituloSlider: string, soundGroup: SoundGroup)
	local fila = Instance.new("Frame")
	fila.LayoutOrder = orden
	fila.Size = UDim2.fromScale(0.92, 0.17)
	fila.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
	fila.BorderSizePixel = 0
	fila.ZIndex = 44
	fila.Parent = pagOpciones
	MedievalUI.redondear(fila, 0.18)

	local lbl = MedievalUI.etiqueta(
		fila,
		"Lbl",
		tituloSlider .. ": 80%",
		UDim2.fromScale(0.04, 0.1),
		UDim2.fromScale(0.38, 0.8),
		MedievalUI.Paleta.TextoClaro,
		MedievalUI.Fuentes.Cuerpo,
		Enum.TextXAlignment.Left
	)
	lbl.ZIndex = 45

	local pista = Instance.new("TextButton")
	pista.Name = "PistaSlider"
	pista.Position = UDim2.fromScale(0.44, 0.32)
	pista.Size = UDim2.fromScale(0.52, 0.36)
	pista.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
	pista.Text = ""
	pista.AutoButtonColor = false
	pista.ZIndex = 45
	pista.Parent = fila
	MedievalUI.redondear(pista, 0.5)

	local relleno = Instance.new("Frame")
	relleno.Size = UDim2.fromScale(soundGroup.Volume, 1)
	relleno.BackgroundColor3 = MedievalUI.Paleta.Oro
	relleno.BorderSizePixel = 0
	relleno.ZIndex = 46
	relleno.Parent = pista
	MedievalUI.redondear(relleno, 0.5)

	local arrastrando = false
	local function actualizarDesdeX(posX: number)
		local rel = math.clamp((posX - pista.AbsolutePosition.X) / math.max(1, pista.AbsoluteSize.X), 0, 1)
		soundGroup.Volume = rel
		relleno.Size = UDim2.fromScale(rel, 1)
		lbl.Text = string.format("%s: %d%%", tituloSlider, math.floor(rel * 100 + 0.5))
	end

	pista.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			arrastrando = true
			actualizarDesdeX(input.Position.X)
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if arrastrando and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			actualizarDesdeX(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			arrastrando = false
		end
	end)
end

crearSliderVolumen(1, "Música", grupoMusica)
crearSliderVolumen(2, "Efectos", grupoEfectos)

-- Fila 3: Calidad Visual / Sombras (Clave para móviles)
local filaSombras = Instance.new("Frame")
filaSombras.LayoutOrder = 3
filaSombras.Size = UDim2.fromScale(0.92, 0.17)
filaSombras.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
filaSombras.BorderSizePixel = 0
filaSombras.ZIndex = 44
filaSombras.Parent = pagOpciones
MedievalUI.redondear(filaSombras, 0.18)

local lblSombras = MedievalUI.etiqueta(
	filaSombras,
	"LblSombras",
	"Sombras y Calidad",
	UDim2.fromScale(0.04, 0.1),
	UDim2.fromScale(0.5, 0.8),
	MedievalUI.Paleta.TextoClaro,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Left
)
lblSombras.ZIndex = 45

local btnSombras = MedievalUI.botonMedieval(
	filaSombras,
	"BtnSombras",
	if Lighting.GlobalShadows then "Sombras: SÍ" else "Sombras: NO",
	UDim2.fromScale(0.58, 0.12),
	UDim2.fromScale(0.38, 0.76),
	MedievalUI.Paleta.VerdeActivo
)
btnSombras.ZIndex = 45
btnSombras.Activated:Connect(function()
	Lighting.GlobalShadows = not Lighting.GlobalShadows
	btnSombras.Text = if Lighting.GlobalShadows then "Sombras: SÍ" else "Sombras: NO"
	btnSombras.BackgroundColor3 = if Lighting.GlobalShadows then MedievalUI.Paleta.VerdeActivo else MedievalUI.Paleta.MaderaClara
end)

-- Fila 4: Ocultar/Mostrar HUD + Botón Emergencia "Volver a la plaza"
local filaAcciones = Instance.new("Frame")
filaAcciones.LayoutOrder = 4
filaAcciones.Size = UDim2.fromScale(0.92, 0.2)
filaAcciones.BackgroundTransparency = 1
filaAcciones.ZIndex = 44
filaAcciones.Parent = pagOpciones

local hudOculto = false
local GUIS_HUD = { "Hotbar", "HUDMisionNivel", "RastreadorCaza", "PanelAtributos" }

local btnOcultarHUD = MedievalUI.botonMedieval(
	filaAcciones,
	"BtnOcultarHUD",
	"Ocultar HUD",
	UDim2.fromScale(0, 0.05),
	UDim2.fromScale(0.48, 0.9),
	MedievalUI.Paleta.MaderaClara
)
btnOcultarHUD.ZIndex = 45
btnOcultarHUD.Activated:Connect(function()
	hudOculto = not hudOculto
	btnOcultarHUD.Text = if hudOculto then "Mostrar HUD" else "Ocultar HUD"
	for _, nombreGui in ipairs(GUIS_HUD) do
		local g = playerGui:FindFirstChild(nombreGui)
		if g and g:IsA("ScreenGui") then
			g.Enabled = not hudOculto
		end
	end
end)

local btnPlaza = MedievalUI.botonMedieval(
	filaAcciones,
	"BtnVolverPlaza",
	"Volver a la plaza",
	UDim2.fromScale(0.52, 0.05),
	UDim2.fromScale(0.48, 0.9),
	MedievalUI.Paleta.RojoCerrar
)
btnPlaza.ZIndex = 45
btnPlaza.Activated:Connect(function()
	VolverAPlaza:FireServer()
	ControladorInputs.cerrarTodasLasVentanas()
end)

-- ============================================================================
-- PESTAÑA 2: TIENDA (CONTENEDOR PREPARADO)
-- ============================================================================
local pagTienda = crearPestana(2, "Tienda", "Tienda")
local lblTienda = MedievalUI.etiqueta(
	pagTienda,
	"ProximamenteTienda",
	"TIENDA REAL\n\nPróximamente\n(Espacio preparado para objetos y cosméticos)",
	UDim2.fromScale(0.1, 0.25),
	UDim2.fromScale(0.8, 0.5),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo
)
lblTienda.ZIndex = 44

-- ============================================================================
-- PESTAÑA 3: PASES (CONTENEDOR PREPARADO PARA GAMEPASSES)
-- ============================================================================
local pagPases = crearPestana(3, "Pases", "Pases")
local lblPases = MedievalUI.etiqueta(
	pagPases,
	"ProximamentePases",
	"PASES DEL REINO\n\nPróximamente\n(Espacio listo para conectar con MarketplaceService)",
	UDim2.fromScale(0.1, 0.25),
	UDim2.fromScale(0.8, 0.5),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo
)
lblPases.ZIndex = 44

seleccionarPestana("Opciones")

-- ============================================================================
-- VINCULACIÓN CON CONTROLADOR DE INPUTS ([Tab])
-- ============================================================================
ControladorInputs.registrarVentana("MenuJuego", function(abierta: boolean)
	fondo.Visible = abierta
	if blur then
		TweenService:Create(blur, TweenInfo.new(0.2), { Size = if abierta then 14 else 0 }):Play()
	end
end)

ControladorInputs.vincularAccion("AlternarMenuPrincipal", { Enum.KeyCode.Tab }, function()
	ControladorInputs.alternarVentana("MenuJuego")
end)