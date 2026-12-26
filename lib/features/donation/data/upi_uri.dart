import '../donation_config.dart';

/// Builds the `upi://pay?...` deep link that both the QR code and the
/// Android "Open UPI app" button use, so the two can never drift apart --
/// scanning the QR and tapping the button hand the payer the exact same
/// transaction.
///
/// Kept free of Flutter imports so the encoding rules can be unit-tested
/// without pumping a widget.
String buildUpiUri({
  String upiId = DonationConfig.upiId,
  String payeeName = DonationConfig.payeeName,
  String transactionNote = DonationConfig.transactionNote,
  int? amount,
}) {
  // Built by hand rather than via Uri(queryParameters:) because that
  // encodes spaces as '+', which several UPI apps pass through literally
  // and show as "preCine+support" on the confirmation screen.
  final params = <String, String>{
    'pa': upiId,
    'pn': payeeName,
    'cu': 'INR',
    'tn': transactionNote,
  };

  // Omitting `am` is what makes the "Any" chip work: UPI apps then present
  // an empty amount field for the payer to fill in.
  if (amount != null) {
    params['am'] = amount.toStringAsFixed(2);
  }

  final query = params.entries
      .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
      .join('&');

  return 'upi://pay?$query';
}
