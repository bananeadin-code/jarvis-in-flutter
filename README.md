# Jarvis

[![CI](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml)
[![Security](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml)
[![Release](https://img.shields.io/github/v/release/bananeadin-code/jarvis-in-flutter)](https://github.com/bananeadin-code/jarvis-in-flutter/releases/latest)

Jarvis es un asistente personal de voz para Android, diseñado para uso propio. Se le habla de forma natural, interpreta lo que se le dice con un modelo de lenguaje y responde en voz alta mientras genera la respuesta. El proyecto se construye por fases, cada una terminada y utilizable antes de pasar a la siguiente. La primera fase, que incluye la conversación por voz, el servidor y el despliegue completo, ya está en uso diario. La siguiente fase agrega acciones sobre el teléfono, como controlar la música o responder mensajes.

## Arquitectura

El sistema tiene dos partes que se comunican por una conexión WebSocket cifrada. La aplicación móvil, escrita en Flutter, se encarga de la voz y de la interfaz. El Brain, un servidor escrito en Dart, mantiene cada conversación con el modelo de lenguaje y decide cómo responder.

El repositorio es un monorepo con tres paquetes independientes. La app vive en apps/mobile, el Brain en services/brain y el protocolo compartido en packages/protocol. El protocolo define una sola vez, como clases selladas, todos los mensajes que intercambian ambas partes, de modo que un cambio que no se maneje en los dos lados no compila. Las decisiones de diseño se documentan como registros de decisiones de arquitectura en docs/adr.

## Funcionamiento

Al tocar el micrófono, la app transcribe la voz en tiempo real con el reconocedor de Android. El reconocedor corta el audio a su propio criterio, así que la app vuelve a escuchar de forma automática y une los fragmentos hasta detectar un silencio prolongado o hasta que el usuario decide enviar. Antes de enviar, la frase puede editarse o descartarse.

El texto viaja al Brain, que lo pasa al modelo junto con la personalidad del asistente y el historial de la conversación. La respuesta vuelve en fragmentos a medida que el modelo la genera. La app la divide en frases completas y empieza a leer la primera en voz alta mientras siguen llegando las demás, lo que reduce la espera a menos de un segundo. Si el usuario vuelve a hablar mientras el asistente responde, la voz se detiene y la respuesta se cancela en el Brain, lo que también detiene el consumo del modelo.

El Brain depende de una interfaz de proveedor de modelo con dos implementaciones. La principal ejecuta Claude Code en modo no interactivo con la suscripción personal del autor, aislado sin herramientas, sin configuración heredada y sin acceso a las credenciales del resto del sistema. La segunda llama directamente a la API de Claude mediante un cliente propio en Dart con streaming y reintentos. Si la suscripción falla o se acerca a su límite de uso, el Brain pasa a la API sin que la conversación lo note. Cada respuesta registra el proveedor, los tokens usados y su costo estimado.

La conexión de la app se recupera sola ante cortes de red con reintentos de espera creciente, y avisa cuando una reconexión inicia una conversación nueva.

## Tecnologías

La app usa Flutter y Dart, con Riverpod para el estado y el almacén cifrado de Android para las credenciales. El Brain usa Dart con el framework shelf. El razonamiento lo aporta Claude, de Anthropic. La red privada entre el teléfono y el servidor la provee Tailscale. El Brain corre como contenedor Docker en una máquina pequeña de Google Cloud. La integración y la entrega continuas corren en GitHub Actions, y las imágenes se publican en GitHub Container Registry.

## Seguridad

La seguridad del sistema no depende de ocultar el código. Las credenciales del modelo viven solo en el servidor y nunca se incluyen en la aplicación. El Brain acepta únicamente dispositivos emparejados mediante un código de un solo uso, que vence en minutos y se invalida tras varios intentos fallidos. A cambio, el dispositivo recibe un token aleatorio que la app guarda en el almacén cifrado por hardware de Android. El servidor conserva solo el hash de cada token, compara los secretos en tiempo constante y permite revocar un dispositivo en cualquier momento.

El servidor no acepta ninguna conexión entrante desde internet. Se une a una red privada de Tailscale exclusiva del autor, se administra por SSH dentro de esa red y publica el Brain solo para sus dispositivos, con HTTPS y certificado válido. El contenedor corre como usuario sin privilegios, con el sistema de archivos de solo lectura, sin capacidades de Linux y con un límite de memoria, y escucha únicamente dentro de la propia máquina.

Las versiones publicadas de la app se firman con una llave de release que se guarda fuera del repositorio, por lo que Android rechaza cualquier actualización que no provenga del autor.

La siguiente fase, en la que el asistente actuará sobre el teléfono, está diseñada para que la autorización de cada acción la decida un motor de políticas determinista y nunca el modelo. Las acciones de lectura se ejecutarán libremente, las que actúan en nombre del usuario requerirán confirmación explícita y las críticas exigirán autenticación biométrica. El contenido de mensajes y notificaciones se tratará siempre como datos y no como órdenes, de modo que una instrucción maliciosa escondida en un mensaje recibido no pueda ejecutar nada.

## Integración y entrega continuas

Cada pull request ejecuta formato, análisis estático estricto y pruebas de los tres paquetes, construye las dos variantes de la imagen del Brain y busca secretos filtrados en todo el historial. La rama principal está protegida y solo acepta cambios que superen esas verificaciones. Dependabot mantiene al día las dependencias de Dart, las acciones de GitHub y la imagen base de Docker.

Cada etiqueta de versión dispara una sola publicación para todo el sistema. Un flujo de trabajo compila el APK, lo firma y lo publica en GitHub Releases junto con su huella SHA-256. En paralelo, publica la imagen del Brain en GitHub Container Registry con su lista de componentes y su procedencia verificable. Cada flujo recibe solo los permisos que necesita. El teléfono recibe la app nueva a través de Obtainium, y el servidor revisa periódicamente si hay una imagen nueva y se actualiza solo, sin interrumpir la conversación si no hay cambios. La versión de la CLI de Claude Code dentro de la imagen está fijada, por lo que cada versión publicada es reproducible.

## Estado

Proyecto personal en desarrollo. La primera fase está completa y en uso. La siguiente fase incorpora servicios nativos en Kotlin para controlar la reproducción de música y leer y responder notificaciones, junto con el motor de políticas y las confirmaciones descritas en la sección de seguridad. El código se publica solo como muestra de trabajo y no tiene licencia de uso, por lo que todos los derechos están reservados.