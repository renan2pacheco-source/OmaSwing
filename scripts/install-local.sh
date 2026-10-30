#!/usr/bin/env bash
set -euo pipefail

source_root=$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/..")
section=left

if [[ ${1:-} == --section && $# -ge 2 ]]; then
  section=$2
  shift 2
fi
if [[ ${1:-} == -h || ${1:-} == --help ]]; then
  printf '%s\n' 'Usage: scripts/install-local.sh [--section left|center|right]'
  exit 0
fi
[[ $# -eq 0 && $section =~ ^(left|center|right)$ ]] || {
  echo "install-local.sh: invalid arguments" >&2
  exit 2
}

command -v omarchy >/dev/null 2>&1 || {
  echo "install-local.sh: Omarchy is required" >&2
  exit 1
}

omarchy plugin validate "$source_root"
plugins_root="${XDG_CONFIG_HOME:-"$HOME/.config"}/omarchy/plugins"
target="$plugins_root/io.github.jeremylanger.omaswing"
install -d -m 700 -- "$plugins_root"

if [[ -L $target && $(readlink -f -- "$target") == "$source_root" ]]; then
  echo "Local OmaSwing link already points at this checkout."
elif [[ -e $target || -L $target ]]; then
  echo "install-local.sh: refusing to replace existing path: $target" >&2
  exit 1
else
  ln -s -- "$source_root" "$target"
fi

omarchy-shell shell rescanPlugins >/dev/null
discovered=0
for (( attempt = 0; attempt < 40; attempt++ )); do
  if omarchy plugin list --json | jq -e 'any(.[]; .id == "io.github.jeremylanger.omaswing")' >/dev/null; then
    discovered=1
    break
  fi
  sleep 0.05
done
(( discovered )) || {
  echo "install-local.sh: Omarchy did not discover io.github.jeremylanger.omaswing" >&2
  exit 1
}

omarchy plugin enable io.github.jeremylanger.omaswing --section "$section"
echo "Installed OmaSwing. Configure your Swing Music server in its login screen."
