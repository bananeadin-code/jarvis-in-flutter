# Modelo de huella de voz

La identificación de quién habla usa WeSpeaker ResNet34-LM, un modelo de reconocimiento de hablante entrenado con VoxCeleb por el proyecto WeSpeaker (https://github.com/wenet-e2e/wespeaker) y publicado en Hugging Face (https://huggingface.co/Wespeaker/wespeaker-voxceleb-resnet34-LM) con licencia Creative Commons Attribution 4.0. A partir de un fragmento de voz produce una huella de 256 números; dos fragmentos de la misma persona dan huellas muy parecidas y los de personas distintas no.

El modelo se publica en formato ONNX y la app lo ejecuta en ese mismo formato con ONNX Runtime, la librería de Microsoft que tiene versión oficial para Android. No se convierte a TFLite: las herramientas que convierten ONNX a TFLite no admiten las operaciones que usa este modelo, y convertirlo añadiría un paso que puede cambiar los resultados sin aportar nada. La palabra de activación sigue usando LiteRT, así que la app lleva los dos motores.

El cuaderno convert_wespeaker.ipynb descarga el modelo en una revisión fija, comprueba su huella SHA-256, reduce sus pesos a 8 bits con ONNX Runtime y verifica con grabaciones de LibriSpeech que la versión reducida da casi la misma huella que la original y sigue separando a las personas; si no se parece lo suficiente, guarda la original sin reducir. Se abre en Google Colab desde https://colab.research.google.com/github/bananeadin-code/jarvis-in-flutter/blob/main/tools/speaker/convert_wespeaker.ipynb con un entorno de CPU, y tarda unos 10 minutos.

El cuaderno produce dos archivos. speaker_embedding.onnx se copia en apps/mobile/android/app/src/main/assets/speaker/ y es el modelo que ejecuta la app con ONNX Runtime. fbank_fixture.json se copia en apps/mobile/test/fixtures/ y contiene un segundo de audio de prueba con el banco de filtros y la huella que calcula WeSpeaker para él, de modo que los tests de la app comprueben que el audio se prepara exactamente igual: 80 bandas de Kaldi, ventanas de Hamming de 25 ms cada 10 ms, audio en escala de 16 bits y la media de cada banda restada en toda la frase.

La huella de voz nunca sale del teléfono. Al Brain solo llega quién habla y con qué seguridad.
