_[English version](../TUT090-INVENTORY.md)_

# Añadir objetos y gestionar el inventario

Los juguetes de Marcos están por toda la casa: la pelota está en el
pasillo, el camión en el salón y la pala en el jardín.  En este capítulo
los ponemos ahí.  En RAGE1 son **objetos de inventario**: cosas que el
héroe recoge con solo pasar por encima, y que después lleva consigo.  Los
objetos que lleva se muestran en la **zona de inventario** de la pantalla.

## Los gráficos de los juguetes

Un objeto se dibuja con un BTile, como las paredes y los muebles del
[capítulo 6](TUT060-BTILES.md).  Los tres juguetes son de 16x16 píxeles
(2x2 celdas), y vienen del `tiles.png` de Famargon.  Están todos en un
fichero, `game_data/btiles/Toys.gdata`; cópialo del juego del tutorial:

```
cp rage1/games/tutorial/game_data/btiles/Toys.gdata game_data/btiles/
```

Esta es la pelota; el camión y la pala son iguales, con otros nombres y
otras posiciones en el fichero PNG:

```
// the toys: each one is an inventory item, and also the obstacle that
// shows the toy in its place in the bedroom once Marcos leaves it there
BEGIN_BTILE
	NAME	Ball
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=64 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

El mismo fichero tiene también los BTiles `BallPlace`, `TruckPlace` y
`ShovelPlace`: el contorno punteado de cada juguete, que usaremos en el
siguiente capítulo para marcar el sitio de cada juguete en el dormitorio.

## Colocar los juguetes

Un objeto se coloca con una línea `ITEM` en la pantalla donde está.  La
pelota va a la esquina superior izquierda del pasillo: añade esta línea a
`game_data/map/Hallway.gdata`, después de la línea `HERO`:

```
	ITEM		NAME=Ball	BTILE=Ball	ROW=3 COL=7
```

- `NAME`: el nombre del objeto.  Cada objeto tiene su propio nombre, que
  usan las reglas (ver más abajo).
- `BTILE`: el BTile que lo dibuja.
- `ROW`, `COL`: la celda de la pantalla de su esquina superior izquierda,
  como para los BTiles del [capítulo 6](TUT060-BTILES.md).

El camión va a la esquina inferior izquierda del salón, y la pala a la
esquina superior izquierda del jardín.  Añade sus líneas después de la
línea `HERO` de `game_data/map/LivingRoom.gdata` y después de los árboles
de `game_data/map/Garden.gdata`:

```
	ITEM		NAME=Truck	BTILE=Truck	ROW=16 COL=5
```

```
	ITEM		NAME=Shovel	BTILE=Shovel	ROW=5 COL=5
```

No hace falta nada más: recoger los objetos y mostrarlos en el inventario
lo hace el motor (ver "Putting an item on a map screen" en
[RECIPES.md](../../design/RECIPES.md)).

## La zona de inventario

Los objetos que lleva Marcos se dibujan en la zona de inventario, que
reservamos en `game_data/game_config/Game.gdata`, en la esquina inferior
derecha de la pantalla, al lado de las vidas del [capítulo
4](TUT040-HERO.md):

```
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
```

La zona tiene 8 celdas de ancho y 2 de alto: suficiente para nuestros tres
juguetes de 2x2 celdas, dibujados uno al lado del otro.  Las columnas entre
las dos zonas quedan libres: las usaremos para mensajes en el [capítulo
11](TUT110-FUNCTIONS.md).  Las zonas de la pantalla se describen en la
sección "GAME_CONFIG data" de [DATAGEN.md](../../design/DATAGEN.md).

## Recoger los juguetes

Vuelve a compilar y ejecutar el juego (`make build` y `make run`), y ve a
buscar los juguetes.  Cuando Marcos pasa por encima de un juguete, este
desaparece del suelo y aparece en la zona de inventario.  Aquí Marcos
acaba de recoger el camión en el salón, y ya tenía la pelota:

![El salón: la pelota y el camión en el inventario](../img/090-inventory.png)

Algunas cosas que conviene saber sobre los objetos:

- Una vez recogido, un objeto desaparece de su pantalla para el resto de la
  partida.  No vuelve a su sitio aunque luego salga del inventario (y en el
  siguiente capítulo, los juguetes saldrán de él).

- Para cada objeto, el build crea un nombre con el que las reglas se
  refieren a él: `INVENTORY_ITEM_` seguido del nombre del objeto en
  mayúsculas.  Así que nuestros juguetes son `INVENTORY_ITEM_BALL`,
  `INVENTORY_ITEM_TRUCK` e `INVENTORY_ITEM_SHOVEL`.  Los usaremos en el
  siguiente capítulo.

- Un juego puede tener hasta 16 objetos: el inventario es un número de 16
  bits, con un bit para cada objeto.

- Cuando el héroe tiene todos los objetos del juego, el motor activa el
  flag del juego `F_GAME_GOT_ALL_ITEMS`, pero la partida no termina sola:
  una regla puede comprobar ese flag y terminar la partida, si eso es lo
  que necesita tu juego.  El nuestro necesita algo más: los juguetes tienen
  que volver al dormitorio.

- Un objeto también puede ser el arma del héroe: con `WEAPON_ITEM` en la
  línea `BULLET` del héroe, el héroe no puede disparar hasta que recoge ese
  objeto (ver la sección "HERO data" de [DATAGEN.md](../../design/DATAGEN.md)).
  Marcos tiene su pistola de pompas desde el principio, así que nuestro
  juego no lo usa.

Ahora Marcos puede recoger sus juguetes, pero no pasa nada cuando los lleva
de vuelta a su dormitorio.  Para eso están las reglas del juego, en el
siguiente capítulo.
