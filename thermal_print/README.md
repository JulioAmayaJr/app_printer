# Thermal Print — Android thermal receipt printer client

Silent auto-print client for ESC/POS thermal printers. Share a PDF from any app (e.g. Odoo) and it prints immediately — no tapping required.

## Features

| Feature | Detail |
|---|---|
| **Share intent** | Receive PDF or plain text from any Android app |
| **Silent auto-print** | Prints immediately on receipt, no UI interaction needed |
| **TCP/IP printing** | Direct socket to printer port 9100 on LAN |
| **Persistent connection** | Background foreground service keeps socket alive |
| **Auto-reconnect** | Re-connects every 5 s if connection drops |
| **ESC/POS bitmap** | PDF pages rasterised → Floyd-Steinberg dithered → GS v 0 |
| **58 mm / 80 mm** | Configurable paper width (384 / 576 dots) |
| **Print queue** | View pending / completed / failed jobs |
| **Multi-printer** | Save multiple printers, one set as default |
| **LAN discovery** | Scan subnet for devices on port 9100 |
| **Test page** | One-tap connection test with formatted output |

## Project structure

```
lib/
  main.dart                     App entry + share-intent wiring
  models/
    printer_config.dart         PrinterConfig (id, name, host, port, type)
    print_job.dart              PrintJob (status, file path, type)
    print_settings.dart         PrintSettings (paper width, copies, margins…)
  services/
    background_service.dart     Foreground service — socket owner, queue processor
    printer_service.dart        Raw TCP Socket with auto-reconnect
    notification_service.dart   Status-bar + job notifications
    discovery_service.dart      LAN subnet scan on port 9100
    storage_service.dart        SharedPreferences helpers
  utils/
    escpos_encoder.dart         ESC/POS command builder + bitmap encoder
    pdf_converter.dart          Printing.raster() → ESC/POS via EscPosEncoder
  providers/
    app_provider.dart           ChangeNotifier — UI state + service bridge
  screens/
    home_screen.dart            Status card, recent jobs, actions
    settings_screen.dart        Printers list, paper/copy/margin settings
    add_printer_screen.dart     Add/edit printer + LAN scan + connection test
    queue_screen.dart           Full print queue
  widgets/
    status_card.dart            Printer status indicator card
    job_tile.dart               Single job row with status icon
```

## How auto-print works

1. Odoo (or any app) shares a PDF → Android fires a `ACTION_SEND` intent
2. Flutter receives it via `receive_sharing_intent` → `_handleShared()`
3. `AppProvider.enqueuePrintJob()` invokes the background service with the file path
4. Background service (`_onServiceStart`) receives the `print` event, reads the file,
   converts PDF → ESC/POS bytes via `PdfConverter.toEscPos()`, sends over TCP socket
5. Status notification updates; UI job tile updates via `job_update` stream

## Build

```bash
flutter pub get
flutter build apk --release
```

Requires Android SDK 34, NDK 27.0.12077973, minSdk 21.

## Adding a printer

1. Open Settings → Add Printer → enter IP + port 9100
2. Tap **Scan Network** to auto-discover printers on your LAN
3. Enable **Set as default printer**
4. Tap **Test Connection** to verify
5. Tap **Add Printer**

All future shared PDFs will now print silently to this printer.
