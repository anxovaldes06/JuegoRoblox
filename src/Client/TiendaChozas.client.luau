--!strict
-- TiendaChozas: ventana de tienda medieval para Demoledor (Pico) y Medico Brujo (Flauta de Pan).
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
local npcActual: string? = nil
local puedeComprar = false
local esperando = false
local tokenEspera = 0

-- GuiButton.Active = false no impide el clic: la habilitacion se controla con 'puedeComprar'.
btnComprar.Activated:Connect(function()
	if not puedeComprar or esperando or not remoteCompraActual or not idArticuloActual then
		return
	end
	esperando = true
	tokenEspera += 1
	local miToken = tokenEspera
	btnComprar.Text = "COMPRANDO..."
	btnComprar.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
	remoteCompraActual:FireServer(idArticuloActual)
	task.delay(ESPERA_MAXIMA, function()
		if esperando and miToken == tokenEspera then
			esperando = false
			lblMensaje.Text = "Sin respuesta del mercader; vuelve a intentarlo"
			lblMensaje.TextColor3 = MedievalUI.Paleta.OroBrillante
		end
	end)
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

local function mostrarTienda(datos: { [string]: any }, remoteCompra: RemoteEvent, npc: string)
	if type(datos) ~= "table" then
		return
	end
	esperando = false -- llego la respuesta del servidor
	remoteCompraActual = remoteCompra
	npcActual = npc
	lblTitulo.Text = datos.titulo or "TIENDA"
	lblSubtitulo.Text = datos.subtitulo or ""
	lblOro.Text = string.format("Oro: %d", datos.oro or 0)

	local art = datos.articulos and datos.articulos[1]
	if art then
		idArticuloActual = art.id
		lblNombre.Text = art.nombre
		lblDesc.Text = art.descripcion
		pintarVistaArticulo(art.id)

		puedeComprar = art.puede == true and art.comprado ~= true
		if art.comprado then
			btnComprar.Text = "ADQUIRIDO"
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
		elseif art.puede then
			btnComprar.Text = string.format("COMPRAR (%d Oro)", art.precio)
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.VerdeActivo
		else
			btnComprar.Text = string.format("FALTA ORO (%d)", art.precio)
			btnComprar.BackgroundColor3 = MedievalUI.Paleta.RojoCerrar
		end
		btnComprar.Active = puedeComprar
		btnComprar.AutoButtonColor = puedeComprar
	else
		puedeComprar = false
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