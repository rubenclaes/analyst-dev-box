"""Record a scene of docs/demo-session.sh in a real pseudo-terminal and render it as a PNG
(the final screen, trimmed) or, with --out NAME.gif, as an animation.

    uv run --with pyte --with pillow docs/make-demo.py --scene doctor --out docs/screenshots/doctor.png

Runs inside the try image (see docs/make-screenshots.sh), where dataden and sample data are installed.

Needs a monospace TTF with block characters (default: JetBrains Mono from `apt install fonts-jetbrains-mono`).
"""

import argparse
import fcntl
import os
import pty
import struct
import termios
import time
from pathlib import Path

import pyte
from PIL import Image, ImageDraw, ImageFont

COLS, ROWS = 124, 40
FPS = 12
MAX_IDLE = 1.6  # seconds; longer pauses (e.g. a slow CLI) are shortened

# Public by design: the repo URL may show the GitHub account name.
ALLOWED = ["githubusercontent.com/rubenclaes", "github.com/rubenclaes"]

BG, FG, CHROME = (22, 24, 33), (205, 214, 244), (36, 39, 52)
NAMED = {
    "black": (69, 71, 90), "red": (243, 139, 168), "green": (166, 227, 161), "brown": (249, 226, 175),
    "yellow": (249, 226, 175), "blue": (137, 180, 250), "magenta": (245, 194, 231), "cyan": (148, 226, 213),
    "white": (186, 194, 222), "default": FG,
}


def record(cmd: list[str]) -> list[tuple[float, bytes]]:
    pid, fd = pty.fork()
    if pid == 0:
        os.environ.update(TERM="xterm-256color", COLUMNS=str(COLS), LINES=str(ROWS))
        os.execvp(cmd[0], cmd)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLS, 0, 0))
    start, events = time.monotonic(), []
    while True:
        try:
            chunk = os.read(fd, 65536)
        except OSError:
            break
        if not chunk:
            break
        events.append((time.monotonic() - start, chunk))
    os.waitpid(pid, 0)
    return events


def compress_idle(events):
    out, shift, last = [], 0.0, 0.0
    for t, chunk in events:
        gap = t - last
        if gap > MAX_IDLE:
            shift += gap - MAX_IDLE
        out.append((t - shift, chunk))
        last = t
    return out


def color(value, default):
    if value in NAMED:
        return NAMED[value] if value != "default" else default
    try:
        return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))
    except (TypeError, ValueError):
        return default


def render(screen, font, bold, cw, ch, pad, top):
    w, h = COLS * cw + 2 * pad, ROWS * ch + top + pad
    img = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, top - pad // 2], fill=CHROME)
    for i, c in enumerate([(243, 139, 168), (249, 226, 175), (166, 227, 161)]):
        d.ellipse([pad + i * 22, top // 2 - 9, pad + i * 22 + 13, top // 2 + 4], fill=c)
    d.text((w // 2, top // 2 - 3), "Ubuntu-24.04", font=font, fill=(147, 153, 178), anchor="mm")
    for y in range(ROWS):
        row = screen.buffer[y]
        for x in range(COLS):
            cell = row[x]
            if cell.data in (" ", ""):
                continue
            d.text((pad + x * cw, top + y * ch), cell.data, font=bold if cell.bold else font,
                   fill=color(cell.fg, FG))
    return img


def main():
    global COLS, ROWS
    ap = argparse.ArgumentParser()
    ap.add_argument("--font", default="/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Regular.ttf")
    ap.add_argument("--out", default=str(Path(__file__).with_name("screenshot.png")))
    ap.add_argument("--scene", default="main", help="scene in demo-session.sh")
    ap.add_argument("--cols", type=int, default=COLS, help="terminal width")
    ap.add_argument("--rows", type=int, default=ROWS, help="terminal height")
    args = ap.parse_args()
    COLS, ROWS = args.cols, args.rows

    session = Path(__file__).with_name("demo-session.sh")
    events = compress_idle(record(["bash", str(session), args.scene]))

    font = ImageFont.truetype(args.font, 15)
    bold = ImageFont.truetype(args.font.replace("Regular", "Bold"), 15)
    cw = round(font.getlength("M"))
    ch, pad, top = 21, 18, 44

    screen = pyte.Screen(COLS, ROWS)
    stream = pyte.ByteStream(screen)
    frames, durations, i = [], [], 0
    screen_text_log: list[str] = []
    end = events[-1][0] + 0.5
    t = 0.0
    while t <= end:
        while i < len(events) and events[i][0] <= t:
            stream.feed(events[i][1])
            i += 1
        img = render(screen, font, bold, cw, ch, pad, top)
        screen_text_log.append("".join(screen.display))   # whole screen, so wrapped lines stay joined
        if frames and img.tobytes() == frames[-1].tobytes():
            durations[-1] += 1000 // FPS  # merge identical frames
        else:
            frames.append(img)
            durations.append(1000 // FPS)
        t += 1 / FPS
    durations[-1] = 4000  # hold the last frame before looping

    # Privacy guard: never publish a frame that shows a real home directory or username.
    def scrub(line):
        for ok in ALLOWED:
            line = line.replace(ok, "")
        return line
    leaks = [line for line in map(scrub, screen_text_log) if "/home/" in line or os.environ.get("USER", "\0") in line]
    if leaks:
        raise SystemExit(f"Refusing to write {args.out}, it would show: {leaks[0].strip()!r}")

    if args.out.endswith(".png"):
        # The final screen, without the empty rows below the last line of output.
        used = max((y for y in range(ROWS) if any(c.data.strip() for c in screen.buffer[y].values())), default=ROWS - 1)
        last = frames[-1]
        last.crop((0, 0, last.width, min(last.height, top + (used + 1) * ch + pad))).save(args.out, optimize=True)
        print(f"{args.out}: {Path(args.out).stat().st_size / 1024:.0f} KB")
        return
    pal = [f.convert("P", palette=Image.Palette.ADAPTIVE, colors=64) for f in frames]
    pal[0].save(args.out, save_all=True, append_images=pal[1:], duration=durations, loop=0, optimize=True)
    print(f"{args.out}: {len(frames)} frames, {sum(durations) / 1000:.1f}s, {Path(args.out).stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
