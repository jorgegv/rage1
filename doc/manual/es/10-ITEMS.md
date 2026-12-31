_[English version](../10-ITEMS.md)_

# Objetos y crumbs

[Manual](README.md) · anterior: [Enemigos](09-ENEMIES.md) · siguiente: [Reglas](11-RULES.md)

Hay dos tipos de cosas que el héroe puede recoger. Un **objeto** es algo especial, que guarda en su
inventario y que abre o cambia cosas: una llave, un mapa, un arma. Un **crumb** ("miga", una cosa pequeña
que se recoge) es una de muchas cosas iguales que solo se cuentan: monedas, píldoras, estrellas. Este
capítulo explica los dos.

![El salón del juego del tutorial, con un camión de juguete para recoger](../img/zx-tutorial-livingroom.png)

## En pocas palabras

| | `ITEM` | `CRUMB` |
|---|---|---|
| Úsalo para | llaves, herramientas, armas, tesoros | monedas, comida, puntos |
| Cuántos | 16 en el juego | los que quieras, de hasta 16 tipos |
| Cuando se recoge | va al inventario, y se muestra ahí | su tipo cuenta uno más |
| Preguntas por él con | una regla | una función C |

Los dos son líneas de una [pantalla](07-SCREENS.md):

```
	ITEM		NAME=Key	BTILE=MagicKey	ROW=8 COL=8
	CRUMB		NAME=Coin1	TYPE=Coin	ROW=8 COL=10
	CRUMB		NAME=Coin2	TYPE=Coin	ROW=8 COL=12
```

En los dos, `ROW` y `COL` son la **celda** (un cuadrado de 8x8 píxeles) de la esquina superior izquierda,
contada desde la esquina de la pantalla. Y los dos se recogen en cuanto el héroe toca una de sus celdas:
no hay que pulsar ninguna tecla.

## ITEM

Pone un objeto en una pantalla.

```
	ITEM		NAME=Heart	BTILE=Heart	ROW=3 COL=6
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | su nombre. No puede tenerlo ningún otro objeto del juego |
| `BTILE` | sí | el [BTile](05-BTILES.md) que se dibuja, en la pantalla y en el inventario |
| `ROW`, `COL` | sí | la celda de su esquina superior izquierda |

Un objeto no necesita más. No tiene `ACTIVE`, ni número: se lo da el motor.

Cuando el héroe lo toca:

- desaparece de la pantalla, y no vuelve hasta una partida nueva;
- se muestra en la zona de inventario;
- produce el evento `E_ITEM_WAS_GRABBED`, para que una [regla](11-RULES.md) pueda tocar un sonido;
- si en ese momento tiene todos los objetos del juego, se activa el flag `F_GAME_GOT_ALL_ITEMS`, y se
  queda activado.

Las celdas donde estaba toman el color de fondo. Si estaba encima de un `BACKGROUND`, queda un hueco en
la hierba hasta que la pantalla se vuelve a dibujar.

### La zona de inventario

Un juego con objetos necesita un sitio donde mostrarlos, en su [configuración](04-GAME-CONFIG.md):

```
	INVENTORY_AREA	TOP=23 LEFT=21 BOTTOM=23 RIGHT=30
```

![Las vidas a la izquierda, y una llave y un corazón en el inventario a la derecha](../img/10-inventory.png)

Los objetos se dibujan en ella uno al lado de otro, desde la izquierda. Su orden es siempre el mismo, da
igual cuál recoja primero. Lo que no cabe no se ve, pero el héroe lo tiene. Hazla tan alta como tu objeto
más alto, y tan ancha como todos los que puede llevar a la vez.

### El nombre de un objeto en las reglas

Para cada objeto hay una constante, `INVENTORY_ITEM_` y su nombre en mayúsculas. `NAME=Key` es
`INVENTORY_ITEM_KEY`, y `NAME=RedKey` es `INVENTORY_ITEM_REDKEY`. Úsala en las [reglas](11-RULES.md):

| En una regla | Qué hace |
|---|---|
| `CHECK ITEM_IS_OWNED INVENTORY_ITEM_KEY` | se cumple si tiene la llave |
| `CHECK ITEM_IS_NOT_OWNED INVENTORY_ITEM_KEY` | se cumple si no la tiene |
| `DO ADD_TO_INVENTORY INVENTORY_ITEM_KEY` | le da la llave |
| `DO REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY` | le quita la llave |

- **Para pedir dos objetos, escribe dos líneas `CHECK`.** `ITEM_IS_OWNED` con dos objetos unidos con `|`
  se cumple si tiene **cualquiera** de ellos.
- `ADD_TO_INVENTORY` no quita el objeto de su pantalla, y `REMOVE_FROM_INVENTORY` no lo devuelve a ella.
- Cada objeto tiene que tener una línea `ITEM` en alguna pantalla. Si es algo que solo da una regla, por
  ejemplo el premio de otra acción, ponlo en una pantalla a la que el héroe no pueda llegar.
- Un objeto también puede ser el arma del héroe: ver [El
  héroe](08-HERO.md#un-arma-que-hay-que-encontrar).

## Receta: usar un objeto en un sitio

En el juego del tutorial, Marcos deja su pelota en su sitio en el dormitorio. Al principio solo hay un
contorno. Cuando llega con la pelota, el contorno desaparece, la pelota aparece, y él ya no la lleva.

![Tres juguetes en su sitio](../../tutorial/img/100-toys-in-place.png)

Necesitas dos BTiles en las mismas celdas, uno activo y el otro no, y una hotzone (una zona invisible)
encima de ellos:

```
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

Y una regla:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE BallPlace
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_BALL
	DO	DISABLE_BTILE BallPlace
	DO	ENABLE_BTILE BallInPlace
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_BALL
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
	DO	FLOW_VAR_INC VAR_ID=0
END_RULE
```

- `REMOVE_FROM_INVENTORY` hace además que la regla se ejecute solo una vez: la siguiente vez, ya no tiene
  la pelota.
- `DISABLE_BTILE` va antes que `ENABLE_BTILE`, porque los dos están en las mismas celdas.
- La hotzone es 8 píxeles más alta que el sitio, para que la pelota aparezca antes de que él lo pise. Es
  un obstáculo, y podría quedar atrapado.
- El objeto y el obstáculo usan el mismo BTile, `Ball`.
- La última línea cuenta los juguetes que están en su sitio, en una variable del juego. Otra regla
  pregunta por `VALUE=3` y termina la partida:

```
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
	DO	END_OF_GAME
```

Una puerta que se abre con una llave es lo mismo con otros nombres: ver
["Una puerta que se abre"](07-SCREENS.md#una-puerta-que-se-abre).

## Receta: encontrar todos los objetos

Si la partida termina, o se abre una salida, cuando el héroe tiene todos los objetos a la vez, no hace
falta que preguntes por cada uno:

```
BEGIN_RULE
	SCREEN	Screen01
	WHEN	GAME_LOOP
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	ENABLE_HOTZONE ExitGame
END_RULE
```

El flag no se activa si el héroe gasta algún objeto antes de encontrar el último. En ese caso, cuéntalos
con una variable, como arriba.

## CRUMB_TYPE

Los crumbs se definen en dos pasos. Primero, en la [configuración del juego](04-GAME-CONFIG.md), una línea
`CRUMB_TYPE` por cada tipo de crumb:

```
	CRUMB_TYPE	NAME=Coin	BTILE=Coin	ACTION_FUNCTION=coin_grabbed
	CRUMB_TYPE	NAME=Gem	BTILE=Gem	REQUIRED_ITEMS=INVENTORY_ITEM_KEY|INVENTORY_ITEM_BAG
	CRUMB_TYPE	NAME=RedPill	BTILE=RedPill
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | el nombre del tipo |
| `BTILE` | sí | el [BTile](05-BTILES.md) de todos los crumbs de este tipo |
| `REQUIRED_ITEMS` | no | los objetos que tiene que tener el héroe para recogerlo. Une varios con `\|`, sin espacios: los necesita **todos** |
| `ACTION_FUNCTION` | no | una función C tuya, que se llama por cada uno que recoge: ver [más abajo](#hacer-algo-con-cada-crumb) |
| `CODESET` | no | dónde está la función, en las máquinas con 128K: `home` (por defecto) o el número de un codeset. Ver [Memoria](16-MEMORY.md) |
| `FILE` | no | el fichero de la función. Se acepta, pero no se usa: se compilan todos los ficheros C de `game_src/` |

Si no tiene los `REQUIRED_ITEMS`, el héroe pasa por encima del crumb y este se queda ahí.

## CRUMB

Después, una línea en la pantalla por cada crumb:

```
	CRUMB		NAME=Crumb01	TYPE=RedPill ROW=5 COL=13
	CRUMB		NAME=Crumb02	TYPE=RedPill ROW=5 COL=16
	CRUMB		NAME=Crumb03	TYPE=RedPill ROW=5 COL=19
	CRUMB		NAME=Crumb04	TYPE=RedPill ROW=5 COL=22
```

![Cuatro crumbs del mismo tipo](../img/10-crumbs.png)

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | un nombre para este |
| `TYPE` | sí | el nombre de un `CRUMB_TYPE` |
| `ROW`, `COL` | sí | la celda de su esquina superior izquierda |

Cuando el héroe lo toca, desaparece hasta una partida nueva, y:

1. el contador de su tipo sube uno;
2. se llama a la `ACTION_FUNCTION` del tipo, si la hay;
3. se produce el evento `E_CRUMB_WAS_GRABBED`, y una [regla](11-RULES.md) puede reaccionar a él.

Los crumbs no van al inventario y no necesitan una `INVENTORY_AREA`.

Un sonido para todos los crumbs solo necesita una regla:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_CRUMB_WAS_GRABBED
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

Una regla sobre un evento tiene que llevar `SCREEN __EVENTS__`: ver [Reglas](11-RULES.md). El evento no
dice de qué tipo era el crumb, y dos crumbs tocados en el mismo momento producen un solo evento. Para
distinguirlos, o para contarlos, usa la función o el contador.

## Hacer algo con cada crumb

La función de `ACTION_FUNCTION` está en un fichero `.c` de tu `game_src/`. Tiene que tener esta forma, con
el nombre que quieras:

```c
void coin_grabbed( struct crumb_info_s *c );
```

Esta da una vida por cada 10 monedas:

```c
#include "features.h"
#include "rage1/crumb.h"
#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "game_data.h"

void coin_grabbed( struct crumb_info_s *c ) {
    if ( c->counter % 10 == 0 ) {
        game_state.hero.health.num_lives++;
        hero_update_lives_display();
    }
}
```

`c` es el **tipo** del crumb, no el crumb que se ha recogido: la función no puede saber cuál era, ni dónde
estaba. Los campos útiles son:

| Campo | Qué es |
|---|---|
| `c->counter` | cuántos de este tipo ha recogido en esta partida, contando este. Hasta 65535 |
| `c->btile_num` | el número de su BTile |
| `c->required_items` | los objetos que necesita |

No hace falta que declares la función: lo hace el build, en `game_data.h`.

## Preguntar cuántos hay

Todos los contadores vuelven a 0 cuando empieza una partida nueva. Para leer uno desde cualquier función
C, usa `CRUMB_TYPE_` y el nombre del tipo en mayúsculas:

```c
    all_crumb_types[ CRUMB_TYPE_COIN ].counter
```

En las reglas no hay ninguna condición para los contadores, pero una regla puede llamar a una función tuya
que lo mire (ver [Tu propio código](12-GAME-FUNCTIONS.md)):

```c
uint8_t coins_at_least( uint8_t param ) {
    return ( all_crumb_types[ CRUMB_TYPE_COIN ].counter >= param );
}
```

## Receta: recoger 20 monedas para ganar

Con la función de arriba, solo falta esta regla:

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	CALL_CUSTOM_FUNCTION NAME=coins_at_least PARAM=20
	DO	END_OF_GAME
END_RULE
```

Si el juego tiene un solo tipo de crumb, también puedes hacerlo sin código C. Cuenta los eventos en una
variable del juego:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_CRUMB_WAS_GRABBED
	DO	FLOW_VAR_INC VAR_ID=1
END_RULE

BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=1 VALUE=20
	DO	END_OF_GAME
END_RULE
```

En ese caso separa bien los crumbs, porque dos que se tocan en el mismo momento aquí cuentan como uno.

## Límites

| Qué | Límite |
|---|---|
| Objetos en un juego | 16 |
| Tipos de crumb | 16. El build no lo comprueba |
| Crumbs en una pantalla | cada uno cuenta para las 255 cosas con estado que puede tener una [pantalla](07-SCREENS.md) |

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Items: 18 items defined, the maximum is 16` | demasiados objetos | convierte en crumbs los que solo se cuentan |
| `ITEM: ... duplicate ITEM name 'Ball'` | dos objetos con el mismo nombre, quizá en pantallas distintas | cambia uno |
| `Screen 'LivingRoom': undefined btile 'Trukc' for item 'Truck'` | ningún BTile tiene ese nombre | corrígelo |
| `Game Config: using INVENTORY feature, but no INVENTORY_AREA defined` | el juego tiene objetos y ningún sitio donde mostrarlos | añade una `INVENTORY_AREA` a la configuración |
| `CRUMB: ... undefined crumb TYPE 'Coin'` | no hay ningún `CRUMB_TYPE` con ese nombre | añádelo a la configuración del juego |
| `CRUMB_TYPE: ... BTILE field is mandatory` | falta `BTILE` | añádelo |
| `Game Config: CRUMB_TYPE 'Coin': undefined BTILE 'Coin'` | ningún BTile tiene ese nombre | corrígelo |
| `CRUMB_TYPE: ... invalid CODESET '9', it must be 'home' or in range 0..0` | no hay un codeset 9 | usa uno que exista, o no lo pongas |
| El compilador dice que `INVENTORY_ITEM_KEY` no está definido | ningún `ITEM` se llama `Key` | comprueba el nombre, y que el objeto está en alguna pantalla |
| El compilador no encuentra la función de un crumb | el nombre en el fichero `.c` es distinto | escribe el mismo en los dos sitios |
| El héroe no puede recoger un crumb | no tiene todos sus `REQUIRED_ITEMS` | funciona así: dale antes los objetos |
| Una regla que pide dos objetos funciona con uno solo | están unidos con `\|` | escribe dos líneas `CHECK` |
| Un objeto se recoge pero no se ve en el inventario | la zona es demasiado pequeña | hazla más grande |

## Ver también

- `games/tutorial`: tres objetos con un sitio para cada uno, y el
  [capítulo del tutorial sobre el inventario](../../tutorial/es/TUT090-INVENTORY.md).
- `games/default`: objetos, crumbs, y una salida que se abre con todos los objetos.
- `games/crumbs`: una pantalla con crumbs.
- `games/get_weapon`: un objeto que es un arma.
- [Pantallas](07-SCREENS.md), [Reglas](11-RULES.md), [Tu propio código](12-GAME-FUNCTIONS.md).
- Documentos de diseño (en inglés): [RECIPES](../../design/RECIPES.md) y
  [GAME-EVENTS](../../design/GAME-EVENTS.md).
