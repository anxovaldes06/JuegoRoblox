--!strict
--[[
ColocarEnemigosPueblo (2026-11-30): (re)construye los enemigos Nv 7 que estan junto al pueblo, sueltos en
Workspace: GuardianAmatista y EspirituAmatista. Provisional: mas adelante cada uno tendra su propia zona.
Desde el 2026-12-01 el TrolCaverna (Trol de las Cavernas) vive en las Minas de Hierro (CrearZonaMinasHierro);
aqui solo se guarda su plantilla y se borra el suelto del pueblo. Ejecutar en modo Edit.

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.ColocarEnemigosPueblo.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente.

  1) Plantillas (ServerStorage.PlantillasEnemigos): los modelos importados que esten sueltos en Workspace
     (sin Humanoid) se guardan como plantilla y salen de Workspace:
       Trol articulado              (TrolCaverna_Articulado_Roblox.glb, de generar_trol_articulado.py; con
                                    cualquier nombre: se reconoce por sus marcadores Pivote_*)
       Workspace.Espiritu_Amatista  (EspirituAmatista_Roblox.glb; tambien vale EspirituAmatista[_Roblox])
     Si se vuelve a importar uno, la plantilla nueva sustituye a la anterior.
  2) Enemigos, directamente en Workspace (IAEnemigos y SistemaCombate detectan los Models de Workspace con
     el atributo TipoEnemigo). Si ya existe uno con ese nombre se sustituye EN SU SITIO (misma posicion en el
     suelo y mismo giro); si no, va a su sitio por defecto junto al antiguo sitio del Trol (mirando a +Z):
       GuardianAmatista  10 studs a la derecha del antiguo sitio del Trol
       EspirituAmatista  20 studs a la derecha del antiguo sitio del Trol
     Si falta una plantilla, ese enemigo se salta (y se avisa).
     TROL (2026-12-01): el Trol de las Cavernas ya NO se coloca en el pueblo: vive en las Minas de Hierro
     (HerramientasMapa.CrearZonaMinasHierro / ZonaMinasHierro, 3 Trols en la caverna). Esta herramienta solo
     guarda su plantilla y BORRA cualquier TrolCaverna suelto en Workspace para que no quede duplicado.
  3) Borra las carpetas provisionales anteriores (MapaMedieval.ZonaAmatista y MapaMedieval.EnemigosPueblo).
Los modulos se cargan con loadstring (y no con require) para usar siempre su version actual.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
local function cargarModulo(nombre: string): any
	local modulo = herramientas and herramientas:FindFirstChild(nombre)
	if not modulo or not modulo:IsA("ModuleScript") then
		error("[ColocarEnemigosPueblo] Falta ServerStorage.HerramientasMapa." .. nombre)
	end
	local fn, err = loadstring(modulo.Source, "=" .. nombre)
	if not fn then
		error("[ColocarEnemigosPueblo] error de compilacion en " .. nombre .. ": " .. tostring(err))
	end
	return (fn :: any)()
end
local ModeloTrol = cargarModulo("ModeloTrolCaverna")
local ModeloGuardian = cargarModulo("ModeloGuardianAmatista")
local ModeloEspiritu = cargarModulo("ModeloEspirituAmatista")

local V3 = Vector3.new
-- Medido en Studio (capturas de frente y de perfil): la cara del Trol importado mira a +Z
local FRENTE_TROL = V3(0, 0, 1)
local PUNTO_RESPALDO = V3(-77.6, 0, 81.2) -- sitio original del Trol, por si no hay plantilla
local SEPARACION = 10

local function suelo(x: number, z: number, respaldo: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local r = workspace:Raycast(V3(x, 200, z), V3(0, -400, 0), params)
	return if r then r.Position.Y else respaldo
end

local function esImportado(inst: Instance?): boolean
	return inst ~= nil and inst:IsA("Model") and inst:FindFirstChildWhichIsA("Humanoid", true) == nil
end

local function cfEnSuelo(p: Vector3, frente: Vector3): CFrame
	local b = V3(p.X, suelo(p.X, p.Z, p.Y), p.Z)
	return CFrame.lookAt(b, b + frente)
end

-- Sitio de un enemigo ya colocado (punto del suelo bajo su HumanoidRootPart y hacia donde mira)
local function sitioDe(modelo: Instance?): CFrame?
	if not modelo or not modelo:IsA("Model") or type(modelo:GetAttribute("TipoEnemigo")) ~= "string" then
		return nil
	end
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local mira = V3(raiz.CFrame.LookVector.X, 0, raiz.CFrame.LookVector.Z)
	return cfEnSuelo(raiz.Position, if mira.Magnitude > 1e-3 then mira.Unit else FRENTE_TROL)
end

local grabacion = ChangeHistoryService:TryBeginRecording("ColocarEnemigosPueblo")

local ok, resultado = pcall(function()
	local avisos: { string } = {}
	local plantillas = ServerStorage:FindFirstChild("PlantillasEnemigos")
	if not plantillas then
		plantillas = Instance.new("Folder")
		plantillas.Name = "PlantillasEnemigos"
		plantillas.Parent = ServerStorage
	end

	-- 1) Plantillas. Trol: el articulado importado (TrolCaverna_Articulado_Roblox.glb), con cualquier nombre:
	-- se reconoce por sus marcadores Pivote_*. Sustituye a la plantilla anterior (la segmentada).
	for _, hijo in ipairs(workspace:GetChildren()) do
		if ModeloTrol.esPlantilla(hijo) then
			local t = hijo :: Model
			-- el sitio por defecto del Trol es el original (no donde se haya importado la plantilla)
			local vieja = plantillas:FindFirstChild("TrolCaverna")
			local puntoViejo = vieja and vieja:GetAttribute("PuntoSuelo")
			t:SetAttribute("PuntoSuelo", if typeof(puntoViejo) == "Vector3" then puntoViejo else PUNTO_RESPALDO)
			if vieja then
				vieja:Destroy()
			end
			t.Name = "TrolCaverna"
			t.Parent = plantillas
			table.insert(avisos, "plantilla TrolCaverna (articulada) guardada")
			break
		end
	end
	local espirituWS = workspace:FindFirstChild("Espiritu_Amatista") -- nombre de la escena del .glb (3D Importer)
		or workspace:FindFirstChild("EspirituAmatista_Roblox")
	local suelto = workspace:FindFirstChild("EspirituAmatista")
	if not espirituWS and esImportado(suelto) then
		espirituWS = suelto
	end
	if esImportado(espirituWS) then
		local e = espirituWS :: Model
		e.Name = "EspirituAmatista"
		local vieja = plantillas:FindFirstChild("EspirituAmatista")
		if vieja then
			vieja:Destroy()
		end
		e.Parent = plantillas
		table.insert(avisos, "plantilla EspirituAmatista guardada")
	end
	local plantillaTrol = plantillas:FindFirstChild("TrolCaverna")
	local plantillaEspiritu = plantillas:FindFirstChild("EspirituAmatista")

	-- 2) Sitios: el actual de cada enemigo o, si no existe, el de por defecto junto al Trol
	local puntoAttr = plantillaTrol and plantillaTrol:GetAttribute("PuntoSuelo")
	local punto = if typeof(puntoAttr) == "Vector3" then puntoAttr else PUNTO_RESPALDO
	local derecha = FRENTE_TROL:Cross(V3(0, 1, 0)).Unit
	local sitios: { [string]: CFrame } = {
		TrolCaverna = sitioDe(workspace:FindFirstChild("TrolCaverna")) or cfEnSuelo(punto, FRENTE_TROL),
		GuardianAmatista = sitioDe(workspace:FindFirstChild("GuardianAmatista")) or cfEnSuelo(punto + derecha * SEPARACION, FRENTE_TROL),
		EspirituAmatista = sitioDe(workspace:FindFirstChild("EspirituAmatista"))
			or cfEnSuelo(punto + derecha * SEPARACION * 2, FRENTE_TROL),
	}

	-- El Trol ya no va al pueblo (Minas de Hierro): su entrada solo sirve para borrar el suelto de Workspace
	local hayTrol = plantillaTrol ~= nil and ModeloTrol.esPlantilla(plantillaTrol)
	if not hayTrol then
		table.insert(avisos, "FALTA el Trol articulado: importa TrolCaverna_Articulado_Roblox.glb y dejalo en Workspace")
	end

	-- 3) Quitar lo anterior (enemigos de Workspace con estos nombres y carpetas provisionales)
	for nombre in pairs(sitios) do
		local viejo = workspace:FindFirstChild(nombre)
		if viejo and viejo:IsA("Model") and type(viejo:GetAttribute("TipoEnemigo")) == "string" then
			viejo:Destroy()
		end
	end
	local mapa = workspace:FindFirstChild("MapaMedieval")
	for _, n in ipairs({ "ZonaAmatista", "EnemigosPueblo" }) do
		local c = mapa and mapa:FindFirstChild(n)
		if c then
			c:Destroy()
		end
	end

	local creados: { string } = {}
	table.insert(avisos, "TrolCaverna: ya no se coloca en el pueblo; ejecuta CrearZonaMinasHierro para los Trols de las Minas de Hierro")
	ModeloGuardian.crear(workspace, sitios.GuardianAmatista)
	table.insert(creados, "GuardianAmatista")
	if plantillaEspiritu then
		local _, inf = ModeloEspiritu.crear(workspace, plantillaEspiritu, sitios.EspirituAmatista)
		table.insert(creados, string.format("EspirituAmatista (%d piezas, escala %.2f, %d sin reconocer)", inf.piezas, inf.escala, inf.desconocidas))
	else
		table.insert(avisos, "FALTA la plantilla del Espiritu: importa EspirituAmatista_Roblox.glb y dejalo en Workspace")
	end
	return { creados = creados, avisos = avisos }
end)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	error("[ColocarEnemigosPueblo] " .. tostring(resultado))
end
local r = resultado :: any
for _, a in ipairs(r.avisos) do
	print("[ColocarEnemigosPueblo] " .. a)
end
print("[ColocarEnemigosPueblo] Colocados en Workspace: " .. table.concat(r.creados, ", "))
