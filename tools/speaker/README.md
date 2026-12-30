# Modelo de huella de voz

La identificación de quién habla usa WeSpeaker ResNet34-LM, un modelo de reconocimiento de hablante entrenado con VoxCeleb por el proyecto WeSpeaker (https://github.com/wenet-e2e/wespeaker) y publicado en Hugging Face (https://huggingface.co/Wespeaker/wespeaker-voxceleb-resnet34-LM) con licencia Creative Commons Attribution 4.0. A partir de un fragmento de voz produce una huella de 256 números; dos fragmentos de la misma persona dan huellas muy parecidas y los de personas distintas no.

El cuaderno convert_wespeaker.ipynb descarga el modelo en una revisión fija, comprueba su huella SHA-256, lo convierte de ONNX a TFLite con pesos de 8 bits y verifica con grabaciones de LibriSpeech que la versión convertida da casi la misma huella que la original y sigue separando a las personas. Se abre en Google Colab desde https://colab.research.google.com/github/bananeadin-code/jarvis-in-flutter/blob/main/tools/speaker/convert_wespeaker.ipynb con un entorno de CPU, y tarda unos 15 minutos.

El cuaderno produce dos archivos. speaker_embedding.tflite se copia en apps/mobile/android/app/src/main/assets/speaker/ y es el modelo que ejecuta la app con LiteRT. fbank_fixture.json se copia en apps/mobile/test/fixtures/ y contiene un segundo de audio de prueba con el banco de filtros y la huella que calcula WeSpeaker para él, de modo que los tests de la app comprueben que el audio se prepara exactamente igual: 80 bandas de Kaldi, ventanas de Hamming de 25 ms cada 10 ms, audio en escala de 16 bits y la media de cada banda restada en toda la frase.

La huella de voz nunca sale del teléfono. Al Brain solo llega quién habla y con qué seguridad.
