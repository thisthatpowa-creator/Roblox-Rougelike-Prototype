"""Runs one automated Studio play test and prints what the test scripts reported.

Installs a temporary local plugin, opens the given place in a NEW Studio process, waits
for the play test to finish, closes only that process, and removes the plugin again.
Whenever the test prints "SELFTEST|shot|<name>", the test window (and only that window)
is photographed into <shots dir>.
Usage: python run_selftest.py <place.rbxlx> <plugin.luau> [timeout seconds] [shots dir]
"""
import ctypes
import os
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path
from xml.sax.saxutils import escape

place = Path(sys.argv[1]).resolve()
plugin_source = Path(sys.argv[2]).read_text(encoding="utf-8")
timeout = float(sys.argv[3]) if len(sys.argv) > 3 else 170
shots_dir = Path(sys.argv[4]).resolve() if len(sys.argv) > 4 else None

roblox = Path(os.environ["LOCALAPPDATA"]) / "Roblox"
exe = max(roblox.glob("Versions/*/RobloxStudioBeta.exe"), key=lambda p: p.stat().st_mtime)
logs = roblox / "logs"
plugins = roblox / "Plugins"
created_plugins_dir = not plugins.exists()
plugin_file = plugins / "EmberfallSelfTest.rbxmx"

# --- Window capture (PrintWindow reads one window's own pixels, never the rest of the screen) ---
user32, gdi32 = ctypes.windll.user32, ctypes.windll.gdi32
user32.SetProcessDPIAware()
ENUM_PROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user32.EnumWindows.argtypes = [ENUM_PROC, wintypes.LPARAM]
user32.IsWindowVisible.argtypes = [wintypes.HWND]
user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
user32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
user32.GetWindowDC.argtypes, user32.GetWindowDC.restype = [wintypes.HWND], wintypes.HDC
user32.ReleaseDC.argtypes = [wintypes.HWND, wintypes.HDC]
user32.PrintWindow.argtypes = [wintypes.HWND, wintypes.HDC, wintypes.UINT]
gdi32.CreateCompatibleDC.argtypes, gdi32.CreateCompatibleDC.restype = [wintypes.HDC], wintypes.HDC
gdi32.CreateCompatibleBitmap.argtypes = [wintypes.HDC, ctypes.c_int, ctypes.c_int]
gdi32.CreateCompatibleBitmap.restype = wintypes.HBITMAP
gdi32.SelectObject.argtypes, gdi32.SelectObject.restype = [wintypes.HDC, wintypes.HGDIOBJ], wintypes.HGDIOBJ
gdi32.GetDIBits.argtypes = [wintypes.HDC, wintypes.HBITMAP, wintypes.UINT, wintypes.UINT,
                            ctypes.c_void_p, ctypes.c_void_p, wintypes.UINT]
gdi32.DeleteObject.argtypes = [wintypes.HGDIOBJ]
gdi32.DeleteDC.argtypes = [wintypes.HDC]


class BITMAPINFOHEADER(ctypes.Structure):
    _fields_ = [("biSize", wintypes.DWORD), ("biWidth", ctypes.c_long), ("biHeight", ctypes.c_long),
                ("biPlanes", wintypes.WORD), ("biBitCount", wintypes.WORD), ("biCompression", wintypes.DWORD),
                ("biSizeImage", wintypes.DWORD), ("biXPelsPerMeter", ctypes.c_long),
                ("biYPelsPerMeter", ctypes.c_long), ("biClrUsed", wintypes.DWORD), ("biClrImportant", wintypes.DWORD)]


def main_window(pid):
    best = [None, 0]

    def visit(hwnd, _):
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(hwnd):
            rect = wintypes.RECT()
            user32.GetWindowRect(hwnd, ctypes.byref(rect))
            area = (rect.right - rect.left) * (rect.bottom - rect.top)
            if area > best[1]:
                best[0], best[1] = hwnd, area
        return True

    user32.EnumWindows(ENUM_PROC(visit), 0)
    return best[0]


def capture(pid, name):
    hwnd = main_window(pid)
    if not hwnd:
        return "no window"
    rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(rect))
    width, height = rect.right - rect.left, rect.bottom - rect.top
    if width < 200 or height < 200:
        return f"window too small ({width}x{height})"

    window_dc = user32.GetWindowDC(hwnd)
    memory_dc = gdi32.CreateCompatibleDC(window_dc)
    bitmap = gdi32.CreateCompatibleBitmap(window_dc, width, height)
    previous = gdi32.SelectObject(memory_dc, bitmap)
    user32.PrintWindow(hwnd, memory_dc, 2)  # 2 = include GPU-rendered content
    header = BITMAPINFOHEADER(ctypes.sizeof(BITMAPINFOHEADER), width, -height, 1, 32, 0, 0, 0, 0, 0, 0)
    pixels = ctypes.create_string_buffer(width * height * 4)
    gdi32.GetDIBits(memory_dc, bitmap, 0, height, pixels, ctypes.byref(header), 0)
    gdi32.SelectObject(memory_dc, previous)
    gdi32.DeleteObject(bitmap)
    gdi32.DeleteDC(memory_dc)
    user32.ReleaseDC(hwnd, window_dc)

    data = pixels.raw
    rgb = bytearray(width * height * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = data[2::4], data[1::4], data[0::4]
    (shots_dir / f"{name}_{width}x{height}.rgb").write_bytes(rgb)
    return f"{width}x{height} brightness={sum(rgb[::997]) / max(1, len(rgb[::997])):.0f}"


def alive(pid):
    out = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True).stdout
    return str(pid) in out


def report(since):
    lines, errors = [], []
    for log in sorted(logs.glob("*Studio*.log"), key=lambda p: p.stat().st_ctime):
        if log.stat().st_ctime < since - 2:
            continue
        try:
            text = log.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        for line in text.splitlines():
            at = line.find("SELFTEST|")
            if at >= 0:
                lines.append(line[at:])
            elif "] Emberfall 0." in line:
                lines.append("GAME|" + line.split("] ", 1)[-1])
            elif "FLog::CreatorError" in line or "FLog::CreatorWarning" in line:
                errors.append(line.split("[FLog::Creator", 1)[-1][:260])
    return lines, errors


if shots_dir:
    shots_dir.mkdir(parents=True, exist_ok=True)
    for old in shots_dir.glob("*.rgb"):
        old.unlink()
plugins.mkdir(exist_ok=True)
plugin_file.write_text(
    '<roblox version="4"><Item class="Script" referent="RBX0"><Properties>'
    '<string name="Name">EmberfallSelfTest</string>'
    f'<ProtectedString name="Source">{escape(plugin_source)}</ProtectedString>'
    "</Properties></Item></roblox>",
    encoding="utf-8",
)

started = time.time()
process = subprocess.Popen([str(exe), str(place)])
print(f"Launched {exe.parent.name} pid={process.pid}")
outcome = "timeout"
taken = {}
try:
    while time.time() - started < timeout:
        time.sleep(0.25)
        lines, _ = report(started)
        if shots_dir:
            for line in lines:
                if line.startswith("SELFTEST|shot|"):
                    name = line.split("|")[2].strip()
                    if name not in taken:
                        taken[name] = capture(process.pid, name)
        if any(line.startswith("SELFTEST|plugin|finished") for line in lines):
            outcome = "finished"
            break
        if not alive(process.pid):
            outcome = "studio exited early"
            break
finally:
    if alive(process.pid):
        # Studio asks to save the scratch test place on a polite close, so end the test instance directly.
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], capture_output=True)
    plugin_file.unlink(missing_ok=True)
    if created_plugins_dir and not any(plugins.iterdir()):
        plugins.rmdir()
    lock = place.with_name(place.name + ".lock")
    for _ in range(12):
        try:
            lock.unlink(missing_ok=True)
            break
        except OSError:
            time.sleep(0.5)

lines, errors = report(started)
print(f"Outcome: {outcome} after {time.time() - started:.0f}s; plugin removed: {not plugin_file.exists()}; "
      f"test Studio closed: {not alive(process.pid)}")
print(f"--- {len(lines)} test lines")
for line in lines:
    print(line)
if taken:
    print(f"--- {len(taken)} screenshots")
    for name, result in taken.items():
        print(f"{name}: {result}")
seen = set()
unique = [e for e in errors if not (e in seen or seen.add(e))]
print(f"--- {len(unique)} distinct Studio errors/warnings")
for line in unique[:25]:
    print(line)
