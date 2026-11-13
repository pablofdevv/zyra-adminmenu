# Framework compatibility

Set `Config.Framework` in `config.lua`:

- `auto`: detects `qbx_core`, then `qb-core`, then `es_extended`.
- `qbcore`: QBCore.
- `esx`: ESX Legacy.
- `qbox`: Qbox.

Start order:

```cfg
ensure oxmysql
ensure ox_lib          # recommended
ensure qb-core         # OR es_extended OR qbx_core
ensure screenshot-basic
ensure zyra_adminmenu
```

The bridge normalizes callbacks, notifications, online player data, identifiers,
jobs, money, inventories and administrative actions. QBCore and Qbox use their
native shared item/job/vehicle catalogs. ESX uses its item/job registries; because
ESX has no standard shared vehicle catalog, configure `Config.VehicleCatalog`.

Offline character and owned-vehicle pages follow the framework database schema.
Qbox uses the QB-compatible `players` schema. For heavily customized ESX database
schemas, adapt the table/column queries in `server/server.lua` to your server.
