-- Target Layout: меняет раскладку стандартной рамки цели.
--   * цель цели — справа от рамки цели;
--   * полоска каста цели — сразу под рамкой, без сдвига вниз из-за цели цели.
-- Баффы и дебаффы над рамкой включаются штатно: режим редактирования,
-- рамка цели, «Положительные эффекты сверху». Контейнер аур защищён,
-- аддон его не трогает.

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

local function ApplyAll()
    PlaceToT()
    PlaceSpellBar()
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
    if cmd == "reset" then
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
