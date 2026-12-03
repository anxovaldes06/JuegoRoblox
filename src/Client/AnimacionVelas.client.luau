--[[
	AnimacionVelas (StarterPlayerScripts, LocalScript, sin trafico de red)
	Parpadeo de las velas del cruceiro y del interior de la iglesia. Las luces las crean en Edit:
	  - HerramientasMapa.ColocarCruceiro  -> etiqueta CruceiroVelas, luces con CruceiroFX y BrilloBase.
	  - HerramientasMapa.AmueblarIglesia  -> etiqueta IglesiaVelas, luces con VelaFX y BrilloBase.
	Solo anima los modelos a <= DISTANCIA studs de la camara; el cambio de brillo es local.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local ETIQUETAS = { "CruceiroVelas", "IglesiaVelas" }
local DISTANCIA = 160

local modelos = {} -- [Model] = { centro = Vector3, luces = { {luz, base, fase} } }

local function esVela(d: Instance): boolean
	return d:IsA("Light") and (d:GetAttribute("CruceiroFX") == true or d:GetAttribute("VelaFX") == true)
end

local function registrar(modelo: Instance)
	if not modelo:IsA("Model") then
		return
	end
	local luces = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if esVela(d) then
			local luz = d :: Light
			table.insert(luces, {
				luz = luz,
				base = luz:GetAttribute("BrilloBase") or luz.Brightness,
				fase = math.random() * 10,
			})
		end
	end
	modelos[modelo] = { centro = modelo:GetPivot().Position, luces = luces }
end

local function quitar(modelo: Instance)
	modelos[modelo] = nil
end

for _, etiqueta in ipairs(ETIQUETAS) do
	for _, m in ipairs(CollectionService:GetTagged(etiqueta)) do
		registrar(m)
	end
	CollectionService:GetInstanceAddedSignal(etiqueta):Connect(registrar)
	CollectionService:GetInstanceRemovedSignal(etiqueta):Connect(quitar)
end

local t = 0
RunService.Heartbeat:Connect(function(dt)
	t += dt
	local camara = workspace.CurrentCamera
	if not camara then
		return
	end
	local pos = camara.CFrame.Position
	for modelo, datos in pairs(modelos) do
		if not modelo.Parent then
			modelos[modelo] = nil
		elseif (datos.centro - pos).Magnitude <= DISTANCIA then
			for _, e in ipairs(datos.luces) do
				if e.luz.Parent then
					e.luz.Brightness = e.base * (0.88
						+ 0.08 * math.sin(t * 9 + e.fase)
						+ 0.04 * math.sin(t * 23 + e.fase * 2.3))
				end
			end
		end
	end
end)
