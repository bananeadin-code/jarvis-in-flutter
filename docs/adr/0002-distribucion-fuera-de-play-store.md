# ADR 0002: Distribución por GitHub Releases + Obtainium

- Estado: Aceptado
- Fecha: 2026-12-26

## Contexto
Jarvis es de uso personal y no se publicará en Google Play. Necesita permisos
sensibles (notificaciones, accesibilidad) que Play restringe.

## Decisión
Un tag `vX.Y.Z` dispara un workflow que compila un APK firmado con la llave de
release (guardada en GitHub Secrets) y lo publica en GitHub Releases. Obtainium
en el teléfono detecta e instala las nuevas versiones.

La variante debug usa el ID `.dev` para convivir con la versión release.

## Consecuencias
+ CD completo sin tienda de aplicaciones.
+ La llave nunca entra al repositorio.
- Perder la llave obliga a reinstalar la app: se respalda fuera del equipo.