# Diseño: afinamiento de la palabra de activación con la voz del usuario

Estado: propuesta para la fase 4C.

## Contexto
El detector de la palabra de activación usa un clasificador entrenado con voces sintéticas. Funciona con cualquier voz, pero eso también significa que no está ajustado a la del usuario: su tono, su acento y el micrófono de su teléfono. openWakeWord ofrece para esto los modelos verificadores personalizados, una segunda etapa pequeña que se entrena con unas pocas grabaciones reales del usuario y que solo decide sobre los fragmentos que el clasificador general ya considera candidatos.

## Propuesta
La app tendría una pantalla de entrenamiento de voz a la que se llega desde el menú. Pide al usuario que diga «Jarvis» entre diez y veinte veces, con pausas y variando un poco la distancia y el tono, y que después hable con normalidad durante medio minuto sin decirlo. Para cada grabación se calculan los mismos embeddings que usa el detector, con el mismo código de WakeWordDetector, de modo que el verificador ve exactamente lo que verá en uso.

Con esos ejemplos positivos y negativos se entrena en el propio teléfono una regresión logística sobre los 16 por 96 valores de cada ventana. Es un modelo de unos pocos miles de números que se entrena en menos de un segundo con descenso de gradiente simple en Kotlin, sin depender de ninguna librería nueva. Los pesos se guardan cifrados con el almacén de claves de Android y nunca salen del teléfono.

En uso, cuando la puntuación del clasificador general supera el umbral de la sensibilidad elegida, la ventana pasa además por el verificador. El disparo final combina ambas puntuaciones: el clasificador general asegura que se dijo la palabra y el verificador que se parece a como la dice el usuario. Con esto se puede bajar el umbral general para reaccionar más fácil sin aumentar las activaciones por la televisión u otras personas.

## Relación con la identificación del hablante
El verificador no es una identificación segura de la persona, porque trabaja con embeddings pensados para detectar palabras y no para distinguir voces, y sería fácil de engañar con una grabación. Su objetivo es la comodidad. La identificación del hablante de la fase 4C usará un modelo de huellas de voz propio, con su propio umbral, y alimentará el contexto de confianza del motor de políticas junto con la frase secreta y la huella dactilar. Ambas piezas comparten la pantalla de grabación y el almacenamiento cifrado en el teléfono, así que conviene construirlas juntas.

## Riesgos
Si las grabaciones de entrenamiento se hacen en un solo lugar, el verificador puede ajustarse demasiado a ese ambiente; por eso la pantalla pedirá repetir parte de las grabaciones en otro sitio o con otra distancia. Siempre habrá una opción para borrar el verificador y volver al comportamiento general.
