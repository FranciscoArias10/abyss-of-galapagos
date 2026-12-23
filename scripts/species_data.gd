class_name SpeciesData
extends RefCounted
## Complete marine species encyclopedia for Abyss of Galápagos.
## Clearly indicates conservation status (endangered / vulnerable / protected / hostile monster)
## and whether each species is edible or must NOT be eaten.

const ENTRIES := [
	{
		"id": "sea_lettuce",
		"name": "Lechuga de Mar (Alga Ulva)",
		"sci": "Ulva lactuca",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Alimento marino abundante (+28 hambre, +18 salud).",
		"depth": "1 – 15 m (Rocas y lava donde da el sol)",
		"desc": "Alga verde rica en minerales, en láminas finas como el papel, que crece donde hay luz: en lo alto de las rocas y en las piedras sueltas de la arena. Es lo más fácil de encontrar y vuelve a crecer en pocos minutos.",
	},
	{
		"id": "edible_clam",
		"name": "Ostra Perlera del Pacífico",
		"sci": "Pinctada mazatlanica",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Molusco nutritivo abundante (+42 hambre, +32 salud).",
		"depth": "3 – 38 m (Costados de las rocas)",
		"desc": "Vive sujeta por la bisagra al costado de las rocas y tan cubierta de costra y algas que parece parte de ellas: la delata la abertura oscura, con una fila de escamas como dientes. Por dentro es de nácar. Cura las heridas y quita el hambre. En la reserva real su extracción está regulada.",
	},
	{
		"id": "green_urchin",
		"name": "Erizo Verde",
		"sci": "Lytechinus semituberculatus",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Se abre y se comen sus huevas (+16 hambre, +10 salud cada uno).",
		"depth": "2 – 24 m (Rocas y lava)",
		"desc": "Uno de los erizos más abundantes de las islas: pequeño, de púas verde lima y con cinco bandas violetas en la cáscara. Vive en grupos y raspa las algas hasta dejar la roca limpia. Dentro guarda cinco lenguas de huevas anaranjadas.",
	},
	{
		"id": "slipper_lobster",
		"name": "Langostino de Galápagos",
		"sci": "Scyllarides astori",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Mucha carne en la cola (+60 hambre, +45 salud).",
		"depth": "4 – 100 m (Cornisas, grietas y cuevas)",
		"desc": "Una langosta sin pinzas, ancha y acorazada, con las antenas convertidas en palas. De día se esconde bajo las cornisas y en las cuevas, muchas veces cabeza abajo; cuando oscurece sale a comer por la roca. En las islas se pesca para el consumo local.",
	},
	{
		"id": "salema",
		"name": "Salema de Rayas Negras",
		"sci": "Brachygenys jessiae",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Pez de cardumen abundante (pesca/cocina planeada).",
		"depth": "3 – 20 m (Junto a paredes y laderas de roca)",
		"desc": "Un roncador plateado con unas siete franjas negras del hocico a la cola, una de ellas sobre el ojo. Solo vive en Galápagos. De día forma cardúmenes de cientos junto a la roca, que se deshacen de noche. Come plancton y peces pequeños.",
	},
	{
		"id": "creolefish",
		"name": "Cabrilla / Gringuito",
		"sci": "Cephalopholis colonus",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Especie abundante de aguas abiertas (pesca planeada).",
		"depth": "5 – 40 m (Paredes y arrecifes)",
		"desc": "Pez rojo salmón con manchas claras en el lomo que patrulla a media agua en grupos compactos junto a paredes volcánicas.",
	},
	{
		"id": "snapper",
		"name": "Pargo Azul y Dorado",
		"sci": "Lutjanus viridis",
		"status": "edible",
		"badge": "COMESTIBLE",
		"edible_text": "Sí — Pez de cardumen abundante (pesca/cocina planeada).",
		"depth": "3 – 30 m (Arrecife rocoso)",
		"desc": "Pez amarillo vivo con cinco líneas azul pálido bordeadas de negro. De día descansa en grupos apretados junto a las rocas y de noche se dispersa a cazar.",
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
	},
	{
		"id": "sea_lion",
		"name": "Lobo Marino de Galápagos",
		"sci": "Zalophus wollebaeki",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Especie en peligro, propia de estas islas. Se mira, no se toca.",
		"depth": "0 – 50 m (Costas, bahías e islotes)",
		"desc": "Bajo el agua es puro juego: da vueltas alrededor del buzo, se pone panza arriba y suelta burbujas. Respira aire, así que cada pocos minutos sube a la superficie. Suele haber en el Islote Camaño.",
	},
	{
		"id": "iguana",
		"name": "Iguana Marina",
		"sci": "Amblyrhynchus cristatus",
		"status": "vulnerable",
		"badge": "VULNERABLE · NO COMER",
		"edible_text": "PROHIBIDO — Especie vulnerable que solo existe en Galápagos.",
		"depth": "0 – 15 m (Costas de lava con algas)",
		"desc": "El único lagarto que come en el mar: se agarra a la roca con las uñas y arranca las algas a mordiscos. Luego se calienta al sol en la lava y estornuda la sal que le sobra. Hay una colonia en el Islote Camaño.",
	},
	{
		"id": "seahorse",
		"name": "Caballito de Mar del Pacífico",
		"sci": "Hippocampus ingens",
		"status": "vulnerable",
		"badge": "VULNERABLE · NO COMER",
		"edible_text": "PROHIBIDO — Especie vulnerable. No lo toques ni lo sueltes de su rama.",
		"depth": "1 – 60 m (Algas, raíces y ramas hundidas)",
		"desc": "Uno de los caballitos más grandes del mundo: llega a 30 cm. Se sujeta con la cola a ramas y raíces, y cambia de color para parecerse a ellas. Es el macho quien lleva las crías en su bolsa. Búscalo en los mangles hundidos del Islote Camaño.",
	},
	{
		"id": "grouper",
		"name": "Bacalao de Galápagos (Mero)",
		"sci": "Mycteroperca olfax",
		"status": "vulnerable",
		"badge": "VULNERABLE · NO COMER",
		"edible_text": "PROHIBIDO — Vulnerable por la sobrepesca: quedan muchos menos que antes.",
		"depth": "5 – 60 m (Fondos y paredes de roca)",
		"desc": "Mero de hasta 1,2 m con la aleta dorsal alta como una vela, pardo y moteado. Vive casi solo en Galápagos y las islas Cocos y Malpelo. Caza al acecho, parado junto a las rocas, y es curioso: se acerca a mirar a los buzos.",
	},
	{
		"id": "whitetip",
		"name": "Tintorera (Punta Blanca)",
		"sci": "Triaenodon obesus",
		"status": "vulnerable",
		"badge": "VULNERABLE · NO COMER",
		"edible_text": "PROHIBIDO — Tiburón protegido en la reserva.",
		"depth": "3 – 40 m (Cuevas y cornisas)",
		"desc": "Tiburón delgado de aletas con la punta blanca. De día duerme en la arena de las cuevas, a menudo varios juntos, porque puede respirar quieto; de noche caza entre las grietas. Inofensivo si no se le molesta.",
	},
	{
		"id": "eagle_ray",
		"name": "Raya Águila Moteada",
		"sci": "Aetobatus laticeps",
		"status": "vulnerable",
		"badge": "VULNERABLE · NO COMER",
		"edible_text": "PROHIBIDO — Especie vulnerable. No comestible.",
		"depth": "3 – 45 m (Arrecifes y canales)",
		"desc": "Raya elegante de dorso negro moteado de blanco que planea en grupos silenciosos sobre la arena. Muy tímida ante los buzos.",
	},
	{
		"id": "batfish",
		"name": "Pez Murciélago de Labios Rojos",
		"sci": "Ogcocephalus darwini",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Rareza de estas islas.",
		"depth": "3 – 76 m (Arena y limo)",
		"desc": "Nada mal y camina: se apoya en las aletas para arrastrarse por el fondo. Bajo el cuerno esconde un señuelo con el que atrae a los camarones que come. Si te acercas demasiado sale disparado entre una nube de limo.",
	},
	{
		"id": "soldierfish",
		"name": "Pez Soldado Panámico",
		"sci": "Myripristis leiognathus",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Pez nocturno de las cuevas.",
		"depth": "1 – 30 m (Cuevas y grietas)",
		"desc": "Rojo y de ojos enormes. Pasa el día en grupos quietos en la penumbra de las cuevas y sale de noche a comer plancton.",
	},
	{
		"id": "angelfish",
		"name": "Pez Ángel Real",
		"sci": "Holacanthus passer",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Especie ornamental esencial del arrecife.",
		"depth": "3 – 30 m (Arrecife rocoso)",
		"desc": "Único pez ángel nativo de Galápagos: azul marino intenso con franja blanca vertical y cola amarilla brillante. Se alimenta de esponjas.",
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
	},
	{
		"id": "vent_wraith",
		"name": "Vent Wraith (Espectro Abisal)",
		"sci": "Abyssus draconis [HOSTIL]",
		"status": "monster",
		"badge": "MONSTRUO · NO COMESTIBLE",
		"edible_text": "OBJETIVO DE EXTERMINIO — Letal y tóxico. Daña gravemente el traje.",
		"depth": "30 – 230 m (Fumarolas y Fosa de Fernandina)",
		"desc": "Un pez dragón de 15 m que nadie ha descrito: dos ojos y cuatro lámparas que parecen ojos, agujas que no le caben en la boca y un señuelo que se vuelve carmesí al cazar. Le atraen las linternas y los hábitats.",
	},
]


static func status_color(status: String) -> Color:
	match status:
		"edible":
			return Color(0.38, 0.98, 0.56)
		"endangered":
			return Color(1.0, 0.34, 0.30)
		"vulnerable":
			return Color(1.0, 0.55, 0.28)
		"monster":
			return Color(0.95, 0.25, 0.72)
		_:
			return Color(1.0, 0.76, 0.32)


static func preview_mesh(kind: String) -> Mesh:
	if Fauna.has(kind):
		return Fauna.mesh(kind)
	match kind:
		"sea_lettuce":
			return AssetFactory.get_mesh("ore_sea_lettuce_0", func(): return AssetFactory.ore_mesh("sea_lettuce", 810))
		"edible_clam":
			return Fauna.mesh("pearl_oyster")
		"wraith", "vent_wraith":
			return Fauna.mesh("wraith")
		_:
			return AssetFactory.sphere(0.4)
