# ADR 0005: Conversación por WebSocket con protocolo compartido

- Estado: Aceptado
- Fecha: 2026-12-26

## Contexto
La app necesita recibir las respuestas en tiempo real para hablar mientras el
modelo escribe, poder interrumpir a Jarvis y, más adelante, recibir peticiones
del Brain para ejecutar herramientas en el teléfono.

## Decisión
Cada conversación es una conexión WebSocket autenticada con el token del
dispositivo antes del upgrade. Los mensajes se definen una sola vez en el paquete
jarvis_protocol como clases selladas con un campo type, compartidas por el Brain y
la app. Cada respuesta referencia el id del mensaje que contesta. Una conversación
admite una respuesta a la vez y puede cancelarse. El historial vive en memoria
durante la conexión y se mantiene siempre válido para la API: un turno sin
respuesta se retira del historial.

## Consecuencias
+ Un cambio en el protocolo que no se maneje en ambos lados no compila.
+ Cancelar una respuesta detiene el modelo y deja de consumir tokens.
+ El Brain se construye en Docker desde la raíz del repositorio para incluir el
  protocolo; el contexto se limita con una lista blanca.
- Al cortarse la conexión se pierde la conversación; la memoria persistente llega
  en una fase posterior.