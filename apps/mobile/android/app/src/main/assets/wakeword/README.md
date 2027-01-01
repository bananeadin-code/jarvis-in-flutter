# Modelos de la palabra de activación

Los archivos melspectrogram.tflite, embedding_model.tflite y hey_jarvis_v0.1.tflite vienen del release v0.5.1 de openWakeWord, de David Scripka (https://github.com/dscripka/openWakeWord). El código de openWakeWord se distribuye con licencia Apache 2.0 y sus modelos preentrenados con licencia Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (https://creativecommons.org/licenses/by-nc-sa/4.0/). El modelo de embeddings es una reimplementación del modelo speech_embedding de Google publicado con licencia Apache 2.0.

Estos modelos se usan sin modificaciones y solo con fines personales y no comerciales.

Si en esta carpeta existe un archivo jarvis.tflite, la app lo usa en lugar de hey_jarvis_v0.1.tflite. Debe ser un clasificador de openWakeWord con entrada de 16 embeddings de 96 valores.

El archivo jarvis.tflite es un modelo propio entrenado con el cuaderno tools/wakeword/train_jarvis.ipynb para la palabra suelta «Jarvis», en su pronunciación inglesa y como «yarvis». Se entrenó con 30 000 clips sintéticos positivos y 30 000 negativos y dio, con umbral 0,5, un recall de 0,50 y 3,9 activaciones falsas por hora en el conjunto de validación de openWakeWord. Su SHA-256 es b4aa80c9ed3ade384e29f033fdb13006938025cc395fad81f53da34d7f5e6994.
