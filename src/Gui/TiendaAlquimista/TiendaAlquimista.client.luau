--!strict
-- Tienda del Alquimista (ScreenGui StarterGui.TiendaAlquimista).
-- Se abre cuando el servidor dispara AbrirTiendaAlquimista (ProximityPrompt del NPC, tecla E) y se
-- refresca con la respuesta de cada compra. El boton solo PIDE la compra (ComprarAlquimista): el
-- servidor comprueba el Oro, lo descuenta y entrega la Tool.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.Enabled = false

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirTiendaAlquimista = Remotes:WaitForChild("AbrirTiendaAlquimista") :: RemoteEvent
local ComprarAlquimista = Remotes:WaitForChild("ComprarAlquimista") :: RemoteEvent
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

local C_PANEL = Color3.fromRGB(26, 22, 36)
local C_CABECERA = Color3.fromRGB(40, 30, 58)
local C_TARJETA = Color3.fromRGB(42, 36, 56)
local C_MORADO = Color3.fromRGB(190, 150, 255)
local C_ORO = Color3.fromRGB(255, 208, 86)
local C_TEXTO = Color3.fromRGB(240, 238, 250)
local C_SUB = Color3.fromRGB(190, 184, 210)
local C_OK = Color3.fromRGB(110, 225, 140)
local C_ERROR = Color3.fromRGB(255, 110, 110)

local ALCANCE_CIERRE = 22 -- se cierra sola si te alejas del NPC

local function crear(clase: string, props: { [string]: any }, padre: Instance?): any
	local i = Instance.new(clase)
	for k, v in pairs(props) do
		(i :: any)[k] = v
	end
	if padre then
		i.Parent = padre
	end
	return i
end

local function redondear(obj: Instance, radio: number)
	crear("UICorner", { CornerRadius = UDim.new(0, radio) }, obj)
end

local fondo = crear("Frame", {
	Name = "Fondo",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(8, 6, 14),
	BackgroundTransparency = 0.5,
	BorderSizePixel = 0,
}, gui)

local panel = crear("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(560, 262),
	BackgroundColor3 = C_PANEL,
	BorderSizePixel = 0,
}, fondo)
redondear(panel, 14)
crear("UIStroke", { Color = C_MORADO, Thickness = 2 }, panel)

local cabecera = crear("Frame", {
	Size = UDim2.new(1, 0, 0, 58),
	BackgroundColor3 = C_CABECERA,
	BorderSizePixel = 0,
}, panel)
redondear(cabecera, 14)

crear("TextLabel", {
	Size = UDim2.new(1, -240, 0, 30),
	Position = UDim2.fromOffset(18, 6),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "TIENDA DEL ALQUIMISTA",
	TextColor3 = C_MORADO,
	TextSize = 22,
	TextXAlignment = Enum.TextXAlignment.Left,
}, cabecera)
crear("TextLabel", {
	Size = UDim2.new(1, -240, 0, 18),
	Position = UDim2.fromOffset(18, 34),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "\"Humo, hierbas y otros remedios para el viajero...\"",
	TextColor3 = C_SUB,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, cabecera)

local lblOro = crear("TextLabel", {
	Size = UDim2.fromOffset(120, 34),
	Position = UDim2.new(1, -236, 0.5, -17),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "ORO: 0",
	TextColor3 = C_ORO,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Right,
}, cabecera)

local btnCerrar = crear("TextButton", {
	Size = UDim2.fromOffset(96, 34),
	Position = UDim2.new(1, -108, 0.5, -17),
	BackgroundColor3 = Color3.fromRGB(165, 48, 48),
	Font = Enum.Font.GothamBold,
	Text = "CERRAR",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 14,
}, cabecera)
redondear(btnCerrar, 8)

local lista = crear("Frame", {
	Name = "Lista",
	Position = UDim2.fromOffset(16, 72),
	Size = UDim2.new(1, -32, 1, -124),
	BackgroundTransparency = 1,
}, panel)
crear("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, lista)

local lblMensaje = crear("TextLabel", {
	Position = UDim2.new(0, 16, 1, -44),
	Size = UDim2.new(1, -32, 0, 30),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "",
	TextColor3 = C_SUB,
	TextSize = 15,
}, panel)

--------------------------------------------------------------------------------
-- Tarjetas
--------------------------------------------------------------------------------

local esperando = false

local function vistaVarita(padre: Instance)
	local vista = crear("ViewportFrame", {
		Size = UDim2.fromOffset(92, 92),
		Position = UDim2.fromOffset(10, 10),
		BackgroundColor3 = Color3.fromRGB(58, 48, 78),
		Ambient = Color3.fromRGB(170, 165, 180),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -1),
	}, padre)
	redondear(vista, 10)
	local herramienta = Instance.new("Tool")
	ModelosEquipo.aplicarVarita(herramienta)
	local modelo = Instance.new("Model")
	local visual = herramienta:FindFirstChild("VisualVarita")
	if visual then
		visual.Parent = modelo
	end
	modelo:PivotTo(CFrame.Angles(0, 0, math.rad(-32)) * CFrame.Angles(0, math.rad(78), 0))
	modelo.Parent = vista
	local camara = Instance.new("Camera")
	camara.FieldOfView = 30
	camara.Parent = vista
	vista.CurrentCamera = camara
	local cf, tam = modelo:GetBoundingBox()
	local d = (tam.Magnitude / 2) / math.tan(math.rad(15)) * 1.05
	camara.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, d), cf.Position)
end

local function crearTarjeta(orden: number, a: { [string]: any })
	local tarjeta = crear("Frame", {
		Name = "Articulo_" .. tostring(a.id),
		LayoutOrder = orden,
		Size = UDim2.new(1, 0, 0, 112),
		BackgroundColor3 = C_TARJETA,
		BorderSizePixel = 0,
	}, lista)
	redondear(tarjeta, 12)

	if a.id == "VaritaBurbujas" then
		vistaVarita(tarjeta)
	end

	crear("TextLabel", {
		Position = UDim2.fromOffset(116, 12),
		Size = UDim2.new(1, -290, 0, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = tostring(a.nombre),
		TextColor3 = C_TEXTO,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tarjeta)
	crear("TextLabel", {
		Position = UDim2.fromOffset(116, 38),
		Size = UDim2.new(1, -290, 0, 40),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = tostring(a.descripcion),
		TextColor3 = C_SUB,
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, tarjeta)
	crear("TextLabel", {
		Position = UDim2.fromOffset(116, 82),
		Size = UDim2.new(1, -290, 0, 20),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = string.format("Precio: %d Oro", a.precio or 0),
		TextColor3 = C_ORO,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tarjeta)

	local comprado = a.comprado == true
	local puede = a.puede == true
	local textoBoton = if comprado then "YA LA TIENES" elseif puede then "COMPRAR VARITA" else "ORO INSUFICIENTE"
	local boton = crear("TextButton", {
		Name = "Comprar",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(156, 52),
		BackgroundColor3 = if puede then Color3.fromRGB(110, 70, 170) else Color3.fromRGB(78, 76, 88),
		AutoButtonColor = puede,
		Font = Enum.Font.GothamBold,
		Text = textoBoton,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 13,
		TextWrapped = true,
	}, tarjeta)
	redondear(boton, 10)

	boton.Activated:Connect(function()
		if not puede or esperando then
			return
		end
		esperando = true
		boton.Text = "COMPRANDO..."
		ComprarAlquimista:FireServer(a.id)
		task.delay(3, function()
			esperando = false -- por si la respuesta no llega
		end)
	end)
end

local function pintar(datos: { [string]: any })
	for _, hijo in ipairs(lista:GetChildren()) do
		if hijo:IsA("Frame") then
			hijo:Destroy()
		end
	end
	lblOro.Text = "ORO: " .. tostring(datos.oro or 0)
	if type(datos.articulos) == "table" then
		for i, a in ipairs(datos.articulos) do
			crearTarjeta(i, a)
		end
	end
	if type(datos.mensaje) == "string" then
		lblMensaje.Text = datos.mensaje
		lblMensaje.TextColor3 = if datos.exito then C_OK else C_ERROR
	else
		lblMensaje.Text = ""
	end
end

local function cerrar()
	gui.Enabled = false
	esperando = false
end

btnCerrar.Activated:Connect(cerrar)

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if gui.Enabled and not procesado and input.KeyCode == Enum.KeyCode.Escape then
		cerrar()
	end
end)

local npcTienda: Instance? = nil

AbrirTiendaAlquimista.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	if not npcTienda or not npcTienda.Parent then
		local casa = workspace:FindFirstChild("CasaAlquimista")
		npcTienda = if casa then casa:FindFirstChild("NPC_Alquimista", true) else workspace:FindFirstChild("NPC_Alquimista")
	end
	esperando = false
	pintar(datos)
	gui.Enabled = true
end)

-- Cerrar si el jugador se aleja del NPC o muere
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
	local raiz = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local npc = npcTienda
	if not raiz or not hum or hum.Health <= 0 then
		cerrar()
	elseif npc and npc:IsA("Model") and (raiz.Position - npc:GetPivot().Position).Magnitude > ALCANCE_CIERRE then
		cerrar()
	end
end)
