# ADR 0008: Servidor MCP interno para las herramientas de la suscripción

- Estado: Aceptado
- Fecha: 2026-12-27

## Contexto
El Brain tiene dos proveedores de modelo. Con la API, el propio Brain recibe las
peticiones de herramientas y controla el ciclo completo. Con la suscripción,
Claude Code ejecuta su propio ciclo de herramientas dentro de un proceso aparte y
solo puede usar herramientas externas a través de MCP. Ambos caminos debían tener
el mismo catálogo y las mismas reglas de autorización, sin duplicar código.

## Decisión
El Brain incluye un servidor MCP propio, escrito a mano sobre shelf, que
implementa solo los métodos necesarios: inicialización, ping, listar herramientas
y llamar herramientas. Escucha únicamente en la interfaz local de la máquina y en
un puerto que asigna el sistema operativo, y rechaza las peticiones que traen un
encabezado de origen de navegador.

Cada respuesta del asistente recibe un permiso aleatorio propio, que se entrega a
Claude Code en su configuración MCP y se revoca al terminar la respuesta, pase lo
que pase. Cada llamada que llega con ese permiso se dirige a la función de
ejecución de la conversación correspondiente, la misma que usa la API, con su
motor de políticas, sus límites y sus confirmaciones. El servidor MCP no decide
nada por sí mismo.

Claude Code sigue sin herramientas propias y sin otros servidores MCP. Solo se le
permiten por nombre las herramientas del catálogo, y se le fija un tiempo máximo
de espera por herramienta mayor que el de una confirmación. Si la suscripción
falla después de haber ejecutado una herramienta, el Brain no repite la
respuesta con la API, para no ejecutar la acción dos veces.

## Consecuencias
+ La API y la suscripción ven exactamente las mismas herramientas y reglas.
+ El servidor no es alcanzable fuera de la máquina, y un permiso viejo no sirve.
+ El protocolo implementado es pequeño y auditable, sin dependencias nuevas.
- Implementar MCP a mano obliga a seguir los cambios de versión del protocolo.
- Una falla de la suscripción a mitad de una acción no se recupera de forma
  automática; el usuario debe repetir la petición.