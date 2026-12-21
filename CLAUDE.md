# Instrucciones para asistentes de IA

Lee primero **`docs/HANDOFF.md`** (corto: estado actual, comandos y trampas).
Después consulta en **`docs/DEVELOPMENT.md`** solo las secciones que necesites
(`grep -n "^##"` da el índice): explica la arquitectura, las
herramientas (Godot 4.7.2, Blender 5.3 por línea de comandos, Sculta, Python),
cómo se crean modelos/texturas/animaciones/sonidos y cómo probar con
`tools/run.ps1` y capturas.

Reglas resumidas:
- Responde al usuario en **español**; el código y sus comentarios, en inglés.
- Primera persona realista (cuerpo animado con Mixamo + gestos IK en
  `scripts/diver_arms.gd`); la tercera persona no está en los planes.
- Todo recurso se genera con un script de `tools/`: cambia el script, no el
  binario generado.
- Prueba cada cambio (headless sin `SCRIPT ERROR` + capturas que mires de
  verdad) y haz **commit local** en `main`: el usuario juega el último commit.
- **No hagas push** a GitHub sin preguntar; el cuerpo base del personaje no
  tiene licencia confirmada. No subas los FBX de `animation/`.
- No mates todos los procesos de Godot; no descargues nada sin permiso; no
  edites `..\juego_jugar`.
