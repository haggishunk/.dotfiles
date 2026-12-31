[ -d /opt/homebrew/bin ] && export PATH="/opt/homebrew/bin:$PATH"

# initialise completions with ZSH's compinit
autoload -Uz compinit && compinit

(( $+commands[mise] )) && eval "$(mise activate zsh)"

# Run a command for a Claude Code `!` prompt: stderr merged into stdout and painted
# green, so it does not render in the theme's error color. Prints one line on failure.
hulk() {
  local unbuf=-l  # BSD sed line buffering; GNU sed spells it -u
  sed --version >/dev/null 2>&1 && unbuf=-u
  "$@" 2>&1 | sed $unbuf $'s/^/\e[38;5;76m/;s/$/\e[0m/'
  local rc=${pipestatus[1]}
  (( rc )) && print -u2 -- "✗ exit $rc: $*"
  return $rc
}
