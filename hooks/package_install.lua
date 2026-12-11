local docker = require("sablier_docker")
local group = require("sablier_group")
local project = require("sablier_project")

---Create the containers a group is missing, stopped, in the compose project mise runs in. Only
---services with no container are passed to compose, so nothing that exists is recreated and
---nothing is started: Sablier wakes the group on demand.
---@param self Plugin
---@param ctx PackageActionCtx
function PLUGIN:PackageInstall(ctx)
    local p = docker.project(project.require_dir())
    local containers = docker.containers(p.name)
    for _, pkg in ipairs(ctx.packages) do
        local g = group.compare(p, containers, pkg.name)
        if #g.services == 0 then
            local fix = 'declare "sablier:' .. pkg.name .. '" in the mise.toml of the stack that defines it'
            local labels = "sablier.enable=true and sablier.group=" .. pkg.name
            error("the compose project in " .. p.dir .. " has no service labelled " .. labels .. "; " .. fix, 0)
        end
        if #g.missing > 0 then
            local what = "create " .. table.concat(g.missing, " ") .. " (stopped) in " .. p.dir
            if ctx.dry_run then
                print("would " .. what)
            else
                print(what)
                docker.create(p.dir, g.missing)
            end
        end
    end
end
