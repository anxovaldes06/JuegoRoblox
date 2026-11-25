--!strict
-- Hotbar personalizada de 3 ranuras (sustituye a la Backpack de Roblox):
--   [1] Espada        Tool "Espada"       equipar / desequipar (desequipada se enfunda en la cintura)
--   [2] Escudo        no es una Tool      mano <-> espalda (RemoteEvent AlternarEscudo; lo decide el servidor)
--   [3] Pipa de fumar Tool "PipaDeFumar"  se compra al Alquimista (100 de Oro); la ranura no aparece
--                                         hasta que la Tool esta en la Backpack o en el personaje
-- Teclas 1, 2, 3 (o clic / toque en la ranura; en mando: cruceta izquierda/arriba/derecha).
-- Las Tools se asignan a su ranura por el atributo "Ranura" (o por nombre si no lo tienen).
-- Tambien muestra el enfriamiento de la voltereta (Q), que publica el LocalScript Voltereta.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AlternarEscudo = Remotes:WaitForChild("AlternarEscudo") :: RemoteEvent
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

-- Desactivar la Backpack por defecto (puede fallar si el CoreGui aun no esta listo: se reintenta)
task.spawn(function()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			return
		end
		task.wait(0.25)
	end
end)

local C_FONDO = Color3.fromRGB(16, 18, 26)
local C_BORDE = Color3.fromRGB(64, 74, 102)
local C_ACTIVO = Color3.fromRGB(255, 208, 86)
local C_TEXTO = Color3.fromRGB(240, 244, 255)
local C_SUB = Color3.fromRGB(164, 176, 204)
local C_BLOQUEADO = Color3.fromRGB(110, 112, 124)
local FUENTE_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_MED = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)

local TAM = 74
local SEPARACION = 10

type Ranura = {
	indice: number,
	nombre: string,
	boton: TextButton,
	borde: UIStroke,
	vista: ViewportFrame,
	camara: Camera,
	estado: TextLabel,
	claveVista: string?,
}

local NOMBRES_TOOL: { [number]: string } = { [1] = "Espada", [3] = "PipaDeFumar" }

--------------------------------------------------------------------------------
-- UI
--------------------------------------------------------------------------------

local barra = Instance.new("Frame")
barra.Name = "Barra"
barra.AnchorPoint = Vector2.new(0.5, 1)
barra.Position = UDim2.new(0.5, 0, 1, -12)
barra.Size = UDim2.fromOffset(TAM * 3 + SEPARACION * 2, TAM)
barra.BackgroundTransparency = 1
barra.Parent = gui

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.Padding = UDim.new(0, SEPARACION)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = barra

local function texto(padre: Instance, txt: string, fuente: Font, color: Color3, tam: UDim2, pos: UDim2, alin: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = txt
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.Size = tam
	l.Position = pos
	l.TextXAlignment = alin or Enum.TextXAlignment.Center
	l.ZIndex = 3
	l.Parent = padre
	return l
end

local function crearRanura(indice: number, nombre: string): Ranura
	local boton = Instance.new("TextButton")
	boton.Name = "Ranura" .. indice
	boton.LayoutOrder = indice
	boton.Size = UDim2.fromOffset(TAM, TAM)
	boton.BackgroundColor3 = C_FONDO
	boton.BackgroundTransparency = 0.15
	boton.AutoButtonColor = true
	boton.Text = ""
	boton.Parent = barra
	local esquina = Instance.new("UICorner")
	esquina.CornerRadius = UDim.new(0, 12)
	esquina.Parent = boton
	local borde = Instance.new("UIStroke")
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Color = C_BORDE
	borde.Thickness = 2
	borde.Parent = boton

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista"
	vista.BackgroundTransparency = 1
	vista.Position = UDim2.fromOffset(6, 6)
	vista.Size = UDim2.new(1, -12, 1, -24)
	vista.Ambient = Color3.fromRGB(170, 170, 180)
	vista.LightColor = Color3.fromRGB(255, 245, 230)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.ZIndex = 2
	vista.Parent = boton
	local camara = Instance.new("Camera")
	camara.FieldOfView = 30
	camara.Parent = vista
	vista.CurrentCamera = camara

	texto(boton, tostring(indice), FUENTE_BOLD, C_ACTIVO, UDim2.fromOffset(16, 16), UDim2.fromOffset(6, 4), Enum.TextXAlignment.Left)
	texto(boton, nombre, FUENTE_MED, C_TEXTO, UDim2.new(1, -8, 0, 12), UDim2.new(0, 4, 1, -27))
	local estado = texto(boton, "", FUENTE_MED, C_SUB, UDim2.new(1, -8, 0, 10), UDim2.new(0, 4, 1, -14))

	return {
		indice = indice,
		nombre = nombre,
		boton = boton,
		borde = borde,
		vista = vista,
		camara = camara,
		estado = estado,
		claveVista = nil,
	}
end

local ranuras: { Ranura } = {
	crearRanura(1, "Espada"),
	crearRanura(2, "Escudo"),
	crearRanura(3, "Pipa"),
}

-- Indicador de la voltereta (Q) a la derecha de la barra (se recoloca en ajustarAncho)
local indicadorQ = Instance.new("Frame")
indicadorQ.Name = "Voltereta"
indicadorQ.AnchorPoint = Vector2.new(0, 1)
indicadorQ.Position = UDim2.new(0.5, (TAM * 3 + SEPARACION * 2) / 2 + 14, 1, -12)

-- La barra se centra segun las ranuras visibles (la 3 solo aparece con la pipa comprada)
local anchoActual = -1
local function ajustarAncho(visibles: number)
	local ancho = TAM * visibles + SEPARACION * math.max(0, visibles - 1)
	if ancho == anchoActual then
		return
	end
	anchoActual = ancho
	barra.Size = UDim2.fromOffset(ancho, TAM)
	indicadorQ.Position = UDim2.new(0.5, ancho / 2 + 14, 1, -12)
end
indicadorQ.Size = UDim2.fromOffset(48, 48)
indicadorQ.BackgroundColor3 = C_FONDO
indicadorQ.BackgroundTransparency = 0.15
indicadorQ.ClipsDescendants = true
indicadorQ.Parent = gui
local cq = Instance.new("UICorner")
cq.CornerRadius = UDim.new(0, 10)
cq.Parent = indicadorQ
local sq = Instance.new("UIStroke")
sq.Color = C_BORDE
sq.Thickness = 2
sq.Parent = indicadorQ
local veloQ = Instance.new("Frame")
veloQ.AnchorPoint = Vector2.new(0, 1)
veloQ.Position = UDim2.fromScale(0, 1)
veloQ.Size = UDim2.fromScale(1, 0)
veloQ.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
veloQ.BackgroundTransparency = 0.45
veloQ.BorderSizePixel = 0
veloQ.ZIndex = 4
veloQ.Parent = indicadorQ
texto(indicadorQ, "Q", FUENTE_BOLD, C_ACTIVO, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 6))
texto(indicadorQ, "RODAR", FUENTE_MED, C_SUB, UDim2.new(1, -6, 0, 10), UDim2.new(0, 3, 1, -16))

--------------------------------------------------------------------------------
-- Previsualizaciones 3D
--------------------------------------------------------------------------------

local function encuadrar(r: Ranura, modelo: Model, giro: CFrame)
	r.vista:ClearAllChildren()
	r.camara = Instance.new("Camera")
	r.camara.FieldOfView = 30
	r.camara.Parent = r.vista
	r.vista.CurrentCamera = r.camara
	modelo:PivotTo(giro)
	modelo.Parent = r.vista
	local cf, tam = modelo:GetBoundingBox()
	local radio = tam.Magnitude / 2
	local distancia = radio / math.tan(math.rad(r.camara.FieldOfView / 2)) * 1.05
	r.camara.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, distancia), cf.Position)
end

local function copiaVisual(tool: Tool, nombreVisual: string): Model?
	local handle = tool:FindFirstChild("Handle")
	local visual = tool:FindFirstChild(nombreVisual)
	if not handle or not visual then
		return nil
	end
	local m = Instance.new("Model")
	local v = visual:Clone()
	for _, d in ipairs(v:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
			d:Destroy()
		end
	end
	v.Parent = m
	return m
end

local function actualizarVista(r: Ranura, tool: Tool?)
	local clave: string
	if r.indice == 2 then
		local perfil = player:FindFirstChild("Perfil")
		local nv = perfil and perfil:FindFirstChild("NivelEscudo")
		clave = "escudo" .. tostring(if nv and nv:IsA("IntValue") then nv.Value else 1)
	elseif tool then
		clave = tool.Name .. tostring(tool:GetAttribute("NivelEspada") or "") .. "#" .. tostring(#tool:GetDescendants())
	else
		clave = "vacio" .. r.indice
	end
	if clave == r.claveVista then
		return
	end
	r.claveVista = clave

	if r.indice == 2 then
		local perfil = player:FindFirstChild("Perfil")
		local nv = perfil and perfil:FindFirstChild("NivelEscudo")
		local modelo = ModelosEquipo.construirEscudo(if nv and nv:IsA("IntValue") then nv.Value else 1)
		local resplandor = modelo:FindFirstChild("Resplandor")
		if resplandor then
			resplandor:Destroy()
		end
		encuadrar(r, modelo, CFrame.Angles(0, math.rad(200), 0))
	elseif r.indice == 1 then
		local modelo = if tool then copiaVisual(tool, "VisualEspada") else nil
		if modelo then
			encuadrar(r, modelo, CFrame.Angles(0, 0, math.rad(-45)))
		else
			r.vista:ClearAllChildren()
		end
	elseif r.indice == 3 then
		local modelo = if tool then copiaVisual(tool, "VisualPipa") else nil
		if modelo then
			encuadrar(r, modelo, CFrame.Angles(math.rad(-90), math.rad(-60), 0))
		else
			r.vista:ClearAllChildren()
		end
	end
end

--------------------------------------------------------------------------------
-- Logica
--------------------------------------------------------------------------------

local function toolDeRanura(indice: number): Tool?
	local char = player.Character
	local mochila = player:FindFirstChildOfClass("Backpack")
	for _, cont in ipairs({ char, mochila }) do
		if cont then
			for _, t in ipairs(cont:GetChildren()) do
				if t:IsA("Tool") then
					local r = t:GetAttribute("Ranura")
					if r == indice or (r == nil and t.Name == NOMBRES_TOOL[indice]) then
						return t
					end
				end
			end
		end
	end
	return nil
end

local function humanoide(): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local ultimoUso = 0

local function usarRanura(indice: number)
	local ahora = os.clock()
	if ahora - ultimoUso < 0.15 then
		return
	end
	ultimoUso = ahora
	local hum = humanoide()
	if not hum then
		return
	end
	if indice == 2 then
		AlternarEscudo:FireServer(player:GetAttribute("EscudoEnMano") == false)
		return
	end
	local tool = toolDeRanura(indice)
	if not tool then
		return -- ranura vacia (p. ej. la pipa aun no se ha comprado: la ranura 3 esta oculta)
	end
	if tool.Parent == player.Character then
		hum:UnequipTools()
	else
		hum:EquipTool(tool)
	end
end

for _, r in ipairs(ranuras) do
	r.boton.Activated:Connect(function()
		usarRanura(r.indice)
	end)
end

local TECLAS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.DPadLeft] = 1,
	[Enum.KeyCode.DPadUp] = 2,
	[Enum.KeyCode.DPadRight] = 3,
}

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if procesado then
		return -- escribiendo en el chat o en un TextBox
	end
	local indice = TECLAS[input.KeyCode]
	if indice then
		usarRanura(indice)
	end
end)

local function refrescar()
	local char = player.Character
	local visibles = 0
	for _, r in ipairs(ranuras) do
		local activo = false
		local textoEstado = ""
		local colorEstado = C_SUB
		local bloqueada = false
		local tool: Tool? = nil
		if r.indice == 2 then
			activo = player:GetAttribute("EscudoEnMano") ~= false
			textoEstado = if activo then "EN MANO" else "A LA ESPALDA"
		else
			tool = toolDeRanura(r.indice)
			if tool then
				activo = char ~= nil and tool.Parent == char
				textoEstado = if activo then "EQUIPADA" elseif r.indice == 1 then "ENFUNDADA" else "GUARDADA"
			else
				bloqueada = true
				textoEstado = "-"
				colorEstado = C_BLOQUEADO
			end
		end
		-- La pipa no aparece en la barra hasta que se compra
		local visible = not (r.indice == 3 and tool == nil)
		r.boton.Visible = visible
		if visible then
			visibles += 1
		end
		actualizarVista(r, tool)
		r.borde.Color = if activo then C_ACTIVO else C_BORDE
		r.borde.Thickness = if activo then 3 else 2
		r.vista.ImageColor3 = if bloqueada then Color3.fromRGB(40, 40, 48) else Color3.new(1, 1, 1)
		r.estado.Text = textoEstado
		r.estado.TextColor3 = if activo then C_ACTIVO else colorEstado
	end
	ajustarAncho(visibles)
end

-- Refresco ligero (10 veces por segundo) + enfriamiento de la voltereta cada frame
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado >= 0.1 then
		acumulado = 0
		refrescar()
	end
	local listaEn = player:GetAttribute("VolteretaListaEn")
	local total = player:GetAttribute("VolteretaCooldown")
	local resto = if type(listaEn) == "number" then listaEn - os.clock() else 0
	if resto > 0 and type(total) == "number" and total > 0 then
		veloQ.Size = UDim2.fromScale(1, math.clamp(resto / total, 0, 1))
		sq.Color = C_BORDE
	else
		veloQ.Size = UDim2.fromScale(1, 0)
		sq.Color = C_ACTIVO
	end
end)

refrescar()
