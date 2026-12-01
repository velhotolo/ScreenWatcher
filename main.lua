-- =========================================================================
-- ACTIVITY MONITOR & WORKSTATION TELEMETRY
-- Pure Lua + LÖVE 11.5 API (Wayland / Linux Native)
-- by Lucas Barbosa aka The Old Fool
-- =========================================================================

local dataDir = (os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")) .. "/activity_tracker"

local THEME = {
    background     = { 0.08, 0.09, 0.12 },
    header         = { 0.11, 0.13, 0.17 },
    panel          = { 0.12, 0.14, 0.18 },
    card           = { 0.15, 0.17, 0.22 },
    cardHover      = { 0.18, 0.21, 0.27 },
    border         = { 0.22, 0.25, 0.32 },
    borderActive   = { 0.35, 0.55, 0.85 },
    text           = { 0.92, 0.94, 0.96 },
    textDim        = { 0.55, 0.60, 0.68 },
    accent         = { 0.25, 0.55, 0.90 },
    success        = { 0.22, 0.72, 0.42 },
    warning        = { 0.95, 0.75, 0.25 },
    danger         = { 0.85, 0.25, 0.25 },
    scrollbarBg    = { 0.10, 0.11, 0.15 },
    scrollbarThumb = { 0.28, 0.32, 0.42 }
}

-- Application State
local availableDates = {}
local selectedDateIdx = 1
local appSummary = {}
local grandTotalSeconds = 0
local expandedApps = {}

-- Scroll & Dragging State
local scrollY = 0
local contentHeight = 0
local isDraggingScrollbar = false
local dragClickOffsetY = 0

-- Telemetry / Auto-Refresh
local autoRefresh = true
local refreshTimer = 0

-- UI Fonts
local fontTitle, fontBody, fontSmall, fontBadge

-- -------------------------------------------------------------------------
-- UTILITIES & VECTOR RENDERING
-- -------------------------------------------------------------------------
local function formatDuration(seconds)
    seconds = math.floor(tonumber(seconds) or 0)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%02dh %02dm %02ds", h, m, s)
    else
        return string.format("%02dm %02ds", m, s)
    end
end

local function isInside(px, py, x, y, w, h)
    return px >= x and px <= x + w and py >= y and py <= y + h
end

local function drawChevron(cx, cy, s, down, color)
    love.graphics.setColor(color)
    love.graphics.setLineWidth(1.8)
    if down then
        love.graphics.line(cx - s * 0.4, cy - s * 0.2, cx, cy + s * 0.3, cx + s * 0.4, cy - s * 0.2)
    else
        love.graphics.line(cx - s * 0.2, cy - s * 0.4, cx + s * 0.3, cy, cx - s * 0.2, cy + s * 0.4)
    end
    love.graphics.setLineWidth(1)
end

-- -------------------------------------------------------------------------
-- DATA ENGINE (PARSE & AGGREGATE)
-- -------------------------------------------------------------------------
local function findAvailableDates()
    local today = os.date("%Y-%m-%d")
    local found = {}

    local pipe = io.popen(string.format("ls -1 %s/activity_*.jsonl 2>/dev/null", dataDir))
    if pipe then
        for path in pipe:lines() do
            local dateStr = path:match("activity_(%d%d%d%d%-%d%d%-%d%d)%.jsonl")
            if dateStr then
                found[dateStr] = true
            end
        end
        pipe:close()
    end


    found[today] = true

    availableDates = {}
    for d in pairs(found) do
        table.insert(availableDates, d)
    end
    table.sort(availableDates, function(a, b) return a > b end)

    if selectedDateIdx > #availableDates then
        selectedDateIdx = 1
    end
end

local function loadLogData()
    if not availableDates[selectedDateIdx] then return end

    local curDate = availableDates[selectedDateIdx]
    local filename = string.format("%s/activity_%s.jsonl", dataDir, curDate)
    local file = io.open(filename, "r")

    local appMap = {}
    local newTotal = 0

    if file then
        for line in file:lines() do
            -- Extração de campos JSON
            local app = line:match('"app"%s*:%s*"(.-)"%s*[,}]')
            local title = line:match('"title"%s*:%s*"(.-)"%s*[,}]')
            local dur = tonumber(line:match('"duration"%s*:%s*(%d+)'))

            if app and dur and dur > 0 then
                app = app:gsub('\\"', '"'):gsub('\\\\', '\\'):lower()
                title = (title or "Principal"):gsub('\\"', '"'):gsub('\\\\', '\\')
                if title == "" then title = "Principal" end

                if not appMap[app] then
                    appMap[app] = {
                        app = app,
                        total = 0,
                        titles = {},
                        expanded = (expandedApps[app] == true)
                    }
                end

                appMap[app].total = appMap[app].total + dur
                appMap[app].titles[title] = (appMap[app].titles[title] or 0) + dur
                newTotal = newTotal + dur
            end
        end
        file:close()
    end

    local newSummary = {}
    for _, entry in pairs(appMap) do
        local titleList = {}
        for tName, tDur in pairs(entry.titles) do
            table.insert(titleList, { name = tName, duration = tDur })
        end
        table.sort(titleList, function(a, b) return a.duration > b.duration end)
        entry.sortedTitles = titleList

        table.insert(newSummary, entry)
    end

    table.sort(newSummary, function(a, b) return a.total > b.total end)

    appSummary = newSummary
    grandTotalSeconds = newTotal
end

-- -------------------------------------------------------------------------
-- LIFECYCLE HOOKS
-- -------------------------------------------------------------------------
function love.load()
    love.window.setTitle("Activity Tracker — Workstation Overview")
    love.window.setMode(1050, 700, { resizable = true, minwidth = 800, minheight = 500 })

    fontTitle = love.graphics.newFont(16)
    fontBody  = love.graphics.newFont(13)
    fontSmall = love.graphics.newFont(11)
    fontBadge = love.graphics.newFont(10)

    findAvailableDates()
    loadLogData()
end

function love.update(dt)
    if autoRefresh then
        refreshTimer = refreshTimer + dt
        if refreshTimer >= 1.0 then
            refreshTimer = 0
            loadLogData()
        end
    end

    -- Arraste da barra de rolagem
    if isDraggingScrollbar then
        local _, h = love.graphics.getDimensions()
        local topY = 120
        local bottomY = h - 34
        local viewH = bottomY - topY
        local maxScroll = math.max(0, contentHeight - viewH)

        if maxScroll > 0 then
            local my = love.mouse.getY()
            local thumbH = math.max(36, math.floor(viewH * (viewH / contentHeight)))
            local availableTrack = viewH - thumbH
            local normalizedY = math.max(0, math.min(availableTrack, my - topY - dragClickOffsetY))
            scrollY = (normalizedY / availableTrack) * maxScroll
        end
    end
end

function love.wheelmoved(_, dy)
    local _, h = love.graphics.getDimensions()
    local viewH = h - 154
    local maxScroll = math.max(0, contentHeight - viewH)
    scrollY = math.max(0, math.min(maxScroll, scrollY - dy * 42))
end

function love.keypressed(k)
    if k == "r" then
        findAvailableDates()
        loadLogData()
    elseif k == "space" then
        autoRefresh = not autoRefresh
    end
end

function love.mousepressed(mx, my, button)
    if button ~= 1 then return end
    local w, h = love.graphics.getDimensions()
    local topY = 120
    local bottomY = h - 34
    local viewH = bottomY - topY
    local maxScroll = math.max(0, contentHeight - viewH)

    -- 1. Date Selector (X: 24, Y: 74, W: 130, H: 28)
    if isInside(mx, my, 24, 74, 130, 28) and #availableDates > 1 then
        selectedDateIdx = (selectedDateIdx % #availableDates) + 1
        loadLogData()
        scrollY = 0
        return
    end

    -- 2. Reload Button (X: 164, Y: 74, W: 80, H: 28)
    if isInside(mx, my, 164, 74, 80, 28) then
        findAvailableDates()
        loadLogData()
        return
    end

    -- 3. Live Sync Toggle (X: 254, Y: 74, W: 130, H: 28)
    if isInside(mx, my, 254, 74, 130, 28) then
        autoRefresh = not autoRefresh
        return
    end

    -- 4. Scrollbar Track & Thumb Clicking
    local scrollbarX = w - 16
    local thumbH = (contentHeight > 0) and math.max(36, math.floor(viewH * (viewH / contentHeight))) or viewH
    local thumbY = topY + ((maxScroll > 0) and ((scrollY / maxScroll) * (viewH - thumbH)) or 0)

    if isInside(mx, my, scrollbarX - 4, topY, 16, viewH) then
        if isInside(mx, my, scrollbarX, thumbY, 10, thumbH) then
            isDraggingScrollbar = true
            dragClickOffsetY = my - thumbY
        else
            local clickTrackPos = my - topY - (thumbH / 2)
            local availableTrack = viewH - thumbH
            local normalizedY = math.max(0, math.min(availableTrack, clickTrackPos))
            scrollY = (normalizedY / availableTrack) * maxScroll
            isDraggingScrollbar = true
            dragClickOffsetY = thumbH / 2
        end
        return
    end

    -- 5. Card Accordion Expansion
    if my >= topY and my <= bottomY then
        local startY = topY - scrollY
        local cardW = w - 48

        for _, entry in ipairs(appSummary) do
            local titlesCount = #entry.sortedTitles
            local subH = entry.expanded and (titlesCount * 24 + 14) or 0
            local cardH = 64 + subH

            if isInside(mx, my, 24, startY, cardW, cardH) then
                if my <= startY + 64 then
                    entry.expanded = not entry.expanded
                    expandedApps[entry.app] = entry.expanded
                end
                return
            end
            startY = startY + cardH + 12
        end
    end
end

function love.mousereleased(_, _, button)
    if button == 1 then
        isDraggingScrollbar = false
    end
end

-- -------------------------------------------------------------------------
-- RENDERING PASS
-- -------------------------------------------------------------------------
function love.draw()
    local w, h = love.graphics.getDimensions()
    love.graphics.clear(THEME.background)

    -- =====================================================================
    -- 1. FIXED HEADER
    -- =====================================================================
    love.graphics.setColor(THEME.header)
    love.graphics.rectangle("fill", 0, 0, w, 114)
    love.graphics.setColor(THEME.border)
    love.graphics.line(0, 114, w, 114)

    -- Application Title
    love.graphics.setColor(THEME.accent)
    love.graphics.rectangle("fill", 24, 22, 4, 22, 2, 2)
    love.graphics.setFont(fontTitle)
    love.graphics.setColor(THEME.text)
    love.graphics.print("ACTIVITY MONITOR — WORKSTATION TELEMETRY", 36, 22)

    -- Global Stats Counter
    love.graphics.setFont(fontBody)
    love.graphics.setColor(THEME.textDim)
    local totalStr = "Logged Time: " .. formatDuration(grandTotalSeconds)
    love.graphics.print(totalStr, w - fontBody:getWidth(totalStr) - 24, 24)

    -- Top Controls
    local mx, my = love.mouse.getPosition()
    local curDate = availableDates[selectedDateIdx] or os.date("%Y-%m-%d")

    -- Date Button
    local hoverDate = isInside(mx, my, 24, 74, 130, 28)
    love.graphics.setColor(hoverDate and THEME.cardHover or THEME.card)
    love.graphics.rectangle("fill", 24, 74, 130, 28, 4, 4)
    love.graphics.setColor(THEME.border)
    love.graphics.rectangle("line", 24, 74, 130, 28, 4, 4)
    love.graphics.setFont(fontSmall)
    love.graphics.setColor(THEME.text)
    love.graphics.printf(curDate, 24, 81, 110, "center")
    drawChevron(140, 88, 6, true, THEME.textDim)

    -- Reload Button
    local hoverReload = isInside(mx, my, 164, 74, 80, 28)
    love.graphics.setColor(hoverReload and THEME.cardHover or THEME.card)
    love.graphics.rectangle("fill", 164, 74, 80, 28, 4, 4)
    love.graphics.setColor(THEME.border)
    love.graphics.rectangle("line", 164, 74, 80, 28, 4, 4)
    love.graphics.setColor(THEME.textDim)
    love.graphics.printf("↺ Reload", 164, 81, 80, "center")

    -- Live Sync Button
    local hoverSync = isInside(mx, my, 254, 74, 130, 28)
    love.graphics.setColor(hoverSync and THEME.cardHover or THEME.card)
    love.graphics.rectangle("fill", 254, 74, 130, 28, 4, 4)
    love.graphics.setColor(autoRefresh and THEME.success or THEME.border)
    love.graphics.rectangle("line", 254, 74, 130, 28, 4, 4)
    love.graphics.setColor(autoRefresh and THEME.success or THEME.textDim)
    love.graphics.printf(autoRefresh and "● Live Sync" or "○ Paused", 254, 81, 130, "center")

    -- =====================================================================
    -- 2. SCROLLABLE VIEWPORT
    -- =====================================================================
    local topY = 120
    local bottomY = h - 34
    local viewH = bottomY - topY
    local cardW = w - 48

    love.graphics.setScissor(20, topY, cardW + 8, viewH)

    local startY = topY - scrollY
    local computedHeight = 10

    if #appSummary > 0 then
        for _, entry in ipairs(appSummary) do
            local perc = (grandTotalSeconds > 0) and (entry.total / grandTotalSeconds) or 0
            local titlesCount = #entry.sortedTitles
            local subH = entry.expanded and (titlesCount * 24 + 14) or 0
            local cardH = 64 + subH

            -- Card Background
            local hover = isInside(mx, my, 24, startY, cardW, cardH) and (my >= topY and my <= bottomY)
            love.graphics.setColor(hover and THEME.cardHover or THEME.card)
            love.graphics.rectangle("fill", 24, startY, cardW, cardH, 6, 6)
            love.graphics.setColor(entry.expanded and THEME.borderActive or THEME.border)
            love.graphics.rectangle("line", 24, startY, cardW, cardH, 6, 6)

            -- Chevron toggle
            drawChevron(38, startY + 24, 7, entry.expanded, THEME.textDim)

            -- App Name
            love.graphics.setFont(fontTitle)
            love.graphics.setColor(THEME.text)
            love.graphics.print(entry.app:upper(), 54, startY + 12)

            -- Time text & Percentage
            local timeText = formatDuration(entry.total)
            local percText = string.format("%5.1f%%", perc * 100)
            love.graphics.setFont(fontBody)
            love.graphics.setColor(THEME.accent)
            love.graphics.print(timeText, cardW - 130, startY + 14)
            love.graphics.setColor(THEME.textDim)
            love.graphics.print(percText, cardW - 40, startY + 14)

            -- Progress Bar
            local barW = cardW - 78
            love.graphics.setColor(THEME.panel)
            love.graphics.rectangle("fill", 54, startY + 42, barW, 8, 3, 3)

            love.graphics.setColor(THEME.accent)
            love.graphics.rectangle("fill", 54, startY + 42, math.max(4, barW * perc), 8, 3, 3)

            -- Expanded Subtitles (Windows / Tabs breakdown)
            if entry.expanded then
                love.graphics.setColor(THEME.border)
                love.graphics.line(40, startY + 62, cardW + 8, startY + 62)

                local subBaseY = startY + 70
                for sIdx, tItem in ipairs(entry.sortedTitles) do
                    local lineY = subBaseY + (sIdx - 1) * 24
                    local subPerc = (entry.total > 0) and (tItem.duration / entry.total) or 0

                    love.graphics.setColor(THEME.textDim)
                    love.graphics.circle("fill", 54, lineY + 9, 2)

                    love.graphics.setFont(fontSmall)
                    love.graphics.setColor(THEME.text)
                    local truncatedTitle = tItem.name
                    if fontSmall:getWidth(truncatedTitle) > (cardW - 250) then
                        truncatedTitle = truncatedTitle:sub(1, 75) .. "..."
                    end
                    love.graphics.print(truncatedTitle, 66, lineY + 3)

                    love.graphics.setColor(THEME.textDim)
                    love.graphics.print(formatDuration(tItem.duration), cardW - 130, lineY + 3)
                    love.graphics.print(string.format("%4.0f%%", subPerc * 100), cardW - 40, lineY + 3)
                end
            end

            startY = startY + cardH + 12
            computedHeight = computedHeight + cardH + 12
        end
    else
        love.graphics.setFont(fontBody)
        love.graphics.setColor(THEME.textDim)
        love.graphics.printf(
            "No telemetry records found for " .. curDate .. ".\n" ..
            "Waiting for background events at: " .. dataDir .. "/activity_" .. curDate .. ".jsonl",
            24, topY + 60, cardW, "center"
        )
    end

    contentHeight = computedHeight
    love.graphics.setScissor()

    -- =====================================================================
    -- 3. SCROLLBAR (TRACK & THUMB)
    -- =====================================================================
    local maxScroll = math.max(0, contentHeight - viewH)
    if maxScroll > 0 then
        local scrollbarX = w - 16
        love.graphics.setColor(THEME.scrollbarBg)
        love.graphics.rectangle("fill", scrollbarX, topY, 8, viewH, 4, 4)

        local thumbH = math.max(36, math.floor(viewH * (viewH / contentHeight)))
        local availableTrack = viewH - thumbH
        local thumbY = topY + ((scrollY / maxScroll) * availableTrack)

        local hoverThumb = isInside(mx, my, scrollbarX - 2, thumbY, 12, thumbH)
        love.graphics.setColor((isDraggingScrollbar or hoverThumb) and THEME.accent or THEME.scrollbarThumb)
        love.graphics.rectangle("fill", scrollbarX, thumbY, 8, thumbH, 4, 4)
    end

    -- =====================================================================
    -- 4. FOOTER STATUS
    -- =====================================================================
    love.graphics.setColor(THEME.panel)
    love.graphics.rectangle("fill", 0, h - 34, w, 34)
    love.graphics.setColor(THEME.border)
    love.graphics.line(0, h - 34, w, h - 34)

    love.graphics.setFont(fontSmall)
    love.graphics.setColor(THEME.textDim)
    love.graphics.print(string.format("File: %s/activity_%s.jsonl", dataDir, curDate), 24, h - 23)
    local hotkeys = "[R] Reload   |   [Space] Pause Sync   |   [Scroll] Navigate"
    love.graphics.print(hotkeys, w - fontSmall:getWidth(hotkeys) - 24, h - 23)
end
