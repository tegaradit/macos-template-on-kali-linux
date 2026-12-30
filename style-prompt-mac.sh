#!/usr/bin/env bash
set -euo pipefail

# Clean macOS-style single-line shell prompt using '>' (for zsh & bash)
# Replaces Kali's 2-line box-drawing prompt safely and reversibly.

VARIANT="folder"   # folder: "liquid-glass > " | user: "superxeon liquid-glass > "
RESTORE=0

for arg in "$@"; do
  case "$arg" in
    --minimal|--folder) VARIANT="folder" ;;
    --with-user) VARIANT="user" ;;
    --restore) RESTORE=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./style-prompt-mac.sh [OPTIONS]

Options:
  --minimal     Prompt super clean:  ~ >   atau   folder (main) >   (default)
  --with-user   Sertakan username:   superxeon ~ >
  --restore     Kembalikan ke prompt bawaan Kali Linux
  -h, --help    Tampilkan bantuan ini
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      exit 1
      ;;
  esac
done

BACKUP_DIR="$HOME/.config/liquid-glass-backup"
mkdir -p "$BACKUP_DIR"

strip_block() {
  local file="$1"
  [ -f "$file" ] || return 0
  python3 - "$file" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()
text = re.sub(r'\n?# BEGIN MACOS PROMPT.*?# END MACOS PROMPT\n?', '\n', text, flags=re.S)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text.rstrip() + '\n')
PY
}

if [ "$RESTORE" -eq 1 ]; then
  strip_block "$HOME/.zshrc"
  strip_block "$HOME/.bashrc"
  echo "Selesai! Prompt bawaan Kali sudah dikembalikan. Jalankan 'exec zsh' atau buka terminal baru."
  exit 0
fi

# 1. Configure ZSH (Kali default)
if [ -f "$HOME/.zshrc" ] || command -v zsh >/dev/null 2>&1; then
  [ -f "$HOME/.zshrc" ] && cp -a "$HOME/.zshrc" "$BACKUP_DIR/zshrc.bak"
  touch "$HOME/.zshrc"
  strip_block "$HOME/.zshrc"

  if [ "$VARIANT" = "user" ]; then
    ZSH_PROMPT_EXPR='%F{250}%n%f %B%F{255}%1~%f%b${_LG_GIT} %(?.%B%F{75}>%f%b.%B%F{203}>%f%b) '
  else
    ZSH_PROMPT_EXPR='%B%F{255}%1~%f%b${_LG_GIT} %(?.%B%F{75}>%f%b.%B%F{203}>%f%b) '
  fi

  cat >> "$HOME/.zshrc" <<EOF

# BEGIN MACOS PROMPT
# Clean single-line macOS-style prompt (replaces Kali 2-line prompt)
NEWLINE_BEFORE_PROMPT=no
setopt PROMPT_SUBST

_lg_git_info() {
  local b
  b=\$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null) || return
  [[ -n "\$b" ]] && printf ' %%F{244}(%s)%%f' "\$b"
}

_lg_set_prompt() {
  _LG_GIT="\$(_lg_git_info)"
  PROMPT='${ZSH_PROMPT_EXPR}'
  RPROMPT=''
}

autoload -Uz add-zsh-hook
add-zsh-hook -d precmd _lg_set_prompt 2>/dev/null || true
add-zsh-hook precmd _lg_set_prompt
_lg_set_prompt
# END MACOS PROMPT
EOF
  echo "  -> ZSH (~/.zshrc) diperbarui."
fi

# 2. Configure BASH (optional fallback)
if [ -f "$HOME/.bashrc" ]; then
  cp -a "$HOME/.bashrc" "$BACKUP_DIR/bashrc.bak"
  strip_block "$HOME/.bashrc"

  if [ "$VARIANT" = "user" ]; then
    BASH_PREFIX='\[\e[38;5;250m\]\u\[\e[0m\] \[\e[1;37m\]\W\[\e[0m\]'
  else
    BASH_PREFIX='\[\e[1;37m\]\W\[\e[0m\]'
  fi

  cat >> "$HOME/.bashrc" <<EOF

# BEGIN MACOS PROMPT
_lg_bash_git() {
  local b
  b=\$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null) || return
  [ -n "\$b" ] && printf ' (%s)' "\$b"
}
PS1='${BASH_PREFIX}\[\e[38;5;244m\]\$(_lg_bash_git)\[\e[0m\] \[\e[1;38;5;75m\]>\[\e[0m\] '
# END MACOS PROMPT
EOF
  echo "  -> BASH (~/.bashrc) diperbarui."
fi

cat <<EOF

Selesai! Style prompt ala macOS dengan '>' sudah dipasang.
Contoh tampilan:
  ~ >
  liquid-glass (main) >

Jalankan perintah ini untuk langsung melihat hasilnya di terminal sekarang:
  exec zsh

Untuk kembali ke prompt Kali kapan saja:
  bash ~/Projects/liquid-glass/style-prompt-mac.sh --restore
EOF
