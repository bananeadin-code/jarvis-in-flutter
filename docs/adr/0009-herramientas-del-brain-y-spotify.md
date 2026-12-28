# ADR 0009: Herramientas que ejecuta el Brain y control de Spotify por su API

- Estado: Aceptado
- Fecha: 2026-12-28

## Contexto
Hasta la fase 3C todas las herramientas se ejecutaban en el teléfono: el Brain
decidía con el motor de políticas y le pedía al teléfono que actuara. Para
Spotify eso no bastaba. La búsqueda estándar de Android abría Spotify con el
texto en el buscador pero no empezaba a reproducir, y el modelo informaba que la
música sonaba cuando no era así. El usuario tiene Spotify Premium, que permite
controlar la reproducción con la API web de Spotify, una API que vive en
internet y no en el teléfono.

## Decisión
El Brain admite herramientas propias además de las del teléfono. Cada una tiene
la misma definición que las demás, con su nivel de riesgo y su esquema cerrado,
y una función que se ejecuta dentro del Brain. La conversación pasa primero por
el motor de políticas y las confirmaciones como con cualquier herramienta, y
solo después, si la herramienta es del Brain, la ejecuta localmente con un
límite de tiempo en vez de enviarla al teléfono. El servidor MCP interno las
expone igual que al resto, así que la suscripción y la API comparten catálogo y
reglas.

Spotify es el primer conjunto de herramientas del Brain: reproducir por tipo,
listar playlists, poner en cola, guardar en Me gusta, aleatorio y repetición,
dispositivos de Spotify Connect, transferir y estado. Todas son de riesgo
libre porque solo afectan a la reproducción del propio usuario.

La vinculación usa el flujo de código de autorización con PKCE, sin secreto de
cliente. El administrador la inicia desde la línea de comandos, que pide al
Brain el enlace, escucha la redirección en la dirección local de su propia
computadora y devuelve el código al Brain por la ruta de administración. El
Brain guarda los tokens en el archivo spotify.json dentro de su directorio de
datos, renueva el de acceso antes de que venza y guarda el nuevo token de
renovación cuando Spotify lo rota. Si Spotify revoca la renovación, el Brain
borra el archivo y las herramientas piden volver a vincular.

Las herramientas de reproducción comprueban el estado real después de dar la
orden y lo devuelven al modelo. Si no suena, la respuesta lo dice
explícitamente para que el modelo no afirme lo contrario. La búsqueda del
teléfono para otras apps de música hace la misma comprobación.

## Consecuencias
El Brain necesita la variable SPOTIFY_CLIENT_ID para ofrecer estas
herramientas; sin ella no aparecen en el catálogo. Los tokens se guardan sin
cifrar dentro del volumen de datos del contenedor, igual que el registro de
dispositivos, porque una clave de cifrado tendría que vivir en el mismo servidor.
La app de Spotify queda en el nivel personal de su API, limitado al dueño con
Premium y a cinco usuarios más, con la búsqueda limitada a diez resultados por
tipo desde febrero de 2026. Reproducir necesita que Spotify esté abierto en algún
dispositivo; si no lo está, la herramienta le indica al modelo que lo abra con
app_open antes de reintentar.
