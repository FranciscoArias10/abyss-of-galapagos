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
- eb165d1 y lo posterior están solo en local. El usuario pidió un push una
  vez; no es permiso para los siguientes.
- **El usuario está probando el fondo (eb165d1) y la máscara.** Espera sus
  comentarios. Otras ideas habladas: `DEVELOPMENT.md`, sección 7.
- Visto y sin arreglar: en los gestos de comer y de secarse el visor, la mano
  pasa tan cerca de la cámara que se ve cortada y hueca (`_eat_w` y `_wipe` en
  `diver_arms.gd`; el plano cercano está a 5 cm).
- Objetivo del usuario: fondo vivo y denso, con algas y vida sobre las rocas,
  cuevas y arcos. Le gusta la sensación de Subnautica, pero todo debe ser
  original y propio de Galápagos, no una copia.

## Leer barato
`DEVELOPMENT.md` ocupa ~38 KB: saca los títulos con `grep -n "^##"` y lee solo
la sección que toque. Sección 3, mapa del código; 4, crear recursos; 5, pruebas
y banderas. Nunca leas enteros estos archivos; busca la función y lee su rango:

| Archivo | KB | Para qué |
|---|---|---|
| `tools/blender/make_reef.py` | 168 | modelos y texturas del arrecife (`build_<id>`) |
| `scripts/world_decor.gd` | 64 | flora por chunk: `_populate_reef_flora`, `_rock_skirt`, `_colonize_rock` |
| `scripts/main.gd` | 48 | arranque y banderas de prueba |
| `scripts/diver_arms.gd` | 55 | gestos de brazos y manos: `_apply`, `_mask_arm`, `_update_mask` |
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
