_[English version](../TUT000-INTRO.md)_

# Introducción a RAGE1

El objetivo principal de RAGE1 es que puedas desarrollar un juego escribiendo
el menor código posible.  Todos sabemos que escribir código es divertido,
pero es mucho menos divertido escribir el mismo código una y otra vez.  Esta
fue la razón principal para desarrollar el motor: empecé a escribir un juego,
y entonces me di cuenta de que podía escribir varios juegos con mecánicas
parecidas pero con historias y argumentos distintos, así que decidí sacar
todo el código común a RAGE1.

El motor está escrito en C, con algunas partes concretas en ensamblador.
Tú también puedes desarrollar tu juego en C o en ASM: el motor reconoce los
dos tipos de fichero y los compila correctamente; solo tienes que ponerlos
en los sitios adecuados.

Para optimizar mejor, el motor no está organizado como una librería, sino
como un cuerpo de código que se compila entero junto con tu juego, y que se
configura a sí mismo con los parámetros de tu juego.  Incluye varias
herramientas y Makefiles que procesan los ficheros de datos de tu juego y
generan el código C y los ficheros de configuración adecuados para el motor,
de forma que el resultado final es tu juego totalmente optimizado.

Los componentes principales de un juego RAGE1 son:

- El motor RAGE1: está formado por varias carpetas de código, herramientas
  y Makefiles de build que te permiten compilar y ejecutar tu juego con solo
  teclear `make build && make run`

- Los recursos de tu juego (assets): son todos los elementos de
  personalización que forman tu juego: tiles gráficos, sprites de los
  enemigos, gráficos del héroe, el mapa del juego, las reglas de
  comportamiento y la configuración general del juego

- El código propio de tu juego: el motor tiene varios hooks en puntos clave
  del juego (p. ej.  la pantalla de menú, la introducción, el bucle del
  juego, las pantallas de game over y de final, etc.) que llaman al código
  que necesites ejecutar en esos puntos

Así pues, un juego RAGE1 consiste principalmente en dos directorios:
`game_data` y `game_src`.  Esos directorios contienen los elementos
mencionados arriba (recursos y código).

El tercer componente (el motor RAGE1) se usa directamente desde su
repositorio GIT: clonas el repositorio, creas tu juego con `make new-game`,
y ya está listo para compilar.  Cada juego tiene su propia copia de RAGE1
como submódulo de git, de forma que el juego fija la versión de RAGE1 con la
que se compila.

## Máquinas de destino

RAGE1 genera juegos para estas máquinas:

- El ZX Spectrum 48K (`PLATFORM zx48` en la configuración del juego)

- El ZX Spectrum 128K (`PLATFORM zx128`): los bancos de memoria extra se
  usan para datos del juego, código del juego y música

- El Amstrad CPC 464 (`PLATFORM cpc464`, que también arranca en un CPC 6128)
  y el CPC 6128 (`PLATFORM cpc6128`, que usa los bancos de memoria extra
  igual que el Spectrum 128K)

El motor, los ficheros de datos del juego y la mayor parte del código del
juego son los mismos para todas ellas.  Lo que cambia de una máquina a otra
(p. ej. el modo gráfico y los colores del CPC) va en un pequeño directorio
por plataforma dentro del juego, que el build copia encima de los ficheros
comunes.  En este tutorial primero compilaremos nuestro juego para el
Spectrum 48K, después lo pasaremos al Spectrum 128K, y por último lo
portaremos al CPC (capítulo 17).  El parámetro `PLATFORM` se explica en
[DATAGEN.md](../../design/DATAGEN.md) (sección "GAME_CONFIG data"), y los builds
para CPC en [USAGE-OVERVIEW.md](../../design/USAGE-OVERVIEW.md) (sección "Building
for the Amstrad CPC").

## Librerías de sprites: JSP y SP1

Los sprites y los tiles de fondo los dibuja una librería de sprites.  RAGE1
puede usar dos, que se eligen con el parámetro `GFX_BACKEND` de la
configuración del juego:

- **JSP** ([JSP Sprite Library](https://github.com/jorgegv/jsp)), mi propia
  librería, que usa los mismos algoritmos que SP1 pero con tablas mucho más
  pequeñas (6.080 bytes frente a los 11.795 de SP1 en el ZX), así que tu
  juego tiene más memoria libre.  Funciona tanto en el ZX Spectrum como en
  el Amstrad CPC, así que un juego con JSP se puede portar al CPC.  Esta es
  la librería que se usa en este tutorial: nuestro juego pone
  `GFX_BACKEND JSP` en su configuración.

- **SP1**, la estupenda librería de sprites de Alvin Albrecht que viene con
  z88dk, y sobre la que se construyó RAGE1 originalmente.  Es solo para ZX
  Spectrum.  Un juego de ZX que no pone `GFX_BACKEND` usa SP1.  Puede que
  quieras elegirla si tu juego solo va a funcionar en el Spectrum y ya
  conoces SP1, o si estás trabajando en un juego existente con SP1; pero
  tendrás menos memoria libre y no podrás portarlo al CPC.

Consulta `GFX_BACKEND` en [DATAGEN.md](../../design/DATAGEN.md) (sección
"GAME_CONFIG data") para el parámetro, la [comparación de JSP con
SP1](https://github.com/jorgegv/jsp/blob/main/doc/SP1-COMPARISON.md) para
las diferencias entre las dos librerías, y la [documentación de
SP1](https://github.com/z88dk/z88dk/wiki/LIBRARY-SP1-Software-Sprites-(sp1.h))
en la wiki de z88dk.
