import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';

/// Whether Ledgerly is doing its job and the Dashboard has nothing else to
/// say: an invoice has been sent or paid, none is overdue and no update banner
/// shows. False while any of that is still being read.
final starReadyProvider = Provider<bool>((ref) {
  final invoices = ref.watch(appDataProvider).valueOrNull?.invoices;
  final update = ref.watch(updateCheckProvider);
  final updateDismissed = ref.watch(updateDismissedProvider);
  final now = ref.watch(clockProvider).now();
  return invoices != null &&
      // Drafts alone can be someone trying the app out.
      invoices.any((i) => i.status != InvoiceStatus.draft) &&
      !invoices.any((i) => i.isOverdue(now)) &&
      // While the check is still out, its banner may yet take the place.
      !update.isLoading &&
      (update.valueOrNull == null || updateDismissed);
});
