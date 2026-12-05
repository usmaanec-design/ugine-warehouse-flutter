import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ugine_warehouse_tracker/core/utils/text_direction_utils.dart';
import 'package:ugine_warehouse_tracker/models/invoice.dart';
import 'package:ugine_warehouse_tracker/models/invoice_template_config.dart';
import 'package:ugine_warehouse_tracker/services/excel_service.dart';
import 'package:ugine_warehouse_tracker/services/firestore_inventory_service.dart';
import 'package:ugine_warehouse_tracker/services/invoice_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TextDirectionUtils', () {
    test('detects Arabic RTL and converts Arabic-Indic digits', () {
      expect(
        TextDirectionUtils.containsArabic(
            'مؤسسة أرض الليزر شركة الشموع العرب المحدودة'),
        isTrue,
      );
      expect(TextDirectionUtils.containsArabic('UASG24SH'), isFalse);
      expect(TextDirectionUtils.normalizeDigits('١٢٣٤٥'), '12345');
      expect(TextDirectionUtils.normalizeDigits('QTY: ٠٩٨'), 'QTY: 098');
    });
  });

  group('Multi-Warehouse Stock Allocation', () {
    test('allocates preferred warehouse first and spills over ascending', () {
      final res = FirestoreInventoryService.allocateStock(
        warehouseQuantities: {'10': 5, '26': 4, '19': 3},
        preferredWarehouse: '26',
        quantity: 8,
      );
      expect(res.success, isTrue);
      expect(res.allocations.length, 2);
      expect(res.allocations[0].warehouseNumber, '26');
      expect(res.allocations[0].quantity, 4);
      expect(res.allocations[1].warehouseNumber, '10');
      expect(res.allocations[1].quantity, 4);
      expect(res.nextMap['10'], 1);
      expect(res.nextMap['19'], 3);
      expect(res.nextMap.containsKey('26'), isFalse);
    });

    test('rejects overselling with exact error message', () {
      final res = FirestoreInventoryService.allocateStock(
        warehouseQuantities: {'10': 2},
        preferredWarehouse: '10',
        quantity: 5,
      );
      expect(res.success, isFalse);
      expect(
        res.error,
        'Only 2 unit(s) are available in warehouse stock. Cannot process 5.',
      );
    });
  });

  group('FirestoreInventoryService Local Engine', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('sequential S-1, P-1, R-1 numbering and invoice edit/delete stock math',
        () async {
      final svc = FirestoreInventoryService(useFirebase: false);
      await svc.ensureInitialized();

      // Purchase 10 units in WH #10 -> P-1
      final pRes = await svc.purchaseMultipleItems(
        supplierName: 'Ugine Factory',
        purchaseDate: '2026-12-04',
        transactionType: 'Purchase',
        purchaseItems: const [
          PurchaseLineInput(
            modelNumber: 'UASG24SH',
            itemName: 'Ugine Split AC 24K',
            warehouseNumber: '10',
            quantity: 10,
          ),
        ],
      );
      expect(pRes.success, isTrue);
      expect(pRes.data!.invoiceNumber, 'P-1');
      expect(svc.currentItems.first.quantity, 10);

      // Sell 4 units -> S-1
      final sRes = await svc.sellMultipleItems(
        customerName: 'مؤسسة أرض الليزر',
        saleDate: '2026-12-04',
        saleItems: const [
          SaleLineInput(
            modelNumber: 'UASG24SH',
            itemName: 'Ugine Split AC 24K',
            warehouseNumber: '10',
            quantity: 4,
          ),
        ],
      );
      expect(sRes.success, isTrue);
      expect(sRes.data!.invoiceNumber, 'S-1');

      // Stock should now be 6
      final inWhAfterSale =
          svc.currentItems.firstWhere((e) => e.isInWarehouse).quantity;
      expect(inWhAfterSale, 6);

      // Edit S-1 from 4 -> 7 (delta +3, stock should drop to 3)
      final editedInv = sRes.data!.copyWith(
        items: const [
          InvoiceLineItem(
            modelNumber: 'UASG24SH',
            itemName: 'Ugine Split AC 24K',
            warehouseNumber: '10',
            quantity: 7,
          ),
        ],
      );
      final editRes = await svc.updateInvoice('S-1', editedInv);
      expect(editRes.success, isTrue);
      expect(
        svc.currentItems.firstWhere((e) => e.isInWarehouse).quantity,
        3,
      );

      // Return 2 units -> R-1 (stock should rise to 5)
      final rRes = await svc.purchaseMultipleItems(
        supplierName: 'مؤسسة أرض الليزر',
        purchaseDate: '2026-12-04',
        transactionType: 'Return',
        purchaseItems: const [
          PurchaseLineInput(
            modelNumber: 'UASG24SH',
            itemName: 'Ugine Split AC 24K',
            warehouseNumber: '10',
            quantity: 2,
          ),
        ],
      );
      expect(rRes.success, isTrue);
      expect(rRes.data!.invoiceNumber, 'R-1');
      expect(
        svc.currentItems.firstWhere((e) => e.isInWarehouse).quantity,
        5,
      );

      // Delete S-1 -> restores 7 units -> stock becomes 12
      final delRes = await svc.deleteInvoice('S-1');
      expect(delRes.success, isTrue);
      expect(
        svc.currentItems.firstWhere((e) => e.isInWarehouse).quantity,
        12,
      );
    });

    test('parses and imports exact 15-column multi-warehouse Excel sheet',
        () async {
      final excel = Excel.createExcel();
      final sheet = excel[excel.getDefaultSheet()!];
      sheet.appendRow([
        TextCellValue('SR #'),
        TextCellValue('Model Number'),
        TextCellValue('Item Name'),
        TextCellValue('Total Quantity'),
        TextCellValue('Purchase Total'),
        TextCellValue('Return Total'),
        TextCellValue('Sold Net'),
        TextCellValue('Primary Warehouse'),
        TextCellValue('Date Added'),
        TextCellValue('Notes'),
        TextCellValue('WH #10'),
        TextCellValue('WH #26'),
        TextCellValue('WH #25'),
        TextCellValue('WH #21'),
        TextCellValue('WH #19'),
      ]);
      sheet.appendRow([
        IntCellValue(1),
        TextCellValue('10907'),
        TextCellValue('CM SINKS, PUNTO QUADRO 116X50X 2V'),
        IntCellValue(7),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        TextCellValue('19'),
        TextCellValue('2026-08-07'),
        TextCellValue(''),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(7),
      ]);
      sheet.appendRow([
        IntCellValue(2),
        TextCellValue('AL-H32VC'),
        TextCellValue('ALGOR, VTC HOB, 2Z'),
        IntCellValue(16),
        IntCellValue(11),
        IntCellValue(0),
        IntCellValue(1),
        TextCellValue('19'),
        TextCellValue('2026-08-07'),
        TextCellValue('Multi WH'),
        IntCellValue(6),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(10),
      ]);

      final bytes = Uint8List.fromList(excel.encode()!);
      final rows =
          ExcelService.parseExcelBytes(bytes, defaultWarehouse: '10');
      expect(rows.length, 3); // 1 row for 10907 (WH 19), 2 rows for AL-H32VC (WH 10 + WH 19)

      final svc = FirestoreInventoryService(useFirebase: false);
      await svc.ensureInitialized();
      final res = await svc.importBulkItems(rows, replaceExistingStock: true);
      expect(res.success, isTrue);

      final item1 = svc.currentItems.firstWhere((i) => i.modelNumber == '10907');
      expect(item1.quantity, 7);
      expect(item1.warehouseNumber, '19');
      expect(item1.dateAdded, '2026-08-07');

      final item2 =
          svc.currentItems.firstWhere((i) => i.modelNumber == 'AL-H32VC');
      expect(item2.quantity, 16);
      expect(item2.effectiveWarehouseQuantities['10'], 6);
      expect(item2.effectiveWarehouseQuantities['19'], 10);
      expect(item2.notes, 'Multi WH');
    });

    test('handles SheetJS numFmtId=56 styles.xml error via direct XML fallback',
        () {
      // Build a real .xlsx zip containing a broken styles.xml with numFmtId="56"
      final archive = Archive();
      const stylesXml =
          '<?xml version="1.0" encoding="UTF-8"?><styleSheet><numFmts count="1"><numFmt numFmtId="56" formatCode="General"/></numFmts></styleSheet>';
      const sharedStringsXml =
          '<?xml version="1.0" encoding="UTF-8"?><sst><si><t>Model Number</t></si><si><t>Item Name</t></si><si><t>WH #19</t></si><si><t>10907</t></si><si><t>CM SINKS</t></si></sst>';
      const sheetXml =
          '<?xml version="1.0" encoding="UTF-8"?><worksheet><sheetData>'
          '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>'
          '<row r="2"><c r="A2" t="s"><v>3</v></c><c r="B2" t="s"><v>4</v></c><c r="C2"><v>7</v></c></row>'
          '</sheetData></worksheet>';

      void addStr(String name, String content) {
        final b = utf8.encode(content);
        archive.addFile(ArchiveFile(name, b.length, b));
      }

      addStr('xl/styles.xml', stylesXml);
      addStr('xl/sharedStrings.xml', sharedStringsXml);
      addStr('xl/worksheets/sheet1.xml', sheetXml);

      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
      final rows =
          ExcelService.parseExcelBytes(zipBytes, defaultWarehouse: '10');
      expect(rows.length, 1);
      expect(rows.first.modelNumber, '10907');
      expect(rows.first.itemName, 'CM SINKS');
      expect(rows.first.warehouseNumber, '19');
      expect(rows.first.quantity, 7);
    });
  });

  group('InvoicePdfService', () {
    test('generates valid PDF bytes for all 6 templates (A4 and Thermal 80mm)',
        () async {
      final inv = Invoice(
        invoiceNumber: 'S-99',
        invoiceType: 'Sold',
        customerName: 'شركة النور للتجارة',
        saleDate: '2026-12-04',
        createdAt: '2026-12-04T12:00:00Z',
        vehicleType: 'Vehicle#',
        vehicleNumber: 'KSA-1234',
        notes: 'Test note',
        isModified: true,
        lastModifiedBy: 'Admin',
        items: const [
          InvoiceLineItem(
            modelNumber: 'UG-AC-18',
            itemName: 'مكيف يوجين 18000',
            warehouseNumber: '10',
            quantity: 5,
          ),
        ],
        totalQuantity: 5,
      );

      for (final preset in kInvoiceTemplatePresets) {
        final a4Bytes = await InvoicePdfService.buildInvoicePdf(
          inv,
          config: InvoiceTemplateConfig.presetById(preset.id),
        );
        expect(a4Bytes.length, greaterThan(1000));

        final thermalBytes = await InvoicePdfService.buildInvoicePdf(
          inv,
          config: InvoiceTemplateConfig.presetById(preset.id)
              .copyWith(paperSize: 'Thermal 80mm'),
        );
        expect(thermalBytes.length, greaterThan(1000));
      }
    });
  });
}
