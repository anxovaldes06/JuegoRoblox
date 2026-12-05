--!strict
-- DialogoNPC (2026-12-05): ventana de DIALOGO de los NPC con mision (Caballero Jinete, Mago Alfredo), aparte de su
-- tienda. Al hablar con el NPC el servidor manda AbrirDialogoNPC:
--   { id = "Jinete" | "Mago", npc, titulo, frase, objetivo, estado, boton }
-- La ventana (abajo en el centro, estilo madera de MedievalUI) muestra el nombre del NPC, el titulo de la mision
-- con su estado, la frase (escrita letra a letra; un clic la completa) y el objetivo. CONTINUAR envia
-- ContinuarDialogoNPC(id) y el servidor abre la tienda del NPC (MenuNPCs); la X cierra sin abrirla. Se cierra
-- sola si el jugador se aleja o muere. Teclado: [Enter] continua y [Esc] lo cierra.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Paleta = MedievalUI.Paleta
local Fuentes = MedievalUI.Fuentes

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.Enabled = false
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 23

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirDialogoNPC = Remotes:WaitForChild("AbrirDialogoNPC") :: RemoteEvent
local ContinuarDialogoNPC = Remotes:WaitForChild("ContinuarDialogoNPC") :: RemoteEvent

local DISTANCIA_CIERRE = 24 -- studs: lejos del sitio donde se abrio, la ventana se cierra
local VELOCIDAD_TEXTO = 70 -- letras por segundo

local COLOR_ESTADO: { [string]: Color3 } = {
	["NUEVA MISIÓN"] = Color3.fromRGB(70, 128, 186),
	["EN CURSO"] = Color3.fromRGB(70, 128, 186),
	["MISIÓN CUMPLIDA"] = Color3.fromRGB(76, 168, 92),
	["MISIÓN COMPLETADA"] = Color3.fromRGB(76, 168, 92),
	["BLOQUEADA"] = Color3.fromRGB(128, 62, 52),
}

--------------------------------------------------------------------------------
-- Construccion
--------------------------------------------------------------------------------

local panel = MedievalUI.panelMadera(gui, "Dialogo", UDim2.new(0.5, 0, 1, -24), UDim2.new(0.92, 0, 0, 200), Vector2.new(0.5, 1))
MedievalUI.limitarTamano(panel, nil, Vector2.new(720, 220))

local relleno = Instance.new("UIPadding")
relleno.PaddingLeft = UDim.new(0, 16)
relleno.PaddingRight = UDim.new(0, 16)
relleno.PaddingTop = UDim.new(0, 12)
relleno.PaddingBottom = UDim.new(0, 12)
relleno.Parent = panel

-- Placa con el nombre del NPC, sobresaliendo por arriba
local placa = Instance.new("Frame")
placa.Name = "Placa"
placa.AnchorPoint = Vector2.new(0, 1)
placa.Position = UDim2.new(0, 0, 0, -2)
placa.Size = UDim2.fromOffset(230, 34)
placa.BorderSizePixel = 0
placa.Parent = panel
MedievalUI.fondoMadera(placa, Color3.fromRGB(96, 70, 44), Paleta.MaderaMedia)
MedievalUI.redondear(placa, 0.3)
MedievalUI.borde(placa, Paleta.Oro, 1.8)
local lblNPC = MedievalUI.etiqueta(placa, "Nombre", "", UDim2.fromOffset(10, 4), UDim2.new(1, -20, 1, -8), Paleta.OroBrillante, Fuentes.Titulo)

local function texto(nombre: string, fuente: Font, tam: number, color: Color3, pos: UDim2, tamano: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.BackgroundTransparency = 1
	l.FontFace = fuente
	l.TextSize = tam
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.Position = pos
	l.Size = tamano
	l.TextStrokeColor3 = Paleta.Sombra
	l.TextStrokeTransparency = 0.75
	l.Parent = panel
	return l
end

local lblTitulo = texto("Titulo", Fuentes.Titulo, 17, Paleta.TextoClaro, UDim2.fromOffset(0, 6), UDim2.new(1, -170, 0, 22))
lblTitulo.TextTruncate = Enum.TextTruncate.AtEnd

-- Etiqueta de estado (NUEVA MISION, EN CURSO...)
local chip = Instance.new("TextLabel")
chip.Name = "Estado"
chip.AutomaticSize = Enum.AutomaticSize.X
chip.AnchorPoint = Vector2.new(1, 0)
chip.Position = UDim2.new(1, -46, 0, 7)
chip.Size = UDim2.fromOffset(0, 20)
chip.BackgroundTransparency = 0.15
chip.FontFace = Fuentes.Negrita
chip.TextSize = 11
chip.TextColor3 = Paleta.TextoClaro
chip.Parent = panel
MedievalUI.redondear(chip, 0.5)
do
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, 10)
	p.PaddingRight = UDim.new(0, 10)
	p.Parent = chip
end

-- X: cerrar sin abrir la tienda
-- (botonMedieval le da un minimo tactil de 44 x 44 px: se ancla a la esquina superior derecha)
local btnCerrar = MedievalUI.botonMedieval(panel, "Cerrar", "X", UDim2.new(1, 6, 0, -6), UDim2.fromOffset(36, 36), Paleta.RojoCerrar)
btnCerrar.AnchorPoint = Vector2.new(1, 0)

local lblFrase = texto("Frase", Fuentes.Cuerpo, 16, Paleta.Pergamino, UDim2.fromOffset(0, 36), UDim2.new(1, 0, 1, -100))
local lblObjetivo = texto("Objetivo", Fuentes.Negrita, 13, Paleta.Oro, UDim2.new(0, 0, 1, -50), UDim2.new(1, -190, 0, 44))
lblObjetivo.TextYAlignment = Enum.TextYAlignment.Center

local btnContinuar = MedievalUI.botonMedieval(panel, "Continuar", "CONTINUAR", UDim2.new(1, 0, 1, 0), UDim2.fromOffset(170, 44), Color3.fromRGB(126, 82, 36))
btnContinuar.AnchorPoint = Vector2.new(1, 1)
local bordeContinuar = btnContinuar:FindFirstChildOfClass("UIStroke")
MedievalUI.efectoHover(btnContinuar, bordeContinuar)

local escala = Instance.new("UIScale")
escala.Parent = panel

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------

local idActual: string? = nil
local textoCompleto = ""
local inicioTexto = 0
local origen: Vector3? = nil
local conexionPaso: RBXScriptConnection? = nil

local function cerrar()
	idActual = nil
	gui.Enabled = false
	if conexionPaso then
		conexionPaso:Disconnect()
		conexionPaso = nil
	end
end

local function textoTerminado(): boolean
	local total = utf8.len(textoCompleto) or #textoCompleto
	return lblFrase.MaxVisibleGraphemes < 0 or lblFrase.MaxVisibleGraphemes >= total
end

local function completarTexto()
	lblFrase.MaxVisibleGraphemes = -1
end

local function continuar()
	local id = idActual
	if not id then
		return
	end
	-- El primer toque completa la frase si aun se esta escribiendo
	if not textoTerminado() then
		completarTexto()
		return
	end
	cerrar()
	ContinuarDialogoNPC:FireServer(id)
end

btnContinuar.Activated:Connect(continuar)
btnCerrar.Activated:Connect(cerrar)
lblFrase.Active = true
lblFrase.InputBegan:Connect(function(entrada: InputObject)
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 or entrada.UserInputType == Enum.UserInputType.Touch then
		completarTexto()
	end
end)

UserInputService.InputBegan:Connect(function(entrada: InputObject, procesado: boolean)
	if not gui.Enabled or procesado then
		return
	end
	if entrada.KeyCode == Enum.KeyCode.Return or entrada.KeyCode == Enum.KeyCode.KeypadEnter then
		continuar()
	elseif entrada.KeyCode == Enum.KeyCode.Escape or entrada.KeyCode == Enum.KeyCode.ButtonB then
		cerrar()
	end
end)

local function raiz(): BasePart?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

AbrirDialogoNPC.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" or type(datos.id) ~= "string" then
		return
	end
	-- El dialogo va antes que la tienda: si habia un menu de NPC abierto, se cierra
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local menu = playerGui and playerGui:FindFirstChild("MenuNPCs")
	if menu and menu:IsA("ScreenGui") then
		menu.Enabled = false
	end

	idActual = datos.id
	lblNPC.Text = string.upper(tostring(datos.npc or ""))
	lblTitulo.Text = tostring(datos.titulo or "")
	textoCompleto = MedievalUI.sinTeclas(tostring(datos.frase or ""))
	lblFrase.Text = textoCompleto
	lblFrase.MaxVisibleGraphemes = 0
	inicioTexto = os.clock()
	lblObjetivo.Text = MedievalUI.sinTeclas(tostring(datos.objetivo or ""))
	local estado = tostring(datos.estado or "")
	chip.Text = estado
	chip.Visible = estado ~= ""
	chip.BackgroundColor3 = COLOR_ESTADO[estado] or Paleta.OroApagado
	btnContinuar.Text = MedievalUI.sinTeclas(tostring(datos.boton or "CONTINUAR") .. " [Enter]")
	local r = raiz()
	origen = if r then r.Position else nil

	-- Entrada con un pequeno rebote
	escala.Scale = 0.92
	gui.Enabled = true
	TweenService:Create(escala, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	if conexionPaso then
		conexionPaso:Disconnect()
	end
	conexionPaso = RunService.Heartbeat:Connect(function()
		-- Escritura letra a letra
		if lblFrase.MaxVisibleGraphemes >= 0 then
			local total = utf8.len(textoCompleto) or #textoCompleto
			local n = math.floor((os.clock() - inicioTexto) * VELOCIDAD_TEXTO)
			lblFrase.MaxVisibleGraphemes = if n >= total then -1 else n
		end
		-- Se cierra si el jugador se aleja o muere
		local rz = raiz()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not rz or not hum or hum.Health <= 0 or (origen and (rz.Position - origen).Magnitude > DISTANCIA_CIERRE) then
			cerrar()
		end
	end)
end)
