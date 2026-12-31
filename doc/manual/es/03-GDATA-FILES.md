_[English version](../03-GDATA-FILES.md)_

# Los ficheros GDATA

[Manual](README.md) · anterior: [De qué está hecho un juego](02-GAME-LAYOUT.md) · siguiente: [La configuración del juego](04-GAME-CONFIG.md)

Un juego RAGE1 se describe en ficheros de texto cuyo nombre termina en `.gdata`. Este capítulo dice
cómo se escriben: la sintaxis, los nombres, las coordenadas y los colores, que son iguales en todos
los ficheros; cómo cambiar en un fichero lo que define otro (parches); cómo tener ficheros distintos
para cada máquina (overlays); y cómo entender los errores.

Lo que puede decir cada tipo de bloque está en su propio capítulo.

## En pocas palabras

```
// The garden: a tree, a rock and the place where the hero starts
BEGIN_SCREEN
	NAME		Garden
	HERO		STARTUP_XPOS=20 STARTUP_YPOS=20

	OBSTACLE	NAME=Tree1  BTILE=Tree01  ROW=8  COL=4
	OBSTACLE	NAME=Rock1  BTILE=Rock01  ROW=10 COL=12
END_SCREEN
```

- `//` empieza un comentario.
- Un *bloque* empieza con `BEGIN_` y su tipo, y termina con `END_` y el mismo tipo.
- Dentro hay una *directiva* en cada línea: una palabra en mayúsculas, y lo que va detrás de ella.
- Muchas directivas tienen *argumentos*, escritos `ARGUMENTO=valor`, con espacios entre uno y otro.

## La sintaxis

### Bloques

| Bloque | Qué define | Su directorio | Capítulo |
|---|---|---|---|
| `BEGIN_GAME_CONFIG` ... `END_GAME_CONFIG` | la configuración del juego; solo una | `game_config/` | [04](04-GAME-CONFIG.md) |
| `BEGIN_BTILE` ... `END_BTILE` | un gráfico que no se mueve | `btiles/` | [05](05-BTILES.md) |
| `BEGIN_SPRITE` ... `END_SPRITE` | un gráfico que se mueve | `sprites/` | [06](06-SPRITES.md) |
| `BEGIN_SCREEN` ... `END_SCREEN` | una pantalla | `map/` | [07](07-SCREENS.md) |
| `BEGIN_HERO` ... `END_HERO` | el héroe; solo uno | `heroes/` | [08](08-HERO.md) |
| `BEGIN_RULE` ... `END_RULE` | una regla | `flow/` | [11](11-RULES.md) |

Las líneas `BEGIN_` y `END_` no llevan nada más: el nombre de la cosa va en su directiva `NAME` (una
regla no tiene nombre). Un bloque no puede estar dentro de otro.

Están también los bloques `PATCH_`, que cambian un bloque ya definido: ver
[Parches](#parches-cambiar-lo-que-ya-está-definido).

### Líneas

- **Una directiva en cada línea.** `ROWS 1 COLS 1` en una sola línea es un error.
- Los espacios y tabuladores al principio de una línea, y entre una palabra y la siguiente, son como
  quieras: uno, o diez. Las líneas vacías también.
- **Las directivas van en mayúsculas**: `rows 1` es un error.
- Una línea demasiado larga se puede cortar con una `\` al final. Deja un espacio antes de la `\`: la
  línea siguiente se une justo ahí, sin los espacios de su principio.

```
	ENEMY	NAME=Ghost3 SPRITE=GhostPNG MOVEMENT=LINEAR \
		XMIN=8 YMIN=8 XMAX=233 YMAX=159 \
		INITX=50 INITY=108 DX=1 DY=2 \
		SPEED_DELAY=1 ANIMATION_DELAY=25 \
		BOUNCE=1 COLOR=INK_GREEN
```

### Comentarios

Desde `//` hasta el final de la línea, todo es un comentario, también después de una directiva o
después de la `\` de una línea larga:

```
	HSTEP	2	// two pixels each time
```

Es así incluso dentro de comillas: `TITLE "a // b"` es un error, porque datagen lee solo `TITLE "a`.

### Argumentos

```
	OBSTACLE	NAME=Tree1 BTILE=Tree01 ROW=8 COL=4
```

- **Sin espacios dentro de un argumento**: `ROW=8`, no `ROW = 8`. Un valor tampoco puede tener
  espacios dentro.
- El orden no importa.
- **Las comillas son solo para `TITLE` y `SCREEN_DATA`**, cuyo texto puede tener espacios:
  `TITLE "THE GARDEN"`. En un argumento, las comillas serían parte del valor: `BTILE="Tree01"` busca
  un BTile con comillas en el nombre.
- **datagen no reconoce los argumentos que no existen.** En la mayoría de las directivas, `COLUMN=4`
  en lugar de `COL=4` no se señala como error: el argumento que has escrito se ignora, y el que falta
  cuenta como 0. Lo único que se ve es un [aviso extraño](#avisos-que-no-paran-el-build). Si una cosa
  está a la izquierda o arriba del todo en la pantalla y no debería, mira cómo has escrito sus
  argumentos.

### Nombres

- Un nombre lleva letras de la A a la Z, cifras y `_`: `Tree01`, `front_door`. Sin espacios, sin
  acentos, sin `ñ` y sin guiones.
- Las mayúsculas cuentan: `Tree01` y `tree01` son nombres distintos. No tengas los dos: en tu código C
  todos los nombres están en mayúsculas (`BTILE_TREE01`), y serían el mismo.
- Dos cosas del mismo tipo no pueden llamarse igual: dos BTiles, dos sprites, dos pantallas, dos
  objetos en todo el juego. Un BTile y un sprite sí pueden, porque son de tipos distintos.
- El nombre de pantalla `__EVENTS__` está reservado: es para las [reglas de los
  eventos](11-RULES.md).

### Números

Escribe los números en decimal: `ROW=16`. Solo algunos valores pueden ir también en hexadecimal, como
`0x10`:

- las direcciones de memoria: `ADDRESS` de una canción, y `LOAD_ADDRESS`, `ORG_ADDRESS` y
  `RUN_ADDRESS` de un SUB
- el `SIZE` de `SHARED_BTILE_CELLS`, y `NUM_LIVES` y `MAX_LIVES` del héroe
- los flags y las cantidades de las líneas `CHECK` y `DO` de las reglas, como `SET_USER_FLAG 0x04`,
  salvo `VAR_ID`, y el `PEN` y el `FW` de `CPC_SET_INK`, que tienen que ir en decimal
- un atributo de color escrito como un número: `ATTR 0x46`

En cualquier otro sitio un número hexadecimal es un error o, peor, cuenta como 0: `ROW=0x10` pone la
cosa en la fila 0. Los pasos del héroe, `HSTEP` y `VSTEP`, pueden tener decimales: `HSTEP 1.5`.

### Ficheros

- Un fichero puede tener un bloque o muchos. Con una sola cosa en cada fichero, todo es fácil de
  encontrar; un grupo de cosas pequeñas que van juntas (los trozos de una pared, las reglas de una
  pantalla) está bien en un solo fichero.
- Un bloque tiene que empezar y terminar en el mismo fichero.
- datagen lee los directorios en este orden: `game_config`, `btiles`, `sprites`, `map`, `heroes`,
  `flow`, y después de ellos los que hay dentro de `patches`. Usar una cosa antes de definirla puede
  ser un error, y este orden lo evita. Así que pon cada tipo de bloque en su directorio, como en la
  tabla de arriba.
- No te fíes del orden de los ficheros de un mismo directorio.
- Solo se leen los ficheros que terminan en `.gdata` y que están directamente en esos directorios.
  Para sacar un fichero del juego durante un tiempo, cambia el final de su nombre.

**Los nombres de fichero dentro de una directiva**, como la imagen de un BTile, empiezan en el
directorio del juego:

```
	PNG_DATA	FILE=game_data/png/stairs.png XPOS=0 YPOS=0 WIDTH=24 HEIGHT=32
```

## Coordenadas: celdas y píxeles

La pantalla se divide en *celdas*, cuadrados de 8x8 píxeles. La pantalla del ZX tiene 24 filas de 32
columnas. Las filas se cuentan desde arriba, las columnas desde la izquierda, y las dos empiezan en 0:

![La pantalla del juego por defecto, con los números de sus filas y columnas](../img/screen-grid.png)

Las cosas que no se mueven se colocan por celdas, con `ROW` y `COL`: el primer árbol de esta imagen es
un BTile de 2 columnas y 3 filas con `ROW=8 COL=4`, que son la fila y la columna de su celda superior
izquierda.

Las cosas que se mueven se colocan por *píxeles*, porque pueden estar en cualquier sitio. `X` va desde
la izquierda, de 0 a 255, e `Y` desde arriba, de 0 a 191. Para pasar de celdas a píxeles, multiplica
por 8:

![El árbol, ampliado. En violeta, filas y columnas; en azul, píxeles](../img/03-cells.png)

Este árbol está en la fila 8 y la columna 4 (en violeta), así que su esquina superior izquierda es el
píxel `X=32`, `Y=64` (en azul).

| En celdas | En píxeles |
|---|---|
| `ROW`, `COL` de `OBSTACLE`, `DECORATION`, `HARMFUL`, `ITEM`, `CRUMB`, `BACKGROUND` | `STARTUP_XPOS`, `STARTUP_YPOS` del héroe |
| `WIDTH`, `HEIGHT` de `BACKGROUND` | las posiciones de un `ENEMY`: `XMIN`, `XMAX`, `YMIN`, `YMAX`, `INITX`, `INITY` |
| `TOP`, `LEFT`, `BOTTOM`, `RIGHT` de las `*_AREA` | `DEST_HERO_X`, `DEST_HERO_Y` de una regla que cambia de pantalla |
| `ROW`, `COL`, `WIDTH`, `HEIGHT` de una `HOTZONE` | `X`, `Y`, `PIX_WIDTH`, `PIX_HEIGHT` de una `HOTZONE` |
| `ROWS`, `COLS` de un BTile o un sprite | `XPOS`, `YPOS`, `WIDTH`, `HEIGHT` de un trozo de una imagen PNG |

Las coordenadas son siempre las de toda la pantalla, no las de la zona de juego: con
`GAME_AREA TOP=1 LEFT=1`, la primera celda de la zona de juego es `ROW=1 COL=1`.

**En el CPC** los números son los mismos, y un juego hecho para el ZX conserva sus coordenadas. La
pantalla del CPC tiene más celdas o menos, según el modo de vídeo: 25 filas, de 40 columnas en modo 1,
80 en modo 2 y 20 en modo 0. `CPC_SCREEN_POSITION` dice en qué celda de la pantalla del CPC van la
fila 0 y la columna 0 del juego: con `CPC_SCREEN_POSITION LEFT=4`, las 32 columnas de un juego de ZX
quedan en el centro de las 40 columnas del modo 1. Ver [El Amstrad CPC](17-CPC.md).

## Colores

### Atributos

En el ZX una celda solo puede tener dos colores: la *tinta*, para los píxeles que se dibujan, y el
*papel*, para los demás. Los dos juntos, con su brillo, son el *atributo* de la celda. En la imagen
del árbol, las celdas del tronco son rojas y las de las hojas son verdes, pero ninguna es de los dos
colores.

Un atributo se escribe con una tinta, un papel y, si quieres, `BRIGHT` y `FLASH`, unidos con `|`:

```
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_YELLOW | PAPER_BLUE | BRIGHT
```

| Tinta | Papel | |
|---|---|---|
| `INK_BLACK` | `PAPER_BLACK` | |
| `INK_BLUE` | `PAPER_BLUE` | |
| `INK_RED` | `PAPER_RED` | |
| `INK_MAGENTA` | `PAPER_MAGENTA` | |
| `INK_GREEN` | `PAPER_GREEN` | |
| `INK_CYAN` | `PAPER_CYAN` | |
| `INK_YELLOW` | `PAPER_YELLOW` | |
| `INK_WHITE` | `PAPER_WHITE` | |
| `BRIGHT` | | la tinta *y* el papel son más brillantes: no puede serlo solo uno |
| `FLASH` | | la tinta y el papel se intercambian todo el rato |

![Los colores del ZX, normales y brillantes](../img/03-colours.png)

- Una tinta o un papel que no escribes es negro.
- Las palabras van en mayúsculas.
- Donde el atributo es todo lo que tiene la línea (`ATTR`, `DEFAULT_BG_ATTR`) puedes poner espacios
  alrededor de `|`. Donde es el valor de un argumento no puedes: `GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK`.
  Si los pones ahí, solo se toma la primera palabra, y no hay ningún error.
- El `COLOR` de un enemigo, del héroe o de las balas es solo una tinta: `COLOR=INK_RED`. El papel es
  el de las celdas por las que pasan.

**En el CPC** no hay atributos: cada píxel puede tener cualquiera de los pocos colores de la paleta.
Escribes las mismas líneas, y RAGE1 busca el color del CPC que corresponde a cada uno del ZX. Ver
[Color](14-COLOUR.md) y [El Amstrad CPC](17-CPC.md).

### `FG_` y `BG_`

En dos directivas, `DEFAULT_BG_ATTR` y el `GAMEAREA_ATTR` de `COLOR`, hay otros nombres para los
mismos colores, que no suenan tanto a Spectrum: `FG_` (foreground, primer plano) para la tinta y `BG_`
(background, fondo) para el papel. `BRIGHT_` puede ir dentro del nombre:

```
	DEFAULT_BG_ATTR	FG_BRIGHT_CYAN | BG_BLACK
```

Es lo mismo que `INK_CYAN | BRIGHT | PAPER_BLACK`, también en el CPC, y no se gana ni se pierde nada
por usarlos. **No funcionan en ningún otro sitio**: con `ATTR FG_RED | BG_BLACK` en un BTile, el build
se para más tarde, en el compilador de C, con `error 20: Undefined identifier 'FG_RED'`.

## Gráficos

Hay dos formas de dar el gráfico de un BTile o de un sprite. Puedes dibujarlo en el fichero, con dos
caracteres por cada píxel, `##` donde hay tinta y `..` donde no la hay:

```
	PIXELS	..####..####....
	PIXELS	##############..
	PIXELS	..##########....
```

O puedes tomarlo de una imagen PNG, dando el sitio y el tamaño, en píxeles, del trozo que quieres:

```
	PNG_DATA	FILE=game_data/png/stairs.png XPOS=0 YPOS=0 WIDTH=24 HEIGHT=32
```

La primera va bien para cosas muy pequeñas, y la segunda para todo lo demás: dibujas todos los
gráficos en una o dos imágenes, con tu editor de imágenes. La explicación completa está en
[BTiles](05-BTILES.md) y [Sprites](06-SPRITES.md). Si la imagen es un juego entero de BTiles, o el
mapa del juego, RAGE1 también puede escribir los ficheros `.gdata` por ti: ver [Dibujar el mapa con
MAPGEN](15-MAPGEN.md).

## Parches: cambiar lo que ya está definido

Un parche es un bloque que vuelve a abrir algo que ha definido otro fichero, para añadirle cosas o
para cambiarlo. Es útil cuando no puedes, o no quieres, tocar ese otro fichero:

- el fichero lo hace una herramienta, como las pantallas que hace MAPGEN a partir de una imagen. Pones
  los enemigos y los objetos de la pantalla en un parche, y no se pierden cuando vuelves a hacer el
  mapa
- el cambio es para [una sola máquina](#ficheros-para-una-sola-máquina-overlays)

Este añade un enemigo a la pantalla `Screen01`:

```
// game_data/patches/map/Screen01.gdata
PATCH_SCREEN NAME=Screen01
	ENEMY	NAME=Ghost3 SPRITE=GhostPNG MOVEMENT=LINEAR \
		XMIN=8 YMIN=8 XMAX=233 YMAX=159 \
		INITX=50 INITY=108 DX=1 DY=2 \
		SPEED_DELAY=1 ANIMATION_DELAY=25 \
		BOUNCE=1 COLOR=INK_GREEN
END_SCREEN
```

Un parche empieza con una línea `PATCH_` y termina con la misma línea `END_` que el bloque que cambia.
Su fichero va en el directorio de `patches/` que corresponde a su tipo. Todos los parches se leen
después de todos los demás ficheros.

| Parche | Cambia | Su directorio |
|---|---|---|
| `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` | la configuración | `patches/game_config/` |
| `PATCH_BTILE NAME=<nombre>` ... `END_BTILE` | un BTile | `patches/btiles/` |
| `PATCH_SPRITE NAME=<nombre>` ... `END_SPRITE` | un sprite | `patches/sprites/` |
| `PATCH_SCREEN NAME=<nombre>` ... `END_SCREEN` | una pantalla | `patches/map/` |
| `PATCH_HERO NAME=<nombre>` ... `END_HERO` | el héroe | `patches/heroes/` |

`NAME=` va aquí en mayúsculas, y tiene que ser el nombre de algo que existe. `PATCH_GAME_CONFIG` no
tiene nombre, porque solo hay una configuración. No escribas una directiva `NAME` dentro de un
`PATCH_BTILE`, `PATCH_SPRITE`, `PATCH_SCREEN` o `PATCH_HERO`: un parche no puede dar otro nombre a una
cosa.

Dentro de un parche escribes las mismas directivas que en el bloque. La pregunta es siempre la misma:
¿una línea *sustituye* a la que había, o se *añade*? Depende del parche.

### `PATCH_SCREEN`

Casi todo se añade:

| Directiva | En un parche |
|---|---|
| `OBSTACLE`, `DECORATION`, `HARMFUL` | Se añaden. Se dibujan después de los de la pantalla, así que quedan encima |
| `ENEMY`, `ITEM`, `CRUMB`, `HOTZONE` | Se añaden |
| `HERO`, `BACKGROUND`, `TITLE`, `DATASET` | La línea sustituye a la de la pantalla |
| `DEFINE` | Se añade. Si su `DIGRAPH` ya está definido, sustituye a ese |
| `SCREEN_DATA` | Un dibujo nuevo de toda la zona de juego: ver más abajo |

Una línea con el nombre de un obstáculo que la pantalla ya tiene no lo sustituye: te quedas con los
dos.

Las líneas `SCREEN_DATA` dibujan la zona de juego con parejas de caracteres (ver
[Pantallas](07-SCREENS.md)). En un parche son un dibujo propio: tiene que haber tantas como filas
tiene la zona de juego, y pueden usar las líneas `DEFINE` de la pantalla y las del parche. Lo que
dibujan se añade a la pantalla, encima de todo lo demás.

### `PATCH_BTILE` y `PATCH_SPRITE`

El resultado es el mismo que si hubieras escrito las líneas del parche en el bloque original, en lugar
de las que cambian:

| Directiva | En un parche |
|---|---|
| `ROWS`, `COLS`, `FRAMES`, `DATASET`, `REAL_PIXEL_WIDTH`, `REAL_PIXEL_HEIGHT` | Sustituye el valor |
| `PIXELS`, `ATTR`, `MASK`, `CPC_PNG_DATA` | Las líneas del parche sustituyen a *todas* las líneas de ese tipo. No puedes cambiar solo una de las 16 filas de un gráfico |
| `PNG_DATA` en un BTile | Sustituye los píxeles y los atributos, también si estos estaban en líneas `ATTR` |
| `PNG_DATA` en un sprite | Sustituye los píxeles |
| `PNG_MASK` en un sprite | Sustituye la máscara |
| `SEQUENCE` | Sustituye a la que tiene el mismo `NAME`; si no hay ninguna, se añade |

Este corazón es azul en lugar de rojo, y el resto no cambia:

```
PATCH_BTILE NAME=Live
	ATTR	INK_BLUE | PAPER_BLACK | BRIGHT
END_BTILE
```

Y esto hace que el héroe de `games/minimal` camine hacia arriba con cuatro pasos, y no con dos:

```
PATCH_SPRITE NAME=Hero
	SEQUENCE	NAME=WalkUp FRAMES=0,1,0,1
END_SPRITE
```

Después de un parche, el BTile o el sprite tiene que seguir siendo correcto: si cambias su tamaño,
también tienes que volver a dar todos sus píxeles y colores.

### `PATCH_HERO`

Cada directiva sustituye a la del héroe, *con todos sus argumentos*. Si solo quieres cambiar las
vidas, tienes que decir igualmente con qué BTile se dibujan:

```
PATCH_HERO NAME=Hero
	LIVES	NUM_LIVES=5 BTILE=Live
	HSTEP	1
END_HERO
```

Dos directivas necesitan más cuidado, porque en un parche los valores que no escribes *no* toman su
valor por defecto:

- `DAMAGE_MODE`: escribe `HEALTH_MAX`, `ENEMY_DAMAGE` e `IMMUNITY_PERIOD`, los tres.
- `BULLET`: un parche puede cambiar el disparo de un héroe que ya lo tiene desde el principio de la
  partida, y tiene que decir `INITIALLY_ENABLED=1`; sin eso el héroe no puede disparar. Un parche no
  puede dar un disparo a un héroe que no lo tiene, ni hacer que el héroe encuentre el arma durante la
  partida (`WEAPON_ITEM`) si antes no era así. Para eso, sustituye el fichero entero del héroe en un
  overlay.

### `PATCH_GAME_CONFIG`

| Directiva | En un parche |
|---|---|
| `SCREEN`, `DEFAULT_BG_ATTR`, las `*_AREA`, `COLOR`, `CUSTOM_CHARSET`, `GFX_BACKEND`, `BIN_TARGET`, `CPC_MODE`, `CPC_PALETTE`, y todas las demás que solo tienen una línea en la configuración | La línea sustituye a la vieja, con todos sus argumentos: `GAME_AREA TOP=2` sola es un error, porque faltan los otros tres lados |
| `LOADING_SCREEN` | En el CPC sustituye a la vieja, pero si esa tenía `WAIT_ANY_KEY=1` el juego sigue esperando la tecla. **En el ZX un parche no puede cambiar la imagen**: escribe la línea en la propia configuración, o en un fichero de configuración entero en el overlay |
| `SOUND`, `CPC_SOUND_MAP`, `CPC_COLOR_MAP` | Sustituye solo los eventos, o los colores, que nombra el parche |
| `TRACKER` | Sustituye solo los argumentos que da el parche. `TYPE` tiene que estar siempre |
| `GAME_FUNCTION` | Sustituye la función de ese `TYPE`. Si la vieja está en un codeset (`CODESET=`), tiene que seguir existiendo en tu código. `TYPE=CUSTOM` se añade |
| `TRACKER_SONG`, `CRUMB_TYPE` | Se añaden. El nombre tiene que ser nuevo: uno que ya está es un error |
| `SINGLE_USE_BLOB` | No en un parche: el build solo ve los que están en `game_config/Game.gdata` |
| `BINARY_DATA` | Se añade |

`games/tutorial` tiene este para el ZX Spectrum 128K, que añade la música:

```
PATCH_GAME_CONFIG
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song FX_CHANNEL=1 FX_VOLUME=16
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
	TRACKER_FXTABLE	FILE=game_data/music/soundfx.asm
END_GAME_CONFIG
```

### Lo que un parche no puede hacer

- **Quitar algo.** No hay forma de quitar un obstáculo, un enemigo o un sonido con un parche. Si es
  para una sola máquina, sustituye el fichero entero en un overlay.
- **Cambiar una regla.** No existe `PATCH_RULE`, porque las reglas no tienen nombre. Sí puedes
  *añadir* reglas: un fichero con bloques `BEGIN_RULE` normales, en `flow/` o en `patches/flow/`. Si
  una regla nombra algo que añade un parche (una hotzone, un enemigo, una canción), tiene que estar en
  `patches/flow/`: `flow/` se lee antes.
- **Definir la cosa.** `PATCH_BTILE NAME=Foo` es un error si no hay un BTile `Foo`.

## Ficheros para una sola máquina: overlays

El mismo juego se puede compilar para varias máquinas. Lo que es distinto en una de ellas va en un
directorio con el nombre de la máquina, al lado de `game_data/`: `zx48/`, `zx128/`, `cpc464/` o
`cpc6128/`. Dentro, los directorios son los mismos que en el juego:

```
mygame/
    game_data/
        game_config/Game.gdata                      PLATFORM zx48
        btiles/Tree.gdata
        png/title.png
    game_src/
        menu.c
        keys.h
    cpc464/
        game_data/
            patches/game_config/cpc464.gdata        added
            btiles/Tree.gdata                       in place of the one of the game
        game_src/
            keys.h                                  in place of the one of the game
```

Cuando el juego se compila para esa máquina, estos ficheros se copian encima de los del juego: **un
fichero con la misma ruta sustituye al del juego, y un fichero con una ruta nueva se añade**. Para las
demás máquinas, es como si el directorio no existiera.

Para elegir la máquina, dilo en el build:

```
make build                      # the one of PLATFORM in Game.gdata: zx48
make build PLATFORM=cpc464      # with the files of cpc464/ over the others
```

Para una máquina que no es la de `Game.gdata`, tiene que haber un directorio `game_data` en el
overlay: así dice el juego que está preparado para esa máquina. Un overlay que solo tiene `game_src`
no basta. Si eso es todo lo que tienes que decir, un parche como este es un buen comienzo:

```
// cpc464/game_data/patches/game_config/cpc464.gdata
PATCH_GAME_CONFIG
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
	CPC_PALETTE		0,3,13,24
END_GAME_CONFIG
```

No escribas `PLATFORM` en él: el build ya lo sabe.

Hay tres formas de usar un overlay:

- **Un parche.** Lo mejor para cambios pequeños, porque solo escribes lo que es distinto. El de
  `games/tutorial` para el ZX Spectrum 128K pone cada pantalla en un dataset:

  ```
  // zx128/game_data/patches/map/datasets.gdata
  PATCH_SCREEN NAME=Bedroom
  	DATASET		0
  END_SCREEN

  PATCH_SCREEN NAME=Garden
  	DATASET		1
  END_SCREEN
  ```

- **Un fichero en lugar de otro**, cuando hay algo que quitar, o cuando casi todo es distinto. El
  fichero nuevo tiene que estar completo, porque el viejo no se lee en absoluto. `games/default_jsp`
  tiene un `Game.gdata` entero para el CPC 464, sin la pantalla de carga del ZX. Es también la forma
  de cambiar imágenes, canciones y ficheros C. Un fichero que solo tiene un comentario saca al viejo
  del juego.
- **Un fichero nuevo**, para algo que solo tiene esa máquina: `games/tutorial` añade una regla con un
  efecto de sonido del 128K en `zx128/game_data/flow/Music.gdata`.

`games/overlay_shadow` es el ejemplo más pequeño de todos: su corazón es rojo en el juego, y amarillo
en el fichero que `zx128/` pone en su lugar.

Un fichero pequeño para cada cosa hace más fáciles los overlays: sustituyes un árbol, y no todos los
BTiles.

## Cuando datagen encuentra un error

`make build` lee primero todos los ficheros `.gdata`. Si hay algo mal se para ahí, a los pocos
segundos:

```
Reading configuration...
Adding default build features...
Reading input data files...
Syntax error: build/game_data/btiles/Live.gdata, line 3: 'ROW	1' not recognized (BTILE section)
make[2]: *** [Makefile.common:478: data] Error 25
make[1]: *** [Makefile:201: build] Error 2
```

Las líneas que empiezan por `make` solo dicen que el build se ha parado. La que importa es **la que
está antes de ellas**. Dice:

- el fichero: `build/game_data/...` es la copia que ha hecho el build de tu `game_data/...`. Corrige
  el tuyo, no la copia. Si la máquina tiene un overlay, el fichero puede ser el del overlay
- la línea: si es una línea larga cortada con `\`, la del último de sus trozos
- lo que ha leído datagen, y en qué tipo de bloque estaba

Los mensajes están en el terminal, pero no en el fichero `build.log` que el build deja en tu juego.

Hay tres tipos de errores, y ayuda saber cuál tienes.

### Errores en una línea

datagen se para en el primero: cuando lo corrijas, puede haber otro. Son de este tipo todos los
mensajes "Syntax error", y los que empiezan con el nombre de una directiva, o del bloque, y dicen el
fichero y la línea:

```
Syntax error: build/game_data/btiles/Live.gdata, line 2: 'NAME	Árbol' not recognized (BTILE section)
PATCH_BTILE: build/game_data/patches/btiles/heart.gdata, line 1: 'Lives' is not the name of an existing BTILE
```

"not recognized" (no reconocido) significa que esta línea no puede estar en este bloque: la directiva
no está bien escrita, o es de otro tipo de bloque, o lo que va detrás no es lo que ella quiere.

### Errores en un bloque

Salen en la línea `END_`, cuando datagen tiene el bloque entero y en él falta algo, o sobra. También
paran el build. Dicen el nombre de la cosa, pero no siempre el fichero:

```
Btile 'Live' should have 8 PIXELS elements
```

### Errores entre bloques

Al final, cuando todo está leído, datagen mira si las piezas encajan. Aquí no se para en el primer
error: los muestra todos, y después cuántos son.

```
Running consistency checks...
Screen 'Screen01': undefined btile 'Lives'
Hero 'Hero': LIVES: undefined BTILE 'Lives'
*** 2 errors were found in configuration
```

"undefined" (sin definir) significa que se usa un nombre y nadie lo ha definido: no está escrito igual
en los dos sitios, o el fichero que lo define no está en su directorio.

Léelos desde el primero. Una sola equivocación puede dar varios errores: un BTile sin su `END_BTILE`
no existe, así que también está "undefined" en todas las pantallas que lo usan.

### Avisos que no paran el build

Una línea como estas, después de "Generating game data...", es un error en tus ficheros, aunque el
build siga adelante:

```
Use of uninitialized value in sprintf at .../lib/RAGE/Datagen/Screens.pm line 285.
Argument "0x10" isn't numeric in sprintf at .../lib/RAGE/Datagen/Screens.pm line 285.
```

La primera dice que falta un argumento, o que no está bien escrito (`COLUMN=` y no `COL=`, `ROW = 8` y
no `ROW=8`), y que cuenta como 0. La segunda, que un número no es un número, o que está en hexadecimal
donde no puede estarlo. El fichero que nombran es uno de RAGE1, no uno tuyo, pero su nombre ayuda:
`Screens.pm` trata de una pantalla, `Entities.pm` del héroe o de los objetos. Mira lo último que has
escrito.

### Errores del compilador de C

datagen copia algunas palabras en el código C tal como las has escrito: los colores, los nombres de
flags, eventos y sonidos, los nombres de tus funciones. Si una no es correcta, el error llega más
tarde, del compilador, y habla de un fichero que no has escrito tú:

```
build/generated/game_data.c:72: error 20: Undefined identifier 'FG_RED'
```

Busca esa palabra en tus ficheros `.gdata`.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Syntax error: ... not recognized (... section)` | La directiva no es de este bloque, no está en mayúsculas, o hay dos en una línea | Compárala con el capítulo de ese bloque |
| `... not recognized (global section)` | Hay una directiva fuera de cualquier bloque, o algo detrás de `BEGIN_SCREEN` en su línea | Ponla dentro; el nombre va en una línea `NAME` |
| `BTILE: ..., line 1: BEGIN_BTILE without END_BTILE` | El bloque no está cerrado en su fichero | Añade su línea `END_` |
| `Syntax error: ... '\' line continuation at the end of the file` | La última línea del fichero termina en `\` | Quítala |
| `duplicate BTILE name 'Tree01'` | Dos bloques con el mismo nombre; quizá has copiado un fichero | Cambia uno de los nombres |
| `a HERO is already defined, there can be only one` | Hay dos `BEGIN_HERO`; quizá un overlay añade un fichero con otro nombre, y no sustituye al primero | Da a los dos ficheros la misma ruta |
| `undefined btile '"Tree01"'` | El valor tiene comillas | Quítalas |
| Algo está en la fila 0 o la columna 0, y no debería | Su argumento no está bien escrito, o está en hexadecimal | Ver [Argumentos](#argumentos) y [Números](#números) |
| Después de cortar una línea en dos, un argumento tiene un valor incorrecto | No hay un espacio antes de la `\`, así que dos argumentos son ahora uno solo | Pon un espacio ahí |
| `MODE=MONO` con un papel que es negro, y no el que has escrito | Hay espacios en `GAMEAREA_ATTR` | `GAMEAREA_ATTR=INK_WHITE\|PAPER_BLUE` |
| Un fichero que has añadido no tiene efecto | No está en uno de los directorios que se leen | Ver [Ficheros](#ficheros) |
| `** Error: game '...' does not declare an overlay for platform 'cpc464'` | No hay `cpc464/game_data/` | Créalo, con un parche como en [el ejemplo](#ficheros-para-una-sola-máquina-overlays) |

## Ver también

- `games/default`: un parche de una pantalla, en `game_data/patches/map/`
- `games/tutorial`: overlays con parches, para `zx128` y `cpc464`
- `games/default_jsp`: overlays que sustituyen ficheros enteros
- [Todas las directivas](19-REFERENCE.md), en tablas
- [De qué está hecho un juego](02-GAME-LAYOUT.md)
