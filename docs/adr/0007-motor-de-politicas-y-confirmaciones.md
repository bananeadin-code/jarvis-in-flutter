# ADR 0007: Motor de políticas determinista y confirmaciones del usuario

- Estado: Aceptado
- Fecha: 2026-12-27

## Contexto
Jarvis empezó a actuar sobre el teléfono: controla la música, lee notificaciones
y responde mensajes en nombre del usuario. El modelo de lenguaje decide qué
herramienta usar, pero no puede ser quien autorice las acciones: puede
equivocarse, y el contenido que lee, como un mensaje recibido, puede intentar
manipularlo. Además, el propósito del asistente es actuar cuando el usuario no
puede tocar el teléfono, así que la confirmación debe poder darse por voz.

## Decisión
Cada herramienta del catálogo del Brain declara un nivel de riesgo: libre,
confirmación, crítico o prohibido. Un motor de políticas escrito en código
determinista, sin modelo de lenguaje, decide cada llamada a partir de ese nivel y
de un contexto de confianza. Su respuesta es permitir, rechazar o pedir la
aprobación del usuario con un nivel exigido. Las herramientas prohibidas no se
muestran al modelo y las desconocidas se rechazan.

Cuando se necesita aprobación, el Brain envía a la app una petición de
confirmación con los datos exactos de la acción y un resumen construido a partir
de esos datos. La app arma el texto que muestra y lee en voz alta con la
información que ella misma tiene, como el contacto al que se responde, escucha la
respuesta y devuelve si se aprobó y con qué método: botón, voz o huella. El Brain,
no la app, decide si ese método alcanza para el nivel exigido. El nivel de
confirmación acepta cualquier método; el nivel fuerte solo acepta la huella. Una
respuesta que no se entiende se pregunta una vez más y luego cuenta como
negativa, igual que el silencio pasado un tiempo límite.

El contexto de confianza registra la última verificación con huella. Durante
unos minutos después de ella, las acciones críticas solo piden una confirmación
simple. El mismo contexto está pensado para recibir más adelante quién habla y
una palabra clave como factores adicionales.

Todo el flujo pasa por una única función del Brain, tanto si responde la API como
si responde la suscripción a través del servidor MCP, de modo que ambos caminos
comparten exactamente las mismas reglas.

## Consecuencias
+ Ninguna frase del modelo ni ningún texto recibido puede saltarse una
  confirmación.
+ Lo que el usuario confirma es exactamente lo que se ejecuta.
+ Las reglas se pueden leer y probar como código, y los niveles y métodos están
  modelados con enumeraciones, por lo que un caso nuevo no compila hasta tener
  una política.
+ El usuario puede aprobar sin tocar el teléfono en las acciones que no son
  críticas.
- La confirmación por voz depende de la transcripción; una frase mal entendida
  obliga a repetir.
- Un "sí" dicho en voz alta puede ser imitado por otra persona cerca del
  teléfono, por eso lo crítico exige huella hasta que existan factores de voz más
  fuertes.