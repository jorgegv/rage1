_[English version](../11-RULES.md)_

# Reglas

[Manual](README.md) · anterior: [Objetos y crumbs](10-ITEMS.md) · siguiente: [Tu propio código](12-GAME-FUNCTIONS.md)

Las reglas son la lógica de tu juego: *cuando el héroe toca la puerta, va a la habitación siguiente*;
*cuando tiene los tres juguetes, se gana la partida*. Se escriben en ficheros GDATA, sin nada de código
C. Este capítulo explica cómo funciona una regla, todo lo que una regla puede comprobar, todo lo que
puede hacer, y cómo escribir las reglas que necesitan la mayoría de los juegos.

![Una regla del juego del tutorial da una vida extra y muestra un mensaje](../../tutorial/img/110-bonus.png)

## En pocas palabras

Una regla dice **dónde** funciona (una pantalla), **cuándo** se mira, qué tiene que cumplirse
(**CHECK**) y qué hacer entonces (**DO**):

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

En la pantalla `Bedroom`, todo el rato, si el héroe está encima de la hotzone `DoorEast`, llévalo a la
pantalla `Hallway`. (Una *hotzone* es un rectángulo invisible de una pantalla: ver
[Pantallas](07-SCREENS.md).)

Pon tus reglas en ficheros del directorio `game_data/flow/`. Vale cualquier nombre que termine en
`.gdata`; un fichero por pantalla, con el nombre de la pantalla, es un buen orden. Un fichero puede
tener todas las reglas que quieras.

## Las partes de una regla

| Línea | ¿Obligatoria? | Qué es |
|---|---|---|
| `BEGIN_RULE` | sí | Empieza la regla |
| `SCREEN <name>` | sí, excepto con `WHEN GAME_EVENT` | La pantalla donde funciona la regla |
| `WHEN <moment>` | sí | `ENTER_SCREEN`, `EXIT_SCREEN`, `GAME_LOOP` o `GAME_EVENT <event>` |
| `CHECK <check>` | no, las que quieras | Una condición |
| `DO <action>` | sí, una o más | Algo que hacer |
| `END_RULE` | sí | Termina la regla |

* Las condiciones se miran en el orden en que las escribes. Tienen que cumplirse todas. En la primera
  que es falsa se acaba la regla, y las demás condiciones no se miran. Así que pon primero la que es
  falsa casi siempre: el juego va más rápido.
* Una regla sin ningún `CHECK` hace siempre sus acciones.
* Las acciones se hacen en el orden en que las escribes.
* No hay "o" ni "si no". Para "A o B", escribe dos reglas con las mismas acciones (solo los eventos
  de un `WHEN GAME_EVENT` pueden ser varios). Para "si no",
  escribe otra regla con la condición contraria: la mayoría tienen una (`..._IS_SET` y
  `..._IS_RESET`, `ITEM_IS_OWNED` e `ITEM_IS_NOT_OWNED`).
* Una regla pertenece a una pantalla, excepto las reglas de [eventos](#eventos), que funcionan en
  todas. Para otra cosa que tiene que funcionar en todas las pantallas,
  escribe la regla una vez para cada una, o usa una función tuya que se ejecuta en cada vuelta del
  bucle (`USER_GAME_LOOP`, en [Tu propio código](12-GAME-FUNCTIONS.md)).

### WHEN: el momento

| Momento | Cuándo se mira la regla |
|---|---|
| `GAME_LOOP` | En cada vuelta del *bucle del juego*, mientras el héroe está en la pantalla |
| `ENTER_SCREEN` | Una vez, cuando el héroe entra en la pantalla. En la primera pantalla, también cuando empieza una partida |
| `EXIT_SCREEN` | Una vez, cuando el héroe sale de la pantalla para ir a otra |
| `GAME_EVENT <event>` | Cuando ocurre ese evento, en cualquier pantalla: ver [Eventos](#eventos) |

El *bucle del juego* es lo que el motor repite todo el rato mientras juegas: lo mueve todo, lo dibuja,
y vuelve a empezar. Da como mucho 50 vueltas por segundo. Si hay demasiado que hacer en una vuelta, va
más despacio.

Las reglas `GAME_LOOP` se ejecutan muchas veces por segundo, así que una pantalla con muchas de ellas
hace el juego más lento. Si algo se tiene que hacer una sola vez cuando entra el héroe, usa
`ENTER_SCREEN`.

Cuando el héroe va de una pantalla a otra, este es el orden:

1. las reglas `EXIT_SCREEN` de la pantalla vieja
2. se dibuja la pantalla nueva, y se coloca al héroe en ella
3. las reglas `ENTER_SCREEN` de la pantalla nueva

### El orden de las reglas

Las reglas de una pantalla para el mismo momento se ejecutan en el orden en que están escritas en su
fichero. Si están en varios ficheros, van primero las del fichero cuyo nombre va primero
([el orden de los ficheros](03-GDATA-FILES.md#ficheros)). Una regla ve lo que han cambiado las reglas
anteriores: si la primera activa un flag, la segunda lo encuentra activado. Si dos reglas forman una
cadena, es más claro escribirlas juntas en un fichero.

Esto es lo que pasa en cada vuelta del bucle del juego:

1. las reglas `GAME_LOOP` de la pantalla; después de ellas, si alguna ha pedido un cambio de pantalla,
   el cambio
2. se mueven los enemigos, después los disparos, y después el héroe, que además recoge lo que toca
3. el motor mira qué ha tocado a qué
4. las reglas `GAME_EVENT`, si ha habido algún [evento](#eventos)
5. tu función `USER_GAME_LOOP`, si tienes una
6. se dibuja todo, y suenan los efectos que se han pedido

## Condiciones

Después del nombre de la condición, en la misma línea, va un flag, un número o un nombre. Los números
pueden ser decimales (`16`) o hexadecimales (`0x10`), excepto el `PEN` y el `FW` de `CPC_SET_INK`, que
tienen que ser decimales.

### El héroe

| Condición | Se cumple cuando |
|---|---|
| `HERO_OVER_HOTZONE <name>` | El héroe está encima de esa hotzone de la pantalla, y la hotzone está activa |
| `LIVES_EQUAL <n>` | El héroe tiene exactamente `n` vidas (de 0 a 255) |
| `LIVES_MORE_THAN <n>` | Tiene más de `n` |
| `LIVES_LESS_THAN <n>` | Tiene menos de `n` |

```
	CHECK	HERO_OVER_HOTZONE BallPlace
	CHECK	LIVES_LESS_THAN 3
```

Para `HERO_OVER_HOTZONE` el héroe tiene que entrar unos píxeles (5) en la hotzone: no basta con tocar
el borde. No hagas hotzones de menos de 8 píxeles de grosor.

### Las cosas que lleva

| Condición | Se cumple cuando |
|---|---|
| `ITEM_IS_OWNED <item>` | El héroe tiene el objeto |
| `ITEM_IS_NOT_OWNED <item>` | No lo tiene |

```
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_BALL
```

El objeto se escribe `INVENTORY_ITEM_` y el `NAME` del objeto en mayúsculas: para `ITEM NAME=Ball ...`
es `INVENTORY_ITEM_BALL`. [Objetos y crumbs](10-ITEMS.md) explica cómo se hacen los objetos. En juegos
antiguos verás un número en lugar del nombre: 1 para el objeto 0, 2 para el objeto 1, 4 para el objeto
2, 8 para el objeto 3 (cada uno es el doble del anterior).

### Los enemigos

| Condición | Se cumple cuando |
|---|---|
| `ENEMIES_ALIVE_EQUAL <n>` | Hay exactamente `n` enemigos vivos |
| `ENEMIES_ALIVE_MORE_THAN <n>` | Hay más de `n` |
| `ENEMIES_ALIVE_LESS_THAN <n>` | Hay menos de `n` |
| `ENEMIES_KILLED_EQUAL <n>` | El héroe ha matado exactamente a `n` en esta partida |
| `ENEMIES_KILLED_MORE_THAN <n>` | Ha matado a más de `n` |
| `ENEMIES_KILLED_LESS_THAN <n>` | Ha matado a menos de `n` |

```
	CHECK	ENEMIES_KILLED_MORE_THAN 9
```

Estos números son de **todo el juego**, no de la pantalla (de 0 a 65535). Un enemigo que todavía no
está activo no cuenta como vivo.

### Flags

Un *flag* es algo que está activado o desactivado. En los nombres, *set* es activado y *reset* es
desactivado. Hay flags para ti, y flags que activa el motor.

| Condición | Se cumple cuando |
|---|---|
| `USER_FLAG_IS_SET <flag>`, `USER_FLAG_IS_RESET <flag>` | Un flag tuyo, de todo el juego, está activado, o desactivado |
| `SCREEN_FLAG_IS_SET <flag>`, `SCREEN_FLAG_IS_RESET <flag>` | Un flag tuyo de **esta pantalla** está activado, o desactivado |
| `GAME_FLAG_IS_SET <flag>`, `GAME_FLAG_IS_RESET <flag>` | Un flag del motor está activado, o desactivado |
| `LOOP_FLAG_IS_SET <flag>`, `LOOP_FLAG_IS_RESET <flag>` | Un flag del motor para esta vuelta del bucle está activado, o desactivado |

**Tus flags** no tienen nombre, solo números. Hay 8 para todo el juego y otros 8 en cada pantalla, y
estos son los números:

```
0x01  0x02  0x04  0x08  0x10  0x20  0x40  0x80
```

Todos están desactivados cuando empieza una partida. El motor no les da ningún significado, así que
eliges tú qué quiere decir cada uno. Apúntalo en un comentario, o acabarás usando uno dos veces:

```
	// user flag 0x02: the hero has had his extra life
	CHECK	USER_FLAG_IS_RESET 0x02
```

**Los flags del juego** los activa el motor:

| Flag | Está activado cuando |
|---|---|
| `F_GAME_START` | Es la primera vuelta del bucle de una partida nueva |
| `F_GAME_GOT_ALL_ITEMS` | El héroe ha llevado todos los objetos del juego a la vez. Sigue activado aunque después le quites uno |
| `F_GAME_ALL_ENEMIES_KILLED` | No queda ningún enemigo vivo en el juego |
| `F_GAME_END` | Se ha ganado la partida: termina después de esta vuelta |
| `F_GAME_OVER` | Al héroe no le quedan vidas: la partida termina después de esta vuelta |

```
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	CHECK	GAME_FLAG_IS_SET F_GAME_ALL_ENEMIES_KILLED
```

**Los flags del bucle** dicen qué va a hacer el motor al final de esta vuelta. Rara vez los
necesitarás:

| Flag | Está activado cuando |
|---|---|
| `F_LOOP_WARP_TO_SCREEN` | Se ha pedido un cambio de pantalla |
| `F_LOOP_PLAY_BEEPER_FX` | Se ha pedido un efecto de sonido (`PLAY_SOUND`) |
| `F_LOOP_PLAY_TRACKER_FX` | Se ha pedido un efecto del reproductor de música (`TRACKER_PLAY_FX`) |
| `F_LOOP_REDRAW_HERO` | El héroe se ha movido |

Se desactivan cuando empieza cada vuelta (`F_LOOP_WARP_TO_SCREEN`, cuando se hace el cambio). Así que
una regla `GAME_LOOP` solo ve los que han activado las reglas anteriores; una regla `GAME_EVENT` los ve
todos. Para saber que se ha recogido un objeto, usa el evento `E_ITEM_WAS_GRABBED`.

### Números tuyos: las variables de flujo

Cuando no basta con activado y desactivado, usa una *variable de flujo*: un número de 0 a 255 que tus
reglas pueden cambiar y mirar.

| Condición | Se cumple cuando |
|---|---|
| `FLOW_VAR_EQUAL VAR_ID=<id> VALUE=<n>` | La variable es `n` |
| `FLOW_VAR_MORE_THAN VAR_ID=<id> VALUE=<n>` | Es mayor que `n` |
| `FLOW_VAR_LESS_THAN VAR_ID=<id> VALUE=<n>` | Es menor que `n` |

```
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
```

`VAR_ID` dice qué variable: 0, 1, 2... hasta 254. Los dos argumentos son obligatorios. Todas las
variables son 0 cuando empieza una partida, y no tienes que declararlas. Usa los números desde el 0 y
sin huecos: cada una ocupa un byte de memoria, y si solo usas la 200, pagas por 201.

### El tiempo

| Condición | Se cumple cuando |
|---|---|
| `GAME_TIME_EQUAL <seconds>` | La partida ha durado exactamente esos segundos |
| `GAME_TIME_MORE_THAN <seconds>` | Ha durado más |
| `GAME_TIME_LESS_THAN <seconds>` | Ha durado menos |

```
	CHECK	GAME_TIME_MORE_THAN 60
```

El tiempo empieza en 0 en cada partida (de 0 a 65535 segundos, 18 horas). Se detiene mientras el juego
está en pausa: una pausa suma como mucho un segundo. `GAME_TIME_EQUAL` se cumple en *todas* las vueltas
de ese segundo, así que añade un flag si la regla tiene que funcionar una sola vez.

### Eventos, y tus propias condiciones

| Condición | Se cumple cuando |
|---|---|
| `GAME_EVENT_HAPPENED <event>` | Ese evento ha ocurrido en esta vuelta. Solo para reglas `GAME_EVENT`: ver [Eventos](#eventos) |
| `CALL_CUSTOM_FUNCTION NAME=<function> [PARAM=<n>]` | Lo dice una función C tuya |

```
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
```

La función recibe el número de `PARAM` (de 0 a 255; 0 si no lo pones) y devuelve 0 para falso o
cualquier otro número para verdadero. Cómo escribirla está en [Tu propio
código](12-GAME-FUNCTIONS.md).

## Acciones

### La partida y la pantalla

| Acción | Qué hace |
|---|---|
| `WARP_TO_SCREEN DEST_SCREEN=<screen> [DEST_HERO_X=<x>] [DEST_HERO_Y=<y>]` | Lleva al héroe a otra pantalla, a esa posición en píxeles |
| `END_OF_GAME` | Se gana la partida: termina, y se ejecuta tu función `GAME_END` |

```
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
```

* Si no pones `DEST_HERO_X` o `DEST_HERO_Y`, el héroe conserva esa coordenada. La regla de arriba es
  para una puerta a la derecha: el héroe entra por la izquierda de la pantalla nueva, a la misma
  altura.
* No pongas al héroe encima de la hotzone que lo lleva de vuelta, o volverá enseguida.
* El cambio no se hace en el momento, sino después de que se hayan ejecutado todas las reglas de la
  pantalla. Si dos de ellas piden un cambio, cuenta la última.
* `END_OF_GAME` es para ganar. Si en la misma vuelta el héroe pierde además su última vida, gana.
* La partida se pierde sola cuando el héroe pierde su última vida. No hay una acción para eso; puede
  hacerlo una función tuya (ver [Perder la partida por tiempo](#perder-la-partida-por-tiempo)).

### Las vidas y el arma

| Acción | Qué hace |
|---|---|
| `INC_LIVES <n>` | Da `n` vidas. Se paran en el `MAX_LIVES` del héroe (255 si no lo pusiste) |
| `HERO_ENABLE_WEAPON` | El héroe puede disparar a partir de ahora |
| `HERO_DISABLE_WEAPON` | El héroe no puede disparar a partir de ahora |

```
	DO	INC_LIVES 1
	DO	HERO_ENABLE_WEAPON
```

`INC_LIVES` solo puede dar vidas, no quitarlas. Para lo del arma, el héroe necesita tener una: ver
[El héroe](08-HERO.md).

### Las cosas de la pantalla

| Acción | Qué hace |
|---|---|
| `ENABLE_BTILE <name>` | Aparece un BTile (una pieza del decorado) de la pantalla |
| `DISABLE_BTILE <name>` | Desaparece, y el héroe puede pasar por su sitio |
| `ENABLE_HOTZONE <name>` | Una hotzone empieza a funcionar |
| `DISABLE_HOTZONE <name>` | Una hotzone deja de funcionar |
| `ENABLE_ENEMY <name>` | Aparece un enemigo, y cuenta como vivo |
| `DISABLE_ENEMY <name>` | Un enemigo desaparece, y ya no cuenta como vivo |

```
	DO	DISABLE_BTILE BallPlace
	DO	ENABLE_BTILE BallInPlace
```

* El nombre es el `NAME` que le diste a la cosa en su línea de la pantalla, no el `BTILE` ni el
  `SPRITE`.
* La cosa tiene que estar en la pantalla de la regla. Para cambiar otra pantalla, ver [Cambiar algo en
  otra pantalla](#cambiar-algo-en-otra-pantalla).
* **La línea de un BTile o de una hotzone tiene que llevar `CAN_CHANGE_STATE=1`**, con `ACTIVE=1` o
  `ACTIVE=0` para decir cómo está cuando empieza la partida. Sin eso la acción no hace nada, y no hay
  ningún error:

  ```
  OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
  ```

  Un enemigo no lo necesita: siempre se puede activar y desactivar, y con solo `ACTIVE=0` empieza
  escondido.

* Las cosas se quedan como las dejaste cuando el héroe sale de la pantalla y vuelve. Una partida nueva
  las pone todas como estaban al principio.
* Donde desaparece un BTile queda el color de fondo del juego, no lo que había debajo.
* `ENABLE_ENEMY` no hace nada con un enemigo que ha matado el héroe. Si el último enemigo vivo
  desaparece con `DISABLE_ENEMY`, se activa el flag `F_GAME_ALL_ENEMIES_KILLED`, como si lo hubieran
  matado; `ENABLE_ENEMY` desactiva ese flag.
* Estas acciones solo alcanzan a los primeros 256 BTiles de una pantalla, contados en el orden en que
  están escritos. Si el tuyo está más allá, `datagen` (la herramienta que lee los ficheros GDATA) se
  para y te dice que subas su línea.

### El inventario

| Acción | Qué hace |
|---|---|
| `ADD_TO_INVENTORY <item>` | Le da el objeto al héroe. Si era el último que le faltaba, activa `F_GAME_GOT_ALL_ITEMS` |
| `REMOVE_FROM_INVENTORY <item>` | Se lo quita |

```
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_BALL
```

El inventario de la pantalla se vuelve a dibujar. El objeto se escribe como en `ITEM_IS_OWNED`.

### Tus flags y tus variables

| Acción | Qué hace |
|---|---|
| `SET_USER_FLAG <flag>` | Activa un flag del juego |
| `RESET_USER_FLAG <flag>` | Lo desactiva |
| `SET_SCREEN_FLAG SCREEN=<screen> FLAG=<flag>` | Activa un flag de una pantalla: de **cualquier** pantalla, no solo de esta |
| `RESET_SCREEN_FLAG SCREEN=<screen> FLAG=<flag>` | Lo desactiva |
| `FLOW_VAR_STORE VAR_ID=<id> VALUE=<n>` | Da el valor `n` a una variable |
| `FLOW_VAR_INC VAR_ID=<id>` | Suma 1 |
| `FLOW_VAR_DEC VAR_ID=<id>` | Resta 1 |
| `FLOW_VAR_ADD VAR_ID=<id> VALUE=<n>` | Suma `n` |
| `FLOW_VAR_SUB VAR_ID=<id> VALUE=<n>` | Resta `n` |

```
	DO	SET_USER_FLAG 0x02
	DO	FLOW_VAR_INC VAR_ID=0
```

Después de 255 una variable vuelve a 0, y por debajo de 0 pasa a 255. Si eso puede ocurrir en tu juego,
compruébalo antes (`FLOW_VAR_LESS_THAN VAR_ID=0 VALUE=255`).

### Sonido y música

| Acción | Qué hace |
|---|---|
| `PLAY_SOUND <sound>` | Toca un efecto de sonido |
| `TRACKER_SELECT_SONG <song>` | Detiene la música y elige otra canción (`TRACKER_SONG_` y su nombre en mayúsculas) |
| `TRACKER_MUSIC_START` | Arranca la música, o sigue con ella |
| `TRACKER_MUSIC_STOP` | Detiene la música |
| `TRACKER_PLAY_FX <n>` | Toca el efecto número `n` del reproductor de música (el primero es el 1) |

```
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
```

[Sonido y música](13-SOUND.md) las explica todas.

### Tus propias acciones

| Acción | Qué hace |
|---|---|
| `CALL_CUSTOM_FUNCTION NAME=<function> [PARAM=<n>]` | Ejecuta una función C tuya, y le da el número `n` (de 0 a 255; 0 si no lo pones) |

```
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
```

Los detalles están en [Tu propio código](12-GAME-FUNCTIONS.md).

### Los colores del CPC

| Acción | Qué hace |
|---|---|
| `CPC_SET_INK PEN=<pen> FW=<colour>` | (solo CPC) Da otro color a una pluma, o al borde |

Una *pluma* (*pen*) es uno de los pocos colores que puede mostrar el CPC a la vez. Todo lo que está
dibujado con esa pluma cambia en el acto, así que puedes dejar una habitación a oscuras, o hacer que
parpadee una luz de aviso.

```
	DO	CPC_SET_INK PEN=0 FW=1
	DO	CPC_SET_INK PEN=2 FW=BRIGHT_GREEN
	DO	CPC_SET_INK PEN=BORDER FW=BRIGHT_RED
```

| ![Antes](../img/cpc-set-ink-before.png) | ![Después de las tres acciones](../img/cpc-set-ink.png) |
|---|---|
| Antes | Después |

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `PEN` | sí | `BORDER`, o una pluma que tenga el `CPC_MODE` del juego: de 0 a 15 en `0` y `0_IMASK`; de 0 a 3 en `1`, `1_IMASK`, y `1_MONO` con una `CPC_PALETTE`; 0 y 1 en `1_MONO` sin ella, y en `2` |
| `FW` | sí | Un color del CPC, de 0 a 26, o un nombre: `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW`, `WHITE`, con `BRIGHT_` delante o sin él |

* Un nombre se convierte en el color del CPC que le da tu `CPC_COLOR_MAP`, o en el habitual. Ver [El
  Amstrad CPC](17-CPC.md) para las plumas, los números y los nombres.
* El color se queda hasta que lo cambia otro `CPC_SET_INK`, o hasta que termina la partida. Entonces el
  motor vuelve a poner los colores del juego y un borde negro.
* En el ZX la acción se acepta y no hace nada, así que puedes dejarla en las reglas de un juego para
  las dos máquinas.

## Eventos

Un *evento* es algo que le acaba de pasar al héroe. Las reglas de los eventos no pertenecen a una
pantalla: funcionan en todas. Por eso no llevan `SCREEN`, y su `WHEN` dice el evento:

```
BEGIN_RULE
	WHEN	GAME_EVENT E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE
```

| Evento | Qué ha pasado |
|---|---|
| `E_BULLET_WAS_SHOT` | El héroe ha disparado |
| `E_ENEMY_WAS_HIT` | Un disparo ha matado a un enemigo |
| `E_ITEM_WAS_GRABBED` | El héroe ha recogido un objeto |
| `E_CRUMB_WAS_GRABBED` | El héroe ha recogido un crumb |
| `E_HERO_WAS_HIT` | Algo le ha hecho daño al héroe, pero no ha perdido una vida. Solo si el héroe tiene un `DAMAGE_MODE` |
| `E_HERO_DIED` | El héroe ha perdido una vida |

| Cómo se escribe | Cuándo se mira la regla |
|---|---|
| `WHEN GAME_EVENT E_HERO_DIED` | Con ese evento |
| `WHEN GAME_EVENT E_ITEM_WAS_GRABBED E_CRUMB_WAS_GRABBED` | Con cualquiera de ellos. Sepáralos con espacios, en una sola línea `WHEN` |
| `WHEN GAME_EVENT ANY` | Con cualquier evento. El juego del tutorial lo usa para un mensaje en el primer evento después de un minuto |

* Una regla `GAME_EVENT` puede tener más condiciones, en líneas `CHECK`, como cualquier otra regla.
* Las reglas `GAME_EVENT` se ejecutan casi al final de cada vuelta del bucle, y solo en las vueltas con
  algún evento.
* En la misma vuelta pueden ocurrir varios eventos: cada regla mira el suyo. Para una regla que
  necesita dos eventos en la misma vuelta, escribe uno en el `WHEN` y el otro en un `CHECK`:

  ```
  BEGIN_RULE
  	WHEN	GAME_EVENT E_ITEM_WAS_GRABBED
  	CHECK	GAME_EVENT_HAPPENED E_HERO_DIED
  	DO	INC_LIVES 1
  END_RULE
  ```

* **Usa la condición `GAME_EVENT_HAPPENED` solo en reglas `GAME_EVENT`.** Los eventos se olvidan al
  empezar cada vuelta, antes de que se ejecuten las reglas de la pantalla, así que en una regla de una
  pantalla no se cumpliría nunca, y el build se para con un error. Los números `0x40` y `0x80` son la
  excepción: RAGE1 no los usa, así que están libres para un evento que active una función tuya con
  `SET_GAME_EVENT( 0x40 )` en una regla anterior de la misma vuelta. En un `WHEN` se escribe
  `WHEN GAME_EVENT 0x40`.
* Una regla `GAME_EVENT` no puede tener las condiciones y acciones que necesitan el nombre de una
  hotzone, un BTile o un enemigo (`HERO_OVER_HOTZONE`, `ENABLE_BTILE`...): el build se para. Esos
  nombres pertenecen a una pantalla, y un evento puede ocurrir en cualquiera. Para hacerlo, activa un
  flag con el evento, y mira el flag en una regla `GAME_LOOP` de la pantalla.
* Un `WARP_TO_SCREEN` de una regla `GAME_EVENT` se hace en la vuelta siguiente.

## Recetas

### Ir de una pantalla a la siguiente, y volver

Una hotzone y una regla en cada pantalla. En un fichero de `map/`, dentro de cada una de las dos
pantallas:

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

```
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

Y en `flow/`:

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

Si dibujas tu mapa con MAPGEN, él escribe por ti estas hotzones y reglas: ver [Dibujar el mapa con
MAPGEN](15-MAPGEN.md).

### Ganar la partida

Con todos los objetos:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	END_OF_GAME
END_RULE
```

El héroe tiene que tenerlos todos a la vez. Si antes de eso otra regla le quita un objeto, como la
llave de una puerta, este flag no se activa nunca: cuenta los objetos con una
[variable de flujo](#números-tuyos-las-variables-de-flujo), o no se los quites.

Esta regla solo funciona en la pantalla `Bedroom`, así que el héroe tiene que traerlos a casa. Si tiene
que ganar en el sitio donde recoja el último, sea cual sea, escríbela como un evento:

```
BEGIN_RULE
	WHEN	GAME_EVENT E_ITEM_WAS_GRABBED
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	END_OF_GAME
END_RULE
```

### Abrir una puerta con una llave

La puerta es un obstáculo delante de la hotzone que cambia de pantalla. Mientras está ahí, el héroe no
puede llegar a esa hotzone. Otra hotzone, antes de la puerta, es el sitio donde funciona la llave. En
la pantalla:

```
	OBSTACLE	NAME=DoorClosed	BTILE=DoorClosed ROW=9 COL=29 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=DoorOpen ROW=9 COL=29 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=Lock	X=216 Y=72 PIX_WIDTH=16 PIX_HEIGHT=32
```

Y la regla:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE Lock
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	DISABLE_BTILE DoorClosed
	DO	ENABLE_BTILE DoorOpen
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

La puerta abierta es un decorado, así que el héroe pasa por encima. Se le quita la llave, así que la
regla no vuelve a funcionar. La puerta sigue abierta cuando el héroe vuelve. Escribe *primero* la
acción que quita la puerta cerrada y *después* la que pone la abierta, o la primera borrará lo que ha
dibujado la segunda.

### Dejar una cosa en su sitio

El héroe lleva una pelota a su sitio en el dormitorio, y la pelota se ve ahí. El juego del tutorial lo
hace: la pelota en su sitio es un obstáculo que no está al principio (`ACTIVE=0`), y el contorno de la
pelota es un decorado que sí está.

```
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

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

La variable 0 cuenta los juguetes que están en su sitio. Cuando es 3, otra regla termina la partida.

### Hacer algo una sola vez

Usa un flag de usuario: la regla funciona mientras está desactivado, y lo activa.

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	ENTER_SCREEN
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
	CHECK	USER_FLAG_IS_RESET 0x02
	DO	SET_USER_FLAG 0x02
	DO	INC_LIVES 1
END_RULE
```

Si solo tiene que ver con una pantalla, usa un flag de esa pantalla, y guarda los 8 flags de usuario
para cosas más importantes.

### Cambiar algo en otra pantalla

Una regla solo puede cambiar las cosas de su propia pantalla, pero puede activar un flag de cualquier
pantalla. Así que la primera pantalla deja un mensaje, y la otra lo lee cuando entra el héroe. Aquí,
cuando el héroe pisa un botón en el jardín, se despierta un fantasma en el pasillo:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE Button
	DO	SET_SCREEN_FLAG SCREEN=Hallway FLAG=0x01
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	ENTER_SCREEN
	CHECK	SCREEN_FLAG_IS_SET 0x01
	DO	ENABLE_ENEMY SleepingGhost
	DO	RESET_SCREEN_FLAG SCREEN=Hallway FLAG=0x01
END_RULE
```

El enemigo `SleepingGhost` tiene `ACTIVE=0` en su línea. Lo mismo vale para BTiles y hotzones, con
`ACTIVE=0 CAN_CHANGE_STATE=1`.

### Hacer algo cada N vueltas del bucle

Cuenta las vueltas en una variable de flujo. La primera regla cuenta; la segunda actúa al llegar a 100,
y vuelve a empezar desde 0:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	DO	FLOW_VAR_INC VAR_ID=1
END_RULE

BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=1 VALUE=100
	DO	FLOW_VAR_STORE VAR_ID=1 VALUE=0
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

100 vueltas son 2 segundos o un poco más: el bucle da como mucho 50 vueltas por segundo. Para tiempos
exactos usa `GAME_TIME_...`.

### Meter prisa al jugador

Un mensaje, una vez, después de un minuto:

```
BEGIN_RULE
	WHEN	GAME_EVENT ANY
	CHECK	GAME_TIME_MORE_THAN 60
	CHECK	USER_FLAG_IS_RESET 0x01
	DO	SET_USER_FLAG 0x01
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=1
END_RULE
```

Como es una regla de eventos, no actúa en el segundo exacto, sino en el primer evento después de él.
Funciona en todas las pantallas, y la escribes una sola vez.

### Perder la partida por tiempo

No hay ninguna acción para perder la partida, pero puede hacerlo una función tuya. La regla tiene que
estar en todas las pantallas donde corre el tiempo:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	GAME_TIME_MORE_THAN 300
	DO	CALL_CUSTOM_FUNCTION NAME=time_is_over
END_RULE
```

```c
void time_is_over( uint8_t param ) {
   SET_GAME_FLAG( F_GAME_OVER );
}
```

### Hacer algo en todo el juego cuando empieza

Las reglas `ENTER_SCREEN` de la primera pantalla se ejecutan cuando empieza la partida, pero también
cada vez que el héroe vuelve a ella. Para distinguir una cosa de la otra:

```
	CHECK	GAME_FLAG_IS_SET F_GAME_START
```

## Detalles poco frecuentes

### Cambiar de pantalla desde una regla ENTER_SCREEN o EXIT_SCREEN

* Un `WARP_TO_SCREEN` en una regla `ENTER_SCREEN` se hace en la siguiente vuelta del bucle: el héroe
  entra, y sale enseguida.
* Un `WARP_TO_SCREEN` en una regla `EXIT_SCREEN` cambia el sitio al que va el héroe. No llega nunca al
  primero, y sus reglas no se ejecutan; las reglas `ENTER_SCREEN` del nuevo, sí. Si no pones una
  coordenada, el héroe conserva la que tenía en la pantalla de la que sale. Las reglas `EXIT_SCREEN`
  no se ejecutan una segunda vez.

### Varios flags en una condición

Se acepta un número que es la suma de varios flags: `0x03` es `0x01` y `0x02`. Entonces `..._IS_SET` e
`ITEM_IS_OWNED` se cumplen si **alguno** de ellos está activado, y `..._IS_RESET` e
`ITEM_IS_NOT_OWNED` si **ninguno** lo está. Para comprobar que lo están todos, escribe un `CHECK` para
cada uno. Las acciones los cambian todos.

### Límites

* 255 reglas para cada momento de cada pantalla, y 255 reglas para eventos.
* 255 condiciones y 255 acciones en una regla.
* Las reglas con las mismas condiciones y acciones se guardan en memoria una sola vez, así que repetir
  una regla en muchas pantallas sale barato.

### En las máquinas de 128K

* Las reglas de una pantalla se guardan en el *dataset* de la pantalla, el trozo de memoria con sus
  gráficos y su mapa, así que no ocupan memoria principal. Un dataset puede tener como mucho 255 reglas
  distintas. Las reglas de eventos están siempre en la memoria principal. Ver
  [Memoria](16-MEMORY.md).
* Las funciones a las que llaman las reglas tienen que estar en `game_src/`, no en un directorio
  `codeset_N`.

### Reglas en parches y para una sola máquina

También puedes poner reglas en `game_data/patches/flow/`: se leen después de las demás, y se añaden a
ellas. Una regla que nombra algo que añades a una pantalla con un parche (en `patches/map/`) **tiene**
que estar ahí: las reglas de `flow/` se leen antes que los parches, y `datagen` diría que la cosa no
está definida. Para reglas de una sola máquina, usa el directorio de esa máquina: el juego del tutorial
tiene `zx128/game_data/flow/Music.gdata`, con una regla que solo tiene la versión de 128K. Ver [Los
ficheros GDATA](03-GDATA-FILES.md).

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Screen 'X' is not defined` | Ninguna pantalla tiene el nombre que hay en el `SCREEN` de la regla | Comprueba el nombre: las mayúsculas cuentan |
| `Rule has no SCREEN` | Falta la línea `SCREEN` | Añádela, o `WHEN GAME_EVENT` si la regla es para un evento |
| `Rule has no WHEN clause` | Falta la línea `WHEN` | Añádela |
| `WHEN must be one of ENTER_SCREEN, EXIT_SCREEN, GAME_LOOP, GAME_EVENT <event>` | Un momento que no existe. Un evento necesita `GAME_EVENT` delante | Usa uno de los cuatro |
| `RULE: <file>, line N: a rule with WHEN GAME_EVENT works in the whole game and can't have a SCREEN...` | Los eventos no pertenecen a una pantalla | Quita la línea `SCREEN`. Si es solo para esa pantalla, activa un flag de usuario y míralo en una regla de la pantalla |
| `RULE: <file>, line N: WHEN GAME_EVENT: the value must be one event, or several separated by blanks (...), or ANY alone...` | Hay otro signo entre los eventos, como `\|` o una coma, o `ANY` no está solo | Deja solo espacios entre ellos |
| `At least one DO clause must be specified` | La regla no hace nada | Añade un `DO` |
| `RULE: <file>, line N: unknown CHECK name 'X'` (o `unknown DO name`) | El nombre no es uno de los de este capítulo | Compruébalo. También sale con el nombre de un `DO` después de `CHECK`, o al revés |
| `RULE: <file>, line N: GAME_EVENT_HAPPENED E is never true in a rule of a screen ('S')...` | Las reglas de una pantalla no ven los eventos | Escribe `WHEN GAME_EVENT E` y quita el `SCREEN`. Si es solo para esa pantalla, activa ahí un flag de usuario y míralo en la regla de la pantalla |
| `RULE: <file>, line N: CHECK HERO_OVER_HOTZONE: undefined hotzone 'X'` (lo mismo para un BTile o un enemigo) | En la pantalla de la regla no hay nada con ese `NAME` | Usa el `NAME` de su línea en esa pantalla |
| `RULE: <file>, line N: DO ENABLE_BTILE: screen 'S' has 2 btiles with the name 'X', ...` | La regla no sabría cuál es | Dales nombres distintos |
| `RULE: <file>, line N: DO ENABLE_BTILE can't be in a rule with WHEN GAME_EVENT, ...` | Un BTile, una hotzone o un enemigo es de una pantalla | Ver [Eventos](#eventos) |
| `RULE: <file>, line N: ... unknown event 'X': use ... or a number` (lo mismo para un flag del juego, un objeto, un sonido o una canción) | El juego no tiene ese nombre | Usa uno de los que da el mensaje |
| `RULE: <file>, line N: DO WARP_TO_SCREEN: undefined DEST_SCREEN 'X'` | La pantalla no existe | Comprueba el nombre |
| `RULE: <file>, line N: DO WARP_TO_SCREEN: DEST_HERO_X=300 is out of the screen, ...` (o `puts the hero out of the GAME_AREA`) | El héroe aparecería donde no puede estar | Corrige la posición |
| `RULE: <file>, line N: DO CALL_CUSTOM_FUNCTION: missing NAME argument...` | Falta un argumento, o está mal escrito | Compáralo con los que da el mensaje |
| `RULE: <file>, line N: CHECK LIVES_EQUAL: LIVES_EQUAL needs a value` (o `takes no value, and it has 'X'`) | Falta el número o el nombre que va detrás, o no tendría que haber ninguno | Escríbelo, o quítalo |
| `RULE: <file>, line N: BEGIN_RULE without END_RULE` | La regla no está cerrada | Añade `END_RULE` |
| `... CPC_SET_INK: PEN=7, but CPC_MODE 1 has pens 0..3 (and BORDER)` | El modo de vídeo no tiene esa pluma | Usa una que tenga |
| `ENABLE_...` o `DISABLE_...` no hace nada | El BTile o la hotzone no tiene `CAN_CHANGE_STATE=1` | Añade `ACTIVE` y `CAN_CHANGE_STATE=1` a su línea |
| El héroe salta de una pantalla a otra sin parar | Aparece encima de la hotzone que lo lleva de vuelta | Aleja de ella unos píxeles `DEST_HERO_X` o `DEST_HERO_Y` |
| Un sonido o un mensaje se repite todo el rato | Una regla `GAME_LOOP` que se cumple en todas las vueltas | Añade un flag: [Hacer algo una sola vez](#hacer-algo-una-sola-vez) |
| Dos reglas, y la segunda actúa en el momento equivocado | La primera ha cambiado lo que comprueba la segunda | Cambia el orden de las reglas |

## Ver también

* `games/tutorial`: puertas, cosas que se dejan en su sitio, un premio, un mensaje, sonidos para los
  eventos
* `games/default`: objetos, enemigos, vidas, una hotzone que se activa
* `games/damage_mode`: un héroe con salud, donde ocurre `E_HERO_WAS_HIT`
* `games/palette_cpc`: `CPC_SET_INK`
* [Pantallas](07-SCREENS.md), para las hotzones y las cosas que pueden cambiar, y [Objetos y
  crumbs](10-ITEMS.md)
* [Tu propio código](12-GAME-FUNCTIONS.md), para las funciones a las que llaman las reglas
* [GAME-EVENTS.md](../../design/GAME-EVENTS.md) (en inglés), sobre el diseño de los eventos en el motor
