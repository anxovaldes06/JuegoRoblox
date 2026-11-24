--!strict
-- Panel de Rebirth (cliente).
--
-- El ScreenGui tiene ResetOnSpawn = false, asi que este LocalScript se ejecuta
-- una sola vez por sesion: al reaparecer no se reconstruye la interfaz ni se
-- acumulan conexiones a los RemoteEvents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SolicitarRebirth = Remotes:WaitForChild("SolicitarRebirth") :: RemoteEvent
local PedirEstadoRebirth = Remotes:WaitForChild("PedirEstadoRebirth") :: RemoteEvent
local EstadoRebirth = Remotes:WaitForChild("EstadoRebirth") :: RemoteEvent
local RebirthCompletado = Remotes:WaitForChild("RebirthCompletado") :: RemoteEvent

local gui = script.Parent :: ScreenGui

-- Extra: si por alguna razon el ScreenGui se clona dos veces, solo se construye
-- una interfaz.
if gui:GetAttribute("Construido") then
	return
end
gui:SetAttribute("Construido", true)

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local FONDO = Color3.fromRGB(22, 20, 26)
local DORADO = Color3.fromRGB(255, 206, 92)
local TEXTO = Color3.fromRGB(236, 232, 222)
local GRIS = Color3.fromRGB(160, 156, 170)
local VERDE = Color3.fromRGB(150, 230, 150)
local ROJO = Color3.fromRGB(255, 160, 140)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function redondear(inst: Instance, radio: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = inst
end

local function borde(inst: Instance, grosor: number, color: Color3?, transparencia: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = grosor
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = transparencia or 0.15
	s.Parent = inst
end

local function texto(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, fuente: Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = contenido
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = posicion
	l.Size = tamano
	l.Parent = padre
	return l
end

local function miles(n: number): string
	local s = tostring(math.max(0, math.floor(n)))
	local conComas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (string.gsub(conComas, "^,", ""))
end

--------------------------------------------------------------------------------
-- Estado local
--------------------------------------------------------------------------------

local datos = {
	rebirths = 0,
	coste = 1000,
	multiplicador = 1,
	oro = 0,
}

local confirmando = false
local tieneEstado = false

--------------------------------------------------------------------------------
-- Boton para abrir el panel
--------------------------------------------------------------------------------

local botonAbrir = Instance.new("TextButton")
botonAbrir.Name = "BotonRebirth"
botonAbrir.AnchorPoint = Vector2.new(1, 0)
botonAbrir.Position = UDim2.new(1, -18, 0, 62)
botonAbrir.Size = UDim2.fromOffset(104, 36)
botonAbrir.BackgroundColor3 = Color3.fromRGB(58, 44, 84)
botonAbrir.BackgroundTransparency = 0.05
botonAbrir.BorderSizePixel = 0
botonAbrir.Text = "REBIRTH 0"
botonAbrir.FontFace = FUENTE
botonAbrir.TextColor3 = DORADO
botonAbrir.TextScaled = true
botonAbrir.ZIndex = 25
botonAbrir.Parent = gui
redondear(botonAbrir, 10)
borde(botonAbrir, 2, Color3.fromRGB(150, 120, 220), 0.2)

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(300, 292)
panel.BackgroundColor3 = FONDO
panel.BackgroundTransparency = 0.06
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 25
panel.Parent = gui
redondear(panel, 12)
borde(panel, 2, Color3.fromRGB(150, 120, 220), 0.2)

local titulo = texto(panel, "RENACER", UDim2.fromOffset(16, 10), UDim2.new(1, -72, 0, 30), DORADO, FUENTE)

local botonCerrar = Instance.new("TextButton")
botonCerrar.Name = "Cerrar"
botonCerrar.AnchorPoint = Vector2.new(1, 0)
botonCerrar.Position = UDim2.new(1, -12, 0, 12)
botonCerrar.Size = UDim2.fromOffset(32, 28)
botonCerrar.BackgroundColor3 = Color3.fromRGB(214, 96, 84)
botonCerrar.BorderSizePixel = 0
botonCerrar.Text = "X"
botonCerrar.FontFace = FUENTE
botonCerrar.TextColor3 = Color3.fromRGB(255, 240, 235)
botonCerrar.TextScaled = true
botonCerrar.ZIndex = 26
botonCerrar.Parent = panel
redondear(botonCerrar, 7)
borde(botonCerrar, 2)

local lblRebirths = texto(panel, "REBIRTHS 0", UDim2.fromOffset(16, 48), UDim2.new(1, -32, 0, 24), TEXTO, FUENTE)
local lblMulti = texto(panel, "MULTIPLICADOR  x1.00", UDim2.fromOffset(16, 76), UDim2.new(1, -32, 0, 20), Color3.fromRGB(198, 184, 240), FUENTE_SUAVE)

local separador = Instance.new("Frame")
separador.BackgroundColor3 = Color3.fromRGB(70, 66, 82)
separador.BorderSizePixel = 0
separador.Position = UDim2.fromOffset(16, 106)
separador.Size = UDim2.new(1, -32, 0, 2)
separador.Parent = panel

local lblCoste = texto(panel, "COSTE: 1,000 ORO", UDim2.fromOffset(16, 116), UDim2.new(1, -32, 0, 22), DORADO, FUENTE)

local barraFondo = Instance.new("Frame")
barraFondo.BackgroundColor3 = Color3.fromRGB(48, 44, 56)
barraFondo.BorderSizePixel = 0
barraFondo.Position = UDim2.fromOffset(16, 144)
barraFondo.Size = UDim2.new(1, -32, 0, 12)
barraFondo.Parent = panel
redondear(barraFondo, 5)

local relleno = Instance.new("Frame")
relleno.Name = "Relleno"
relleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
relleno.BorderSizePixel = 0
relleno.Size = UDim2.fromScale(0, 1)
relleno.Parent = barraFondo
redondear(relleno, 5)
local gradiente = Instance.new("UIGradient")
gradiente.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(226, 148, 40))
gradiente.Rotation = 90
gradiente.Parent = relleno

local lblFalta = texto(panel, "Te faltan 1,000 de oro", UDim2.fromOffset(16, 160), UDim2.new(1, -32, 0, 18), GRIS, FUENTE_SUAVE)

local avisoPanel = texto(
	panel,
	"Se reinician Nivel, XP, Fuerza, mejoras y materiales.\nConservas el oro sobrante, las misiones, el pase y tus Rebirths.",
	UDim2.fromOffset(16, 182),
	UDim2.new(1, -32, 0, 56),
	GRIS,
	FUENTE_SUAVE
)
avisoPanel.TextWrapped = true
avisoPanel.TextYAlignment = Enum.TextYAlignment.Top

local botonRenacer = Instance.new("TextButton")
botonRenacer.Name = "Renacer"
botonRenacer.Position = UDim2.fromOffset(16, 244)
botonRenacer.Size = UDim2.new(1, -32, 0, 36)
botonRenacer.BackgroundColor3 = Color3.fromRGB(96, 92, 104)
botonRenacer.BorderSizePixel = 0
botonRenacer.Text = "RENACER"
botonRenacer.FontFace = FUENTE
botonRenacer.TextColor3 = TEXTO
botonRenacer.TextScaled = true
botonRenacer.ZIndex = 26
botonRenacer.Parent = panel
redondear(botonRenacer, 8)
borde(botonRenacer, 2)

--------------------------------------------------------------------------------
-- Banner de celebracion
--------------------------------------------------------------------------------

local banner = Instance.new("TextLabel")
banner.Name = "BannerRebirth"
banner.AnchorPoint = Vector2.new(0.5, 0.5)
banner.Position = UDim2.fromScale(0.5, 0.35)
banner.Size = UDim2.fromOffset(420, 90)
banner.BackgroundTransparency = 1
banner.FontFace = FUENTE
banner.Text = ""
banner.TextColor3 = DORADO
banner.TextScaled = true
banner.TextStrokeTransparency = 0
banner.TextStrokeColor3 = Color3.new(0, 0, 0)
banner.TextTransparency = 1
banner.ZIndex = 40
banner.Parent = gui

--------------------------------------------------------------------------------
-- Refresco de la interfaz
--------------------------------------------------------------------------------

local function refrescar()
	local precio = math.max(0, datos.coste)
	local alcanza = datos.oro >= precio
	local fraccion = if precio > 0 then math.clamp(datos.oro / precio, 0, 1) else 1

	botonAbrir.Text = "REBIRTH " .. datos.rebirths
	lblRebirths.Text = "REBIRTHS " .. datos.rebirths
	lblMulti.Text = string.format("MULTIPLICADOR  x%.2f", datos.multiplicador)
	lblCoste.Text = "COSTE: " .. miles(precio) .. " ORO"
	lblCoste.TextColor3 = if alcanza then VERDE else ROJO
	lblFalta.Text = if alcanza
		then "Listo para renacer"
		else "Te faltan " .. miles(precio - datos.oro) .. " de oro"
	lblFalta.TextColor3 = if alcanza then VERDE else GRIS

	TweenService:Create(relleno, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
		Size = UDim2.fromScale(fraccion, 1),
	}):Play()

	botonRenacer.BackgroundColor3 = if alcanza then DORADO else Color3.fromRGB(96, 92, 104)
	botonRenacer.TextColor3 = if alcanza then Color3.fromRGB(28, 22, 12) else TEXTO

	if not confirmando then
		botonRenacer.Text = if alcanza then "RENACER" else "FALTAN " .. miles(precio - datos.oro) .. " ORO"
	end
end

local function aplicarEstado(nuevo: any)
	if type(nuevo) ~= "table" then
		return
	end
	if type(nuevo.rebirths) == "number" then
		datos.rebirths = nuevo.rebirths
	end
	if type(nuevo.coste) == "number" then
		datos.coste = nuevo.coste
	end
	if type(nuevo.multiplicador) == "number" then
		datos.multiplicador = nuevo.multiplicador
	end
	if type(nuevo.oro) == "number" then
		datos.oro = nuevo.oro
	end
	tieneEstado = true
	if panel.Visible then
		refrescar()
	else
		botonAbrir.Text = "REBIRTH " .. datos.rebirths
	end
end

local function mostrarBanner(rebirths: number, mult: number)
	banner.Text = string.format("¡REBIRTH %d!\nMultiplicador x%.2f", rebirths, mult)
	banner.TextTransparency = 0
	banner.Size = UDim2.fromOffset(320, 70)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(460, 100),
	}):Play()
	task.delay(2.6, function()
		TweenService:Create(banner, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end

--------------------------------------------------------------------------------
-- Interaccion
--------------------------------------------------------------------------------

local function abrirPanel()
	panel.Visible = true
	if not tieneEstado then
		PedirEstadoRebirth:FireServer()
	end
	refrescar()
end

botonAbrir.Activated:Connect(function()
	if panel.Visible then
		panel.Visible = false
	else
		abrirPanel()
	end
end)

botonCerrar.Activated:Connect(function()
	panel.Visible = false
end)

botonRenacer.Activated:Connect(function()
	if not panel.Visible then
		return
	end
	if datos.oro < datos.coste then
		refrescar()
		return
	end

	if not confirmando then
		confirmando = true
		botonRenacer.Text = "¿SEGURO? OTRA VEZ"
		botonRenacer.BackgroundColor3 = Color3.fromRGB(214, 96, 84)
		botonRenacer.TextColor3 = Color3.fromRGB(255, 240, 235)
		task.delay(4, function()
			if confirmando then
				confirmando = false
				refrescar()
			end
		end)
		return
	end

	confirmando = false
	botonRenacer.Text = "PROCESANDO..."
	botonRenacer.BackgroundColor3 = Color3.fromRGB(96, 92, 104)
	botonRenacer.TextColor3 = TEXTO
	SolicitarRebirth:FireServer()

	-- Si el servidor rechaza la solicitud, el boton vuelve a su estado normal.
	task.delay(3, function()
		if panel.Visible and not confirmando then
			refrescar()
		end
	end)
end)

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

EstadoRebirth.OnClientEvent:Connect(aplicarEstado)

RebirthCompletado.OnClientEvent:Connect(function(nuevo: any)
	aplicarEstado(nuevo)
	confirmando = false
	panel.Visible = true
	refrescar()
	if type(nuevo) == "table" and type(nuevo.rebirths) == "number" then
		mostrarBanner(nuevo.rebirths, tonumber(nuevo.multiplicador) or 1)
	end
end)

--------------------------------------------------------------------------------
-- leaderstats y atributos (refresco inmediato entre respuestas del servidor)
--------------------------------------------------------------------------------

task.spawn(function()
	local stats = player:WaitForChild("leaderstats", 30)
	if not stats then
		return
	end

	local vOro = stats:WaitForChild("Oro", 10)
	if vOro and vOro:IsA("IntValue") then
		datos.oro = vOro.Value
		vOro.Changed:Connect(function()
			datos.oro = vOro.Value
			if panel.Visible then
				refrescar()
			end
		end)
	end

	local vRebirths = stats:WaitForChild("Rebirths", 30)
	if vRebirths and vRebirths:IsA("IntValue") then
		datos.rebirths = vRebirths.Value
		vRebirths.Changed:Connect(function()
			datos.rebirths = vRebirths.Value
			if panel.Visible then
				refrescar()
			else
				botonAbrir.Text = "REBIRTH " .. datos.rebirths
			end
		end)
	end

	local function desdeAtributos()
		local r = player:GetAttribute("Rebirths")
		local c = player:GetAttribute("CosteRebirth")
		local m = player:GetAttribute("MultiplicadorRebirth")
		if type(r) == "number" then
			datos.rebirths = r
		end
		if type(c) == "number" then
			datos.coste = c
		end
		if type(m) == "number" then
			datos.multiplicador = m
		end
		if type(r) == "number" and type(c) == "number" then
			tieneEstado = true
		end
		if panel.Visible then
			refrescar()
		end
	end

	desdeAtributos()
	for _, nombre in ipairs({ "Rebirths", "CosteRebirth", "MultiplicadorRebirth" }) do
		player:GetAttributeChangedSignal(nombre):Connect(desdeAtributos)
	end

	refrescar()
end)

refrescar()

-- Peticion inicial y un reintento por si el servidor aun no habia terminado.
task.delay(0.5, function()
	PedirEstadoRebirth:FireServer()
end)
task.delay(3, function()
	if not tieneEstado then
		PedirEstadoRebirth:FireServer()
	end
end)
