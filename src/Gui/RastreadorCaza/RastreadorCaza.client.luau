--!strict
-- RastreadorCaza (StarterGui.RastreadorCaza.RastreadorCaza)
-- Bloque compacto en el HUD que permanece oculto hasta hablar con el Cazador.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SincronizarCaza = Remotes:WaitForChild("SincronizarCaza") :: RemoteEvent
local ObtenerEstadoCaza = Remotes:WaitForChild("ObtenerEstadoCaza") :: RemoteFunction

MedievalUI.prepararScreenGui(gui, 12)

local ORDEN_ENEMIGOS = { "Lobo", "Araña", "Bandido", "Golem" }
local PLURALES: { [string]: string } = {
	Golem = "Golems",
	Lobo = "Lobos",
	["Araña"] = "Arañas",
	Bandido = "Bandidos",
}

local indiceActual = 1
local estadoCaza: { [string]: any } = {}
local cazadorDesbloqueado = player:GetAttribute("MisionesCazadorActivas") == true

-- ============================================================================
-- MINI-BLOQUE COMPACTO EN HUD (OCULTO HASTA HABLAR CON EL CAZADOR)
-- ============================================================================
local panel = MedievalUI.panelMadera(
	gui,
	"PanelRastreadorCaza",
	UDim2.fromScale(0.985, 0.138),
	UDim2.fromScale(0.165, 0.048),
	Vector2.new(1, 0)
)
panel.BackgroundTransparency = 0.22
panel.Visible = cazadorDesbloqueado
MedievalUI.limitarTamano(panel, Vector2.new(145, 36), Vector2.new(215, 46))

local bordePanel = panel:FindFirstChildOfClass("UIStroke")
if bordePanel then
	bordePanel.Thickness = 1.5
end

local lblProgreso = MedievalUI.etiqueta(
	panel,
	"ProgresoCaza",
	"Lobos (F1): 0/5",
	UDim2.fromScale(0.15, 0.12),
	UDim2.fromScale(0.70, 0.52),
	MedievalUI.Paleta.TextoClaro,
	MedievalUI.Fuentes.Negrita
)

-- Barra de progreso fina
local fondoBarra = Instance.new("Frame")
fondoBarra.Position = UDim2.fromScale(0.15, 0.72)
fondoBarra.Size = UDim2.fromScale(0.70, 0.13)
fondoBarra.BackgroundColor3 = MedievalUI.Paleta.MaderaClara
fondoBarra.BorderSizePixel = 0
fondoBarra.Parent = panel
MedievalUI.redondear(fondoBarra, 0.5)

local rellenoBarra = Instance.new("Frame")
rellenoBarra.Size = UDim2.fromScale(0, 1)
rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.Oro
rellenoBarra.BorderSizePixel = 0
rellenoBarra.Parent = fondoBarra
MedievalUI.redondear(rellenoBarra, 0.5)

-- Botones compactos para alternar enemigo (sin el mínimo táctil de 44x44 px)
local function crearFlechaCompacta(nombre: string, texto: string, pos: UDim2): TextButton
	local btn = MedievalUI.botonMedieval(panel, nombre, texto, pos, UDim2.fromScale(0.11, 0.68))
	local limite = btn:FindFirstChildOfClass("UISizeConstraint")
	if limite then
		limite.MinSize = Vector2.new(18, 20)
	end
	local borde = btn:FindFirstChildOfClass("UIStroke")
	if borde then
		borde.Thickness = 1.2
	end
	return btn
end

local btnPrev = crearFlechaCompacta("Prev", "<", UDim2.fromScale(0.02, 0.16))
local btnNext = crearFlechaCompacta("Next", ">", UDim2.fromScale(0.87, 0.16))

-- Banner temporal al completar una fase
local bannerLogro = MedievalUI.panelMadera(
	gui,
	"BannerFaseCompletada",
	UDim2.fromScale(0.5, 0.20),
	UDim2.fromScale(0.32, 0.068),
	Vector2.new(0.5, 0)
)
bannerLogro.Visible = false
MedievalUI.limitarTamano(bannerLogro, Vector2.new(210, 44), Vector2.new(380, 62))

local lblBanner = MedievalUI.etiqueta(
	bannerLogro,
	"TextoLogro",
	"¡FASE DE CAZA COMPLETADA!",
	UDim2.fromScale(0.05, 0.15),
	UDim2.fromScale(0.9, 0.7),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo
)

local function actualizarHUD()
	local enemigo = ORDEN_ENEMIGOS[indiceActual]
	local datos = estadoCaza[enemigo]
	local plural = PLURALES[enemigo] or enemigo

	if not datos then
		lblProgreso.Text = string.format("%s (F1): 0/5", plural)
		rellenoBarra.Size = UDim2.fromScale(0, 1)
		return
	end

	if datos.completada then
		lblProgreso.Text = string.format("%s: ¡MAESTRÍA!", plural)
		rellenoBarra.Size = UDim2.fromScale(1, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.VerdeActivo
	else
		lblProgreso.Text = string.format("%s (F%d): %d/%d", plural, datos.fase, datos.progreso, datos.objetivo)
		local pct = math.clamp(datos.progreso / math.max(1, datos.objetivo), 0, 1)
		rellenoBarra.Size = UDim2.fromScale(pct, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.Oro
	end
end

local function desbloquearHUD()
	if not cazadorDesbloqueado then
		cazadorDesbloqueado = true
	end
	panel.Visible = true
	actualizarHUD()
end

player:GetAttributeChangedSignal("MisionesCazadorActivas"):Connect(function()
	if player:GetAttribute("MisionesCazadorActivas") == true then
		desbloquearHUD()
	end
end)

btnPrev.Activated:Connect(function()
	indiceActual = if indiceActual <= 1 then #ORDEN_ENEMIGOS else indiceActual - 1
	actualizarHUD()
end)

btnNext.Activated:Connect(function()
	indiceActual = if indiceActual >= #ORDEN_ENEMIGOS then 1 else indiceActual + 1
	actualizarHUD()
end)

SincronizarCaza.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.estado) == "table" then
		estadoCaza = payload.estado
	end
	if type(payload.ultimoEnemigo) == "string" then
		local pos = table.find(ORDEN_ENEMIGOS, payload.ultimoEnemigo)
		if pos then
			indiceActual = pos
		end
	end
	if payload.activa == true then
		desbloquearHUD()
	else
		actualizarHUD()
	end

	if cazadorDesbloqueado and type(payload.faseCompletada) == "number" then
		local nombreEnemigo = tostring(payload.ultimoEnemigo or "")
		lblBanner.Text = string.format("¡Caza de %s (Fase %d) completada!", PLURALES[nombreEnemigo] or nombreEnemigo, payload.faseCompletada)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	end
end)

-- Carga inicial silenciosa (no muestra el panel hasta hablar con el Cazador)
task.spawn(function()
	local ok, inicial = pcall(function()
		return ObtenerEstadoCaza:InvokeServer()
	end)
	if ok and type(inicial) == "table" then
		estadoCaza = inicial
		actualizarHUD()
	end
end)