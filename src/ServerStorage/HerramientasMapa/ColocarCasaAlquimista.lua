--[[
ColocarCasaAlquimista: deja Workspace.CasaAlquimista lista para jugar (ejecutar en modo Edit).

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.ColocarCasaAlquimista.Source)()
Se puede deshacer con Ctrl+Z.

PROBLEMAS QUE CORRIGE (medidos en Studio el 2026-11-25)
  1. Anchored: las 25 MeshPart estaban SIN anclar -> al dar Play la casa se desmorona, vuelca o
     empuja al jugador. Se anclan todas.
  2. PrimaryPart: no tenia. Se usa la lamina del suelo (la pieza mas baja y de mayor planta), asi
     el pivote queda a ras de suelo y PivotTo/ScaleTo la apoyan correctamente.
  3. CanCollide: la decoracion pequena (plantas, hiedra, alfombra, faroles, tuberias finas) chocaba
     con el jugador y le hacia tropezar en la entrada. Se desactiva CanCollide en piezas con alguna
     dimension < UMBRAL_DECORACION o con nombres de decoracion; CanTouch se desactiva en todas.
     Los muros conservan la colision (la casa no tiene interior: la fachada es un volumen cerrado).
  4. Posicion: se centra en X sobre la parcela, su fachada (-Z) se alinea con el frente de la
     parcela y la base se apoya en el suelo (raycast). La casa (36 x 34 studs) es mas grande que la
     parcela (30 x 24): sobresale por detras, no hacia la calle.
]]

-------------------------------------------------------------------------------
local NOMBRE_CASA = "CasaAlquimista"
local PARCELA = "Parcela_29" -- Workspace.MapaMedieval.Parcelas.<PARCELA>; nil = no mover
local UMBRAL_DECORACION = 0.5 -- studs: piezas mas finas que esto (y de menos de 12 de largo) no colisionan
local TAM_DECORACION = 3 -- studs: objetos cuyo lado mayor es menor que esto (plantas, faroles) no colisionan
local NOMBRES_DECORACION = { "ivy", "plant", "flower", "rug", "carpet" }
local MARGEN_VECINOS = 1 -- studs libres entre la casa y los solares vecinos
-------------------------------------------------------------------------------

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local casa = workspace:FindFirstChild(NOMBRE_CASA)
if not casa or not casa:IsA("Model") then
	warn("[ColocarCasaAlquimista] No existe Workspace." .. NOMBRE_CASA)
	return
end

local grabacion = ChangeHistoryService:TryBeginRecording("ColocarCasaAlquimista")

local function esDecoracion(p: BasePart): boolean
	local s = p.Size
	local menor, mayor = math.min(s.X, s.Y, s.Z), math.max(s.X, s.Y, s.Z)
	if mayor < TAM_DECORACION or (menor < UMBRAL_DECORACION and mayor < 12) then
		return true
	end
	local n = string.lower(p.Name)
	for _, patron in ipairs(NOMBRES_DECORACION) do
		if string.find(n, patron, 1, true) then
			return true
		end
	end
	return false
end

-- 1-3. Anclar, PrimaryPart y colisiones
local suelo: BasePart? = nil
local mejor = -math.huge
local anclados, sinColision = 0, 0
for _, d in ipairs(casa:GetDescendants()) do
	if d:IsA("BasePart") then
		if not d.Anchored then
			anclados += 1
		end
		d.Anchored = true
		d.CanTouch = false
		if esDecoracion(d) then
			if d.CanCollide then
				sinColision += 1
			end
			d.CanCollide = false
		end
		-- candidata a "suelo": muy plana y con mucha planta
		local planta = d.Size.X * d.Size.Z
		local puntuacion = planta - d.Size.Y * 200
		if d.Size.Y < 0.5 and puntuacion > mejor then
			mejor = puntuacion
			suelo = d
		end
	end
end
-- La lamina del suelo no debe hacer de "escalon" invisible
if suelo then
	suelo.CanCollide = false
	casa.PrimaryPart = suelo
	local interior = casa:FindFirstChildOfClass("Model")
	if interior and suelo:IsDescendantOf(interior) then
		interior.PrimaryPart = suelo
	end
end

-- Caja envolvente en ejes del MUNDO (GetBoundingBox usa la orientacion de la PrimaryPart, y la
-- lamina del suelo de este modelo esta girada: sus ejes Y/Z no son los del mundo).
local function cajaMundo(raiz: Instance): (Vector3, Vector3)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") then
			local cf, s = d.CFrame, d.Size / 2
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local ext = Vector3.new(
				math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
				math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
				math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
			)
			mn = mn:Min(cf.Position - ext)
			mx = mx:Max(cf.Position + ext)
		end
	end
	return mn, mx
end

-- 4. Posicion sobre la parcela
local movido = false
local mapa = workspace:FindFirstChild("MapaMedieval")
local parcelas = mapa and mapa:FindFirstChild("Parcelas")
local parcela = if PARCELA and parcelas then parcelas:FindFirstChild(PARCELA) else nil
local solar = parcela and parcela:FindFirstChild("Suelo")
if solar and solar:IsA("BasePart") then
	local mn, mx = cajaMundo(casa)
	local tam = mx - mn
	local centro = (mn + mx) / 2
	-- Frente de la parcela: su -Z local (la calle)
	local frenteParcela = solar.Position + solar.CFrame.LookVector * (solar.Size.Z / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { casa }
	local r = workspace:Raycast(Vector3.new(solar.Position.X, solar.Position.Y + 50, solar.Position.Z), Vector3.new(0, -100, 0), params)
	local cotaSuelo = if r then r.Position.Y else solar.Position.Y + solar.Size.Y / 2
	local destinoX = solar.Position.X
	local destinoZ = frenteParcela.Z + tam.Z / 2 -- la fachada (-Z) en el frente de la parcela
	-- Si la casa es mas ancha que la parcela (p. ej. tras EscalarEntorno), se aparta en X de los
	-- solares vecinos para no invadirlos (con un margen de MARGEN_VECINOS studs).
	local zMin, zMax = destinoZ - tam.Z / 2, destinoZ + tam.Z / 2
	for _, otra in ipairs(parcelas:GetChildren()) do
		local s = otra ~= parcela and otra:FindFirstChild("Suelo")
		if s and s:IsA("BasePart") then
			local sx0, sx1 = s.Position.X - s.Size.X / 2, s.Position.X + s.Size.X / 2
			local sz0, sz1 = s.Position.Z - s.Size.Z / 2, s.Position.Z + s.Size.Z / 2
			local x0, x1 = destinoX - tam.X / 2, destinoX + tam.X / 2
			if sz1 > zMin and sz0 < zMax and sx1 > x0 - MARGEN_VECINOS and sx0 < x1 + MARGEN_VECINOS then
				if s.Position.X > solar.Position.X then
					destinoX -= (x1 + MARGEN_VECINOS) - sx0 -- vecino al este: mover al oeste
				else
					destinoX += (sx1 + MARGEN_VECINOS) - x0 -- vecino al oeste: mover al este
				end
				print("[ColocarCasaAlquimista] Apartada de " .. otra.Name)
			end
		end
	end
	local destinoY = cotaSuelo + tam.Y / 2
	local delta = Vector3.new(destinoX, destinoY, destinoZ) - centro
	casa:PivotTo(casa:GetPivot() + delta)
	movido = true
	parcela:SetAttribute("Libre", false)
	parcela:SetAttribute("Uso", "Alquimista")
	print(string.format("[ColocarCasaAlquimista] Movida %.2f studs sobre %s (suelo y = %.2f)", delta.Magnitude, PARCELA, cotaSuelo))
end

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

print(string.format(
	"[ColocarCasaAlquimista] %d piezas ancladas, %d sin colision (decoracion), PrimaryPart = %s, %s",
	anclados,
	sinColision,
	if suelo then suelo.Name else "ninguna",
	if movido then "colocada sobre la parcela" else "sin mover"
))
