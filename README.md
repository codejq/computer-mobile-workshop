# Quantum Fix: free offline POS for phone and computer repair shops

A point of sale and management app for phone, tablet and computer repair shops on Android and Windows: repairs, maintenance, spare parts, and new and used device sales. It runs fully offline: job cards, devices, customers, stock and the price list stay in a database on the phone, tablet or PC, and one Windows PC can serve the shop's other devices on the local network.

**Website:** [docs/](docs/index.html), for https://codejq.github.io/computer-mobile-workshop/ · [Privacy policy](docs/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

## Features

- **Device intake**
  - Find the device by its IMEI or serial number (typed or scanned, IMEIs checked), or add it with its type, brand, model, storage, colour and passcode.
  - Phones, tablets, laptops, desktops, watches, consoles and printers, each with its own test list (OK, fault, not tested): display, touch, cameras, speakers, charging, battery, buttons, Face ID or fingerprint, Wi-Fi, keyboard, hinge, fan and more.
  - The complaint with common faults one tap away, battery health, powers on, liquid damage, the accessories handed in, the state of the device and the customer's consent to data loss.
  - The shelf, the front desk, the technician, the promised time and urgent jobs. An intake receipt with the shop's terms, a signature line and a QR code prints at intake, and a device label too.
- **Job cards**
  - Status from received to diagnosis, waiting approval, in repair, waiting parts, ready and delivered. Late and urgent devices come first.
  - Spare parts, repairs and other lines on each job, each with its technician and warranty.
  - Find a job by its number, its barcode, its tracking code or the device's IMEI or serial.
  - Comeback jobs are linked to the first job, for work under warranty. A device that can't be repaired goes back with the check fee only.
- **Quotes the customer approves**
  - Send the quote by WhatsApp or print it, then mark each line approved or declined.
  - With the shop server on, the customer opens the status page on the shop's network (from the QR code or the WhatsApp link), follows the repair and approves all or part of the quote on their own phone.
  - The invoice takes only the approved lines. Part payments, and the rest at hand-over.
- **Devices for sale by IMEI**
  - New and used phones, tablets and laptops are kept one by one, by IMEI or serial: scan it at the counter and that very device goes on the invoice, with its own warranty.
  - Devices bought from a supplier come into stock with their IMEIs.
  - Buy a used device from a customer with their ID number, the grade, battery health and checks, paid in cash, by transfer or as credit for a new device, with a buy receipt the seller signs.
  - Look up any IMEI: in stock, sold and to whom, or a customer's device in for repair.
- **Spare parts and accessories:** screens, batteries, charging ports, SSDs, RAM and more by part number, brand and the models they fit, with cost, stock and a low-stock warning; chargers, cables, cases and earbuds at the counter; a warranty in days or months on any line. A sample price list is added on the first start, in Arabic or English.
- **Devices:** every job and invoice a device ever had, what is still under warranty, the next maintenance date for laptops and desktops, a list of devices due, and a printed history.
- **Printing**
  - 80 mm or 58 mm thermal receipts with the logo, the job and the IMEI, in one to three copies.
  - Intake receipts, A4 job cards, quotes, tax invoices, buy receipts, device histories and customer statements, and device labels.
  - Direct printing to a network receipt printer (ESC/POS on port 9100), with a test print and the cash drawer.
- **Bookings:** drop-offs, pickups and deliveries by time and staff member, with a clash check, and confirmations and reminders by WhatsApp or email.
- **Customers**
  - Found by phone, with a duplicate check, their devices, jobs, invoices and bookings, a discount, and business details (CR and VAT number, checked) for companies, schools and other shops.
  - Payments on account, prepaid and trade-in credit, and a statement.
  - WhatsApp messages when a device is received, the quote is ready, the device is ready, it can't be repaired or maintenance is due, in the shop's own words.
- **Shop server for several devices**
  - Turn on the shop server on the Windows PC in Settings › Shop server. It shows its addresses, a pairing code and a QR code.
  - The counter, technicians' tablets and phones on the same network connect by scanning the code, finding the server on the network or typing its address. They then read and write the PC's database, so every device sees the same job cards and stock.
  - The server also serves the customers' status pages. ZATCA signing and reporting run on the server for every device.
- **Staff:** managers, front desk, hardware, software and board-level technicians, cashiers and drivers with working hours, salary and commission on their work. With one person, nothing asks for staff.
- **Saudi Arabia (ZATCA)**
  - Tax invoices with the QR code.
  - Phase 2 (Fatoora): connect the device with an OTP, each invoice is signed and reported, and voiding a signed invoice issues a credit note.
- **Reports** with PDF export: job cards, work done, technicians, devices and IMEI stock, bookings, staff, customers, sales, parts profit, tax, expenses, purchases, receivables, payables and stock.
- **Purchases and expenses** with shop expense categories, and suppliers.
- **Backup and restore** of the whole database to a single file.

## Windows

- **Install:** `quantum-fix-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumFix`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- **Shop server:** listens on port 8787 (changeable) and answers discovery on UDP 8788. Windows may ask to allow it through the firewall the first time.
- `QUANTUM_FIX_DB` set to a file path makes the app use that database file instead.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings.

You can use the app for free, including to run a repair shop or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-fix.iss`](installer/quantum-fix.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.
- [`.github/workflows/screenshots.yml`](.github/workflows/screenshots.yml) takes the store and website screenshots on an Android emulator, in English and Arabic.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name repair_workshop --platforms android .
flutter pub get
flutter run
```
