--!strict
-- AmbienteRio: animaciones locales del rio que construye ConstruirMapaMedieval_Completo (v13).
--   * Peces (MapaMedieval.Rio.Peces): nadan adelante y atras a lo largo del cauce alrededor de su
--     atributo Centro (Direccion, Rango, Velocidad, Fase), con un leve zigzag y la cola agitandose.
--   * Chorros de la cascada (piezas "ChorroCascada"): se deslizan de Inicio a Fin en bucle.
-- Todo es solo visual y se calcula en cada cliente (nada se replica). Lo lejano no se anima.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DISTANCIA_PECES = 160
local DISTANCIA_CASCADA = 320

type Pez = {
	modelo: Model,
	cola: BasePart?,
	desfaseCola: number,
	centro: Vector3,
	direccion: Vector3,
	lateral: Vector3,
	rango: number,
	velocidad: number,
	fase: number,
}

type Chorro = {
	parte: BasePart,
	inicio: Vector3,
	fin: Vector3,
	velocidad: number,
	fase: number,
	largo: number,
}

local peces: { Pez } = {}
local chorros: { Chorro } = {}
local carpetaRio: Instance? = nil

local function leerPez(m: Model): Pez?
	local centro = m:GetAttribute("Centro")
	local dir = m:GetAttribute("Direccion")
	if typeof(centro) ~= "Vector3" or typeof(dir) ~= "Vector3" or not m.PrimaryPart then
		return nil
	end
	local plano = Vector3.new(dir.X, 0, dir.Z)
	if plano.Magnitude < 0.01 then
		return nil
	end
	plano = plano.Unit
	local cola = m:FindFirstChild("Cola")
	local desfase = if cola then cola:GetAttribute("Desfase") else nil
	local rango = m:GetAttribute("Rango")
	local velocidad = m:GetAttribute("Velocidad")
	local fase = m:GetAttribute("Fase")
	return {
		modelo = m,
		cola = if cola and cola:IsA("BasePart") then cola else nil,
		desfaseCola = if type(desfase) == "number" then desfase else 1,
		centro = centro,
		direccion = plano,
		lateral = Vector3.new(-plano.Z, 0, plano.X),
		rango = if type(rango) == "number" then rango else 6,
		velocidad = if type(velocidad) == "number" then velocidad else 0.4,
		fase = if type(fase) == "number" then fase else 0,
	}
end

local function leerChorro(p: BasePart): Chorro?
	local inicio = p:GetAttribute("Inicio")
	local fin = p:GetAttribute("Fin")
	if typeof(inicio) ~= "Vector3" or typeof(fin) ~= "Vector3" then
		return nil
	end
	local velocidad = p:GetAttribute("Velocidad")
	local fase = p:GetAttribute("Fase")
	return {
		parte = p,
		inicio = inicio,
		fin = fin,
		velocidad = if type(velocidad) == "number" then velocidad else 30,
		fase = if type(fase) == "number" then fase else 0,
		largo = (fin - inicio).Magnitude,
	}
end

local function recopilar()
	table.clear(peces)
	table.clear(chorros)
	local rio = carpetaRio
	if not rio then
		return
	end
	for _, d in ipairs(rio:GetDescendants()) do
		if d:IsA("Model") and string.sub(d.Name, 1, 4) == "Pez_" then
			local p = leerPez(d)
			if p then
				table.insert(peces, p)
			end
		elseif d:IsA("BasePart") and d.Name == "ChorroCascada" then
			local c = leerChorro(d)
			if c then
				table.insert(chorros, c)
			end
		end
	end
end

-- El mapa puede llegar por streaming o reconstruirse: se vuelve a recopilar cuando cambia
local pendiente = false
local function programarRecopilacion()
	if pendiente then
		return
	end
	pendiente = true
	task.delay(1, function()
		pendiente = false
		recopilar()
	end)
end

local function vigilarRio(rio: Instance)
	carpetaRio = rio
	rio.DescendantAdded:Connect(programarRecopilacion)
	rio.DescendantRemoving:Connect(programarRecopilacion)
	programarRecopilacion()
end

task.spawn(function()
	local mapa = Workspace:WaitForChild("MapaMedieval", 60)
	if not mapa then
		return
	end
	local rio = mapa:WaitForChild("Rio", 60)
	if rio then
		vigilarRio(rio)
	end
	mapa.ChildAdded:Connect(function(hijo)
		if hijo.Name == "Rio" then
			vigilarRio(hijo)
		end
	end)
end)

RunService.RenderStepped:Connect(function()
	local camara = Workspace.CurrentCamera
	if not camara then
		return
	end
	local posCam = camara.CFrame.Position
	local t = os.clock()

	for _, p in ipairs(peces) do
		if p.modelo.Parent and (p.centro - posCam).Magnitude < DISTANCIA_PECES then
			local fase = t * p.velocidad + p.fase
			local avance = math.sin(fase) * p.rango
			local zigzag = math.sin(fase * 2.3 + p.fase) * 1.1
			local pos = p.centro + p.direccion * avance + p.lateral * zigzag
			-- la velocidad (derivada) da la orientacion: el pez mira hacia donde nada
			local vel = p.direccion * math.cos(fase) * p.rango + p.lateral * math.cos(fase * 2.3 + p.fase) * 2.53
			if vel.Magnitude < 0.05 then
				vel = p.direccion
			end
			local cf = CFrame.lookAt(pos, pos + vel)
			p.modelo:PivotTo(cf)
			local cola = p.cola
			if cola then
				cola.CFrame = cf * CFrame.new(0, 0, p.desfaseCola) * CFrame.Angles(0, math.sin(t * 9 + p.fase) * 0.45, 0)
					* CFrame.Angles(math.pi / 4, 0, 0)
			end
		end
	end

	for _, c in ipairs(chorros) do
		if c.parte.Parent and (c.inicio - posCam).Magnitude < DISTANCIA_CASCADA then
			local u = ((t * c.velocidad) / math.max(1, c.largo) + c.fase) % 1
			local pos = c.inicio:Lerp(c.fin, u)
			c.parte.CFrame = CFrame.lookAt(pos, pos + (c.fin - c.inicio)) * CFrame.Angles(math.pi / 2, 0, 0)
			c.parte.Transparency = 0.35 + 0.5 * u
		end
	end
end)
