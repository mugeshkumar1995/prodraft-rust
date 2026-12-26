/// Turns a project name into a filesystem-safe slug shared by every
/// exporter (PDF, Excel, CSV, JSON), so filenames stay consistent across
/// formats, e.g. ("My Film", "shot-list", "csv") -> "my-film-shot-list.csv".
String exportFilename(String projectName, String suffix, String extension) {
  final slug = projectName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return '${slug.isEmpty ? 'project' : slug}-$suffix.$extension';
}
