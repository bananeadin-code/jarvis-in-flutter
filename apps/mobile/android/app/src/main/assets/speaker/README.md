# Modelo de huella de voz

El archivo speaker_embedding.onnx es el modelo WeSpeaker ResNet34-LM del proyecto WeSpeaker (https://github.com/wenet-e2e/wespeaker), entrenado con VoxCeleb y publicado en Hugging Face (https://huggingface.co/Wespeaker/wespeaker-voxceleb-resnet34-LM, revisión f0c48c298fd835726c27956a5d617bad7115627e) con licencia Creative Commons Attribution 4.0 International (https://creativecommons.org/licenses/by/4.0/).

El modelo está modificado: sus pesos se han reducido a 8 bits con la cuantización dinámica de ONNX Runtime, mediante el cuaderno tools/speaker/convert_wespeaker.ipynb, para que ocupe unos 6,5 MB en vez de 25. Con grabaciones de LibriSpeech, la huella que da la versión reducida tiene un parecido de coseno de al menos 0,989 con la huella de la original.

La app lo ejecuta con ONNX Runtime. Recibe el banco de filtros de Kaldi de una frase, con forma [1, T, 80], y devuelve una huella de 256 valores, con forma [1, 256].
