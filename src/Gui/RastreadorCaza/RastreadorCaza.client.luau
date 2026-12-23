--!strict
-- RastreadorCaza (StarterGui.RastreadorCaza.RastreadorCaza)
-- Panel lateral eliminado para evitar duplicados con el panel superior de misiones.
-- Conserva unicamente el aviso breve al completar o cobrar una fase de caza.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local gui = script.Parent :: ScreenGui
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SincronizarCaza = Remotes:WaitForChild("SincronizarCaza") :: RemoteEvent

MedievalUI.prepararScreenGui(gui, 12)

local PLURALES: { [string]: string } = {
	Duende = "Duendes",
	Bandido = "Bandidos",
	["Araña"] = "Arañas",
	Lobo = "Lobos",
	Golem = "Gólems de Cuarzo",
	GolemCarbon = "Gólems de Carbón",
	TrolCaverna = "Troles de las Cavernas",
	GuardianAmatista = "Guardianes de Amatista",
	EspirituAmatista = "Espíritus Amatista",
	Esqueleto = "Esqueletos",
	DuendeEspora = "Duendes de Esporas",
}

local bannerLogro = MedievalUI.panelMadera(
	gui,
	"BannerFaseCompletada",
	UDim2.fromScale(0.5, 0.14),
	UDim2.fromScale(0.26, 0.05),
	Vector2.new(0.5, 0)
)
bannerLogro.Visible = false
MedievalUI.limitarTamano(bannerLogro, Vector2.new(180, 34), Vector2.new(310, 46))

local lblBanner = MedievalUI.etiqueta(
	bannerLogro,
	"TextoLogro",
	"",
	UDim2.fromScale(0.05, 0.14),
	UDim2.fromScale(0.9, 0.72),
	MedievalUI.Paleta.OroBrillante,
	MedievalUI.Fuentes.Titulo
)

SincronizarCaza.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local nombreEnemigo = tostring(payload.ultimoEnemigo or "")
	local plural = PLURALES[nombreEnemigo] or nombreEnemigo

	if payload.listaParaEntregar == true then
		lblBanner.Text = string.format("¡Caza de %s lista! Vuelve al Cazador", plural)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	elseif type(payload.faseEntregada) == "number" then
		lblBanner.Text = string.format("¡Recompensa de %s cobrada!", plural)
		bannerLogro.Visible = true
		task.delay(3, function()
			bannerLogro.Visible = false
		end)
	end
end)