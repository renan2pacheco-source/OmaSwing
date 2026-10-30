import QtQuick
import QtTest
import ".." as Plugin
import "../Api.js" as Api

TestCase {
  id: testCase
  name: "SearchState"
  property var calls: []
  QtObject {
    id: transport
    function search(term, type, callback) {
      testCase.calls.push({term: term, type: type, callback: callback})
    }
    function cancelSearch() {}
    function abortRequest(handle) { if (handle) handle.aborted = true }
    function request(method, path, query, body, callback) {
      var handle = {path: path, callback: callback, aborted: false}
      testCase.calls.push(handle)
      return handle
    }
  }
  Component { id: controller; Plugin.SearchController { api: transport } }
  QtObject {
    id: swingTransport
    function search(term, type, callback) { testCase.calls.push({term: term, type: type, callback: callback}) }
    function searchPage(term, type, offset, callback) {
      var handle = {term: term, type: type, offset: offset, callback: callback, aborted: false}
      testCase.calls.push(handle)
      return handle
    }
    function cancelSearch() {}
    function abortRequest(handle) { if (handle) handle.aborted = true }
  }
  Component { id: swingController; Plugin.SearchController { api: swingTransport } }
  function init() { calls = [] }
  function result(type, items, next) {
    var groups = Api.searchGroups({}, 128)
    groups[type] = {items: items || [], next: next || "", total: 1000}
    return groups
  }
  function test_pendingAndEmptyResultsAreReused() {
    var state = createTemporaryObject(controller, testCase)
    state.search("hello", "track")
    state.search("hello", "track")
    compare(calls.length, 1)
    calls[0].callback(result("track"), "")
    state.search("hello", "album")
    calls[1].callback(result("album"), "")
    state.search("hello", "track")
    compare(calls.length, 2)
    state.search("hello", "track", true)
    compare(calls.length, 3)
    calls[2].callback(result("track"), "")
    state.search("hello", "album")
    compare(calls.length, 3)
  }
  function test_swingPagesAppendAndStalePagesAreIgnored() {
    var state = createTemporaryObject(swingController, testCase)
    state.search("song", "track")
    compare(state.progressText(Date.now()), "Fetching results from Swing Music…")
    calls[0].callback(result("track", [{id: "a", name: "A"}], "30"), "")
    state.loadMoreSearch("track")
    compare(calls[1].offset, "30")
    calls[1].callback(result("track", [{id: "b", name: "B"}], ""), "")
    compare(state.searchItems("track").length, 2)
    compare(state.searchItems("track")[1].id, "b")
    state.search("another", "track")
    calls[1].callback(result("track", [{id: "stale"}], ""), "")
    compare(state.searchQuery, "another")
  }
  function test_changingProviderClearsSearchResults() {
    var state = createTemporaryObject(controller, testCase)
    state.search("song", "track")
    calls[0].callback(result("track", [{id: "old", name: "Old"}], ""), "")
    compare(state.searchItems("track").length, 1)
    state.api = swingTransport
    compare(state.searchQuery, "")
    compare(state.searchItems("track").length, 0)
  }
  function test_obsoletePaginationIsAbortedAndIgnored() {
    var state = createTemporaryObject(controller, testCase)
    state.search("first", "track")
    calls[0].callback(result("track", [], "/next"), "")
    state.loadMoreSearch("track")
    var page = calls[1]
    state.search("second", "track")
    verify(page.aborted)
    page.callback(200, {}, "late failure")
    verify(state.searchLoading)
    compare(state.searchError, "")
    state.clearSearch()
    calls[2].callback(result("track"), "")
    compare(state.searchQuery, "")
    compare(state.searchLoadedTypes.track, undefined)
  }
  function test_emptyPageFailureRetriesPageAndAccountChangeClears() {
    var state = createTemporaryObject(controller, testCase)
    state.search("first", "track")
    calls[0].callback(result("track", [], "/next"), "")
    state.loadMoreSearch("track")
    calls[1].callback(500, null, "failed")
    state.retrySearch("track")
    compare(calls[2].path, "/next")
    state.dataSerial++
    verify(calls[2].aborted)
    compare(state.searchQuery, "")
    verify(!state.searchLoading)
  }
}
