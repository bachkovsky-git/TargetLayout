-- Target Layout: меняет раскладку стандартной рамки цели.
--   * цель цели — справа от рамки цели;
--   * полоска каста цели — сразу под рамкой, без сдвига вниз из-за цели цели.
-- Баффы и дебаффы над рамкой включаются штатно: режим редактирования,
-- рамка цели, «Положительные эффекты сверху». Контейнер аур защищён,
-- аддон его не трогает.
-- Режим настройки: /tlay move — появляются две цветные области, их можно
-- перетащить мышью; повторная команда или правый щелчок закрывает режим.

local PREFIX = "|cff66ccffTarget Layout:|r "

local DEFAULTS = {
    totX = -5, totY = 0,    -- цель цели: LEFT к RIGHT рамки цели
    castX = 43, castY = 5,  -- каст: TOPLEFT к BOTTOMLEFT рамки цели
}

local db
local totPending = false

local function Say(msg)
    print(PREFIX .. msg)
end

local function GetToT()
    return TargetFrameToT or (TargetFrame and TargetFrame.totFrame)
end

local function GetSpellBar()
    return TargetFrameSpellBar or (TargetFrame and TargetFrame.spellbar)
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

-- Цепляет ли игра полоску каста к контейнеру аур (ауры снизу). Число строк
-- аур игра отдаёт аддонам скрытым значением, сравнение с ним из кода аддона
-- даёт ошибку. Поэтому при аурах сверху функцию игры не вызываем вовсе, а
-- иначе вызываем под pcall и любую ошибку считаем ответом «да, цепляет».
local function AnchoredToAuras()
    if TargetFrame.buffsOnTop then return false end
    if type(TargetFrame.ShouldAnchorSpellBarToAuraContainer) ~= "function" then
        return false
    end
    local ok, res = pcall(function()
        return TargetFrame:ShouldAnchorSpellBarToAuraContainer() and true or false
    end)
    return (not ok) or res
end

local function PlaceSpellBar()
    local bar = GetSpellBar()
    if not (db and bar and TargetFrame) then return end
    -- Если ауры снизу, игра цепляет полоску к защищённому контейнеру аур;
    -- в этом случае оставляем её там, где поставила игра.
    if AnchoredToAuras() then return end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", TargetFrame, "BOTTOMLEFT", db.castX, db.castY)
end

-- Режим настройки: две подписанные области поверх интерфейса, которые можно
-- перетащить мышью. Это наши собственные незащищённые рамки, поэтому таскать
-- их можно и в бою; сама цель цели в бою встанет на место после его конца.
local MOVERS = {
    tot  = { label = "Цель цели", w = 120, h = 49, r = 0.2, g = 0.8, b = 0.2,
             point = "LEFT", rel = "RIGHT" },
    cast = { label = "Каст цели", w = 150, h = 10, r = 1.0, g = 0.7, b = 0.0,
             point = "TOPLEFT", rel = "BOTTOMLEFT" },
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
    local x, y
    if key == "tot" then
        x, y = left - tr, (top + bottom) / 2 - (tt + tb) / 2
    else
        x, y = left - tl, top - tb
    end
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
    -- Полоска каста тонкая: расширяем зону захвата мышью.
    if def.h < 20 then m:SetHitRectInsets(-4, -4, -8, -8) end

    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(m)
    bg:SetColorTexture(def.r, def.g, def.b, 0.45)

    local text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if def.h < 20 then
        text:SetPoint("TOP", m, "BOTTOM", 0, -2)
    else
        text:SetPoint("CENTER", m, "CENTER", 0, 0)
    end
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
        Say("режим настройки включён. Перетащите зелёную область (цель цели) и оранжевую (каст цели) левой кнопкой. Закрыть: правый щелчок по области или /tlay move.")
        if not TargetFrame.buffsOnTop then
            print("  Ауры цели сейчас снизу: пока под рамкой есть ауры, игра сама держит полоску каста под ними. Включите «Положительные эффекты сверху» в режиме редактирования.")
        end
    else
        Say("режим настройки выключен, положение сохранено: цель цели " .. db.totX .. " " .. db.totY .. ", каст " .. db.castX .. " " .. db.castY .. ".")
        if totPending then
            Say("цель цели передвинется после боя.")
        end
    end
end

function ApplyAll()
    PlaceToT()
    PlaceSpellBar()
    if unlocked then
        for key in pairs(MOVERS) do AnchorMover(key) end
    end
end

local hooked = false
local function InstallHooks()
    if hooked then return end
    hooked = true
    -- Игра переставляет полоску каста при каждом её показе и обновлении
    -- аур; сразу после этого возвращаем её на наше место.
    local bar = GetSpellBar()
    if bar and type(bar.AdjustPosition) == "function" then
        hooksecurefunc(bar, "AdjustPosition", PlaceSpellBar)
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
        InstallHooks()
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
    Say("цель цели " .. db.totX .. " " .. db.totY .. ", каст " .. db.castX .. " " .. db.castY .. ".")
    print("  /tlay move — режим настройки: перетащить области мышью")
    print("  /tlay tot X Y — сдвиг цели цели (X вправо, Y вверх)")
    print("  /tlay cast X Y — сдвиг полоски каста")
    print("  /tlay reset — значения по умолчанию")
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
    elseif (cmd == "tot" or cmd == "cast") and x and y then
        db[cmd .. "X"], db[cmd .. "Y"] = x, y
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
