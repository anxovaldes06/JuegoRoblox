--!strict
-- Menu unificado para NPC Mercader/Comerciante, Herrero y Cazador

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.Enabled = false

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirMenuNPC = Remotes:WaitForChild("AbrirMenuNPC") :: RemoteEvent
local AccionMenuNPC = Remotes:WaitForChild("AccionMenuNPC") :: RemoteEvent
local AceptarMision = Remotes:WaitForChild("AceptarMision") :: RemoteEvent

local fondo = Instance.new("Frame")
fondo.Name = "FondoOscuro"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
fondo.BackgroundTransparency = 0.45
fondo.Parent = gui

local panel = Instance.new("Frame")
panel.Name = "PanelPrincipal"
panel.Size = UDim2.fromOffset(680, 440)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
panel.BorderSizePixel = 0
panel.Parent = fondo

local cPanel = Instance.new("UICorner")
cPanel.CornerRadius = UDim.new(0, 12)
cPanel.Parent = panel

local sPanel = Instance.new("UIStroke")
sPanel.Color = Color3.fromRGB(210, 165, 65)
sPanel.Thickness = 2
sPanel.Parent = panel

local cabecera = Instance.new("Frame")
cabecera.Size = UDim2.new(1, 0, 0, 56)
cabecera.BackgroundColor3 = Color3.fromRGB(36, 38, 48)
cabecera.BorderSizePixel = 0
cabecera.Parent = panel

local cCab = Instance.new("UICorner")
cCab.CornerRadius = UDim.new(0, 12)
cCab.Parent = cabecera

local tituloLbl = Instance.new("TextLabel")
tituloLbl.Size = UDim2.new(1, -120, 1, 0)
tituloLbl.Position = UDim2.fromOffset(18, 0)
tituloLbl.BackgroundTransparency = 1
tituloLbl.Font = Enum.Font.GothamBold
tituloLbl.Text = "MENU NPC"
tituloLbl.TextColor3 = Color3.fromRGB(240, 200, 95)
tituloLbl.TextSize = 22
tituloLbl.TextXAlignment = Enum.TextXAlignment.Left
tituloLbl.Parent = cabecera

local btnCerrar = Instance.new("TextButton")
btnCerrar.Size = UDim2.fromOffset(88, 34)
btnCerrar.Position = UDim2.new(1, -100, 0.5, -17)
btnCerrar.BackgroundColor3 = Color3.fromRGB(165, 48, 48)
btnCerrar.Font = Enum.Font.GothamBold
btnCerrar.Text = "CERRAR"
btnCerrar.TextColor3 = Color3.fromRGB(255, 255, 255)
btnCerrar.TextSize = 14
btnCerrar.Parent = cabecera

local cCerrar = Instance.new("UICorner")
cCerrar.CornerRadius = UDim.new(0, 8)
cCerrar.Parent = btnCerrar

local subtituloLbl = Instance.new("TextLabel")
subtituloLbl.Size = UDim2.new(1, -36, 0, 26)
subtituloLbl.Position = UDim2.fromOffset(18, 62)
subtituloLbl.BackgroundTransparency = 1
subtituloLbl.Font = Enum.Font.Gotham
subtituloLbl.Text = ""
subtituloLbl.TextColor3 = Color3.fromRGB(205, 210, 222)
subtituloLbl.TextSize = 14
subtituloLbl.TextXAlignment = Enum.TextXAlignment.Left
subtituloLbl.Parent = panel

local lista = Instance.new("ScrollingFrame")
lista.Size = UDim2.new(1, -32, 1, -104)
lista.Position = UDim2.fromOffset(16, 92)
lista.BackgroundTransparency = 1
lista.BorderSizePixel = 0
lista.ScrollBarThickness = 6
lista.AutomaticCanvasSize = Enum.AutomaticSize.Y
lista.CanvasSize = UDim2.new(0, 0, 0, 0)
lista.Parent = panel

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 10)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = lista

local tipoActual = ""

local function limpiarLista()
	for _, child in ipairs(lista:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function crearTarjeta(orden: number, item: { [string]: any })
	local card = Instance.new("Frame")
	card.Name = "Item_" .. tostring(item.id or orden)
	card.LayoutOrder = orden
	card.Size = UDim2.new(1, -8, 0, 88)
	card.BackgroundColor3 = Color3.fromRGB(38, 41, 54)
	card.BorderSizePixel = 0
	card.Parent = lista

	local cCard = Instance.new("UICorner")
	cCard.CornerRadius = UDim.new(0, 10)
	cCard.Parent = card

	local preview = Instance.new("Frame")
	preview.Size = UDim2.fromOffset(68, 68)
	preview.Position = UDim2.fromOffset(10, 10)
	preview.BackgroundColor3 = item.colorPreview or Color3.fromRGB(58, 64, 82)
	preview.BorderSizePixel = 0
	preview.Parent = card

	local cPrev = Instance.new("UICorner")
	cPrev.CornerRadius = UDim.new(0, 8)
	cPrev.Parent = preview

	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.fromScale(1, 1)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.GothamBold
	tag.Text = tostring(item.iconoTexto or "ITEM")
	tag.TextColor3 = Color3.fromRGB(255, 245, 210)
	tag.TextSize = 13
	tag.Parent = preview

	local nombreLbl = Instance.new("TextLabel")
	nombreLbl.Size = UDim2.new(1, -240, 0, 24)
	nombreLbl.Position = UDim2.fromOffset(90, 10)
	nombreLbl.BackgroundTransparency = 1
	nombreLbl.Font = Enum.Font.GothamBold
	nombreLbl.Text = tostring(item.nombre or "Opcion")
	nombreLbl.TextColor3 = Color3.fromRGB(245, 245, 250)
	nombreLbl.TextSize = 16
	nombreLbl.TextXAlignment = Enum.TextXAlignment.Left
	nombreLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.Size = UDim2.new(1, -240, 0, 20)
	descLbl.Position = UDim2.fromOffset(90, 34)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = Enum.Font.Gotham
	descLbl.Text = tostring(item.descripcion or "")
	descLbl.TextColor3 = Color3.fromRGB(185, 192, 208)
	descLbl.TextSize = 13
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.Parent = card

	local costeLbl = Instance.new("TextLabel")
	costeLbl.Size = UDim2.new(1, -240, 0, 20)
	costeLbl.Position = UDim2.fromOffset(90, 58)
	costeLbl.BackgroundTransparency = 1
	costeLbl.Font = Enum.Font.GothamBold
	costeLbl.Text = "Coste: " .. tostring(item.costeTexto or "Gratis") .. " | Estado: " .. tostring(item.estado or "DISPONIBLE")
	costeLbl.TextColor3 = Color3.fromRGB(240, 196, 78)
	costeLbl.TextSize = 13
	costeLbl.TextXAlignment = Enum.TextXAlignment.Left
	costeLbl.Parent = card

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(124, 40)
	btn.Position = UDim2.new(1, -138, 0.5, -20)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Text = tostring(item.textoBoton or "SELECCIONAR")

	local habilitado = item.habilitado ~= false
	btn.AutoButtonColor = habilitado
	btn.Active = habilitado
	btn.BackgroundColor3 = if habilitado then Color3.fromRGB(54, 148, 78) else Color3.fromRGB(78, 82, 92)
	btn.Parent = card

	local cBtn = Instance.new("UICorner")
	cBtn.CornerRadius = UDim.new(0, 8)
	cBtn.Parent = btn

	if habilitado then
		btn.MouseButton1Click:Connect(function()
			if tipoActual == "Cazador" and item.id == "HablarCazador" then
				player:SetAttribute("MisionesCazadorActivas", true)
				AceptarMision:FireServer("Cazador")
				gui.Enabled = false
			else
				AccionMenuNPC:FireServer(tipoActual, item.id)
			end
		end)
	end
end

btnCerrar.MouseButton1Click:Connect(function()
	gui.Enabled = false
end)

AbrirMenuNPC.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	tipoActual = tostring(datos.tipo or "")
	tituloLbl.Text = tostring(datos.titulo or "MENU")
	subtituloLbl.Text = tostring(datos.resumen or "")
	limpiarLista()

	if type(datos.opciones) == "table" then
		for i, item in ipairs(datos.opciones) do
			crearTarjeta(i, item)
		end
	end
	gui.Enabled = true
end)