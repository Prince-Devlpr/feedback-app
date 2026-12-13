import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../config/dependency_injection.dart';
import '../core/errors/failures.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/usecases/attach_media.dart';
import '../domain/usecases/submit_feedback.dart';
import '../features/authentication/bloc/auth_bloc.dart';
import '../features/feedback_submission/bloc/feedback_submission_bloc.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

/// Root widget.
///
/// `AuthBloc` and `FeedbackSubmissionBloc` are provided here, above the
/// router, for two different reasons: the session is global, and the draft has
/// to survive navigation between the three collection screens. Both are also
/// what the router's redirect guards read, which only works if they outlive
/// any single route.
class FeedbackCollectorApp extends StatefulWidget {
  const FeedbackCollectorApp({this.startupFailure, super.key});

  /// Set when Firebase could not be initialised, so the app explains the
  /// problem instead of showing a sign-in button that cannot work.
  final Failure? startupFailure;

  @override
  State<FeedbackCollectorApp> createState() => _FeedbackCollectorAppState();
}

class _FeedbackCollectorAppState extends State<FeedbackCollectorApp> {
  late final AuthBloc _authBloc;
  late final FeedbackSubmissionBloc _submissionBloc;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _authBloc = AuthBloc(authRepository: sl<AuthRepository>())
      ..add(const AuthSubscriptionRequested());
    _submissionBloc = FeedbackSubmissionBloc(
      submitFeedback: sl<SubmitFeedback>(),
      attachMedia: sl<AttachMedia>(),
    );
    _router = buildRouter(authBloc: _authBloc, submissionBloc: _submissionBloc);
  }

  @override
  void dispose() {
    _router.dispose();
    _submissionBloc.close();
    _authBloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: _authBloc),
        BlocProvider<FeedbackSubmissionBloc>.value(value: _submissionBloc),
      ],
      child: MaterialApp.router(
        title: 'Feedback Collector',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        routerConfig: _router,
        builder: (context, child) {
          // Caps accessibility text scaling at a point where the layouts still
          // hold together, instead of letting a 3x scale push buttons off
          // screen. Everything below the cap is honoured as the user set it.
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: media.textScaler.clamp(
                minScaleFactor: 0.85,
                maxScaleFactor: 1.6,
              ),
            ),
            child: AppStartupScope(
              failure: widget.startupFailure,
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }
}

/// Carries a startup problem (for example "Firebase is not configured") down
/// to the screens, so the login screen can say what is wrong rather than
/// failing silently when the button is tapped.
class AppStartupScope extends InheritedWidget {
  const AppStartupScope({
    required this.failure,
    required super.child,
    super.key,
  });

  final Failure? failure;

  static Failure? failureOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppStartupScope>()
        ?.failure;
  }

  @override
  bool updateShouldNotify(AppStartupScope oldWidget) =>
      failure != oldWidget.failure;
}
