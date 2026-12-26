# ADR 0001: Monorepo con paquetes independientes

- Estado: Aceptado
- Fecha: 2026-12-25

## Contexto
El repo contiene una app Flutter (apps/mobile), un servidor Dart (services/brain)
y un paquete compartido (packages/protocol). El Brain se despliega como imagen
Docker basada en el SDK de Dart, sin Flutter.

## Decisión
No usar pub workspaces. Cada paquete tiene su propio pubspec.lock y las
dependencias internas se declaran con `path:`.

## Consecuencias
+ El Brain se construye en Docker sin necesitar el SDK de Flutter.
+ Cada parte se puede probar y versionar por separado.
- Hay que ejecutar `pub get` en cada paquete (el CI lo hace por paquete).