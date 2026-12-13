import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../../export/presentation/export_sheet.dart';
import '../../feedback_submission/bloc/feedback_submission_bloc.dart';
import '../bloc/user_details_bloc.dart';
import 'widgets/owner_menu.dart';

/// Screen 2 of 5 — details of the person giving the feedback.
///
/// Also the hub for the supporting features (history, export, settings, sign
/// out). Those hang off the owner menu in the app bar rather than sitting in
/// the flow, so the five-screen sequence stays exactly five screens.
class UserDetailsPage extends StatelessWidget {
  const UserDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => UserDetailsBloc(),
      child: const _UserDetailsView(),
    );
  }
}

class _UserDetailsView extends StatefulWidget {
  const _UserDetailsView();

  @override
  State<_UserDetailsView> createState() => _UserDetailsViewState();
}

class _UserDetailsViewState extends State<_UserDetailsView> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _contactController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Stepping back into this screen should show what was already typed.
    final draft = context.read<FeedbackSubmissionBloc>().state.draft;
    final submitter = draft.submitter;
    if (submitter != null) {
      _nameController.text = submitter.name;
      _emailController.text = submitter.email;
      _contactController.text = submitter.contact;
      context.read<UserDetailsBloc>().add(UserDetailsRestored(submitter));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  void _handleAccepted(BuildContext context) {
    final submitter = context.read<UserDetailsBloc>().state.submitter;
    context.read<FeedbackSubmissionBloc>().add(
      SubmitterDetailsProvided(submitter),
    );
    context.push(AppRoutes.bugDescription);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owner = context.select((AuthBloc bloc) => bloc.state.owner);

    return BlocListener<UserDetailsBloc, UserDetailsState>(
      listenWhen: (previous, current) => current.accepted,
      listener: (context, state) {
        FocusScope.of(context).unfocus();
        _handleAccepted(context);
      },
      child: AppScaffold(
        title: 'New feedback',
        subtitle: 'Who are you collecting it from?',
        actions: [
          if (owner != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: OwnerMenu(
                owner: owner,
                onHistory: () => context.push(AppRoutes.history),
                onExport: () => showExportSheet(context),
                onSettings: () => context.push(AppRoutes.settings),
                onSignOut: () => _confirmSignOut(context),
              ),
            ),
        ],
        footer: BlocBuilder<UserDetailsBloc, UserDetailsState>(
          buildWhen: (previous, current) => previous.isValid != current.isValid,
          builder: (context, state) {
            return PrimaryButton(
              label: 'Continue',
              icon: Icons.arrow_forward_rounded,
              onPressed: () => context.read<UserDetailsBloc>().add(
                const UserDetailsSubmitted(),
              ),
            );
          },
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.sm),
            const StepProgress(step: 1, total: 3, label: 'User details'),
            const SizedBox(height: AppSpacing.xl),
            AppCard(
              color: theme.colorScheme.primaryContainer,
              padding: const EdgeInsets.all(AppSpacing.md + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'These details belong to the person reporting the '
                      'issue, not to you. They do not need to sign in.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            BlocBuilder<UserDetailsBloc, UserDetailsState>(
                  builder: (context, state) {
                    final bloc = context.read<UserDetailsBloc>();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppTextField(
                          controller: _nameController,
                          label: 'Full name',
                          hint: 'Jordan Mensah',
                          prefixIcon: Icons.person_outline_rounded,
                          keyboardType: TextInputType.name,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          maxLength: 120,
                          errorText: state.visibleError(UserDetailsField.name),
                          onChanged: (value) =>
                              bloc.add(UserDetailsNameChanged(value)),
                          onBlur: () => bloc.add(
                            const UserDetailsFieldBlurred(
                              UserDetailsField.name,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          controller: _emailController,
                          label: 'Email address',
                          hint: 'jordan@example.com',
                          prefixIcon: Icons.alternate_email_rounded,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          maxLength: 254,
                          errorText: state.visibleError(UserDetailsField.email),
                          onChanged: (value) =>
                              bloc.add(UserDetailsEmailChanged(value)),
                          onBlur: () => bloc.add(
                            const UserDetailsFieldBlurred(
                              UserDetailsField.email,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          controller: _contactController,
                          label: 'Contact number',
                          hint: '+91 98765 43210',
                          helper:
                              'Enter a 10-digit Indian mobile number (with or without +91).',
                          prefixIcon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          maxLength: 18,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[\d\s()+\-]'),
                            ),
                          ],
                          errorText: state.visibleError(
                            UserDetailsField.contact,
                          ),
                          onChanged: (value) =>
                              bloc.add(UserDetailsContactChanged(value)),
                          onBlur: () => bloc.add(
                            const UserDetailsFieldBlurred(
                              UserDetailsField.contact,
                            ),
                          ),
                          onSubmitted: (_) =>
                              bloc.add(const UserDetailsSubmitted()),
                        ),
                      ],
                    );
                  },
                )
                .animate()
                .fadeIn(duration: 320.ms)
                .slideY(begin: 0.04, curve: Curves.easeOut),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Collected reports stay on this device. You will need to sign in '
          'again to view or export them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay signed in'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    // Anything half-typed is dropped with the session, so the next person to
    // sign in does not inherit someone else's contact details.
    context.read<FeedbackSubmissionBloc>().add(const FeedbackDraftDiscarded());
    context.read<AuthBloc>().add(const AuthSignOutRequested());
  }
}
