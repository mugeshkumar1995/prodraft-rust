import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/shot_list/presentation/widgets/shot_reference_image.dart';

void main() {
  testWidgets('gallery thumbnail decode size follows the physical card size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 68,
            child: ShotReferenceImage(
              storedPath: 'assets/branding/precine_icon_1024.png',
              width: double.infinity,
              height: double.infinity,
            ),
          ),
        ),
      ),
    );
    final thumbnail = find.byType(Image);
    final provider = tester.widget<Image>(thumbnail).image as ResizeImage;
    expect(provider.policy, ResizeImagePolicy.fit);
    expect(provider.width, 384);
    expect(provider.height, 384);
    expect(tester.getSize(thumbnail), const Size(120, 68));
  });
}
