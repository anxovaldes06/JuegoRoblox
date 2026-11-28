--!strict
-- ControladorInputs (ReplicatedStorage.ControladorInputs)
-- Gestión centralizada de entradas (Teclado + Táctil), CoreGui y exclusión mutua de ventanas.

local ContextActionService = game:GetService("ContextActionService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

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

function ControladorInputs.ejecutarAccion(nombre: string)
	local fn = accionesRegistradas[nombre]
	if fn then
		fn()
	end
end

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