--[[
ColocarCasaAlquimista: deja Workspace.CasaAlquimista lista para jugar (ejecutar en modo Edit).

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.ColocarCasaAlquimista.Source)()
Se puede deshacer con Ctrl+Z.

PROBLEMAS QUE CORRIGE (medidos en Studio el 2026-11-25)
  1. Anchored: las 25 MeshPart estaban SIN anclar -> al dar Play la casa se desmorona, vuelca o
     empuja al jugador. Se anclan todas.
  2. Lamina del suelo: el modelo traia su propio "suelo" (Plane366, una lamina de 0.03 studs con
     toda la planta) que flotaba 1.4 studs sobre el terreno y la hierba la atravesaba (parche oscuro).
     Con QUITAR_LAMINA_SUELO se borran las laminas finisimas y enormes. La PrimaryPart pasa a ser el
     zocalo de piedra (la pieza de mayor planta que llega al suelo) y el pivote queda en su base.
  3. CanCollide: la decoracion pequena (plantas, hiedra, alfombra, faroles, tuberias finas) chocaba
     con el jugador y le hacia tropezar en la entrada. Se desactiva CanCollide en piezas con alguna
     dimension < UMBRAL_DECORACION o con nombres de decoracion; CanTouch se desactiva en todas.
     Los muros conservan la colision (la casa no tiene interior: la fachada es un volumen cerrado).
  4. Posicion: se centra en X sobre la parcela (apartandose de los solares vecinos si no cabe), su
     fachada (-Z) se alinea con el frente de la parcela y el ZOCALO se apoya en el terreno: su base
     queda ENTERRAR studs por debajo del punto mas alto del suelo bajo el (rayos en una rejilla), asi
     no hay huecos entre la casa y el terreno. Sobresale por detras, no hacia la calle.
  5. Paredes que parpadeaban: Object159 es una copia interior de Object155 (cajas casi identicas,
     superficies superpuestas -> z-fighting). Object159 queda invisible y hace de colision (envolvente);
     Object155 (la que se ve, con colision de caja que tapaba el porche) deja de colisionar.
  6. Suelo del lateral: tras escalarla, la casa sobresale de su parcela sobre terreno de HIERBA y la
     hierba decorativa atravesaba el zocalo y la base de las paredes (igual que pasaba en la plaza).
     Bajo la casa (+ MARGEN_TERRENO) el terreno pasa a MATERIAL_BAJO_CASA con ReplaceMaterial, que cambia
     el material sin tocar la altura. Debe ser HIERBA: con Ground el parche se veia negro. La hierba
     decorativa no molesta porque el zocalo queda enterrado ENTERRAR studs.
  7. Pared transparente al entrar: los MeshPart del modelo tienen DoubleSided = false, asi que desde
     dentro las caras no se dibujan y la pared parece transparente (se ve el exterior / el cielo). Se
     activa DoubleSided en todos los MeshPart.
  8. Parcela integrada: despues de colocar la casa se integra su parcela (ParcelasUtil): se retiran el
     cartel de parcela y la losa/bordillos/mojones que asomaban bajo la casa y en el acceso, y el
     terreno queda a la vista. La casa ya apoyaba en el terreno (punto 4), asi que no queda flotando.
     Requiere que ParcelasUtil este sincronizado (Argon); si no, avisa y deja la parcela como estaba.
]]

-------------------------------------------------------------------------------
local NOMBRE_CASA = "CasaAlquimista"
local PARCELA = "Parcela_29" -- Workspace.MapaMedieval.Parcelas.<PARCELA>; nil = no mover
local UMBRAL_DECORACION = 0.5 -- studs: piezas mas finas que esto (y de menos de 12 de largo) no colisionan
local TAM_DECORACION = 3 -- studs: objetos cuyo lado mayor es menor que esto (plantas, faroles) no colisionan
local NOMBRES_DECORACION = { "ivy", "plant", "flower", "rug", "carpet" }
local MARGEN_VECINOS = 1 -- studs libres entre la casa y los solares vecinos
local QUITAR_LAMINA_SUELO = true -- borrar las laminas de suelo propias del modelo (ver punto 2)
local ENTERRAR = 0.35 -- studs que el zocalo se hunde en el terreno para que no se vean huecos
-- Ajustes por pieza del modelo (punto 5)
local AJUSTES_PIEZAS = {
	Object159 = { Transparency = 1, CastShadow = false, CanCollide = true }, -- copia interior: solo colision
	Object155 = { CanCollide = false }, -- la que se ve; su colision era una caja enorme
}
local MATERIAL_BAJO_CASA = Enum.Material.Grass -- hierba; Ground se veia negro
local MARGEN_TERRENO = 2 -- studs alrededor de la casa que tambien se repintan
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

-- Caja envolvente en ejes del MUNDO (GetBoundingBox usa la orientacion de la PrimaryPart, y varias
-- piezas de este modelo estan giradas: sus ejes Y/Z no son los del mundo).
local function cajaParte(d: BasePart): (Vector3, Vector3)
	local cf, s = d.CFrame, d.Size / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ext = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	)
	return cf.Position - ext, cf.Position + ext
end

local function cajaMundo(raiz: Instance): (Vector3, Vector3)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "PuntoAlquimista" then
			local a, b = cajaParte(d)
			mn = mn:Min(a)
			mx = mx:Max(b)
		end
	end
	return mn, mx
end

-- 1-3. Anclar, quitar la lamina del suelo, colisiones y PrimaryPart
local anclados, sinColision, laminas = 0, 0, 0
for _, d in ipairs(casa:GetDescendants()) do
	if d:IsA("BasePart") and d.Name ~= "PuntoAlquimista" then
		local a, b = cajaParte(d)
		local t = b - a
		if QUITAR_LAMINA_SUELO and t.Y < 0.15 and t.X * t.Z > 400 then
			d:Destroy() -- lamina de suelo del modelo (flota y la atraviesa la hierba)
			laminas += 1
			continue
		end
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
	end
end

-- Zocalo: la pieza de mayor planta cuya base esta a menos de 1.5 studs de la base de la casa
local mnCasa = cajaMundo(casa)
local zocalo: BasePart? = nil
local mejorPlanta = 0
for _, d in ipairs(casa:GetDescendants()) do
	if d:IsA("BasePart") and d.Name ~= "PuntoAlquimista" and d.CanCollide then
		local a, b = cajaParte(d)
		local planta = (b.X - a.X) * (b.Z - a.Z)
		if a.Y - mnCasa.Y < 1.5 and planta > mejorPlanta then
			mejorPlanta = planta
			zocalo = d
		end
	end
end
if zocalo then
	casa.PrimaryPart = zocalo
	local interior = casa:FindFirstChildOfClass("Model")
	if interior and zocalo:IsDescendantOf(interior) then
		interior.PrimaryPart = zocalo
	end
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
	-- Primero en planta (X/Z); despues se apoya el zocalo en el terreno
	local deltaXZ = Vector3.new(destinoX - centro.X, 0, destinoZ - centro.Z)
	casa:PivotTo(casa:GetPivot() + deltaXZ)

	local base = zocalo or casa.PrimaryPart
	local a, b
	if base then
		a, b = cajaParte(base)
	else
		a, b = cajaMundo(casa)
	end
	-- Punto mas alto del TERRENO bajo el zocalo (rejilla de 5 x 5 rayos). Solo el Terrain: el mojon o
	-- los bordillos de la parcela no deben levantar la casa (quedan ocultos dentro del zocalo).
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local cotaSuelo = -math.huge
	for i = 0, 4 do
		for j = 0, 4 do
			local x = a.X + (b.X - a.X) * (0.05 + 0.9 * i / 4)
			local z = a.Z + (b.Z - a.Z) * (0.05 + 0.9 * j / 4)
			local r = workspace:Raycast(Vector3.new(x, b.Y + 60, z), Vector3.new(0, -200, 0), params)
			if r then
				cotaSuelo = math.max(cotaSuelo, r.Position.Y)
			end
		end
	end
	if cotaSuelo == -math.huge then
		cotaSuelo = solar.Position.Y + solar.Size.Y / 2
	end
	local deltaY = (cotaSuelo - ENTERRAR) - a.Y
	casa:PivotTo(casa:GetPivot() + Vector3.new(0, deltaY, 0))
	movido = true
	parcela:SetAttribute("Libre", false)
	parcela:SetAttribute("Uso", "Alquimista")
	print(string.format(
		"[ColocarCasaAlquimista] Movida (%.2f, %.2f, %.2f) sobre %s; base del zocalo en y = %.2f (suelo %.2f - %.2f)",
		deltaXZ.X, deltaY, deltaXZ.Z, PARCELA, cotaSuelo - ENTERRAR, cotaSuelo, ENTERRAR
	))
end

-- 4b. Parcela integrada: sin cartel ni losa propia bajo la casa (ya apoya en el terreno del punto 4).
if parcela then
	local okMod, ParcelasUtil = pcall(function()
		return require(game:GetService("ServerStorage"):WaitForChild("HerramientasMapa"):WaitForChild("ParcelasUtil"))
	end)
	if okMod and ParcelasUtil then
		local informe = ParcelasUtil.integrar(parcela)
		parcela:SetAttribute("Estructura", NOMBRE_CASA)
		print(string.format(
			"[ColocarCasaAlquimista] %s integrada: base retirada %d, carteles %d",
			parcela.Name, informe.baseRetirada, informe.cartelesRetirados
		))
	else
		warn("[ColocarCasaAlquimista] No se pudo cargar ParcelasUtil; la parcela conserva su losa y su cartel.")
	end
end

-- 5. Piezas duplicadas (z-fighting en las paredes)
local ajustadas = 0
for nombre, props in pairs(AJUSTES_PIEZAS) do
	local p = casa:FindFirstChild(nombre, true)
	if p and p:IsA("BasePart") then
		for k, v in pairs(props) do
			(p :: any)[k] = v
		end
		ajustadas += 1
	end
end

-- 6. Terreno bajo la casa sin hierba decorativa (solo cambia el material, no la altura).
-- Se incluye Ground por si la casa se coloco antes con el material equivocado (parche negro).
local mnT, mxT = cajaMundo(casa)
local region = Region3.new(
	Vector3.new(mnT.X - MARGEN_TERRENO, mnT.Y - 12, mnT.Z - MARGEN_TERRENO),
	Vector3.new(mxT.X + MARGEN_TERRENO, mnT.Y + 8, mxT.Z + MARGEN_TERRENO)
):ExpandToGrid(4)
for _, material in ipairs({ Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Mud }) do
	workspace.Terrain:ReplaceMaterial(region, 4, material, MATERIAL_BAJO_CASA)
end

-- 7. Caras interiores de las paredes (DoubleSided)
local dobleCara = 0
for _, d in ipairs(casa:GetDescendants()) do
	if d:IsA("MeshPart") and not d.DoubleSided then
		d.DoubleSided = true
		dobleCara += 1
	end
end
print(string.format("[ColocarCasaAlquimista] %d piezas ajustadas (duplicados); terreno bajo la casa -> %s; %d MeshPart a doble cara", ajustadas, MATERIAL_BAJO_CASA.Name, dobleCara))

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

print(string.format(
	"[ColocarCasaAlquimista] %d laminas de suelo quitadas, %d piezas ancladas, %d sin colision (decoracion), PrimaryPart = %s, %s",
	laminas,
	anclados,
	sinColision,
	if casa.PrimaryPart then casa.PrimaryPart.Name else "ninguna",
	if movido then "colocada sobre la parcela" else "sin mover"
))
