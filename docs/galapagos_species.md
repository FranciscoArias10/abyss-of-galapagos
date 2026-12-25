# Especies de Galápagos — catálogo para el juego

Referencia para añadir fauna y flora **real** de Galápagos a *Abyss of Galápagos*.
Cada entrada tiene lo necesario para modelarla y darle comportamiento: nombre
común (español / inglés), nombre científico, tamaño adulto, aspecto, dónde vive
(profundidad / zona) y cómo se comporta.

Estado en el juego: **✅ ya está** · *(vacío) pendiente*.
**E** = endémica de Galápagos (no existe en ningún otro lugar).

Fuentes principales:
- Fundación Charles Darwin, *Galapagos Species Database* y checklists
  (peces 2012, aves 2017, reptiles 2016, mamíferos 2016, cnidarios 2012, crustáceos 2012):
  <https://datazone.darwinfoundation.org/en/checklist>
- *List of Fishes of the Galapagos Archipelago, Ecuador (Version 2.0)*, 2024,
  Journal of the Ocean Science Foundation: <https://repository.si.edu/handle/10088/122063>
  (≈590+ taxones de peces, 67 endémicos).
- IMMA Galápagos (mamíferos marinos): <https://www.marinemammalhabitat.org/factsheets/galapagos-archipelago-imma>
- Listas de aves de Galápagos (185 especies registradas, ~31 endémicas).

> Regla del proyecto: **solo especies que existen de verdad en Galápagos.**
> Las criaturas inventadas del juego (los *Vent Wraiths*) son la única excepción
> y están marcadas como ficción.

> **Cuenta (2026-12-24, solo animales marinos):** 83 especies en el juego y 37 pendientes en esta lista.
> No se añaden los que solo tienen registros aislados en las islas, como el mero gigante
> (*Epinephelus quinquefasciatus*) o el pez unicornio (*Naso brevirostris*). Los nombres siguen la lista de
> peces de Galápagos del *Journal of the Ocean Science Foundation*: <https://oceansciencefoundation.org/josf46c.html>.

---

## 1. Peces óseos de arrecife y costa

| Estado | Especie | Científico | Tamaño | Aspecto | Hábitat / comportamiento |
|---|---|---|---|---|---|
| ✅ | Salema de rayas negras · Black-striped salema | *Brachygenys jessiae* (**E**; antes *Xenocys*) | 25–30 cm | plateada azulada, con unas siete franjas negras iguales del hocico a la cola, una de ellas por el ojo | de día, cardúmenes de cientos junto a paredes y laderas de roca, 3–20 m; come plancton y peces pequeños (`salema`) |
| ✅ | Salema blanca · White salema | *Xenichthys agassizii* (**E**) | 15–20 cm | plateada azulada, sin franjas, de ojos enormes, con una mancha oscura en la raíz de la cola | cardúmenes apretados de 60 a 100 sobre laderas y paredes de roca, 3–18 m, todas mirando hacia el mismo lado; de noche se dispersan (`white_salema`, `fish_school.gd`) |
| ✅ | Cabrilla / gringuito · Pacific creolefish | *Cephalopholis colonus* (antes *Paranthias*) | 30 cm | rojo salmón, puntos blancos en el lomo | grupos a media agua junto a paredes, 5–40 m |
| ✅ | Cirujano cola amarilla / barbero · Yellowtail surgeonfish | *Prionurus laticlavius* | 40 cm | gris pizarra, cola amarillo intenso, bisturíes negros en el pedúnculo | grandes cardúmenes pastando algas en roca, 1–20 m |
| ✅ | Pez ángel real · King angelfish | *Holacanthus passer* | 35 cm | azul marino oscuro, barra blanca vertical tras la aleta pectoral, cola amarilla (hembra con pélvicas amarillas) | solitario o en parejas sobre roca y arrecife, 3–30 m; el único pez ángel de las islas |
| ✅ | Ídolo moro · Moorish idol | *Zanclus cornutus* | 20 cm | disco alto, franjas negras/blancas/amarillas, filamento dorsal largo | parejas o grupos pequeños, 3–40 m |
| ✅ | Loro barba azul · Bluechin parrotfish | *Scarus ghobban* | 75 cm | macho verde‑azulado con bordes naranja; hembra amarilla con barras azules | raspa algas del coral y la roca (oye el "crunch"), 2–30 m; cambia de sexo hembra→macho |
| ✅ | Pez mariposa barbero · Barberfish | *Johnrandallia nigrirostris* | 18–20 cm | amarillo pálido, con una banda negra a lo largo del lomo, otra en la frente y el hocico oscuro | el limpiador de las islas, 3–40 m: cada grupo tiene su roca, y a ella acuden tiburones martillo y mantas (`barberfish`, `fish_school.gd`) |
| ✅ | Damisela gigante · Giant damselfish | *Microspathodon dorsalis* | 30 cm | gris oscuro azulado, casi negro, con las puntas de las aletas y de la cola muy largas | cultiva un césped de algas en su roca, 1–25 m, y echa de él a peces, cardúmenes y buzos (`damselfish`, `reef_fish.gd`) |
| ✅ | Sargento mayor del Pacífico · Panamic sergeant major | *Abudefduf troschelii* | 20 cm | plateado, amarillo por arriba, con 5 barras negras | grupos sueltos sobre roca con sol, 0–12 m; pica plancton y algas (`sergeant`, `fish_school.gd`) |
| ✅ | Doncella arcoíris de Cortés · Cortez rainbow wrasse | *Thalassoma lucasanum* | 12–16 cm | casi todas, amarillas con dos franjas oscuras y el vientre rosado; el macho final, azul violeta con un collar amarillo | bandos inquietos sobre la roca somera, 2–25 m; acuden a lo que abre el buzo y hacia el mediodía suben de golpe a desovar (`rainbow_wrasse`, `rainbow_wrasse_male`, `fish_school.gd`) |
| ✅ | Vieja mexicana · Mexican hogfish | *Bodianus diplotaenia* | 75 cm | macho verde grisáceo, de cabeza rosada, con una barra amarilla y un bulto en la frente; hembra rojiza con dos líneas oscuras | un macho y sus hembras recorren la roca, 5–75 m, y hurgan en la arena; se acercan al buzo y acuden cuando abre un erizo o una ostra (`hogfish`, `hogfish_male`) |
| ✅ | Pez trompeta · Pacific trumpetfish | *Aulostomus chinensis* | 80 cm | largo y tieso, pardo con rayas o amarillo entero | cuelga cabeza abajo junto a los abanicos o caza pegado al lomo de un pez mayor (`trumpetfish`, `trumpetfish_yellow`) |
| ✅ | Pez globo / tamborín · Guineafowl puffer | *Arothron meleagris* | 45 cm | negro con lunares blancos, o fase amarilla | lento, solitario, 1–25 m; muerde el coral y, acorralado, se hincha de agua (`puffer`, `puffer_golden`). Venenoso |
| ✅ | Pez erizo · Spot-fin porcupinefish | *Diodon hystrix* | 50–70 cm | pardo claro con puntos negros también en las aletas, vientre blanco, púas largas pegadas al cuerpo | de día descansa bajo su cornisa; de noche sale solo a partir erizos y caracoles, 2–50 m; acorralado se hincha y levanta las púas (`porcupinefish`, `reef_fish.gd`). Venenoso |
| ✅ | Pez cofre / pez caja · Spotted boxfish | *Ostracion meleagris* | 15–20 cm | caja de placas de hueso; hembra casi negra con puntos blancos, macho de costados azules con lunares naranjas | un macho y sus hembras, cada una con su terreno, 1–30 m; rema con las aletas y picotea esponjas y ascidias; al atardecer la pareja sube a desovar (`boxfish`, `boxfish_male`, `reef_fish.gd`). Venenoso |
| ✅ | Morenas verde, de puntos finos y cebra · Panamic green, fine-spotted & zebra morays | *Gymnothorax castaneus*, *G. dovii*, *Gymnomuraena zebra* | 1–1.7 m | verde oliva · parda oscura con puntos finos · parda rojiza con anillos blancos | de día asoma la cabeza por la puerta de su túnel y respira con la boca abierta; muerde a quien se queda encima; de noche sale a cazar (`moray_green`, `moray_dovii`, `moray_zebra`, `moray.gd`) |
| ✅ | Morena pinta · Jewel moray | *Muraena lentiginosa* | 60 cm | marrón con lunares amarillos bordeados de negro | grietas someras, 1–25 m (`moray_jewel`) |
| ✅ | Cabrilla bacalao / mero · Sailfin grouper (bacalao) | *Mycteroperca olfax* (casi **E**, vulnerable) | 1.2 m | marrón‑gris o fase dorada, aleta dorsal alta | depredador de fondo rocoso, 5–60 m; pesquería tradicional. Ronda despacio el jardín del islote Camaño (`grouper`) |
| ✅ | Pargo negro · Dog snapper / Pacific dog snapper | *Lutjanus novemfasciatus* | 0,7–1,7 m | pardo cobrizo a casi negro, con barras tenues y colmillos más largos que su pupila | el mayor de los pargos, 0–60 m: de día, solo, a la sombra de una cornisa o una roca, y huye pegado a ella si el buzo se acerca; de noche ronda el arrecife y embiste a los peces dispersos (`dog_snapper`, `dog_snapper.gd`) |
| ✅ | Pargo amarillo · Yellow snapper | *Lutjanus argentiventris* | 35–60 cm | plateado por delante y amarillo por detrás, con una red clara de escamas y un hilo azul bajo el ojo | grupos de 10 a 26 junto a la roca de día, 3–60 m; al oscurecer se dispersan (`yellow_snapper`, `fish_school.gd`) |
| ✅ | Pargo azul y dorado · Blue‑and‑gold snapper | *Lutjanus viridis* | 30 cm | amarillo limón con cinco rayas azul claro ribeteadas de negro | cardúmenes de día junto a la roca, 3–30 m (`snapper`) |
| ✅ | Roncador de Galápagos · Forbes' grunt | *Orthopristis forbesi* (**E**) | 27–36 cm | gris plateado, labios gruesos y claros, ojo grande de borde dorado, orla negra en el opérculo | cardúmenes de 35 a 70 sobre fondos de roca con agua en movimiento, casi siempre a 3–12 m (hasta 30); de noche se deshacen (`grunt`, `fish_school.gd`). El «burrito» es otro: el de la fila siguiente |
| ✅ | Roncador burrito · Burrito grunt | *Anisotremus espinozai* (separado de *A. interruptus* en 2021; Galápagos y la isla del Coco) | 35–45 cm | plateado, de frente alta y labios gruesos, con una marca oscura en cada escama y las aletas amarillas | grupos de 18 a 36 que de día descansan ante las bocas de las cuevas y sobre el arrecife; de noche se dispersan (`burrito`, `fish_school.gd`) |
| ✅ | Pez soldado · Panamic soldierfish | *Myripristis leiognathus* | 20 cm | rojo, ojos enormes, escamas grandes y una barra oscura tras la agalla | nocturno; de día en grupos quietos en las salas de las cuevas (`soldierfish`) |
| ✅ | Pez halcón de manchas · Coral hawkfish | *Cirrhitichthys oxycephalus* | 8–10 cm | blanco rosado con manchas rojas, penachos en las puntas de la dorsal | sin vejiga natatoria: posado en lo alto de corales y rocas, salta de uno a otro y se lanza a por presas diminutas, 1–40 m (`hawkfish`, `reef_fish.gd`) |
| ✅ | Blenio colmilludo · Panamic fanged blenny | *Ophioblennius steindachneri* | 14–18 cm | cara malva y roma, gorro pardo rojizo con motas claras, un ocelo tras el ojo, hebras rojas en la nuca y aletas bajas ribeteadas de azul | uno por roca, 0–18 m, donde rompe el agua: raspa algas a saltitos, embiste a quien pasa cerca y se mete en su grieta ante el buzo y de noche (`blenny`, `reef_fish.gd`) |
| ✅ | Pez sapo / pez murciélago de labios rojos · Red-lipped batfish | *Ogcocephalus darwini* (también en Perú: no es endémico) | 25 cm | cuerpo aplanado, "labios" rojo intenso, "camina" con aletas | fondo arenoso 3–76 m (icónico). En los claros de limo del islote Camaño: posado sobre sus aletas, da unos pasos y sale nadando si el buzo se acerca (`batfish`, `garden_life.gd`) |
| ✅ | Caballito de mar del Pacífico · Pacific seahorse | *Hippocampus ingens* (vulnerable) | 19–30 cm | amarillo, naranja, pardo o granate, con anillos óseos y corona | agarrado con la cola a ramas de mangle hundidas y algas, 1–20 m; se mece con el oleaje (`seahorse`, `garden_life.gd`) |
| ✅ | Pez escorpión · Stone scorpionfish | *Scorpaena mystes* (antes *S. plumieri mystes*) | 30–45 cm | una piedra con boca: jirones de piel, espinas en la cabeza y los colores de las costras de su roca; por dentro, las pectorales son negras con manchas blancas | inmóvil sobre la roca, 0–30 m; aspira al pez que pasa ante su boca. Con el buzo encima abre las aletas y levanta las espinas, y a quien lo toca lo pincha (`scorpionfish`, `reef_fish.gd`). Venenoso |
| ✅ | Pez lagarto · Sauro lizardfish | *Synodus lacertinus* | 15–20 cm | cabeza de lagarto, boca larga llena de agujas, sillas rojo oscuro sobre el lomo y manchas blancas entre ellas | en la arena junto a las rocas, 1–27 m: posado sobre las pélvicas con la cabeza alta, o enterrado de día hasta los ojos; sale disparado a por peces pequeños (`lizardfish`, `reef_fish.gd`) |
| ✅ | Lisa rabo amarillo / de Galápagos · Galápagos mullet | *Mugil galapagensis* (**E**) | 30–40 cm | gris plateado con filas de escamas oscuras y la cola amarilla; la de cola negra es otra, *M. thoburni* | grupos de 26 a 46 en la arena somera de playas y bahías: hunden el hocico y levantan nubecillas; saltan solas, de costado, para respirar, o varias a la vez y de cabeza al huir (`mullet`, `fish_school.gd`) |
| ✅ | Jurel ojón · Bigeye trevally | *Caranx sexfasciatus* | 50–85 cm | plateado, ojo grande, escudos negros en la cola y la punta de la segunda dorsal blanca | de día, remolinos de 180 a 230 en agua abierta junto al arrecife, que se pueden atravesar; al anochecer se deshacen y cazan en grupos de cuatro (`trevally`, `fish_school.gd`) |
| ✅ | Jurel negro · Black jack | *Caranx lugubris* | 60–80 cm | casi negro, frente empinada y aletas largas como hoces | grupos de 3 a 6 donde el fondo baja de 20 m; curioso: da vueltas al buzo que se está quieto (`black_jack`, `fish_school.gd`) |
| ✅ | Barracuda del Pacífico · Pelican barracuda | *Sphyraena idiastes* | 90 cm | larga y plateada, de mandíbula salida, con dientes como agujas y unas veinte barras tenues en el lomo | de día, torres de unas 200 donde cae el fondo, 0–24 m: un rato giran y otro cuelgan todas de cara a la corriente, y se abren al paso del buzo; de noche se reparten y cazan (`barracuda`, `fish_school.gd`) |
| ✅ | Atún aleta amarilla · Yellowfin tuna | *Thunnus albacares* | 1–2 m | azul oscuro por arriba, plateado por abajo, con las hoces y las aletillas amarillas | grupos de 9 a 17 del mismo tamaño que no paran, 0–100 m; de día suben desde abajo contra un cardumen, lo atraviesan y algunos salen del agua; guardan las aletas para correr (`tuna`, `fish_school.gd`) |
| ✅ | Wahoo o peto · Wahoo | *Acanthocybium solandri* | 1–2 m | largo y afilado, azul y plata con unas veinticinco barras | solo o en grupos de dos o tres, a la vista unos de otros, en los primeros 25 m junto a las laderas; pasa de costado a mirar al buzo, a unos 7 m, y sigue; a quien va a por él lo deja atrás (`wahoo`, `wahoo.gd`) |
| ✅ | Pez luna gigante · Giant sunfish (mola) | *Mola alexandrini* (casi todos los de las islas; *M. mola* es rara) | 2–3 m | disco gris moteado, sin cola, con una joroba en la frente y dos remos enormes | cuelga inclinado sobre su estación, entre rocas, mientras barberos, ángeles y viejas le limpian la piel; luego baja al agua fría y sube a calentarse tumbado en la superficie. Se va si el buzo se acerca demasiado (`sunfish`, `sunfish.gd`) |
| ✅ | Pez vela · Sailfish | *Istiophorus platypterus* (vulnerable) | 2–3 m | azul oscuro, plata por abajo, con el pico largo y una vela moteada más alta que el cuerpo | mar abierto, 0–20 m, con la vela plegada; varios rodean una bola de peces, abren la vela, encienden las franjas y entran por turnos, desde atrás, a golpear de lado con el pico (`sailfish`, `sailfish.gd`) |
| | Pez espada · Swordfish | *Xiphias gladius* | 3 m | pardo azulado, sin escamas ni vela, con el pico plano como una espada | mar abierto; de día a cientos de metros, de noche cerca de la superficie |
| ✅ | Anguila jardinera de Galápagos · Galápagos garden eel | *Heteroconger klausewitzi* | 70 cm | fina, parda con puntos claros, medio cuerpo fuera de la arena, de cara a la corriente | "jardines" de decenas en los claros de arena de todo el mapa; se esconden al acercarse el buzo (`garden_eel`). La de Cortés, *H. digueti*, es del golfo de California |

## 2. Tiburones y rayas (condrictios)

| Estado | Especie | Científico | Tamaño | Notas |
|---|---|---|---|---|
| ✅ | Tiburón martillo festoneado · Scalloped hammerhead | *Sphyrna lewini* | 3–4 m | grandes cardúmenes en Darwin y Wolf; 10–60 m |
| ✅ | Tiburón de Galápagos · Galápagos shark | *Carcharhinus galapagensis* | 3 m | gris‑bronce; laderas con corriente. Curioso: da vueltas al buzo; si lo persiguen avisa arqueando el lomo y bajando las aletas, y solo muerde a quien insiste (`galapagos_shark`) |
| ✅ | Tiburón punta blanca de arrecife · Whitetip reef shark | *Triaenodon obesus* | 1.6 m | de día duerme en la arena de las cuevas; si el buzo se acerca sale, da una vuelta fuera y vuelve a su cama (`whitetip`, `cave_shark.gd`). Inofensivo |
| ✅ | Tiburón punta negra · Blacktip shark | *Carcharhinus limbatus* | 1.5 m (hasta 2,8) | puntas de las aletas negras; costa, hasta 30 m. Va en grupos que huyen en cuanto el buzo se acerca, salvo cuando huelen comida: entonces dan vueltas a su lado. Caza sobre todo al amanecer y al atardecer, y a veces sale del agua girando tres o cuatro vueltas sobre sí mismo (`blacktip`, `blacktip.gd`). Las crías pasan el día juntas en bahías de arena poco hondas y de noche se separan (`blacktip_pup`). Vulnerable |
| ✅ | Tiburón ballena · Whale shark | *Rhincodon typus* | 4–13 m | Darwin y Wolf, de julio a diciembre: más del 90 % son hembras adultas, muchas preñadas, que solo pasan por allí; nunca se las ha visto comer. Va despacio en una ronda amplia, esquiva al buzo que encuentra delante y, si la tocan o la agobian, se ladea, acelera y baja. Lleva rémoras (*Remora remora*) y la acompañan tiburones sedosos (`whale_shark`, `whale_shark.gd`). En peligro. **Licencia del juego:** están todo el año y, además de las de Darwin y Wolf, hay una al oeste del punto de partida, para poder verla sin ir tan lejos |
| ✅ | Tiburón sedoso · Silky shark | *Carcharhinus falciformis* | 2.5 m (hasta 3,3) | esbelto, de color bronce; mar abierto, casi siempre por encima de los 50 m. Sigue a los atunes y al tiburón ballena, contra el que se frota. Curioso: da vueltas al buzo, cada vez más cerca, se va y vuelve; al que lo acosa lo avisa igual que el de Galápagos (`silky`, `silky.gd`). Vulnerable |
| ✅ | Tiburón tigre · Tiger shark | *Galeocerdo cuvier* | 3,2–4,7 m (hasta 5,5) | solitario y lento, con franjas que se borran con la edad. De día va por el pie de la ladera; de noche sube a las playas donde anidan las tortugas, y los demás animales le dejan sitio. Ronda al buzo de lejos: mientras lo miran no se acerca y acaba por irse; si no, llega por detrás, lo empuja con el morro y a la segunda muerde (`tiger_shark`, `tiger_shark.gd`). Casi amenazado |
| ✅ | Tiburón cornudo de Galápagos · Galápagos bullhead shark | *Heterodontus quoyi* | 60 cm–1 m | gris con manchas negras, una cresta sobre cada ojo y una espina en cada aleta del lomo; casi todos en el oeste, donde sube el agua fría. De día duerme en una de sus repisas y no se mueve aunque lo miren de cerca; de noche recorre el fondo, se empuja con las aletas del pecho y tritura erizos y cangrejos (`bullhead`, `bullhead.gd`) |
| ✅ | Raya águila moteada · Pacific white‑spotted eagle ray | *Aetobatus laticeps* (separada de *A. narinari*, que es del Atlántico) | 2.5 m de envergadura | dorso negro con puntos blancos; nada en grupos |
| ✅ | Mantarraya gigante · Giant oceanic manta | *Mobula birostris* | 4–7 m | come junto a la superficie con los lóbulos desplegados y de día visita a los peces ángel para que la limpien; pasa sobre el buzo quieto (`manta`). En peligro; prohibida su pesca en Ecuador desde 2010 |
| ✅ | Mobula de Munk y mobula chilena · Munk's & sicklefin devil rays | *Mobula munkiana*, *M. tarapacana* | 1 m; 2–2,7 m (hasta 3,7) | la de Munk va por decenas bajo la superficie, a veces gira en rueda, siempre en el sentido del reloj, y salta para caer de plano con un golpe; de noche come junto al fondo (`devil_ray`, `ray_school.gd`). La chilena, oliva dorada, va en grupos de 3 a 5 en mar abierto: toma el sol bajo la superficie y baja a lo hondo (`sicklefin_ray`, `sicklefin_ray.gd`). Vulnerable y en peligro crítico; su pesca está prohibida en Ecuador desde 2010 |
| ✅ | Raya dorada · Golden cownose ray | *Rhinoptera steindachneri* | 1 m | parda dorada, con el hocico partido en dos; decenas en las bahías de arena. Dan vueltas mientras unas cuantas escarban con el hocico entre una nube; alguna salta (`cownose_ray`, `ray_school.gd`) |
| ✅ | Raya látigo / pastinaca · Diamond stingray | *Hypanus dipterurus* | 1–1,2 m | de día enterrada, a menudo junto a una roca, y solo asoman los ojos; si alguien se le echa encima sale disparada entre una nube, y a quien la toca lo pica. De noche saca almejas y cangrejos sacudiendo el disco, y los peces pequeños acuden (`stingray`, `stingray.gd`) |
| ✅ | Raya marmórea · Marbled ray | *Taeniurops meyeni* | hasta 1,8 m | casi redonda, gris con manchas negras; de día descansa al pie de las rocas, sola o en grupos de dos o tres. Deja que uno se acerque; si la agobian levanta la cola sobre el lomo antes de irse, y a quien la toca lo pica. De noche come en la arena y se acerca a mirar al buzo (`marbled_ray`, `stingray.gd`) |

## 3. Reptiles

| Estado | Especie | Científico | Notas para el juego |
|---|---|---|---|
| ✅ | Iguana marina **E** | *Amblyrhynchus cristatus* (11 subespecies) | 0.5–1.5 m; negra (rojo‑verde en Española en temporada); toma sol en la lava en grupos, **bucea y se alimenta de algas hasta ~20 m**, estornuda sal. En el juego, la subespecie de Santa Cruz (*A. c. hassi*, casi negra) en el islote Camaño: unas pastan en sus laderas y suben a respirar, otras toman el sol arriba (`marine_iguana.gd`) |
| | Iguana terrestre de Galápagos **E** | *Conolophus subcristatus* | 1 m; amarillo‑naranja; come cactus Opuntia |
| | Iguana terrestre de Santa Fe **E** | *Conolophus pallidus* | más pálida, solo en Santa Fe |
| | Iguana rosada **E** | *Conolophus marthae* | rosada con bandas negras, solo volcán Wolf (Isabela); en peligro crítico |
| | Tortugas gigantes **E** | *Chelonoidis* spp. (≈12 especies vivas: *porteri*, *donfaustoi*, *chathamensis*, *hoodensis*, *vandenburghi*, *becki*, etc.) | hasta 1.5 m y 250 kg; caparazón en cúpula (tierras altas húmedas) o en silla de montar (islas secas) |
| ✅ | Tortuga verde del Pacífico (negra) | *Chelonia mydas* | 1–1.2 m; anida en playas; nada en bahías y comederos de algas |
| | Tortuga carey · Hawksbill | *Eretmochelys imbricata* | rara |
| | Tortuga laúd · Leatherback | *Dermochelys coriacea* | mar abierto |
| | Lagartijas de lava **E** | *Microlophus* spp. (7–9 especies, una por isla) | 15–30 cm; machos con "flexiones"; hembras con garganta roja |
| | Geckos de Galápagos **E** | *Phyllodactylus* spp. | nocturnos |
| | Culebras corredoras de Galápagos **E** | *Pseudalsophis* spp. (biserialis, dorsalis, occidentalis…) | cazan crías de iguana marina en Fernandina |

## 4. Aves

**Aves marinas**

| Estado | Especie | Científico | Notas |
|---|---|---|---|
| ✅ | Pingüino de Galápagos **E** | *Spheniscus mendiculus* | 50 cm; el único pingüino que llega al hemisferio norte. Ocho colonias: canal Bolívar, Isabela, Fernandina y unas parejas en Bartolomé y Floreana. Pescan juntos desde debajo del cardumen, saltan a tierra de pie, andan, se acicalan, jadean al mediodía, rebuznan y duermen en la lava (`penguin`, `rookery.gd`) |
| | Cormorán no volador **E** | *Phalacrocorax (Nannopterum) harrisi* | alas atrofiadas; bucea por pulpos y anguilas; Fernandina/Isabela |
| | Piquero de patas azules | *Sula nebouxii excisa* | patas azul turquesa, danza de cortejo; **se zambulle en picado** |
| | Piquero de Nazca | *Sula granti* | blanco con máscara negra, pico naranja |
| | Piquero de patas rojas | *Sula sula websteri* | pequeño, anida en árboles (Genovesa) |
| | Fragata real / magnífica | *Fregata minor*, *F. magnificens* | macho con bolsa gular roja inflable; roba comida en vuelo |
| | Albatros de Galápagos (de las olas) **E** (cría) | *Phoebastria irrorata* | 2.4 m envergadura; anida solo en Española |
| | Gaviota de lava **E** | *Leucophaeus fuliginosus* | gris oscuro, la gaviota más rara del mundo |
| | Gaviota de cola bifurcada **E** (cría) | *Creagrus furcatus* | única gaviota nocturna, anillo ocular rojo |
| | Pelícano pardo de Galápagos | *Pelecanus occidentalis urinator* | se zambulle en picado |
| | Rabijunco / ave del trópico de pico rojo | *Phaethon aethereus* | cola en dos plumas largas |
| | Petrel de Galápagos **E** | *Pterodroma phaeopygia* | anida en tierras altas, en peligro crítico |
| | Paíño de Galápagos / de Madeira | *Oceanites gracilis galapagoensis*, *Hydrobates* spp. | "corren" sobre el agua |
| | Pardela de Galápagos **E** | *Puffinus subalaris* | bandadas sobre el agua |
| | Nodi pardo | *Anous stolidus galapagensis* | se posa en pelícanos |

**Aves terrestres y costeras**

| Estado | Especie | Científico | Notas |
|---|---|---|---|
| | Pinzones de Darwin **E** (17–18 especies) | *Geospiza*, *Camarhynchus*, *Certhidea*, *Platyspiza*, *Pinaroloxias* (Cocos) | terrestre grande/mediano/pequeño, de cactus, vampiro (Wolf), carpintero (usa espinas como herramienta), cantor (warbler) |
| | Sinsontes de Galápagos **E** (4 especies) | *Mimus parvulus*, *M. trifasciatus* (Floreana), *M. macdonaldi* (Española), *M. melanotis* (San Cristóbal) | curiosos, se acercan a la gente |
| | Gavilán de Galápagos **E** | *Buteo galapagoensis* | depredador superior terrestre |
| | Paloma de Galápagos **E** | *Zenaida galapagoensis* | anillo ocular azul |
| | Búho de orejas cortas | *Asio flammeus galapagoensis* | caza de día en Genovesa |
| | Lechuza de campanario | *Tyto alba punctatissima* | nocturna |
| | Mosquero de Galápagos / pájaro brujo | *Myiarchus magnirostris* **E**, *Pyrocephalus nanus* **E** | brujo: macho rojo brillante |
| | Reinita amarilla | *Setophaga petechia aureola* | amarilla, costas y manglares |
| | Garza de lava **E** | *Butorides sundevalli* | gris, caza cangrejos en la lava |
| | Garza azul / garceta grande / garza nocturna | *Ardea herodias*, *Ardea alba*, *Nyctanassa violacea* | lagunas y costa |
| | Flamenco americano | *Phoenicopterus ruber* | lagunas salobres (Floreana, Isabela) |
| | Ostrero americano | *Haematopus palliatus galapagensis* | playas rocosas |
| | Pato gargantilla / de Bahamas | *Anas bahamensis galapagensis* | lagunas |
| | Polluela / gallinuela de Galápagos **E** | *Laterallus spilonota* | tierras altas |
| | Zarapito, vuelvepiedras, playeros (migratorios) | *Numenius phaeopus*, *Arenaria interpres*, *Calidris alba* | orillas |

## 5. Mamíferos

| Estado | Especie | Científico | Notas |
|---|---|---|---|
| ✅ | Lobo marino de Galápagos **E** | *Zalophus wollebaeki* | 1.5–2.5 m; colonias en playas; **juguetón con buzos bajo el agua**; los machos defienden territorio. En el islote Camaño viene a ver al buzo, da vueltas a su alrededor y sube a respirar (`sea_lion`) |
| | Lobo peletero de Galápagos **E** | *Arctocephalus galapagoensis* | más pequeño, ojos grandes; grietas sombreadas de lava |
| | Delfín nariz de botella | *Tursiops truncatus* | común cerca de la costa |
| | Delfín tornillo / girador | *Stenella longirostris* | grandes grupos, saltos girando |
| | Delfín común / manchado | *Delphinus delphis*, *Stenella attenuata* | mar abierto |
| | Orca | *Orcinus orca* | cazan lobos marinos y mantas |
| | Ballena jorobada | *Megaptera novaeangliae* | julio–octubre |
| | Ballena de Bryde | *Balaenoptera edeni* | residente, frecuente |
| | Cachalote | *Physeter macrocephalus* | aguas profundas al oeste |
| | Ballena azul | *Balaenoptera musculus* | oeste de Isabela (afloramiento frío) |
| | Zifio de Cuvier / ballenas picudas | *Ziphius cavirostris*, *Mesoplodon* spp. | buceadores profundos |
| | Ratas de arroz de Galápagos **E** | *Aegialomys galapagoensis*, *Nesoryzomys* spp. | terrestres, nocturnas |
| | Murciélagos | *Lasiurus brachyotis* **E**, *Aeorestes villosissimus* | nocturnos |

## 6. Invertebrados marinos

| Estado | Especie | Científico | Notas |
|---|---|---|---|
| ✅ | Zayapa / cangrejo rojo de las rocas | *Grapsus grapsus* | rojo‑naranja sobre la lava negra de la orilla; las crías, casi negras. Raspa algas con las pinzas y huye de lado, saltando de piedra en piedra, en todas las costas de lava (`zayapa`) |
| | Cangrejo fantasma | *Ocypode* spp. | playas de arena |
| ✅ | Langosta espinosa verde / roja | *Panulirus gracilis*, *P. penicillatus* | de día, varias bajo una cornisa con las antenas fuera; de noche andan por el fondo y, sorprendidas, huyen de espaldas a coletazos (`spiny_lobster_green`, `spiny_lobster_red`). En veda: no se comen |
| ✅ | Langostino de Galápagos (langosta sin pinzas) · Slipper lobster | *Scyllarides astori* | plana, acorazada, rojiza, con las antenas en forma de pala; de día bajo cornisas, en grietas y en las paredes de las cuevas, a menudo cabeza abajo; de noche sale a la roca. Se come (`slipper_lobster`, `sea_food.gd`) |
| ✅ | Percebe gigante / bellota de mar | *Megabalanus peninsularis* | racimos de conos volcánicos de seis placas con estrías rosa‑morado sobre blanco, en roca somera (hasta unos 14 m): casi todos cerrados con su tapa clara, algunos abanicando los cirros oscuros y alguna concha vacía, donde viven los trambollos (`barnacle`) |
| ✅ | Pulpo de Galápagos | *Octopus oculifer* (casi **E**: también en Socorro y Clarión) | vive en un hueco con conchas vacías en la puerta; cambia de color y de relieve, se pone blanco, suelta tinta y huye a chorro; caza sobre todo al atardecer y al amanecer (`octopus`) |
| | Calamar de Humboldt | *Dosidicus gigas* | aguas profundas, de noche |
| ✅ | Pepino de mar de Galápagos | *Isostichopus fuscus* | pardo con verrugas naranjas, en roca y arena (`sea_cucumber`) |
| ✅ | Erizo lápiz | *Eucidaris galapagensis* (**E**) | el gran ramoneador de los arrecifes rocosos: caparazón pardo rojizo con bandas claras y púas gruesas y romas sobre un collar liso, cubiertas de película de algas y costra coralina rosa; en cimas y paredes de roca y en la arena al pie (`pencil_urchin`) |
| ✅ | Erizo verde · Green sea urchin | *Lytechinus semituberculatus* | uno de los más abundantes: púas verde lima cortas y cinco bandas violetas, en grupos sobre la roca y la lava, 2–24 m. Se come (`green_urchin`, `sea_food.gd`) |
| ✅ | Erizo de espinas largas | *Diadema mexicanum* | negro, de púas finas y larguísimas, en grupos al pie de las rocas (`urchin_cluster`) |
| ✅ | Estrella de mar chocolate / panámica | *Nidorellia armata*, *Pentaceraster cumingi* | las dos más comunes del fondo rocoso: crema con botones pardos, y gris verdosa con botones rojos (`sea_star_0`, `sea_star_1`) |
| | Estrella corona de espinas | *Acanthaster planci* | sobre coral |
| | Babosas de mar / nudibranquios | *Tambja*, *Flabellina*, *Hypselodoris* spp. | colores vivos |
| ✅ | Gorgonias / abanicos y arbustos de mar | *Pacifigorgia*, *Muricea*, *Leptogorgia*, *Paragorgia* spp. | abanicos de encaje *Pacifigorgia* rojos, morados o amarillos, dos por colonia, en cimas, paredes (paralelos a la cara) y fondos profundos (`sea_fan`) |
| ✅ | Corales negros | *Antipathes galapagensis* | arbustos tupidos desde unos 16-20 m: tronco negro-pardo y ramitas pinnadas cubiertas de pólipos crema u oliva (vivo es claro; solo el esqueleto es negro), al pie de las rocas y en el fondo profundo (`black_coral`) |
| ✅ | Corales pétreos: *Porites*, *Pocillopora*, *Pavona* | *Porites lobata*, *Pocillopora elegans*, *P. damicornis*, *Pavona clavus*, *P. varians* | bloques lobulados de *Porites* (tostados, crema o malva, con mordiscos de pez loro y gusanos árbol de Navidad; `porites`), cabezas de ramas gruesas con verrugas y puntas aplanadas de *P. elegans* (`pocillopora`) y arbustos finos crema o rosa de *P. damicornis* (`damicornis`) en cimas y al pie de las rocas, repisas laminares de *Pavona* que salen en pisos de las paredes (`pavona_plate`) y montículos de *Pavona clavus* (`reef_mound`) |
| ✅ | Coral sol / coral copa naranja | *Tubastraea coccinea*, *T. tagusensis* (descrito de Caleta Tagus) | cojines de corallitos tubulares naranjas con coronas de tentáculos amarillos, en paredes sombreadas, bajo cornisas y en techos de cuevas (`tubastraea`) |
| ✅ | Anémonas (ficción: brillo suave en el disco y las puntas, cian en lo profundo) | *Antiparactis*, *Bunodactis* spp. | |
| ✅ | Esponjas tubulares / barril | varias | racimos porosos grumosos en grietas de roca (`sponge`) |
| ✅ | Esponjas incrustantes | varias | láminas lobuladas naranjas, rojas o amarillas que se adelgazan sobre la roca, con ósculos en forma de volcancito, en paredes sombreadas y techos de cornisas (`encrusting_sponge`) |
| ✅ | Ostra espinosa | *Spondylus limbatus* | cementada a paredes y bajo cornisas: valva inferior fija a la roca, la superior con costillas y espinas planas, labios del manto naranjas con filas de ojillos; roja o morada y cubierta de costras (`spondylus`) |
| ✅ | Ostra perlera del Pacífico (recurso comestible) | *Pinctada mazatlanica* | concha plana y redonda con alas junto a la bisagra, oscura y escamosa por fuera, de nácar por dentro. Vive sujeta por la bisagra al costado de las rocas, cubierta de costra y algas, con la abertura oscura bordeada de escamas (`pearl_oyster`, `sea_food.gd`) |

## 7. Algas y fondo

| Estado | Elemento | Notas |
|---|---|---|
| ✅ | Palmas marinas y algas pardas | En Galápagos no hay bosques de kelp gigante como en California, sino algas pardas de las aguas frías del oeste: palmas marinas *Eisenia galapagensis* **E** (estipe corto que se abre en dos brazos con láminas corrugadas colgantes, en rodales sobre roca y arena entre 6 y 36 m; `eisenia`) y matas doradas de *Sargassum* spp. (ejes finos con hojitas dentadas y vejigas de flotación, en cimas y praderas iluminadas; `sargassum`), y los abanicos en rizo de *Padina* con sus bandas claras de cal (`padina`). No hay praderas de hierba marina. Altura limitada bajo la superficie del mar. |
| ✅ | Algas verdes, césped de roca, musgo marino y coralinas | *Caulerpa* (estolones rastreros con frondes de pluma o de racimos de uva, `caulerpa`), los dedos verdes ramificados de *Codium* (como *C. isabelae*, descrito de Isabela; `codium`) y césped mixto de roca (mechones de algas rojas, oliva y verdes con abanicos de *Dictyota*, `rock_algae_turf`) montados sobre las rocas volcánicas y moviéndose con la corriente (`algae_cutout.gdshader`); lechuga de mar *Ulva* como recurso comestible (`ulva`); biopelícula de musgo marino (`moss_*.png`) y costras rosadas de algas coralinas (*Lithothamnion*, *Lithophyllum*): pintadas en el basalto y, en relieve, costras calcáreas rosas o lilas con nódulos y el borde de crecimiento pálido (`coralline_crust`), sobre todo en cimas y paredes donde ramonean los erizos lápiz. |
| ✅ | Manglares | Rojo, negro, blanco y botoncillo (*Rhizophora*, *Avicennia*, *Laguncularia*, *Conocarpus*): bahías someras con crías de tiburón y rayas. En el juego, solo los troncos y ramas de mangle hundidos entre las algas del islote Camaño, donde se agarran los caballitos (`camano.gd`) |
| ✅ | Arena | Playas de arena blanca coralina (fragmentos de coral y conchas), arena verde de olivino (Punta Cormorant), arena negra basáltica y roja (Rábida) |
| ✅ | Roca | Basalto (lava pahoehoe en cuerdas y aa rugosa), tobas volcánicas, columnas de basalto, vesículas (burbujas) en la roca |

---

### Próximos pasos sugeridos (por impacto en el juego)

1. **Iguana marina** también en las costas de Fernandina e Isabela, no solo en Camaño: `MarineIguana.colony` necesita allí sus propias laderas (`Camano.PASTURES`).
2. **Lobo marino** y **pez murciélago** fuera de Camaño: en las bahías de arena y junto a los jardines de anguilas.
3. **Piquero de patas azules** y **pelícano** zambulléndose desde la superficie; **cormorán no volador** en las mismas costas que los pingüinos.
4. La tabla 2, tiburones y rayas, está completa; de los peces de la tabla 1 solo queda el pez espada, que de día vive a cientos de metros.

### Fuentes de las costumbres (especies añadidas el 2026-12-23 y el 24)

- **Sargento mayor:** [FishBase](https://fishbase.se/summary/8245), [Ocean Oasis](https://www.sdnhm.org/oceanoasis/fieldguide/abud-tro.html). **Damisela:** [Wikipedia](https://en.wikipedia.org/wiki/Giant_damselfish), [Reef Life Survey](https://reeflifesurvey.com/species/microspathodon-dorsalis).
- **Vieja mexicana:** [Wikipedia](https://en.wikipedia.org/wiki/Mexican_hogfish), [FishBase](https://www.fishbase.se/summary/SpeciesSummary.php?id=8270), [bioGraphic](https://biographic.com/red-fish-blue-fish/). **Pez globo:** [Wikipedia](https://en.wikipedia.org/wiki/Arothron_meleagris), [Oceana](https://oceana.org/marine-life/guineafowl-puffer/).
- **Pez trompeta:** [Australian Museum](https://australianmuseum.net.au/image/Trumpetfish-Aulostomus-chinensis/); la caza a la sombra de otro pez, [Universidad de Cambridge](https://www.cam.ac.uk/research/news/stealth-swimmers-the-fish-that-hide-behind-others-to-hunt) (especie del Caribe).
- **Pez mariposa barbero:** [estudio de los limpiadores de Malpelo, 2016](https://link.springer.com/article/10.1007/s12526-016-0493-2), [Reef Life Survey](https://reeflifesurvey.com/species/johnrandallia-nigrirostris), [Ocean Oasis](https://www.sdnhm.org/oceanoasis/fieldguide/john-nig.html). **Doncella arcoíris:** [FishBase](https://www.fishbase.org/summary/13860), [Ocean Oasis](https://www.sdnhm.org/oceanoasis/fieldguide/thal-luc.html), [Wikipedia](https://en.wikipedia.org/wiki/Cortez_rainbow_wrasse).
- **Pez halcón:** [FishBase](https://www.fishbase.se/summary/5830), [Fishes of Australia](https://fishesofaustralia.net.au/home/species/437), [Wikipedia](https://en.wikipedia.org/wiki/Coral_hawkfish). **Pez cofre:** [FishBase](https://fishbase.se/summary/6556), [su harén, 2022](https://doi.org/10.1007/s10641-022-01330-9), [su dieta, 2021](https://link.springer.com/article/10.1007/s10228-021-00800-x), [área de distribución, *Zootaxa*](https://zenodo.org/record/5609950).
- **Pez erizo:** [Animal Diversity Web](https://animaldiversity.org/accounts/Diodon_hystrix), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/porcupinefish/), [FishBase](https://www.fishbase.se/summary/1022), [Mote](https://mote.org/animal-encyclopedia/spot-fin-porcupinefish/).
- **Pargo amarillo:** [FishBase](https://www.fishbase.se/summary/1408), [*Marine Ecology Progress Series*, 2024](https://int-res.com/articles/meps2024/747/m747p099.pdf) (adultos en la roca y jóvenes en el manglar de las islas); los peces de roca que de noche se dispersan, [NOAA, 1973](https://swfsc-publications.fisheries.noaa.gov/publications/CR/1973/7313.PDF). Que esta especie coma de noche no está documentado. **Roncador de Galápagos:** [FishBase](https://fishbase.se/summary/25501), [Wikipedia](https://en.wikipedia.org/wiki/Orthopristis_forbesi); el burrito es [*Anisotremus*](https://en.wikipedia.org/wiki/Burrito_grunt).
- **Blenio colmilludo:** [Wikipedia](https://en.wikipedia.org/wiki/Ophioblennius_steindachneri), [Reef Life Survey](https://reeflifesurvey.com/species/ophioblennius-steindachneri/); el pastoreo, la defensa y la grieta, de su pariente del Atlántico, [*Scientia Marina*](https://scientiamarina.revistas.csic.es/index.php/scientiamarina/article/view/1523/1728), [Wikipedia](https://en.wikipedia.org/wiki/Ophioblennius_atlanticus).
- **Pez escorpión:** [FishBase](https://www.fishbase.se/summary/8333), [Wikipedia](https://en.wikipedia.org/wiki/Pacific_spotted_scorpionfish); el aviso con las aletas abiertas, de su pariente *S. plumieri*, [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/spotted-scorpionfish/). **Pez lagarto:** [FishBase](https://fishbase.se/summary/8219), [Wikipedia](https://en.wikipedia.org/wiki/Sauro_lizardfish).
- **Salema blanca:** [FishBase](https://fishbase.se/summary/25503). Que se disperse de noche no está documentado: se ha tomado de los demás roncadores, que comen de noche. **Pargo negro:** [FishBase](https://www.fishbase.se/summary/169), [Wikipedia](https://en.wikipedia.org/wiki/Lutjanus_novemfasciatus), [Mexican Fish](https://mexican-fish.com/pacific-dog-snapper/).
- **Roncador burrito:** [FishBase](https://fishbase.se/summary/70333), [su descripción, *Zootaxa*, 2021](https://treatment.plazi.org/id/BC45DC5BFF90FFA5FF658DB44B08BECA), [Primicias](https://primicias.ec/noticias/tecnologia/nuevo-pez-bautizado-eduardo-espinoza).
- **Lisa:** [FishBase](https://www.fishbase.se/summary/Mugil-galapagensis), [tesis de la U. de Guayaquil, 2020](https://rraae.cedia.edu.ec/Record/UG_8f960f7bb4346ff795d95e56c96ff69d) (cuál es la de rabo amarillo), [su pesca, *LAJAR*, 2023](https://lajar.cl/index.php/rlajar/article/download/vol51-issue5-fulltext-3055/1781); los dos saltos, de su pariente *M. cephalus*, [Australian Museum](https://australian.museum/learn/animals/fishes/why-do-mullet-leap/).
- **Jurel ojón:** [FishBase](https://fishbase.se/summary/1917), [Wikipedia](https://en.wikipedia.org/wiki/Bigeye_trevally); el remolino, fotografiado en la isla Darwin, [Oceanlight](https://www.oceanlight.com/spotlight.php?img=16348). **Jurel negro:** [FishBase](https://fishbase.org/summary/1936), [Fishes of Australia](https://fishesofaustralia.net.au/home/species/1651), [Reef Smart](https://reefsmartguides.com/black-jack/).
- **Barracuda:** [Wikipedia](https://en.wikipedia.org/wiki/Pelican_barracuda); las torres, fotografiadas en [Roca Redonda](https://www.oceanlight.com/spotlight.php?img=02732) y en [Cousins](https://www.oceanlight.com/spotlight.php?img=01845). Lo que hace de noche no está documentado: se ha tomado de sus parientes, que se dispersan para comer ([*S. forsteri*](https://www.marinelifephotography.com/fishes/barracudas/sphyraena-forsteri.htm), [*S. putnamae*](https://fishbase.mnhn.fr/summary/5734)). Tampoco se ha encontrado cómo reacciona ante un buzo.
- **Atún aleta amarilla:** [Wikipedia](https://en.wikipedia.org/wiki/Yellowfin_tuna), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/yellowfin-tuna/); los lobos marinos que lo acorralan en Isabela y Fernandina, [Scientific American](https://www.scientificamerican.com/article/view-to-a-kill-gal-aacute-pagos-sea-lions-team-up-to-capture-huge-tuna/). **Wahoo:** [Wikipedia](https://en.wikipedia.org/wiki/Wahoo), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/wahoo/); a qué profundidad nada, [marcas de Baja California, IPN](https://ipn.elsevierpure.com/en/publications/depth-distribution-and-temperature-preferences-of-wahoo-acanthocy).
- **Pez luna:** [Wikipedia](https://en.wikipedia.org/wiki/Mola_alexandrini), [los de Punta Vicente Roca, Thys y otros, 2017](https://research.usfq.edu.ec/en/publications/satellite-tracking-and-site-fidelity-of-short-ocean-sunfish-mola-/), [Galápagos Conservation Trust](https://galapagosconservation.org.uk/how-are-citizen-scientists-protecting-the-elusive-sunfish/); cómo se deja limpiar, [Blue Corner](https://bluecornerconservation.org/mola-mola-ocean-sunfish); cuándo se espanta, [normas de Bali](https://www.baliocean.com/?p=22287). **Pez vela:** [Wikipedia](https://en.wikipedia.org/wiki/Sailfish); que es vulnerable, [FishBase](https://fishbase.se/summary/77).
- **Mobula de Munk:** [Wikipedia](https://en.wikipedia.org/wiki/Mobula_munkiana), [Manta Trust](https://www.mantatrust.org/mobula-munkiana), [Sharks and Rays](https://www.sharksandrays.com/munks-devil-ray/), [los saltos, Science Friday](https://www.sciencefriday.com/articles/picture-of-the-week-munks-devil-ray/); la rueda del cortejo, [National Geographic](https://www.nationalgeographic.com/animals/article/devil-ray-courtship-vortex-behavior-mobulas). **Mobula chilena:** [Wikipedia](https://en.wikipedia.org/wiki/Sicklefin_devil_ray), [Manta Trust](https://www.mantatrust.org/mobula-tarapacana). La veda de las dos, el Acuerdo 093 (abajo, en la manta) y el [informe de Ecuador a CITES](https://cites.org/sites/default/files/common/com/ac/25/S25-17A2-EC.pdf).
- **Raya dorada:** [Wikipedia](https://en.wikipedia.org/wiki/Golden_cownose_ray), [Save Our Seas](https://saveourseas.com/worldofsharks/species/pacific-cownose-ray), [Galápagos Conservation Trust](https://galapagosconservation.org.uk/our-work/projects/endangered-rays-galapagos/). **Raya látigo:** [Wikipedia](https://en.wikipedia.org/wiki/Diamond_stingray), [Zenodo](https://zenodo.org/record/5818777), [Animal Corner](https://animalcorner.org/animals/galapagos-rays/).
- **Raya marmórea:** [Wikipedia](https://en.wikipedia.org/wiki/Round_ribbontail_ray), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/blotched-fantail-ray/), [Australian Museum](https://australian.museum/learn/animals/fishes/blotched-fantail-ray-taeniura-meyeni-muller-henle-1841/). **Tiburón cornudo:** [Wikipedia](https://en.wikipedia.org/wiki/Galapagos_bullhead_shark), [Sharks and Rays](https://www.sharksandrays.com/galapagos-bullhead-shark/), [FishBase](https://www.fishbase.se/summary/744); que vuelve a las mismas repisas y cómo se empuja con las aletas, de su pariente de California, [*H. francisci*](https://en.wikipedia.org/wiki/Horn_shark).
- **Tiburón punta negra:** [Wikipedia](https://en.wikipedia.org/wiki/Blacktip_shark), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/blacktip-shark/); las crías en las bahías de las islas, [*Revista de Biología Tropical*](https://revistas.ucr.ac.cr/index.php/rbt/article/view/33400), [tesis de la USFQ](https://repositorio.usfq.edu.ec/bitstream/23000/7545/1/139489.pdf), [Mongabay](https://es.mongabay.com/2018/04/tiburones-martillo-manglares-galapagos/). **Tiburón sedoso:** [Wikipedia](https://en.wikipedia.org/wiki/Silky_shark), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/silky-shark/); los viajes de los de Galápagos, [Fundación Charles Darwin](https://www.darwinfoundation.org/en/news/newsroom/silky-sharks-record-breaking-migration-of-more-than-27000-km-on-the-tropical-eastern-pacific-sheds-light-on-urgent-conservation-need/).
- **Tiburón tigre:** [Wikipedia](https://en.wikipedia.org/wiki/Tiger_shark), [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/tiger-shark/); los de las islas y las playas de las tortugas, [Acuña-Marrero y otros, 2017](https://research.usfq.edu.ec/en/publications/residency-and-movement-patterns-of-an-apex-predatory-shark-galeoc/); por qué no hay que darle la espalda, [National Geographic](https://www.nationalgeographic.com/animals/article/swim-with-sharks-diving-safety).
- **Tiburón ballena:** [Wikipedia](https://en.wikipedia.org/wiki/Whale_shark), [los de la isla Darwin, Galápagos Conservation Trust](https://galapagosconservation.org.uk/galapagos-whale-sharks-a-project-update/), [quién los acompaña, Discover Wildlife](https://www.discoverwildlife.com/animal-facts/marine-animals/whale-shark-entourage-galapagos), [por qué se frotan contra ellos otros peces, Scientific American](https://www.scientificamerican.com/article/fish-rub-up-against-sharks-for-exfoliation-or-maybe-just-good-feels/); cómo reaccionan a los nadadores, [Cambridge](https://www.cambridge.org/core/product/1B5F671AD63D13BC4F073C7B8A6A893B) y [tesis de la U. de Hertfordshire](https://uhra.herts.ac.uk/id/eprint/15694/) (de otros mares).
- Que los seis del 23, los cinco del mar abierto, las seis de después (cinco rayas y el tiburón cornudo), estos cuatro tiburones y la rémora viven en las islas: [lista de peces de Galápagos, versión de 2026](https://oceansciencefoundation.org/josf/josf46c.pdf).
- **Morenas:** FishBase, [*G. castaneus*](https://fishbase.se/summary/13782), [*G. dovii*](https://www.fishbase.se/summary/13783), [*M. lentiginosa*](https://www.fishbase.se/summary/8207) y [*G. zebra*](https://www.fishbase.se/summary/7880); [Zebra moray](https://en.wikipedia.org/wiki/Zebra_moray), [Moray eel](https://en.wikipedia.org/wiki/Moray_eel).
- **Langostas espinosas:** [*P. penicillatus*](https://en.wikipedia.org/wiki/Panulirus_penicillatus), [*P. gracilis*](https://marine-lobsters.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/taxon.php?id=27987); veda y tallas, [Mongabay](https://es.mongabay.com/2019/11/conservacion-de-langosta-galapagos-pesca-sostenible-en-ecuador/). **Zayapa:** [Wikipedia](https://en.wikipedia.org/wiki/Grapsus_grapsus).
- **Pulpo:** [SeaLifeBase](https://sealifebase.ca/summary/57132), [Wikipedia](https://en.wikipedia.org/wiki/Octopus_oculifer); la caza, de sus parientes, [Leite y otros, 2009](https://link.springer.com/article/10.1007/s00227-009-1264-4).
- **Tiburón de Galápagos:** [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/galapagos-shark/), [Save Our Seas](https://saveourseas.com/worldofsharks/species/galapagos-shark). Su pesca está prohibida en la reserva ([InSight Crime](https://insightcrime.org/es/investigaciones/lagunas-legales-facilitan-comercio-aletas-tiburon-ecuador/)).
- **Manta:** [Manta Trust](https://mantatrust.org/mobulid-behavioural-ecology), [NOAA](https://www.fisheries.noaa.gov/species/giant-manta-ray), [FishBase](https://www.fishbase.se/summary/Mobula-birostris); prohibición de pesca, [Acuerdo 093 de 2010](https://leap.unep.org/en/countries/ec/national-legislation/acuerdo-no-93-prohibe-la-pesca-de-diversas-especies-de-mantarraya).
- **Pingüino:** [Animal Diversity Web](https://animaldiversity.org/accounts/Spheniscus_mendiculus/), [Mills, *Marine Ornithology* 28](https://sora.unm.edu/sites/default/files/MO_28_1_75-79.pdf), [*Endangered Species Research*, 2008](https://int-res.com/abstracts/esr/v4/n1-2/p105-112).
