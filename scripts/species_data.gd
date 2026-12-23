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
		"id": "manta",
		"name": "Mantarraya Gigante",
		"sci": "Mobula birostris",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Especie en peligro. En Ecuador está prohibido pescarla.",
		"depth": "0 – 40 m (Paredes y corrientes)",
		"desc": "Hasta 7 m de punta a punta, sin aguijón: solo filtra plancton. Por la mañana y al caer la tarde come cerca de la superficie con la boca abierta; en las horas de sol visita a los peces ángel para que la limpien. Quédate quieto y pasará por encima de ti.",
	},
	{
		"id": "penguin",
		"name": "Pingüino de Galápagos",
		"sci": "Spheniscus mendiculus",
		"status": "endangered",
		"badge": "EN PELIGRO · NO COMER",
		"edible_text": "PROHIBIDO — Es uno de los pingüinos más escasos del mundo.",
		"depth": "0 – 30 m (Costas de lava)",
		"desc": "El único pingüino que vive en el ecuador. Duerme en la lava de la orilla y sale al mar al amanecer. Caza en grupo, subiendo desde debajo del cardumen, y vuelve de un salto que acaba de pie en la roca. Hay colonias en Isabela y Fernandina, y unas pocas parejas en Bartolomé y Floreana.",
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
		"id": "galapagos_shark",
		"name": "Tiburón de Galápagos",
		"sci": "Carcharhinus galapagensis",
		"status": "protected",
		"badge": "PROTEGIDO · NO COMER",
		"edible_text": "PROHIBIDO — En la reserva no se pescan tiburones.",
		"depth": "3 – 180 m (Laderas con corriente)",
		"desc": "Gris bronce, de hasta 3 m. Es curioso: viene a verte y da vueltas a tu alrededor. Si lo persigues te avisa: arquea el lomo, baja las aletas y nada tieso. Apártate entonces, porque si insistes muerde. De noche va más lejos y más deprisa, a cazar.",
	},
	{
		"id": "octopus",
		"name": "Pulpo de Galápagos",
		"sci": "Octopus oculifer",
		"status": "protected",
		"badge": "NO COMESTIBLE · PROTEGIDO",
		"edible_text": "No comestible — Vive casi solo en estas islas.",
		"depth": "0 – 50 m (Huecos en la lava)",
		"desc": "Su casa es un hueco en la roca: la delatan las conchas vacías de la puerta. Cambia de color y de piel para parecerse a lo que pisa. Si lo asustas se pone blanco, suelta una nube de tinta y escapa a chorro. Sale a cazar sobre todo al atardecer y al amanecer.",
	},
	{
		"id": "spiny_lobster_red",
		"name": "Langosta Espinosa Roja",
		"sci": "Panulirus penicillatus",
		"status": "protected",
		"badge": "EN VEDA · NO COMER",
		"edible_text": "Ahora no — Está en veda. En las islas solo se pesca en temporada, con cupo y talla mínima.",
		"depth": "1 – 16 m (Cornisas de lava)",
		"desc": "Pasa el día bajo una cornisa con otras langostas y solo asoma las antenas, largas y duras, con las que apunta a quien se acerca. De noche sale andando a buscar comida. Si la sorprendes fuera, huye de espaldas a coletazos.",
	},
	{
		"id": "spiny_lobster_green",
		"name": "Langosta Espinosa Verde",
		"sci": "Panulirus gracilis",
		"status": "protected",
		"badge": "EN VEDA · NO COMER",
		"edible_text": "Ahora no — Está en veda. En las islas solo se pesca en temporada, con cupo y talla mínima.",
		"depth": "0 – 18 m (Grietas y cornisas)",
		"desc": "Verde azulada, con una banda blanca en el borde de cada anillo de la cola. Vive como la roja, bajo las cornisas, y tampoco tiene pinzas: se defiende con las espinas y las antenas. Es nocturna.",
	},
	{
		"id": "moray_green",
		"name": "Morena Verde Panámica",
		"sci": "Gymnothorax castaneus",
		"status": "protected",
		"badge": "NO COMESTIBLE · MUERDE",
		"edible_text": "No comestible — Déjale su hueco.",
		"depth": "3 – 35 m (Huecos y grietas)",
		"desc": "Pasa del metro de largo. De día solo saca la cabeza de su hueco y abre y cierra la boca: no amenaza, está respirando. Si te quedas encima de su puerta, muerde. Cuando oscurece sale a cazar pegada al fondo.",
	},
	{
		"id": "moray_dovii",
		"name": "Morena de Puntos Finos",
		"sci": "Gymnothorax dovii",
		"status": "protected",
		"badge": "NO COMESTIBLE · MUERDE",
		"edible_text": "No comestible — Déjale su hueco.",
		"depth": "3 – 36 m (Huecos y grietas)",
		"desc": "Parda muy oscura y salpicada de puntos claros, finos como la arena. Es de las grandes: puede llegar a 1,7 m. De día vigila desde su hueco y de noche recorre las rocas en busca de peces dormidos.",
	},
	{
		"id": "moray_zebra",
		"name": "Morena Cebra",
		"sci": "Gymnomuraena zebra",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — La más tranquila de las morenas.",
		"depth": "3 – 40 m (Huecos y grietas)",
		"desc": "Parda rojiza, con anillos blancos finos de la cabeza a la cola. No tiene colmillos sino muelas planas, con las que tritura cangrejos y erizos. Es tímida: suele esconderse antes que morder.",
	},
	{
		"id": "moray_jewel",
		"name": "Morena Pinta",
		"sci": "Muraena lentiginosa",
		"status": "protected",
		"badge": "NO COMESTIBLE · MUERDE",
		"edible_text": "No comestible — Déjale su hueco.",
		"depth": "1 – 25 m (Grietas de roca somera)",
		"desc": "La más pequeña, de unos 60 cm: parda, con lunares amarillos de borde oscuro. Pasa el día a cubierto en su grieta, con la cabeza fuera, y sale de noche a comer crustáceos y peces.",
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
		"id": "sergeant",
		"name": "Sargento Mayor",
		"sci": "Abudefduf troschelii",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Pez pequeño de arrecife.",
		"depth": "0 – 12 m (Sobre rocas someras)",
		"desc": "Cinco barras negras sobre plata y amarillo, como los galones de un sargento. Vive en grupos sueltos sobre las rocas donde da el sol y se alimenta de plancton y de algas. El macho cuida los huevos, pegados a la piedra.",
	},
	{
		"id": "damselfish",
		"name": "Damisela Gigante",
		"sci": "Microspathodon dorsalis",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Jardinera del arrecife.",
		"depth": "1 – 25 m (Rocas someras con algas)",
		"desc": "Tiene su propio césped de algas sobre una roca y echa de él a cualquiera: peces mucho mayores, cardúmenes enteros y buzos. Es azul muy oscura, casi negra, y las aletas le acaban en puntas largas.",
	},
	{
		"id": "hogfish",
		"name": "Vieja Mexicana",
		"sci": "Bodianus diplotaenia",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Mantiene a raya erizos y cangrejos.",
		"depth": "5 – 75 m (Arrecife rocoso)",
		"desc": "Todas nacen hembras, rojizas y con dos líneas oscuras; la mayor del grupo puede volverse macho: verde grisáceo, de cabeza rosada, con una barra amarilla y un bulto en la frente. Es curiosa: se acerca a mirar al buzo y acude en cuanto alguien abre un erizo o una ostra.",
	},
	{
		"id": "puffer",
		"name": "Pez Globo Moteado (Tamborín)",
		"sci": "Arothron meleagris",
		"status": "protected",
		"badge": "VENENOSO · NO COMER",
		"edible_text": "VENENOSO — La piel y las vísceras llevan tetrodotoxina, un veneno mortal.",
		"depth": "1 – 24 m (Rocas y corales)",
		"desc": "Negro con cientos de puntos blancos, o amarillo entero en su fase dorada. Rema despacio con las aletas y muerde el coral con el pico. Si se ve acorralado traga agua hasta quedar redondo como un balón.",
	},
	{
		"id": "porcupinefish",
		"name": "Pez Erizo",
		"sci": "Diodon hystrix",
		"status": "protected",
		"badge": "VENENOSO · NO COMER",
		"edible_text": "VENENOSO — La piel y las vísceras llevan tetrodotoxina, un veneno mortal.",
		"depth": "2 – 50 m (Cuevas y cornisas)",
		"desc": "Pasa el día bajo una cornisa y sale de noche, solo, a partir erizos, caracoles y cangrejos con su pico. Si se asusta traga agua hasta quedar como un balón y se le levantan todas las púas, que de normal lleva pegadas al cuerpo.",
	},
	{
		"id": "boxfish",
		"name": "Pez Cofre Moteado",
		"sci": "Ostracion meleagris",
		"status": "protected",
		"badge": "VENENOSO · NO COMER",
		"edible_text": "VENENOSO — Asustado suelta por la piel un veneno que puede matar a otros peces.",
		"depth": "1 – 30 m (Rocas y corales)",
		"desc": "Va metido en una caja de placas de hueso: rema con las aletas sin doblar el cuerpo. El macho es azul con lunares naranjas; las hembras, casi negras con puntos blancos. Al atardecer él sube con una de ellas a desovar.",
	},
	{
		"id": "rainbow_wrasse",
		"name": "Doncella Arcoíris",
		"sci": "Thalassoma lucasanum",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Demasiado pequeña; limpia de restos el arrecife.",
		"depth": "2 – 25 m (Rocas poco profundas)",
		"desc": "Nunca está quieta. Las más, amarillas y con dos franjas oscuras; unas pocas se vuelven machos azules de collar amarillo. Llega en bandada en cuanto el buzo abre un erizo o una ostra, y hacia el mediodía varias suben de golpe a desovar.",
	},
	{
		"id": "hawkfish",
		"name": "Pez Halcón de Manchas",
		"sci": "Cirrhitichthys oxycephalus",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Cazador diminuto de los corales.",
		"depth": "1 – 40 m (Corales y rocas)",
		"desc": "Sin vejiga natatoria, se hunde si deja de nadar: vive posado, apoyado en los radios gruesos de sus aletas, en lo alto de un coral o una roca. Desde ahí se lanza a por camarones y peces pequeños y vuelve a su sitio, o salta a otro.",
	},
	{
		"id": "barberfish",
		"name": "Pez Mariposa Barbero",
		"sci": "Johnrandallia nigrirostris",
		"status": "protected",
		"badge": "NO COMESTIBLE · LIMPIADOR",
		"edible_text": "No comestible — Quita los parásitos a tiburones y mantas.",
		"depth": "3 – 40 m (Rocas con corriente)",
		"desc": "El limpiador de Galápagos. Cada grupo tiene su roca, y a ella acuden los tiburones martillo y las mantas: giran despacio mientras los barberos les picotean la piel. Es amarillo pálido, con una banda negra a lo largo del lomo y otra en la frente.",
	},
	{
		"id": "trumpetfish",
		"name": "Pez Trompeta",
		"sci": "Aulostomus chinensis",
		"status": "protected",
		"badge": "NO COMESTIBLE · ARRECIFE",
		"edible_text": "No comestible — Cazador al acecho.",
		"depth": "3 – 30 m (Arrecifes y abanicos de mar)",
		"desc": "Largo y tieso como un palo. Se cuelga cabeza abajo junto a los abanicos de mar para no ser visto, o se pega al lomo de un pez más grande y, escondido tras él, se acerca a su presa y la aspira de golpe. Los hay pardos y amarillos.",
	},
	{
		"id": "zayapa",
		"name": "Zayapa (Cangrejo Rojo)",
		"sci": "Grapsus grapsus",
		"status": "protected",
		"badge": "NO COMESTIBLE · ORILLA",
		"edible_text": "No comestible — Y no hay quien la atrape.",
		"depth": "0 m (Lava de la orilla)",
		"desc": "Roja y naranja sobre la lava negra; las crías son casi negras, para que no las vean. Raspa las algas de la roca con las pinzas. En cuanto te acercas corre de lado, salta de piedra en piedra y se esconde detrás.",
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


## The model as its card shows it, for _ModelSlot3D.setup_parts: [mesh, how it is turned, {"show":
## instance parameters of its shader, "skin": a material of its own, "box": the room it takes}].
static func preview(kind: String) -> Array:
	var mesh := preview_mesh(kind)
	if kind == "penguin":
		var up := Basis(Vector3.RIGHT, Penguin.UPRIGHT)
		return [[mesh, Transform3D(up, Vector3.ZERO), {"show": {"swim_amount": 0.0, "fold": 0.84, "stand": PI - Penguin.UPRIGHT,
				"crane": Vector2(0.30, 0.25), "nod": Vector2(-Penguin.UPRIGHT - 0.28, 0.35)}, "box": AABB(Vector3(-0.08, -0.07, -0.185), Vector3(0.16, 0.14, 0.375))}]]
	if kind.begins_with("spiny"):
		# its antennae up, as it holds them at its door
		var body := mesh.get_aabb()
		body.position.z = -0.27
		body.size.z = body.end.z + 0.27 if body.end.z > 0.0 else body.size.z
		return [[mesh, Transform3D.IDENTITY, {"show": {"horns": Vector4(0.62, 0.34, 0.46, 0.62)}, "box": body}]]
	if kind == "octopus":
		return [[mesh, Transform3D.IDENTITY, {"box": OctopusBody.still(mesh.surface_get_material(0))}]]
	if kind.begins_with("moray"):
		return [[mesh, Transform3D.IDENTITY, Moray.still(mesh)]]
	return [[mesh, Transform3D.IDENTITY]]


static func preview_mesh(kind: String) -> Mesh:
	if kind in ["hogfish", "boxfish"]:
		return Fauna.mesh(kind + "_male")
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
