# Traspaso para Claude (Opus 5.6): empieza aquí

Resumen para continuar **sin releer la sesión anterior ni toda la
documentación**. Estado a 2026-12-22. Si algo no cuadra con el código o con
`git log`, mandan ellos. Actualízalo al cerrar cada paso y no lo dejes crecer.

## Estado
- Los cuatro pasos del plan del fondo marino están hechos: colocación de la
  flora (6805c12), remodelado de conchas, algas y corales (2529b68…9b6676f),
  formaciones volcánicas y fauna que no cruza roca (a47453c), y zonas densas,
  claros de arena y rendimiento (eb165d1).
- Máscara: gesto nuevo con una máscara 3D en las manos, y el jugador decide
  cuándo la lleva (solo se quita sola una vez, al salir del mar tras bucear).
  Detalles: `DEVELOPMENT.md`, sección 3, `diver_arms.gd`.
- Gestos de comer y de limpiar el visor rehechos: mano entera, comida 3D en la
  mano, y las gotas se van solo por donde pasa. Misma sección.
- Después, todo a partir de un vídeo del usuario: el ahogo como escena
  (d28f0dd), arena, coladas y corales fundidos a la roca (a8b721c), más vida en
  todo el mapa (96d1127), el cuerpo siempre a la vista al nadar (ab95364).
- **Cuevas submarinas** (2026-12-22): el usuario rechazó las primeras (4f4ba2a,
  «rocas que tienen agujeros»). Ahora son 25 redes de galerías bajo el fondo,
  llenas de agua y sin aire, en las que uno se ahoga si no sale. Ver
  `DEVELOPMENT.md`, «Cuevas submarinas». Comprobadas: 0 fallos en las 25.
- eb165d1 y lo posterior están solo en local. El usuario pidió un push una
  vez; no es permiso para los siguientes.
- **El usuario va a probar las cuevas.** Espera sus comentarios. Otras ideas
  habladas: `DEVELOPMENT.md`, sección 7.
- Objetivo del usuario: fondo vivo y denso, con algas y vida sobre las rocas,
  cuevas y arcos. Le gusta la sensación de Subnautica, pero todo debe ser
  original y propio de Galápagos, no una copia.

## Leer barato
`DEVELOPMENT.md` ocupa ~50 KB: saca los títulos con `grep -n "^##"` y lee solo
la sección que toque. Sección 3, mapa del código; 4, crear recursos; 5, pruebas
y banderas. Nunca leas enteros estos archivos; busca la función y lee su rango:

| Archivo | KB | Para qué |
|---|---|---|
| `tools/blender/make_reef.py` | 175 | modelos y texturas del arrecife (`build_<id>`) |
| `scripts/world_decor.gd` | 83 | flora por chunk: `_populate_reef_flora`, `_rock_skirt`, `_colonize_rock` |
| `scripts/main.gd` | 56 | arranque y banderas de prueba |
| `scripts/diver_arms.gd` | 67 | gestos de brazos y manos: `_apply`, `_hold`, `_update_mask`, `_update_eating`, `_update_wipe` |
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
- **Dificultad de las cuevas:** margen del aviso de aire (`need * 1.25` y
  `CAVE_PACE` en `player.gd`), cuánto alumbra la linterna (`TORCH_GAIN`), hilo
  guía (`CaveLife._line`). Dónde están: `Caves.SITES`, buscando antes con
  `scout_caves.gd`.
- **Coste de los peces:** distancias de `fish_school.gd` (120 m) y
  `sea_creature.gd` (160 m).

## Valores de referencia (2026-12-22)
- `check_caves --every`: 25 cuevas, 0 fallos. `scout_caves --check`: todas caben.
- `check_seabed`: 0,2–0,4 % de plantas mal puestas (el límite es 0,5 %).
- `--fauna_check` (con ventana): 0 cruces de tortugas, rayas, tiburones y
  bancos; hasta 5 roces de peces sueltos en 73.000–194.000 pasos.
- `--gputime` a 1080p, GPU / scripts en ms: salida 10,6 / 6,6; salas de las
  cuevas 12–13 / 4–7; cámaras profundas 6,4 / 7,1.
- Presupuesto en triángulos: matas 400, corales 1.500, formaciones 14.000.

## Comandos (Git Bash, desde la raíz)
```bash
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
# fondo, con mapa cenital
"$G" --headless --path . -s tools/check_seabed.gd -- --radius=2 --map=C:/ruta/mapa.png
# captura; con --gputime mide el rendimiento
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse --hover "--pos=-30.5,-8,-64.1" --exact "--look=-105,-30" --time=11 --gputime --frames=900 --shot=C:/ruta/a.png
# fauna contra roca
powershell -NoProfile -File tools/run.ps1 --nomenu --nohelp --nomouse "--pos=-18.9,-16,-30" --exact "--look=2,-4" --time=11 --fauna_check --fauna_at=-15,-60 --frames=1500 --shot=C:/ruta/f.png
# regenerar solo unos modelos y reimportar
"$B" --background --factory-startup --python tools/blender/make_reef.py -- sponge anemone
"$G" --headless --path . --import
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
- Al usuario: informe breve en español con una hoja de capturas antes/después.

## Visto y sin arreglar (menor)
- `deep_crystal` conserva el aspecto antiguo; las anémonas parecen estrellas
  cian a 12 m; las paredes grandes de roca se ven desnudas de lejos.
- Los textos del menú de construcción siguen en inglés.
- `sand_*.png` y `tools/blender_pipeline/` ya no se usan.
