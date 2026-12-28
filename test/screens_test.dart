import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_rental_manager/app_state.dart';
import 'package:car_rental_manager/db.dart';
import 'package:car_rental_manager/device.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/samples.dart';
import 'package:car_rental_manager/screens/appointments.dart';
import 'package:car_rental_manager/screens/calendar.dart';
import 'package:car_rental_manager/screens/clients.dart';
import 'package:car_rental_manager/screens/contract_form.dart';
import 'package:car_rental_manager/screens/contracts.dart';
import 'package:car_rental_manager/screens/expenses.dart';
import 'package:car_rental_manager/screens/fleet_ops.dart';
import 'package:car_rental_manager/screens/home.dart';
import 'package:car_rental_manager/screens/invoice.dart';
import 'package:car_rental_manager/screens/invoices.dart';
import 'package:car_rental_manager/screens/onboarding.dart';
import 'package:car_rental_manager/screens/parties.dart';
import 'package:car_rental_manager/screens/products.dart';
import 'package:car_rental_manager/screens/purchases.dart';
import 'package:car_rental_manager/screens/reports.dart';
import 'package:car_rental_manager/screens/sell.dart';
import 'package:car_rental_manager/screens/server.dart';
import 'package:car_rental_manager/screens/settings.dart';
import 'package:car_rental_manager/screens/staff.dart';
import 'package:car_rental_manager/screens/vehicles.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party client;
  late Staff driver;
  late Vehicle car, car2;
  late Contract open, reserved;
  late int closedId, invoiceId, fineId;
  late Maintenance service;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Car Rental', packageName: 'car_rental_manager', version: '1.0.0', buildNumber: '1', buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await app.set('lang', 'en');
    await app.set('store_name', 'Fast Lane Car Rental and Limousine Services');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_staff', '1');
    await app.set('branches', 'Riyadh Olaya\nKing Khalid Airport');
    await addSamplePriceList();
    await addSampleSeasons();
    final me = Staff(name: 'Huda Alharbi', role: 'agent', commission: 5);
    await Db.saveStaff(me);
    driver = Staff(name: 'Sami the driver', role: 'driver');
    await Db.saveStaff(driver);
    await app.set('main_staff_id', '${me.id}');
    client = Party(
      kind: 'C',
      name: 'Abdulrahman Mohammed Abdullah Alqahtani',
      phone: '0500000001',
      address: 'King Fahd Road, Riyadh',
      note: 'Prefers automatic SUVs',
      discountPct: 10,
      idType: 'national',
      idNo: '1012345678',
      idExpiry: DateTime.now().add(const Duration(days: 900)),
      nationality: 'Saudi',
      birthDate: DateTime(1988, 4, 2),
      licenceNo: 'L-1012345678',
      licenceExpiry: DateTime.now().add(const Duration(days: 20)),
    );
    await Db.saveParty(client);
    await Db.topUp(client.id!, 200, 20);
    await Db.saveParty(Party(kind: 'C', name: 'Al Noor Trading Company', vatNo: '300000000000003', crNo: '1010101010', contact: 'Omar'));
    await Db.saveParty(Party(kind: 'S', name: 'Gulf Auto Parts'));
    car = Vehicle(
        plate: 'ABC 1234',
        vin: '4T1BF1FK5CU123456',
        make: 'Toyota',
        model: 'Land Cruiser Prado',
        year: 2024,
        color: 'Pearl white',
        category: 'suv',
        transmission: 'auto',
        seats: 7,
        fuel: 'petrol',
        tank: 87,
        mileage: 24500,
        rateDay: 450,
        rateWeek: 2700,
        rateMonth: 9500,
        kmDay: 300,
        extraKm: 0.75,
        deposit: 2000,
        branch: 'Riyadh Olaya',
        insuranceExpiry: DateTime.now().add(const Duration(days: 12)),
        registrationExpiry: DateTime.now().add(const Duration(days: 300)),
        nextServiceKm: 30000);
    await Db.saveVehicle(car);
    car2 = Vehicle(plate: 'XYZ 987', make: 'Hyundai', model: 'Accent', year: 2023, category: 'economy', mileage: 41000, rateDay: 140, kmDay: 250, extraKm: 0.4, deposit: 500);
    await Db.saveVehicle(car2);
    await Db.saveVehicle(Vehicle(plate: 'KSA 555', make: 'Kia', model: 'Carnival', year: 2022, category: 'van', status: 'maintenance', rateDay: 380));
    final now = DateTime.now();
    Contract terms(Vehicle v, DateTime out, int days) => Contract(
          date: out,
          partyId: client.id,
          vehicleId: v.id,
          staffId: me.id,
          branchOut: 'Riyadh Olaya',
          branchIn: 'King Khalid Airport',
          outAt: out,
          dueAt: out.add(Duration(days: days)),
          rateDay: v.rateDay,
          rateWeek: v.rateWeek,
          rateMonth: v.rateMonth,
          kmDay: v.kmDay,
          extraKm: v.extraKm,
          kmOut: v.mileage,
          fuelOut: 8,
          deposit: v.deposit,
          driver2: 'Faisal Alqahtani',
          damageOut: {'rear_bumper': 'scratch', 'front_left_door': 'dent'},
          note: 'Customer asked for a child seat on the right side',
          items: [
            ContractItem(name: 'Child seat', kind: 'daily', qty: 1, price: 20),
            ContractItem(name: 'GPS navigation', kind: 'daily', qty: 1, price: 25),
            ContractItem(name: 'Airport delivery', kind: 'once', qty: 1, price: 100),
          ],
        );
    open = terms(car, now.subtract(const Duration(days: 4)), 3);
    await Db.startContract(open);
    reserved = terms(car2, now.add(const Duration(days: 2)), 5)..status = 'reserved';
    await Db.saveContract(reserved);
    final closed = terms(car2, now.subtract(const Duration(days: 20)), 4);
    await Db.startContract(closed);
    closed
      ..returnedAt = now.subtract(const Duration(days: 16))
      ..kmIn = car2.mileage + 1350
      ..fuelIn = 5
      ..damageIn = {'rear_bumper': 'scratch', 'front_left_door': 'dent', 'windscreen': 'chip'};
    await Db.returnContract(closed);
    closedId = closed.id!;
    invoiceId = await Db.saveSale(Sale(
      date: now,
      partyId: client.id,
      staffId: me.id,
      subtotal: 1000,
      tax: 150,
      total: 1150,
      paid: 600,
      method: 'cash',
      contractId: closedId,
      vehicleId: car2.id,
      mileage: car2.mileage + 1350,
      items: [
        SaleItem(name: 'Rent: 4 days', qty: 4, price: 140, cost: 0, kind: 'rent'),
        SaleItem(name: 'Extra kilometres', qty: 350, price: 0.4, cost: 0, kind: 'km'),
        SaleItem(name: 'Child seat', qty: 4, price: 20, cost: 0, kind: 'daily'),
        SaleItem(name: 'Windscreen chip', qty: 1, price: 220, cost: 0, kind: 'damage'),
      ],
    ));
    final fine = Fine(date: closed.outAt.add(const Duration(days: 1)), vehicleId: car2.id, amount: 300, number: 'SAHER-20261201', description: 'Speeding on King Fahd Road');
    await Db.saveFine(fine);
    fineId = fine.id!;
    service = Maintenance(vehicleId: car.id!, date: now.subtract(const Duration(days: 30)), km: 20000, kind: 'service', cost: 650, done: true, note: 'Oil, filters and brake check');
    await Db.saveMaintenance(service);
    await Db.saveAppointment(Appointment(
        start: now, name: client.name, partyId: client.id, staffId: driver.id, kind: 'delivery', contractId: reserved.id, vehicleId: car2.id, address: 'Olaya'));
    await Db.saveAppointment(
        Appointment(start: now.add(const Duration(hours: 2)), name: 'Mona', kind: 'collection', note: 'Collect from the hotel lobby', address: 'Hilton Riyadh'));
    await Db.savePurchase(
        Purchase(date: now, total: 300, paid: 300, items: [PurchaseItem(name: 'Engine oil 5W-30', qty: 12, cost: 25)]),
        updateCost: false);
    await Db.saveExpense(Expense(date: now, category: 'Electricity', amount: 900));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    cart.setCustomer(client);
    cart.setVehicle(car);
    cart.add(Product(id: 1, name: 'Child seat', price: 20, kind: 'daily'), qty: 3);
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'new contract': () => ContractForm(customer: client, vehicle: car2, start: true),
    'new reservation': () => ContractForm(customer: client, vehicle: car2, from: DateTime.now().add(const Duration(days: 9))),
    'edit reservation': () => ContractForm(contract: reserved),
    'contracts': () => const ContractsScreen(),
    'reservations': () => const ContractsScreen(tab: 0),
    'overdue': () => const ContractsScreen(filter: 'overdue'),
    'contract': () => ContractScreen(id: open.id!),
    'just opened': () => ContractScreen(id: open.id!, justOpened: true),
    'closed contract': () => ContractScreen(id: closedId),
    'reservation': () => ContractScreen(id: reserved.id!),
    'return': () => ReturnScreen(contract: open, vehicle: car),
    'availability': () => const CalendarScreen(),
    'fleet': () => const VehiclesScreen(),
    'needs attention': () => const VehiclesScreen(attention: true),
    'vehicle': () => VehicleScreen(id: car.id!),
    'vehicle form': () => VehicleForm(vehicle: car),
    'new vehicle': () => const VehicleForm(),
    'fines': () => const FinesScreen(),
    'fine form': () => FineForm(vehicle: car2, fine: Fine(id: fineId, date: DateTime.now(), vehicleId: car2.id, amount: 300)),
    'new fine': () => FineForm(vehicle: car),
    'maintenance': () => const MaintenanceScreen(),
    'maintenance form': () => MaintenanceForm(vehicle: car, record: service),
    'seasons': () => const SeasonsScreen(),
    'counter sale': () => SellScreen(customer: client, vehicle: car),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: invoiceId),
    'just invoiced': () => InvoiceScreen(id: invoiceId, justSold: true, change: 5),
    'invoices': () => const InvoicesScreen(),
    'clients': () => const ClientsScreen(),
    'client': () => ClientScreen(id: client.id!),
    'client form': () => ClientForm(client: client),
    'price list': () => const ProductsScreen(),
    'extra form': () => ProductForm(product: Product(name: 'Child seat', kind: 'daily', price: 20)),
    'supply form': () => ProductForm(product: Product(name: 'Wiper blades', kind: 'part', price: 45, trackStock: true, stock: 5)),
    'schedule': () => const AppointmentsScreen(),
    'booking form': () => AppointmentForm(day: DateTime.now(), client: client, kind: 'delivery', contractId: reserved.id, vehicleId: car2.id),
    'purchase form': () => const PurchaseForm(),
    'expenses': () => const ExpensesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: driver),
    'suppliers': () => const PartiesScreen(kind: 'S'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
    'shop server': () => const ServerScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          if (Platform.environment['DUMP_ERRORS'] == '1') {
            final original = FlutterError.onError;
            FlutterError.onError = (d) {
              FlutterError.dumpErrorToConsole(d, forceReport: true);
              original?.call(d);
            };
          }
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  Future<void> openTabs(WidgetTester tester, Widget screen, int tabs) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: screen));
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    expect(find.byType(Tab), findsNWidgets(tabs));
    for (var tab = 1; tab < tabs; tab++) {
      await tester.ensureVisible(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byType(Tab).at(tab));
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  }

  testWidgets('the customer opens each tab', (tester) => openTabs(tester, ClientScreen(id: client.id!), 5));
  testWidgets('the contracts open each tab', (tester) => openTabs(tester, const ContractsScreen(), 3));

  test('every string has English and Arabic', () {
    for (final k in ['cs_open', 'dmg_front_bumper', 'server', 'top_up', 'contract_msg', 'kind_daily', 'vin', 'extra_km']) {
      expect(app.tIn('en', k), isNot(k));
      expect(app.tIn('ar', k), isNot(app.tIn('en', k)));
    }
  });
}
