/// Every route path in the app, in one place.
class AppRoutes {
  const AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';

  // The five mandatory screens, in flow order.
  static const String userDetails = '/collect/details';
  static const String bugDescription = '/collect/description';
  static const String mediaCollection = '/collect/media';
  static const String thankYou = '/collect/thank-you';

  // Supporting screens, reachable from User Details without inserting a step
  // into the flow above.
  static const String history = '/history';
  static const String reportDetail = '/history/:id';
  static const String settings = '/settings';

  static String reportDetailFor(String id) => '/history/$id';

  /// Paths that do not require an authenticated device owner.
  static const Set<String> publicPaths = {splash, login};

  /// Paths that belong to the collection flow.
  static bool isCollectionPath(String location) =>
      location.startsWith('/collect');
}
