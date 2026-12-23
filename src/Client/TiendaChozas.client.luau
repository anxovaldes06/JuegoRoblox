--!strict
-- TiendaChozas: ventana de tienda medieval para Demoledor (Pico y Linterna Antigua) y Medico Brujo (Flauta de Pan).
-- El servidor (SistemaNPCsChozas) valida todo: oro, distancia y posesion. Aqui solo se evita el doble
-- envio (el boton queda bloqueado hasta que llega la respuesta) y la ventana se cierra al alejarse.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ALCANCE_CIERRE = 22 -- studs: algo mas que el alcance de compra del servidor (18)
local ESPERA_MAXIMA = 3 -- s: si no llega respuesta se desbloquea el boton

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

local AbrirTiendaDemoledor = Remotes:WaitForChild("AbrirTiendaDemoledor") :: RemoteEvent
local ComprarDemoledor = Remotes:WaitForChild("ComprarDemoledor") :: RemoteEvent
local AbrirTiendaMedicoBrujo = Remotes:WaitForChild("AbrirTiendaMedicoBrujo") :: RemoteEvent
local ComprarMedicoBrujo = Remotes:WaitForChild("ComprarMedicoBrujo") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "TiendaChozasUI"
gui.Enabled = false
MedievalUI.prepararScreenGui(gui, 25)
gui.Parent = player:WaitForChild("PlayerGui")

local fondo = Instance.new("Frame")
fondo.Name = "Fondo"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = MedievalUI.Paleta.Sombra
fondo.BackgroundTransparency = 0.45
fondo.BorderSizePixel = 0
fondo.Parent = gui

local panel = MedievalUI.panelMadera(fondo, "PanelTienda", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.46, 0.62), Vector2.new(0.5, 0.5))
local limitesPanel = MedievalUI.limitarTamano(panel, Vector2.new(330, 340), Vector2.new(580, 470))

local lblTitulo = MedievalUI.etiqueta(
	panel,
	"Titulo",
	"TIENDA",
	UDim2.fromScale(0.05, 0.04),
	UDim2.fromScale(0.76, 0.11),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo,
	Enum.TextXAlignment.Left
)

local btnCerrar = MedievalUI.botonMedieval(
	panel,
	"Cerrar",
	"X",
	UDim2.fromScale(0.87, 0.04),
	UDim2.fromScale(0.09, 0.11),
	MedievalUI.Paleta.RojoCerrar
)
btnCerrar.MouseButton1Click:Connect(function()
	gui.Enabled = false
end)

local lblSubtitulo = MedievalUI.etiqueta(
	panel,
	"Subtitulo",
	"",
	UDim2.fromScale(0.05, 0.15),
	UDim2.fromScale(0.50, 0.07),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Left
)

local lblOro = MedievalUI.etiqueta(
	panel,
	"Oro",
	"Oro: 0",
	UDim2.fromScale(0.56, 0.15),
	UDim2.fromScale(0.28, 0.07),
	MedievalUI.Paleta.Oro,
	MedievalUI.Fuentes.Negrita,
	Enum.TextXAlignment.Right
)

-- Contenedor con lista vertical para 1 o varios articulos (scroll automatico en pantallas pequenas)
local listaArticulos = Instance.new("ScrollingFrame")
listaArticulos.Name = "ListaArticulos"
listaArticulos.Position = UDim2.fromScale(0.05, 0.24)
listaArticulos.Size = UDim2.fromScale(0.90, 0.58)
listaArticulos.BackgroundTransparency = 1
listaArticulos.BorderSizePixel = 0
listaArticulos.CanvasSize = UDim2.fromOffset(0, 0)
listaArticulos.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaArticulos.ScrollingDirection = Enum.ScrollingDirection.Y
listaArticulos.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
listaArticulos.ScrollBarThickness = 5
listaArticulos.ScrollBarImageColor3 = MedievalUI.Paleta.OroApagado
listaArticulos.Parent = panel

local paddingLista = Instance.new("UIPadding")
paddingLista.PaddingTop = UDim.new(0, 4)
paddingLista.PaddingBottom = UDim.new(0, 4)
paddingLista.PaddingLeft = UDim.new(0, 3)
paddingLista.PaddingRight = UDim.new(0, 7)
paddingLista.Parent = listaArticulos

local layoutLista = Instance.new("UIListLayout")
layoutLista.FillDirection = Enum.FillDirection.Vertical
layoutLista.HorizontalAlignment = Enum.HorizontalAlignment.Center
layoutLista.SortOrder = Enum.SortOrder.LayoutOrder
layoutLista.Padding = UDim.new(0, 12)
layoutLista.Parent = listaArticulos

local lblMensaje = MedievalUI.etiqueta(
	panel,
	"Mensaje",
	"",
	UDim2.fromScale(0.05, 0.84),
	UDim2.fromScale(0.90, 0.12),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Center
)

local remoteCompraActual: RemoteEvent? = nil
local npcActual: string? = nil
local esperando = false
local tokenEspera = 0

local function pintarVistaArticulo(vista: ViewportFrame, id: string)
	local enJugador = MedievalUI.buscarTool(player, id)
	if enJugador then
		MedievalUI.vistaTool(vista, enJugador, 1.15)
		return
	end
	local temp = Instance.new("Tool")
	temp.Name = id
	if id == "Pico" then
		ModelosEquipo.aplicarPico(temp)
	elseif id == "Linterna" then
		if ModelosEquipo.aplicarLinterna then
			ModelosEquipo.aplicarLinterna(temp)
		end
	elseif id == "FlautaDePan" then
		ModelosEquipo.aplicarFlautaPan(temp)
	end
	MedievalUI.vistaTool(vista, temp, 1.15)
	temp:Destroy()
end

local function limpiarTarjetas()
	for _, hijo in ipairs(listaArticulos:GetChildren()) do
		if hijo:IsA("GuiObject") then
			hijo:Destroy()
		end
	end
end

local function crearTarjetaArticulo(art: { [string]: any }, oroActual: number, orden: number, altoPx: number)
	local idArt = tostring(art.id or "")
	local precio = tonumber(art.precio) or 0
	local yaTiene = art.comprado == true or art.yaTiene == true
	local tieneOro = if art.puede ~= nil then art.puede == true else (oroActual >= precio)
	-- (2026-12-22) Bloqueado por mision: el servidor manda el texto del requisito (y rechaza la compra igualmente)
	local requisito = if type(art.requisito) == "string" and not yaTiene then art.requisito else nil
	local puedeComprar = tieneOro and not yaTiene and not requisito

	local tarjeta = Instance.new("Frame")
	tarjeta.Name = "Tarjeta_" .. idArt
	tarjeta.LayoutOrder = orden
	tarjeta.Size = UDim2.new(1, 0, 0, altoPx)
	tarjeta.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
	tarjeta.BorderSizePixel = 0
	tarjeta.Parent = listaArticulos
	MedievalUI.redondear(tarjeta, 0.05)
	MedievalUI.borde(tarjeta, MedievalUI.Paleta.OroApagado, 1.6)

	local marcoVista = Instance.new("Frame")
	marcoVista.Name = "MarcoVista"
	marcoVista.Position = UDim2.fromScale(0.04, 0.10)
	marcoVista.Size = UDim2.fromScale(0.32, 0.80)
	marcoVista.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
	marcoVista.BorderSizePixel = 0
	marcoVista.Parent = tarjeta
	MedievalUI.redondear(marcoVista, 0.08)
	MedievalUI.borde(marcoVista, MedievalUI.Paleta.OroApagado, 1.4)

	local vista3D = Instance.new("ViewportFrame")
	vista3D.Name = "Vista3D"
	vista3D.Size = UDim2.fromScale(1, 1)
	vista3D.BackgroundTransparency = 1
	vista3D.Ambient = Color3.fromRGB(185, 175, 160)
	vista3D.LightColor = Color3.fromRGB(255, 244, 224)
	vista3D.LightDirection = Vector3.new(-1, -1, -1)
	vista3D.Parent = marcoVista

	pintarVistaArticulo(vista3D, idArt)

	MedievalUI.etiqueta(
		tarjeta,
		"Nombre",
		tostring(art.nombre or MedievalUI.nombreObjeto(idArt)),
		UDim2.fromScale(0.40, 0.08),
		UDim2.fromScale(0.56, 0.18),
		MedievalUI.Paleta.TextoClaro,
		MedievalUI.Fuentes.Titulo,
		Enum.TextXAlignment.Left
	)

	local lblDesc = MedievalUI.etiqueta(
		tarjeta,
		"Descripcion",
		if requisito then "BLOQUEADO. " .. requisito .. "." else tostring(art.descripcion or ""),
		UDim2.fromScale(0.40, 0.27),
		UDim2.fromScale(0.56, 0.36),
		if requisito then MedievalUI.Paleta.OroBrillante else MedievalUI.Paleta.TextoSecundario,
		MedievalUI.Fuentes.Cuerpo,
		Enum.TextXAlignment.Left
	)
	lblDesc.TextWrapped = true
	lblDesc.TextYAlignment = Enum.TextYAlignment.Top

	local textoBoton: string
	local colorBoton: Color3
	if yaTiene then
		textoBoton = "YA TIENES"
		colorBoton = MedievalUI.Paleta.MaderaClara
	elseif requisito then
		textoBoton = "BLOQUEADO (MISIÓN)"
		colorBoton = MedievalUI.Paleta.MaderaClara
	elseif puedeComprar then
		textoBoton = string.format("COMPRAR (%d Oro)", precio)
		colorBoton = MedievalUI.Paleta.VerdeActivo
	else
		textoBoton = string.format("FALTA ORO (%d)", precio)
		colorBoton = MedievalUI.Paleta.RojoCerrar
	end

	local btnComprar = MedievalUI.botonMedieval(
		tarjeta,
		"Comprar",
		textoBoton,
		UDim2.fromScale(0.40, 0.67),
		UDim2.fromScale(0.56, 0.25),
		colorBoton
	)
	btnComprar.Active = puedeComprar
	btnComprar.AutoButtonColor = puedeComprar

	-- GuiButton.Active = false no impide el clic: la habilitacion se controla con 'puedeComprar'.
	btnComprar.Activated:Connect(function()
		if not puedeComprar or esperando or not remoteCompraActual or idArt == "" then
			return
		end
		esperando = true
		tokenEspera += 1
		local miToken = tokenEspera
		btnComprar.Text = "COMPRANDO..."
		btnComprar.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
		remoteCompraActual:FireServer(idArt)
		task.delay(ESPERA_MAXIMA, function()
			if esperando and miToken == tokenEspera then
				esperando = false
				if btnComprar.Parent then
					btnComprar.Text = textoBoton
					btnComprar.BackgroundColor3 = colorBoton
				end
				lblMensaje.Text = "Sin respuesta del mercader; vuelve a intentarlo"
				lblMensaje.TextColor3 = MedievalUI.Paleta.OroBrillante
			end
		end)
	end)
end

local function ajustarDisposicion(cantidad: number)
	if cantidad > 1 then
		panel.Size = UDim2.fromScale(0.50, 0.74)
		limitesPanel.MinSize = Vector2.new(340, 380)
		limitesPanel.MaxSize = Vector2.new(600, 610)
		lblTitulo.Size = UDim2.fromScale(0.76, 0.08)
		btnCerrar.Size = UDim2.fromScale(0.09, 0.08)
		lblSubtitulo.Position = UDim2.fromScale(0.05, 0.13)
		lblSubtitulo.Size = UDim2.fromScale(0.50, 0.055)
		lblOro.Position = UDim2.fromScale(0.56, 0.13)
		lblOro.Size = UDim2.fromScale(0.28, 0.055)
		listaArticulos.Position = UDim2.fromScale(0.05, 0.20)
		listaArticulos.Size = UDim2.fromScale(0.90, 0.67)
		lblMensaje.Position = UDim2.fromScale(0.05, 0.89)
		lblMensaje.Size = UDim2.fromScale(0.90, 0.08)
	else
		panel.Size = UDim2.fromScale(0.46, 0.62) -- (2026-12-23) mas alto: la tarjeta (186 px) entra entera
		limitesPanel.MinSize = Vector2.new(330, 340)
		limitesPanel.MaxSize = Vector2.new(580, 470)
		lblTitulo.Size = UDim2.fromScale(0.76, 0.11)
		btnCerrar.Size = UDim2.fromScale(0.09, 0.11)
		lblSubtitulo.Position = UDim2.fromScale(0.05, 0.15)
		lblSubtitulo.Size = UDim2.fromScale(0.50, 0.07)
		lblOro.Position = UDim2.fromScale(0.56, 0.15)
		lblOro.Size = UDim2.fromScale(0.28, 0.07)
		listaArticulos.Position = UDim2.fromScale(0.05, 0.24)
		listaArticulos.Size = UDim2.fromScale(0.90, 0.56)
		lblMensaje.Position = UDim2.fromScale(0.05, 0.83)
		lblMensaje.Size = UDim2.fromScale(0.90, 0.12)
	end
end

local function mostrarTienda(datos: { [string]: any }, remoteCompra: RemoteEvent, npc: string)
	if type(datos) ~= "table" then
		return
	end
	esperando = false -- llego la respuesta del servidor
	tokenEspera += 1
	remoteCompraActual = remoteCompra
	npcActual = npc

	local oroActual = tonumber(datos.oro) or 0
	lblTitulo.Text = datos.titulo or "TIENDA"
	lblSubtitulo.Text = datos.subtitulo or ""
	lblOro.Text = string.format("Oro: %d", oroActual)

	-- Si una tienda antigua manda un solo objeto sin array, envolverlo
	local articulos: { { [string]: any } }
	if type(datos.articulos) == "table" then
		articulos = datos.articulos
	elseif datos.id ~= nil then
		articulos = { datos }
	else
		articulos = {}
	end

	ajustarDisposicion(#articulos)
	limpiarTarjetas()
	listaArticulos.CanvasPosition = Vector2.zero

	local altoTarjeta = if #articulos > 1 then 172 else 186
	for indice, art in ipairs(articulos) do
		crearTarjetaArticulo(art, oroActual, indice, altoTarjeta)
	end

	if datos.mensaje and datos.mensaje ~= "" then
		lblMensaje.Text = datos.mensaje
		lblMensaje.TextColor3 = if datos.exito then MedievalUI.Paleta.VerdeActivo else MedievalUI.Paleta.OroBrillante
	else
		lblMensaje.Text = ""
	end

	gui.Enabled = true
end

AbrirTiendaDemoledor.OnClientEvent:Connect(function(datos)
	mostrarTienda(datos, ComprarDemoledor, "NPC_Demoledor")
end)

AbrirTiendaMedicoBrujo.OnClientEvent:Connect(function(datos)
	mostrarTienda(datos, ComprarMedicoBrujo, "NPC_MedicoBrujo")
end)

-- Cierre automatico al alejarse del NPC (o al morir)
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	if not gui.Enabled then
		return
	end
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local npc = npcActual and Workspace:FindFirstChild(npcActual)
	if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		gui.Enabled = false
	elseif npc and npc:IsA("Model") and (raiz.Position - npc:GetPivot().Position).Magnitude > ALCANCE_CIERRE then
		gui.Enabled = false
	end
end)