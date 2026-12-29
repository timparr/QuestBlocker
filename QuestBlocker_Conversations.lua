local this = QuestBlocker
this.Conversations = {}
local conversations = this.Conversations

-- The name of whoever the player is talking to, a person or a notice board, or nil.
local function GetSpeaker()
    local name = GetUnitName("interact")
    if name == "" then return nil end
    return name
end

-- The interaction type can't tell when a conversation is over: a quest that ends the conversation is added just
-- before EVENT_CHATTER_END, when the type is already INTERACTION_NONE. So the conversation is tracked here instead.
local function OnConversationEvent()
    if this.state.conversation == nil then
        this.state.conversation = { speaker = GetSpeaker() }
        this.state.acceptedFrom = nil
    end
end

function conversations.OnEnded()
    this.state.conversation = nil
end

-- The game's own window and other addons all accept quests through these two functions. The speaker is read here
-- because the name can be gone by the time the quest arrives.
local function OnAcceptOfferedQuest()
    this.state.acceptedFrom = GetSpeaker()
end

local function OnAcceptSharedQuest(questId)
    this.state.acceptedShare = GetOfferedQuestShareInfo(questId)
end

function conversations.LearnGiver(questName)
    if this.state.acceptedShare == questName then
        this.state.acceptedShare = nil
        return
    end
    local giver = this.state.acceptedFrom
    this.state.acceptedFrom = nil
    if giver == nil and this.state.conversation ~= nil then giver = this.state.conversation.speaker end
    if giver == nil then return end
    local questGivers = this.state.accountWide.questGivers
    if questGivers[questName] == nil then questGivers[questName] = {} end
    local givers = questGivers[questName]
    if not this.ContainsName(giver, givers) then givers[#givers + 1] = giver end
end

function conversations.Initialize()
    ZO_PreHook("AcceptOfferedQuest", OnAcceptOfferedQuest)
    ZO_PreHook("AcceptSharedQuest", OnAcceptSharedQuest)
    -- EVENT_CHATTER_BEGIN comes again after each quest in the same conversation. A quest can also be offered without
    -- it, such as by a sealed writ.
    for _, eventCode in ipairs({
        EVENT_CHATTER_BEGIN, EVENT_CONVERSATION_UPDATED, EVENT_QUEST_OFFERED, EVENT_QUEST_COMPLETE_DIALOG,
    }) do
        EVENT_MANAGER:RegisterForEvent(this.Name, eventCode, OnConversationEvent)
    end
end
