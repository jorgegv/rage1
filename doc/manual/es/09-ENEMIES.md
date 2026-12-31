_[English version](../09-ENEMIES.md)_

# Enemigos

[Manual](README.md) · anterior: [El héroe](08-HERO.md) · siguiente: [Objetos y crumbs](10-ITEMS.md)

Un enemigo es un sprite que se mueve solo por una pantalla y hace daño al héroe cuando lo toca. Cada
uno se pone con una línea `ENEMY` en su [pantalla](07-SCREENS.md). Este capítulo explica cómo hacer que
se mueva, se dé la vuelta, aparezca y muera.

![El pasillo del juego del tutorial, con un fantasma](../img/zx-tutorial-hallway.png)

## En pocas palabras

Este es el fantasma de la imagen. Sube y baja, de píxel en píxel:

```
	ENEMY		NAME=HallGhost	SPRITE=Ghost COLOR=INK_WHITE MOVEMENT=LINEAR XMIN=184 YMIN=24 XMAX=184 YMAX=136 INITX=184 INITY=40 DX=0 DY=1 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

Un `ENEMY` es una sola directiva con muchos argumentos. Puedes escribirla en una línea larga, o cortarla
con una `\` al final de cada trozo (ver [Los ficheros GDATA](03-GDATA-FILES.md)). Los argumentos pueden
ir en cualquier orden, y son estos:

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | un nombre para este enemigo; lo usan las reglas. Puede ser distinto del nombre del sprite |
| `SPRITE` | sí | el [sprite](06-SPRITES.md) que se dibuja. Muchos enemigos pueden compartir uno |
| `COLOR` | sí | su color, uno de los ocho `INK_...`: ver [Color](#color) |
| `ACTIVE` | no | 1 (por defecto): está ahí desde el principio. 0: tiene que hacerlo aparecer una regla |
| `MOVEMENT` | sí | cómo se mueve. Por ahora solo hay una forma: `LINEAR` |
| `XMIN`, `YMIN`, `XMAX`, `YMAX` | sí | el rectángulo donde se mueve, en píxeles: ver [El rectángulo](#el-rectángulo) |
| `INITX`, `INITY` | sí | dónde empieza, en píxeles. Tiene que estar dentro del rectángulo |
| `DX`, `DY` | sí | los píxeles que se mueve cada vez, en horizontal y en vertical: ver [Movimiento](#movimiento) |
| `SPEED_DELAY` | sí | cuánto tiempo pasa entre movimientos, en 1/50 de segundo. 1 es lo más rápido |
| `BOUNCE` | no | 1: se da la vuelta en los obstáculos. 0 (por defecto): pasa por encima de ellos |
| `ANIMATION_DELAY` | sí | cuánto tiempo se muestra cada frame, en 1/50 de segundo |
| `SEQUENCE_DELAY` | no | la pausa antes de que la animación vuelva a empezar, en 1/50 de segundo. 1 por defecto |
| `INITIAL_SEQUENCE` | no | la animación con la que empieza. `Main` por defecto |
| `SEQUENCE_A`, `SEQUENCE_B` | no | las animaciones de cada dirección. `Main` por defecto |
| `CHANGE_SEQUENCE_HORIZ`, `CHANGE_SEQUENCE_VERT` | no | 1: cambia entre A y B cuando se da la vuelta. 0 por defecto |

El build se para si falta uno de los argumentos obligatorios, si un nombre está mal escrito, o si un
valor no puede ser correcto. El mensaje dice qué argumentos hay.

## El rectángulo

Un enemigo se mueve dentro de un rectángulo, y se da la vuelta cuando llega a un lado. El rectángulo es
para la **esquina superior izquierda** del sprite, no para todo él:

![El rectángulo de un enemigo: la línea continua es para su esquina superior izquierda, la discontinua es todo lo que ocupa](../img/09-enemy-box.png)

El fantasma de la imagen tiene `XMIN=8 YMIN=8 XMAX=232 YMAX=159`. La línea continua es el rectángulo: su
esquina nunca sale de él. La línea discontinua es todo el espacio que puede ocupar, porque su dibujo
llega 16 píxeles más a la derecha y hacia abajo.

Así que, para que un enemigo no salga de una habitación, resta su tamaño en los lados derecho e
inferior:

- `XMIN` e `YMIN` son el primer píxel de la habitación.
- `XMAX` es el último píxel de la habitación, más 1, menos el ancho del sprite. `YMAX` es lo mismo con
  su alto.

Para un sprite de 16x16 en la zona de juego por defecto, cuyas columnas van de la 1 a la 30 (píxeles 8 a
247), `XMAX` puede llegar hasta `248 - 16 = 232`, como en el fantasma de la imagen. Con 233, en el extremo
derecho se saldría 1 píxel del borde de la zona de juego.

Si el enemigo no se mueve en una dirección, escribe su posición en los dos límites. El fantasma del
pasillo tiene `DX=0`, y sus `XMIN`, `XMAX` e `INITX` son todos 184:

![El recorrido del fantasma en el pasillo](../img/09-enemy-vertical.png)

## Movimiento

`DX` es cuántos píxeles se mueve cada vez en horizontal, y `DY` cuántos en vertical. Un número positivo
va hacia la derecha o hacia abajo; uno negativo, hacia la izquierda o hacia arriba. Van de -128 a 127, y
el signo solo dice cómo empieza: cambia cada vez que se da la vuelta.

`SPEED_DELAY` es cuánto espera entre movimientos, en 1/50 de segundo:

| `DX` | `SPEED_DELAY` | Velocidad |
|---|---|---|
| 1 | 1 | 50 píxeles por segundo |
| 2 | 1 | 100 píxeles por segundo |
| 1 | 2 | 25 píxeles por segundo |
| 4 | 4 | 50 píxeles por segundo, pero a saltos |

Para un movimiento suave, usa pasos pequeños y esperas cortas. Un 0 en `SPEED_DELAY` significa 256, unos
5 segundos entre movimientos.

Estos son los tipos de movimiento que puedes hacer con esto. Para que las líneas sean cortas, faltan los
últimos argumentos: pon en todas `ANIMATION_DELAY=10 BOUNCE=0`, por ejemplo.

**Horizontal**: `DY=0`, y el mismo número en `YMIN`, `YMAX` e `INITY`.

```
	ENEMY	NAME=Guard SPRITE=Ghost COLOR=INK_RED MOVEMENT=LINEAR XMIN=80 YMIN=16 XMAX=160 YMAX=16 INITX=80 INITY=16 DX=2 DY=0 SPEED_DELAY=1
```

**Vertical**: `DX=0`, y el mismo número en `XMIN`, `XMAX` e `INITX`.

```
	ENEMY	NAME=Lift SPRITE=Ghost COLOR=INK_CYAN MOVEMENT=LINEAR XMIN=16 YMIN=96 XMAX=16 YMAX=152 INITX=16 INITY=96 DX=0 DY=1 SPEED_DELAY=2
```

**Diagonal**: los dos números. Rebota en los cuatro lados de su rectángulo, como una pelota. Con números
distintos es más difícil adivinar su recorrido.

```
	ENEMY	NAME=Bat SPRITE=Ghost COLOR=INK_MAGENTA MOVEMENT=LINEAR XMIN=64 YMIN=112 XMAX=200 YMAX=152 INITX=80 INITY=120 DX=1 DY=2 SPEED_DELAY=1
```

**Quieto, pero animado**: los dos a 0. Sirve para un fuego o una planta que muerde, y hace daño como
cualquier otro enemigo.

```
	ENEMY	NAME=Fire SPRITE=Ghost COLOR=INK_YELLOW MOVEMENT=LINEAR XMIN=216 YMIN=120 XMAX=216 YMAX=120 INITX=216 INITY=120 DX=0 DY=0 SPEED_DELAY=1
```

Si es una cosa quieta que el héroe no tiene que matar, un BTile `HARMFUL` animado hace lo mismo y cuesta
menos: ver [Pantallas](07-SCREENS.md).

### Los obstáculos: BOUNCE

Un enemigo siempre se da la vuelta en los lados de su rectángulo. `BOUNCE` dice qué hace en los
obstáculos que se encuentra antes:

- `BOUNCE=0`: pasa por encima de ellos, como un fantasma o una abeja.
- `BOUNCE=1`: se da la vuelta, como si fueran un lado del rectángulo.

Con `BOUNCE=1` busca obstáculos solo en las esquinas de su sprite. Un enemigo de 2 celdas o más puede
pasar por encima de un obstáculo pequeño que quede en mitad de uno de sus lados.

`BOUNCE=0` da menos trabajo a la máquina. Si el recorrido del enemigo está libre, úsalo.

## Animación

La animación de un enemigo no se para nunca, aunque él no se mueva. Una **secuencia** es una lista con
nombre de los frames de un sprite, y cada sprite tiene una llamada `Main` con todos sus frames, en orden.
Es la que se usa si no dices otra, así que para la mayoría de los enemigos basta con esto:

```
	... ANIMATION_DELAY=10
```

- `ANIMATION_DELAY` es cuánto tiempo se muestra cada frame. 10 son 5 frames por segundo.
- `SEQUENCE_DELAY` es la pausa antes de que la animación vuelva a empezar. Durante la pausa, un enemigo
  que está quieto conserva el último frame, y uno que se mueve muestra el primer frame a partir de su
  siguiente movimiento. Úsala para algo que parpadea de vez en cuando. 1 (el valor por defecto) es sin
  pausa.
- En los dos, 0 significa 256, unos 5 segundos.
- Para empezar con otra secuencia, escribe `INITIAL_SEQUENCE=<name>`.

### Mirar hacia donde va

Una abeja que vuela hacia la derecha tiene que mirar a la derecha. Define dos secuencias en el
[sprite](06-SPRITES.md), una para cada dirección, y dile al enemigo que cambie de una a otra cuando se da
la vuelta:

```
	ENEMY		NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
```

| Argumento | Qué es |
|---|---|
| `CHANGE_SEQUENCE_HORIZ=1` | cambia cuando se da la vuelta a la izquierda o a la derecha |
| `CHANGE_SEQUENCE_VERT=1` | cambia cuando se da la vuelta hacia arriba o hacia abajo |
| `SEQUENCE_A` | la que se muestra mientras va a la derecha (`HORIZ`) o hacia abajo (`VERT`) |
| `SEQUENCE_B` | la que se muestra mientras va a la izquierda (`HORIZ`) o hacia arriba (`VERT`) |
| `INITIAL_SEQUENCE` | la que se muestra hasta que se da la vuelta por primera vez |

- **`INITIAL_SEQUENCE` tiene que ser la de su primera dirección**: A si `DX` empieza siendo positivo, B
  si empieza siendo negativo. Si no, vuela hacia atrás hasta que se da la vuelta por primera vez.
- Usa solo uno de los dos `CHANGE_...` en un enemigo, nunca los dos. Para uno que se mueve en diagonal,
  lo natural es `CHANGE_SEQUENCE_HORIZ`.

### Ahorrar tiempo con ENEMY_FRAME_ON_MOVE

Si un enemigo cambia de frame entre dos movimientos, el motor tiene que dibujarlo una vez más. Con
`ENEMY_FRAME_ON_MOVE 1`, en la configuración del juego, el frame nuevo espera al siguiente movimiento, y
un juego con muchos enemigos va más rápido: ver [La configuración del juego](04-GAME-CONFIG.md).

## Color

`COLOR` es `INK_BLACK`, `INK_BLUE`, `INK_RED`, `INK_MAGENTA`, `INK_GREEN`, `INK_CYAN`, `INK_YELLOW` o
`INK_WHITE`, y un enemigo tiene que tenerlo.

- **En el ZX**, las celdas (cuadrados de 8x8 píxeles) donde está el enemigo toman esta tinta. El decorado
  de esas celdas también la toma mientras el enemigo está ahí. El color de su fondo no cambia, así que
  elige un color que se vea sobre él.
- **En el CPC** depende del modo de vídeo: elige la pluma del sprite, o no hace nada.

Es lo mismo que para el héroe, en cuyo capítulo están [los detalles](08-HERO.md#color). Tres enemigos
pueden compartir un sprite y tener tres colores. (En el CPC, en los modos 1 y `1_IMASK`, todos tendrían el
mismo: ahí, haz un sprite para cada color.)

## Enemigos que aparecen y desaparecen

Un enemigo con `ACTIVE=0` no está en la pantalla cuando empieza la partida. Lo trae una
[regla](11-RULES.md):

```
	ENEMY	NAME=Ghost SPRITE=Ghost COLOR=INK_GREEN ACTIVE=0 MOVEMENT=LINEAR XMIN=176 YMIN=16 XMAX=232 YMAX=16 INITX=200 INITY=16 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=0
```

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	ENABLE_ENEMY Ghost
END_RULE
```

`DISABLE_ENEMY Ghost` se lo lleva.

- Todos los enemigos se pueden activar y desactivar, así que aquí escribes `ACTIVE=0` **solo**. Es
  distinto de los obstáculos y las hotzones de una [pantalla](07-SCREENS.md), que necesitan también
  `CAN_CHANGE_STATE`.
- No escribas `ACTIVE=1`: es el valor por defecto.
- Un enemigo que se desactivó y se vuelve a activar sigue desde donde estaba.
- Una regla solo puede nombrar los enemigos de su propia pantalla.
- El estado se conserva cuando el héroe sale de la pantalla y vuelve.
- `ENABLE_ENEMY` no devuelve a la vida a uno que ha muerto.

## Matarlos

Si el héroe [puede disparar](08-HERO.md#bullet-disparar), una bala mata a un enemigo. No vuelve hasta que
empieza una partida nueva, ni siquiera si el héroe sale de la pantalla o pierde una vida.

En las [reglas](11-RULES.md) puedes usar:

- el evento `E_ENEMY_WAS_HIT`, por ejemplo para tocar un sonido;
- `ENEMIES_ALIVE_...` y `ENEMIES_KILLED_...`, que comparan el número de enemigos con otro número;
- el flag `F_GAME_ALL_ENEMIES_KILLED`, que se activa cuando no queda ninguno.

Cuentan los enemigos de **todo el juego**, no los de la pantalla. Uno con `ACTIVE=0` no cuenta como vivo
hasta que se activa.

## Cuando entra el héroe

Cada vez que el héroe entra en una pantalla, o pierde una vida en ella, sus enemigos vuelven a `INITX`,
`INITY`. Pon ese sitio lejos de las puertas, y del lugar donde aparece el héroe.

Un enemigo hace daño al héroe cuando sus rectángulos se superponen al menos 5 píxeles, tanto en
horizontal como en vertical. Lo que pasa entonces está en [El héroe](08-HERO.md).

## Límites

- Cada `ENEMY` cuenta como una de las 255 cosas con estado que puede tener una [pantalla](07-SCREENS.md).
- Mucho antes de eso, la máquina se vuelve más lenta: todos los enemigos de la pantalla se dibujan muchas
  veces por segundo. Prueba tu pantalla con todos sus enemigos en cuanto puedas. En [La configuración
  del juego](04-GAME-CONFIG.md) están los parámetros que hacen más rápidos los sprites, y la memoria que
  usan se explica en [Memoria](16-MEMORY.md).

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `ENEMY: ... missing COLOR argument`, u otro | falta un argumento obligatorio | añádelo |
| `Screen 'Garden': undefined sprite 'Wasp' for enemy 'Bee1'` | ningún sprite tiene ese nombre | compruébalo: las mayúsculas y las minúsculas son distintas |
| `ENEMY: ... ENEMY Bee1: sequence specified with SEQUENCE_A is not defined: sprite 'Bee' has no sequence 'Fly'` | el sprite no tiene esa secuencia | defínela en el sprite, o corrige el nombre |
| `ENEMY: ... unknown argument SPEEDDELAY` | el nombre está mal escrito | compáralo con [la tabla](#en-pocas-palabras) |
| `ENEMY: ... MOVEMENT must be LINEAR, not 'SINE'`, `COLOR must be one of INK_BLACK, ..., not 'WHITE'` | solo existe ese tipo de movimiento; el color es uno de los ocho nombres `INK_` | corrígelo |
| `ENEMY: ... XMIN=200 is greater than XMAX=184` | los límites del rectángulo están al revés | cámbialos de sitio |
| `ENEMY: ... its box is out of the screen: ...`, o `XMAX=300 is too big, XMAX must be 0..255` | el rectángulo no está en la pantalla; o, en el ZX, un número es mayor que 255 | corrígelo: ver [El rectángulo](#el-rectángulo) |
| `Warning: ENEMY: ... nothing of it is in the GAME_AREA, ...` | el rectángulo no está en la zona de juego, así que el enemigo no se verá nunca. No para el build | si no lo querías así, corrige el rectángulo |
| El enemigo se mete en la pared de la derecha o en la de abajo | el rectángulo es para su esquina superior izquierda | resta el tamaño del sprite a `XMAX`, `YMAX`: ver [El rectángulo](#el-rectángulo) |
| Pasa por encima de las paredes | `BOUNCE` es 0 | escribe `BOUNCE=1`, o haz más pequeño el rectángulo |
| Se mueve a saltos, o muy despacio | `SPEED_DELAY` es grande, o es 0 | usa 1 o 2 |
| Vuela hacia atrás al principio | `INITIAL_SEQUENCE` no es la de su primera dirección | escribe la otra |
| Nunca cambia de secuencia | falta `CHANGE_SEQUENCE_HORIZ=1` (o `VERT`) | añádelo |
| El héroe pierde vidas al entrar | el enemigo empieza cerca de la puerta | cambia `INITX`, `INITY` |

## Ver también

- `games/tutorial`: el fantasma del pasillo y las abejas del jardín, con una secuencia para cada
  dirección. Se explica en el [capítulo del tutorial sobre los
  enemigos](../../tutorial/es/TUT080-ENEMIES.md).
- `games/default`: enemigos en diagonal, que rebotan en los obstáculos.
- [Sprites](06-SPRITES.md), para sus gráficos y secuencias; [Reglas](11-RULES.md);
  [Color](14-COLOUR.md).
