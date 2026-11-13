# zyra_adminmenu

Recurso de FiveM (GTA V, roleplay) para Zyra Store que combina un panel de administración en NUI con un módulo anti-cheat server-side. Compatible con QBCore, Qbox y ESX Legacy mediante un bridge de frameworks.

Versión según `fxmanifest.lua`: 2.3.0.

## Características

### Panel de administración
- Acceso por whitelist de licencias FiveM (`Config.AllowedLicenses`) y roles de propietario (`Config.OwnerLicenses`).
- Acciones sobre jugadores: ir/traer, revivir, curar, congelar, espectar, dar dinero, asignar trabajo, avisar, expulsar y banear.
- Acciones propias: noclip, modo dios, invisibilidad y autorrevivir.
- Acciones de servidor: anuncio global y limpieza del mundo.
- Mapa en vivo (Zyra Tracker) con tiles de GTA V, información de vehículo y estado de muerte de los jugadores.
- Multi Stream: vigilancia de las pantallas de varios jugadores a la vez, con límite de capturas por rendimiento. Requiere `screenshot-basic`.
- Menú rápido de acciones con tecla configurable.
- Registro de acciones de administración y gestión de grupos de personal.
- Interfaz en varios idiomas (ver `README_LOCALES.md`).

### Escudo anti-cheat (server-side)
Puede desactivarse con `Config.UseZyraAnticheat = false` en `config_ac.lua`.
- Limitación de flood de eventos de red por jugador.
- Detección de explosiones prohibidas o excesivas (`explosionEvent`).
- Detección de spawn masivo de entidades (`entityCreating`).
- Comprobación de salud y armadura imposibles.
- Detección de teletransporte o saltos de distancia imposibles, con excepciones para administradores.
- Lista configurable de eventos protegidos.
- Escalado de sanciones: aviso, expulsión o baneo según reincidencia.
- Baneos persistentes en base de datos, comprobados al conectar por licencia, Discord o IP.
- Aviso a los administradores conectados y envío de detecciones a Discord.
- Comando `/acprobe` para probar cada detección sin herramientas externas.

Límites: un recurso Lua no puede frenar cualquier ataque. Los inyectores nativos avanzados requieren un anti-cheat a nivel de plataforma. Este módulo cubre los abusos detectables desde el servidor y está pensado para complementar esa capa.

## Tecnologías y dependencias

Lua 5.4 (`lua54 'yes'`), NUI en HTML, CSS y JavaScript vanilla, y fuentes incluidas en `html/fonts/`.

Dependencias declaradas en `fxmanifest.lua`:
- `oxmysql`: obligatorio (`@oxmysql/lib/MySQL.lua`).

Dependencias detectadas en el código:
- `qb-core`, `qbx_core` o `es_extended`: uno de ellos (detección automática con `Config.Framework = "auto"`).
- `ox_lib`: recomendado. Si está iniciado, el bridge lo usa para notificaciones.
- `screenshot-basic`: opcional. Solo para Multi Stream.
- Inventarios (opcional): `ox_inventory`, `qs-inventory`, `qb-inventory`, `chezza-inventory`.
- Menús de ropa (opcional): `illenium-appearance` o `qb-clothing`, según `Config.ClothingMenu`.

## Instalación

1. Copia la carpeta del recurso a `resources/` con el nombre `zyra_adminmenu`.
2. Asegura el orden de arranque en `server.cfg`, después de las dependencias:

```cfg
ensure oxmysql
ensure ox_lib            # recomendado
ensure qb-core           # o qbx_core, o es_extended
ensure screenshot-basic  # opcional, para Multi Stream
ensure zyra_adminmenu
```

3. Base de datos:
   - Instalación nueva: el recurso crea `zyrastore_bans` y `zyrastore_names` al arrancar si no existen. Opcionalmente puedes importar `sql/zyrastore_bans.sql` antes del primer arranque. `sql/install.sql` crea `zyra_bans` y `zyra_admin_logs`; ver el apartado Estado antes de usarlo.
   - Migración desde una instalación con tablas `midas_*`: ejecuta `sql/migrar_desde_midas.sql` antes del primer arranque de esta versión. Si `zyrastore_bans` ya existe, el `RENAME` fallará.
4. Configura `config.lua` y `config_ac.lua` (ver el apartado Configuración). Puedes usar `config.example.lua` como referencia de los valores sensibles.
5. Reinicia el recurso o el servidor.

Discord: discord.gg/zyrastore

## Configuración

| Archivo | Contenido |
|---|---|
| `config.lua` | Idioma (`Config.Locale`), framework (`Config.Framework`), webhook de Discord (`Config.DiscordWebhook`), licencias con acceso (`Config.AllowedLicenses`, `Config.OwnerLicenses`), tablas a borrar al eliminar un personaje, garaje por defecto, tecla del menú rápido. |
| `config_ac.lua` | Interruptor del escudo (`Config.UseZyraAnticheat`), umbrales, acciones, armas y vehículos bloqueados, eventos protegidos. |
| `config.example.lua` | Plantilla con marcadores para los valores sensibles. No se carga desde el manifiesto. |
| `README_FRAMEWORKS.md` | Detalle de compatibilidad con frameworks. |
| `README_LOCALES.md` | Cambio de idioma. |

Para ESX, rellena `Config.VehicleCatalog`, porque ESX no tiene catálogo de vehículos estándar.

El panel tiene dos niveles de permiso basados en la licencia FiveM. Los comandos del anti-cheat `/actest`, `/acprobe` y `/acreset` exigen la ACE `zyra.admin.admin` o `zyra.admin.owner`. Ejemplo:

```cfg
add_ace group.admin zyra.admin.admin allow
add_ace group.owner zyra.admin.owner allow
```

## Uso

Comandos y atajos encontrados en el código:
- `/adminpanel`: abre el panel. Solo para licencias de la whitelist.
- `zyra_quickmenu`: menú rápido. Tecla por defecto `F7` (`Config.QuickAccessMenuKey`).
- `zyra_qa_noclip`, `zyra_qa_invisibility`, `zyra_qa_deletecar`: acciones del menú rápido. Atajos por defecto en `Config.QuickAccessDefaultBinds` (`N`, `I`, `X`).
- `/actest`: prueba el anti-cheat desde el juego.
- `/acprobe <vector>`: prueba un vector concreto (`health`, `armor`, `blink`, `flood`, `spawn`, `weapon`, `explosion`, `protected`) o `all`. Los bans se degradan a expulsión en modo prueba.
- `/acreset`: reinicia el estado del anti-cheat. Desde consola también funciona.

Exports del recurso (`server/anticheat.lua`, `server/ac_shim.lua`): `DiscordLog`, `BanPlayer`, `PurgePlayer`, `Flag`, `MarkTeleport`, `PlayerCard`, `ReportEconomy`.

## Estructura

```
zyra_adminmenu/
├── fxmanifest.lua        Manifiesto del recurso
├── config.lua            Configuración general
├── config.example.lua    Plantilla de valores sensibles (no cargada)
├── config_ac.lua         Configuración del anti-cheat
├── bridge/               Compatibilidad QBCore / Qbox / ESX (cliente y servidor)
├── client/
│   ├── client.lua        Lógica del cliente (cargada por el manifiesto)
│   ├── protect.lua       Protección del cliente
│   └── main.lua          No está en el manifiesto (ver Estado)
├── server/
│   ├── server.lua        Lógica principal del servidor
│   ├── anticheat.lua     Detecciones
│   ├── ac_enforce.lua    Sanciones
│   ├── ac_config.lua     Persistencia de la configuración del anti-cheat
│   ├── ac_antidump.lua   Protección del recurso
│   ├── ac_shim.lua       Puente entre anti-cheat y panel
│   └── main.lua          No está en el manifiesto (ver Estado)
├── shared/ac_catalog.lua Catálogo de armas, vehículos y props
├── locales/              Idiomas (de, en, es, fr, it, nl, pl, pt, ru, tr) y loader.lua
├── html/                 Interfaz NUI (index.html, app.js, style.css, fuentes, imágenes, sonidos)
├── sql/                  Scripts SQL de instalación y migración
├── components/           Demos TSX (React) no referenciadas por el recurso
└── logs/                 Carpeta de logs (.keep)
```

## Estado

- La instalación y el funcionamiento no se han probado en un servidor FiveM. Este repositorio se preparó sin ejecutar el recurso.
- Ficheros fuera del manifiesto: `client/main.lua` y `server/main.lua` no se cargan. `server/main.lua` usa `Config.Perms`, que no está definido en ningún fichero, y define `AdminLevel`, que también define `server/ac_shim.lua`. Si se cargara, habría conflicto. Recomendación: revisar y eliminar si no se usan.
- Tablas: `sql/install.sql` crea `zyra_bans` y `zyra_admin_logs`. El código cargado usa `zyrastore_bans` (creada por `server/server.lua`); `zyra_bans` y `zyra_admin_logs` solo aparecen en `server/main.lua`, que no se carga. Pendiente de confirmar si `install.sql` es necesario.
- Migración: `server/server.lua` contiene una migración desde una tabla `store_bans`. Pendiente de documentar.
- Carpeta `data/`: el recurso lee y escribe `data/accounts.json`, `data/playtime.json`, `data/groups.json` y `data/anticheat.json`. La carpeta no está incluida en este repositorio. Pendiente de verificar si el servidor la crea automáticamente o si hay que crearla.
- `Config.Command` se usa en `client/main.lua` pero no está definido en `config.lua`. Solo afecta al fichero que no se carga.
- `components/` contiene demos de React/TSX. No están referenciadas por el manifiesto ni por el runtime.
- `html/style.css.bak-eleven` es una copia de `html/style.css`. Se excluye del control de versiones con `*.bak-*`.
- Versiones anteriores de este README mencionaban comandos y permisos no encontrados en el código (`/admin`, tecla F9, permisos por ACE para el panel). Este README describe el comportamiento del código.
- Pendiente de verificar: enlace de Discord (`discord.gg/zyrastore`).

## Pendiente

- Licencia del proyecto.
- Pruebas en servidor FiveM con las dependencias indicadas.
- Confirmar el comportamiento de la carpeta `data/` y de `sql/install.sql`.

## Créditos y avisos de terceros

Sin avisos de terceros en el código ni en el manifiesto más allá de las dependencias listadas.

## Licencia

La licencia de este proyecto no ha sido definida por el propietario.
