import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/authentication/bloc/auth_bloc.dart';
import '../../features/authentication/presentation/login_page.dart';
import '../../features/authentication/presentation/splash_page.dart';
import '../../features/bug_description/presentation/bug_description_page.dart';
import '../../features/feedback_history/presentation/feedback_history_page.dart';
import '../../features/feedback_history/presentation/report_detail_page.dart';
import '../../features/feedback_submission/bloc/feedback_submission_bloc.dart';
import '../../features/feedback_submission/presentation/thank_you_page.dart';
import '../../features/media_collection/presentation/media_collection_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/user_details/presentation/user_details_page.dart';
import '../theme/app_spacing.dart';
import 'app_routes.dart';

/// Builds the router.
///
/// Two guards run on every navigation:
///
/// * **Session** — anything outside [AppRoutes.publicPaths] requires an
///   authenticated owner, so a deep link or a back gesture cannot land on a
///   collection screen after sign-out. (Authorisation is *also* enforced
///   inside the repository, because a navigation guard alone is not a
///   security control.)
/// * **Flow order** — a later step in the five-screen flow redirects back to
///   the first incomplete one, so Bug Description cannot be reached without
///   submitter details and Thank You cannot be reached without a saved report.
GoRouter buildRouter({
  required AuthBloc authBloc,
  required FeedbackSubmissionBloc submissionBloc,
}) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: _BlocRefreshListenable([
      authBloc.stream,
      submissionBloc.stream,
    ]),
    redirect: (context, state) {
      final auth = authBloc.state;
      final location = state.matchedLocation;

      if (!auth.isResolved) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!auth.isAuthenticated) {
        return location == AppRoutes.login ? null : AppRoutes.login;
      }

      // Signed in: the splash and the login screen have nothing left to show.
      if (location == AppRoutes.splash || location == AppRoutes.login) {
        return AppRoutes.userDetails;
      }

      if (AppRoutes.isCollectionPath(location)) {
        final submission = submissionBloc.state;
        final draft = submission.draft;

        if (location == AppRoutes.thankYou && !submission.isSuccess) {
          return AppRoutes.userDetails;
        }
        if (location == AppRoutes.mediaCollection && !draft.hasDescription) {
          return draft.hasSubmitter
              ? AppRoutes.bugDescription
              : AppRoutes.userDetails;
        }
        if (location == AppRoutes.bugDescription && !draft.hasSubmitter) {
          return AppRoutes.userDetails;
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.userDetails,
        pageBuilder: (context, state) => _slide(state, const UserDetailsPage()),
      ),
      GoRoute(
        path: AppRoutes.bugDescription,
        pageBuilder: (context, state) =>
            _slide(state, const BugDescriptionPage()),
      ),
      GoRoute(
        path: AppRoutes.mediaCollection,
        pageBuilder: (context, state) =>
            _slide(state, const MediaCollectionPage()),
      ),
      GoRoute(
        path: AppRoutes.thankYou,
        pageBuilder: (context, state) => _fade(state, const ThankYouPage()),
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (context, state) => const FeedbackHistoryPage(),
      ),
      GoRoute(
        path: AppRoutes.reportDetail,
        builder: (context, state) =>
            ReportDetailPage(reportId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsPage(),
      ),
    ],
    errorBuilder: (context, state) =>
        _RouteErrorPage(location: state.uri.toString()),
  );
}

/// Horizontal slide used between the collection steps, so moving forward and
/// back reads as progress through a sequence.
CustomTransitionPage<void> _slide(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: AppDurations.normal,
    reverseTransitionDuration: AppDurations.fast,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      // Respect the system's reduce-motion setting: the cross-fade stays, the
      // movement does not.
      if (MediaQuery.disableAnimationsOf(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _fade(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: AppDurations.slow,
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
  );
}

/// Bridges BLoC streams to `GoRouter`'s `refreshListenable`.
class _BlocRefreshListenable extends ChangeNotifier {
  _BlocRefreshListenable(List<Stream<Object?>> streams) {
    for (final stream in streams) {
      _subscriptions.add(stream.listen((_) => notifyListeners()));
    }
  }

  final List<StreamSubscription<Object?>> _subscriptions = [];

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}

class _RouteErrorPage extends StatelessWidget {
  const _RouteErrorPage({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.explore_off_rounded,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'That screen does not exist',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                location,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: () => context.go(AppRoutes.userDetails),
                child: const Text('Back to feedback collection'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
