--!strict
-- Inventario (StarterGui.Inventario.Inventario)
-- Incluye:
--   1. Barra superior derecha del HUD (Mochila [B], Menú [Tab], y reserva comentada/lista para Mapa [M]).
--   2. Ventana de Inventario medieval con selección por clic/toque para asignar objetos a los huecos 3, 4 y 5.
--   3. Exclusión mutua con el Menú Principal (nunca se superponen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))

MedievalUI.prepararScreenGui(gui, 20)
ControladorInputs.iniciar()

local esTactil = MedievalUI.esTactil()

-- ============================================================================
-- NOTIFICACIÓN FLOTANTE (PARA RESERVA DEL MAPA [M] Y AVISOS)
-- ============================================================================
local avisoToast = MedievalUI.panelMadera(
	gui,
	"AvisoFlotante",
	UDim2.fromScale(0.5, 0.14),
	UDim2.fromScale(0.28, 0.055),
	Vector2.new(0.5, 0)
)
avisoToast.Visible = false
avisoToast.ZIndex = 60
MedievalUI.limitarTamano(avisoToast, Vector2.new(200, 38), Vector2.new(360, 56))

local lblAviso = MedievalUI.etiqueta(
	avisoToast,
	"TextoAviso",
	"Mapa próximamente",
	UDim2.fromScale(0.05, 0.12),
	UDim2.fromScale(0.9, 0.76),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Negrita
)
lblAviso.ZIndex = 61

local tokenAviso = 0
local function mostrarAviso(mensaje: string)
	tokenAviso += 1
	local miToken = tokenAviso
	lblAviso.Text = mensaje
	avisoToast.Visible = true
	task.delay(2.2, function()
		if miToken == tokenAviso then
			avisoToast.Visible = false
		end
	end)
end

-- ============================================================================
-- BARRA SUPERIOR DERECHA DEL HUD (BOTONES ACCESIBLES EN PC Y MÓVIL)
-- ============================================================================
-- Ubicada en esquina superior derecha (PlayerList desactivada; sin conflicto con controles táctiles)
local barraHUD = Instance.new("Frame")
barraHUD.Name = "BarraAccesosHUD"
barraHUD.AnchorPoint = Vector2.new(1, 0)
barraHUD.Position = UDim2.fromScale(0.985, 0.065)
barraHUD.Size = UDim2.fromScale(0.22, 0.068)
barraHUD.BackgroundTransparency = 1
barraHUD.Parent = gui
MedievalUI.limitarTamano(barraHUD, Vector2.new(140, 46), Vector2.new(280, 62))

local hudLayout = Instance.new("UIListLayout")
hudLayout.FillDirection = Enum.FillDirection.Horizontal
hudLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
hudLayout.VerticalAlignment = Enum.VerticalAlignment.Center
hudLayout.Padding = UDim.new(0.04, 0)
hudLayout.SortOrder = Enum.SortOrder.LayoutOrder
hudLayout.Parent = barraHUD

local function crearBotonHUD(orden: number, icono: string, teclaPC: string, callback: () -> ()): TextButton
	local texto = if esTactil then icono else (icono .. " " .. teclaPC)
	local btn = MedievalUI.botonMedieval(barraHUD, "BtnHUD_" .. orden, texto, UDim2.new(), UDim2.fromScale(0.46, 1))
	btn.LayoutOrder = orden
	btn.Activated:Connect(callback)
	return btn
end

-- Botón Mochila [B]
crearBotonHUD(1, "Mochila", "[B]", function()
	ControladorInputs.alternarVentana("Inventario")
end)

-- Botón Menú Principal [Tab]
crearBotonHUD(2, "Menú", "[Tab]", function()
	ControladorInputs.alternarVentana("MenuJuego")
end)

--[[
-- [RESERVA FUTURA BOTÓN TÁCTIL DE MAPA]
-- Descomenta estas líneas cuando construyas la interfaz del mapa:
crearBotonHUD(3, "Mapa", "[M]", function()
	ControladorInputs.ejecutarAccion("AlternarMapa")
end)
]]

-- ============================================================================
-- VENTANA PRINCIPAL DE INVENTARIO (100% SCALE + INTERACCIÓN CLIC/TOQUE)
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "FondoInventario"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = MedievalUI.Paleta.Sombra
fondo.BackgroundTransparency = 0.45
fondo.Visible = false
fondo.ZIndex = 30
fondo.Parent = gui

local ventana = MedievalUI.panelMadera(
	fondo,
	"VentanaInventario",
	UDim2.fromScale(0.5, 0.5),
	UDim2.fromScale(0.56, 0.64),
	Vector2.new(0.5, 0.5)
)
ventana.ZIndex = 31
MedievalUI.limitarTamano(ventana, Vector2.new(320, 300), Vector2.new(720, 560))

-- Cabecera
local cabecera = Instance.new("Frame")
cabecera.Name = "Cabecera"
cabecera.Size = UDim2.fromScale(1, 0.13)
cabecera.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
cabecera.BorderSizePixel = 0
cabecera.ZIndex = 32
cabecera.Parent = ventana
MedievalUI.redondear(cabecera, 0.12)

local titulo = MedievalUI.etiqueta(
	cabecera,
	"Titulo",
	"MOCHILA DEL AVENTURERO",
	UDim2.fromScale(0.04, 0.15),
	UDim2.fromScale(0.75, 0.7),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo,
	Enum.TextXAlignment.Left
)
titulo.ZIndex = 33

local btnCerrar = MedievalUI.botonMedieval(
	cabecera,
	"BtnCerrar",
	"X",
	UDim2.fromScale(0.97, 0.5),
	UDim2.fromScale(0.09, 0.75),
	MedievalUI.Paleta.RojoCerrar
)
btnCerrar.AnchorPoint = Vector2.new(1, 0.5)
btnCerrar.ZIndex = 33
MedievalUI.aspecto(btnCerrar, 1)
btnCerrar.Activated:Connect(function()
	ControladorInputs.cerrarTodasLasVentanas()
end)

-- Cuadrícula de objetos obtenidos
local scrollObjetos = Instance.new("ScrollingFrame")
scrollObjetos.Name = "ListaObjetos"
scrollObjetos.Position = UDim2.fromScale(0.04, 0.16)
scrollObjetos.Size = UDim2.fromScale(0.92, 0.56)
scrollObjetos.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
scrollObjetos.BackgroundTransparency = 0.45
scrollObjetos.BorderSizePixel = 0
scrollObjetos.ScrollBarThickness = 6
scrollObjetos.AutomaticCanvasSize = Enum.AutomaticSize.Y
scrollObjetos.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollObjetos.ZIndex = 32
scrollObjetos.Parent = ventana
MedievalUI.redondear(scrollObjetos, 0.04)

local paddingGrid = Instance.new("UIPadding")
paddingGrid.PaddingTop = UDim.new(0.03, 0)
paddingGrid.PaddingBottom = UDim.new(0.03, 0)
paddingGrid.PaddingLeft = UDim.new(0.02, 0)
paddingGrid.PaddingRight = UDim.new(0.02, 0)
paddingGrid.Parent = scrollObjetos

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromScale(0.225, 0.34)
grid.CellPadding = UDim2.fromScale(0.025, 0.04)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = scrollObjetos

local lblVacio = MedievalUI.etiqueta(
	ventana,
	"MensajeVacio",
	"No tienes objetos adicionales en tu mochila.\n(La Espada y el Escudo ya están equipados en los huecos 1 y 2)",
	UDim2.fromScale(0.1, 0.36),
	UDim2.fromScale(0.8, 0.18),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo
)
lblVacio.ZIndex = 34

-- Panel inferior de asignación rápida a Huecos 3, 4 y 5 (compatible con móvil y PC)
local panelAsignar = Instance.new("Frame")
panelAsignar.Name = "PanelAsignacion"
panelAsignar.Position = UDim2.fromScale(0.04, 0.75)
panelAsignar.Size = UDim2.fromScale(0.92, 0.21)
panelAsignar.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
panelAsignar.BorderSizePixel = 0
panelAsignar.ZIndex = 32
panelAsignar.Parent = ventana
MedievalUI.redondear(panelAsignar, 0.1)
MedievalUI.borde(panelAsignar, MedievalUI.Paleta.OroApagado, 1.5)

local lblSeleccion = MedievalUI.etiqueta(
	panelAsignar,
	"InfoSeleccion",
	"Toca un objeto para asignarlo a la barra rápida (Huecos 3, 4 o 5)",
	UDim2.fromScale(0.03, 0.08),
	UDim2.fromScale(0.94, 0.32),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo
)
lblSeleccion.ZIndex = 33

local contenedorBotonesSlot = Instance.new("Frame")
contenedorBotonesSlot.Position = UDim2.fromScale(0.03, 0.44)
contenedorBotonesSlot.Size = UDim2.fromScale(0.94, 0.48)
contenedorBotonesSlot.BackgroundTransparency = 1
contenedorBotonesSlot.ZIndex = 33
contenedorBotonesSlot.Parent = panelAsignar

local slotBtnLayout = Instance.new("UIListLayout")
slotBtnLayout.FillDirection = Enum.FillDirection.Horizontal
slotBtnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
slotBtnLayout.Padding = UDim.new(0.025, 0)
slotBtnLayout.Parent = contenedorBotonesSlot

-- ============================================================================
-- TOOLTIP FLOTANTE Y PREVISUALIZACIÓN 3D DE TARJETAS
-- ============================================================================
local NOMBRES_MOSTRAR: { [string]: string } = {
	PipaDeFumar = "Pipa de Fumar",
	Espada = "Espada",
	Escudo = "Escudo",
}

local function obtenerNombreLegible(id: string): string
	return NOMBRES_MOSTRAR[id] or id
end

local tooltip = MedievalUI.panelMadera(
	gui,
	"TooltipInventario",
	UDim2.new(),
	UDim2.fromOffset(160, 34),
	Vector2.new(0.5, 1)
)
tooltip.Visible = false
tooltip.ZIndex = 70
tooltip.Active = false

local lblTooltip = MedievalUI.etiqueta(
	tooltip,
	"TextoTooltip",
	"",
	UDim2.fromScale(0.06, 0.1),
	UDim2.fromScale(0.88, 0.8),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Negrita
)
lblTooltip.ZIndex = 71
lblTooltip.Active = false

local function mostrarTooltip(nombreObj: string)
	local texto = obtenerNombreLegible(nombreObj)
	lblTooltip.Text = texto
	tooltip.Size = UDim2.fromOffset(math.max(120, #texto * 10 + 28), 34)
	local pos = UserInputService:GetMouseLocation()
	tooltip.Position = UDim2.fromOffset(pos.X, pos.Y - 12)
	tooltip.Visible = true
end

local function moverTooltip()
	if tooltip.Visible then
		local pos = UserInputService:GetMouseLocation()
		tooltip.Position = UDim2.fromOffset(pos.X, pos.Y - 12)
	end
end

local function ocultarTooltip()
	tooltip.Visible = false
end

local function crearVistaItem(padre: Instance, tool: Tool)
	local visual = tool:FindFirstChild("VisualEspada")
		or tool:FindFirstChild("VisualPipa")
		or tool:FindFirstChild("Handle")
	if not visual then
		return
	end

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.BackgroundTransparency = 1
	vista.Position = UDim2.fromScale(0.1, 0.1)
	vista.Size = UDim2.fromScale(0.8, 0.8)
	vista.Ambient = Color3.fromRGB(190, 185, 180)
	vista.LightColor = Color3.fromRGB(255, 244, 224)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.ZIndex = 34
	vista.Active = false
	vista.Parent = padre

	local modelo = Instance.new("Model")
	local copia = visual:Clone()
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
			d:Destroy()
		end
	end
	copia.Parent = modelo

	local giro: CFrame
	if tool.Name == "Espada" then
		giro = CFrame.Angles(0, 0, math.rad(-45))
	elseif tool.Name == "PipaDeFumar" then
		-- Pipa recta en diagonal, alineada igual que la espada
		giro = CFrame.Angles(math.rad(-90), math.rad(-90), math.rad(-45))
	else
		giro = CFrame.Angles(0, math.rad(35), 0)
	end

	modelo:PivotTo(giro)
	modelo.Parent = vista

	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vista
	vista.CurrentCamera = cam

	local cf, tam = modelo:GetBoundingBox()
	local radio = tam.Magnitude / 2
	local distancia = radio / math.tan(math.rad(cam.FieldOfView / 2)) * 1.12
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, distancia), cf.Position)
end

local objetoSeleccionado: string? = nil
local reconstruirInventario: () -> ()

local function obtenerHotbarData(): Folder?
	return player:FindFirstChild("HotbarData") :: Folder?
end

local function estaEnHotbar(data: Folder?, nombreObj: string): boolean
	if not data then
		return false
	end
	for idx = 3, 5 do
		if data:GetAttribute("Hueco" .. idx) == nombreObj then
			return true
		end
	end
	return false
end

local function asignarAHueco(hueco: number)
	local data = obtenerHotbarData()
	if not data or not objetoSeleccionado then
		return
	end
	-- Evita duplicar el mismo objeto en dos huecos
	for idx = 3, 5 do
		if data:GetAttribute("Hueco" .. idx) == objetoSeleccionado then
			data:SetAttribute("Hueco" .. idx, "")
		end
	end
	data:SetAttribute("Hueco" .. hueco, objetoSeleccionado)
	lblSeleccion.Text = string.format("'%s' movido al Hueco %d", obtenerNombreLegible(objetoSeleccionado), hueco)
	objetoSeleccionado = nil
	ocultarTooltip()
	reconstruirInventario()
end

for hueco = 3, 5 do
	local btnSlot = MedievalUI.botonMedieval(
		contenedorBotonesSlot,
		"Asignar_" .. hueco,
		"Hueco " .. hueco,
		UDim2.new(),
		UDim2.fromScale(0.23, 1),
		MedievalUI.Paleta.MaderaClara
	)
	btnSlot.ZIndex = 34
	btnSlot.Activated:Connect(function()
		if objetoSeleccionado then
			asignarAHueco(hueco)
		else
			mostrarAviso("Selecciona primero un objeto")
		end
	end)
end

local btnQuitar = MedievalUI.botonMedieval(
	contenedorBotonesSlot,
	"QuitarDeBarra",
	"Quitar",
	UDim2.new(),
	UDim2.fromScale(0.22, 1),
	MedievalUI.Paleta.RojoCerrar
)
btnQuitar.ZIndex = 34
btnQuitar.Activated:Connect(function()
	local data = obtenerHotbarData()
	if not data then
		return
	end
	local quitado = false
	for idx = 3, 5 do
		local actual = data:GetAttribute("Hueco" .. idx)
		if type(actual) == "string" and actual ~= "" then
			if not objetoSeleccionado or actual == objetoSeleccionado then
				data:SetAttribute("Hueco" .. idx, "")
				quitado = true
			end
		end
	end
	if quitado then
		lblSeleccion.Text = "Objeto devuelto a la mochila"
		objetoSeleccionado = nil
		reconstruirInventario()
	else
		mostrarAviso("No hay objetos equipados en los huecos 3-5")
	end
end)

-- ============================================================================
-- PINTADO DINÁMICO DE OBJETOS DEL INVENTARIO
-- ============================================================================
reconstruirInventario = function()
	ocultarTooltip()
	for _, hijo in ipairs(scrollObjetos:GetChildren()) do
		if hijo:IsA("TextButton") then
			hijo:Destroy()
		end
	end

	local data = obtenerHotbarData()
	local pipaDesbloqueada = data ~= nil and data:GetAttribute("PipaDesbloqueada") == true

	local itemsEncontrados: { Tool } = {}
	local vistos: { [string]: boolean } = {}

	local function revisarContenedor(inst: Instance?)
		if not inst then
			return
		end
		for _, obj in ipairs(inst:GetChildren()) do
			if obj:IsA("Tool") then
				-- Excluimos la Espada (fija en hueco 1), la Pipa bloqueada y lo que ya está en huecos 3..5
				local esEspada = (obj.Name == "Espada")
				local esPipaBloqueada = (obj.Name == "PipaDeFumar" and not pipaDesbloqueada)
				local asignadoEnBarra = estaEnHotbar(data, obj.Name)
				if not esEspada and not esPipaBloqueada and not asignadoEnBarra and not vistos[obj.Name] then
					vistos[obj.Name] = true
					table.insert(itemsEncontrados, obj)
				end
			end
		end
	end

	revisarContenedor(player:FindFirstChildOfClass("Backpack"))
	revisarContenedor(player.Character)

	if objetoSeleccionado and not vistos[objetoSeleccionado] then
		objetoSeleccionado = nil
	end

	lblVacio.Visible = (#itemsEncontrados == 0)

	for orden, toolObj in ipairs(itemsEncontrados) do
		local nombreObj = toolObj.Name
		local tarjeta = MedievalUI.botonMedieval(
			scrollObjetos,
			"Item_" .. nombreObj,
			"",
			UDim2.new(),
			UDim2.fromScale(0.22, 0.3),
			MedievalUI.Paleta.MaderaOscura
		)
		tarjeta.LayoutOrder = orden
		tarjeta.ZIndex = 33
		local esSel = (objetoSeleccionado == nombreObj)
		MedievalUI.borde(tarjeta, if esSel then MedievalUI.Paleta.OroBrillante else MedievalUI.Paleta.OroApagado, if esSel then 2.5 else 1.5)

		crearVistaItem(tarjeta, toolObj)

		tarjeta.MouseEnter:Connect(function()
			mostrarTooltip(nombreObj)
		end)
		tarjeta.MouseMoved:Connect(function()
			moverTooltip()
		end)
		tarjeta.MouseLeave:Connect(function()
			ocultarTooltip()
		end)

		tarjeta.Activated:Connect(function()
			objetoSeleccionado = nombreObj
			lblSeleccion.Text = "Seleccionado: " .. obtenerNombreLegible(nombreObj) .. " -> Elige hueco:"
			reconstruirInventario()
		end)
	end
end

-- Refrescar automáticamente si cambian los huecos de HotbarData mientras está abierto
task.spawn(function()
	local data = player:WaitForChild("HotbarData", 10)
	if data then
		data.AttributeChanged:Connect(function()
			if fondo.Visible then
				reconstruirInventario()
			end
		end)
	end
end)

-- ============================================================================
-- VINCULACIÓN CON CONTROLADOR DE INPUTS ([B] Y [M])
-- ============================================================================
ControladorInputs.registrarVentana("Inventario", function(abierta: boolean)
	fondo.Visible = abierta
	if abierta then
		reconstruirInventario()
	else
		ocultarTooltip()
	end
end)

ControladorInputs.vincularAccion("AlternarInventario", { Enum.KeyCode.B }, function()
	ControladorInputs.alternarVentana("Inventario")
end)

-- Reserva de la tecla [M] para el futuro Mapa
ControladorInputs.vincularAccion("AlternarMapa", { Enum.KeyCode.M }, function()
	mostrarAviso("Mapa próximamente")
end)