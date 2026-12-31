_[English version](../TUT100-RULES.md)_

# Añadir las reglas del juego

Marcos ya puede recoger sus juguetes, pero el juego todavía no tiene un
objetivo: los juguetes tienen que volver a su sitio en el dormitorio, y
cuando estén los tres, se gana la partida.  Esta es la lógica que hace que
nuestro juego sea *nuestro* juego, y en RAGE1 se escribe con **flow
rules**.

## Otra vez las flow rules

Ya escribimos algunas flow rules en el [capítulo 7](TUT070-MAP.md): las
reglas que llevan a Marcos de una pantalla a la siguiente cuando cruza una
puerta.  Esta es la primera regla de `game_data/flow/Bedroom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

Todas las reglas siguen el mismo patrón:

- `SCREEN`: la pantalla donde se comprueba la regla.  El motor solo
  comprueba las reglas de la pantalla donde está el héroe, para no perder
  tiempo con reglas que no pueden aplicarse.
- `WHEN`: el momento en que se comprueba la regla: `GAME_LOOP` (en cada
  iteración del bucle del juego, es decir, todo el rato), `ENTER_SCREEN`
  (una vez, cuando el héroe entra en la pantalla) o `EXIT_SCREEN` (una vez,
  cuando sale de ella).
- `CHECK`: una condición.  Una regla puede tener varias líneas `CHECK`, y
  entonces todas tienen que cumplirse.  Se comprueban en orden, y la
  comprobación se para en la primera que no se cumple.
- `DO`: una acción, que se ejecuta cuando se cumplen todas las
  condiciones.  Una regla puede tener varias líneas `DO`, y se ejecutan en
  orden.

Las reglas van en ficheros `.gdata` en el directorio `game_data/flow`.  Yo
tengo un fichero por pantalla, con el mismo nombre que la pantalla, pero
eso es solo decisión mía: lo que cuenta es la línea `SCREEN` de cada
regla.

Hay muchas condiciones (las vidas del héroe, los objetos que tiene, los
enemigos eliminados, flags, contadores, el tiempo de juego...) y muchas
acciones (cambiar las vidas, el inventario, los BTiles y las hotzones de la
pantalla, tocar un sonido, terminar la partida...): ver
[Reglas](../../manual/es/11-RULES.md), en el manual, para la lista completa, y [sus
recetas](../../manual/es/11-RULES.md#recetas) para algunos usos habituales.

## Los sitios de los juguetes

Cada juguete tiene su sitio en el dormitorio: el contorno punteado del
juguete, dibujado en el suelo.  Cuando Marcos pasa por encima del contorno
llevando el juguete, lo deja ahí: el contorno desaparece, y el juguete
aparece en su sitio.

Así que cada sitio necesita tres cosas en `game_data/map/Bedroom.gdata`.
El dormitorio del juego del tutorial las tiene, y el resto de ese fichero
es igual que el nuestro, así que cópialo encima de nuestro dormitorio:

```
cp rage1/games/tutorial/game_data/map/Bedroom.gdata game_data/map/
```

Estas son las líneas de la pelota:

```
	// the places of the toys: the outline is a decoration and the toy is
	// an obstacle; at the start the outline is shown and the toy is not.
	// The hotzone is 8 pixels taller than the place, so that the toy
	// appears before Marcos walks onto it
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

- El contorno, `BallPlace`, es una `DECORATION`: Marcos
  puede pasar por encima.  Se muestra al principio (`ACTIVE=1`).
- El juguete en su sitio, `BallInPlace`, es un `OBSTACLE` en la misma
  posición: una vez que está ahí, Marcos no puede atravesarlo.  Usa el
  mismo BTile `Ball` que el objeto del [capítulo 9](TUT090-INVENTORY.md), y
  no se muestra al principio (`ACTIVE=0`).
- `CAN_CHANGE_STATE=1` en los dos dice que una regla puede mostrarlos u
  ocultarlos más tarde.  Va siempre junto con `ACTIVE`.  Un BTile sin los
  dos se queda siempre en la pantalla: las reglas no pueden ocultarlo.
- La `HOTZONE` es la zona donde la regla detecta a Marcos.  Es 8 píxeles
  más alta que el contorno, y su parte de abajo queda por debajo de él:
  Marcos viene desde abajo, así que entra en la hotzone antes de llegar al
  contorno.  Así el juguete aparece justo delante de él, en vez de encima.

El camión y la pala tienen las mismas tres líneas, con otros nombres y
posiciones.  Todos los argumentos de `DECORATION`, `OBSTACLE` y `HOTZONE`
están en [Pantallas](../../manual/es/07-SCREENS.md), en el manual.

## Dejar un juguete

Ahora, las reglas.  Están en el `game_data/flow/Bedroom.gdata` del juego
del tutorial, que también tiene la regla de la puerta del [capítulo
7](TUT070-MAP.md).  Cópialo encima del nuestro:

```
cp rage1/games/tutorial/game_data/flow/Bedroom.gdata game_data/flow/
```

y borra su última regla, la que empieza con el comentario "a bonus":
llama a funciones C nuestras, que escribiremos en el siguiente capítulo, y
sin ellas el juego no compila.

Esta es la regla de la pelota:

```
// leaving a toy in its place: the outline goes, the toy appears, and
// flow variable 0 counts the toys in place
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

Dicho en palabras: todo el rato (`GAME_LOOP`), si Marcos está encima del
sitio de la pelota y lleva la pelota, entonces:

1. oculta el contorno (`DISABLE_BTILE BallPlace`),
2. muestra la pelota en su sitio (`ENABLE_BTILE BallInPlace`),
3. saca la pelota del inventario (`REMOVE_FROM_INVENTORY`, con el nombre
   de objeto del [capítulo 9](TUT090-INVENTORY.md)): desaparece de la zona
   de inventario,
4. toca un sonido (veremos los sonidos en el [capítulo
   12](TUT120-SOUND.md)),
5. y suma 1 al contador de juguetes (`FLOW_VAR_INC`, ver más abajo).

Fíjate en el orden de las condiciones: `HERO_OVER_HOTZONE` va primero
porque casi siempre es falsa (Marcos está en otro sitio), así que la
segunda condición ni siquiera se comprueba.  Las reglas `GAME_LOOP` se
comprueban todo el rato, así que merece la pena que sean baratas.

¿Por qué no se vuelve a ejecutar la regla en el siguiente bucle del juego,
si Marcos sigue encima del sitio?  Porque la pelota ya no está en el
inventario, así que la segunda condición es falsa.  La regla se ejecuta
exactamente una vez por partida.

El dormitorio recuerda su estado: si Marcos sale del dormitorio y vuelve,
la pelota sigue en su sitio y el contorno sigue sin estar.

El camión y la pala tienen la misma regla, con sus propios nombres.

## Contar los juguetes

¿Cómo sabemos que los tres juguetes están en su sitio?  Los contamos.
RAGE1 tiene **variables de flujo** (flow variables): pequeños contadores
(de 0 a 255) que las reglas pueden cambiar y comprobar, numerados desde 0.
Todos valen 0 al empezar una partida.  Usamos la variable de flujo 0 como
nuestro contador de juguetes: cada una de las tres reglas le suma 1
(`FLOW_VAR_INC VAR_ID=0`).

Y la última regla del juego es esta:

```
// all the toys are in place: the game is won
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
	DO	END_OF_GAME
END_RULE
```

Cuando el contador llega a 3, `END_OF_GAME` termina la partida, y el
jugador ha ganado.

Vuelve a compilar y ejecutar el juego, recoge los juguetes y llévalos a
casa.  Aquí Marcos ha traído la pelota, y acaba de dejarla en su sitio; los
sitios del camión y de la pala todavía están vacíos:

![El dormitorio: la pelota en su sitio](../img/100-toys-in-place.png)

Cuando los tres juguetes están en su sitio, la partida termina... y empieza
otra enseguida, porque nuestro juego todavía no tiene una pantalla de
"¡has ganado!".  La escribiremos en el siguiente capítulo.

## Otros tipos de reglas

Además de las reglas de una pantalla, hay un tipo más: las reglas de la
pantalla especial `__EVENTS__`, que no pertenecen a ninguna pantalla y se
comprueban cuando pasa algo en el juego (se elimina un enemigo, se recoge
un objeto, el héroe muere...).  Las usaremos en el [capítulo
11](TUT110-FUNCTIONS.md), para un mensaje que puede llegar en cualquier
pantalla, y en el [capítulo 12](TUT120-SOUND.md) para tocar los sonidos de
esos eventos.  Se describen en [Eventos](../../manual/es/11-RULES.md#eventos), en
el manual.

Además, [las recetas del manual](../../manual/es/11-RULES.md#recetas) muestran cómo
hacer algunas cosas habituales con reglas: una puerta que puede estar abierta o cerrada, una
regla en una pantalla que cambia algo en otra, y más.
