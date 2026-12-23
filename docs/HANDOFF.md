# Traspaso para Claude (Opus 5.6): empieza aquí

Resumen para continuar **sin releer la sesión anterior ni toda la
documentación**. Estado a 2026-12-23. Si algo no cuadra con el código o con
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
- **Especies marinas: 36 en el juego, 83 pendientes** en
  `galapagos_species.md`. Añadirlas está hablado, no pedido. Primero las que más
  se ven buceando: sargento mayor, damisela, vieja, morenas, pez globo, pez
  trompeta, langostas, pulpo, zayapa, tiburón de Galápagos, manta y pingüino.
- Desde eb165d1 todo está solo en local. El usuario pidió un push una vez; no
  es permiso para los siguientes.
- Otras ideas habladas: `DEVELOPMENT.md`, sección 7.
- Objetivo del usuario: fondo vivo y denso, con algas y vida sobre las rocas,
  cuevas y arcos. Le gusta la sensación de Subnautica, pero todo debe ser
  original y propio de Galápagos, no una copia.

## Leer barato
`DEVELOPMENT.md` ocupa ~60 KB: saca los títulos con `grep -n "^##"` y lee solo
la sección que toque. Sección 3, mapa del código; 4, crear recursos; 5, pruebas
y banderas. Nunca leas enteros estos archivos; busca la función y lee su rango:

| Archivo | KB | Para qué |
|---|---|---|
| `tools/blender/make_reef.py` | 175 | modelos y texturas del arrecife (`build_<id>`) |
| `scripts/world_decor.gd` | 90 | flora por chunk: `_populate_reef_flora`, `_rock_skirt`, `_colonize_rock` |
| `scripts/main.gd` | 65 | arranque y banderas de prueba |
| `scripts/diver_arms.gd` | 67 | gestos de brazos y manos: `_apply`, `_hold`, `_update_mask`, `_update_eating`, `_update_wipe` |
| `scripts/camano.gd`, `marine_iguana.gd` | 24, 43 | el islote: `level`, `clear`, `stones`, `animals`; las iguanas |
| `tools/blender/fauna_common.py`, `fauna_*.py` | 22, 21–87 | el taller de los animales y cada especie |
| `scripts/sea_food.gd` | 15 | la comida: `sow`, `Bed`, `tend`, `KINDS` |
| `scripts/sea_creature.gd`, `fish_school.gd` | 35, 17 | qué hacen los animales grandes (`MOODS`) y los cardúmenes (`HABITS`) |
| `scripts/seabed.gd` | 30 | rocas y anclaje: `layout`, `FORMATIONS`, `eco_field` |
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
- **Coste de los peces:** distancias de `fish_school.gd` (120 m) y
  `sea_creature.gd` (160 m).

## Valores de referencia (2026-12-23)
- `check_caves --every`: 25 cuevas, 0 fallos. `scout_caves --check`: todas caben.
- `check_seabed`: 0,2–0,4 % de plantas mal puestas (el límite es 0,5 %).
- `--fauna_check`: 0 cruces de tortugas, rayas, tiburones y bancos; hasta 5
  roces de peces sueltos en 73.000–290.000 pasos. `--life_check`: todo a 0.
- `check_food`: mediana de 12–17 m a la comida más cercana, 0 mal puestas.
- `--gputime` a 1080p, GPU / scripts en ms: salida 10,6 / 6,6; salas de las
  cuevas 12–13 / 4–7; cámaras profundas 6,4 / 7,1.
- En Ultra (lo que usa el usuario): salida 22–24 ms de GPU; jardín de Camaño
  24–29; ladera de las iguanas 20–21; fumarolas con el Wraith 17,5. Scripts, de
  5 a 8 ms. Abrir el juego, 11 s.
- Presupuesto en triángulos: matas 400, corales 1.500, formaciones 14.000,
  peces 2.100, animales grandes 4.500–11.500, el Wraith 18.000.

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
"$B" --background --factory-startup --python tools/blender/make_reef.py -- sponge anemone
"$G" --headless --path . --import
```
```bash
# un animal: rehacerlo y verlo sin abrir el juego (FAUNA_DRAFT=0.5 para probar)
"$B" --background --factory-startup --python tools/blender/make_fauna.py -- iguana
"$G" --path . -s tools/fauna_viewer.gd -- iguana --view=side,head,front --out=C:/ruta/a.png
"$G" --headless --path . --import && python tools/texture_imports.py && "$G" --headless --path . --import
# en el mar: la vista sigue al más cercano (iguana, sea_lion, grouper, wraith...)
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse "--pos=1270,-4.5,616.7" --exact --hover --track=iguana --quality=3 --frames=400 --shot=C:/ruta/i.png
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
- Al usuario: informe breve en español con una hoja de capturas antes/después.

## Visto y sin arreglar (menor)
- `deep_crystal` conserva el aspecto antiguo; las anémonas parecen estrellas
  cian a 12 m; las paredes grandes de roca se ven desnudas de lejos.
- Los textos del menú de construcción siguen en inglés.
- Las chimeneas de las fumarolas parecen siluetas planas de lejos.
- Ya no se usan: `sand_*.png`, `tools/blender_pipeline/`, y del pez y el Wraith
  antiguos `assets/custom/{fish,wraith}.glb`, `assets/sculta/{fish,wraith}.sculta`,
  `assets/models/{fish,wraith}*` y `tools/gen_{fish,wraith}.ps1`.
