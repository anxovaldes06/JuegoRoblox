--!strict
-- Nodos de materiales, tienda del Mercader, afilado del Cazador y pase de batalla.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent
local AbrirTienda = Remotes:WaitForChild("AbrirTienda") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirPase = Remotes:WaitForChild("PedirPase") :: RemoteEvent
local ReclamarPase = Remotes:WaitForChild("ReclamarPase") :: RemoteEvent
local EstadoPase = Remotes:WaitForChild("EstadoPase") :: RemoteEvent

local ESPERA_NODO = 20
local ALCANCE_NPC = 20

--------------------------------------------------------------------------------
-- Utilidades de perfil
--------------------------------------------------------------------------------

local function perfil(player: Player): Folder?
	return player:FindFirstChild("Perfil") :: Folder?
end

local function valor(player: Player, nombre: string): number
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarPerfil(player: Player, nombre: string, cantidad: number)
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

local function valorStat(player: Player, nombre: string): number
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarStat(player: Player, nombre: string, cantidad: number)
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

--------------------------------------------------------------------------------
-- Definicion de la tienda
--------------------------------------------------------------------------------

local function precioEstamina(player: Player): number
	return 60 + (valor(player, "Estamina") - 1) * 45
end

local function precioFuerza(player: Player): number
	return 100 + math.floor((valorStat(player, "Fuerza") - 10) / 5) * 60
end

local function precioDefensa(player: Player): number
	return 80 + (valor(player, "Defensa") - 1) * 50
end

local function precioAfilado(player: Player): number
	return 70 + (valor(player, "Afilado") - 1) * 55
end

local function materialesAfilado(player: Player)
	local nivel = valor(player, "Afilado")
	return {
		{nombre = "Savia", requerido = math.max(1, math.floor(nivel / 2)), tiene = valor(player, "Savia")},
		{nombre = "Cuarzo", requerido = math.max(1, math.floor(nivel / 3)), tiene = valor(player, "Cuarzo")},
		{nombre = "Tela", requerido = math.max(1, math.floor(nivel / 4)), tiene = valor(player, "Tela")},
	}
end

local function puedeConMateriales(player: Player, materiales): boolean
	for _, m in ipairs(materiales) do
		if m.tiene < m.requerido then
			return false
		end
	end
	return true
end

local function catalogo(player: Player, npcId: string)
	local items = {}
	if npcId == "Mercader" then
		local costoE = precioEstamina(player)
		table.insert(items, {
			id = "Estamina",
			nombre = "Estamina",
			detalle = string.format("Nivel %d Â· +10 estamina mÃ¡xima", valor(player, "Estamina")),
			costoOro = costoE,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoE,
		})
		local costoF = precioFuerza(player)
		table.insert(items, {
			id = "Fuerza",
			nombre = "Fuerza",
			detalle = string.format("Fuerza %d Â· +5 por compra", valorStat(player, "Fuerza")),
			costoOro = costoF,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoF,
		})
		local costoD = precioDefensa(player)
		table.insert(items, {
			id = "Defensa",
			nombre = "Defensa",
			detalle = string.format("Defensa %d Â· +1 por compra", valor(player, "Defensa")),
			costoOro = costoD,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoD,
		})
	elseif npcId == "Cazador" then
		local costoA = precioAfilado(player)
		local mats = materialesAfilado(player)
		table.insert(items, {
			id = "Afilado",
			nombre = "Afilado",
			detalle = string.format("Afilado %d Â· +4 daÃ±o por golpe", valor(player, "Afilado")),
			costoOro = costoA,
			materiales = mats,
			puede = valorStat(player, "Oro") >= costoA and puedeConMateriales(player, mats),
		})
	end
	return {npc = npcId, oro = valorStat(player, "Oro"), items = items}
end

local function enviarCatalogo(player: Player, npcId: string)
	CatalogoTienda:FireClient(player, catalogo(player, npcId))
end

--------------------------------------------------------------------------------
-- Compras
--------------------------------------------------------------------------------

local npcs: { [string]: Model } = {}
local carpetaNPCs = Workspace

local function npcCerca(player: Player, npcId: string): boolean
	local npc = npcs[npcId]
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_NPC
end

local function comprar(player: Player, npcId: any, itemId: any)
	if type(npcId) ~= "string" or type(itemId) ~= "string" then
		return
	end
	if not npcs[npcId] then
		return
	end
	if not npcCerca(player, npcId) then
		Aviso:FireClient(player, "AcÃ©rcate al " .. npcId .. " para comprar")
		return
	end

	if npcId == "Mercader" then
		local costo: number
		if itemId == "Estamina" or itemId == "Defensa" then
			costo = if itemId == "Estamina" then precioEstamina(player) else precioDefensa(player)
			if valorStat(player, "Oro") < costo then
				Aviso:FireClient(player, "Oro insuficiente")
				return
			end
			sumarStat(player, "Oro", -costo)
			sumarPerfil(player, itemId, 1)
			Aviso:FireClient(player, string.format("%s mejorada (-%d Oro)", itemId, costo))
		elseif itemId == "Fuerza" then
			costo = precioFuerza(player)
			if valorStat(player, "Oro") < costo then
				Aviso:FireClient(player, "Oro insuficiente")
				return
			end
			sumarStat(player, "Oro", -costo)
			sumarStat(player, "Fuerza", 5)
			Aviso:FireClient(player, string.format("Fuerza +5 (-%d Oro)", costo))
		else
			return
		end
		enviarCatalogo(player, "Mercader")
	elseif npcId == "Cazador" then
		if itemId ~= "Afilado" then
			return
		end
		local costo = precioAfilado(player)
		local mats = materialesAfilado(player)
		if valorStat(player, "Oro") < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		if not puedeConMateriales(player, mats) then
			Aviso:FireClient(player, "Faltan materiales")
			return
		end
		sumarStat(player, "Oro", -costo)
		for _, m in ipairs(mats) do
			sumarPerfil(player, m.nombre, -m.requerido)
		end
		sumarPerfil(player, "Afilado", 1)
		Aviso:FireClient(player, string.format("Arma afilada al nivel %d (-%d Oro)", valor(player, "Afilado"), costo))
		enviarCatalogo(player, "Cazador")
	end
end

--------------------------------------------------------------------------------
-- Pase de batalla
--------------------------------------------------------------------------------

local LEVELES_PASE = 10

local function estadoPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local tiers = {}
	for i = 1, LEVELES_PASE do
		local requisito = i * 2
		local estado = if i <= reclamado then "reclamado"
			elseif nivel >= requisito then "disponible"
			else "bloqueado"
		table.insert(tiers, {
			tier = i,
			requisito = requisito,
			oro = 120 * i,
			xp = 60 * i,
			estado = estado,
		})
	end
	return {nivel = nivel, reclamado = reclamado, tiers = tiers}
end

local function reclamarPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local siguiente = reclamado + 1
	if siguiente > LEVELES_PASE then
		Aviso:FireClient(player, "Pase completo")
		return
	end
	if nivel < siguiente * 2 then
		Aviso:FireClient(player, string.format("Necesitas nivel %d para el pase %d", siguiente * 2, siguiente))
		return
	end
	sumarPerfil(player, "PaseReclamado", 1)
	sumarStat(player, "Oro", 120 * siguiente)
	sumarStat(player, "XP", 60 * siguiente)
	Aviso:FireClient(player, string.format("Pase %d reclamado: +%d Oro, +%d XP", siguiente, 120 * siguiente, 60 * siguiente))
	EstadoPase:FireClient(player, estadoPase(player))
end

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

Comprar.OnServerEvent:Connect(comprar)
PedirCatalogo.OnServerEvent:Connect(function(player: Player, npcId: any)
	if type(npcId) == "string" and npcs[npcId] then
		enviarCatalogo(player, npcId)
	end
end)
PedirPase.OnServerEvent:Connect(function(player: Player)
	EstadoPase:FireClient(player, estadoPase(player))
end)
ReclamarPase.OnServerEvent:Connect(reclamarPase)

--------------------------------------------------------------------------------
-- Nodos de materiales
--------------------------------------------------------------------------------

local function ocultarNodo(modelo: Model)
	modelo:SetAttribute("Disponible", false)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanQuery = false
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("PointLight") then
			d.Enabled = false
		end
	end
end

local function mostrarNodo(modelo: Model, transparencias: { [BasePart]: number })
	modelo:SetAttribute("Disponible", true)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = transparencias[d] or 0
			d.CanQuery = true
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("PointLight") then
			d.Enabled = true
		end
	end
end

local function conectarNodo(modelo: Model)
	local tipo = modelo:GetAttribute("Tipo")
	if tipo ~= "Savia" and tipo ~= "Cuarzo" and tipo ~= "Tela" then
		return
	end
	local transparencias: { [BasePart]: number } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			transparencias[d] = d.Transparency
		elseif d:IsA("ProximityPrompt") then
			d.Triggered:Connect(function(player: Player)
				if not modelo:GetAttribute("Disponible") then
					return
				end
				local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not raiz or not raiz:IsA("BasePart") then
					return
				end
				if (raiz.Position - modelo:GetPivot().Position).Magnitude > 12 then
					return
				end
				ocultarNodo(modelo)
				sumarPerfil(player, tipo, 1)
				Aviso:FireClient(player, string.format("+1 %s", tipo))
				task.delay(ESPERA_NODO, function()
					if modelo.Parent then
						mostrarNodo(modelo, transparencias)
					end
				end)
			end)
		end
	end
	modelo:SetAttribute("Disponible", true)
end

local carpetaNodos = Workspace:WaitForChild("RecursosNodos", 15)
if carpetaNodos then
	for _, modelo in ipairs(carpetaNodos:GetChildren()) do
		if modelo:IsA("Model") then
			conectarNodo(modelo)
		end
	end
end

--------------------------------------------------------------------------------
-- NPCs: abrir tienda al hablar
--------------------------------------------------------------------------------

task.spawn(function()
	local mercader = Workspace:WaitForChild("NPC_Mercader", 20)
	local cazador = Workspace:WaitForChild("NPC_Cazador", 20)
	if mercader then
		npcs.Mercader = mercader
		local torso = mercader:WaitForChild("Torso", 10)
		local prompt = torso and torso:WaitForChild("HablarMercader", 10)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function(player: Player)
				AbrirTienda:FireClient(player, "Mercader")
				task.delay(0.2, enviarCatalogo, player, "Mercader")
			end)
		end
	end
	if cazador then
		npcs.Cazador = cazador
		local torso = cazador:WaitForChild("Torso", 10)
		local prompt = torso and torso:WaitForChild("HablarCazador", 10)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function(player: Player)
				AbrirTienda:FireClient(player, "Cazador")
				task.delay(0.2, enviarCatalogo, player, "Cazador")
			end)
		end
	end
end)

Players.PlayerRemoving:Connect(function() end)
