# Prompt colours from the current Caelestia scheme. Caelestia rewrites the file
# below whenever the scheme changes (template: ~/.config/caelestia/themes/prompt.sh),
# and it is read again before every prompt, so open shells follow along.
_PROMPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

_load_prompt_colours() {
    local file="$HOME/.local/state/caelestia/theme/prompt.sh"
    [[ -r $file ]] || file="$_PROMPT_DIR/pastel.sh"
    source "$file"
}

_load_prompt_colours

# Add it once, even if ~/.bashrc is sourced again
if [[ " ${PROMPT_COMMAND[*]} " != *" _load_prompt_colours "* ]]; then
    PROMPT_COMMAND+=(_load_prompt_colours)
fi

# Caelestia recolours the terminals that are open when the scheme changes, but a
# new one starts with foot's default palette, so apply the current colours here.
# tmux panes use the colours of the terminal around them and don't need this.
if [[ $- == *i* && -t 1 && -z $TMUX && $TERM != linux ]]; then
    cat "$HOME/.local/state/caelestia/sequences.txt" 2>/dev/null
fi
