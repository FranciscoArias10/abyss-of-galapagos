# Abyss of Galápagos — guía de desarrollo (para personas y asistentes de IA)

Este documento explica **cómo está hecho el juego y cómo seguir trabajándolo**:
dónde está cada cosa, qué herramientas se usan, cómo se crean modelos,
texturas, animaciones y sonidos, cómo se prueba cada cambio y las reglas del
proyecto. Si eres una IA que continúa el trabajo, léelo entero antes de tocar
nada.

---

## 1. El proyecto en una página

- Juego de supervivencia submarina en **primera persona** en las Galápagos
  (estilo Subnautica): nadar, caminar por las islas, recolectar minerales,
  construir un hábitat, evitar al depredador (Vent Wraith).
- Motor: **Godot 4.8** (versión de Steam, que se actualiza sola; el proyecto
  empezó con la 4.7), GDScript. Escena principal
  `scenes/main.tscn` → `scripts/main.gd` construye **todo el mundo por código**.
- El usuario escribe en **español**; los textos de la interfaz están en
  español (algunos mensajes antiguos siguen en inglés). El código y sus
  comentarios están en inglés.
- El usuario quiere un aspecto **realista y profesional** (anatomía real,
  sombras, animación capturada), no formas primitivas. Prefiere la **primera
  persona**; la tercera persona no está en sus planes.

### Rutas de las herramientas (este PC)

| Herramienta | Ruta |
|---|---|
| Godot 4.8 (Steam) | `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` |
| Blender 5.3.1 | `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe` |
| Sculta (modelado por texto) | `C:\Users\admin\Desktop\sculta-src\sculta\target\release\sculta.exe` |
| Python 3 | `python` en el PATH (con numpy y Pillow para algunos scripts) |
| Copia para jugar | `C:\Users\admin\Desktop\juego_jugar` (worktree de git, **no editar**) |

---

## 2. Reglas del proyecto (importantes)

1. **Probar antes de dar algo por hecho**: cada cambio visual se comprueba con
   capturas (sección 5). Cada cambio de código, con una ejecución headless sin
   errores.
2. **Hacer commit local del trabajo probado** en `main`. El usuario juega con el
   acceso directo "Jugar Abyss of Galapagos" (`Jugar.bat` → `tools/play.ps1`),
   que copia **el último commit** a `juego_jugar` y lo ejecuta. Lo que no está
   commiteado, el usuario no lo ve.
3. **No subir a GitHub sin preguntar** ("¿Lo subo a GitHub?"). Repo público:
   `github.com/FranciscoArias10/abyss-of-galapagos`.
4. **Licencias**:
   - El cuerpo base del personaje (re-subida del modelo de Sketchfab #77853,
     archivo `77853.rar`) **no trae licencia**. No publicarlo en GitHub hasta
     que el usuario confirme la licencia (todos los commits locales desde que
     se añadió lo contienen, por eso no se ha hecho push).
   - Las animaciones de Mixamo en bruto (`animation/*.fbx`) **no se suben ni se
     redistribuyen** (ignoradas en `.gitignore`). Solo se sube el resultado
     reconvertido `assets/characters/diver/anims.glb`.
   - Las referencias en bruto de `models/` (archivos de terceros usados solo
     como inspiración visual) están ignoradas en `.gitignore` y `models/.gdignore`:
     **nunca** se copian, importan ni redistribuyen; todos los modelos y
     texturas del juego se generan desde cero con scripts en `tools/blender/`.
   - Costas de OpenStreetMap: © OpenStreetMap contributors (ODbL).
5. **No matar todos los procesos de Godot** (el usuario puede tener el editor o
   el juego abiertos). Cierra solo lo que tú lanzaste.
6. **No descargar archivos** sin permiso explícito del usuario.
7. No editar archivos dentro de `juego_jugar` (se sobrescriben).

---

## 3. Mapa del código

### Escena y arranque
- `scripts/main.gd` (`Game`): construye terreno, agua, decoración, recursos,
  hábitat, jugador, wraiths, HUD, audio, mapa y menú; ciclo día/noche,
  atmósfera según profundidad, muerte y reaparición; **todas las banderas de
  prueba** (sección 5) y el mapa de teclas (`setup_input`). Fuera del agua los ojos
  se hacen a la luz (`_air`): un sol cálido de sombras nítidas y menos exposición,
  porque con la luz de bajo el agua el paisaje salía quemado.

### Mundo
- `terrain.gd`: archipiélago real a escala 1:100 (4×4 km). La costa sale de
  `assets/data/world_*.bin` (generado por `tools/gen_world.py`). Chunks que
  se cargan alrededor del jugador. `Terrain.height_at(x, z)`;
  `height_fast`/`normal_fast` dan lo mismo leyendo las alturas ya muestreadas
  del chunk cargado (casi gratis; fuera de los chunks cargados recurren a
  `height_at`): las usan los peces y las criaturas en cada fotograma.
  `lava_field(x, z)` dice dónde aflora una colada vieja entre la arena (un
  tercio del fondo de todo el mapa). Alrededor de la boca de una cueva el suelo
  se nivela (`Caves.level`) y la malla deja un hueco (`Caves.gaps_in`);
  `raw_height` es la altura sin las cuevas.
- `water.gd`: modelo de agua compartido (olas Gerstner, corriente, oleaje,
  plumas de las fumarolas). `Water.wave_height`, `Water.current_at`;
  `Water.lowest_surface()` es lo más bajo que llegan las olas (por debajo no
  hace falta calcularlas).
- `world_decor.gd`: rocas, flora, fumarolas, peces y fauna por chunk
  (determinista). Cada planta se ancla con `Seabed` (ver abajo): tabla
  `FOOT` por familia de malla (radio de la base, hundimiento, cuánto se
  inclina hacia la normal, altura), `_plant` (sobre roca), `_plant_crust`
  (las costras: coralinas, esponjas incrustantes y percebes, cuyos modelos se
  curvan hacia abajo como un casquete, `CRUST_BEND`; se tienden sobre la roca
  sin hundirse y se rechazan donde la roca cae bajo su borde más deprisa) y
  `_plant_ground` (sobre la arena). Cada malla se mide al cargarla (`_measure`: su caja y el
  radio del anillo con que toca la superficie; en las planas, como el césped
  o los montículos, todo su borde), y antes de aceptar una planta `add()`
  comprueba que los lados de su cuerpo no entran en una roca (`body_hits`) y
  que no está metida en otra (`crowds`: un coral, esponja o concha nunca
  comparte sitio; las algas y la hierba pueden rozarse). Si no cabe, se prueba
  otro punto (hasta dos por planta deseada). El fondo abierto se agrupa con
  `Seabed.eco_field` (abajo): las praderas de algas, los bosques de palmas
  marinas, los matorrales de abanicos y coral negro y los lechos de anémonas
  prueban cuatro veces más candidatos que el antiguo reparto uniforme y cada
  uno se queda con el cuadrado del campo. Hay los mismos en total, pero cuatro
  veces más densos en el corazón de las zonas de vida y ninguno en los claros
  de arena. `near_obstacles(p, r)` dice si hay alguna huella de roca cerca.
  Además: **jardines de anguilas** en los claros de arena (`_eel_garden`; se
  esconden al acercarse el buzo, `flora.gdshader` → `burrow`), estrellas y
  pepinos de mar, jardines sobre las coladas, y **peces residentes**
  (`RESIDENTS`, `_emit_residents`): grupitos que dan vueltas a una roca y se
  apartan del buzo sin ningún script, todo en el shader (`fauna.gdshaderinc` →
  `roam`). `reach_of` da la distancia a la que se deja de dibujar cada cosa
  según su tamaño. Nada se planta a menos de `CAVE_RIM` de la boca de una cueva.
- `seabed.gd`: dónde las cosas tocan el fondo. Altura **exacta** del terreno
  dibujado (`ground_y`, los mismos triángulos del chunk, no el ruido suave),
  el set de rocas volcánicas (`info(id)`: malla, `TriangleMesh`, colisión,
  muestras de superficie con su normal y si hay roca encima), la
  distribución determinista de rocas por chunk (`layout`: afloramientos con
  bloques y cascajo alrededor donde `reefiness` es alto, bloques sueltos,
  losas, cascajo, y los hitos del Canal Bolívar: el arco y las formaciones de
  `FORMATIONS`) y
  las pruebas de anclaje (`inside_rock`, `rock_below`, `first_hit`,
  `ground_anchor`). Cada formación se asienta a tamaño real con `_seat`:
  inclinada con el plano que mejor encaja con el suelo bajo toda su huella
  (8° como mucho) y con la base bajo el punto más bajo de ese suelo; ninguna
  otra roca entra en su caja; los dos arrecifes de lava (28 m) corren a lo
  largo de la curva de nivel de su ladera para que apenas se hundan por el
  lado alto. `out_of_landmarks` saca un punto de la caja de
  todos los hitos: por ahí no pasan los bancos de peces. `eco_field(x, z)`
  es dónde se junta la vida en el fondo abierto, en [0, 1]: un ruido suave
  con manchas de unos 40 m que vale 0 en el 44 % del fondo (claros de arena)
  y 1 en el 11 %. Los bloques sueltos y el cascajo se agrupan con él (cada
  uno se queda con 0,15 + 0,85 × campo y se prueban 2,4 veces más): pocos en
  los claros y parches rocosos en las zonas densas, con la vida de cada roca
  encima. `DENS`: montículos de lava **huecos de verdad**, con alguien dentro
  (túneles para las morenas, una cornisa para las langostas, una cámara para el
  pulpo); por dónde va cada hueco lo dice `assets/reef/rocks/dens.json`, que escribe
  `make_volcanic_rocks.py`. `put` asienta una piedra donde se le pida: así pone
  `Rookery` la lava de las colonias de pingüinos.
- `formations.gd` (`Formations`): las grandes formaciones volcánicas del resto
  del mapa. Como mucho una por cuadro de 96 m, buscada la primera vez que
  alguien pregunta por él según la pendiente y la profundidad (`WILD`), y
  siempre la misma. `SHELTERS` y `shade()`: la sombra bajo las que dan cobijo
  (la repisa y el tubo de lava).
- **Cuevas submarinas** (`caves.gd`, `cave_life.gd`, `cave_shark.gd`): galerías
  bajo el fondo, llenas de agua y **sin aire**; solo se entra y se sale por el
  hundimiento del techo. Ver el apartado «Cuevas submarinas» más abajo.
- `asset_factory.gd`: **modelado procedural** de casi todo (rocas, basalto,
  flora, menas, equipo) a partir de primitivas + ruido; cachea mallas por id.
  Si existe `assets/custom/<id>.glb` (o `.obj`), lo usa en su lugar.
- `fauna.gd` (`Fauna`): **los animales**. `Fauna.mesh(id)` da la malla de
  `assets/fauna/<id>.glb` con su piel pintada y el shader `fauna.gdshader`; la
  tabla `SWIM` dice cómo se mueve cada uno (largo de la onda del cuerpo, cuánto
  barre la cola, dónde se articulan las aletas o las patas); `shader_of` elige el
  shader de los que tienen algo propio (morena, cangrejo, pulpo, manta, pingüino) y
  `rig` lee dónde están las patas de los que andan. Todos salen del
  taller de Blender `make_fauna.py` (sección 4.1). El usuario los pidió
  **realistas, no de caricatura**: proporciones reales y piel pintada mirando
  fotos de la especie, nunca primitivas con colores lisos.
- **Los animales tienen el día del animal real** (el usuario lo pidió así:
  comportamiento copiado del vivo, y que ninguno atraviese nada). Antes de
  tocar uno, lee la cabecera de su script y mira qué hace la especie.
  - `sea_creature.gd` (`KINDS`: martillo, raya águila, tortuga, bacalao, lobo
    marino, tiburón de Galápagos, manta, pingüino, pargo negro, pez luna, wahoo, pez vela, mobula
    chilena, raya látigo, raya marmórea y los tiburones cornudo, punta negra (y sus crías),
    sedoso, tigre y ballena). Cada uno pasa por estados
    (`MOODS`): deambular, visitar al buzo, respirar, comer, descansar, atacar o
    estar en tierra, entre otros. Los martillos van en
    grupo de día (`company()`) y se dispersan de noche; la raya baja a la arena
    y excava con el hocico entre una nube de limo; la tortuga pasta, respira y
    duerme en el fondo; el mero caza al amanecer y al atardecer; los lobos
    marinos juegan de día y de noche están en tierra (`bed`, `Camano.hauls()`).
    `TRUNK` es la parte sólida de cada uno; `_find_place` busca un sitio del
    fondo en el que quepa. Las demás tablas: cuánto deja a las rocas (`ROOM`), cuánto
    le dejan los otros animales (`BERTH`; y más aún al tigre, `FEARED`), hasta qué fondo se
    acerca (`SHOAL`), cuánto se dobla y se inclina al girar (`SUPPLE`, `LEAN`) y, en los de más
    de tres metros, cuánto hay del centro al hocico (`LONG`: miran más lejos y giran más
    despacio). Para saber lo cerca que está otro animal, `nearest_to`, el punto de su cuerpo más
    cercano: a uno de 11 m no se le puede medir desde el centro. Se colocan antes de que existan
    las rocas de su chunk; al acercarse el buzo, `_come_free` saca al que cayó entre ellas.
    Un animal con vida propia es una subclase que cambia `_mind` (cómo quiere nadar
    ahora) y, si hace falta, `_wary` (si guarda distancia con el buzo), `_draught` (a
    cuánto se queda de la superficie) y `_pace`; de no chocar se sigue encargando
    `SeaCreature`. Lo que hay hecho para todos: `_hug` (nadar a ras del fondo, subiendo y
    bajando con él), `_come_round` (girar sin pasar de tantos radianes por segundo; sin ese
    tope un martillo que rozaba una roca daba media vuelta de golpe), `_open_way` (cuántos
    metros de agua libre hay hasta un punto), `_free_way` (si algún otro animal está en medio:
    quien embiste no mira a nadie más) y `about()`:
    - `leaper.gd` (`Leaper`): los que salen del agua. `_leap_room` (si hay sitio), `_leap` y
      `_shoot` (baja a coger carrera), y el resto en `_swim`; la postura en el aire es cosa de
      cada uno (`_aloft`).
    - `requiem.gd` (`Requiem`, hereda de `Leaper`): lo que comparten los tiburones grises. A
      quien va a por él lo avisa (`_warn`: lomo arqueado, aletas abajo), huye (`_bolt`), y solo
      si se insiste muerde una vez (`_strike`; con el buzo pegado al costado, gira la cabeza,
      `_snap`). De noche embiste a los cardúmenes (`_hunt`). Qué piensa de un buzo tranquilo lo
      dice cada uno: `_choose`, `_visits`, `_visit`. `_reach`: va hacia el buzo, y la roca que
      tenga detrás no lo frena.
    - `galapagos_shark.gd`: el Requiem tal cual; es curioso y da vueltas al buzo.
    - `blacktip.gd`: el punta negra. Va en grupo tras el primero (`pack`); si el buzo se acerca
      huyen todos a la vez (`_scatter`), salvo que huelan comida (`SCENT`, `ReefLife.crumbs`).
      Al amanecer y al atardecer alguno sale del agua girando (`_try_leap`, `SPIN`). Las crías
      (`blacktip_pup`) nadan juntas a ras de arena y de noche se separan (`_alone`).
    - `silky.gd`: el sedoso. Hasta tres dan vueltas al buzo, cada vez más cerca, se van y
      vuelven. Unos siguen a los atunes; otros viajan con una ballena (`host`) y de uno en uno
      se frotan contra ella (`CLEAN`, `_rub`: pegado a `skin_at`).
    - `tiger_shark.gd`: el tigre. De noche sube a las playas (`_up`). Mientras el buzo lo mira
      (`_gaze`) se queda a 8,5 m (`HOLD`) y acaba por irse; si no, se acerca por detrás
      (`_stalk`) y lo empuja; da un rodeo a 15 m y, a la segunda, muerde (`_touch`).
    - `whale_shark.gd`: la ballena. No esquiva: su ronda (`way`) se traza por donde cabe
      (`round_about`: alrededor de una isla, por fuera de cierto fondo; `smooth_way`: por unos
      puntos) y `_over_rocks` la sube a tiempo sobre las rocas que asoman. Se dobla y es sólida
      por piezas: `_learn` corta su malla en 13 cascos que `_animate` lleva con el cuerpo.
      `skin_at(z, a)` da un punto de su piel tal como está doblada (ahí van las rémoras,
      `Rider`, y se frotan los sedosos) y `way_out` saca a quien se meta. Al buzo que encuentra
      delante lo rodea; si la toca o la agobia (`_crowd`), se ladea y baja.
    - `manta.gd`: por la mañana, al atardecer y de noche come junto a la superficie con
      los lóbulos desplegados (`SKIM`); de día visita a los peces ángel, que suben a
      limpiarla (`CLEAN`), y pasa por encima del buzo que se está quieto. Los martillos
      también: uno del banco cada vez deja a los demás y da vueltas despacio sobre los
      barberos (`SeaCreature._keep_company`, `CLEANED`, `spot`: dónde pica cada uno).
    - `sicklefin_ray.gd` (hereda de `manta.gd`): la mobula chilena. De tres a cinco siguen a
      la primera (`pack`, `_first`): toman el sol casi quietas bajo la superficie (`BASK`),
      bajan a lo hondo (`_find_deep`, `_go_down`), pasan a mirar al buzo quieto y muy de vez
      en cuando una salta (`_try_leap`).
    - `stingray.gd`: la raya látigo y la marmórea, con las medidas de cada una en las tablas
      del principio (`RADIUS`, `TAIL`, `COVER`…). `_find_place` busca arena llana donde
      quepan el disco y la cola (`_even`, `_tail_free`); se posan con la forma del suelo
      (`_pose`, `_lay_down`) y se cubren de arena sacudiendo el borde (`_settle`: `sunk` en
      `disc.gdshader`, con el color del fondo de allí). `_bothered`: cuándo se hartan del
      buzo; la marmórea levanta antes la cola. `_slip`: por dónde salen disparadas, medido
      antes. De noche escarban (`_dig`) y ofrecen las migas a los peces
      (`ReefLife.offer`). Tocarlas pica (`STING`, 15 de salud).
    - `bullhead.gd`: el tiburón cornudo. `_scout` busca repisas en las rocas de alrededor
      (`_ledge`: un hueco para su barriga y un sitio por donde entrar, `_door`), un sitio
      por fotograma, y se queda con las cuatro mejores (`PLACES`); de día duerme en una y
      solo se levanta si lo tocan. Entra y sale por `_door`, sin rozar la roca.
    - `dog_snapper.gd`: el pargo negro. De día busca hasta seis sitios (`_scout`, `_good`:
      bajo el techo de una formación o pegado a una roca más alta que él, con agua libre
      alrededor y entrada recta; si no hay, se muda, `_move`) y se queda en uno; a menos de
      3,5 m del buzo sale disparado por el camino que ha visto libre (`_slip`, `_swim`) y va
      a otro. De noche ronda y embiste a los peces dispersos (`FishSchool.nearest`). Como
      vive en bóvedas y túneles, ve sus paredes también cuando el buzo está lejos (los demás
      dejan de lanzar rayos a 90 m).
    - `sunfish.gd`: el pez luna. Su día (`_what_next`): se deja limpiar sobre su estación
      (`CLEAN`, `_find_station`, `_hang`: inclinado y quieto), baja a lo hondo (`_find_deep`)
      y se tumba en la superficie (`_bask`). Le limpian barberos, ángeles y viejas
      (`ReefFish._groom`; `ReefLife.groomed` pone una familia de viejas junto a cada
      estación): `_learn` mide el grosor de su cuerpo en la malla, `spot` da a cada uno un
      sitio sobre la piel y `way_out` lo saca si se mete en la carne. `_spoilt`: cuándo se
      harta del buzo. Rema con `sunfish.gdshader`.
    - `wahoo.gd`: el más corto (4 KB). Solo o en grupos de dos o tres (`pack`), pasa de
      costado ante el buzo a unos metros, sigue su camino y, si va a por él, desaparece.
    - `sailfish.gd`: varios rodean una bola de salemas (`FishSchool.hunted`), abren la vela
      (`sailfish.gdshader`: `sail`, `ablaze`) y entran de uno en uno desde atrás (`ROUND`,
      `IN`, `CUT`, `OFF`; `_pass_on` da el turno).
    - `penguin.gd` y `rookery.gd`: ocho colonias (`COLONIES`). Duermen en la lava, salen
      al amanecer, descansan juntos flotando, bajan juntos a pescar desde debajo del
      cardumen y vuelven de un salto que acaba de pie. `Rookery` pone la lava, tantea
      desde arriba dónde se puede estar de pie, por dónde se pasa y por dónde se entra y
      se sale del agua (`chart`, un poco por fotograma), y reparte los sitios para que
      nadie se ponga donde hay otro (`free_spot`, `taken`, `bird_at`, `aside`); al que
      se tumba lo rodean entero (`lie`).
  - `reef_life.gd` (`ReefLife`, uno por chunk): coloca y mueve a los que viven sueltos,
    solo mientras el buzo está cerca.
    - `reef_fish.gd`: la damisela defiende su césped, las viejas acuden cuando se abre un
      erizo, el pez globo se infla si está acorralado y el pez trompeta caza escondido
      tras otro pez. El pez erizo duerme de día bajo su cornisa (`ReefLife._ledge`) y sale de
      noche (`_prowl`); el macho del pez cofre va de hembra en hembra y al atardecer sube
      con una a desovar (`_court`). Los que no flotan viven posados (`SIT`) y van de asiento
      en asiento a saltos (`_perched`, `_find_seat`; ensayan antes el salto entero,
      `_hop_clear`), con las medidas de cada uno en `SITS`: el pez halcón en lo alto de un
      coral (`_watch`); el blenio raspa la roca, embiste a quien pasa y se mete en su
      grieta (`_graze`, `_nook`); el pez escorpión abre las aletas y levanta las espinas si
      tiene al buzo encima (`_lurk`, `_show`; `TOUCH` y `STING`: pincha), y el pez lagarto
      se posa en la arena o se entierra hasta los ojos y sale disparado (`_lie`, `_dig`,
      `IN_SAND`). Un pez tan pequeño apenas da sombra y parecería flotar: `_lay_shade` le
      pone debajo un `Decal` con su propia silueta, negra donde toca el suelo
      (`_dark_under`). Sargentos, doncellas, barberos, pargos amarillos y roncadores son
      cardúmenes (`fish_school.gd`).
    - `dweller.gd`: quien tiene un hueco (`Seabed.DENS`) o no se aleja de su sitio.
      `moray.gd` (el cuerpo sigue la línea por la que ha ido la cabeza; si el buzo, otro
      animal o el camino que ya ha elegido otra morena se cruzan en el suyo, busca otro, y
      si no tiene sitio para girar retrocede), `octopus.gd` +
      `octopus_body.gd` (ocho brazos sin huesos, cada uno una cadena de puntos que se
      apoya en lo que hay) y, sobre patas, `walker.gd` + `crawler.gd` (cada pie se queda
      donde se posó hasta que toca levantarlo): `spiny_lobster.gd` y `zayapa.gd`.
  - `fish_school.gd` (cardúmenes con MultiMesh). `HABITS`: a qué paso van,
    cuánto se quedan en un sitio, si bajan a comer a la roca y qué hacen de
    noche (dispersarse o dormir). Las doncellas dan arrancones (`DARTS`), llevan unos
    pocos machos azules (`_males`), acuden a lo que abre el buzo (`_feasts`) y desovan
    a mediodía (`_spawn`); los de `CLEANERS` suben al animal grande que espera. Cuántos
    hay y a qué profundidad:
    `WorldDecor.SCHOOLS`; `reef_point` les elige una zona con vida, y `lie_point`, una
    ladera de roca, un arenal o agua abierta. Algunos llevan otra vida: los jureles ojones
    giran de día en un remolino (`_whirls`: `_rings` reparte los anillos) y de noche cazan de
    cuatro en cuatro (`_patrol`); las barracudas levantan de día una torre que a ratos gira y a
    ratos cuelga de cara a la corriente (`WHIRL`, `_bow`: se dobla por arriba); los jureles
    negros no paran y dan vueltas al buzo quieto (`_prowl`); los atunes recorren el mar en
    escalones (`_ranges`: `_ranks`, `_range`), suben contra un cardumen y saltan; las
    lisas pastan en la arena (`_plough`, `_stir`) y saltan (`_leap`, `_aloft`: a respirar, de
    costado; de miedo, de cabeza). Las gotas: `AssetFactory.throw_drops`, también para los
    pingüinos. Un cardumen con `open` vive en agua abierta, a esa profundidad.
    `WorldDecor._open_sea` coloca a todos los del mar abierto.
  - `ray_school.gd` (`RaySchool`, hereda de `FishSchool`): la mobula de Munk y la raya dorada.
    Cada una tiene su sitio en una fila que sigue el camino de la primera (`_trail`,
    `_along`, `_place`; separaciones en `SHAPE`), así que doblan una esquina o cierran una
    rueda sin cruzarse. `_lead` elige el rumbo (`ON`, `ROUND`, `AWAY`) y mira el agua libre
    que hay delante (`_steer`, `_free_way`); `_raised` pasa la fila por encima de una roca
    baja. Las mobulas giran siempre en el sentido del reloj; las doradas dan vueltas
    mientras unas cuantas escarban (`_dig`). Saltos: `_leap_now`, `_up_from`, `_aloft` y
    `_slap` (sonido `slap`, gotas de `AssetFactory.splash`). `WorldDecor._bays_and_banks`
    coloca a las rayas y al tiburón cornudo; `_sharks`, a los otros cuatro tiburones
    (`NURSERIES`, `TURTLE_BEACHES`, `WHALE_ROUND`).
  - `cave_shark.gd`: los puntas blancas descansan de día en cuevas y bajo las
    formaciones (`WorldDecor._resting_sharks`) y salen de ronda de noche.
  - `marine_iguana.gd` (las iguanas de Camaño), `garden_life.gd` (caballitos y
    peces murciélago), `vent_wraith.gd` (el depredador inventado: IA PATROL →
    STALK → ATTACK → RETREAT / RAM_BASE; persigue hasta `LEASH` = 90 m fuera de
    su territorio).
- **Cómo no atraviesan nada.** Los que
  nadan aplican contención estricta al volumen de agua
  (nunca se meten bajo la arena ni salen al aire) y el Vent Wraith muerde con
  precisión sin enterrar el hocico. Además de las columnas de las huellas de
  roca (`WorldDecor.push_out_of_rocks`), usan **sensores de rayos** contra la
  colisión real (capas 1 y 16): las criaturas miran hacia delante y giran a lo largo
  de la pared, y ningún paso cruza una cara (se quedan a un cuerpo de ella);
  así pasan por túneles y arcos sin atravesar techos ni salientes. A las cuevas
  submarinas no entran: todo lo que nada libre se queda por encima de
  `height_at`, y los bancos, además, por encima de la costra de las bocas
  (`Caves.crust`). Los
  bancos de peces rodean y sobrevuelan los hitos (`Seabed.out_of_landmarks`),
  su centro tampoco cruza caras, y cada 0,3 s 18 rayos guardan las caras de
  roca de alrededor como planos que ningún pez pasa. Un rayo que empieza dentro
  de una roca no la ve (`hit_back_faces = false`): si importa, prueba los dos
  sentidos. **No barras formas (`cast_motion`) entre las rocas**: son cóncavas y cada
  vez cuesta hasta 8 ms; varios rayos en paralelo dicen lo mismo por 0,01 ms cada uno
  (`SeaCreature._open_way`), e `intersect_shape` cuesta 0,005. Si hay que probar cientos
  de sitios, uno por fotograma. Y para mirar a los demás animales, `SeaCreature.about()`:
  los que están a menos de 180 m del buzo, y no los mil de `all`. Para que cuesten poco, los bancos a más de 120 m y las criaturas a más
  de 160 m se ocultan y duermen en `FarOff` (`far_off.gd`), una cola que los
  despierta una vez por segundo para que sigan con su día: son un millar, y
  preguntar en cada fotograma si seguían lejos costaba 1 ms. Cada pez comprueba las
  rocas y la base solo si el banco tiene huellas o módulos cerca, y la ola
  solo si está a menos de 0,7 m de `Water.lowest_surface()`. En el canal los
  scripts bajaron de ~41 ms a ~6 ms por fotograma.
- `resource_node.gd`: menas recolectables (E). `settle()` las asienta en un sitio
  libre cuando su chunk se llena; las de las cuevas vuelven a crecer a los 150 s.
- `sea_food.gd` (`SeaFood`, hereda del anterior): **lo que se come**, cada cosa
  donde vive de verdad y en todo el mapa. Lechuga de mar en la roca con sol,
  ostras perleras sujetas a los costados, grupos de erizos verdes sobre roca o
  lava, y langostinos en huecos, cuevas y roca honda, que de noche salen al fondo
  (`roam`). `sow()` lo siembra al llenar cada chunk, siempre en los mismos sitios;
  `_wealth(depth)` dice cuánto hay según la profundidad y `Bed.pick` reparte los
  tipos. Lo que se coge se apunta en `_eaten` y `tend()` lo repone a los 5–10 min,
  nunca a menos de 22 m del buzo. No estorba el paso: solo se le puede apuntar, y
  `Player._at_hand` perdona unos 8° de puntería. Lo que da cada uno:
  `Player.FOOD_ITEMS`; `Q` come lo que más llena sin desperdiciar.
- **Partida nueva.** Volver al menú principal recarga la escena, pero las
  `static var` de las clases siguen como estaban. Lo que sea de una partida (roca
  de cuevas ya cargada, minerales puestos una vez, suelo despejado por una base,
  comida cogida) se borra en `forget()` de `Caves`, `Formations`, `WorldDecor`,
  `SeaFood`, `ReefLife` y `FarOff`, que `Game._ready` llama antes de construir el
  terreno. Si añades
  otra cosa así, dale su `forget()`.
- **Capas de colisión.** 1: suelo, rocas, cuevas y madera de Camaño. 2: módulos de
  la base. 4: menas. 8: jugador. 16 (`WorldDecor.LIVING`): corales, esponjas y
  todo lo rígido que crece (`WorldDecor.HARD`). 32 (`SeaCreature.FLESH`): cuerpos
  de los animales. 64 (`ResourceNode.GRAB`): comida, solo para apuntar. El buzo
  choca con 1, 2, 4, 16 y 32; los animales miran 1 y 16. Algas, gorgonias y
  otras cosas blandas ceden al pasar.

### Islote Camaño
Al sur de Santa Cruz: un islote de lava y, a su pie, una terraza a 10–13 m
cubierta de algas, hecha a partir de la foto que pasó el usuario.
- `camano.gd` (`Camano`): el sitio. `level()` da forma al suelo; `edge()` y
  `clear()` dejan fuera las rocas y la flora del fondo abierto; `water()` pone
  el agua verde; `animals()`, los animales que van y vienen. Las matas se
  plantan en segundo plano a menos de 88 m, en cuadros de 5 m, y solo se dibujan
  hasta donde se distinguen del suelo, pintado con la misma alfombra.
- `garden_life.gd`: caballitos agarrados a los mangles hundidos, que se mecen
  con el oleaje, y peces murciélago sobre el limo, que huyen si uno se acerca.
- `marine_iguana.gd`: el día de una iguana marina. Duermen juntas en la lava, por
  la mañana se tumban de lado al sol, las grandes bajan al agua de media mañana a
  media tarde a pastar en las laderas (`Camano.PASTURES`) y las pequeñas comen en
  la orilla. Andan por una rejilla de sitios libres (`_grid`), el cuerpo sigue el
  suelo del hocico a la cola y nadan rodeando las rocas: no atraviesan nada.
- Todo lo hace `tools/blender/make_camano.py` por etapas (ver 4.1).

### Cuevas submarinas
Seis diseños de `tools/blender/make_caves.py` repartidos en 25 sitios
(`Caves.SITES`), de 134 a 421 m de galerías: `cave_gruta` (la fácil),
`cave_tunel` (con dos salidas), `cave_grieta`, `cave_sima` (un pozo),
`cave_laberinto` y `cave_canal` (la grande, junto a la salida; hace falta el
depósito Mk2 para ver el fondo y volver).
- **Carga**: la roca se lee en segundo plano a 130 m y entra por secciones, una
  por fotograma; se libera a 200 m. Después `CaveLife.fill` la puebla en ratos
  de 1,5 ms: corales sol y esponjas en la penumbra, casi nada donde nunca llega
  el sol, cangrejos cigarra, peces soldado, 1–4 tiburones de punta blanca
  dormidos en la arena, minerales (los mejores tras los pasos estrechos) y el
  hilo guía con flechas que lleva de la entrada a la primera sala. Cada planta
  se prueba con rayos contra la roca, y a un tiburón cuya ruta la roce se le
  busca otra cama (`CaveShark.scrape`).
- **Datos** (`assets/caves/<id>.json`): las bocas, las líneas centrales con los
  metros hasta la salida (`way`), la luz del día de cada metro de agua (`light`)
  y los sitios donde poner vida (`spots`). `Caves.where` dice si un punto está
  dentro y a cuántos metros queda la salida; `Caves.route`, el camino.
- **Oscuridad**: la rejilla `light` va a los shaders como textura 3D
  (`shaders/cave.gdshaderinc`: `cave_day`, `cave_dark`, `cave_haze`,
  `cave_tame`), con los valores que manda `Game._update_cave`. Cada roca, planta
  y animal saca de ahí su luz ambiente y su niebla. Donde no se ve la luz del
  día, `Game._seal` deja de dibujar el sol, el terreno y el mar (ahorra la mitad
  de la GPU). Por las grietas del techo cae un haz (`GodRays._sky_beams`) y una
  lámpara hace su mancha en el suelo (`Caves.shine`).
- **Linterna** (`Player._shine`, en todo el juego): cuanto más oscuro, más da
  (toda en una cueva, buena parte de noche y en lo hondo, casi nada a pleno sol,
  `sunlit`), y cinco rayos miden si lo que ilumina está cerca para que no
  deslumbre (`_squint`). El cuerpo del buzo no le hace sombra
  (`shadow_caster_mask`).
- **Aire**: al entrar sale un aviso, y cuando el oxígeno justo alcanza para
  volver (`way_out / CAVE_PACE`) el HUD pide volver con los metros que faltan.
  Si te ahogas, la escena dice a cuánto quedaba la salida.
- En las galerías la cápsula del buzo es la de un nadador tumbado
  (`SWIM_HEIGHT`): por eso cabe por los pasos de 1 m. No se puede construir
  dentro ni sobre una boca. Las cuevas salen en el mapa con su símbolo.
- **Añadir o mover una**: `tools/scout_caves.gd -- cave_id` busca sitios donde
  cabe bajo el fondo y `-- --check` mide los puestos; después, `check_caves.gd` y
  una inmersión con `--dive` (sección 5).

### Jugador y personaje (primera persona "real")
- `player.gd` (`Player`): física unificada agua / superficie / aire / vuelo (`EnvState`:
  `LAND`, `IN_BASE`, `UNDERWATER`, `SURFACE`, `AIRBORNE`), entrada rápida al agua
  a prueba de fallos (`_fast_entry_lock`), agacharse solo fuera del agua (`Ctrl`/`C`,
  `crouch_t` con ajuste de cápsula, cámara y rodillas), lógica de máscara sin
  re-empañado falso + animación de quitar/poner (`G` y automático al salir a
  tierra seca) con drenaje acelerado de O₂/energía sin máscara bajo el agua,
  hambre (`hunger`), durabilidad del traje (`suit_integrity`, reparable con
  `1 Ti + 1 Cu`), **sin regeneración automática de salud** (se cura comiendo con
  `Q` o desde el inventario: `FOOD_ITEMS`, lo que siembra `SeaFood`), mejoras
  Mk1–Mk3 de linterna y máscara, y **Modo Vuelo** activado con **triple `ñ`**.
  **Morir ahogado es una escena** (constantes `DROWN_*`, segundos en `sink_t()`):
  sin aire el buzo trepa hacia la superficie cada vez con menos fuerza, late el
  corazón y la vista se cierra; al final un brazo se estira hacia la luz y se
  queda a un palmo (`DROWN_SHORT`), cede (`DROWN_LIMP`), el cuerpo se hunde y
  todo se apaga (`DROWN_BLACK`) antes del texto. Cualquier otra muerte en el
  agua acaba igual sin el brazo.
- `diver_character.gd` (`DiverCharacter`): el modelo `diver.glb` (cuerpo +
  prendas como mallas separadas sobre el mismo esqueleto), ropa
  (`wear`/`take_off`), regiones ocultas, y el `AnimationPlayer` con los clips
  de `anims.glb` (`play(clip, blend, speed)`).
- `diver_body.gd` (`DiverBody`): **el jugador está dentro de este cuerpo**.
  Elige el clip y la postura (`current_pose`: `stand`, `air`, `float`,
  `surface_crawl`, `surface_back`, `swim`) según `env_state` y velocidad real,
  y lo coloca de modo que los ojos del modelo queden en la cámara (en tierra los
  pies se quedan en el suelo; en el aire se mantiene erguido). Tronco y piernas
  se dibujan siempre: nadando, los ojos cuelgan del pecho por un cuello de dos
  tramos (`eye_at(flex)`), así que al mirar abajo o subir se ve el propio cuerpo,
  y la brazada gira con la mirada (`swim_turn`). El traje recibe un poco de la
  luz del agua, o de la linterna en una cueva (`TORCH_FILL`).
  `cam_follow` hace que la cámara caiga con el cuerpo al morir.
- `diver_arms.gd` (`DiverArms`, hijo de la cámara): **gestos y biomecánica
  procedural sobre los clips** con un `SkeletonModifier3D` (`_ArmPose`) que
  resuelve IK de dos huesos y la mezcla sobre el esqueleto:
  - Tab / I: reloj de buceo en la muñeca izquierda, cruzado delante de los
    ojos, mientras el resto del cuerpo sigue nadando/caminando. La pantalla del
    reloj es un `SubViewport` (`_WatchFace`) que se pone derecha sola; el
    cuerpo del reloj es `assets/gear/dive_computer.glb` (`make_gear.py`).
  - Quitarse / ponerse la máscara (`G`): las dos manos cogen por los lados una
    máscara 3D (`mask_held_<nivel>.glb`), la separan de la cara, la sujetan
    delante y la bajan al cinturón; ponérsela es lo mismo al revés. Todo sale
    de un número, `Player.mask_move()` (0 puesta, 1 manos en la máscara, 2
    sujeta delante, 3 fuera de la vista, 4 manos fuera): quitar va de 0 a 4 y
    poner de 4 a 0, así que pulsar `G` a medias da la vuelta desde donde estén
    las manos. `_update_mask` mueve la máscara y su correa (un péndulo) y
    desenfoca lo que queda pegado a los ojos; `_mask_arm` pone las manos; el
    marco 2D del HUD (`MASK_SHADER`: `shift`,
    `zoom`) sigue a la máscara 3D y se funde con ella en los primeros
    centímetros (`mask_frame`).
  - Los tres gestos que acercan algo a la cara (máscara, comida y visor) usan
    `_hold`: lleva la mano a la cosa, esté el brazo como esté, y cierra los
    dedos. Se colocan en el espacio de la cámara; el agarre de cada cosa está
    en `GRIPS` y sale de `tools/blender/fit_grip.py`. Mientras duran, el plano
    cercano baja de 5 a 2 cm: si no, la mano se ve cortada y hueca. El cuerpo
    va a escala 0,9: lo que se cuelga de la mano usa `_hand_frame`, que la quita.
  - Comer (`Q`, `_update_eating`, 1,7 s): la mano saca la comida de la bolsa,
    la enseña, la lleva a la boca (`EAT_POSES`), el bocado desaparece en
    `EAT_BITE` y la mano baja. La ostra son dos modelos, `oyster_held` y su
    carne `oyster_meat`; el alga, `ulva_held`. Pulsar `Q` otra vez pone en
    espera uno más; `G`, el reloj o la muerte lo cortan y la mano suelta la
    comida, que cae. Desde el inventario solo suena.
  - **Cuándo se quita sola**: una vez por inmersión, al salir andando del mar
    (`Player._mask_dived`: más de 2 s nadando con ella; luego 0,9 s en seco).
    Lo demás lo decide el jugador: puesta en tierra se queda puesta, entrar al
    agua nunca la quita y nunca se pone sola (salvo al reaparecer tras morir).
  - Al salir a la superficie tras más de 0,9 s sumergido: la mano derecha
    limpia el visor como un limpiaparabrisas, de la derecha a abajo a la
    izquierda (`_update_wipe`, `WIPE_PATH`). Espera hasta `WIPE_WAIT` a tener
    la mano libre y la cabeza fuera, y si una ola la tapa lo reintenta.
    `HUD.wipe_mask` recibe el borde de la mano y el arco de las yemas
    (`WIPE_REACH`; recalcularlo si cambia `WIPE_PATH`): el cristal solo queda
    limpio por donde ha pasado.
  - Recolectar: la mano derecha se estira y se cierra.
  - Sin aire: las manos trepan por turnos hacia la luz, con menos fuerza cada
    vez, y al morir una se estira (`DROWN_REACH`) y se afloja (`DROWN_SLACK`).
  - Nadando en la superficie (espacio horizontal del cuerpo, nunca hacia el
    cielo al mirar arriba): **crol** con spline Catmull-Rom periódico
    (`CRAWL_KEYS`), rotación de torso/clavículas y patada de crol (flutter
    kick) en las piernas; hacia atrás, remado bajo de control (`BACK_SCULL_KEYS`).
  - En el aire (`air`, saltos / brechas): postura atlética de equilibrio y
    recepción en brazos y piernas, sin brazadas en el aire.
  - Nadando bajo el agua: la braza capturada se gira hacia dentro en el hombro
    (`SWIM_IN`) y sigue a la mirada; las palmas nunca pasan a menos de
    `SWIM_CLEAR` (30 cm) de los ojos.
- Shader `shaders/character.gdshader`: regiones del cuerpo en `UV2.x` (0
  cabeza, 1 torso, 2 brazo, 3 antebrazo, 4 mano, 5 muslo, 6 pierna, 7 pie);
  `hidden_regions` (máscara de bits), `front_only` (no dibuja caras
  interiores en 1ª persona), `near_torso` (no dibuja lo que queda pegado a los
  ojos). La pasada de sombras dibuja siempre el buzo entero.

### Hábitat y construcción
- `base.gd` (red eléctrica, integridad, daños), `base_module.gd` (una celda:
  sala o pasillo, armada con piezas Sculta `assets/custom/base_*.glb`),
  `base_generator.gd` (solar / térmico), `builder.gd` (modo construcción B).

### Interfaz y sonido
- `hud.gd`: HUD dibujado como el interior de la máscara (marco, brújula,
  indicadores, mensajes, menú de construcción) y efectos de pantalla:
  viñeta, daño, y **gotas en la máscara** (`WET_SHADER`: gotas que refractan,
  película de agua; `wipe` y `wipe_arc` son lo que la mano ha limpiado). Una
  ola sobre la cabeza recién salido deja el cristal igual de mojado, salvo si
  la mano ya lo limpió. La vista que se cierra al ahogarse (`sight_rect`) lleva
  delante su propia copia de la pantalla (`_sight_copy`): sin ella se come el
  marco de la máscara. `show_death` / `hide_death`: el texto final.
- `hud_icons.gd` (`HudIcons`): **iconos vectoriales propios** del HUD, el
  reloj, el inventario y los recursos. Cada icono es una lista de capas
  (trazo o relleno, color, trazado SVG en una rejilla de 24×24) en `GLYPHS`;
  `svg()` las compone con un halo oscuro común (se leen sobre arena clara y
  agua oscura) y `tex()` las rasteriza una vez al tamaño pedido. La interfaz
  **no usa emojis**: un símbolo nuevo se añade aquí como capas.
  `ui_style.gd` (estilo de menús),
  `species_data.gd` (catálogo de especies marinas con estado de peligro y comestibilidad;
  `preview(id)` da el modelo del juego en su postura natural: el pingüino de pie, la
  morena ondulando, la langosta con las antenas en alto, las rayas con el lomo vuelto
  hacia quien mira: `tilt`),
  `inventory_ui.gd` (`InventoryUI`: proyección holográfica del ordenador de
  muñeca con paneles de esquinas cortadas (`StyleBoxFlat` con
  `corner_detail = 1`), pestañas con icono y tecla, tarjetas con nombre,
  etiqueta e icono sobre un **modelo 3D giratorio** que se encuadra solo
  (altura y radio de giro dentro del plano), botón de acción o materiales que
  faltan en rojo, inspector lateral y Enciclopedia Marina; los módulos del
  hábitat se muestran con sus piezas reales del kit; seleccionar una tarjeta
  no reconstruye la cuadrícula), `dev_menu.gd`
  (`DevMenu`, tecla `F9`), `game_menu.gd` (menú inicio/pausa/ajustes),
  `settings.gd`, `map_view.gd` (mapa M). El reloj de muñeca (`diver_arms.gd` →
  `_WatchFace`) es minimalista y muestra **solo iconos y arcos**.
- `audio.gd`: buses Music/SFX, filtro bajo el agua, `muffle(k)` (el oído que se
  va al ahogarse) y `cave(k)` (el eco de una cueva). Los sonidos se sintetizan
  con `tools/gen_audio.py` (no hay archivos de audio descargados), también el
  latido, la última bocanada (`heartbeat.wav`, `drown.wav`) y el rebuzno del
  pingüino (`penguin_bray.wav`; `Penguin.BRAY` abre el pico a la vez).
- `map_view.gd`: además de las islas, marca las cuevas en el mapa grande y en el
  pequeño.

### Shaders (`shaders/`)
`water_surface` + `waves.gdshaderinc` (océano, refracción, espuma, ventana de
Snell; los destellos del sol y de la luna los calcula su propio `light()`, y
`afloat_*` son los animales que flotan, que da `Game._mark_afloat`: sin ellos la
espuma de la orilla los pintaba de blanco), `seafloor` (arena de verdad: ondas que se bifurcan, granos, conchas y
guijarros según la zona, coladas de lava que asoman con el borde comido por la
arena, césped de algas y cáusticas; fuera del agua, la tierra seca con el color
de `Terrain.color_for`), `volcanic_rock`
(las rocas de Blender: sus mapas horneados albedo/normal/ORM; de cerca, encima, la
misma lava del fondo (`lava_*`, relieve, grietas y costras rosas) por los tres
ejes según la cara real de la piedra y no su normal suavizada, que dejaba
chorretones; una alfombra de césped de algas en las caras que miran
arriba (el musgo del fondo en coordenadas de mundo, por manchas, menos en lo
hondo y nunca en grietas) y una falda de arena que sigue el plano real del fondo bajo
cada roca, con el color del terreno; ambos van en los datos de instancia del
MultiMesh, ver `Seabed.skirt_data`; fuera del agua, lava negra y seca, con la película
de algas solo donde llegan las olas y manchas de guano encima), `rock` (basalto triplanar de fumarolas y
columnas), `god_rays` (haces de sol bajo el agua, ver abajo), `flora` (corales,
palmas marinas, anguilas jardineras… opacos con Early-Z), `algae_cutout` (césped de roca,
*Caulerpa* y *Sargassum* recortados por alfa que ondean con la corriente; sube
la cobertura según el mip que muestrea y, con `foliage_normals`, sombrea cada
mata como una sola masa por las dos caras), `fauna.gdshaderinc` (la piel de los animales: aletas que
dejan pasar la luz, flancos que reflejan el agua, cuerpo que ondula, aletas y
patas que se articulan; la usan `fauna` y, con bloques propios, los que tienen algo
más: `eel`, un cuerpo a lo largo de una línea; `shell`, patas; `octopus`, brazos y
colores que cambian; `manta`, lóbulos que se enrollan; `penguin`, que se pone de pie;
`disc`, las rayas del fondo: la onda que corre por el borde (`disc`), la cola (`whip`) y la
arena que las cubre; `wraith`, mandíbula y luces),
`carpet`, `wood` y `garden.gdshaderinc` (las algas y los mangles de Camaño), `ore` (cristales
facetados), `cave_rock` (la roca de las cuevas: por dentro del tubo no manda la
gravedad sino el flujo de la lava; costras de esponja en la penumbra, limo en el
suelo), `cave_line` (el hilo guía, que devuelve la luz de la linterna),
`cave.gdshaderinc` (la oscuridad de las cuevas, incluida en todo lo que puede
estar dentro de una),
`character`, `neoprene` (reloj/guantes), `sky`, `ui_blur`. Uniformes globales en
`project.godot` → `[shader_globals]` (texturas del fondo, posición del
jugador, corriente...).

**Rayos de sol (`scripts/god_rays.gd` + `shaders/god_rays.gdshader`).** Un
`MultiMeshInstance3D` de cintas que miran a la cámara. Cada haz baja en la
dirección del sol refractada en la superficie (Snell, n = 1,333) y vive en una
celda fija del mundo (5 m, más una capa fina de 2,5 m cerca de la cámara), así
que no aparece ni desaparece al moverse. Se desvanece suavemente al acercarse,
con la niebla, al tocar el fondo (profundidad suave) y de noche
(`main.gd → _update_atmosphere`). `render_priority = 2`: se dibuja **después**
de la superficie del mar, que es transparente pero tapa todo lo que hay detrás
cuando se mira desde abajo (antes era la causa de que los rayos desaparecieran
al mirar hacia arriba).

---

## 4. Cómo se crean los recursos (pipelines)

Todo recurso se **genera con un script** guardado en `tools/`, de modo que se
puede regenerar y modificar. Nunca se edita a mano un `.glb` o `.png`
generado: se cambia el script y se vuelve a ejecutar.

### 4.1 Blender por línea de comandos (modelos, texturas, animaciones)

Patrón: script Python en `tools/blender/`, ejecutado sin interfaz:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/<script>.py -- [opciones]
```

- `make_character.py` + `character_common.py`: construye el buzo (cuerpo base
  del .blend del usuario + traje de neopreno, guantes, escarpines, bañador),
  el esqueleto (`build_rig`, 51 huesos), pesos, horneado de texturas en
  Cycles → `assets/characters/diver/diver.glb` + `*_albedo/normal/rough.png`.
  Añadir ropa: modelarla como malla con piel sobre los mismos huesos, añadirla
  a `ITEMS` en `diver_character.gd` (con las regiones que cubre).
- `make_animations.py`: reconvierte (retarget) los FBX de Mixamo de
  `animation/` al esqueleto del buzo, en espacio mundo, quita el
  desplazamiento de los ciclos y exporta `anims.glb` (pistas NLA).
  **Añadir una animación**: descargarla de Mixamo como *FBX Binary, Without
  Skin, 30 fps* en `animation/`, añadirla a `CLIPS` en el script (nombre →
  archivo, si es bucle), volver a ejecutar, y si es bucle añadirla a
  `DiverCharacter.LOOPS`. Después usarla en `DiverBody._process`.
- `make_seabed_maps.py [-- ripple grain grit lava cave]`: los mapas del fondo
  abierto, repetibles, solo con numpy → `assets/textures/seafloor/`: ondas de
  arena que se bifurcan (`ripple`), los granos (`grain`), lo que hay encima
  (`grit_*`: guijarros, conchas, coral roto; el alfa es el rango de cada pieza y
  el shader decide cuántas se ven), la colada pahoehoe (`lava_*`) y la roca de
  las cuevas (`cave_wall_*`, `cave_floor_*`). La cabecera del script explica
  qué guarda cada canal.
- `make_seafloor.py`: texturas de basalto `rock_*.png`. La arena antigua
  (`--sand`, y `tools/blender_pipeline/build_seafloor_sand.py`) ya no se usa.
- `make_caves.py [-- cave_id ...] [--voxel=0.2] [--plan=PNG] [--views=PNG]
  [--noexport]`: las cuevas submarinas → `assets/caves/<id>.glb` + `.json`. Cada
  una es un campo de distancia: bocas, galerías (`runs`, puntos de control),
  salas, columnas, derrumbes y grietas (tabla `CAVES`). `check()` comprueba que
  un buzo pasa (0,55 m a cada lado) por cada punto de cada galería. A la
  calidad final (0,2) tarda 1–2 min por cueva; para bocetos, `--voxel=0.3`.
- `make_bottom_life.py`: la anguila jardinera → `assets/reef/`. Sus colores van en
  los vértices.
- `make_fauna.py [-- id ...]`: **los animales** → `assets/fauna/<id>.glb` y tres
  texturas (`_albedo`, con el recorte de las aletas en el alfa; `_normal`;
  `_look`: R luz que atraviesa, G rugosidad, B plata). El taller está en
  `fauna_common.py`: cada cuerpo o aleta es una rejilla de puntos con su trozo de
  textura, y cada texel sabe en qué parte del animal cae, así que la piel se
  pinta con funciones del lugar (escamas, líneas, branquias, ojo). Las especies:
  `fauna_fish.py`, `fauna_reef.py`, `fauna_reef2.py` a `fauna_reef4.py` y `fauna_ocean.py` (peces;
  las púas del pez erizo las levanta `porcupine.gdshader`; las espinas y las aletas del pez
  escorpión, `crest` y `tuck_fore_a` con `fold`: vistas `foldside`, `foldface` y `foldtop`
  del visor), `fauna_big.py` (martillo y tiburón de Galápagos,
  raya águila, tortuga, lobo marino), `fauna_sharks.py` (punta negra, sedoso, tigre, ballena y
  rémora; `Stamps` pone uno a uno los lunares de la ballena, redondos sobre la piel aunque la
  textura esté estirada, y `carve` puede devolver un tercer número, el sitio a lo largo del
  cuerpo adonde va cada punto: así se abre una boca de lado a lado), `fauna_rays.py` (las dos mobulas, que llevan la piel de
  la manta, la raya dorada y las dos rayas del fondo: cada una es un `Disc`, con el contorno
  medido en fotos), `fauna_eel.py` (las cuatro morenas), `fauna_crab.py`
  (langostas espinosas y zayapa, con un `<id>_rig.json` que dice dónde están sus
  patas), `fauna_octopus.py`, `fauna_manta.py`, `fauna_penguin.py`,
  `fauna_garden.py` (caballito, murciélago), `fauna_shell.py`
  (langostino, erizo verde y ostra perlera, y lo que la mano se lleva a la boca de
  los dos primeros: erizo abierto, huevas, cola y carne), `fauna_iguana.py` y
  `fauna_wraith.py` (el único inventado). UV2 lleva el movimiento: x cuánto sigue
  a su articulación, y cuál es; el glTF la guarda del revés (en el shader,
  `part = 1.0 - UV2.y`): 0..1 aleta, 1 y 2 miembros, 3 mandíbula o cabeza, 5 + i/16
  pata, 6 pinza, 7 antena, 8 cola, 9..10 lóbulo de la manta, 10..33 pulpo (en el pez luna,
  2 son los remos; en el pez vela, 3,0..3,9 es la vela). El pulpo
  y la manta van sin LOD (`CARDS` en `texture_imports.py`): el pulpo guarda los ocho
  brazos en el mismo sitio y el simplificador los cosería; los lóbulos de la manta (y de la
  mobula chilena), modelados planos, los hacía astillas; y a las rayas del fondo, tan
  delgadas, les asomaba la barriga por el lomo. Para verlo sin abrir el juego ni importar:
  `godot --path . -s tools/fauna_viewer.gd -- iguana --view=side,head --out=C:/ruta/a.png`
  (con `FAUNA_DRAFT=0.5`, texturas a la mitad, tarda segundos). Después:
  importar, `python tools/texture_imports.py` e importar otra vez.
  **La cara de un pez** es lo que lo hace animal o dibujo animado, y es la misma
  receta para todos (`fauna_fish.py`): `face()` pinta el aro de carne del ojo y los
  pliegues de debajo, el borde de la mejilla (`pre`), el opérculo con sus estrías
  (`lid`), dos labios que cierran en una línea fina, la hoja de la mandíbula
  (`jaw`), las escamas de la mejilla y los poros; `eye_skin()`, un iris con hebras
  y nubes, más oscuro arriba, y una pupila en gota. Los puntos se miden en una foto
  de la especie. La cabeza lleva sus propios colores (hocico, frente, garganta),
  nunca el del cuerpo sin más, y `head=1.8` le da más textura que al resto. Una aleta
  pectoral clara y mate parece una pegatina: `glassy()` (`fauna_reef4.py`) deja ver el
  costado a través de ella. Evita
  los contornos negros, el ojo de círculos perfectos y la boca de una sola raya.
  **Especie nueva**: su función en uno de esos archivos, su línea en
  `Fauna.SWIM`, quién la mueve (una subclase de `SeaCreature`, un `Dweller`, una
  clase de `ReefFish` o un cardumen), quién la coloca (`WorldDecor._fish`,
  `ReefLife.settle`), su sitio en `FishSchool.GIVE_WAY` si es grande, su ficha en
  `species_data.gd` y su fila en `galapagos_species.md`. Termina con `--life_check`.
- `make_camano.py [-- cells sheet ground plants wood bark map]`: el jardín del
  islote Camaño → `assets/camano/`. `camano_algae.py` modela cada brote de alga
  hasta el último filamento y lo fotografía; de esa hoja se recortan las matas
  (`camano_cards.py`) y la alfombra del suelo. `camano_wood.py`, los mangles
  hundidos y las ramitas donde se agarra un caballito. `map` decide dónde está
  cada cosa.
- `make_ores.py`: los minerales (cuarzo, calcopirita con malaquita, ilmenita)
  como cristales sobre una piedra del propio set volcánico → `assets/ores/`;
  los dibuja `ore.gdshader`.
- `make_volcanic_rocks.py`: el set de rocas volcánicas originales →
  `assets/reef/rocks/<id>.glb` + `<id>_albedo.png` (sRGB), `<id>_normal.png`
  (tangente, OpenGL) y `<id>_orm.png` (R = AO, G = rugosidad). Bloques de
  basalto facetados con grietas (`basalt_boulder_0..3`), repisas de coladas
  con salientes y socavones (`lava_ledge_0..2`), pináculos
  (`lava_pinnacle_0..1`), losas de lava rota (`lava_slab_0..1`), un arco
  macizo con su abertura (`rock_arch_0`), una repisa que da cobijo
  (`lava_overhang_0`), cascajo (`rubble_0..2`) y las formaciones del canal: un
  tubo de lava de 36 m con dos tragaluces y un derrumbe (`lava_tube_0`), una
  grieta navegable con dos bloques encajados como puentes (`lava_fissure_0`),
  una pared con cornisas y huecos por debajo (`lava_wall_0`), un arrecife de
  bloques con un paso por debajo (`lava_reef_0`) y lava almohadillada
  (`pillow_mound_0`), de 4.800 a 14.000 triángulos; y las guaridas
  (`lava_den_0..4`), montículos con un túnel, una cornisa o una cámara. Cada roca es un campo de
  distancia en numpy (capas de lava desiguales, planos de fractura, grietas
  que serpentean, se estrechan con la profundidad y se apagan en sus
  extremos) → malla de alta resolución → máscaras por vértice (arista,
  grieta, abrigo) → reducida a 1,5–14k triángulos → mapas horneados en
  Cycles desde la alta (basalto, coralina, césped, arena, esponjas y corales
  de copa a la sombra, percebes; la jaula de horneado se ajusta al error de
  la reducción para que no queden manchas negras). `-- id ...` genera solo
  esas, `--draft` rápido a baja resolución, `--preview[=png]` hoja de
  contacto, `--out=DIR` otra carpeta. Godot les pone LOD
  (`AssetFactory.volcanic_rock_mesh`).
- `make_reef_rocks.py`: las texturas repetibles de basalto (`rock_*.png`) y
  musgo (`moss_*.png`) → `assets/textures/seafloor/` (laderas del fondo y
  detalle cercano de las rocas).
- `make_plants.py [-- padina sea_fan ...] [textures|models]`: **lo que un buzo mira
  de cerca**, hecho mirando fotos de cada especie (2026-12-23, el usuario: «algunas
  de esas plantas se ven mal»): *Padina* en copas enrolladas, abanicos
  *Pacifigorgia* `sea_fan` (la red dibujada malla a malla, con borde festoneado,
  grietas y desgarros; una textura por color, `pacifigorgia_*`, y un solo mapa de
  relieve), *Codium* que se bifurca, esponjas de tubo `sponge` e incrustantes
  `encrusting_sponge`, anémonas, palma *Eisenia*, *Pocillopora* y *P. damicornis*
  (`coral_head`: ramas gruesas y verrugosas hasta una cúpula, con el corazón a
  oscuras), *Pavona* en repisas `pavona_plate` y en columnas `reef_mound`, la ostra
  espinosa `spondylus`, los percebes gigantes `barnacle`, las estrellas (*Nidorellia*
  y *Pentaceraster*) y el pepino *Isostichopus fuscus*. Todo son rejillas de puntos
  con numpy (`Shape.grid`, `cap`, `stem`) y normales comunes en las costuras.
  1.500–2.900 triángulos (los montículos, 4.300).
- `flora_viewer.gd` (en `tools/`): fotos de esos modelos con los materiales del juego
  sin abrirlo: `godot --path . -s tools/flora_viewer.gd -- padina_0 sea_fan_0
  --out=DIR [--cell=640x480] [--sea]`.
- Trampas de las plantas: el `flutter` de los shaders empuja a lo largo de la normal,
  así que **hincha los tubos** (0 en tentáculos, dedos y ramas; solo para láminas).
  Un abanico de red se desharía de lejos: `lace` (en `algae_cutout.gdshader`) pasa de
  la red a una lámina con el contorno suavizado según el nivel de mipmap. El último
  parámetro de `AssetFactory.reef_material`, `relief`, toma el relieve de otro
  conjunto. Los abanicos crecen de cara a la corriente (`WorldDecor._fan_yaw`,
  `Water.usual_current`) y en las paredes salen de canto, como hojas de un libro.
- `make_reef.py`: el resto del fondo, y las herramientas que usan los demás
  generadores (`tile_fbm`, `tile_worley`, `save_pbr_set`…). Bloques lobulados de
  *Porites lobata* `porites` (cicatrices de pez loro y gusanos árbol de Navidad en la
  textura); cojines de coral sol `tubastraea` (casi todos con el pólipo abierto, las
  puntas brillan un poco por el alfa de vértice); coral negro *Antipathes
  galapagensis* `black_coral` (tronco con ramitas recortadas por alfa; las normales
  de arbusto, solo en las ramitas: `finish_and_export(normals_from=…)`); erizos
  lápiz `pencil_urchin` y negros `urchin_cluster`; costras `coralline_crust`, que se
  curvan como un casquete (`_drape`, ver `CRUST_BEND` en `world_decor.gd`); y las
  algas *Sargassum* `sargassum`, *Caulerpa* `caulerpa` y el césped mixto
  `rock_algae_turf`, tarjetas recortadas por alfa que pinta `_AlgaeCanvas` mechón a
  mechón, con normales de cúpula para que cada mata se sombree entera. Nunca
  praderas de hierba: no las hay en Galápagos. También la lechuga de mar que se
  come, `ulva_0` (nueve láminas rizadas, `_ulva_sheet`, de las ocho pintadas en
  `ulva_albedo`; mucha translucidez, porque el revés se ve casi tan claro como la
  cara), y lo que el buzo se lleva a la boca de ella y de la ostra (la que vive en la
  roca es de `fauna_shell.py`), a escala real: `oyster_held`, `oyster_meat` y
  `ulva_held` (`AssetFactory.held_food_material`). Una piel abierta puede salir del
  revés (Blender la dibuja igual, Godot no): `finish_and_export(..., facing=)` dice
  qué lado se ve. Con nombres detrás de `--` hace solo esos modelos y sus texturas.
- `make_water.py`: normales, espuma y cáusticas del océano desde el
  modificador Ocean → texturas del agua.
- `make_gear.py`: el equipo del buzo → `assets/gear/*.glb`. `dive_computer`
  (ordenador de buceo de la muñeca, a escala real y ya colocado en el marco
  del reloj de `DiverArms._build_watch`: +Z = esfera, +Y = hacia la mano, las
  12 hacia −X; caja de titanio satinado tipo cojín con tornillos, bisel
  cerámico con marcadores luminosos, pulsadores a las 3 y a las 9, asas y
  correa abierta que pasa por debajo del antebrazo); la esfera **no** está en
  el modelo: la dibuja `_WatchFace` en un quad a z 0,0438, bajo el borde del
  bisel (radio interior 0,0238). `dive_mask_0..2`, `dive_light_0..2` y `dive_suit` (chaleco
  blindado del kit de reparación del traje): objetos del inventario (Mk1–Mk3,
  máscaras y linternas a escala ×4; los carga
  `AssetFactory.gear_mesh`, con los primitivos de antes como respaldo).
  `mask_held_0..2` y `mask_held_strap`: la máscara a escala real que sostienen
  las manos, pensada para verse por dentro (faldón de silicona, bolsa de la
  nariz); el cristal tiene el contorno del marco del HUD.
  Desde el MCP: `runpy.run_path(ruta)["build_all"](show=True)` los deja en la
  colección "Gear" para capturas. Tras regenerar: `godot --headless --path . --import`.
  Ojo con el brillo: el titanio es satinado (F0 lineal ~0,46, rugosidad 0,48)
  para que el reflejo del sol no supere el umbral del bloom (1,18).
- `fit_grip.py -- mask|oyster|ulva|visor`: ajusta por contacto la mano derecha
  a lo que sostiene (o al cristal que limpia) e imprime su línea de `GRIPS` en
  `diver_arms.gd` (la izquierda es su espejo). Con `--check` solo mide la
  actual: cuánto se hunde cada dedo y cuánto se dobla la muñeca. Repetirlo si
  cambian los guantes o uno de esos modelos.
- **Blender MCP** (extensión "Blender" de Claude, de Blender Lab): sus
  herramientas interactivas (`execute_blender_code`, `get_objects_summary`,
  capturas de la ventana, renders...) hablan con un Blender abierto por
  `localhost:9876`. En vez del complemento oficial (repositorio de extensiones
  lab.blender.org, no instalado aquí) se usa el puente del proyecto:
  `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --python tools/blender/mcp_bridge.py`
  (abre Blender y escucha solo en 127.0.0.1 mientras la ventana siga abierta).
  Las variantes `_for_cli` necesitan además la variable de entorno
  `BLENDER_PATH` con la ruta de `blender.exe` (y reiniciar la app). Sin MCP,
  los scripts se ejecutan con la línea de comandos de arriba.
- Trucos: usar rutas absolutas (`os.path.abspath`) para las salidas; el
  personaje mira a +Y en Blender (= −Z en Godot), los de Mixamo a −Y; el
  albedo horneado sale oscuro (se compensa con `brightness` en el shader);
  `--preview` en varios scripts renderiza una imagen para revisar antes de
  importar en Godot. La ejecución puede modificar `__pycache__/*.pyc`
  versionados: restaurarlos con `git checkout` si cambian.

### 4.2 Sculta (modelos por texto)

`assets/sculta/*.sculta` → `.\tools\build_sculta.ps1 <id>` →
`assets/custom/<id>.glb` (sustituye a la malla procedural del mismo id).
Hoy solo lo usan la base y sus aparatos; el pez y el Wraith de Sculta
(`gen_fish.ps1`, `gen_wraith.ps1`) ya no se ven en el juego: los animales salen
de `make_fauna.py`.
Los modelos complejos se generan con PowerShell (`gen_base_kit.ps1`) porque las macros de Sculta tienen un
límite de expansión. Notas: Z arriba, +Y = adelante de Godot (−Z); `scale()`
pivota en el origen (escalar antes de mover); los scripts generadores deben
ser **solo ASCII** (PowerShell 5.1 lee mal UTF-8 sin BOM). Ojo con los
decimales: `"$(...)"` los escribe con punto, pero `-join` usa la cultura de
Windows (coma en español) y Sculta lee `0,75` como dos números; formatea con
`.ToString([Globalization.CultureInfo]::InvariantCulture)` antes de unir.

### 4.3 Modelado procedural en GDScript

`AssetFactory` crea mallas con `SurfaceTool` (basalto, burbujas, piezas de
respaldo). Los animales ya **no** se hacen así, sino en Blender (4.1,
`make_fauna.py`). Solo especies que existen de verdad en Galápagos: catálogo en
`docs/galapagos_species.md`.

### 4.4 Datos del mundo y sonido

- `python tools/fetch_galapagos.py` (descarga costas de OSM, **pide permiso
  antes**) → `assets/data/galapagos.json`; `python tools/gen_world.py` →
  `world_sdf.bin`, `world_ids.bin`, `world.json`, `world_chart.png`.
- `python tools/gen_audio.py [nombres]` sintetiza todos los `.wav`.

### 4.5 Exportar / revisar mallas
`godot --headless --path . --script res://tools/export_models.gd` exporta los
modelos procedurales a `.obj` para editarlos fuera; `tools/check_glb.gd`
imprime materiales y límites de un glb.

---

## 5. Cómo probar (imprescindible)

`tools/run.ps1` lanza el juego y pasa las banderas al juego:

```powershell
.\tools\run.ps1                                   # jugar
.\tools\run.ps1 -Headless --quit=300 --log        # sin ventana: buscar errores
.\tools\run.ps1 --nomenu --nohelp --nomouse '--pos=-10,-6,0' '--look=0,-8' --swim --frames=600 --shot=C:/ruta/captura.png
```

Después de crear un script con `class_name` nuevo, registrar la clase:
`godot --headless --path . --import`. Para comprobar un script:
`godot --headless --path . --check-only -s scripts/x.gd`.

### Banderas de prueba (`main.gd`)
| Bandera | Qué hace |
|---|---|
| `--shot=RUTA --frames=N` | guarda una captura en el fotograma N y sale |
| `--quit=N`, `--log` | sale tras N fotogramas / imprime registro |
| `--nomenu --nohelp` | sin menú inicial ni ayuda |
| `--nomouse` | el ratón/teclado reales no afectan (capturas en movimiento) |
| `--pos=x,y,z --look=yaw,pitch` | posición y mirada (grados); la y se eleva sobre el terreno |
| `--vel=vx,vy,vz` | velocidad inicial del jugador (p. ej. probar saltos o brechas al salir del agua) |
| `--swim` / `--swimback` | mantener W / S pulsadas |
| `--hover` | congela la física del jugador (cámara fija) |
| `--watch` | reloj levantado |
| `--inv [--invtab=0\|1\|2] [--invsel=id]` | abre el inventario en esa pestaña (equipo, hábitat, enciclopedia), con esa ficha elegida (`suit`, `salema`...) |
| `--give` | 50 de cada material y alimento |
| `--dev`, `--fly` | abre el menú de desarrollo / empieza en modo vuelo |
| `--maskt=T [--maskon]` | mantener el gesto de quitarse (o ponerse) la máscara en T s |
| `--eatt=T`, `--wipet=T` | mantener el gesto de comer o el de limpiar el visor en T s (este, con `--surft=0.6 --wet=0.75`) |
| `--food=oyster\|ulva\|urchin\|lobster` | lo que la mano come con `--eatt` o al pulsar `quick_eat` (con `--give --health=60`: sano y sin hambre no come) |
| `--mask=0\|1\|2`, `--fov=N` | máscara equipada (Mk1–Mk3) / campo de visión, solo para esa ejecución |
| `--press=acción@T[-T2],...` | pulsa acciones en el segundo T (o las mantiene hasta T2) e imprime cada cambio de la máscara. También teclas por su nombre (`tab@2`) y gestos sueltos (`arms.grab@2`). Ej.: `--press=move_forward@0.5-7,toggle_mask@8.5`. Con `--headless --fixed-fps 30` y `--quit=N`, 14 s de juego tardan 8 |
| `--surft=T --wet=W` | mantener la animación de salir a la superficie en T s con agua W en la máscara |
| `--oxygen=N --health=N --hunger=N` | valores iniciales (`--oxygen=0` ahogándose) |
| `--time=H` | hora del día |
| `--tp` | cámara detrás del buzo (solo depuración) |
| `--anim=CLIP --animt=S --animpause --animd= --animyaw=` | ver un clip delante de la cámara |
| `--specimens=id,id [--dist=M]`, `--school=id`, `--sealife=tipo [--dist=M]` | animales de `assets/fauna` en fila, un cardumen delante, o la cámara junto a uno de los que deambulan |
| `--track=tipo [--which=N] [--beside=x,y,z]` | la vista sigue al más cercano (`sea_lion`, `penguin`, `damselfish`, `zayapa`, `iguana`, `wraith`…) e imprime a qué distancia y qué hace; `--which`, siempre al mismo; `--beside`, la cámara va a su lado (`"1,0.5,1;9:0.3,0.2,0.3;11:stay"`: más cerca desde el segundo 9 y quieta desde el 11). Con un cardumen (`rainbow_wrasse`, `barberfish`…) sigue al pez N del más cercano, y `--beside` va en ejes del mundo |
| `--mood=estado` | con `--track`: lo mantiene en ese estado (`feed`, `warn`, `skim`, `clean`…; el pingüino, `stand`, `preen`, `pant`, `doze`, `lie`, `shake`, `call`, `walk`, o lo manda a `home`, `ready` o `visit`) |
| `--shots_while=estado,...` | con `--track` y `--shot`: una captura cada dos fotogramas mientras hace eso (`leap`) |
| `--visit=tipo[,N] [--from=2.0] [--around=GRADOS]` | el buzo delante de la puerta del N-ésimo que vive en un hueco (`moray_green`, `octopus`, `spiny_lobster_red`…); `--from=3.0,0.6,4,9` lo acerca de 3 a 0,6 m entre los segundos 4 y 9 |
| `--fish=tipo[,N] [--fishdist=M]` | la cámara junto al N-ésimo cardumen de esa especie más cercano |
| `--forage=tipo[,N] [--forage_dist=M]` | pone al buzo donde alcanza la N-ésima comida de ese tipo (`sea_lettuce`, `edible_clam`, `green_urchin`, `slipper_lobster`) más cercana a `--pos`, mirándola; con `--press=interact@1`, la coge |
| `--scatter=S` | en el segundo S los peces creen que el buzo ha abierto algo de comer delante de él |
| `--quality=0..3` | calidad gráfica solo para esa ejecución (3 = Ultra) |
| `--near=malla [--near_dist=M] [--near_t=S]` | cámara delante del modelo con ese nombre más cercano a la salida (o a `--pos`), encuadrado según su tamaño (o a M metros); con `--near_t` lo busca en el segundo S, para lo que vive en una cueva, que tarda en poblarse |
| `--site=ID[,N] --at=x,y,z --to=x,y,z` | pone la cámara junto a la formación o la cueva N de ese diseño, en sus propias coordenadas (la primera galería corre hacia +x; y = 0 es el borde de la boca). Con `--exact --hover` |
| `--dive=far\|all\|sharks [--part=0/3] [--mortal]` | con `--site=cave_…`: un piloto (`tools/cave_pilot.gd`) nada con las teclas hasta el rincón más lejano y vuelve (`far`), recorre cada galería y sala (`all`) o sigue a cada tiburón en su ronda (`sharks`); imprime el aire gastado y dónde se atasca. Con `--headless --fixed-fps 30` va mucho más rápido que el tiempo real |
| `--gputime` | imprime `[Perf] gpu=… cpu=… scripts=… physics=… tris=… draws=…` (tiempos: media de 120 fotogramas antes de `--frames`; `scripts` es todo `_process` y las llamadas diferidas, de `process_frame` a `frame_pre_draw`, y `physics` el paso de física; triángulos y draw calls del último): mide el coste real de la GPU y de la lógica |
| `--spin=grados_s --drift=m_s --shots=F1,F2,...` | gira la vista y desliza la cámara (con `--hover`) y guarda `<shot>_F.png` en esos fotogramas: comprobar que nada parpadea ni desaparece al moverse (rayos de sol, LOD) |
| `--exact` | con `--pos`, respeta la y exacta (no la eleva sobre el terreno): cuevas, túneles |
| `--trace=N` | imprime `[Test] frame F pos (x, y, z)` cada N fotogramas: con `--swim`, comprobar que el buzo cruza una cueva sin chocar con muros invisibles (o que una pared sí lo para) |
| `--flora=PÁGINA [--flora_yaw=GRADOS] [--flora_dist=M]` | galería de toda la flora del fondo y de los recursos, 5 modelos por página con su id, material y tamaño natural (girados y a la distancia que pidas); la página 0 imprime `[Flora] id triángulos tamaño` |
| `--proto=id@x,z,yaw[,pitch[,escala]];...` | coloca formaciones de `assets/reef/rocks/` que aún no están en el mundo, con su colisión, apoyadas en el punto más bajo del suelo y quitando la flora y las rocas que tapan: probar bocetos en su sitio antes de añadirlos a `Seabed.FORMATIONS` |
| `--hitch=MS` | imprime cada fotograma más lento que MS (tras el arranque) con la posición del buzo y lo que tardó la cueva cercana: con `--drift` localizar tirones al cargar chunks o cuevas |
| `--fauna_check [--fauna_at=x,z]` | cuenta los pasos de la fauna que cruzan una cara de roca (un rayo desde donde estaba cada criatura, centro de banco y pez a 60 m un fotograma antes hasta donde está), con `--fauna_at` suelta antes tortugas, rayas, tiburones y bancos en ese punto; imprime `[Test] fauna: …` en `--frames`: debe dar 0 cruces (la costra de las cuevas cuenta aparte, como `cave`). También cuenta los pasos de pez en la arena (a menos de 0,3 m de ella) o fuera del agua (a menos de 0,2 m de la ola): deben quedar en un puñado (~0,01 % de los pasos). Vale con `--headless --fixed-fps 30` |
| `--life_check [--log] [--life_trace=RUTA]` | mira cada animal a menos de 60 m fotograma a fotograma, del hocico a la cola, y cuenta los pasos en que estuvo dentro del suelo, de roca, de coral, de otro animal o del buzo, y sus saltos: deben ser 0 (`fauna_test.gd`). De la ballena mira también las aletas (`fins()`). También dice cuánto tiempo pasó en cada estado. Con `--headless --fixed-fps 30 --time=H --quit=N` |
| `--solid_check` | de cada tipo de cosa de más de 35 cm a menos de 45 m, cuántas se pueden atravesar: ninguna rígida debe salir; sí las algas, las gorgonias y las ramitas |
| `--testbase [--inside]`, `--build`, `--wraith`, `--map`, `--menu=start\|pause\|settings`, `--outfit=a,b`, `--gallery`, `--hide=Nodo,...`, `--tour` | otras escenas de prueba |

Posiciones útiles: `-10,-6,0` arrecife bajo el agua; `-10,0,0` superficie;
`1010,0,380` con `--look=-107,..` y `--swim` llega a tierra (isla).

### Herramientas de comprobación
- `godot --headless --path . -s tools/check_seabed.gd [-- --radius=1 --cx=0 --cz=0]`:
  puebla los chunks alrededor como el juego y comprueba cada planta: la base
  debe tocar la superficie de la que crece (no flotar ni quedar enterrada),
  su cuerpo no debe empezar dentro de una roca ni atravesarla por un lado, y
  no puede estar metida en otra planta (las mismas pruebas que usa
  `WorldDecor` al colocarlas); tampoco vale que solo asomen las puntas ni que se
  vea lo que la sostiene. `--list=familia` dice dónde hay de una planta, animal
  o roca, para ir a verla con `--pos`. Imprime ms por chunk, las plantas por familia
  con sus fallos y por qué se descartaron sitios al colocar; falla con más
  de un 0,5 % de plantas mal puestas. Con `--map=salida.png` dibuja además
  una vista cenital de esos chunks (0,5 m por píxel): el fondo sombreado por
  la profundidad (claro en lo somero, oscuro en lo hondo, marrón la tierra
  firme), los hitos y las rocas oscuros y cada planta como un punto del color
  de su grupo (algas verde, palmas marinas oliva, corales naranja, esponjas
  morado, abanicos y coral negro rojo, anémonas rosa, erizos negro, costras y
  conchas blanco). Sirve para ver dónde se junta la vida y dónde queda la
  arena desnuda.
- `godot --headless --path . -s tools/check_caves.gd [-- --only=cave_gruta] [--every]`:
  trae cada cueva como el juego (con `--every`, las 25), la puebla y comprueba
  que un buzo cabe por el centro de cada galería, que desde cada punto hay
  camino a la salida, que ningún tiburón roza la roca, que lo que crece está
  bien sujeto y que el juego sabe quién está dentro y quién encima. Debe dar 0
  fallos. Por diseños en paralelo tarda menos de un minuto.
- `godot --headless --path . -s tools/check_food.gd -- --zone=start|site|coasts|slopes|deep`
  (o `--at=x,z`): a qué distancia queda la comida más cercana desde muchos puntos
  del fondo, cuánta hay por chunk y si alguna está enterrada, en el aire o sin
  sitio para cogerla. Lo normal: 12–17 m de mediana y 0 mal puestas; falla con más
  de 25 m en las zonas someras. Las cinco zonas a la vez, 15 s.
- `godot --headless --path . -s tools/scout_caves.gd -- cave_id | --check`:
  busca dónde cabe una cueva bajo el fondo, o mide los puestos de
  `Caves.SITES` (roca sobre cada galería, borde nivelado, sin tocarse).
- `python tools/texture_imports.py`: importa comprimidos (VRAM) y con mipmaps
  los mapas horneados de rocas y flora, también las tarjetas de algas con alfa
  (normales en modo normal-map/RGTC) y borra la copia importada vieja; después
  `godot --headless --path . --import`.

### Trucos que ahorran tiempo
- Las capturas con ventana y movimiento necesitan `--nomouse`.
- Bajo el agua, usa `--frames=600` o más (antes el mundo no está asentado).
- Las poses que aplica un `SkeletonModifier3D` **no** se ven si lees los
  huesos en `_process`: compruébalas con capturas.
- Para ver una animación en el tiempo: varias capturas con `--frames`
  distintos y unirlas en una hoja con Pillow.
- Los avisos "ObjectDB instances were leaked at exit" y "BUG: Unreferenced
  static string" (al cortar una prueba) ya existían; no son errores nuevos. Busca `SCRIPT ERROR` / `Parse Error`.
- Los argumentos con comas se citan en PowerShell: `'--pos=x,y,z'`.
- Si algo sale quemado o de plástico bajo el agua, mira primero tres cosas en su
  shader: el brillo especular (la piedra mojada casi no brilla bajo el agua), las
  cáusticas (de cerca una sola banda llena la pantalla) y la linterna.
- Rendimiento de referencia (`--gputime`, GTX 1650 a 1080p, GPU / scripts en
  ms): salida 10,6 / 6,6; junto a la boca de la cueva del canal 10,7 / 10,0;
  dentro del pozo 12,8 / 9,0; en las salas 12–13 / 4–7; en las cámaras
  profundas, sin sol ni terreno, 6,4 / 7,1. El límite para 60 FPS es 16,6.
  En Ultra (`--quality=3`, lo que usa el usuario): salida 24–25,5 / 12; jardín de Camaño
  21–27 / 6; colonias de pingüinos 14–15 / 6–8; ladera de las iguanas 20,5; fumarolas
  con el Wraith 17,5.
  El tiempo de GPU cambia hasta 5 ms
  de una ejecución a otra con la misma escena: compara A/B alternando y
  repitiendo. Para desglosarlo por pasada (prepase de profundidad, sombras,
  opaco, transparente…) crea un `override.cfg` temporal en la raíz con
  `[debug]` y `settings/stdout/print_gpu_profile=true` (imprime
  `GPU PROFILE` cada segundo) y bórralo al acabar.

---

## 6. Flujo de trabajo recomendado para un cambio

1. Leer los scripts implicados (cabeceras `##` explican cada sistema).
2. Cambiar el script generador o el código (nunca los binarios generados).
3. `--check-only` / ejecución headless sin errores.
4. Capturas de la situación concreta (y de las vecinas: tierra, agua,
   superficie, base, muerte) y mirarlas de verdad.
5. Actualizar `README.md` / este documento si cambia cómo se usa algo.
6. Commit local en `main` con mensaje descriptivo. Preguntar antes del push.

## 7. Ideas pendientes (ya habladas con el usuario)
- Trepar a las rocas al salir del agua: los clips `swim_to_edge`, `climb`,
  `climb_up` ya están reconvertidos en `anims.glb` pero no se usan.
- Más especies del catálogo `docs/galapagos_species.md`: quedan 37 marinas
  (piqueros, cormorán, delfines, invertebrados...).
- Menú de vestuario (el sistema de ropa ya existe), pelo.
- Confirmar la licencia del cuerpo base antes de subir a GitHub.
