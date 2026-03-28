local addonName = ...
local AceGUI = LibStub("AceGUI-3.0")
---@diagnostic disable: undefined-field

local controller = CreateFrame("Frame", addonName .. "Controller")

local ARENA_UNITS = {
    "arena1",
    "arena2",
    "arena3",
    "arena4",
    "arena5"
}

local OMNIBAR_ANCHORS = {
    "OmniBar1Anchor",
    "OmniBar2Anchor",
    "OmniBar3Anchor",
    "OmniBar4Anchor",
    "OmniBar5Anchor",
}

local ATTACH_PRESETS = {
    down = { anchorPoint = "TOP", platePoint = "BOTTOM", x = 0, y = -4 },
    up = { anchorPoint = "BOTTOM", platePoint = "TOP", x = 0, y = 4 },
    left = { anchorPoint = "RIGHT", platePoint = "LEFT", x = -4, y = 0 },
    right = { anchorPoint = "LEFT", platePoint = "RIGHT", x = 4, y = 0 },
}

local DEFAULTS = {
    attachDirection = "down",
    offsetX = 0,
    offsetY = 0,
}

local originalAnchorState = {}
local guidToArenaIndex = {}
local inArenaInstance = false
local refreshPending = false
local optionsWindow
local PARKED_POINT = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = -10000, y = -10000 }

local function roundToNearestInteger(value)
    if not value then
        return 0
    end

    if value >= 0 then
        return math.floor(value + 0.5)
    end

    return math.ceil(value - 0.5)
end

local function ensureDb()
    if type(OmniBarNameplatesDB) ~= "table" then
        OmniBarNameplatesDB = {}
    end

    for key, value in pairs(DEFAULTS) do
        if OmniBarNameplatesDB[key] == nil then
            OmniBarNameplatesDB[key] = value
        end
    end
end

local function getConfig()
    ensureDb()
    return OmniBarNameplatesDB
end

local function saveOriginalAnchorState(anchorName, anchor)
    if originalAnchorState[anchorName] then
        return
    end

    local point, relativeTo, relativePoint, xOffset, yOffset = anchor:GetPoint(1)
    originalAnchorState[anchorName] = {
        parent = anchor:GetParent(),
        isShown = anchor:IsShown(),
        point = point,
        relativeTo = relativeTo,
        relativePoint = relativePoint,
        xOffset = xOffset,
        yOffset = yOffset,
    }
end

local function getNameplateForArenaUnit(unitToken)
    if not UnitExists(unitToken) then
        return nil
    end

    local plate = C_NamePlate.GetNamePlateForUnit(unitToken, false)
    if plate then
        return plate
    end

    local guid = UnitGUID(unitToken)
    if not guid then
        return nil
    end

    local allPlates = C_NamePlate.GetNamePlates()
    for _, candidate in ipairs(allPlates) do
        local token = candidate.namePlateUnitToken
        if token and UnitGUID(token) == guid then
            return candidate
        end
    end

    return nil
end

local function attachAnchorToNameplate(index, plate)
    local anchorName = OMNIBAR_ANCHORS[index]
    local anchor = _G[anchorName]
    if not anchor or not plate then
        return
    end

    saveOriginalAnchorState(anchorName, anchor)

    local host = plate.UnitFrame or plate
    local config = getConfig()
    local preset = ATTACH_PRESETS[config.attachDirection] or ATTACH_PRESETS.down
    local xOffset = (preset.x or 0) + (config.offsetX or 0)
    local yOffset = (preset.y or 0) + (config.offsetY or 0)

    anchor:ClearAllPoints()
    anchor:SetParent(host)
    anchor:SetPoint(preset.anchorPoint, host, preset.platePoint, xOffset, yOffset)
    anchor:Show()
end

local function restoreAnchorPositions()
    for _, anchorName in ipairs(OMNIBAR_ANCHORS) do
        local anchor = _G[anchorName]
        local state = originalAnchorState[anchorName]

        if anchor and state then
            anchor:ClearAllPoints()
            anchor:SetParent(state.parent or UIParent)

            if state.point and state.relativePoint then
                anchor:SetPoint(
                    state.point,
                    state.relativeTo or UIParent,
                    state.relativePoint,
                    state.xOffset or 0,
                    state.yOffset or 0
                )
            else
                anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            end

            if state.isShown then
                anchor:Show()
            else
                anchor:Hide()
            end
        end
    end
end

local function parkAnchor(index)
    local anchorName = OMNIBAR_ANCHORS[index]
    local anchor = _G[anchorName]
    if not anchor then
        return
    end

    saveOriginalAnchorState(anchorName, anchor)

    anchor:ClearAllPoints()
    anchor:SetParent(UIParent)
    anchor:SetPoint(PARKED_POINT.point, UIParent, PARKED_POINT.relativePoint, PARKED_POINT.x, PARKED_POINT.y)
end

local function rebuildArenaGuidMap()
    wipe(guidToArenaIndex)

    for index, unitToken in ipairs(ARENA_UNITS) do
        if UnitExists(unitToken) then
            local guid = UnitGUID(unitToken)
            if guid then
                guidToArenaIndex[guid] = index
            end
        end
    end
end

local function updateArenaState()
    local _, instanceType = IsInInstance()
    inArenaInstance = instanceType == "arena"

    if not inArenaInstance then
        restoreAnchorPositions()
    end
end

local function updateAnchors()
    if not inArenaInstance then
        return
    end

    rebuildArenaGuidMap()

    for index, unitToken in ipairs(ARENA_UNITS) do
        local plate = getNameplateForArenaUnit(unitToken)
        if plate then
            attachAnchorToNameplate(index, plate)
        else
            parkAnchor(index)
        end
    end
end

local function scheduleRefresh(delay)
    if refreshPending then
        return
    end

    refreshPending = true
    C_Timer.After(delay or 0.05, function()
        refreshPending = false
        updateArenaState()
        updateAnchors()
    end)
end

local function buildOptionsWindow()
    if optionsWindow then
        return optionsWindow
    end

    local frame = AceGUI:Create("Frame")
    frame:SetTitle("OmniBar Nameplates")
    frame:SetLayout("Flow")
    frame:SetWidth(420)
    frame:SetHeight(430)
    frame:EnableResize(false)
    frame:SetCallback("OnClose", function(widget)
        AceGUI:Release(widget)
        optionsWindow = nil
    end)

    local function buildPreviewWidgets(onDrag)
        local previewGroup = AceGUI:Create("InlineGroup")
        previewGroup:SetTitle("Preview (drag the orange bar)")
        previewGroup:SetFullWidth(true)
        previewGroup:SetHeight(160)
        frame:AddChild(previewGroup)

        local previewArea = CreateFrame("Frame", nil, previewGroup.content)
        previewArea:SetAllPoints(previewGroup.content)

        local nameplateMock = CreateFrame("Frame", nil, previewArea, "BackdropTemplate")
        nameplateMock:SetSize(130, 24)
        nameplateMock:SetPoint("CENTER", previewArea, "CENTER", 0, 10)
        nameplateMock:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        nameplateMock:SetBackdropColor(0.08, 0.08, 0.08, 0.9)
        nameplateMock:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)

        local nameplateText = nameplateMock:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameplateText:SetPoint("CENTER", nameplateMock, "CENTER", 0, 0)
        nameplateText:SetText("Enemy Nameplate")

        local anchorMock = CreateFrame("Button", nil, previewArea, "BackdropTemplate")
        anchorMock:SetSize(112, 18)
        anchorMock:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        anchorMock:SetBackdropColor(1, 0.45, 0.05, 0.95)
        anchorMock:SetBackdropBorderColor(0.95, 0.65, 0.2, 1)
        anchorMock:EnableMouse(true)
        anchorMock:RegisterForDrag("LeftButton")

        local anchorText = anchorMock:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        anchorText:SetPoint("CENTER", anchorMock, "CENTER", 0, 0)
        anchorText:SetText("OmniBar Anchor")

        anchorMock:SetScript("OnDragStart", function()
            local scale = UIParent:GetEffectiveScale()
            local cursorX, cursorY = GetCursorPosition()
            onDrag("start", cursorX / scale, cursorY / scale)
        end)

        anchorMock:SetScript("OnDragStop", function()
            onDrag("stop")
        end)

        anchorMock:SetScript("OnUpdate", function()
            onDrag("update")
        end)

        return {
            nameplateMock = nameplateMock,
            anchorMock = anchorMock,
        }
    end

    local directionLabel = AceGUI:Create("Label")
    directionLabel:SetText("Attach position")
    directionLabel:SetFullWidth(true)
    frame:AddChild(directionLabel)

    local direction = AceGUI:Create("Dropdown")
    direction:SetLabel("Direction")
    direction:SetList({
        up = "Up",
        down = "Down",
        left = "Left",
        right = "Right",
    })
    direction:SetValue(getConfig().attachDirection)
    direction:SetWidth(180)
    frame:AddChild(direction)

    local spacer = AceGUI:Create("Label")
    spacer:SetText(" ")
    spacer:SetFullWidth(true)
    frame:AddChild(spacer)

    local previewState = {
        dragging = false,
        dragStartX = 0,
        dragStartY = 0,
        startOffsetX = 0,
        startOffsetY = 0,
        suppressSliderCallbacks = false,
    }

    local offsetX = AceGUI:Create("Slider")
    offsetX:SetLabel("Offset X")
    offsetX:SetSliderValues(-100, 100, 1)
    offsetX:SetValue(getConfig().offsetX)
    offsetX:SetWidth(380)

    local offsetY = AceGUI:Create("Slider")
    offsetY:SetLabel("Offset Y")
    offsetY:SetSliderValues(-100, 100, 1)
    offsetY:SetValue(getConfig().offsetY)
    offsetY:SetWidth(380)

    local function updateSlidersFromConfig(config)
        previewState.suppressSliderCallbacks = true
        offsetX:SetValue(config.offsetX)
        offsetY:SetValue(config.offsetY)
        previewState.suppressSliderCallbacks = false
    end

    local previewWidgets
    local function updatePreviewPosition()
        if not previewWidgets then
            return
        end

        local config = getConfig()
        local preset = ATTACH_PRESETS[config.attachDirection] or ATTACH_PRESETS.down
        local xOffset = (preset.x or 0) + (config.offsetX or 0)
        local yOffset = (preset.y or 0) + (config.offsetY or 0)

        previewWidgets.anchorMock:ClearAllPoints()
        previewWidgets.anchorMock:SetPoint(preset.anchorPoint, previewWidgets.nameplateMock, preset.platePoint, xOffset,
            yOffset)
    end

    previewWidgets = buildPreviewWidgets(function(action, cursorX, cursorY)
        local config = getConfig()

        if action == "start" then
            previewState.dragging = true
            previewState.dragStartX = cursorX or 0
            previewState.dragStartY = cursorY or 0
            previewState.startOffsetX = config.offsetX or 0
            previewState.startOffsetY = config.offsetY or 0
            return
        end

        if action == "stop" then
            previewState.dragging = false
            return
        end

        if not previewState.dragging then
            return
        end

        local scale = UIParent:GetEffectiveScale()
        local currentCursorX, currentCursorY = GetCursorPosition()
        local deltaX = (currentCursorX / scale) - previewState.dragStartX
        local deltaY = (currentCursorY / scale) - previewState.dragStartY

        config.offsetX = roundToNearestInteger(previewState.startOffsetX + deltaX)
        config.offsetY = roundToNearestInteger(previewState.startOffsetY + deltaY)

        updateSlidersFromConfig(config)
        updatePreviewPosition()
        scheduleRefresh(0)
    end)

    offsetX:SetCallback("OnValueChanged", function(_, _, value)
        if previewState.suppressSliderCallbacks then
            return
        end

        getConfig().offsetX = roundToNearestInteger(value)
        updatePreviewPosition()
        scheduleRefresh(0)
    end)
    frame:AddChild(offsetX)

    offsetY:SetCallback("OnValueChanged", function(_, _, value)
        if previewState.suppressSliderCallbacks then
            return
        end

        getConfig().offsetY = roundToNearestInteger(value)
        updatePreviewPosition()
        scheduleRefresh(0)
    end)
    frame:AddChild(offsetY)

    direction:SetCallback("OnValueChanged", function(_, _, value)
        getConfig().attachDirection = value
        updatePreviewPosition()
        scheduleRefresh(0)
    end)

    local reset = AceGUI:Create("Button")
    reset:SetText("Reset Defaults")
    reset:SetWidth(140)
    reset:SetCallback("OnClick", function()
        local config = getConfig()
        config.attachDirection = DEFAULTS.attachDirection
        config.offsetX = DEFAULTS.offsetX
        config.offsetY = DEFAULTS.offsetY

        direction:SetValue(config.attachDirection)
        updateSlidersFromConfig(config)
        updatePreviewPosition()
        scheduleRefresh(0)
    end)
    frame:AddChild(reset)

    updatePreviewPosition()

    optionsWindow = frame
    return frame
end

local function openOptionsWindow()
    local frame = buildOptionsWindow()
    frame:Show()
end

SLASH_OMNIBARNAMEPLATES1 = "/obnp"
SLASH_OMNIBARNAMEPLATES2 = "/omnibarnp"
SlashCmdList.OMNIBARNAMEPLATES = function()
    openOptionsWindow()
end

controller:SetScript("OnEvent", function(_, event, unitToken)
    if event == "PLAYER_LOGIN" then
        ensureDb()
        return
    end

    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        scheduleRefresh(0.1)
        return
    end

    if event == "NAME_PLATE_UNIT_ADDED" and inArenaInstance then
        local guid = unitToken and UnitGUID(unitToken)
        local index = guid and guidToArenaIndex[guid]
        if index then
            local plate = C_NamePlate.GetNamePlateForUnit(unitToken, false)
            if plate then
                attachAnchorToNameplate(index, plate)
                return
            end
        end
    end

    if event == "NAME_PLATE_UNIT_REMOVED" and inArenaInstance then
        local guid = unitToken and UnitGUID(unitToken)
        local index = guid and guidToArenaIndex[guid]
        if index then
            parkAnchor(index)
        end
        scheduleRefresh(0.05)
        return
    end

    if event == "NAME_PLATE_UNIT_REMOVED"
        or event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS"
        or event == "ARENA_OPPONENT_UPDATE"
        or event == "PLAYER_TARGET_CHANGED"
        or event == "UNIT_NAME_UPDATE"
        or event == "UNIT_FACTION"
    then
        scheduleRefresh(0.05)
    end
end)

controller:RegisterEvent("PLAYER_LOGIN")
controller:RegisterEvent("PLAYER_ENTERING_WORLD")
controller:RegisterEvent("ZONE_CHANGED_NEW_AREA")
controller:RegisterEvent("NAME_PLATE_UNIT_ADDED")
controller:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
controller:RegisterEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
controller:RegisterEvent("ARENA_OPPONENT_UPDATE")
controller:RegisterEvent("PLAYER_TARGET_CHANGED")
controller:RegisterEvent("UNIT_NAME_UPDATE")
controller:RegisterEvent("UNIT_FACTION")

scheduleRefresh(0)
