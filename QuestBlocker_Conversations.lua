local this = QuestBlocker
this.Conversations = {}
local conversations = this.Conversations

-- The interaction type can't tell when a conversation is over: a quest that ends the conversation is added just
-- before EVENT_CHATTER_END, when the type is already INTERACTION_NONE. So the conversation is tracked here instead.
local function OnConversationEvent()
    if this.state.conversation == nil then this.state.conversation = {} end
end

function conversations.OnEnded()
    this.state.conversation = nil
end

function conversations.Initialize()
    -- EVENT_CHATTER_BEGIN comes again after each quest in the same conversation. A quest can also be offered without
    -- it, such as by a sealed writ.
    for _, eventCode in ipairs({
        EVENT_CHATTER_BEGIN, EVENT_CONVERSATION_UPDATED, EVENT_QUEST_OFFERED, EVENT_QUEST_COMPLETE_DIALOG,
    }) do
        EVENT_MANAGER:RegisterForEvent(this.Name, eventCode, OnConversationEvent)
    end
end
