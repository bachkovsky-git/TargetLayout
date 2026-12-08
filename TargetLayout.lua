-- Target Layout: цель цели — справа от рамки цели (или там, куда её
-- перетащили в режиме настройки).
-- Полоской каста цели аддон с версии 1.2.0 не управляет: её ставит Quartz.
-- Режим настройки: /tlay move — появляется зелёная область, её можно
-- перетащить мышью; повторная команда или правый щелчок закрывает режим.

local PREFIX = "|cff66ccffTarget Layout:|r "

local DEFAULTS = {
    totX = -5, totY = 0,    -- цель цели: LEFT к RIGHT рамки цели
}

local db
local totPending = false

local function Say(msg)
    print(PREFIX .. msg)
end

local function GetToT()
    return TargetFrameToT or (TargetFrame and TargetFrame.totFrame)
end

-- Цель цели — защищённая рамка, в бою её двигать нельзя: откладываем.
local function PlaceToT()
    local tot = GetToT()
    if not (db and tot and TargetFrame) then return end
    if InCombatLockdown() then
        totPending = true
        return
    end
    totPending = false
    tot:ClearAllPoints()
    tot:SetPoint("LEFT", TargetFrame, "RIGHT", db.totX, db.totY)
end

-- Режим настройки: подписанная область поверх интерфейса, которую можно
-- перетащить мышью. Это наша собственная незащищённая рамка, поэтому таскать
-- её можно и в бою; сама цель цели в бою встанет на место после его конца.
local MOVERS = {
    tot  = { label = "Цель цели", w = 120, h = 49, r = 0.2, g = 0.8, b = 0.2,
             point = "LEFT", rel = "RIGHT" },
}
local movers = {}
local unlocked = false
local ApplyAll, SetUnlocked

local function AnchorMover(key)
    local m = movers[key]
    if not (m and db and TargetFrame) then return end
    local def = MOVERS[key]
    -- Наши области растут из UIParent, а рамка цели может иметь свой масштаб
    -- (размер в режиме редактирования): выравниваем, чтобы смещения совпали.
    local scale = TargetFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if scale and scale > 0 then m:SetScale(scale) end
    m:ClearAllPoints()
    m:SetPoint(def.point, TargetFrame, def.rel, db[key .. "X"], db[key .. "Y"])
end

-- Смещения области относительно рамки цели в тех же точках привязки, что
-- использует аддон. nil, если у рамки цели сейчас нет положения на экране.
local function MoverOffsets(key, m)
    local left, top, bottom = m:GetLeft(), m:GetTop(), m:GetBottom()
    local tl, tr = TargetFrame:GetLeft(), TargetFrame:GetRight()
    local tt, tb = TargetFrame:GetTop(), TargetFrame:GetBottom()
    if not (left and top and bottom and tl and tr and tt and tb) then return nil end
    local x, y = left - tr, (top + bottom) / 2 - (tt + tb) / 2
    return math.floor(x + 0.5), math.floor(y + 0.5)
end

local function CreateMover(key)
    local def = MOVERS[key]
    local m = CreateFrame("Frame", "TargetLayoutMover_" .. key, UIParent)
    m:SetSize(def.w, def.h)
    m:SetFrameStrata("DIALOG")
    m:SetMovable(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")

    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(m)
    bg:SetColorTexture(def.r, def.g, def.b, 0.45)

    local text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", m, "CENTER", 0, 0)
    text:SetText(def.label)

    m:SetScript("OnDragStart", function(self) self:StartMoving() end)
    m:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- pcall: если игра когда-нибудь отдаст координаты скрытыми значениями,
        -- арифметика с ними даст ошибку; тогда просто оставляем прежнее место.
        local ok, x, y = pcall(MoverOffsets, key, self)
        if ok and x then
            db[key .. "X"], db[key .. "Y"] = x, y
        end
        AnchorMover(key)
        ApplyAll()
        if key == "tot" and totPending then
            Say("цель цели передвинется после боя.")
        end
    end)
    m:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then SetUnlocked(false) end
    end)
    m:Hide()
    return m
end

function SetUnlocked(on)
    unlocked = on and true or false
    for key in pairs(MOVERS) do
        if unlocked then
            movers[key] = movers[key] or CreateMover(key)
            AnchorMover(key)
            movers[key]:Show()
        elseif movers[key] then
            movers[key]:Hide()
        end
    end
    if unlocked then
        Say("режим настройки включён. Перетащите зелёную область (цель цели) левой кнопкой. Закрыть: правый щелчок по области или /tlay move.")
    else
        Say("режим настройки выключен, положение сохранено: цель цели " .. db.totX .. " " .. db.totY .. ".")
        if totPending then
            Say("цель цели передвинется после боя.")
        end
    end
end

function ApplyAll()
    PlaceToT()
    if unlocked then
        for key in pairs(MOVERS) do AnchorMover(key) end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        TargetLayoutDB = TargetLayoutDB or {}
        db = TargetLayoutDB
        for k, v in pairs(DEFAULTS) do
            if type(db[k]) ~= "number" then db[k] = v end
        end
        -- смещения полоски каста от версий до 1.2.0 больше не нужны
        db.castX, db.castY = nil, nil
        ApplyAll()
    elseif not db then
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        if totPending then PlaceToT() end
    else
        ApplyAll()
    end
end)

local function Usage()
    Say("цель цели " .. db.totX .. " " .. db.totY .. ".")
    print("  /tlay move — режим настройки: перетащить цель цели мышью")
    print("  /tlay tot X Y — сдвиг цели цели (X вправо, Y вверх)")
    print("  /tlay reset — значение по умолчанию")
end

SLASH_TARGETLAYOUT1 = "/tlay"
SLASH_TARGETLAYOUT2 = "/targetlayout"
SlashCmdList["TARGETLAYOUT"] = function(msg)
    if not db then return end
    local cmd, a, b = strsplit(" ", strtrim(msg or ""):lower())
    local x, y = tonumber(a), tonumber(b)
    if cmd == "move" or cmd == "config" or cmd == "unlock" or cmd == "lock" then
        SetUnlocked(cmd == "unlock" or (cmd ~= "lock" and not unlocked))
        return
    elseif cmd == "reset" then
        for k, v in pairs(DEFAULTS) do db[k] = v end
    elseif cmd == "tot" and x and y then
        db.totX, db.totY = x, y
    else
        Usage()
        return
    end
    ApplyAll()
    if totPending then
        Say("цель цели передвинется после боя.")
    end
    Usage()
end
