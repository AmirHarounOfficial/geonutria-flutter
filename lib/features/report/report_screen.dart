import 'package:flutter/material.dart';

import 'export_report_sheet.dart';

/// Legacy tab entry kept for callers that still embed the report as a
/// screen; it hosts the same panel as [showExportReportSheet].
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      ExportReportPanel(deps: ExportReportDeps.of(context));
}
