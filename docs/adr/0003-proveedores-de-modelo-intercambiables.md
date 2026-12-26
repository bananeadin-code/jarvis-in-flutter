# ADR 0003: Proveedores de modelo intercambiables

- Estado: Aceptado
- Fecha: 2026-12-26

## Contexto
El Brain necesita un modelo de lenguaje. La API de Anthropic cobra por uso con
fondos de la consola, mientras que Claude Code en modo script puede usar la
suscripción personal del autor, con límites compartidos con su uso diario.

## Decisión
El Brain depende de una interfaz ModelProvider con streaming. La primera
implementación llama a la API de mensajes por HTTP, sin SDK oficial para Dart.
Una segunda implementación usará Claude Code en modo script con la suscripción,
y la API quedará como respaldo cuando la suscripción alcance su límite.

## Consecuencias
+ El resto del Brain no depende de un proveedor concreto.
+ El costo de cada turno se registra para comparar proveedores con datos reales.
- El cliente HTTP propio debe mantener por su cuenta reintentos, streaming y
  cambios de versión de la API.
- El uso de la suscripción es exclusivamente personal y no puede ofrecerse a
  terceros.