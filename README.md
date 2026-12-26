# Jarvis

[![CI](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/ci.yml)
[![Security](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/bananeadin-code/jarvis-in-flutter/actions/workflows/security.yml)
[![Release](https://img.shields.io/github/v/release/bananeadin-code/jarvis-in-flutter)](https://github.com/bananeadin-code/jarvis-in-flutter/releases/latest)

Jarvis es un asistente personal de voz para Android, diseñado para uso propio. Escucha una orden hablada, la interpreta con un modelo de lenguaje y responde con voz. Además ejecuta acciones en el teléfono, como responder mensajes, controlar la música o resolver tareas cotidianas. El proyecto está en desarrollo activo y se construye por fases, cada una terminada y utilizable antes de pasar a la siguiente, por lo que algunas de las capacidades descritas aquí todavía están en construcción.

## Arquitectura

El sistema tiene dos partes que se comunican por una conexión WebSocket cifrada. La aplicación móvil, escrita en Flutter, se encarga de la voz, de la interfaz y de ejecutar acciones en el dispositivo. El Brain, un servidor escrito en Dart, mantiene la conversación con el modelo de lenguaje, guarda la memoria y decide qué herramientas usar.

Cuando el usuario habla, la app convierte la voz en texto y lo envía al Brain. El Brain consulta al modelo, que puede responder directamente o pedir el uso de una herramienta. Si la herramienta pertenece al teléfono, por ejemplo reproducir música, el Brain le pide a la app que la ejecute y espera el resultado antes de continuar. La respuesta final vuelve a la app, que la reproduce con voz.

Las funciones que dependen del sistema Android, como leer y responder notificaciones o controlar sesiones multimedia, se implementan en Kotlin como servicios nativos y se comunican con Flutter mediante canales de plataforma generados con Pigeon.

El repositorio es un monorepo con tres paquetes independientes. La app vive en apps/mobile, el Brain en services/brain y el protocolo compartido en packages/protocol. El protocolo define los mensajes que intercambian ambas partes, de modo que cualquier cambio se valida al compilar los dos lados. Las decisiones de diseño se documentan como registros de decisiones de arquitectura en docs/adr.

## Tecnologías

La app usa Flutter y Dart, con Kotlin para los servicios nativos de Android. El Brain usa Dart con el framework shelf y se distribuye como una imagen Docker que contiene únicamente un ejecutable nativo sobre una imagen base vacía, lo que reduce su tamaño y su superficie de ataque. El razonamiento lo aporta la API de Claude de Anthropic, a través de un cliente propio escrito en Dart. La integración y la entrega continuas corren en GitHub Actions.

## Seguridad

La seguridad del sistema no depende de ocultar el código. La clave de la API del modelo vive solo en el Brain y nunca se incluye en la aplicación. El Brain acepta únicamente dispositivos emparejados mediante un código de un solo uso, que a cambio reciben un token guardado en el almacén cifrado por hardware de Android y que puede revocarse en cualquier momento.

Las acciones se clasifican por nivel de riesgo. Las de lectura se ejecutan libremente, las que actúan en nombre del usuario, como enviar un mensaje, requieren confirmación explícita, y las críticas exigen autenticación biométrica. La decisión de si una acción está autorizada la toma un motor de políticas determinista y nunca el modelo, de modo que una instrucción maliciosa escondida en un mensaje recibido no puede ejecutar nada. El contenido de mensajes y notificaciones se trata siempre como datos y no como órdenes.

Las versiones publicadas se firman con una llave de release que se guarda fuera del repositorio, por lo que Android rechaza cualquier actualización que no provenga del autor.

## Integración y entrega continuas

Cada pull request ejecuta formato, análisis estático estricto y pruebas de los tres paquetes, construye la imagen del Brain y busca secretos filtrados en todo el historial. La rama principal está protegida y solo acepta cambios que superen esas verificaciones. Dependabot mantiene al día las dependencias de Dart, las acciones de GitHub y la imagen base de Docker.

Al publicar una etiqueta de versión, un flujo de trabajo compila el APK, lo firma con la llave de release guardada en los secretos del repositorio y lo publica en GitHub Releases junto con su huella SHA-256. La app no se distribuye por Google Play: el teléfono recibe las actualizaciones a través de Obtainium.

## Estado

Proyecto personal en desarrollo. El código se publica solo como muestra de trabajo y no tiene licencia de uso, por lo que todos los derechos están reservados.