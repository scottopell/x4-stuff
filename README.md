XTEINK X4
================

Research and tools for the XTEINK X4 e-ink reader.

Bought Dec 2025 from [AliExpress](https://www.aliexpress.us/item/3256810112353373.html)

Firmware version: XTOS V3.1.4

## ArticleToXTC

Native Swift app for converting articles to XTC format with proper e-ink rendering.

See [ArticleToXTC/README.md](ArticleToXTC/README.md) for details.

**Features:**
- Markdown → HTML → XTC conversion pipeline
- WebKit-based rendering with live preview
- Floyd-Steinberg dithering optimized for e-ink
- Direct upload to X4 over WiFi
- macOS app (iOS planned)

## Research Notes

See [NOTES.md](NOTES.md) for detailed findings on:
- X4 web API endpoints
- XTC binary format (reverse-engineered)
- EPUB 2.0 compatibility
- Text encoding issues

# Resources

## Community Projects
- https://github.com/Joseph-Cannaday/xteink_x4-english - English firmware info, update API docs
- https://www.readme.club - Community hub (redirect from https://xteink.dontthinkjustbuild.com/)
- https://github.com/Rafal-P-Mazur/EPUB2XTC - EPUB to XTC converter

## Alternative Firmware
- https://github.com/daveallie/crosspoint-reader - Open-source replacement firmware
- https://github.com/CidVonHighwind/xteink-x4-sample - Sample code for custom firmware
- https://github.com/aryascripts/xteink-x4-epub-reader - Fork of diy-esp32-epub-reader

## ESP32 FSBrowser (Web Interface)
The X4's web file manager uses the standard ESP32 FSBrowser pattern:
- https://github.com/zhouhan0126/WebServer-esp32/blob/master/examples/FSBrowser/FSBrowser.ino - Reference implementation
- https://randomnerdtutorials.com/esp32-web-server-spiffs-spi-flash-file-system/ - Tutorial
- https://github.com/smford/esp32-asyncwebserver-fileupload-example - Upload examples





