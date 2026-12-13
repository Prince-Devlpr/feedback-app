import 'package:csv/csv.dart';

import '../../domain/entities/feedback_entry.dart';

/// Builds the export CSV.
///
/// Pure and synchronous so the exact bytes can be asserted in unit tests.
class CsvBuilder {
  const CsvBuilder._();

  /// The column headers required by the assignment, in order. The export test
  /// pins these strings, because a reader of the file depends on them.
  static const List<String> headers = <String>[
    'Device Owner',
    'User Details',
    'Bug/Issue',
    'User Device',
    'Description and Media Links',
  ];

  /// Characters a spreadsheet treats as the start of a formula.
  static const Set<String> _formulaTriggers = {'=', '+', '-', '@', '\t', '\r'};

  /// Excel only reads UTF-8 reliably when the file starts with a byte order
  /// mark, and the exported data contains names from every alphabet. The BOM
  /// is therefore included; `csv`, `pandas` and LibreOffice all skip it.
  static const String utf8Bom = '﻿';

  /// Quoting, escaping of embedded quotes and embedded newlines are handled by
  /// [CsvEncoder]: that is the component that knows the RFC 4180 grammar, so
  /// no hand-rolled escaping happens in this class.

  /// `\r\n` is what spreadsheet software expects, and it is also what RFC 4180
  /// specifies.
  static const String eol = '\r\n';

  /// Renders [entries] as a CSV document, including the BOM and the header
  /// row. An empty list produces a header-only file so the owner still gets a
  /// valid, openable export.
  static String build(List<FeedbackEntry> entries) {
    final rows = <List<String>>[
      headers,
      for (final entry in entries) row(entry),
    ];

    const encoder = CsvEncoder(
      lineDelimiter: eol,
      addBom: true,
      quoteMode: QuoteMode.necessary,
    );
    return encoder.convert(rows);
  }

  /// One data row, already neutralised.
  static List<String> row(FeedbackEntry entry) {
    return <String>[
      sanitizeCell(entry.ownerCsvLabel),
      sanitizeCell(entry.submitter.csvLabel),
      sanitizeCell(
        '${entry.summary}\n'
        'Submitted: ${entry.createdAt.toUtc().toIso8601String()}',
      ),
      sanitizeCell(entry.device.csvLabel),
      sanitizeCell(_descriptionAndMedia(entry)),
    ];
  }

  static String _descriptionAndMedia(FeedbackEntry entry) {
    final buffer = StringBuffer(entry.description.trim());
    if (entry.attachments.isEmpty) {
      buffer.write('\n\nAttachments: none');
    } else {
      buffer.write('\n\nAttachments (${entry.attachments.length}):');
      for (final attachment in entry.attachments) {
        buffer.write('\n${attachment.csvReference}');
      }
    }
    return buffer.toString();
  }

  /// Neutralises spreadsheet formula injection and strips control characters.
  ///
  /// A cell whose first meaningful character is one of [_formulaTriggers] is
  /// prefixed with an apostrophe, which spreadsheet applications read as
  /// "treat the rest as text". Only the start of the cell matters, because
  /// that is the only position a formula can begin — but the check looks past
  /// leading whitespace, since that is trimmed before evaluation.
  ///
  /// The visible cost is that a phone number typed as `+1 555 0100` is
  /// exported as `'+1 555 0100`. That is the accepted trade-off: a phone
  /// number that reads slightly oddly beats a cell that executes.
  ///
  /// Quoting, doubling of embedded quotes and the handling of embedded
  /// newlines are left to the CSV encoder, which is the component that knows
  /// the grammar.
  static String sanitizeCell(String value) {
    final cleaned = value.replaceAll(
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'),
      '',
    );
    if (cleaned.isEmpty) return cleaned;

    if (_formulaTriggers.contains(cleaned[0])) return "'$cleaned";

    final firstMeaningful = cleaned.replaceFirst(RegExp(r'^[ \t\r\n]+'), '');
    if (firstMeaningful.isEmpty) return cleaned.trim();
    if (_formulaTriggers.contains(firstMeaningful[0])) {
      return "'$cleaned";
    }
    return cleaned;
  }
}
