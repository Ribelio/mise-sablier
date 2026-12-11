local docker = require("sablier_docker")

---A group is installed when at least one of its containers exists, running or stopped.
---Read-only: one `docker ps -a` for the whole batch.
---@param self Plugin
---@param ctx PackageInstalledCtx
---@return PackageInstalledResult
function PLUGIN:PackageInstalled(ctx)
    local counts = docker.group_counts()
    local results = {}
    for _, pkg in ipairs(ctx.packages) do
        local count = counts[pkg.name]
        results[#results + 1] = {
            name = pkg.name,
            state = count and "installed" or "missing",
            -- Opaque to mise (no pins); shown in the Installed column of `status`.
            version = count and (count .. (count == 1 and " container" or " containers")) or nil,
        }
    end
    return { packages = results }
end
