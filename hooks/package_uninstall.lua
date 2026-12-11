local docker = require("sablier_docker")

---Remove the containers of each group, and nothing else of their compose project. A group with
---a container that is not stopped is left whole, so it stays installed and mise offers it again
---at the next prune. mise calls this only from prune, only for groups it created itself and no
---tracked config declares, so it looks by label in every project: the stack may be gone.
---@param self Plugin
---@param ctx PackageUninstallCtx
function PLUGIN:PackageUninstall(ctx)
    for _, pkg in ipairs(ctx.packages) do
        local names, busy = {}, {}
        for _, c in ipairs(docker.group_containers(pkg.name)) do
            table.insert(names, c.name)
            if c.state ~= "created" and c.state ~= "exited" and c.state ~= "dead" then
                table.insert(busy, c.name .. " is " .. c.state)
            end
        end
        if #busy > 0 then
            print("skipping group " .. pkg.name .. ": " .. table.concat(busy, ", ") .. "; prune again when it is idle")
        elseif #names > 0 then
            print("removing " .. table.concat(names, " ") .. " (group " .. pkg.name .. ")")
            docker.remove(names)
        end
    end
end
