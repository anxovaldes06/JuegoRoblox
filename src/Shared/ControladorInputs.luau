--!strict
-- ControladorInputs (ReplicatedStorage.ControladorInputs)
-- Gestión centralizada de entradas (Teclado + Táctil), CoreGui y exclusión mutua de ventanas.
--
-- (2026-12-04) Entorno y controles táctiles:
--   * esTactil() / esMovil() / perfilPantalla(): "PC", "Tablet" o "Movil" (TouchEnabled + lado corto de
--     CurrentCamera.ViewportSize <= UMBRAL_MOVIL). alCambiarPantalla(fn) avisa cuando cambia el tamaño de
--     la ventana (girar el móvil, cambiar de dispositivo en el Emulador de Studio...).
--   * columnaHUD() y barraSuperior(): medidas compartidas del HUD para que HUDMisionNivel, PanelAtributos e
--     Inventario se compacten igual en móvil sin pisarse.
--   * hayMenuAbierto(): ventanas propias (Inventario, MenuJuego, Mapa), menús de NPC/tiendas, panel de
--     atributos o el chat (TextBox con foco). vincularAccionJuego() no dispara la acción en esos casos.
--   * registrarMontura(fn): tecla [V] (y botón Y del mando) de la montura.
--   * botonTactil(ranura): botones redondos propios en arco alrededor del JumpButton de Roblox (esquina
--     inferior derecha, zona del pulgar). Cada ranura tiene una posición fija relativa al salto, calculada
--     con el tamaño REAL del JumpButton, de modo que ningún botón se solapa con otro ni con el salto:
--         Montura (arriba del arco) · Escudo (arriba-izquierda) · Rodar (encima del salto)
--         Atacar (grande, a la izquierda del salto) · [Saltar de Roblox, sin nada encima]
--     Los botones se ocultan solos mientras hay un menú abierto.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ControladorInputs = {}

type CallbackAccion = () -> ()
type CallbackVentana = (abierta: boolean) -> ()

local accionesRegistradas: { [string]: CallbackAccion } = {}
local ventanas: { [string]: CallbackVentana } = {}
local ventanaActiva: string? = nil
local inicializado = false

-- CoreGui de Roblox que el juego sustituye por su propio HUD:
--   * Backpack   -> Hotbar + Inventario
--   * PlayerList -> Tablon de los Heroes
--   * Health     -> barra de VIDA bajo el nivel (HUDMisionNivel). La de Roblox aparecia arriba a la
--                   derecha cada vez que el jugador recibia dano y duplicaba la informacion.
local CORE_GUI_DESACTIVADOS: { Enum.CoreGuiType } = {
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
}

-- Desactiva esos CoreGui con reintento seguro (SetCoreGuiEnabled puede fallar en los primeros frames)
function ControladorInputs.configurarCoreGui()
	task.spawn(function()
		for _ = 1, 25 do
			local todos = true
			for _, tipo in ipairs(CORE_GUI_DESACTIVADOS) do
				local ok = pcall(function()
					StarterGui:SetCoreGuiEnabled(tipo, false)
				end)
				todos = todos and ok
			end
			if todos then
				return
			end
			task.wait(0.25)
		end
	end)
end

-- ============================================================================
-- VENTANAS
-- ============================================================================

-- Registra una ventana modal ("Inventario", "MenuJuego", etc.) para evitar superposiciones
function ControladorInputs.registrarVentana(nombre: string, alCambiarEstado: CallbackVentana)
	ventanas[nombre] = alCambiarEstado
end

function ControladorInputs.alternarVentana(nombre: string)
	if ventanaActiva == nombre then
		ControladorInputs.cerrarTodasLasVentanas()
	else
		ControladorInputs.abrirVentana(nombre)
	end
end

function ControladorInputs.abrirVentana(nombre: string)
	for id, callback in pairs(ventanas) do
		if id ~= nombre then
			callback(false)
		end
	end
	ventanaActiva = nombre
	if ventanas[nombre] then
		ventanas[nombre](true)
	end
end

function ControladorInputs.cerrarTodasLasVentanas()
	ventanaActiva = nil
	for _, callback in pairs(ventanas) do
		callback(false)
	end
end

function ControladorInputs.obtenerVentanaActiva(): string?
	return ventanaActiva
end

-- ScreenGuis de menús que no pasan por registrarVentana (se abren desde el servidor)
local GUIS_MODALES: { string } = { "MenuNPCs", "TiendaAlquimista", "TiendaPicapedrero", "ForjaHierro" }

-- true si hay cualquier menú abierto o el jugador está escribiendo (chat, buscadores...)
function ControladorInputs.hayMenuAbierto(): boolean
	if ventanaActiva ~= nil or UserInputService:GetFocusedTextBox() ~= nil then
		return true
	end
	local jugador = Players.LocalPlayer
	local pg = jugador and jugador:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return false
	end
	for _, nombre in ipairs(GUIS_MODALES) do
		local g = pg:FindFirstChild(nombre)
		if g and g:IsA("ScreenGui") and g.Enabled then
			return true
		end
	end
	local atributos = pg:FindFirstChild("PanelAtributos")
	local ventanaAtributos = atributos and atributos:FindFirstChild("VentanaAtributos")
	if ventanaAtributos and ventanaAtributos:IsA("GuiObject") and ventanaAtributos.Visible then
		return true
	end
	return false
end

-- ============================================================================
-- ACCIONES DE TECLADO / MANDO
-- ============================================================================

-- Registra una acción unificada para teclado (ignora chat) y para botones táctiles en HUD
function ControladorInputs.vincularAccion(nombre: string, teclas: { Enum.KeyCode }, callback: CallbackAccion)
	accionesRegistradas[nombre] = callback

	local function manejarCAS(_: string, estado: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
		if estado == Enum.UserInputState.Begin then
			-- ContextActionService ya ignora inputs mientras el jugador escribe en el chat,
			-- pero verificamos también GetFocusedTextBox() por doble seguridad.
			if UserInputService:GetFocusedTextBox() ~= nil then
				return Enum.ContextActionResult.Pass
			end
			callback()
		end
		return Enum.ContextActionResult.Sink
	end

	ContextActionService:UnbindAction(nombre)
	ContextActionService:BindAction(nombre, manejarCAS, false, table.unpack(teclas))
end

-- Igual que vincularAccion, pero la acción NO se dispara con un menú abierto (acciones del mundo:
-- montura, etc.). En ese caso la tecla se deja pasar al menú.
function ControladorInputs.vincularAccionJuego(nombre: string, teclas: { Enum.KeyCode }, callback: CallbackAccion)
	accionesRegistradas[nombre] = callback
	local function manejarCAS(_: string, estado: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
		if ControladorInputs.hayMenuAbierto() then
			return Enum.ContextActionResult.Pass
		end
		if estado == Enum.UserInputState.Begin then
			callback()
		end
		return Enum.ContextActionResult.Sink
	end
	ContextActionService:UnbindAction(nombre)
	ContextActionService:BindAction(nombre, manejarCAS, false, table.unpack(teclas))
end

function ControladorInputs.ejecutarAccion(nombre: string)
	local fn = accionesRegistradas[nombre]
	if fn then
		fn()
	end
end

-- Montura: [V] en PC y el botón Y del mando. El botón táctil lo crea ControlMontura con botonTactil("Montura").
ControladorInputs.ACCION_MONTURA = "AlternarMontura"
ControladorInputs.TECLAS_MONTURA = { Enum.KeyCode.V, Enum.KeyCode.ButtonY } :: { Enum.KeyCode }

function ControladorInputs.registrarMontura(callback: CallbackAccion)
	ControladorInputs.vincularAccionJuego(ControladorInputs.ACCION_MONTURA, ControladorInputs.TECLAS_MONTURA, callback)
end

-- ============================================================================
-- ENTORNO: PC / TABLET / MÓVIL
-- ============================================================================

local UMBRAL_MOVIL = 600 -- lado corto (px) de la ventana por debajo del cual es un teléfono

function ControladorInputs.tamanoPantalla(): Vector2
	local camara = Workspace.CurrentCamera
	if camara and camara.ViewportSize.X > 1 then
		return camara.ViewportSize
	end
	return Vector2.new(1280, 720)
end

function ControladorInputs.esTactil(): boolean
	return UserInputService.TouchEnabled
end

-- Teléfono: pantalla táctil y ventana pequeña (también en el Emulador de dispositivos de Studio)
function ControladorInputs.esMovil(): boolean
	if not UserInputService.TouchEnabled then
		return false
	end
	local t = ControladorInputs.tamanoPantalla()
	return math.min(t.X, t.Y) <= UMBRAL_MOVIL
end

function ControladorInputs.perfilPantalla(): string
	if ControladorInputs.esMovil() then
		return "Movil"
	elseif UserInputService.TouchEnabled then
		return "Tablet"
	end
	return "PC"
end

local oyentesPantalla: { [number]: (perfil: string) -> () } = {}
local siguienteOyente = 0
local vigilandoPantalla = false
local avisoPendiente = false

local function avisarPantalla()
	if avisoPendiente then
		return
	end
	avisoPendiente = true
	task.delay(0.1, function()
		avisoPendiente = false
		local perfil = ControladorInputs.perfilPantalla()
		for _, fn in pairs(oyentesPantalla) do
			task.spawn(fn, perfil)
		end
	end)
end

local function vigilarPantalla()
	if vigilandoPantalla or not RunService:IsClient() then
		return
	end
	vigilandoPantalla = true
	local conexion: RBXScriptConnection? = nil
	local function conectarCamara()
		if conexion then
			conexion:Disconnect()
			conexion = nil
		end
		local camara = Workspace.CurrentCamera
		if camara then
			conexion = camara:GetPropertyChangedSignal("ViewportSize"):Connect(avisarPantalla)
		end
		avisarPantalla()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(conectarCamara)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(avisarPantalla)
	conectarCamara()
end

-- Llama a fn(perfil) cada vez que cambia el tamaño de la ventana o el tipo de pantalla.
-- Devuelve una función para dejar de escuchar.
function ControladorInputs.alCambiarPantalla(fn: (perfil: string) -> ()): () -> ()
	vigilarPantalla()
	siguienteOyente += 1
	local id = siguienteOyente
	oyentesPantalla[id] = fn
	return function()
		oyentesPantalla[id] = nil
	end
end

-- Columna izquierda del HUD (panel de estadísticas, botón de atributos y pociones). En PC reproduce las
-- medidas originales (14, 14) / 194 / 228; en táctil se quita la línea de controles y se escala.
export type ColumnaHUD = {
	escala: number,
	x: number,
	yPanel: number,
	altoPanel: number, -- alto SIN escalar del panel de estadísticas
	yAtributos: number,
	yPocion: number,
	compacta: boolean, -- táctil: sin la línea de controles de teclado
	-- (2026-12-09) Barra de 4 huecos de pociones (BarraPociones) en yPocion y, debajo, la fila de buffs activos
	-- del HUD. En táctil la barra NO se escala (huecos de 46 px, mínimo cómodo para el dedo).
	escalaPociones: number,
	altoPociones: number, -- alto en pantalla (ya escalado)
	yBuffs: number,
}

function ControladorInputs.columnaHUD(): ColumnaHUD
	local movil = ControladorInputs.esMovil()
	local tactil = UserInputService.TouchEnabled
	local k = if movil then 0.72 elseif tactil then 0.9 else 1
	local x = if movil then 8 else 14
	local yPanel = if movil then 6 else 14
	local alto = if tactil then 156 else 174
	local yAtributos = yPanel + math.floor(alto * k + 0.5) + math.floor(6 * k + 0.5)
	local yPocion = yAtributos + math.floor(28 * k + 0.5) + math.floor(6 * k + 0.5)
	local escalaPociones = if tactil then 1 else k
	local altoPociones = if tactil then 68 else math.floor(64 * k + 0.5)
	local yBuffs = yPocion + altoPociones + math.floor(6 * k + 0.5)
	return {
		escala = k,
		x = x,
		yPanel = yPanel,
		altoPanel = alto,
		yAtributos = yAtributos,
		yPocion = yPocion,
		compacta = tactil,
		escalaPociones = escalaPociones,
		altoPociones = altoPociones,
		yBuffs = yBuffs,
	}
end

-- Barra de accesos de arriba a la derecha (Mapa, Mochila, Menú) y panel de misiones que cuelga de ella.
export type BarraSuperior = {
	anchoBoton: number,
	alto: number,
	separacion: number,
	margen: number, -- px desde el borde derecho
	yEscala: number, -- fracción de la altura de pantalla (como siempre: 6.5 %)
	anchoPanel: number, -- ancho del panel de misiones
	maxMisiones: number, -- filas visibles del panel de misiones
	textoBoton: number,
	alturaFila: number, -- alto de cada misión del panel
}

function ControladorInputs.barraSuperior(): BarraSuperior
	if ControladorInputs.esMovil() then
		return { anchoBoton = 64, alto = 34, separacion = 5, margen = 8, yEscala = 0.04, anchoPanel = 214, maxMisiones = 3, textoBoton = 12, alturaFila = 28 }
	elseif UserInputService.TouchEnabled then
		return { anchoBoton = 78, alto = 44, separacion = 6, margen = 14, yEscala = 0.065, anchoPanel = 280, maxMisiones = 5, textoBoton = 15, alturaFila = 34 }
	end
	return { anchoBoton = 96, alto = 30, separacion = 6, margen = 14, yEscala = 0.065, anchoPanel = 300, maxMisiones = 6, textoBoton = 13, alturaFila = 34 }
end

-- ============================================================================
-- BOTONES TÁCTILES EN ARCO ALREDEDOR DEL SALTO
-- ============================================================================

-- Centro (en múltiplos del tamaño del JumpButton, desde su centro; Y hacia abajo) y diámetro de cada ranura.
-- Comprobado: ninguna circunferencia corta a otra ni a la del salto (radio 0.5).
--   Atacar  (-1.12, -0.02) d 0.95  -> 0.12 de hueco con el salto
--   Rodar   (-0.10, -1.06) d 0.64  -> 0.24 de hueco con el salto
--   Escudo  (-1.30, -1.02) d 0.72  -> 0.18 de hueco con Atacar
--   Montura (-0.70, -1.80) d 0.62  -> 0.30 de hueco con Rodar y Escudo
local RANURAS_TACTILES: { [string]: { x: number, y: number, d: number } } = {
	Atacar = { x = -1.12, y = -0.02, d = 0.95 },
	Rodar = { x = -0.10, y = -1.06, d = 0.64 },
	Escudo = { x = -1.30, y = -1.02, d = 0.72 },
	Montura = { x = -0.70, y = -1.80, d = 0.62 },
	Especial = { x = -2.06, y = -0.42, d = 0.62 }, -- (2026-12-23) lanza de la Guadana Espectral
	Sombra = { x = 0.10, y = -1.82, d = 0.62 }, -- (2026-12-23) dash del Vestido de la Parca: sobre Rodar, 0.15 de hueco
}

-- Iconos genericos fijos de los botones de combate (no dependen del arma o escudo equipado)
local ICONOS_FIJOS: { [string]: string } = {
	Atacar = "⚔️",
	Escudo = "🛡️",
}

local Paleta = {
	Madera = Color3.fromRGB(28, 20, 15),
	MaderaClara = Color3.fromRGB(68, 49, 35),
	Oro = Color3.fromRGB(224, 178, 72),
	OroApagado = Color3.fromRGB(145, 114, 54),
	OroBrillante = Color3.fromRGB(255, 218, 115),
	Texto = Color3.fromRGB(246, 239, 224),
	Sombra = Color3.fromRGB(10, 7, 5),
}

export type BotonTactil = {
	ranura: string,
	marco: Frame,
	fondo: CanvasGroup,
	boton: TextButton,
	icono: TextLabel,
	rotulo: TextLabel,
	velo: Frame,
	borde: UIStroke,
	propietario: any,
	visibleDeseado: boolean,
	alPulsar: (() -> ())?,
	alSoltar: (() -> ())?,
}

local capaTactil: ScreenGui? = nil
local botones: { [string]: BotonTactil } = {}

-- Centro y tamaño (px, en el sistema de AbsolutePosition) del JumpButton de Roblox. Si aún no existe se
-- usan las mismas fórmulas que el TouchJump de Roblox (70 px en pantallas pequeñas, 120 en el resto).
local function zonaSalto(): (Vector2, number)
	local jugador = Players.LocalPlayer
	local pg = jugador and jugador:FindFirstChildOfClass("PlayerGui")
	local touchGui = pg and pg:FindFirstChild("TouchGui")
	local marco = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local salto = marco and marco:FindFirstChild("JumpButton")
	if salto and salto:IsA("GuiObject") and salto.AbsoluteSize.X > 10 then
		return salto.AbsolutePosition + salto.AbsoluteSize / 2, salto.AbsoluteSize.X
	end
	local t = ControladorInputs.tamanoPantalla()
	if math.min(t.X, t.Y) <= 500 then
		return Vector2.new(t.X - 95 + 35, t.Y - 90 + 35), 70
	end
	return Vector2.new(t.X - 170 + 60, t.Y - 210 + 60), 120
end

local function colocarBotones()
	local centro, tam = zonaSalto()
	for nombre, b in pairs(botones) do
		local r = RANURAS_TACTILES[nombre]
		if r then
			local d = math.max(44, math.floor(tam * r.d + 0.5)) -- nunca por debajo del mínimo táctil
			b.marco.Size = UDim2.fromOffset(d, d)
			b.marco.Position = UDim2.fromOffset(centro.X + r.x * tam, centro.Y + r.y * tam)
		end
	end
end

local function asegurarCapa(): ScreenGui?
	if capaTactil then
		return capaTactil
	end
	if not RunService:IsClient() then
		return nil
	end
	local jugador = Players.LocalPlayer
	local pg = jugador and jugador:WaitForChild("PlayerGui", 10)
	if not pg then
		return nil
	end
	local previa = pg:FindFirstChild("ControlesTactiles")
	if previa then
		previa:Destroy()
	end
	local capa = Instance.new("ScreenGui")
	capa.Name = "ControlesTactiles"
	-- Sin IgnoreGuiInset: sus offsets coinciden con AbsolutePosition (el del JumpButton)
	capa.IgnoreGuiInset = false
	capa.ResetOnSpawn = false
	capa.DisplayOrder = 7 -- sobre el HUD (5/6) y bajo los menús (>= 8)
	capa.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	capa.Parent = pg
	capaTactil = capa

	ControladorInputs.alCambiarPantalla(function()
		colocarBotones()
	end)
	-- El JumpButton se crea/redimensiona al girar la pantalla (y en el Emulador de Studio aparece cuando se
	-- activa el dispositivo tactil, a mitad de partida): se engancha cuando llegue y se sigue su posicion real.
	local function engancharSalto(touchGui: Instance)
		task.spawn(function()
			local marco = touchGui:WaitForChild("TouchControlFrame", 10)
			local salto = marco and marco:WaitForChild("JumpButton", 10)
			if salto and salto:IsA("GuiObject") then
				salto:GetPropertyChangedSignal("AbsolutePosition"):Connect(colocarBotones)
				salto:GetPropertyChangedSignal("AbsoluteSize"):Connect(colocarBotones)
				salto:GetPropertyChangedSignal("Visible"):Connect(colocarBotones)
				colocarBotones()
			end
		end)
	end
	local existente = pg:FindFirstChild("TouchGui")
	if existente then
		engancharSalto(existente)
	end
	pg.ChildAdded:Connect(function(hijo: Instance)
		if hijo.Name == "TouchGui" then
			engancharSalto(hijo)
		end
	end)
	-- Con un menú abierto o muerto no se muestran (y no roban toques al menú)
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.15 then
			return
		end
		acumulado = 0
		local char = jugador.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local vivo = hum ~= nil and hum.Health > 0
		-- Solo con pantalla tactil EN ESTE MOMENTO (el Emulador de Studio la activa a mitad de partida)
		local libre = vivo and UserInputService.TouchEnabled and not ControladorInputs.hayMenuAbierto()
		for _, b in pairs(botones) do
			b.marco.Visible = b.visibleDeseado and libre
		end
	end)
	return capa
end

local function crearBoton(ranura: string): BotonTactil?
	local capa = asegurarCapa()
	if not capa then
		return nil
	end
	local marco = Instance.new("Frame")
	marco.Name = "Boton" .. ranura
	marco.AnchorPoint = Vector2.new(0.5, 0.5)
	marco.BackgroundTransparency = 1
	marco.Visible = false
	marco.Parent = capa

	-- CanvasGroup + UICorner: recorta el velo de enfriamiento en círculo
	local fondo = Instance.new("CanvasGroup")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = Color3.new(1, 1, 1)
	fondo.BackgroundTransparency = 0.12
	fondo.BorderSizePixel = 0
	fondo.Parent = marco
	local esquina = Instance.new("UICorner")
	esquina.CornerRadius = UDim.new(0.5, 0)
	esquina.Parent = fondo
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Paleta.MaderaClara, Paleta.Madera)
	grad.Rotation = 90
	grad.Parent = fondo

	local velo = Instance.new("Frame")
	velo.Name = "Velo"
	velo.AnchorPoint = Vector2.new(0, 1)
	velo.Position = UDim2.fromScale(0, 1)
	velo.Size = UDim2.fromScale(1, 0)
	velo.BackgroundColor3 = Color3.new(0, 0, 0)
	velo.BackgroundTransparency = 0.45
	velo.BorderSizePixel = 0
	velo.ZIndex = 2
	velo.Parent = fondo

	local borde = Instance.new("UIStroke")
	borde.Color = Paleta.Oro
	borde.Thickness = 2.2
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = marco
	local esquinaMarco = Instance.new("UICorner")
	esquinaMarco.CornerRadius = UDim.new(0.5, 0)
	esquinaMarco.Parent = marco

	local icono = Instance.new("TextLabel")
	icono.Name = "Icono"
	icono.BackgroundTransparency = 1
	icono.AnchorPoint = Vector2.new(0.5, 0.5)
	icono.Position = UDim2.fromScale(0.5, 0.42)
	icono.Size = UDim2.fromScale(0.56, 0.5)
	icono.Font = Enum.Font.GothamBold
	icono.TextScaled = true
	icono.TextColor3 = Paleta.Texto
	icono.Text = ""
	icono.ZIndex = 3
	icono.Parent = marco

	local rotulo = Instance.new("TextLabel")
	rotulo.Name = "Rotulo"
	rotulo.BackgroundTransparency = 1
	rotulo.AnchorPoint = Vector2.new(0.5, 0)
	rotulo.Position = UDim2.fromScale(0.5, 0.68)
	rotulo.Size = UDim2.fromScale(0.8, 0.2)
	rotulo.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	rotulo.TextScaled = true
	rotulo.TextColor3 = Paleta.OroBrillante
	rotulo.TextStrokeColor3 = Paleta.Sombra
	rotulo.TextStrokeTransparency = 0.4
	rotulo.Text = ""
	rotulo.ZIndex = 3
	rotulo.Parent = marco
	local tope = Instance.new("UITextSizeConstraint")
	tope.MaxTextSize = 12
	tope.MinTextSize = 7
	tope.Parent = rotulo

	-- Zona de toque: todo el círculo. Active = true para que el toque no gire la cámara.
	local boton = Instance.new("TextButton")
	boton.Name = "Toque"
	boton.Size = UDim2.fromScale(1, 1)
	boton.BackgroundTransparency = 1
	boton.Text = ""
	boton.AutoButtonColor = false
	boton.Active = true
	boton.ZIndex = 4
	boton.Parent = marco

	local b: BotonTactil = {
		ranura = ranura,
		marco = marco,
		fondo = fondo,
		boton = boton,
		icono = icono,
		rotulo = rotulo,
		velo = velo,
		borde = borde,
		propietario = nil,
		visibleDeseado = false,
		alPulsar = nil,
		alSoltar = nil,
	}

	-- Pulsar / soltar: se sigue el propio InputObject para enterarse de que se suelta aunque el dedo
	-- salga del botón (si no, el escudo se quedaría alzado).
	boton.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		fondo.GroupColor3 = Color3.fromRGB(255, 236, 190)
		local pulsar = b.alPulsar
		if pulsar then
			task.spawn(pulsar)
		end
		local conexion: RBXScriptConnection
		conexion = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
				conexion:Disconnect()
				fondo.GroupColor3 = Color3.new(1, 1, 1)
				local soltar = b.alSoltar
				if soltar then
					task.spawn(soltar)
				end
			end
		end)
	end)

	botones[ranura] = b
	colocarBotones()
	return b
end

-- Devuelve (y crea la primera vez) el botón táctil de una ranura: "Atacar", "Escudo", "Rodar" o "Montura".
-- Se crea siempre (también en PC): solo se VE mientras UserInputService.TouchEnabled sea true, porque en el
-- Emulador de Studio la pantalla táctil se activa después de que arranquen los scripts.
function ControladorInputs.botonTactil(ranura: string): BotonTactil?
	if not RANURAS_TACTILES[ranura] then
		return nil
	end
	return botones[ranura] or crearBoton(ranura)
end

-- Asigna el botón a un propietario (p. ej. la Tool equipada) con su icono y sus funciones.
function ControladorInputs.asignarBotonTactil(ranura: string, propietario: any, icono: string, rotulo: string, alPulsar: (() -> ())?, alSoltar: (() -> ())?): BotonTactil?
	local b = ControladorInputs.botonTactil(ranura)
	if not b then
		return nil
	end
	b.propietario = propietario
	-- (2026-12-04, noche) Los botones de combate tienen icono FIJO: dos espadas para el arma principal (sea
	-- Espada, Maza u otra) y escudo para la defensa. No cambian segun el objeto equipado.
	b.icono.Text = ICONOS_FIJOS[ranura] or icono
	b.rotulo.Text = rotulo
	b.alPulsar = alPulsar
	b.alSoltar = alSoltar
	return b
end

-- Muestra u oculta el botón (solo si lo sigue teniendo ese propietario, o siempre si propietario es nil)
function ControladorInputs.mostrarBotonTactil(ranura: string, visible: boolean, propietario: any?)
	local b = botones[ranura]
	if not b or (propietario ~= nil and b.propietario ~= propietario) then
		return
	end
	b.visibleDeseado = visible
	if not visible then
		b.marco.Visible = false
	end
end

-- Libera el botón si pertenece a `propietario` (lo oculta y quita sus funciones)
function ControladorInputs.liberarBotonTactil(ranura: string, propietario: any)
	local b = botones[ranura]
	if not b or b.propietario ~= propietario then
		return
	end
	b.propietario = nil
	b.alPulsar = nil
	b.alSoltar = nil
	b.visibleDeseado = false
	b.marco.Visible = false
end

-- Estado visual: fracción de enfriamiento (0 = listo, 1 = recién usado), rótulo y color del borde
function ControladorInputs.estadoBotonTactil(ranura: string, enfriamiento: number, rotulo: string?, colorBorde: Color3?, colorRotulo: Color3?)
	local b = botones[ranura]
	if not b then
		return
	end
	b.velo.Size = UDim2.fromScale(1, math.clamp(enfriamiento, 0, 1))
	if rotulo then
		b.rotulo.Text = rotulo
	end
	b.borde.Color = colorBorde or Paleta.Oro
	b.rotulo.TextColor3 = colorRotulo or Paleta.OroBrillante
end

-- ============================================================================
-- INICIO
-- ============================================================================

function ControladorInputs.iniciar()
	if inicializado then
		return
	end
	inicializado = true
	ControladorInputs.configurarCoreGui()

	-- Tecla Escape cierra cualquier ventana abierta
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if gameProcessedEvent then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and ventanaActiva ~= nil then
			ControladorInputs.cerrarTodasLasVentanas()
		end
	end)
end

return ControladorInputs
