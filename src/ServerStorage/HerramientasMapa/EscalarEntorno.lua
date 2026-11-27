--[[
EscalarEntorno: reescala x1.6 edificios, puertas, arboles y farolas (Model:ScaleTo) para que tengan
proporciones realistas respecto al avatar R15/R6.

USO (una sola vez, en modo Edit):
  * Pega este archivo entero en la Command Bar (View > Command Bar) y pulsa Enter, o ejecuta:
      loadstring(game.ServerStorage.HerramientasMapa.EscalarEntorno.Source)()
  * Se puede deshacer con Ctrl+Z (queda registrado en ChangeHistoryService).
  * Despues ejecuta ColocarCasaAlquimista para volver a encajar la casa en su parcela.

QUE HACE (lista OBJETIVOS, rutas desde Workspace)
  * "grupo": la carpeta o el modelo entero como UN bloque, piezas sueltas incluidas (los puestos de la
    plaza son cientos de Part dentro de una Folder). Se mete un momento en un Model temporal cuyo pivote
    es el centro de su base, se hace ScaleTo y se devuelve a su sitio: crece hacia arriba y hacia los
    lados sin hundirse. Los NPC de la lista NPCS que esten dentro del grupo se recolocan (misma posicion
    relativa y a la nueva altura del suelo) SIN cambiarles el tamano.
  * "modelos": cada Model de dentro (recorriendo Folders, sin entrar en submodelos) se escala en su
    sitio y se vuelve a apoyar en la cota en la que estaba (arboles en laderas incluidos).
  * Se salta todo lo que tenga Humanoid (enemigos) y lo ya escalado (atributo EscaladoEntorno), asi que
    ejecutarlo dos veces no duplica la escala.
  * NO separa los objetos entre si: el Terrain (suelo, rio, calles pintadas, montanas) no se escala, y
    con las posiciones x1.6 los edificios acabarian fuera de sus calles y parcelas.

NOTA: Workspace.MapaMedieval lo regenera ConstruirMapaMedieval_Completo; si lo reconstruyes, la escala se
pierde: vuelve a ejecutar esto (y ColocarCasaAlquimista).
]]

-------------------------------------------------------------------------------
-- CONFIGURACION
-------------------------------------------------------------------------------
local FACTOR = 1.6

local OBJETIVOS: { { string } } = {
	-- Edificios y puestos (bloques enteros)
	{ "CasaAlquimista", "grupo" },
	{ "MapaMedieval.Herreria", "grupo" },
	{ "MapaMedieval.TiendaMercader", "grupo" },
	{ "MapaMedieval.ZonaCazador", "grupo" },
	{ "MapaMedieval.TablonPlaza", "grupo" },
	-- Farolas
	{ "MapaMedieval.Plaza.Farolas", "modelos" },
	{ "MapaMedieval.Caminos.Farolas", "modelos" },
	-- Arboles
	{ "MapaMedieval.Vegetacion.Arboledas", "modelos" },
	{ "MapaMedieval.Terreno.PinosCordillera", "modelos" },
	{ "MapaMedieval.ZonaBosque.Arboles", "modelos" },
	{ "MapaMedieval.ZonaTela.Arboles", "modelos" },
	{ "MapaMedieval.ZonaGoblins.Arboles", "modelos" },
	{ "MapaMedieval.ZonaBandidos.Arboles", "modelos" },
}

-- NPC que atienden un puesto: se recolocan con el puesto, sin escalarlos
local NPCS = { "NPC_Herrero", "NPC_Mercader", "NPC_Cazador", "NPC_Alquimista" }
-------------------------------------------------------------------------------

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local function buscar(ruta: string): Instance?
	local actual: Instance? = workspace
	for _, nombre in ipairs(string.split(ruta, ".")) do
		actual = actual and actual:FindFirstChild(nombre)
	end
	return actual
end

-- Caja envolvente en ejes del MUNDO (GetBoundingBox usa la orientacion del pivote)
local function cajaMundo(raiz: Instance): (Vector3?, Vector3?)
	local mn, mx = nil :: Vector3?, nil :: Vector3?
	local function revisar(p: BasePart)
		local cf, s = p.CFrame, p.Size / 2
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local e = Vector3.new(
			math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
			math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
			math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
		)
		mn = if mn then mn:Min(cf.Position - e) else cf.Position - e
		mx = if mx then mx:Max(cf.Position + e) else cf.Position + e
	end
	if raiz:IsA("BasePart") then
		revisar(raiz)
	end
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") then
			revisar(d)
		end
	end
	return mn, mx
end

local resumen: { string } = {}
local errores = 0

-- Un bloque entero (Folder o Model) escalado desde el centro de su base
local function escalarGrupo(objetivo: Instance, ruta: string)
	if objetivo:GetAttribute("EscaladoEntorno") then
		table.insert(resumen, ruta .. ": ya escalado")
		return
	end
	local mn, mx = cajaMundo(objetivo)
	if not mn or not mx then
		return
	end
	local base = Vector3.new((mn.X + mx.X) / 2, mn.Y, (mn.Z + mx.Z) / 2)

	-- NPC dentro del grupo (antes de escalar)
	local npcs: { { Model } } = {}
	for _, nombre in ipairs(NPCS) do
		local npc = workspace:FindFirstChild(nombre)
		if npc and npc:IsA("Model") then
			local p = npc:GetPivot().Position
			if p.X >= mn.X - 3 and p.X <= mx.X + 3 and p.Z >= mn.Z - 3 and p.Z <= mx.Z + 3 then
				table.insert(npcs, { npc })
			end
		end
	end

	local padre = objetivo.Parent
	local temporal = Instance.new("Model")
	temporal.Name = "_EscalarEntorno"
	temporal.WorldPivot = CFrame.new(base)
	temporal.Parent = padre
	objetivo.Parent = temporal
	local ok, err = pcall(function()
		temporal:ScaleTo(FACTOR)
	end)
	objetivo.Parent = padre
	temporal:Destroy()
	if not ok then
		errores += 1
		warn("[EscalarEntorno] " .. ruta .. ": " .. tostring(err))
		return
	end
	objetivo:SetAttribute("EscaladoEntorno", FACTOR)
	table.insert(resumen, string.format("%s: bloque x%.2f (alto %.1f -> %.1f)", ruta, FACTOR, mx.Y - mn.Y, (mx.Y - mn.Y) * FACTOR))

	for _, e in ipairs(npcs) do
		local npc = e[1]
		local nmn = cajaMundo(npc)
		local p = npc:GetPivot()
		local pies = if nmn then nmn.Y else p.Position.Y
		-- misma posicion relativa en el puesto y a la nueva altura de su suelo
		local nuevoX = base.X + (p.Position.X - base.X) * FACTOR
		local nuevoZ = base.Z + (p.Position.Z - base.Z) * FACTOR
		local nuevosPies = base.Y + (pies - base.Y) * FACTOR
		npc:PivotTo(p + Vector3.new(nuevoX - p.Position.X, nuevosPies - pies, nuevoZ - p.Position.Z))
		table.insert(resumen, "  " .. npc.Name .. " recolocado")
	end
end

-- Cada Model por separado, en su sitio y apoyado en la misma cota
local function escalarModelos(contenedor: Instance, ruta: string)
	local escalados, saltados = 0, 0
	local function recorrer(c: Instance)
		for _, hijo in ipairs(c:GetChildren()) do
			if hijo:IsA("Model") then
				if hijo:FindFirstChildOfClass("Humanoid") then
					continue
				end
				if hijo:GetAttribute("EscaladoEntorno") then
					saltados += 1
					continue
				end
				local antes = cajaMundo(hijo)
				local ok, err = pcall(function()
					hijo:ScaleTo(hijo:GetScale() * FACTOR)
				end)
				if not ok then
					errores += 1
					warn("[EscalarEntorno] " .. hijo:GetFullName() .. ": " .. tostring(err))
					continue
				end
				local despues = cajaMundo(hijo)
				if antes and despues then
					hijo:PivotTo(hijo:GetPivot() + Vector3.new(0, antes.Y - despues.Y, 0))
				end
				hijo:SetAttribute("EscaladoEntorno", FACTOR)
				escalados += 1
				if escalados % 50 == 0 then
					task.wait() -- no congelar Studio
				end
			elseif hijo:IsA("Folder") then
				recorrer(hijo)
			end
		end
	end
	recorrer(contenedor)
	table.insert(resumen, string.format("%s: %d modelos x%.2f, %d ya escalados", ruta, escalados, FACTOR, saltados))
end

local t0 = os.clock()
local grabacion = ChangeHistoryService:TryBeginRecording("EscalarEntorno x" .. FACTOR)
for _, o in ipairs(OBJETIVOS) do
	local ruta, modo = o[1], o[2]
	local objetivo = buscar(ruta)
	if not objetivo then
		table.insert(resumen, ruta .. ": no existe (saltado)")
	elseif modo == "grupo" then
		escalarGrupo(objetivo, ruta)
	else
		escalarModelos(objetivo, ruta)
	end
end
if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

print("[EscalarEntorno]\n" .. table.concat(resumen, "\n"))
print(string.format("[EscalarEntorno] Terminado en %.1f s, %d errores. Ejecuta ColocarCasaAlquimista para reencajar la casa.", os.clock() - t0, errores))
