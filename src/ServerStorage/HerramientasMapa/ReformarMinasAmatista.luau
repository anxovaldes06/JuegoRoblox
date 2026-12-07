--!strict
-- ReformarMinasAmatista (ModuleScript de HerramientasMapa, 2026-12-06): aplica al mapa ACTUAL, sin reconstruir toda
-- la zona (vetas, enemigos y cristales se quedan como estan), los dos cambios de ZonaMinasAmatista:
--   1. Rampa nueva: talla el plano de pendiente constante (ZonaMinasAmatista.tallarRampa) y sustituye el entibado
--      antiguo (Decoracion.EntibadoRampa) por Decoracion.RampaAmatista (pasarela, barandillas, via con vagoneta,
--      entibado con faroles calidos -> violetas, cristales en las paredes, rellano con cajas y torno).
--   2. Sellado: recrece la roca por fuera hasta que haya >= ZonaMinasAmatista.GROSOR_SELLADO (20) studs entre
--      cualquier hueco de la mina y el exterior (la sala este se asomaba a la pradera en x ~ -566).
-- En Edit (idempotente, deshacer con Ctrl+Z):
--     require(game.ServerStorage.HerramientasMapa.ReformarMinasAmatista).ejecutar()
-- La logica vive en ZonaMinasAmatista: reconstruir la zona entera (CrearZonaMinasAmatista o las Minas de Hierro)
-- produce el mismo resultado.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ReformarMinasAmatista = {}

export type Informe = {
	rampa: string,
	terrenoAsoma: number,
	piezasRampa: number,
	retiradas: { string },
	solapes: { string },
	sellado: string,
	ladera: string,
	fugas: { string },
	enterradas: { string },
	sinAnclar: number,
}

-- require de una copia: en Edit require cachea el modulo y no veria cambios posteriores
local function cargar(nombre: string): any
	local h = ServerStorage:FindFirstChild("HerramientasMapa")
	local m = h and h:FindFirstChild(nombre)
	assert(m and m:IsA("ModuleScript"), "Falta ServerStorage.HerramientasMapa." .. nombre)
	local copia = m:Clone()
	copia.Parent = h
	local ok, res = pcall(require, copia)
	copia:Destroy()
	assert(ok, "Error al cargar " .. nombre .. ": " .. tostring(res))
	return res
end

function ReformarMinasAmatista.ejecutar(): Informe
	local Zona = cargar("ZonaMinasAmatista")
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local zona = mapa and mapa:FindFirstChild("ZonaMinasAmatista")
	assert(zona, "No existe Workspace.MapaMedieval.ZonaMinasAmatista (construye antes la zona)")
	local deco = zona:FindFirstChild("Decoracion")
	assert(deco, "Falta ZonaMinasAmatista.Decoracion")

	local informe: Informe = {
		rampa = "",
		terrenoAsoma = 0,
		piezasRampa = 0,
		retiradas = {},
		solapes = {},
		sellado = "",
		ladera = "",
		fugas = {},
		enterradas = {},
		sinAnclar = 0,
	}

	local grabacion = ChangeHistoryService:TryBeginRecording("ReformarMinasAmatista")
	local ok, err = pcall(function()
		-- 1. Rampa
		for _, n in ipairs({ "EntibadoRampa", "RampaAmatista" }) do
			local viejo = deco:FindFirstChild(n)
			if viejo then
				viejo:Destroy()
			end
		end
		Zona.tallarRampa()
		task.wait(0.6)
		local rampa = Zona.decorarRampa(deco) :: Folder
		local _, largo = Zona.marcoRampa(0)
		local R = Zona.RAMPA
		informe.rampa = string.format("plano de z %d (y 0) a z %d (y %d), %.1f studs, %.1f grados", R.zArriba, R.zAbajo, Zona.Y_SUELO, largo, math.deg(math.asin(-Zona.Y_SUELO / largo)))
		for _, d in ipairs(rampa:GetDescendants()) do
			if d:IsA("BasePart") then
				informe.piezasRampa += 1
			end
		end

		-- Terreno que asoma por encima de la pasarela (rejilla sobre los tablones)
		local soloTerreno = RaycastParams.new()
		soloTerreno.FilterType = Enum.RaycastFilterType.Include
		soloTerreno.FilterDescendantsInstances = { Workspace.Terrain }
		local s = 0.5
		while s < largo - 0.5 do
			local cf = Zona.marcoRampa(s)
			for _, x in ipairs({ -4, -2, 0, 2, 4 }) do
				local arriba = (cf * CFrame.new(x, 3, 0)).Position
				local r = Workspace:Raycast(arriba, cf.UpVector * -3.5, soloTerreno)
				-- (la cara superior de los tablones esta a 2.65 del origen del rayo)
				if r and (r.Position - arriba).Magnitude < 2.6 then
					informe.terrenoAsoma += 1
				end
			end
			s += 1
		end

		-- Decoracion antigua de la zona que choca con la rampa nueva: los cristales y espeleotemas se retiran (se
		-- regeneran al reconstruir la zona); lo demas solo se informa
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { zona }
		params.RespectCanCollide = false
		local vistos: { [Instance]: boolean } = {}
		for _, d in ipairs(rampa:GetDescendants()) do
			if d:IsA("BasePart") and (d.CanCollide or d.Name == "Carril" or d.Name == "Traviesa") then
				for _, otra in ipairs(Workspace:GetPartsInPart(d, params)) do
					if not otra:IsDescendantOf(rampa) then
						-- Elemento (Model) dentro de su carpeta de decoracion
						local e: Instance = otra
						while e.Parent and e.Parent ~= deco and e.Parent ~= zona and not (e.Parent:IsA("Folder") and (e.Parent.Parent == deco or e.Parent.Parent == zona)) do
							e = e.Parent
						end
						if not vistos[e] then
							vistos[e] = true
							local carpeta = e.Parent and e.Parent.Name or "?"
							if carpeta == "Cristales" or carpeta == "Espeleotemas" then
								table.insert(informe.retiradas, carpeta .. "/" .. e.Name)
								e:Destroy()
							else
								table.insert(informe.solapes, d.Name .. " x " .. e:GetFullName())
							end
						end
					end
				end
			end
		end

		-- 2. Sellado
		local sellado = Zona.sellar()
		informe.sellado = string.format("%d celdas de roca en %d pasadas, grosor minimo %.0f studs", sellado.rellenos, sellado.pasadas, sellado.grosorMinimo)
		informe.fugas = sellado.fugas
		informe.enterradas = sellado.enterradas
		-- 3. Ladera natural sobre la roca anadida (material de la cordillera y salientes)
		local ladera = Zona.naturalizarLadera()
		informe.ladera = string.format("%d pinchos quitados, pie de ladera %d voxeles, %d pintados, %d salientes", ladera.pinchos, ladera.pie, ladera.pintados, ladera.salientes)
		-- Comprobacion final del sellado (la ladera solo anade, pero se mide igual)
		task.wait(0.6)
		local final = Zona.sellar()
		informe.sellado ..= string.format(" | tras la ladera: %d celdas, grosor minimo %.0f, fugas %d", final.rellenos, final.grosorMinimo, #final.fugas)
		informe.fugas = final.fugas

		-- (los enemigos no van anclados a proposito: solo se mira la decoracion y las vetas)
		for _, raiz in ipairs({ deco, zona:FindFirstChild("Formaciones") }) do
			for _, d in ipairs((raiz :: Instance):GetDescendants()) do
				if d:IsA("BasePart") and not d.Anchored then
					informe.sinAnclar += 1
				end
			end
		end
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[ReformarMinasAmatista] " .. tostring(err), 0)
	end
	return informe
end

return ReformarMinasAmatista
