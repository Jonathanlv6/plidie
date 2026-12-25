# For the other scripts here: finds Godot, goes to the repo, and gives Godot an empty
# home in build/home, so that a test can never see or change the player's own saves.
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.." || exit 1
export HOME="$PWD/build/home"
unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
mkdir -p "$HOME/Library/Application Support"
touch build/.gdignore # Godot must not import the pictures in here.
