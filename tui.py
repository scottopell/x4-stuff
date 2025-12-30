#!/usr/bin/env -S uv run
# /// script
# dependencies = ["rich"]
# requires-python = ">=3.10"
# ///
"""TUI for browsing and downloading files from XTEINK X4."""

from __future__ import annotations

import http.client
import json
import sys
import termios
import time
import tty
from pathlib import Path
from urllib.parse import quote

from rich.console import Console
from rich.table import Table
from rich.panel import Panel

console = Console()


def getch() -> str:
    """Read a single character from stdin."""
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        ch = sys.stdin.read(1)
        # Handle escape sequences (arrow keys)
        if ch == '\x1b':
            ch2 = sys.stdin.read(1)
            if ch2 == '[':
                ch3 = sys.stdin.read(1)
                return {'A': 'UP', 'B': 'DOWN', 'C': 'RIGHT', 'D': 'LEFT'}.get(ch3, ch)
        return ch
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)


def format_size(size: int | str | None) -> str:
    """Format bytes as human readable."""
    if size is None:
        return ""
    s = int(size)
    if s < 1024:
        return f"{s} B"
    elif s < 1024 * 1024:
        return f"{s / 1024:.1f} KB"
    else:
        return f"{s / 1024 / 1024:.1f} MB"


class X4Browser:
    def __init__(self, host: str, download_dir: str = "./downloads"):
        self.host = host
        self.download_dir = Path(download_dir)
        self.download_dir.mkdir(exist_ok=True)
        self.current_dir = "/"
        self.entries: list[dict] = []
        self.selected = 0
        self.message = ""
        self.conn: http.client.HTTPConnection | None = None

    def connect(self) -> bool:
        try:
            self.conn = http.client.HTTPConnection(self.host, 80, timeout=30)
            return True
        except Exception as e:
            self.message = f"[red]Connection failed: {e}[/red]"
            return False

    def list_dir(self, path: str) -> list[dict]:
        if not self.conn:
            self.connect()
        try:
            t0 = time.time()
            self.conn.request("GET", f"/list?dir={path}")
            resp = self.conn.getresponse()
            data = resp.read().decode("utf-8")
            elapsed = (time.time() - t0) * 1000

            items = json.loads(data)
            entries = []
            for item in items:
                entries.append({
                    "type": "dir" if item.get("type") == "dir" else "file",
                    "name": item.get("name", "?"),
                    "size": int(item.get("size", 0)) if item.get("size") else 0
                })

            self.message = f"[dim]Listed {len(entries)} items in {elapsed:.0f}ms[/dim]"
            return entries
        except json.JSONDecodeError as e:
            self.message = f"[red]JSON parse failed: {e}[/red]"
            return []
        except Exception as e:
            self.message = f"[red]List failed: {e}[/red]"
            self.conn = None
            return []

    def download_file(self, remote_path: str) -> bool:
        if not self.conn:
            self.connect()
        try:
            t0 = time.time()
            encoded_path = quote(remote_path, safe="/")
            self.conn.request("GET", encoded_path)
            resp = self.conn.getresponse()

            if resp.status != 200:
                self.message = f"[red]Download failed: {resp.status} {resp.reason}[/red]"
                return False

            content = resp.read()
            elapsed = (time.time() - t0) * 1000

            filename = Path(remote_path).name
            local_path = self.download_dir / filename
            local_path.write_bytes(content)

            self.message = f"[green]Downloaded {filename} ({len(content)}B) in {elapsed:.0f}ms[/green]"
            return True
        except Exception as e:
            self.message = f"[red]Download failed: {e}[/red]"
            self.conn = None
            return False

    def refresh(self):
        self.message = "[yellow]Loading...[/yellow]"
        self.render()
        self.entries = self.list_dir(self.current_dir)
        if self.selected >= len(self.entries):
            self.selected = max(0, len(self.entries) - 1)

    def navigate_to(self, path: str):
        self.current_dir = path
        self.selected = 0
        self.refresh()

    def go_up(self):
        if self.current_dir != "/":
            parent = str(Path(self.current_dir).parent)
            if parent == ".":
                parent = "/"
            self.navigate_to(parent)

    def enter_selected(self):
        if not self.entries:
            return
        entry = self.entries[self.selected]
        if entry["type"] == "dir":
            new_path = f"{self.current_dir.rstrip('/')}/{entry['name']}"
            self.navigate_to(new_path)
        else:
            remote_path = f"{self.current_dir.rstrip('/')}/{entry['name']}"
            self.download_file(remote_path)

    def render(self):
        console.clear()

        console.print(Panel(
            f"[bold]XTEINK X4 Browser[/bold] - {self.host}\n"
            f"[dim]Downloads: {self.download_dir.absolute()}[/dim]",
            style="blue"
        ))

        console.print(f"\n[bold cyan]Path:[/bold cyan] {self.current_dir}\n")

        table = Table(show_header=True, header_style="bold magenta", expand=True)
        table.add_column("", width=2)
        table.add_column("Type", width=5)
        table.add_column("Name")
        table.add_column("Size", justify="right", width=12)

        if not self.entries:
            table.add_row("", "", "[dim](empty)[/dim]", "")
        else:
            for i, entry in enumerate(self.entries):
                marker = "[bold cyan]>[/bold cyan]" if i == self.selected else " "
                icon = "[yellow]DIR[/yellow]" if entry["type"] == "dir" else "[white]FILE[/white]"
                name = entry["name"]
                if i == self.selected:
                    name = f"[reverse]{name}[/reverse]"
                size_str = format_size(entry["size"]) if entry["type"] == "file" else ""
                table.add_row(marker, icon, name, size_str)

        console.print(table)

        if self.message:
            console.print(f"\n{self.message}")

        console.print("\n[dim]j/k or arrows: navigate | Enter: open/download | h/Backspace: up | r: refresh | d: download | q: quit[/dim]")

    def run(self):
        console.print(f"[yellow]Connecting to {self.host}...[/yellow]")

        if not self.connect():
            console.print("[red]Failed to connect[/red]")
            return

        self.refresh()

        while True:
            self.render()

            key = getch()

            if key in ('q', '\x03'):  # q or Ctrl+C
                break
            elif key in ('k', 'UP'):
                self.selected = max(0, self.selected - 1)
            elif key in ('j', 'DOWN'):
                self.selected = min(len(self.entries) - 1, self.selected + 1)
            elif key in ('\r', '\n'):
                self.enter_selected()
            elif key in ('h', '\x7f', 'LEFT'):  # h, backspace, left
                self.go_up()
            elif key == 'r':
                self.refresh()
            elif key == 'd':
                if self.entries and self.entries[self.selected]["type"] == "file":
                    remote_path = f"{self.current_dir.rstrip('/')}/{self.entries[self.selected]['name']}"
                    self.download_file(remote_path)
            elif key == 'l' or key == 'RIGHT':
                self.enter_selected()

        console.clear()
        console.print("[green]Goodbye![/green]")


def main():
    host = sys.argv[1] if len(sys.argv) > 1 else "192.168.0.176"
    download_dir = sys.argv[2] if len(sys.argv) > 2 else "./downloads"

    browser = X4Browser(host, download_dir)
    try:
        browser.run()
    except KeyboardInterrupt:
        console.clear()
        console.print("[yellow]Interrupted[/yellow]")


if __name__ == "__main__":
    main()
