# Traspaso para Claude (Opus 5.6): empieza aquí

Resumen para continuar **sin releer la sesión anterior ni toda la
documentación**. Estado a 2026-12-24. Si algo no cuadra con el código o con
`git log`, mandan ellos. Actualízalo al cerrar cada paso y no lo dejes crecer.

## Estado
- Hechos y en `git log`: el fondo marino (flora, formaciones, zonas densas y
  claros), los gestos de máscara, comer y limpiar el visor, el ahogo como escena
  y el cuerpo siempre a la vista al nadar.
- **Cuevas submarinas** (2026-12-22): el usuario rechazó las primeras (4f4ba2a,
  «rocas que tienen agujeros»). Ahora son 25 redes de galerías bajo el fondo,
  llenas de agua y sin aire, en las que uno se ahoga si no sale. Ver
  `DEVELOPMENT.md`, «Cuevas submarinas». Comprobadas: 0 fallos en las 25.
- **Islote Camaño y animales realistas** (2026-12-22, 2ce28c3…7ef09bf): el
  usuario pasó una foto del jardín de algas con un caballito y dijo que los
  animales parecían «una caricatura» y que el traje del inventario no se parecía
  al original. Hecho: el jardín, 17 especies reales y el Vent Wraith esculpidos y
  pintados en Blender (`make_fauna.py`), lobos marinos que juegan, iguanas que
  pastan, y el traje del inventario es el del buzo. `DEVELOPMENT.md`, «Islote
  Camaño» y 4.1. **Un animal nuevo se hace mirando fotos de la especie.**
- **Animales con vida propia, nada que se atraviese y comida** (2026-12-23,
  642f6f5…89b5b6f): el usuario lo probó («está increíble todo») y señaló que las
  iguanas traspasaban cosas, que en Camaño había una pieza que se podía cruzar,
  que los animales deben portarse como los reales y que faltaba comida en muchas
  zonas. Hecho y comprobado: cada especie tiene el día de la real, corales y
  animales son sólidos, y hay comida a 12–17 m desde casi cualquier punto del
  fondo (antes, a 130–210 m lejos de la salida). La salema es ya la de rayas
  negras. `DEVELOPMENT.md`, «Mundo»: animales, `sea_food.gd` y capas.
- **Dieciséis especies más** (2026-12-23, 91b4168…): el usuario dijo «Sí, empieza»
  a las doce clases que más ve un buzo y están todas: sargento mayor, damisela,
  vieja, pez globo, pez trompeta, cuatro morenas, dos langostas espinosas, pulpo,
  zayapa, tiburón de Galápagos, manta y pingüino. Cada una con la vida de la real,
  comprobada, y su ficha en la enciclopedia. De paso, fuera del agua hay un sol de
  verdad (antes salía quemado) y se corrigieron los destellos y la espuma del mar.
- **Cinco peces más** (2026-12-23; el usuario: «Sí, sigue»): pez erizo, pez cofre
  (hembra y macho), doncella arcoíris (rayada y macho azul), pez halcón y pez
  mariposa barbero. Los martillos van ya a que los barberos los limpien.
- **Plantas, corales y conchas rehechos** (2026-12-23): el usuario señaló una
  gorgonia roja y una *Padina* («algunas de esas plantas se ven mal, el modelo no me
  gusta»). Rehechas mirando fotos esas dos y otras trece: `make_plants.py`. Se miran
  con `tools/flora_viewer.gd`. El gasto: +1 ms de GPU en la salida.
- **Otros cinco peces** (2026-12-23, 09f8fc8; el usuario: «si sigue»): pargo amarillo
  y roncador de Galápagos en cardúmenes; blenio, pez escorpión (pincha a quien lo
  toca) y pez lagarto, que viven posados: `SITS` en `reef_fish.gd`.
- **Seis peces más** (2026-12-23; el usuario: «Sí, sigue»): salema blanca, roncador
  burrito, lisa (pasta en la arena y salta), jurel ojón (remolinos de ~200 que se
  atraviesan), jurel negro (ronda al buzo quieto) y pargo negro (`dog_snapper.gd`:
  se esconde de día, caza de noche). Los sitúa `WorldDecor._slopes_and_beaches`.
- **Cinco peces del mar abierto** (2026-12-24; el usuario: «Sí, sigue»): barracuda
  (torres de ~200 que se abren a tu paso), atún (sube contra los cardúmenes y salta),
  wahoo (`wahoo.gd`), pez luna (`sunfish.gd`: lo limpian barberos y viejas; se va si te
  arrimas) y pez vela (`sailfish.gd`: caza por turnos). Los sitúa
  `WorldDecor._open_sea`. Desde la salida: la torre a 90 m (−74, −13, −52), los peces
  luna a ~180 m (−176, −15, −6) y la bola de salemas a ~215 m (−214, −7, −29).
- **Cinco rayas y el tiburón cornudo** (2026-12-24; el usuario: «Sí, sigue»): mobula de
  Munk y raya dorada en cardúmenes (`ray_school.gd`: van en fila tras la primera, giran en
  rueda, escarban y saltan), mobula chilena (`sicklefin_ray.gd`), raya látigo y raya
  marmórea (`stingray.gd`: enterradas o posadas; pican) y el tiburón cornudo
  (`bullhead.gd`: sus repisas). Los sitúa `WorldDecor._bays_and_banks`. Desde la salida:
  la marmórea a 14 m (−5, −13), el cornudo a 33 m (14, −30), la látigo a 39 m (1, 39), los
  bancos de doradas (40, 57) y de mobulas (−57, −42) a 70 m y las chilenas a 246 m (−246, 3).
  De paso se quitaron los tirones de los animales entre rocas (hasta 137 ms de una vez).
- **Los cuatro tiburones que faltaban** (2026-12-24): punta negra y sus crías
  (`blacktip.gd`), sedoso (`silky.gd`), tigre (`tiger_shark.gd`) y ballena
  (`whale_shark.gd`, con rémoras). Comparten código con el de Galápagos (`requiem.gd`) y con
  los que saltan (`leaper.gd`). Los sitúa `WorldDecor._sharks`. Desde la salida: los punta
  negra a 46 m (−45, −10), sus crías a 73 m (36, 64), el tigre a 142 m (−128, −60), los
  sedosos a 186 m (−183, −33) y una ballena de ronda entre (−212, −5) y (−420, 34); las otras
  cuatro, en Darwin y Wolf. Con ellos la tabla de tiburones y rayas está completa.
- **Especies marinas: 83 en el juego, 37 pendientes** en `galapagos_species.md`
  (al final, por dónde seguir). Añadir más está hablado, no pedido.
- Subido a GitHub hasta 98ad629 (2026-12-24, a petición del usuario: quiere ver los
  commits de cada día en su perfil). No es permiso para los siguientes: al cerrar una
  tanda, pregúntale si se sube.
- Otras ideas habladas: `DEVELOPMENT.md`, sección 7.
- Objetivo del usuario: fondo vivo y denso, con algas y vida sobre las rocas,
  cuevas y arcos. Le gusta la sensación de Subnautica, pero todo debe ser
  original y propio de Galápagos, no una copia.

## Leer barato
`DEVELOPMENT.md` ocupa ~67 KB: saca los títulos con `grep -n "^##"` y lee solo
la sección que toque. Sección 3, mapa del código; 4, crear recursos; 5, pruebas
y banderas. Nunca leas enteros estos archivos; busca la función y lee su rango:

| Archivo | KB | Para qué |
|---|---|---|
| `tools/blender/make_plants.py` | 85 | plantas, corales, esponjas, estrellas y conchas que se miran de cerca (`build_<id>`) |
| `tools/blender/make_reef.py` | 100 | el resto del fondo (Porites, coral sol, erizos, algas finas) y las herramientas de los generadores |
| `scripts/world_decor.gd` | 114 | flora por chunk: `_populate_reef_flora`, `_rock_skirt`, `_colonize_rock`; dónde va cada animal: `_fish` |
| `scripts/main.gd` | 72 | arranque y banderas de prueba |
| `scripts/diver_arms.gd` | 69 | gestos de brazos y manos: `_apply`, `_hold`, `_update_mask`, `_update_eating`, `_update_wipe` |
| `scripts/camano.gd`, `marine_iguana.gd` | 24, 43 | el islote: `level`, `clear`, `stones`, `animals`; las iguanas |
| `tools/blender/fauna_common.py`, `fauna_*.py` | 22, 19–91 | el taller de los animales y cada especie |
| `scripts/sea_food.gd` | 15 | la comida: `sow`, `Bed`, `tend`, `KINDS` |
| `scripts/sea_creature.gd`, `fish_school.gd` | 54, 47 | qué hacen los animales grandes (`MOODS`) y los cardúmenes (`HABITS`; `_whirls`, `_prowls`, `_grazes`, `_ranges`: jureles, barracudas, lisas y atunes) |
| `scripts/requiem.gd`, `leaper.gd`, `blacktip.gd`, `silky.gd`, `tiger_shark.gd` | 4–7 | los tiburones grises y lo que comparten; los que saltan fuera del agua |
| `scripts/whale_shark.gd` | 18 | la ballena: su ronda, su cuerpo sólido por piezas, las rémoras |
| `scripts/wahoo.gd`, `sailfish.gd`, `manta.gd`, `sicklefin_ray.gd`, `bullhead.gd`, `dog_snapper.gd`, `sunfish.gd` | 4–13 | ejemplos cortos de subclase de `SeaCreature`: empieza por aquí para otro animal grande |
| `scripts/ray_school.gd`, `stingray.gd` | 30, 23 | las rayas en fila (mobula de Munk, dorada) y las del fondo (látigo, marmórea) |
| `scripts/penguin.gd`, `rookery.gd` | 38, 21 | el pingüino en el agua y en tierra; sus colonias (`COLONIES`, `chart`) |
| `scripts/reef_life.gd`, `reef_fish.gd` | 18, 62 | quién vive en cada chunk; damisela, vieja, pez globo, pez trompeta, pez erizo, pez cofre; los que viven posados (`SITS`, `_perched`): pez halcón, blenio, pez escorpión, pez lagarto |
| `scripts/moray.gd`, `octopus.gd` + `octopus_body.gd` | 21, 30 + 12 | los que viven en un hueco de la lava |
| `scripts/walker.gd`, `crawler.gd`, `spiny_lobster.gd`, `zayapa.gd` | 6, 4, 13, 14 | los que andan: camino, patas, langosta, cangrejo |
| `scripts/seabed.gd` | 39 | rocas y anclaje: `layout`, `FORMATIONS`, `DENS`, `eco_field` |
| `scripts/caves.gd`, `cave_life.gd` | 18, 20 | cuevas: `SITES`, `where`, `route`, `shine`; `fill`, `_sharks`, `_minerals` |
| `tools/blender/make_caves.py` | 59 | los seis diseños (`CAVES`) y cómo se esculpen |

## Ajustes que puede pedir
- **Contraste entre claros y zonas densas:** los umbrales de
  `smoothstep(-0.05, 0.4, …)` en `Seabed.eco_field`; subir el primero amplía
  los claros. Tamaño de las manchas: `frequency` (0.022 ≈ 40 m). Cambiarlos
  altera también cuántas plantas y rocas hay en total.
- **Rocas en los claros:** el `0.15 + 0.85 * eco_field` de `Seabed.layout`.
- **Cantidad de flora:** los `_count(rng, N)` de `_populate_reef_flora`.
- **Más o menos comida:** sitios por chunk según la profundidad en
  `SeaFood._wealth`; lo que tarda en volver a crecer, cuarto valor de `KINDS`;
  lo que alimenta, `Player.FOOD_ITEMS`.
- **Dificultad de las cuevas:** margen del aviso de aire (`need * 1.25` y
  `CAVE_PACE` en `player.gd`), cuánto alumbra la linterna (`TORCH_GAIN`), hilo
  guía (`CaveLife._line`). Dónde están: `Caves.SITES`, buscando antes con
  `scout_caves.gd`.
- **Coste de los peces:** distancias de `fish_school.gd` (120 m; los de menos de
  20 cm, 400 veces su largo) y `sea_creature.gd` (160 m).
- **Más o menos de una especie nueva:** `ReefLife` (`PUFFER`, `CRABS`, `OCTOPUSES`,
  `MORAYS`, `HAWKFISH`, `BOXFISH`, `PORCUPINEFISH`…), `Rookery.COLONIES`,
  `WorldDecor._fish` (tiburones y mantas), `_wrasses_and_barbers`, `SCHOOLS` (cuántos
  por cardumen; el remolino de jureles son 180–230 y la torre de barracudas, 190–235),
  `_slopes_and_beaches`, `_open_sea`, `_bays_and_banks`, `_sharks`, `TOWERS` y `SUNFISH`.

## Valores de referencia (2026-12-24)
- `check_caves --every`: 25 cuevas, 0 fallos. `scout_caves --check`: todas caben.
- `check_seabed`: 0,2–0,4 % de plantas mal puestas (el límite es 0,5 %).
- `--fauna_check`: 0 cruces de animales y bancos (1,7 millones de pasos en 95 s);
  0 o 1 roce de peces sueltos. `--life_check`: todo a 0 al amanecer, a mediodía y
  al anochecer, en la salida, las colonias, Isabela y Floreana (si dos pingüinos
  echan a correr a la vez pueden rozarse una décima de segundo).
- `check_food`: mediana de 12–17 m a la comida más cercana, 0 mal puestas.
- `--gputime` a 1080p, GPU / scripts en ms: salida 10,6 / 6,6; salas de las
  cuevas 12–13 / 4–7; cámaras profundas 6,4 / 7,1.
- En Ultra (lo que usa el usuario): salida 24–26 ms de GPU y 13 de scripts; jardín de Camaño
  21–29; colonias de pingüinos 14–15; ladera de las iguanas 20–21; fumarolas con el
  Wraith 17,5. Scripts en los demás sitios, de 8 a 15 ms. Abrir el juego, 12–13 s (6,5 levantar el mundo).
- Presupuesto en triángulos: matas 400, corales y plantas de cerca 1.500–2.900, formaciones 14.000,
  peces 2.500, animales grandes 4.500–11.500, langostas espinosas 14.300, el
  Wraith 18.000, el pulpo 27.500 (42.000 con ventosas, solo de cerca).

## Comandos (Git Bash, desde la raíz)
```bash
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
# fondo, con mapa cenital
"$G" --headless --path . -s tools/check_seabed.gd -- --radius=2 --map=C:/ruta/mapa.png
# captura; con --gputime mide el rendimiento
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse --hover "--pos=-30.5,-8,-64.1" --exact "--look=-105,-30" --time=11 --gputime --frames=900 --shot=C:/ruta/a.png
# animales: que nada atraviese nada (a varias horas y sitios: salida, Camaño, una cueva)
"$G" --headless --path . --fixed-fps 30 -- --nomenu --nohelp --nomouse --time=11 --life_check --frames=1200 --quit=1200 "--pos=1262,-6,622"
"$G" --headless --path . --fixed-fps 30 -- --nomenu --nohelp --nomouse --time=12 --fauna_check --frames=1200 --quit=1200
# comida: distancias y sitios mal puestos; y una foto de una
"$G" --headless --path . -s tools/check_food.gd -- --zone=coasts
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse --hover "--pos=932,-20,-142" --forage=green_urchin,3 --time=11 --frames=200 --shot=C:/ruta/e.png
# regenerar solo unos modelos y reimportar
"$B" --background --factory-startup --python tools/blender/make_plants.py -- sponge anemone
"$G" --headless --path . --import
# y verlos sin abrir el juego
"$G" --path . -s tools/flora_viewer.gd -- sponge_0 anemone_1 --out=C:/ruta/carpeta
```
```bash
# un animal: rehacerlo y verlo sin abrir el juego (FAUNA_DRAFT=0.5 para probar)
"$B" --background --factory-startup --python tools/blender/make_fauna.py -- iguana
"$G" --path . -s tools/fauna_viewer.gd -- iguana --view=side,head,front --out=C:/ruta/a.png
"$G" --headless --path . --import && python tools/texture_imports.py && "$G" --headless --path . --import
# en el mar: la vista sigue al más cercano (iguana, sea_lion, grouper, wraith...)
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse "--pos=1270,-4.5,616.7" --exact --hover --track=iguana --quality=3 --frames=400 --shot=C:/ruta/i.png
# un pingüino en tierra que rebuzna; y el buzo ante la puerta de un pulpo
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse "--pos=45.0,1.35,1.2" --exact --hover --track=penguin --which=1 --mood=call --fov=17 --time=11 --frames=300 --shot=C:/ruta/p.png
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse --visit=octopus --from=2.0 --time=17.5 --frames=300 --shot=C:/ruta/o.png
```
```bash
# dentro de una cueva (coordenadas propias: la primera galería va hacia +x)
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse --site=cave_gruta --exact --hover "--at=30,-9.8,-3" "--to=40,-9,2" --frames=700 --shot=C:/ruta/c.png
# un piloto nada hasta el fondo y vuelve; y las comprobaciones de las 25 cuevas
"$G" --headless --fixed-fps 30 --path . -- --nomenu --nohelp --nomouse --site=cave_gruta --dive=far
"$G" --headless --path . -s tools/check_caves.gd -- --only=cave_gruta --every
"$G" --headless --path . -s tools/scout_caves.gd -- --check
```
- Vista: adelante = (−sin yaw, 0, −cos yaw); yaw 0 mira al norte (−z), +x es el este.
- Pasa siempre `--shot`. `--nohelp` quita también el título del principio.
- Reglas del jugador, sin gráficos y en segundos: `--press` (DEVELOPMENT, 5).

## Trampas ya pisadas
- La GPU varía hasta 5 ms entre ejecuciones: compara A/B alternando.
- Unos scripts usan CRLF y otros LF: al editar con Python, abre con
  `newline=""` y conserva el que haya.
- Las pruebas largas van en segundo plano y se espera el aviso: nada de bucles
  con `sleep` (el usuario ya paró uno).
- No edites scripts mientras corre una prueba que los intercambia (A/B).
- Prepara en git los archivos uno a uno, no con `git add -A`.
- `python tools/texture_imports.py --help` **no** es un ensayo: el ensayo es
  `--dry`. No borres `tools/blender/__pycache__` (tiene un archivo versionado).
- `--import` no compila los shaders: un error de shader solo sale al ejecutar.
- Una captura de color azul liso dentro de una cueva es la cámara metida en la
  roca (posición forzada), no un fallo del juego.
- El glTF guarda la V de UV2 del revés: en `fauna.gdshaderinc`,
  `part = 1.0 - UV2.y` (por eso las aletas de tortuga y lobo marino no se movían).
- Una foto fija no enseña una articulación rota: mira varios momentos
  (`--view=beat0,beat1,beat2,beat3`) antes de dar un animal por bueno.
- Las `static var` sobreviven a «Menú principal → Jugar»: tras cargar cuevas, la
  partida siguiente salía sin su roca y sin 30 minerales. Lo que es de una partida
  se borra en los `forget()` que llama `Game._ready`.
- Mira cada modelo a la distancia a la que se usa: la lechuga de mar pasaba de
  lejos y a un palmo, donde se coge, parecía papel recortado.
- El juego no reimporta un PNG o GLB cambiado: tras `make_fauna.py`, importar,
  `texture_imports.py` e importar (`fauna_viewer.gd` sí lee los archivos).
- Un rayo que empieza dentro de una roca no la ve: prueba los dos sentidos. Y
  `cast_motion` no cuenta la roca que la esfera ya toca al salir: una morena
  atravesaba el borde de su propia puerta. Lanza además una fina y un rayo
  (`Moray._free`).
- `hit_back_faces = false` y una forma convexa esconden un choque según el sentido
  del rayo: `--life_check` mira ya en los dos, y así salieron roces que no se veían.
- **`cast_motion` (barrer una forma) entre las rocas cóncavas cuesta hasta 8 ms cada
  vez**; un rayo, 0,01, e `intersect_shape`, 0,005. Para saber si un camino está libre,
  varios rayos en paralelo (`SeaCreature._open_way`), y si hay que probar muchos sitios, uno
  por fotograma (`Bullhead._scout`). Los otros animales, por `SeaCreature.about()` (los que
  están a menos de 180 m del buzo), no por `all`, que son un millar.
- `Caves.near` prueba la caja entera de una cueva, que está **debajo** del fondo: para un
  sitio sobre el suelo usa `Caves.rim_distance` (lo que falta hasta una boca).
- Los `PackedArray` que se sacan de un diccionario con `as` son copias: lo que se les
  añade se pierde (así se quedó la ballena sin aletas sólidas).
- Un pez que salta (`ReefFish._hop_clear`) ensaya antes todo el salto con el cuerpo
  como lo llevará en cada momento. Comprobar solo el camino del centro no basta.
- En los registros busca también `WARNING` y `ERROR`, no solo `SCRIPT ERROR`: un
  aviso de `looking_at` delató peces colgados de cabeza toda la noche.
- Dos ventanas de Godot que arrancan a la vez: una puede morir. La segunda, 4 s después.
- La espuma de orilla sale de la profundidad y pinta de blanco lo que flota: lo que
  deba librarse va en `Game._mark_afloat`.
- `Water.time()` es tiempo real: en una película hecha fotograma a fotograma la
  orilla salta, y no es un fallo.
- Cargar los modelos con `load_threaded_request` mientras se levanta el terreno
  bloquea el arranque (probado para ganar 1–2 s; descartado).
- Al usuario: informe breve en español con una hoja de capturas antes/después.

## Visto y sin arreglar (menor)
- `deep_crystal` conserva el aspecto antiguo; las anémonas parecen estrellas
  cian a 12 m; las paredes grandes de roca se ven desnudas de lejos.
- Los textos del menú de construcción siguen en inglés.
- Sin ficha en la enciclopedia: anguila jardinera, pepino de mar, erizos lápiz y
  negro, estrellas, corales, gorgonias, esponjas, anémonas, percebe y *Spondylus*.
- Las chimeneas de las fumarolas parecen siluetas planas de lejos.
- Ya no se usan: `sand_*.png`, `tools/blender_pipeline/`, y del pez y el Wraith
  antiguos `assets/custom/{fish,wraith}.glb`, `assets/sculta/{fish,wraith}.sculta`,
  `assets/models/{fish,wraith}*` y `tools/gen_{fish,wraith}.ps1`.
