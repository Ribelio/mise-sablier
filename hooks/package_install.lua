local docker = require("sablier_docker")
local project = require("sablier_project")

---Create each group's containers, stopped, from the compose project mise runs in. Never starts
---anything: Sablier wakes the group on demand.
---@param self Plugin
---@param ctx PackageActionCtx
function PLUGIN:PackageInstall(ctx)
    local cwd = project.cwd()
    local dir = project.find_dir(cwd)
    if not dir then
        local fix = "run mise in the stack directory whose compose file defines the group"
        error("no compose file in " .. cwd .. " or above it; " .. fix, 0)
    end
    for _, pkg in ipairs(ctx.packages) do
        local services = docker.group_services(dir, pkg.name)
        if #services == 0 then
            local fix = 'declare "sablier:' .. pkg.name .. '" in the mise.toml of the stack that defines it'
            local labels = "sablier.enable=true and sablier.group=" .. pkg.name
            error("the compose project in " .. dir .. " has no service labelled " .. labels .. "; " .. fix, 0)
        end
        local what = "create " .. table.concat(services, " ") .. " (stopped) in " .. dir
        if ctx.dry_run then
            print("would " .. what)
        else
            print(what)
            docker.create(dir, services)
        end
    end
end
