import QtQuick

Item {
  id: root

  visible: false
  width: 0
  height: 0

  property string serverUrl: "http://hp:1970"
  property string accessToken: ""
  property bool loginBusy: false
  property string error: ""
  property int loginGeneration: 0
  property var xhrFactory: function() { return new XMLHttpRequest() }
  property var sessionStore: null

  // A token belongs to the server that issued it; never forward it to a new URL.
  onServerUrlChanged: {
    loginGeneration++
    loginBusy = false
    accessToken = ""
    error = ""
  }

  signal loginSucceeded()

  function restoreSession(token, generation, url) {
    if (generation !== loginGeneration || url !== serverUrl || !token || accessToken) return
    accessToken = String(token)
    loginSucceeded()
  }

  function login(username, password) {
    var generation = ++loginGeneration
    loginBusy = false
    var base = String(serverUrl || "").trim().replace(/\/+$/, "")
    if (!/^https?:\/\//i.test(base)) {
      error = "Informe o endereço completo do servidor Swing Music."
      return
    }
    if (!String(username || "").trim() || !String(password || "")) {
      error = "Informe usuário e senha."
      return
    }

    error = ""
    accessToken = ""
    loginBusy = true
    var request = xhrFactory()
    request.timeout = 15000
    request.onreadystatechange = function() {
      if (generation !== root.loginGeneration) return
      if (request.readyState !== XMLHttpRequest.DONE) return
      root.loginBusy = false
      if (request.status < 200 || request.status >= 300) {
        var response
        try { response = JSON.parse(request.responseText) } catch (e) { response = null }
        root.error = request.status === 401 || request.status === 403
          || (request.status === 404 && response && response.msg === "User not found")
          ? "Usuário ou senha inválidos."
          : "Falha ao conectar ao Swing Music (HTTP " + request.status + ")."
        return
      }
      var result
      try { result = JSON.parse(request.responseText) } catch (e) { result = null }
      var token = result && (result.accesstoken || result.access_token)
      if (!token) {
        root.error = "O servidor não retornou um token de acesso válido."
        return
      }
      root.accessToken = String(token)
      if (root.sessionStore) root.sessionStore.save(root.serverUrl, root.accessToken)
      root.loginSucceeded()
    }
    request.ontimeout = function() {
      if (generation !== root.loginGeneration) return
      root.loginBusy = false
      root.error = "O servidor Swing Music demorou demais para responder."
    }
    request.onerror = function() {
      if (generation !== root.loginGeneration) return
      root.loginBusy = false
      root.error = "Não foi possível alcançar o servidor Swing Music."
    }
    request.open("POST", base + "/auth/login")
    request.setRequestHeader("Content-Type", "application/json")
    request.send(JSON.stringify({
      username: String(username).trim(),
      password: String(password)
    }))
  }

  function logout() {
    loginGeneration++
    if (sessionStore) sessionStore.clear(serverUrl)
    loginBusy = false
    accessToken = ""
    error = ""
  }
}
