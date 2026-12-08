--!strict
-- IluminacionCementerio (HerramientasMapa, Command Bar, idempotente, Ctrl+Z)
-- Uso en Edit: loadstring(game.ServerStorage.HerramientasMapa.IluminacionCementerio.Source)()
-- Convierte las mallas "Luz_*" del cementerio importado en Neon y les pone su PointLight (atributo CementerioFX).
-- Ancla todo y marca el modelo Indestructible. NO toca Lighting: la noche la gestiona CicloDiaNoche.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Workspace = game:GetService("Workspace")

local NOMBRE = "Cementerio_ZonaJefe"

type Ajuste = { color: Color3, rango: number, brillo: number, sombras: boolean }
local AJUSTES: { [string]: Ajuste } = {
	-- (2026-12-07) Faroles con luz tenue y fria (igual que HerramientasMapa.ZonaCementerio)
	Luz_Faroles = { color = Color3.fromRGB(150, 186, 255), rango = 13, brillo = 0.7, sombras = false },
	Luz_Antorchas = { color = Color3.fromRGB(255, 150, 50), rango = 20, brillo = 2.0, sombras = true },
	Luz_Cristal = { color = Color3.fromRGB(96, 240, 230), rango = 45, brillo = 3.0, sombras = true },
	Luz_Runas = { color = Color3.fromRGB(80, 226, 214), rango = 22, brillo = 1.2, sombras = false },
	Luz_Velas = { color = Color3.fromRGB(255, 214, 140), rango = 8, brillo = 1.0, sombras = false },
}

local modelo = Workspace:FindFirstChild(NOMBRE, true)
if not modelo or not modelo:IsA("Model") then
	-- (2026-12-08) El cementerio importado se sustituyo por el generado por HerramientasMapa.ZonaCementerio (luces
	-- incluidas); el original esta guardado en ServerStorage.RespaldoCementerio.ModeloImportado.
	warn("[IluminacionCementerio] No hay Workspace." .. NOMBRE .. ": el Cementerio lo genera ahora ZonaCementerio (sin nada que hacer)")
	return
end

local grabacion = ChangeHistoryService:TryBeginRecording("IluminacionCementerio")
local ok, err = pcall(function()
	local luces, piezas = 0, 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			piezas += 1
			d.Anchored = true
			d.Locked = true
			local base = (string.gsub(d.Name, "_%d+$", ""))
			local a = AJUSTES[base]
			if a then
				for _, h in ipairs(d:GetChildren()) do
					if h:IsA("SurfaceAppearance") or (h:IsA("PointLight") and h:GetAttribute("CementerioFX")) then
						h:Destroy()
					end
				end
				if d:IsA("MeshPart") then
					(d :: MeshPart).TextureID = ""
				end
				d.Material = Enum.Material.Neon
				d.Color = a.color
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				local luz = Instance.new("PointLight")
				luz.Color, luz.Range, luz.Brightness, luz.Shadows = a.color, a.rango, a.brillo, a.sombras
				luz:SetAttribute("CementerioFX", true)
				luz.Parent = d
				luces += 1
			end
		end
	end
	modelo:SetAttribute("Indestructible", true)
	print(("[IluminacionCementerio] OK: %d piezas ancladas, %d luces"):format(piezas, luces))
end)
if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	warn(err)
end