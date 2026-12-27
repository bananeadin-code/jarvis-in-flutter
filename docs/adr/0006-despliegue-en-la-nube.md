# ADR 0006: Despliegue del Brain en una máquina pequeña de la nube

- Estado: Aceptado
- Fecha: 2026-12-27

## Contexto
El Brain corría en el equipo de desarrollo y Jarvis solo funcionaba con ese equipo
encendido. El autor no tiene un equipo propio que pueda quedarse encendido y busca
la opción más barata, simple y segura. El modo suscripción necesita la CLI de
Claude Code dentro del entorno del Brain.

## Decisión
El Brain se despliega como contenedor en una máquina e2-micro de la capa gratuita
de Google Cloud. La máquina no acepta conexiones entrantes desde internet: se une
a la tailnet personal del autor, se administra por Tailscale SSH y publica el Brain
solo dentro de la tailnet con tailscale serve.

El Dockerfile produce dos variantes. La variante api conserva la imagen mínima sin
sistema operativo. La variante subscription usa Debian slim con la CLI de Claude
Code en una versión fija y con las actualizaciones automáticas desactivadas. Cada
etiqueta de versión publica la variante subscription en GitHub Container Registry
con SBOM y procedencia, junto con el APK de la app.

El contenedor corre como usuario sin privilegios, con el sistema de archivos de
solo lectura, sin capacidades de Linux y con un límite de memoria. Los datos
persistentes viven en un volumen y los secretos en un archivo de entorno con
permisos restringidos en la máquina.

## Consecuencias
+ Jarvis queda disponible sin depender del equipo del autor.
+ La superficie expuesta a internet es nula.
+ Cada versión publicada es reproducible: la misma etiqueta define el APK, el Brain
  y la versión de la CLI.
- La máquina tiene 1 GB de memoria; una llamada de la CLI usa unos 160 MB, por lo
  que se agrega memoria swap como margen.
- La capa gratuita exige que la cuenta de facturación siga activa al terminar la
  prueba gratuita.
- Actualizar la CLI de Claude Code es un cambio explícito en el Dockerfile.