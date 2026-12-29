local this = QuestBlocker
local settings = this.Settings

local PANEL_ID = "QuestBlockerSettingsPanel"
local MESSAGE_SECTION = "QuestBlocker_MessageSection"
local CURRENT_LIST_CONTROL = "QuestBlocker_CurrentQuestList"
local AUTO_LIST_CONTROL = "QuestBlocker_AutoRefuseList"
local COPY_SOURCE_CONTROL = "QuestBlocker_ProfileCopySource"
local COPY_BUTTON_CONTROL = "QuestBlocker_ProfileCopyButton"
local ROW_HEIGHT = 32
local LIST_VIEWPORT_HEIGHT = 224
local copySourceKey

local function GetCopyChoices()
    local labels, keys = {}, {}
    for _, entry in ipairs(this.GetCopySources()) do
        labels[#labels + 1] = entry.label
        keys[#keys + 1] = entry.key
    end
    return labels, keys
end

local function CreateActionButton(parent, label, width, offsetX, callback)
    local button = WINDOW_MANAGER:CreateControlFromVirtual(nil, parent, "ZO_DefaultButton")
    button:SetDimensions(width, 26)
    button:SetAnchor(TOPLEFT, parent, TOPLEFT, offsetX, 3)
    button:SetText(label)
    button:SetHandler("OnClicked", callback)
    return button
end

local function CreateListRow(control, index, kind)
    local row = WINDOW_MANAGER:CreateControl(nil, control.scrollChild, CT_CONTROL)
    row:SetDimensions(control.scroll:GetWidth(), ROW_HEIGHT)
    row:SetAnchor(TOPLEFT, control.scrollChild, TOPLEFT, 0, (index - 1) * ROW_HEIGHT)
    row.nameLabel = WINDOW_MANAGER:CreateControl(nil, row, CT_LABEL)
    row.nameLabel:SetFont("ZoFontGame")
    row.nameLabel:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)
    row.nameLabel:SetAnchor(TOPLEFT, row, TOPLEFT, 4, 4)
    row.nameLabel:SetMouseEnabled(true)
    row.nameLabel:SetHandler("OnMouseEnter", function(label)
        if label:WasTruncated() then ZO_Tooltips_ShowTextTooltip(label, TOP, row.questName) end
    end)
    row.nameLabel:SetHandler("OnMouseExit", ZO_Tooltips_HideTextTooltip)

    if kind == "current" then
        row.nameLabel:SetDimensions(math.max(100, control.scroll:GetWidth() - 244), 24)
        row.dropNow = CreateActionButton(row, "Drop Now", 92, control.scroll:GetWidth() - 230, function()
            this.DropNow(row.journalIndex, row.questName)
        end)
        row.dropAlways = CreateActionButton(row, "Drop Always", 128, control.scroll:GetWidth() - 132, function()
            this.AddAlways(row.questName)
        end)
    else
        row.nameLabel:SetDimensions(math.max(100, control.scroll:GetWidth() - 120), 24)
        row.remove = CreateActionButton(row, "Remove", 92, control.scroll:GetWidth() - 98, function()
            this.RemoveAlways(row.questName)
        end)
    end
    control.rows[index] = row
    return row
end

local function LayoutListRow(control, row, kind)
    local width = control.scroll:GetWidth()
    row:SetDimensions(width, ROW_HEIGHT)
    if kind == "current" then
        row.nameLabel:SetDimensions(math.max(100, width - 244), 24)
        row.dropNow:ClearAnchors()
        row.dropNow:SetAnchor(TOPLEFT, row, TOPLEFT, width - 230, 3)
        row.dropAlways:ClearAnchors()
        row.dropAlways:SetAnchor(TOPLEFT, row, TOPLEFT, width - 132, 3)
    else
        row.nameLabel:SetDimensions(math.max(100, width - 120), 24)
        row.remove:ClearAnchors()
        row.remove:SetAnchor(TOPLEFT, row, TOPLEFT, width - 98, 3)
    end
end

local function RefreshListControl(control, kind)
    local entries
    if kind == "current" then
        entries = this.state.activeQuests
    else
        entries = {}
        for index, name in ipairs(this.GetSelectedAutoRefuseList()) do
            entries[index] = { name = name }
        end
        table.sort(entries, function(left, right) return left.name < right.name end)
    end

    for index, entry in ipairs(entries) do
        local row = control.rows[index] or CreateListRow(control, index, kind)
        LayoutListRow(control, row, kind)
        row.questName = entry.name
        row.journalIndex = entry.journalIndex
        row.nameLabel:SetText(entry.name)
        row:SetHidden(false)
        if kind == "current" then
            row.dropAlways:SetEnabled(not this.ContainsName(entry.name, this.GetSelectedAutoRefuseList()))
        end
    end
    for index = #entries + 1, #control.rows do
        control.rows[index]:SetHidden(true)
    end
    control.scrollChild:SetWidth(control.scroll:GetWidth())
    control.scrollChild:SetHeight(math.max(1, #entries) * ROW_HEIGHT)
    ZO_Scroll_UpdateScrollBar(control.scroll)
end

local function CreateListControl(control, kind)
    control.rows = {}
    control.scroll = WINDOW_MANAGER:CreateControlFromVirtual(control:GetName() .. "ScrollContainer", control, "ZO_ScrollContainer")
    control.scroll:SetAnchorFill(control)
    control.scrollChild = control.scroll:GetNamedChild("ScrollChild")
    assert(control.scrollChild ~= nil, "QuestBlocker list is missing its ScrollChild")
    control.scrollChild:SetWidth(control.scroll:GetWidth())
    RefreshListControl(control, kind)
end

local function RefreshCurrentList(control)
    RefreshListControl(control, "current")
end

local function RefreshAutoRefuseList(control)
    RefreshListControl(control, "auto")
end

local function RefreshCopyChoices()
    local control = _G[COPY_SOURCE_CONTROL]
    assert(control ~= nil, "QuestBlocker profile-copy dropdown was not created")
    local labels, keys = GetCopyChoices()
    local selectionExists = false
    for _, key in ipairs(keys) do
        if key == copySourceKey then selectionExists = true end
    end
    if not selectionExists then copySourceKey = nil end
    control:UpdateChoices(labels, keys)
end

function settings.RefreshCopySources()
    RefreshCopyChoices()
end

function settings.Refresh()
    CALLBACK_MANAGER:FireCallbacks("LAM-RefreshPanel", settings.panel)
end

local function BuildMessageControls()
    local controls = {}
    local definitions = {
        { category = "enabledChanged", label = "Enabled/Disabled" },
        { category = "questDrop", label = "Quest drop" },
        { category = "error", label = "Error" },
    }
    for _, definition in ipairs(definitions) do
        for _, destination in ipairs({ "hud", "chat" }) do
            local category = definition.category
            local destinationName = destination
            controls[#controls + 1] = {
                type = "checkbox",
                name = "On " .. definition.label .. " - show in " .. destinationName,
                getFunc = function()
                    return this.state.accountWide.messages[category][destinationName]
                end,
                setFunc = function(value)
                    this.SetMessageDestination(category, destinationName, value)
                end,
            }
        end
    end
    return controls
end

local function OpenSectionsWhenCreated(panel)
    if panel ~= settings.panel then return end
    CALLBACK_MANAGER:UnregisterCallback("LAM-PanelControlsCreated", OpenSectionsWhenCreated)
    for _, name in ipairs({ MESSAGE_SECTION, "QuestBlocker_CurrentSection", "QuestBlocker_AutoSection" }) do
        local section = _G[name]
        assert(section ~= nil, "QuestBlocker settings expander was not created: " .. name)
        if not section.open then
            section.open = true
            section.animation:PlayFromStart()
        end
    end
    assert(_G[COPY_SOURCE_CONTROL] ~= nil and type(_G[COPY_SOURCE_CONTROL].UpdateChoices) == "function",
        "QuestBlocker profile-copy dropdown was not created")
    local copyButton = _G[COPY_BUTTON_CONTROL]
    assert(copyButton ~= nil and copyButton.button ~= nil and _G[COPY_SOURCE_CONTROL].combobox ~= nil,
        "QuestBlocker profile-copy controls are incomplete")
    copyButton.button:ClearAnchors()
    copyButton.button:SetAnchor(LEFT, _G[COPY_SOURCE_CONTROL].combobox, RIGHT, 8, 0)
    for _, controlName in ipairs({ CURRENT_LIST_CONTROL, AUTO_LIST_CONTROL }) do
        local control = _G[controlName]
        assert(control ~= nil and control.scrollChild ~= nil and type(control.rows) == "table",
            "QuestBlocker scrollable list was not initialized: " .. controlName)
    end
end

local function RegisterCopyDialog()
    ZO_Dialogs_RegisterCustomDialog("QUESTBLOCKER_CONFIRM_PROFILE_COPY", {
        gamepadInfo = { dialogType = GAMEPAD_DIALOGS.BASIC },
        title = { text = "Replace Auto-Refuse List" },
        mainText = {
            text = function(dialog)
                return "Replace the selected Auto-Refuse list with "
                    .. dialog.data.sourceLabel .. "?\nThis cannot be undone."
            end,
        },
        buttons = {
            {
                text = "Replace",
                callback = function(dialog)
                    this.CopyProfile(dialog.data.sourceKey, dialog.data.destination)
                end,
            },
            { text = SI_DIALOG_CANCEL },
        },
    })
end

local function ShowCopyConfirmation()
    if copySourceKey == nil then return end
    local destination = this.GetSelectedAutoRefuseList()
    local source = this.ValidateCopySource(copySourceKey, destination)
    if source == nil then return end
    local label = copySourceKey == "$AccountWide" and "Account-wide"
        or source["$LastCharacterName"] or ("Character " .. tostring(copySourceKey))
    ZO_Dialogs_ShowDialog("QUESTBLOCKER_CONFIRM_PROFILE_COPY", {
        sourceKey = copySourceKey,
        sourceLabel = label,
        destination = destination,
    })
end

function settings.Initialize()
    RegisterCopyDialog()
    settings.panel = LibAddonMenu2:RegisterAddonPanel(PANEL_ID, {
        type = "panel",
        name = this.DisplayName,
        author = "@Tim-P",
        version = this.Version,
        registerForRefresh = true,
    })
    assert(settings.panel ~= nil, "LibAddonMenu did not create the QuestBlocker settings panel")
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", OpenSectionsWhenCreated)
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelOpened", function(panel)
        if panel == settings.panel then this.RefreshActiveQuests() end
    end)

    local copyLabels, copyKeys = GetCopyChoices()
    local controls = {
        {
            type = "header",
            name = "Account-wide options",
        },
        {
            type = "checkbox",
            name = "Currently enabled",
            getFunc = function() return this.state.accountWide.enabled end,
            setFunc = function(value) this.SetEnabled(value) end,
        },
        {
            type = "submenu",
            name = "Messages",
            reference = MESSAGE_SECTION,
            controls = BuildMessageControls(),
        },
        {
            type = "header",
            name = "Per-character options",
        },
        {
            type = "checkbox",
            name = function()
                return "Use shared list rather than " .. GetUnitName("player") .. "'s own"
            end,
            tooltip = "When disabled, this character uses its own Auto-Refuse list.",
            getFunc = function() return this.state.character.useAccountWideList end,
            setFunc = function(value) this.SetUseAccountWideList(value) end,
        },
        {
            type = "dropdown",
            name = "Copy from",
            choices = copyLabels,
            choicesValues = copyKeys,
            reference = COPY_SOURCE_CONTROL,
            width = "half",
            getFunc = function() return copySourceKey end,
            setFunc = function(value) copySourceKey = value end,
        },
        {
            type = "button",
            name = "Go",
            width = "half",
            reference = COPY_BUTTON_CONTROL,
            disabled = function() return copySourceKey == nil end,
            func = ShowCopyConfirmation,
        },
        {
            type = "dropdown",
            name = "Skip all dialog",
            tooltip = "Skip every conversation, whether or not the quest giver is on your list. PvP only means "
                .. "Cyrodiil and Imperial City. With None, only the givers of quests on your list are skipped.",
            choices = { "PvP only", "All", "None" },
            choicesValues = { "pvp", "all", "none" },
            getFunc = function() return this.GetSelectedProfile().skipAllDialog end,
            setFunc = function(value) this.SetSkipAllDialog(value) end,
        },
        {
            type = "submenu",
            name = "Current quests",
            reference = "QuestBlocker_CurrentSection",
            controls = {
                {
                    type = "custom",
                    reference = CURRENT_LIST_CONTROL,
                    minHeight = LIST_VIEWPORT_HEIGHT,
                    maxHeight = LIST_VIEWPORT_HEIGHT,
                    createFunc = function(control) CreateListControl(control, "current") end,
                    refreshFunc = RefreshCurrentList,
                },
            },
        },
        {
            type = "submenu",
            name = "Auto-Refuse list",
            reference = "QuestBlocker_AutoSection",
            controls = {
                {
                    type = "custom",
                    reference = AUTO_LIST_CONTROL,
                    minHeight = LIST_VIEWPORT_HEIGHT,
                    maxHeight = LIST_VIEWPORT_HEIGHT,
                    createFunc = function(control) CreateListControl(control, "auto") end,
                    refreshFunc = RefreshAutoRefuseList,
                },
            },
        },
    }
    LibAddonMenu2:RegisterOptionControls(PANEL_ID, controls)
end
