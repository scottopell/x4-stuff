#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = [
#     "PyMuPDF",
#     "Pillow",
#     "EbookLib",
#     "beautifulsoup4",
#     "pyphen",
# ]
# ///
"""
CLI wrapper for EPUB2XTC's EpubProcessor class.
"""
import sys
import os
from unittest.mock import MagicMock

# Mock out tkinter/customtkinter before importing EPUB2XTC
sys.modules['tkinter'] = MagicMock()
sys.modules['customtkinter'] = MagicMock()

# Add vendor path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "vendor", "EPUB2XTC"))

# Import the processor class (not the GUI App)
from EPUB2XTC import EpubProcessor

def main():
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <input.epub> <output.xtc>")
        sys.exit(1)

    epub_path = os.path.abspath(sys.argv[1])
    xtc_path = os.path.abspath(sys.argv[2])

    print(f"Converting {epub_path}...")

    processor = EpubProcessor()

    # Step 1: Parse book structure
    print("  Parsing EPUB structure...")
    success = processor.parse_book_structure(epub_path)
    if not success:
        print("Failed to parse EPUB")
        sys.exit(1)

    num_chapters = len(processor.raw_chapters)
    print(f"  Found {num_chapters} chapters")

    # Step 2: Render chapters with defaults
    print("  Rendering pages...")
    selected_indices = list(range(num_chapters))  # all chapters
    processor.render_chapters(
        selected_indices=selected_indices,
        font_path="DEFAULT",
        font_size=28,
        margin=20,
        line_height=1.4,
        font_weight=400,
        bottom_padding=45,
        top_padding=15,
        text_align="justify",
        orientation="Portrait",
        add_toc=True,
        show_footnotes=False,
        progress_callback=lambda p: None
    )

    print(f"  Rendered {processor.total_pages} pages")

    # Step 3: Save as XTC
    print("  Saving XTC...")
    processor.save_xtc(xtc_path, progress_callback=lambda p: None)

    print(f"Done: {xtc_path}")
    print(f"  Size: {os.path.getsize(xtc_path)} bytes")


if __name__ == "__main__":
    main()
