# ⏱️ WINDOW TRACKER & DASHBOARD

> **By Lucas Barbosa aka The Old Fool**
>
> 🏴‍☠️ *Active window detector, per-window time accountant, and live LÖVE dashboard (`main.lua`) — raw, local, no bloat.*

🇧🇷 **PT-BR** | 🏴‍☠️ **THE OLD FOOL STACK** | 🖥️ **DESKTOP TIME TELEMETRY**

## ⚠️ CRITICAL LIMITATIONS & ARCH LINUX ONLY

* 🐧 **ARCH LINUX ONLY:** Built and tested exclusively for **Arch Linux** desktop sessions. Compositor/window-query tools, session paths, and environment assumptions are tailored to Arch and are not portable to Windows, macOS, or other distros without rewriting the OS adapters (for now).

* 🪟 **Compositor / Display Server Dependency:** Window focus detection depends on whatever display server/compositor your Arch session runs (Wayland compositor IPC/tools or X11/XWayland utilities). If your window manager or compositor changes how active windows are reported, detection needs matching backend support.

* 🔄 **Single-Thread LÖVE Loop:** `daemon.lua` runs on LÖVE's single main thread. Keep heavy log parsing or disk writes off the render/input path so the dashboard stays smooth.

* 📁 **Local State Only:** Time logs and counters live locally on your machine—back up your tracking data if you wipe or reinstall your environment.

## 👁️ THE DAEMON: ACTIVE WINDOW DETECTION & TIME ACCOUNTING

Instead of guessing what you worked on, a background **daemon** watches which window is currently focused, tracks how long you spend in each one, and accumulates time per window/application so you can see where your hours actually go.

* 🎯 **Active Window Detection:** Polls or listens to the active/focused window so every switch from your editor, terminal, browser, or game is caught.

* ⏳ **Time Accounting:** Adds elapsed seconds to the active window's counter while focused, pausing or switching buckets automatically when focus moves to another window.

* 📊 **Dashboard Feed (`main.lua`):** Exposes the recorded window times and totals so `main.lua` can render the live dashboard cleanly on screen.

* 🛠️ **Daemon Lifecycle:** Run it in the background during your Arch session, check that it is running before expecting live updates, and stop/restart it cleanly whenever you update the tracker logic.

## 📂 PROJECT FILES & WHAT EACH ONE DOES

| File | Role in the Project | 
| ----- | ----- | 
| `main.lua` | **The Dashboard** — LÖVE entry point that loads/reads tracked window time data and draws the visual dashboard UI. | 
| daemon.lua | Background script/service that detects the currently focused window and tallies elapsed time per window. | 
| **Time Log / State Store** | Local data file/state where accumulated seconds per window are persisted and read by `main.lua`. | 

*(Check your project folder for the exact daemon filename—e.g. `daemon.lua`, `tracker.lua`, or `.sh`/`.py` script—and point your launch commands at that script.)*

## 🚀 HOW TO USE (STEP BY STEP)

### 1. Install LÖVE & Base Tools on Arch Linux

```
sudo pacman -Syu love curl jq

```

### 2. Start the Window-Tracking Daemon

Run your tracker daemon in the background (or in a dedicated terminal pane) so it starts recording active window time:

```
lua daemon.lua

```

### 3. Launch the Dashboard (`main.lua`)

From the project directory containing `main.lua`:

```
love .

```

### 4. Stop / Restart the Daemon Cleanly

```
# Find your running daemon process
pgrep -af tracker || pgrep -af daemon

# Stop it cleanly before restarting after edits
pkill -f <daemon_script>
<daemon_script> &

```

## 💻 WHAT TO TYPE IN THE TERMINAL (QUICK REFERENCE)

```
# Run the main.lua dashboard
love .

# Syntax-check Lua files with LuaJIT
for f in *.lua; do luajit -bl "$f" > /dev/null && echo "OK: $f"; done

# Check if the tracking daemon is alive
ps aux | grep -E "tracker|daemon" | grep -v grep

# Watch live changes to your tracked time file (adjust path if different)
watch -n 1 cat time_data.json

```

**Window Tracker &  Dashboard** — *By Lucas Barbosa aka The Old Fool*