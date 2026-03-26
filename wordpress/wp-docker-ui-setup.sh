#!/bin/bash

# ─────────────────────────────────────────────
#  WordPress Docker Project Setup
#  Creates a WordPress + MySQL + PHPMyAdmin
#  Docker environment with randomised ports
# ─────────────────────────────────────────────

# Colours
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

clear
echo -e "${BOLD}${BLUE}"
echo "╔══════════════════════════════════════════╗"
echo "║      WordPress Docker Project Setup      ║"
echo "╚══════════════════════════════════════════╝"
echo -e "${NC}"

# ─── Helper: check required tools ─────────────
check_dependencies() {
  local missing=()
  for cmd in curl tar docker openssl awk; do
    command -v "$cmd" &>/dev/null || missing+=("$cmd")
  done
  if [ ${#missing[@]} -gt 0 ]; then
    echo -e "${RED}✗ Missing required tools: ${missing[*]}${NC}"
    echo "  Please install them and re-run the script."
    exit 1
  fi
  echo -e "${GREEN}✔ All dependencies found.${NC}\n"
}

# ─── Helper: generate a random port (1000-9999) ───
#  Uses awk for compatibility across macOS and Linux (no shuf needed)
random_port() {
  awk 'BEGIN { srand(); print int(rand() * 8999) + 1000 }'
}

# ─── Helper: check if a port is in use on the host ──
port_in_use() {
  local port=$1
  # Try lsof first (macOS + Linux), fall back to ss (Linux only)
  if command -v lsof &>/dev/null; then
    lsof -iTCP:"$port" -sTCP:LISTEN &>/dev/null 2>&1
  elif command -v ss &>/dev/null; then
    ss -tuln 2>/dev/null | grep -q ":${port} "
  else
    return 1  # Can't check — assume free
  fi
}

# ─── Helper: get a random port that isn't already bound ──
random_free_port() {
  local port
  local attempts=0
  while true; do
    port=$(random_port)
    if ! port_in_use "$port"; then
      echo "$port"
      return
    fi
    (( attempts++ ))
    if (( attempts > 50 )); then
      echo -e "${RED}✗ Could not find a free port after 50 attempts.${NC}" >&2
      exit 1
    fi
  done
}

# ─── Check deps ───────────────────────────────
check_dependencies

# ─── Prompt: project name ─────────────────────
while true; do
  read -rp "$(echo -e ${CYAN})Enter project name (e.g. wordpress.demo.io): $(echo -e ${NC})" PROJECT_NAME
  PROJECT_NAME=$(echo "$PROJECT_NAME" | xargs)   # trim whitespace
  if [[ -n "$PROJECT_NAME" ]]; then
    break
  fi
  echo -e "${YELLOW}⚠  Project name cannot be empty. Try again.${NC}"
done

# Derive a filesystem/Docker-safe name (dots → hyphens, lowercase)
SAFE_NAME=$(echo "$PROJECT_NAME" | tr '.' '-' | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9-' '-')
SAFE_NAME="${SAFE_NAME%-}"   # strip trailing hyphen if any

# ─── Prompt: install location ─────────────────
#  Try to open a native folder-picker dialog, fall back to typed input.

# ─── Detect OS / environment ─────────────────
detect_os() {
  if [[ "$OSTYPE" == "darwin"* ]]; then
    echo "macos"
  elif [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" ]]; then
    echo "windows_bash"   # Git Bash or Cygwin on Windows
  elif grep -qi "microsoft\|wsl" /proc/version 2>/dev/null; then
    echo "wsl"            # Windows Subsystem for Linux
  else
    echo "linux"
  fi
}
OS_TYPE=$(detect_os)

pick_folder_gui() {
  local chosen=""

  case "$OS_TYPE" in

    macos)
      # ── macOS: native Finder "Choose Folder" dialog ─────────
      chosen=$(osascript         -e 'tell application "Finder"'         -e '  activate'         -e '  set _folder to choose folder with prompt "Select install location for your WordPress project"'         -e '  set _path to POSIX path of _folder'         -e 'end tell'         -e '_path' 2>/dev/null)
      ;;

    windows_bash)
      # ── Git Bash / Cygwin: PowerShell FolderBrowserDialog ───
      local raw
      raw=$(powershell.exe -NoProfile -Command "
        Add-Type -AssemblyName System.Windows.Forms
        \$d = New-Object System.Windows.Forms.FolderBrowserDialog
        \$d.Description = 'Select install location for your WordPress project'
        \$d.RootFolder  = 'MyComputer'
        \$d.ShowNewFolderButton = \$true
        \$null = \$d.ShowDialog()
        \$d.SelectedPath
      " 2>/dev/null | tr -d '
')
      # Convert Windows path (C:oo) → Unix path (/c/foo) via cygpath
      if [[ -n "$raw" ]]; then
        chosen=$(cygpath -u "$raw" 2>/dev/null || echo "$raw")
      fi
      ;;

    wsl)
      # ── WSL: PowerShell dialog, then convert path via wslpath ─
      local raw
      raw=$(powershell.exe -NoProfile -Command "
        Add-Type -AssemblyName System.Windows.Forms
        \$d = New-Object System.Windows.Forms.FolderBrowserDialog
        \$d.Description = 'Select install location for your WordPress project'
        \$d.RootFolder  = 'MyComputer'
        \$d.ShowNewFolderButton = \$true
        \$null = \$d.ShowDialog()
        \$d.SelectedPath
      " 2>/dev/null | tr -d '
')
      if [[ -n "$raw" ]]; then
        chosen=$(wslpath -u "$raw" 2>/dev/null || echo "$raw")
      fi
      ;;

    linux)
      # ── Linux: try zenity (GTK/GNOME) → kdialog (KDE) → yad ─
      if command -v zenity &>/dev/null; then
        chosen=$(zenity --file-selection --directory           --title="Select install location"           --filename="$HOME/" 2>/dev/null)
      elif command -v kdialog &>/dev/null; then
        chosen=$(kdialog --getexistingdirectory "$HOME"           --title "Select install location" 2>/dev/null)
      elif command -v yad &>/dev/null; then
        chosen=$(yad --file --directory           --title="Select install location"           --filename="$HOME/" 2>/dev/null)
      fi
      ;;
  esac

  echo "${chosen%/}"   # strip any trailing slash
}

# ─── Check if a GUI picker is available ───────
gui_available() {
  case "$OS_TYPE" in
    macos)         return 0 ;;   # osascript always present on macOS
    windows_bash)  command -v powershell.exe &>/dev/null && return 0 ;;
    wsl)           command -v powershell.exe &>/dev/null && return 0 ;;
    linux)         command -v zenity &>/dev/null ||                    command -v kdialog &>/dev/null ||                    command -v yad &>/dev/null && return 0 ;;
  esac
  return 1
}

echo ""
echo -e "${CYAN}Where would you like to install the project?${NC}"
echo -e "  Detected environment: ${BOLD}${OS_TYPE}${NC}"
echo ""

GUI_AVAILABLE=false
gui_available && GUI_AVAILABLE=true

if $GUI_AVAILABLE; then
  case "$OS_TYPE" in
    macos)
      echo -e "  Press ${BOLD}[Enter]${NC} to open a ${BOLD}Finder${NC} folder picker, or type a path manually." ;;
    windows_bash|wsl)
      echo -e "  Press ${BOLD}[Enter]${NC} to open a ${BOLD}Windows Explorer${NC} folder picker, or type a path manually." ;;
    linux)
      echo -e "  Press ${BOLD}[Enter]${NC} to open a folder picker, or type a path manually." ;;
  esac
else
  echo -e "  No GUI picker detected — enter path below, or leave blank for current dir."
  echo -e "  ${YELLOW}Linux tip:${NC} install ${BOLD}zenity${NC} for a GUI picker: sudo apt install zenity"
fi
echo ""

while true; do
  if $GUI_AVAILABLE; then
    read -rp "$(echo -e ${CYAN})Install path [Enter = open folder picker]: $(echo -e ${NC})" INSTALL_PATH
  else
    read -rp "$(echo -e ${CYAN})Install path [current dir]: $(echo -e ${NC})" INSTALL_PATH
  fi

  INSTALL_PATH=$(echo "$INSTALL_PATH" | xargs)   # trim whitespace

  # ── Open GUI picker if input is blank and picker is available ──
  if [[ -z "$INSTALL_PATH" ]] && $GUI_AVAILABLE; then
    echo -e "  ${BLUE}Opening folder picker...${NC}"
    INSTALL_PATH=$(pick_folder_gui)

    if [[ -z "$INSTALL_PATH" ]]; then
      echo -e "${YELLOW}⚠  No folder selected. Type a path or try again.${NC}"
      continue
    fi

    echo -e "  ${GREEN}✔ Selected:${NC} ${INSTALL_PATH}"
    break
  fi

  # ── Blank + no GUI = use current directory ──────────────────
  if [[ -z "$INSTALL_PATH" ]]; then
    INSTALL_PATH="$(pwd)"
    break
  fi

  # Expand ~ manually
  INSTALL_PATH="${INSTALL_PATH/#\~/$HOME}"

  # Must be an absolute path
  if [[ "$INSTALL_PATH" != /* ]]; then
    echo -e "${YELLOW}⚠  Please enter an absolute path (starting with / or ~).${NC}"
    continue
  fi

  # Offer to create it if it does not exist yet
  if [[ ! -d "$INSTALL_PATH" ]]; then
    echo -e "${YELLOW}⚠  Path does not exist: ${INSTALL_PATH}${NC}"
    read -rp "Create it? [y/N]: " CREATE_DIR
    if [[ "$CREATE_DIR" =~ ^[Yy]$ ]]; then
      mkdir -p "$INSTALL_PATH" || { echo -e "${RED}✗ Could not create directory. Check permissions.${NC}"; continue; }
      echo -e "${GREEN}✔ Created: ${INSTALL_PATH}${NC}"
      break
    else
      echo "  Enter a different path."
      continue
    fi
  fi

  break
done

PROJECT_DIR="${INSTALL_PATH%/}/${SAFE_NAME}"
echo -e "\n  ${BOLD}Project will be created at:${NC} ${PROJECT_DIR}\n"

# ─── Create project directory ─────────────────
if [ -d "$PROJECT_DIR" ]; then
  echo -e "${YELLOW}⚠  Directory already exists: '${PROJECT_DIR}'${NC}"
  read -rp "Continue into it anyway? [y/N]: " OVERWRITE
  [[ "$OVERWRITE" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 1; }
fi

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR" || exit 1

# ─── Download WordPress ───────────────────────
echo -e "\n${BLUE}⬇  Downloading latest WordPress...${NC}"
if curl -fsSL --progress-bar -o wordpress.tar.gz "https://wordpress.org/latest.tar.gz"; then
  echo -e "${GREEN}✔ Download complete.${NC}"
else
  echo -e "${RED}✗ Download failed. Check your internet connection.${NC}"
  exit 1
fi

echo -e "${BLUE}📦 Extracting WordPress...${NC}"
tar -xzf wordpress.tar.gz
rm -f wordpress.tar.gz

# Rename extracted 'wordpress' folder to 'src' for clarity
mv -f wordpress src
echo -e "${GREEN}✔ WordPress extracted to ./${SAFE_NAME}/src/${NC}"

# ─── Generate randomised ports ────────────────
echo -e "\n${BLUE}🎲 Allocating random ports...${NC}"

WP_PORT=$(random_free_port)

PMA_PORT=$(random_free_port)
while [ "$PMA_PORT" -eq "$WP_PORT" ]; do
  PMA_PORT=$(random_free_port)
done

echo -e "   WordPress   → ${BOLD}http://localhost:${WP_PORT}${NC}"
echo -e "   PHPMyAdmin  → ${BOLD}http://localhost:${PMA_PORT}${NC}"
echo -e "   MySQL       → internal only (no host port exposed)\n"

# ─── Generate secure credentials ──────────────
DB_NAME="${SAFE_NAME//-/_}_db"
DB_USER="${SAFE_NAME//-/_}_user"
DB_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 20)
DB_ROOT_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 20)

# ─── Write docker-compose.yml ─────────────────
cat > docker-compose.yml <<DOCKER
# ════════════════════════════════════════════════════════════
#  Docker Compose — ${PROJECT_NAME}
#  Generated by wp-docker-setup.sh
#  WordPress  : http://localhost:${WP_PORT}
#  PHPMyAdmin : http://localhost:${PMA_PORT}
#  MySQL      : internal only
# ════════════════════════════════════════════════════════════

services:

  # ── MySQL ────────────────────────────────────────────────
  db:
    image: mysql:latest
    container_name: ${SAFE_NAME}_mysql
    restart: unless-stopped
    environment:
      MYSQL_DATABASE: ${DB_NAME}
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD: ${DB_PASSWORD}
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
    volumes:
      - db_data:/var/lib/mysql
    networks:
      - wp_network
    # MySQL is NOT exposed to the host — containers communicate internally.
    # This keeps the stack secure when running multiple projects.
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "-u", "root", "-p${DB_ROOT_PASSWORD}"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ── WordPress (PHP + Apache bundled) ─────────────────────
  wordpress:
    image: wordpress:latest          # Ships with PHP 8.x + Apache
    container_name: ${SAFE_NAME}_wordpress
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    ports:
      - "${WP_PORT}:80"             # Randomised host port → container port 80
    environment:
      WORDPRESS_DB_HOST: db:3306
      WORDPRESS_DB_NAME: ${DB_NAME}
      WORDPRESS_DB_USER: ${DB_USER}
      WORDPRESS_DB_PASSWORD: ${DB_PASSWORD}
      WORDPRESS_TABLE_PREFIX: wp_
    volumes:
      - ./src:/var/www/html         # Local WordPress src folder mounted into container
      - wp_uploads:/var/www/html/wp-content/uploads
    networks:
      - wp_network

  # ── PHPMyAdmin ───────────────────────────────────────────
  phpmyadmin:
    image: phpmyadmin:latest
    container_name: ${SAFE_NAME}_phpmyadmin
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    ports:
      - "${PMA_PORT}:80"            # Randomised host port → container port 80
    environment:
      PMA_HOST: db
      PMA_PORT: 3306
      PMA_USER: root
      PMA_PASSWORD: ${DB_ROOT_PASSWORD}
      UPLOAD_LIMIT: 128M
    networks:
      - wp_network

# ── Named volumes ─────────────────────────────────────────
volumes:
  db_data:
    name: ${SAFE_NAME}_db_data
  wp_uploads:
    name: ${SAFE_NAME}_wp_uploads

# ── Network ───────────────────────────────────────────────
networks:
  wp_network:
    name: ${SAFE_NAME}_network
    driver: bridge
DOCKER

echo -e "${GREEN}✔ docker-compose.yml created.${NC}"

# ─── Write .env file ──────────────────────────
cat > .env <<ENV
# ${PROJECT_NAME} — environment variables
PROJECT_NAME=${PROJECT_NAME}
SAFE_NAME=${SAFE_NAME}

DB_NAME=${DB_NAME}
DB_USER=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
DB_ROOT_PASSWORD=${DB_ROOT_PASSWORD}

WP_PORT=${WP_PORT}
PMA_PORT=${PMA_PORT}
ENV

echo -e "${GREEN}✔ .env file created (keep this safe — contains your DB passwords).${NC}"

# ─── Write a handy README ─────────────────────
cat > README.md <<README
# ${PROJECT_NAME}

Generated by wp-docker-setup.sh

## Quick Start

\`\`\`bash
docker compose up -d
\`\`\`

## URLs

| Service     | URL                              |
|-------------|----------------------------------|
| WordPress   | http://localhost:${WP_PORT}      |
| PHPMyAdmin  | http://localhost:${PMA_PORT}     |

## Database Credentials

| Field         | Value          |
|---------------|----------------|
| Database      | ${DB_NAME}     |
| Username      | ${DB_USER}     |
| Password      | ${DB_PASSWORD} |
| Root Password | ${DB_ROOT_PASSWORD} |

## Useful Commands

\`\`\`bash
docker compose up -d        # Start all containers
docker compose down         # Stop all containers
docker compose down -v      # Stop and delete volumes (⚠ destroys DB data)
docker compose logs -f      # Follow logs
docker compose ps           # Check container status
\`\`\`
README

echo -e "${GREEN}✔ README.md created.${NC}"

# ─── Summary ──────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}════════════════════════════════════════════${NC}"
echo -e "${BOLD}${GREEN}  ✅  Project ready: ${PROJECT_NAME}${NC}"
echo -e "${BOLD}${GREEN}════════════════════════════════════════════${NC}"
echo ""
echo -e "  ${BOLD}Directory   :${NC} ${PROJECT_DIR}
  ${BOLD}Platform    :${NC} ${OS_TYPE}"
echo -e "  ${BOLD}WordPress   :${NC} http://localhost:${WP_PORT}"
echo -e "  ${BOLD}PHPMyAdmin  :${NC} http://localhost:${PMA_PORT}"
echo -e "  ${BOLD}DB Name     :${NC} ${DB_NAME}"
echo -e "  ${BOLD}DB User     :${NC} ${DB_USER}"
echo -e "  ${BOLD}DB Password :${NC} ${DB_PASSWORD}"
echo -e "  ${BOLD}Root Pass   :${NC} ${DB_ROOT_PASSWORD}"
echo ""
echo -e "${YELLOW}  Credentials are also saved in .env and README.md${NC}"
echo ""

# ─── Offer to launch immediately ──────────────
read -rp "$(echo -e ${CYAN})Launch docker compose now? [y/N]: $(echo -e ${NC})" LAUNCH
if [[ "$LAUNCH" =~ ^[Yy]$ ]]; then
  echo -e "\n${BLUE}🚀 Starting containers...${NC}"
  docker compose up -d
  echo -e "\n${GREEN}✔ Containers are running!${NC}"
  echo -e "   Open ${BOLD}http://localhost:${WP_PORT}${NC} in your browser to complete WordPress setup."
else
  echo -e "\n  Run ${BOLD}cd ${SAFE_NAME} && docker compose up -d${NC} when ready."
fi

echo ""
