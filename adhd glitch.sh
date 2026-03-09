#!/bin/sh
printf '\033c\033]0;%s\a' adhd glitch
base_path="$(dirname "$(realpath "$0")")"
"$base_path/adhd glitch.x86_64" "$@"
