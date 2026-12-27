local this = QuestBlocker

local function TestExactQuestMatching()
    local list = { "A Quest", "Quest .*", "Localized Quest" }
    assert(this.ContainsName("A Quest", list))
    assert(this.ContainsName("Quest .*", list))
    assert(not this.ContainsName("Quest Anything", list))
    assert(not this.ContainsName("a Quest", list))
end

local function TestAutoRefuseSelection()
    local account = { enabled = true, autoRefuse = { "Shared Quest" } }
    local character = { useAccountWideList = true, autoRefuse = { "Character Quest" } }
    assert(this.ShouldAutoRefuse("Shared Quest", account, character))
    assert(not this.ShouldAutoRefuse("Character Quest", account, character))
    character.useAccountWideList = false
    assert(this.ShouldAutoRefuse("Character Quest", account, character))
    assert(not this.ShouldAutoRefuse("Shared Quest", account, character))
    account.enabled = false
    assert(not this.ShouldAutoRefuse("Character Quest", account, character))
end

local function TestSavedQuestListValidation()
    local profile = { version = 1, useAccountWideList = false, autoRefuse = { "Quest" } }
    local root = { Default = { SyntheticAccount = { [1] = profile } } }
    this.ValidateSavedVariablesRoot(root)
    profile.autoRefuse[2] = "Quest"
    assert(not pcall(this.ValidateSavedVariablesRoot, root))
end

local function TestSyntheticLookupPerformance()
    local names = {}
    for index = 1, 1000 do
        names[index] = string.format("Synthetic Quest %04d", index)
    end
    local target = names[#names]
    local started = GetGameTimeMilliseconds()
    for _ = 1, 1000 do
        assert(this.ContainsName(target, names))
    end
    local elapsed = GetGameTimeMilliseconds() - started
    d("[" .. this.DisplayName .. "] Exact-name lookup performance: " .. tostring(elapsed)
        .. " ms (1,000 lookups over 1,000 names; limit 100 ms).")
    assert(elapsed <= 100, "1,000 exact-name lookups exceeded 100 ms: " .. tostring(elapsed))
end

function this.GetReleaseTests()
    return {
        { name = "Exact quest-name matching", run = TestExactQuestMatching },
        { name = "Auto-Refuse profile selection", run = TestAutoRefuseSelection },
        { name = "Saved quest-list validation", run = TestSavedQuestListValidation },
        { name = "Synthetic 1,000-name lookup performance", run = TestSyntheticLookupPerformance },
    }
end

function this.RunReleaseTestSuite()
    if not this.state.diagnosticsReady then
        d("[" .. this.DisplayName .. "] Release Test Suite cannot run because diagnostics data is malformed.")
        return false, 0, 0
    end
    local suite = this.state.diagnostics.releaseSuite
    local tests = this.GetReleaseTests()
    suite.testReports = GetTimeStamp() .. " | " .. this.Version .. " | IN PROGRESS"
    local passed = 0
    for _, test in ipairs(tests) do
        local ok, detail = pcall(test.run)
        if ok then
            passed = passed + 1
            d("[" .. this.DisplayName .. "] PASS: " .. test.name)
        else
            d("[" .. this.DisplayName .. "] FAIL: " .. test.name .. " - " .. tostring(detail))
        end
    end
    suite.testReports = GetTimeStamp() .. " | " .. this.Version
        .. " | " .. tostring(passed) .. "/" .. tostring(#tests) .. " tests passed"
    d("[" .. this.DisplayName .. "] Release Test Suite: " .. tostring(passed) .. "/" .. tostring(#tests) .. " tests passed.")
    return passed == #tests, passed, #tests
end

function this.Debug()
    this.RunReleaseTestSuite()
end
