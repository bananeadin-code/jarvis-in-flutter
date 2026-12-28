# Jarvis

[![CI](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml)
[![Security](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml)
[![Release](https://img.shields.io/github/v/release/bananeadin-code/jarvis-in-flutter)](https://github.com/bananeadin-code/jarvis-in-flutter/releases/latest)

Jarvis es un asistente personal de voz para Android, diseñado para uso propio. Se le habla de forma natural, interpreta lo que se le dice con un modelo de lenguaje y responde en voz alta mientras genera la respuesta. Además de conversar, actúa sobre el teléfono: controla la música y el volumen, dice qué está sonando, lee las notificaciones y responde mensajes, siempre con la confirmación del usuario cuando la acción habla en su nombre. El proyecto se construye por fases, cada una terminada y utilizable antes de pasar a la siguiente, y las dos primeras ya están en uso diario.

## Arquitectura

El sistema tiene dos partes que se comunican por una conexión WebSocket cifrada. La aplicación móvil, escrita en Flutter, se encarga de la voz, de la interfaz y de ejecutar las acciones en el teléfono. El Brain, un servidor escrito en Dart, mantiene cada conversación con el modelo de lenguaje, decide qué acciones se permiten y le pide a la app que las ejecute.

El repositorio es un monorepo con tres paquetes independientes. La app vive en apps/mobile, el Brain en services/brain y el protocolo compartido en packages/protocol. El protocolo define una sola vez, como clases selladas, todos los mensajes que intercambian ambas partes, de modo que un cambio que no se maneje en los dos lados no compila. Las funciones del sistema operativo que Flutter no ofrece, como las teclas multimedia, el acceso a las notificaciones o la respuesta rápida a mensajes, están escritas en Kotlin y se exponen a Dart con Pigeon, que genera un puente tipado para ambos lenguajes a partir de un solo contrato. Las decisiones de diseño se documentan como registros de decisiones de arquitectura en docs/adr.

## Funcionamiento

Al tocar el micrófono, la app transcribe la voz en tiempo real con el reconocedor de Android. El reconocedor corta el audio a su propio criterio, así que la app vuelve a escuchar de forma automática y une los fragmentos hasta detectar un silencio prolongado o hasta que el usuario decide enviar. Antes de enviar, la frase puede editarse o descartarse.

El texto viaja al Brain, que lo pasa al modelo junto con la personalidad del asistente, un perfil opcional que el usuario escribe sobre sí mismo y el historial de la conversación. La respuesta vuelve en fragmentos a medida que el modelo la genera. La app la divide en frases completas y empieza a leer la primera en voz alta mientras siguen llegando las demás, lo que reduce la espera a menos de un segundo. Si el usuario vuelve a hablar mientras el asistente responde, la voz se detiene y la respuesta se cancela en el Brain, lo que también detiene el consumo del modelo.

Cuando la petición requiere actuar, el modelo pide una herramienta del catálogo del Brain, como pausar la música, leer las notificaciones o responder un mensaje. El Brain consulta su motor de políticas y, si la acción se permite, se la pide a la app, que la ejecuta y devuelve el resultado para que el modelo lo explique con naturalidad. Una respuesta puede encadenar varias herramientas, con un límite por respuesta y un tiempo máximo de espera para cada una.

El Brain depende de una interfaz de proveedor de modelo con dos implementaciones. La principal ejecuta Claude Code en modo no interactivo con la suscripción personal del autor, aislado sin herramientas propias, sin configuración heredada y sin acceso a las credenciales del resto del sistema. Para que esa vía también pueda actuar, el Brain incluye un servidor MCP que escucha solo dentro de la propia máquina y expone el mismo catálogo de herramientas, con un permiso distinto para cada respuesta que caduca al terminarla. La segunda implementación llama directamente a la API de Claude mediante un cliente propio en Dart con streaming y reintentos. Si la suscripción falla o se acerca a su límite de uso, el Brain pasa a la API sin que la conversación lo note, salvo que ya se haya ejecutado una acción, para no repetirla. Cada respuesta registra el proveedor, los tokens usados y su costo estimado.

La conexión de la app se recupera sola ante cortes de red con reintentos de espera creciente, y avisa cuando una reconexión inicia una conversación nueva.

## Tecnologías

La app usa Flutter y Dart, con Riverpod para el estado, el almacén cifrado de Android para las credenciales y la autenticación biométrica del sistema para las confirmaciones críticas. Las integraciones nativas están escritas en Kotlin y se conectan con Pigeon. El Brain usa Dart con el framework shelf e implementa su propio servidor MCP. El razonamiento lo aporta Claude, de Anthropic. La red privada entre el teléfono y el servidor la provee Tailscale. El Brain corre como contenedor Docker en una máquina pequeña de Google Cloud. La integración y la entrega continuas corren en GitHub Actions, y las imágenes se publican en GitHub Container Registry.

## Seguridad

La seguridad del sistema no depende de ocultar el código. Las credenciales del modelo viven solo en el servidor y nunca se incluyen en la aplicación. El Brain acepta únicamente dispositivos emparejados mediante un código de un solo uso, que vence en minutos y se invalida tras varios intentos fallidos. A cambio, el dispositivo recibe un token aleatorio que la app guarda en el almacén cifrado por hardware de Android. El servidor conserva solo el hash de cada token, compara los secretos en tiempo constante y permite revocar un dispositivo en cualquier momento.

El servidor no acepta ninguna conexión entrante desde internet. Se une a una red privada de Tailscale exclusiva del autor, se administra por SSH dentro de esa red y publica el Brain solo para sus dispositivos, con HTTPS y certificado válido. El contenedor corre como usuario sin privilegios, con el sistema de archivos de solo lectura, sin capacidades de Linux y con un límite de memoria, y escucha únicamente dentro de la propia máquina.

La autorización de cada acción la decide un motor de políticas determinista y nunca el modelo. Cada herramienta declara su nivel de riesgo. Las de lectura se ejecutan libremente. Las que actúan en nombre del usuario, como responder un mensaje, se detienen hasta que el usuario confirma con la voz o con un botón, y las críticas exigen además su huella. El texto de cada confirmación se construye a partir de los datos exactos de la acción y no de lo que diga el modelo, y lo que se ejecuta es precisamente lo que se confirmó. Una respuesta dudosa cuenta como negativa. Una vez verificada la huella, el sistema confía en esa verificación durante unos minutos, y está diseñado para sumar más adelante el reconocimiento de la voz del dueño y una palabra clave como factores de confianza.

El contenido de mensajes y notificaciones se trata siempre como datos y no como órdenes. Llega al modelo marcado como texto de terceros, recortado y sin identificadores innecesarios, y aunque una instrucción maliciosa escondida en un mensaje convenciera al modelo, el motor de políticas seguiría exigiendo la confirmación del usuario. Las herramientas prohibidas ni siquiera se muestran al modelo, y la app solo ejecuta las acciones que ella misma tiene registradas, con su propia validación de cada dato. El acceso a las notificaciones lo concede y lo retira el propio usuario desde los ajustes de Android, y el Brain registra qué acciones se pidieron y cómo se aprobaron, pero nunca su contenido.

Las versiones publicadas de la app se firman con una llave de release que se guarda fuera del repositorio, por lo que Android rechaza cualquier actualización que no provenga del autor.

## Integración y entrega continuas

Cada pull request ejecuta formato, análisis estático estricto y pruebas de los tres paquetes, construye las dos variantes de la imagen del Brain y busca secretos filtrados en todo el historial. Las pruebas cubren en especial las garantías de seguridad, como que una acción rechazada nunca llegue al teléfono o que un permiso caducado ya no abra el servidor MCP. La rama principal está protegida y solo acepta cambios que superen esas verificaciones. Dependabot mantiene al día las dependencias de Dart, las acciones de GitHub y la imagen base de Docker.

Cada etiqueta de versión dispara una sola publicación para todo el sistema. Un flujo de trabajo compila el APK, lo firma y lo publica en GitHub Releases junto con su huella SHA-256. En paralelo, publica la imagen del Brain en GitHub Container Registry con su lista de componentes y su procedencia verificable. Cada flujo recibe solo los permisos que necesita. El teléfono recibe la app nueva a través de Obtainium, y el servidor revisa periódicamente si hay una imagen nueva y se actualiza solo, sin interrumpir la conversación si no hay cambios. La versión de la CLI de Claude Code dentro de la imagen está fijada, por lo que cada versión publicada es reproducible.

## Estado

Proyecto personal en desarrollo. Las dos primeras fases están completas y en uso: la conversación por voz con el servidor y su despliegue, y las acciones sobre el teléfono con el motor de políticas y las confirmaciones. Las siguientes fases amplían el control del teléfono y de sus ajustes, permiten activar al asistente por voz con la pantalla bloqueada y reconocer quién le habla, agregan memoria a largo plazo y avisos proactivos, y terminan con una etapa de pulido. El código se publica solo como muestra de trabajo y no tiene licencia de uso, por lo que todos los derechos están reservados.