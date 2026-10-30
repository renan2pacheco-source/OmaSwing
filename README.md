# OmaSwing

OmaSwing is a separate Omarchy plugin for connecting to a self-hosted Swing Music server. It has its own plugin ID, bar widget, session/cache directories, and keyring namespace; it does not use OmaSpotify's login screen or stored session.

The Swing password is sent to the configured server during login and is not persisted. The access token is stored in the system keyring and restored on startup until it expires or the user disconnects.

## Install this checkout

From the OmaSpotify source checkout, run:

```bash
./plugins/io.github.jeremylanger.omaswing/scripts/install-local.sh
```

For a local OmaSpotify development install, `./scripts/install-local.sh` links and enables both plugins. OmaSwing appears as its own bar widget and uses the configured server at `http://hp:1970`; enter credentials in its login screen.

## Remove OmaSwing

Run `scripts/uninstall.sh` from this directory. It disables OmaSwing and removes only its own local plugin link; session and server data are preserved. OmaSpotify is not changed.
