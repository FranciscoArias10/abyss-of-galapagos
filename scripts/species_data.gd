class_name SpeciesData
extends RefCounted
## Complete marine species encyclopedia for Abyss of Galápagos.
## Clearly indicates conservation status (endangered / protected / hostile monster)
## and whether each species is edible or must NOT be eaten.

const ENTRIES := [
	{
		"id": "sea_lettuce",
		"name": "Lechuga de Mar (Alga Ulva)",
		"sci": "Ulva lactuca",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Alimento marino abundante (+28 hambre, +18 salud).",
		"depth": "1 – 25 m (Arrecifes someros y rocas)",
		"desc": "Alga verde rica en minerales que tapiza las rocas volcánicas soleadas del Canal Bolívar. Fuente segura y sostenible de energía bajo el mar.",
		"mesh_kind": "sea_lettuce",
	},
	{
		"id": "edible_clam",
		"name": "Ostra Perlera del Pacífico",
		"sci": "Pinctada mazatlanica",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Molusco nutritivo abundante (+42 hambre, +32 salud).",
		"depth": "1 – 30 m (Rocas, grietas y cascajo)",
		"desc": "Concha plana y redonda con dos alas junto a la bisagra, escamosa y oscura por fuera y de nácar iridiscente por dentro. Vive sujeta a las rocas. Aporta proteínas rápidas para curar heridas y combatir el hambre. En la reserva real su extracción está regulada.",
		"mesh_kind": "edible_clam",
	},
	{
		"id": "salema",
		"name": "Salema de Rayas Negras",
		"sci": "Xenichthys agassizii",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Pez de cardumen abundante (pesca/cocina planeada).",
		"depth": "2 – 20 m (Aguas someras)",
		"desc": "Pez plateado con rayas oscuras longitudinales que forma cardúmenes enormes cerca de las islas. Base de la cadena alimentaria costera.",
		"mesh_kind": "salema",
	},
	{
		"id": "creolefish",
		"name": "Cabrilla / Gringuito",
		"sci": "Paranthias colonus",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Especie abundante de aguas abiertas (pesca planeada).",
		"depth": "5 – 40 m (Paredes y arrecifes)",
		"desc": "Pez rojo salmón con manchas claras en el lomo que patrulla a media agua en grupos compactos junto a paredes volcánicas.",
		"mesh_kind": "creolefish",
	},
	{
		"id": "hammerhead",
		"name": "Tiburón Martillo Festoneado",
		"sci": "Sphyrna lewini",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Especie en peligro crítico protegida en Galápagos.",
		"depth": "10 – 60 m (Corrientes profundas)",
		"desc": "Depredador icónico de Galápagos reconocible por su cabeza en forma de martillo. Está en peligro crítico de extinción: nunca debe cazarse ni comerse.",
		"mesh_kind": "hammerhead",
	},
	{
		"id": "turtle",
		"name": "Tortuga Verde del Pacífico",
		"sci": "Chelonia mydas",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Especie amenazada estrictamente protegida.",
		"depth": "1 – 35 m (Bahías y praderas de algas)",
		"desc": "Reptil marino pacífico que pasta algas sobre las rocas volcánicas y anida en las playas del archipiélago. Totalmente protegida por ley.",
		"mesh_kind": "turtle",
	},
	{
		"id": "eagle_ray",
		"name": "Raya Águila Moteada",
		"sci": "Aetobatus narinari",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Especie vulnerable/en peligro. No comestible.",
		"depth": "3 – 45 m (Arrecifes y canales)",
		"desc": "Raya elegante de dorso negro moteado de blanco que planea en grupos silenciosos sobre la arena. Muy tímida ante los buzos.",
		"mesh_kind": "eagle_ray",
	},
	{
		"id": "king_angelfish",
		"name": "Pez Ángel Real",
		"sci": "Holacanthus passer",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Especie ornamental esencial del arrecife.",
		"depth": "3 – 30 m (Arrecife rocoso)",
		"desc": "Único pez ángel nativo de Galápagos: azul marino intenso con franja blanca vertical y cola amarilla brillante. Se alimenta de esponjas.",
		"mesh_kind": "king_angelfish",
	},
	{
		"id": "moorish_idol",
		"name": "Ídolo Moro",
		"sci": "Zanclus cornutus",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Pez delicado de arrecife.",
		"depth": "3 – 40 m (Arrecifes y corales)",
		"desc": "Pez de silueta alta con bandas negras, blancas y amarillas y un largo filamento dorsal. Nada en parejas explorando grietas.",
		"mesh_kind": "moorish_idol",
	},
	{
		"id": "surgeonfish",
		"name": "Cirujano Cola Amarilla",
		"sci": "Prionurus laticlavius",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Mantiene limpio el arrecife raspando algas.",
		"depth": "1 – 20 m (Rocas y arcos marinos)",
		"desc": "Pez gris pizarra con cola amarilla viva y espinas defensivas en el pedúnculo caudal. Forma grandes bancos sobre rocas con musgo.",
		"mesh_kind": "surgeonfish",
	},
	{
		"id": "parrotfish",
		"name": "Pez Loro Barba Azul",
		"sci": "Scarus ghobban",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Vital generador de arena coralina.",
		"depth": "2 – 30 m (Corales y rocas)",
		"desc": "Pez grande verde-azulado con pico fusionado que raspa algas del coral y produce arena blanca fina. Esencial para el ecosistema.",
		"mesh_kind": "parrotfish",
	},
	{
		"id": "vent_wraith",
		"name": "Vent Wraith (Espectro Abisal)",
		"sci": "Abyssus draconis [HOSTIL]",
		"status": "monster",
		"badge": "MONSTRUO · NO COMESTIBLE",
		"edible_text": "OBJETIVO DE EXTERMINIO — Letal y tóxico. Daña gravemente el traje.",
		"depth": "30 – 230 m (Fumarolas y Fosa Wolf)",
		"desc": "Depredador abisal de 15 m con seis ojos bioluminiscentes, colmillos dobles y señuelo carmesí. Atraído por linternas y hábitats: debe ser eliminado para asegurar las profundidades.",
		"mesh_kind": "wraith",
	},
]


static func status_color(status: String) -> Color:
	match status:
		"edible":
			return Color(0.38, 0.98, 0.56)
		"endangered":
			return Color(1.0, 0.34, 0.30)
		"monster":
			return Color(0.95, 0.25, 0.72)
		_:
			return Color(1.0, 0.76, 0.32)


static func preview_mesh(kind: String) -> Mesh:
	match kind:
		"sea_lettuce":
			return AssetFactory.get_mesh("ore_sea_lettuce_0", func(): return AssetFactory.ore_mesh("sea_lettuce", 810))
		"edible_clam":
			return AssetFactory.get_mesh("ore_edible_clam_0", func(): return AssetFactory.ore_mesh("edible_clam", 820))
		"salema":
			return AssetFactory.get_mesh("sl_salema", CreatureMeshes.salema)
		"creolefish":
			return AssetFactory.get_mesh("sl_creole", CreatureMeshes.creolefish)
		"hammerhead":
			return AssetFactory.get_mesh("sl_hammerhead", CreatureMeshes.hammerhead)
		"turtle":
			return AssetFactory.get_mesh("sl_turtle", CreatureMeshes.turtle_body)
		"eagle_ray":
			return AssetFactory.get_mesh("sl_eagle_ray", CreatureMeshes.eagle_ray)
		"king_angelfish":
			return AssetFactory.get_mesh("sl_angel", CreatureMeshes.king_angelfish)
		"moorish_idol":
			return AssetFactory.get_mesh("sl_idol", CreatureMeshes.moorish_idol)
		"surgeonfish":
			return AssetFactory.get_mesh("sl_surgeon", CreatureMeshes.yellowtail_surgeonfish)
		"parrotfish":
			return AssetFactory.get_mesh("sl_parrot", CreatureMeshes.bluechin_parrotfish)
		"wraith", "vent_wraith":
			return AssetFactory.get_mesh("wraith", func(): return AssetFactory.wraith_head())
		_:
			return AssetFactory.sphere(0.4)
