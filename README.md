# OmaSwing

Cliente Swing Music para Omarchy/Quickshell, separado do OmaSpotify. Os dois plugins usam identidades, caches e entradas de chaveiro diferentes.

## Requisitos

- Omarchy com Quickshell e um servidor [Swing Music](https://github.com/swingmx/swingmusic) acessível.
- `python3`, `mpv`, `secret-tool`, `jq` e um serviço de chaveiro Secret Service desbloqueado.
- A configuração atual aponta para `http://hp:1970`, acessível nesta instalação pela Tailscale. Esse nome é específico desta rede; não funciona automaticamente em outras máquinas.

## Instalação a partir deste checkout

No diretório raiz deste repositório:

```bash
./plugins/io.github.jeremylanger.omaswing/scripts/install-local.sh
```

O instalador valida o manifesto, cria um link para o plugin e o habilita na barra. Ele não substitui uma instalação existente em outro caminho. Para escolher outra posição, acrescente `--section center` ou `--section right`.

Para outro servidor, altere `serverUrl` em [`SwingAuth.qml`](SwingAuth.qml) **antes de instalar**. A interface de login não oferece campo de endereço. Use HTTPS sempre que possível; HTTP deve ficar restrito a uma rede privada confiável, como uma conexão Tailscale, e não garante proteção fora dela.

## Uso

1. Abra o OmaSwing pela barra e digite usuário e senha do Swing Music diretamente no formulário.
2. Navegue pelas playlists na barra lateral, busque músicas ou abra artistas e álbuns. Clique em uma faixa para iniciar a reprodução.
3. Use o player inferior ou o mini-player para pausar, avançar, voltar, alterar volume e buscar na faixa. `Ctrl+/` mostra os atalhos disponíveis.
4. Em **Listening**, consulte os rankings disponíveis no servidor. Em uma playlist, o menu de contexto permite remover uma faixa; a reordenação ainda não está disponível.

Playlists grandes são carregadas em páginas. Aguarde o carregamento para reproduzir a playlist inteira. A correção para avançar automaticamente entre faixas e o replay após o fim têm testes automatizados, mas a validação completa dos controles na interface real ainda está pendente.

## Sessão e segurança

A senha não é salva. O token de acesso é armazenado no chaveiro do sistema, identificado pelo endereço do servidor, e enviado ao servidor como credencial. Ao escolher **Disconnect Swing Music**, o plugin tenta remover essa entrada. Tokens podem expirar ou ser revogados; nesse caso será necessário entrar novamente. Não compartilhe tokens, senhas ou arquivos do chaveiro.

Os helpers de rede não seguem redirecionamentos e o proxy de áudio usa um endereço local temporário. Consulte [`SwingAuth.qml`](SwingAuth.qml), [`SwingSessionStore.qml`](SwingSessionStore.qml), [`scripts/swing-http.py`](scripts/swing-http.py) e [`scripts/swing-player.py`](scripts/swing-player.py) para detalhes. A proteção de acesso ao servidor e sua configuração de rede continuam sob responsabilidade do operador.

## Verificação e solução de problemas

```bash
curl --max-time 5 -I http://hp:1970/
omarchy plugin list --json
```

Se a conexão falhar, confirme o endereço configurado, a Tailscale/rede, a porta e se o serviço Swing Music está ativo. Se o login não for salvo, confira se o chaveiro está instalado e desbloqueado. Se a versão antiga continuar visível, reiniciar o shell pode interromper a reprodução e fechar painéis:

```bash
omarchy restart shell
```

Para validar o plugin em um ambiente de desenvolvimento com Qt 6, execute, a partir deste diretório:

```bash
PATH="/usr/lib/qt6/bin:$PATH" scripts/test.sh
```

O script valida o manifesto, executa `qmllint`, testes QML e testes Python; parte da integração requer uma sessão Wayland e `mpv`.

## Desinstalar

```bash
./plugins/io.github.jeremylanger.omaswing/scripts/uninstall.sh
```

O script desabilita o OmaSwing e remove apenas seu link quando ele aponta para este checkout. Dados do servidor, chaveiro e OmaSpotify são preservados. Para remover o token do chaveiro, desconecte pelo OmaSwing antes de desinstalar.
