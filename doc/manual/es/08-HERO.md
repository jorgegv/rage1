_[English version](../08-HERO.md)_

# El héroe

[Manual](README.md) · anterior: [Pantallas](07-SCREENS.md) · siguiente: [Enemigos](09-ENEMIES.md)

El héroe es el personaje que mueve el jugador. Este capítulo explica el bloque `BEGIN_HERO`: qué
aspecto tiene, a qué velocidad va, cuántas vidas tiene, y cómo dispara. También cuenta qué pasa cuando
se encuentra con paredes y enemigos, y con qué teclas se mueve.

![El héroe del juego por defecto, y tres disparos](../img/08-shots.png)

## En pocas palabras

Un juego tiene un héroe, en un fichero de `game_data/heroes/`. Este es el del juego del tutorial:

```
BEGIN_HERO
	NAME		Marcos
	SPRITE		Marcos
	COLOR		INK_WHITE
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
	ANIMATION_DELAY	3
	HSTEP		2
	VSTEP		2
	LIVES		NUM_LIVES=3 BTILE=Life
	BULLET		SPRITE=Bubble DX=3 DY=3 DELAY=0 MAX_BULLETS=2 RELOAD_DELAY=10 COLOR=INK_WHITE
END_HERO
```

| Directiva | ¿Obligatoria? | Para qué sirve |
|---|---|---|
| [`NAME`](#name-y-sprite) | sí | el nombre del héroe |
| [`SPRITE`](#name-y-sprite) | sí | sus gráficos |
| [`COLOR`](#color) | no | su color |
| [`SEQUENCE_UP`, `_DOWN`, `_LEFT`, `_RIGHT`](#la-animación) | sí | cómo anda en cada dirección |
| [`STEADY_FRAMES`](#la-animación) | no | cómo está cuando se para |
| [`ANIMATION_DELAY`](#la-animación) | sí | la velocidad de la animación |
| [`HSTEP`, `VSTEP`](#velocidad-hstep-y-vstep) | sí | a qué velocidad se mueve |
| [`LIVES`](#lives) | sí | cuántas vidas tiene |
| [`DAMAGE_MODE`](#damage_mode-salud-en-vez-de-un-solo-toque) | no | salud, y un tiempo de inmunidad después de un golpe |
| [`BULLET`](#bullet-disparar) | no | le permite disparar |

**Dónde** empieza no está aquí: cada pantalla tiene una línea `HERO` para eso. Ver
[Dónde empieza](#dónde-empieza).

## NAME y SPRITE

```
	NAME		Marcos
	SPRITE		Marcos
```

`SPRITE` es el nombre de un sprite de tu juego. Un **sprite** es un gráfico que se mueve sobre el
decorado ([capítulo 6](06-SPRITES.md)). Todos los dibujos del héroe, para las cuatro direcciones, son
frames de este único sprite. Los dos nombres pueden ser distintos.

El tamaño del sprite es el tamaño del héroe: con uno de 2x2 celdas (una **celda** son 8x8 píxeles) es
un cuadrado de 16x16 píxeles. El juego usa todo ese cuadrado para saber qué toca, también las partes
que están vacías en el dibujo.

## La animación

Una **secuencia** es una lista con nombre de los frames de un sprite, que se muestran uno detrás de
otro. El héroe necesita una para cada dirección. Se definen en el [sprite](06-SPRITES.md), y se
nombran aquí:

```
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
	ANIMATION_DELAY	3
```

- **`SEQUENCE_...`**: la secuencia que se muestra mientras el jugador mantiene esa dirección. Puedes
  usar la misma en varias, si el héroe se ve igual en todas ellas.
- **`STEADY_FRAMES`**: el número del frame que se muestra cuando se para, según la dirección en la que
  iba. Los frames cuentan desde 0. Lo que no pones es 0. Cuando empieza la partida, y después de
  perder una vida, muestra el de `DOWN`.
- **`ANIMATION_DELAY`**: cuánto tiempo se muestra cada frame mientras anda, en 1/50 de segundo. 0
  significa 256 (unos 5 segundos), así que usa 1 o más.

En diagonal muestra la secuencia de izquierda o la de derecha. Un héroe que empuja contra una pared se
queda quieto en su último frame.

## Velocidad: HSTEP y VSTEP

Los píxeles que se mueve el héroe cada vez, en horizontal (`HSTEP`) y hacia arriba o hacia abajo
(`VSTEP`):

```
	HSTEP		2
	VSTEP		1.5
```

- Se mueve como mucho 50 veces por segundo, así que `1` son 50 píxeles por segundo, y con `2` cruza la
  pantalla en unos dos segundos y medio. Si el juego tiene demasiado que hacer en una pantalla, se
  mueve menos veces.
- Puede tener decimales: `1.2`, `0.5`.
- En diagonal, el motor acorta cada paso (1 pasa a ser más o menos 0.7), así que no va más rápido que
  en línea recta.
- No pases de 8: podría saltarse una pared delgada.

## Qué pasa con los obstáculos

- No puede entrar en una celda que es un `OBSTACLE`, y no puede salir de la zona de juego.
- **Un paso que entraría en un obstáculo no se da en absoluto.** Con `HSTEP 2`, un héroe que empieza
  en un píxel impar se para un píxel antes de la pared. Con un paso de 1, 2, 4 u 8, haz que empiece en
  un múltiplo del paso, y la tocará.
- Primero se prueba arriba y abajo, y después izquierda y derecha, cada una por separado. Así que un
  héroe que va en diagonal contra una pared se desliza por ella.
- Un pasillo tiene que ser al menos tan ancho como el héroe. Si es exactamente igual de ancho, el
  jugador tiene que estar en el píxel exacto para entrar, y eso es difícil: deja una celda más.
- Pasa por encima de un `DECORATION`. Un `HARMFUL` le hace daño: ver [Pantallas](07-SCREENS.md).

## Dónde empieza

Lo dice cada pantalla, en su línea `HERO`:

```
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
```

Es el píxel de su esquina superior izquierda, que se usa cuando la partida empieza en esa pantalla y
cada vez que pierde una vida ahí. La pantalla inicial se elige en
[la configuración del juego](04-GAME-CONFIG.md). Para ir de una pantalla a otra, ver
["Unir dos pantallas"](07-SCREENS.md#unir-dos-pantallas).

## COLOR

```
	COLOR		INK_WHITE
```

Uno de `INK_BLACK`, `INK_BLUE`, `INK_RED`, `INK_MAGENTA`, `INK_GREEN`, `INK_CYAN`, `INK_YELLOW` o
`INK_WHITE`.

**En el ZX**, cada celda de la pantalla tiene solo dos colores, llamados *tinta* (el dibujo) y *papel*
(el fondo). Son el **atributo** de la celda. Un sprite se dibuja con la tinta de las celdas donde
está:

- Con `COLOR`, las celdas donde está el héroe toman esta tinta mientras él está ahí. Su papel y su
  brillo no cambian. El decorado de esas celdas también toma la tinta.
- Sin `COLOR`, el héroe se dibuja con la tinta de cada celda por la que pasa: cambia de color al
  andar. En una celda con la tinta y el papel iguales **no se le ve**.

**En el CPC** no hay atributos: cada píxel tiene un número, su *pluma* (*pen*), y cada pluma tiene un
color. Lo que hace `COLOR` depende del `CPC_MODE` del juego:

| `CPC_MODE` | Qué hace `COLOR` |
|---|---|
| `1`, `1_IMASK` | elige la pluma del sprite, cuando se compila el juego. Si varias cosas comparten el sprite con distintos colores, tiene el color que piden la mayoría |
| `1_MONO` con `CPC_PALETTE` | elige una de las plumas 1 a 3 para este sprite |
| `1_MONO` sin ella, `2` | nada: todo se dibuja con una sola pluma |
| `0`, `0_IMASK` | nada en un sprite dibujado para el CPC, que tiene sus propios colores |

Hay más sobre esto en [Color](14-COLOUR.md) y en [El Amstrad CPC](17-CPC.md). Los enemigos y las balas
tienen un `COLOR` que funciona igual.

## LIVES

```
	LIVES		NUM_LIVES=3 BTILE=Life MAX_LIVES=9
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NUM_LIVES` | sí | vidas al empezar la partida: 1 o más, y no más que `MAX_LIVES` |
| `BTILE` | sí | el [BTile](05-BTILES.md) que representa una vida. Se dibuja una vez por cada vida que queda, en la `LIVES_AREA` |
| `MAX_LIVES` | no | las más que puede tener, de 1 a 255 (255 por defecto). La acción de regla `INC_LIVES` se para ahí |

- Las vidas solo se ven si el juego tiene una `LIVES_AREA` en su [configuración](04-GAME-CONFIG.md).
  Hazla lo bastante ancha para el máximo de vidas que puede tener el héroe.
- Escribe `BTILE` aunque no tengas `LIVES_AREA`: sin él, el build falla.

### Qué pasa cuando pierde una vida

Sin `DAMAGE_MODE`, un toque de un enemigo o de un `HARMFUL` es una vida. Entonces:

- el héroe vuelve a la posición inicial de **esta** pantalla;
- los enemigos vuelven al principio de su recorrido, y las balas se quitan;
- todo lo demás se queda como estaba: el inventario, las puertas que se abrieron, los enemigos
  eliminados;
- una [regla](11-RULES.md) puede reaccionar al evento `E_HERO_DIED`, por ejemplo con un sonido.

Cuando no quedan vidas, la partida termina, y el motor llama a tu
[función GAME_OVER](12-GAME-FUNCTIONS.md).

Un enemigo toca al héroe cuando sus dos rectángulos se superponen al menos 5 píxeles, tanto en
horizontal como en vertical. Así que se perdona un roce en una esquina.

## DAMAGE_MODE: salud en vez de un solo toque

Con `DAMAGE_MODE` cada vida tiene una cantidad de salud, y cada golpe le quita una parte. La vida se
pierde cuando no queda salud.

```
	DAMAGE_MODE	HEALTH_MAX=10 ENEMY_DAMAGE=2 IMMUNITY_PERIOD=100 HEALTH_DISPLAY_FUNCTION=my_hero_display_health
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `HEALTH_MAX` | no | la salud de cada vida. De 1 a 255, 1 por defecto |
| `ENEMY_DAMAGE` | no | lo que quita cada golpe, de un enemigo o de un `HARMFUL`. De 0 a 255, 1 por defecto |
| `IMMUNITY_PERIOD` | no | después de un golpe, cuánto tiempo no le hace daño nada, en 1/50 de segundo. De 0 a 255, 0 por defecto |
| `HEALTH_DISPLAY_FUNCTION` | no | una función C tuya que muestra la salud |

- En este ejemplo cinco golpes son una vida, y después de cada golpe está a salvo durante 2 segundos.
- **Pon un `IMMUNITY_PERIOD`.** Con 0, un enemigo que atraviesa al héroe le golpea muchas veces en un
  momento, y la salud se acaba antes de que el jugador pueda apartarse.
- Cuando se pierde una vida, la salud vuelve a estar completa. El tiempo de inmunidad no empieza
  entonces.
- Un golpe que no quita la vida produce el evento `E_HERO_WAS_HIT`, y uno que sí la quita,
  `E_HERO_DIED`. Úsalos en [reglas](11-RULES.md), para sonidos y efectos.

### Mostrar la salud

El motor no dibuja la salud. Escribe una función en un fichero `.c` de `game_src/`, sin argumentos:

```c
#include "features.h"
#include "rage1/debug.h"
#include "rage1/game_state.h"

void my_hero_display_health( void ) {
    debug_out( "\nH:" );
    debug_out( i8toa( game_state.hero.health.health_amount ) );
}
```

El motor la llama cuando empieza una partida, después de cada golpe, y después de perder una vida.
Esta escribe un número en la `DEBUG_AREA`, que el juego tiene que tener en su configuración. La tuya
puede dibujar una barra, corazones, o lo que quieras: ver [Tu propio código](12-GAME-FUNCTIONS.md).

![Un juego con salud: el número de arriba](../img/zx-damage-mode.png)

## BULLET: disparar

Con una línea `BULLET`, el héroe dispara cuando el jugador pulsa fuego. Sin ella, el fuego no hace
nada.

```
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3 COLOR=INK_YELLOW
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `SPRITE` | sí | el sprite de la bala. Tiene que ser de **1x1 celdas** |
| `DX`, `DY` | sí | los píxeles que se mueve cada vez, en horizontal y hacia arriba o hacia abajo. De 1 a 127 |
| `DELAY` | sí | la espera entre movimientos, en 1/50 de segundo. 0: se mueve cada 1/50; 1: cada 2/50... |
| `MAX_BULLETS` | sí | cuántas puede haber volando a la vez |
| `RELOAD_DELAY` | sí | el tiempo mínimo entre dos disparos, en 1/50 de segundo |
| `SPRITE_FRAME_UP`, `SPRITE_FRAME_DOWN`, `SPRITE_FRAME_LEFT`, `SPRITE_FRAME_RIGHT` | no | el frame del sprite que se usa en cada dirección. 0 por defecto |
| `AUTOFIRE` | no | 1: dispara una y otra vez mientras se mantiene el fuego. 0 (por defecto): el jugador tiene que soltar el fuego y volver a pulsarlo |
| `COLOR` | no | el color de las balas, [como el del héroe](#color) |
| `WEAPON_ITEM` | no | el objeto que es el arma: ver [más abajo](#un-arma-que-hay-que-encontrar) |
| `INITIALLY_ENABLED` | no | 0, junto con `WEAPON_ITEM`. Para un héroe que puede disparar desde el principio, no lo pongas |

- Para una bala redonda basta con un frame: no pongas los `SPRITE_FRAME_...`. Para una flecha, dibuja
  cuatro frames y di cuál es cada uno: `SPRITE_FRAME_UP=0 SPRITE_FRAME_DOWN=1 SPRITE_FRAME_LEFT=2
  SPRITE_FRAME_RIGHT=3`.
- Cada bala es un sprite más, y ocupa memoria: mantén bajo `MAX_BULLETS`.
- Una bala desaparece cuando llega a un obstáculo, cuando sale de la zona de juego y cuando mata a un
  enemigo. Todas desaparecen cuando el héroe va a otra pantalla. Vuelan por encima de `DECORATION` y
  `HARMFUL`.
- Una bala mata a un enemigo: ver [Enemigos](09-ENEMIES.md).
- El evento `E_BULLET_WAS_SHOT` permite que una [regla](11-RULES.md) toque un sonido.

### Hacia dónde van los disparos

Una bala va hacia arriba, abajo, izquierda o derecha, nunca en diagonal. Va hacia donde mira el héroe:
la última dirección que mantuvo el jugador, aunque una pared no le dejara moverse. Cuando empieza la
partida, y después de perder una vida, mira hacia abajo.

Si el jugador mantiene dos direcciones a la vez, el disparo va hacia la **izquierda o la derecha**:
arriba e izquierda dispara a la izquierda, abajo y derecha dispara a la derecha. Es así incluso cuando
una pared solo deja que el héroe se mueva hacia arriba o hacia abajo. Entonces es un disparo de lado
como cualquier otro: sale junto al héroe, a media altura, se mueve según `DX`, y usa el frame de
izquierda o de derecha.

### Un arma que hay que encontrar

El héroe puede empezar sin arma y encontrarla como un [objeto](10-ITEMS.md). Nombra el objeto en la
línea `BULLET`, con `INITIALLY_ENABLED=0`:

```
	BULLET		SPRITE=Bullet02 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3 INITIALLY_ENABLED=0 WEAPON_ITEM=Knife
```

Y ponlo en alguna pantalla:

```
	ITEM		NAME=Knife	BTILE=Knife ROW=8 COL=6
```

Cuando recoge el cuchillo, puede disparar.

- Las reglas pueden dar y quitar el arma en cualquier momento, con `HERO_ENABLE_WEAPON` y
  `HERO_DISABLE_WEAPON` (ver [Reglas](11-RULES.md)).
- Solo recoger el objeto da el arma. La acción de regla `ADD_TO_INVENTORY` pone el objeto en el
  inventario pero no le permite disparar, y `REMOVE_FROM_INVENTORY` lo saca pero él puede seguir
  disparando. Añade `HERO_ENABLE_WEAPON` o `HERO_DISABLE_WEAPON` a la misma regla.
- **No escribas `INITIALLY_ENABLED=1` sin un `WEAPON_ITEM`.** No lo pongas: así es como dispara desde
  el principio. Con él, un juego que tiene objetos no compila.

## Los controles

Si no haces nada, el juego se maneja con estas teclas:

| Tecla | Qué hace |
|---|---|
| Q, A | arriba, abajo |
| O, P | izquierda, derecha |
| SPACE | fuego |
| Y | para el juego; con Y otra vez, sigue |

Un joystick, u otras teclas, se eligen en el [menú de tu juego](12-GAME-FUNCTIONS.md), que es una
función C tuya. En ella, pon el tipo de control:

```c
    game_state.controller.type = CTRL_TYPE_KEMPSTON;
```

| Tipo | Máquina | Qué es |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | las dos | el teclado (el que se usa si no dices nada) |
| `CTRL_TYPE_KEMPSTON` | solo ZX | un joystick Kempston |
| `CTRL_TYPE_SINCLAIR1` | solo ZX | un joystick en el primer puerto Sinclair |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | solo CPC | el primer y el segundo joystick |

Un tipo de la otra máquina no compila. En un juego para las dos, pon los tipos en un pequeño fichero
`.h`, y pon otro con el mismo nombre en el overlay del CPC, como hace `games/default` con
`game_src/menu_controllers.h`.

Para que el jugador elija una tecla, espera a que la pulse y guarda su código:

```c
    game_state.controller.keys.up = input_capture_scancode();
    input_wait_nokey();
```

Las teclas son `up`, `down`, `left`, `right` y `fire`. En el ZX, `input_capture_scancode()` necesita
`#include "rage1/input_capture_scancode.h"` en **un** fichero `.c` de tu `game_src/`, y solo en uno.
`games/default` tiene todo esto: el menú en `game_src/game_functions.c`, y esa línea en
`game_src/kbd.c`.

## Límites

- Un héroe por juego.
- Sus balas son de 1x1 celdas.
- 255 vidas, y 255 puntos de salud por cada una.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Hero has no HSTEP` (u otra directiva) | falta una que es obligatoria | añádela: ver la tabla [del principio](#en-pocas-palabras) |
| `Hero 'Marcos': SEQUENCE_UP: undefined sequence 'WalkUpp' for sprite 'Marcos'` | el sprite no tiene ninguna secuencia con ese nombre | comprueba el nombre, en el fichero `.gdata` del sprite |
| `HERO: ... COLOR must be one of INK_BLACK, ... , not 'WHITE'` | el color no es una de las ocho constantes | escribe `INK_WHITE` |
| `HERO: LIVES NUM_LIVES must be a number not above MAX_LIVES (3), not '5'` | más vidas al principio de las permitidas | cambia uno de los dos |
| `HERO: When BULLET is INITIALLY_ENABLED=0, a WEAPON_ITEM is needed` | un arma que no se podría encontrar nunca | añade `WEAPON_ITEM`, o quita `INITIALLY_ENABLED` |
| `Hero 'Marcos': BULLET: undefined WEAPON_ITEM 'Gun'` | ningún `ITEM` tiene ese nombre | pon un `ITEM NAME=Gun` en una pantalla |
| `Undefined identifier 'WEAPON_ITEM_NUM'` al compilar | `INITIALLY_ENABLED=1` sin un `WEAPON_ITEM` | quita `INITIALLY_ENABLED` |
| No se ve al héroe en algunos sitios | no tiene `COLOR`, y esas celdas tienen la tinta y el papel iguales | añade `COLOR` |
| Pierde toda la salud de golpe | falta `IMMUNITY_PERIOD` | ponle, por ejemplo, 50 (un segundo) |
| No puede entrar en un pasillo | es igual de ancho que él | hazlo una celda más ancho |
| Se para un píxel antes de las paredes | su posición inicial no es un múltiplo del paso | cambia `STARTUP_XPOS`, `STARTUP_YPOS`, o los `DEST_HERO_...` del salto |
| Muere en cuanto vuelve a la vida | un enemigo empieza, o pasa, por la posición inicial de esa pantalla | mueve uno de los dos |

## Ver también

- `games/default`: un héroe con cuatro secuencias y disparos, un menú con joysticks y teclas a elegir.
- `games/damage_mode`: salud, inmunidad, y una función que la muestra.
- `games/get_weapon`: un cuchillo que hay que encontrar antes de poder lanzarlo.
- `games/tutorial`: el héroe del ejemplo de arriba, y el
  [capítulo del tutorial sobre el héroe](../../tutorial/es/TUT040-HERO.md).
- [Sprites](06-SPRITES.md), [Enemigos](09-ENEMIES.md), [Objetos y crumbs](10-ITEMS.md),
  [Reglas](11-RULES.md).
