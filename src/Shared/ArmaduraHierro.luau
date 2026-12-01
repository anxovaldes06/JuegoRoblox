--!strict
-- ArmaduraHierro (ReplicatedStorage.ArmaduraHierro): definiciones compartidas (servidor y cliente) del set de
-- armadura de hierro que se forja en el YUNQUE de la Herreria con Lingotes de Hierro. Mismo patron que
-- ArmaduraCuarzo; no construye modelos (eso es ModelosEquipo.aplicarArmaduraHierro / vestirArmaduraHierro).
--
--   * Cadena de materiales:
--       Minas de Hierro (Pico)  -> Perfil.Hierro         (Mineria, +1 por golpe en una VetaHierro_N)
--       Minas de Carbon (Pico)  -> Perfil.Carbon
--       Horno de la Herreria [E] -> 1 Hierro + 1 Carbon = 1 Perfil.LingoteHierro   (SistemaForjaHierro)
--       Yunque de la Herreria [E] -> pieza de armadura a cambio de Lingotes          (SistemaForjaHierro)
--   * Cada pieza es una Tool UNICA (ObjetosUnicos) con los atributos TipoArmadura, Defensa y Material = "Hierro".
--     Se equipa en su ranura de armadura de la mochila (SistemaInventario): A1 Casco, A2 Coraza, A3 Pernera.
--     Solo cuenta (Defensa y modelo sobre el personaje) mientras esta en su ranura.
--   * Coste en Lingotes de Hierro: Casco 15, Coraza 25, Perneras 10 (50 en total = 50 Hierro + 50 Carbon).
--   * Defensa estrictamente escalonada y SUPERIOR al cuarzo (Coraza 5 > Casco 3 > Perneras 2):
--       Coraza de Hierro 8 > Casco de Hierro 5 > Perneras de Hierro 3   (set completo +16)
--     Se suma a Perfil.Defensa en la mitigacion de SistemaCombate (4% por punto, tope 65% en total).
--   * Marcas del Perfil (TieneCascoHierro, TieneCorazaHierro, TienePernerasHierro): compra unica mientras se
--     posea; si la pieza se borra o se pierde vuelve a 0 y el yunque la vuelve a ofrecer.
--   * PROGRESION (2026-12-01): cada pieza de hierro solo se puede forjar si el jugador TIENE (en ese momento)
--     la pieza de cuarzo equivalente: Casco de Hierro <- Casco de Cuarzo, Coraza <- Coraza, Perneras <-
--     Perneras (campo `requiere`). Con REQUIERE_SET_COMPLETO = true hace falta el set de cuarzo entero para
--     cualquier pieza de hierro. No se consume la pieza de cuarzo.

local ArmaduraHierro = {}

export type Pieza = {
	nombre: string, -- Tool.Name (id que viaja por los remotes y se guarda en el inventario)
	visible: string, -- nombre para la interfaz y los avisos
	tipo: string, -- TipoArmadura: "Casco" | "Coraza" | "Pernera"
	ranura: string, -- ranura de armadura de SistemaInventario
	coste: number, -- Lingotes de Hierro
	defensa: number, -- puntos de Defensa que suma equipada
	marca: string, -- IntValue de Perfil que dice "la tiene forjada"
	requiere: string, -- pieza de cuarzo (ArmaduraCuarzo) que hay que tener para poder forjarla
	descripcion: string,
}

-- false: cada pieza exige su equivalente de cuarzo; true: cualquier pieza exige el set de cuarzo completo
ArmaduraHierro.REQUIERE_SET_COMPLETO = false

ArmaduraHierro.ATRIBUTO_DEFENSA = "DefensaArmadura" -- atributo del Player: Defensa total de la armadura equipada
ArmaduraHierro.MATERIAL = "LingoteHierro" -- IntValue del Perfil con el que se paga
ArmaduraHierro.MATERIAL_ARMADURA = "Hierro" -- atributo Material de las Tools
ArmaduraHierro.ALCANCE_YUNQUE = 12 -- studs al yunque para forjar (el cliente cierra la ventana a 16)
ArmaduraHierro.ALCANCE_HORNO = 12 -- studs a la fragua para fundir

-- Fundicion en el horno: 1 Hierro + 1 Carbon -> 1 Lingote de Hierro
ArmaduraHierro.FUNDICION = {
	entradas = { Hierro = 1, Carbon = 1 },
	salida = "LingoteHierro",
	cantidad = 1,
}

local PIEZAS: { [string]: Pieza } = {
	CascoHierro = {
		nombre = "CascoHierro",
		visible = "Casco de Hierro",
		tipo = "Casco",
		ranura = "A1",
		coste = 15,
		defensa = 5,
		marca = "TieneCascoHierro",
		requiere = "CascoCuarzo",
		descripcion = "Yelmo de placas de hierro forjado con visera ranurada, cerco y remaches de laton y puas en la cresta.",
	},
	CorazaHierro = {
		nombre = "CorazaHierro",
		visible = "Coraza de Hierro",
		tipo = "Coraza",
		ranura = "A2",
		coste = 25,
		defensa = 8,
		marca = "TieneCorazaHierro",
		requiere = "CorazaCuarzo",
		descripcion = "Peto y espaldar de hierro batido, hombreras dobles con pua, umbo pectoral y faldar de lamas.",
	},
	PernerasHierro = {
		nombre = "PernerasHierro",
		visible = "Perneras de Hierro",
		tipo = "Pernera",
		ranura = "A3",
		coste = 10,
		defensa = 3,
		marca = "TienePernerasHierro",
		requiere = "PernerasCuarzo",
		descripcion = "Quijotes, rodilleras y grebas de hierro con correas de cuero y remaches de laton.",
	},
}
ArmaduraHierro.PIEZAS = PIEZAS

-- Orden del yunque: Casco, Coraza, Perneras (de arriba abajo del cuerpo)
ArmaduraHierro.ORDEN = { "CascoHierro", "CorazaHierro", "PernerasHierro" } :: { string }

function ArmaduraHierro.definicion(nombre: string?): Pieza?
	if not nombre then
		return nil
	end
	return PIEZAS[nombre]
end

function ArmaduraHierro.es(nombre: string?): boolean
	return nombre ~= nil and PIEZAS[nombre] ~= nil
end

-- Pieza de hierro de un TipoArmadura ("Casco", "Coraza", "Pernera"), o nil.
function ArmaduraHierro.porTipo(tipo: string): Pieza?
	for _, nombre in ipairs(ArmaduraHierro.ORDEN) do
		local p = PIEZAS[nombre]
		if p.tipo == tipo then
			return p
		end
	end
	return nil
end

-- Piezas de cuarzo que hay que tener para poder forjar `nombre` (segun REQUIERE_SET_COMPLETO).
function ArmaduraHierro.requisitos(nombre: string): { string }
	local p = PIEZAS[nombre]
	if not p then
		return {}
	end
	if ArmaduraHierro.REQUIERE_SET_COMPLETO then
		return { "CascoCuarzo", "CorazaCuarzo", "PernerasCuarzo" }
	end
	return { p.requiere }
end

-- Defensa que aporta `nombre` si esta en la ranura cuyo TipoArmadura es `tipoRanura` (0 si no encaja).
function ArmaduraHierro.defensaEn(nombre: string?, tipoRanura: string): number
	local p = ArmaduraHierro.definicion(nombre)
	if p and p.tipo == tipoRanura then
		return p.defensa
	end
	return 0
end

return ArmaduraHierro
