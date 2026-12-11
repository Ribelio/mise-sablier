local docker = require("sablier_docker")
local group = require("sablier_group")
local project = require("sablier_project")

---Recreate, still stopped, the containers of each group whose compose config changed. A running
---one is skipped: recreating it would stop it under Sablier. mise sends only installed groups
---(every service has a container); `apply` handles the missing ones.
---@param self Plugin
---@param ctx PackageActionCtx
function PLUGIN:PackageUpgrade(ctx)
    local p = docker.project(project.require_dir())
    local containers = docker.containers(p.name)
    for _, pkg in ipairs(ctx.packages) do
        for _, c in ipairs(group.compare(p, containers, pkg.name).stale) do
            -- Read again right before acting: Sablier may have started it since the listing.
            local state = docker.state(c.name)
            if state ~= "created" and state ~= "exited" then
                print("skipping " .. c.name .. ": it is " .. state .. "; upgrade again when Sablier has stopped it")
            elseif ctx.dry_run then
                print("would recreate " .. c.name .. " (stopped) from the changed config of " .. c.service)
            else
                print("recreating " .. c.name .. " (stopped) from the changed config of " .. c.service)
                docker.create(p.dir, { c.service })
            end
        end
    end
end
