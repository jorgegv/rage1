_[English version](../07-SCREENS.md)_

# Pantallas

[Manual](README.md) · anterior: [Sprites](06-SPRITES.md) · siguiente: [El héroe](08-HERO.md)

Una pantalla es un lugar de tu juego: una habitación, una cueva, un trozo de un jardín. El héroe está
siempre en una pantalla, y el mapa del juego es el conjunto de todas sus pantallas. Este capítulo
explica el bloque `BEGIN_SCREEN`, que dice qué hay en una pantalla y dónde.

![El dormitorio del juego del tutorial](../img/zx-tutorial-bedroom.png)

## En pocas palabras

Escribe cada pantalla en su propio fichero `.gdata`, en `game_data/map/`. Esta es una versión corta
del dormitorio de la imagen:

```
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8

	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
END_SCREEN
```

Un **BTile** es un dibujo hecho de celdas, para el decorado ([capítulo 5](05-BTILES.md)). Una
**celda** es un cuadrado de 8x8 píxeles: la pantalla del ZX tiene 24 filas y 32 columnas de ellas.

Lo que puedes escribir en el bloque:

| Directiva | Cuántas | Para qué sirve |
|---|---|---|
| [`NAME`](#name) | una, obligatoria | el nombre de la pantalla |
| [`DATASET`](#dataset) | una | el grupo de datos al que pertenece la pantalla (máquinas de 128K) |
| [`TITLE`](#title) | una | un texto que se muestra mientras el héroe está en la pantalla |
| [`HERO`](#hero) | una, obligatoria | dónde empieza el héroe |
| [`OBSTACLE`](#obstacle-decoration-y-harmful) | las que quieras | decorado que detiene al héroe |
| [`DECORATION`](#obstacle-decoration-y-harmful) | las que quieras | decorado por encima del que pasa |
| [`HARMFUL`](#obstacle-decoration-y-harmful) | las que quieras | decorado que le hace daño |
| [`BACKGROUND`](#background) | una | un rectángulo relleno con un BTile, al azar si quieres |
| [`DEFINE`, `SCREEN_DATA`](#define-y-screen_data-la-pantalla-como-un-mapa-de-texto) | las que quieras | el decorado dibujado como un mapa hecho de texto |
| [`HOTZONE`](#hotzone) | las que quieras | una zona invisible que tus reglas pueden comprobar |
| `ENEMY` | las que quieras | un enemigo: ver [Enemigos](09-ENEMIES.md) |
| `ITEM`, `CRUMB` | las que quieras | cosas que se recogen: ver [Objetos y crumbs](10-ITEMS.md) |

Una pantalla necesita un `NAME`, una línea `HERO` y al menos un BTile (un `OBSTACLE`, `DECORATION` o
`HARMFUL`, o un mapa de texto). El orden de las líneas solo importa donde las cosas se superponen: ver
[Qué se dibuja encima de qué](#qué-se-dibuja-encima-de-qué).

No tienes que escribir las pantallas a mano. [MAPGEN](15-MAPGEN.md) hace los ficheros `.gdata` de
todas ellas a partir de una imagen del mapa. Lee este capítulo de todas formas: lo necesitas para
añadir las cosas que no están en la imagen.

## Filas, columnas y píxeles

- `ROW` y `COL` cuentan **celdas**, desde 0, empezando en la esquina superior izquierda de la
  pantalla.
- `X`, `Y`, `XMIN`, `STARTUP_XPOS`... cuentan **píxeles**, desde 0, empezando en la misma esquina.
- El píxel de una celda es `8 x COL`, `8 x ROW`: la celda en `ROW=9 COL=30` empieza en `X=240 Y=72`.

![Una pantalla con sus celdas numeradas](../img/screen-grid.png)

Cuentan desde la esquina de la pantalla, no desde la esquina de la zona de juego. La **zona de juego**
es la parte de la pantalla donde ocurre el juego, y la eliges en
[la configuración del juego](04-GAME-CONFIG.md). La parte de un BTile que cae fuera de la zona de
juego no se dibuja. Si una cosa no tiene nada dentro de ella, el build da un aviso y sigue: una regla
puede usar un item que está ahí, por ejemplo. Pero el build se para si el héroe empieza fuera, o si un
`BACKGROUND` se sale.

En el CPC, donde la pantalla puede estar colocada dentro de otra más grande, cuentan desde la esquina
de la pantalla del propio juego: ver [El Amstrad CPC](17-CPC.md).

## NAME

El nombre de la pantalla. Lo usan las reglas, los saltos de una pantalla a otra y la configuración del
juego: `INITIAL=Bedroom` en la línea `SCREEN` de `GAME_CONFIG` hace que esta sea la primera.

```
	NAME		Bedroom
```

Usa letras, dígitos y `_`. Dos pantallas no pueden tener el mismo nombre, y no se puede usar
`__EVENTS__`, porque tiene un significado especial en las [reglas](11-RULES.md).

## DATASET

En las máquinas con 128K de memoria, las pantallas se guardan en grupos llamados **datasets**, y solo
un grupo está al alcance en cada momento. `DATASET` dice a qué grupo va esta pantalla.

```
	DATASET		0
```

| Valor | Qué es |
|---|---|
| un número, desde 0 | el dataset de la pantalla |
| `home` (por defecto) | la memoria que está siempre ahí; solo para máquinas de 48K y 64K |

- Con `PLATFORM zx128` o `cpc6128`, **todas** las pantallas necesitan un número. El build te dice si
  falta alguno.
- Con `zx48` o `cpc464` la línea no tiene efecto, y puedes no ponerla.
- `home` se escribe en minúsculas. `HOME`, o cualquier otra palabra, es un error en todas las
  máquinas.

Cómo repartir las pantallas entre los datasets se explica en [Memoria](16-MEMORY.md).

## TITLE

Un texto para la pantalla, entre comillas dobles. Se muestra en la zona del título mientras el héroe
está ahí.

```
	TITLE		"THE HALLWAY"
```

- El juego necesita una `TITLE_AREA` en su [configuración](04-GAME-CONFIG.md).
- Un título más largo que la zona se corta.
- Una pantalla sin `TITLE` deja la zona en blanco.
- No escribas `//` en el texto: empieza un comentario, incluso entre comillas.
- En el CPC, si el juego no lleva la fuente completa, su propia fuente necesita los caracteres de los
  títulos: ver [El Amstrad CPC](17-CPC.md).

## HERO

Dónde empieza el héroe en esta pantalla: el píxel de su esquina superior izquierda.

```
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `STARTUP_XPOS` | sí | píxeles desde la izquierda de la pantalla |
| `STARTUP_YPOS` | sí | píxeles desde arriba |

Se usa en dos casos:

- cuando empieza la partida, si esta es la pantalla inicial;
- **cuando el héroe pierde una vida en esta pantalla**: vuelve a la vida aquí.

Así que dale a cada pantalla un buen sitio, sin obstáculos y lejos de los enemigos, aunque la partida
no empiece nunca ahí. Cuando el héroe llega desde otra pantalla, su sitio lo da el
[salto](#unir-dos-pantallas), no esta línea.

Qué aspecto tiene el héroe y cómo se mueve está en [El héroe](08-HERO.md).

## OBSTACLE, DECORATION y HARMFUL

Las tres ponen un BTile en la pantalla, y se escriben igual. Se diferencian en lo que pasa cuando el
héroe llega ahí:

| Directiva | El héroe... | Úsala para |
|---|---|---|
| `OBSTACLE` | no puede atravesarlo | paredes, árboles, muebles |
| `DECORATION` | pasa por encima | hierba, alfombras, escaleras, puertas abiertas |
| `HARMFUL` | pasa por encima y se hace daño | fuego, pinchos, agua |

```
	OBSTACLE	NAME=Tree1	BTILE=Tree01	ROW=8 COL=4
	DECORATION	NAME=Stairs	BTILE=Stairs	ROW=16 COL=10
	HARMFUL		NAME=Lava	BTILE=RedIce01	ROW=12 COL=20
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | un nombre para este; lo usan las reglas |
| `BTILE` | sí | el BTile que se dibuja |
| `ROW`, `COL` | sí | la celda de su esquina superior izquierda |
| `ACTIVE`, `CAN_CHANGE_STATE` | no | para cosas que aparecen y desaparecen: ver [más abajo](#cosas-que-aparecen-y-desaparecen-active-y-can_change_state) |
| `SEQUENCE`, `ANIMATION_DELAY`, `SEQUENCE_DELAY` | no | para animarlo: ver [Decorado animado](#decorado-animado) |

- **Cuenta todo el rectángulo del BTile.** Al héroe lo detienen (o le hacen daño) todas sus celdas,
  también las que parecen vacías en el dibujo. Para un árbol con un tronco delgado, usa un BTile para
  la copa y otro para el tronco.
- Da nombres distintos a las cosas de una pantalla. Si dos del mismo tipo tienen el mismo
  nombre, y una regla lo usa, el build se para.

### Cuánto daño hace HARMFUL

El héroe se hace daño en cuanto toca una de sus celdas, aunque sea con un píxel.

- En un juego sin `DAMAGE_MODE`, pierde una vida.
- Con `DAMAGE_MODE`, pierde la misma salud que cuando se encuentra con un enemigo (`ENEMY_DAMAGE`).
  Mientras es inmune no pierde nada. Sin `IMMUNITY_PERIOD` se hace daño una y otra vez mientras sigue
  ahí.

`DAMAGE_MODE` se explica en [El héroe](08-HERO.md).

### Decorado animado

Un `OBSTACLE`, un `DECORATION` o un `HARMFUL` puede estar animado: un fuego, un reloj, agua que corre.
Su BTile necesita varios frames y al menos una **secuencia**, una lista de frames con nombre (ver
[BTiles](05-BTILES.md)). Después, añade tres argumentos:

```
	OBSTACLE	NAME=Fire	BTILE=AnimatedFire ROW=18 COL=2 SEQUENCE=FireSeq ANIMATION_DELAY=5 SEQUENCE_DELAY=2
```

| Argumento | Qué es |
|---|---|
| `SEQUENCE` | la secuencia que se muestra, una de las del BTile |
| `ANIMATION_DELAY` | cuánto tiempo se muestra cada frame, en 1/50 de segundo |
| `SEQUENCE_DELAY` | la pausa entre el final de la secuencia y su siguiente comienzo, en 1/50 de segundo; el último frame se queda en la pantalla |

- Escribe los tres o ninguno.
- La espera más pequeña es 1. Una espera de 0 significa 256, unos 5 segundos.
- Un BTile no tiene una secuencia propia como la tiene un sprite (`Main`): tienes que definirla.
- El decorado de un [mapa de texto](#define-y-screen_data-la-pantalla-como-un-mapa-de-texto) no puede
  estar animado. Escribe una línea propia para cada cosa animada.

### Cosas que aparecen y desaparecen: ACTIVE y CAN_CHANGE_STATE

La mayor parte del decorado no cambia nunca, y no escribes nada. Para una puerta que se abre, una
pared que se cae o un juguete que aparece en su sitio, añade dos argumentos:

```
	OBSTACLE	NAME=DoorClosed	BTILE=Rock01	ROW=8 COL=20 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=Ice01	ROW=8 COL=20 ACTIVE=0 CAN_CHANGE_STATE=1
```

| Argumento | Qué es |
|---|---|
| `CAN_CHANGE_STATE` | 1: las reglas pueden activarlo y desactivarlo durante la partida. 0: no pueden |
| `ACTIVE` | 1: está ahí cuando empieza la partida. 0: no está |

**Escribe los dos o ninguno.** Sin ninguno de ellos, la cosa está siempre ahí: es lo que pasa por
defecto, así que no hace falta escribirlo. Las combinaciones son:

| `ACTIVE` | `CAN_CHANGE_STATE` | Resultado |
|---|---|---|
| (ninguno) | (ninguno) | siempre está. El caso normal |
| 1 | 1 | está al principio; las reglas pueden quitarlo |
| 0 | 1 | no está al principio; las reglas pueden hacer que aparezca |
| 1 | 0 | se acepta, pero es lo mismo que no escribir ninguno |
| 0 | 0 | error: no estaría nunca |
| solo uno de los dos | | error |

Las acciones de las [reglas](11-RULES.md) son `ENABLE_BTILE` y `DISABLE_BTILE` para los tres tipos de
decorado, y `ENABLE_HOTZONE` y `DISABLE_HOTZONE` para una [hotzone](#hotzone), que acepta los mismos
dos argumentos. No hacen nada con una cosa que no tiene estado.

Lo que debes saber sobre ellas:

- `ENABLE_BTILE` dibuja el BTile, y hace que sus celdas vuelvan a ser un obstáculo, un decorado o un
  elemento dañino.
- `DISABLE_BTILE` vacía **todas las celdas** del BTile: toman el color de fondo, y el héroe puede
  pasar por encima. Si había otra cosa debajo, no la verás hasta que la pantalla se vuelva a dibujar
  (cuando el héroe sale y vuelve).
- Así que si dos BTiles comparten celdas, escribe el `DISABLE_BTILE` del que se va **antes** que el
  `ENABLE_BTILE` del que llega.
- No hagas aparecer un obstáculo encima del héroe: puede quedar atrapado en él.
- El estado se conserva cuando el héroe sale de la pantalla, y cuando pierde una vida. Vuelve al del
  principio con una partida nueva.
- Una regla solo puede nombrar cosas de su propia pantalla. Para abrir una puerta que está en otra
  pantalla, activa un flag de esa pantalla: ver [Reglas](11-RULES.md).

## HOTZONE

Una hotzone es un rectángulo invisible. No hace nada por sí misma: una regla pregunta "¿está el héroe
encima?" con `HERO_OVER_HOTZONE`, y dice qué pasa entonces. Puertas, escaleras, sitios donde dejar una
cosa, trampas: todo eso son hotzones.

![Cuatro hotzones sobre el dormitorio del juego del tutorial](../img/07-hotzone.png)

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE		NAME=Carpet	ROW=12 COL=10 WIDTH=4 HEIGHT=2
```

Puedes dar el rectángulo en píxeles o en celdas:

| En celdas | En píxeles | Qué es |
|---|---|---|
| `ROW` | `Y` | su lado de arriba |
| `COL` | `X` | su lado izquierdo |
| `WIDTH` | `PIX_WIDTH` | su ancho |
| `HEIGHT` | `PIX_HEIGHT` | su alto |

| Otros argumentos | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | el nombre para las reglas |
| `ACTIVE`, `CAN_CHANGE_STATE` | no | para una hotzone que las reglas activan y desactivan: [como en un obstáculo](#cosas-que-aparecen-y-desaparecen-active-y-can_change_state) |

- No escribas lo mismo de las dos formas: es un error.
- El héroe está encima de la hotzone cuando esta entra al menos 5 píxeles en su rectángulo, tanto en
  horizontal como en vertical: un roce en el borde no cuenta. Hazla de al menos 8 píxeles de ancho y
  de alto. Una más delgada solo funciona cuando él está bien metido en ella.
- El héroe no puede entrar en un obstáculo, así que nunca llega a una hotzone que está completamente
  dentro de una pared. Haz que sobresalga 8 píxeles de la pared.
- Para enseñar al jugador dónde está, pon un `DECORATION` en el mismo sitio:

```
	DECORATION	NAME=Stairs	BTILE=Stairs	ROW=16 COL=10
	HOTZONE		NAME=Stairs	X=88 Y=136 PIX_WIDTH=8 PIX_HEIGHT=16
```

Un decorado y una hotzone pueden tener el mismo nombre, como aquí: las acciones para cada uno son
distintas.

## BACKGROUND

Rellena un rectángulo con un BTile, repetido. Con una probabilidad, esparce el BTile al azar: hierba,
estrellas, piedras, polvo.

```
	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `BTILE` | sí | el BTile que se repite |
| `ROW`, `COL` | sí | la celda de la esquina superior izquierda del rectángulo |
| `WIDTH`, `HEIGHT` | sí | su tamaño, en celdas |
| `PROBABILITY` | no | de 0 a 255: con qué frecuencia se dibuja cada copia. 255 (por defecto) es siempre, 128 es más o menos la mitad, 20 más o menos una de cada 12, y 0 es nunca |

- Uno por pantalla. Si escribes dos, solo cuenta el último.
- Mantén el rectángulo dentro de la zona de juego. Si se sale, el build se para.
- El héroe pasa por encima, como con un decorado.
- Los sitios al azar se eligen de nuevo cada vez que se dibuja la pantalla, así que la hierba no es la
  misma cuando el héroe vuelve.
- Un BTile que no cabe entero en el borde del rectángulo se corta ahí.

## DEFINE y SCREEN_DATA: la pantalla como un mapa de texto

Para las paredes y otras cosas con muchas piezas, una línea para cada una es demasiado largo. En su
lugar puedes dibujar la pantalla con texto. Cada celda de la zona de juego son **dos caracteres**, lo
que se llama un *dígrafo*:

```
	DEFINE		NAME=Ice	DIGRAPH=II	BTILE=Ice01	TYPE=OBSTACLE
	DEFINE		NAME=RedIce	DIGRAPH=KK	BTILE=RedIce01	TYPE=HARMFUL

	SCREEN_DATA	"                                                            "
	SCREEN_DATA	"            IIIIIIII                  KKKK                  "
	SCREEN_DATA	"            IIIIIIII                  KKKK                  "
	(and so on, one line for each row of the game area)
```

`DEFINE` dice qué significa un dígrafo:

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | un nombre para ti. Las reglas no pueden usarlo: los BTiles del mapa están siempre ahí |
| `DIGRAPH` | sí | los dos caracteres. No pueden ser dos espacios, que significan "aquí no hay nada" |
| `BTILE` | sí | el BTile que se dibuja |
| `TYPE` | sí | `OBSTACLE`, `DECORATION` o `HARMFUL` |

Las reglas del mapa:

- Tiene que haber tantas líneas `SCREEN_DATA` como filas en la zona de juego, y cada una tiene que
  tener dos caracteres por cada columna. Para una zona de juego de 30x21 celdas: 21 líneas de 60
  caracteres.
- **Rellena todas las celdas del BTile.** `Ice01` tiene 2x2 celdas, así que un trozo de hielo es
  `IIII` en una fila e `IIII` en la siguiente. El mapa de arriba tiene dos trozos de hielo, uno al
  lado del otro, y uno de hielo rojo.
- Dos espacios son una celda vacía.
- No uses `//` en el mapa: empieza un comentario.
- En el mapa solo puede ir decorado. Los objetos, los crumbs, los enemigos y las hotzones tienen sus
  propias líneas.
- Lo que está en el mapa no puede estar animado y no tiene estado: usa una línea propia para una
  puerta o un fuego.

Este es el puente de hielo del juego por defecto, hecho de esta manera. Su fichero es
`games/default/game_data/map/Screen03.gdata`:

![Una pantalla hecha con un mapa de texto](../img/zx-default-bridge.png)

Puedes usar el mapa y las líneas (`OBSTACLE`, `DECORATION`, `HARMFUL`) en la misma pantalla.

## ENEMY, ITEM y CRUMB

También son líneas de la pantalla, y se explican en sus propios capítulos:

```
	ENEMY		NAME=Bat	SPRITE=Bat COLOR=INK_CYAN MOVEMENT=LINEAR XMIN=...
	ITEM		NAME=Key	BTILE=MagicKey	ROW=8 COL=8
	CRUMB		NAME=Coin1	TYPE=Coin	ROW=8 COL=10
```

- `ENEMY` pone un sprite que se mueve y hace daño: [Enemigos](09-ENEMIES.md).
- `ITEM` pone una cosa que va al inventario, y `CRUMB` una cosa que se cuenta:
  [Objetos y crumbs](10-ITEMS.md).

## Cambiar una pantalla desde otro fichero: PATCH_SCREEN

`PATCH_SCREEN NAME=<screen>`, en un fichero de `game_data/patches/map/`, añade líneas a una pantalla
que está escrita en otro sitio, por ejemplo una hecha por MAPGEN: ver
[Los ficheros GDATA](03-GDATA-FILES.md).

## Qué se dibuja encima de qué

Cuando varias cosas comparten celdas, se ve la última, y es ella la que decide si la celda es un
obstáculo:

1. `BACKGROUND`
2. las líneas `OBSTACLE`, `DECORATION` y `HARMFUL`, en el orden del fichero
3. los BTiles del mapa de texto
4. las mismas cosas añadidas por un `PATCH_SCREEN`
5. los objetos, y después los crumbs
6. el héroe, los enemigos y las balas, que se mueven por encima de todo ello

Fíjate en que el mapa de texto va **encima** de las líneas. Si una puerta tiene una pared del mapa en
sus celdas, ves la pared: deja esas celdas vacías en el mapa.

## Unir dos pantallas

En RAGE1 no hay un mapa que diga "esta pantalla está a la derecha de aquella". Las unes con una
hotzone en la salida, y una regla que lleva al héroe a la otra pantalla. Haz lo mismo en la otra
pantalla para el camino de vuelta.

En el dormitorio, cuya puerta está en la pared derecha:

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

En el pasillo, cuya puerta está en la pared izquierda:

```
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

Y dos reglas, en `game_data/flow/`:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=208
END_RULE
```

- `DEST_HERO_X` y `DEST_HERO_Y` son el píxel donde aparece el héroe. Si no pones uno de ellos,
  conserva el que tenía: aquí, cruza la puerta a la misma altura.
- **Ponlo fuera de la hotzone de vuelta**, o volverá enseguida, una y otra vez. Aquí el héroe tiene
  16 píxeles de ancho: en `X=24` no toca `DoorWest`, que termina en el píxel 15.

Si dibujas el mapa como una imagen, [MAPGEN](15-MAPGEN.md) puede encontrar las puertas y escribir por
ti estas hotzones y reglas. Lo demás sobre las reglas está en [Reglas](11-RULES.md).

## Una puerta que se abre

Una puerta cerrada es un obstáculo; una abierta es un decorado. Pon las dos en las mismas celdas, con
solo la cerrada activa, y una hotzone delante de ellas, porque el héroe no puede llegar a la puerta en
sí:

```
	OBSTACLE	NAME=DoorClosed	BTILE=Rock01	ROW=8 COL=20 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=Ice01	ROW=8 COL=20 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=DoorFront	ROW=8 COL=18 WIDTH=2 HEIGHT=2
```

Esta regla cambia una por la otra cuando el héroe llega ahí con la llave:

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorFront
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	DISABLE_BTILE DoorClosed
	DO	ENABLE_BTILE DoorOpen
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY
END_RULE
```

Si no necesitas un dibujo de la puerta abierta, no pongas `DoorOpen`: `DISABLE_BTILE` deja un hueco
vacío. La llave es un [objeto](10-ITEMS.md).

Si tus pantallas las hace MAPGEN, dibuja el mapa sin la puerta, y añade estas líneas con un
[`PATCH_SCREEN`](03-GDATA-FILES.md).

## Límites

| Qué | Límite |
|---|---|
| Pantallas en un juego | 255 |
| Cosas con estado en una pantalla | 255 en total: una por la pantalla, una por cada `ENEMY` y cada `CRUMB`, y una por cada `OBSTACLE`, `DECORATION`, `HARMFUL` y `HOTZONE` con `CAN_CHANGE_STATE=1` |
| BTiles animados, o nombrados por un `ENABLE_BTILE` o `DISABLE_BTILE` | tienen que estar entre los primeros 256 BTiles de la pantalla |
| `BACKGROUND` en una pantalla | 1 |

Para los 256 BTiles, el orden es: las líneas `OBSTACLE`, `DECORATION` y `HARMFUL` tal como están en el
fichero, después los BTiles del mapa de texto, y después los de un `PATCH_SCREEN`. Las cosas de un
`PATCH_SCREEN` también cuentan para los 255 estados. El build se para con un error si una pantalla se
salta uno de estos dos límites.

En la práctica la memoria se acaba antes: ver [Memoria](16-MEMORY.md).

## Errores frecuentes

En los mensajes, `Bedroom` es la pantalla y `Bed` la cosa con el problema. Los nombres de fichero
empiezan por `build/`, porque el build trabaja sobre una copia: cambia el fichero de tu `game_data`.

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Screen 'Garden' has no Hero` | no hay línea `HERO` | añade una: todas las pantallas la necesitan |
| `SCREEN: Screen 'Hallway' has no Btiles` | la pantalla está vacía | pon al menos un BTile en ella |
| `OBSTACLE: ... missing BTILE argument` | falta `BTILE=` | añádelo |
| `Screen 'Bedroom': undefined btile 'Bad'` | ningún BTile tiene ese nombre | comprueba el nombre: `Bed` y `bed` son distintos |
| `Screen 'Bedroom': undefined BACKGROUND btile 'Bad'` | lo mismo, en `BACKGROUND` | lo mismo |
| `'Bed' has ACTIVE but not CAN_CHANGE_STATE: write both or none` | solo está uno de los dos | bórralo, o añade el otro si las reglas tienen que cambiar la cosa |
| `'Bed' has ACTIVE=0 and CAN_CHANGE_STATE=0: it would never be active, ACTIVE=0 needs CAN_CHANGE_STATE=1` | la cosa no podría verse nunca | escribe `CAN_CHANGE_STATE=1` |
| `screen 'Bedroom' has no numeric DATASET ('home'): on zx128 and cpc6128 every SCREEN needs DATASET <n>` | un juego de `zx128` o `cpc6128`, y una pantalla sin `DATASET` | añade `DATASET 0` |
| `Game Config: using SCREEN_TITLES feature, but no TITLE_AREA defined` | una pantalla tiene un `TITLE`, y no hay dónde mostrarlo | añade una `TITLE_AREA` a la configuración |
| `Syntax error: ... 'TITLE "THE CAVE' not recognized (SCREEN section)` | el título no tiene comillas, o tiene `//` dentro | cierra las comillas; quita el `//` |
| `Screen 'Bedroom': there must be exactly 20 SCREEN_DATA lines` | al mapa de texto le sobran o le faltan líneas | una línea por cada fila de la zona de juego |
| `Screen 'Bedroom': SCREEN_DATA lines must be exactly 60 characters long` | una línea es demasiado larga o demasiado corta | dos caracteres por cada columna. Usa un editor con una fuente de ancho fijo, y espacios, no tabuladores, en el mapa |
| `Screen 'Bedroom': digraph 'XX' is undefined` | el mapa tiene dos caracteres sin `DEFINE` | añádelo; o una línea se ha movido un carácter |
| `HOTZONE: ... exactly one of ROW or Y must be given` | el sitio o el tamaño está en celdas y en píxeles, o falta | deja uno |
| `OBSTACLE: ... 'Bed': COL=32 is out of the screen, COL must be 0..31` | una posición que no está en la pantalla de la máquina | corrígela: las filas y las columnas cuentan desde 0 |
| `HOTZONE: ... 'Door' is out of the screen: it starts at pixel X=80 Y=200, ...`, o `is too big: it ends at pixel ...` | empieza fuera de la pantalla, o en el ZX termina después del píxel 255 | corrige su sitio o su tamaño |
| `Warning: OBSTACLE: ... 'Bed': nothing of it is in the GAME_AREA, rows 1..20 and columns 1..30` | no se verá nunca. No para el build | si no lo querías así, muévelo, o haz más grande la [`GAME_AREA`](04-GAME-CONFIG.md) |
| `HERO: ... STARTUP_XPOS=0 puts the hero out of the GAME_AREA, columns 1..30` | el héroe no puede estar ahí | muévelo |
| `BACKGROUND: ... go out of the GAME_AREA, ...` | el rectángulo es demasiado grande, o empieza demasiado lejos | hazlo más pequeño |
| `Screen 'Hallway': mismatching btiles at row=2, col=2`, `Screen 'Bedroom': overlapping btiles at row=0, col=1` | un BTile del mapa no tiene todas sus celdas, o una línea se ha movido un carácter. Las filas y las columnas cuentan desde 0 en el mapa | rellena el rectángulo del BTile con su dígrafo |
| `OBSTACLE: ... Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY` | falta uno de los tres | escribe los tres |
| `OBSTACLE: ... undefined SEQUENCE 'S': btile 'Tree' has none` | el BTile no tiene ninguna secuencia con ese nombre | defínela en el BTile, o corrige el nombre |
| El héroe va de una pantalla a la otra y vuelve sin parar | llega encima de la hotzone de vuelta | cambia `DEST_HERO_X` o `DEST_HERO_Y` |
| No pasa nada en una hotzone | el héroe no entra lo suficiente en ella, o está dentro de una pared; o la regla es de otra pantalla | ver [HOTZONE](#hotzone) |
| La puerta se abre pero sigue habiendo una pared | el mapa de texto, u otra línea, tiene una pared en esas celdas | déjalas vacías |
| Hay una cosa, pero el héroe no puede acercarse a ella | las celdas vacías de su BTile también cuentan | recorta el BTile, o hazlo en dos piezas |

## Ver también

- `games/default`: `Screen01` está hecha con líneas y `Screen03` con un mapa de texto, un fuego y un
  reloj animados, y hielo rojo dañino. En `Screen01` se abre una pared cuando el héroe tiene todos los
  objetos.
- `games/tutorial`: cuatro habitaciones unidas por puertas, con `BACKGROUND` y cosas que aparecen.
- `games/mapgen`: pantallas hechas a partir de una imagen.
- El [capítulo del tutorial sobre las pantallas](../../tutorial/es/TUT050-SCREENS.md).
- [Reglas](11-RULES.md), para todo lo que pueden hacer las hotzones y los estados;
  [BTiles](05-BTILES.md); [Dibujar el mapa con MAPGEN](15-MAPGEN.md).
- Documento de diseño (en inglés): [MAP-SCREEN-DATA-DESIGN](../../design/MAP-SCREEN-DATA-DESIGN.md).
