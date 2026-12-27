local this = QuestBlocker
this.reviewtests = {}
local reviewtests = this.reviewtests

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

local function RunTests()
    local tests = this.GetReleaseTests()
    assert(type(tests) == "table" and #tests > 0, "Release Test Suite must contain tests")
    local passed = 0
    local failures = {}
    for _, test in ipairs(tests) do
        local ok, detail = pcall(test.run)
        if ok then
            passed = passed + 1
            d("[" .. this.DisplayName .. "] PASS: " .. test.name)
        else
            d("[" .. this.DisplayName .. "] FAIL: " .. test.name .. " - " .. tostring(detail))
            failures[#failures + 1] = test.name .. ": " .. tostring(detail)
        end
    end
    d("[" .. this.DisplayName .. "] Release Test Suite: " .. tostring(passed) .. "/" .. tostring(#tests) .. " tests passed.")
    return passed, #tests, failures
end

function this.RunReleaseTestSuite()
    if not this.state.diagnosticsReady then
        d("[" .. this.DisplayName .. "] Release Test Suite cannot run because diagnostics data is malformed.")
        return false, 0, 0
    end
    local suite = this.state.diagnostics.releaseSuite
    if suite.testReportsReviewId ~= nil and type(suite.testReports) == "string"
        and suite.testReports:match(" | IN PROGRESS$") then
        d("[" .. this.DisplayName .. "] The standalone suite replaces the unfinished Test Project review.")
    end
    suite.testReportsReviewId = nil
    suite.testReportsApiVersion = nil
    suite.testReports = GetTimeStamp() .. " | " .. this.Version .. " | IN PROGRESS"
    local passed, total = RunTests()
    suite.testReports = GetTimeStamp() .. " | " .. this.Version
        .. " | " .. tostring(passed) .. "/" .. tostring(total) .. " tests passed"
    return passed == total, passed, total
end

local function ValidateReviewId(reviewId)
    assert(type(reviewId) == "string" and reviewId ~= "", "reviewId must be a non-empty string")
end

local function ValidateApiVersion(apiVersion)
    assert(type(apiVersion) == "number" and apiVersion % 1 == 0 and apiVersion > 0,
        "apiVersion must be a positive integer")
end

function reviewtests.SetRemote(remote)
    assert(type(remote) == "table" and type(remote.advanceTestEntry) == "function",
        "review-test remote must provide advanceTestEntry")
    reviewtests.remote = remote
end

function reviewtests.beginReviewProgress(reviewId, apiVersion)
    ValidateReviewId(reviewId)
    ValidateApiVersion(apiVersion)
    assert(this.state.diagnosticsReady, "Release-suite diagnostics are unavailable")
    local suite = this.state.diagnostics.releaseSuite
    assert(suite.testReportsReviewId ~= reviewId
        and (suite.unitSuite == nil or suite.unitSuite.reviewId ~= reviewId),
        "reviewId must not match retained review data")
    suite.testReportsReviewId = reviewId
    suite.testReportsApiVersion = apiVersion
    suite.testReports = GetTimeStamp() .. " | " .. this.Version .. " | IN PROGRESS"
end

function reviewtests.TriggerUnitTests(reviewId)
    ValidateReviewId(reviewId)
    assert(this.state.diagnosticsReady, "Release-suite diagnostics are unavailable")
    local suite = this.state.diagnostics.releaseSuite
    if suite.testReportsReviewId ~= reviewId then return end
    assert(type(suite.testReports) == "string" and suite.testReports:match(" | IN PROGRESS$"),
        "Review progress is not in progress")
    local remote = reviewtests.remote
    assert(type(remote) == "table" and type(remote.advanceTestEntry) == "function",
        "Review-test remote is unavailable")
    local passed, total, failures = RunTests()
    if suite.testReportsReviewId ~= reviewId or reviewtests.remote ~= remote then return end
    suite.unitSuite = { reviewId = reviewId, passed = passed, total = total, failures = failures }
    remote.advanceTestEntry("unitTests")
end

function reviewtests.writeReviewProgress(reviewId, apiVersion, passed, total)
    ValidateReviewId(reviewId)
    ValidateApiVersion(apiVersion)
    assert(this.state.diagnosticsReady, "Release-suite diagnostics are unavailable")
    local suite = this.state.diagnostics.releaseSuite
    assert(suite.testReportsReviewId == reviewId and suite.testReportsApiVersion == apiVersion,
        "Review progress metadata does not match the active report")
    assert(type(suite.testReports) == "string" and suite.testReports:match(" | IN PROGRESS$"),
        "Review progress is not in progress")
    local result = suite.unitSuite
    assert(type(result) == "table" and result.reviewId == reviewId
        and result.passed + #result.failures == result.total,
        "The active review has no complete unit-suite outcome")
    local expectedPassed = result.passed == result.total and #result.failures == 0 and 1 or 0
    assert(total == 1 and passed == expectedPassed, "Review progress counts do not match the unit suite")
    suite.testReports = GetTimeStamp() .. " | " .. this.Version
        .. " | " .. tostring(passed) .. "/" .. tostring(total) .. " tests passed | COMPLETE"
end

function this.Debug()
    this.RunReleaseTestSuite()
end
