# Traspaso para Claude (Opus 5.6): empieza aquí

Resumen para continuar **sin releer la sesión anterior ni toda la
documentación**. Estado a 2026-12-21. Si algo no cuadra con el código o con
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
- eb165d1 y lo posterior están solo en local. El usuario pidió un push una
  vez; no es permiso para los siguientes.
- **El usuario está probando el fondo (eb165d1), la máscara y los gestos.**
  Espera sus comentarios. Otras ideas habladas: `DEVELOPMENT.md`, sección 7.
- Objetivo del usuario: fondo vivo y denso, con algas y vida sobre las rocas,
  cuevas y arcos. Le gusta la sensación de Subnautica, pero todo debe ser
  original y propio de Galápagos, no una copia.

## Leer barato
`DEVELOPMENT.md` ocupa ~38 KB: saca los títulos con `grep -n "^##"` y lee solo
la sección que toque. Sección 3, mapa del código; 4, crear recursos; 5, pruebas
y banderas. Nunca leas enteros estos archivos; busca la función y lee su rango:

| Archivo | KB | Para qué |
|---|---|---|
| `tools/blender/make_reef.py` | 175 | modelos y texturas del arrecife (`build_<id>`) |
| `scripts/world_decor.gd` | 64 | flora por chunk: `_populate_reef_flora`, `_rock_skirt`, `_colonize_rock` |
| `scripts/main.gd` | 48 | arranque y banderas de prueba |
| `scripts/diver_arms.gd` | 64 | gestos de brazos y manos: `_apply`, `_hold`, `_update_mask`, `_update_eating`, `_update_wipe` |
| `scripts/seabed.gd` | 29 | rocas y anclaje: `layout`, `FORMATIONS`, `eco_field` |

## Ajustes que puede pedir
- **Contraste entre claros y zonas densas:** los umbrales de
  `smoothstep(-0.05, 0.4, …)` en `Seabed.eco_field`; subir el primero amplía
  los claros. Tamaño de las manchas: `frequency` (0.022 ≈ 40 m). Cambiarlos
  altera también cuántas plantas y rocas hay en total.
- **Rocas en los claros:** el `0.15 + 0.85 * eco_field` de `Seabed.layout`.
- **Cantidad de flora:** los `_count(rng, N)` de `_populate_reef_flora`.
- **Coste de los peces:** distancias de `fish_school.gd` (120 m) y
  `sea_creature.gd` (160 m).

## Valores de referencia (eb165d1)
- `check_seabed --radius=3`: 14.093 plantas, 0 mal puestas.
- `--fauna_check`: 0 cruces de roca; 90 pasos de pez en la arena y 110 fuera
  del agua, de 635.404.
- `--gputime`: canal 14,7 ms de GPU y 6,4 ms de scripts; salida 12,6 y 5,6.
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
- Al usuario: informe breve en español con una hoja de capturas antes/después.

## Cuevas y formaciones (en curso, 2026-12-21)

- `scripts/formations.gd`: como mucho una formación por cuadro de 96 m en todo el
  mapa (tablas `WILD` y `CAVES`). `dug()` excava el suelo de las cuevas dentro de
  `Terrain.height_at`; `shade()` es la oscuridad bajo sus bóvedas.
- Oscuridad en los shaders: `shaders/cave.gdshaderinc` (la misma suma que
  `Formations.shade_in`), con los valores que manda `Game._update_cave`.
- Vida y minerales: `WorldDecor._cave_growth`, `_cave_fauna`, `_cave_sharks` y
  `scripts/cave_shark.gd` (tiburón de punta blanca que descansa y sale a nadar).
- Prueba: `--site=lava_grotto_0[,N] --at=x,y,z --to=x,y,z --exact --hover`, en
  coordenadas de la propia cueva (la boca mira a -x, y = 0 es la arena de la entrada).
- **Sin comprobar todavía**: `check_seabed` y `--fauna_check` junto a cuevas,
  `--gputime`, tirones al acercarse (`--hitch`), el recorrido completo del tiburón.
- **Sin documentar en `DEVELOPMENT.md`**: muerte por ahogamiento, arena y coladas
  nuevas, fauna del fondo, minerales, formaciones y cuevas.
