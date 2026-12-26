import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/donation/data/upi_uri.dart';
import 'package:prodraft/features/donation/donation_config.dart';

void main() {
  group('buildUpiUri', () {
    test('includes the amount formatted to two decimals', () {
      final uri = buildUpiUri(
        upiId: 'someone@okbank',
        payeeName: 'ProDraft',
        transactionNote: 'ProDraft support',
        amount: 299,
      );

      expect(uri, startsWith('upi://pay?'));
      expect(uri, contains('pa=someone%40okbank'));
      expect(uri, contains('am=299.00'));
      expect(uri, contains('cu=INR'));
    });

    test('omits the amount entirely for the "Any" case', () {
      final uri = buildUpiUri(upiId: 'someone@okbank', amount: null);

      expect(uri, isNot(contains('am=')));
      expect(uri, contains('pa=someone%40okbank'));
    });

    test('percent-encodes spaces rather than using plus', () {
      final uri = buildUpiUri(
        upiId: 'someone@okbank',
        payeeName: 'Pro Draft',
        transactionNote: 'ProDraft support',
      );

      expect(uri, contains('pn=Pro%20Draft'));
      expect(uri, contains('tn=ProDraft%20support'));
      expect(uri, isNot(contains('+')));
    });

    test('produces a URI that parses back to the same fields', () {
      final parsed = Uri.parse(buildUpiUri(
        upiId: 'someone@okbank',
        payeeName: 'Pro Draft',
        amount: 99,
      ));

      expect(parsed.scheme, 'upi');
      expect(parsed.host, 'pay');
      expect(parsed.queryParameters['pa'], 'someone@okbank');
      expect(parsed.queryParameters['pn'], 'Pro Draft');
      expect(parsed.queryParameters['am'], '99.00');
    });
  });

  group('DonationConfig', () {
    test('ships a real UPI ID rather than a placeholder', () {
      // The Support button keys off this: while it is false, a build shows
      // no donate button and no dead QR code. Now that a real VPA is set it
      // must be true -- and must stay true only for a genuine address, so
      // reverting to a stand-in turns the button back off instead of
      // shipping a QR that resolves to nobody.
      expect(DonationConfig.isConfigured, isTrue);
      expect(DonationConfig.upiId, contains('@'));
    });

    test('treats every known stand-in VPA as unconfigured', () {
      for (final placeholder in ['yourname@okbank', 'REPLACE-ME@invalid']) {
        expect(
          DonationConfig.upiId,
          isNot(placeholder),
          reason: '$placeholder is a placeholder and must never ship',
        );
      }
    });

    test('the default amount is one of the suggested chips', () {
      expect(
        DonationConfig.suggestedAmounts,
        contains(DonationConfig.defaultAmount),
      );
    });
  });
}
