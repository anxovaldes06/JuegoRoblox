--!strict
-- RastreadorCaza (StarterGui.RastreadorCaza.RastreadorCaza)
-- Bloque ligero en el HUD que muestra el progreso activo de las misiones del cazador.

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

-- ============================================================================
-- BLOQUE LIGERO EN HUD (ESQUINA SUPERIOR DERECHA, BAJO BOTONES DE ACCESO)
-- ============================================================================
local panel = MedievalUI.panelMadera(
	gui,
	"PanelRastreadorCaza",
	UDim2.fromScale(0.985, 0.145),
	UDim2.fromScale(0.22, 0.082),
	Vector2.new(1, 0)
)
panel.BackgroundTransparency = 0.16
MedievalUI.limitarTamano(panel, Vector2.new(165, 50), Vector2.new(285, 74))

local lblCabecera = MedievalUI.etiqueta(
	panel,
	"CabeceraCaza",
	"CONTRATO DE CAZA (FASE 1/3)",
	UDim2.fromScale(0.16, 0.1),
	UDim2.fromScale(0.68, 0.28),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Negrita
)

local lblProgreso = MedievalUI.etiqueta(
	panel,
	"ProgresoCaza",
	"Caza de Lobos: 0/5",
	UDim2.fromScale(0.16, 0.38),
	UDim2.fromScale(0.68, 0.34),
	MedievalUI.Paleta.TextoClaro,
	MedievalUI.Fuentes.Cuerpo
)

-- Barra de progreso visual
local fondoBarra = Instance.new("Frame")
fondoBarra.Position = UDim2.fromScale(0.16, 0.77)
fondoBarra.Size = UDim2.fromScale(0.68, 0.11)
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

-- Botones táctiles/clic para alternar entre los 4 enemigos
local btnPrev = MedievalUI.botonMedieval(panel, "Prev", "<", UDim2.fromScale(0.02, 0.15), UDim2.fromScale(0.12, 0.7))
local btnNext = MedievalUI.botonMedieval(panel, "Next", ">", UDim2.fromScale(0.86, 0.15), UDim2.fromScale(0.12, 0.7))

-- Banner temporal al completar una fase
local bannerLogro = MedievalUI.panelMadera(
	gui,
	"BannerFaseCompletada",
	UDim2.fromScale(0.5, 0.22),
	UDim2.fromScale(0.36, 0.085),
	Vector2.new(0.5, 0)
)
bannerLogro.Visible = false
MedievalUI.limitarTamano(bannerLogro, Vector2.new(230, 52), Vector2.new(440, 78))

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
		lblCabecera.Text = "CONTRATO DE CAZA (FASE 1/3)"
		lblProgreso.Text = string.format("Caza de %s: 0/5", plural)
		rellenoBarra.Size = UDim2.fromScale(0, 1)
		return
	end

	if datos.completada then
		lblCabecera.Text = "CONTRATO COMPLETADO"
		lblProgreso.Text = string.format("Caza de %s: ¡MAESTRÍA!", plural)
		rellenoBarra.Size = UDim2.fromScale(1, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.VerdeActivo
	else
		lblCabecera.Text = string.format("CONTRATO DE CAZA (FASE %d/3)", datos.fase)
		lblProgreso.Text = string.format("Caza de %s: %d/%d", plural, datos.progreso, datos.objetivo)
		local pct = math.clamp(datos.progreso / math.max(1, datos.objetivo), 0, 1)
		rellenoBarra.Size = UDim2.fromScale(pct, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.Oro
	end
end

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
	actualizarHUD()

	if type(payload.faseCompletada) == "number" then
		local nombreEnemigo = tostring(payload.ultimoEnemigo or "")
		lblBanner.Text = string.format("¡Caza de %s (Fase %d) completada!", PLURALES[nombreEnemigo] or nombreEnemigo, payload.faseCompletada)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	end
end)

-- Carga inicial desde el servidor
task.spawn(function()
	local ok, inicial = pcall(function()
		return ObtenerEstadoCaza:InvokeServer()
	end)
	if ok and type(inicial) == "table" then
		estadoCaza = inicial
		actualizarHUD()
	end
end)