--!strict
-- ArmaduraCuarzo (ReplicatedStorage.ArmaduraCuarzo): definiciones compartidas (servidor y cliente) del set
-- de armadura de cuarzo que forja el Picapedrero. No construye modelos (eso es ModelosEquipo).
--
--   * Cada pieza es una Tool UNICA (ObjetosUnicos) con los atributos TipoArmadura y Defensa. Se equipa
--     arrastrandola a su ranura de armadura de la mochila (SistemaInventario): A1 Casco, A2 Coraza,
--     A3 Pernera. Solo cuenta (Defensa y modelo sobre el personaje) mientras esta en su ranura.
--   * Coste en Cuarzo (Perfil.Cuarzo): Casco 30, Coraza 60, Perneras 20.
--   * Defensa estrictamente escalonada: Coraza (5) > Casco (3) > Perneras (2). Se suma a Perfil.Defensa en
--     la mitigacion de SistemaCombate (cada punto = 4% menos de dano, tope 65% en total).
--   * La marca del Perfil (TieneCascoCuarzo, TieneCorazaCuarzo, TienePernerasCuarzo) guarda la compra;
--     si la pieza se borra o se pierde vuelve a 0 y el Picapedrero la vende otra vez.

local ArmaduraCuarzo = {}

export type Pieza = {
	nombre: string, -- Tool.Name (id que viaja por los remotes y se guarda en el inventario)
	visible: string, -- nombre para la interfaz y los avisos
	tipo: string, -- TipoArmadura: "Casco" | "Coraza" | "Pernera"
	ranura: string, -- ranura de armadura de SistemaInventario
	coste: number, -- Cuarzo
	defensa: number, -- puntos de Defensa que suma equipada
	marca: string, -- IntValue de Perfil que dice "la tiene comprada"
	descripcion: string,
}

ArmaduraCuarzo.ATRIBUTO_DEFENSA = "DefensaArmadura" -- atributo del Player: Defensa total de la armadura equipada
ArmaduraCuarzo.MATERIAL = "Cuarzo" -- IntValue del Perfil con el que se paga
ArmaduraCuarzo.ALCANCE_TIENDA = 18 -- studs al NPC para comerciar (el cliente cierra la ventana a 22)

local PIEZAS: { [string]: Pieza } = {
	CascoCuarzo = {
		nombre = "CascoCuarzo",
		visible = "Casco de Cuarzo",
		tipo = "Casco",
		ranura = "A1",
		coste = 30,
		defensa = 3,
		marca = "TieneCascoCuarzo",
		descripcion = "Yelmo de placas de cuarzo lila con cerco y nasal de acero forjado y cresta de cristales.",
	},
	CorazaCuarzo = {
		nombre = "CorazaCuarzo",
		visible = "Coraza de Cuarzo",
		tipo = "Coraza",
		ranura = "A2",
		coste = 60,
		defensa = 5,
		marca = "TieneCorazaCuarzo",
		descripcion = "Peto y espaldar de cuarzo tallado sobre armazon de acero, hombreras con puntas de cristal y faldar.",
	},
	PernerasCuarzo = {
		nombre = "PernerasCuarzo",
		visible = "Perneras de Cuarzo",
		tipo = "Pernera",
		ranura = "A3",
		coste = 20,
		defensa = 2,
		marca = "TienePernerasCuarzo",
		descripcion = "Quijotes, rodilleras y grebas de cuarzo con correas de cuero y remaches de hierro.",
	},
}
ArmaduraCuarzo.PIEZAS = PIEZAS

-- Orden de la tienda: Casco, Coraza, Perneras (de arriba abajo del cuerpo)
ArmaduraCuarzo.ORDEN = { "CascoCuarzo", "CorazaCuarzo", "PernerasCuarzo" } :: { string }

function ArmaduraCuarzo.definicion(nombre: string?): Pieza?
	if not nombre then
		return nil
	end
	return PIEZAS[nombre]
end

function ArmaduraCuarzo.es(nombre: string?): boolean
	return nombre ~= nil and PIEZAS[nombre] ~= nil
end

-- Pieza de cuarzo de un TipoArmadura ("Casco", "Coraza", "Pernera"), o nil.
function ArmaduraCuarzo.porTipo(tipo: string): Pieza?
	for _, nombre in ipairs(ArmaduraCuarzo.ORDEN) do
		local p = PIEZAS[nombre]
		if p.tipo == tipo then
			return p
		end
	end
	return nil
end

-- Defensa que aporta `nombre` si esta en la ranura cuyo TipoArmadura es `tipoRanura` (0 si no encaja).
function ArmaduraCuarzo.defensaEn(nombre: string?, tipoRanura: string): number
	local p = ArmaduraCuarzo.definicion(nombre)
	if p and p.tipo == tipoRanura then
		return p.defensa
	end
	return 0
end

return ArmaduraCuarzo
