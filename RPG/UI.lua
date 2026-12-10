local _, RPG = ...
local window

local function label(parent, text, x, y, width, height, font)
    local control = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    control:SetPoint("TOPLEFT", x, y)
    control:SetText(text)
    control:SetJustifyH("LEFT")
    if width then control:SetWidth(width) end
    if height then control:SetHeight(height) end
    return control
end

local function button(parent, text, x, y, width, callback)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(width, 24)
    control:SetPoint("TOPLEFT", x, y)
    control:SetText(text)
    control:SetScript("OnClick", callback)
    return control
end

local function input(parent, x, y, width)
    local control = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    control:SetSize(width, 26)
    control:SetPoint("TOPLEFT", x, y)
    control:SetAutoFocus(false)
    control:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    control:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return control
end

local function check(parent, text, x, y, callback)
    local control = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    control:SetSize(26, 26)
    control:SetPoint("TOPLEFT", x, y)
    control.Text:SetText(text)
    control:SetScript("OnClick", callback)
    return control
end

local function scrollPanel(parent, x, y, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width - 24, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width - 24, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

local function textArea(parent, x, y, width, height)
    local border = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    border:SetPoint("TOPLEFT", x, y)
    border:SetSize(width, height)
    border:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    border:SetBackdropColor(0, 0, 0, 0.6)
    local scroll = CreateFrame("ScrollFrame", nil, border, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -10)
    scroll:SetSize(width - 40, height - 20)
    local editor = CreateFrame("EditBox", nil, scroll)
    editor:SetMultiLine(true)
    editor:SetMaxLetters(0)
    editor:SetAutoFocus(false)
    editor:SetFontObject("ChatFontNormal")
    editor:SetWidth(width - 40)
    editor:SetHeight(height - 20)
    editor:SetTextInsets(4, 4, 4, 4)
    editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(editor)
    editor:SetScript("OnCursorChanged", function(_, _, y, _, cursorHeight)
        local top, offset = -y, scroll:GetVerticalScroll()
        if top < offset then scroll:SetVerticalScroll(math.max(0, top))
        elseif top + cursorHeight > offset + scroll:GetHeight() then
            scroll:SetVerticalScroll(top + cursorHeight - scroll:GetHeight())
        end
    end)
    return editor, scroll
end

local function confirm(text, callback)
    StaticPopupDialogs.RPG_PHRASEBOOK_CONFIRM = {
        text = "%s", button1 = YES, button2 = CANCEL,
        OnAccept = function(_, action) action() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("RPG_PHRASEBOOK_CONFIRM", text, nil, callback)
end

local function displayText(text)
    return (text:gsub("|", "||"):gsub("%c", " "))
end

local function createUI()
    local frame = CreateFrame("Frame", "RPGPhrasebooksFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(900, 650)
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 32) / 900, (UIParent:GetHeight() - 32) / 650))
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.TitleText:SetText("RPG Phrasebooks")
    frame.scope, frame.phrases, frame.dialogs = "global", {}, {}
    frame.delivery = "say"
    table.insert(UISpecialFrames, "RPGPhrasebooksFrame")
    label(frame, "Choose a phrasebook, then click a phrase to edit it.", 20, -42, nil, nil, "GameFontHighlightSmall")
    local heading = label(frame, "", 248, -70, 440, 20, "GameFontHighlightLarge")
    local settingsSummary = label(frame, "", 248, -98, 620, 18, "GameFontHighlightSmall")
    local status = label(frame, "", 248, -614, 625, 26, "GameFontHighlightSmall")
    frame.status = status
    local function refreshHeading()
        local settings = frame.settings
        heading:SetText(displayText(settings.name ~= "" and settings.name or "New phrasebook"))
        settingsSummary:SetText(settings.alwaysActive and "Always active - chance and cooldowns bypassed"
            or ("Chance " .. settings.chance .. "%   |   Book cooldown " .. settings.cooldownSeconds .. " sec"))
    end
    local function dirty()
        frame.dirty = true
        status:SetText("Unsaved book changes. Click Save to use them in macros.")
        refreshHeading()
    end
    local function closeDialogs(except)
        for _, dialog in ipairs(frame.dialogs) do if dialog ~= except then dialog:Hide() end end
    end
    local function showDialog(dialog)
        closeDialogs(dialog)
        dialog:Show()
    end
    local function dialog(title, width, height)
        local shade = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        shade:SetAllPoints(frame)
        shade:SetFrameLevel(frame:GetFrameLevel() + 20)
        shade:EnableMouse(true)
        shade:EnableKeyboard(true)
        shade:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground" })
        shade:SetBackdropColor(0, 0, 0, 0.7)
        local panel = CreateFrame("Frame", nil, shade, "BackdropTemplate")
        panel:SetSize(width, height)
        panel:SetPoint("CENTER")
        panel:EnableMouse(true)
        panel:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 8, right = 8, top = 8, bottom = 8 } })
        shade.panel, shade.title = panel, label(panel, title, 24, -20, width - 48)
        -- Follow Auctionator's dialog handling: Escape closes the editor, not the book window.
        shade:SetScript("OnKeyDown", function(self, key) self:SetPropagateKeyboardInput(key ~= "ESCAPE") end)
        shade:SetScript("OnKeyUp", function(self, key)
            if key == "ESCAPE" then
                if self.flyout and self.flyout:IsShown() then self.flyout:Hide() else self:Hide() end
            end
        end)
        shade:Hide()
        frame.dialogs[#frame.dialogs + 1] = shade
        return shade
    end

    local bookScroll, bookList = scrollPanel(frame, 20, -106, 210, 350)
    local bookRows, scopeTabs = {}, {}
    local phraseCount = label(frame, "Phrases", 248, -128)
    label(frame, "Phrase", 256, -156, 380, nil, "GameFontHighlightSmall")
    label(frame, "Conditions", 660, -156, 190, nil, "GameFontHighlightSmall")
    local phraseScroll, phraseList = scrollPanel(frame, 248, -176, 630, 330)
    local phraseRows, rowHeight = {}, 52
    local empty = label(phraseList, "No phrases yet. Add a phrase or import a list.", 12, -18, 570, 40, "GameFontHighlight")
    frame.phraseRows, frame.phraseScroll = phraseRows, phraseScroll
    frame.phraseRowHeight = rowHeight
    local refreshPhraseRows, selectPhrase, openPhrase
    refreshPhraseRows = function()
        phraseCount:SetText("Phrases (" .. #frame.phrases .. ")")
        empty:SetShown(#frame.phrases == 0)
        phraseList:SetHeight(math.max(1, #frame.phrases * rowHeight))
        local first = math.floor(phraseScroll:GetVerticalScroll() / rowHeight) + 1
        for slot = 1, 8 do
            local index, row = first + slot - 1, phraseRows[slot]
            local phrase = frame.phrases[index]
            if phrase then
                if not row then
                    row = CreateFrame("Button", nil, phraseList)
                    row:SetSize(600, rowHeight - 3)
                    row:SetScript("OnClick", function(self) openPhrase(self.phraseIndex) end)
                    row.background = row:CreateTexture(nil, "BACKGROUND")
                    row.background:SetAllPoints(row)
                    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                    row:GetHighlightTexture():SetAlpha(0.25)
                    row.textLabel = label(row, "", 8, -8, 385, 32, "GameFontHighlight")
                    row.summaryLabel = label(row, "", 412, -8, 178, 32, "GameFontNormalSmall")
                    row:SetScript("OnEnter", function(self)
                        local item = frame.phrases[self.phraseIndex]
                        if not item then return end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(displayText(item.text), 1, 1, 1, 1, true)
                        GameTooltip:AddLine(RPG.PhraseSummary(item), 1, 0.82, 0, true)
                        GameTooltip:AddLine("Click to edit this phrase.", 0.8, 0.8, 0.8)
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    phraseRows[slot] = row
                end
                row.phraseIndex = index
                local shade = index % 2 == 0 and 0.12 or 0.08
                row.background:SetColorTexture(shade, shade, shade, 0.9)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
                row.textLabel:SetText(displayText(phrase.text))
                row.summaryLabel:SetText(RPG.PhraseSummary(phrase))
                if index == frame.phraseIndex then row:LockHighlight() else row:UnlockHighlight() end
                row:Show()
            elseif row then row:Hide() end
        end
        phraseScroll:UpdateScrollChildRect()
    end
    phraseScroll:HookScript("OnVerticalScroll", function() refreshPhraseRows() end)
    selectPhrase = function(index)
        frame.phraseIndex = index and frame.phrases[index] and index or nil
        if frame.phraseIndex then
            local top, offset = (index - 1) * rowHeight, phraseScroll:GetVerticalScroll()
            if top < offset then phraseScroll:SetVerticalScroll(top)
            elseif top + rowHeight > offset + phraseScroll:GetHeight() then
                phraseScroll:SetVerticalScroll(top + rowHeight - phraseScroll:GetHeight())
            end
        else phraseScroll:SetVerticalScroll(0) end
        refreshPhraseRows()
    end

    local phraseDialog = dialog("Edit phrase", 600, 440)
    frame.phraseDialog = phraseDialog
    local phrasePanel = phraseDialog.panel
    label(phrasePanel, "Spoken text", 24, -56)
    local phraseInput, textScroll = textArea(phrasePanel, 20, -78, 560, 82)
    local byteCount = label(phrasePanel, "", 220, -180, 340, nil, "GameFontHighlightSmall")
    local phraseStatus = label(phrasePanel, "", 24, -374, 550, 22, "GameFontHighlightSmall")
    phraseDialog.textInput, phraseDialog.status, phraseDialog.selectors = phraseInput, phraseStatus, {}
    button(phrasePanel, "Insert target name", 24, -170, 165, function() phraseInput:SetFocus(); phraseInput:Insert("{target}") end)
    local menu = CreateFrame("Frame", nil, phraseDialog, "BackdropTemplate")
    menu:SetSize(360, 100)
    menu:SetFrameLevel(phrasePanel:GetFrameLevel() + 20)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    label(menu, "Choose any that may match", 12, -10, 330, nil, "GameFontHighlightSmall")
    menu.controls = {}
    phraseDialog.flyout = menu
    local function conditionText(group)
        local values, names = phraseDialog.working[group.field], {}
        for _, value in ipairs(values or {}) do
            for _, option in ipairs(group.options) do if value == option.value then names[#names + 1] = option.label end end
        end
        return #names > 0 and table.concat(names, " or ") or "Any"
    end
    local function refreshSelectors()
        for _, group in ipairs(RPG.ConditionGroups) do phraseDialog.selectors[group.key]:SetText(conditionText(group)) end
    end
    local menuAny = button(menu, "Any", 12, -60, 90, function()
        phraseDialog.working[menu.group.field] = nil
        for _, control in ipairs(menu.controls) do control:SetChecked(false) end
        refreshSelectors()
    end)
    local menuDone = button(menu, "Done", 246, -60, 100, function() menu:Hide() end)
    for index, definition in ipairs(RPG.ConditionGroups) do
        local group = definition
        local y = -236 - (index - 1) * 42
        label(phrasePanel, group.label, 24, y - 7, 150)
        local selector
        selector = button(phrasePanel, "Any", 180, y, 396, function()
            if menu:IsShown() and menu.group == group then menu:Hide(); return end
            menu.group = group
            menu:ClearAllPoints()
            menu:SetPoint("TOPLEFT", selector, "BOTTOMLEFT", 0, -2)
            menu:SetHeight(62 + #group.options * 24)
            for slot, option in ipairs(group.options) do
                local control = menu.controls[slot]
                if not control then
                    control = check(menu, "", 10, -28 - (slot - 1) * 24, function(self)
                        local selected = {}
                        for i, candidate in ipairs(menu.group.options) do
                            if menu.controls[i]:GetChecked() then selected[#selected + 1] = candidate.value end
                        end
                        phraseDialog.working[menu.group.field] = #selected > 0 and selected or nil
                        refreshSelectors()
                    end)
                    menu.controls[slot] = control
                end
                control.Text:SetText(option.label)
                control.optionValue = option.value
                local checked = false
                for _, value in ipairs(phraseDialog.working[group.field] or {}) do if value == option.value then checked = true end end
                control:SetChecked(checked)
                control:Show()
            end
            for slot = #group.options + 1, #menu.controls do menu.controls[slot]:Hide() end
            menuAny:ClearAllPoints(); menuAny:SetPoint("TOPLEFT", 12, -30 - #group.options * 24)
            menuDone:ClearAllPoints(); menuDone:SetPoint("TOPLEFT", 246, -30 - #group.options * 24)
            menu:Show()
        end)
        local caption = selector:GetFontString()
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", selector, "LEFT", 12, 0)
        caption:SetWidth(350)
        caption:SetJustifyH("LEFT")
        caption:SetWordWrap(false)
        local arrow = selector:CreateTexture(nil, "ARTWORK")
        arrow:SetSize(16, 16)
        arrow:SetPoint("RIGHT", selector, "RIGHT", -8, 0)
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        selector:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(group.label)
            GameTooltip:AddLine(conditionText(group), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        selector:SetScript("OnLeave", function() GameTooltip:Hide() end)
        phraseDialog.selectors[group.key] = selector
    end
    label(phrasePanel, "Any choice within a group may match. All restricted groups must match.", 24, -354, 550, nil, "GameFontHighlightSmall")
    phraseInput:SetScript("OnTextChanged", function(self)
        textScroll:UpdateScrollChildRect()
        byteCount:SetText(#self:GetText() .. " / 255 UTF-8 bytes")
    end)
    local deletePhrase = button(phrasePanel, "Delete phrase", 24, -406, 120, function()
        if not phraseDialog.index then return end
        local index = phraseDialog.index
        table.remove(frame.phrases, index)
        phraseDialog:Hide()
        selectPhrase(math.min(index, #frame.phrases))
        dirty()
    end)
    button(phrasePanel, "Apply", 346, -406, 110, function()
        local candidate = RPG.CopyPhrases({ phraseDialog.working })[1]
        candidate.text = phraseInput:GetText()
        local text, err = RPG.EditorPhraseText({ candidate })
        if not text then phraseStatus:SetText(err); return end
        candidate = RPG.ParsePhrases(text)[1]
        local index = phraseDialog.index or (#frame.phrases + 1)
        frame.phrases[index] = candidate
        phraseDialog:Hide()
        selectPhrase(index)
        dirty()
    end)
    button(phrasePanel, "Cancel", 466, -406, 110, function() phraseDialog:Hide() end)
    phraseDialog:SetScript("OnHide", function() menu:Hide(); phraseInput:ClearFocus(); phraseDialog.working = nil end)
    menu:Hide()
    openPhrase = function(index)
        if index and not frame.phrases[index] then return end
        if index then selectPhrase(index) end
        phraseDialog.index = index
        phraseDialog.working = index and RPG.CopyPhrases({ frame.phrases[index] })[1] or { text = "" }
        phraseDialog.title:SetText(index and ("Edit phrase " .. index) or "Add phrase")
        phraseInput:SetText(phraseDialog.working.text)
        phraseStatus:SetText("Apply updates this book's draft. Save the book to keep it.")
        textScroll:SetVerticalScroll(0)
        deletePhrase:SetShown(index ~= nil)
        refreshSelectors()
        GameTooltip:Hide()
        showDialog(phraseDialog)
        phraseInput:SetFocus()
    end
    button(frame, "Add phrase", 760, -124, 120, function() openPhrase(nil) end)

    local deleteButton, deleteBookButton, moveButton, loadBook, refreshBooks
    local bookDialog = dialog("Book settings", 480, 470)
    frame.bookDialog = bookDialog
    local bookPanel = bookDialog.panel
    label(bookPanel, "Name", 24, -58)
    local nameInput = input(bookPanel, 24, -80, 426)
    local chanceLabel = label(bookPanel, "Chance (%)", 24, -158)
    local cooldownLabel = label(bookPanel, "Cooldown (seconds; 0 off)", 220, -158)
    local chanceInput, cooldownInput = input(bookPanel, 24, -180, 110), input(bookPanel, 220, -180, 110)
    local alwaysActive
    local function refreshChanceFields()
        local enabled = not alwaysActive:GetChecked()
        for _, editor in ipairs({ chanceInput, cooldownInput }) do
            editor:SetEnabled(enabled)
            local shade = enabled and 1 or 0.5
            editor:SetTextColor(shade, shade, shade)
            if not enabled then editor:ClearFocus() end
        end
        for _, caption in ipairs({ chanceLabel, cooldownLabel }) do
            if enabled then caption:SetTextColor(1, 0.82, 0) else caption:SetTextColor(0.5, 0.5, 0.5) end
        end
    end
    alwaysActive = check(bookPanel, "Always active (bypass chance and cooldowns)", 18, -116, refreshChanceFields)
    local bookStatus = label(bookPanel, "", 24, -356, 430, 62, "GameFontHighlightSmall")
    frame.fields = { name = nameInput, chance = chanceInput, cooldown = cooldownInput, alwaysActive = alwaysActive }
    local selectors = {}
    local function bookChoice(key, caption, choices, y)
        label(bookPanel, caption, 24, y - 7, 140)
        local selector, flyout
        selector = button(bookPanel, "", 172, y, 278, function()
            if flyout:IsShown() then flyout:Hide(); return end
            if bookDialog.flyout then bookDialog.flyout:Hide() end
            bookDialog.flyout = flyout
            flyout:Show()
        end)
        flyout = CreateFrame("Frame", nil, bookDialog, "BackdropTemplate")
        flyout:SetSize(278, #choices * 28 + 12)
        flyout:SetPoint("TOPLEFT", selector, "BOTTOMLEFT", 0, -2)
        flyout:SetFrameLevel(bookPanel:GetFrameLevel() + 20)
        flyout:EnableMouse(true)
        flyout:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 32, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        function selector:SetValue(value)
            self.value = value
            for _, option in ipairs(choices) do if option.value == value then self:SetText(option.label); return end end
        end
        function selector:GetValue() return self.value end
        for index, option in ipairs(choices) do
            local value = option.value
            button(flyout, option.label, 6, -6 - (index - 1) * 28, 266, function()
                selector:SetValue(value); flyout:Hide()
            end)
        end
        flyout:Hide()
        selectors[#selectors + 1] = flyout
        frame.fields[key] = selector
        return selector
    end
    local category = bookChoice("category", "Category", RPG.Categories, -224)
    local respondsTo = bookChoice("respondsTo", "Responds to", RPG.Categories, -266)
    local replyMode = bookChoice("replyMode", "Reply mode", RPG.ReplyModes, -308)
    bookDialog.status = bookStatus
    local function openBookSettings(creating)
        bookDialog.creating = creating
        local settings = creating and { name = "", chance = 5, cooldownSeconds = 0, alwaysActive = false } or frame.settings
        nameInput:SetText(settings.name)
        chanceInput:SetText(tostring(settings.chance))
        cooldownInput:SetText(tostring(settings.cooldownSeconds))
        alwaysActive:SetChecked(settings.alwaysActive)
        category:SetValue(settings.category or "none")
        respondsTo:SetValue(settings.respondsTo or "none")
        replyMode:SetValue(settings.replyMode or "ignore")
        refreshChanceFields()
        bookDialog.title:SetText(creating and "New phrasebook" or "Book settings")
        deleteButton:SetShown(not creating and frame.selected ~= nil)
        bookStatus:SetText("Category notifies your selected player. Responds to matches incoming categories. Auto picks a reply; Prompt lets you choose; Ignore does nothing.")
        showDialog(bookDialog)
        nameInput:SetFocus()
    end
    button(bookPanel, "Apply", 236, -430, 100, function()
        local interaction = { category = category:GetValue(), respondsTo = respondsTo:GetValue(), replyMode = replyMode:GetValue() }
        local valid, err, name = RPG.BuildBook(nameInput:GetText(), chanceInput:GetText(), "Settings validation", cooldownInput:GetText(), alwaysActive:GetChecked() and true or false, interaction)
        if not valid then bookStatus:SetText(err); return end
        local existing = RPG.FindBook(name, frame.scope)
        if existing and (bookDialog.creating or existing ~= frame.selected) then bookStatus:SetText("A phrasebook with that name already exists."); return end
        if bookDialog.creating then loadBook(nil) end
        frame.settings = { name = name, chance = valid.chance, cooldownSeconds = valid.cooldownSeconds, alwaysActive = valid.alwaysActive,
            category = valid.category, respondsTo = valid.respondsTo, replyMode = valid.replyMode }
        bookDialog:Hide()
        dirty()
    end)
    button(bookPanel, "Cancel", 346, -430, 110, function() bookDialog:Hide() end)
    bookDialog:SetScript("OnHide", function()
        nameInput:ClearFocus(); chanceInput:ClearFocus(); cooldownInput:ClearFocus()
        for _, flyout in ipairs(selectors) do flyout:Hide() end
    end)
    button(frame, "Book settings", 700, -68, 180, function() openBookSettings(false) end)
    local macroInput = input(frame, 248, -542, 610)
    frame.fields.macro = macroInput
    label(frame, "Macro command - click and press Ctrl+C to copy", 248, -520, 420, nil, "GameFontHighlightSmall")
    local sayDelivery, whisperDelivery
    local function refreshMacro()
        macroInput:SetText(frame.selected and ('/rpg ' .. frame.delivery .. ' ' .. frame.scope .. ' "' .. frame.selected .. '"') or "")
        if frame.delivery == "whisper" then whisperDelivery:LockHighlight(); sayDelivery:UnlockHighlight()
        else sayDelivery:LockHighlight(); whisperDelivery:UnlockHighlight() end
    end
    sayDelivery = button(frame, "Say", 700, -514, 80, function() frame.delivery = "say"; refreshMacro() end)
    whisperDelivery = button(frame, "Whisper", 790, -514, 90, function() frame.delivery = "whisper"; refreshMacro() end)
    macroInput:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    macroInput:SetScript("OnTextChanged", function(self, user)
        if user then refreshMacro(); self:HighlightText() end
    end)
    loadBook = function(name)
        closeDialogs()
        frame.selected = name
        local book = name and RPG.Books(frame.scope)[name]
        local valid, err
        if book then valid, err = RPG.FormatPhrases(book.phrases) end
        frame.phrases = book and valid and RPG.CopyPhrases(book.phrases) or {}
        frame.settings = { name = name or "", chance = book and book.chance or 5, cooldownSeconds = book and book.cooldownSeconds or 0, alwaysActive = book and book.alwaysActive == true or false,
            category = book and book.category or "none", respondsTo = book and book.respondsTo or "none", replyMode = book and book.replyMode or "ignore" }
        refreshMacro()
        moveButton:SetEnabled(name ~= nil)
        deleteBookButton:SetEnabled(name ~= nil)
        moveButton:SetText(frame.scope == "global" and "Move to Character" or "Move to Global")
        phraseScroll:SetVerticalScroll(0)
        selectPhrase(#frame.phrases > 0 and 1 or nil)
        frame.dirty = false
        refreshHeading()
        status:SetText(err or (name and "Click a phrase to edit it." or "Add a phrase or import a list to begin."))
        for _, row in ipairs(bookRows) do if row.bookName == name then row:LockHighlight() else row:UnlockHighlight() end end
    end
    local function discardThen(action)
        if frame.dirty then confirm("Discard unsaved phrasebook changes?", action) else action() end
    end
    refreshBooks = function()
        local names = RPG.BookNames(frame.scope)
        for scope, tab in pairs(scopeTabs) do if scope == frame.scope then tab:LockHighlight() else tab:UnlockHighlight() end end
        bookScroll:SetVerticalScroll(0)
        for _, row in ipairs(bookRows) do row:Hide() end
        for index, name in ipairs(names) do
            local row = bookRows[index]
            if not row then
                row = button(bookList, "", 0, -(index - 1) * 28, 185, function(self)
                    local nextName = self.bookName
                    if nextName ~= frame.selected then discardThen(function() loadBook(nextName) end) end
                end)
                row:GetFontString():SetWidth(170); row:GetFontString():SetWordWrap(false)
                bookRows[index] = row
            end
            row.bookName = name; row:SetText(displayText(name)); row:Show()
            if name == frame.selected then row:LockHighlight() else row:UnlockHighlight() end
        end
        bookList:SetHeight(math.max(1, #names * 28)); bookScroll:UpdateScrollChildRect()
    end
    for index, scope in ipairs({ "global", "character" }) do
        local tabScope = scope
        scopeTabs[scope] = button(frame, RPG.ScopeLabel(scope), 20 + (index - 1) * 98, -70, 92, function()
            if frame.scope ~= tabScope then discardThen(function() frame.scope = tabScope; refreshBooks(); loadBook(RPG.BookNames(frame.scope)[1]) end) end
        end)
    end
    button(frame, "New phrasebook", 20, -470, 190, function() discardThen(function() openBookSettings(true) end) end)
    button(frame, "Save", 248, -578, 110, function()
        local text, err = RPG.EditorPhraseText(frame.phrases)
        if not text then status:SetText(err); return end
        local settings, oldName, index = frame.settings, frame.selected, frame.phraseIndex
        local name, saveError = RPG.SaveBook(oldName, settings.name, settings.chance, text, settings.cooldownSeconds, frame.scope, settings.alwaysActive, settings)
        if not name then status:SetText(saveError); return end
        refreshBooks(); loadBook(name); selectPhrase(index)
        status:SetText(oldName and oldName ~= name and "Saved. Update macros that used the previous name." or "Saved.")
    end)
    button(frame, "Preview", 368, -578, 110, function()
        local text, err = RPG.EditorPhraseText(frame.phrases)
        if not text then status:SetText(err); return end
        local settings = frame.settings
        local book, bookError = RPG.BuildBook(settings.name, settings.chance, text, settings.cooldownSeconds, settings.alwaysActive, settings)
        if not book then status:SetText(bookError); return end
        status:SetText(RPG.PreviewBook(book) and "Preview printed privately in chat." or "No preview available; check your target and private chat.")
    end)
    local function deleteSelectedBook()
        local name, scope = frame.selected, frame.scope
        if not name then return end
        bookDialog:Hide()
        confirm('Delete ' .. RPG.ScopeLabel(scope) .. ' phrasebook "' .. name .. '" and its phrases?', function()
            RPG.DeleteBook(name, scope); refreshBooks(); loadBook(RPG.BookNames(frame.scope)[1])
        end)
    end
    deleteButton = button(bookPanel, "Delete book", 24, -430, 120, deleteSelectedBook)
    deleteBookButton = button(frame, "Delete phrasebook", 20, -614, 190, deleteSelectedBook)
    moveButton = button(frame, "Move to Character", 20, -578, 190, function()
        local name, scope = frame.selected, frame.scope
        if not name then return end
        discardThen(function()
            local destination = scope == "global" and "character" or "global"
            local moved, err = RPG.MoveBook(name, scope, destination)
            if not moved then status:SetText(err); return end
            frame.scope = destination; refreshBooks(); loadBook(moved)
            status:SetText("Moved to " .. RPG.ScopeLabel(destination) .. ". Copy the updated macro command.")
        end)
    end)

    local transfer = dialog("Import phrasebook", 760, 560)
    local panel, transferTitle = transfer.panel, transfer.title

    local transferHelp = label(panel, "", 24, -48, 710, 40, "GameFontHighlight")
    local transferInput, transferScroll = textArea(panel, 24, -132, 710, 270)
    local transferStatus = label(panel, "", 24, -418, 710, 86, "GameFontHighlight")
    local exportText
    local importButton, wholeButton, phrasesButton, selectButton
    importButton = button(panel, "Import", 24, -520, 140, function()
        local imported, err = RPG.ImportPhrasebook(transferInput:GetText())
        if imported and not imported.name then
            imported, err = nil, "Import requires a whole book with a name. Use a Whole book export, including its header and settings."
        end
        if not imported then transferStatus:SetText("Import failed: " .. err); return end
        local text, phraseError = RPG.FormatPhrases(imported.phrases)
        if not text then transferStatus:SetText("Import failed: " .. phraseError); return end
        discardThen(function()
            local name = RPG.UniquePhrasebookName(imported.name, frame.scope)
            local saved, saveError = RPG.SaveBook(nil, name, imported.chance, text,
                imported.cooldownSeconds, frame.scope, imported.alwaysActive, imported)
            if not saved then transferStatus:SetText("Import failed: " .. saveError); return end
            refreshBooks(); loadBook(saved)
            status:SetText('Imported and saved "' .. displayText(saved) .. '".')
        end)
    end)
    local function showExport(include)
        local book = { phrases = frame.phrases, chance = frame.settings.chance, cooldownSeconds = frame.settings.cooldownSeconds, alwaysActive = frame.settings.alwaysActive,
            category = frame.settings.category, respondsTo = frame.settings.respondsTo, replyMode = frame.settings.replyMode }
        local text, err = RPG.ExportPhrasebook(frame.settings.name, book, include)
        exportText = text or ""
        transferInput:SetText(exportText)
        transferScroll:SetVerticalScroll(0)
        transferStatus:SetText(err or ((include and "Whole book includes name, chance, cooldown and Always active." or "Phrases only uses the existing tagged text format.") .. "\nUnsaved changes are included. Press Ctrl+C to copy the selected text."))
        if include then wholeButton:LockHighlight(); phrasesButton:UnlockHighlight()
        else wholeButton:UnlockHighlight(); phrasesButton:LockHighlight() end
        selectButton:SetEnabled(text ~= nil)
        transferInput:SetFocus()
        transferInput:HighlightText()
    end
    wholeButton = button(panel, "Whole book", 24, -94, 140, function() showExport(true) end)
    phrasesButton = button(panel, "Phrases only", 180, -94, 140, function() showExport(false) end)
    selectButton = button(panel, "Select all", 24, -520, 140, function() transferInput:SetFocus(); transferInput:HighlightText() end)
    button(panel, "Close", 630, -520, 100, function() transfer:Hide() end)
    transferInput:SetScript("OnTextChanged", function(self, user)
        transferScroll:UpdateScrollChildRect()
        if not user then return end
        if transfer.mode == "export" then self:SetText(exportText or ""); self:HighlightText(); return end
        transferStatus:SetText("Click Import to save a new phrasebook. Duplicate names receive a numbered suffix.")
    end)
    transfer:SetScript("OnHide", function() transferInput:ClearFocus() end)
    transfer:Hide()
    frame.transfer = transfer
    transfer.textInput, transfer.status = transferInput, transferStatus
    transfer.importButton = importButton
    local function openTransfer(mode)
        transfer.mode = mode
        local importing = mode == "import"
        importButton:SetShown(importing)
        for _, control in ipairs({ wholeButton, phrasesButton, selectButton }) do control:SetShown(not importing) end
        transferTitle:SetText(importing and "Import phrasebook" or "Export phrasebook")
        transferHelp:SetText(importing and ("Import creates and saves a new " .. RPG.ScopeLabel(frame.scope) .. " phrasebook using the name and settings in the text. Paste a whole-book export, then click Import.")
            or "Copy this text to share or edit outside WoW. Choose Whole book to import again, or Phrases only for an external tagged list.")
        showDialog(transfer)
        if importing then
            transferInput:SetText("")
            transferScroll:SetVerticalScroll(0)
            transferStatus:SetText("Click Import to save a new phrasebook. Duplicate names receive a numbered suffix.")
            transferInput:SetFocus()
        else showExport(true) end
    end
    button(frame, "Import", 20, -506, 90, function() openTransfer("import") end)
    button(frame, "Export", 120, -506, 90, function() openTransfer("export") end)

    local options = dialog("Announcement options", 530, 300)
    frame.optionsDialog = options
    local optionsPanel = options.panel
    label(optionsPanel, "These account-wide options apply immediately.", 24, -56, 480, nil, "GameFontHighlightSmall")
    local pvp = check(optionsPanel, "Disable announcements in battlegrounds and arenas", 18, -84, function(self) RPG.db.disableInPvP = self:GetChecked() and true or false end)
    local dungeon = check(optionsPanel, "Disable announcements in dungeon instances", 18, -116, function(self) RPG.db.disableInDungeons = self:GetChecked() and true or false end)
    local debug = check(optionsPanel, "Show debug rolls and addon messages (only you)", 18, -148, function(self) RPG.db.debugRolls = self:GetChecked() and true or false end)
    label(optionsPanel, "Shared cooldown (sec)", 24, -196)
    local sharedCooldown = input(optionsPanel, 196, -188, 80)
    frame.fields.sharedCooldown = sharedCooldown
    local optionsStatus = label(optionsPanel, "0 = off", 24, -226, 480, nil, "GameFontHighlightSmall")
    options.status = optionsStatus
    local function applySharedCooldown()
        local seconds, err = RPG.SetGlobalCooldown(sharedCooldown:GetText())
        if not seconds then optionsStatus:SetText(err); return end
        sharedCooldown:SetText(tostring(seconds)); sharedCooldown:ClearFocus()
        optionsStatus:SetText("Shared cooldown saved. Book drafts are unchanged.")
    end
    sharedCooldown:SetScript("OnEnterPressed", applySharedCooldown)
    button(optionsPanel, "Set", 292, -188, 70, applySharedCooldown)
    button(optionsPanel, "Close", 396, -258, 110, function() options:Hide() end)
    options:SetScript("OnHide", function() sharedCooldown:ClearFocus() end)
    button(frame, "Options", 20, -542, 190, function()
        pvp:SetChecked(RPG.db.disableInPvP); dungeon:SetChecked(RPG.db.disableInDungeons); debug:SetChecked(RPG.db.debugRolls)
        sharedCooldown:SetText(tostring(RPG.db.cooldownSeconds)); optionsStatus:SetText("0 = off")
        showDialog(options)
    end)
    frame:SetScript("OnHide", function() closeDialogs(); macroInput:ClearFocus() end)
    refreshBooks()
    loadBook(RPG.BookNames(frame.scope)[1])
    return frame
end

function RPG.ToggleUI()
    if not window then window = createUI()
    elseif window:IsShown() then window:Hide()
    else window:Show() end
end

local replyWindow
function RPG.ShowReplyPrompt(request)
    if not request and not replyWindow then return end
    if not replyWindow then
        local frame = CreateFrame("Frame", "RPGReplyFrame", UIParent, "BasicFrameTemplateWithInset")
        replyWindow = frame
        frame:SetSize(560, 380)
        frame:SetScale(math.min(1, (UIParent:GetWidth() - 32) / 560, (UIParent:GetHeight() - 32) / 380))
        frame:SetPoint("CENTER", 0, 100)
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        frame.TitleText:SetText("Roleplay reply")
        table.insert(UISpecialFrames, "RPGReplyFrame")
        frame.heading = label(frame, "", 20, -42, 520, 44, "GameFontHighlight")
        frame.help = label(frame, "", 20, -88, 520, 36, "GameFontHighlightSmall")
        local scroll, content = scrollPanel(frame, 20, -132, 520, 192)
        local rows, height = {}, 60
        local function refresh()
            local current = frame.request
            local choices = current and current.choices or {}
            content:SetHeight(math.max(1, #choices * height))
            local first = math.floor(scroll:GetVerticalScroll() / height) + 1
            for slot = 1, 5 do
                local index, row = first + slot - 1, rows[slot]
                if choices[index] then
                    if not row then
                        row = button(content, "", 0, 0, 486, function(self)
                            local active = frame.request
                            if active and RPG.interactions then
                                RPG.interactions:Reply(active, active.choices[self.phraseIndex])
                            end
                        end)
                        row:SetHeight(height - 4)
                        local caption = row:GetFontString()
                        caption:SetWidth(458); caption:SetWordWrap(true)
                        rows[slot] = row
                    end
                    row.phraseIndex = index
                    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -(index - 1) * height)
                    row:SetText(displayText(choices[index]))
                    row:Show()
                elseif row then row:Hide() end
            end
            scroll:UpdateScrollChildRect()
        end
        scroll:HookScript("OnVerticalScroll", refresh)
        frame.refresh, frame.scroll, frame.rows = refresh, scroll, rows
        button(frame, "Dismiss", 420, -340, 120, function() frame:Hide() end)
        frame:SetScript("OnHide", function()
            local previous = frame.request
            frame.request = nil
            if previous and RPG.interactions then RPG.interactions:Finish(previous) end
        end)
    end
    local frame = replyWindow
    frame.request = request
    if not request then frame:Hide(); return end
    frame.heading:SetText(RPG.InteractionNotice(displayText(request.sender), request.category))
    frame.help:SetText('Choose a line from "' .. displayText(request.name) .. '" to '
        .. (request.channel == "WHISPER" and "whisper back." or "say aloud.") .. " Choices expire after 60 seconds.")
    frame.scroll:SetVerticalScroll(0)
    frame.refresh()
    frame:Show()
end
