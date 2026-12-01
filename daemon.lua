-- =========================================================================
-- WORKSTATION ACTIVITY DAEMON (WAYLAND / ARCH LINUX)
-- Save events at ~/.local/share/activity_tracker/activity_YYYY-MM-DD.jsonl
-- By Lucas Barbosa aka The Old Fool
-- =========================================================================

local io = require("io")
local os = require("os")

-- 1. Make sure destination folder exists
local home = os.getenv("HOME") or ""
local dataDir = (os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")) .. "/activity_tracker"
os.execute(string.format('mkdir -p "%s"', dataDir))

local function cleanOutput(text)
    if not text then return "" end
    return text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("['\"]", "")
end

local function escapeJson(str)
    if not str then return "" end
    return str:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', ' '):gsub('\r', '')
end

-- 2. Graphics identification
local function detectCompositor()
    if os.getenv("HYPRLAND_INSTANCE_SIGNATURE") then
        return "hyprland"
    elseif os.getenv("SWAYSOCK") then
        return "sway"
    end

    local desktop = (os.getenv("XDG_CURRENT_DESKTOP") or ""):lower()
    if desktop:find("gnome") then
        return "gnome"
    elseif desktop:find("kde") then
        return "kde"
    end

    return "generic"
end

-- 3. Capture methods
local function getGnomeWindow()
    local cmdClass =
    "gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell/Extensions/WindowsExt --method org.gnome.Shell.Extensions.WindowsExt.FocusClass 2>/dev/null"
    local cmdTitle =
    "gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell/Extensions/WindowsExt --method org.gnome.Shell.Extensions.WindowsExt.FocusTitle 2>/dev/null"

    local hClass = io.popen(cmdClass)
    local outClass = hClass and hClass:read("*a") or ""
    if hClass then hClass:close() end

    local hTitle = io.popen(cmdTitle)
    local outTitle = hTitle and hTitle:read("*a") or ""
    if hTitle then hTitle:close() end

    local app = outClass:match("%('(.-)'")
    local title = outTitle:match("%('(.-)'")

    if app and app ~= "" then
        return app:lower(), title or "Principal"
    end
    return nil, nil
end

local function getKdeWindow()
    local h = io.popen("kdotool getactivewindow getwindowclassname 2>/dev/null")
    local app = h and h:read("*a")
    if h then h:close() end

    h = io.popen("kdotool getactivewindow getwindowname 2>/dev/null")
    local title = h and h:read("*a")
    if h then h:close() end

    app = cleanOutput(app)
    title = cleanOutput(title)
    if app ~= "" then
        return app:lower(), (title ~= "" and title or "Principal")
    end
    return nil, nil
end

local function getHyprlandWindow()
    local h = io.popen("hyprctl -j activewindow 2>/dev/null")
    if not h then return nil, nil end
    local out = h:read("*a")
    h:close()

    local class = out:match('"class":%s*"([^"]+)"')
    local title = out:match('"title":%s*"([^"]+)"')
    if class and class ~= "" then
        return class:lower(), title or "Principal"
    end
    return nil, nil
end

local function getSwayWindow()
    local cmd =
    "swaymsg -t get_tree 2>/dev/null | jq -r '.. | try select(.focused == true) | {app: (.app_id // .window_properties.class), title: .name} | \"\\(.app)|\\(.title)\"'"
    local h = io.popen(cmd)
    if not h then return nil, nil end
    local out = h:read("*a")
    h:close()

    local app, title = out:match("^(.-)|(.*)$")
    if app and app ~= "null" and app ~= "" then
        return app:lower(), cleanOutput(title)
    end
    return nil, nil
end

local compositor = detectCompositor()
print(string.format("[INICIALIZADO] Compositor detectado: %s", compositor:upper()))
print(string.format("[INICIALIZADO] Diretório de dados: %s", dataDir))

local function getActiveWindow()
    if compositor == "gnome" then
        return getGnomeWindow()
    elseif compositor == "kde" then
        return getKdeWindow()
    elseif compositor == "hyprland" then
        return getHyprlandWindow()
    elseif compositor == "sway" then
        return getSwayWindow()
    end
    return nil, nil
end

-- 4. Atomic writing in disc
local function writeRecord(app, title, durationSeconds)
    if not app or durationSeconds <= 0 then return end

    local curDate = os.date("%Y-%m-%d")
    local filePath = string.format("%s/activity_%s.jsonl", dataDir, curDate)

    local file, err = io.open(filePath, "a")
    if not file then
        print(string.format("[ERRO DE ESCRITA] %s", tostring(err)))
        return
    end

    local line = string.format(
        '{"timestamp":%d,"time_str":"%s","app":"%s","title":"%s","duration":%d}\n',
        os.time(),
        os.date("%H:%M:%S"),
        escapeJson(app),
        escapeJson(title),
        math.floor(durationSeconds)
    )

    file:write(line)
    file:flush()
    file:close()

    print(string.format("[SALVO] %s | %ds | %s", app, durationSeconds, title:sub(1, 35)))
end

-- 5. Loops
local current = {
    app = nil,
    title = nil,
    duration = 0
}

while true do
    local app, title = getActiveWindow()

    if app then
        if app ~= current.app or title ~= current.title then
            -- If changed windows, saves and automatically the time spent in the previous window
            if current.app and current.duration > 0 then
                writeRecord(current.app, current.title, current.duration)
            end
            current.app = app
            current.title = title or "Principal"
            current.duration = 0
        end

        current.duration = current.duration + 1

        -- record every 5 seconds on the current window for instant feedback
        if current.duration >= 5 then
            writeRecord(current.app, current.title, current.duration)
            current.duration = 0
        end
    else
        -- Blocked screen or no focus
        if current.app and current.duration > 0 then
            writeRecord(current.app, current.title, current.duration)
            current.app = nil
            current.title = nil
            current.duration = 0
        end
    end

    os.execute("sleep 1")
end
