# ADR 0010: Huella de voz en el teléfono con WeSpeaker y ONNX Runtime

- Estado: Aceptado
- Fecha: 2026-12-30

## Contexto
Jarvis se despierta al oír su nombre, pero hasta ahora no sabía quién se lo
decía. Cualquier persona cerca del teléfono podía aprobar de palabra una acción
que habla en nombre del dueño, como responder un mensaje. Hacía falta reconocer
la voz del dueño sin enviar su voz a ningún servidor y sin depender de una
conexión.

El reconocimiento de voz de Android no entrega el audio, así que la única
grabación disponible es la de la palabra de activación, que ya procesa el
servicio que la escucha. El modelo elegido, WeSpeaker ResNet34-LM, se publica
en formato ONNX. Se intentó convertirlo a TFLite para usar el mismo motor que la
palabra de activación, pero las herramientas de conversión no admiten las
operaciones de la versión de ONNX que usa el modelo.

## Decisión
El modelo se ejecuta tal como se publica, con ONNX Runtime para Android, con los
pesos reducidos a 8 bits. Un cuaderno de Colab descarga una revisión fija del
modelo, lo cuantiza, comprueba que su resultado se parece al del original y
genera datos de referencia con los que los tests de la app verifican que el
audio se prepara exactamente igual que en WeSpeaker.

El servicio de la palabra de activación guarda siempre en memoria los dos
últimos segundos de audio. Al oír la palabra, deja una copia que se puede leer
una sola vez durante treinta segundos. La app compara esa grabación con la
huella del dueño, registrada antes en el propio teléfono a partir de diez a
veinte repeticiones de «Jarvis» y guardada cifrada con una llave del Android
Keystore. Al Brain solo llega, junto al siguiente mensaje, si la voz es la del
dueño y con qué puntuación.

El motor de políticas usa ese dato para endurecer las reglas, nunca para
relajarlas. Si en los últimos minutos la voz que despertó a Jarvis no era la del
dueño, un sí de palabra no aprueba ninguna acción y hace falta el botón o la
huella dactilar. Si no hay voz registrada, o la voz es la del dueño, todo
funciona como antes, y las acciones críticas siguen exigiendo la huella
dactilar.

## Consecuencias
La voz y la huella nunca salen del teléfono, y la verificación funciona sin
conexión. Que el teléfono decida si la voz es del dueño no abre una puerta nueva:
el teléfono ya es el dispositivo de confianza, y un resultado falso solo podría
evitar una restricción que antes no existía.

La app lleva dos motores de inferencia, LiteRT para la palabra de activación y
ONNX Runtime para la huella de voz. Las librerías nativas de ONNX Runtime pesan
entre 26 y 45 MB por arquitectura, así que las versiones se publican con un APK
por arquitectura, y el del teléfono queda en un tamaño parecido al del APK
único anterior.

La verificación es tan buena como la grabación de la palabra de activación, que
es corta. El umbral que separa al dueño de los demás es provisional y debe
ajustarse con grabaciones reales. Un error en contra del dueño solo le obliga a
confirmar con el botón.
