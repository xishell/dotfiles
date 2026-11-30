# Cross-platform aliases
# OS-specific aliases live in os.darwin/40-aliases.zsh and os.linux/40-aliases.zsh

# Navigation
alias ..="cd .."
alias ...="cd ../.."
alias ....="cd ../../.."

# eza
alias ls="eza -G --classify=auto --color=auto --icons=auto"
alias lst="eza -GT --group-directories-first --git-ignore --classify=auto --color=auto --icons=auto"
alias la="eza -Gla --classify=auto --color=auto --icons=auto"
alias lat="eza -GTa --classify=auto --color=auto --icons=auto"

# Tools
alias vim="nvim"
alias lg="lazygit"
alias cat="bat --paging=never"
alias find="fd"

# Dotfiles
alias zrc="vim ~/dotfiles/zsh/.zshrc"
alias orc="source ~/.zshrc"

# Git
alias gs="git status --short"
alias gl="git log --graph --all --pretty=format:'%C(magenta)%h %C(white) %an  %ar%C(auto)  %D%n%s%n'"

# Public IP
alias myip="curl -s ifconfig.me"

# System
alias ports="lsof -i -P -n | grep LISTEN"
alias wx="curl 'wttr.in/?M'"

[ -f "$HOME/esp/esp-idf/export.sh" ] && alias get_idf='. $HOME/esp/esp-idf/export.sh'

alias python=python3

# stm32 uart, ctrl-t escape since kitty owns ctrl-a, first port wins on linux and macos
stmterm() {
  local port=( /dev/ttyACM*(N) /dev/cu.usbmodem*(N) )
  (( $#port )) || { echo "no st-link serial port"; return 1; }
  picocom -e t -b "${1:-115200}" "$port[1]"
}
