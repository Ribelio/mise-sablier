local docker = require("sablier_docker")

---Stop and remove the containers of each group, and nothing else of their compose project.
---mise calls this only from prune, only for groups it created itself (never on a dry run).
---@param self Plugin
---@param ctx PackageUninstallCtx
function PLUGIN:PackageUninstall(ctx)
    for _, pkg in ipairs(ctx.packages) do
        local names = docker.group_containers(pkg.name)
        if #names > 0 then
            print("removing " .. table.concat(names, " ") .. " (group " .. pkg.name .. ")")
            docker.remove(names)
        end
    end
end
