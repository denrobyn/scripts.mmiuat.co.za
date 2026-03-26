# WP Docker Setup

A shell script that spins up a fully configured **WordPress + MySQL + PHPMyAdmin** Docker environment in seconds. Each project gets its own randomised ports, secure auto-generated credentials, and a local WordPress installation — no conflicts, no manual config.

---

## What It Does

1. **Downloads the latest WordPress** directly from wordpress.org and extracts it into a `src/` folder
2. **Prompts for a project name** (e.g. `wordpress.demo.io`) and converts it to a safe directory name
3. **Opens a native folder picker** so you can click to choose where the project lives on your machine
4. **Generates a `docker-compose.yml`** with:
   - `wordpress:latest` — PHP 8.x + Apache, randomised host port (1000–9999)
   - `mysql:latest` — internal only, no host port exposed
   - `phpmyadmin:latest` — randomised host port (1000–9999)
5. **Creates an `.env` file** with all database credentials and ports
6. **Creates a `README.md`** inside the project with URLs and docker commands
7. **Offers to launch** `docker compose up -d` immediately

---

## Requirements

| Tool | macOS | Windows (Git Bash / WSL) | Linux |
|---|---|---|---|
| `bash` | ✅ Built-in | ✅ Git Bash / WSL | ✅ Built-in |
| `curl` | ✅ Built-in | ✅ Git Bash | ✅ Built-in |
| `tar` | ✅ Built-in | ✅ Git Bash | ✅ Built-in |
| `awk` | ✅ Built-in | ✅ Git Bash | ✅ Built-in |
| `openssl` | ✅ Built-in | ✅ Git Bash | ✅ Built-in |
| `docker` | [Docker Desktop](https://www.docker.com/products/docker-desktop/) | [Docker Desktop](https://www.docker.com/products/docker-desktop/) | [Docker Engine](https://docs.docker.com/engine/install/) |

### Folder Picker Support

| Platform | Picker Used | Notes |
|---|---|---|
| macOS | Finder dialog (`osascript`) | Built-in, no install needed |
| Windows (Git Bash) | Windows Explorer (`powershell.exe`) | Requires [Git for Windows](https://gitforwindows.org/) |
| Windows (WSL) | Windows Explorer (`powershell.exe`) | Path auto-converted via `wslpath` |
| Linux GNOME | `zenity` | `sudo apt install zenity` |
| Linux KDE | `kdialog` | Usually pre-installed on KDE |
| Headless / Server | None — typed input | Script falls back gracefully |

---

## Installation

### 1. Clone or download the script

```bash
# Clone the repo
git clone https://github.com/your-org/wp-docker-setup.git

# Or download the script directly
curl -O https://raw.githubusercontent.com/your-org/wp-docker-setup/main/wp-docker-setup.sh
```

### 2. Make it executable

```bash
chmod +x /path/to/wp-docker-setup.sh
```

### 3. Set up an alias

Adding an alias lets you run the script from anywhere in your terminal with a short command.

---

## Setting Up the `cxwordpress` Alias

### macOS / Linux (bash)

Open your bash profile:

```bash
nano ~/.bash_profile
```

Add the alias — replace the path with wherever you saved the script:

```bash
alias cxwordpress="/path/to/wp-docker-setup.sh"
```

Save and reload:

```bash
source ~/.bash_profile
```

---

### macOS (zsh — default since macOS Catalina)

Open your zsh profile:

```bash
nano ~/.zshrc
```

Add the alias:

```bash
alias cxwordpress="/path/to/wp-docker-setup.sh"
```

Save and reload:

```bash
source ~/.zshrc
```

---

### Linux (bash)

Open your bashrc:

```bash
nano ~/.bashrc
```

Add the alias:

```bash
alias cxwordpress="/path/to/wp-docker-setup.sh"
```

Save and reload:

```bash
source ~/.bashrc
```

---

### Windows — Git Bash

Open (or create) your bash profile:

```bash
nano ~/.bash_profile
```

Add the alias using a Unix-style path:

```bash
alias cxwordpress="/c/path/to/wp-docker-setup.sh"
```

Save and reload:

```bash
source ~/.bash_profile
```

---

### Windows — WSL

Open your WSL bash profile:

```bash
nano ~/.bashrc
```

Add the alias using the WSL path to your script:

```bash
alias cxwordpress="/home/youruser/wp-docker-setup.sh"
```

Save and reload:

```bash
source ~/.bashrc
```

---

## Usage

Once the alias is set up, simply run:

```bash
cxwordpress
```

Then follow the prompts:

```
╔══════════════════════════════════════════╗
║      WordPress Docker Project Setup      ║
╚══════════════════════════════════════════╝

Enter project name (e.g. wordpress.demo.io): client.project.io

Where would you like to install the project?
  Detected environment: macos
  Press [Enter] to open a Finder folder picker, or type a path manually.

Install path [Enter = open folder picker]:
  ✔ Selected: /Users/you/Sites

  Project will be created at: /Users/you/Sites/client-project-io

⬇  Downloading latest WordPress...
✔ Download complete.
Extracting WordPress...
Allocating random ports...
   WordPress   → http://localhost:4821
   PHPMyAdmin  → http://localhost:7364
   MySQL       → internal only

Project ready: client.project.io

Launch docker compose now? [y/N]:
```

---

## What Gets Created

```
client-project-io/
├── src/                   # Full WordPress installation
│   ├── wp-admin/
│   ├── wp-content/
│   ├── wp-includes/
│   └── wp-config-sample.php
├── docker-compose.yml     # Docker stack definition
├── .env                   # DB credentials & ports (keep private)
└── README.md              # Project-specific URLs & commands
```

---

## Useful Docker Commands

Run these from inside your project directory:

```bash
docker compose up -d          # Start all containers (detached)
docker compose down           # Stop all containers
docker compose down -v        # Stop and delete volumes ⚠ destroys DB
docker compose logs -f        # Stream live logs
docker compose ps             # Check container status
docker compose restart        # Restart all containers
```

---

## Security Notes

- **MySQL is never exposed to the host** — it communicates internally over Docker's bridge network only
- **All passwords are auto-generated** using `openssl rand` on every new project
- **Ports are randomised** between 1000–9999 on each run to avoid conflicts across multiple projects
- **Keep your `.env` file private** — add it to `.gitignore` if you push the project to a repository

```bash
# Add to .gitignore
echo ".env" >> .gitignore
```

---

## Troubleshooting

**Docker not found**
Make sure Docker Desktop is running before executing the script.

**Permission denied when running the script**
```bash
chmod +x /path/to/wp-docker-setup.sh
```

**Alias not working after saving**
Make sure you reloaded the profile with `source ~/.bashrc` (or `~/.zshrc` / `~/.bash_profile` depending on your shell).

**Folder picker doesn't open on Linux**
Install `zenity` for GNOME-based desktops:
```bash
sudo apt install zenity      # Debian / Ubuntu
sudo dnf install zenity      # Fedora
sudo pacman -S zenity        # Arch
```

**Port already in use**
The script checks for port conflicts automatically. If a port is taken it picks another. If Docker complains after the fact, run `docker compose down` and then `docker compose up -d` again — Docker will re-use the ports defined in the `docker-compose.yml`.

---

## License

MIT — free to use, modify, and distribute.
