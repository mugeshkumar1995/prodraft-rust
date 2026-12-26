# ProDraft - Copilot Instructions

## Project Overview

ProDraft is a Flutter application for managing shot lists in film production. It uses:
- **Architecture**: Feature-first (organized by features under `lib/features/`)
- **State Management**: Riverpod with code generation
- **Backend**: Firebase (Firestore + Storage)
- **Models**: Freezed (immutable) + json_serializable
- **UI**: Material 3 design

## Key Development Patterns

### File Organization
- Models and data access: `features/{feature}/data/`
- Business logic: `features/{feature}/domain/`
- UI (providers, screens, widgets): `features/{feature}/presentation/`
- Shared utilities: `shared/`
- Configuration: `config/`

### Code Generation
Generated files required after edits:
- Freezed models: `*.freezed.dart`
- JSON serialization: `*.g.dart`
- Riverpod providers: `*.g.dart`

Regenerate with:
```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

### Models & Serialization
- All data models use `@freezed` for immutability
- Include `@JsonSerializable()` for Firestore serialization
- Always provide `.fromJson()` and `.toJson()` methods

### State Management with Riverpod
- `Provider`: Simple, read-only state
- `StateProvider`: Mutable state (filters, form state)
- `StreamProvider`: Real-time data from Firestore
- `AsyncNotifier`: Async operations with loading/error/data states
- Always use `AsyncValue.when()` in UI to handle loading/error/data states

### Repository Pattern
- All Firestore/Storage access through repository classes
- Methods return typed results or throw exceptions
- Use `FirebaseFirestore` and `FirebaseStorage` directly
- Log operations using the `logger` package

### Testing
- Unit tests for repository and filter logic
- Use `fake_cloud_firestore` for Firestore mocking
- Use `mockito` for other dependencies
- Target >80% code coverage

### Widget Size Limit
- Keep files under 300 lines
- Extract custom widgets when a screen/widget grows large
- Use composition over inheritance

## Firestore Conventions

### Collection Paths
- Projects: `projects/{projectId}`
- Shots (subcollection): `projects/{projectId}/shots/{shotId}`

### Field Types
- `Timestamp`: Use `.serverTimestamp()` for created/updated times
- Enums: Store as `String` in Firestore (enum.name)
- Lists: Use `List<String>` or `List<Map<String, dynamic>>`

### Security Rules
- Enforce user is project collaborator before read/write
- Check `collaborators` array on project document

### Indexes Required
1. `projects/{projectId}/shots`: `(sceneNumber, orderIndex)` ascending
2. `projects/{projectId}/shots`: `(status)` ascending

## Color Scheme (Material 3)

### Shot Type Colors
- Wide Shot: Blue (#2196F3)
- Medium Shot: Purple (#9C27B0)
- Close-Up: Pink (#E91E63)
- Extreme Close-Up: Dark Pink (#C2185B)
- Two Shot: Cyan (#00BCD4)
- Over-the-Shoulder: Green (#4CAF50)
- POV: Amber (#FFC107)
- Establishing: Light Green (#8BC34A)
- Insert: Deep Orange (#FF5722)

### Status Colors
- Planned: Grey (#9E9E9E)
- Scheduled: Orange (#FF9800)
- Shot: Green (#4CAF50)
- Needs Reshoot: Red (#F44336)
- Edit Approved: Teal (#009688)

## Build & Run

### Development Setup
```bash
flutter pub get
flutter pub run build_runner watch --delete-conflicting-outputs
flutter run
```

### Firebase Setup
1. Update `lib/config/firebase_config.dart` with project credentials
2. Ensure `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) are in place
3. Enable Firestore in Firebase console

### Code Quality
```bash
flutter analyze              # Lint check
flutter test                 # Run all tests
flutter test --coverage      # Generate coverage report
```

## Current Phase

**Phase 0 ✅ Complete**: Project structure, dependencies, Firebase configuration, Material 3 theme, constants, and utilities.

**Next Phase**: Phase 1 — Data Models & Repository (Shot model with enums, repository CRUD methods)

## Important Notes

- Firestore offline persistence is enabled by default
- All strings use constants in `lib/config/constants.dart`
- Feature-first architecture makes features independently reusable
- Always use `AsyncValue.when()` for Firestore/async UI
- Keep component files under 300 lines for maintainability

---

For questions or updates, refer to README.md or the feature-specific implementation plans.
