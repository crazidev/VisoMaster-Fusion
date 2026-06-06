#!/bin/bash

# Define relative paths
UI_FILE="app/ui/core/MainWindow.ui"
PY_FILE="app/ui/core/main_window.py"
QRC_FILE="app/ui/core/media.qrc"
RCC_PY_FILE="app/ui/core/media_rc.py"

# Run PySide6 commands
pyside6-uic "$UI_FILE" -o "$PY_FILE"
pyside6-rcc "$QRC_FILE" -o "$RCC_PY_FILE"

# Process the file to fix imports
tempFile="${PY_FILE}.tmp"
awk -v search="import media_rc" -v replace="from app.ui.core import media_rc" \
    '{ if ($0 == search) print replace; else print $0 }' "$PY_FILE" > "$tempFile"

# Replace the original file with the temporary file
mv "$tempFile" "$PY_FILE"

echo "Replacement complete."
