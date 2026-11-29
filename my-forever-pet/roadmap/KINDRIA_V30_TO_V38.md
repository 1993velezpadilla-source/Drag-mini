# Kindria — Roadmap de desarrollo V30.2–V38.0

Actualizado: 2026-11-29. Rama de trabajo: feature/kindria-v27-1-validation.
Plan vigente: conserva la numeración original con V38.0 como candidato final, incorporando las nuevas prioridades. [README.md](README.md) conserva la investigación y el historial técnico.

## Checkpoints

| Versión | Objetivo | Estado |
|---|---|---|
| V28.96–29.00 | Cierre de inteligencia táctica | Certificación automatizada aprobada |
| V29.x | Simulaciones adversariales integrales | Base aprobada; ampliar si hay riesgo concreto |
| V30.0 | Optimización y rendimiento inicial | APK aprobado |
| V30.1 | Hotfix de controles | APK aprobado y usuario confirmó funcionamiento |
| V30.2–30.x | Optimización final y rendimiento | Siguiente |
| V31.x | Balance de combate y dificultad | Pendiente |
| V32.x | Ponoko, progresión, entrenamiento, seis minijuegos y contenido | Pendiente |
| V33.x | Gráficos y animaciones | Pendiente |
| V34.x | Audio, efectos e interfaz | Pendiente |
| V35.x | Historia y experiencia completa | Pendiente |
| V36.x | Estabilidad, guardado y compatibilidad | Pendiente |
| V37.x | Release Candidate | Pendiente |
| V38.0 | Candidato a APK final | Pendiente |

Evidencia: [V29.0](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46188151006), [V30.0](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46188282601), [V30.1](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46196214430).
La aceptación del hotfix en Android no certifica FPS, batería, temperatura ni todos los escenarios físicos.

## Fases y criterios de salida

### V30.x — Optimización y rendimiento
- Medir frame pacing, P50/P95/P99, memoria, draw calls y CPU/GPU; registrar dispositivo, build, semilla y escena.
- Eliminar trabajo redundante y microtirones en cámara, actores, partículas y animaciones sin reducir calidad innecesariamente.
- Medir temperatura y batería en Android cuando haya acceso a datos físicos. No presentar resultados de CI como mediciones del teléfono.
- Preservar IA, turnos, RNG, PP y catálogo de 589 movimientos. Controles V30.1: primer tap muestra info, segundo ejecuta; hold + drag apunta en ocho direcciones; soltar no ejecuta; tap sobre Moxie no ejecuta.
- Salida: regresión funcional, evidencia de optimización y APK de prueba.

### V31.x — Balance
- Revisar daño, HP, PP, precisión, estados, recompensas, densidad y curva de dificultad; IA justa y legible.
- Mantener cuatro movimientos equipados, Strike gratuito separado y ocho direcciones.
- Ajustar con feedback de partidas reales antes de congelar valores.

### V32.x — Progresión y contenido
- Ponoko es Moxie oficial #001; otros 33 diseños son provisionales/backup, no roster oficial.
- XP, niveles y learnset inspirado en Bulbasaur adaptado al catálogo de Kindria; seleccionar cuatro movimientos aprendidos.
- Training simplificado: HP, Attack, Defense, Special Attack, Special Defense y Speed; asignación/redistribución y persistencia.
- Seis minijuegos completos, cada uno entrena su atributo específico. Pet Dash conserva su base existente. Confirmar nombres y asignaciones finales; no tratar propuestas como oficiales.
- Auditar inventario, orbs, seeds, berries, trampas, loot, misiones, comerciantes y reclutamiento; priorizar loop completo de demo sobre expansión.
- Salida: progresión y entrenamiento accesibles de principio a fin, seis minijuegos funcionales y APK.

### V33.x — Gráficos y animaciones
- Refinar Whisperwood/Enchanted Woods, Coral Depths y Starfall Isles: densidad, siluetas, legibilidad, agua y profundidad.
- Pixel art 2.5D, ocho direcciones, animaciones de caminar, atacar y reaccionar; no sustituir avatar por 3D fuera de Pet Dash.
- Auditar GLB, render real, presupuesto móvil y clipping.

### V34.x — Audio, efectos e interfaz
- Audio original, efectos sincronizados, feedback de daño/crit/miss y HUD portrait.
- Preservar controles aprobados, Aim, Bag, Strike configurable, PP, área segura y ergonomía; validar conflictos táctiles.

### V35.x — Historia y experiencia completa
- Tales of Kindria: introducción, llegada de Moxies al mundo humano, Lord Volnox (nombre sujeto a confirmación final), tutorial y diálogos.
- Virtual Pet: cuidado, interacción, personalización, habitaciones y conexión con aventura. No convertir el cuidado en requisito artificial para jugar.
- Integrar dungeon, arcade y mascota como experiencias complementarias.

### V36.x — Estabilidad y compatibilidad
- Persistencia, recuperación de partidas, migraciones, suspend/resume, gestión de memoria, compatibilidad Android ARM64 y portrait.
- Pruebas de sesiones largas, instalación, guardado y retorno al juego.

### V37.x — Release Candidate
- Regresión integral, revisión adversarial, pruebas físicas, rendimiento, accesibilidad y corrección de blockers.
- Preparar demo offline, tráiler y evidencias; no declarar certificación sin resultados.

### V38.0 — Candidato final
- APK firmado y verificable, commit de origen, checksum, regresiones aprobadas y aceptación física.
- Objetivo festival enero 2027: Ponoko, dungeons funcionales, progresión y los seis minijuegos completos, demo offline y tráiler. Fechas externas deben verificarse antes de tratarse como plazos oficiales.

## Alcance y workflow obligatorio
- Portrait solamente; single-player offline para la demo. Sin PvP playable, multiplayer, servidores o trading; a lo sumo indicador de PvP futuro no funcional.
- Sin stamina obligatoria en dungeons. Free-to-play con compras opcionales; nunca pay-to-win.
- Diseño, código, nombres y assets originales; referencias PMD no equivalen a copia de assets.
- Continuar desde HEAD real; elegir siguiente tarea de la fase activa, implementar, revisar adversarialmente, añadir regresiones, publicar commit, comprobar CI y corregir fallos. No merge/release ni cambios en otras ramas sin autorización.
- APK tras cada fase importante y hotfix relevante para feedback del usuario; no acumular cientos de cambios sin pruebas físicas.
- La numeración organiza las fases, no garantiza una cantidad de versiones ni una fecha. No ampliar a V50 por conveniencia; incorporar contenido dentro de fases acordadas.
