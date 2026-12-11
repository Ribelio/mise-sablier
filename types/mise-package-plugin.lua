---@meta
--- LuaCATS types for mise package manager plugins (mise 2026.12.6).
--- Shapes follow https://mise.jdx.dev/package-plugin-development.html

---@class PackageRequest
---@field name string The package name after the manager prefix, e.g. "kata@Dangerboi/kata-plugin"
---@field version? string The requested pin; nil for "latest"

---@class PackageInstalledCtx
---@field packages PackageRequest[] Every request in this run

---@class PackageState
---@field name string The request's name
---@field state "installed"|"missing"
---@field version? string The installed version, for an installed package

---@class PackageInstalledResult
---@field packages PackageState[] One entry for every request

---@class PackageActionCtx
---@field packages PackageRequest[] The requests the hook must act on
---@field dry_run? boolean true for --dry-run: print what would happen and change nothing
---@field update? boolean true for --update: refresh the manager's metadata first

---@class PackageUninstallCtx
---@field packages PackageRequest[] The packages to remove; version is the installed version

---@class Plugin
---@field PackageInstalled? fun(self: Plugin, ctx: PackageInstalledCtx): PackageInstalledResult
---@field PackageInstall? fun(self: Plugin, ctx: PackageActionCtx)
---@field PackageUpgrade? fun(self: Plugin, ctx: PackageActionCtx)
---@field PackageUninstall? fun(self: Plugin, ctx: PackageUninstallCtx)
