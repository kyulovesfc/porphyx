# fix for screen readers
if grep -Fqa 'accessibility=' /proc/cmdline &> /dev/null; then
    setopt SINGLE_LINE_ZLE
fi

[[ $(tty) == /dev/tty* ]] && setvtrgb /etc/porphyx-vtrgb 2>/dev/null
~/.automated_script.sh
# live console: slots 4 and 12 of porphyx-vtrgb are purple whatever accent is chosen (5 and 13 follow the accent)
if [[ $(tty) == /dev/tty* ]]; then
  fastfetch() {
    command fastfetch --color-keys 94 --color-title 94 --color-output 94 --color-separator 94 \
      --logo-color-1 94 --logo-color-2 34 \
      --percent-color-green 94 --percent-color-yellow 94 --percent-color-red 94 "$@"
  }
fi
command -v fastfetch >/dev/null 2>&1 && fastfetch
