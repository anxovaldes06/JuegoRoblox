--!strict
-- TiendaChozas: ventana de tienda medieval para Demoledor (Pico) y Medico Brujo (Flauta de Pan).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local panel = MedievalUI.panelMadera(fondo, "PanelTienda", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.46, 0.52), Vector2.new(0.5, 0.5))
MedievalUI.limitarTamano(panel, Vector2.new(330, 290), Vector2.new(580, 440))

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
	UDim2.fromScale(0.60, 0.07),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Left
)

local lblOro = MedievalUI.etiqueta(
	panel,
	"Oro",
	"Oro: 0",
	UDim2.fromScale(0.66, 0.15),
	UDim2.fromScale(0.29, 0.07),
	MedievalUI.Paleta.Oro,
	MedievalUI.Fuentes.Negrita,
	Enum.TextXAlignment.Right
)

-- Tarjeta central del articulo
local tarjeta = Instance.new("Frame")
tarjeta.Name = "TarjetaArticulo"
tarjeta.Position = UDim2.fromScale(0.05, 0.25)
tarjeta.Size = UDim2.fromScale(0.90, 0.52)
tarjeta.BackgroundColor3 = MedievalUI.Paleta.MaderaMedia
tarjeta.BorderSizePixel = 0
tarjeta.Parent = panel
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

local lblNombre = MedievalUI.etiqueta(
	tarjeta,
	"Nombre",
	"",
	UDim2.fromScale(0.40, 0.08),
	UDim2.fromScale(0.56, 0.17),
	MedievalUI.Paleta.TextoClaro,
	MedievalUI.Fuentes.Titulo,
	Enum.TextXAlignment.Left
)

local lblDesc = MedievalUI.etiqueta(
	tarjeta,
	"Descripcion",
	"",
	UDim2.fromScale(0.40, 0.27),
	UDim2.fromScale(0.56, 0.36),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Left
)
lblDesc.TextWrapped = true
lblDesc.TextYAlignment = Enum.TextYAlignment.Top

local btnComprar = MedievalUI.botonMedieval(
	tarjeta,
	"Comprar",
	"COMPRAR",
	UDim2.fromScale(0.40, 0.68),
	UDim2.fromScale(0.56, 0.24),
	MedievalUI.Paleta.VerdeActivo
)

local lblMensaje = MedievalUI.etiqueta(
	panel,
	"Mensaje",
	"",
	UDim2.fromScale(0.05, 0.82),
	UDim2.fromScale(0.90, 0.12),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo,
	Enum.TextXAlignment.Center
)

local remoteCompraActual: RemoteEvent? = nil
local idArticuloActual: string? = nil

btnComprar.MouseButton1Click:Connect(function()
	if remoteCompraActual and idArticuloActual then
		remoteCompraActual:FireServer(idArticuloActual)
	end
end)

local function pintarVistaArticulo(id: string)
	local enJugador = MedievalUI.buscarTool(player, id)
	if enJugador then
		MedievalUI.vistaTool(vista3D, enJugador, 1.15)
		return
	end
	local temp = Instance.new("Tool")
	temp.Name = id
	if id == "Pico" then
		ModelosEquipo.aplicarPico(temp)
	elseif id == "FlautaDePan" then
		ModelosEquipo.aplicarFlautaPan(temp)
	end
	MedievalUI.vistaTool(vista3D, temp, 1.15)
	temp:Destroy()
end

local function mostrarTienda(datos: { [string]: any }, remoteCompra: RemoteEvent)
	remoteCompraActual = remoteCompra
	lblTitulo.Text = datos.titulo or "TIENDA"
	lblSubtitulo.Text = datos.subtitulo or ""
	lblOro.Text = string.format("Oro: %d", datos.oro or 0)

	local art = datos.articulos and datos.articulos[1]
	if art then
		idArticuloActual = art.id
		lblNombre.Text = art.nombre
		lblDesc.Text = art.descripcion
		pintarVistaArticulo(art.id)

		if art.comprado then
			btnComprar.Text = "ADQUIRIDO"
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
			btnComprar.Active = false
		elseif art.puede then
			btnComprar.Text = string.format("COMPRAR (%d Oro)", art.precio)
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.VerdeActivo
			btnComprar.Active = true
		else
			btnComprar.Text = string.format("FALTA ORO (%d)", art.precio)
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.RojoCerrar
			btnComprar.Active = false
		end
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
	mostrarTienda(datos, ComprarDemoledor)
end)

AbrirTiendaMedicoBrujo.OnClientEvent:Connect(function(datos)
	mostrarTienda(datos, ComprarMedicoBrujo)
end)