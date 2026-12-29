# Modelos de la palabra de activación

Los archivos melspectrogram.tflite, embedding_model.tflite y hey_jarvis_v0.1.tflite vienen del release v0.5.1 de openWakeWord, de David Scripka (https://github.com/dscripka/openWakeWord). El código de openWakeWord se distribuye con licencia Apache 2.0 y sus modelos preentrenados con licencia Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (https://creativecommons.org/licenses/by-nc-sa/4.0/). El modelo de embeddings es una reimplementación del modelo speech_embedding de Google publicado con licencia Apache 2.0.

Estos modelos se usan sin modificaciones y solo con fines personales y no comerciales.

Si en esta carpeta existe un archivo jarvis.tflite, la app lo usa en lugar de hey_jarvis_v0.1.tflite. Debe ser un clasificador de openWakeWord con entrada de 16 embeddings de 96 valores.
