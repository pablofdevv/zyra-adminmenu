-- ═══════════════════════════════════════════════════════════════
--  ZYRA STORE — Migración desde una instalación anterior (Midas)
--  Ejecuta esto SOLO si ya tenías el panel instalado con las
--  tablas antiguas y quieres conservar los baneos y nombres.
--  Si es una instalación nueva, ignora este archivo y usa
--  zyrastore_bans.sql + install.sql.
-- ═══════════════════════════════════════════════════════════════
RENAME TABLE `midas_bans` TO `zyrastore_bans`;
RENAME TABLE `midas_adminpanel_names` TO `zyrastore_names`;
