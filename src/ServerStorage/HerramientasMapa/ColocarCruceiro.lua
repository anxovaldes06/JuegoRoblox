--[[
	ColocarCruceiro  (Command Bar, modo Edit, idempotente, Ctrl+Z)

	Prepara el cruceiro low poly importado con el 3D Importer:
	  - Lo busca en Workspace (Model "Cruceiro" o cualquier Model con "Cristo" y "Llama_1").
	  - Ancla todo, quita colision a la decoracion pequena y pone ModelStreamingMode = Atomic.
	  - El Cristo pasa a ser de piedra: sin la textura del atlas, material Limestone (caliza) en
	    el mismo crema que la piedra del cruceiro; el granito gris moteado desentonaba y con la luz
	    de las velas se veia marron. La textura original queda en el atributo
	    TexturaOriginal por si se quiere volver atras.
	  - Llamas en Neon y, en cada una, PointLight + SpotLight (en un Attachment) apuntando al Cristo.
	  - Resplandor calido delante del Cristo.
	  - Etiqueta el modelo con "CruceiroVelas" para que AnimacionCruceiro (cliente) haga el parpadeo.
	Todo lo creado lleva CruceiroFX = true y se borra al volver a ejecutar.

	loadstring(game.ServerStorage.HerramientasMapa.ColocarCruceiro.Source)()
]]

local CollectionService = game:GetService("CollectionService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local NOMBRE = "Cruceiro"
local ETIQUETA = "CruceiroVelas"
local COLOR_LUZ = Color3.fromRGB(255, 170, 90)
local COLOR_LLAMA = Color3.fromRGB(255, 190, 70)

local BRILLO_PUNTO = 1.2
local RANGO_PUNTO = 7
local BRILLO_FOCO_TOTAL = 6     -- se reparte entre las llamas
local ANGULO_FOCO = 35
local BRILLO_RESPLANDOR = 1.5

-- Cristo de piedra
local MATERIAL_CRISTO = Enum.Material.Limestone
local COLOR_CRISTO = Color3.fromRGB(206, 192, 174) -- crema, un punto mas oscuro que la cruz

-- piezas decorativas sin colision (el jugador no tropieza con flores ni hierba)
local SIN_COLISION = { llama = true, hierba_piedras = true, jarrones = true, velas = true }

local function buscarModelo()
	local m = workspace:FindFirstChild(NOMBRE)
	if m and m:IsA("Model") then
		return m
	end
	for _, hijo in ipairs(workspace:GetChildren()) do
		if hijo:IsA("Model") and hijo:FindFirstChild("Cristo", true) and hijo:FindFirstChild("Llama_1", true) then
			return hijo
		end
	end
	return nil
end

local function marcar(inst, brilloBase)
	inst:SetAttribute("CruceiroFX", true)
	if brilloBase then
		inst:SetAttribute("BrilloBase", brilloBase)
	end
	return inst
end

local modelo = buscarModelo()
if not modelo then
	warn("[ColocarCruceiro] No encuentro el cruceiro en Workspace. Importa el .fbx y dejalo suelto en Workspace.")
	return
end

local grabacion = ChangeHistoryService:TryBeginRecording("ColocarCruceiro")
local resumen = { llamas = 0, luces = 0, piezas = 0 }

local ok, err = pcall(function()
	modelo.Name = NOMBRE

	-- 1. borrar lo creado en una ejecucion anterior
	for _, d in ipairs(modelo:GetDescendants()) do
		if d.Parent and d:GetAttribute("CruceiroFX") then
			d:Destroy()
		end
	end

	-- 2. piezas: anclar, colision y localizar Cristo / llamas
	local cristo
	local llamas = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			resumen.piezas += 1
			d.Anchored = true
			local n = string.lower(d.Name)
			local clave = string.find(n, "llama") and "llama" or n
			if SIN_COLISION[clave] then
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
			end
			if clave == "llama" then
				table.insert(llamas, d)
			elseif string.find(n, "cristo") then
				cristo = d
			end
		end
	end
	pcall(function()
		modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)

	-- 2b. Cristo de piedra
	if cristo then
		if cristo:IsA("MeshPart") then
			if cristo.TextureID ~= "" and not cristo:GetAttribute("TexturaOriginal") then
				cristo:SetAttribute("TexturaOriginal", cristo.TextureID)
			end
			cristo.TextureID = ""
		end
		cristo.Material = MATERIAL_CRISTO
		cristo.Color = COLOR_CRISTO
		cristo.Reflectance = 0
	end

	-- 3. llamas y luces
	for _, llama in ipairs(llamas) do
		resumen.llamas += 1
		llama.Material = Enum.Material.Neon
		llama.Color = COLOR_LLAMA
		llama.CastShadow = false

		local punto = marcar(Instance.new("PointLight"), BRILLO_PUNTO)
		punto.Color = COLOR_LUZ
		punto.Brightness = BRILLO_PUNTO
		punto.Range = RANGO_PUNTO
		punto.Shadows = true
		punto.Parent = llama
		resumen.luces += 1

		if cristo then
			local apunte = marcar(Instance.new("Attachment"))
			apunte.Name = "FocoCristo"
			apunte.Parent = llama
			apunte.WorldCFrame = CFrame.lookAt(llama.Position, cristo.Position)

			local brillo = BRILLO_FOCO_TOTAL / #llamas
			local foco = marcar(Instance.new("SpotLight"), brillo)
			foco.Face = Enum.NormalId.Front
			foco.Color = COLOR_LUZ
			foco.Angle = ANGULO_FOCO
			foco.Brightness = brillo
			foco.Range = math.min(60, (cristo.Position - llama.Position).Magnitude + 4)
			foco.Shadows = false -- sin sombras: la luz pasa el capitel y llega a la figura
			foco.Parent = apunte
			resumen.luces += 1
		end
	end

	-- 4. resplandor delante del Cristo, del lado de las velas
	if cristo and #llamas > 0 then
		local media = Vector3.zero
		for _, l in ipairs(llamas) do
			media += l.Position
		end
		media /= #llamas
		local dir = Vector3.new(media.X - cristo.Position.X, 0, media.Z - cristo.Position.Z)
		dir = dir.Magnitude > 0 and dir.Unit or Vector3.zero

		local glow = marcar(Instance.new("Attachment"))
		glow.Name = "ResplandorVelas"
		glow.Parent = cristo
		glow.WorldPosition = cristo.Position + dir * 3 + Vector3.new(0, -1, 0)

		local p = marcar(Instance.new("PointLight"), BRILLO_RESPLANDOR)
		p.Color = COLOR_LUZ
		p.Brightness = BRILLO_RESPLANDOR
		p.Range = 6
		p.Shadows = false
		p.Parent = glow
		resumen.luces += 1
	elseif not cristo then
		warn("[ColocarCruceiro] No encuentro la pieza 'Cristo': solo luces de vela.")
	end

	CollectionService:AddTag(modelo, ETIQUETA)
end)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel)
end

if ok then
	print(string.format("[ColocarCruceiro] OK: %d piezas ancladas, %d llamas, %d luces, etiqueta %s.",
		resumen.piezas, resumen.llamas, resumen.luces, ETIQUETA))
else
	warn("[ColocarCruceiro] Error: " .. tostring(err))
end
