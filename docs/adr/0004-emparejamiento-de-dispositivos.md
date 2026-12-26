# ADR 0004: Emparejamiento de dispositivos con código de un solo uso

- Estado: Aceptado
- Fecha: 2026-12-26

## Contexto
El Brain solo debe aceptar el teléfono del autor. El código fuente y el APK son
públicos, así que la seguridad no puede depender de un secreto incluido en la app.

## Decisión
El autor genera, con un token de administrador que solo existe en el servidor,
un código de ocho caracteres que vence en cinco minutos, es de un solo uso y se
invalida tras cinco intentos fallidos. El teléfono lo canjea una vez por un token
aleatorio de 256 bits. El Brain guarda únicamente el hash SHA-256 del token, en un
archivo JSON escrito de forma atómica. Las comparaciones de secretos se hacen en
tiempo constante. Las rutas de administración no existen si no hay token de
administrador configurado.

## Consecuencias
+ Un APK descargado por otra persona no puede usar el Brain.
+ Robar el archivo de dispositivos no permite suplantar al teléfono.
+ Un dispositivo perdido se revoca sin afectar a los demás.
- Un JSON es suficiente para un solo usuario; con más datos se migrará a una base
  de datos.