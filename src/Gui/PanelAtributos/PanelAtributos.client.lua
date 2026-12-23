--!strict
-- Panel de Atributos compacto: permite gastar 1 punto por nivel en Vida, Estamina, Defensa o Fuerza.
-- En movil el boton de acceso se escala y se recoloca con la columna del HUD (ControladorInputs.columnaHUD).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

if gui:GetAttribute("Construido") then
	return
end
gui:SetAttribute("Construido", true)
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GastarPuntoAtributo = Remotes:WaitForChild("GastarPuntoAtributo") :: RemoteEvent
local EstadoAtributos = Remotes:WaitForChild("EstadoAtributos") :: RemoteEvent

local FUENTE_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_MED = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)

-- Paleta medieval (2026-12-02), la misma que el HUD
local C_FONDO = Color3.fromRGB(32, 23, 17)
local C_TARJETA = Color3.fromRGB(52, 38, 28)
local C_BORDE = Color3.fromRGB(150, 116, 56)
local C_ORO = Color3.fromRGB(255, 208, 86)
local C_VERDE = Color3.fromRGB(96, 196, 112)
local C_TEXTO = Color3.fromRGB(246, 239, 224)
local C_SUB = Color3.fromRGB(198, 184, 158)

local function redondear(inst: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function borde(inst: Instance, color: Color3, grosor: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = grosor
	s.Parent = inst
end

local function crearTexto(parent: Instance, txt: string, fuente: Font, color: Color3, size: UDim2, pos: UDim2, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = txt
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.Size = size
	l.Position = pos
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 1
	l.Parent = parent
	return l
end

--------------------------------------------------------------------------------
-- Boton de acceso rapido en HUD (compacto 216x28 bajo PanelEstadisticas)
--------------------------------------------------------------------------------

local btnAbrir = Instance.new("TextButton")
btnAbrir.Name = "BotonAtributos"
btnAbrir.Position = UDim2.fromOffset(14, 194)
btnAbrir.Size = UDim2.fromOffset(216, 28)
btnAbrir.BackgroundColor3 = C_FONDO
btnAbrir.BackgroundTransparency = 0.1
btnAbrir.BorderSizePixel = 0
btnAbrir.FontFace = FUENTE_BOLD
btnAbrir.Text = "ATRIBUTOS (0 PUNTOS)"
btnAbrir.TextColor3 = C_TEXTO
btnAbrir.TextSize = 13 -- tamano fijo: con TextScaled el texto llenaba el boton y parecia desbordarse
btnAbrir.Parent = gui
redondear(btnAbrir, 9)
borde(btnAbrir, C_BORDE, 1.5)

-- (2026-12-04) Movil / tactil: misma columna compacta que HUDMisionNivel (ControladorInputs.columnaHUD), asi
-- el boton sigue justo debajo del panel de estadisticas y encima de las pociones sin pisarlos.
do
	local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
	local escala = Instance.new("UIScale")
	escala.Parent = btnAbrir
	local function colocar()
		local c = ControladorInputs.columnaHUD()
		escala.Scale = c.escala
		btnAbrir.Position = UDim2.fromOffset(c.x, c.yAtributos)
	end
	colocar()
	ControladorInputs.alCambiarPantalla(function()
		colocar()
	end)
end

--------------------------------------------------------------------------------
-- Ventana de Atributos (compacta 344x344)
--------------------------------------------------------------------------------

local ventana = Instance.new("Frame")
ventana.Name = "VentanaAtributos"
ventana.AnchorPoint = Vector2.new(0.5, 0.5)
ventana.Position = UDim2.fromScale(0.5, 0.5)
ventana.Size = UDim2.fromOffset(344, 344)
ventana.BackgroundColor3 = C_FONDO
ventana.BackgroundTransparency = 0.06
ventana.BorderSizePixel = 0
ventana.Visible = false
ventana.ZIndex = 25
ventana.Parent = gui
redondear(ventana, 12)
borde(ventana, C_ORO, 2)

crearTexto(ventana, "MEJORA DE ATRIBUTOS", FUENTE_BOLD, C_ORO, UDim2.new(1, -54, 0, 22), UDim2.fromOffset(14, 10))

local btnCerrar = Instance.new("TextButton")
btnCerrar.Position = UDim2.new(1, -38, 0, 10)
btnCerrar.Size = UDim2.fromOffset(26, 22)
btnCerrar.BackgroundColor3 = Color3.fromRGB(205, 74, 74)
btnCerrar.BorderSizePixel = 0
btnCerrar.FontFace = FUENTE_BOLD
btnCerrar.Text = "X"
btnCerrar.TextColor3 = Color3.new(1, 1, 1)
btnCerrar.TextScaled = true
btnCerrar.ZIndex = 26
btnCerrar.Parent = ventana
redondear(btnCerrar, 6)

local lblPuntos = crearTexto(ventana, "Puntos disponibles: 0 (1 por nivel)", FUENTE_MED, C_VERDE, UDim2.new(1, -28, 0, 18), UDim2.fromOffset(14, 38))

local botonesMas: { [string]: TextButton } = {}
local etiquetasValor: { [string]: TextLabel } = {}

local function crearFilaAtributo(yOffset: number, id: string, titulo: string, descripcion: string, colorTema: Color3)
	local fila = Instance.new("Frame")
	fila.Position = UDim2.fromOffset(14, yOffset)
	fila.Size = UDim2.new(1, -28, 0, 58)
	fila.BackgroundColor3 = C_TARJETA
	fila.BorderSizePixel = 0
	fila.ZIndex = 26
	fila.Parent = ventana
	redondear(fila, 9)
	borde(fila, C_BORDE, 1.2)

	crearTexto(fila, titulo, FUENTE_BOLD, colorTema, UDim2.new(0.65, 0, 0, 17), UDim2.fromOffset(10, 6))
	crearTexto(fila, descripcion, FUENTE_MED, C_SUB, UDim2.new(0.68, 0, 0, 13), UDim2.fromOffset(10, 25))
	local lblVal = crearTexto(fila, "Actual: 0", FUENTE_MED, C_TEXTO, UDim2.new(0.68, 0, 0, 14), UDim2.fromOffset(10, 40))
	etiquetasValor[id] = lblVal

	local btnMas = Instance.new("TextButton")
	btnMas.Position = UDim2.new(1, -74, 0.5, -16)
	btnMas.Size = UDim2.fromOffset(64, 32)
	btnMas.BackgroundColor3 = C_ORO
	btnMas.BorderSizePixel = 0
	btnMas.FontFace = FUENTE_BOLD
	btnMas.Text = "+1"
	btnMas.TextColor3 = Color3.fromRGB(28, 20, 8)
	btnMas.TextScaled = true
	btnMas.ZIndex = 27
	btnMas.Parent = fila
	redondear(btnMas, 7)
	botonesMas[id] = btnMas

	btnMas.Activated:Connect(function()
		GastarPuntoAtributo:FireServer(id)
	end)
end

crearFilaAtributo(64, "Vida", "VIDA", "+25 Salud maxima", Color3.fromRGB(236, 96, 102))
crearFilaAtributo(130, "Estamina", "ESTAMINA", "+10 Estamina maxima", Color3.fromRGB(92, 236, 152))
crearFilaAtributo(196, "Defensa", "DEFENSA", "+1 Defensa (+2% vida efectiva)", Color3.fromRGB(116, 184, 255))
crearFilaAtributo(262, "Fuerza", "FUERZA", "+3 Daño base en combate", Color3.fromRGB(255, 134, 114))

--------------------------------------------------------------------------------
-- Actualizacion de estado
--------------------------------------------------------------------------------

local function actualizarUI(puntos: number, fuerza: number, estamina: number, estaminaMax: number, vida: number, vidaMax: number, defensa: number)
	lblPuntos.Text = string.format("Puntos disponibles: %d (1 por nivel)", puntos)
	lblPuntos.TextColor3 = if puntos > 0 then C_VERDE else C_SUB

	if puntos > 0 then
		btnAbrir.Text = string.format("ATRIBUTOS (+%d DISPONIBLE)", puntos)
		btnAbrir.TextColor3 = C_ORO
		btnAbrir.BackgroundColor3 = Color3.fromRGB(36, 32, 22)
	else
		btnAbrir.Text = "ATRIBUTOS (0 PUNTOS)"
		btnAbrir.TextColor3 = C_TEXTO
		btnAbrir.BackgroundColor3 = C_FONDO
	end

	etiquetasValor.Vida.Text = string.format("Nivel %d (%d Salud max)", vida, vidaMax)
	etiquetasValor.Estamina.Text = string.format("Nivel %d (%d Estamina max)", estamina, estaminaMax)
	-- La armadura equipada (A1..A3) suma aparte: no se gasta con puntos
	local extra = player:GetAttribute("DefensaArmadura")
	local armadura = if type(extra) == "number" then extra else 0
	etiquetasValor.Defensa.Text = if armadura > 0
		then string.format("Defensa actual: %d (+%d armadura)", defensa, armadura)
		else string.format("Defensa actual: %d", defensa)
	etiquetasValor.Fuerza.Text = string.format("Fuerza actual: %d", fuerza)

	for _, btn in pairs(botonesMas) do
		btn.Active = puntos > 0
		btn.BackgroundColor3 = if puntos > 0 then C_ORO else Color3.fromRGB(72, 76, 92)
		btn.TextColor3 = if puntos > 0 then Color3.fromRGB(28, 20, 8) else C_SUB
	end
end

btnAbrir.Activated:Connect(function()
	ventana.Visible = not ventana.Visible
end)

btnCerrar.Activated:Connect(function()
	ventana.Visible = false
end)

EstadoAtributos.OnClientEvent:Connect(function(datos)
	if type(datos) ~= "table" then
		return
	end
	actualizarUI(
		datos.puntos or 0,
		datos.fuerza or 10,
		datos.estamina or 1,
		datos.estaminaMax or 110,
		datos.vida or 1,
		datos.vidaMax or 100,
		datos.defensa or 1
	)
end)

task.spawn(function()
	local stats = player:WaitForChild("leaderstats", 15)
	local perfil = player:WaitForChild("Perfil", 15)
	if not stats or not perfil then
		return
	end

	local vFuerza = stats:WaitForChild("Fuerza") :: IntValue
	local vNivel = stats:WaitForChild("Nivel") :: IntValue
	local vPuntos = perfil:WaitForChild("PuntosAtributo") :: IntValue
	local vEst = perfil:WaitForChild("Estamina") :: IntValue
	local vVida = perfil:WaitForChild("Vida") :: IntValue
	local vDef = perfil:WaitForChild("Defensa") :: IntValue

	local function refrescarLocal()
		actualizarUI(
			vPuntos.Value,
			vFuerza.Value,
			vEst.Value,
			Progresion.estaminaMaxima(vEst.Value),
			vVida.Value,
			Progresion.vidaMaxima(vNivel.Value, vVida.Value),
			vDef.Value
		)
	end

	refrescarLocal()
	vPuntos.Changed:Connect(refrescarLocal)
	vFuerza.Changed:Connect(refrescarLocal)
	vEst.Changed:Connect(refrescarLocal)
	vVida.Changed:Connect(refrescarLocal)
	vDef.Changed:Connect(refrescarLocal)
	vNivel.Changed:Connect(refrescarLocal)
	player:GetAttributeChangedSignal("DefensaArmadura"):Connect(refrescarLocal)
end)