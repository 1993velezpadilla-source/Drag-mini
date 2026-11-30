# Kindria — Roadmap de desarrollo V30.2–V38.0

Actualizado: 2026-11-29. Rama de trabajo: feature/kindria-v27-1-validation.
Plan vigente: conserva la numeración original con V38.0 como candidato final, incorporando las nuevas prioridades. [README.md](README.md) conserva la investigación y el historial técnico.

## Prioridad P0 — Demo de enero 2027: Whisperwood / Woods exclusivamente

Decisión explícita del usuario (2026-11-30): la demo de competición de Latinoamérica tendrá **un único dungeon jugable: Whisperwood (Woods / Enchanted Woods)**. Concentrar el presupuesto artístico y técnico en llevar ese bosque al máximo nivel; no dividirlo entre biomas. El nombre oficial del evento y su fecha límite exacta deben verificarse antes de la entrega; enero de 2027 es el objetivo de trabajo comunicado por el usuario.

- Mantener el dungeon procedural, combate por turnos, Moxies pixel art 2.5D y formato Android portrait. Preservar la base de los otros biomas y los 589 movimientos: no eliminar contenido fuente ni cambiar reglas de combate.
- A25 y siguientes: revisar los 23 ataques Fire en Whisperwood, con iluminación localizada, hojas y hierba que reaccionan al ataque, agua/espuma/ondas en zonas húmedas, brasas, polvo, sombras, audio espacial y disipación legible. Revisar cada efecto de lanzamiento y resultado confirmado; distinguir fallos, golpes y estados. Reacciones cosméticas transitorias, no inventar daño ni modificar colisiones.
- Continuar por familias de movimientos priorizando los que el jugador puede usar o encontrar en la demo; todos los movimientos del catálogo siguen disponibles para regresión y futura expansión. No declarar aprobación artística por CI.
- Implementar sistemas reactivos reutilizables, con perfiles de material y entorno desacoplados del layout procedural. Los futuros dungeons de agua, lava y otros biomas reutilizarán el núcleo; cada uno necesitará su propia composición, materiales, sonido y validación, no un simple cambio de imagen de fondo.
- Preservar las prioridades ya decididas para la demo offline: Ponoko, progresión y los seis minijuegos de entrenamiento; no añadir PvP jugable ni stamina. No extender el alcance a otro dungeon.
- Gate de entrega: recorrido completo de Woods, interacción audiovisual reconocible por ataque, HUD/touch, estabilidad, rendimiento físico Android, guardado y APK reproducible desde SHA. Revisar evidencia visual y auditiva antes de aprobar. El objetivo es una experiencia breve y sobresaliente, no la cantidad de mapas.

Coral Depths, Starfall Isles, futuros lava/agua y el pulido específico de sus reacciones quedan **POST-DEMO**, salvo regresiones compartidas necesarias para no romper la base existente. Esta prioridad sustituye toda instrucción histórica de exigir revisión artística simultánea en tres biomas para la demo. No se ha cambiado todavía el selector ni el contenido jugable del APK.

## Prioridad activa — Kindria Combat VFX Remaster

La remasterización de efectos de combate precede la siguiente optimización genérica V30.x. Los Moxies conservan su arte pixel 2.5D; los movimientos migrados usan geometría 3D generada y animada en tiempo real, sin texturas de ataque.

### V30.11 — catálogo completo en VFX 3D (revisión visual 5)

589/589 IDs y 18 familias implementados: seis referencias conservadas, doce coreografías hero adicionales y 571 recetas semánticas con 37 formas y materiales por familia. Impactos por intento confirmado, golpes múltiples, fallos/bloqueos, retirada de casts y feedback de daño/derrota integrados con geometría. El catálogo y las reglas de combate no cambian.

Validación local: auditoría 3D completa 47,120/0; regresión de combate 338,022/0; cuatro escenarios de reloj/reacción sin fallos; 1,178 capturas reales para los 589 movimientos. [Galería](combat-vfx/review-catalog-r5/index.html). La migración del render está implementada; la aceptación artística completa y el rendimiento físico Android siguen pendientes. CI y APK de esta revisión deben identificarse por su commit propio.

### Pasada adicional V30.10 — pulir los seis aprobados antes de continuar

El usuario aprobó visualmente la revisión V30.9 y pidió una ronda adicional sobre los mismos seis. V30.10 añade refracción y espuma separadas al agua, núcleo de combustión, ramificaciones eléctricas secundarias, hojas esculpidas, ruptura de roca al contacto y profundidad psíquica. Conserva límites de geometría y tiempos de combate. En esa revisión solo estaban migrados seis; la expansión completa posterior se registra en V30.11.

### Revisión visual V30.9 — sustituye el piloto rechazado

El usuario rechazó la apariencia genérica del piloto V30.8. La revisión reescribe la geometría y añade materiales específicos para fuego, agua, descargas y refracción psíquica. El usuario aceptó visualmente V30.9; las pruebas automatizadas no certifican calidad AAA. La pasada V30.10 se revisa por separado. [Alcance completo y criterios](combat-vfx/README.md). [Cola de los 589 movimientos](combat-vfx/catalog.json).

### Historial del piloto V30.8
- Flamethrower (`eos_053`): chorros tubulares en capas, lenguas de fuego y brasas.
- Water Gun (`eos_308`): tubo fluido, espuma, ondas de impacto y gotas facetadas.
- Thunderbolt (`eos_129`): rayos ramificados con chispas y destinos confirmados.
- Vine Whip (`eos_182`): látigos de malla con hojas y raíces de impacto.
- Rock Throw (`eos_028`): roca low-poly en arco, esquirlas y grietas de suelo.
- Confusion (`eos_234`): diamante psíquico, anillos orbitales y pulsos distorsionados.

El renderer comparte buffers de malla por familia, limita los vértices y toma la trayectoria, duración, fracción de impacto y resultados confirmados del evento de combate existente. Para estos seis ID se omiten las texturas animadas y partículas Sprite3D de ataque. Los demás movimientos permanecen en la ruta anterior hasta migrarse por familias visuales.

Reglas invariantes: catálogo de 589 movimientos, PP, poder, precisión, alcance, categorías, turnos, IA, ocho direcciones, ventanas de impacto, controles V30.1 y diseño portrait Android. El remaster solo consume resultados ya confirmados; una falla no crea un impacto confirmado.

Criterio Android: parser y auditoría en el motor de exportación Godot 4.4.1, APK ARM64 producido desde el mismo commit y verificado. Esa compilación no sustituye pruebas físicas de FPS, batería, temperatura o legibilidad en el teléfono.

Estado del piloto técnico V30.8: parser, auditoría, regresión y APK ARM64 aprobados en Godot 4.4.1 ([run 46309750553](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46309750553)); apariencia rechazada. V30.9: seis efectos reescritos, captura en la mazmorra real y regresión de ciclos completos; 583 movimientos aún pendientes de migración. Sin validación física Android ni aprobación artística.

## Checkpoints

| Versión | Objetivo | Estado |
|---|---|---|
| V28.96–29.00 | Cierre de inteligencia táctica | Certificación automatizada aprobada |
| V29.x | Simulaciones adversariales integrales | Base aprobada; ampliar si hay riesgo concreto |
| V30.0 | Optimización y rendimiento inicial | APK aprobado |
| V30.1 | Hotfix de controles | APK aprobado y usuario confirmó funcionamiento |
| V30.2–30.7 | Optimización y rendimiento | Publicadas; siguiente optimización genérica pausada por remaster de combate |
| V30.8 | Piloto técnico VFX 3D | CI/APK aprobados; arte rechazado por el usuario |
| V30.9 | Rediseño visual del remaster | Seis efectos aprobados visualmente; CI y APK aprobados; sin prueba física |
| V30.10 | Pasada adicional de los seis VFX | Publicada cfcb2b0; CI y APK aprobados; sin prueba física |
| V30.11 | Migración 3D de 589 movimientos / 18 familias | Implementada; auditoría 47,120/0; regresión 338,022/0; 1,178 capturas; revisión artística y prueba física pendientes |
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
