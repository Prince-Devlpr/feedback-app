import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

/// Screen shell used by every page.
///
/// Handles the layout rules that otherwise get forgotten one screen at a time:
/// a safe area, a single horizontal gutter, a maximum content width so the
/// form does not stretch across a tablet, a scroll view that lets the keyboard
/// push content up, and a footer that stays reachable.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    required this.child,
    this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.footer,
    this.scrollable = true,
    this.maxContentWidth = 560,
    super.key,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;

  /// Pinned below the content; used for the primary action of a step.
  final Widget? footer;

  final bool scrollable;
  final double maxContentWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: (title == null && leading == null && actions == null)
          ? null
          : AppBar(
              leading: leading,
              actions: actions,
              titleSpacing: leading == null ? AppSpacing.screenGutter : 0,
              title: title == null
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title!),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
            ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final content = Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenGutter,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxContentWidth),
                  child: child,
                ),
              ),
            );

            return Column(
              children: [
                Expanded(
                  child: scrollable
                      ? SingleChildScrollView(
                          // Room for the keyboard plus a little breathing
                          // space, so the focused field is never flush
                          // against the top of the keyboard.
                          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                          child: content,
                        )
                      : content,
                ),
                if (footer != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenGutter,
                      AppSpacing.md,
                      AppSpacing.screenGutter,
                      AppSpacing.lg,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxContentWidth),
                        child: footer,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
