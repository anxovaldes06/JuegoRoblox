--!strict
-- RastreadorCaza (StarterGui.RastreadorCaza.RastreadorCaza)
-- Bloque compacto en el HUD que muestra las misiones activas del cazador o si no hay ninguna.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local _player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SincronizarCaza = Remotes:WaitForChild("SincronizarCaza") :: RemoteEvent
local ObtenerEstadoCaza = Remotes:WaitForChild("ObtenerEstadoCaza") :: RemoteFunction

MedievalUI.prepararScreenGui(gui, 12)

local ORDEN_ENEMIGOS = { "Lobo", "Golem", "Araña", "Bandido" }
local PLURALES: { [string]: string } = {
	Lobo = "Lobos",
	Golem = "Golems",
	["Araña"] = "Arañas",
	Bandido = "Bandidos",
}

local indiceActual = 1
local estadoCaza: { [string]: any } = {}

-- ============================================================================
-- BLOQUE COMPACTO EN HUD
-- ============================================================================
local panel = MedievalUI.panelMadera(
	gui,
	"PanelRastreadorCaza",
	UDim2.fromScale(0.985, 0.135),
	UDim2.fromScale(0.165, 0.056),
	Vector2.new(1, 0)
)
panel.BackgroundTransparency = 0.18
MedievalUI.limitarTamano(panel, Vector2.new(135, 38), Vector2.new(210, 52))

local lblCabecera = MedievalUI.etiqueta(
	panel,
	"CabeceraCaza",
	"MISIONES DE CAZA",
	UDim2.fromScale(0.15, 0.08),
	UDim2.fromScale(0.70, 0.30),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Negrita
)

local lblProgreso = MedievalUI.etiqueta(
	panel,
	"ProgresoCaza",
	"Sin misiones activas",
	UDim2.fromScale(0.15, 0.38),
	UDim2.fromScale(0.70, 0.36),
	MedievalUI.Paleta.TextoSecundario,
	MedievalUI.Fuentes.Cuerpo
)

local fondoBarra = Instance.new("Frame")
fondoBarra.Position = UDim2.fromScale(0.15, 0.78)
fondoBarra.Size = UDim2.fromScale(0.70, 0.10)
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

-- Botones compactos para alternar contrato (sin el minimo tactil de 44x44 px)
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

local bannerLogro = MedievalUI.panelMadera(
	gui,
	"BannerFaseCompletada",
	UDim2.fromScale(0.5, 0.20),
	UDim2.fromScale(0.28, 0.058),
	Vector2.new(0.5, 0)
)
bannerLogro.Visible = false
MedievalUI.limitarTamano(bannerLogro, Vector2.new(190, 38), Vector2.new(340, 52))

local lblBanner = MedievalUI.etiqueta(
	bannerLogro,
	"TextoLogro",
	"¡MISIÓN LISTA PARA ENTREGAR!",
	UDim2.fromScale(0.05, 0.14),
	UDim2.fromScale(0.9, 0.72),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo
)

local function obtenerActivas(): { string }
	local activas: { string } = {}
	for _, enemigo in ipairs(ORDEN_ENEMIGOS) do
		local datos = estadoCaza[enemigo]
		if datos and (datos.estado == "EnCurso" or datos.estado == "ListaParaEntregar") then
			table.insert(activas, enemigo)
		end
	end
	return activas
end

local function actualizarHUD()
	local activas = obtenerActivas()
	local hayVarias = #activas > 1
	btnPrev.Visible = hayVarias
	btnNext.Visible = hayVarias

	if #activas == 0 then
		lblCabecera.Text = "MISIONES DE CAZA"
		lblProgreso.Text = "Sin misiones activas"
		lblProgreso.TextColor3 = MedievalUI.Paleta.TextoSecundario
		rellenoBarra.Size = UDim2.fromScale(0, 1)
		return
	end

	if indiceActual > #activas or indiceActual < 1 then
		indiceActual = 1
	end

	local enemigo = activas[indiceActual]
	local datos = estadoCaza[enemigo]
	local plural = PLURALES[enemigo] or enemigo

	if datos.estado == "ListaParaEntregar" then
		lblCabecera.Text = string.format("CAZA DE %s (%d/3)", string.upper(plural), datos.fase)
		lblProgreso.Text = string.format("¡ENTREGAR! (%d/%d)", datos.progreso, datos.objetivo)
		lblProgreso.TextColor3 = MedievalUI.Paleta.VerdeActivo
		rellenoBarra.Size = UDim2.fromScale(1, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.VerdeActivo
	else
		lblCabecera.Text = string.format("CAZA DE %s (%d/3)", string.upper(plural), datos.fase)
		lblProgreso.Text = string.format("%s: %d/%d", plural, datos.progreso, datos.objetivo)
		lblProgreso.TextColor3 = MedievalUI.Paleta.TextoClaro
		local pct = math.clamp(datos.progreso / math.max(1, datos.objetivo), 0, 1)
		rellenoBarra.Size = UDim2.fromScale(pct, 1)
		rellenoBarra.BackgroundColor3 = MedievalUI.Paleta.Oro
	end
end

btnPrev.Activated:Connect(function()
	local activas = obtenerActivas()
	if #activas > 1 then
		indiceActual = if indiceActual <= 1 then #activas else indiceActual - 1
		actualizarHUD()
	end
end)

btnNext.Activated:Connect(function()
	local activas = obtenerActivas()
	if #activas > 1 then
		indiceActual = if indiceActual >= #activas then 1 else indiceActual + 1
		actualizarHUD()
	end
end)

SincronizarCaza.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.estado) == "table" then
		estadoCaza = payload.estado
	end
	if type(payload.ultimoEnemigo) == "string" then
		local activas = obtenerActivas()
		local pos = table.find(activas, payload.ultimoEnemigo)
		if pos then
			indiceActual = pos
		end
	end
	actualizarHUD()

	if payload.listaParaEntregar == true then
		local nombreEnemigo = tostring(payload.ultimoEnemigo or "")
		lblBanner.Text = string.format("¡%s listo! Entrega al Cazador", PLURALES[nombreEnemigo] or nombreEnemigo)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	elseif type(payload.faseEntregada) == "number" then
		local nombreEnemigo = tostring(payload.ultimoEnemigo or "")
		lblBanner.Text = string.format("¡Recompensa de %s cobrada!", PLURALES[nombreEnemigo] or nombreEnemigo)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	end
end)

task.spawn(function()
	local ok, inicial = pcall(function()
		return ObtenerEstadoCaza:InvokeServer()
	end)
	if ok and type(inicial) == "table" then
		estadoCaza = inicial
		actualizarHUD()
	end
end)