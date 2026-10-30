#!/usr/bin/env bash
set -euo pipefail

if (( $# > 0 )); then
  echo "Usage: scripts/uninstall.sh" >&2
  exit 2
fi
source_root=$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/..")
plugins_dir="${XDG_CONFIG_HOME:-"$HOME/.config"}/omarchy/plugins"
plugin_dir="$plugins_dir/io.github.jeremylanger.omaswing"
command -v omarchy >/dev/null 2>&1 || {
  echo "uninstall.sh: Omarchy is not installed" >&2
  exit 1
}

omarchy plugin disable io.github.jeremylanger.omaswing >/dev/null 2>&1 || true
if [[ -L $plugin_dir && $(readlink -f -- "$plugin_dir") == "$source_root" ]]; then
  rm -- "$plugin_dir"
fi
omarchy-shell shell rescanPlugins >/dev/null
echo "OmaSwing disabled. Swing server settings and session data were preserved."
