--!strict
-- Hotbar (StarterGui.Hotbar.Hotbar)
-- Barra rápida inferior de 5 huecos centrada, adaptable a PC y Móvil/Tablet:
--   [1] ARMA PRINCIPAL: lo que haya en el hueco 1 del inventario (Espada, Maza...; por defecto la Espada).
--       Se lleva en la mano y al pulsar [1] se equipa o se guarda.
--   [2] ESCUDO: lo que haya en el hueco 2 (por defecto el escudo heráldico); alterna mano/espalda.
--   [3, 4, 5] Objetos colocados desde el Inventario. Su contenido lo decide el servidor
--             (SistemaInventario) y llega en los atributos H1..H5 de Player.InventarioDatos.
-- Con el Inventario abierto la barra se dibuja por encima de su velo y sus huecos son destinos de
-- arrastre: los clics/toques los gestiona el Inventario (no equipan) y los huecos 1-2 se marcan ARMA/ESCUDO.
-- (2026-12-04) Movil: en pantalla tactil no se ven los atajos de teclado ([1]..[5], [Q]); en telefono la
-- barra es mas pequena (ranuras de 44-56 px) y sin el texto de estado (el borde dorado ya dice si esta en
-- uso). Se recoloca al girar el movil o cambiar de dispositivo (ControladorInputs.alCambiarPantalla). El
-- escudo, la voltereta, el ataque y la montura tienen sus botones tactiles en el arco de la derecha.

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

local ORDEN_NORMAL = 10
local ORDEN_CON_INVENTARIO = 25 -- por encima del Inventario (20) para poder soltar objetos en la barra

MedievalUI.prepararScreenGui(gui, ORDEN_NORMAL)
ControladorInputs.iniciar()

local esTactil = MedievalUI.esTactil()

-- ============================================================================
-- PUNTOS DE CONEXIÓN / HOOKS PARA TUS SISTEMAS ACTUALES
-- ============================================================================
local HotbarHooks = {
	-- Se ejecuta al equipar o enfundar el arma del hueco 1 (Espada, Maza...)
	AlCambiarEspada = function(_equipada: boolean, _tool: Tool?) end,
	-- Se ejecuta al alternar el Escudo (Hueco 2)
	AlCambiarEscudo = function(_enMano: boolean) end,
}

-- ============================================================================
-- ESTADO DE LOS HUECOS 3-5 (AUTORIDAD: SERVIDOR)
-- ============================================================================
local datosInventario: Folder? = nil
task.spawn(function()
	local carpeta = player:WaitForChild("InventarioDatos", 30)
	if carpeta and carpeta:IsA("Folder") then
		datosInventario = carpeta
	end
end)

local function objetoEnHueco(indice: number): string?
	local carpeta = datosInventario
	if not carpeta then
		return nil
	end
	local valor = carpeta:GetAttribute("H" .. indice)
	return if type(valor) == "string" and valor ~= "" then valor else nil
end

local function inventarioAbierto(): boolean
	return ControladorInputs.obtenerVentanaActiva() == "Inventario"
end

-- Nombre del objeto de un hueco de la barra. Los huecos 1 y 2 siempre tienen algo: si el servidor aun no
-- publico su atributo (recien aparecido) se usan los valores por defecto.
local function nombreEnHueco(indice: number): string?
	local valor = objetoEnHueco(indice)
	if valor then
		return valor
	end
	if indice == 1 then
		return "Espada"
	elseif indice == 2 then
		return "Escudo"
	end
	return nil
end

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

local limiteBarra = MedievalUI.limitarTamano(contenedorBarra, Vector2.new(250, 52), Vector2.new(470, 86))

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
	boton:SetAttribute("HuecoHotbar", indice)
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
	vista.Active = false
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
	-- Tamano fijo: con TextScaled, un nombre largo ("Poción de Curación") se encogia hasta 4 px en
	-- ranuras pequenas. Asi se mantiene legible y se recorta con puntos suspensivos si no cabe.
	lblNombre.TextScaled = false
	lblNombre.TextSize = if esTactil then 10 else 12
	lblNombre.TextTruncate = Enum.TextTruncate.AtEnd
	MedievalUI.textoLegible(lblNombre)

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
	lblEstado.TextScaled = false
	lblEstado.TextSize = 10
	MedievalUI.textoLegible(lblEstado)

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

-- Tamano segun la pantalla: en telefono la barra (y sus ranuras) es mas pequena y sin textos de estado
local function aplicarDisposicion()
	local movil = ControladorInputs.esMovil()
	local tactil = ControladorInputs.esTactil()
	if movil then
		contenedorBarra.Size = UDim2.fromScale(0.3, 0.12)
		limiteBarra.MinSize = Vector2.new(220, 44)
		limiteBarra.MaxSize = Vector2.new(300, 56)
	else
		contenedorBarra.Size = UDim2.fromScale(0.36, 0.095)
		limiteBarra.MinSize = Vector2.new(250, 52)
		limiteBarra.MaxSize = Vector2.new(470, 86)
	end
	for _, r in ipairs(ranurasUI) do
		r.lblTecla.Visible = not tactil -- [1]..[5] solo con teclado
		r.lblEstado.Visible = not movil
		r.lblNombre.TextSize = if movil then 9 elseif tactil then 10 else 12
		r.lblNombre.Position = UDim2.fromScale(0.06, if movil then 0.74 else 0.64)
	end
end
aplicarDisposicion()
ControladorInputs.alCambiarPantalla(function()
	aplicarDisposicion()
end)

-- Indicador compacto de Voltereta (SHIFT) a la derecha de la hotbar (en PC)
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
veloRodar.Name = "Velo"
veloRodar.AnchorPoint = Vector2.new(0, 1)
veloRodar.Position = UDim2.fromScale(0, 1)
veloRodar.Size = UDim2.fromScale(1, 0)
veloRodar.BackgroundColor3 = Color3.new(0, 0, 0)
veloRodar.BackgroundTransparency = 0.45
veloRodar.BorderSizePixel = 0
veloRodar.ZIndex = 3
veloRodar.Parent = indicadorRodar

-- (2026-12-09) La voltereta pasa de Q a LeftShift (Q cambia de hueco de pocion; ver BarraPociones)
MedievalUI.etiqueta(indicadorRodar, "TeclaQ", "SHIFT", UDim2.fromScale(0.06, 0.12), UDim2.fromScale(0.88, 0.4), MedievalUI.Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
local lblSubRodar = MedievalUI.etiqueta(indicadorRodar, "SubQ", "RODAR", UDim2.fromScale(0.08, 0.56), UDim2.fromScale(0.84, 0.3), MedievalUI.Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)

-- (2026-12-23) Dash sombrio (Vestido de la Parca): mismo cuadro a la derecha de SHIFT, solo con el vestido puesto
local indicadorDash = indicadorRodar:Clone()
indicadorDash.Name = "IndicadorDash"
indicadorDash.Position = UDim2.fromScale(0.735, 0.975)
indicadorDash.Visible = false
indicadorDash.Parent = gui
local bordeDash = indicadorDash:FindFirstChildOfClass("UIStroke") :: UIStroke
local veloDash = indicadorDash:FindFirstChild("Velo") :: Frame
local lblSubDash = indicadorDash:FindFirstChild("SubQ") :: TextLabel;
(indicadorDash:FindFirstChild("TeclaQ") :: TextLabel).Text = "WASD"
lblSubDash.Text = "x2 DASH"

local function refrescarDash()
	indicadorDash.Visible = player:GetAttribute("DashDisponible") == true and not ControladorInputs.esTactil()
	if not indicadorDash.Visible then
		return
	end
	local listo, total = player:GetAttribute("DashListoEn"), player:GetAttribute("DashCooldown")
	local resto = if type(listo) == "number" then math.max(0, listo - os.clock()) else 0
	local intento = player:GetAttribute("DashSinEstamina")
	local sinEstamina = type(intento) == "number" and os.clock() - intento < 1
	veloDash.Size = UDim2.fromScale(1, if type(total) == "number" and total > 0 then math.clamp(resto / total, 0, 1) else 0)
	bordeDash.Color = if sinEstamina then MedievalUI.Paleta.RojoCerrar elseif resto > 0 then MedievalUI.Paleta.OroApagado else Color3.fromRGB(150, 96, 214)
	lblSubDash.Text = if sinEstamina then "SIN EST." elseif resto > 0 then string.format("%.1fs", resto) else "x2 DASH"
	lblSubDash.TextColor3 = if sinEstamina then MedievalUI.Paleta.RojoCerrar else MedievalUI.Paleta.TextoSecundario
end

-- (2026-12-23) Ataque especial de la Guadana Espectral (tecla G, ControlArma): solo con la guadana en la mano. Se pone
-- a la derecha del ultimo indicador visible (SHIFT o el dash)
local indicadorLanza = indicadorRodar:Clone()
indicadorLanza.Name = "IndicadorLanza"
indicadorLanza.Visible = false
indicadorLanza.Parent = gui
local bordeLanza = indicadorLanza:FindFirstChildOfClass("UIStroke") :: UIStroke
local veloLanza = indicadorLanza:FindFirstChild("Velo") :: Frame
local lblSubLanza = indicadorLanza:FindFirstChild("SubQ") :: TextLabel;
(indicadorLanza:FindFirstChild("TeclaQ") :: TextLabel).Text = "G"
lblSubLanza.Text = "ESPECIAL"
local DISPARO_GUADANA = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")).RECOMPENSAS.guadana.disparo

local function refrescarLanza()
	local personaje = player.Character
	indicadorLanza.Visible = personaje ~= nil and personaje:FindFirstChild("GuadanaEspectral") ~= nil and not ControladorInputs.esTactil()
	if not indicadorLanza.Visible then
		return
	end
	indicadorLanza.Position = UDim2.fromScale(if indicadorDash.Visible then 0.775 else 0.735, 0.975)
	local hasta = player:GetAttribute("LanzaGuadanaHasta")
	local resto = if type(hasta) == "number" then math.max(0, hasta - workspace:GetServerTimeNow()) else 0
	veloLanza.Size = UDim2.fromScale(1, math.clamp(resto / DISPARO_GUADANA.enfriamiento, 0, 1))
	bordeLanza.Color = if resto > 0 then MedievalUI.Paleta.OroApagado else Color3.fromRGB(150, 96, 214)
	lblSubLanza.Text = if resto > 0 then string.format("%.1fs", resto) else "ESPECIAL"
end

-- ============================================================================
-- PREVISUALIZACIÓN 3D EN VIEWPORTFRAME
-- ============================================================================
local function actualizarVistaRanura(r: RanuraUI, tool: Tool?)
	local clave: string
	local nivelEscudo = 1
	if r.indice == 2 and tool == nil then
		local perfil = player:FindFirstChild("Perfil")
		local nv = perfil and perfil:FindFirstChild("NivelEscudo")
		nivelEscudo = if nv and nv:IsA("IntValue") then nv.Value else 1
		clave = "escudo_" .. tostring(nivelEscudo)
	elseif tool then
		clave = tool.Name .. "_" .. tostring(tool:GetAttribute("NivelEspada") or 1)
	else
		clave = "vacio_" .. r.indice
	end

	-- (2026-12-04) Si la ranura deberia tener objeto pero su vista esta vacia, se vuelve a pintar: al reaparecer
	-- la Espada puede llegar un instante sin su modelo (VisualEspada) y la vista quedaba vacia para siempre.
	local vacia = #r.vista:GetChildren() == 0
	if clave == r.claveVista and not (vacia and (tool ~= nil or (r.indice == 2 and tool == nil))) then
		return
	end

	local pintada: boolean
	if r.indice == 2 and tool == nil then
		local modelo = ModelosEquipo.construirEscudo(nivelEscudo)
		local resplandor = modelo:FindFirstChild("Resplandor")
		if resplandor then
			resplandor:Destroy()
		end
		-- Misma orientacion "de frente" que la vista previa del escudo en las tiendas: su cara mira a -Z y
		-- la camara esta en +Z, asi que lleva media vuelta (antes se veia el reverso).
		MedievalUI.encuadrarVista(r.vista, modelo, CFrame.Angles(math.rad(-6), math.pi + math.rad(22), math.rad(-8)))
		pintada = true
	else
		pintada = MedievalUI.vistaTool(r.vista, tool) or tool == nil
	end
	-- Solo se recuerda la clave si de verdad se pinto: si no, se reintenta en el siguiente refresco (0.1 s)
	r.claveVista = if pintada then clave else nil
end

-- ============================================================================
-- EQUIPAMIENTO INICIAL
-- ============================================================================
local function obtenerHumanoid(): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

-- Equipar el arma del hueco 1 y el escudo del hueco 2 por defecto al aparecer
local function equiparEquipoInicial(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	task.wait(0.15)
	local nombre1 = nombreEnHueco(1)
	local arma = nombre1 and MedievalUI.buscarTool(player, nombre1)
	if arma and arma.Parent ~= char then
		hum:EquipTool(arma)
		HotbarHooks.AlCambiarEspada(true, arma)
	end
	if player:GetAttribute("EscudoEnMano") == false then
		AlternarEscudo:FireServer(true)
	end
	HotbarHooks.AlCambiarEscudo(true)
end

if player.Character then
	task.spawn(equiparEquipoInicial, player.Character)
end
player.CharacterAdded:Connect(equiparEquipoInicial)

-- El hueco 1 cambia (se cambia la Espada por la Maza, o se recupera un guardado): el arma nueva pasa a la mano
-- y el arma anterior vuelve a la mochila (en el servidor se enfunda en el costado).
local function alCambiarH1()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local nombre = nombreEnHueco(1)
	local arma = nombre and MedievalUI.buscarTool(player, nombre)
	if not arma or arma.Parent == char then
		return
	end
	hum:UnequipTools()
	hum:EquipTool(arma)
	HotbarHooks.AlCambiarEspada(true, arma)
end

task.spawn(function()
	local carpeta = player:WaitForChild("InventarioDatos", 30)
	if not carpeta then
		return
	end
	carpeta:GetAttributeChangedSignal("H1"):Connect(alCambiarH1)
end)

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

	-- HUECO 1: ARMA PRINCIPAL (Espada, Maza...)
	if indice == 1 then
		local nombre1 = nombreEnHueco(1)
		local arma = nombre1 and MedievalUI.buscarTool(player, nombre1)
		if not arma then
			return
		end
		if arma.Parent == player.Character then
			hum:UnequipTools()
			HotbarHooks.AlCambiarEspada(false, arma)
		else
			hum:EquipTool(arma)
			HotbarHooks.AlCambiarEspada(true, arma)
		end
		return
	end

	-- HUECO 2: ESCUDO (el heraldico por defecto, o la Tool que se haya puesto en el hueco)
	if indice == 2 then
		local nombre2 = nombreEnHueco(2)
		local escudoTool = if nombre2 and nombre2 ~= "Escudo" then MedievalUI.buscarTool(player, nombre2) else nil
		if escudoTool then
			if escudoTool.Parent == player.Character then
				hum:UnequipTools()
			else
				hum:EquipTool(escudoTool)
			end
			return
		end
		local nuevoEstado = player:GetAttribute("EscudoEnMano") == false
		AlternarEscudo:FireServer(nuevoEstado)
		HotbarHooks.AlCambiarEscudo(nuevoEstado)
		return
	end

	-- HUECOS 3, 4 y 5: OBJETOS COLOCADOS DESDE EL INVENTARIO
	local nombreAsignado = objetoEnHueco(indice)
	if not nombreAsignado then
		return
	end
	local tool = MedievalUI.buscarTool(player, nombreAsignado)
	if tool then
		if tool.Parent == player.Character then
			hum:UnequipTools()
		else
			hum:EquipTool(tool)
		end
	end
end

local TECLAS_RANURA: { [number]: { Enum.KeyCode } } = {
	[1] = { Enum.KeyCode.One, Enum.KeyCode.KeypadOne },
	[2] = { Enum.KeyCode.Two, Enum.KeyCode.KeypadTwo },
	[3] = { Enum.KeyCode.Three, Enum.KeyCode.KeypadThree },
	[4] = { Enum.KeyCode.Four, Enum.KeyCode.KeypadFour },
	[5] = { Enum.KeyCode.Five, Enum.KeyCode.KeypadFive },
}

for i = 1, 5 do
	ranurasUI[i].boton.Activated:Connect(function()
		-- Con el Inventario abierto los clics en la barra son para mover objetos (los gestiona el Inventario)
		if inventarioAbierto() then
			return
		end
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
	local char = player.Character
	local modoInventario = inventarioAbierto()
	gui.DisplayOrder = if modoInventario then ORDEN_CON_INVENTARIO else ORDEN_NORMAL

	for i = 1, 5 do
		local r = ranurasUI[i]
		local activo = false
		local nombre = "Vacío"
		local estado = ""
		local tool: Tool? = nil

		if i == 1 then
			local nombre1 = nombreEnHueco(1)
			tool = nombre1 and MedievalUI.buscarTool(player, nombre1)
			nombre = if nombre1 then MedievalUI.nombreObjeto(nombre1, tool) else "Vacío"
			if tool then
				activo = (char ~= nil and tool.Parent == char)
				estado = if activo then "EQUIPADA" else "ENFUNDADA"
			else
				estado = "-"
			end
		elseif i == 2 then
			local nombre2 = nombreEnHueco(2)
			if nombre2 and nombre2 ~= "Escudo" then
				tool = MedievalUI.buscarTool(player, nombre2)
				nombre = MedievalUI.nombreObjeto(nombre2, tool)
			else
				nombre = "Escudo"
			end
			activo = player:GetAttribute("EscudoEnMano") ~= false
			estado = if activo then "EN MANO" else "ESPALDA"
		else
			local asignado = objetoEnHueco(i)
			if asignado then
				tool = MedievalUI.buscarTool(player, asignado)
				nombre = MedievalUI.nombreObjeto(asignado, tool)
				if tool then
					activo = (char ~= nil and tool.Parent == char)
					estado = if activo then "EN USO" else "LISTO"
				end
			end
		end

		if modoInventario and i <= 2 then
			estado = if i == 1 then "ARMA" else "ESCUDO"
		end

		r.boton.AutoButtonColor = not modoInventario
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

	-- Sincronizar indicador visual de Voltereta (Q): enfriamiento y estamina (cada voltereta cuesta
	-- Player.CosteVoltereta; sin estamina suficiente el borde se pone rojo y no se rueda). En tactil no se ve
	-- (hay boton "Rodar"); se mira cada frame porque el Emulador de Studio activa el tactil a mitad de partida.
	refrescarDash()
	refrescarLanza()
	indicadorRodar.Visible = not ControladorInputs.esTactil()
	if indicadorRodar.Visible then
		local listaEn = player:GetAttribute("VolteretaListaEn")
		local total = player:GetAttribute("VolteretaCooldown")
		local resto = if type(listaEn) == "number" then listaEn - os.clock() else 0
		local estamina = player:GetAttribute("EstaminaActual")
		local coste = player:GetAttribute("CosteVoltereta")
		local sinEstamina = type(estamina) == "number" and type(coste) == "number" and estamina < coste
		local intento = player:GetAttribute("VolteretaSinEstamina")
		local parpadeo = type(intento) == "number" and os.clock() - intento < 1.0
		if resto > 0 and type(total) == "number" and total > 0 then
			veloRodar.Size = UDim2.fromScale(1, math.clamp(resto / total, 0, 1))
			bordeRodar.Color = MedievalUI.Paleta.OroApagado
		else
			veloRodar.Size = UDim2.fromScale(1, 0)
			bordeRodar.Color = MedievalUI.Paleta.OroBrillante
		end
		if sinEstamina or parpadeo then
			local fuerte = parpadeo and math.floor(os.clock() * 8) % 2 == 0
			bordeRodar.Color = if fuerte then MedievalUI.Paleta.TextoClaro else MedievalUI.Paleta.RojoCerrar
			lblSubRodar.Text = "SIN EST."
			lblSubRodar.TextColor3 = MedievalUI.Paleta.RojoCerrar
		else
			lblSubRodar.Text = "RODAR"
			lblSubRodar.TextColor3 = MedievalUI.Paleta.TextoSecundario
		end
	end
end)

refrescarHotbar()
