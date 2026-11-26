--!strict
-- Hotbar (StarterGui.Hotbar.Hotbar)
-- Barra rápida inferior de 5 huecos centrada, adaptable a PC y Móvil/Tablet:
--   [1] Espada (equipada por defecto al aparecer)
--   [2] Escudo (equipado por defecto al aparecer)
--   [3, 4, 5] Vacíos y asignables desde el Inventario
--   [Ranura Oculta] Reservada exclusivamente para "Pipa" (PipaDeFumar); no visible hasta desbloquearse.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AlternarEscudo = Remotes:WaitForChild("AlternarEscudo") :: RemoteEvent

MedievalUI.prepararScreenGui(gui, 10)
ControladorInputs.iniciar()

local esTactil = MedievalUI.esTactil()

-- ============================================================================
-- PUNTOS DE CONEXIÓN / HOOKS PARA TUS SISTEMAS ACTUALES
-- ============================================================================
local HotbarHooks = {
	-- Se ejecuta al equipar o enfundar la Espada (Hueco 1)
	AlCambiarEspada = function(_equipada: boolean, _tool: Tool?)
		-- [CONEXIÓN SISTEMA ACTUAL]: Si tu sistema de espada requiere lógica adicional, añádela aquí.
	end,
	-- Se ejecuta al alternar el Escudo (Hueco 2)
	AlCambiarEscudo = function(_enMano: boolean)
		-- [CONEXIÓN SISTEMA ACTUAL]: Ya dispara Remotes.AlternarEscudo por defecto.
	end,
}

-- ============================================================================
-- ESTADO INTERNO DE RANURAS (5 VISIBLES + 1 OCULTA PARA PIPA)
-- ============================================================================
-- Ranuras 3, 4 y 5 guardan el nombre del objeto/Tool asignado desde el Inventario
local asignacionesHotbar: { [number]: string? } = {
	[3] = nil,
	[4] = nil,
	[5] = nil,
}

-- Ranura oculta reservada exclusivamente para la Pipa
local ranuraOcultaPipa = {
	idTool = "PipaDeFumar",
	desbloqueada = false,
}

-- Expone API global en Shared/Player para que el Inventario o futuros scripts la consulten
local apiFolder = player:FindFirstChild("HotbarData") or Instance.new("Folder")
apiFolder.Name = "HotbarData"
apiFolder.Parent = player

local function sincronizarAtributosHotbar()
	for idx = 3, 5 do
		apiFolder:SetAttribute("Hueco" .. idx, asignacionesHotbar[idx] or "")
	end
	apiFolder:SetAttribute("PipaDesbloqueada", ranuraOcultaPipa.desbloqueada)
end
sincronizarAtributosHotbar()

apiFolder.AttributeChanged:Connect(function(attr: string)
	if attr == "PipaDesbloqueada" then
		ranuraOcultaPipa.desbloqueada = apiFolder:GetAttribute("PipaDesbloqueada") == true
	else
		local num = tonumber(string.match(attr, "^Hueco(%d)$"))
		if num and num >= 3 and num <= 5 then
			local val = apiFolder:GetAttribute(attr)
			asignacionesHotbar[num] = if type(val) == "string" and val ~= "" then val else nil
		end
	end
end)

-- ============================================================================
-- CONSTRUCCIÓN DE INTERFAZ RESPONSIVA (100% SCALE + ZONAS SEGURAS MÓVIL)
-- ============================================================================
-- Centrada abajo, dejando libres las esquinas inferiores izquierda (joystick) y derecha (salto/rodar)
local contenedorBarra = Instance.new("Frame")
contenedorBarra.Name = "BarraHotbar"
contenedorBarra.AnchorPoint = Vector2.new(0.5, 1)
contenedorBarra.Position = UDim2.fromScale(0.5, 0.975)
contenedorBarra.Size = UDim2.fromScale(0.36, 0.095)
contenedorBarra.BackgroundTransparency = 1
contenedorBarra.Parent = gui

MedievalUI.limitarTamano(contenedorBarra, Vector2.new(250, 52), Vector2.new(470, 86))

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.Padding = UDim.new(0.02, 0)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = contenedorBarra

type RanuraUI = {
	indice: number,
	boton: TextButton,
	borde: UIStroke,
	lblTecla: TextLabel,
	lblNombre: TextLabel,
	lblEstado: TextLabel,
	vista: ViewportFrame,
	claveVista: string?,
}

local ranurasUI: { RanuraUI } = {}

local function crearRanuraUI(indice: number): RanuraUI
	local boton = Instance.new("TextButton")
	boton.Name = "Hueco_" .. indice
	boton.LayoutOrder = indice
	boton.Size = UDim2.fromScale(0.18, 1)
	boton.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
	boton.BackgroundTransparency = 0.1
	boton.BorderSizePixel = 0
	boton.Text = ""
	boton.AutoButtonColor = true
	boton.Parent = contenedorBarra

	MedievalUI.aspecto(boton, 1)
	MedievalUI.redondear(boton, 0.16)
	MedievalUI.limitarTamano(boton, Vector2.new(44, 44), Vector2.new(84, 84))
	local borde = MedievalUI.borde(boton, MedievalUI.Paleta.OroApagado, 2)

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.BackgroundTransparency = 1
	vista.Position = UDim2.fromScale(0.1, 0.12)
	vista.Size = UDim2.fromScale(0.8, 0.62)
	vista.Ambient = Color3.fromRGB(185, 180, 175)
	vista.LightColor = Color3.fromRGB(255, 244, 224)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.ZIndex = 2
	vista.Parent = boton

	-- Indicador de tecla (solo visible en PC)
	local lblTecla = MedievalUI.etiqueta(
		boton,
		"Tecla",
		"[" .. tostring(indice) .. "]",
		UDim2.fromScale(0.08, 0.05),
		UDim2.fromScale(0.36, 0.22),
		MedievalUI.Paleta.OroBrillante,
		MedievalUI.Fuentes.Negrita,
		Enum.TextXAlignment.Left
	)
	lblTecla.ZIndex = 3
	lblTecla.Visible = not esTactil

	local lblNombre = MedievalUI.etiqueta(
		boton,
		"Nombre",
		"",
		UDim2.fromScale(0.06, 0.64),
		UDim2.fromScale(0.88, 0.18),
		MedievalUI.Paleta.TextoClaro,
		MedievalUI.Fuentes.Cuerpo,
		Enum.TextXAlignment.Center
	)
	lblNombre.ZIndex = 3

	local lblEstado = MedievalUI.etiqueta(
		boton,
		"Estado",
		"",
		UDim2.fromScale(0.06, 0.81),
		UDim2.fromScale(0.88, 0.14),
		MedievalUI.Paleta.TextoSecundario,
		MedievalUI.Fuentes.Cuerpo,
		Enum.TextXAlignment.Center
	)
	lblEstado.ZIndex = 3

	return {
		indice = indice,
		boton = boton,
		borde = borde,
		lblTecla = lblTecla,
		lblNombre = lblNombre,
		lblEstado = lblEstado,
		vista = vista,
		claveVista = nil,
	}
end

for i = 1, 5 do
	ranurasUI[i] = crearRanuraUI(i)
end

-- Indicador compacto de Voltereta (Q) a la derecha de la hotbar (en PC)
local indicadorRodar = Instance.new("Frame")
indicadorRodar.Name = "IndicadorVoltereta"
indicadorRodar.AnchorPoint = Vector2.new(0, 1)
indicadorRodar.Position = UDim2.fromScale(0.695, 0.975)
indicadorRodar.Size = UDim2.fromScale(0.045, 0.068)
indicadorRodar.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
indicadorRodar.BackgroundTransparency = 0.1
indicadorRodar.ClipsDescendants = true
indicadorRodar.Visible = not esTactil -- En móvil CAS ya muestra el botón táctil "Rodar"
indicadorRodar.Parent = gui
MedievalUI.aspecto(indicadorRodar, 1)
MedievalUI.redondear(indicadorRodar, 0.18)
local bordeRodar = MedievalUI.borde(indicadorRodar, MedievalUI.Paleta.Oro, 1.8)

local veloRodar = Instance.new("Frame")
veloRodar.AnchorPoint = Vector2.new(0, 1)
veloRodar.Position = UDim2.fromScale(0, 1)
veloRodar.Size = UDim2.fromScale(1, 0)
veloRodar.BackgroundColor3 = Color3.new(0, 0, 0)
veloRodar.BackgroundTransparency = 0.45
veloRodar.BorderSizePixel = 0
veloRodar.ZIndex = 3
veloRodar.Parent = indicadorRodar

MedievalUI.etiqueta(indicadorRodar, "TeclaQ", "[Q]", UDim2.fromScale(0.1, 0.12), UDim2.fromScale(0.8, 0.4), MedievalUI.Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
MedievalUI.etiqueta(indicadorRodar, "SubQ", "RODAR", UDim2.fromScale(0.08, 0.56), UDim2.fromScale(0.84, 0.3), MedievalUI.Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)

-- ============================================================================
-- PREVISUALIZACIÓN 3D EN VIEWPORTFRAME
-- ============================================================================
local function encuadrarModelo(r: RanuraUI, modelo: Model, giro: CFrame)
	r.vista:ClearAllChildren()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = r.vista
	r.vista.CurrentCamera = cam

	modelo:PivotTo(giro)
	modelo.Parent = r.vista
	local cf, tam = modelo:GetBoundingBox()
	local radio = tam.Magnitude / 2
	local distancia = radio / math.tan(math.rad(cam.FieldOfView / 2)) * 1.1
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, distancia), cf.Position)
end

local function clonarVisualTool(tool: Tool): Model?
	local visual = tool:FindFirstChild("VisualEspada")
		or tool:FindFirstChild("VisualPipa")
		or tool:FindFirstChild("Handle")
	if not visual then
		return nil
	end
	local modelo = Instance.new("Model")
	local copia = visual:Clone()
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
			d:Destroy()
		end
	end
	copia.Parent = modelo
	return modelo
end

local function obtenerGiroPreview(nombreTool: string, indice: number?): CFrame
	if indice == 1 or nombreTool == "Espada" then
		return CFrame.Angles(0, 0, math.rad(-45))
	elseif nombreTool == "PipaDeFumar" then
		-- Perfil lateral recto en diagonal (similar a la espada)
		return CFrame.Angles(math.rad(-90), math.rad(-90), math.rad(-45))
	end
	return CFrame.Angles(0, math.rad(35), 0)
end

local function actualizarVistaRanura(r: RanuraUI, tool: Tool?)
	local clave: string
	if r.indice == 2 then
		local perfil = player:FindFirstChild("Perfil")
		local nv = perfil and perfil:FindFirstChild("NivelEscudo")
		clave = "escudo_" .. tostring(if nv and nv:IsA("IntValue") then nv.Value else 1)
	elseif tool then
		clave = tool.Name .. "_" .. tostring(tool:GetAttribute("NivelEspada") or 1)
	else
		clave = "vacio_" .. r.indice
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
		encuadrarModelo(r, modelo, CFrame.Angles(0, math.rad(200), 0))
	elseif tool then
		local modelo = clonarVisualTool(tool)
		if modelo then
			encuadrarModelo(r, modelo, obtenerGiroPreview(tool.Name, r.indice))
		else
			r.vista:ClearAllChildren()
		end
	else
		r.vista:ClearAllChildren()
	end
end

-- ============================================================================
-- BÚSQUEDA DE TOOLS Y EQUIPAMIENTO INICIAL
-- ============================================================================
local function buscarToolPorNombre(nombreTool: string): Tool?
	local char = player.Character
	local mochila = player:FindFirstChildOfClass("Backpack")
	for _, contenedor in ipairs({ char, mochila }) do
		if contenedor then
			local encontrada = contenedor:FindFirstChild(nombreTool)
			if encontrada and encontrada:IsA("Tool") then
				return encontrada
			end
		end
	end
	return nil
end

local function obtenerHumanoid(): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local pipaAutoAsignada = false

local function asignarAPrimerHuecoLibre(nombreTool: string)
	for idx = 3, 5 do
		if asignacionesHotbar[idx] == nombreTool then
			return -- Ya está en la hotbar
		end
	end
	for idx = 3, 5 do
		if not asignacionesHotbar[idx] then
			asignacionesHotbar[idx] = nombreTool
			sincronizarAtributosHotbar()
			return
		end
	end
end

-- La pipa solo se desbloquea al comprarla (Perfil.TienePipa) o si ya está en la mochila.
local function actualizarDesbloqueoPipa()
	local perfil = player:FindFirstChild("Perfil")
	local tienePipa = perfil and perfil:FindFirstChild("TienePipa")
	local desbloqueada = (tienePipa and tienePipa:IsA("IntValue") and tienePipa.Value >= 1)
		or buscarToolPorNombre("PipaDeFumar") ~= nil

	if ranuraOcultaPipa.desbloqueada ~= desbloqueada then
		ranuraOcultaPipa.desbloqueada = desbloqueada
		sincronizarAtributosHotbar()
	end

	-- Al obtenerla por primera vez, pasa directamente al Hueco 3 (o primer hueco libre)
	if desbloqueada and not pipaAutoAsignada and buscarToolPorNombre("PipaDeFumar") ~= nil then
		pipaAutoAsignada = true
		asignarAPrimerHuecoLibre("PipaDeFumar")
	end
end

-- Equipar Espada (Hueco 1) y Escudo (Hueco 2) por defecto al aparecer
local function equiparEquipoInicial(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	task.wait(0.15)
	-- Hueco 1: Espada equipada por defecto
	local espada = buscarToolPorNombre("Espada")
	if espada and espada.Parent ~= char then
		hum:EquipTool(espada)
		HotbarHooks.AlCambiarEspada(true, espada)
	end
	-- Hueco 2: Escudo activo por defecto
	if player:GetAttribute("EscudoEnMano") == false then
		AlternarEscudo:FireServer(true)
	end
	HotbarHooks.AlCambiarEscudo(true)
end

if player.Character then
	task.spawn(equiparEquipoInicial, player.Character)
end
player.CharacterAdded:Connect(equiparEquipoInicial)

-- ============================================================================
-- ACTIVACIÓN DE HUECOS (TECLADO 1-5 Y TOQUE DIRECTO)
-- ============================================================================
local ultimoUso = 0

local function activarHueco(indice: number)
	local ahora = os.clock()
	if ahora - ultimoUso < 0.14 then
		return
	end
	ultimoUso = ahora

	local hum = obtenerHumanoid()
	if not hum then
		return
	end

	-- HUECO 1: ESPADA
	if indice == 1 then
		local espada = buscarToolPorNombre("Espada")
		if not espada then
			return
		end
		if espada.Parent == player.Character then
			hum:UnequipTools()
			HotbarHooks.AlCambiarEspada(false, espada)
		else
			hum:EquipTool(espada)
			HotbarHooks.AlCambiarEspada(true, espada)
		end
		return
	end

	-- HUECO 2: ESCUDO
	if indice == 2 then
		local nuevoEstado = player:GetAttribute("EscudoEnMano") == false
		AlternarEscudo:FireServer(nuevoEstado)
		HotbarHooks.AlCambiarEscudo(nuevoEstado)
		return
	end

	-- HUECOS 3, 4 y 5: OBJETOS ASIGNADOS DESDE EL INVENTARIO
	local nombreAsignado = asignacionesHotbar[indice]
	if not nombreAsignado then
		return
	end

	local tool = buscarToolPorNombre(nombreAsignado)
	if tool then
		if tool.Parent == player.Character then
			hum:UnequipTools()
		else
			hum:EquipTool(tool)
		end
	end
end

-- Vincular clics/toques en botones y teclas [1..5] en ControladorInputs
local TECLAS_RANURA: { [number]: { Enum.KeyCode } } = {
	[1] = { Enum.KeyCode.One, Enum.KeyCode.KeypadOne },
	[2] = { Enum.KeyCode.Two, Enum.KeyCode.KeypadTwo },
	[3] = { Enum.KeyCode.Three, Enum.KeyCode.KeypadThree },
	[4] = { Enum.KeyCode.Four, Enum.KeyCode.KeypadFour },
	[5] = { Enum.KeyCode.Five, Enum.KeyCode.KeypadFive },
}

for i = 1, 5 do
	ranurasUI[i].boton.Activated:Connect(function()
		activarHueco(i)
	end)
	ControladorInputs.vincularAccion("HotbarHueco_" .. i, TECLAS_RANURA[i], function()
		activarHueco(i)
	end)
end

-- ============================================================================
-- ACTUALIZACIÓN VISUAL PERIÓDICA
-- ============================================================================
local function refrescarHotbar()
	actualizarDesbloqueoPipa()
	local char = player.Character

	for i = 1, 5 do
		local r = ranurasUI[i]
		local activo = false
		local nombre = "Vacío"
		local estado = ""
		local tool: Tool? = nil

		if i == 1 then
			tool = buscarToolPorNombre("Espada")
			nombre = "Espada"
			if tool then
				activo = (char ~= nil and tool.Parent == char)
				estado = if activo then "EQUIPADA" else "ENFUNDADA"
			else
				estado = "-"
			end
		elseif i == 2 then
			nombre = "Escudo"
			activo = player:GetAttribute("EscudoEnMano") ~= false
			estado = if activo then "EN MANO" else "ESPALDA"
		else
			local asignado = asignacionesHotbar[i]
			if asignado then
				tool = buscarToolPorNombre(asignado)
				nombre = asignado
				if tool then
					activo = (char ~= nil and tool.Parent == char)
					estado = if activo then "EN USO" else "LISTO"
				else
					-- El objeto ya no está en el inventario (consumido)
					asignacionesHotbar[i] = nil
					sincronizarAtributosHotbar()
					nombre = "Vacío"
				end
			end
		end

		r.lblNombre.Text = nombre
		r.lblEstado.Text = estado
		r.borde.Color = if activo then MedievalUI.Paleta.OroBrillante else MedievalUI.Paleta.OroApagado
		r.borde.Thickness = if activo then 2.8 else 1.8
		r.lblEstado.TextColor3 = if activo then MedievalUI.Paleta.OroBrillante else MedievalUI.Paleta.TextoSecundario
		actualizarVistaRanura(r, tool)
	end
end

local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado >= 0.1 then
		acumulado = 0
		refrescarHotbar()
	end

	-- Sincronizar indicador visual de Voltereta (Q)
	if indicadorRodar.Visible then
		local listaEn = player:GetAttribute("VolteretaListaEn")
		local total = player:GetAttribute("VolteretaCooldown")
		local resto = if type(listaEn) == "number" then listaEn - os.clock() else 0
		if resto > 0 and type(total) == "number" and total > 0 then
			veloRodar.Size = UDim2.fromScale(1, math.clamp(resto / total, 0, 1))
			bordeRodar.Color = MedievalUI.Paleta.OroApagado
		else
			veloRodar.Size = UDim2.fromScale(1, 0)
			bordeRodar.Color = MedievalUI.Paleta.OroBrillante
		end
	end
end)

refrescarHotbar()