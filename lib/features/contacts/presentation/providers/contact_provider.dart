import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/contact.dart';
import '../../data/repository.dart';

/// Provider for the singleton ContactRepository.
final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  return ContactRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of all contacts for a project.
final contactsProvider =
    StreamProvider.family<List<Contact>, String>((ref, projectId) {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.watchContacts(projectId);
});

/// Cast contacts only, in list order.
final castContactsProvider =
    Provider.family<List<Contact>, String>((ref, projectId) {
  final contacts = ref.watch(contactsProvider(projectId)).valueOrNull ?? [];
  return contacts.where((c) => c.type == ContactType.cast).toList();
});

/// Crew contacts only, in list order.
final crewContactsProvider =
    Provider.family<List<Contact>, String>((ref, projectId) {
  final contacts = ref.watch(contactsProvider(projectId)).valueOrNull ?? [];
  return contacts.where((c) => c.type == ContactType.crew).toList();
});
