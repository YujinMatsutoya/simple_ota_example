# Source this from a bash script to get idf.py, esptool and the ESP-IDF Python on PATH.
# The ESP-IDF activation script refuses to be sourced from inside another script (it checks $0
# and exits), so use its -e mode, which prints the environment as KEY=value lines, and export
# those instead. Override IDF_ACTIVATE for a different ESP-IDF install.
IDF_ACTIVATE="${IDF_ACTIVATE:-$HOME/.espressif/tools/activate_idf_v6.1.sh}"
if [ ! -x "$IDF_ACTIVATE" ]; then
    echo "ESP-IDF activation script not found: $IDF_ACTIVATE (set IDF_ACTIVATE)" >&2
    exit 1
fi

while IFS='=' read -r key value; do
    case "$key" in
        PATH) export PATH="$value:$PATH" ;;   # ESP-IDF tool dirs only; keep the system PATH after them
        SYSTEM_PATH | "") ;;
        *) export "$key=$value" ;;
    esac
done < <("$IDF_ACTIVATE" -e)
