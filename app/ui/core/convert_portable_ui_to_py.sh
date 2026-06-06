#!/bin/bash

# Define relative paths
UI_FILE="app/ui/core/MainWindow.ui"
PY_FILE="app/ui/core/main_window.py"
QRC_FILE="app/ui/core/media.qrc"
RCC_PY_FILE="app/ui/core/media_rc.py"

# Find Project Root (Embedded)
find_root() {
    local dir="$PWD"
    while [ "$dir" != "/" ] && [ -n "$dir" ]; do
        if [ -f "$dir/main.py" ]; then
            echo "$dir"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

R=$(find_root)
if [ -z "$R" ]; then
    echo "ERROR: No root found."
    exit 1
fi

UIC="$R/dependencies/Python/bin/pyside6-uic"
RCC="$R/dependencies/Python/bin/pyside6-rcc"

# Run PySide6 commands
"$UIC" "$UI_FILE" -o "$PY_FILE"
"$RCC" "$QRC_FILE" -o "$RCC_PY_FILE"

# Process the file to fix imports
tempFile="${PY_FILE}.tmp"
awk -v search="import media_rc" -v replace="from app.ui.core import media_rc" \
    '{ if ($0 == search) print replace; else print $0 }' "$PY_FILE" > "$tempFile"

# Replace the original file with the temporary file
mv "$tempFile" "$PY_FILE"
