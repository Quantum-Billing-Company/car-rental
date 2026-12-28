# Quantum Car Rental: free offline car rental management

A management app for car rental companies on Android and Windows. It runs fully offline: the fleet, renters, reservations, rental contracts, mileage, prices and invoices stay in a database on the phone, tablet or PC, and one Windows PC can serve the company's other devices on the local network.

**Website:** [docs/](docs/index.html), for https://quantum-billing-company.github.io/car-rental/ · [Privacy policy](docs/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

## Features

- **Fleet**
  - Each car with its plate, VIN, make, model, year, colour, category (economy to luxury, SUV, van), gearbox, seats, fuel and tank size, branch and purchase price.
  - Daily, weekly and monthly prices, the kilometres included per day (or unlimited), the price of an extra kilometre and the deposit.
  - Insurance, registration and inspection expiry dates, and the next service by kilometres or date. Cars whose papers expire soon or whose service is due are listed for attention.
  - Each car's contracts, days rented, revenue, maintenance cost and fines.
- **Availability:** a calendar of every car for two weeks to a month, by category. A free day opens a new contract for that car; a booked day opens its contract.
- **Renters:** ID or iqama or passport with its number and expiry, nationality, date of birth, driving licence and its expiry, and a block list. A contract warns about an expired licence or ID, a renter under the minimum age, or a blocked renter, and the same ID number can't be added twice.
- **Reservations and contracts**
  - A reservation holds the car for its dates; an overlapping booking of the same car is refused. A reservation becomes a contract when the car goes out, or is cancelled.
  - The contract: renter and second driver, car, out and due dates and branches, prices and discount, extras (insurance, extra driver, child seat, GPS, delivery and more, per day or once), deposit and how it was taken, and an advance payment.
  - Check-out: the odometer, the fuel in eighths, a damage map of the car (scratch, dent, broken, missing), the equipment check (spare tyre, jack, documents and more), photos and notes.
  - Extend a contract, and see what is due back today, what is overdue and which reservations didn't show up.
- **Return**
  - The odometer and fuel on return, the damage map compared with the check-out with the new damage marked, a charge for new damage or any other fee, photos, and the branch it came back to.
  - The price is worked out: months, weeks and days (never more than the next price up), the season's surcharge, late hours after a grace period (a whole day after a set number of hours), extra kilometres, missing fuel at the litre price, and the extras.
  - The invoice is made from the contract. The deposit can pay what is owed, and the rest of it is returned and recorded.
- **Printed rental agreement** in A4 with the renter, car, period, kilometres and fuel, prices, charges, the condition and photos out and in, the company's terms and the signature lines.
- **Fines:** traffic fines by car and date. The app finds who had the car at that time from the contracts and can charge the fine to the renter's account.
- **Maintenance:** services, oil, tyres, brakes, batteries, repairs, accidents and washes with their cost. Open work keeps the car off the rental list until it is done, and the next service is set when it is.
- **Seasons:** surcharges or discounts by percentage for set dates, such as summer, Ramadan or national holidays.
- **Deliveries:** delivering cars to renters, collecting them, transfers between branches and taking them to service, by driver and time, with WhatsApp confirmations and reminders.
- **Messages:** WhatsApp messages for a new contract, a reservation, a return reminder, an overdue car and a thank-you, in the company's own words.
- **Printing**
  - 80 mm or 58 mm thermal receipts with the logo, the contract and the plate, in one to three copies.
  - A4 rental agreements, tax invoices and customer statements.
  - Direct printing to a network receipt printer (ESC/POS on port 9100), with a test print and the cash drawer.
- **Customers:** found by phone, ID or licence, with their contracts, invoices, fines and deliveries, a discount, a prepaid balance with a bonus, business details (CR and VAT number, checked) for companies, payments on account and a statement.
- **Company server for several devices**
  - Turn on the company server on the Windows PC in Settings › Company server. It shows its addresses, a pairing code and a QR code.
  - Counters at each desk and agents' phones on the same network connect by scanning the code, finding the server on the network or typing its address. They then read and write the PC's database, so every device sees the same fleet and contracts.
  - ZATCA signing and reporting run on the server for every device.
- **Staff:** managers, rental agents, drivers, mechanics, washers and accountants, with working hours, salary and commission. With one person, nothing asks for staff.
- **Saudi Arabia (ZATCA)**
  - Tax invoices with the QR code.
  - Phase 2 (Fatoora): connect the device with an OTP, each invoice is signed and reported, and voiding a signed invoice issues a credit note, as in Quantum POS.
- **Reports** with PDF export: contracts, revenue by kind, fleet use and profit by car, fines, deposits held, deliveries, staff, customers, sales, tax, expenses, purchases, receivables, payables and stock of supplies.
- **Purchases and expenses** with suppliers. Maintenance costs count as expenses.
- **Backup and restore** of the whole database to a single file.

## Windows

- **Install:** `quantum-car-rental-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumCarRental`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- **Company server:** listens on port 8787 (changeable) and answers discovery on UDP 8788. Windows may ask to allow it through the firewall the first time.
- `QUANTUM_CAR_RENTAL_DB` set to a file path makes the app use that database file instead.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings.

You can use the app for free, including to run a rental company or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-car-rental.iss`](installer/quantum-car-rental.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.
- [`.github/workflows/screenshots.yml`](.github/workflows/screenshots.yml) takes the store and website screenshots on an Android emulator, in English and Arabic.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name car_rental_manager --platforms android .
flutter pub get
flutter run
```
