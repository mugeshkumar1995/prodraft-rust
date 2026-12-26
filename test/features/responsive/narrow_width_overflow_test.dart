import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/config/app_scroll_behavior.dart';
import 'package:prodraft/config/app_theme.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/alerts/presentation/providers/availability_conflicts_provider.dart';
import 'package:prodraft/features/budget/data/models/budget_category.dart';
import 'package:prodraft/features/budget/data/models/budget_line_item.dart';
import 'package:prodraft/features/budget/presentation/providers/budget_provider.dart';
import 'package:prodraft/features/budget/presentation/screens/budget_tab.dart';
import 'package:prodraft/features/pitch_deck/data/models/pitch_deck_slide.dart';
import 'package:prodraft/features/pitch_deck/presentation/providers/pitch_deck_provider.dart';
import 'package:prodraft/features/pitch_deck/presentation/screens/pitch_deck_tab.dart';
import 'package:prodraft/features/project/data/models/project.dart';
import 'package:prodraft/features/project/presentation/providers/project_provider.dart';
import 'package:prodraft/features/schedule/data/models/schedule_day.dart';
import 'package:prodraft/features/schedule/data/models/schedule_enums.dart';
import 'package:prodraft/features/schedule/data/models/schedule_strip.dart';
import 'package:prodraft/features/schedule/presentation/providers/schedule_provider.dart';
import 'package:prodraft/features/schedule/presentation/screens/schedule_tab.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_document.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/presentation/providers/screenplay_provider.dart';
import 'package:prodraft/features/screenplay/presentation/screens/screenplay_editor.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/presentation/providers/shot_list_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Layout regression net for the four tabs that were built desktop-first and
/// overflowed on a phone: the screenplay toolbar, the Schedule and Budget
/// header rows, and the Pitch Deck's three-pane body.
///
/// Each test renders the real widget against fake in-memory data (leaf
/// providers overridden directly, no sqflite) at a Pixel 5 logical size and
/// asserts the frame produced no RenderFlex overflow. A widget that never
/// left its loading state would pass vacuously, so every test also asserts
/// on real content before checking for exceptions.
void main() {
  const projectId = 'p1';

  /// Pixel 5 profile: 1080x2340 at density 440, which is what the reported
  /// overflows were measured on. Comfortably below kDesktopBreakpoint (840).
  const phone = Size(393, 851);
  const desktop = Size(1400, 900);

  final now = DateTime(2026);

  /// Sizes the test view so `MediaQuery.of(context).size` actually reports
  /// [size] -- which is what `isDesktop` reads.
  ///
  /// `binding.setSurfaceSize` does NOT do this: it leaves MediaQuery at the
  /// default 800x600, so a test using it silently measures a desktop-width
  /// layout no matter which size it asks for.
  void useScreen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// The app's real theme and scroll behaviour. A bare MaterialApp falls
  /// back to Flutter defaults -- different text sizes, no NotionColors
  /// extension -- so it would measure a layout the app never ships.
  Widget wrap(Widget child, {required List<Override> overrides}) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        scrollBehavior: const AppScrollBehavior(),
        home: child,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    // Stream.value overrides resolve synchronously but Riverpod still needs
    // a frame or two to push them through the provider graph.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUpAll(() {
    // Silences the "image failed to load" noise from slide thumbnails that
    // reference a path with no file behind it; nothing here uses images.
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('phone-width layout', () {
    testWidgets('screenplay editor toolbar does not overflow', (tester) async {
      final document = ScreenplayDocument(
        id: 'doc-1',
        projectId: projectId,
        title: 'Test Screenplay',
        copyrightYear: 2026,
        createdAt: now,
        updatedAt: now,
      );

      ScreenplayElement element(
        int order,
        ScreenplayElementType type,
        String text,
      ) {
        return ScreenplayElement(
          id: 'el-$order',
          documentId: document.id,
          projectId: projectId,
          type: type,
          content: text,
          orderIndex: order,
          createdAt: now,
          updatedAt: now,
        );
      }

      useScreen(tester, phone);

      await tester.pumpWidget(
        wrap(
          ScreenplayEditor(document: document),
          overrides: [
            screenplayRepositoryProvider.overrideWithValue(
              _StubScreenplayRepository([
                element(0, ScreenplayElementType.sceneHeading,
                    'INT. HALLWAY - NIGHT'),
                element(1, ScreenplayElementType.action,
                    'A door. Someone knocks, twice.'),
                element(2, ScreenplayElementType.character, 'ANJU'),
                element(3, ScreenplayElementType.dialogue,
                    'Who is it at this hour?'),
              ]),
            ),
          ],
        ),
      );
      await settle(tester);

      expect(find.text('INT. HALLWAY - NIGHT'), findsOneWidget,
          reason: 'Editor never rendered the script -- stuck on a loading '
              'state, so an overflow check here would pass vacuously');

      // Undo/redo stay on the bar; the rest of the tail moved into the
      // overflow menu. (Two more_vert icons exist -- the AppBar's document
      // menu and the toolbar's, which is the later of the two.)
      expect(find.byIcon(Icons.undo), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNWidgets(2),
          reason: 'Toolbar overflow menu is missing at phone width');

      expect(tester.takeException(), isNull,
          reason: 'Screenplay editor overflowed at ${phone.width}dp');

      // Opening it proves the moved controls are still reachable, and that
      // the shortcut list -- a hover tooltip on desktop -- has a touch path.
      // By tooltip, not position: the AppBar's document menu uses the same
      // icon and Scaffold does not order body and app bar predictably.
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Shortcuts'), findsOneWidget);
      expect(find.text('Zoom in'), findsOneWidget);
      expect(find.text('Reset zoom (100%)'), findsOneWidget);
    });

    testWidgets('schedule header does not overflow', (tester) async {
      final days = [
        ScheduleDay(
          id: 'day-1',
          projectId: projectId,
          dayNumber: 1,
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final strips = [
        ScheduleStrip(
          id: 'strip-1',
          projectId: projectId,
          dayId: 'day-1',
          sceneNumber: '1',
          intExt: IntExt.interior,
          dayNight: DayNight.night,
          description: 'Someone knocks at the door, twice, and waits.',
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      useScreen(tester, phone);

      await tester.pumpWidget(
        wrap(
          const ScheduleTab(projectId: projectId),
          overrides: [
            scheduleDaysProvider(projectId)
                .overrideWith((ref) => Stream.value(days)),
            scheduleStripsProvider(projectId)
                .overrideWith((ref) => Stream.value(strips)),
            shotListProvider(projectId)
                .overrideWith((ref) => Stream.value(const <Shot>[])),
            // Real conflict detection walks contacts/call sheets/shots
            // through sqflite; the banner isn't what's under test.
            availabilityConflictsProvider(projectId).overrideWithValue(const []),
          ],
        ),
      );
      await settle(tester);

      expect(find.text('Shooting Schedule'), findsOneWidget,
          reason: 'Schedule header never rendered');
      expect(find.byIcon(Icons.more_vert), findsOneWidget,
          reason: 'Header actions did not collapse into an overflow menu');

      expect(tester.takeException(), isNull,
          reason: 'ScheduleTab overflowed at ${phone.width}dp');
    });

    testWidgets('budget header does not overflow', (tester) async {
      final categories = [
        BudgetCategory(
          id: 'cat-1',
          projectId: projectId,
          name: 'Camera',
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final items = [
        BudgetLineItem(
          id: 'item-1',
          projectId: projectId,
          categoryId: 'cat-1',
          description: 'Camera body rental for the full shoot',
          budgetedAmount: 4200,
          actualAmount: 3980,
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      useScreen(tester, phone);

      await tester.pumpWidget(
        wrap(
          const BudgetTab(projectId: projectId),
          overrides: [
            budgetCategoriesProvider(projectId)
                .overrideWith((ref) => Stream.value(categories)),
            budgetLineItemsProvider(projectId)
                .overrideWith((ref) => Stream.value(items)),
          ],
        ),
      );
      await settle(tester);

      expect(find.text('Budget'), findsOneWidget,
          reason: 'Budget header never rendered');
      // The toggle is the one control that must stay reachable inline --
      // it switches the whole body between line items and the report.
      expect(find.text('Line Items'), findsOneWidget,
          reason: 'Line Items / Report toggle was collapsed away');
      expect(find.byIcon(Icons.more_vert), findsOneWidget,
          reason: 'Add Category / Refresh / PDF did not collapse into a menu');

      expect(tester.takeException(), isNull,
          reason: 'BudgetTab overflowed at ${phone.width}dp');
    });

    testWidgets('pitch deck stacks into one pane and does not overflow',
        (tester) async {
      final slides = [
        for (var i = 0; i < 3; i++)
          PitchDeckSlide(
            id: 'slide-$i',
            projectId: projectId,
            layout: i == 0
                ? PitchDeckSlideLayout.titleSlide
                : PitchDeckSlideLayout.bullets,
            title: 'Slide ${i + 1}',
            body: 'First point\nSecond point\nThird point',
            orderIndex: i,
            createdAt: now,
            updatedAt: now,
          ),
      ];

      useScreen(tester, phone);

      await tester.pumpWidget(
        wrap(
          const Scaffold(body: PitchDeckTab(projectId: projectId)),
          overrides: [
            pitchDeckSlidesProvider(projectId)
                .overrideWith((ref) => Stream.value(slides)),
            projectListProvider.overrideWith(
              (ref) => Stream.value([
                Project(
                  id: projectId,
                  name: 'Test project',
                  description: '',
                  createdAt: now,
                  updatedAt: now,
                ),
              ]),
            ),
          ],
        ),
      );
      await settle(tester);

      // The status line is the tell: in the old three-pane layout the
      // middle column collapsed to near-zero width and this rendered one
      // character per line. Finding it as a single Text proves the
      // single-pane branch is what rendered.
      expect(find.text('Slide 1 of 3 · 16:9'), findsOneWidget,
          reason: 'Single-pane phone layout did not render');
      expect(find.text('Speaker notes'), findsOneWidget,
          reason: 'Inspector is not reachable in the phone layout');

      expect(tester.takeException(), isNull,
          reason: 'PitchDeckTab overflowed at ${phone.width}dp');
    });
  });

  testWidgets('pitch deck still uses the three-pane layout on desktop',
      (tester) async {
    final slides = [
      PitchDeckSlide(
        id: 'slide-0',
        projectId: projectId,
        title: 'Only slide',
        orderIndex: 0,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    useScreen(tester, desktop);

    await tester.pumpWidget(
      wrap(
        const Scaffold(body: PitchDeckTab(projectId: projectId)),
        overrides: [
          pitchDeckSlidesProvider(projectId)
              .overrideWith((ref) => Stream.value(slides)),
          projectListProvider.overrideWith(
            (ref) => Stream.value([
              Project(
                id: projectId,
                name: 'Test project',
                description: '',
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
        ],
      ),
    );
    await settle(tester);

    // Labels the phone layout drops, so this fails if the narrow branch
    // ever swallows the desktop one.
    expect(find.text('Rebuild from project'), findsOneWidget);
    expect(find.text('Present'), findsOneWidget);
    expect(find.text('Slide 1 of 1 · 16:9'), findsOneWidget);

    expect(tester.takeException(), isNull,
        reason: 'PitchDeckTab overflowed at desktop width');
  });
}

/// Serves canned elements and swallows writes, so the editor never opens a
/// real database. Mirrors the stub in the screenplay zoom test.
class _StubScreenplayRepository extends ScreenplayRepository {
  _StubScreenplayRepository(this.elements) : super(appDatabase: AppDatabase());

  final List<ScreenplayElement> elements;

  @override
  Future<List<ScreenplayElement>> fetchElements(String documentId) async =>
      List.of(elements);

  @override
  Future<void> saveElements({
    required ScreenplayDocument document,
    required List<ScreenplayElement> elements,
  }) async {}
}
