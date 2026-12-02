--[[
	TORRE DEL MAGO · Luces + Humo real
	----------------------------------
	Uso (opción A, recomendado): pega TODO este código en la Command Bar de Studio
	  (View > Command Bar) con el modelo importado seleccionado y pulsa Enter.
	  Crea las luces y el humo de forma permanente (se ven ya en edición).
	Uso (opción B): mete este código en un Script dentro del modelo importado.
	  Además activa el parpadeo de las velas cuando el juego está en marcha.
]]

local RunService = game:GetService("RunService")

-- Localizar el modelo -------------------------------------------------------
local model
if script and script.Parent and script.Parent:IsA("Model") then
	model = script.Parent
else
	local okSel, sel = pcall(function() return game:GetService("Selection"):Get()[1] end)
	if not okSel then sel = nil end
	if sel then model = sel:IsA("Model") and sel or sel:FindFirstAncestorWhichIsA("Model") end
	if not model then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "SmokeAnchor" then
				model = d:FindFirstAncestorWhichIsA("Model"); break
			end
		end
	end
end
assert(model, "No encuentro la Torre del Mago: selecciona el modelo importado y vuelve a ejecutar.")

local function find(name)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == name then return d end
	end
end

local function clear(part)
	for _, c in ipairs(part:GetChildren()) do
		if c:GetAttribute("TorreMagoFX") then c:Destroy() end
	end
end
local function tag(inst) inst:SetAttribute("TorreMagoFX", true) return inst end

-- Partes base ---------------------------------------------------------------
for _, d in ipairs(model:GetDescendants()) do
	if d:IsA("BasePart") then d.Anchored = true end
end

local torre = find("Torre")
if torre then
	model.PrimaryPart = torre
	torre.CanCollide = true
	torre.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
end

-- Ventanas: Neon ámbar como las de la casa medieval (190,130,0)
local ventanas = find("Ventanas_Neon")
if ventanas then
	for _, c in ipairs(ventanas:GetChildren()) do
		if c:IsA("SurfaceAppearance") then c:Destroy() end
	end
	ventanas.Material = Enum.Material.Neon
	ventanas.Color = Color3.fromRGB(190, 130, 0)
	ventanas.Transparency = 0.35
	ventanas.CanCollide = false
	ventanas.CastShadow = false
end

-- Anclajes invisibles ------------------------------------------------------
local function anchorSetup(p)
	for _, c in ipairs(p:GetChildren()) do
		if c:IsA("SurfaceAppearance") then c:Destroy() end
	end
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	clear(p)
end

-- LUCES -------------------------------------------------------------------
local WARM = Color3.fromRGB(255, 170, 70)
local velas = {}

for _, d in ipairs(model:GetDescendants()) do
	if d:IsA("BasePart") and d.Name:match("^LightAnchor_Window") then
		anchorSetup(d)
		local l = tag(Instance.new("PointLight"))
		l.Color = WARM
		l.Brightness = 1.6
		l.Range = 14
		l.Shadows = true
		l.Parent = d
		table.insert(velas, l)
	end
end

local interior = find("LightAnchor_Interior")
if interior then
	anchorSetup(interior)
	local l = tag(Instance.new("PointLight"))
	l.Color = WARM
	l.Brightness = 1.2
	l.Range = 22
	l.Shadows = true
	l.Parent = interior
	table.insert(velas, l)
end

-- HUMO DE LA CHIMENEA -----------------------------------------------------
local chimenea = find("SmokeAnchor")
if chimenea then
	anchorSetup(chimenea)

	-- Humo principal: columna densa que sube y se abre con el viento
	local humo = tag(Instance.new("ParticleEmitter"))
	humo.Name = "Humo"
	humo.Texture = "rbxasset://textures/particles/smoke_main.dds"
	humo.EmissionDirection = Enum.NormalId.Top
	humo.Rate = 9
	humo.Lifetime = NumberRange.new(5, 8)
	humo.Speed = NumberRange.new(2.5, 4)
	humo.SpreadAngle = Vector2.new(10, 10)
	humo.Acceleration = Vector3.new(1.2, 0.6, 0.4) -- deriva del viento
	humo.Drag = 0.6
	humo.Rotation = NumberRange.new(0, 360)
	humo.RotSpeed = NumberRange.new(-25, 25)
	humo.LightInfluence = 1
	humo.LightEmission = 0
	humo.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 66, 64)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(135, 130, 128)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 188, 186)),
	})
	humo.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(0.35, 3.5, 0.5),
		NumberSequenceKeypoint.new(1, 8, 1.5),
	})
	humo.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.15, 0.3),
		NumberSequenceKeypoint.new(0.7, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	humo.Parent = chimenea

	-- Volutas finas y claras por encima (dan volumen)
	local volutas = humo:Clone()
	volutas.Name = "Volutas"
	volutas.Rate = 4
	volutas.Speed = NumberRange.new(3.5, 5.5)
	volutas.Lifetime = NumberRange.new(7, 10)
	volutas.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2),
		NumberSequenceKeypoint.new(1, 12, 2),
	})
	volutas.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.3, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	tag(volutas).Parent = chimenea

	-- Brasas: chispas que salen de la chimenea de vez en cuando
	local brasas = tag(Instance.new("ParticleEmitter"))
	brasas.Name = "Brasas"
	brasas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	brasas.Rate = 3
	brasas.Lifetime = NumberRange.new(1, 2)
	brasas.Speed = NumberRange.new(4, 7)
	brasas.SpreadAngle = Vector2.new(20, 20)
	brasas.Acceleration = Vector3.new(1, -1, 0)
	brasas.LightEmission = 1
	brasas.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 60, 10))
	brasas.Size = NumberSequence.new(0.25, 0)
	brasas.Parent = chimenea

	-- Reflejo cálido en la boca de la chimenea
	local brillo = tag(Instance.new("PointLight"))
	brillo.Color = Color3.fromRGB(255, 120, 40)
	brillo.Brightness = 0.8
	brillo.Range = 6
	brillo.Parent = chimenea
	table.insert(velas, brillo)
end

-- CALDERO MÁGICO ------------------------------------------------------------
local caldero = find("CauldronAnchor")
if caldero then
	anchorSetup(caldero)
	local verde = Color3.fromRGB(110, 255, 120)

	local luz = tag(Instance.new("PointLight"))
	luz.Color = verde
	luz.Brightness = 1.5
	luz.Range = 10
	luz.Shadows = true
	luz.Parent = caldero

	local burbujas = tag(Instance.new("ParticleEmitter"))
	burbujas.Name = "Burbujas"
	burbujas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burbujas.Rate = 6
	burbujas.Lifetime = NumberRange.new(0.8, 1.6)
	burbujas.Speed = NumberRange.new(1, 2.5)
	burbujas.SpreadAngle = Vector2.new(25, 25)
	burbujas.LightEmission = 1
	burbujas.Color = ColorSequence.new(verde)
	burbujas.Size = NumberSequence.new(0.35, 0)
	burbujas.Parent = caldero

	local vapor = tag(Instance.new("ParticleEmitter"))
	vapor.Name = "Vapor"
	vapor.Texture = "rbxasset://textures/particles/smoke_main.dds"
	vapor.Rate = 3
	vapor.Lifetime = NumberRange.new(2, 3.5)
	vapor.Speed = NumberRange.new(1, 2)
	vapor.SpreadAngle = Vector2.new(15, 15)
	vapor.RotSpeed = NumberRange.new(-30, 30)
	vapor.Rotation = NumberRange.new(0, 360)
	vapor.LightEmission = 0.6
	vapor.Color = ColorSequence.new(Color3.fromRGB(140, 255, 150), Color3.fromRGB(200, 255, 210))
	vapor.Size = NumberSequence.new(1, 3.5)
	vapor.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	vapor.Parent = caldero
end

print("Torre del Mago: luces y humo listos ✔")

-- Parpadeo de velas (solo en juego, si esto corre dentro de un Script) -----
if script and RunService:IsRunning() then
	local base = {}
	for _, l in ipairs(velas) do base[l] = l.Brightness end
	local t = 0
	RunService.Heartbeat:Connect(function(dt)
		t += dt
		for i, l in ipairs(velas) do
			local n = math.noise(t * 2.2, i * 7.3)
			l.Brightness = base[l] * (0.85 + 0.25 * n)
		end
	end)
end
