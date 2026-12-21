_[English version](../TUT030-STORY.md)_

# Historia y objetivos del juego

Ahora que tenemos un juego que compila, es el momento de decidir de qué va
nuestro juego.  Este es el primer paso del procedimiento de diseño del
[capítulo 2](TUT020-SKELETON.md): pensar una historia, sus personajes y sus
objetivos.  Todavía no hacen falta muchos detalles; solo lo suficiente para
saber qué vas a dibujar y qué tiene que hacer el jugador.  Papel y lápiz
son las mejores herramientas para este paso.

## La historia

El juego de este tutorial se llama **Tidy Up!**, y su héroe es Marcos, el
mismo niño pequeño de Famargon, mi juego familiar:

Marcos ha dejado sus juguetes por toda la casa.  Es hora de irse a la cama,
y su madre le ha dicho que no puede acostarse hasta que sus juguetes estén
otra vez en su habitación.  Pero la casa no es un sitio tranquilo por la
noche: flotan fantasmas por el pasillo y el salón, y las abejas zumban por
el jardín.  Marcos tiene una pistola de juguete que dispara pompas de
jabón, que a los fantasmas y a las abejas no les gustan nada.

Es un juego pequeño, hecho para enseñar: cada capítulo del tutorial le
añade una funcionalidad del motor.  Pero es un juego completo, con un
principio, un objetivo y un final, y los mismos pasos sirven para un juego
mucho más grande.

## Los objetivos

¿Qué tiene que hacer el jugador?

- Encontrar los tres juguetes: la pelota, el camión y la pala.
- Llevar cada juguete de vuelta al dormitorio y dejarlo en su sitio, un
  contorno punteado del juguete en el suelo del dormitorio: al pasar por
  encima del contorno con el juguete en el inventario, se queda ahí.
- Cuando los tres juguetes están en su sitio, se gana la partida.
- Tocar un fantasma o una abeja cuesta una vida.  Marcos tiene 3 vidas:
  perderlas todas acaba la partida.

El jugador mueve a Marcos con las teclas por defecto: Q (arriba), A
(abajo), O (izquierda), P (derecha), y dispara pompas con ESPACIO.

## Los elementos del juego

A partir de la historia ya podemos hacer la lista de lo que vamos a
necesitar.  Estos son los tipos de cosas que conoce RAGE1 (ver
[USAGE-OVERVIEW.md](../../USAGE-OVERVIEW.md), sección "Game Entities", para
una descripción corta de cada uno):

- **El héroe**: Marcos, y sus pompas (los disparos del héroe).
- **Enemigos**: los fantasmas y las abejas.  Son sprites que se mueven
  solos.
- **Objetos**: los tres juguetes.  El héroe los recoge con solo pasar por
  encima, y van al inventario.
- **Decorados y obstáculos**: las paredes de la casa, los muebles y los
  árboles del jardín.  El héroe puede pasar por encima de un decorado, pero
  no atravesar un obstáculo.
- **Reglas**: lo que pasa cuando Marcos deja un juguete en su sitio, cuando
  todos los juguetes están en su sitio, o cuando cruza una puerta.

## El mapa

Un juego RAGE1 transcurre en un mapa hecho de pantallas, y el héroe va de
una pantalla a la siguiente.  Para Tidy Up! bastan cuatro pantallas,
colocadas de dos en dos: el dormitorio, el pasillo, el salón y el jardín.
Este es mi boceto:

```
+---------------+---------------+
|   Bedroom     |   Hallway     |
|   (start)     |   ball        |
|   toy places  |   ghost       |
|               >               |
+---------------+-------v-------+
|   Garden      |   LivingRoom  |
|   shovel      <   truck       |
|   2 bees      |   ghost       |
|   trees       |               |
+---------------+---------------+
```

- **Bedroom** (el dormitorio): la pantalla de inicio.  La cama de Marcos,
  una mesa con dos sillas y los tres sitios para los juguetes.  Sin
  enemigos.  Una puerta al este, al pasillo.
- **Hallway** (el pasillo): la pelota, y un fantasma que flota arriba y
  abajo.  Puertas al oeste (al dormitorio) y al sur (al salón).
- **LivingRoom** (el salón): el camión, y un fantasma que flota de
  izquierda a derecha.  Puertas al norte (al pasillo) y al oeste (al
  jardín).
- **Garden** (el jardín): la pala, dos abejas y algunos árboles.  Una
  puerta al este (al salón).

Las puertas son huecos en las paredes de las habitaciones.  Veremos en el
[capítulo 7](TUT070-MAP.md) cómo pasa el héroe de una pantalla a otra a
través de ellas.

## La distribución de la pantalla

Por último, también decidí cómo se reparte la pantalla del Spectrum (32 x 24
celdas de carácter): una línea arriba para el nombre de la pantalla, una
zona de juego grande en el centro, donde ocurre la acción, y dos líneas
abajo para las vidas y el inventario:

```
row 0       name of the screen
rows 1-20   game area: 30 x 20 cells, from column 1
rows 22-23  lives (left) and inventory (right)
```

Lo prepararemos en el [capítulo 5](TUT050-SCREENS.md).

## Los gráficos

En vez de dibujarlo todo desde cero, el juego del tutorial reutiliza los
gráficos de Famargon: Marcos, el fantasma, la abeja, los juguetes, los
muebles, las paredes y los árboles.  Son ficheros PNG, y los tienes en
`games/tutorial/game_data/png/` en el directorio de RAGE1.  Empezaremos a
usarlos en el siguiente capítulo.

## Ponerle nombre al juego

Vamos a hacer el primer cambio a nuestro juego: su nombre.  Abre
`game_data/game_config/Game.gdata` y cambia la línea `NAME` de la
plantilla:

```
BEGIN_GAME_CONFIG
	NAME		TidyUp
	PLATFORM	zx48
	GFX_BACKEND	JSP
	...
```

El nombre tiene que ser una sola palabra, sin espacios ni signos de
puntuación.  Las otras dos líneas son las del [capítulo
2](TUT020-SKELETON.md): nuestro juego se compila para el Spectrum 48K, y
sus sprites los dibuja JSP.

El juego terminado está en el directorio de RAGE1, en `games/tutorial`:
puedes compilarlo y jugarlo en cualquier momento con `make build
target_game=games/tutorial` y `make run` desde el directorio de RAGE1, para
ver adónde vamos.  Su fichero de configuración,
`games/tutorial/game_data/game_config/Game.gdata`, empieza con las mismas
tres líneas.  Los siguientes capítulos lo construyen, paso a paso, en el
directorio de nuestro propio juego.
