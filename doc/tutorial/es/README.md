_[English version](../README.md)_

# Tutorial de desarrollo de juegos con RAGE1

Este documento es una guía para desarrollar juegos con el motor RAGE1.  RAGE1
significa Retro Adventure Game Engine, release 1: es un kit de desarrollo de
juegos de aventuras para la familia de ordenadores ZX Spectrum (modelos 48K y
128K) y para el Amstrad CPC (CPC 464 y CPC 6128).

El objetivo general de RAGE1 es que puedas centrarte en el diseño de tu
juego sin escribir más código del estrictamente necesario: la mecánica de
juego, los puzles, las reglas del juego, las introducciones, las acciones
especiales, las secuencias de inicio y de final, los sprites del héroe y de
los enemigos, los gráficos de fondo...  estas son las cosas que hacen único
a tu juego y de las que deberías preocuparte, y dejar que el motor haga el
trabajo aburrido por ti (mover al héroe y a los enemigos, comprobar
condiciones, etc.)

En espíritu, RAGE1 se parece a SCUMM, el motor de aventuras gráficas de
LucasArts (que hoy se ejecuta con ScummVM): es un motor de configuración y
de scripting.  Describes las pantallas, los objetos, las condiciones y la
lógica de tu juego en ficheros de datos, y cuando el motor no basta, lo
amplías fácilmente con tu propio código, en C o en ASM.

Los usuarios de este tutorial deberían saber manejar un editor de texto (p.
ej.  Notepad, Vim, Emacs :-P ) y un editor de imágenes que pueda exportar
en formato PNG (p. ej.  Gimp, MSPaint).  También deberían estar algo
familiarizados con ejecutar comandos en la línea de comandos, pero no hace
falta ninguna experiencia con compiladores.

Este documento recorre en detalle la creación de un juego completo con
RAGE1, paso a paso, desde las primeras fases de diseño hasta el juego
terminado.  El juego es `games/tutorial` en el repositorio de RAGE1, así que
puedes compilarlo y mirar sus ficheros en cualquier momento; sus gráficos
vienen de **Famargon**, mi pequeño juego familiar para Spectrum.  Primero lo
compilamos para el ZX Spectrum 48K, después lo pasamos al Spectrum 128K y
por último lo portamos al Amstrad CPC.  Los sprites se dibujan con la
librería de sprites JSP.

Mi objetivo principal es dar una idea general del proceso de desarrollo de
un juego con RAGE1.  Los capítulos cuentan la historia del juego y enlazan
con los documentos de referencia (p. ej. [DATAGEN](../../DATAGEN.md),
[USAGE-OVERVIEW](../../USAGE-OVERVIEW.md) y [RECIPES](../../RECIPES.md))
para todos los detalles.

Cualquier comentario, añadido, corrección o lo que quieras aportar a este
documento será muy bienvenido.  Puedes escribirme a
[`zx@jogv.es`](mailto:zx@jogv.es) o abrir un Pull Request en GitHub (¡mejor
esto último!)

Índice del tutorial (en construcción):

0. [Introducción a RAGE1](TUT000-INTRO.md)

1. [Comprobar que los requisitos de RAGE1 están instalados y funcionan](TUT010-REQUIREMENTS.md)

2. [Crear el esqueleto del juego](TUT020-SKELETON.md)

3. [Historia y objetivos del juego](TUT030-STORY.md) _[Pendiente]_

4. [Diseñar el héroe](TUT040-HERO.md) _[Pendiente]_

5. [Diseñar las pantallas](TUT050-SCREENS.md) _[Pendiente]_

6. [Crear los decorados](TUT060-BTILES.md) _[Pendiente]_

7. [Diseñar el mapa y moverse entre pantallas](TUT070-MAP.md) _[Pendiente]_

8. [Añadir algunos enemigos](TUT080-ENEMIES.md) _[Pendiente]_

9. [Añadir objetos y gestionar el inventario](TUT090-INVENTORY.md) _[Pendiente]_

10. [Añadir las reglas del juego](TUT100-RULES.md) _[Pendiente]_

11. [Implementar funciones especiales del juego](TUT110-FUNCTIONS.md) _[Pendiente]_

12. [Añadir efectos de sonido](TUT120-SOUND.md) _[Pendiente]_

13. [Compilar para 128K](TUT130-BUILD128.md) _[Pendiente]_

14. [Añadir música en 128K](TUT140-MUSIC128.md) _[Pendiente]_

15. [Usar bancos de memoria extra para los datos del juego](TUT150-DATASETS.md) _[Pendiente]_

16. [Usar bancos de memoria extra para el código del juego](TUT160-CODESETS.md) _[Pendiente]_

17. [Portar el juego al Amstrad CPC](TUT170-CPC.md) _[Pendiente]_

_AVISO: este tutorial está en construcción, así que puedes encontrarte
enlaces rotos y secciones todavía sin escribir.  Este aviso se quitará
cuando el tutorial esté terminado._

**Nota para usuarios de Windows:** mi entorno principal de desarrollo de
RAGE1 es Linux, así que este tutorial muestra cómo se hacen las cosas en
Linux.  La forma más fácil de seguirlo en Windows es la imagen Docker de
RAGE1 (ver el [capítulo 1](TUT010-REQUIREMENTS.md)), que lleva dentro toda
la toolchain.
