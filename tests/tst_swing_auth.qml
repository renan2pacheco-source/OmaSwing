import QtQuick
import QtTest
import ".." as Plugin

TestCase {
  id: testCase
  name: "SwingAuth"
  property var requests: []
  property var saved: []

  Component { id: authComponent; Plugin.SwingAuth {} }

  function init() { requests = []; saved = [] }
  function store() {
    return { save: function(url, token) { saved.push([url, token]) },
      clear: function(url) { saved.push([url, ""]) } }
  }
  function test_successPersistsAndLogoutClearsSession() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.sessionStore = store()
    auth.xhrFactory = request
    auth.login("user", "password")
    requests[0].complete("saved-token")
    compare(saved[0][0], "http://hp:1970")
    compare(saved[0][1], "saved-token")
    auth.logout()
    compare(saved[1][1], "")
  }
  function test_restoreRejectsOutdatedResponses() {
    var auth = createTemporaryObject(authComponent, testCase)
    var generation = auth.loginGeneration
    auth.logout()
    auth.restoreSession("old-token", generation, "http://hp:1970")
    compare(auth.accessToken, "")
    auth.restoreSession("new-token", auth.loginGeneration, "http://hp:1970")
    compare(auth.accessToken, "new-token")
  }
  function test_defaultServerIsHp() {
    var auth = createTemporaryObject(authComponent, testCase)
    compare(auth.serverUrl, "http://hp:1970")
  }
  function request() {
    var xhr = {
      readyState: 0, status: 0, responseText: "",
      open: function() {}, setRequestHeader: function() {},
      send: function() {}, abort: function() {},
      complete: function(token) {
        this.status = 200
        this.responseText = JSON.stringify({accesstoken: token})
        this.readyState = XMLHttpRequest.DONE
        this.onreadystatechange()
      }
    }
    requests.push(xhr)
    return xhr
  }

  function test_logoutIgnoresLateLoginResponse() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.xhrFactory = request
    auth.login("user", "password")
    verify(auth.loginBusy)
    auth.logout()
    requests[0].complete("stale-token")
    compare(auth.accessToken, "")
    compare(auth.loginBusy, false)
  }

  function test_serverChangeClearsTokenAndRejectsLateLogin() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.xhrFactory = request
    auth.accessToken = "old-server-token"
    auth.serverUrl = "http://another-server:1970"
    compare(auth.accessToken, "")
    auth.login("user", "password")
    auth.serverUrl = "http://third-server:1970"
    requests[0].complete("stale-token")
    compare(auth.accessToken, "")
    compare(auth.loginBusy, false)
  }

  function test_newLoginIgnoresOldResponse() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.xhrFactory = request
    auth.login("first", "password")
    auth.login("second", "password")
    requests[0].complete("old-token")
    compare(auth.accessToken, "")
    verify(auth.loginBusy)
    requests[1].complete("new-token")
    compare(auth.accessToken, "new-token")
    compare(auth.loginBusy, false)
  }

  function test_unknownUserReturnsCredentialError() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.xhrFactory = request
    auth.login("unknown", "password")
    requests[0].status = 404
    requests[0].responseText = '{"msg":"User not found"}'
    requests[0].readyState = XMLHttpRequest.DONE
    requests[0].onreadystatechange()
    compare(auth.error, "Usuário ou senha inválidos.")
    compare(auth.loginBusy, false)
  }

  function test_missingEndpointIsNotReportedAsWrongPassword() {
    var auth = createTemporaryObject(authComponent, testCase)
    auth.xhrFactory = request
    auth.login("user", "password")
    requests[0].status = 404
    requests[0].responseText = "Not Found"
    requests[0].readyState = XMLHttpRequest.DONE
    requests[0].onreadystatechange()
    compare(auth.error, "Falha ao conectar ao Swing Music (HTTP 404).")
  }
}
