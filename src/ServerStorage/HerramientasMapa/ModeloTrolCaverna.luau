--!strict
--[[
ModeloTrolCaverna (ModuleScript): TROL DE LAS CAVERNAS, enemigo Nv 7 (ConfigEnemigos.TrolCaverna).

(2026-12-23, v4) Mole encorvada de bloques: lajas de roca en el lomo, quijada articulada con colmillos, rodillas y codos,
brazales de cuero y hierro y maza con pinchos. El modelo y su rig por datos estan en ModelosCriaturas.trol; las poses, en
AnimadorEnemigos.POSES.TrolCavernaArt. Sustituye a la malla importada TrolCaverna_Articulado_Roblox.glb: `plantilla` se
sigue aceptando para no cambiar a quien llama, pero ya no se usa.

Uso:  M.crear(padre, plantilla, cfSuelo)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
]]

local ModeloTrolCaverna = {}

-- Los modelos v2 (2026-12-23) se construyen en ModelosCriaturas. Se clona para usar siempre la version actual en Edit.
local modulo: any = nil
local function criaturas(): any
	if not modulo then
		local original = game:GetService("ServerStorage"):WaitForChild("HerramientasMapa"):WaitForChild("ModelosCriaturas")
		modulo = (require :: any)(original:Clone())
	end
	return modulo
end

-- Nombre de la pieza sin el sufijo que a veces anade el importador (".001")
local function limpio(nombre: string): string
	return (string.gsub(nombre, "%.%d+$", ""))
end

-- true si 'modelo' es el Trol articulado importado (sin Humanoid y con marcadores de pivote)
function ModeloTrolCaverna.esPlantilla(modelo: Instance): boolean
	if not modelo:IsA("Model") or modelo:FindFirstChildWhichIsA("Humanoid", true) then
		return false
	end
	-- (2026-12-07) Pivote_Torso solo no basta: los esqueletos (ModeloEsqueleto) tambien lo traen. El Trol se
	-- distingue por su Maza articulada.
	local torso, maza = false, false
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			if n == "Pivote_Torso" then
				torso = true
			elseif n == "Pivote_Maza" or n == "Maza" then
				maza = true
			end
		end
	end
	return torso and maza
end

export type Informe = { piezas: number, pivotes: number, soldadas: number }

function ModeloTrolCaverna.crear(padre: Instance, _plantilla: Model?, cfSuelo: CFrame): (Model, Informe)
	local m = criaturas().trol(padre, cfSuelo, math.floor(cfSuelo.Position.X * 7 + cfSuelo.Position.Z * 13)) :: Model
	local informe: Informe = { piezas = 0, pivotes = 0, soldadas = 0 }
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			informe.piezas += 1
			if d:GetAttribute("RolIA") then
				informe.pivotes += 1
			elseif d:GetAttribute("SoldarA") then
				informe.soldadas += 1
			end
		end
	end
	return m, informe
end

return ModeloTrolCaverna
