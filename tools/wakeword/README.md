# Modelo propio de la palabra de activación

La app incluye el modelo hey_jarvis de openWakeWord, entrenado con la frase en inglés «Hey Jarvis». Este directorio contiene el cuaderno train_jarvis.ipynb para entrenar un modelo propio que reaccione a la palabra suelta «Jarvis», tanto en su pronunciación inglesa como en la española («yarvis»).

Para abrirlo en Google Colab basta con entrar a https://colab.research.google.com/github/bananeadin-code/jarvis-in-flutter/blob/main/tools/wakeword/train_jarvis.ipynb una vez que el archivo esté en la rama main. Antes de ejecutar nada hay que elegir una GPU T4 en el tipo de entorno de ejecución. El cuaderno se ejecuta en orden de arriba abajo y tarda entre una y dos horas en una sesión gratuita.

El entrenamiento usa el método automático de openWakeWord. Primero genera unos 30 000 ejemplos sintéticos de la palabra con el modelo de voces LibriTTS de Piper, con distintos hablantes, velocidades y entonaciones, y otros tantos ejemplos de palabras parecidas que no deben activarlo. Después los mezcla con eco de salas reales, ruido ambiental y música, y finalmente entrena un clasificador pequeño sobre el mismo modelo de embeddings que ya usa la app, usando unas 2 000 horas de audio variado como ejemplos negativos y 11 horas de validación para controlar las activaciones falsas.

Colab trae Python 3.12 y las versiones que necesita el entrenamiento de openWakeWord solo existen para Python 3.10, por eso el cuaderno crea un entorno aislado con uv y fija las versiones de cada paquete, de openWakeWord y del generador de voces. Si alguna celda falla por una dependencia, el mensaje de error completo basta para corregir la versión correspondiente.

Al terminar, el cuaderno convierte el modelo a TFLite, comprueba que su entrada sea de 16 embeddings de 96 valores como espera el detector de la app y que dé la misma puntuación que la versión ONNX, y lo descarga como jarvis.tflite. Ese archivo se copia en apps/mobile/android/app/src/main/assets/wakeword/ y la app lo prefiere automáticamente sobre hey_jarvis, sin cambios de código. La notificación del servicio y la herramienta wake_word pasan a indicar «Jarvis» como palabra.

Si en el uso diario se activa con alguna palabra concreta, se agrega a custom_negative_phrases en la sección de configuración y se vuelve a entrenar. Si cuesta que reaccione, se puede subir el número de ejemplos a 50 000 o más, a costa de más tiempo de entrenamiento.

Sobre la licencia: el código de openWakeWord es Apache 2.0, pero su entrenamiento usa conjuntos de datos con licencias no comerciales o desconocidas, la misma razón por la que sus modelos preentrenados se publican bajo CC BY-NC-SA 4.0. Un modelo entrenado con este cuaderno debe tratarse igual: sirve para uso personal y no comercial.
