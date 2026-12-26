/// Everything about the donation prompt that a maintainer would want to
/// change lives here, so nobody has to read the widgets to retarget where
/// the money goes.
class DonationConfig {
  DonationConfig._();

  /// The VPA every donation is routed to. Changing this is the only edit
  /// needed to point the Support button at a different payee.
  static const String upiId = 'mugeshkumaar@oksbi';

  /// Name the UPI app shows as the payee while confirming the payment.
  static const String payeeName = 'preCine';

  /// Note attached to the transaction, so the payer's statement says what
  /// the money was for.
  static const String transactionNote = 'preCine support';

  /// Suggested amounts, in rupees. The dialog also offers "Any", which
  /// omits the amount entirely and lets the payer type one in their UPI
  /// app.
  static const List<int> suggestedAmounts = [99, 299, 499];

  /// Pre-selected chip, matched against [suggestedAmounts].
  static const int defaultAmount = 299;

  /// Stand-in VPAs that have sat in [upiId] at some point. Anything here is
  /// treated as "not configured" so a half-finished edit can't ship a QR
  /// code that resolves to nobody -- or worse, to a stranger who happens to
  /// own the address.
  static const Set<String> _placeholders = {
    'yourname@okbank',
    'REPLACE-ME@invalid',
  };

  /// Guard against shipping with a placeholder still in place.
  static bool get isConfigured =>
      !_placeholders.contains(upiId) && upiId.contains('@');
}
