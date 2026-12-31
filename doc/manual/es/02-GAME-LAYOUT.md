_[English version](../02-GAME-LAYOUT.md)_

# De qué está hecho un juego

[Manual](README.md) · anterior: [Introducción](01-INTRODUCTION.md) · siguiente: [Los ficheros GDATA](03-GDATA-FILES.md)

Este capítulo muestra un juego RAGE1 desde arriba: qué piezas tiene, en qué ficheros están, cómo hace
un build un programa con ellas, y qué hace ese programa mientras juegas. Al final está el juego más
pequeño, fichero a fichero. Léelo antes de ir a los capítulos de cada parte.

## Lo que ves en la pantalla

Casi todo lo que hay en una pantalla de un juego es de uno de estos pocos tipos de piezas:

![Una pantalla del juego por defecto con el nombre de sus piezas](../img/02-pieces.png)

- Los **BTiles** son los gráficos que no se mueven: árboles, paredes, escaleras, y también los
  objetos y los corazones de las vidas. Su nombre viene de "big tile" (tile grande): cada uno es un
  rectángulo de *celdas*, los cuadrados de 8x8 píxeles en que se divide la pantalla.
- Los **sprites** son los gráficos que se mueven: el héroe, los enemigos y las balas.
- Una **pantalla** dice qué piezas hay en un lugar del juego, y dónde. El mismo árbol puede estar en
  muchas pantallas, muchas veces: el gráfico se guarda una sola vez.
- Una **hotzone** no se ve. Es un rectángulo de la pantalla, y las reglas pueden preguntar si el
  héroe está en ella.
- Las **reglas** tampoco están en la imagen, pero deciden lo que pasa: aquí, dos trozos del muro
  desaparecen cuando el héroe tiene todos los objetos.

## Las piezas y cómo encajan

Cada pieza tiene un nombre, y las demás la usan por ese nombre:

```
   GAME_CONFIG                          the machine, the areas of the screen,
     |                                  the sounds, the first screen...
     | first screen     | your functions
     v                  v
   SCREEN  Screen01   game_src/*.c      menu, intro, end of the game
     |
     |-- OBSTACLE, DECORATION, ITEM ... --->  BTILE   Tree01, Heart
     |-- ENEMY ---------------------------->  SPRITE  Ghost01
     |-- HERO: where it starts
     |-- HOTZONE  Stairs
     |
     ^
   RULE    in Screen01, if the hero is over Stairs, go to Screen02

   HERO    speed, lives, shots  ---------->  SPRITE  Jorge, Bullet01
                                ---------->  BTILE   Live
```

Se lee así: una pantalla pone un `OBSTACLE` con el BTile `Tree01`, un `ENEMY` con el sprite `Ghost01`
y una `HOTZONE` llamada `Stairs`; una regla de esa pantalla dice qué pasa en `Stairs`. No hay un mapa
del juego en ninguna parte: las pantallas están unidas por las reglas que llevan al héroe de una a
otra, así que se pueden unir de cualquier manera.

| Pieza | Qué dice | Cuántas | Capítulo |
|---|---|---|---|
| `GAME_CONFIG` | la máquina, las zonas de la pantalla, los sonidos, la música, tus funciones | una | [04](04-GAME-CONFIG.md) |
| `BTILE` | un gráfico que no se mueve | tantas como quepan en la memoria | [05](05-BTILES.md) |
| `SPRITE` | un gráfico que se mueve, con sus frames | tantas como quepan en la memoria | [06](06-SPRITES.md) |
| `SCREEN` | lo que hay en un lugar del juego | una o más | [07](07-SCREENS.md), [09](09-ENEMIES.md), [10](10-ITEMS.md) |
| `HERO` | cómo se mueve el héroe, sus vidas y sus disparos | una | [08](08-HERO.md) |
| `RULE` | la lógica del juego | ninguna, o muchas | [11](11-RULES.md) |
| Funciones C | el menú, la intro, y lo que las reglas no pueden hacer | ninguna, o muchas | [12](12-GAME-FUNCTIONS.md) |

## Los directorios

Un juego tiene dos directorios: `game_data/` para los datos y `game_src/` para el código.

```
mygame/
    Makefile                    two lines; made by "make new-game"
    game_data/
        game_config/            the configuration of the game      (.gdata)
        btiles/                 the BTiles                         (.gdata)
        sprites/                the sprites                        (.gdata)
        map/                    the screens                        (.gdata)
        heroes/                 the hero                           (.gdata)
        flow/                   the rules                          (.gdata)
        patches/                changes to things defined above    (.gdata)
            game_config/  btiles/  sprites/  map/  heroes/  flow/
        png/                    images, fonts, loading screens
        music/                  songs and sound effects
    game_src/                   your code                          (.c, .asm, .h)
        codeset_0/  ...         code that goes in a memory bank
        sub_<name>/  ...        code that runs once, at load time
    zx128/                      only for that machine: an overlay
        game_data/  ...
        game_src/  ...
    rage1/                      the engine: do not touch it
```

Un juego siempre tiene ficheros en los cinco primeros: una configuración, un héroe, y al menos un
BTile, un sprite y una pantalla. Los demás existen cuando el juego los necesita.

### `game_data/`

- **Los seis directorios de ficheros `.gdata`** (`game_config`, `btiles`, `sprites`, `map`, `heroes`,
  `flow`) son los que lee el build, en este orden. Lee todos los ficheros que hay en ellos cuyo
  nombre termina en `.gdata`, y *solo* esos: un fichero en otro directorio, o en un directorio dentro
  de uno de estos, no se lee, y ningún mensaje te avisa.
- Los nombres de los ficheros los eliges tú. Un fichero por cada pantalla, por cada sprite y por cada
  grupo de BTiles es una buena forma: encuentras las cosas enseguida.
- **`patches/`** tiene dentro los mismos seis directorios. Se leen después de los otros, para cambiar
  cosas que ya están definidas o añadirles algo. Ver
  [Parches](03-GDATA-FILES.md#parches-cambiar-lo-que-ya-está-definido).
- **`png/` y `music/`** son solo una costumbre. Vale cualquier directorio, porque los ficheros
  `.gdata` dicen dónde está cada imagen y cada canción, con su ruta desde el directorio del juego:
  `FILE=game_data/png/hero.png`.

### `game_src/`

- El build compila todos los ficheros `.c` y `.asm` que están directamente en `game_src/`. No hay
  ninguna lista de ficheros que mantener.
- `game_src/codeset_0/`, `codeset_1/`... tienen funciones que van a un banco de memoria en una
  máquina de 128K. Ver [Memoria](16-MEMORY.md).
- `game_src/sub_<nombre>/` tiene las fuentes de un SUB, código que se ejecuta una vez mientras carga
  el juego. Ver también [Memoria](16-MEMORY.md).

### Los directorios de una máquina

`zx48/`, `zx128/`, `cpc464/` y `cpc6128/`, al lado de `game_data/`, son *overlays*: ficheros que
sustituyen a los del juego, o se añaden a ellos, solo cuando se compila para esa máquina. Así un mismo
juego puede estar en el ZX y en el CPC, y solo se escriben dos veces las diferencias. Ver [Ficheros
para una sola máquina](03-GDATA-FILES.md#ficheros-para-una-sola-máquina-overlays).

## De los ficheros a la cinta

Esto es lo que hace `make build`:

```
  game_data/, game_src/
        |
        |  1. copy them to build/, and the overlay of the machine over them
        v
  build/game_data/*.gdata  +  PNG images
        |
        |  2. DATAGEN reads them, checks them and writes C code
        v
  build/generated/game_data.c ...   +   your code   +   the engine
        |
        |  3. compile and link; on a 128K machine, pack the banks
        v
  4. a loader and the tape or disc:   game-zx48.tap
```

Conviene saber tres cosas:

- **`build/` está dentro del directorio de RAGE1** (`rage1/build/` en tu juego). Por eso los errores
  nombran ficheros como `build/game_data/map/Hall.gdata`: es la copia de tu
  `game_data/map/Hall.gdata`. Corrige el tuyo: la copia se vuelve a hacer en cada build.
- **Tus errores en los datos paran el build en el paso 2**, en los primeros segundos, con un mensaje
  que dice qué está mal. Ver [Cuando datagen encuentra un
  error](03-GDATA-FILES.md#cuando-datagen-encuentra-un-error).
- **En el juego solo entra lo que usas.** Si ninguna pantalla tiene un objeto, el programa no lleva
  código para el inventario; si el héroe no dispara, no lo lleva para las balas. No tienes que activar
  estas cosas: DATAGEN ve lo que usan tus ficheros. Un juego solo paga en memoria lo que tiene.

El resto sobre los builds está en [Compilar, ejecutar y depurar](18-BUILDING.md).

## Cómo funciona el juego

Cuando el programa arranca, prepara la máquina y después repite esto para siempre:

```
          start
            |
        USER_INIT                 once
            |
   +------> MENU                  your screen: controls, options...
   |        |
   |      INTRO                   your screen: the story, instructions
   |        |
   |    USER_GAME_INIT            at the start of each game
   |        |
   |    +-> GAME LOOP ---+        the game itself; 50 times a second, if there is time
   |    |        |       |
   |    +--------+       |
   |                     |
   |     no lives left   |   a rule did END_OF_GAME
   |          |          |          |
   |      GAME_OVER      |      GAME_END
   |          |                     |
   +----------+---------------------+
```

Los nombres en mayúsculas, salvo el bucle del juego (`GAME LOOP`), son funciones que escribes en C y
que das al motor en la configuración:

```
	GAME_FUNCTION	TYPE=MENU	NAME=my_menu_screen
	GAME_FUNCTION	TYPE=GAME_OVER	NAME=my_game_over_screen
```

| ![El menú del juego por defecto](../img/zx-default-menu.png) | ![Su intro](../img/zx-default-intro.png) | ![Su pantalla de fin de partida](../img/zx-default-gameover.png) | ![Su pantalla final](../img/zx-default-win.png) |
|:---:|:---:|:---:|:---:|
| `MENU` | `INTRO` | `GAME_OVER` | `GAME_END` |

Ninguna es obligatoria. Sin `MENU` ni `INTRO` el programa entra directamente en el juego, que se
maneja con el teclado; sin `GAME_OVER` ni `GAME_END`, vuelve al menú cuando termina la partida.
Cuando empieza otra partida todo está como al principio: vidas, objetos, puertas y enemigos. No tienes
que escribir ningún código para eso.

Las funciones, y lo que pueden llamar, están en [Tu propio código](12-GAME-FUNCTIONS.md).

### Qué hace el motor en cada vuelta del bucle del juego

Una vuelta del bucle es un paso de todo lo que ocurre en el juego. El orden es siempre el mismo:

1. Actualiza los relojes, si alguna regla usa el tiempo.
2. Si el jugador pulsa la tecla de pausa (Y), espera hasta que se pulse otra vez.
3. Ejecuta las reglas de la pantalla actual (`WHEN GAME_LOOP`). Si una de ellas lleva al héroe a otra
   pantalla: ejecuta las reglas `EXIT_SCREEN` de la vieja, cambia a la nueva (en una máquina de 128K,
   descomprime su dataset si no es el actual), y ejecuta las reglas `ENTER_SCREEN` de la nueva.
4. Mueve a los enemigos.
5. Mueve las balas.
6. Lee el teclado o el joystick.
7. Mueve al héroe. Después mira qué toca: los objetos y los crumbs, que recoge, y los BTiles que hacen
   daño. Si el jugador dispara, añade una bala.
8. Busca colisiones: el héroe con los enemigos, las balas con los enemigos.
9. Ejecuta las reglas de los *eventos* de esta vuelta: se ha dado a un enemigo, el héroe ha muerto, se
   ha cogido un objeto... Son las reglas de la pantalla especial `__EVENTS__`, que funcionan en todas
   las pantallas.
10. Llama a tu función `USER_GAME_LOOP`, si la hay.
11. Vuelve a dibujar lo que ha cambiado, toca los efectos de sonido que están esperando, y anima los
    BTiles que tienen frames.
12. Lo envía todo a la pantalla, y espera al siguiente *frame*: el 1/50 de segundo que tarda el
    televisor en dibujar la pantalla una vez.

Algunas consecuencias que notarás:

- **Las reglas van antes que el movimiento.** Cuando una regla comprueba si el héroe está sobre una
  hotzone, ve la posición de la vuelta anterior.
- **Tu función `USER_GAME_LOOP` se ejecuta en cada vuelta.** Si es lenta, todo el juego es lento.
- **Si una vuelta tarda más de 1/50 de segundo**, la siguiente empieza enseguida, y el juego va más
  despacio pero no se para. Ocurre con muchos sprites, o con sprites grandes.
- **La música no depende del bucle.** Lleva su propio tiempo, 50 veces por segundo.

### Qué es tuyo y qué es del motor

| Tú escribes | El motor hace |
|---|---|
| Los gráficos, y sus frames | Los dibuja, con el fondo detrás de los sprites |
| Dónde está cada cosa en cada pantalla | Dibuja la pantalla cuando entra el héroe |
| Cómo se mueve un enemigo: entre qué puntos, a qué velocidad | Lo mueve, lo anima, y le da la vuelta en los extremos |
| Lo rápido que es el héroe, cuántas vidas tiene | Lee las teclas, mueve al héroe, lo para en los obstáculos |
| Qué cosas son objetos, y su gráfico | Deja que el héroe los coja, y muestra el inventario |
| Qué tiene que pasar, y cuándo, en reglas | Comprueba las reglas en cada vuelta y hace sus acciones |
| El menú, la intro, el final | Los llama en su momento |
| Qué efecto va con cada sonido | Lo toca |

## El juego más pequeño, fichero a fichero

`games/minimal` es un juego completo: un héroe que camina y dispara en una sola pantalla con un
corazón. Es también lo que te da `make new-game`. Tiene siete ficheros:

```
game_data/game_config/Game.gdata        the configuration
game_data/btiles/Live.gdata             a BTile: the heart
game_data/sprites/Hero.gdata            a sprite: the hero
game_data/sprites/Bullet01.gdata        a sprite: the bullet
game_data/map/Screen01.gdata            the screen
game_data/heroes/Hero01.gdata           the hero
game_src/menu.c                         the menu
```

![El juego mínimo](../img/zx-minimal.png)

**`game_config/Game.gdata`**: un juego para el ZX Spectrum 48K que empieza en `Screen01`, con tinta
cian sobre papel negro donde no hay nada más dibujado. Las líneas `*_AREA` dividen la pantalla, en
filas y columnas. El fichero tiene también una línea `SOUND` por cada efecto. (`FILE=menu.c` es solo
una nota para ti: el build compila todos los ficheros de `game_src/`.)

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	zx48
	SCREEN		INITIAL=Screen01
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	...
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen FILE=menu.c
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
	...
END_GAME_CONFIG
```

**`btiles/Live.gdata`**: un BTile de una celda, llamado `Live`. `##` es un píxel con tinta, `..` uno
sin ella. `ATTR` da los colores de la celda.

```
BEGIN_BTILE
	NAME	Live
	ROWS	1
	COLS	1

	PIXELS	..####..####....
	PIXELS	##############..
	PIXELS	##############..
	PIXELS	##############..
	PIXELS	..##########....
	PIXELS	....######......
	PIXELS	......##........
	PIXELS	................

	ATTR	INK_RED | PAPER_BLACK | BRIGHT
END_BTILE
```

**`sprites/Hero.gdata`**: el héroe, de 2x2 celdas y 8 frames, dos para cada dirección. `PIXELS`
dibuja los frames, y `MASK` dice dónde se ve el fondo. `SEQUENCE` da un nombre a cada pareja de
frames.

```
BEGIN_SPRITE
	NAME	Hero
	ROWS	2
	COLS	2
	FRAMES	8

	PIXELS	............########............
	PIXELS	..........##........##..........
	...
	MASK	############........############
	MASK	##########............##########
	...
	SEQUENCE	NAME=WalkUp	FRAMES=0,1
	SEQUENCE	NAME=WalkDown	FRAMES=2,3
	SEQUENCE	NAME=WalkLeft	FRAMES=4,5
	SEQUENCE	NAME=WalkRight	FRAMES=6,7
END_SPRITE
```

`sprites/Bullet01.gdata` es igual, con una celda y un frame.

**`heroes/Hero01.gdata`**: cómo es el héroe. Usa, por sus nombres, el sprite `Hero` y sus secuencias,
el sprite `Bullet01` para los disparos, y el BTile `Live` para mostrar las vidas.

```
BEGIN_HERO
	NAME		Hero
	SPRITE		Hero
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	ANIMATION_DELAY	3
	HSTEP		2
	VSTEP		2
	LIVES		NUM_LIVES=3 BTILE=Live
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3
END_HERO
```

**`map/Screen01.gdata`**: la única pantalla, con el héroe a 20 píxeles del borde de arriba y del de la
izquierda, y un decorado: el corazón, en la fila 16 y la columna 18. `DATASET` dice dónde se guarda la
pantalla en una máquina de 128K, y en esta no cambia nada.

```
BEGIN_SCREEN
	NAME		Screen01
	DATASET		0

	HERO		STARTUP_XPOS=20 STARTUP_YPOS=20
	DECORATION	NAME=Test BTILE=Live ROW=16 COL=18
END_SCREEN
```

**`game_src/menu.c`**: un menú que no muestra nada. Elige el teclado y vuelve, así que el juego
empieza enseguida.

```c
#include <rage1/controller.h>
#include <rage1/game_state.h>

void my_menu_screen(void) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
}
```

A esto le añades lo tuyo: otro `BEGIN_SCREEN` con otro nombre, una regla para ir a él, un enemigo, un
objeto. `minimal` no tiene enemigos ni reglas, así que nadie puede ganar ni perder: el héroe camina
para siempre.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| Un fichero nuevo no cambia nada en el juego | No está en uno de los seis directorios, está en un directorio dentro de ellos, o su nombre no termina en `.gdata` | Muévelo o cámbiale el nombre |
| Corriges un fichero y el error sigue ahí | Has corregido la copia que hay en `rage1/build/` | Corrige el de tu `game_data/` |
| El compilador o el enlazador dice que una función tuya no existe | Su fichero está en un directorio dentro de `game_src/` que no es el de uno de los codesets que usa el juego | Ponlo en `game_src/` |

## Ver también

- `games/minimal` y `games/default`
- [Los ficheros GDATA](03-GDATA-FILES.md): cómo se escriben todos estos ficheros
- [Compilar, ejecutar y depurar](18-BUILDING.md)
- El [tutorial](../../tutorial/es/README.md), que parte de `minimal` y lo hace crecer
