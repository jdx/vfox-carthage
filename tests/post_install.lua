-- Runs PostInstall on a tree whose symlinks lead outside the install directory once the
-- hook moves things, and checks that nothing out there changed.
-- Usage, from the repository root: lua tests/post_install.lua
local tmp = assert(io.popen("mktemp -d"):read("*l"))

local function sh(command)
    local ok = os.execute("cd '" .. tmp .. "' && " .. command)
    assert(ok == true or ok == 0, "command failed: " .. command)
end

local function read(path)
    local file = assert(io.open(tmp .. "/" .. path))
    local content = file:read("*a")
    file:close()
    return content
end

local function write(path, content)
    local file = assert(io.open(tmp .. "/" .. path, "w"))
    file:write(content)
    file:close()
end

RUNTIME = { osType = "darwin" }
PLUGIN = {}
dofile("hooks/post_install.lua")

-- `pkgutil` is macOS only: stand in for it by unpacking a prepared payload
local execute = os.execute
os.execute = function(command)
    local expanded = command:match('^pkgutil %-%-expand ".-" "(.-)"$')
    if expanded then
        command = "mkdir -p '"
            .. expanded
            .. "/CarthageApp.pkg' && cp '"
            .. tmp
            .. "/Payload' '"
            .. expanded
            .. "/CarthageApp.pkg/'"
    end
    return execute(command)
end

local function install(prepare)
    sh("rm -rf root tree && mkdir root tree && touch root/Carthage.pkg")
    sh("cd tree && " .. prepare .. " && find . | cpio -o 2>/dev/null | gzip > ../Payload")
    return pcall(PLUGIN.PostInstall, PLUGIN, { rootPath = tmp .. "/root" })
end

sh("mkdir -p outside/local/bin outside/bin && touch outside/local/bin/carthage outside/bin/carthage outside/carthage")
sh("chmod -R go-rwx outside && chmod 600 outside/local/bin/carthage outside/bin/carthage outside/carthage")

assert(install("mkdir -p usr/local/bin && touch usr/local/bin/carthage"))
sh("test -x root/bin/carthage")

for _, payload in ipairs({
    "ln -s ../../../outside usr",
    "mkdir usr && ln -s ../../../../outside usr/local",
    "mkdir -p usr/local && ln -s ../../../../../outside usr/local/bin",
    "mkdir -p usr/local/bin && ln -s ../../../../../../outside/carthage usr/local/bin/carthage",
}) do
    assert(not install(payload), "accepted: " .. payload)
end
sh("test -f outside/local/bin/carthage -a -f outside/bin/carthage -a -f outside/carthage")
sh("test ! -x outside/carthage -a ! -x outside/bin/carthage -a ! -x outside/local/bin/carthage")

os.execute("rm -rf '" .. tmp .. "'")
print("ok")
