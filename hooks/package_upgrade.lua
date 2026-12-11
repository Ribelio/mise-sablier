---Changes nothing, on purpose. Without this hook mise would call PackageInstall for installed
---groups, and `compose up --no-start` recreates a container whose config changed: a running one
---would be stopped under Sablier. After editing a group's compose file, recreate it yourself.
---@param self Plugin
---@param ctx PackageActionCtx
function PLUGIN:PackageUpgrade(ctx)
    for _, pkg in ipairs(ctx.packages) do
        print(pkg.name .. ": nothing to upgrade; recreate with `docker compose up --no-start` in its stack")
    end
end
