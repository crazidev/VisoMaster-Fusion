#!/bin/bash

# ===================================================================
#  VisoMaster Fusion Portable Launcher (Linux Version)
# ===================================================================

# --- LAUNCHER INTEGRATION (pre-check) ---
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/"
APP_PYTHON="${BASE_DIR}portable-files/python/bin/python"
GIT_DIR_PRESENT="${BASE_DIR}VisoMaster-Fusion/.git"
PORTABLE_CFG="${BASE_DIR}portable.cfg"
FFMPEG_EXTRACT_DIR="${BASE_DIR}portable-files"
FFMPEG_DIR_NAME="ffmpeg-n7.1.1-linux64-gpl-7.1"
FFMPEG_BIN_PATH="${FFMPEG_EXTRACT_DIR}/${FFMPEG_DIR_NAME}/bin"

LAUNCHER_ENABLED=""
if [ -f "$PORTABLE_CFG" ]; then
  while IFS='=' read -r key val || [ -n "$key" ]; do
    key_clean=$(echo "$key" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
    val_clean=$(echo "$val" | xargs)
    if [ "$key_clean" = "launcher_enabled" ]; then
      LAUNCHER_ENABLED="$val_clean"
    fi
  done < "$PORTABLE_CFG"
fi

if [ "$LAUNCHER_ENABLED" = "1" ]; then
  if [ -f "$APP_PYTHON" ] && [ -d "$GIT_DIR_PRESENT" ]; then
    echo "Existing installation detected. Launching VisoMaster Fusion Launcher..."
    pushd "${BASE_DIR}VisoMaster-Fusion" >/dev/null
    export PATH="${FFMPEG_BIN_PATH}:${PATH}"
    "$APP_PYTHON" -m app.ui.launcher
    ret=$?
    popd >/dev/null
    exit $ret
  fi
fi

# --- Full Setup / Command-Line Mode ---
echo "Entering Full Setup / Command-Line Mode..."
echo ""

REPO_URL="https://github.com/VisoMasterFusion/VisoMaster-Fusion.git"
REPO_NAME="VisoMaster-Fusion"
APP_DIR="${BASE_DIR}${REPO_NAME}"

# Define portable tool paths
PORTABLE_DIR="${BASE_DIR}portable-files"
PYTHON_DIR="${PORTABLE_DIR}/python"
PYTHON_EXE="${PYTHON_DIR}/bin/python"
UV_DIR="${PORTABLE_DIR}/uv"
UV_EXE="${UV_DIR}/uv-x86_64-unknown-linux-gnu/uv"
UV_CACHE_DIR="${PORTABLE_DIR}/uv-cache"

# Download URLs and temp file paths
PYTHON_EMBED_URL="https://github.com/indygreg/python-build-standalone/releases/download/20241016/cpython-3.12.7+20241016-x86_64-unknown-linux-gnu-install_only.tar.gz"
UV_URL="https://github.com/astral-sh/uv/releases/download/0.8.22/uv-x86_64-unknown-linux-gnu.tar.gz"
FFMPEG_URL="https://github.com/BtbN/FFmpeg-Builds/releases/download/7.1.1/ffmpeg-n7.1.1-linux64-gpl-7.1.tar.xz"

PYTHON_TAR="${PORTABLE_DIR}/python.tar.gz"
UV_TAR="${PORTABLE_DIR}/uv.tar.gz"
FFMPEG_TAR="${PORTABLE_DIR}/ffmpeg.tar.xz"

CONFIG_FILE="${BASE_DIR}portable.cfg"
NEEDS_INSTALL="false"

mkdir -p "$PORTABLE_DIR"

# --- Step 1: Set up Git (System Git is expected on Linux) ---
if ! command -v git >/dev/null 2>&1; then
  echo "ERROR: git is not installed on your system. Please install git and run this script again."
  read -p "Press Enter to exit..."
  exit 1
fi
GIT_EXE="git"

# --- Step 2: Determine Branch ---
BRANCH=""
if [ -f "$CONFIG_FILE" ]; then
  while IFS='=' read -r key val || [ -n "$key" ]; do
    key_clean=$(echo "$key" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
    val_clean=$(echo "$val" | xargs)
    if [ "$key_clean" = "branch" ]; then
      BRANCH="$val_clean"
    fi
  done < "$CONFIG_FILE"
fi

if [ -z "$BRANCH" ]; then
  echo "First run: Determining branch..."
  if [ "$1" = "dev" ]; then
    BRANCH="dev"
    echo "'dev' argument found. Setting branch to dev."
  else
    BRANCH="main"
    echo "No argument provided. Defaulting to main branch."
  fi
  echo "BRANCH=$BRANCH" >> "$CONFIG_FILE"
fi
echo "Using branch: $BRANCH"

# --- Step 3: Clone or update repository ---
if [ ! -d "$APP_DIR/.git" ]; then
  if [ -d "$APP_DIR" ]; then
    echo "WARNING: $APP_DIR exists but is not a git repo. Cleaning folder..."
    rm -rf "$APP_DIR"
  fi
  echo "Cloning repository on branch '$BRANCH'..."
  $GIT_EXE clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to clone repository."
    read -p "Press Enter to exit..."
    exit 1
  fi
  NEEDS_INSTALL="true"
else
  echo "Repository exists. Checking for updates..."
  unset GIT_DIR
  unset GIT_WORK_TREE

  pushd "$APP_DIR" >/dev/null
  $GIT_EXE checkout "$BRANCH"
  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to checkout branch."
    popd >/dev/null
    exit 1
  fi

  $GIT_EXE fetch
  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to fetch updates."
    popd >/dev/null
    exit 1
  fi

  LOCAL=$($GIT_EXE rev-parse HEAD)
  REMOTE=$($GIT_EXE rev-parse @{u})

  if [ "$LOCAL" != "$REMOTE" ]; then
    echo "Updates available on branch $BRANCH."
    read -p "Do you want to update? (This will discard local changes) (y/n): " choice
    if [[ "$choice" =~ ^[Yy]$ ]]; then
      echo "Resetting local repository to match remote..."
      $GIT_EXE reset --hard "origin/$BRANCH"
      if [ $? -ne 0 ]; then
        echo "ERROR: Failed to reset repository."
        popd >/dev/null
        exit 1
      fi
      echo "Repository updated."
      NEEDS_INSTALL="true"
      DOWNLOAD_RUN="false"
      popd >/dev/null
      
      if grep -q "DOWNLOAD_RUN=" "$CONFIG_FILE"; then
        sed -i 's/DOWNLOAD_RUN=.*/DOWNLOAD_RUN=false/' "$CONFIG_FILE"
      else
        echo "DOWNLOAD_RUN=false" >> "$CONFIG_FILE"
      fi
      
      # SELF-UPDATE CHECK
      self_update_check "$@"
    else
      popd >/dev/null
    fi
  else
    echo "Repository is up to date."
    popd >/dev/null
  fi
fi

# --- Step 4: Self-update check ---
self_update_check() {
  ROOT_SH="${BASE_DIR}Start_Portable.sh"
  REMOTE_URL="https://github.com/VisoMasterFusion/VisoMaster-Fusion/releases/latest/download/Start_Portable.sh"
  REMOTE_SH="$PORTABLE_DIR/Start_Portable.sh.new"

  if [ ! -f "$ROOT_SH" ]; then return; fi

  echo "Checking for launcher script updates..."
  if curl -s -L -f -o "$REMOTE_SH" "$REMOTE_URL"; then
    if ! cmp -s "$ROOT_SH" "$REMOTE_SH"; then
      echo "A new version of the launcher script Start_Portable.sh is available."
      if [ "$LAUNCHER_ENABLED" = "1" ]; then
        echo "Please restart by running Start_Portable.sh to apply the update."
        read -p "Press Enter to continue..."
        return
      fi

      read -p "Do you want to update it now? (y/n): " choice
      if [[ "$choice" =~ ^[Yy]$ ]]; then
        mv -f "$REMOTE_SH" "$ROOT_SH"
        chmod +x "$ROOT_SH"
        echo "Update complete. Relaunching..."
        exec "$ROOT_SH" "$@"
      fi
    else
      rm -f "$REMOTE_SH"
    fi
  else
    echo "WARNING: Could not download latest Start_Portable.sh. Skipping self-update."
    rm -f "$REMOTE_SH"
  fi
}

self_update_check "$@"

# --- Step 5: Install Python, UV ---
install_dependency() {
  NAME="$1"
  CHECK_FILE="$2"
  URL="$3"
  ARCHIVE_FILE="$4"
  EXTRACT_DIR="$5"

  if [ -f "$CHECK_FILE" ] || [ -d "$CHECK_FILE" ]; then
    echo "$NAME already installed."
    return
  fi

  echo "Installing $NAME..."
  echo "Downloading $NAME..."
  if command -v curl >/dev/null 2>&1; then
    curl -L -o "$ARCHIVE_FILE" "$URL"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$ARCHIVE_FILE" "$URL"
  else
    echo "ERROR: Neither curl nor wget is installed. Please install one and try again."
    read -p "Press Enter to exit..."
    exit 1
  fi

  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to download $NAME."
    read -p "Press Enter to exit..."
    exit 1
  fi

  echo "Extracting $NAME..."
  mkdir -p "$EXTRACT_DIR"
  if [[ "$ARCHIVE_FILE" == *.tar.gz ]]; then
    tar -xzf "$ARCHIVE_FILE" -C "$EXTRACT_DIR"
  elif [[ "$ARCHIVE_FILE" == *.tar.xz ]]; then
    tar -xJf "$ARCHIVE_FILE" -C "$EXTRACT_DIR"
  elif [[ "$ARCHIVE_FILE" == *.zip ]]; then
    if command -v unzip >/dev/null 2>&1; then
      unzip -o -q "$ARCHIVE_FILE" -d "$EXTRACT_DIR"
    else
      python3 -c "import zipfile; zipfile.ZipFile('$ARCHIVE_FILE').extractall('$EXTRACT_DIR')"
    fi
  fi

  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to extract $NAME."
    rm -f "$ARCHIVE_FILE"
    read -p "Press Enter to exit..."
    exit 1
  fi
  rm -f "$ARCHIVE_FILE"
}

install_python() {
  if [ -f "$PYTHON_EXE" ]; then
    echo "Python already installed."
    return
  fi

  echo "Installing portable Python..."
  echo "Downloading Python..."
  if command -v curl >/dev/null 2>&1; then
    curl -L -o "$PYTHON_TAR" "$PYTHON_EMBED_URL"
  else
    wget -O "$PYTHON_TAR" "$PYTHON_EMBED_URL"
  fi

  if [ $? -ne 0 ]; then
    echo "ERROR: Failed to download Python."
    read -p "Press Enter to exit..."
    exit 1
  fi

  echo "Extracting Python..."
  TEMP_EXTRACT="${PORTABLE_DIR}/python_temp_extract"
  mkdir -p "$TEMP_EXTRACT"
  tar -xzf "$PYTHON_TAR" -C "$TEMP_EXTRACT"
  mv "$TEMP_EXTRACT/python" "$PYTHON_DIR"
  rm -rf "$TEMP_EXTRACT"
  rm -f "$PYTHON_TAR"

  chmod -R +x "${PYTHON_DIR}/bin"
}

if [ ! -f "$PYTHON_EXE" ]; then
  install_python
  NEEDS_INSTALL="true"
fi

install_dependency "UV" "$UV_EXE" "$UV_URL" "$UV_TAR" "$UV_DIR"
chmod +x "$UV_EXE"

# --- Ensure dependencies reinstall on fresh setup ---
if [ "$NEEDS_INSTALL" = "false" ]; then
  if [ ! -d "${PYTHON_DIR}/lib/python3.12/site-packages/PySide6" ] && [ ! -d "${PYTHON_DIR}/lib/python3.12/site-packages/pyside6" ]; then
    echo "Fresh Python environment detected - forcing dependency install..."
    NEEDS_INSTALL="true"
  fi
fi

# --- Step 6: Install dependencies ---
REQUIREMENTS="${APP_DIR}/requirements_cu13.txt"
if [ "$NEEDS_INSTALL" = "true" ]; then
  echo "Installing dependencies..."
  pushd "$APP_DIR" >/dev/null
  "$UV_EXE" pip install -r "$REQUIREMENTS" --python "$APP_PYTHON"
  if [ $? -ne 0 ]; then
    echo "ERROR: Dependency installation failed."
    read -p "Press Enter to exit..."
    exit 1
  fi
  echo "Cleaning up package cache..."
  "$UV_EXE" cache clean
  popd >/dev/null
fi

# --- Step 7: Install FFmpeg ---
install_dependency "FFmpeg" "${FFMPEG_BIN_PATH}/ffmpeg" "$FFMPEG_URL" "$FFMPEG_TAR" "$FFMPEG_EXTRACT_DIR"
chmod +x "${FFMPEG_BIN_PATH}/ffmpeg" "${FFMPEG_BIN_PATH}/ffprobe"

# --- Step 8: Download models ---
DOWNLOAD_RUN="false"
if [ -f "$CONFIG_FILE" ]; then
  while IFS='=' read -r key val || [ -n "$key" ]; do
    key_clean=$(echo "$key" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
    val_clean=$(echo "$val" | xargs)
    if [ "$key_clean" = "download_run" ]; then
      DOWNLOAD_RUN="$val_clean"
    fi
  done < "$CONFIG_FILE"
fi

if [ "$NEEDS_INSTALL" = "true" ]; then
  DOWNLOAD_RUN="false"
fi

if [ "$DOWNLOAD_RUN" = "false" ]; then
  echo "Running model downloader next. If you already downloaded the models, copy them now to the VisoMaster-Fusion/model_assets directory and then press Enter to avoid re-download."
  read -p "Press Enter to continue..."
  echo "Running model downloader..."
  pushd "$APP_DIR" >/dev/null
  "$APP_PYTHON" "download_models.py"
  if [ $? -eq 0 ]; then
    if grep -q "DOWNLOAD_RUN=" "$CONFIG_FILE"; then
      sed -i 's/DOWNLOAD_RUN=.*/DOWNLOAD_RUN=true/' "$CONFIG_FILE"
    else
      echo "DOWNLOAD_RUN=true" >> "$CONFIG_FILE"
    fi
  fi
  popd >/dev/null
fi

# --- Ensure LAUNCHER_ENABLED key exists ---
FOUND_KEY="false"
if [ -f "$CONFIG_FILE" ]; then
  if grep -q "LAUNCHER_ENABLED" "$CONFIG_FILE"; then
    FOUND_KEY="true"
  fi
fi

if [ "$FOUND_KEY" = "false" ]; then
  echo ""
  echo "Setting LAUNCHER_ENABLED=1 in portable.cfg..."
  echo "LAUNCHER_ENABLED=1" >> "$CONFIG_FILE"
  LAUNCHER_ENABLED="1"
fi

# --- Step 9: Run main application ---
if [ "$LAUNCHER_ENABLED" = "1" ]; then
  export PATH="${FFMPEG_BIN_PATH}:${PATH}"
  "$APP_PYTHON" -m app.ui.launcher
  exit $?
else
  echo ""
  echo "Starting main.py..."
  echo "========================================"
  pushd "$APP_DIR" >/dev/null
  export PYTHONPATH="$APP_DIR"
  export PATH="${FFMPEG_BIN_PATH}:${PATH}"
  "$APP_PYTHON" "main.py"
  popd >/dev/null

  echo ""
  echo "Application closed. Press Enter to exit..."
  read -p ""
  exit 0
fi
