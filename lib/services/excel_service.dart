import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:xml/xml.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/text_direction_utils.dart';
import '../core/utils/web_download_utils.dart';
import '../models/invoice.dart';
import '../models/model_summary.dart';
import 'firestore_inventory_service.dart';

class ExcelService {
  ExcelService._();

  static const _mimeXlsx =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static String _cleanHeader(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int? _findColumnIndex(
    List<String> cleanedHeaders,
    List<String> keys, {
    Set<int> excludeCols = const {},
  }) {
    // 1. Exact match
    for (final k in keys) {
      final cleanK = _cleanHeader(k);
      for (var i = 0; i < cleanedHeaders.length; i++) {
        if (excludeCols.contains(i)) continue;
        if (cleanedHeaders[i] == cleanK) return i;
      }
    }
    // 2. Substring match
    for (final k in keys) {
      final cleanK = _cleanHeader(k);
      for (var i = 0; i < cleanedHeaders.length; i++) {
        if (excludeCols.contains(i)) continue;
        final h = cleanedHeaders[i];
        if (h.isNotEmpty && (h.contains(cleanK) || cleanK.contains(h))) {
          return i;
        }
      }
    }
    return null;
  }

  static String _cellString(Data? cell) {
    if (cell == null || cell.value == null) return '';
    return cell.value.toString().trim();
  }

  static int _parseQty(String raw) {
    final normalized = TextDirectionUtils.normalizeDigits(raw);
    final match = RegExp(r'-?\d+(\.\d+)?').firstMatch(normalized)?.group(0);
    final parsed = double.tryParse(match ?? '');
    if (parsed == null || parsed <= 0) return 0;
    return parsed.round();
  }

  static String? _parseDateString(String raw) {
    final trimmed = TextDirectionUtils.normalizeDigits(raw.trim());
    if (trimmed.isEmpty) return null;
    // Match YYYY-MM-DD (including ISO timestamps like 2026-08-07T00:00:00.000)
    final iso = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(trimmed)?.group(1);
    if (iso != null) return iso;
    return null;
  }

  static int _colLettersToIndex(String ref) {
    final letters = RegExp(r'^[A-Za-z]+').firstMatch(ref)?.group(0) ?? '';
    var col = 0;
    for (final code in letters.toUpperCase().codeUnits) {
      col = col * 26 + (code - 64);
    }
    return col > 0 ? col - 1 : 0;
  }

  /// Bulletproof direct ZIP + XML .xlsx reader that bypasses xl/styles.xml
  /// (fixes `Exception: custom numFmtId starts at 164 but found a value of 56`
  /// common in SheetJS / Excel / LibreOffice exports).
  static List<List<String>> _decodeXlsxDirectXml(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    // 1. Parse sharedStrings.xml if present
    final sharedStrings = <String>[];
    final ssFile = archive.files.cast<ArchiveFile?>().firstWhere(
          (f) => f!.name.toLowerCase() == 'xl/sharedstrings.xml',
          orElse: () => null,
        );
    if (ssFile != null && ssFile.content is List<int>) {
      final ssXml =
          XmlDocument.parse(utf8.decode(ssFile.content as List<int>, allowMalformed: true));
      for (final si in ssXml.findAllElements('si')) {
        final text = si.findAllElements('t').map((t) => t.innerText).join();
        sharedStrings.add(text);
      }
    }

    // 2. Locate first worksheet XML
    final sheetFiles = archive.files
        .where((f) =>
            f.isFile &&
            RegExp(r'^xl/worksheets/sheet\d+\.xml$', caseSensitive: false)
                .hasMatch(f.name))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    if (sheetFiles.isEmpty) return [];
    final sheetBytes = sheetFiles.first.content as List<int>;
    final sheetXml =
        XmlDocument.parse(utf8.decode(sheetBytes, allowMalformed: true));

    final rows = <List<String>>[];
    for (final rowEl in sheetXml.findAllElements('row')) {
      final cellMap = <int, String>{};
      var maxCol = -1;
      var fallbackCol = 0;

      for (final cEl in rowEl.findElements('c')) {
        final ref = cEl.getAttribute('r') ?? '';
        final colIdx = ref.isNotEmpty ? _colLettersToIndex(ref) : fallbackCol;
        fallbackCol = colIdx + 1;
        if (colIdx > maxCol) maxCol = colIdx;

        final type = cEl.getAttribute('t') ?? '';
        String value = '';
        if (type == 's') {
          final vText = cEl.getElement('v')?.innerText.trim() ?? '';
          final idx = int.tryParse(vText);
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            value = sharedStrings[idx];
          }
        } else if (type == 'inlineStr') {
          value = cEl.findAllElements('t').map((t) => t.innerText).join();
        } else {
          value = cEl.getElement('v')?.innerText ?? '';
        }
        cellMap[colIdx] = value.trim();
      }

      if (maxCol >= 0) {
        rows.add(List.generate(maxCol + 1, (i) => cellMap[i] ?? ''));
      }
    }

    return rows;
  }

  /// Extracts raw string rows from .xlsx bytes, automatically falling back to
  /// direct XML parsing if the `excel` package fails on xl/styles.xml.
  static List<List<String>> _extractRows(Uint8List bytes) {
    try {
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isNotEmpty) {
        final sheet = excel.tables.values.first;
        if (sheet.rows.isNotEmpty) {
          return sheet.rows
              .map((row) => row.map(_cellString).toList())
              .toList();
        }
      }
    } catch (_) {
      // Fallback to style-independent direct XML reader
    }
    return _decodeXlsxDirectXml(bytes);
  }

  /// Smart fuzzy column header parser supporting BOTH:
  /// 1. Full 15-column multi-warehouse matrix (SR #, Model Number, Item Name,
  ///    Total Quantity, Purchase Total, Return Total, Sold Net, Primary Warehouse,
  ///    Date Added, Notes, WH #10, WH #26, WH #25, WH #21, WH #19)
  /// 2. Simple 5-column stock sheets (oracle code, modelnumber, item name, quantity, warehouse number)
  static List<BulkImportRow> parseExcelBytes(
    Uint8List bytes, {
    required String defaultWarehouse,
  }) {
    final allRows = _extractRows(bytes);
    if (allRows.length < 2) return [];

    final headerRow = allRows.first;
    final cleanedHeaders = headerRow.map(_cleanHeader).toList();

    // Detect per-warehouse matrix columns first: WH #10, WH #26, WH #25, WH #21, WH #19
    final whMatrixCols = <String, int>{};
    for (var i = 0; i < cleanedHeaders.length; i++) {
      final h = cleanedHeaders[i];
      for (final wh in kWarehouses) {
        if (h == 'wh$wh' || h == 'warehouse$wh' || h == 'whno$wh') {
          whMatrixCols[wh] = i;
        }
      }
    }
    final matrixColIndices = whMatrixCols.values.toSet();

    final modelCol = _findColumnIndex(
      cleanedHeaders,
      [
        'modelnumber',
        'model_number',
        'modelno',
        'model',
        'itemcode',
        'code',
        'sku',
        'partnumber',
        'serial',
      ],
      excludeCols: matrixColIndices,
    );
    final nameCol = _findColumnIndex(
      cleanedHeaders,
      [
        'itemname',
        'item',
        'name',
        'description',
        'desc',
        'title',
        'product',
        'details',
      ],
      excludeCols: matrixColIndices,
    );
    final whCol = _findColumnIndex(
      cleanedHeaders,
      [
        'primarywarehouse',
        'warehousenumber',
        'warehouse',
        'whno',
        'wh',
        'store',
        'godown',
        'location',
      ],
      excludeCols: matrixColIndices,
    );
    final qtyCol = _findColumnIndex(
      cleanedHeaders,
      [
        'totalquantity',
        'quantity',
        'qty',
        'count',
        'amount',
        'units',
        'pcs',
        'pieces',
        'total',
        'stock',
      ],
      excludeCols: matrixColIndices,
    );
    final dateCol = _findColumnIndex(
      cleanedHeaders,
      ['dateadded', 'addeddate', 'date'],
      excludeCols: matrixColIndices,
    );
    final notesCol = _findColumnIndex(
      cleanedHeaders,
      ['notes', 'note', 'remarks', 'comment', 'memo', 'info'],
      excludeCols: matrixColIndices,
    );
    final oracleCol = _findColumnIndex(
      cleanedHeaders,
      ['oraclecode', 'oracle'],
      excludeCols: matrixColIndices,
    );

    final results = <BulkImportRow>[];
    for (var r = 1; r < allRows.length; r++) {
      final row = allRows[r];
      if (row.isEmpty) continue;

      String getVal(int? col) =>
          (col != null && col < row.length) ? row[col].trim() : '';

      var model = getVal(modelCol);
      if (model.isEmpty) {
        for (var cIdx = 0; cIdx < row.length; cIdx++) {
          if (matrixColIndices.contains(cIdx)) continue;
          final s = row[cIdx].trim();
          if (s.isNotEmpty) {
            model = s;
            break;
          }
        }
      }
      model = model.trim().toUpperCase();
      if (model.isEmpty) continue;

      final name = getVal(nameCol);
      final oracle = getVal(oracleCol);
      final notes = getVal(notesCol);
      final dateAdded = _parseDateString(getVal(dateCol));

      // Primary / fallback warehouse
      final rawWh = TextDirectionUtils.normalizeDigits(getVal(whCol));
      final whDigits = RegExp(r'\d+').firstMatch(rawWh)?.group(0);
      final fallbackWh = (whDigits != null && whDigits.isNotEmpty)
          ? whDigits
          : defaultWarehouse;

      if (whMatrixCols.isNotEmpty) {
        // Multi-warehouse matrix mode (WH #10, #26, #25, #21, #19)
        var addedAnyWh = false;
        for (final entry in whMatrixCols.entries) {
          final whQty = _parseQty(getVal(entry.value));
          if (whQty > 0) {
            results.add(BulkImportRow(
              modelNumber: model,
              itemName: name.isEmpty ? 'Item $model' : name,
              oracleCode: oracle,
              warehouseNumber: entry.key,
              quantity: whQty,
              notes: notes,
              dateAdded: dateAdded,
            ));
            addedAnyWh = true;
          }
        }
        // Fallback to Total Quantity + Primary Warehouse if all WH columns were 0
        if (!addedAnyWh) {
          final totalQty = _parseQty(getVal(qtyCol));
          if (totalQty > 0) {
            results.add(BulkImportRow(
              modelNumber: model,
              itemName: name.isEmpty ? 'Item $model' : name,
              oracleCode: oracle,
              warehouseNumber: fallbackWh,
              quantity: totalQty,
              notes: notes,
              dateAdded: dateAdded,
            ));
          }
        }
      } else {
        // Standard single-warehouse row mode
        final qty = _parseQty(getVal(qtyCol));
        results.add(BulkImportRow(
          modelNumber: model,
          itemName: name.isEmpty ? 'Item $model' : name,
          oracleCode: oracle,
          warehouseNumber: fallbackWh,
          quantity: qty > 0 ? qty : 1,
          notes: notes,
          dateAdded: dateAdded,
        ));
      }
    }

    return results;
  }

  /// Downloads Warehouse_Stock_Template.xlsx matching the exact 15-column Full Inventory format.
  static Future<void> downloadTemplate() async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Inventory');
    final sheet = excel['Inventory'];
    final today = AppDateUtils.today();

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
      TextCellValue(today),
      TextCellValue(''),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(7),
    ]);
    sheet.appendRow([
      IntCellValue(2),
      TextCellValue('AL-BQ30X'),
      TextCellValue('ALGOR, ELECTRIC BARBECUE, 30CM'),
      IntCellValue(26),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      TextCellValue('19'),
      TextCellValue(today),
      TextCellValue(''),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(26),
    ]);
    sheet.appendRow([
      IntCellValue(3),
      TextCellValue('UASG24SH'),
      TextCellValue('UGINE SPLIT AC 24000 BTU'),
      IntCellValue(15),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
      TextCellValue('10'),
      TextCellValue(today),
      TextCellValue('Multi-warehouse sample'),
      IntCellValue(10),
      IntCellValue(5),
      IntCellValue(0),
      IntCellValue(0),
      IntCellValue(0),
    ]);

    final encoded = excel.encode();
    if (encoded == null) return;
    await downloadBytesFile(
      bytes: Uint8List.fromList(encoded),
      filename: 'Warehouse_Stock_Template.xlsx',
      mimeType: _mimeXlsx,
    );
  }

  /// Exports Inventory catalog (Full or specific warehouse) to .xlsx.
  static Future<void> exportInventoryExcel({
    required List<ModelSummary> summaries,
    String? warehouseFilter, // null = All Warehouses
  }) async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Inventory');
    final sheet = excel['Inventory'];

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

    final filtered = warehouseFilter == null
        ? summaries
        : summaries
            .where((s) =>
                (s.warehouseBreakdown[warehouseFilter]?.inStockQuantity ?? 0) >
                0)
            .toList();

    for (var i = 0; i < filtered.length; i++) {
      final s = filtered[i];
      int whQty(String wh) => s.warehouseBreakdown[wh]?.inStockQuantity ?? 0;

      sheet.appendRow([
        IntCellValue(i + 1),
        TextCellValue(s.modelNumber),
        TextCellValue(s.itemName),
        IntCellValue(warehouseFilter == null
            ? s.totalInWarehouse
            : whQty(warehouseFilter)),
        IntCellValue(s.totalPurchased),
        IntCellValue(s.totalReturned),
        IntCellValue(s.totalSold),
        TextCellValue(s.primaryWarehouse),
        TextCellValue(s.latestDateAdded),
        TextCellValue(s.notes ?? ''),
        IntCellValue(whQty('10')),
        IntCellValue(whQty('26')),
        IntCellValue(whQty('25')),
        IntCellValue(whQty('21')),
        IntCellValue(whQty('19')),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) return;
    final scope =
        warehouseFilter == null ? 'All_Warehouses' : 'WH_$warehouseFilter';
    final filename = 'Inventory_${scope}_${AppDateUtils.today()}.xlsx';
    await downloadBytesFile(
      bytes: Uint8List.fromList(encoded),
      filename: filename,
      mimeType: _mimeXlsx,
    );
  }

  /// Exports filtered invoices flattened by line item (11 exact columns).
  static Future<void> exportInvoicesExcel({
    required List<Invoice> invoices,
    required String categoryLabel, // "Sales" | "Purchase" | "Return"
  }) async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Invoices');
    final sheet = excel['Invoices'];

    sheet.appendRow([
      TextCellValue('Invoice #'),
      TextCellValue('Type'),
      TextCellValue('Date'),
      TextCellValue('Customer / Supplier'),
      TextCellValue('Ref / Vehicle'),
      TextCellValue('SR #'),
      TextCellValue('Model Number'),
      TextCellValue('Item Name'),
      TextCellValue('Warehouse #'),
      TextCellValue('Quantity'),
      TextCellValue('Notes'),
    ]);

    for (final inv in invoices) {
      final ref = (inv.vehicleNumber != null && inv.vehicleNumber!.isNotEmpty)
          ? '${inv.vehicleType ?? 'Ref'}: ${inv.vehicleNumber}'
          : '';
      for (var i = 0; i < inv.items.length; i++) {
        final line = inv.items[i];
        sheet.appendRow([
          TextCellValue(inv.invoiceNumber),
          TextCellValue(inv.resolvedType),
          TextCellValue(inv.saleDate),
          TextCellValue(inv.customerName),
          TextCellValue(ref),
          IntCellValue(i + 1),
          TextCellValue(line.modelNumber),
          TextCellValue(line.itemName),
          TextCellValue('WH #${line.warehouseNumber}'),
          IntCellValue(line.quantity),
          TextCellValue(inv.notes ?? ''),
        ]);
      }
    }

    final encoded = excel.encode();
    if (encoded == null) return;
    final filename = '${categoryLabel}_Invoices_${AppDateUtils.today()}.xlsx';
    await downloadBytesFile(
      bytes: Uint8List.fromList(encoded),
      filename: filename,
      mimeType: _mimeXlsx,
    );
  }
}
