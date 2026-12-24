# NOTE: make sure this is set before oh-my-zsh is loaded
# If omitted, or empty, HISTSIZE is assumed to be 1 which makes for an unergonomic history experience
export HISTSIZE=1000000
export SAVEHIST=1000000

export DO_NOT_TRACK=1
export FZF_DEFAULT_OPTS="--reverse --height=20% --multi"
export FZF_CTRL_T_OPTS="--preview 'cat {}'"
if type rg &> /dev/null; then
  export FZF_DEFAULT_COMMAND='rg --files'
fi

# vi bindings
bindkey -v
set -o vi

# automatically link any plugins named in to OMZ
for plugin in zsh-autocomplete zsh-autosuggestions; do
  if [[ ! -h ~/.oh-my-zsh/custom/plugins/$plugin ]] ; then
    ln -sfn ~/code/dotfiles/zsh/plugins/$plugin ~/.oh-my-zsh/custom/plugins/$plugin
  fi
done

# NOTE: plugins need to load before OMZ
plugins=(
  git
  macos
  ruby
  golang
  colored-man-pages
  kubectl
  fzf               # https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/fzf
  #zsh-autocomplete  # https://github.com/marlonrichert/zsh-autocomplete - this is crashy
  zsh-autosuggestions # https://github.com/zsh-users/zsh-autosuggestions/blob/master/INSTALL.md#oh-my-zsh
)

# fix git prompt status: https://github.com/ohmyzsh/ohmyzsh/issues/12328#issuecomment-2042968705
zstyle ':omz:alpha:lib:git' async-prompt no

CUSTOM_ZSH_DOTFILES_REL_DIR=code/github.com/byxorna/dotfiles

if [[ -r ~/.oh-my-zsh ]] ; then
  export ZSH="$HOME/.oh-my-zsh"
  source $ZSH/oh-my-zsh.sh
else
  # setup oh-my-zsh if missing
  echo -n "oh-my-zsh is not setup yet. do you want to install it? y/n " >&2
  read install
  if [[ $install == y ]] ; then
    sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" <&-
    # the installer is bossy and overwrites our local config, so ensure
    echo -n "linking .zshrc to ~/code/dotfiles/zshrc"
    ln -sfn ~/$CUSTOM_ZSH_DOTFILES_REL_DIR/zshrc ~/.zshrc
    source ~/.zshrc
  fi
fi

for f in zsh/themes/byxorna.zsh-theme ; do
  if [[ -r ~/$CUSTOM_ZSH_DOTFILES_REL_DIR/$f ]] ; then
    source $HOME/$CUSTOM_ZSH_DOTFILES_REL_DIR/$f
  fi
done
## vi bindings
#bindkey -v
#set -o vi
## reverse history search
# disabled 20210414 when enabling fzf
#bindkey "^R" history-incremental-search-backward
# NOTE: fzf plugin enables the following controls:
# - ctrl-r: replace reverse history search
# - ctrl-t: find files, insert file at cursor
# - alt-c: ??


umask 0022

if [[ $(uname) == Darwin ]] ; then
  [[ -r ~/.profile-osx ]] && source ~/.profile-osx
  [[ -r ~/.bashrc-ddog ]] && source ~/.bashrc-ddog
  md5sum(){
    /sbin/md5 "$@"
  }
fi

# Appends every command to the history file once it is executed
setopt inc_append_history

# up arrow for backwards history search
# https://unix.stackexchange.com/questions/324623/how-to-make-oh-my-zsh-history-behavior-similar-to-bashs
bindkey "$terminfo[kcuu1]" up-history
bindkey "$terminfo[kcud1]" down-history

# ctrl-x triggers codex ai completion on cursor, prefixes with zsh shebang
bindkey '^X' create_completion

[[ -f ~/.aliases ]] && source ~/.aliases

# hook up ctrl-p on the line to launch vim's C-p binding (currently Ag)
# make sure this runs after aliases are configured, so we use nvim if present
# https://www.reddit.com/r/zsh/comments/2uyo2a/launch_vims_ctrlp_from_zsh/
ctrlp() {
  </dev/tty vim -c Ag
}

zle -N ctrlp
# ctrl-p will launch ctrlp() function
bindkey "^p" ctrlp

# ctrl-t looks for files in current directory with fzf
# ctrl-r reverse history searches


webkit-timestamp-ago() {
  # https://timothycomeau.com/writing/chrome-history
  # processes a strange chrome timestamp into a relative
  # string that shows like 2d or 58s or 24m
  tnow="$(date +%s)"
  x="$(( ${1} / 1000000 - 11644473600))"
  dur=$((tnow - x))
  if [[ $dur -lt 60 ]] ; then
    echo "${dur}s"
  elif [[ $dur -lt 3600 ]] ; then
    echo "$((dur/60))m"
  elif [[ $dur -lt 86400 ]] ; then
    echo "$((dur/3600)))h"
  else
    echo "$((dur/86400))d"
  fi
}

collect-browser-history(){
  sep='{::}'
  cols=$(( COLUMNS / 3 ))
  # collect all history entries from all browsers, spit em out to stdout
  # in a sorted order, so recent is last
  tnow="$(date +%s)"
  find  ~/Library/Application\ Support/Google/Chrome/ -type f -name History | while read h
  do
    #echo "loading history from $h" >&2
    # sqlite is annoying and gives IO errors unless we copy it for single access
      #"select last_visit_time, substr(title, 1, $cols), url from urls"
      #datetime(time/1e6-11644473600,'unixepoch','localtime')
    cp $h /tmp/h
    sqlite3 -readonly -separator {::} /tmp/h \
      "select last_visit_time, substr(title, 1, $cols), url from urls"

  done | sort -rn| awk -F $sep '
        {
          tnow='"$(date +%s)"'
          # record our URL, and skip if we have seen it before
          !urls[$3]++;
          raw_timestamp=$1 ;
          as_unix=(raw_timestamp / 1000000 - 11644473600) ;
          last_access="?"
          elapsed_seconds=tnow - as_unix
          if (elapsed_seconds < 60)
            last_access=int(elapsed_seconds) "s";
          else if (elapsed_seconds < 3600)
            last_access=int(elapsed_seconds/60) "m";
          else if (elapsed_seconds < 86400)
            last_access=int(elapsed_seconds/3600) "h";
          else
            last_access=int(elapsed_seconds/86400) "d";

          if (urls[$3] == 1)
            printf "%-'$cols's [%s]  \x1b[36m%s\x1b[m\n", $2, last_access, $3 ;
        }'
}

# look thru browser history with fzf with ctrl-h
browser-history(){
  collect-browser-history | fzf --ansi --multi --prompt='Search browser history > ' | sed 's#.*\(https*://\)#\1#' | xargs open
}
zle -N browser-history
bindkey "^h" browser-history

# ctrl-b will open bookmarks in fzf
_bookmarks-fzf () {
  emulate -L zsh
  echo
  local url
  url=$(bookmarks-fzf \
    | fzf --ansi --multi --no-hscroll --tiebreak=begin --prompt='Search bookmarks > ' \
    | awk 'BEGIN { FS = "\t" } { print $2 }')
  if [[ -n "$url" ]]; then
    echo "$url" > /dev/tty
    echo "$url" | xargs open
  fi
  zle redisplay
}

zle -N _bookmarks-fzf
bindkey "^b" _bookmarks-fzf

# clobber the default gopath setup by gvm
export GOPATH=~/code/go

# NOTE(gabe): ssh-agent and tmux attachment lives in .profile now

# Add RVM to PATH for scripting. Make sure this is the last PATH variable change.
[[ -f ~/.rvm/scripts/rvm ]] && . ~/.rvm/scripts/rvm
command -v rvm &>/dev/null && export PATH="$PATH:$HOME/.rvm/bin"

# emulate bash's help command
function help(){
    bash -c "help $@"
}

if [ -e ~/.nix-profile/etc/profile.d/nix.sh ]; then . ~/.nix-profile/etc/profile.d/nix.sh; fi # added by Nix installer

if [[ -d "$HOME/.volta" ]]; then
  export VOLTA_HOME="$HOME/.volta"
  export PATH="$PATH:$VOLTA_HOME/bin"
fi

################################################################################
# This block was injected automatically by letsgo (DO NOT REMOVE!)
################################################################################

if [[ -x /Users/gconradi/.letsgo/bin/letsgo ]]
then
    source /Users/gconradi/.letsgo/config/shell/zsh/setup.completion.zsh
fi

if command -v mise &>/dev/null
then
    eval "$(mise activate zsh)"
fi

################################################################################
# -- This block was injected automatically by letsgo (DO NOT REMOVE!)
################################################################################
