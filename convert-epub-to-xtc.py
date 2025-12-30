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
Minimal EPUB to XTC converter for testing.
Extracts core logic from EPUB2XTC to convert a single EPUB file.
"""

import sys
import struct
import fitz  # PyMuPDF
from PIL import Image
from pathlib import Path
import ebooklib
from ebooklib import epub
from bs4 import BeautifulSoup
import io
import tempfile

# X4 display dimensions (from EPUB2XTC defaults)
WIDTH = 800
HEIGHT = 600

def epub_to_pdf_bytes(epub_path: str) -> bytes:
    """Convert EPUB to PDF bytes using PyMuPDF."""
    book = epub.read_epub(epub_path)

    # Extract HTML content
    html_parts = []
    for item in book.get_items_of_type(ebooklib.ITEM_DOCUMENT):
        soup = BeautifulSoup(item.get_content(), 'html.parser')
        html_parts.append(str(soup))

    full_html = "<html><body>" + "".join(html_parts) + "</body></html>"

    # Convert HTML to PDF via PyMuPDF
    doc = fitz.open()
    page = doc.new_page(width=WIDTH, height=HEIGHT)

    # Insert HTML - this creates a simple rendering
    rect = fitz.Rect(20, 20, WIDTH-20, HEIGHT-20)

    # Use story for HTML rendering
    story = fitz.Story(html=full_html)

    # Create pages from story
    doc2 = fitz.open()
    body = story.body

    more = True
    while more:
        page = doc2.new_page(width=WIDTH, height=HEIGHT)
        rect = fitz.Rect(20, 20, WIDTH-20, HEIGHT-20)
        more, _ = story.place(rect)
        story.draw(page)

    pdf_bytes = doc2.tobytes()
    doc2.close()
    return pdf_bytes


def render_pdf_to_pages(pdf_bytes: bytes) -> list[Image.Image]:
    """Render PDF pages to PIL Images."""
    doc = fitz.open(stream=pdf_bytes, filetype="pdf")
    pages = []

    for page_num in range(len(doc)):
        page = doc[page_num]
        # Render at 1:1 for 800x600
        pix = page.get_pixmap()
        img = Image.frombytes("RGB", [pix.width, pix.height], pix.samples)
        # Convert to grayscale then 1-bit with dithering
        img_gray = img.convert("L")
        img_1bit = img_gray.convert("1", dither=Image.Dither.FLOYDSTEINBERG)
        pages.append(img_1bit)

    doc.close()
    return pages


def save_xtc(pages: list[Image.Image], output_path: str):
    """Save pages as XTC file."""
    total_pages = len(pages)

    # Calculate offsets
    # Header: 56 bytes, Index: 16 bytes per page
    data_offset_start = 56 + (16 * total_pages)
    current_offset = data_offset_start

    index_entries = []
    page_blobs = []

    for img in pages:
        w, h = img.size
        img_bytes = img.tobytes()

        # XTG header (20 bytes)
        xtg_header = struct.pack("<IHHBBIQ",
            0x00475458,  # Magic 'XTG\0'
            w, h,
            0, 0,
            ((w + 7) // 8) * h,  # stride
            0
        )

        blob = xtg_header + img_bytes
        blob_size = len(blob)

        # Index entry
        idx = struct.pack("<QIHH", current_offset, blob_size, w, h)
        index_entries.append(idx)
        page_blobs.append(blob)

        current_offset += blob_size

    # File header (56 bytes)
    header = struct.pack("<IHHBBBBIQQQQQ",
        0x00435458,  # Magic 'XTC\0'
        0x0100,      # Version
        total_pages,
        0, 0, 0, 0, 0, 0,
        56,          # Index offset
        data_offset_start,
        0, 0
    )

    with open(output_path, "wb") as f:
        f.write(header)
        for idx in index_entries:
            f.write(idx)
        for blob in page_blobs:
            f.write(blob)

    print(f"Wrote {total_pages} pages to {output_path}")


def main():
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <input.epub> <output.xtc>")
        sys.exit(1)

    epub_path = sys.argv[1]
    xtc_path = sys.argv[2]

    print(f"Converting {epub_path} to XTC...")

    pdf_bytes = epub_to_pdf_bytes(epub_path)
    print(f"  Generated PDF ({len(pdf_bytes)} bytes)")

    pages = render_pdf_to_pages(pdf_bytes)
    print(f"  Rendered {len(pages)} pages")

    save_xtc(pages, xtc_path)
    print(f"Done: {xtc_path}")


if __name__ == "__main__":
    main()
